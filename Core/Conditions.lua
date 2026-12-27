local _, NS = ...

local Conditions = {}
NS.Conditions = Conditions

Conditions.VISIBILITY_OPTIONS = {
    { value = "always", label = "始终显示" },
    { value = "combat", label = "仅战斗中" },
    { value = "out_combat", label = "仅脱战时" },
    { value = "combat_or_target", label = "战斗或有目标" },
}

Conditions.LOGIC_OPTIONS = {
    { value = "all", label = "满足全部" },
    { value = "any", label = "满足任一" },
}

Conditions.TYPE_OPTIONS = {
    { value = "target_hp", label = "目标血量 %" },
    { value = "player_hp", label = "自身血量 %" },
    { value = "player_power", label = "自身资源 %" },
    { value = "player_buff", label = "自身 Buff" },
    { value = "target_debuff", label = "目标 Debuff" },
    { value = "stance", label = "当前姿态 / 形态" },
    { value = "spell_state", label = "技能状态" },
    { value = "spell_range", label = "技能射程" },
    { value = "combat", label = "战斗状态" },
}

Conditions.COMBAT_OPTIONS = {
    { value = "in_combat", label = "进入战斗 (战斗中)" },
    { value = "out_combat", label = "离开战斗 (脱战)" },
}

Conditions.RANGE_OPTIONS = {
    { value = "in_range", label = "目标在射程内" },
    { value = "out_of_range", label = "目标超出射程" },
}

Conditions.NUM_OP_OPTIONS = {
    { value = "lte", label = "≤" },
    { value = "gte", label = "≥" },
}

Conditions.AURA_OP_OPTIONS = {
    { value = "has", label = "存在" },
    { value = "missing", label = "缺少" },
    { value = "stacks_lt", label = "层数 <" },
    { value = "stacks_gte", label = "层数 ≥" },
}

Conditions.SPELL_STATE_OPTIONS = {
    { value = "usable", label = "可用且就绪" },
    { value = "ready", label = "仅需冷却就绪" },
}

function Conditions.CreateDefaultRule(ruleType)
    if ruleType == "target_hp" then
        return { type = "target_hp", op = "lte", val = 20 }
    end
    if ruleType == "player_hp" then
        return { type = "player_hp", op = "lte", val = 50 }
    end
    if ruleType == "player_power" then
        return { type = "player_power", op = "gte", val = 15 }
    end
    if ruleType == "player_buff" then
        return { type = "player_buff", op = "has", name = "", stacks = 1 }
    end
    if ruleType == "target_debuff" then
        return { type = "target_debuff", op = "missing", name = "", stacks = 5 }
    end
    if ruleType == "stance" then
        return { type = "stance", val = "1" }
    end
    if ruleType == "spell_range" then
        return { type = "spell_range", val = "in_range" }
    end
    if ruleType == "combat" then
        return { type = "combat", val = "in_combat" }
    end
    return { type = "spell_state", val = "usable" }
end

function Conditions.CheckVisibility(visibility)
    local cond = visibility or "always"
    if cond == "always" then
        return true
    end

    local inCombat = NS.Compat.InCombat()
    if cond == "combat" then
        return inCombat
    end

    if cond == "out_combat" then
        return not inCombat
    end

    if cond == "combat_or_target" then
        if inCombat then
            return true
        end
        return NS.Compat.HasAttackableTarget()
    end

    return true
end

function Conditions.GetSubscriptions(cfg)
    local subs = {}
    local vis = cfg.visibility or "always"
    if vis ~= "always" then
        table.insert(subs, "PLAYER_REGEN_DISABLED")
        table.insert(subs, "PLAYER_REGEN_ENABLED")
        if vis == "combat_or_target" then
            table.insert(subs, "PLAYER_TARGET_CHANGED")
        end
    end

    local list = cfg.conditions
    if type(list) ~= "table" or #list == 0 then
        return subs
    end

    for i = 1, #list do
        local rule = list[i]
        local t = rule.type
        if t == "target_hp" then
            table.insert(subs, "PLAYER_TARGET_CHANGED")
            table.insert(subs, { event = "UNIT_HEALTH", unit = "target" })
            table.insert(subs, { event = "UNIT_MAXHEALTH", unit = "target" })
        elseif t == "player_hp" then
            table.insert(subs, { event = "UNIT_HEALTH", unit = "player" })
            table.insert(subs, { event = "UNIT_MAXHEALTH", unit = "player" })
        elseif t == "player_power" then
            table.insert(subs, { event = "UNIT_POWER_UPDATE", unit = "player" })
            table.insert(subs, { event = "UNIT_MAXPOWER", unit = "player" })
            table.insert(subs, { event = "UNIT_DISPLAYPOWER", unit = "player" })
        elseif t == "player_buff" then
            if NS.Compat and NS.Compat.RegisterTrackedAura then
                NS.Compat.RegisterTrackedAura("player", rule.name)
            end
            table.insert(subs, { event = "UNIT_AURA", unit = "player" })
            table.insert(subs, "PLAYER_REGEN_DISABLED")
            table.insert(subs, "PLAYER_REGEN_ENABLED")
        elseif t == "target_debuff" then
            if NS.Compat and NS.Compat.RegisterTrackedAura then
                NS.Compat.RegisterTrackedAura("target", rule.name)
            end
            table.insert(subs, "PLAYER_TARGET_CHANGED")
            table.insert(subs, { event = "UNIT_AURA", unit = "target" })
            table.insert(subs, "PLAYER_REGEN_DISABLED")
            table.insert(subs, "PLAYER_REGEN_ENABLED")
        elseif t == "stance" then
            table.insert(subs, "UPDATE_SHAPESHIFT_FORM")
        elseif t == "spell_state" then
            table.insert(subs, "SPELL_UPDATE_COOLDOWN")
            table.insert(subs, "SPELL_UPDATE_CHARGES")
            table.insert(subs, "SPELL_UPDATE_USABLE")
            table.insert(subs, "ACTIONBAR_UPDATE_USABLE")
        elseif t == "spell_range" then
            table.insert(subs, "PLAYER_TARGET_CHANGED")
        elseif t == "combat" then
            table.insert(subs, "PLAYER_REGEN_DISABLED")
            table.insert(subs, "PLAYER_REGEN_ENABLED")
        end
    end

    return subs
