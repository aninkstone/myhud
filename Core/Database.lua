local _, NS = ...

local Database = {}
NS.Database = Database

local SCHEMA_VERSION = 15
local activeProfileKey = "DEFAULT"
local activeProfileName = "默认"
local activeClassFile = "WARRIOR"

local EXECUTE_TEMPLATE = [[return function(cfg, state, Compat, frame)
    return Compat.EvaluateThreshold(frame, state, 20, 15, cfg.spell)
end]]

local DEFAULT_CUSTOM_TEMPLATE = [[return function(cfg, state, Compat, frame)
    return Compat.IsSpellUsableAndReady(cfg.spell)
end]]

Database.EXECUTE_TEMPLATE = EXECUTE_TEMPLATE
Database.DEFAULT_CUSTOM_TEMPLATE = DEFAULT_CUSTOM_TEMPLATE

local function EnsureCommonDefaults(it)
    if it.visibility == nil then
        it.visibility = "always"
    end
end

local function EnsureBarDefaults(it)
    EnsureCommonDefaults(it)

    if it.provider == nil or it.provider == "" then
        it.provider = "resource"
    end
    if it.independent == nil then
        it.independent = (it.orientation == "VERTICAL") and true or false
    end
    if it.barStyle == nil then
        it.barStyle = "continuous"
    end
    if it.barTexture == nil then
        it.barTexture = "flat"
    end
    if it.bgAlpha == nil then
        it.bgAlpha = 60
    end
    if it.segments == nil then
        it.segments = 5
    end
    if it.segmentGap == nil then
        it.segmentGap = 2
    end
    if it.iconPosition == nil then
        it.iconPosition = "none"
    end
    if it.auraTarget == nil then
        it.auraTarget = "player_buff"
    end
    if it.spell == nil then
        it.spell = ""
    end
    if it.auraOnlyMine == nil then
        it.auraOnlyMine = true
    end
    if it.barMode == nil then
        it.barMode = "duration_stacks"
    end
    if it.fallbackDuration == nil then
        it.fallbackDuration = 6
    end
    if it.barColor == nil then
        it.barColor = (it.provider == "aura_bar") and "gold" or "auto"
    end
    if it.x == nil then
        it.x = 0
    end
    if it.y == nil then
        it.y = 0
    end
end

local function EnsureUnitFrameDefaults(it)
    EnsureCommonDefaults(it)

    if it.enabled == nil then
        it.enabled = true
    end
    if it.independent == nil then
        it.independent = true
    end
    if it.portraitMode == nil then
        it.portraitMode = "none"
    end
    if it.portraitSide == nil then
        it.portraitSide = "left"
    end
    if it.barTexture == nil then
        it.barTexture = "flat"
    end
    if it.bgAlpha == nil then
        it.bgAlpha = 55
    end
    if it.hpColorMode == nil then
        it.hpColorMode = "auto"
    end
    if it.pwColorMode == nil then
        it.pwColorMode = "auto"
    end
    if it.width == nil then
        it.width = (it.unit == "targettarget") and 150 or 220
    end
    if it.height == nil then
        it.height = (it.unit == "targettarget") and 34 or 44
    end
    if it.powerRatio == nil then
        it.powerRatio = 34
    end
    if it.showPower == nil then
        it.showPower = (it.unit ~= "targettarget")
    end
    if it.showNameLevel == nil then
        it.showNameLevel = true
    end
    if it.showPercent == nil then
        it.showPercent = true
    end
    if it.showValue == nil then
        it.showValue = true
    end
    if it.hideBlizzard == nil then
        it.hideBlizzard = false
    end
    if it.showAuras == nil then
        it.showAuras = (it.unit == "player" or it.unit == "target")
    end
    if it.auraFilterMode == nil then
        if it.unit == "player" then
            it.auraFilterMode = "buffs"
        else
            it.auraFilterMode = "auto"
        end
    end
    if it.auraOnlyMine == nil then
        it.auraOnlyMine = (it.unit ~= "player")
    end
    if it.auraShowTimer == nil then
        it.auraShowTimer = true
    end
    if it.auraSize == nil then
        it.auraSize = 16
    end
    if it.auraFontSize == nil then
        it.auraFontSize = 8
    end
    if it.auraMax == nil then
        it.auraMax = 12
    end
    if it.x == nil then
        it.x = 0
    end
    if it.y == nil then
        it.y = 0
    end
end

