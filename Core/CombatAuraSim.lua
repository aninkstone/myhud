local _, NS = ...

local CombatAuraSim = {}
NS.CombatAuraSim = CombatAuraSim

CombatAuraSim.MODE_OPTIONS = {
    { value = "auto", label = "自动识别 (按内置职业预设)" },
    { value = "none", label = "仅时间兜底 (不模拟扣层)" },
    { value = "consume_block", label = "受格挡消耗 (盾牌格挡/神圣之盾)" },
    { value = "consume_wound", label = "受伤害消耗 (闪电/水/大地之盾)" },
    { value = "consume_cast", label = "施法消耗 (自然迅捷/气定神闲)" },
    { value = "stack_cast", label = "同名施法叠层 (破甲/割伤/灼烧)" },
}

local SKILL_PRESETS = {
    ["盾牌格挡"] = { mode = "consume_block", icd = 0, defaultDur = 6, defaultStacks = 2 },
    ["神圣之盾"] = { mode = "consume_block", icd = 0, defaultDur = 10, defaultStacks = 4 },
    ["闪电之盾"] = { mode = "consume_wound", icd = 3.0, defaultDur = 600, defaultStacks = 3 },
    ["水之护盾"] = { mode = "consume_wound", icd = 3.0, defaultDur = 600, defaultStacks = 3 },
    ["大地之盾"] = { mode = "consume_wound", icd = 3.0, defaultDur = 600, defaultStacks = 6 },
    ["心灵之火"] = { mode = "consume_wound", icd = 0, defaultDur = 1800, defaultStacks = 20 },
    ["破甲攻击"] = { mode = "stack_cast", icd = 0, defaultDur = 30, defaultStacks = 5 },
    ["割伤"] = { mode = "stack_cast", icd = 0, defaultDur = 15, defaultStacks = 5 },
    ["强化灼烧"] = { mode = "stack_cast", icd = 0, defaultDur = 30, defaultStacks = 5 },
    ["灼烧"] = { mode = "stack_cast", icd = 0, defaultDur = 30, defaultStacks = 5 },
    ["自然迅捷"] = { mode = "consume_cast", icd = 0, defaultDur = 60, defaultStacks = 1 },
    ["元素掌握"] = { mode = "consume_cast", icd = 0, defaultDur = 60, defaultStacks = 1 },
    ["心灵专注"] = { mode = "consume_cast", icd = 0, defaultDur = 60, defaultStacks = 1 },
    ["气定神闲"] = { mode = "consume_cast", icd = 0, defaultDur = 60, defaultStacks = 1 },
}

local function TrimSpellText(rawSpell)
    if rawSpell == nil then
        return ""
    end
    local s = tostring(rawSpell)
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s
end

local function ResolvePresetForSpell(rawSpell)
    local key = TrimSpellText(rawSpell)
    if key == "" then
        return nil
    end

    local preset = SKILL_PRESETS[key]
    if preset then
        return preset
    end

    local spellID = tonumber(key)
    if not spellID and NS.Compat and NS.Compat.ResolveSpellID then
        spellID = NS.Compat.ResolveSpellID(key)
    end

    if spellID then
        local resolvedName = nil
        if C_Spell and C_Spell.GetSpellName then
            local ok, name = pcall(C_Spell.GetSpellName, spellID)
            if ok and name and (not NS.Compat.IsSecret(name)) then
                resolvedName = name
            end
        elseif GetSpellInfo then
            local ok, name = pcall(GetSpellInfo, spellID)
            if ok and name and (not NS.Compat.IsSecret(name)) then
                resolvedName = name
            end
        end

        if resolvedName and resolvedName ~= "" then
            return SKILL_PRESETS[resolvedName]
        end
    end

    return nil
end

local function ResolveSimProfile(cfg)
    local preset = cfg and ResolvePresetForSpell(cfg.spell) or nil
    local mode = (cfg and cfg.combatSimMode) or "auto"
    if mode == "auto" then
        if preset then
            mode = preset.mode
        else
            mode = "none"
        end
    end

    local icd = tonumber(cfg and cfg.combatSimIcd) or 0
    if icd <= 0 and preset and preset.icd then
        icd = preset.icd
    end

    local dur = tonumber(cfg and cfg.fallbackDuration) or 0
    if dur <= 0 and preset and preset.defaultDur then
        dur = preset.defaultDur
    end

    local maxStacks = tonumber(cfg and cfg.combatSimMaxStacks) or 0
    if maxStacks <= 0 then
        if cfg and cfg.kind == "bar" and tonumber(cfg.segments) and tonumber(cfg.segments) > 0 then
            maxStacks = math.floor(tonumber(cfg.segments))
        elseif preset and preset.defaultStacks then
            maxStacks = preset.defaultStacks
        else
            maxStacks = 1
        end
    else
        maxStacks = math.floor(maxStacks)
    end

    return mode, icd, dur, maxStacks
