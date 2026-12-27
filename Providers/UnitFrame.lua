local _, NS = ...

local HP_COLOR_PRESETS = {
    green = { 0.22, 0.80, 0.28 },
    dark_slate = { 0.24, 0.26, 0.30 },
    gold = { 0.88, 0.72, 0.28 },
    red = { 0.82, 0.22, 0.22 },
    blue = { 0.22, 0.56, 0.90 },
}

local PW_COLOR_PRESETS = {
    rage_red = { 0.86, 0.22, 0.18 },
    energy_yellow = { 0.96, 0.86, 0.25 },
    mana_blue = { 0.18, 0.52, 0.95 },
    gold = { 0.92, 0.75, 0.24 },
    white = { 0.92, 0.92, 0.94 },
}

local UnitFrameProvider = {
    displayName = "单位血量与资源框体",
    order = 1,
    supportedKinds = { unitframe = true },
}

function UnitFrameProvider.GetSubscriptions(cfg)
    local unit = cfg.unit or "player"
    if unit == "player" then
        return {
            { event = "UNIT_HEALTH", unit = "player" },
            { event = "UNIT_MAXHEALTH", unit = "player" },
            { event = "UNIT_POWER_UPDATE", unit = "player" },
            { event = "UNIT_MAXPOWER", unit = "player" },
            { event = "UNIT_DISPLAYPOWER", unit = "player" },
            { event = "UNIT_AURA", unit = "player" },
            { event = "UNIT_LEVEL", unit = "player" },
            { event = "UNIT_NAME_UPDATE", unit = "player" },
            { event = "UNIT_PORTRAIT_UPDATE", unit = "player" },
            { event = "UNIT_MODEL_CHANGED", unit = "player" },
            "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED",
            "PLAYER_ENTERING_WORLD",
        }
    end

    if unit == "target" then
        return {
            "PLAYER_TARGET_CHANGED",
            { event = "UNIT_HEALTH", unit = "target" },
            { event = "UNIT_MAXHEALTH", unit = "target" },
            { event = "UNIT_POWER_UPDATE", unit = "target" },
            { event = "UNIT_MAXPOWER", unit = "target" },
            { event = "UNIT_DISPLAYPOWER", unit = "target" },
            { event = "UNIT_AURA", unit = "target" },
            { event = "UNIT_LEVEL", unit = "target" },
            { event = "UNIT_NAME_UPDATE", unit = "target" },
            { event = "UNIT_PORTRAIT_UPDATE", unit = "target" },
            { event = "UNIT_MODEL_CHANGED", unit = "target" },
            "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED",
            "PLAYER_ENTERING_WORLD",
        }
    end

    return {
        "PLAYER_TARGET_CHANGED",
        { event = "UNIT_TARGET", unit = "target" },
        "PLAYER_ENTERING_WORLD",
    }
end

local function GetAutoUnitColor(unit)
    if UnitIsPlayer(unit) then
        local _, classFile = UnitClass(unit)
        local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
        if c then
            return { c.r, c.g, c.b }, classFile
        end
    end

    local reaction = UnitReaction(unit, "player")
    if reaction then
        if reaction >= 5 then
            return { 0.25, 0.82, 0.30 }, nil
        elseif reaction == 4 then
            return { 0.90, 0.78, 0.25 }, nil
        else
            return { 0.85, 0.24, 0.24 }, nil
        end
    end

    return { 0.78, 0.61, 0.43 }, nil
end

local function GetAutoPowerColor(unit)
    local pType, pToken = UnitPowerType(unit)
    local info = (PowerBarColor and pToken and PowerBarColor[pToken])
        or (PowerBarColor and pType and PowerBarColor[pType])
    if info then
        return { info.r, info.g, info.b }
    end
    return { 0.85, 0.22, 0.18 }
end