local function EnsureCastBarDefaults(it)
    EnsureCommonDefaults(it)

    if it.enabled == nil then
        it.enabled = true
    end
    if it.independent == nil then
        it.independent = true
    end
    if it.hideBlizzard == nil then
        it.hideBlizzard = false
    end
    if it.showIcon == nil then
        it.showIcon = true
    end
    if it.showSpellName == nil then
        it.showSpellName = true
    end
    if it.showTimer == nil then
        it.showTimer = true
    end
    if it.barTexture == nil then
        it.barTexture = "flat_grad"
    end
    if it.bgAlpha == nil then
        it.bgAlpha = 60
    end
    if it.width == nil then
        it.width = 240
    end
    if it.height == nil then
        it.height = 18
    end
    if it.x == nil then
        it.x = 0
    end
    if it.y == nil then
        it.y = (it.unit == "target") and -110 or -270
    end
end

local function AppendDefaultCastBars(items)
    local hasGroup = false
    local hasPlayer = false
    local hasTarget = false

    for i = 1, #items do
        local it = items[i]
        if it.id == "grp_castbars" then
            hasGroup = true
        elseif it.id == "cb_player" then
            hasPlayer = true
        elseif it.id == "cb_target" then
            hasTarget = true
        end
    end

    if not hasGroup then
        table.insert(items, {
            id = "grp_castbars",
            name = "玩家与目标施法条",
            kind = "group",
            category = "castbars",
            isCustom = false,
            layout = "static",
            dynamicLayout = false,
            visibility = "always",
            iconSize = 32,
            spacing = 4,
            collapsed = false,
            x = 0,
            y = 0,
        })
    end

    if not hasPlayer then
        local cb = {
            id = "cb_player",
            name = "玩家施法条",
            kind = "castbar",
            provider = "castbar",
            unit = "player",
            groupId = "grp_castbars",
            x = 0,
            y = -270,
        }
        EnsureCastBarDefaults(cb)
        table.insert(items, cb)
    end

    if not hasTarget then
        local cb = {
            id = "cb_target",
            name = "目标施法条",
            kind = "castbar",
            provider = "castbar",
            unit = "target",
            groupId = "grp_castbars",
            x = 0,
            y = -110,
        }
        EnsureCastBarDefaults(cb)
        table.insert(items, cb)
    end
end

local function EnsureIconDefaults(it)
    EnsureCommonDefaults(it)

    if it.motionStyle == nil then
        it.motionStyle = it.shake and "shake_h" or "none"
    end
    if it.sound == nil then
        it.sound = "none"
    end
    if it.inactiveBehavior == nil then
        it.inactiveBehavior = "hide"
    end
    if it.ignoreUsable == nil then
        it.ignoreUsable = false
    end

    if it.auraTarget == nil then
        local unit = it.auraUnit or "player"
        local filter = it.auraFilter or "HELPFUL"
        if unit == "target" and filter == "HARMFUL" then
            it.auraTarget = "target_debuff"
        elseif unit == "target" and filter == "HELPFUL" then
            it.auraTarget = "target_buff"
        elseif unit == "player" and filter == "HARMFUL" then
            it.auraTarget = "player_debuff"
        else
            it.auraTarget = "player_buff"
        end
    end
    if it.auraOnlyMine == nil then
        it.auraOnlyMine = true
    end

    if not it.customCode or it.customCode == "" then
        it.customCode = DEFAULT_CUSTOM_TEMPLATE
    end

    if it.condLogic == nil then
        it.condLogic = "all"
    end
    if type(it.conditions) ~= "table" then
        it.conditions = {}
    end
end

