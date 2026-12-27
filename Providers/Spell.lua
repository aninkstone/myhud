local _, NS = ...

local SpellProvider = {
    displayName = "技能冷却",
    order = 1,
    supportedKinds = { icon = true },
    schema = {
        {
            key = "ignoreUsable",
            label = "忽略姿态与可用性 (仅看CD与条件)",
            type = "checkbox",
        },
    },
}

function SpellProvider.GetSubscriptions(cfg)
    return {
        "SPELL_UPDATE_COOLDOWN",
        "SPELL_UPDATE_CHARGES",
        "SPELL_UPDATE_USABLE",
        "ACTIONBAR_UPDATE_USABLE",
        "PLAYER_TARGET_CHANGED",
        { event = "UNIT_SPELLCAST_SUCCEEDED", unit = "player" },
        "PLAYER_ENTERING_WORLD",
    }
end

local function ShouldHideWhenInactive(cfg, frame)
    if cfg.inactiveBehavior == "hide" then
        return true
    end
    if frame and frame.parentGroup and frame.parentGroup.cfg and frame.parentGroup.cfg.hideUnavailable then
        return true
    end
    return false
end

function SpellProvider.Evaluate(cfg, state, frame, event, ...)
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

    if event == "UNIT_SPELLCAST_SUCCEEDED" and frame then
        local castUnit, _, castSpellID = ...
        if (not Compat.IsSecret(castUnit)) and castUnit == "player" and Compat.IsMatchingCast(spell, castSpellID) then
            local canTrackLocalCD = (not isSecretCharges) and (not hasChargeAvailable)
            if canTrackLocalCD then
                local cdSec = Compat.GetSpellBaseCooldownSec(spell, castSpellID)
                if cdSec and cdSec > 1.5 then
                    frame._localCDExpTime = GetTime() + cdSec
                    frame._localCDGen = (frame._localCDGen or 0) + 1
                    local gen = frame._localCDGen
                    if C_Timer and C_Timer.After then
                        C_Timer.After(cdSec + 0.05, function()
                            if frame._localCDGen == gen then
                                frame._localCDExpTime = nil
                                if frame.cfg and NS.Engine and NS.Engine.EvaluateFrame then
                                    NS.Engine.EvaluateFrame(frame)
                                end
                            end
                        end)
                    end
                end
            end
        end
    end

    if not isSecretCD then
        if not isOnCD and frame then
            frame._localCDExpTime = nil
        end
    elseif frame and frame._localCDExpTime then
        if frame._localCDExpTime > GetTime() then
            if not hasChargeAvailable then
                isOnCD = true
            end
        else
            frame._localCDExpTime = nil
        end
    end

    local shouldHide = ShouldHideWhenInactive(cfg, frame)

    if cfg.ignoreUsable then
        if not isOnCD or hasChargeAvailable then
            state.desaturate = false
            state.highlight = true
            if isSecretCD and not hasChargeAvailable then
                if cdReadyAlpha ~= nil then
                    state.glowAlpha = cdReadyAlpha
                    if shouldHide then
                        state.cdAlpha = cdReadyAlpha
                    end
                else
                    state.highlight = false
                end
            end
        else
            if shouldHide then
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
                if shouldHide then
                    state.cdAlpha = cdReadyAlpha
                end
            else
                state.highlight = false
            end
        end
    else
        if shouldHide then
            state.active = false
        end
        state.desaturate = true
        state.highlight = false
    end
end

NS.RegisterProvider("spell", SpellProvider)
