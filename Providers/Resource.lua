local _, NS = ...

local ResourceProvider = {
    displayName = "单位资源条",
    order = 1,
    supportedKinds = { bar = true },
    schema = {
        {
            key = "resourceType",
            label = "监控资源",
            type = "select",
            options = {
                { value = "player_health", label = "玩家血量" },
                { value = "player_power", label = "玩家主资源(自动适配职业)" },
                { value = "target_health", label = "目标血量" },
                { value = "pet_health", label = "宠物血量" },
            },
        },
    },
}

function ResourceProvider.GetSubscriptions(cfg)
    local resType = cfg.resourceType or "player_health"

    if resType == "player_health" then
        return {
            { event = "UNIT_HEALTH", unit = "player" },
            { event = "UNIT_MAXHEALTH", unit = "player" },
            "PLAYER_ENTERING_WORLD",
        }
    end

    if resType == "player_power" or resType == "player_rage" then
        return {
            { event = "UNIT_POWER_UPDATE", unit = "player" },
            { event = "UNIT_MAXPOWER", unit = "player" },
            { event = "UNIT_DISPLAYPOWER", unit = "player" },
            "PLAYER_ENTERING_WORLD",
        }
    end

    if resType == "target_health" then
        return {
            { event = "UNIT_HEALTH", unit = "target" },
            { event = "UNIT_MAXHEALTH", unit = "target" },
            "PLAYER_TARGET_CHANGED",
            "PLAYER_ENTERING_WORLD",
        }
    end

    if resType == "pet_health" then
        return {
            { event = "UNIT_HEALTH", unit = "pet" },
            { event = "UNIT_MAXHEALTH", unit = "pet" },
            { event = "UNIT_PET", unit = "player" },
            "PLAYER_ENTERING_WORLD",
        }
    end

    return { "PLAYER_ENTERING_WORLD" }
end

local function GetPrimaryPowerColor()
    local powerType, powerToken = UnitPowerType("player")
    local info = (PowerBarColor and powerToken and PowerBarColor[powerToken])
        or (PowerBarColor and powerType and PowerBarColor[powerType])
    if info then
        return { info.r, info.g, info.b }
    end
    return { 0.85, 0.45, 0.2 }
end

function ResourceProvider.Evaluate(cfg, state)
    local resType = cfg.resourceType or "player_health"
    local autoColor = { 0.2, 0.85, 0.25 }

    if resType == "player_health" then
        state.active = true
        state.value = UnitHealth("player")
        state.maxValue = UnitHealthMax("player")
        state.icon = 135920
        autoColor = { 0.2, 0.85, 0.25 }
    elseif resType == "player_power" or resType == "player_rage" then
        local powerType = UnitPowerType("player")
        state.active = true
        state.value = UnitPower("player", powerType)
        state.maxValue = UnitPowerMax("player", powerType)
        state.icon = 132333
        autoColor = GetPrimaryPowerColor()
    elseif resType == "target_health" then
        if UnitExists("target") then
            state.active = true
            state.value = UnitHealth("target")
            state.maxValue = UnitHealthMax("target")
        else
            state.active = false
            state.value = 0
            state.maxValue = 1
        end
        state.icon = 132154
        autoColor = { 0.85, 0.2, 0.2 }
    elseif resType == "pet_health" then
        if UnitExists("pet") then
            state.active = true
            state.value = UnitHealth("pet")
            state.maxValue = UnitHealthMax("pet")
        else
            state.active = false
            state.value = 0
            state.maxValue = 1
        end
        state.icon = 132161
        autoColor = { 0.25, 0.78, 0.75 }
    end

    if cfg.barColor and cfg.barColor ~= "auto" then
        state.color = NS.Compat.GetPresetColor(cfg.barColor) or autoColor
    else
        state.color = autoColor
    end
end

NS.RegisterProvider("resource", ResourceProvider)