end

local function EvaluateSingleRule(rule, idx, cfg, frame)
    local Compat = NS.Compat
    local t = rule.type

    if t == "target_hp" then
        if not Compat.HasAttackableTarget() then
            return "bool", false
        end
        local ok, alpha = Compat.EvaluatePercentCurve(frame, "cond_" .. tostring(idx), "target", false, rule.op or "lte", rule.val or 20)
        if not ok or alpha == nil then
            return "bool", false
        end
        if Compat.IsSecret(alpha) then
            return "secret", alpha
        end
        return "bool", alpha > 0

    elseif t == "player_hp" then
        local ok, alpha = Compat.EvaluatePercentCurve(frame, "cond_" .. tostring(idx), "player", false, rule.op or "lte", rule.val or 50)
        if not ok or alpha == nil then
            return "bool", false
        end
        if Compat.IsSecret(alpha) then
            return "secret", alpha
        end
        return "bool", alpha > 0

    elseif t == "player_power" then
        local ok, alpha = Compat.EvaluatePercentCurve(frame, "cond_" .. tostring(idx), "player", true, rule.op or "gte", rule.val or 15)
        if not ok or alpha == nil then
            return "bool", false
        end
        if Compat.IsSecret(alpha) then
            return "secret", alpha
        end
        return "bool", alpha > 0

    elseif t == "player_buff" or t == "target_debuff" then
        local auraName = rule.name
        if not auraName or auraName == "" then
            return "bool", true
        end

        local isDebuff = (t == "target_debuff")
        local unit = isDebuff and "target" or "player"
        if Compat.RegisterTrackedAura then
            Compat.RegisterTrackedAura(unit, auraName)
        end

        local isUp = false
        local stacks = 0
        local isSecret = false
        if not isDebuff then
            isUp, stacks, _, isSecret = Compat.IsBuffUp(auraName, "player", false)
        else
            if not Compat.HasAttackableTarget() then
                return "bool", false
            end
            isUp, stacks, _, isSecret = Compat.IsDebuffUp(auraName, "target", false)
        end

        if isSecret then
            if Compat.QueryCombatAuraCache then
                isUp, stacks = Compat.QueryCombatAuraCache(unit, auraName, isDebuff)
            else
                return "bool", false
            end
        end

        local op = rule.op or "has"
        local reqStacks = tonumber(rule.stacks) or 1
        if op == "has" then
            return "bool", isUp
        elseif op == "missing" then
            return "bool", not isUp
        elseif op == "stacks_lt" then
            return "bool", (not isUp) or (stacks < reqStacks)
        elseif op == "stacks_gte" then
            return "bool", isUp and (stacks >= reqStacks)
        end
        return "bool", isUp

    elseif t == "stance" then
        local req = tonumber(rule.val) or 1
        return "bool", Compat.GetStance() == req

    elseif t == "spell_state" then
        if rule.val == "ready" then
            return "bool", Compat.IsSpellReady(cfg.spell)
        end
        return "bool", Compat.IsSpellUsableAndReady(cfg.spell)

    elseif t == "spell_range" then
        if not UnitExists("target") then
            return "bool", false
        end
        local inRange, isSecret = Compat.IsSpellInRange(cfg.spell, "target")
        if isSecret then
            return "bool", false
        end
        if rule.val == "out_of_range" then
            return "bool", not inRange
        end
        return "bool", inRange

    elseif t == "combat" then
        local inCombat = UnitAffectingCombat("player") and true or false
        if rule.val == "out_combat" then
            return "bool", not inCombat
        end
        return "bool", inCombat
    end

    return "bool", true
end

function Conditions.Evaluate(cfg, state, frame)
    local list = cfg.conditions
    if type(list) ~= "table" or #list == 0 then
        return true
    end

    local logic = cfg.condLogic or "all"
    local secretAlphas = {}

    if logic == "all" then
        for i = 1, #list do
            local kind, val = EvaluateSingleRule(list[i], i, cfg, frame)
            if kind == "bool" then
                if not val then
                    return false
                end
            else
                table.insert(secretAlphas, val)
            end
        end

        if #secretAlphas >= 1 then
            state.outerAlpha = secretAlphas[1]
        end
        if #secretAlphas >= 2 then
            state.innerAlpha = secretAlphas[2]
        end
        return true
    else
        local anyTrue = false
        for i = 1, #list do
            local kind, val = EvaluateSingleRule(list[i], i, cfg, frame)
            if kind == "bool" then
                if val then
                    anyTrue = true
                    break
                end
            else
                table.insert(secretAlphas, val)
            end
        end

        if anyTrue then
            return true
        end

        if #secretAlphas >= 1 then
            state.outerAlpha = secretAlphas[1]
            return true
        end

        return false
    end
end