local function AppendDefaultUnitFrames(items)
    local hasGroup = false
    local hasPlayer = false
    local hasTarget = false
    local hasToT = false

    for i = 1, #items do
        local it = items[i]
        if it.id == "grp_unitframes" then
            hasGroup = true
        elseif it.id == "uf_player" then
            hasPlayer = true
        elseif it.id == "uf_target" then
            hasTarget = true
        elseif it.id == "uf_targettarget" then
            hasToT = true
        end
    end

    if not hasGroup then
        table.insert(items, {
            id = "grp_unitframes",
            name = "角色与目标框体",
            kind = "group",
            category = "unitframes",
            isCustom = false,
            layout = "static",
            dynamicLayout = false,
            visibility = "always",
            iconSize = 32,
            spacing = 4,
            collapsed = false,
            x = 0,
            y = 0,
        })
    end

    if not hasPlayer then
        local uf = {
            id = "uf_player",
            name = "玩家框体",
            kind = "unitframe",
            provider = "unitframe",
            unit = "player",
            enabled = true,
            independent = true,
            portraitMode = "none",
            portraitSide = "left",
            width = 220,
            height = 44,
            powerRatio = 34,
            showPower = true,
            showNameLevel = true,
            showPercent = true,
            showValue = true,
            hideBlizzard = false,
            visibility = "always",
            groupId = "grp_unitframes",
            x = -230,
            y = -160,
        }
        EnsureUnitFrameDefaults(uf)
        table.insert(items, uf)
    end

    if not hasTarget then
        local uf = {
            id = "uf_target",
            name = "目标框体",
            kind = "unitframe",
            provider = "unitframe",
            unit = "target",
            enabled = true,
            independent = true,
            portraitMode = "none",
            portraitSide = "right",
            width = 220,
            height = 44,
            powerRatio = 34,
            showPower = true,
            showNameLevel = true,
            showPercent = true,
            showValue = true,
            hideBlizzard = false,
            visibility = "always",
            groupId = "grp_unitframes",
            x = 230,
            y = -160,
        }
        EnsureUnitFrameDefaults(uf)
        table.insert(items, uf)
    end

    if not hasToT then
        local uf = {
            id = "uf_targettarget",
            name = "目标的目标",
            kind = "unitframe",
            provider = "unitframe",
            unit = "targettarget",
            enabled = true,
            independent = true,
            portraitMode = "none",
            portraitSide = "right",
            width = 148,
            height = 30,
            powerRatio = 30,
            showPower = false,
            showNameLevel = true,
            showPercent = true,
            showValue = false,
            hideBlizzard = false,
            visibility = "always",
            groupId = "grp_unitframes",
            x = 425,
            y = -167,
        }
        EnsureUnitFrameDefaults(uf)
        table.insert(items, uf)
    end
end

local function DeepCopy(val)
    if type(val) ~= "table" then
        return val
    end
    local copy = {}
    for k, v in pairs(val) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

local function EnsureDBStructure()
    if type(MyHUDDB) ~= "table" then
        MyHUDDB = {}
    end
    if type(MyHUDDB.profiles) ~= "table" then
        MyHUDDB.profiles = {}
    end
    if type(MyHUDDB.charBindings) ~= "table" then
        MyHUDDB.charBindings = {}
    end
end

local function TrimString(str)
    if type(str) ~= "string" then
        return ""
    end
    return string.match(str, "^%s*(.-)%s*$") or ""
end

local function GetProfileDisplayName(key, profile)
    if profile and type(profile.displayName) == "string" and profile.displayName ~= "" then
        return profile.displayName
    end
    return tostring(key or "默认")
end

local function GetSpecProfileIdentity()
    local localizedClass, classFile = UnitClass("player")
    classFile = classFile or "WARRIOR"

    local specKey = classFile
    local specLabel = localizedClass or "默认"

    if GetSpecialization and GetSpecializationInfo then
        local specIndex = GetSpecialization()
        if specIndex then
            local specID, specName = GetSpecializationInfo(specIndex)
            if specID and specName and specName ~= "" then
                specKey = classFile .. "_" .. tostring(specID)
                specLabel = (localizedClass or "") .. "·" .. specName
            end
        end
    end

    return classFile, specKey, specLabel
end

local function GetCharSpecBindingKey(specKey)
    local playerName = UnitName("player") or "角色"
    local realmName = (GetRealmName and GetRealmName()) or "Realm"
    return playerName .. "-" .. realmName .. ":" .. (specKey or "DEFAULT")
end

