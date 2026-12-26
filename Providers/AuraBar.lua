local _, NS = ...

local COLOR_PRESETS = {
    gold = { 0.95, 0.76, 0.22 },
    blue = { 0.25, 0.68, 0.98 },
    green = { 0.24, 0.85, 0.35 },
    red = { 0.90, 0.25, 0.25 },
    purple = { 0.74, 0.42, 0.96 },
    cyan = { 0.20, 0.86, 0.84 },
}

local AuraBarProvider = {
    displayName = "光环计时与次数条",
    order = 2,
    supportedKinds = { bar = true },
    schema = {
        {
            key = "auraTarget",
            label = "监控对象",
            type = "select",
            options = {
                { value = "player_buff", label = "自身 Buff (增益)" },
                { value = "target_debuff", label = "目标 Debuff (减益)" },
                { value = "player_debuff", label = "自身 Debuff (减益)" },
                { value = "target_buff", label = "目标 Buff (增益)" },
            },
        },
        {
            key = "spell",
            label = "光环名称",
            type = "aura_input",
            placeholder = "如: 盾牌格挡 / 闪电之盾",
        },
        {
            key = "barMode",
            label = "追踪模式",
            type = "select",
            options = {
                { value = "duration_stacks", label = "计时 + 剩余次数 (分段联动)" },
                { value = "stacks", label = "仅追踪次数 / 层数" },
                { value = "duration", label = "仅追踪剩余时间" },
            },
        },
        {
            key = "barColor",
            label = "条体颜色",
            type = "select",
            options = {
                { value = "gold", label = "金黄 (盾牌/物理)" },
                { value = "blue", label = "冰蓝 (闪电/法术)" },
                { value = "green", label = "翠绿 (治疗/增益)" },
                { value = "red", label = "烈红 (流血/减益)" },
                { value = "purple", label = "紫罗兰 (暗影/奥术)" },
                { value = "cyan", label = "青色 (控制/防护)" },
            },
        },
        {
            key = "auraOnlyMine",
            label = "仅追踪自己施放的光环",
            type = "checkbox",
        },
    },
}

local function ParseAuraTarget(targetKey)
    if targetKey == "target_debuff" then
        return "target", "HARMFUL"
    end
    if targetKey == "target_buff" then
        return "target", "HELPFUL"
    end
    if targetKey == "player_debuff" then
        return "player", "HARMFUL"
    end
    return "player", "HELPFUL"
end

function AuraBarProvider.GetSubscriptions(cfg)
    local unit = ParseAuraTarget(cfg.auraTarget)
    local subs = {
        { event = "UNIT_AURA", unit = unit },
        "PLAYER_ENTERING_WORLD",
    }

    if unit == "target" then
        table.insert(subs, "PLAYER_TARGET_CHANGED")
    end

    return subs
end

function AuraBarProvider.Evaluate(cfg, state)
    local Compat = NS.Compat
    local unit, filter = ParseAuraTarget(cfg.auraTarget)
    local onlyMine = cfg.auraOnlyMine and true or false
    local color = COLOR_PRESETS[cfg.barColor or "gold"] or COLOR_PRESETS.gold

    state.color = color
    state.barMode = cfg.barMode or "duration_stacks"
    state.isAuraBar = true

    if not cfg.spell or cfg.spell == "" then
        state.active = false
        return
    end

    local aura = Compat.FindUnitAura(unit, cfg.spell, filter, onlyMine)
    if not aura then
        state.active = false
        return
    end

    state.active = true

    local stacks = 1
    if aura.stacks and not Compat.IsSecret(aura.stacks) and aura.stacks > 0 then
        stacks = aura.stacks
    end
    state.stacks = stacks

    if aura.duration and aura.expirationTime then
        if not Compat.IsSecret(aura.duration) and not Compat.IsSecret(aura.expirationTime) then
            if aura.duration > 0 and aura.expirationTime > 0 then
                state.duration = aura.duration
                state.expirationTime = aura.expirationTime
            end
        end
    end
end

NS.RegisterProvider("aura_bar", AuraBarProvider)
