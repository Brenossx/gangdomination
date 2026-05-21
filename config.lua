Config = {}

Config.Debug = false

Config.StateFile = 'data/zones.json'

Config.UseAceFallback = true
Config.GangAcePrefix = 'gangdomination.gang.'

Config.Framework = 'auto' -- auto, qb, qbox, esx, standalone

Config.Commands = {
    enabled = false,
    recruit = 'recrutar',
    release = 'dispensar',
    territory = 'territorios'
}

Config.Target = {
    enabled = true,
    distance = 2.2,
    recruitIcon = 'fa-solid fa-user-plus',
    releaseIcon = 'fa-solid fa-user-minus'
}

Config.RecruitLimit = 4
Config.RequiredNpcKills = 4
Config.RequiredWaves = 4
Config.AttackTimeoutMinutes = 12
Config.AttackNoAttackerSeconds = 60
Config.DeadBodyCleanupMs = 600000

Config.Blips = {
    territoryStyle = 'radius', -- area = GTA SA style rectangle, radius = classic circle
    territoryAlpha = 92,
    territoryAreaWidth = 260.0,
    territoryAreaHeight = 260.0,
    attackColor = 1,
    attackBlinkMs = 650,
    attackAlpha = 140,
    enemySprite = 1,
    enemyColor = 1,
    enemyScale = 0.55,
    gangMemberSprite = 1,
    gangMemberColor = 3,
    gangMemberScale = 0.68,
    gangMemberUpdateMs = 1500
}

Config.Bodyguard = {
    updateTickMs = 1000,
    followRefreshMs = 2500,
    groupSeparationRange = 35.0,
    groupFormation = 0,
    groupSpacing = 2.0,
    teleportDistance = 85.0,
    syncWeaponWithOwner = true,
    syncVehicleWithOwner = true,
    enterVehicleDistance = 45.0,
    vehicleRetryMs = 1800,
    leaveVehicleWhenOwnerExits = true,
    warpIntoVehicle = false,
    allowLockedVehicles = false,
    weapons = {
        'WEAPON_PISTOL',
        'WEAPON_COMBATPISTOL',
        'WEAPON_MICROSMG',
        'WEAPON_MACHINEPISTOL',
        'WEAPON_MINISMG',
        'WEAPON_SMG',
        'WEAPON_SAWNOFFSHOTGUN'
    }
}

Config.CombatAI = {
    repathMs = 5000,
    tacticalTickMs = 1600,
    maxDistance = 120.0,
    closeRange = 18.0,
    midRange = 42.0,
    allyRadius = 22.0,
    clusterRadius = 4.0,
    coverHealthRatio = 0.45,
    defensiveHealthRatio = 0.65,
    coverDurationMs = 2600,
    pressureAdvantage = 2,
    accuracy = 38
}

Config.Spawn = {
    ambientMinPerZone = 10,
    ambientMaxPerZone = 28,
    ambientPedsPer100m = 10,
    ambientSpawnDistance = 300.0,
    ambientDespawnDistance = 420.0,
    ambientMinDistanceFromPlayer = 45.0,
    ambientSpawnAttempts = 32,
    ambientSpawnBatch = 6,
    ambientAvoidVisibleSpawn = true,
    ambientAllowVisibleFallback = true,
    ambientVisibleCheckRadius = 9.0,
    maxSpawnHeightDelta = 7.5,
    minDistanceFromRoad = 0.0,
    preferSidewalkSpawn = true,
    useZoneSpawnPoints = true,
    allowRoadFallback = false,
    groupMemberSpacing = 2.6,
    groupMemberMinDistance = 1.45,
    groupCenterMinDistance = 38.0,
    sidewalkSearchRadius = 18.0,
    ambientTickMs = 5000,
    hostileRange = 70.0,
    aimRetaliationRange = 55.0,
    meleeRetaliationRange = 4.0,
    harassmentRange = 5.0,
    vehicleHarassmentRange = 10.0,
    civilianRetaliationShotRange = 45.0,
    gunshotScanTickMs = 100,
    conversationGroupSizes = { 2, 2, 3, 4, 4, 5 },
    conversationGroupSize = 4,
    conversationGroupChance = 52,
    sentinelChance = 45,
    sentinelMinZoneRadius = 0.35,
    sentinelMaxZoneRadius = 0.92,
    sentinelWanderRadius = 95.0,
    conversationScenarios = {
        'WORLD_HUMAN_HANG_OUT_STREET',
        'WORLD_HUMAN_SMOKING',
        'WORLD_HUMAN_STAND_MOBILE'
    },
    civilianRetaliationWeapons = {
        'WEAPON_PISTOL',
        'WEAPON_COMBATPISTOL',
        'WEAPON_MICROSMG',
        'WEAPON_MACHINEPISTOL',
        'WEAPON_MINISMG',
        'WEAPON_SMG',
        'WEAPON_SAWNOFFSHOTGUN'
    },
    ambientWeapons = {
        'WEAPON_PISTOL',
        'WEAPON_COMBATPISTOL',
        'WEAPON_MICROSMG',
        'WEAPON_MACHINEPISTOL',
        'WEAPON_MINISMG',
        'WEAPON_SMG',
        'WEAPON_SAWNOFFSHOTGUN'
    }
}

