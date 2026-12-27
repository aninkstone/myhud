local _, NS = ...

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
            key = "combatSimMode",
            label = "战斗层数模拟",
            type = "select",
            options = NS.CombatAuraSim.MODE_OPTIONS,
        },
        {
            key = "combatSimIcd",
            label = "模拟内置冷却(秒)",
            type = "number",
            placeholder = "0 为自动预设",
        },
        {
            key = "fallbackDuration",
            label = "战斗施法兜底(秒)",
            type = "number",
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
        { event = "UNIT_SPELLCAST_SUCCEEDED", unit = "player" },
        "PLAYER_ENTERING_WORLD",
    }

    if unit == "target" then
        table.insert(subs, "PLAYER_TARGET_CHANGED")
    end

    if NS.CombatAuraSim and NS.CombatAuraSim.AppendSubscriptions then
        NS.CombatAuraSim.AppendSubscriptions(subs, unit, cfg)
    end

    return subs
end

function AuraBarProvider.Evaluate(cfg, state, frame, event, ...)
    local Compat = NS.Compat
    local Sim = NS.CombatAuraSim
    local unit, filter = ParseAuraTarget(cfg.auraTarget)
    local onlyMine = cfg.auraOnlyMine and true or false
    local color = Compat.GetPresetColor(cfg.barColor) or { 0.95, 0.76, 0.22 }

    state.color = color
    state.barMode = cfg.barMode or "duration_stacks"
    state.isAuraBar = true
    state.icon = Compat.GetSpellIcon(cfg.spell)

    if not cfg.spell or cfg.spell == "" then
        state.active = false
        return
    end

    if Sim then
        Sim.HandleEvent(frame, unit, cfg, event, ...)
    end

    local aura, isSecret = Compat.FindUnitAura(unit, cfg.spell, filter, onlyMine)
    if aura then
        state.active = true
        state.durationObj = aura.durationObj
        state.countText = aura.countText
        if aura.icon then
            state.icon = aura.icon
        end

        local stacks = 1
        if aura.stacks ~= nil and (not Compat.IsSecret(aura.stacks)) and aura.stacks > 0 then
            stacks = aura.stacks
        end
        state.stacks = stacks

        if aura.duration and aura.expirationTime then
            if (not Compat.IsSecret(aura.duration)) and (not Compat.IsSecret(aura.expirationTime)) then
                if aura.duration > 0 and aura.expirationTime > 0 then
                    state.duration = aura.duration
                    state.expirationTime = aura.expirationTime
                end
            end
        end

        if Sim then
            Sim.RecordSnapshot(frame, cfg, aura)
        end
        return
    end

    if Sim then
        local simActive, simDur, simExp, simStacks = Sim.ResolveFallback(frame, cfg, isSecret)
        if simActive then
            state.active = true
            state.duration = simDur
            state.expirationTime = simExp
            state.stacks = simStacks
            return
        end
    end

    state.active = false
end

NS.RegisterProvider("aura_bar", AuraBarProvider)