local function CreateDefaultProfile(classFile)
    local items = {
        {
            id = "grp_essential",
            name = "重要技能冷却",
            kind = "group",
            category = "essential",
            isCustom = false,
            layout = "grow_right",
            dynamicLayout = true,
            visibility = "always",
            iconSize = 40,
            spacing = 6,
            collapsed = false,
            x = -66,
            y = -178,
        },
        {
            id = "grp_utility",
            name = "效能技能冷却",
            kind = "group",
            category = "utility",
            isCustom = false,
            layout = "grow_right",
            dynamicLayout = true,
            visibility = "always",
            iconSize = 34,
            spacing = 5,
            collapsed = false,
            x = -66,
            y = -226,
        },
        {
            id = "grp_bars",
            name = "追踪的状态栏",
            kind = "group",
            category = "bars",
            isCustom = false,
            layout = "vertical",
            dynamicLayout = false,
            visibility = "always",
            iconSize = 32,
            spacing = 3,
            collapsed = false,
            x = 0,
            y = -126,
        },
    }

    local barHp = {
        id = "item_bar_hp",
        name = "玩家血量",
        kind = "bar",
        provider = "resource",
        resourceType = "player_health",
        visibility = "always",
        independent = false,
        width = 240,
        height = 10,
        showText = false,
        groupId = "grp_bars",
        x = 0,
        y = 0,
    }
    EnsureBarDefaults(barHp)
    table.insert(items, barHp)

    local barPower = {
        id = "item_bar_power",
        name = "玩家主资源",
        kind = "bar",
        provider = "resource",
        resourceType = "player_power",
        visibility = "always",
        independent = false,
        width = 240,
        height = 13,
        showText = true,
        groupId = "grp_bars",
        x = 0,
        y = 0,
    }
    EnsureBarDefaults(barPower)
    table.insert(items, barPower)

    AppendDefaultUnitFrames(items)
    AppendDefaultCastBars(items)

    local nextId = 20

    if classFile == "WARRIOR" then
        local w1 = {
            id = "item_w_overpower",
            name = "压制",
            kind = "icon",
            provider = "spell",
            spell = "压制",
            spellID = 7384,
            label = "",
            size = 40,
            glowStyle = "inner",
            motionStyle = "shake_h",
            sound = "none",
            visibility = "always",
            groupId = "grp_essential",
            x = 0,
            y = 0,
        }
        EnsureIconDefaults(w1)
        table.insert(items, w1)

        local w2 = {
            id = "item_w_execute",
            name = "斩杀",
            kind = "icon",
            provider = "spell",
            spell = "斩杀",
            spellID = 5308,
            label = "",
            size = 40,
            glowStyle = "pixel",
            motionStyle = "shake_h",
            sound = "ready",
            visibility = "always",
            inactiveBehavior = "hide",
            ignoreUsable = true,
            condLogic = "all",
            conditions = {
                { type = "target_hp", op = "lte", val = 20 },
                { type = "player_power", op = "gte", val = 15 },
            },
            customCode = EXECUTE_TEMPLATE,
            groupId = "grp_essential",
            x = 0,
            y = 0,
        }
        EnsureIconDefaults(w2)
        table.insert(items, w2)

        local w3 = {
            id = "item_w_charge",
            name = "冲锋",
            kind = "icon",
            provider = "spell",
            spell = "冲锋",
            spellID = 100,
            label = "",
            size = 34,
            glowStyle = "inner",
            motionStyle = "none",
            sound = "none",
            visibility = "always",
            groupId = "grp_utility",
            x = 0,
            y = 0,
        }
        EnsureIconDefaults(w3)
        table.insert(items, w3)
    end

    return {
        schemaVersion = SCHEMA_VERSION,
        nextId = nextId,
        hiddenCollapsed = false,
        items = items,
    }
end

local function MigrateProfile(profile)
    if not profile or type(profile.items) ~= "table" then
        return
    end

    for i = 1, #profile.items do
        local it = profile.items[i]
        EnsureCommonDefaults(it)

        if it.kind == "bar" then
            EnsureBarDefaults(it)
        elseif it.kind == "unitframe" then
            EnsureUnitFrameDefaults(it)
        elseif it.kind == "castbar" then
            EnsureCastBarDefaults(it)
        elseif it.kind == "icon" then
            if it.provider == "threshold" or it.provider == "condition" then
                local newConds = {}
                if it.provider == "threshold" then
                    table.insert(newConds, { type = "target_hp", op = "lte", val = tonumber(it.hpLimit) or 20 })
                    table.insert(newConds, { type = "player_power", op = "gte", val = tonumber(it.powerLimit) or 15 })
                    it.ignoreUsable = true
                else
                    if it.condCombat == "in_combat" then
                        it.visibility = "combat"
                    elseif it.condCombat == "out_combat" then
                        it.visibility = "out_combat"
                    end
                    if it.condSpell == "any" then
                        it.ignoreUsable = true
                    elseif it.condSpell == "ready" then
                        table.insert(newConds, { type = "spell_state", val = "ready" })
                    end
                    if it.condTargetHpOp and it.condTargetHpOp ~= "any" then
                        table.insert(newConds, { type = "target_hp", op = it.condTargetHpOp, val = tonumber(it.condTargetHpVal) or 20 })
                    end
                    if it.condPlayerHpOp and it.condPlayerHpOp ~= "any" then
                        table.insert(newConds, { type = "player_hp", op = it.condPlayerHpOp, val = tonumber(it.condPlayerHpVal) or 50 })
                    end
                    if it.condPowerOp and it.condPowerOp ~= "any" then
                        table.insert(newConds, { type = "player_power", op = it.condPowerOp, val = tonumber(it.condPowerVal) or 15 })
                    end
                    if it.condStance and it.condStance ~= "any" then
                        table.insert(newConds, { type = "stance", val = tostring(it.condStance) })
                    end
                    if it.condAuraOp and it.condAuraOp ~= "any" and it.condAuraName and it.condAuraName ~= "" then
                        if it.condAuraOp == "player_has" then
                            table.insert(newConds, { type = "player_buff", op = "has", name = it.condAuraName, stacks = 1 })
                        elseif it.condAuraOp == "player_missing" then
                            table.insert(newConds, { type = "player_buff", op = "missing", name = it.condAuraName, stacks = 1 })
                        elseif it.condAuraOp == "target_has" then
                            table.insert(newConds, { type = "target_debuff", op = "has", name = it.condAuraName, stacks = 1 })
                        elseif it.condAuraOp == "target_missing" then
                            table.insert(newConds, { type = "target_debuff", op = "missing", name = it.condAuraName, stacks = 1 })
                        end
                    end
                end

                it.provider = "spell"
                it.conditions = newConds
            end

            EnsureIconDefaults(it)
        end
    end

    AppendDefaultUnitFrames(profile.items)
    AppendDefaultCastBars(profile.items)
    profile.schemaVersion = SCHEMA_VERSION