Config.Appearance = {
    enabled = true,
    skinToneRange = { 0, 11 },
    faceParents = { 0, 1, 2, 3, 4, 5, 8, 10, 12, 13, 16, 18, 20, 21, 22, 24, 25, 26, 31, 33, 34, 35, 36, 37, 42, 43, 44 },
    faceShapeMix = { 0.18, 0.82 },
    faceSkinMix = { 0.12, 0.88 },
    faceFeatureRange = { -0.85, 0.85 },
    strongFeatureChance = 28,
    maleHair = { 0, 1, 2, 3, 4, 5, 8, 9, 12, 15, 18, 19, 20, 21, 22, 24, 30, 31, 32, 33, 34, 36, 37, 38, 43, 45, 73, 76 },
    femaleHair = { 0, 1, 2, 3, 4, 7, 9, 11, 12, 15, 18, 21, 22, 27, 31, 33, 34, 37, 38, 39, 40, 45, 48, 52, 53, 59, 76 },
    hairTextures = { 0, 1, 2 },
    hairColors = { 0, 1, 2, 3, 4, 5, 8, 9, 10, 11 },
    naturalHairColors = { 0, 1, 2, 3, 4, 5, 8, 9, 10, 11 },
    dyedHairChance = 0,
    eyeColors = { 0, 1, 2, 3, 4, 5, 6, 8 },
    eyebrowChance = 96,
    eyebrowStyles = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 17, 19, 21 },
    beardChance = 72,
    beardStyles = { 0, 1, 2, 3, 5, 6, 7, 10, 11, 16, 18, 20, 21, 22, 24, 28 },
    chestHairChance = 28,
    chestHairStyles = { 0, 1, 2, 3, 4, 5, 6, 7, 8 },
    blemishChance = 32,
    ageingChance = 18,
    complexionChance = 38,
    sunDamageChance = 24,
    moleChance = 30,
    bodyBlemishChance = 20,
    blushChance = 18,
    makeupChance = 42,
    lipstickChance = 24,
    tattooChance = 38,
    maxTattoos = 3,
    tattoos = {
        male = {
            { collection = 'mpbeach_overlays', overlay = 'MP_Bea_M_Head_000' },
            { collection = 'mpbeach_overlays', overlay = 'MP_Bea_M_Head_001' },
            { collection = 'mpbeach_overlays', overlay = 'MP_Bea_M_Head_002' },
            { collection = 'multiplayer_overlays', overlay = 'FM_Tat_Award_M_000' },
            { collection = 'multiplayer_overlays', overlay = 'FM_Tat_Award_M_003' },
            { collection = 'mpbiker_overlays', overlay = 'MP_MP_Biker_Tat_000_M' }
        },
        female = {
            { collection = 'multiplayer_overlays', overlay = 'FM_Tat_Award_F_000' },
            { collection = 'multiplayer_overlays', overlay = 'FM_Tat_Award_F_003' },
            { collection = 'mpbiker_overlays', overlay = 'MP_MP_Biker_Tat_000_F' }
        }
    }
}

Config.Waves = {
    delayBetweenWavesMs = 12000,
    spawnDistance = 145.0,
    dismountDistance = 45.0,
    arrivalRadius = 18.0,
    vehicleCruiseSpeed = 24.0,
    driveRepathMs = 1600,
    stuckCheckMs = 2500,
    stuckDistance = 4.0,
    stuckFallbackMs = 12000,
    fallbackRoadDistance = 38.0,
    footRunDistance = 35.0,
    pedsPerWave = { 4, 5, 6, 8 },
    vehiclesPerWave = { 1, 1, 2, 2 },
    vehicleModels = { 'primo', 'buccaneer', 'manana', 'emperor' },
    weapons = { 'WEAPON_PISTOL', 'WEAPON_MICROSMG', 'WEAPON_SAWNOFFSHOTGUN' }
}