local function CollectUnitAuras(unit, cfg)
    local Compat = NS.Compat
    local mode = cfg.auraFilterMode or "auto"
    local maxCount = math.max(1, math.min(24, tonumber(cfg.auraMax) or 12))
    local onlyMineDebuff = cfg.auraOnlyMine and true or false
    local debuffFilter = onlyMineDebuff and "HARMFUL|PLAYER" or "HARMFUL"
    local list = {}

    if mode == "buffs" then
        Compat.ScanUnitAurasForDisplay(unit, "HELPFUL", maxCount, list)
    elseif mode == "debuffs" then
        Compat.ScanUnitAurasForDisplay(unit, debuffFilter, maxCount, list)
    elseif mode == "both" then
        Compat.ScanUnitAurasForDisplay(unit, debuffFilter, maxCount, list)
        if #list < maxCount then
            Compat.ScanUnitAurasForDisplay(unit, "HELPFUL", maxCount, list)
        end
    else
        if UnitCanAttack("player", unit) then
            Compat.ScanUnitAurasForDisplay(unit, debuffFilter, maxCount, list)
        else
            Compat.ScanUnitAurasForDisplay(unit, "HELPFUL", maxCount, list)
        end
    end

    return list
end

function UnitFrameProvider.Evaluate(cfg, state)
    local Compat = NS.Compat
    local unit = cfg.unit or "player"
    state.unit = unit

    if not UnitExists(unit) then
        state.exists = false
        state.active = false
        return
    end

    state.exists = true
    state.active = true

    local uName = Compat.GetUnitDisplayName(unit)
    if uName ~= nil then
        state.name = uName
    else
        state.name = ""
    end

    local lvl = UnitLevel(unit)
    if lvl ~= nil and (not Compat.IsSecret(lvl)) then
        if lvl < 0 then
            state.level = "??"
        else
            state.level = tostring(lvl)
        end
    else
        state.level = ""
    end

    local autoHpColor, classFile = GetAutoUnitColor(unit)
    state.classFile = classFile
    state.isPlayer = UnitIsPlayer(unit) and true or false
    state.nameColor = autoHpColor

    local hpMode = cfg.hpColorMode or "auto"
    if hpMode ~= "auto" and HP_COLOR_PRESETS[hpMode] then
        state.hpColor = HP_COLOR_PRESETS[hpMode]
    else
        state.hpColor = autoHpColor
    end

    local pwMode = cfg.pwColorMode or "auto"
    if pwMode ~= "auto" and PW_COLOR_PRESETS[pwMode] then
        state.powerColor = PW_COLOR_PRESETS[pwMode]
    else
        state.powerColor = GetAutoPowerColor(unit)
    end

    local hp = UnitHealth(unit)
    local maxHp = UnitHealthMax(unit)
    state.hp = hp
    state.maxHp = maxHp

    local scale100 = Compat.GetScale100Curve()
    if (not Compat.IsSecret(hp)) and (not Compat.IsSecret(maxHp)) and maxHp and maxHp > 0 then
        state.hpPct = math.floor((hp / maxHp) * 100 + 0.5)
    elseif UnitHealthPercent then
        local ok, pct = pcall(UnitHealthPercent, unit, false, scale100)
        if ok and pct ~= nil then
            state.hpPct = pct
        end
    end

    local pType = UnitPowerType(unit)
    local pw = UnitPower(unit, pType)
    local maxPw = UnitPowerMax(unit, pType)
    state.power = pw
    state.maxPower = maxPw

    if (not Compat.IsSecret(pw)) and (not Compat.IsSecret(maxPw)) then
        if maxPw and maxPw > 0 then
            state.powerPct = math.floor((pw / maxPw) * 100 + 0.5)
        else
            state.powerPct = 0
        end
    elseif UnitPowerPercent then
        local ok, pct = pcall(UnitPowerPercent, unit, pType, false, scale100)
        if ok and pct ~= nil then
            state.powerPct = pct
        end
    end

    if cfg.showAuras then
        state.auras = CollectUnitAuras(unit, cfg)
    else
        state.auras = nil
    end
end

NS.RegisterProvider("unitframe", UnitFrameProvider)