end

function Database.SyncClassSpells()
    local profile = Database.GetProfile()
    if not profile then
        return
    end

    local items = profile.items
    local existingSpells = {}
    for i = 1, #items do
        local it = items[i]
        if it.kind == "icon" and it.spell and it.spell ~= "" then
            existingSpells[it.spell] = true
        end
    end

    local scanned = NS.Compat.ScanPlayerSpells()
    for i = 1, #scanned do
        local sp = scanned[i]
        if not existingSpells[sp.name] then
            existingSpells[sp.name] = true
            local id = Database.GenerateId()
            local it = {
                id = id,
                name = sp.name,
                kind = "icon",
                provider = "spell",
                spell = sp.name,
                spellID = sp.id,
                label = "",
                size = 40,
                glowStyle = "inner",
                motionStyle = "none",
                sound = "none",
                visibility = "always",
                groupId = "hidden",
                x = 0,
                y = 0,
            }
            EnsureIconDefaults(it)
            table.insert(items, it)
        end
    end
end

function Database.SwitchToCurrentSpec()
    EnsureDBStructure()

    local classFile, specKey, defaultLabel = GetSpecProfileIdentity()
    local bindingKey = GetCharSpecBindingKey(specKey)
    activeClassFile = classFile

    local chosenKey = MyHUDDB.charBindings[bindingKey]
    if not chosenKey or type(MyHUDDB.profiles[chosenKey]) ~= "table" then
        if type(MyHUDDB.profiles[specKey]) == "table" then
            chosenKey = specKey
        elseif type(MyHUDDB.profiles[classFile]) == "table" then
            local cloned = DeepCopy(MyHUDDB.profiles[classFile])
            cloned.displayName = defaultLabel
            MyHUDDB.profiles[specKey] = cloned
            chosenKey = specKey
        else
            local fresh = CreateDefaultProfile(classFile)
            fresh.displayName = defaultLabel
            MyHUDDB.profiles[specKey] = fresh
            chosenKey = specKey
        end
        MyHUDDB.charBindings[bindingKey] = chosenKey
    end

    activeProfileKey = chosenKey
    local profile = MyHUDDB.profiles[activeProfileKey]
    if not profile or type(profile.items) ~= "table" then
        profile = CreateDefaultProfile(classFile)
        profile.displayName = defaultLabel
        MyHUDDB.profiles[activeProfileKey] = profile
    else
        if not profile.displayName or profile.displayName == "" then
            profile.displayName = defaultLabel
        end
        if (profile.schemaVersion or 0) < SCHEMA_VERSION then
            MigrateProfile(profile)
        end
    end

    activeProfileName = GetProfileDisplayName(activeProfileKey, profile)
    Database.SyncClassSpells()
end

function Database.Init()
    Database.SwitchToCurrentSpec()
end

function Database.ResetProfile()
    EnsureDBStructure()
    local keepName = activeProfileName
    local fresh = CreateDefaultProfile(activeClassFile)
    fresh.displayName = keepName
    MyHUDDB.profiles[activeProfileKey] = fresh
    Database.SyncClassSpells()
end

function Database.GetActiveClassFile()
    return activeClassFile
end

function Database.GetActiveProfileKey()
    return activeProfileKey
end