Config.Relationships = {
    civilianGang = 'PLAYER'
}

Config.ClothingComponents = {
    face = 0,
    mascara = 1,
    hair = 2,
    cabelo = 2,
    maos = 3,
    arms = 3,
    torso = 3,
    calca = 4,
    pants = 4,
    legs = 4,
    mochila = 5,
    bag = 5,
    sapato = 6,
    shoes = 6,
    acessorio = 7,
    accessory = 7,
    camisa = 8,
    tshirt = 8,
    undershirt = 8,
    colete = 9,
    armor = 9,
    adesivo = 10,
    decals = 10,
    jaqueta = 11,
    jacket = 11,
    top = 11
}

Config.ClothingProps = {
    chapeu = 0,
    hat = 0,
    oculos = 1,
    glasses = 1,
    orelha = 2,
    ear = 2,
    relogio = 6,
    watch = 6,
    pulseira = 7,
    bracelet = 7
}

-- Para usar packs de roupa sem misturar pecas, coloque conjuntos completos em:
-- Config.Gangs.<gang>.outfits.male.variants / female.variants.
-- Cada variant precisa trazer camisa/calca/jaqueta/sapato/etc do mesmo conjunto.
-- Exemplo:
-- variants = {
--     {
--         components = {
--             maos = { drawable = 0, texture = 0 },
--             calca = { drawable = 123, texture = 0 },
--             sapato = { drawable = 45, texture = 0 },
--             camisa = { drawable = 15, texture = 0 },
--             jaqueta = { drawable = 220, texture = 0 }
--         },
--         props = {
--             chapeu = { drawable = -1, texture = 0 }
--         }
--     }
-- }

local function normalizeGangName(value)
    if type(value) ~= 'string' or value == '' then
        return nil
    end

    value = value:lower()
    if Config.Gangs[value] then
        return value
    end

    return nil
end

local function getLastGradeName(jobOrGang)
    if type(jobOrGang) ~= 'table' then
        return nil
    end

    local grades = jobOrGang.grades
    if type(grades) ~= 'table' then
        return nil
    end

    local bestGrade = nil
    local bestGradeName = nil
    for grade, data in pairs(grades) do
        local gradeNumber = tonumber(grade)
        if gradeNumber and (not bestGrade or gradeNumber > bestGrade) then
            bestGrade = gradeNumber
            bestGradeName = type(data) == 'table' and (data.name or data.label) or data
        end
    end

    return bestGradeName
end

local function getGangFromQbLike(source, exportName)
    if GetResourceState(exportName) ~= 'started' then
        return nil
    end

    local ok, core = pcall(function()
        return exports[exportName]:GetCoreObject()
    end)

    local player = nil
    if ok and core and core.Functions then
        player = core.Functions.GetPlayer(source)
    else
        local exportOk, exportPlayer = pcall(function()
            return exports[exportName]:GetPlayer(source)
        end)
        if exportOk then
            player = exportPlayer
        end
    end

    local data = player and player.PlayerData
    if not data then
        return nil
    end

    local gang = data.gang
    local gangName = normalizeGangName(gang and gang.name)
    if gangName then
        local grade = gang.grade
        local gradeLevel = 0
        if type(grade) == 'table' then
            gradeLevel = tonumber(grade.level or grade.grade or grade.name) or 0
        else
            gradeLevel = tonumber(grade) or 0
        end

        local bossGrade = tonumber(Config.Gangs[gangName].bossGrade)
        local lastGradeName = getLastGradeName(gang)
        local currentGradeName = type(grade) == 'table' and grade.name or nil
        local isBoss = gang.isboss == true or (bossGrade and gradeLevel >= bossGrade) or (lastGradeName and currentGradeName == lastGradeName)
        return gangName, isBoss
    end

    return nil
end

local function getGangFromEsx(source)
    if GetResourceState('es_extended') ~= 'started' then
        return nil
    end

    local ok, esx = pcall(function()
        return exports.es_extended:getSharedObject()
    end)
    if not ok or not esx then
        return nil
    end

    local player = esx.GetPlayerFromId(source)
    local job = player and player.getJob and player.getJob()
    local gangName = normalizeGangName(job and job.name)
    if gangName then
        local grade = tonumber(job.grade) or 0
        local bossGrade = tonumber(Config.Gangs[gangName].bossGrade)
        local isBoss = (bossGrade and grade >= bossGrade) or job.grade_name == 'boss' or job.grade_name == 'chefe'
        return gangName, isBoss
    end

    return nil
end

