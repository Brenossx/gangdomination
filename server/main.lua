local zones = {}
local attacks = {}
local killProgress = {}
local recruitClaims = {}
local memberZones = {}

local function logDebug(...)
    if Config.Debug then
        print('[gangdomination]', ...)
    end
end

local function getDefaultOwners()
    local owners = {}
    for _, zone in ipairs(Config.Zones) do
        owners[zone.id] = zone.owner
    end
    return owners
end

local function loadOwners()
    zones = getDefaultOwners()

    local raw = LoadResourceFile(GetCurrentResourceName(), Config.StateFile)
    if not raw or raw == '' then
        return
    end

    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then
        print('[gangdomination] Could not decode ' .. Config.StateFile .. ', using config owners.')
        return
    end

    for zoneId, owner in pairs(data) do
        if Config.Gangs[owner] and zones[zoneId] then
            zones[zoneId] = owner
        end
    end
end

local function saveOwners()
    SaveResourceFile(GetCurrentResourceName(), Config.StateFile, json.encode(zones), -1)
end

local function zoneExists(zoneId)
    for _, zone in ipairs(Config.Zones) do
        if zone.id == zoneId then
            return true
        end
    end
    return false
end

local function getGang(source)
    local ok, gang, isBoss = pcall(Config.GetPlayerGang, source)
    if not ok then
        print(('[gangdomination] Config.GetPlayerGang failed for %s: %s'):format(source, gang))
        return nil
    end

    if gang and Config.Gangs[gang] then
        return gang, isBoss == true
    end

    return nil
end

local function getCitizenId(source)
    if Config.GetPlayerCitizenId then
        local ok, citizenId = pcall(Config.GetPlayerCitizenId, source)
        if ok and citizenId and citizenId ~= '' then
            return citizenId
        end
    end

    return GetPlayerIdentifierByType(source, 'license') or GetPlayerIdentifier(source, 0) or ('src:' .. source)
end

local function clearRecruitClaim(netId)
    local claim = recruitClaims[netId]
    recruitClaims[netId] = nil

    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity and entity ~= 0 then
        local entityState = Entity(entity).state
        if not claim or entityState.gdRecruitOwner == claim.citizenId then
            entityState:set('gdRecruitOwner', nil, true)
            entityState:set('gdRecruitOwnerServer', nil, true)
            entityState:set('gdRecruitOwnerGang', nil, true)
        end
    end

    TriggerClientEvent('gangdomination:client:recruitClaimState', -1, netId, nil)
end

local function isPlayerDown(source)
    local player = Player(source)
    local deathType = player.state.deathType
    return player.state.isDead == true
        or player.state.dead == true
        or (deathType ~= nil and deathType ~= 'none')
end

local function publicState()
    return {
        zones = zones,
        attacks = attacks
    }
end

local function broadcastState()
    TriggerClientEvent('gangdomination:client:state', -1, publicState())
end

local function sendMemberZones(target)
    for serverId, info in pairs(memberZones) do
        TriggerClientEvent('gangdomination:client:memberZone', target, serverId, info.gang, info.zoneId)
    end
end

local function sendRecruitClaims(target)
    for netId, claim in pairs(recruitClaims) do
        TriggerClientEvent('gangdomination:client:recruitClaimState', target, netId, claim)
    end
end

