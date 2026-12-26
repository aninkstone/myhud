local _, NS = ...

local SpellProvider = {
    displayName = "技能冷却",
    order = 1,
    supportedKinds = { icon = true },
    schema = {
        { key = "ignoreUsable", label = "忽略姿态与可用性 (仅看CD与条件)", type = "checkbox" },
    },
    events = {
        "SPELL_UPDATE_COOLDOWN",
        "SPELL_UPDATE_CHARGES",
        "SPELL_UPDATE_USABLE",
        "ACTIONBAR_UPDATE_USABLE",
        "UPDATE_SHAPESHIFT_FORM",
        "PLAYER_TARGET_CHANGED",
    },
}

function SpellProvider.Evaluate(cfg, state)
    local Compat = NS.Compat
    local spell = cfg.spell

    state.active = true
    state.outerAlpha = 1
    state.cdAlpha = 1
    state.innerAlpha = 1
    state.glowAlpha = 1
    state.icon = Compat.GetSpellIcon(spell)

    local durationObj, startTime, duration, isOnCD, isSecretCD, cdReadyAlpha = Compat.GetSpellCooldownInfo(spell)
    state.durationObj = durationObj
    state.startTime = startTime
    state.duration = duration

    local charges, maxCharges, isSecretCharges = Compat.GetSpellCharges(spell)
    if not isSecretCharges and maxCharges and maxCharges > 1 then
        state.charges = charges
        state.maxCharges = maxCharges
    end

    local hasChargeAvailable = (not isSecretCharges) and charges and maxCharges and maxCharges > 1 and charges > 0

    if cfg.ignoreUsable then
        if not isOnCD or hasChargeAvailable then
            state.desaturate = false
            state.highlight = true
            if isSecretCD and not hasChargeAvailable then
                if cdReadyAlpha ~= nil then
                    state.glowAlpha = cdReadyAlpha
                    if cfg.inactiveBehavior == "hide" then
                        state.cdAlpha = cdReadyAlpha
                    end
                else
                    state.highlight = false
                end
            end
        else
            if cfg.inactiveBehavior == "hide" then
                state.active = false
            end
            state.desaturate = true
            state.highlight = false
        end
        return
    end

    local isUsable, notEnoughMana, isSecretUsable = Compat.GetSpellUsable(spell)
    if isSecretUsable then
        state.desaturate = false
        state.highlight = false
        return
    end

    if isUsable and not notEnoughMana and (not isOnCD or hasChargeAvailable) then
        state.desaturate = false
        state.highlight = true
        if isSecretCD and not hasChargeAvailable then
            if cdReadyAlpha ~= nil then
                state.glowAlpha = cdReadyAlpha
                if cfg.inactiveBehavior == "hide" then
                    state.cdAlpha = cdReadyAlpha
                end
            else
                state.highlight = false
            end
        end
    else
        if cfg.inactiveBehavior == "hide" then
            state.active = false
        end
        state.desaturate = true
        state.highlight = false
    end
end

NS.RegisterProvider("spell", SpellProvider)