-- Replace this function with your framework logic if needed.
-- Return gangName, isBoss for gang members. Return nil/false for players without a gang.
function Config.GetPlayerGang(source)
    local stateGang = Player(source).state.gang
    if type(stateGang) == 'table' then
        local gangName = normalizeGangName(stateGang.name or stateGang.id)
        if gangName then
            return gangName, stateGang.isboss == true or stateGang.boss == true or stateGang.grade == 'boss' or stateGang.grade == 'chefe'
        end
    end
    if type(stateGang) == 'string' and stateGang ~= '' then
        local gangName = normalizeGangName(stateGang)
        if gangName then
            return gangName, false
        end
    end

    if Config.Framework == 'auto' or Config.Framework == 'qb' then
        local gangName, isBoss = getGangFromQbLike(source, 'qb-core')
        if gangName then
            return gangName, isBoss
        end
    end

    if Config.Framework == 'auto' or Config.Framework == 'qbox' then
        local gangName, isBoss = getGangFromQbLike(source, 'qbx_core')
        if gangName then
            return gangName, isBoss
        end
    end

    if Config.Framework == 'auto' or Config.Framework == 'esx' then
        local gangName, isBoss = getGangFromEsx(source)
        if gangName then
            return gangName, isBoss
        end
    end

    if Config.UseAceFallback then
        for gangName in pairs(Config.Gangs) do
            if IsPlayerAceAllowed(source, Config.GangAcePrefix .. gangName) then
                return gangName, IsPlayerAceAllowed(source, Config.GangAcePrefix .. gangName .. '.boss')
            end
        end
    end

    return nil
end

local function getCitizenIdFromQbLike(source, exportName)
    if GetResourceState(exportName) ~= 'started' then
        return nil
    end

    local ok, core = pcall(function()
        return exports[exportName]:GetCoreObject()
    end)

    local player = nil
    if ok and core and core.Functions then
        player = core.Functions.GetPlayer(source)
    else
        local exportOk, exportPlayer = pcall(function()
            return exports[exportName]:GetPlayer(source)
        end)
        if exportOk then
            player = exportPlayer
        end
    end

    local data = player and player.PlayerData
    return data and (data.citizenid or data.citizenId or data.citizen_id) or nil
end

local function getCitizenIdFromEsx(source)
    if GetResourceState('es_extended') ~= 'started' then
        return nil
    end

    local ok, esx = pcall(function()
        return exports.es_extended:getSharedObject()
    end)
    if not ok or not esx then
        return nil
    end

    local player = esx.GetPlayerFromId(source)
    if not player then
        return nil
    end

    if player.getIdentifier then
        return player.getIdentifier()
    end

    return player.identifier
end

function Config.GetPlayerCitizenId(source)
    local playerState = Player(source).state
    local stateCitizenId = playerState.citizenid or playerState.citizenId or playerState.citizen_id
    if type(stateCitizenId) == 'string' and stateCitizenId ~= '' then
        return stateCitizenId
    end

    if Config.Framework == 'auto' or Config.Framework == 'qb' then
        local citizenId = getCitizenIdFromQbLike(source, 'qb-core')
        if citizenId then
            return citizenId
        end
    end

    if Config.Framework == 'auto' or Config.Framework == 'qbox' then
        local citizenId = getCitizenIdFromQbLike(source, 'qbx_core')
        if citizenId then
            return citizenId
        end
    end

    if Config.Framework == 'auto' or Config.Framework == 'esx' then
        local citizenId = getCitizenIdFromEsx(source)
        if citizenId then
            return citizenId
        end
    end

    return GetPlayerIdentifierByType(source, 'license') or GetPlayerIdentifier(source, 0)
end