end

local function IsMatchingCast(cfgSpell, castSpellID)
    local normalizedSpell = TrimSpellText(cfgSpell)
    if normalizedSpell == "" then
        return false
    end
    if not castSpellID or NS.Compat.IsSecret(castSpellID) then
        return false
    end

    local numericID = tonumber(normalizedSpell)
    if numericID and castSpellID == numericID then
        return true
    end

    local targetID = NS.Compat.ResolveSpellID(normalizedSpell)
    if targetID and castSpellID == targetID then
        return true
    end

    if C_Spell and C_Spell.GetSpellName then
        local ok, castName = pcall(C_Spell.GetSpellName, castSpellID)
        if ok and castName and (not NS.Compat.IsSecret(castName)) and castName == normalizedSpell then
            return true
        end
    elseif GetSpellInfo then
        local ok, castName = pcall(GetSpellInfo, castSpellID)
        if ok and castName and (not NS.Compat.IsSecret(castName)) and castName == normalizedSpell then
            return true
        end
    end

    return false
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

local function EnsureSimState(frame, cfg)
    local cfgId = cfg and cfg.id or nil
    if not frame._auraSim then
        frame._auraSim = { ownerCfgId = cfgId, expireGen = 0 }
    elseif cfgId and frame._auraSim.ownerCfgId ~= cfgId then
        frame._auraSim.expireGen = (frame._auraSim.expireGen or 0) + 1
        frame._auraSim = { ownerCfgId = cfgId, expireGen = 0 }
    end
    return frame._auraSim
end

local function ScheduleExpiry(frame, sim)
    sim.expireGen = (sim.expireGen or 0) + 1
    if not sim.expTime or not C_Timer or not C_Timer.After then
        return
    end

    local delay = sim.expTime - GetTime()
    if delay <= 0 then
        return
    end

    local gen = sim.expireGen
    C_Timer.After(delay + 0.05, function()
        if not frame or not frame.cfg then
            return
        end
        if frame._auraSim ~= sim or sim.expireGen ~= gen then
            return
        end
        if sim.expTime and sim.expTime <= GetTime() then
            CombatAuraSim.Clear(frame)
            if NS.Engine and NS.Engine.EvaluateFrame then
                NS.Engine.EvaluateFrame(frame)
            end
        end
    end)
end

function CombatAuraSim.Clear(frame)
    if not frame or not frame._auraSim then
        return
    end
    local sim = frame._auraSim
    sim.expireGen = (sim.expireGen or 0) + 1
    sim.active = false
    sim.duration = nil
    sim.expTime = nil
    sim.stacks = nil
    sim.trackedAuraID = nil
    sim.pendingCastTime = nil
    sim.bindTime = nil
    sim.castLockTime = nil
    sim.lastProcTime = nil
end

function CombatAuraSim.AppendSubscriptions(subs, unit, cfg)
    local mode = ResolveSimProfile(cfg)
    if mode == "consume_block" or mode == "consume_wound" then
        if unit == "player" then
            table.insert(subs, { event = "UNIT_COMBAT", unit = "player" })
        end
    end
end

function CombatAuraSim.RecordSnapshot(frame, cfg, aura)
    if not frame or not aura then
        return
    end

    local Compat = NS.Compat
    local sim = EnsureSimState(frame, cfg)
    sim.active = true

    if aura.stacks ~= nil and (not Compat.IsSecret(aura.stacks)) and aura.stacks > 0 then
        sim.stacks = aura.stacks
    else
        sim.stacks = 1
    end

    if aura.duration and aura.expirationTime then
        if (not Compat.IsSecret(aura.duration)) and (not Compat.IsSecret(aura.expirationTime)) then
            if aura.duration > 0 and aura.expirationTime > 0 then
                local prevExp = sim.expTime or 0
                sim.duration = aura.duration
                sim.expTime = aura.expirationTime
                if math.abs(prevExp - aura.expirationTime) > 0.25 then
                    ScheduleExpiry(frame, sim)
                end
            end
        end
    end

    if aura.auraInstanceID ~= nil and (not Compat.IsSecret(aura.auraInstanceID)) then
        sim.trackedAuraID = aura.auraInstanceID
    end
end

