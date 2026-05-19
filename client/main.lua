local state = { zones = {}, attacks = {} }
local myGang = nil
local zoneBlips = {}
local zoneBlipColors = {}
local attackAbandonTimers = {}
local ambientPeds = {}
local ambientZoneTargets = {}
local recruitedPeds = {}
local wavePeds = {}
local waveVehicles = {}
local pedBlips = {}
local reportedDead = {}
local pedMeta = {}
local aggroedZones = {}
local myGangBoss = false
local lastBodyguardPlayerVehicle = 0
local medicalDead = false
local medicalDeathType = 'none'
local bodyguardRelationship = 'GD_BODYGUARD'
local recruitNearest
local releaseRecruits
local makeNpcsForgetPlayer

local function setMedicalDeathState(isDead, deathType)
    local wasDead = medicalDead
    medicalDead = isDead == true
    medicalDeathType = deathType or 'none'

    if medicalDead and not wasDead then
        makeNpcsForgetPlayer()
    end
end

local function refreshMedicalDeathState()
    local stateDeathType = LocalPlayer.state.deathType
    local isDead = LocalPlayer.state.isDead == true
        or LocalPlayer.state.dead == true
        or (stateDeathType ~= nil and stateDeathType ~= 'none')
    local deathType = stateDeathType or (isDead and 'death' or 'none')

    if GetResourceState('p_ambulancejob') == 'started' then
        local ok, info = pcall(function()
            return exports['p_ambulancejob']:getDeathInfo()
        end)

        if ok and type(info) == 'table' then
            isDead = info.isDead == true or (info.stage ~= nil and info.stage ~= 'none')
            deathType = info.stage or deathType
        end
    end

    setMedicalDeathState(isDead, deathType)
end

local function notify(message)
    if lib and lib.notify then
        lib.notify({
            title = 'Territorios',
            description = message,
            position = 'top',
            type = 'inform'
        })
        return
    end

    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(message)
    EndTextCommandThefeedPostTicker(false, false)
end

local function drawTopCenterText(text)
    SetTextFont(4)
    SetTextScale(0.46, 0.46)
    SetTextColour(255, 255, 255, 235)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.5, 0.055)
end

local function debugLog(...)
    if Config.Debug then
        print('[gangdomination]', ...)
    end
end

local function getZoneConfig(zoneId)
    for _, zone in ipairs(Config.Zones) do
        if zone.id == zoneId then
            return zone
        end
    end
    return nil
end

local function getZoneOwner(zoneId)
    return state.zones[zoneId] or (getZoneConfig(zoneId) and getZoneConfig(zoneId).owner)
end

local function loadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then
        return nil
    end

    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do
        Wait(0)
    end

    if not HasModelLoaded(hash) then
        return nil
    end

    return hash
end

local refreshBodyguardRelationships

local function setupRelationships()
    AddRelationshipGroup(bodyguardRelationship)
    SetRelationshipBetweenGroups(0, joaat(bodyguardRelationship), joaat(Config.Relationships.civilianGang))
    SetRelationshipBetweenGroups(0, joaat(Config.Relationships.civilianGang), joaat(bodyguardRelationship))
    SetRelationshipBetweenGroups(0, joaat(bodyguardRelationship), joaat(bodyguardRelationship))

    for gangName, gang in pairs(Config.Gangs) do
        local rel = joaat(gang.relationship)
        AddRelationshipGroup(gang.relationship)
        SetRelationshipBetweenGroups(0, rel, rel)
        SetRelationshipBetweenGroups(3, rel, joaat(Config.Relationships.civilianGang))
        SetRelationshipBetweenGroups(3, joaat(Config.Relationships.civilianGang), rel)
        SetRelationshipBetweenGroups(0, joaat(bodyguardRelationship), rel)
        SetRelationshipBetweenGroups(0, rel, joaat(bodyguardRelationship))

        for otherName, otherGang in pairs(Config.Gangs) do
            if otherName ~= gangName then
                SetRelationshipBetweenGroups(5, rel, joaat(otherGang.relationship))
                SetRelationshipBetweenGroups(5, joaat(otherGang.relationship), rel)
            end
        end
    end

    refreshBodyguardRelationships()
end

local function setGangPlayerHostility(gangName, hostile)
    local gang = Config.Gangs[gangName]
    if not gang then
        return
    end

    local relation = hostile and 5 or 3
    local gangRel = joaat(gang.relationship)
    local playerRel = joaat(Config.Relationships.civilianGang)
    SetRelationshipBetweenGroups(relation, gangRel, playerRel)
    SetRelationshipBetweenGroups(relation, playerRel, gangRel)
end

refreshBodyguardRelationships = function()
    local bodyguardRel = joaat(bodyguardRelationship)
    local civilianRel = joaat(Config.Relationships.civilianGang)
    local playerRel = GetPedRelationshipGroupHash(PlayerPedId())

    SetRelationshipBetweenGroups(0, bodyguardRel, civilianRel)
    SetRelationshipBetweenGroups(0, civilianRel, bodyguardRel)
    SetRelationshipBetweenGroups(0, bodyguardRel, playerRel)
    SetRelationshipBetweenGroups(0, playerRel, bodyguardRel)
    SetRelationshipBetweenGroups(0, bodyguardRel, bodyguardRel)

    for gangName, gang in pairs(Config.Gangs) do
        local relation = myGang and gangName ~= myGang and 5 or 0
        local gangRel = joaat(gang.relationship)
        SetRelationshipBetweenGroups(relation, bodyguardRel, gangRel)
        SetRelationshipBetweenGroups(relation, gangRel, bodyguardRel)
    end
end

local function applyOutfit(ped, gangName, model)
    local gang = Config.Gangs[gangName]
    if not gang then
        return
    end

    local isFemale = model == 'mp_f_freemode_01' or GetEntityModel(ped) == joaat('mp_f_freemode_01')
    local outfit = isFemale and gang.outfits.female or gang.outfits.male
    if not outfit then
        return
    end

    for componentName, data in pairs(outfit.components or {}) do
        local componentId = type(componentName) == 'number' and componentName or Config.ClothingComponents[componentName]
        if componentId then
            SetPedComponentVariation(ped, componentId, data.drawable or 0, data.texture or 0, data.palette or 0)
        end
    end

    for propName, data in pairs(outfit.props or {}) do
        local propId = type(propName) == 'number' and propName or Config.ClothingProps[propName]
        if propId then
            if data.drawable and data.drawable >= 0 then
                SetPedPropIndex(ped, propId, data.drawable, data.texture or 0, true)
            else
                ClearPedProp(ped, propId)
            end
        end
    end
end