Config.Gangs = {
    ballas = {
        label = 'Ballas',
        bossGrade = 4,
        color = 27,
        rgb = { 126, 46, 173 },
        models = { 'mp_m_freemode_01' },
        blipSprite = 84,
        relationship = 'GD_BALLAS',
        outfits = {
            male = {
                variants = {
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 0, texture = 0 },
                            calca = { drawable = 348, texture = 0 },
                            sapato = { drawable = 241, texture = 0 },
                            camisa = { drawable = 286, texture = 0 },
                            colete = { drawable = 137, texture = 0 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 807, texture = 0 }
                        },
                        props = {
                            chapeu = { drawable = 8, texture = 0 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    },
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 5, texture = 0 },
                            calca = { drawable = 347, texture = 1 },
                            sapato = { drawable = 242, texture = 1 },
                            camisa = { drawable = 286, texture = 1 },
                            colete = { drawable = 137, texture = 6 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 804, texture = 1 }
                        },
                        props = {
                            chapeu = { drawable = 8, texture = 0 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    },
                }
            },
            female = {
                variants = {
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 14, texture = 0 },
                            calca = { drawable = 30, texture = 6 },
                            sapato = { drawable = 3, texture = 0 },
                            camisa = { drawable = 2, texture = 0 },
                            colete = { drawable = 0, texture = 0 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 9, texture = 6 }
                        },
                        props = {
                            chapeu = { drawable = 57, texture = 6 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    },
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 14, texture = 0 },
                            calca = { drawable = 30, texture = 0 },
                            sapato = { drawable = 3, texture = 0 },
                            camisa = { drawable = 2, texture = 0 },
                            colete = { drawable = 0, texture = 0 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 9, texture = 6 }
                        },
                        props = {
                            chapeu = { drawable = 57, texture = 0 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    }
                }
            }
        }
    },
    vagos = {
        label = 'Vagos',
        bossGrade = 4,
        color = 5,
        rgb = { 235, 184, 35 },
        models = { 'mp_m_freemode_01' },
        blipSprite = 84,
        relationship = 'GD_VAGOS',
        outfits = {
            male = {
                variants = {
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 0, texture = 0 },
                            calca = { drawable = 348, texture = 0 },
                            sapato = { drawable = 241, texture = 0 },
                            camisa = { drawable = 286, texture = 0 },
                            colete = { drawable = 137, texture = 0 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 807, texture = 0 }
                        },
                        props = {
                            chapeu = { drawable = 8, texture = 0 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    }
                }
            },
            female = {
                variants = {
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 0, texture = 0 },
                            calca = { drawable = 348, texture = 0 },
                            sapato = { drawable = 241, texture = 0 },
                            camisa = { drawable = 286, texture = 0 },
                            colete = { drawable = 137, texture = 0 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 807, texture = 0 }
                        },
                        props = {
                            chapeu = { drawable = 8, texture = 0 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    }
                }
            }
        }
    },
    families = {
        label = 'Families',
        bossGrade = 4,
        color = 25,
        rgb = { 48, 186, 89 },
        models = { 'mp_m_freemode_01' },
        blipSprite = 84,
        relationship = 'GD_FAMILIES',
        outfits = {
            male = {
                variants = {
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 0, texture = 0 },
                            calca = { drawable = 348, texture = 4 },
                            sapato = { drawable = 241, texture = 4 },
                            camisa = { drawable = 286, texture = 4 },
                            colete = { drawable = 137, texture = 2 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 807, texture = 4 }
                        },
                        props = {
                            chapeu = { drawable = 8, texture = 0 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    }
                }
            },
            female = {
                variants = {
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 14, texture = 0 },
                            calca = { drawable = 30, texture = 2 },
                            sapato = { drawable = 3, texture = 0 },
                            camisa = { drawable = 2, texture = 0 },
                            colete = { drawable = 0, texture = 0 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 9, texture = 2 }
                        },
                        props = {
                            chapeu = { drawable = 57, texture = 2 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    },
                    {
                        components = {
                            mascara = { drawable = 0, texture = 0 },
                            maos = { drawable = 14, texture = 0 },
                            calca = { drawable = 30, texture = 0 },
                            sapato = { drawable = 3, texture = 0 },
                            camisa = { drawable = 2, texture = 0 },
                            colete = { drawable = 0, texture = 0 },
                            adesivo = { drawable = 0, texture = 0 },
                            jaqueta = { drawable = 9, texture = 2 }
                        },
                        props = {
                            chapeu = { drawable = 57, texture = 0 },
                            oculos = { drawable = -1, texture = 0 }
                        }
                    }
                }
            }
        }
    }
}

Config.Zones = {
    {
        id = 'grove_street',
        label = 'Grove Street',
        owner = 'families',
        coords = vector3(105.2, -1940.4, 20.8),
        radius = 125.0,
        area = { width = 285.0, height = 210.0, heading = 45.0 }
    },
    {
        id = 'jamestown',
        label = 'Jamestown',
        owner = 'ballas',
        coords = vector3(365.6, -2034.2, 22.4),
        radius = 130.0,
        area = { width = 300.0, height = 220.0, heading = 50.0 }
    },
    {
        id = 'rancho',
        label = 'Rancho',
        owner = 'vagos',
        coords = vector3(420.7, -1560.8, 29.3),
        radius = 145.0,
        area = { width = 300.0, height = 260.0, heading = 15.0 }
    }
}