local function sanitizedNetIds(netIds, limit)
    local clean = {}
    if type(netIds) ~= 'table' then
        return clean
    end

    for _, netId in ipairs(netIds) do
        netId = tonumber(netId)
        if netId and netId > 0 then
            clean[#clean + 1] = netId
            if #clean >= limit then
                break
            end
        end
    end

    return clean
end

local function finishAttack(zoneId, winnerGang)
    local attack = attacks[zoneId]
    if not attack then
        return
    end

    attacks[zoneId] = nil
    killProgress[zoneId] = nil
    zones[zoneId] = winnerGang
    saveOwners()

    TriggerClientEvent('gangdomination:client:attackEnded', -1, zoneId, true, winnerGang, nil, attack.attacker, attack.defender)
    broadcastState()
end

local function failAttack(zoneId, reason)
    local attack = attacks[zoneId]
    if not attack then
        return
    end

    attacks[zoneId] = nil
    killProgress[zoneId] = nil

    TriggerClientEvent('gangdomination:client:attackEnded', -1, zoneId, false, attack.attacker, reason or 'failed', attack.attacker, attack.defender)
    broadcastState()
end

local function startAttack(zoneId, attacker, host)
    local defender = zones[zoneId]
    attacks[zoneId] = {
        zoneId = zoneId,
        attacker = attacker,
        defender = defender,
        wave = 1,
        waveKills = 0,
        host = host,
        startedAt = os.time(),
        lastAliveAttackerAt = os.time()
    }

    killProgress[zoneId] = nil
    TriggerClientEvent('gangdomination:client:attackStarted', -1, attacks[zoneId])
    broadcastState()
end

RegisterNetEvent('gangdomination:server:requestState', function()
    local source = source
    local gang, isBoss = getGang(source)
    TriggerClientEvent('gangdomination:client:state', source, publicState(), gang, isBoss, getCitizenId(source))
    sendMemberZones(source)
    sendRecruitClaims(source)
end)

RegisterNetEvent('gangdomination:server:memberZone', function(zoneId)
    local source = source
    local gang = getGang(source)
    if not gang or not zoneExists(zoneId) then
        zoneId = nil
    end

    local current = memberZones[source]
    if current and current.gang == gang and current.zoneId == zoneId then
        return
    end

    if zoneId then
        memberZones[source] = { gang = gang, zoneId = zoneId }
    else
        memberZones[source] = nil
    end

    TriggerClientEvent('gangdomination:client:memberZone', -1, source, gang, zoneId)
end)

RegisterNetEvent('gangdomination:server:claimRecruit', function(netId, ownerGang)
    local source = source
    netId = tonumber(netId)
    if not netId then
        return
    end

    local gang = getGang(source)
    local citizenId = getCitizenId(source)
    if not gang or not citizenId or ownerGang ~= gang then
        TriggerClientEvent('gangdomination:client:claimRecruitResult', source, false, netId, nil, 'invalid')
        return
    end

    local existing = recruitClaims[netId]
    if existing and existing.citizenId ~= citizenId then
        TriggerClientEvent('gangdomination:client:claimRecruitResult', source, false, netId, existing, 'claimed')
        return
    end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity and entity ~= 0 then
        local entityState = Entity(entity).state
        local stateOwner = entityState.gdRecruitOwner
        if stateOwner and stateOwner ~= citizenId then
            TriggerClientEvent('gangdomination:client:claimRecruitResult', source, false, netId, nil, 'claimed')
            return
        end
    end

    local claim = {
        citizenId = citizenId,
        serverId = source,
        gang = gang,
        claimedAt = os.time()
    }

    recruitClaims[netId] = claim
    if entity and entity ~= 0 then
        local entityState = Entity(entity).state
        entityState:set('gdRecruitOwner', citizenId, true)
        entityState:set('gdRecruitOwnerServer', source, true)
        entityState:set('gdRecruitOwnerGang', gang, true)
    end

    TriggerClientEvent('gangdomination:client:recruitClaimState', -1, netId, claim)
    TriggerClientEvent('gangdomination:client:claimRecruitResult', source, true, netId, claim)
end)

RegisterNetEvent('gangdomination:server:releaseRecruit', function(netId)
    local source = source
    netId = tonumber(netId)
    if not netId then
        return
    end

    local citizenId = getCitizenId(source)
    local claim = recruitClaims[netId]
    if claim and (claim.citizenId == citizenId or claim.serverId == source) then
        clearRecruitClaim(netId)
    end
end)

RegisterNetEvent('gangdomination:server:npcKilled', function(zoneId, ownerGang)
    local source = source
    local playerGang = getGang(source)
    if not playerGang or not zoneExists(zoneId) or attacks[zoneId] then
        return
    end

    local currentOwner = zones[zoneId]
    if not currentOwner or currentOwner == playerGang or currentOwner ~= ownerGang then
        return
    end

    killProgress[zoneId] = killProgress[zoneId] or {}
    killProgress[zoneId][playerGang] = (killProgress[zoneId][playerGang] or 0) + 1

    local count = killProgress[zoneId][playerGang]
    TriggerClientEvent('gangdomination:client:killProgress', -1, zoneId, playerGang, currentOwner, count, Config.RequiredNpcKills)
    logDebug(('zone %s kill progress %s/%s by %s'):format(zoneId, count, Config.RequiredNpcKills, playerGang))

    if count >= Config.RequiredNpcKills then
        startAttack(zoneId, playerGang, source)
    end
end)

RegisterNetEvent('gangdomination:server:waveNpcKilled', function(zoneId)
    local source = source
    local attack = attacks[zoneId]
    if not attack or attack.host ~= source then
        return
    end

    attack.waveKills = attack.waveKills + 1
    local required = Config.Waves.pedsPerWave[attack.wave] or Config.Waves.pedsPerWave[#Config.Waves.pedsPerWave]

    if attack.waveKills < required then
        TriggerClientEvent('gangdomination:client:waveProgress', -1, zoneId, attack.attacker, attack.defender, attack.wave, attack.waveKills, required)
        return
    end

    if attack.wave >= Config.RequiredWaves then
        finishAttack(zoneId, attack.attacker)
        return
    end

    attack.wave = attack.wave + 1
    attack.waveKills = 0
    TriggerClientEvent('gangdomination:client:nextWaveAnnounced', -1, attack)
    TriggerClientEvent('gangdomination:client:nextWave', attack.host, attack)
    broadcastState()
end)

RegisterNetEvent('gangdomination:server:waveSpawned', function(zoneId, wave, pedNetIds, vehicleNetIds)
    local source = source
    local attack = attacks[zoneId]
    if not attack or attack.host ~= source or attack.wave ~= wave then
        return
    end

    pedNetIds = sanitizedNetIds(pedNetIds, 64)
    vehicleNetIds = sanitizedNetIds(vehicleNetIds, 24)

    TriggerClientEvent('gangdomination:client:waveEntities', -1, attack, pedNetIds, vehicleNetIds)
end)

RegisterNetEvent('gangdomination:server:failAttack', function(zoneId, reason)
    local source = source
    local attack = attacks[zoneId]
    if attack and attack.host == source then
        failAttack(zoneId, reason)
    end
end)

RegisterNetEvent('gangdomination:server:attackPresence', function(zoneId, aliveInZone)
    local source = source
    local attack = attacks[zoneId]
    if not attack then
        return
    end

    local gang = getGang(source)
    if gang ~= attack.attacker then
        return
    end

    if aliveInZone and not isPlayerDown(source) then
        attack.lastAliveAttackerAt = os.time()
        TriggerClientEvent('gangdomination:client:attackAbandonTimer', -1, zoneId, nil, attack.attacker)
    end
end)

RegisterNetEvent('gangdomination:server:transferHost', function(zoneId, newHost)
    local source = source
    local attack = attacks[zoneId]
    if not attack or attack.host ~= source or type(newHost) ~= 'number' then
        return
    end

    attack.host = newHost
    TriggerClientEvent('gangdomination:client:hostAssigned', newHost, attack)
    broadcastState()
end)

CreateThread(function()
    loadOwners()
    Wait(1000)
    broadcastState()

    while true do
        Wait(1000)
        local now = os.time()
        for zoneId, attack in pairs(attacks) do
            if now - attack.startedAt > (Config.AttackTimeoutMinutes * 60) then
                failAttack(zoneId, 'timeout')
            else
                local elapsedNoAttacker = now - (attack.lastAliveAttackerAt or attack.startedAt)
                local remaining = Config.AttackNoAttackerSeconds - elapsedNoAttacker
                if remaining <= 0 then
                    failAttack(zoneId, 'no_attackers_alive')
                elseif elapsedNoAttacker > 3 then
                    TriggerClientEvent('gangdomination:client:attackAbandonTimer', -1, zoneId, remaining, attack.attacker)
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local source = source
    if memberZones[source] then
        memberZones[source] = nil
        TriggerClientEvent('gangdomination:client:memberZone', -1, source, nil, nil)
    end

    for netId, claim in pairs(recruitClaims) do
        if claim.serverId == source then
            clearRecruitClaim(netId)
        end
    end

    for zoneId, attack in pairs(attacks) do
        if attack.host == source then
            failAttack(zoneId, 'host_left')
        end
    end
end)