function CombatAuraSim.HandleEvent(frame, unit, cfg, event, ...)
    if not frame or not event then
        return
    end

    local Compat = NS.Compat
    local now = GetTime()
    local mode, icd, dur, maxStacks = ResolveSimProfile(cfg)
    local sim = EnsureSimState(frame, cfg)

    if event == "PLAYER_TARGET_CHANGED" and unit == "target" then
        CombatAuraSim.Clear(frame)
        return
    end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local castUnit, _, castSpellID = ...
        if Compat.IsSecret(castUnit) or castUnit ~= "player" then
            return
        end

        if IsMatchingCast(cfg.spell, castSpellID) then
            if mode == "stack_cast" then
                local prevStacks = 0
                if sim.active and sim.stacks and (not sim.expTime or sim.expTime > now) then
                    prevStacks = sim.stacks
                end
                sim.stacks = math.min(maxStacks, prevStacks + 1)
            else
                sim.stacks = maxStacks
            end

            sim.active = true
            sim.castLockTime = now
            sim.lastProcTime = 0
            if dur > 0 then
                sim.duration = dur
                sim.expTime = now + dur
                ScheduleExpiry(frame, sim)
            else
                sim.duration = nil
                sim.expTime = nil
            end

            sim.trackedAuraID = nil
            if sim.recentAuraID and sim.recentAuraTime and (now - sim.recentAuraTime) <= 0.15 then
                sim.trackedAuraID = sim.recentAuraID
                sim.bindTime = now
                sim.pendingCastTime = nil
            else
                sim.pendingCastTime = now
            end
            return
        end

        if mode == "consume_cast" and sim.active and sim.stacks and sim.stacks > 0 then
            if (now - (sim.castLockTime or 0)) > 0.05 then
                sim.stacks = sim.stacks - 1
                if sim.stacks <= 0 then
                    CombatAuraSim.Clear(frame)
                end
            end
        end
        return
    end

    if event == "UNIT_COMBAT" then
        if unit ~= "player" or (not sim.active) or (not sim.stacks) or sim.stacks <= 0 then
            return
        end
        if sim.expTime and sim.expTime <= now then
            CombatAuraSim.Clear(frame)
            return
        end

        local combatUnit, action, flag = ...
        if Compat.IsSecret(combatUnit) or combatUnit ~= "player" then
            return
        end
        if Compat.IsSecret(action) or Compat.IsSecret(flag) then
            return
        end

        local matched = false
        if mode == "consume_block" then
            if action == "BLOCK" or flag == "BLOCK_REDUCED" then
                matched = true
            end
        elseif mode == "consume_wound" then
            if action == "WOUND" then
                matched = true
            end
        end

        if matched then
            if icd > 0 and (now - (sim.lastProcTime or 0)) < icd then
                return
            end
            sim.lastProcTime = now
            sim.stacks = sim.stacks - 1
            if sim.stacks <= 0 then
                CombatAuraSim.Clear(frame)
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

        if sim.trackedAuraID then
            if ListContains(updateInfo.removedAuraInstanceIDs, sim.trackedAuraID) then
                CombatAuraSim.Clear(frame)
                return
            end

            if mode == "none" and ListContains(updateInfo.updatedAuraInstanceIDs, sim.trackedAuraID) then
                if (now - (sim.bindTime or 0)) > 0.15 and sim.stacks and sim.stacks > 1 then
                    sim.stacks = sim.stacks - 1
                end
                return
            end

            local isFull = updateInfo.isFullUpdate
            if (not InCombatLockdown()) and (not Compat.IsSecret(isFull)) and isFull and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
                local ok, data = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, sim.trackedAuraID)
                if ok and not data then
                    CombatAuraSim.Clear(frame)
                    return
                end
            end
        end

        local candidateID = PickAuraInstanceIDFromUpdate(updateInfo, cfg.spell)
        if candidateID then
            sim.recentAuraID = candidateID
            sim.recentAuraTime = now

            if sim.pendingCastTime and (now - sim.pendingCastTime) <= 0.30 and not sim.trackedAuraID then
                sim.trackedAuraID = candidateID
                sim.bindTime = now
                sim.pendingCastTime = nil
            end
        end
    end
end

function CombatAuraSim.ResolveFallback(frame, cfg, isSecret)
    if not frame or not frame._auraSim then
        return false, nil, nil, nil, 1
    end

    if not isSecret then
        CombatAuraSim.Clear(frame)
        return false, nil, nil, nil, 1
    end

    local sim = frame._auraSim
    if not sim.active then
        return false, nil, nil, nil, 1
    end

    local now = GetTime()
    if sim.expTime and sim.expTime <= now then
        CombatAuraSim.Clear(frame)
        return false, nil, nil, nil, 1
    end

    local _, _, _, maxStacks = ResolveSimProfile(cfg)
    local stacks = sim.stacks or maxStacks
    if stacks <= 0 then
        CombatAuraSim.Clear(frame)
        return false, nil, nil, nil, maxStacks
    end

    return true, sim.duration, sim.expTime, stacks, maxStacks
end