local function randomFrom(list, fallback)
    if type(list) ~= 'table' or #list == 0 then
        return fallback
    end

    return list[math.random(#list)]
end

local weaponVisualComponents = {
    WEAPON_PISTOL = { 'COMPONENT_PISTOL_VARMOD_LUXE' },
    WEAPON_COMBATPISTOL = { 'COMPONENT_COMBATPISTOL_VARMOD_LOWRIDER' },
    WEAPON_APPISTOL = { 'COMPONENT_APPISTOL_VARMOD_LUXE' },
    WEAPON_MICROSMG = { 'COMPONENT_MICROSMG_VARMOD_LUXE' },
    WEAPON_SMG = { 'COMPONENT_SMG_VARMOD_LUXE' },
    WEAPON_ASSAULTSMG = { 'COMPONENT_ASSAULTSMG_VARMOD_LOWRIDER' },
    WEAPON_SAWNOFFSHOTGUN = { 'COMPONENT_SAWNOFFSHOTGUN_VARMOD_LUXE' },
    WEAPON_PUMPSHOTGUN = { 'COMPONENT_PUMPSHOTGUN_VARMOD_LOWRIDER' },
    WEAPON_ASSAULTRIFLE = { 'COMPONENT_ASSAULTRIFLE_VARMOD_LUXE' },
    WEAPON_CARBINERIFLE = { 'COMPONENT_CARBINERIFLE_VARMOD_LUXE' },
    WEAPON_ADVANCEDRIFLE = { 'COMPONENT_ADVANCEDRIFLE_VARMOD_LUXE' }
}

local function resetWeaponVisuals(ped, weaponName, weaponHash)
    SetPedWeaponTintIndex(ped, weaponHash, 0)

    for _, component in ipairs(weaponVisualComponents[weaponName] or {}) do
        local componentHash = joaat(component)
        if HasPedGotWeaponComponent(ped, weaponHash, componentHash) then
            RemoveWeaponComponentFromPed(ped, weaponHash, componentHash)
        end
    end
end

local function armPed(ped, weapon)
    local weaponName = weapon or 'WEAPON_PISTOL'
    local weaponHash = joaat(weaponName)
    local meta = pedMeta[ped] or {}
    pedMeta[ped] = meta

    if HasPedGotWeapon(ped, weaponHash, false) then
        RemoveWeaponFromPed(ped, weaponHash)
    end

    GiveWeaponToPed(ped, weaponHash, 9999, false, true)
    SetCurrentPedWeapon(ped, weaponHash, true)
    resetWeaponVisuals(ped, weaponName, weaponHash)
    SetPedAccuracy(ped, Config.CombatAI.accuracy or 38)
    SetPedCombatAbility(ped, 2)
    SetPedCombatMovement(ped, 2)
    SetPedCombatRange(ped, 2)
    SetPedFleeAttributes(ped, 0, false)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedAmmo(ped, weaponHash, 9999)
    SetPedInfiniteAmmo(ped, true, weaponHash)

    meta.combatWeaponHash = weaponHash
    meta.combatWeaponName = weaponName
    meta.weaponVisualsCleaned = true
end

local function combatWeaponsForPed(ped)
    local meta = pedMeta[ped] or {}

    if meta.status == 'recruited' then
        return Config.Bodyguard.weapons, 'WEAPON_PISTOL'
    end

    if meta.status == 'wave' then
        return Config.Waves.weapons, 'WEAPON_PISTOL'
    end

    return Config.Spawn.ambientWeapons or Config.Spawn.civilianRetaliationWeapons, 'WEAPON_PISTOL'
end

local function ensureCombatWeapon(ped)
    local meta = pedMeta[ped] or {}
    pedMeta[ped] = meta

    local currentWeapon = GetSelectedPedWeapon(ped)
    if currentWeapon and currentWeapon ~= joaat('WEAPON_UNARMED') and HasPedGotWeapon(ped, currentWeapon, false) then
        meta.combatWeaponHash = currentWeapon
        SetPedAmmo(ped, currentWeapon, 9999)
        SetPedInfiniteAmmo(ped, true, currentWeapon)
        return
    end

    if meta.combatWeaponHash and HasPedGotWeapon(ped, meta.combatWeaponHash, false) then
        SetCurrentPedWeapon(ped, meta.combatWeaponHash, true)
        SetPedAmmo(ped, meta.combatWeaponHash, 9999)
        SetPedInfiniteAmmo(ped, true, meta.combatWeaponHash)
        return
    end

    local weapons, fallback = combatWeaponsForPed(ped)
    armPed(ped, randomFrom(weapons, fallback))
end

local function sameCombatSide(ped, otherPed)
    if ped == otherPed then
        return true
    end

    local meta = pedMeta[ped]
    local otherMeta = pedMeta[otherPed]
    if not meta or not otherMeta then
        return false
    end

    if meta.status == 'recruited' and otherMeta.status == 'recruited' then
        return true
    end

    if meta.status == 'recruited' then
        return otherMeta.owner == myGang
    end

    if otherMeta.status == 'recruited' then
        return meta.owner == myGang
    end

    return meta.owner ~= nil and meta.owner == otherMeta.owner
end

local function countCombatAlliesNear(ped, coords, radius)
    local count = 0

    local function scanList(list)
        for _, otherPed in ipairs(list or {}) do
            if otherPed ~= ped
                and DoesEntityExist(otherPed)
                and not IsPedDeadOrDying(otherPed, true)
                and sameCombatSide(ped, otherPed)
                and #(coords - GetEntityCoords(otherPed)) <= radius then
                count = count + 1
            end
        end
    end

    for _, list in pairs(ambientPeds) do
        scanList(list)
    end
    scanList(recruitedPeds)
    scanList(wavePeds)

    return count
end

local function countCombatEnemiesNear(ped, coords, radius)
    local count = 0

    local function scanList(list)
        for _, otherPed in ipairs(list or {}) do
            if otherPed ~= ped
                and DoesEntityExist(otherPed)
                and not IsPedDeadOrDying(otherPed, true)
                and not sameCombatSide(ped, otherPed)
                and #(coords - GetEntityCoords(otherPed)) <= radius then
                count = count + 1
            end
        end
    end

    for _, list in pairs(ambientPeds) do
        scanList(list)
    end
    scanList(recruitedPeds)
    scanList(wavePeds)

    return count
end

local function configureCombatBase(ped, distance)
    SetBlockingOfNonTemporaryEvents(ped, false)
    SetPedAsEnemy(ped, true)
    SetPedAlertness(ped, 3)
    SetPedKeepTask(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAbility(ped, 2)
    SetPedCombatMovement(ped, 2)
    SetPedCombatRange(ped, distance <= (Config.CombatAI.closeRange or 18.0) and 1 or 2)
    SetPedCanPeekInCover(ped, true)
    SetPedPathCanUseClimbovers(ped, true)
    SetPedPathCanUseLadders(ped, true)
    SetPedCombatAttributes(ped, 0, true)
    SetPedCombatAttributes(ped, 1, true)
    SetPedCombatAttributes(ped, 5, true)
    SetPedCombatAttributes(ped, 12, true)
    SetPedCombatAttributes(ped, 17, true)
    SetPedCombatAttributes(ped, 20, true)
    SetPedCombatAttributes(ped, 21, true)
    SetPedCombatAttributes(ped, 24, true)
    SetPedCombatAttributes(ped, 46, true)
    SetPedConfigFlag(ped, 281, true)
end

local function runCombatTactics(ped, target, meta, distance, now)
    if meta.nextTacticalAt and now < meta.nextTacticalAt then
        return false
    end

    meta.nextTacticalAt = now + (Config.CombatAI.tacticalTickMs or 1600) + math.random(0, 650)

    local coords = GetEntityCoords(ped)
    local maxHealth = GetEntityMaxHealth(ped)
    if maxHealth <= 0 then
        maxHealth = 200
    end
    local healthRatio = GetEntityHealth(ped) / maxHealth
    local allies = countCombatAlliesNear(ped, coords, Config.CombatAI.allyRadius or 22.0)
    local clusteredAllies = countCombatAlliesNear(ped, coords, Config.CombatAI.clusterRadius or 4.0)
    local enemies = countCombatEnemiesNear(ped, coords, Config.CombatAI.allyRadius or 22.0)
    local pressured = healthRatio <= (Config.CombatAI.coverHealthRatio or 0.45)
        or HasEntityBeenDamagedByEntity(ped, target, true)
        or (enemies > allies + 1 and distance <= (Config.CombatAI.midRange or 42.0))

    if pressured then
        SetPedCombatMovement(ped, 1)
        SetPedCombatRange(ped, 2)
        if not meta.nextCoverAt or now >= meta.nextCoverAt then
            meta.nextCoverAt = now + (Config.CombatAI.coverDurationMs or 2600) + 1200
            ClearPedSecondaryTask(ped)
            TaskSeekCoverFromPed(ped, target, Config.CombatAI.coverDurationMs or 2600, false)
            ClearEntityLastDamageEntity(ped)
            return true
        end
    elseif clusteredAllies >= 2 then
        SetPedCombatMovement(ped, 2)
        SetPedCombatRange(ped, 2)
    elseif allies >= (Config.CombatAI.pressureAdvantage or 2) and distance <= (Config.CombatAI.midRange or 42.0) then
        SetPedCombatMovement(ped, 2)
        SetPedCombatRange(ped, 1)
    elseif distance > (Config.CombatAI.midRange or 42.0) then
        SetPedCombatMovement(ped, 2)
        SetPedCombatRange(ped, 2)
    elseif healthRatio <= (Config.CombatAI.defensiveHealthRatio or 0.65) then
        SetPedCombatMovement(ped, 1)
        SetPedCombatRange(ped, 2)
    else
        SetPedCombatMovement(ped, 2)
        SetPedCombatRange(ped, distance <= (Config.CombatAI.closeRange or 18.0) and 1 or 2)
    end

    return false
end

local function forceCombatPed(ped, target)
    local meta = pedMeta[ped] or {}
    pedMeta[ped] = meta
    if meta.status == 'recruited' and target == PlayerPedId() then
        ClearPedTasks(ped)
        ClearEntityLastDamageEntity(ped)
        ClearEntityLastDamageEntity(target)
        SetPedAsEnemy(ped, false)
        SetPedRelationshipGroupHash(ped, joaat(bodyguardRelationship))
        return
    end

    local now = GetGameTimer()
    local alreadyFighting = IsPedInCombat(ped, target)
    local sameTarget = meta.combatTarget == target and meta.combatUntil and meta.combatUntil > now
    local distance = #(GetEntityCoords(ped) - GetEntityCoords(target))

    if distance > (Config.CombatAI.maxDistance or 120.0) then
        return
    end

    ensureCombatWeapon(ped)
    configureCombatBase(ped, distance)
    local tacticalTaskStarted = runCombatTactics(ped, target, meta, distance, now)

    if tacticalTaskStarted then
        meta.combatTarget = target
        meta.combatUntil = now + (Config.CombatAI.repathMs or 5000)
        return
    end

    if sameTarget and alreadyFighting then
        return
    end

    if meta.combatTarget ~= target then
        ClearPedSecondaryTask(ped)
    end

    meta.combatTarget = target
    meta.combatUntil = now + (Config.CombatAI.repathMs or 5000)
    TaskCombatPed(ped, target, 0, 16)
end

local function randomFloat(min, max)
    return min + (math.random() * (max - min))
end

local function randomOverlay(ped, overlayId, styles, chance, colorType)
    if math.random(100) > chance then
        SetPedHeadOverlay(ped, overlayId, 255, 0.0)
        return
    end

    local style = randomFrom(styles, 0)
    local opacity = randomFloat(0.35, 0.85)
    SetPedHeadOverlay(ped, overlayId, style, opacity)
    if colorType then
        local color = randomFrom(Config.Appearance.hairColors, 0)
        SetPedHeadOverlayColor(ped, overlayId, colorType, color, color)
    end
end

local function applyFreemodeAppearance(ped, model)
    if not Config.Appearance.enabled then
        return
    end

    local isFemale = model == 'mp_f_freemode_01' or GetEntityModel(ped) == joaat('mp_f_freemode_01')
    local parent1 = randomFrom(Config.Appearance.faceParents, 0)
    local parent2 = randomFrom(Config.Appearance.faceParents, 21)
    local skinMin = Config.Appearance.skinToneRange[1] or 0
    local skinMax = Config.Appearance.skinToneRange[2] or 11
    local skin1 = math.random(skinMin, skinMax)
    local skin2 = math.random(skinMin, skinMax)
    local shapeMix = randomFloat(0.25, 0.75)
    local skinMix = randomFloat(0.15, 0.85)

    SetPedHeadBlendData(ped, parent1, parent2, 0, skin1, skin2, 0, shapeMix, skinMix, 0.0, false)

    local hair = isFemale and randomFrom(Config.Appearance.femaleHair, 0) or randomFrom(Config.Appearance.maleHair, 0)
    SetPedComponentVariation(ped, 2, hair, 0, 0)

    local hairColor = randomFrom(Config.Appearance.hairColors, 0)
    local highlightColor = randomFrom(Config.Appearance.hairColors, hairColor)
    SetPedHairColor(ped, hairColor, highlightColor)
    SetPedEyeColor(ped, randomFrom(Config.Appearance.eyeColors, 0))

    for feature = 0, 19 do
        SetPedFaceFeature(ped, feature, randomFloat(-0.65, 0.65))
    end

    if isFemale then
        SetPedHeadOverlay(ped, 1, 255, 0.0)
        randomOverlay(ped, 0, { 0, 1, 2, 3, 4, 5, 7, 9 }, Config.Appearance.blemishChance, nil)
        randomOverlay(ped, 6, { 0, 1, 2, 3, 4, 5, 6, 7 }, Config.Appearance.complexionChance, nil)
        randomOverlay(ped, 4, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, Config.Appearance.makeupChance, 2)
        randomOverlay(ped, 8, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, Config.Appearance.lipstickChance, 2)
    else
        randomOverlay(ped, 1, Config.Appearance.beardStyles, Config.Appearance.beardChance, 1)
        randomOverlay(ped, 0, { 0, 1, 2, 3, 4, 5, 7, 9 }, Config.Appearance.blemishChance, nil)
        randomOverlay(ped, 3, { 0, 1, 2, 3, 4, 5 }, Config.Appearance.ageingChance, nil)
        randomOverlay(ped, 6, { 0, 1, 2, 3, 4, 5, 6, 7 }, Config.Appearance.complexionChance, nil)
    end
end

local function configureGangPed(ped, gangName, model, ambient)
    local gang = Config.Gangs[gangName]
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, ambient)
    SetPedRelationshipGroupHash(ped, joaat(gang.relationship))
    SetPedCanSwitchWeapon(ped, true)
    SetPedSeeingRange(ped, 85.0)
    SetPedHearingRange(ped, 85.0)
    applyFreemodeAppearance(ped, model)
    applyOutfit(ped, gangName, model)
    RemoveAllPedWeapons(ped, true)
end

local function randomPointAround(center, minDistance, maxDistance)
    local angle = math.random() * math.pi * 2.0
    local distance = minDistance + (math.random() * (maxDistance - minDistance))
    local x = center.x + math.cos(angle) * distance
    local y = center.y + math.sin(angle) * distance
    local found, groundZ = GetGroundZFor_3dCoord(x, y, center.z + 80.0, false)
    return vector3(x, y, found and groundZ or center.z)
end

local function closestRoadDistance(coords)
    local found, roadCoords = GetClosestVehicleNode(coords.x, coords.y, coords.z, 1, 3.0, 0)
    if not found then
        return 999.0
    end

    return #(coords - roadCoords)
end

local function resolveGroundPoint(coords, zone)
    local found, groundZ = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 80.0, false)
    if not found then
        return nil
    end

    if math.abs(groundZ - zone.coords.z) > (Config.Spawn.maxSpawnHeightDelta or 7.5) then
        return nil
    end

    local groundCoords = vector3(coords.x, coords.y, groundZ)
    if closestRoadDistance(groundCoords) < (Config.Spawn.minDistanceFromRoad or 4.0) then
        return nil
    end

    return groundCoords
end

local function ambientTargetForZone(zone)
    local cached = ambientZoneTargets[zone.id]
    if cached then
        return cached
    end

    local minPeds = Config.Spawn.ambientMinPerZone or 4
    local maxPeds = Config.Spawn.ambientMaxPerZone or 12
    local per100m = Config.Spawn.ambientPedsPer100m or 5
    local radius = zone.radius or 120.0
    local base = math.floor(((radius / 100.0) * per100m) + 0.5)
    local target = math.max(minPeds, math.min(maxPeds, base + math.random(-1, 2)))

    ambientZoneTargets[zone.id] = target
    return target
end

local function isAmbientSpawnHidden(coords)
    if Config.Spawn.ambientAvoidVisibleSpawn == false then
        return true
    end

    return not IsSphereVisible(coords.x, coords.y, coords.z, Config.Spawn.ambientVisibleCheckRadius or 9.0)
end

local function ambientPointAround(zone, minDistance, maxDistance)
    for _ = 1, Config.Spawn.ambientSpawnAttempts or 18 do
        local raw = randomPointAround(zone.coords, minDistance, maxDistance)
        local nodeFound, nodeCoords = GetSafeCoordForPed(raw.x, raw.y, raw.z, true, 16)
        local coords = nodeFound and nodeCoords or raw
        local resolved = resolveGroundPoint(coords, zone)
        if resolved and isAmbientSpawnHidden(resolved) then
            return resolved
        end
    end

    return nil
end

local function ambientGroupPointAround(zone, minDistance, maxDistance)
    for _ = 1, Config.Spawn.ambientSpawnAttempts or 18 do
        local center = ambientPointAround(zone, minDistance, maxDistance)
        if center then
            local valid = true
            local radius = Config.Spawn.sidewalkSearchRadius or 14.0
            for check = 1, 3 do
                local angle = (math.pi * 2.0 / 3) * check
                local point = resolveGroundPoint(vector3(center.x + math.cos(angle) * 1.8, center.y + math.sin(angle) * 1.8, center.z), zone)
                if not point or #(point - center) > radius or not isAmbientSpawnHidden(point) then
                    valid = false
                    break
                end
            end

            if valid then
                return center
            end
        end
    end

    return nil
end

local function createGangPed(gangName, coords, heading, ambient)
    local gang = Config.Gangs[gangName]
    if not gang then
        return nil
    end

    local model = gang.models[math.random(#gang.models)]
    local hash = loadModel(model)
    if not hash then
        return nil
    end

    local ped = CreatePed(4, hash, coords.x, coords.y, coords.z, heading or math.random(0, 359) + 0.0, true, true)
    configureGangPed(ped, gangName, model, ambient)
    SetModelAsNoLongerNeeded(hash)
    return ped
end

local function hasOxTarget()
    return Config.Target.enabled and GetResourceState('ox_target') == 'started'
end

local function removeTargetFromPed(ped)
    if hasOxTarget() and DoesEntityExist(ped) then
        exports.ox_target:removeLocalEntity(ped)
    end
end

local function removePedBlip(ped)
    local blip = pedBlips[ped]
    if blip and DoesBlipExist(blip) then
        RemoveBlip(blip)
    end
    pedBlips[ped] = nil
end

local function addEnemyBlip(ped)
    if pedBlips[ped] or not DoesEntityExist(ped) then
        return
    end

    local blip = AddBlipForEntity(ped)
    SetBlipSprite(blip, Config.Blips.enemySprite or 1)
    SetBlipColour(blip, Config.Blips.enemyColor or 1)
    SetBlipScale(blip, Config.Blips.enemyScale or 0.55)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Inimigo')
    EndTextCommandSetBlipName(blip)
    pedBlips[ped] = blip
end

local function setAmbientTarget(ped)
    if not hasOxTarget() then
        return
    end

    exports.ox_target:addLocalEntity(ped, {
        {
            name = 'gangdomination_recruit',
            icon = Config.Target.recruitIcon,
            label = 'Recrutar',
            distance = Config.Target.distance,
            canInteract = function(entity)
                local meta = pedMeta[entity]
                return myGang ~= nil
                    and meta ~= nil
                    and meta.owner == myGang
                    and meta.status == 'ambient'
                    and not IsPedDeadOrDying(entity, true)
                    and #recruitedPeds < Config.RecruitLimit
            end,
            onSelect = function(data)
                if recruitNearest then
                    recruitNearest(data.entity)
                end
            end
        }
    })
end

local function setRecruitedTarget(ped)
    if not hasOxTarget() then
        return
    end

    exports.ox_target:addLocalEntity(ped, {
        {
            name = 'gangdomination_release',
            icon = Config.Target.releaseIcon,
            label = 'Dispensar grupo',
            distance = Config.Target.distance,
            canInteract = function(entity)
                local meta = pedMeta[entity]
                return myGang ~= nil
                    and meta ~= nil
                    and meta.owner == myGang
                    and meta.status == 'recruited'
                    and not IsPedDeadOrDying(entity, true)
            end,
            onSelect = function()
                if releaseRecruits then
                    releaseRecruits()
                end
            end
        }
    })
end

local function setBlipAttackVisual(blip, attack)
    SetBlipFlashes(blip, false)
end

local function createTerritoryBlip(zone, color)
    if Config.Blips.territoryStyle == 'radius' then
        local radiusBlip = AddBlipForRadius(zone.coords.x, zone.coords.y, zone.coords.z, zone.radius)
        SetBlipAlpha(radiusBlip, Config.Blips.territoryAlpha or 92)
        SetBlipColour(radiusBlip, color)
        return radiusBlip
    end

    local area = zone.area or {}
    local width = area.width or ((zone.radius or 120.0) * 2.0) or Config.Blips.territoryAreaWidth
    local height = area.height or ((zone.radius or 120.0) * 2.0) or Config.Blips.territoryAreaHeight
    local areaBlip = AddBlipForArea(zone.coords.x, zone.coords.y, zone.coords.z, width, height)
    SetBlipRotation(areaBlip, math.floor(area.heading or 0.0))
    SetBlipAlpha(areaBlip, Config.Blips.territoryAlpha or 92)
    SetBlipColour(areaBlip, color)
    return areaBlip
end

local function rebuildBlips()
    for _, blip in pairs(zoneBlips) do
        RemoveBlip(blip)
    end
    zoneBlips = {}
    zoneBlipColors = {}

    for _, zone in ipairs(Config.Zones) do
        local owner = getZoneOwner(zone.id)
        local gang = Config.Gangs[owner]
        local ownerColor = gang and gang.color or 0
        local blip = createTerritoryBlip(zone, ownerColor)
        zoneBlips[zone.id] = blip
        zoneBlipColors[zone.id] = ownerColor
        setBlipAttackVisual(blip, state.attacks[zone.id])

        local centerBlip = AddBlipForCoord(zone.coords.x, zone.coords.y, zone.coords.z)
        SetBlipSprite(centerBlip, gang and gang.blipSprite or 84)
        SetBlipScale(centerBlip, 0.65)
        SetBlipColour(centerBlip, ownerColor)
        SetBlipAsShortRange(centerBlip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(zone.label)
        EndTextCommandSetBlipName(centerBlip)
        zoneBlips[zone.id .. ':center'] = centerBlip
        zoneBlipColors[zone.id .. ':center'] = ownerColor
    end
end

local function cleanupPedList(list)
    for i = #list, 1, -1 do
        local ped = list[i]
        if not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then
            table.remove(list, i)
        end
    end
end

local function cleanupAmbientZone(zoneId)
    local list = ambientPeds[zoneId]
    if not list then
        return
    end

    for _, ped in ipairs(list) do
        if DoesEntityExist(ped) then
            removeTargetFromPed(ped)
            removePedBlip(ped)
            pedMeta[ped] = nil
            DeleteEntity(ped)
        end
    end
    ambientPeds[zoneId] = nil
    ambientZoneTargets[zoneId] = nil
end

local function addAmbientPed(zoneId, owner, ped)
    ambientPeds[zoneId][#ambientPeds[zoneId] + 1] = ped
    pedMeta[ped] = { zoneId = zoneId, owner = owner, status = 'ambient' }
    reportedDead[ped] = { zoneId = zoneId, owner = owner, type = 'ambient' }
    setAmbientTarget(ped)
end

local function spawnAmbientGroup(zone, owner, remaining)
    local configuredSizes = Config.Spawn.conversationGroupSizes or { Config.Spawn.conversationGroupSize or 4 }
    local groupSize = math.min(randomFrom(configuredSizes, 4), remaining)
    local center = ambientGroupPointAround(zone, Config.Spawn.ambientMinDistanceFromPlayer, zone.radius * 0.75)
    if not center then
        return false
    end

    local groupPeds = {}

    for i = 1, groupSize do
        local angle = (math.pi * 2.0 / groupSize) * i
        local coords = resolveGroundPoint(vector3(center.x + math.cos(angle) * 1.8, center.y + math.sin(angle) * 1.8, center.z), zone)
        if not coords then
            coords = center
        end
        local heading = GetHeadingFromVector_2d(center.x - coords.x, center.y - coords.y)
        local ped = createGangPed(owner, coords, heading, true)
        if ped then
            addAmbientPed(zone.id, owner, ped)
            groupPeds[#groupPeds + 1] = ped
        end
        Wait(50)
    end

    for _, ped in ipairs(groupPeds) do
        if DoesEntityExist(ped) then
            local scenario = randomFrom(Config.Spawn.conversationScenarios, 'WORLD_HUMAN_HANG_OUT_STREET')
            TaskStartScenarioInPlace(ped, scenario, 0, true)
        end
    end

    return #groupPeds > 0
end

local function spawnAmbientWalker(zone, owner)
    local coords = ambientPointAround(zone, Config.Spawn.ambientMinDistanceFromPlayer, zone.radius * 0.85)
    if not coords then
        return false
    end

    local ped = createGangPed(owner, coords, nil, true)
    if not ped then
        return false
    end

    TaskWanderStandard(ped, 10.0, 10)
    addAmbientPed(zone.id, owner, ped)
    return true
end

local function spawnAmbientForZone(zone)
    local owner = getZoneOwner(zone.id)
    if not owner then
        cleanupAmbientZone(zone.id)
        return
    end

    local playerCoords = GetEntityCoords(PlayerPedId())
    local distance = #(playerCoords - zone.coords)
    if distance > (Config.Spawn.ambientDespawnDistance or Config.Spawn.ambientSpawnDistance) then
        cleanupAmbientZone(zone.id)
        return
    end

    ambientPeds[zone.id] = ambientPeds[zone.id] or {}
    cleanupPedList(ambientPeds[zone.id])

    if distance > Config.Spawn.ambientSpawnDistance then
        return
    end

    if state.attacks[zone.id] then
        return
    end

    local targetCount = ambientTargetForZone(zone)
    local spawnedThisTick = 0
    local spawnBatch = Config.Spawn.ambientSpawnBatch or 3

    while #ambientPeds[zone.id] < targetCount and spawnedThisTick < spawnBatch do
        local beforeCount = #ambientPeds[zone.id]
        local remaining = targetCount - beforeCount
        if remaining >= 2 and math.random(100) <= (Config.Spawn.conversationGroupChance or 70) then
            if not spawnAmbientGroup(zone, owner, remaining) then
                return
            end
        else
            if not spawnAmbientWalker(zone, owner) then
                return
            end
        end
        spawnedThisTick = spawnedThisTick + (#ambientPeds[zone.id] - beforeCount)
        Wait(60)
    end
end

local function isPlayerInZone(zone)
    return #(GetEntityCoords(PlayerPedId()) - zone.coords) <= zone.radius
end

local function isPlayerDown()
    return medicalDead == true
        or LocalPlayer.state.isDead == true
        or LocalPlayer.state.dead == true
        or (LocalPlayer.state.deathType ~= nil and LocalPlayer.state.deathType ~= 'none')
        or IsEntityDead(PlayerPedId())
        or IsPedDeadOrDying(PlayerPedId(), true)
end

local function nearestRecruitablePed()
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local bestPed = nil
    local bestDistance = 4.0

    for zoneId, list in pairs(ambientPeds) do
        local owner = getZoneOwner(zoneId)
        if owner == myGang then
            for _, ped in ipairs(list) do
                if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
                    local distance = #(playerCoords - GetEntityCoords(ped))
                    if distance < bestDistance then
                        bestPed = ped
                        bestDistance = distance
                    end
                end
            end
        end
    end

    return bestPed
end

local function isRecruitablePed(ped)
    local meta = pedMeta[ped]
    return meta
        and meta.owner == myGang
        and meta.status == 'ambient'
        and DoesEntityExist(ped)
        and not IsPedDeadOrDying(ped, true)
end

local function makePedFollowPlayer(ped)
    local meta = pedMeta[ped] or {}
    pedMeta[ped] = meta
    local group = GetPlayerGroup(PlayerId())

    SetBlockingOfNonTemporaryEvents(ped, false)
    SetPedCanRagdoll(ped, true)
    SetPedCanBeTargetted(ped, false)
    SetPedCanBeTargettedByPlayer(ped, PlayerId(), false)
    SetCanAttackFriendly(ped, false, false)
    SetPedRelationshipGroupHash(ped, joaat(bodyguardRelationship))
    SetPedAsEnemy(ped, false)
    SetPedKeepTask(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 0, true)
    SetPedCombatAttributes(ped, 5, true)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCombatAbility(ped, 2)
    SetPedCombatMovement(ped, 2)
    SetPedCombatRange(ped, 2)
    SetPedAsGroupMember(ped, group)
    SetPedNeverLeavesGroup(ped, true)
    SetPedCanTeleportToGroupLeader(ped, group, true)
    SetGroupSeparationRange(group, Config.Bodyguard.groupSeparationRange or 35.0)
    SetGroupFormation(group, Config.Bodyguard.groupFormation or 0)
    SetGroupFormationSpacing(group, Config.Bodyguard.groupSpacing or 2.0, Config.Bodyguard.groupSpacing or 2.0, Config.Bodyguard.groupSpacing or 2.0)

    meta.nextFollowAt = 0
    meta.nextVehicleAt = 0
    meta.intent = 'native_group'
end

local function getFreePassengerSeat(vehicle, reservedSeats)
    if not DoesEntityExist(vehicle) then
        return nil
    end

    local seats = GetVehicleModelNumberOfSeats(GetEntityModel(vehicle))
    for seat = 0, seats - 2 do
        if IsVehicleSeatFree(vehicle, seat) and not (reservedSeats and reservedSeats[seat]) then
            return seat
        end
    end

    return nil
end

local function canBodyguardEnterVehicle(vehicle)
    if not DoesEntityExist(vehicle) then
        return false
    end

    if Config.Bodyguard.canEnterVehicle then
        local ok, result = pcall(Config.Bodyguard.canEnterVehicle, vehicle)
        if ok then
            return result == true
        end

        debugLog('bodyguard vehicle lock check failed', result)
    end

    local lockStatus = GetVehicleDoorLockStatus(vehicle)
    return Config.Bodyguard.allowLockedVehicles or lockStatus == 0 or lockStatus == 1
end

local function putBodyguardInVehicle(ped, vehicle, reservedSeats)
    if not DoesEntityExist(ped) or not DoesEntityExist(vehicle) then
        return false
    end

    if IsPedInAnyVehicle(ped, false) then
        return GetVehiclePedIsIn(ped, false) == vehicle
    end

    if not canBodyguardEnterVehicle(vehicle) then
        return false
    end

    local seat = getFreePassengerSeat(vehicle, reservedSeats)
    if seat == nil then
        return false
    end

    if reservedSeats then
        reservedSeats[seat] = ped
    end

    local meta = pedMeta[ped] or {}
    pedMeta[ped] = meta
    meta.vehicleState = 'entering'
    meta.vehicleEntity = vehicle
    meta.vehicleSeat = seat
    meta.leaveVehicleAt = nil

    ClearPedTasks(ped)

    if Config.Bodyguard.warpIntoVehicle then
        TaskWarpPedIntoVehicle(ped, vehicle, seat)
        meta.vehicleState = 'inside'
        meta.vehicleSeat = seat
        meta.vehicleEntity = vehicle
        meta.leaveVehicleAt = nil
        return true
    end

    TaskEnterVehicle(ped, vehicle, 8000, seat, 2.0, 1, 0)
    meta.enteringVehicleUntil = GetGameTimer() + (Config.Bodyguard.enterVehicleGraceMs or 900)
    meta.vehicleTaskStartedAt = GetGameTimer()
    return true
end

local function taskBodyguardLeaveVehicle(ped, meta, vehicle, now)
    if not DoesEntityExist(vehicle) then
        return
    end

    if meta.leaveVehicleAt and now < meta.leaveVehicleAt then
        return
    end

    meta.leaveVehicleAt = now + 500
    meta.vehicleState = 'leaving'
    meta.vehicleEntity = nil
    meta.vehicleSeat = nil
    meta.intent = 'leave_vehicle'
    TaskLeaveVehicle(ped, vehicle, 0)
end

local function normalizeBodyguardVehicleState(ped, meta, pedVehicle, playerVehicle, now)
    if pedVehicle ~= 0 then
        meta.vehicleState = 'inside'
        meta.vehicleEntity = pedVehicle
        meta.enteringVehicleUntil = nil
        return
    end

    if meta.vehicleState ~= 'entering' then
        return
    end

    if not meta.enteringVehicleUntil then
        meta.vehicleState = nil
        meta.vehicleEntity = nil
        meta.vehicleSeat = nil
        meta.vehicleTaskStartedAt = nil
        return
    end

    local graceExpired = meta.enteringVehicleUntil and now >= meta.enteringVehicleUntil
    local stuckExpired = meta.vehicleTaskStartedAt and now >= meta.vehicleTaskStartedAt + (Config.Bodyguard.clearStuckVehicleTaskMs or 3500)
    local wrongVehicle = playerVehicle ~= 0 and meta.vehicleEntity and meta.vehicleEntity ~= playerVehicle

    if graceExpired or stuckExpired or wrongVehicle then
        meta.vehicleState = nil
        meta.vehicleEntity = nil
        meta.vehicleSeat = nil
        meta.enteringVehicleUntil = nil
        meta.vehicleTaskStartedAt = nil
        ClearPedSecondaryTask(ped)
    end
end

local function reserveExistingVehicleSeats(vehicle, reservedSeats)
    if not DoesEntityExist(vehicle) then
        return
    end

    local seats = GetVehicleModelNumberOfSeats(GetEntityModel(vehicle))
    for seat = 0, seats - 2 do
        local occupant = GetPedInVehicleSeat(vehicle, seat)
        if occupant and occupant ~= 0 then
            reservedSeats[seat] = occupant
        end
    end
end

local function stopBodyguardFriendlyFire(ped)
    local playerPed = PlayerPedId()
    if not DoesEntityExist(ped) then
        return
    end

    SetPedRelationshipGroupHash(ped, joaat(bodyguardRelationship))
    SetPedAsEnemy(ped, false)
    SetCanAttackFriendly(ped, false, false)
    SetPedCanBeTargettedByPlayer(ped, PlayerId(), false)

    local pedVehicle = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or 0
    local playerVehicle = IsPedInAnyVehicle(playerPed, false) and GetVehiclePedIsIn(playerPed, false) or 0

    if IsPedInCombat(ped, playerPed)
        or HasEntityBeenDamagedByEntity(playerPed, ped, true)
        or HasEntityBeenDamagedByEntity(ped, playerPed, true) then
        if pedVehicle ~= 0 and pedVehicle == playerVehicle then
            ClearEntityLastDamageEntity(ped)
            ClearEntityLastDamageEntity(playerPed)
            return
        end

        ClearPedTasks(ped)
        ClearPedSecondaryTask(ped)
        ClearEntityLastDamageEntity(ped)
        ClearEntityLastDamageEntity(playerPed)
        local meta = pedMeta[ped] or {}
        pedMeta[ped] = meta
        makePedFollowPlayer(ped)
    end
end

local function nearestEnemyAmbientPed(coords, owner, ignoredPed, maxDistance)
    local bestPed = nil
    local bestDistance = maxDistance or (Config.Spawn.hostileRange or 70.0)

    for zoneId, list in pairs(ambientPeds) do
        local otherOwner = getZoneOwner(zoneId)
        if otherOwner and owner and otherOwner ~= owner then
            for _, ped in ipairs(list) do
                if ped ~= ignoredPed and DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
                    local distance = #(coords - GetEntityCoords(ped))
                    if distance < bestDistance then
                        bestPed = ped
                        bestDistance = distance
                    end
                end
            end
        end
    end

    return bestPed
end

local function commandBodyguards()
    local playerPed = PlayerPedId()
    local now = GetGameTimer()
    local playerInVehicle = IsPedInAnyVehicle(playerPed, false)
    local playerVehicle = playerInVehicle and GetVehiclePedIsIn(playerPed, false) or 0
    local vehicleChanged = playerVehicle ~= lastBodyguardPlayerVehicle
    local reservedVehicleSeats = {}
    lastBodyguardPlayerVehicle = playerVehicle

    if playerVehicle ~= 0 then
        reserveExistingVehicleSeats(playerVehicle, reservedVehicleSeats)
    end

    cleanupPedList(recruitedPeds)

    for _, ped in ipairs(recruitedPeds) do
        if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
            local meta = pedMeta[ped] or {}
            pedMeta[ped] = meta

            meta.status = 'recruited'
            meta.owner = myGang or meta.owner

            if vehicleChanged then
                meta.nextVehicleAt = 0
                meta.nextFollowAt = 0
                meta.leaveVehicleAt = 0
                meta.enteringVehicleUntil = nil
                meta.vehicleTaskStartedAt = nil
            end

            stopBodyguardFriendlyFire(ped)
            SetBlockingOfNonTemporaryEvents(ped, false)
            SetPedKeepTask(ped, true)
            SetPedRelationshipGroupHash(ped, joaat(bodyguardRelationship))
            SetPedAsEnemy(ped, false)
            SetPedAsGroupMember(ped, GetPlayerGroup(PlayerId()))
            SetPedNeverLeavesGroup(ped, true)

            local pedVehicle = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or 0
            normalizeBodyguardVehicleState(ped, meta, pedVehicle, playerVehicle, now)

            if playerVehicle ~= 0 and meta.vehicleState == 'entering' and meta.vehicleEntity == playerVehicle and meta.vehicleSeat ~= nil then
                reservedVehicleSeats[meta.vehicleSeat] = ped
            end

            if playerInVehicle and playerVehicle ~= 0 then
                if pedVehicle == playerVehicle then
                    meta.vehicleState = 'inside'
                    meta.vehicleEntity = playerVehicle
                    meta.enteringVehicleUntil = nil
                    meta.intent = 'vehicle_idle'
                    goto continue
                end

                if pedVehicle ~= 0 and pedVehicle ~= playerVehicle then
                    taskBodyguardLeaveVehicle(ped, meta, pedVehicle, now)
                    goto continue
                end

                local distance = #(GetEntityCoords(ped) - GetEntityCoords(playerPed))

                if meta.vehicleState == 'entering' and meta.vehicleEntity == playerVehicle and meta.enteringVehicleUntil and now < meta.enteringVehicleUntil then
                    meta.intent = 'enter_vehicle_wait'
                    goto continue
                end

                if distance >= (Config.Bodyguard.teleportDistance or 85.0) then
                    SetEntityCoords(ped, GetEntityCoords(playerPed).x + math.random(-2, 2), GetEntityCoords(playerPed).y + math.random(-2, 2), GetEntityCoords(playerPed).z, false, false, false, false)
                    distance = #(GetEntityCoords(ped) - GetEntityCoords(playerPed))
                    meta.nextVehicleAt = 0
                end

                if distance <= (Config.Bodyguard.enterVehicleDistance or 12.0)
                    and canBodyguardEnterVehicle(playerVehicle)
                    and (not meta.nextVehicleAt or now >= meta.nextVehicleAt) then
                    meta.nextVehicleAt = now + (Config.Bodyguard.vehicleEnterRetryMs or 2500)
                    if putBodyguardInVehicle(ped, playerVehicle, reservedVehicleSeats) then
                        meta.intent = 'enter_vehicle'
                        goto continue
                    end
                end

                meta.intent = 'native_group'
                goto continue
            end

            if pedVehicle ~= 0 then
                taskBodyguardLeaveVehicle(ped, meta, pedVehicle, now)
                goto continue
            end

            local distance = #(GetEntityCoords(ped) - GetEntityCoords(playerPed))
            if distance >= (Config.Bodyguard.teleportDistance or 85.0) then
                SetEntityCoords(ped, GetEntityCoords(playerPed).x + math.random(-2, 2), GetEntityCoords(playerPed).y + math.random(-2, 2), GetEntityCoords(playerPed).z, false, false, false, false)
                meta.nextFollowAt = 0
            end

            meta.intent = 'native_group'

            ::continue::
        end
    end
end

recruitNearest = function(targetPed)
    if not myGang then
        notify('Voce nao esta em uma gangue.')
        return
    end

    cleanupPedList(recruitedPeds)
    if #recruitedPeds >= Config.RecruitLimit then
        notify(('Limite de recrutamento atingido (%s NPCs).'):format(Config.RecruitLimit))
        return
    end

    local ped = targetPed
    if not isRecruitablePed(ped) then
        ped = nearestRecruitablePed()
    end

    if not ped then
        notify('Nenhum membro da sua gangue por perto.')
        return
    end

    for zoneId, list in pairs(ambientPeds) do
        for i = #list, 1, -1 do
            if list[i] == ped then
                table.remove(list, i)
            end
        end
    end

    recruitedPeds[#recruitedPeds + 1] = ped
    pedMeta[ped] = pedMeta[ped] or { owner = myGang }
    pedMeta[ped].status = 'recruited'
    reportedDead[ped] = nil
    removePedBlip(ped)
    ClearPedTasksImmediately(ped)
    ClearPedSecondaryTask(ped)
    ClearEntityLastDamageEntity(ped)
    ClearEntityLastDamageEntity(PlayerPedId())
    SetPedRelationshipGroupHash(ped, joaat(bodyguardRelationship))
    SetPedAsEnemy(ped, false)
    SetCanAttackFriendly(ped, false, false)
    SetPedCanBeTargetted(ped, false)
    SetPedCanBeTargettedByPlayer(ped, PlayerId(), false)
    refreshBodyguardRelationships()
    RemoveAllPedWeapons(ped, true)
    armPed(ped, randomFrom(Config.Bodyguard.weapons, 'WEAPON_PISTOL'))
    makePedFollowPlayer(ped)
    setRecruitedTarget(ped)
    notify(('Membro recrutado. Grupo: %s/%s'):format(#recruitedPeds, Config.RecruitLimit))
end

releaseRecruits = function()
    for _, ped in ipairs(recruitedPeds) do
        if DoesEntityExist(ped) then
            removeTargetFromPed(ped)
            removePedBlip(ped)
            local owner = pedMeta[ped] and pedMeta[ped].owner
            pedMeta[ped] = nil
            if owner and Config.Gangs[owner] then
                SetPedRelationshipGroupHash(ped, joaat(Config.Gangs[owner].relationship))
            end
            SetPedCanBeTargetted(ped, true)
            SetPedCanBeTargettedByPlayer(ped, PlayerId(), true)
            RemoveAllPedWeapons(ped, true)
            ClearPedTasks(ped)
            TaskWanderStandard(ped, 10.0, 10)
        end
    end
    recruitedPeds = {}
    notify('Membros recrutados dispensados.')
end

local function deleteRecruits()
    for _, ped in ipairs(recruitedPeds) do
        if DoesEntityExist(ped) then
            removeTargetFromPed(ped)
            pedMeta[ped] = nil
            DeleteEntity(ped)
        end
    end
    recruitedPeds = {}
end

local function commandTerritories()
    for _, zone in ipairs(Config.Zones) do
        local owner = getZoneOwner(zone.id)
        local label = owner and Config.Gangs[owner] and Config.Gangs[owner].label or 'Sem dono'
        notify(('%s: %s'):format(zone.label, label))
        Wait(250)
    end
end

local function aggroZoneAgainstPlayer(zoneId, playerPed)
    aggroedZones[zoneId] = GetGameTimer() + 120000
    local list = ambientPeds[zoneId]
    if not list then
        return
    end

    setGangPlayerHostility(getZoneOwner(zoneId), true)

    for _, ped in ipairs(list) do
        if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
            addEnemyBlip(ped)
            pedMeta[ped] = pedMeta[ped] or {}
            if not pedMeta[ped].retaliationArmed then
                RemoveAllPedWeapons(ped, true)
                armPed(ped, randomFrom(Config.Spawn.civilianRetaliationWeapons, 'WEAPON_PISTOL'))
                pedMeta[ped].retaliationArmed = true
            end
            forceCombatPed(ped, playerPed)
        end
    end
end

local function isAimingAtAmbientPed(zoneId, aimedEntity, playerCoords)
    if not aimedEntity or aimedEntity == 0 then
        return false
    end

    local meta = pedMeta[aimedEntity]
    if not meta or meta.zoneId ~= zoneId or meta.status ~= 'ambient' then
        return false
    end

    return #(GetEntityCoords(aimedEntity) - playerCoords) <= (Config.Spawn.aimRetaliationRange or 55.0)
end

local function isMeleeProvokingPed(playerPed, ped, distance)
    if distance > (Config.Spawn.meleeRetaliationRange or 4.0) then
        return false
    end

    return HasEntityBeenDamagedByEntity(ped, playerPed, true)
        or IsPedInMeleeCombat(playerPed)
        or IsPedPerformingMeleeAction(playerPed)
        or (not IsPedArmed(playerPed, 4) and IsControlPressed(0, 24))
end

local function isHarassingPed(playerPed, ped, distance)
    if distance > (Config.Spawn.harassmentRange or 5.0) then
        return false
    end

    return HasEntityBeenDamagedByEntity(ped, playerPed, true)
        or HasEntityBeenDamagedByEntity(playerPed, ped, true)
        or IsPedRagdoll(ped)
        or IsPedBeingStunned(ped, 0)
        or IsPedFleeing(ped)
        or IsPedInMeleeCombat(ped)
        or IsPedInMeleeCombat(playerPed)
        or IsControlPressed(0, 24)
        or IsControlPressed(0, 25)
        or IsControlPressed(0, 140)
        or IsControlPressed(0, 141)
        or IsControlPressed(0, 142)
        or IsControlPressed(0, 143)
end

local function isVehicleHarassingPed(playerPed, ped, distance)
    if distance > (Config.Spawn.vehicleHarassmentRange or 10.0) then
        return false
    end

    if not IsPedInAnyVehicle(playerPed, false) then
        return false
    end

    local vehicle = GetVehiclePedIsIn(playerPed, false)
    if not DoesEntityExist(vehicle) or GetPedInVehicleSeat(vehicle, -1) ~= playerPed then
        return false
    end

    return HasEntityBeenDamagedByEntity(ped, vehicle, true)
        or HasEntityCollidedWithAnything(ped)
        or IsEntityTouchingEntity(vehicle, ped)
        or (GetEntitySpeed(vehicle) > 4.5 and distance <= 4.5)
end

local function aggroNearbyZonesFromGunshot()
    if myGang or isPlayerDown() or not IsPedShooting(PlayerPedId()) then
        return
    end

    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    for _, zone in ipairs(Config.Zones) do
        if #(playerCoords - zone.coords) <= zone.radius + (Config.Spawn.civilianRetaliationShotRange or 45.0) then
            local list = ambientPeds[zone.id]
            if list then
                for _, ped in ipairs(list) do
                    if DoesEntityExist(ped)
                        and not IsPedDeadOrDying(ped, true)
                        and #(GetEntityCoords(ped) - playerCoords) <= (Config.Spawn.civilianRetaliationShotRange or 45.0) then
                        aggroZoneAgainstPlayer(zone.id, playerPed)
                        return
                    end
                end
            end
        end
    end
end

makeNpcsForgetPlayer = function()
    local playerPed = PlayerPedId()

    for zoneId in pairs(aggroedZones) do
        setGangPlayerHostility(getZoneOwner(zoneId), false)
    end
    aggroedZones = {}

    for _, list in pairs(ambientPeds) do
        for _, ped in ipairs(list) do
            if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) and IsPedInCombat(ped, playerPed) then
                ClearPedTasks(ped)
                TaskWanderStandard(ped, 10.0, 10)
                if pedMeta[ped] then
                    pedMeta[ped].combatTarget = nil
                    pedMeta[ped].combatUntil = nil
                    pedMeta[ped].retaliationArmed = nil
                end
                removePedBlip(ped)
            end
        end
    end
end

local function handleGangHostility()
    if isPlayerDown() then
        return
    end

    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    local isAiming, aimedEntity = GetEntityPlayerIsFreeAimingAt(PlayerId())
    local playerShot = IsPedShooting(playerPed)
    local now = GetGameTimer()

    for zoneId, list in pairs(ambientPeds) do
        local owner = getZoneOwner(zoneId)
        local zoneAggroed = aggroedZones[zoneId] and aggroedZones[zoneId] > now
        if aggroedZones[zoneId] and not zoneAggroed then
            aggroedZones[zoneId] = nil
            setGangPlayerHostility(owner, false)
        end

        for _, ped in ipairs(list) do
            if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
                local pedCoords = GetEntityCoords(ped)
                local enemyPed = nearestEnemyAmbientPed(pedCoords, owner, ped, Config.Spawn.hostileRange or 70.0)
                if enemyPed then
                    forceCombatPed(ped, enemyPed)
                end

                local distance = #(playerCoords - pedCoords)
                if distance <= Config.Spawn.hostileRange then
                    if myGang and owner ~= myGang then
                        forceCombatPed(ped, playerPed)
                    elseif not myGang and (
                        zoneAggroed
                        or HasEntityBeenDamagedByEntity(ped, playerPed, true)
                        or isMeleeProvokingPed(playerPed, ped, distance)
                        or isHarassingPed(playerPed, ped, distance)
                        or isVehicleHarassingPed(playerPed, ped, distance)
                        or (isAiming and isAimingAtAmbientPed(zoneId, aimedEntity, playerCoords))
                        or (playerShot and distance <= (Config.Spawn.civilianRetaliationShotRange or 45.0))
                        or (playerShot and isAiming and aimedEntity == ped)
                    ) then
                        aggroZoneAgainstPlayer(zoneId, playerPed)
                    end
                end
            end
        end
    end
end

local function reportDeadPeds()
    for ped, info in pairs(reportedDead) do
        if not DoesEntityExist(ped) then
            reportedDead[ped] = nil
            removePedBlip(ped)
            pedMeta[ped] = nil
        elseif IsPedDeadOrDying(ped, true) then
            removeTargetFromPed(ped)
            removePedBlip(ped)
            pedMeta[ped] = nil
            if info.type == 'ambient' then
                TriggerServerEvent('gangdomination:server:npcKilled', info.zoneId, info.owner)
            elseif info.type == 'wave' then
                TriggerServerEvent('gangdomination:server:waveNpcKilled', info.zoneId)
            end
            reportedDead[ped] = nil
        end
    end
end

local function cleanupWaves()
    for _, ped in ipairs(wavePeds) do
        if DoesEntityExist(ped) then
            removePedBlip(ped)
            DeleteEntity(ped)
        end
    end
    for _, vehicle in ipairs(waveVehicles) do
        if DoesEntityExist(vehicle) then
            DeleteEntity(vehicle)
        end
    end
    wavePeds = {}
    waveVehicles = {}
end

local function roadPointAround(center, minDistance, maxDistance)
    local raw = randomPointAround(center, minDistance, maxDistance)
    local found, outPosition, heading = GetClosestVehicleNodeWithHeading(raw.x, raw.y, raw.z, 1, 3.0, 0)
    if found then
        return outPosition, heading
    end

    return raw, GetHeadingFromVector_2d(center.x - raw.x, center.y - raw.y)
end

local function spawnAttackVehicle(model, coords, heading)
    local hash = loadModel(model)
    if not hash then
        return nil
    end

    local vehicle = CreateVehicle(hash, coords.x, coords.y, coords.z, heading, true, true)
    SetEntityAsMissionEntity(vehicle, true, true)
    SetVehicleEngineOn(vehicle, true, true, false)
    SetModelAsNoLongerNeeded(hash)
    return vehicle
end

local function spawnWave(attack)
    cleanupWaves()

    local zone = getZoneConfig(attack.zoneId)
    if not zone then
        return
    end

    local pedCount = Config.Waves.pedsPerWave[attack.wave] or Config.Waves.pedsPerWave[#Config.Waves.pedsPerWave]
    local configuredVehicles = Config.Waves.vehiclesPerWave[attack.wave] or Config.Waves.vehiclesPerWave[#Config.Waves.vehiclesPerWave]
    local vehicleCount = math.max(configuredVehicles, math.ceil(pedCount / 4))
    local spawned = 0
    local targetCoords = GetEntityCoords(PlayerPedId())

    notify(('Ataque em %s: onda %s/%s'):format(zone.label, attack.wave, Config.RequiredWaves))

    for vehicleIndex = 1, vehicleCount do
        if spawned >= pedCount then
            break
        end

        local spawnCoords, heading = roadPointAround(zone.coords, Config.Waves.spawnDistance * 0.75, Config.Waves.spawnDistance)
        local vehicleModel = Config.Waves.vehicleModels[math.random(#Config.Waves.vehicleModels)]
        local vehicle = spawnAttackVehicle(vehicleModel, spawnCoords, heading)

        if vehicle then
            waveVehicles[#waveVehicles + 1] = vehicle
        end

        local seats = vehicle and math.min(GetVehicleModelNumberOfSeats(GetEntityModel(vehicle)) - 1, 3) or 0
        for seat = -1, seats - 1 do
            if spawned >= pedCount then
                break
            end

            local pedCoords = vehicle and spawnCoords or randomPointAround(zone.coords, Config.Waves.spawnDistance * 0.75, Config.Waves.spawnDistance)
            local ped = createGangPed(attack.defender, pedCoords, heading, false)
            if ped then
                local weapon = Config.Waves.weapons[math.random(#Config.Waves.weapons)]
                armPed(ped, weapon)
                if vehicle then
                    TaskWarpPedIntoVehicle(ped, vehicle, seat)
                    if seat == -1 then
                        TaskVehicleDriveToCoordLongrange(ped, vehicle, targetCoords.x, targetCoords.y, targetCoords.z, Config.Waves.vehicleCruiseSpeed or 24.0, 786603, 12.0)
                    end
                end
                wavePeds[#wavePeds + 1] = ped
                pedMeta[ped] = { zoneId = attack.zoneId, owner = attack.defender, status = 'wave', convoy = vehicle }
                reportedDead[ped] = { zoneId = attack.zoneId, owner = attack.defender, type = 'wave' }
                addEnemyBlip(ped)
                spawned = spawned + 1
            end
        end
    end

    while spawned < pedCount do
        local coords = roadPointAround(zone.coords, Config.Waves.spawnDistance * 0.75, Config.Waves.spawnDistance)
        local ped = createGangPed(attack.defender, coords, nil, false)
        if ped then
            forceCombatPed(ped, PlayerPedId())
            wavePeds[#wavePeds + 1] = ped
            pedMeta[ped] = { zoneId = attack.zoneId, owner = attack.defender, status = 'wave' }
            reportedDead[ped] = { zoneId = attack.zoneId, owner = attack.defender, type = 'wave' }
            addEnemyBlip(ped)
            spawned = spawned + 1
        else
            break
        end
    end
end

local function updateWaveCombat()
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    for _, ped in ipairs(wavePeds) do
        if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
            local distance = #(GetEntityCoords(ped) - playerCoords)
            if IsPedInAnyVehicle(ped, false) and distance <= (Config.Waves.dismountDistance or 45.0) then
                TaskLeaveVehicle(ped, GetVehiclePedIsIn(ped, false), 256)
                SetBlockingOfNonTemporaryEvents(ped, false)
            elseif IsPedInAnyVehicle(ped, false) then
                local vehicle = GetVehiclePedIsIn(ped, false)
                local meta = pedMeta[ped] or {}
                if GetPedInVehicleSeat(vehicle, -1) == ped and (not meta.nextDriveUpdate or GetGameTimer() >= meta.nextDriveUpdate) then
                    TaskVehicleDriveToCoordLongrange(ped, vehicle, playerCoords.x, playerCoords.y, playerCoords.z, Config.Waves.vehicleCruiseSpeed or 24.0, 786603, 12.0)
                    meta.nextDriveUpdate = GetGameTimer() + 3000
                    pedMeta[ped] = meta
                end
            elseif not IsPedInAnyVehicle(ped, false) and distance < 120.0 then
                forceCombatPed(ped, playerPed)
            end
        end
    end
end

RegisterNetEvent('gangdomination:client:state', function(newState, gang, isBoss)
    state = newState or state
    if gang ~= nil then
        myGang = gang
    end
    myGangBoss = isBoss == true
    refreshBodyguardRelationships()
    rebuildBlips()
end)

RegisterNetEvent('p_ambulancejob/onDeathStateChange', function(deathType)
    setMedicalDeathState(deathType ~= nil and deathType ~= 'none', deathType or 'none')
end)

RegisterNetEvent('gangdomination:client:attackAbandonTimer', function(zoneId, remaining)
    if remaining == nil then
        attackAbandonTimers[zoneId] = nil
        return
    end

    attackAbandonTimers[zoneId] = {
        remaining = math.max(0, math.floor(remaining)),
        expiresAt = GetGameTimer() + 1500
    }
end)

RegisterNetEvent('gangdomination:client:killProgress', function(zoneId, count, required)
    local zone = getZoneConfig(zoneId)
    notify(('Dominacao em %s: %s/%s defensores eliminados.'):format(zone and zone.label or zoneId, count, required))
end)

RegisterNetEvent('gangdomination:client:attackStarted', function(attack)
    state.attacks[attack.zoneId] = attack
    rebuildBlips()

    local zone = getZoneConfig(attack.zoneId)
    notify(('A zona %s esta sob ataque!'):format(zone and zone.label or attack.zoneId))

    if attack.host == GetPlayerServerId(PlayerId()) then
        spawnWave(attack)
    end
end)

RegisterNetEvent('gangdomination:client:nextWave', function(attack)
    Wait(Config.Waves.delayBetweenWavesMs)
    spawnWave(attack)
end)

RegisterNetEvent('gangdomination:client:hostAssigned', function(attack)
    spawnWave(attack)
end)

RegisterNetEvent('gangdomination:client:waveProgress', function(zoneId, wave, kills, required)
    local zone = getZoneConfig(zoneId)
    debugLog(('wave progress %s %s/%s'):format(zone and zone.label or zoneId, kills, required))
end)

RegisterNetEvent('gangdomination:client:attackEnded', function(zoneId, success, gangName, reason)
    state.attacks[zoneId] = nil
    attackAbandonTimers[zoneId] = nil
    cleanupWaves()
    rebuildBlips()

    local zone = getZoneConfig(zoneId)
    if success then
        cleanupAmbientZone(zoneId)
        notify(('%s foi dominada por %s.'):format(zone and zone.label or zoneId, Config.Gangs[gangName].label))
    else
        notify(('Ataque em %s falhou (%s).'):format(zone and zone.label or zoneId, reason or 'falhou'))
    end
end)

if Config.Commands.enabled then
    RegisterCommand(Config.Commands.recruit, function()
        recruitNearest()
    end, false)

    RegisterCommand(Config.Commands.release, function()
        releaseRecruits()
    end, false)
end
RegisterCommand(Config.Commands.territory, commandTerritories, false)

CreateThread(function()
    setupRelationships()
    refreshMedicalDeathState()
    TriggerServerEvent('gangdomination:server:requestState')

    while true do
        Wait(Config.Spawn.ambientTickMs)
        for _, zone in ipairs(Config.Zones) do
            spawnAmbientForZone(zone)
        end
    end
end)

CreateThread(function()
    while true do
        Wait(1000)
        refreshMedicalDeathState()
    end
end)

CreateThread(function()
    while true do
        Wait(60000)
        TriggerServerEvent('gangdomination:server:requestState')
    end
end)

CreateThread(function()
    local redPhase = false

    while true do
        Wait(Config.Blips.attackBlinkMs or 650)
        redPhase = not redPhase

        for zoneId in pairs(state.attacks or {}) do
            local radiusBlip = zoneBlips[zoneId]
            local centerBlip = zoneBlips[zoneId .. ':center']
            local normalColor = zoneBlipColors[zoneId] or 0
            local color = redPhase and (Config.Blips.attackColor or 1) or normalColor

            if radiusBlip and DoesBlipExist(radiusBlip) then
                SetBlipColour(radiusBlip, color)
                SetBlipAlpha(radiusBlip, redPhase and (Config.Blips.attackAlpha or 140) or (Config.Blips.territoryAlpha or 92))
            end

            if centerBlip and DoesBlipExist(centerBlip) then
                SetBlipColour(centerBlip, color)
            end
        end
    end
end)

CreateThread(function()
    while true do
        local wait = 500
        local now = GetGameTimer()

        for zoneId, timer in pairs(attackAbandonTimers) do
            local attack = state.attacks and state.attacks[zoneId]
            if not attack or attack.attacker ~= myGang or now > timer.expiresAt then
                attackAbandonTimers[zoneId] = nil
            else
                wait = 0
                local zone = getZoneConfig(zoneId)
                drawTopCenterText(('Sem atacante vivo em %s: %ss para perder a zona'):format(zone and zone.label or zoneId, timer.remaining))
            end
        end

        Wait(wait)
    end
end)

CreateThread(function()
    while true do
        Wait(Config.Spawn.gunshotScanTickMs or 100)
        aggroNearbyZonesFromGunshot()
    end
end)

CreateThread(function()
    local wasDead = false

    while true do
        Wait(750)

        local isDead = isPlayerDown()
        if isDead and not wasDead then
            makeNpcsForgetPlayer()
        end
        wasDead = isDead

        handleGangHostility()
        reportDeadPeds()
        cleanupPedList(recruitedPeds)
        updateWaveCombat()
    end
end)

CreateThread(function()
    while true do
        Wait(Config.Bodyguard.updateTickMs or 650)
        commandBodyguards()
    end
end)

CreateThread(function()
    while true do
        Wait(1000)
        for zoneId, attack in pairs(state.attacks) do
            if attack.attacker == myGang then
                local zone = getZoneConfig(zoneId)
                local aliveInZone = zone and isPlayerInZone(zone) and not isPlayerDown()
                TriggerServerEvent('gangdomination:server:attackPresence', zoneId, aliveInZone == true)
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then
        return
    end

    for zoneId in pairs(ambientPeds) do
        cleanupAmbientZone(zoneId)
    end
    cleanupWaves()
    deleteRecruits()
end)