function Database.ListProfiles()
    EnsureDBStructure()
    local list = {}
    for k, p in pairs(MyHUDDB.profiles) do
        if type(p) == "table" and type(p.items) == "table" then
            table.insert(list, {
                value = k,
                label = GetProfileDisplayName(k, p),
                isActive = (k == activeProfileKey),
            })
        end
    end
    table.sort(list, function(a, b)
        if a.isActive ~= b.isActive then
            return a.isActive
        end
        return a.label < b.label
    end)
    return list
end

function Database.GetActiveProfileName()
    return activeProfileName
end

function Database.GetProfile()
    return MyHUDDB.profiles[activeProfileKey]
end

function Database.CreateProfile(name)
    EnsureDBStructure()
    local cleanName = TrimString(name)
    if cleanName == "" then
        return false, "请输入有效的方案名称"
    end

    for _, p in pairs(MyHUDDB.profiles) do
        if type(p) == "table" and GetProfileDisplayName("", p) == cleanName then
            return false, "已存在同名方案: " .. cleanName
        end
    end

    local newKey = "custom_" .. tostring(time()) .. "_" .. tostring(math.random(100, 999))
    local fresh = CreateDefaultProfile(activeClassFile)
    fresh.displayName = cleanName
    MyHUDDB.profiles[newKey] = fresh

    return Database.SelectProfile(newKey)
end

function Database.RenameActiveProfile(newName)
    EnsureDBStructure()
    local cleanName = TrimString(newName)
    if cleanName == "" then
        return false, "方案名称不能为空"
    end

    for k, p in pairs(MyHUDDB.profiles) do
        if k ~= activeProfileKey and type(p) == "table" and GetProfileDisplayName(k, p) == cleanName then
            return false, "已存在同名方案: " .. cleanName
        end
    end

    local profile = Database.GetProfile()
    if not profile then
        return false, "当前方案不可用"
    end

    profile.displayName = cleanName
    activeProfileName = cleanName
    return true, "已重命名为: " .. cleanName
end

function Database.DeleteProfile(profileKey)
    EnsureDBStructure()
    if not profileKey or type(MyHUDDB.profiles[profileKey]) ~= "table" then
        return false, "要删除的方案不存在"
    end
    if profileKey == activeProfileKey then
        return false, "不能删除当前正在使用的方案"
    end

    local count = 0
    for _, p in pairs(MyHUDDB.profiles) do
        if type(p) == "table" and type(p.items) == "table" then
            count = count + 1
        end
    end
    if count <= 1 then
        return false, "至少需要保留一套方案"
    end

    local deletedName = GetProfileDisplayName(profileKey, MyHUDDB.profiles[profileKey])
    MyHUDDB.profiles[profileKey] = nil
    for bKey, boundProfileKey in pairs(MyHUDDB.charBindings) do
        if boundProfileKey == profileKey then
            MyHUDDB.charBindings[bKey] = nil
        end
    end

    return true, "已删除方案: " .. deletedName
end

function Database.CopyFromProfile(sourceKey)
    EnsureDBStructure()
    if not sourceKey or sourceKey == activeProfileKey then
        return false, "请选择其他方案作为复制来源"
    end
    local src = MyHUDDB.profiles[sourceKey]
    if not src or type(src.items) ~= "table" then
        return false, "源方案数据无效"
    end

    local cloned = DeepCopy(src)
    cloned.displayName = activeProfileName
    MigrateProfile(cloned)
    MyHUDDB.profiles[activeProfileKey] = cloned
    Database.SyncClassSpells()
    return true, "已完整复制「" .. GetProfileDisplayName(sourceKey, src) .. "」到当前方案"
end

