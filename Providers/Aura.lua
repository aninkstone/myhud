local _, NS = ...

local AuraProvider = {
    displayName = "光环追踪",
    order = 2,
    supportedKinds = { icon = true },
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
            key = "combatSimMode",
            label = "战斗层数模拟",
            type = "select",
            options = NS.CombatAuraSim.MODE_OPTIONS,
        },
        {
            key = "combatSimMaxStacks",
            label = "模拟最大层数",
            type = "number",
            placeholder = "0 为自动预设",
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
            placeholder = "0 为自动预设",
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

local function ApplyInactiveState(cfg, state)
    if cfg.inactiveBehavior == "desaturate" then
        state.active = true
        state.desaturate = true
        state.highlight = false
    elseif cfg.inactiveBehavior == "no_effect" then
        state.active = true
        state.desaturate = false
        state.highlight = false
    else
        state.active = false
        state.desaturate = true
        state.highlight = false
    end
end

function AuraProvider.GetSubscriptions(cfg)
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

function AuraProvider.Evaluate(cfg, state, frame, event, ...)
    local Compat = NS.Compat
    local Sim = NS.CombatAuraSim
    local unit, filter = ParseAuraTarget(cfg.auraTarget)
    local onlyMine = cfg.auraOnlyMine and true or false

    state.icon = Compat.GetSpellIcon(cfg.spell)
    state.outerAlpha = 1
    state.innerAlpha = 1

    if not cfg.spell or cfg.spell == "" then
        ApplyInactiveState(cfg, state)
        return
    end

    if Sim then
        Sim.HandleEvent(frame, unit, cfg, event, ...)
    end

    local aura, isSecret = Compat.FindUnitAura(unit, cfg.spell, filter, onlyMine)
    if aura then
        state.active = true
        state.desaturate = false
        state.highlight = true

        if aura.icon then
            state.icon = aura.icon
        end

        if aura.stacks and (not Compat.IsSecret(aura.stacks)) and aura.stacks > 1 then
            state.stacks = aura.stacks
        end

        if aura.duration and aura.expirationTime then
            if (not Compat.IsSecret(aura.duration)) and (not Compat.IsSecret(aura.expirationTime)) then
                if aura.duration > 0 and aura.expirationTime > 0 then
                    state.startTime = aura.expirationTime - aura.duration
                    state.duration = aura.duration
                end
            end
        end

        if Sim then
            Sim.RecordSnapshot(frame, cfg, aura)
        end
        return
    end

    if Sim then
        local simActive, simDur, simExp, simStacks, simMaxStacks = Sim.ResolveFallback(frame, cfg, isSecret)
        if simActive then
            state.active = true
            state.desaturate = false
            state.highlight = true

            if simStacks and (simStacks > 1 or (simMaxStacks and simMaxStacks > 1)) then
                state.stacks = simStacks
            end

            if simDur and simExp and simDur > 0 and simExp > 0 then
                state.startTime = simExp - simDur
                state.duration = simDur
            end
            return
        end
    end

    ApplyInactiveState(cfg, state)
end

NS.RegisterProvider("aura", AuraProvider)
