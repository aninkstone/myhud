local _, NS = ...

local ThresholdProvider = {
    displayName = "斩杀/双阈值曲线(无视姿态)",
    supportedKinds = { icon = true },
    schema = {
        { key = "spell", label = "显示图标技能", type = "spell" },
        { key = "hpLimit", label = "目标血量 ≤ (%)", type = "number" },
        { key = "powerLimit", label = "自身资源 ≥ (%)", type = "number" },
    },
}

function ThresholdProvider.GetSubscriptions()
    return {
        "PLAYER_TARGET_CHANGED",
        { event = "UNIT_HEALTH", unit = "target" },
        { event = "UNIT_MAXHEALTH", unit = "target" },
        { event = "UNIT_POWER_UPDATE", unit = "player" },
        { event = "UNIT_MAXPOWER", unit = "player" },
        { event = "UNIT_DISPLAYPOWER", unit = "player" },
    }
end

local function EnsureCurves(frame, hpLimit, powerLimit)
    local key = tostring(hpLimit) .. "_" .. tostring(powerLimit)
    if frame._curveKey == key then
        return frame._hpCurve, frame._powerCurve
    end

    frame._curveKey = key
    frame._hpCurve = NS.Compat.CreateStepCurve((hpLimit or 20) / 100, true)
    frame._powerCurve = NS.Compat.CreateStepCurve((powerLimit or 15) / 100, false)
    return frame._hpCurve, frame._powerCurve
end

function ThresholdProvider.Evaluate(cfg, state, frame)
    local Compat = NS.Compat
    state.icon = Compat.GetSpellIcon(cfg.spell)
    state.desaturate = false
    state.highlight = true

    if not UnitExists("target") or not UnitCanAttack("player", "target") or UnitIsDeadOrGhost("target") then
        state.active = false
        state.outerAlpha = 0
        state.innerAlpha = 0
        return
    end

    state.active = true
    local hpLimit = tonumber(cfg.hpLimit) or 20
    local powerLimit = tonumber(cfg.powerLimit) or 15
    local powerType = UnitPowerType("player")

    -- 优先走新版引擎机密数值阶跃曲线管道（跳过 Lua 比较，永不报错）
    local hpCurve, powerCurve = EnsureCurves(frame, hpLimit, powerLimit)
    if hpCurve and powerCurve and UnitHealthPercent and UnitPowerPercent then
        local ok1, hpAlpha = pcall(UnitHealthPercent, "target", false, hpCurve)
        local ok2, powerAlpha = pcall(UnitPowerPercent, "player", powerType, false, powerCurve)
        if ok1 and ok2 and hpAlpha ~= nil and powerAlpha ~= nil then
            state.outerAlpha = hpAlpha
            state.innerAlpha = powerAlpha
            return
        end
    end

    -- 降级方案：非机密数值直接计算
    local curHp = UnitHealth("target")
    local maxHp = UnitHealthMax("target")
    local curPower = UnitPower("player", powerType)
    local maxPower = UnitPowerMax("player", powerType)

    if Compat.IsSecret(curHp) or Compat.IsSecret(maxHp) or Compat.IsSecret(curPower) or Compat.IsSecret(maxPower) then
        local isUsable, notEnoughMana, isSecretUsable = Compat.GetSpellUsable(cfg.spell)
        if not isSecretUsable and isUsable and not notEnoughMana then
            state.outerAlpha = 1
            state.innerAlpha = 1
        else
            state.outerAlpha = 0
            state.innerAlpha = 0
        end
        return
    end

    local hpPct = (maxHp > 0) and ((curHp / maxHp) * 100) or 100
    local powerPct = (maxPower > 0) and ((curPower / maxPower) * 100) or 0

    if hpPct <= hpLimit and powerPct >= powerLimit then
        state.outerAlpha = 1
        state.innerAlpha = 1
    else
        state.outerAlpha = 0
        state.innerAlpha = 0
    end
end

NS.RegisterProvider("threshold", ThresholdProvider)
