local state = { zones = {}, attacks = {} }
local myGang = nil
local zoneBlips = {}
local zoneBlipColors = {}
local attackAbandonTimers = {}
local ambientPeds = {}
local ambientZoneTargets = {}
local ambientGroupCenters = {}
local recruitedPeds = {}
local pendingRecruitClaims = {}
local recruitClaimsByNetId = {}
local gangMemberZones = {}
local gangMemberBlips = {}
local gangMemberBlipPeds = {}
local wavePeds = {}
local waveVehicles = {}
local ownedWavePeds = {}
local ownedWaveVehicles = {}
local waveMissingReported = {}
local pedBlips = {}
local reportedDead = {}
local deadBodyCleanup = {}
local pedMeta = {}
local aggroedZones = {}
local myGangBoss = false
local myCitizenId = nil
local medicalDead = false
local medicalDeathType = 'none'
local bodyguardRelationship = 'GD_BODYGUARD'
local recruitNearest
local releaseRecruits
local makeNpcsForgetPlayer
local zoneIdForCoords
local currentPlayerZoneId
local isInvolvedGang
local globalRecruitTargetRegistered = false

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

local function ensureNetworkedEntity(entity)
    if not DoesEntityExist(entity) then
        return nil
    end

    if not NetworkGetEntityIsNetworked(entity) then
        NetworkRegisterEntityAsNetworked(entity)
    end

    local netId = NetworkGetNetworkIdFromEntity(entity)
    if not netId or netId == 0 then
        netId = NetworkGetNetworkIdFromEntity(entity)
    end

    if netId and netId ~= 0 then
        SetNetworkIdExistsOnAllMachines(netId, true)
        SetNetworkIdCanMigrate(netId, true)
        return netId
    end

    return nil
end

local function waitForEntityNetId(entity, timeoutMs)
    local timeout = GetGameTimer() + (timeoutMs or 1200)
    local netId = ensureNetworkedEntity(entity)

    while not netId and GetGameTimer() < timeout do
        Wait(50)
        netId = ensureNetworkedEntity(entity)
    end

    return netId
end

local function requestEntityControl(entity, timeoutMs)
    if not DoesEntityExist(entity) then
        return false
    end

    if NetworkHasControlOfEntity(entity) then
        return true
    end

    local timeout = GetGameTimer() + (timeoutMs or 500)
    NetworkRequestControlOfEntity(entity)
    while not NetworkHasControlOfEntity(entity) and GetGameTimer() < timeout do
        Wait(25)
        NetworkRequestControlOfEntity(entity)
    end

    return NetworkHasControlOfEntity(entity)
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

    if myGang and gangName == myGang then
        hostile = false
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
    local playerPed = PlayerPedId()

    if myGang and Config.Gangs[myGang] then
        SetPedRelationshipGroupHash(playerPed, joaat(Config.Gangs[myGang].relationship))
    end

    local playerRel = GetPedRelationshipGroupHash(playerPed)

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

        if myGang then
            local playerRelation = gangName == myGang and 0 or 5
            SetRelationshipBetweenGroups(playerRelation, gangRel, playerRel)
            SetRelationshipBetweenGroups(playerRelation, playerRel, gangRel)
        end
    end
end

local randomFrom

local function pickOutfitVariant(outfit)
    if not outfit then
        return nil
    end

    if type(outfit.variants) == 'table' and #outfit.variants > 0 then
        return randomFrom(outfit.variants, outfit.variants[1])
    end

    if type(outfit.sets) == 'table' and #outfit.sets > 0 then
        return randomFrom(outfit.sets, outfit.sets[1])
    end

    return outfit
end

local function applyOutfit(ped, gangName, model)
    local gang = Config.Gangs[gangName]
    if not gang then
        return
    end

    local isFemale = model == 'mp_f_freemode_01' or GetEntityModel(ped) == joaat('mp_f_freemode_01')
    local outfit = pickOutfitVariant(isFemale and gang.outfits.female or gang.outfits.male)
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

randomFrom = function(list, fallback)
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
        return meta.owner ~= nil and meta.owner == otherMeta.owner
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
    if target == PlayerPedId() and ((meta.status == 'recruited') or (myGang and meta.owner == myGang)) then
        ClearPedTasks(ped)
        ClearEntityLastDamageEntity(ped)
        ClearEntityLastDamageEntity(target)
        SetPedAsEnemy(ped, false)
        if meta.status == 'recruited' then
            SetPedRelationshipGroupHash(ped, joaat(bodyguardRelationship))
        elseif meta.owner and Config.Gangs[meta.owner] then
            SetPedRelationshipGroupHash(ped, joaat(Config.Gangs[meta.owner].relationship))
        end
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

local function randomRange(configValue, fallbackMin, fallbackMax)
    if type(configValue) == 'table' then
        return randomFloat(configValue[1] or fallbackMin, configValue[2] or fallbackMax)
    end

    return randomFloat(fallbackMin, fallbackMax)
end

