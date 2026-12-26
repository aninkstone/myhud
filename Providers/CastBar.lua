local _, NS = ...

local CastBarProvider = {
    displayName = "施法条",
    order = 1,
    supportedKinds = { castbar = true },
}

function CastBarProvider.GetSubscriptions(cfg)
    local unit = cfg.unit or "player"
    local subs = {
        { event = "UNIT_SPELLCAST_START", unit = unit },
        { event = "UNIT_SPELLCAST_STOP", unit = unit },
        { event = "UNIT_SPELLCAST_FAILED", unit = unit },
        { event = "UNIT_SPELLCAST_INTERRUPTED", unit = unit },
        { event = "UNIT_SPELLCAST_DELAYED", unit = unit },
        { event = "UNIT_SPELLCAST_CHANNEL_START", unit = unit },
        { event = "UNIT_SPELLCAST_CHANNEL_UPDATE", unit = unit },
        { event = "UNIT_SPELLCAST_CHANNEL_STOP", unit = unit },
        { event = "UNIT_SPELLCAST_INTERRUPTIBLE", unit = unit },
        { event = "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", unit = unit },
        "PLAYER_ENTERING_WORLD",
    }

    if unit == "target" then
        table.insert(subs, "PLAYER_TARGET_CHANGED")
    end

    return subs
end

function CastBarProvider.Evaluate(cfg, state)
    local Compat = NS.Compat
    local unit = cfg.unit or "player"
    state.unit = unit

    if not UnitExists(unit) then
        state.active = false
        return
    end

    local name, text, texture, startTimeMS, endTimeMS, _, _, notInterruptible = UnitCastingInfo(unit)
    local isChannel = false

    if not name then
        name, text, texture, startTimeMS, endTimeMS, _, notInterruptible = UnitChannelInfo(unit)
        isChannel = true
    end

    if not name then
        state.active = false
        return
    end

    state.active = true
    state.isChannel = isChannel
    state.spellName = (text and text ~= "") and text or name
    state.icon = texture or 134400

    if not Compat.IsSecret(startTimeMS) and not Compat.IsSecret(endTimeMS) and startTimeMS and endTimeMS then
        state.startTime = startTimeMS / 1000
        state.endTime = endTimeMS / 1000
        state.duration = math.max(0.01, state.endTime - state.startTime)
    else
        state.startTime = nil
        state.endTime = nil
        state.duration = nil
    end

    if not Compat.IsSecret(notInterruptible) then
        state.notInterruptible = notInterruptible and true or false
    else
        state.notInterruptible = false
    end

    state.isHostile = (unit ~= "player") and UnitCanAttack("player", unit) and true or false
end

NS.RegisterProvider("castbar", CastBarProvider)