function Database.CopyLayoutFromProfile(sourceKey)
    EnsureDBStructure()
    if not sourceKey or sourceKey == activeProfileKey then
        return false, "请选择其他方案作为复制来源"
    end
    local src = MyHUDDB.profiles[sourceKey]
    local dst = Database.GetProfile()
    if not src or type(src.items) ~= "table" or not dst or type(dst.items) ~= "table" then
        return false, "源方案或当前方案数据无效"
    end

    local dstItems = dst.items
    local srcItems = src.items

    local function FindDstIndex(predicate)
        for i = 1, #dstItems do
            if predicate(dstItems[i]) then
                return i
            end
        end
        return nil
    end

    for i = 1, #srcItems do
        local s = srcItems[i]
        if s.kind == "unitframe" then
            local copy = DeepCopy(s)
            EnsureUnitFrameDefaults(copy)
            local idx = FindDstIndex(function(it)
                return it.kind == "unitframe" and it.unit == copy.unit
            end)
            if idx then
                copy.id = dstItems[idx].id
                copy.groupId = "grp_unitframes"
                dstItems[idx] = copy
            else
                copy.groupId = "grp_unitframes"
                table.insert(dstItems, copy)
            end
        elseif s.kind == "castbar" then
            local copy = DeepCopy(s)
            EnsureCastBarDefaults(copy)
            local idx = FindDstIndex(function(it)
                return it.kind == "castbar" and it.unit == copy.unit
            end)
            if idx then
                copy.id = dstItems[idx].id
                copy.groupId = "grp_castbars"
                dstItems[idx] = copy
            else
                copy.groupId = "grp_castbars"
                table.insert(dstItems, copy)
            end
        elseif s.kind == "group" then
            local idx = FindDstIndex(function(it)
                return it.kind == "group" and it.id == s.id
            end)
            if idx then
                local d = dstItems[idx]
                d.layout = s.layout
                d.dynamicLayout = s.dynamicLayout
                d.visibility = s.visibility
                d.iconSize = s.iconSize
                d.spacing = s.spacing
                d.hideUnavailable = s.hideUnavailable
                d.x = s.x
                d.y = s.y
            elseif s.isCustom then
                table.insert(dstItems, DeepCopy(s))
            end
        elseif s.kind == "bar" and s.provider == "resource" then
            local copy = DeepCopy(s)
            EnsureBarDefaults(copy)
            local idx = FindDstIndex(function(it)
                return it.kind == "bar" and it.provider == "resource" and it.resourceType == copy.resourceType
            end)
            if idx then
                copy.id = dstItems[idx].id
                dstItems[idx] = copy
            else
                copy.id = Database.GenerateId()
                table.insert(dstItems, copy)
            end
        end
    end

    return true, "已从「" .. GetProfileDisplayName(sourceKey, src) .. "」复制框体、施法条与分组布局"
end

function Database.SelectProfile(profileKey)
    EnsureDBStructure()
    if not profileKey or type(MyHUDDB.profiles[profileKey]) ~= "table" then
        return false, "目标方案不存在"
    end

    local _, specKey = GetSpecProfileIdentity()
    local bindingKey = GetCharSpecBindingKey(specKey)
    MyHUDDB.charBindings[bindingKey] = profileKey

    activeProfileKey = profileKey
    local profile = MyHUDDB.profiles[activeProfileKey]
    if (profile.schemaVersion or 0) < SCHEMA_VERSION then
        MigrateProfile(profile)
    end
    activeProfileName = GetProfileDisplayName(activeProfileKey, profile)
    Database.SyncClassSpells()
    return true, "已切换到方案: " .. activeProfileName
end

function Database.GetItems()
    return Database.GetProfile().items
end

function Database.GetItemById(id)
    local items = Database.GetItems()
    for i = 1, #items do
        if items[i].id == id then
            return items[i], i
        end
    end
    return nil, nil
end

function Database.GenerateId()
    local profile = Database.GetProfile()
    local id = "item_" .. tostring(profile.nextId)
    profile.nextId = profile.nextId + 1
    return id
end

function Database.CreateGroup(name, category)
    local id = "grp_" .. Database.GenerateId()
    local existingGroups = 0
    local items = Database.GetItems()
    for i = 1, #items do
        if items[i].kind == "group" then
            existingGroups = existingGroups + 1
        end
    end

    local grp = {
        id = id,
        name = name or ("自定义分组 " .. tostring(existingGroups + 1)),
        kind = "group",
        category = category or "custom",
        isCustom = true,
        layout = "grow_right",
        dynamicLayout = true,
        visibility = "always",
        iconSize = 38,
        spacing = 6,
        collapsed = false,
        x = -60,
        y = -80 - (existingGroups * 46),
    }

    table.insert(items, grp)
    return grp
end

function Database.DeleteGroup(groupId)
    local grp, idx = Database.GetItemById(groupId)
    if not grp or grp.kind ~= "group" or not grp.isCustom then
        return false
    end

    local items = Database.GetItems()
    for i = 1, #items do
        local it = items[i]
        if it.kind ~= "group" and it.groupId == groupId then
            it.groupId = "hidden"
        end
    end

    table.remove(items, idx)
    return true
end