local function applyRandomDecoration(ped, isFemale)
    if math.random(100) > (Config.Appearance.tattooChance or 0) then
        return
    end

    local list = isFemale and Config.Appearance.tattoos and Config.Appearance.tattoos.female
        or Config.Appearance.tattoos and Config.Appearance.tattoos.male
    if type(list) ~= 'table' or #list == 0 then
        return
    end

    local maxTattoos = math.min(Config.Appearance.maxTattoos or 1, #list)
    local amount = math.random(1, math.max(1, maxTattoos))
    local used = {}

    for _ = 1, amount do
        local tattoo = randomFrom(list, nil)
        if tattoo and tattoo.collection and tattoo.overlay then
            local key = tattoo.collection .. ':' .. tattoo.overlay
            if not used[key] then
                AddPedDecorationFromHashes(ped, joaat(tattoo.collection), joaat(tattoo.overlay))
                used[key] = true
            end
        end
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
    local shapeMix = randomRange(Config.Appearance.faceShapeMix, 0.25, 0.75)
    local skinMix = randomRange(Config.Appearance.faceSkinMix, 0.15, 0.85)

    ClearPedDecorations(ped)
    SetPedHeadBlendData(ped, parent1, parent2, 0, skin1, skin2, 0, shapeMix, skinMix, 0.0, false)

    local hair = isFemale and randomFrom(Config.Appearance.femaleHair, 0) or randomFrom(Config.Appearance.maleHair, 0)
    local hairTexture = randomFrom(Config.Appearance.hairTextures, 0)
    SetPedComponentVariation(ped, 2, hair, hairTexture, 0)

    local hairPalette = Config.Appearance.naturalHairColors
    if math.random(100) <= (Config.Appearance.dyedHairChance or 0) then
        hairPalette = Config.Appearance.hairColors
    end

    local hairColor = randomFrom(hairPalette, 0)
    local highlightColor = randomFrom(hairPalette, hairColor)
    SetPedHairColor(ped, hairColor, highlightColor)
    SetPedEyeColor(ped, randomFrom(Config.Appearance.eyeColors, 0))

    for feature = 0, 19 do
        local minFeature = Config.Appearance.faceFeatureRange[1] or -0.65
        local maxFeature = Config.Appearance.faceFeatureRange[2] or 0.65
        local value = randomFloat(minFeature, maxFeature)
        if math.random(100) > (Config.Appearance.strongFeatureChance or 25) then
            value = value * 0.65
        end
        SetPedFaceFeature(ped, feature, value)
    end

    randomOverlay(ped, 2, Config.Appearance.eyebrowStyles, Config.Appearance.eyebrowChance, 1)
    randomOverlay(ped, 7, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, Config.Appearance.sunDamageChance, nil)
    randomOverlay(ped, 9, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, Config.Appearance.moleChance, nil)
    randomOverlay(ped, 11, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, Config.Appearance.bodyBlemishChance, nil)

    if isFemale then
        SetPedHeadOverlay(ped, 1, 255, 0.0)
        randomOverlay(ped, 0, { 0, 1, 2, 3, 4, 5, 7, 9 }, Config.Appearance.blemishChance, nil)
        randomOverlay(ped, 6, { 0, 1, 2, 3, 4, 5, 6, 7 }, Config.Appearance.complexionChance, nil)
        randomOverlay(ped, 5, { 0, 1, 2, 3, 4, 5, 6, 7 }, Config.Appearance.blushChance, 2)
        randomOverlay(ped, 4, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, Config.Appearance.makeupChance, 2)
        randomOverlay(ped, 8, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, Config.Appearance.lipstickChance, 2)
    else
        randomOverlay(ped, 1, Config.Appearance.beardStyles, Config.Appearance.beardChance, 1)
        randomOverlay(ped, 0, { 0, 1, 2, 3, 4, 5, 7, 9 }, Config.Appearance.blemishChance, nil)
        randomOverlay(ped, 3, { 0, 1, 2, 3, 4, 5 }, Config.Appearance.ageingChance, nil)
        randomOverlay(ped, 6, { 0, 1, 2, 3, 4, 5, 6, 7 }, Config.Appearance.complexionChance, nil)
        randomOverlay(ped, 10, Config.Appearance.chestHairStyles, Config.Appearance.chestHairChance, 1)
    end

    applyRandomDecoration(ped, isFemale)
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

local function isBadSpawnSurface(coords, zone)
    if #(coords - zone.coords) > zone.radius then
        return true
    end

    local waterFound, waterZ = GetWaterHeight(coords.x, coords.y, coords.z + 1.5)
    if waterFound and math.abs((waterZ or coords.z) - coords.z) <= 1.5 then
        return true
    end

    return false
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
    if isBadSpawnSurface(groundCoords, zone) then
        return nil
    end

    local minRoadDistance = Config.Spawn.minDistanceFromRoad or 0.0
    if minRoadDistance > 0.0 and Config.Spawn.allowRoadFallback ~= true and closestRoadDistance(groundCoords) < minRoadDistance then
        return nil
    end

    return groundCoords
end

local function safePedPointAround(zone, minDistance, maxDistance)
    local raw = randomPointAround(zone.coords, minDistance, maxDistance)

    if Config.Spawn.preferSidewalkSpawn ~= false then
        local nodeFound, nodeCoords = GetSafeCoordForPed(raw.x, raw.y, raw.z, true, 16)
        if nodeFound then
            local resolved = resolveGroundPoint(nodeCoords, zone)
            if resolved then
                return resolved
            end
        end
    end

    return resolveGroundPoint(raw, zone)
end

local isAmbientSpawnHidden

local function manualSpawnPointForZone(zone)
    if Config.Spawn.useZoneSpawnPoints == false or type(zone.spawnPoints) ~= 'table' or #zone.spawnPoints == 0 then
        return nil, nil
    end

    for _ = 1, math.min(#zone.spawnPoints, Config.Spawn.ambientSpawnAttempts or 18) do
        local point = zone.spawnPoints[math.random(#zone.spawnPoints)]
        local coords = vector3(point.x, point.y, point.z)
        local resolved = resolveGroundPoint(coords, zone)
        if resolved and isAmbientSpawnHidden(resolved) then
            return resolved, point.w
        end
    end

    return nil, nil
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

isAmbientSpawnHidden = function(coords)
    if Config.Spawn.ambientAvoidVisibleSpawn == false then
        return true
    end

    return not IsSphereVisible(coords.x, coords.y, coords.z, Config.Spawn.ambientVisibleCheckRadius or 9.0)
end

local function ambientPointAround(zone, minDistance, maxDistance)
    local manualCoords = manualSpawnPointForZone(zone)
    if manualCoords then
        return manualCoords
    end

    for _ = 1, Config.Spawn.ambientSpawnAttempts or 18 do
        local resolved = safePedPointAround(zone, minDistance, maxDistance)
        if resolved and isAmbientSpawnHidden(resolved) then
            return resolved
        end
    end

    if Config.Spawn.ambientAllowVisibleFallback ~= false then
        for _ = 1, math.max(6, math.floor((Config.Spawn.ambientSpawnAttempts or 18) / 2)) do
            local resolved = safePedPointAround(zone, minDistance, maxDistance)
            if resolved then
                return resolved
            end
        end
    end

    for _ = 1, math.max(8, math.floor((Config.Spawn.ambientSpawnAttempts or 18) / 2)) do
        local resolved = resolveGroundPoint(randomPointAround(zone.coords, minDistance, maxDistance), zone)
        if resolved then
            return resolved
        end
    end

    return nil
end

local function isGroupCenterTooClose(zoneId, coords)
    local centers = ambientGroupCenters[zoneId]
    if not centers then
        return false
    end

    local minDistance = Config.Spawn.groupCenterMinDistance or 35.0
    for _, center in ipairs(centers) do
        if #(coords - center) < minDistance then
            return true
        end
    end

    return false
end

local function rememberGroupCenter(zoneId, coords)
    ambientGroupCenters[zoneId] = ambientGroupCenters[zoneId] or {}
    local centers = ambientGroupCenters[zoneId]
    centers[#centers + 1] = coords

    local maxCenters = math.max(4, math.floor((Config.Spawn.ambientMaxPerZone or 20) / 2))
    while #centers > maxCenters do
        table.remove(centers, 1)
    end
end

local function isPointTooCloseToGroupMember(coords, usedPoints)
    local minDistance = Config.Spawn.groupMemberMinDistance or 1.35
    for _, point in ipairs(usedPoints) do
        if #(coords - point) < minDistance then
            return true
        end
    end

    return false
end

local function groupMemberPointAround(center, zone, angle, usedPoints)
    local spacing = Config.Spawn.groupMemberSpacing or 1.8
    local radius = Config.Spawn.sidewalkSearchRadius or 14.0

    for attempt = 1, 6 do
        local attemptAngle = angle + ((attempt - 1) * 0.38)
        local attemptSpacing = spacing + ((attempt - 1) * 0.35)
        local rawPoint = vector3(
            center.x + math.cos(attemptAngle) * attemptSpacing,
            center.y + math.sin(attemptAngle) * attemptSpacing,
            center.z
        )
        local nodeFound, nodeCoords = GetSafeCoordForPed(rawPoint.x, rawPoint.y, rawPoint.z, true, 16)
        local point = resolveGroundPoint(nodeFound and nodeCoords or rawPoint, zone)

        if point and #(point - center) <= radius and not isPointTooCloseToGroupMember(point, usedPoints) then
            return point
        end
    end

    return nil
end

local function ambientGroupPointAround(zone, minDistance, maxDistance)
    local fallbackCenter = nil

    for _ = 1, Config.Spawn.ambientSpawnAttempts or 18 do
        local center = ambientPointAround(zone, minDistance, maxDistance)
        if center and not isGroupCenterTooClose(zone.id, center) then
            fallbackCenter = fallbackCenter or center
            local valid = true
            local usedPoints = {}
            for check = 1, 3 do
                local angle = (math.pi * 2.0 / 3) * check
                local point = groupMemberPointAround(center, zone, angle, usedPoints)
                if not point or not isAmbientSpawnHidden(point) then
                    valid = false
                    break
                end
                usedPoints[#usedPoints + 1] = point
            end

            if valid then
                return center
            end
        end
    end

    if fallbackCenter and not isGroupCenterTooClose(zone.id, fallbackCenter) then
        return fallbackCenter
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
    ensureNetworkedEntity(ped)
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

local function cleanupDeadPedBlips()
    for ped in pairs(pedBlips) do
        if not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then
            removePedBlip(ped)
        end
    end
end

local function setGangNpcState(ped, owner, status, zoneId)
    if not DoesEntityExist(ped) then
        return
    end

    local entityState = Entity(ped).state
    pcall(function()
        entityState:set('gdGangNpcOwner', owner, true)
        entityState:set('gdGangNpcStatus', status, true)
        entityState:set('gdGangNpcZoneId', zoneId, true)
    end)
end

local function getGangNpcMeta(ped)
    local meta = pedMeta[ped]
    if meta then
        return meta
    end

    if not DoesEntityExist(ped) then
        return nil
    end

    local entityState = Entity(ped).state
    local owner = entityState.gdGangNpcOwner
    local status = entityState.gdGangNpcStatus
    if owner and status then
        return {
            owner = owner,
            status = status,
            zoneId = entityState.gdGangNpcZoneId
        }
    end

    return nil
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

local function addWaveBlip(ped, owner)
    if pedBlips[ped] or not DoesEntityExist(ped) then
        return
    end

    if owner ~= myGang then
        addEnemyBlip(ped)
        return
    end

    local blip = AddBlipForEntity(ped)
    SetBlipSprite(blip, Config.Blips.gangMemberSprite or 1)
    SetBlipColour(blip, Config.Blips.gangMemberColor or 3)
    SetBlipScale(blip, Config.Blips.enemyScale or 0.55)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Amigo')
    EndTextCommandSetBlipName(blip)
    pedBlips[ped] = blip
end

local function shouldShowWavePedBlip(ped, meta)
    if not meta or meta.status ~= 'wave' or not meta.zoneId or not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then
        return false
    end

    local attack = state.attacks and state.attacks[meta.zoneId]
    local zone = getZoneConfig(meta.zoneId)
    return attack ~= nil
        and zone ~= nil
        and isInvolvedGang(attack.attacker, attack.defender)
        and #(GetEntityCoords(ped) - zone.coords) <= zone.radius
end

local function refreshWavePedBlip(ped, meta)
    if shouldShowWavePedBlip(ped, meta) then
        if not pedBlips[ped] then
            addWaveBlip(ped, meta.owner)
        end
    else
        removePedBlip(ped)
    end
end

local function refreshRecruitedPedBlips()
    local currentZone = currentPlayerZoneId()

    local seen = {}
    local candidates = {}

    for _, ped in ipairs(GetGamePool('CPed')) do
        candidates[#candidates + 1] = ped
    end

    for _, ped in ipairs(recruitedPeds) do
        candidates[#candidates + 1] = ped
    end

    for _, ped in ipairs(candidates) do
        if not seen[ped] then
            seen[ped] = true

            local meta = pedMeta[ped]
            if not meta or meta.status ~= 'recruited' then
                meta = getGangNpcMeta(ped)
            end

            local sameZone = currentZone
                and myGang
                and meta
                and meta.status == 'recruited'
                and meta.owner == myGang
                and DoesEntityExist(ped)
                and not IsPedDeadOrDying(ped, true)
                and zoneIdForCoords(GetEntityCoords(ped)) == currentZone

            if sameZone then
                if not pedBlips[ped] then
                    addWaveBlip(ped, myGang)
                end
            elseif meta and meta.status == 'recruited' then
                removePedBlip(ped)
            end
        end
    end
end

local function refreshNpcBlip(ped)
    if not DoesEntityExist(ped) then
        return
    end

    local meta = getGangNpcMeta(ped)
    if not meta or not meta.owner then
        return
    end

    if meta.status == 'wave' then
        refreshWavePedBlip(ped, meta)
        return
    end

    removePedBlip(ped)
    addWaveBlip(ped, meta.owner)
end

local function refreshTrackedNpcBlips()
    local blippedPeds = {}
    for ped in pairs(pedBlips) do
        blippedPeds[#blippedPeds + 1] = ped
    end

    for _, ped in ipairs(blippedPeds) do
        refreshNpcBlip(ped)
    end

    for _, ped in ipairs(wavePeds) do
        refreshNpcBlip(ped)
    end
end

local function removeGangMemberBlip(serverId)
    local blip = gangMemberBlips[serverId]
    if blip and DoesBlipExist(blip) then
        RemoveBlip(blip)
    end
    gangMemberBlips[serverId] = nil
    gangMemberBlipPeds[serverId] = nil
end

local function cleanupGangMemberBlips()
    for serverId in pairs(gangMemberBlips) do
        removeGangMemberBlip(serverId)
    end
end

local function addGangMemberBlip(serverId, ped)
    if gangMemberBlips[serverId] or not DoesEntityExist(ped) then
        return
    end

    local blip = AddBlipForEntity(ped)
    SetBlipSprite(blip, Config.Blips.gangMemberSprite or 1)
    SetBlipColour(blip, Config.Blips.gangMemberColor or 3)
    SetBlipScale(blip, Config.Blips.gangMemberScale or 0.68)
    SetBlipAsShortRange(blip, false)
    ShowHeadingIndicatorOnBlip(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Amigo')
    EndTextCommandSetBlipName(blip)
    gangMemberBlips[serverId] = blip
    gangMemberBlipPeds[serverId] = ped
end

local function getRecruitClaim(ped)
    if not DoesEntityExist(ped) then
        return nil, nil
    end

    local netId = NetworkGetNetworkIdFromEntity(ped)
    local cachedClaim = netId and recruitClaimsByNetId[netId]
    if cachedClaim then
        return cachedClaim.citizenId, cachedClaim.serverId
    end

    local entityState = Entity(ped).state
    return entityState.gdRecruitOwner, entityState.gdRecruitOwnerServer
end

local function getRecruitOwnerCitizenId(ped, meta)
    if meta and meta.recruitOwnerCitizenId then
        return meta.recruitOwnerCitizenId
    end

    return getRecruitClaim(ped)
end

local function setLocalRecruitClaim(netId, claim)
    netId = tonumber(netId)
    if not netId then
        return
    end

    recruitClaimsByNetId[netId] = claim
end

local function isClaimedByOtherRecruiter(ped)
    local ownerCitizenId = getRecruitClaim(ped)
    return ownerCitizenId ~= nil and ownerCitizenId ~= myCitizenId
end

local function canRecruitPed(entity)
    local meta = getGangNpcMeta(entity)
    return myGang ~= nil
        and meta ~= nil
        and meta.owner == myGang
        and meta.status == 'ambient'
        and DoesEntityExist(entity)
        and not IsPedDeadOrDying(entity, true)
        and not isClaimedByOtherRecruiter(entity)
        and #recruitedPeds < Config.RecruitLimit
end

local function registerGlobalRecruitTarget()
    if globalRecruitTargetRegistered or not hasOxTarget() then
        return
    end

    local ok = pcall(function()
        exports.ox_target:addGlobalPed({
        {
            name = 'gangdomination_recruit_global',
            icon = Config.Target.recruitIcon,
            label = 'Recrutar',
            distance = Config.Target.distance,
            canInteract = canRecruitPed,
            onSelect = function(data)
                if recruitNearest then
                    recruitNearest(data.entity)
                end
            end
        }
        })
    end)

    globalRecruitTargetRegistered = ok == true
end

local function setAmbientTarget(ped)
    if not hasOxTarget() then
        return
    end

    registerGlobalRecruitTarget()
    if globalRecruitTargetRegistered then
        return
    end

    exports.ox_target:addLocalEntity(ped, {
        {
            name = 'gangdomination_recruit',
            icon = Config.Target.recruitIcon,
            label = 'Recrutar',
            distance = Config.Target.distance,
            canInteract = canRecruitPed,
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
                    and meta.recruitOwnerCitizenId == myCitizenId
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

local function scheduleDeadBodyCleanup(ped)
    if DoesEntityExist(ped) and IsPedDeadOrDying(ped, true) and not deadBodyCleanup[ped] then
        deadBodyCleanup[ped] = GetGameTimer() + (Config.DeadBodyCleanupMs or 600000)
    end
end

local function cleanupDueDeadBodies()
    local now = GetGameTimer()

    for ped, cleanupAt in pairs(deadBodyCleanup) do
        if not DoesEntityExist(ped) then
            deadBodyCleanup[ped] = nil
        elseif now >= cleanupAt then
            removeTargetFromPed(ped)
            removePedBlip(ped)
            pedMeta[ped] = nil
            reportedDead[ped] = nil
            DeleteEntity(ped)
            deadBodyCleanup[ped] = nil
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
            reportedDead[ped] = nil
            deadBodyCleanup[ped] = nil
            DeleteEntity(ped)
        end
    end
    ambientPeds[zoneId] = nil
    ambientZoneTargets[zoneId] = nil
    ambientGroupCenters[zoneId] = nil
end

local function addAmbientPed(zoneId, owner, ped)
    ambientPeds[zoneId][#ambientPeds[zoneId] + 1] = ped
    pedMeta[ped] = { zoneId = zoneId, owner = owner, status = 'ambient' }
    setGangNpcState(ped, owner, 'ambient', zoneId)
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
    local usedPoints = {}

    for i = 1, groupSize do
        local angle = (math.pi * 2.0 / groupSize) * i
        local coords = groupMemberPointAround(center, zone, angle, usedPoints)
        if coords then
            usedPoints[#usedPoints + 1] = coords
            local heading = GetHeadingFromVector_2d(center.x - coords.x, center.y - coords.y)
            local ped = createGangPed(owner, coords, heading, true)
            if ped then
                SetEntityHeading(ped, heading)
                addAmbientPed(zone.id, owner, ped)
                groupPeds[#groupPeds + 1] = ped
            end
        end
        Wait(50)
    end

    if #groupPeds < 2 then
        for _, ped in ipairs(groupPeds) do
            if DoesEntityExist(ped) then
                removeTargetFromPed(ped)
                pedMeta[ped] = nil
                reportedDead[ped] = nil
                DeleteEntity(ped)
            end
        end
        cleanupPedList(ambientPeds[zone.id])
        return false
    end

    for _, ped in ipairs(groupPeds) do
        if DoesEntityExist(ped) then
            local scenario = randomFrom(Config.Spawn.conversationScenarios, 'WORLD_HUMAN_HANG_OUT_STREET')
            TaskStartScenarioInPlace(ped, scenario, 0, true)
        end
    end

    rememberGroupCenter(zone.id, center)
    return true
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

local function spawnAmbientSentinel(zone, owner)
    local minRadius = zone.radius * (Config.Spawn.sentinelMinZoneRadius or 0.35)
    local maxRadius = zone.radius * (Config.Spawn.sentinelMaxZoneRadius or 0.9)
    local coords = ambientPointAround(zone, math.max(Config.Spawn.ambientMinDistanceFromPlayer, minRadius), maxRadius)
    if not coords then
        return spawnAmbientWalker(zone, owner)
    end

    local ped = createGangPed(owner, coords, nil, true)
    if not ped then
        return false
    end

    local wanderRadius = math.min(zone.radius * 0.85, Config.Spawn.sentinelWanderRadius or 90.0)
    TaskWanderInArea(ped, zone.coords.x, zone.coords.y, zone.coords.z, wanderRadius, 2.0, 10.0)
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
                if not spawnAmbientWalker(zone, owner) then
                    return
                end
            end
        elseif math.random(100) <= (Config.Spawn.sentinelChance or 35) then
            if not spawnAmbientSentinel(zone, owner) then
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

zoneIdForCoords = function(coords)
    for _, zone in ipairs(Config.Zones) do
        if #(coords - zone.coords) <= zone.radius then
            return zone.id
        end
    end

    return nil
end

currentPlayerZoneId = function()
    return zoneIdForCoords(GetEntityCoords(PlayerPedId()))
end

local function updateGangMemberBlips()
    local currentZone = currentPlayerZoneId()
    local myServerId = GetPlayerServerId(PlayerId())

    for serverId, info in pairs(gangMemberZones) do
        if serverId == myServerId or not currentZone or not myGang or info.gang ~= myGang or info.zoneId ~= currentZone then
            removeGangMemberBlip(serverId)
        else
            local player = GetPlayerFromServerId(serverId)
            if player == -1 then
                removeGangMemberBlip(serverId)
            else
                local ped = GetPlayerPed(player)
                if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
                    if gangMemberBlipPeds[serverId] and gangMemberBlipPeds[serverId] ~= ped then
                        removeGangMemberBlip(serverId)
                    end
                    addGangMemberBlip(serverId, ped)
                else
                    removeGangMemberBlip(serverId)
                end
            end
        end
    end

    refreshRecruitedPedBlips()
end

local function shouldShowZoneEvent(zoneId, gangName, otherGang)
    if not myGang or (myGang ~= gangName and myGang ~= otherGang) then
        return false
    end

    local zone = getZoneConfig(zoneId)
    return zone ~= nil and isPlayerInZone(zone)
end

isInvolvedGang = function(gangName, otherGang)
    return myGang ~= nil and (myGang == gangName or myGang == otherGang)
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
                    if distance < bestDistance and not isClaimedByOtherRecruiter(ped) then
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
    local meta = getGangNpcMeta(ped)
    return meta
        and meta.owner == myGang
        and meta.status == 'ambient'
        and DoesEntityExist(ped)
        and not IsPedDeadOrDying(ped, true)
        and not isClaimedByOtherRecruiter(ped)
end

local function configureBodyguardPed(ped)
    local meta = pedMeta[ped] or {}
    pedMeta[ped] = meta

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
    SetPedNeverLeavesGroup(ped, false)
    RemovePedFromGroup(ped)
end

local function makePedFollowPlayer(ped)
    local meta = pedMeta[ped] or {}
    pedMeta[ped] = meta

    if not requestEntityControl(ped, 500) then
        meta.nextFollowAt = 0
        return false
    end

    configureBodyguardPed(ped)

    if not meta.nextFollowAt or GetGameTimer() >= meta.nextFollowAt then
        TaskFollowToOffsetOfEntity(ped, PlayerPedId(), 0.0, -2.0, 0.0, 2.2, -1, 3.0, true)
        meta.nextFollowAt = GetGameTimer() + (Config.Bodyguard.followRefreshMs or 2500)
    end

    meta.groupId = nil
    meta.intent = 'follow_owner'
    return true
end

local function syncBodyguardWeapon(ped, meta, hasEnemy)
    if Config.Bodyguard.syncWeaponWithOwner == false or hasEnemy then
        return
    end

    local playerWeapon = GetSelectedPedWeapon(PlayerPedId())
    local unarmed = joaat('WEAPON_UNARMED')

    if playerWeapon == unarmed then
        if GetSelectedPedWeapon(ped) ~= unarmed then
            SetCurrentPedWeapon(ped, unarmed, true)
        end
        meta.weaponHolstered = true
        return
    end

    if meta.weaponHolstered or GetSelectedPedWeapon(ped) == unarmed then
        if meta.combatWeaponHash and HasPedGotWeapon(ped, meta.combatWeaponHash, false) then
            SetCurrentPedWeapon(ped, meta.combatWeaponHash, true)
            SetPedAmmo(ped, meta.combatWeaponHash, 9999)
            SetPedInfiniteAmmo(ped, true, meta.combatWeaponHash)
        else
            armPed(ped, randomFrom(Config.Bodyguard.weapons, 'WEAPON_PISTOL'))
        end
        meta.weaponHolstered = false
    end
end

local function canBodyguardUseVehicle(vehicle)
    if not DoesEntityExist(vehicle) then
        return false
    end

    if Config.Bodyguard.allowLockedVehicles then
        return true
    end

    local lockStatus = GetVehicleDoorLockStatus(vehicle)
    return lockStatus == 0 or lockStatus == 1
end

local function reserveVehicleSeats(vehicle, reservedSeats)
    if not DoesEntityExist(vehicle) then
        return
    end

    local seats = GetVehicleModelNumberOfSeats(GetEntityModel(vehicle))
    for seat = -1, seats - 2 do
        local occupant = GetPedInVehicleSeat(vehicle, seat)
        if occupant and occupant ~= 0 then
            reservedSeats[seat] = occupant
        end
    end
end

local function getFreePassengerSeat(vehicle, reservedSeats)
    if not DoesEntityExist(vehicle) then
        return nil
    end

    local seats = GetVehicleModelNumberOfSeats(GetEntityModel(vehicle))
    for seat = 0, seats - 2 do
        if not reservedSeats[seat] and IsVehicleSeatFree(vehicle, seat) then
            reservedSeats[seat] = true
            return seat
        end
    end

    return nil
end

local function syncBodyguardVehicle(ped, meta, playerVehicle, reservedSeats, hasEnemy)
    if Config.Bodyguard.syncVehicleWithOwner == false or hasEnemy then
        return false
    end

    local now = GetGameTimer()
    local pedVehicle = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or 0

    if playerVehicle == 0 then
        meta.vehicleTarget = nil
        meta.vehicleSeat = nil
        if pedVehicle ~= 0 and Config.Bodyguard.leaveVehicleWhenOwnerExits ~= false and (not meta.nextVehicleAt or now >= meta.nextVehicleAt) then
            requestEntityControl(ped, 500)
            TaskLeaveVehicle(ped, pedVehicle, 0)
            meta.nextVehicleAt = now + (Config.Bodyguard.vehicleRetryMs or 1800)
            meta.intent = 'leave_vehicle'
            return true
        end
        return false
    end

    if pedVehicle == playerVehicle then
        meta.vehicleTarget = playerVehicle
        meta.intent = 'inside_owner_vehicle'
        return true
    end

    if pedVehicle ~= 0 and pedVehicle ~= playerVehicle then
        if not meta.nextVehicleAt or now >= meta.nextVehicleAt then
            requestEntityControl(ped, 500)
            TaskLeaveVehicle(ped, pedVehicle, 0)
            meta.nextVehicleAt = now + (Config.Bodyguard.vehicleRetryMs or 1800)
            meta.intent = 'switch_vehicle'
        end
        return true
    end

    if not canBodyguardUseVehicle(playerVehicle) then
        return false
    end

    local distance = #(GetEntityCoords(ped) - GetEntityCoords(playerVehicle))
    if distance > (Config.Bodyguard.enterVehicleDistance or 45.0) then
        return false
    end

    if meta.nextVehicleAt and now < meta.nextVehicleAt and meta.vehicleTarget == playerVehicle then
        return true
    end

    local seat = getFreePassengerSeat(playerVehicle, reservedSeats)
    if seat == nil then
        return false
    end

    requestEntityControl(ped, 500)
    if Config.Bodyguard.warpIntoVehicle then
        TaskWarpPedIntoVehicle(ped, playerVehicle, seat)
    else
        TaskEnterVehicle(ped, playerVehicle, 10000, seat, 2.0, 1, 0)
    end

    meta.vehicleTarget = playerVehicle
    meta.vehicleSeat = seat
    meta.nextVehicleAt = now + (Config.Bodyguard.vehicleRetryMs or 1800)
    meta.intent = 'enter_owner_vehicle'
    return true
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

local function stopGangFriendlyFire(ped)
    if not DoesEntityExist(ped) or not myGang then
        return
    end

    local meta = getGangNpcMeta(ped)
    if not meta or meta.owner ~= myGang then
        return
    end

    if meta.status == 'recruited' and getRecruitOwnerCitizenId(ped, meta) ~= myCitizenId then
        SetPedAsEnemy(ped, false)
        SetCanAttackFriendly(ped, false, false)
        SetPedCanBeTargettedByPlayer(ped, PlayerId(), false)
        return
    end

    local playerPed = PlayerPedId()
    if IsPedInCombat(ped, playerPed)
        or HasEntityBeenDamagedByEntity(playerPed, ped, true)
        or HasEntityBeenDamagedByEntity(ped, playerPed, true) then
        ClearPedTasks(ped)
        ClearPedSecondaryTask(ped)
        ClearEntityLastDamageEntity(ped)
        ClearEntityLastDamageEntity(playerPed)
    end

    SetPedAsEnemy(ped, false)
    SetCanAttackFriendly(ped, false, false)
    if Config.Gangs[myGang] then
        SetPedRelationshipGroupHash(ped, joaat(Config.Gangs[myGang].relationship))
    end
end

local function protectFriendlyGangNpcs()
    if not myGang then
        return
    end

    for _, ped in ipairs(GetGamePool('CPed')) do
        if ped ~= PlayerPedId() and DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
            stopGangFriendlyFire(ped)
        end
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

local function canBodyguardTargetPed(ped, target, owner, zoneId, maxDistance)
    if target == ped
        or not owner
        or not zoneId
        or not DoesEntityExist(target)
        or IsPedDeadOrDying(target, true) then
        return false
    end

    local meta = getGangNpcMeta(target)
    if not meta or not meta.owner or meta.owner == owner then
        return false
    end

    if meta.zoneId and meta.zoneId ~= zoneId then
        return false
    end

    local distance = #(GetEntityCoords(ped) - GetEntityCoords(target))
    if distance > (maxDistance or Config.Spawn.hostileRange or 70.0) then
        return false
    end

    return HasEntityClearLosToEntity(ped, target, 17), distance
end

local function nearestEnemyNpcInZone(ped, owner, zoneId, maxDistance)
    local bestPed = nil
    local bestDistance = maxDistance or (Config.Spawn.hostileRange or 70.0)

    local function scanList(list)
        for _, target in ipairs(list or {}) do
            local ok, distance = canBodyguardTargetPed(ped, target, owner, zoneId, bestDistance)
            if ok and distance < bestDistance then
                bestPed = target
                bestDistance = distance
            end
        end
    end

    scanList(ambientPeds[zoneId])
    scanList(wavePeds)
    scanList(recruitedPeds)
    scanList(GetGamePool('CPed'))

    return bestPed, bestDistance
end

local function nearestEnemyPlayerInZone(ped, owner, zoneId, maxDistance)
    local bestPed = nil
    local bestDistance = maxDistance or (Config.Spawn.hostileRange or 70.0)
    local myServerId = GetPlayerServerId(PlayerId())

    if not owner or not zoneId then
        return nil, bestDistance
    end

    for serverId, info in pairs(gangMemberZones) do
        if serverId ~= myServerId and info.gang and info.gang ~= owner and info.zoneId == zoneId then
            local player = GetPlayerFromServerId(serverId)
            if player ~= -1 then
                local target = GetPlayerPed(player)
                if DoesEntityExist(target) and not IsPedDeadOrDying(target, true) then
                    local distance = #(GetEntityCoords(ped) - GetEntityCoords(target))
                    if distance < bestDistance and HasEntityClearLosToEntity(ped, target, 17) then
                        bestPed = target
                        bestDistance = distance
                    end
                end
            end
        end
    end

    return bestPed, bestDistance
end

local function nearestBodyguardEnemy(ped, owner, zoneId, maxDistance)
    local npcPed, npcDistance = nearestEnemyNpcInZone(ped, owner, zoneId, maxDistance)
    local playerPed, playerDistance = nearestEnemyPlayerInZone(ped, owner, zoneId, maxDistance)

    if playerPed and (not npcPed or playerDistance <= npcDistance) then
        return playerPed
    end

    return npcPed
end

local function commandBodyguards()
    local playerPed = PlayerPedId()
    local playerVehicle = IsPedInAnyVehicle(playerPed, false) and GetVehiclePedIsIn(playerPed, false) or 0
    local reservedSeats = {}

    if playerVehicle ~= 0 then
        reserveVehicleSeats(playerVehicle, reservedSeats)
    end

    cleanupPedList(recruitedPeds)

    for i = #recruitedPeds, 1, -1 do
        local ped = recruitedPeds[i]
        if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
            local meta = pedMeta[ped] or {}
            pedMeta[ped] = meta
            local ownerCitizenId = getRecruitOwnerCitizenId(ped, meta)

            if ownerCitizenId ~= myCitizenId then
                if NetworkHasControlOfEntity(ped) then
                    ClearPedTasks(ped)
                    ClearPedSecondaryTask(ped)
                    SetPedNeverLeavesGroup(ped, false)
                    RemovePedFromGroup(ped)
                end
                meta.groupId = nil
                table.remove(recruitedPeds, i)
            else
                if requestEntityControl(ped, 350) then
                    meta.status = 'recruited'
                    meta.owner = myGang or meta.owner

                    stopBodyguardFriendlyFire(ped)
                    configureBodyguardPed(ped)

                    local pedCoords = GetEntityCoords(ped)
                    local zoneId = zoneIdForCoords(pedCoords) or currentPlayerZoneId()
                    local enemy = nearestBodyguardEnemy(ped, meta.owner, zoneId, Config.Spawn.hostileRange or 70.0)
                    if enemy then
                        forceCombatPed(ped, enemy)
                        meta.intent = 'combat'
                    end

                    syncBodyguardWeapon(ped, meta, enemy ~= nil)
                    local vehicleBusy = syncBodyguardVehicle(ped, meta, playerVehicle, reservedSeats, enemy ~= nil)

                    local distance = #(pedCoords - GetEntityCoords(playerPed))
                    if not enemy and not vehicleBusy and distance >= (Config.Bodyguard.teleportDistance or 85.0) then
                        SetEntityCoords(ped, GetEntityCoords(playerPed).x + math.random(-2, 2), GetEntityCoords(playerPed).y + math.random(-2, 2), GetEntityCoords(playerPed).z, false, false, false, false)
                        meta.nextFollowAt = 0
                    end

                    if not enemy and not vehicleBusy then
                        makePedFollowPlayer(ped)
                    end
                else
                    meta.nextFollowAt = 0
                end
            end
        end
    end
end

local function finalizeRecruit(ped, claim)
    for _, recruitedPed in ipairs(recruitedPeds) do
        if recruitedPed == ped then
            return
        end
    end

    for zoneId, list in pairs(ambientPeds) do
        for i = #list, 1, -1 do
            if list[i] == ped then
                table.remove(list, i)
            end
        end
    end

    recruitedPeds[#recruitedPeds + 1] = ped
    local currentMeta = getGangNpcMeta(ped)
    local netId = NetworkGetNetworkIdFromEntity(ped)
    if netId and netId ~= 0 and claim then
        setLocalRecruitClaim(netId, claim)
    end
    pedMeta[ped] = pedMeta[ped] or { owner = currentMeta and currentMeta.owner or myGang, zoneId = currentMeta and currentMeta.zoneId or nil }
    pedMeta[ped].status = 'recruited'
    pedMeta[ped].recruitOwnerCitizenId = claim and claim.citizenId or myCitizenId
    pedMeta[ped].recruitOwnerServerId = claim and claim.serverId or GetPlayerServerId(PlayerId())
    setGangNpcState(ped, pedMeta[ped].owner, 'recruited', pedMeta[ped].zoneId)
    reportedDead[ped] = nil
    removePedBlip(ped)
    ClearPedTasksImmediately(ped)
    ClearPedSecondaryTask(ped)
    ClearEntityLastDamageEntity(ped)
    ClearEntityLastDamageEntity(PlayerPedId())
    requestEntityControl(ped, 1000)
    configureBodyguardPed(ped)
    SetPedCanBeTargetted(ped, false)
    SetPedCanBeTargettedByPlayer(ped, PlayerId(), false)
    refreshBodyguardRelationships()
    RemoveAllPedWeapons(ped, true)
    armPed(ped, randomFrom(Config.Bodyguard.weapons, 'WEAPON_PISTOL'))
    makePedFollowPlayer(ped)
    setRecruitedTarget(ped)
    notify(('Membro recrutado. Grupo: %s/%s'):format(#recruitedPeds, Config.RecruitLimit))
end

recruitNearest = function(targetPed)
    if not myGang then
        notify('Voce nao esta em uma gangue.')
        return
    end

    if not myCitizenId then
        notify('Seu identificador ainda nao carregou. Tente novamente em instantes.')
        TriggerServerEvent('gangdomination:server:requestState')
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

    local ownerCitizenId = getRecruitClaim(ped)
    if ownerCitizenId and ownerCitizenId ~= myCitizenId then
        notify('Esse membro ja foi recrutado por outro jogador.')
        return
    end

    local netId = waitForEntityNetId(ped, 1500)
    if not netId or netId == 0 then
        notify('Nao foi possivel vincular esse NPC agora.')
        return
    end

    if pendingRecruitClaims[netId] then
        return
    end

    pendingRecruitClaims[netId] = ped
    local meta = getGangNpcMeta(ped)
    TriggerServerEvent('gangdomination:server:claimRecruit', netId, meta and meta.owner)
end

releaseRecruits = function()
    for _, ped in ipairs(recruitedPeds) do
        if DoesEntityExist(ped) then
            local netId = NetworkGetNetworkIdFromEntity(ped)
            if netId and netId ~= 0 then
                setLocalRecruitClaim(netId, nil)
                TriggerServerEvent('gangdomination:server:releaseRecruit', netId)
            end
            removeTargetFromPed(ped)
            removePedBlip(ped)
            local owner = pedMeta[ped] and pedMeta[ped].owner
            pedMeta[ped] = nil
            if owner and Config.Gangs[owner] then
                SetPedRelationshipGroupHash(ped, joaat(Config.Gangs[owner].relationship))
            end
            setGangNpcState(ped, owner, 'ambient', nil)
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
            local netId = NetworkGetNetworkIdFromEntity(ped)
            if netId and netId ~= 0 then
                setLocalRecruitClaim(netId, nil)
                TriggerServerEvent('gangdomination:server:releaseRecruit', netId)
            end
            removeTargetFromPed(ped)
            reportedDead[ped] = nil
            deadBodyCleanup[ped] = nil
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
    local owner = getZoneOwner(zoneId)
    if myGang and owner == myGang then
        return
    end

    aggroedZones[zoneId] = GetGameTimer() + 120000
    local list = ambientPeds[zoneId]
    if not list then
        return
    end

    setGangPlayerHostility(owner, true)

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
                if myGang and owner == myGang then
                    stopGangFriendlyFire(ped)
                end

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
            scheduleDeadBodyCleanup(ped)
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
            reportedDead[ped] = nil
            pedMeta[ped] = nil
            if not ownedWavePeds[ped] then
                deadBodyCleanup[ped] = nil
            elseif IsPedDeadOrDying(ped, true) then
                scheduleDeadBodyCleanup(ped)
            else
                deadBodyCleanup[ped] = nil
                DeleteEntity(ped)
            end
        end
    end
    for _, vehicle in ipairs(waveVehicles) do
        if DoesEntityExist(vehicle) and ownedWaveVehicles[vehicle] then
            DeleteEntity(vehicle)
        end
    end
    wavePeds = {}
    waveVehicles = {}
    ownedWavePeds = {}
    ownedWaveVehicles = {}
    waveMissingReported = {}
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
    ensureNetworkedEntity(vehicle)
    SetModelAsNoLongerNeeded(hash)
    return vehicle
end

local function getWaveAttackTarget(attack, originCoords)
    if not attack then
        return nil, originCoords
    end

    local zone = getZoneConfig(attack.zoneId)
    local bestPed = nil
    local bestDistance = 999999.0

    local function considerPed(ped)
        if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
            local coords = GetEntityCoords(ped)
            if not zone or #(coords - zone.coords) <= zone.radius then
                local distance = #(originCoords - coords)
                if distance < bestDistance then
                    bestPed = ped
                    bestDistance = distance
                end
            end
        end
    end

    if myGang == attack.attacker then
        considerPed(PlayerPedId())
    end

    for serverId, info in pairs(gangMemberZones) do
        if info.gang == attack.attacker and info.zoneId == attack.zoneId then
            local player = GetPlayerFromServerId(serverId)
            if player ~= -1 then
                considerPed(GetPlayerPed(player))
            end
        end
    end

    if bestPed then
        return bestPed, GetEntityCoords(bestPed)
    end

    return nil, zone and zone.coords or originCoords
end

local function driveWaveVehicleToTarget(ped, vehicle, targetCoords, meta)
    if not DoesEntityExist(vehicle) or GetPedInVehicleSeat(vehicle, -1) ~= ped or not targetCoords then
        return
    end

    local now = GetGameTimer()
    local vehicleCoords = GetEntityCoords(vehicle)
    local distanceToTarget = #(vehicleCoords - targetCoords)

    if not meta.lastDriveCoords or #(vehicleCoords - meta.lastDriveCoords) >= (Config.Waves.stuckDistance or 4.0) then
        meta.lastDriveCoords = vehicleCoords
        meta.driveStuckSince = now
    elseif not meta.driveStuckSince then
        meta.driveStuckSince = now
    end

    if distanceToTarget > (Config.Waves.dismountDistance or 45.0)
        and meta.driveStuckSince
        and now - meta.driveStuckSince >= (Config.Waves.stuckFallbackMs or 12000) then
        local fallbackCoords, fallbackHeading = roadPointAround(targetCoords, Config.Waves.fallbackRoadDistance or 38.0, (Config.Waves.fallbackRoadDistance or 38.0) + 22.0)
        requestEntityControl(vehicle, 500)
        SetEntityCoords(vehicle, fallbackCoords.x, fallbackCoords.y, fallbackCoords.z, false, false, false, false)
        SetEntityHeading(vehicle, fallbackHeading or GetEntityHeading(vehicle))
        SetVehicleOnGroundProperly(vehicle)
        meta.lastDriveCoords = fallbackCoords
        meta.driveStuckSince = now
        meta.nextDriveUpdate = 0
    end

    if meta.nextDriveUpdate and now < meta.nextDriveUpdate then
        return
    end

    TaskVehicleDriveToCoordLongrange(ped, vehicle, targetCoords.x, targetCoords.y, targetCoords.z, Config.Waves.vehicleCruiseSpeed or 24.0, 786603, Config.Waves.arrivalRadius or 18.0)
    meta.nextDriveUpdate = now + (Config.Waves.driveRepathMs or 2500)
end

local function moveWavePedOnFoot(ped, targetPed, targetCoords, meta)
    if targetPed and #(GetEntityCoords(ped) - GetEntityCoords(targetPed)) < (Config.CombatAI.maxDistance or 120.0) then
        forceCombatPed(ped, targetPed)
        return
    end

    if not targetCoords then
        return
    end

    local now = GetGameTimer()
    if meta.nextFootMoveAt and now < meta.nextFootMoveAt then
        return
    end

    TaskGoStraightToCoord(ped, targetCoords.x, targetCoords.y, targetCoords.z, 2.4, -1, 0.0, 0.0)
    meta.nextFootMoveAt = now + (Config.CombatAI.repathMs or 5000)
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
    local pedNetIds = {}
    local vehicleNetIds = {}

    for vehicleIndex = 1, vehicleCount do
        if spawned >= pedCount then
            break
        end

        local spawnCoords, heading = roadPointAround(zone.coords, Config.Waves.spawnDistance * 0.75, Config.Waves.spawnDistance)
        local vehicleModel = Config.Waves.vehicleModels[math.random(#Config.Waves.vehicleModels)]
        local vehicle = spawnAttackVehicle(vehicleModel, spawnCoords, heading)

        if vehicle then
            waveVehicles[#waveVehicles + 1] = vehicle
            ownedWaveVehicles[vehicle] = true
            local vehicleNetId = waitForEntityNetId(vehicle, 1000)
            if vehicleNetId then
                vehicleNetIds[#vehicleNetIds + 1] = vehicleNetId
            end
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
                        local _, targetCoords = getWaveAttackTarget(attack, spawnCoords)
                        pedMeta[ped] = { nextDriveUpdate = 0 }
                        driveWaveVehicleToTarget(ped, vehicle, targetCoords, pedMeta[ped])
                    end
                end
                wavePeds[#wavePeds + 1] = ped
                ownedWavePeds[ped] = true
                pedMeta[ped] = pedMeta[ped] or {}
                pedMeta[ped].zoneId = attack.zoneId
                pedMeta[ped].owner = attack.defender
                pedMeta[ped].status = 'wave'
                pedMeta[ped].attacker = attack.attacker
                pedMeta[ped].convoy = vehicle
                setGangNpcState(ped, attack.defender, 'wave', attack.zoneId)
                reportedDead[ped] = { zoneId = attack.zoneId, owner = attack.defender, type = 'wave' }
                refreshWavePedBlip(ped, pedMeta[ped])
                local pedNetId = waitForEntityNetId(ped, 1000)
                if pedNetId then
                    pedNetIds[#pedNetIds + 1] = pedNetId
                end
                spawned = spawned + 1
            end
        end
    end

    while spawned < pedCount do
        local coords = roadPointAround(zone.coords, Config.Waves.spawnDistance * 0.75, Config.Waves.spawnDistance)
        local ped = createGangPed(attack.defender, coords, nil, false)
        if ped then
            wavePeds[#wavePeds + 1] = ped
            ownedWavePeds[ped] = true
            pedMeta[ped] = { zoneId = attack.zoneId, owner = attack.defender, status = 'wave', attacker = attack.attacker }
            setGangNpcState(ped, attack.defender, 'wave', attack.zoneId)
            local targetPed = getWaveAttackTarget(attack, GetEntityCoords(ped))
            if targetPed then
                forceCombatPed(ped, targetPed)
            end
            reportedDead[ped] = { zoneId = attack.zoneId, owner = attack.defender, type = 'wave' }
            refreshWavePedBlip(ped, pedMeta[ped])
            local pedNetId = waitForEntityNetId(ped, 1000)
            if pedNetId then
                pedNetIds[#pedNetIds + 1] = pedNetId
            end
            spawned = spawned + 1
        else
            break
        end
    end

    if #pedNetIds > 0 or #vehicleNetIds > 0 then
        TriggerServerEvent('gangdomination:server:waveSpawned', attack.zoneId, attack.wave, pedNetIds, vehicleNetIds)
    end
end

local function updateWaveCombat()
    for i = #wavePeds, 1, -1 do
        local ped = wavePeds[i]
        local meta = pedMeta[ped] or {}

        if ownedWavePeds[ped] and not DoesEntityExist(ped) then
            if not waveMissingReported[ped] and meta.zoneId then
                waveMissingReported[ped] = true
                TriggerServerEvent('gangdomination:server:waveNpcKilled', meta.zoneId)
            end
            removePedBlip(ped)
            reportedDead[ped] = nil
            pedMeta[ped] = nil
            table.remove(wavePeds, i)
        elseif DoesEntityExist(ped) and IsPedDeadOrDying(ped, true) then
            removePedBlip(ped)
            table.remove(wavePeds, i)
        elseif DoesEntityExist(ped) then
            refreshWavePedBlip(ped, meta)
            stopGangFriendlyFire(ped)
        end

        if ownedWavePeds[ped] and DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
            local meta = pedMeta[ped] or {}
            pedMeta[ped] = meta
            local attack = state.attacks and state.attacks[meta.zoneId]
            local targetPed, targetCoords = getWaveAttackTarget(attack or {
                zoneId = meta.zoneId,
                attacker = meta.attacker,
                defender = meta.owner
            }, GetEntityCoords(ped))
            local distance = targetCoords and #(GetEntityCoords(ped) - targetCoords) or 999999.0

            if IsPedInAnyVehicle(ped, false) and distance <= (Config.Waves.dismountDistance or 45.0) then
                TaskLeaveVehicle(ped, GetVehiclePedIsIn(ped, false), 256)
                SetBlockingOfNonTemporaryEvents(ped, false)
            elseif IsPedInAnyVehicle(ped, false) then
                local vehicle = GetVehiclePedIsIn(ped, false)
                driveWaveVehicleToTarget(ped, vehicle, targetCoords, meta)
            elseif distance > (Config.Waves.footRunDistance or 35.0) or not targetPed then
                moveWavePedOnFoot(ped, targetPed, targetCoords, meta)
            else
                forceCombatPed(ped, targetPed)
            end
        end
    end
end

RegisterNetEvent('gangdomination:client:claimRecruitResult', function(success, netId, claim, reason)
    local ped = pendingRecruitClaims[netId]
    pendingRecruitClaims[netId] = nil

    if not success then
        notify(reason == 'claimed' and 'Esse membro ja foi recrutado por outro jogador.' or 'Nao foi possivel recrutar esse membro.')
        return
    end

    if not DoesEntityExist(ped) then
        ped = NetworkGetEntityFromNetworkId(netId)
    end

    if not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then
        TriggerServerEvent('gangdomination:server:releaseRecruit', netId)
        return
    end

    cleanupPedList(recruitedPeds)
    if #recruitedPeds >= Config.RecruitLimit then
        TriggerServerEvent('gangdomination:server:releaseRecruit', netId)
        notify(('Limite de recrutamento atingido (%s NPCs).'):format(Config.RecruitLimit))
        return
    end

    local ownerCitizenId = getRecruitClaim(ped)
    if ownerCitizenId and ownerCitizenId ~= myCitizenId then
        notify('Esse membro ja foi recrutado por outro jogador.')
        return
    end

    finalizeRecruit(ped, claim)
end)

RegisterNetEvent('gangdomination:client:recruitClaimState', function(netId, claim)
    setLocalRecruitClaim(netId, claim)

    local ped = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if not DoesEntityExist(ped) then
        return
    end

    if claim and claim.citizenId ~= myCitizenId then
        for i = #recruitedPeds, 1, -1 do
            if recruitedPeds[i] == ped then
                table.remove(recruitedPeds, i)
            end
        end

        if NetworkHasControlOfEntity(ped) then
            ClearPedTasks(ped)
            ClearPedSecondaryTask(ped)
            SetPedNeverLeavesGroup(ped, false)
            RemovePedFromGroup(ped)
        end
        if pedMeta[ped] then
            pedMeta[ped].groupId = nil
            pedMeta[ped].intent = 'claimed_by_other'
            pedMeta[ped].recruitOwnerCitizenId = claim.citizenId
            pedMeta[ped].recruitOwnerServerId = claim.serverId
        end
    end
end)

RegisterNetEvent('gangdomination:client:state', function(newState, gang, isBoss, citizenId)
    state = newState or state
    local previousGang = myGang
    if gang ~= nil then
        myGang = gang
    end
    myGangBoss = isBoss == true
    myCitizenId = citizenId or myCitizenId
    if previousGang and previousGang ~= myGang then
        cleanupGangMemberBlips()
    end
    refreshBodyguardRelationships()
    refreshTrackedNpcBlips()
    rebuildBlips()
end)

RegisterNetEvent('gangdomination:client:memberZone', function(serverId, gangName, zoneId)
    serverId = tonumber(serverId)
    if not serverId or serverId == GetPlayerServerId(PlayerId()) then
        return
    end

    if gangName and zoneId then
        gangMemberZones[serverId] = { gang = gangName, zoneId = zoneId }
    else
        gangMemberZones[serverId] = nil
        removeGangMemberBlip(serverId)
    end

    updateGangMemberBlips()
end)

local function hasWavePed(ped)
    for _, existingPed in ipairs(wavePeds) do
        if existingPed == ped then
            return true
        end
    end

    return false
end

local function trackWavePedNetId(attack, netId)
    CreateThread(function()
        local timeout = GetGameTimer() + 5000
        local ped = NetworkGetEntityFromNetworkId(netId)

        while (not DoesEntityExist(ped)) and GetGameTimer() < timeout do
            Wait(100)
            ped = NetworkGetEntityFromNetworkId(netId)
        end

        local currentAttack = state.attacks and state.attacks[attack.zoneId]
        if not currentAttack
            or currentAttack.wave ~= attack.wave
            or not DoesEntityExist(ped)
            or hasWavePed(ped) then
            return
        end

        wavePeds[#wavePeds + 1] = ped
        pedMeta[ped] = { zoneId = attack.zoneId, owner = attack.defender, status = 'wave' }
        refreshWavePedBlip(ped, pedMeta[ped])
    end)
end

RegisterNetEvent('gangdomination:client:waveEntities', function(attack, pedNetIds, vehicleNetIds)
    if not attack or not isInvolvedGang(attack.attacker, attack.defender) then
        return
    end

    for _, netId in ipairs(pedNetIds or {}) do
        trackWavePedNetId(attack, netId)
    end

    for _, netId in ipairs(vehicleNetIds or {}) do
        local vehicle = NetworkGetEntityFromNetworkId(netId)
        if DoesEntityExist(vehicle) then
            waveVehicles[#waveVehicles + 1] = vehicle
        end
    end
end)

RegisterNetEvent('p_ambulancejob/onDeathStateChange', function(deathType)
    setMedicalDeathState(deathType ~= nil and deathType ~= 'none', deathType or 'none')
end)

RegisterNetEvent('gangdomination:client:attackAbandonTimer', function(zoneId, remaining, attackerGang)
    if remaining == nil then
        attackAbandonTimers[zoneId] = nil
        return
    end

    if not shouldShowZoneEvent(zoneId, attackerGang) then
        attackAbandonTimers[zoneId] = nil
        return
    end

    attackAbandonTimers[zoneId] = {
        remaining = math.max(0, math.floor(remaining)),
        gang = attackerGang,
        expiresAt = GetGameTimer() + 1500
    }
end)

RegisterNetEvent('gangdomination:client:killProgress', function(zoneId, attackerGang, defenderGang, count, required)
    if not isInvolvedGang(attackerGang, defenderGang) then
        return
    end

    local zone = getZoneConfig(zoneId)
    notify(('Dominacao em %s: %s/%s defensores eliminados.'):format(zone and zone.label or zoneId, count, required))
end)

RegisterNetEvent('gangdomination:client:attackStarted', function(attack)
    state.attacks[attack.zoneId] = attack
    rebuildBlips()

    local zone = getZoneConfig(attack.zoneId)
    if isInvolvedGang(attack.attacker, attack.defender) then
        notify(('A zona %s esta sob ataque! Onda 1/%s iniciada.'):format(zone and zone.label or attack.zoneId, Config.RequiredWaves))
    end

    if attack.host == GetPlayerServerId(PlayerId()) then
        spawnWave(attack)
    end
end)

RegisterNetEvent('gangdomination:client:nextWaveAnnounced', function(attack)
    if not isInvolvedGang(attack.attacker, attack.defender) then
        return
    end

    local zone = getZoneConfig(attack.zoneId)
    notify(('Ataque em %s: onda %s/%s a caminho.'):format(zone and zone.label or attack.zoneId, attack.wave, Config.RequiredWaves))
end)

RegisterNetEvent('gangdomination:client:nextWave', function(attack)
    Wait(Config.Waves.delayBetweenWavesMs)
    spawnWave(attack)
end)

RegisterNetEvent('gangdomination:client:hostAssigned', function(attack)
    spawnWave(attack)
end)

RegisterNetEvent('gangdomination:client:waveProgress', function(zoneId, attackerGang, defenderGang, wave, kills, required)
    local zone = getZoneConfig(zoneId)
    if isInvolvedGang(attackerGang, defenderGang) then
        notify(('Onda %s em %s: %s/%s inimigos eliminados.'):format(wave, zone and zone.label or zoneId, kills, required))
    end
    debugLog(('wave progress %s %s/%s'):format(zone and zone.label or zoneId, kills, required))
end)

RegisterNetEvent('gangdomination:client:attackEnded', function(zoneId, success, gangName, reason, attackerGang, defenderGang)
    local showEvent = isInvolvedGang(attackerGang or gangName, defenderGang)
    state.attacks[zoneId] = nil
    attackAbandonTimers[zoneId] = nil
    cleanupWaves()
    rebuildBlips()

    local zone = getZoneConfig(zoneId)
    if success then
        cleanupAmbientZone(zoneId)
        if showEvent then
            notify(('%s foi dominada por %s.'):format(zone and zone.label or zoneId, Config.Gangs[gangName].label))
        end
    else
        if showEvent then
            notify(('Ataque em %s falhou (%s).'):format(zone and zone.label or zoneId, reason or 'falhou'))
        end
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
        registerGlobalRecruitTarget()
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
    local lastReportedZone = false

    while true do
        Wait(Config.Blips.gangMemberUpdateMs or 1500)

        local zoneId = myGang and currentPlayerZoneId() or nil
        if zoneId ~= lastReportedZone then
            lastReportedZone = zoneId
            TriggerServerEvent('gangdomination:server:memberZone', zoneId)
        end

        updateGangMemberBlips()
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
            if not attack or attack.attacker ~= myGang or now > timer.expiresAt or not shouldShowZoneEvent(zoneId, timer.gang or attack.attacker) then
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
        protectFriendlyGangNpcs()
        reportDeadPeds()
        cleanupDeadPedBlips()
        cleanupDueDeadBodies()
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
    cleanupGangMemberBlips()
    cleanupWaves()
    deleteRecruits()
end)
