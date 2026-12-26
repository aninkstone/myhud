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

function AuraProvider.GetSubscriptions(cfg)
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

function AuraProvider.Evaluate(cfg, state)
    local Compat = NS.Compat
    local unit, filter = ParseAuraTarget(cfg.auraTarget)
    local onlyMine = cfg.auraOnlyMine and true or false

    state.icon = Compat.GetSpellIcon(cfg.spell)
    state.outerAlpha = 1
    state.innerAlpha = 1

    local aura = Compat.FindUnitAura(unit, cfg.spell, filter, onlyMine)
    if not aura then
        if cfg.inactiveBehavior == "desaturate" then
            state.active = true
            state.desaturate = true
            state.highlight = false
        else
            state.active = false
            state.desaturate = true
            state.highlight = false
        end
        return
    end

    state.active = true
    state.desaturate = false
    state.highlight = true

    if aura.icon then
        state.icon = aura.icon
    end

    if aura.stacks and not Compat.IsSecret(aura.stacks) and aura.stacks > 1 then
        state.stacks = aura.stacks
    end

    if aura.duration and aura.expirationTime then
        if not Compat.IsSecret(aura.duration) and not Compat.IsSecret(aura.expirationTime) then
            if aura.duration > 0 and aura.expirationTime > 0 then
                state.startTime = aura.expirationTime - aura.duration
                state.duration = aura.duration
            end
        end
    end
end

NS.RegisterProvider("aura", AuraProvider)