function Database.CreateBar(groupId, providerType)
    local id = Database.GenerateId()
    local isAura = (providerType == "aura_bar")

    local item = {
        id = id,
        name = isAura and "光环分段条" or "目标血量",
        kind = "bar",
        provider = isAura and "aura_bar" or "resource",
        resourceType = "target_health",
        auraTarget = "player_buff",
        spell = isAura and "盾牌格挡" or "",
        auraOnlyMine = true,
        barMode = "duration_stacks",
        barStyle = isAura and "segmented" or "continuous",
        segments = isAura and 2 or 5,
        segmentGap = 3,
        barColor = "gold",
        visibility = "always",
        independent = isAura and true or false,
        orientation = "HORIZONTAL",
        width = isAura and 180 or 240,
        height = isAura and 14 or 12,
        showText = true,
        groupId = groupId or "grp_bars",
        x = 0,
        y = isAura and -96 or 0,
    }
    EnsureBarDefaults(item)
    table.insert(Database.GetItems(), item)
    return item
end

function Database.DeleteItem(id)
    local items = Database.GetItems()
    local item, index = Database.GetItemById(id)
    if not item then
        return
    end
    table.remove(items, index)
end

function Database.MoveItemToGroup(itemId, targetGroupId, beforeItemId)
    local items = Database.GetItems()
    local item, oldIndex = Database.GetItemById(itemId)
    if not item or item.kind == "group" or item.kind == "unitframe" then
        return
    end

    item.groupId = targetGroupId or "hidden"

    if beforeItemId and beforeItemId ~= itemId then
        table.remove(items, oldIndex)
        local _, targetIndex = Database.GetItemById(beforeItemId)
        if targetIndex then
            table.insert(items, targetIndex, item)
        else
            table.insert(items, item)
        end
    end
end

function Database.ExportProfile()
    local payload = {
        exportType = "profile",
        version = SCHEMA_VERSION,
        profile = DeepCopy(Database.GetProfile()),
    }
    return NS.Serializer.Encode(payload)
end

function Database.ExportItem(id)
    local item = Database.GetItemById(id)
    if not item then
        return nil
    end

    local payload = {
        exportType = "item",
        version = SCHEMA_VERSION,
        item = DeepCopy(item),
    }
    return NS.Serializer.Encode(payload)
end

function Database.ImportString(encodedStr)
    local data, err = NS.Serializer.Decode(encodedStr)
    if not data then
        return false, err
    end

    if data.exportType == "profile" and type(data.profile) == "table" and type(data.profile.items) == "table" then
        local imported = DeepCopy(data.profile)
        MigrateProfile(imported)
        MyHUDDB.profiles[activeProfileKey] = imported
        Database.SyncClassSpells()
        return true, "已成功导入整套专精配置"
    end

    if data.exportType == "item" and type(data.item) == "table" and data.item.kind then
        local it = DeepCopy(data.item)
        EnsureCommonDefaults(it)
        if it.kind == "bar" then
            EnsureBarDefaults(it)
        elseif it.kind == "unitframe" then
            EnsureUnitFrameDefaults(it)
            local items = Database.GetItems()
            for i = 1, #items do
                if items[i].kind == "unitframe" and items[i].unit == it.unit then
                    it.id = items[i].id
                    it.groupId = "grp_unitframes"
                    items[i] = it
                    return true, "已更新单位框体: " .. tostring(it.name or it.unit)
                end
            end
        elseif it.kind == "castbar" then
            EnsureCastBarDefaults(it)
            local items = Database.GetItems()
            for i = 1, #items do
                if items[i].kind == "castbar" and items[i].unit == it.unit then
                    it.id = items[i].id
                    it.groupId = "grp_castbars"
                    items[i] = it
                    return true, "已更新施法条: " .. tostring(it.name or it.unit)
                end
            end
        elseif it.kind == "icon" then
            EnsureIconDefaults(it)
            local items = Database.GetItems()
            for i = 1, #items do
                if items[i].kind == "icon" and items[i].spell == it.spell then
                    local keepId = items[i].id
                    it.id = keepId
                    if it.groupId and it.groupId ~= "hidden" and not Database.GetItemById(it.groupId) then
                        it.groupId = "grp_essential"
                    end
                    items[i] = it
                    return true, "已更新技能配置: " .. tostring(it.name or it.spell)
                end
            end
        end

        it.id = (it.kind == "group") and ("grp_" .. Database.GenerateId()) or Database.GenerateId()
        if it.kind == "group" then
            it.isCustom = true
        elseif it.groupId and it.groupId ~= "hidden" and not Database.GetItemById(it.groupId) then
            it.groupId = (it.kind == "bar") and "grp_bars" or "grp_essential"
        end
        table.insert(Database.GetItems(), it)
        return true, "已导入配置项: " .. tostring(it.name or it.spell or it.id)
    end

    return false, "无法识别的导入数据结构"
end
