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

local function IsMatchingCast(cfgSpell, castSpellID)
    if not castSpellID or NS.Compat.IsSecret(castSpellID) then
        return false
    end

    local targetID = NS.Compat.ResolveSpellID(cfgSpell)
    if targetID and castSpellID == targetID then
        return true
    end

    if C_Spell and C_Spell.GetSpellName then
        local ok, castName = pcall(C_Spell.GetSpellName, castSpellID)
        if ok and castName and (not NS.Compat.IsSecret(castName)) and castName == cfgSpell then
            return true
        end
    end

    return false
end

local function ClearLocalTracking(frame)
    if not frame then
        return
    end
    frame._localDuration = nil
    frame._localExpTime = nil
    frame._localStacks = nil
    frame._trackedAuraID = nil
    frame._pendingCastTime = nil
    frame._bindTime = nil
end

local function ListContains(list, target)
    if target == nil or list == nil then
        return false
    end
    if NS.Compat.IsSecret(list) or type(list) ~= "table" then
        return false
    end

    local ok, found = pcall(function()
        for i = 1, #list do
            local v = list[i]
            if (not NS.Compat.IsSecret(v)) and v == target then
                return true
            end
        end
        return false
    end)

    if ok then
        return found
    end
    return false
end

local function PickAuraInstanceIDFromUpdate(updateInfo, cfgSpell)
    local Compat = NS.Compat
    if updateInfo == nil or Compat.IsSecret(updateInfo) or type(updateInfo) ~= "table" then
        return nil
    end

    local targetID = Compat.ResolveSpellID(cfgSpell)

    local added = updateInfo.addedAuras
    if added ~= nil and (not Compat.IsSecret(added)) and type(added) == "table" then
        local ok, foundID = pcall(function()
            if #added > 0 then
                for i = 1, #added do
                    local a = added[i]
                    if a ~= nil and (not Compat.IsSecret(a)) and type(a) == "table" then
                        local instID = a.auraInstanceID
                        if instID ~= nil and (not Compat.IsSecret(instID)) then
                            if targetID and (not Compat.IsSecret(a.spellId)) and a.spellId == targetID then
                                return instID
                            end
                            if (not Compat.IsSecret(a.name)) and a.name == cfgSpell then
                                return instID
                            end
                        end
                    end
                end

                local fallback = added[#added]
                if fallback ~= nil and (not Compat.IsSecret(fallback)) and type(fallback) == "table" then
                    if fallback.auraInstanceID ~= nil and (not Compat.IsSecret(fallback.auraInstanceID)) then
                        return fallback.auraInstanceID
                    end
                end
            end
            return nil
        end)
        if ok and foundID ~= nil then
            return foundID
        end
    end

    local updated = updateInfo.updatedAuraInstanceIDs
    if updated ~= nil and (not Compat.IsSecret(updated)) and type(updated) == "table" then
        local ok, foundID = pcall(function()
            if #updated > 0 then
                local lastID = updated[#updated]
                if lastID ~= nil and (not Compat.IsSecret(lastID)) then
                    return lastID
                end
            end
            return nil
        end)
        if ok and foundID ~= nil then
            return foundID
        end
    end

    return nil
end

local function HandleAuraLifecycle(frame, unit, cfg, event, ...)
    if not frame then
        return
    end

    local Compat = NS.Compat
    local now = GetTime()

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local castUnit, _, castSpellID = ...
        if (not Compat.IsSecret(castUnit)) and castUnit == "player" and IsMatchingCast(cfg.spell, castSpellID) then
            local dur = tonumber(cfg.fallbackDuration) or 0
            if dur > 0 then
                frame._localDuration = dur
                frame._localExpTime = now + dur
                frame._localStacks = math.max(1, tonumber(cfg.segments) or 1)
                frame._trackedAuraID = nil

                if frame._recentAuraID and frame._recentAuraTime and (now - frame._recentAuraTime) <= 0.15 then
                    frame._trackedAuraID = frame._recentAuraID
                    frame._bindTime = now
                    frame._pendingCastTime = nil
                else
                    frame._pendingCastTime = now
                end
            end
        end
        return
    end

    if event == "UNIT_AURA" then
        local auraUnit, updateInfo = ...
        if Compat.IsSecret(auraUnit) or auraUnit ~= unit then
            return
        end
        if updateInfo == nil or Compat.IsSecret(updateInfo) or type(updateInfo) ~= "table" then
            return
        end

        if frame._trackedAuraID then
            if ListContains(updateInfo.removedAuraInstanceIDs, frame._trackedAuraID) then
                ClearLocalTracking(frame)
                return
            end

            if ListContains(updateInfo.updatedAuraInstanceIDs, frame._trackedAuraID) then
                if (now - (frame._bindTime or 0)) > 0.15 and frame._localStacks and frame._localStacks > 1 then
                    frame._localStacks = frame._localStacks - 1
                end
                return
            end

            local isFull = updateInfo.isFullUpdate
            if (not Compat.IsSecret(isFull)) and isFull and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
                local ok, data = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, frame._trackedAuraID)
                if ok and not data then
                    ClearLocalTracking(frame)
                    return
                end
            end
        end

        local candidateID = PickAuraInstanceIDFromUpdate(updateInfo, cfg.spell)
        if candidateID then
            frame._recentAuraID = candidateID
            frame._recentAuraTime = now

            if frame._pendingCastTime and (now - frame._pendingCastTime) <= 0.30 and not frame._trackedAuraID then
                frame._trackedAuraID = candidateID
                frame._bindTime = now
                frame._pendingCastTime = nil
            end
        end
    end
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

    return subs
end

function AuraBarProvider.Evaluate(cfg, state, frame, event, ...)
    local Compat = NS.Compat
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

    HandleAuraLifecycle(frame, unit, cfg, event, ...)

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
        return
    end

    if isSecret and frame and frame._localExpTime and frame._localDuration then
        if frame._localExpTime > GetTime() then
            state.active = true
            state.duration = frame._localDuration
            state.expirationTime = frame._localExpTime
            state.stacks = frame._localStacks or math.max(1, tonumber(cfg.segments) or 1)
            return
        else
            ClearLocalTracking(frame)
        end
    elseif not isSecret then
        ClearLocalTracking(frame)
    end

    state.active = false
end

NS.RegisterProvider("aura_bar", AuraBarProvider)
