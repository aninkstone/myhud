local _, NS = ...

local Compat = {}
NS.Compat = Compat

Compat.GLOW_OPTIONS = {
    { value = "none", label = "无光晕" },
    { value = "inner", label = "内发光 (柔和内缘)" },
    { value = "pixel", label = "像素流光 (跑马灯)" },
    { value = "autocast", label = "星光环绕 (自动施法)" },
    { value = "pulse", label = "外发光脉冲 (呼吸)" },
    { value = "border", label = "实线亮框 (极简)" },
}

Compat.MOTION_OPTIONS = {
    { value = "none", label = "无动作" },
    { value = "shake_h", label = "左右晃动 (丝滑)" },
    { value = "shake_v", label = "上下跳动" },
    { value = "bounce", label = "弹跳缩放" },
    { value = "rock", label = "左右摇摆" },
    { value = "pulse_scale", label = "呼吸放大" },
}

Compat.BAR_TEXTURE_OPTIONS = {
    { value = "flat", label = "极简纯色 (Flat)", path = "Interface\\Buttons\\WHITE8X8" },
    { value = "flat_grad", label = "现代微渐变 (扁平高光)", path = "Interface\\Buttons\\WHITE8X8" },
    { value = "smooth", label = "平滑微光 (Raid)", path = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" },
    { value = "modern", label = "现代柔和 (BarFill)", path = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill" },
    { value = "blizzard", label = "暴雪经典状态条", path = "Interface\\TargetingFrame\\UI-StatusBar" },
}

Compat.UNIT_HP_COLOR_OPTIONS = {
    { value = "auto", label = "自动 (职业 / 阵营色)" },
    { value = "green", label = "经典翠绿" },
    { value = "dark_slate", label = "深灰暗色 (ElvUI风)" },
    { value = "gold", label = "鎏金色" },
    { value = "red", label = "暗红色" },
    { value = "blue", label = "深蓝色" },
}

Compat.UNIT_PW_COLOR_OPTIONS = {
    { value = "auto", label = "自动 (怒气/能量/法力色)" },
    { value = "rage_red", label = "经典怒气红" },
    { value = "energy_yellow", label = "能量亮黄" },
    { value = "mana_blue", label = "法力湛蓝" },
    { value = "gold", label = "金黄色" },
    { value = "white", label = "纯白色" },
}

Compat.BAR_COLOR_OPTIONS = {
    { value = "auto", label = "自动 (资源 / 职业默认色)" },
    { value = "gold", label = "金黄 (盾牌/物理)" },
    { value = "blue", label = "冰蓝 (闪电/法术)" },
    { value = "green", label = "翠绿 (血量/治疗)" },
    { value = "red", label = "烈红 (怒气/减益)" },
    { value = "yellow", label = "亮黄 (能量/集中)" },
    { value = "purple", label = "紫罗兰 (暗影/奥术)" },
    { value = "cyan", label = "青色 (防护/控制)" },
    { value = "white", label = "纯白色" },
}

local BAR_COLOR_PRESETS = {
    gold = { 0.95, 0.76, 0.22 },
    blue = { 0.25, 0.68, 0.98 },
    green = { 0.22, 0.84, 0.30 },
    red = { 0.88, 0.24, 0.22 },
    yellow = { 0.96, 0.86, 0.24 },
    purple = { 0.74, 0.42, 0.96 },
    cyan = { 0.20, 0.86, 0.84 },
    white = { 0.92, 0.92, 0.95 },
}

function Compat.GetUnitDisplayName(unit)
    if not unit then
        return ""
    end

    local firstName, secondName = UnitName(unit)
    if firstName == nil then
        return ""
    end

    local sepConsts = Constants and Constants.CharacterNameSeparatorConsts
    local sep = sepConsts and sepConsts.CHARACTERNAME_SURNAME_SEPARATOR
    if sep and secondName ~= nil then
        if (not Compat.IsSecret(firstName)) and (not Compat.IsSecret(secondName)) then
            if secondName ~= "" then
                return firstName .. sep .. secondName
            end
        end
    end

    return firstName
end

function Compat.GetPresetColor(colorKey)
    if colorKey and BAR_COLOR_PRESETS[colorKey] then
        return BAR_COLOR_PRESETS[colorKey]
    end
    return nil
end

function Compat.ScanUnitAurasForDisplay(unit, filter, maxCount, outList)
    outList = outList or {}
    if not unit or not UnitExists(unit) then
        return outList
    end

    local limit = tonumber(maxCount) or 12
    if #outList >= limit then
        return outList
    end

    local isHarmful = (type(filter) == "string" and string.find(filter, "HARMFUL", 1, true) ~= nil)
    local idx = 1

    while idx <= 40 and #outList < limit do
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, idx, filter)
            if not ok or data == nil then
                break
            end

            local auraInstanceID = data.auraInstanceID
            local durationObj = nil
            if auraInstanceID ~= nil and C_UnitAuras.GetAuraDuration then
                local okDur, obj = pcall(C_UnitAuras.GetAuraDuration, unit, auraInstanceID)
                if okDur and obj ~= nil then
                    durationObj = obj
                end
            end

            local countText = nil
            if auraInstanceID ~= nil and C_UnitAuras.GetAuraApplicationDisplayCount then
                local okCnt, txt = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, auraInstanceID, 2, 999)
                if okCnt and txt ~= nil then
                    countText = txt
                end
            end
            if countText == nil and data.applications ~= nil and (not Compat.IsSecret(data.applications)) then
                if data.applications > 1 then
                    countText = tostring(data.applications)
                end
            end

            table.insert(outList, {
                icon = data.icon,
                countText = countText,
                isHarmful = isHarmful,
                durationObj = durationObj,
                duration = data.duration,
                expirationTime = data.expirationTime,
                auraInstanceID = auraInstanceID,
                index = idx,
                filter = filter,
            })
        elseif UnitAura then
            local name, icon, count, _, duration, expirationTime = UnitAura(unit, idx, filter)
            if name == nil then
                break
            end

            local countText = nil
            if count ~= nil and (not Compat.IsSecret(count)) then
                if count > 1 then
                    countText = tostring(count)
                end
            end

            table.insert(outList, {
                icon = icon,
                countText = countText,
                isHarmful = isHarmful,
                durationObj = nil,
                duration = duration,
                expirationTime = expirationTime,
                auraInstanceID = nil,
                index = idx,
                filter = filter,
            })
        else
            break
        end

        idx = idx + 1
    end

    return outList
end

Compat.SOUND_OPTIONS = {
    { value = "none", label = "无提示音", soundID = nil },
    { value = "ready", label = "准备确认音", soundID = (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960 },
    { value = "raid_warning", label = "团队警报", soundID = (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959 },
    { value = "bell", label = "清脆铃声", soundID = (SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_3) or 12867 },
    { value = "bell_soft", label = "柔和钟声", soundID = (SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_2) or 12889 },
    { value = "quest", label = "任务完成音", soundID = (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE) or 878 },
    { value = "map_ping", label = "地图提示音", soundID = (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175 },
    { value = "tell", label = "密语提示音", soundID = (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081 },
    { value = "levelup", label = "升级号角", soundID = (SOUNDKIT and SOUNDKIT.LEVELUP) or 888 },
    { value = "pvp_horn", label = "战场号角", soundID = (SOUNDKIT and SOUNDKIT.PVP_THROUGH_QUEUE) or 8459 },
    { value = "coin", label = "清脆金币声", soundID = (SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 120 },
    { value = "invite", label = "组队邀请音", soundID = (SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE) or 880 },
    { value = "auction", label = "拍卖行铃音", soundID = (SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN) or 5274 },
    { value = "bonus", label = "好运符提示", soundID = (SOUNDKIT and SOUNDKIT.UI_BONUS_LOOT_ROLL_END) or 31581 },
}

local cachedScale100Curve = nil

function Compat.GetBarTexture(key)
    for i = 1, #Compat.BAR_TEXTURE_OPTIONS do
        if Compat.BAR_TEXTURE_OPTIONS[i].value == key then
            return Compat.BAR_TEXTURE_OPTIONS[i].path
        end
    end
    return "Interface\\Buttons\\WHITE8X8"
end

function Compat.GetScale100Curve()
    if cachedScale100Curve then
        return cachedScale100Curve
    end

    if CurveConstants and CurveConstants.ScaleTo100 then
        cachedScale100Curve = CurveConstants.ScaleTo100
        return cachedScale100Curve
    end

    if C_CurveUtil and C_CurveUtil.CreateCurve then
        local curve = C_CurveUtil.CreateCurve()
        if Enum and Enum.LuaCurveType and Enum.LuaCurveType.Linear then
            curve:SetType(Enum.LuaCurveType.Linear)
        end
        curve:AddPoint(0.0, 0)
        curve:AddPoint(1.0, 100)
        cachedScale100Curve = curve
        return cachedScale100Curve
    end

    return nil
end

function Compat.IsSecret(value)
    if issecretvalue then
        return issecretvalue(value)
    end
    return false
end

function Compat.NormalizeSpellInput(spellInput)
    if not spellInput or spellInput == "" then
        return nil
    end

    local num = tonumber(spellInput)
    if num then
        return num
    end

    return spellInput
end

function Compat.GetSpellIcon(spellInput)
    local key = Compat.NormalizeSpellInput(spellInput)
    if not key then
        return 134400
    end

    if C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(key)
        if tex then
            return tex
        end
    end

    if GetSpellTexture then
        local tex = GetSpellTexture(key)
        if tex then
            return tex
        end
    end

    return 134400
end

function Compat.GetSpellUsable(spellInput)
    local key = Compat.NormalizeSpellInput(spellInput)
    if not key then
        return false, false, false
    end

    local isUsable = false
    local notEnoughMana = false

    if C_Spell and C_Spell.IsSpellUsable then
        isUsable, notEnoughMana = C_Spell.IsSpellUsable(key)
    elseif IsUsableSpell then
        isUsable, notEnoughMana = IsUsableSpell(key)
    end

    if Compat.IsSecret(isUsable) or Compat.IsSecret(notEnoughMana) then
        return false, false, true
    end

    return isUsable, notEnoughMana, false
end

local cachedCdReadyCurve = nil
local learnedSpellCD = {}

function Compat.GetCooldownReadyCurve()
    if cachedCdReadyCurve then
        return cachedCdReadyCurve
    end

    if not C_CurveUtil or not C_CurveUtil.CreateCurve or not Enum or not Enum.LuaCurveType then
        return nil
    end

    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0.0, 1)
    curve:AddPoint(1.55, 1)
    curve:AddPoint(1.60, 0)
    curve:AddPoint(3600.0, 0)
    cachedCdReadyCurve = curve
    return cachedCdReadyCurve
end

function Compat.GetSpellCooldownInfo(spellInput)
    local key = Compat.NormalizeSpellInput(spellInput)
    if not key then
        return nil, 0, 0, false, false, nil
    end

    local durationObj = nil
    if C_Spell and C_Spell.GetSpellCooldownDuration then
        durationObj = C_Spell.GetSpellCooldownDuration(key)
    end

    local startTime = 0
    local duration = 0
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(key)
        if info then
            startTime = info.startTime
            duration = info.duration
        end
    elseif GetSpellCooldown then
        startTime, duration = GetSpellCooldown(key)
    end

    local isOnCD = false
    local isSecretCD = false
    local cdReadyAlpha = nil

    if Compat.IsSecret(startTime) or Compat.IsSecret(duration) then
        isSecretCD = true
        if durationObj and durationObj.EvaluateRemainingDuration then
            local readyCurve = Compat.GetCooldownReadyCurve()
            if readyCurve then
                local ok, alpha = pcall(durationObj.EvaluateRemainingDuration, durationObj, readyCurve)
                if ok and alpha ~= nil then
                    cdReadyAlpha = alpha
                end
            end
        end
    else
        if startTime and duration and startTime > 0 and duration > 1.5 then
            learnedSpellCD[key] = duration
            if (startTime + duration) > GetTime() then
                isOnCD = true
            end
        end
    end

    return durationObj, startTime, duration, isOnCD, isSecretCD, cdReadyAlpha
end

function Compat.IsMatchingCast(cfgSpell, castSpellID)
    if not cfgSpell or cfgSpell == "" or not castSpellID or Compat.IsSecret(castSpellID) then
        return false
    end

    local targetID = Compat.ResolveSpellID(cfgSpell)
    if targetID and castSpellID == targetID then
        return true
    end

    if C_Spell and C_Spell.GetSpellName then
        local ok, castName = pcall(C_Spell.GetSpellName, castSpellID)
        if ok and castName and (not Compat.IsSecret(castName)) and castName == cfgSpell then
            return true
        end
    elseif GetSpellInfo then
        local ok, castName = pcall(GetSpellInfo, castSpellID)
        if ok and castName and castName == cfgSpell then
            return true
        end
    end

    return false
end

local function QueryBaseCooldownMS(spellID)
    if not spellID or Compat.IsSecret(spellID) then
        return 0
    end

    if C_Spell and C_Spell.GetSpellBaseCooldown then
        local ok, cdMS = pcall(C_Spell.GetSpellBaseCooldown, spellID)
        if ok and cdMS and (not Compat.IsSecret(cdMS)) and cdMS > 1500 then
            return cdMS
        end
    end

    if GetSpellBaseCooldown then
        local ok, cdMS = pcall(GetSpellBaseCooldown, spellID)
        if ok and cdMS and (not Compat.IsSecret(cdMS)) and cdMS > 1500 then
            return cdMS
        end
    end

    if C_Spell and C_Spell.GetSpellCharges then
        local ok, info = pcall(C_Spell.GetSpellCharges, spellID)
        if ok and info and info.cooldownDuration and (not Compat.IsSecret(info.cooldownDuration)) and info.cooldownDuration > 1.5 then
            return info.cooldownDuration * 1000
        end
    end

    return 0
end

function Compat.GetSpellBaseCooldownSec(spellInput, castSpellID)
    local cdMS = QueryBaseCooldownMS(castSpellID)
    if cdMS > 1500 then
        return cdMS / 1000
    end

    local resolvedID = Compat.ResolveSpellID(spellInput)
    cdMS = QueryBaseCooldownMS(resolvedID)
    if cdMS > 1500 then
        return cdMS / 1000
    end

    local key = Compat.NormalizeSpellInput(spellInput)
    if key and learnedSpellCD[key] and learnedSpellCD[key] > 1.5 then
        return learnedSpellCD[key]
    end

    return 0
end

function Compat.GetSpellCharges(spellInput)
    local key = Compat.NormalizeSpellInput(spellInput)
    if not key then
        return nil, nil, false
    end

    local currentCharges = nil
    local maxCharges = nil

    if C_Spell and C_Spell.GetSpellCharges then
        local info = C_Spell.GetSpellCharges(key)
        if info then
            currentCharges = info.currentCharges
            maxCharges = info.maxCharges
        end
    elseif GetSpellCharges then
        currentCharges, maxCharges = GetSpellCharges(key)
    end

    if Compat.IsSecret(currentCharges) or Compat.IsSecret(maxCharges) then
        return nil, nil, true
    end

    return currentCharges, maxCharges, false
end

function Compat.ResolveSpellID(spellInput)
    local key = Compat.NormalizeSpellInput(spellInput)
    if not key then
        return nil
    end

    if type(key) == "number" then
        return key
    end

    if C_Spell and C_Spell.GetSpellIDForSpellIdentifier then
        local ok, id = pcall(C_Spell.GetSpellIDForSpellIdentifier, key)
        if ok and id and not Compat.IsSecret(id) then
            return id
        end
    end

    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, key)
        if ok and info and info.spellID and not Compat.IsSecret(info.spellID) then
            return info.spellID
        end
    end

    return nil
end

local function PackAuraData(unit, data)
    local durationObj = nil
    if data.auraInstanceID and C_UnitAuras and C_UnitAuras.GetAuraDuration then
        local okDur, obj = pcall(C_UnitAuras.GetAuraDuration, unit, data.auraInstanceID)
        if okDur then
            durationObj = obj
        end
    end

    local countText = ""
    if data.applications ~= nil then
        if not Compat.IsSecret(data.applications) then
            if data.applications > 0 then
                countText = tostring(data.applications)
            end
        elseif data.auraInstanceID and C_UnitAuras and C_UnitAuras.GetAuraApplicationDisplayCount then
            local okCnt, cntStr = pcall(C_UnitAuras.GetAuraApplicationDisplayCount, unit, data.auraInstanceID, 1, 99)
            if okCnt and cntStr then
                countText = cntStr
            end
        end
    end

    return {
        name = data.name,
        icon = data.icon,
        stacks = data.applications,
        countText = countText,
        duration = data.duration,
        expirationTime = data.expirationTime,
        durationObj = durationObj,
        spellId = data.spellId,
        auraInstanceID = data.auraInstanceID,
    }
end

function Compat.FindUnitAura(unit, spellInput, filter, onlyMine)
    local key = Compat.NormalizeSpellInput(spellInput)
    if not key or not unit or not UnitExists(unit) then
        return nil, false
    end

    local auraFilter = filter or "HELPFUL"
    if onlyMine then
        auraFilter = auraFilter .. "|PLAYER"
    end

    local sawSecret = false

    -- 1. 优先尝试玩家定点 SpellID 查询（避开 GetAuraDataByIndex 遍历限制）
    if unit == "player" and (not filter or filter == "HELPFUL") and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local spellID = Compat.ResolveSpellID(key)
        if spellID then
            local ok, data = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
            if ok and data then
                return PackAuraData(unit, data), false
            elseif not ok then
                sawSecret = true
            end
        end
    end

    -- 2. 其次尝试按光环名称定点查询
    if type(key) == "string" and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, key, auraFilter)
        if ok and data then
            return PackAuraData(unit, data), false
        elseif not ok then
            sawSecret = true
        end
    end

    -- 3. 常规索引遍历
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, auraFilter)
            if not ok then
                return nil, true
            end
            if not data then
                break
            end

            local matched = false
            if type(key) == "number" then
                if Compat.IsSecret(data.spellId) then
                    sawSecret = true
                elseif data.spellId == key then
                    matched = true
                end
            else
                if Compat.IsSecret(data.name) then
                    sawSecret = true
                elseif data.name == key then
                    matched = true
                end
            end

            if matched then
                return PackAuraData(unit, data), false
            end
        end
        return nil, sawSecret
    end

    -- 4. 怀旧服旧版 API 降级
    if UnitAura then
        for i = 1, 40 do
            local name, icon, count, _, duration, expirationTime, _, _, _, spellId = UnitAura(unit, i, auraFilter)
            if not name then
                break
            end

            local matched = false
            if type(key) == "number" then
                if spellId == key then
                    matched = true
                end
            else
                if name == key then
                    matched = true
                end
            end

            if matched then
                return {
                    name = name,
                    icon = icon,
                    stacks = count,
                    countText = (count and count > 0) and tostring(count) or "",
                    duration = duration,
                    expirationTime = expirationTime,
                    durationObj = nil,
                    spellId = spellId,
                }, false
            end
        end
    end

    return nil, sawSecret
end

function Compat.ScanUnitAuras(unit, filter)
    local results = {}
    local seen = {}
    if not unit or not UnitExists(unit) then
        return results
    end

    local auraFilter = filter or "HELPFUL"

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, auraFilter)
            if not ok or not data then
                break
            end
            if data.name and not Compat.IsSecret(data.name) and not seen[data.name] then
                seen[data.name] = true
                local sid = (data.spellId and not Compat.IsSecret(data.spellId)) and data.spellId or nil
                table.insert(results, {
                    value = data.name,
                    label = sid and (data.name .. " (" .. tostring(sid) .. ")") or data.name,
                    spellId = sid,
                })
            end
        end
        return results
    end

    if UnitAura then
        for i = 1, 40 do
            local name, _, _, _, _, _, _, _, _, spellId = UnitAura(unit, i, auraFilter)
            if not name then
                break
            end
            if not seen[name] then
                seen[name] = true
                table.insert(results, {
                    value = name,
                    label = spellId and (name .. " (" .. tostring(spellId) .. ")") or name,
                    spellId = spellId,
                })
            end
        end
    end

    return results
end

function Compat.GetPlayerStances()
    local list = {}
    if not GetNumShapeshiftForms or not GetShapeshiftFormInfo then
        return list
    end

    local count = GetNumShapeshiftForms() or 0
    for i = 1, count do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        local name = nil
        if spellID then
            if C_Spell and C_Spell.GetSpellName then
                name = C_Spell.GetSpellName(spellID)
            elseif GetSpellInfo then
                name = GetSpellInfo(spellID)
            end
        end
        if not name or name == "" then
            name = "姿态 / 形态 " .. tostring(i)
        end
        table.insert(list, {
            value = tostring(i),
            label = name,
        })
    end

    return list
end

function Compat.InCombat()
    return UnitAffectingCombat("player") and true or false
end

function Compat.HasAttackableTarget()
    if not UnitExists("target") then
        return false
    end
    if not UnitCanAttack("player", "target") then
        return false
    end
    if UnitIsDeadOrGhost("target") then
        return false
    end
    return true
end

function Compat.GetStance()
    if GetShapeshiftForm then
        return GetShapeshiftForm() or 0
    end
    return 0
end

function Compat.IsSpellReady(spellInput)
    local _, _, _, isOnCD = Compat.GetSpellCooldownInfo(spellInput)
    if not isOnCD then
        return true
    end
    local charges, maxCharges, isSecret = Compat.GetSpellCharges(spellInput)
    if not isSecret and maxCharges and maxCharges > 1 and charges and charges > 0 then
        return true
    end
    return false
end

function Compat.IsSpellUsableAndReady(spellInput)
    local usable, noMana, isSecret = Compat.GetSpellUsable(spellInput)
    if isSecret then
        return false
    end
    if not usable or noMana then
        return false
    end
    return Compat.IsSpellReady(spellInput)
end

function Compat.IsSpellInRange(spellInput, unit)
    local key = Compat.NormalizeSpellInput(spellInput)
    local targetUnit = unit or "target"
    if not key or not UnitExists(targetUnit) then
        return false, false
    end

    local res = nil
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, val = pcall(C_Spell.IsSpellInRange, key, targetUnit)
        if ok then
            res = val
        end
    elseif IsSpellInRange then
        local ok, val = pcall(IsSpellInRange, tostring(key), targetUnit)
        if ok then
            res = val
        end
    end

    if Compat.IsSecret(res) then
        return false, true
    end

    if res == true or res == 1 then
        return true, false
    end

    return false, false
end

function Compat.IsBuffUp(spellInput, unit, onlyMine)
    local aura, isSecret = Compat.FindUnitAura(unit or "player", spellInput, "HELPFUL", onlyMine)
    if not aura then
        return false, 0, 0, isSecret
    end
    local stacks = (aura.stacks and not Compat.IsSecret(aura.stacks)) and aura.stacks or 1
    if stacks == 0 then
        stacks = 1
    end
    local remain = 0
    if aura.expirationTime and not Compat.IsSecret(aura.expirationTime) and aura.expirationTime > 0 then
        remain = math.max(0, aura.expirationTime - GetTime())
    end
    return true, stacks, remain, false
end

function Compat.IsDebuffUp(spellInput, unit, onlyMine)
    local aura, isSecret = Compat.FindUnitAura(unit or "target", spellInput, "HARMFUL", onlyMine)
    if not aura then
        return false, 0, 0, isSecret
    end
    local stacks = (aura.stacks and not Compat.IsSecret(aura.stacks)) and aura.stacks or 1
    if stacks == 0 then
        stacks = 1
    end
    local remain = 0
    if aura.expirationTime and not Compat.IsSecret(aura.expirationTime) and aura.expirationTime > 0 then
        remain = math.max(0, aura.expirationTime - GetTime())
    end
    return true, stacks, remain, false
end

function Compat.GetHealthPercent(unit)
    local u = unit or "player"
    if not UnitExists(u) then
        return nil
    end
    local cur = UnitHealth(u)
    local max = UnitHealthMax(u)
    if Compat.IsSecret(cur) or Compat.IsSecret(max) or not max or max <= 0 then
        return nil
    end
    return (cur / max) * 100
end

function Compat.GetPowerPercent(unit)
    local u = unit or "player"
    if not UnitExists(u) then
        return nil
    end
    local pType = UnitPowerType(u)
    local cur = UnitPower(u, pType)
    local max = UnitPowerMax(u, pType)
    if Compat.IsSecret(cur) or Compat.IsSecret(max) or not max or max <= 0 then
        return nil
    end
    return (cur / max) * 100
end

function Compat.PlayAlertSound(soundKey)
    if not soundKey or soundKey == "none" then
        return
    end

    for i = 1, #Compat.SOUND_OPTIONS do
        local opt = Compat.SOUND_OPTIONS[i]
        if opt.value == soundKey and opt.soundID then
            pcall(PlaySound, opt.soundID, "Master")
            return
        end
    end
end

function Compat.ScanPlayerSpells()
    local results = {}
    local seen = {}

    if not C_SpellBook or not C_SpellBook.GetNumSpellBookSkillLines then
        return results
    end

    local bank = 0
    if Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player then
        bank = Enum.SpellBookSpellBank.Player
    end

    local spellTypeEnum = 1
    if Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell then
        spellTypeEnum = Enum.SpellBookItemType.Spell
    end

    local numLines = C_SpellBook.GetNumSpellBookSkillLines()

    for lineIndex = 1, numLines do
        local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(lineIndex)
        if lineInfo and not lineInfo.offSpecID then
            local offset = lineInfo.itemIndexOffset or 0
            local count = lineInfo.numSpellBookItems or 0
            for i = 1, count do
                local slot = offset + i
                local itemInfo = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                if itemInfo then
                    local isSpell = (itemInfo.itemType == spellTypeEnum) or (itemInfo.itemType == "SPELL")
                    if isSpell and not itemInfo.isPassive then
                        local spellID = itemInfo.actionID or itemInfo.spellID
                        local name = itemInfo.name
                        if (not name or name == "") and C_SpellBook.GetSpellBookItemName then
                            name = C_SpellBook.GetSpellBookItemName(slot, bank)
                        end

                        local icon = itemInfo.iconID
                        if not icon and C_SpellBook.GetSpellBookItemTexture then
                            icon = C_SpellBook.GetSpellBookItemTexture(slot, bank)
                        end

                        if name and name ~= "" and not seen[name] then
                            seen[name] = true
                            table.insert(results, {
                                id = spellID,
                                name = name,
                                icon = icon or Compat.GetSpellIcon(name),
                                tab = lineInfo.name or "",
                            })
                        end
                    end
                end
            end
        end
    end

    table.sort(results, function(a, b)
        return a.name < b.name
    end)

    return results
end

function Compat.CreateStepCurve(thresholdRatio, isBelow)
    if not C_CurveUtil or not C_CurveUtil.CreateCurve or not Enum or not Enum.LuaCurveType then
        return nil
    end

    local ratio = math.max(0, math.min(1, thresholdRatio))
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)

    if isBelow then
        curve:AddPoint(0.0, 1)
        curve:AddPoint(ratio, 1)
        if ratio < 1.0 then
            curve:AddPoint(math.min(1.0, ratio + 0.0001), 0)
            curve:AddPoint(1.0, 0)
        end
    else
        if ratio > 0.0 then
            curve:AddPoint(0.0, 0)
            curve:AddPoint(math.max(0.0, ratio - 0.0001), 0)
        end
        curve:AddPoint(ratio, 1)
        curve:AddPoint(1.0, 1)
    end

    return curve
end

function Compat.EvaluatePercentCurve(frame, cacheKey, unit, isPower, op, limitVal)
    local lim = tonumber(limitVal) or 0
    local isBelow = (op == "lte")
    local sig = op .. "_" .. tostring(lim)

    if frame then
        if not frame._condCurves then
            frame._condCurves = {}
        end
        local entry = frame._condCurves[cacheKey]
        if not entry or entry.sig ~= sig then
            entry = {
                sig = sig,
                curve = Compat.CreateStepCurve(lim / 100, isBelow),
            }
            frame._condCurves[cacheKey] = entry
        end

        if entry.curve then
            if isPower and UnitPowerPercent then
                local pType = UnitPowerType(unit)
                local ok, alpha = pcall(UnitPowerPercent, unit, pType, false, entry.curve)
                if ok and alpha ~= nil then
                    return true, alpha
                end
            elseif (not isPower) and UnitHealthPercent then
                local ok, alpha = pcall(UnitHealthPercent, unit, false, entry.curve)
                if ok and alpha ~= nil then
                    return true, alpha
                end
            end
        end
    end

    local pct = isPower and Compat.GetPowerPercent(unit) or Compat.GetHealthPercent(unit)
    if pct == nil then
        return false, nil
    end

    if isBelow then
        return true, (pct <= lim) and 1 or 0
    else
        return true, (pct >= lim) and 1 or 0
    end
end

function Compat.EvaluateThreshold(frame, state, hpLimit, powerLimit, fallbackSpell)
    if not Compat.HasAttackableTarget() then
        state.outerAlpha = 0
        state.innerAlpha = 0
        return false
    end

    local ok1, hpAlpha = Compat.EvaluatePercentCurve(frame, "legacy_hp", "target", false, "lte", hpLimit or 20)
    local ok2, pwAlpha = Compat.EvaluatePercentCurve(frame, "legacy_pw", "player", true, "gte", powerLimit or 15)

    if ok1 and ok2 and hpAlpha ~= nil and pwAlpha ~= nil then
        if (not Compat.IsSecret(hpAlpha)) and (not Compat.IsSecret(pwAlpha)) then
            if hpAlpha > 0 and pwAlpha > 0 then
                state.outerAlpha = 1
                state.innerAlpha = 1
                return true
            end
            state.outerAlpha = 0
            state.innerAlpha = 0
            return false
        end

        state.outerAlpha = hpAlpha
        state.innerAlpha = pwAlpha
        return true
    end

    if fallbackSpell then
        local isUsable, notEnoughMana, isSecretUsable = Compat.GetSpellUsable(fallbackSpell)
        if not isSecretUsable and isUsable and not notEnoughMana then
            state.outerAlpha = 1
            state.innerAlpha = 1
            return true
        end
    end

    state.outerAlpha = 0
    state.innerAlpha = 0
    return false
end

function Compat.ApplyFlatBackdrop(frame, bgR, bgG, bgB, bgA, bdR, bdG, bdB, bdA)
    if not frame._flatBg then
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(frame)
        frame._flatBg = bg
    end
    frame._flatBg:SetColorTexture(bgR or 0.09, bgG or 0.08, bgB or 0.07, bgA or 0.96)

    local r = bdR or 0.36
    local g = bdG or 0.28
    local b = bdB or 0.16
    local a = bdA or 1

    if not frame._borders then
        local top = frame:CreateTexture(nil, "BORDER")
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        top:SetHeight(1)

        local bottom = frame:CreateTexture(nil, "BORDER")
        bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        bottom:SetHeight(1)

        local left = frame:CreateTexture(nil, "BORDER")
        left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
        left:SetWidth(1)

        local right = frame:CreateTexture(nil, "BORDER")
        right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        right:SetWidth(1)

        frame._borders = { top, bottom, left, right }
    end

    for i = 1, 4 do
        frame._borders[i]:SetColorTexture(r, g, b, a)
    end
end

function Compat.CreateBorder(frame, r, g, b, a)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", frame, "TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(r, g, b, a)
    return bg
end

local function CreateInnerGlow(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(parent:GetFrameLevel() + 3)

    local thick = 10
    local top = f:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    top:SetHeight(thick)
    top:SetColorTexture(1, 1, 1, 1)
    top:SetBlendMode("ADD")

    local bottom = f:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thick)
    bottom:SetColorTexture(1, 1, 1, 1)
    bottom:SetBlendMode("ADD")

    local left = f:CreateTexture(nil, "OVERLAY")
    left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    left:SetWidth(thick)
    left:SetColorTexture(1, 1, 1, 1)
    left:SetBlendMode("ADD")

    local right = f:CreateTexture(nil, "OVERLAY")
    right:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(thick)
    right:SetColorTexture(1, 1, 1, 1)
    right:SetBlendMode("ADD")

    local gradientApplied = false
    if CreateColor and top.SetGradient then
        local cBright = CreateColor(1, 0.88, 0.25, 0.95)
        local cClear = CreateColor(1, 0.88, 0.25, 0)
        local ok1 = pcall(top.SetGradient, top, "VERTICAL", cClear, cBright)
        local ok2 = pcall(bottom.SetGradient, bottom, "VERTICAL", cBright, cClear)
        local ok3 = pcall(left.SetGradient, left, "HORIZONTAL", cBright, cClear)
        local ok4 = pcall(right.SetGradient, right, "HORIZONTAL", cClear, cBright)
        if ok1 and ok2 and ok3 and ok4 then
            gradientApplied = true
        end
    end

    if not gradientApplied then
        top:SetColorTexture(1, 0.85, 0.25, 0.65)
        bottom:SetColorTexture(1, 0.85, 0.25, 0.65)
        left:SetColorTexture(1, 0.85, 0.25, 0.65)
        right:SetColorTexture(1, 0.85, 0.25, 0.65)
    end

    local ag = f:CreateAnimationGroup()
    ag:SetLooping("REPEAT")
    local a1 = ag:CreateAnimation("Alpha")
    a1:SetFromAlpha(1)
    a1:SetToAlpha(0.4)
    a1:SetDuration(0.45)
    a1:SetOrder(1)
    local a2 = ag:CreateAnimation("Alpha")
    a2:SetFromAlpha(0.4)
    a2:SetToAlpha(1)
    a2:SetDuration(0.45)
    a2:SetOrder(2)
    f.animGroup = ag

    f:Hide()
    return f
end

local function CreatePixelGlow(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(parent:GetFrameLevel() + 3)

    local dots = {}
    local numDots = 8
    for i = 1, numDots do
        local t = f:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 0.88, 0.28, 1)
        t:SetBlendMode("ADD")
        dots[i] = t
    end

    f._elapsed = 0
    f:SetScript("OnUpdate", function(self, dt)
        local w = self:GetWidth()
        local h = self:GetHeight()
        if w <= 0 or h <= 0 then
            return
        end

        self._elapsed = (self._elapsed + math.min(dt, 0.05) * 0.45) % 1
        local perim = 2 * (w + h)
        local segLen = math.max(8, perim / 14)

        for i = 1, numDots do
            local t = dots[i]
            local p = ((self._elapsed + (i - 1) / numDots) % 1) * perim
            t:ClearAllPoints()
            if p < w then
                t:SetSize(math.min(segLen, w - p), 2)
                t:SetPoint("TOPLEFT", self, "TOPLEFT", p, 1)
            elseif p < w + h then
                local y = p - w
                t:SetSize(2, math.min(segLen, h - y))
                t:SetPoint("TOPRIGHT", self, "TOPRIGHT", 1, -y)
            elseif p < 2 * w + h then
                local x = p - (w + h)
                t:SetSize(math.min(segLen, w - x), 2)
                t:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -x, -1)
            else
                local y = p - (2 * w + h)
                t:SetSize(2, math.min(segLen, h - y))
                t:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", -1, y)
            end
        end
    end)

    f:Hide()
    return f
end

local function CreateAutocastGlow(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(parent:GetFrameLevel() + 3)

    local sparks = {}
    for i = 1, 4 do
        local s = f:CreateTexture(nil, "OVERLAY")
        s:SetSize(10, 10)
        s:SetTexture("Interface\\Cooldown\\star4")
        s:SetVertexColor(1, 0.9, 0.35, 1)
        s:SetBlendMode("ADD")
        sparks[i] = s
    end

    f._elapsed = 0
    f:SetScript("OnUpdate", function(self, dt)
        local w = self:GetWidth()
        local h = self:GetHeight()
        if w <= 0 or h <= 0 then
            return
        end

        self._elapsed = (self._elapsed + math.min(dt, 0.05) * 0.55) % 1
        local perim = 2 * (w + h)

        for i = 1, 4 do
            local s = sparks[i]
            local p = ((self._elapsed + (i - 1) / 4) % 1) * perim
            s:ClearAllPoints()
            if p < w then
                s:SetPoint("CENTER", self, "TOPLEFT", p, 0)
            elseif p < w + h then
                s:SetPoint("CENTER", self, "TOPRIGHT", 0, -(p - w))
            elseif p < 2 * w + h then
                s:SetPoint("CENTER", self, "BOTTOMRIGHT", -(p - w - h), 0)
            else
                s:SetPoint("CENTER", self, "BOTTOMLEFT", 0, p - 2 * w - h)
            end
        end
    end)

    f:Hide()
    return f
end

local function CreatePulseGlow(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", -7, 7)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 7, -7)
    f:SetFrameLevel(parent:GetFrameLevel() + 3)

    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(f)
    tex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    tex:SetTexCoord(0.16, 0.84, 0.16, 0.84)
    tex:SetBlendMode("ADD")
    tex:SetVertexColor(1, 0.85, 0.2, 1)

    local ag = f:CreateAnimationGroup()
    ag:SetLooping("REPEAT")
    local a1 = ag:CreateAnimation("Alpha")
    a1:SetFromAlpha(1)
    a1:SetToAlpha(0.32)
    a1:SetDuration(0.38)
    a1:SetOrder(1)
    local a2 = ag:CreateAnimation("Alpha")
    a2:SetFromAlpha(0.32)
    a2:SetToAlpha(1)
    a2:SetDuration(0.38)
    a2:SetOrder(2)
    f.animGroup = ag

    f:Hide()
    return f
end

local function CreateSolidBorderGlow(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", -2, 2)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 2, -2)
    f:SetFrameLevel(parent:GetFrameLevel() + 3)

    local top = f:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    top:SetHeight(2)
    top:SetColorTexture(1, 0.82, 0.15, 1)

    local bottom = f:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(2)
    bottom:SetColorTexture(1, 0.82, 0.15, 1)

    local left = f:CreateTexture(nil, "OVERLAY")
    left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    left:SetWidth(2)
    left:SetColorTexture(1, 0.82, 0.15, 1)

    local right = f:CreateTexture(nil, "OVERLAY")
    right:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(2)
    right:SetColorTexture(1, 0.82, 0.15, 1)

    f:Hide()
    return f
end

function Compat.AttachGlowSuite(frame)
    frame.glows = {
        inner = CreateInnerGlow(frame),
        pixel = CreatePixelGlow(frame),
        autocast = CreateAutocastGlow(frame),
        pulse = CreatePulseGlow(frame),
        border = CreateSolidBorderGlow(frame),
    }
end

function Compat.AttachMotionSuite(frame)
    local driver = CreateFrame("Frame", nil, frame)
    driver._t = 0
    driver:Hide()

    driver:SetScript("OnUpdate", function(self, dt)
        local mode = frame._motionStyle
        local parent = frame:GetParent()
        if not mode or mode == "none" or mode == "rock" or not parent then
            self:Hide()
            return
        end

        self._t = self._t + math.min(dt, 0.05)
        local t = self._t

        if mode == "shake_h" then
            local offsetX = math.sin(t * 10.5) * 8.5
            frame:SetScale(1)
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", parent, "CENTER", offsetX, 0)
        elseif mode == "shake_v" then
            local offsetY = math.abs(math.sin(t * 5.2)) * 9.5
            frame:SetScale(1)
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", parent, "CENTER", 0, offsetY)
        elseif mode == "bounce" then
            local wave = math.abs(math.sin(t * 4.8))
            local scale = 1.0 + wave * 0.22
            local offsetY = wave * 4.5
            frame:SetScale(scale)
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", parent, "CENTER", 0, offsetY / scale)
        elseif mode == "pulse_scale" then
            local wave = 0.5 - 0.5 * math.cos(t * 4.2)
            local scale = 1.0 + wave * 0.16
            frame:SetScale(scale)
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
        end
    end)

    local rock = frame:CreateAnimationGroup()
    rock:SetLooping("REPEAT")

    local r1 = rock:CreateAnimation("Rotation")
    r1:SetOrigin("CENTER", 0, 0)
    r1:SetRadians(0.20)
    r1:SetDuration(0.18)
    r1:SetOrder(1)
    r1:SetSmoothing("OUT")

    local r2 = rock:CreateAnimation("Rotation")
    r2:SetOrigin("CENTER", 0, 0)
    r2:SetRadians(-0.20)
    r2:SetDuration(0.18)
    r2:SetOrder(2)
    r2:SetSmoothing("IN")

    local r3 = rock:CreateAnimation("Rotation")
    r3:SetOrigin("CENTER", 0, 0)
    r3:SetRadians(-0.20)
    r3:SetDuration(0.18)
    r3:SetOrder(3)
    r3:SetSmoothing("OUT")

    local r4 = rock:CreateAnimation("Rotation")
    r4:SetOrigin("CENTER", 0, 0)
    r4:SetRadians(0.20)
    r4:SetDuration(0.18)
    r4:SetOrder(4)
    r4:SetSmoothing("IN")

    frame._motionDriver = driver
    frame._rockAnim = rock
    frame._motionStyle = "none"
end

function Compat.SetAlertEffects(frame, glowStyle, motionStyle)
    if motionStyle == true then
        motionStyle = "shake_h"
    elseif not motionStyle then
        motionStyle = "none"
    end

    if frame.glows then
        for styleKey, glowFrame in pairs(frame.glows) do
            if styleKey == glowStyle then
                if not glowFrame:IsShown() then
                    glowFrame:Show()
                    if glowFrame.animGroup then
                        glowFrame.animGroup:Play()
                    end
                end
            else
                if glowFrame:IsShown() then
                    if glowFrame.animGroup then
                        glowFrame.animGroup:Stop()
                    end
                    glowFrame:Hide()
                end
            end
        end
    end

    if frame._motionDriver then
        if frame._motionStyle ~= motionStyle then
            frame._motionStyle = motionStyle
            frame._motionDriver._t = 0

            local parent = frame:GetParent()
            if parent then
                frame:SetScale(1)
                frame:ClearAllPoints()
                frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
            end

            if motionStyle == "none" then
                frame._motionDriver:Hide()
                if frame._rockAnim and frame._rockAnim:IsPlaying() then
                    frame._rockAnim:Stop()
                end
            elseif motionStyle == "rock" then
                frame._motionDriver:Hide()
                if frame._rockAnim and not frame._rockAnim:IsPlaying() then
                    frame._rockAnim:Play()
                end
            else
                if frame._rockAnim and frame._rockAnim:IsPlaying() then
                    frame._rockAnim:Stop()
                end
                frame._motionDriver:Show()
            end
        end
    end
end

local auraCachePlayer = {}
local auraCacheTarget = {}
local learnedAuraDuration = {}
local learnedAuraMaxStacks = {}
local parsedSpellMeta = {}
local trackedPlayerBuffs = {}
local trackedTargetDebuffs = {}
local targetEpoch = 0
local auraExpireGen = 0

local function NormalizeAuraCacheKey(input)
    if input == nil or Compat.IsSecret(input) then
        return nil
    end

    local numId = tonumber(input)
    if numId then
        if C_Spell and C_Spell.GetSpellName then
            local ok, spellName = pcall(C_Spell.GetSpellName, numId)
            if ok and spellName and (not Compat.IsSecret(spellName)) and spellName ~= "" then
                return spellName
            end
        elseif GetSpellInfo then
            local ok, spellName = pcall(GetSpellInfo, numId)
            if ok and spellName and (not Compat.IsSecret(spellName)) and spellName ~= "" then
                return spellName
            end
        end
        return tostring(numId)
    end

    if type(input) == "string" and input ~= "" then
        return input
    end

    return nil
end

local function ParseSpellAuraMeta(spellID)
    if not spellID or Compat.IsSecret(spellID) then
        return nil, nil
    end

    local cached = parsedSpellMeta[spellID]
    if cached then
        return cached.duration, cached.maxStacks
    end

    local desc = nil
    if C_Spell and C_Spell.GetSpellDescription then
        local ok, text = pcall(C_Spell.GetSpellDescription, spellID)
        if ok and text and (not Compat.IsSecret(text)) and type(text) == "string" then
            desc = text
        end
    elseif GetSpellDescription then
        local ok, text = pcall(GetSpellDescription, spellID)
        if ok and text and (not Compat.IsSecret(text)) and type(text) == "string" then
            desc = text
        end
    end

    if not desc or desc == "" then
        return nil, nil
    end

    local durSec = nil
    local num = nil

    num = string.match(desc, "持续%s*(%d+%.?%d*)%s*小时")
    if num then
        durSec = tonumber(num) * 3600
    end

    if not durSec then
        num = string.match(desc, "持续%s*(%d+%.?%d*)%s*分钟") or string.match(desc, "在%s*(%d+%.?%d*)%s*分钟内")
        if num then
            durSec = tonumber(num) * 60
        end
    end

    if not durSec then
        num = string.match(desc, "持续%s*(%d+%.?%d*)%s*秒") or string.match(desc, "在%s*(%d+%.?%d*)%s*秒内")
        if num then
            durSec = tonumber(num)
        end
    end

    if not durSec then
        local lower = string.lower(desc)
        num = string.match(lower, "for%s+(%d+%.?%d*)%s*hour")
        if num then
            durSec = tonumber(num) * 3600
        end
        if not durSec then
            num = string.match(lower, "for%s+(%d+%.?%d*)%s*min") or string.match(lower, "over%s+(%d+%.?%d*)%s*min")
            if num then
                durSec = tonumber(num) * 60
            end
        end
        if not durSec then
            num = string.match(lower, "for%s+(%d+%.?%d*)%s*sec") or string.match(lower, "over%s+(%d+%.?%d*)%s*sec")
            if num then
                durSec = tonumber(num)
            end
        end
    end

    local maxStacks = nil
    local stackStr = string.match(desc, "叠加.-(%d+)%s*[次层]")
    if not stackStr then
        local lower = string.lower(desc)
        stackStr = string.match(lower, "stack.-(%d+)%s*time")
    end
    if stackStr then
        local parsedStacks = tonumber(stackStr)
        if parsedStacks and parsedStacks > 1 and parsedStacks <= 99 then
            maxStacks = parsedStacks
        end
    end

    parsedSpellMeta[spellID] = {
        duration = durSec,
        maxStacks = maxStacks,
    }

    return durSec, maxStacks
end

local function GetCurrentTargetCacheKey()
    if not UnitExists("target") then
        return nil
    end

    local guid = UnitGUID("target")
    if guid and (not Compat.IsSecret(guid)) then
        return guid
    end

    return "secret_target_" .. tostring(targetEpoch)
end

function Compat.RegisterTrackedAura(unit, auraInput)
    local key = NormalizeAuraCacheKey(auraInput)
    if not key then
        return
    end

    if unit == "target" then
        trackedTargetDebuffs[key] = true
    else
        trackedPlayerBuffs[key] = true
    end
end

local function SyncLiveUnitAuras(unit, isDebuff)
    if not UnitExists(unit) then
        return false
    end

    local filter = isDebuff and "HARMFUL" or "HELPFUL"
    local snapshot = {}
    local idx = 1

    while idx <= 40 do
        local auraName = nil
        local applications = 1
        local duration = 0
        local expTime = 0

        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, idx, filter)
            if not ok or data == nil then
                break
            end
            if Compat.IsSecret(data) or Compat.IsSecret(data.name) then
                return false
            end
            auraName = data.name
            if not Compat.IsSecret(data.applications) then
                applications = tonumber(data.applications) or 1
            end
            if not Compat.IsSecret(data.duration) then
                duration = tonumber(data.duration) or 0
            end
            if not Compat.IsSecret(data.expirationTime) then
                expTime = tonumber(data.expirationTime) or 0
            end
        elseif UnitAura then
            local name, _, count, _, dur, exp = UnitAura(unit, idx, filter)
            if name == nil then
                break
            end
            if Compat.IsSecret(name) then
                return false
            end
            auraName = name
            if not Compat.IsSecret(count) then
                applications = tonumber(count) or 1
            end
            if not Compat.IsSecret(dur) then
                duration = tonumber(dur) or 0
            end
            if not Compat.IsSecret(exp) then
                expTime = tonumber(exp) or 0
            end
        else
            break
        end

        if auraName and auraName ~= "" then
            if applications < 1 then
                applications = 1
            end
            if duration > 0 then
                learnedAuraDuration[auraName] = duration
            end
            if applications > 1 then
                local prevMax = learnedAuraMaxStacks[auraName] or 1
                if applications > prevMax then
                    learnedAuraMaxStacks[auraName] = applications
                end
            end

            local existing = snapshot[auraName]
            if not existing or applications > existing.stacks or expTime > existing.expTime then
                snapshot[auraName] = {
                    expTime = (duration > 0) and expTime or 0,
                    stacks = applications,
                }
            end
        end

        idx = idx + 1
    end

    if isDebuff then
        local tKey = GetCurrentTargetCacheKey()
        if tKey then
            auraCacheTarget[tKey] = snapshot
        end
    else
        auraCachePlayer = snapshot
    end

    return true
end

local function ScheduleAuraCacheRefresh(delaySec)
    if not C_Timer or not C_Timer.After then
        return
    end

    auraExpireGen = auraExpireGen + 1
    C_Timer.After(delaySec, function()
        if NS.Engine and NS.Engine.RefreshAuraConditions then
            NS.Engine.RefreshAuraConditions()
        end
    end)
end

local function RecordCastIntoAuraCache(castSpellID)
    local key = NormalizeAuraCacheKey(castSpellID)
    if not key then
        return
    end

    local isTrackedBuff = trackedPlayerBuffs[key] or false
    local isTrackedDebuff = trackedTargetDebuffs[key] or false
    if (not isTrackedBuff) and (not isTrackedDebuff) then
        return
    end

    local now = GetTime()
    local parsedDur, parsedStacks = ParseSpellAuraMeta(castSpellID)
    local dur = learnedAuraDuration[key] or parsedDur or 30
    local maxStacks = learnedAuraMaxStacks[key] or parsedStacks or 1
    local changed = false

    if isTrackedBuff then
        local prev = auraCachePlayer[key]
        local nextStacks = 1
        if maxStacks > 1 and prev and (prev.expTime == 0 or prev.expTime > now) then
            nextStacks = math.min(maxStacks, (prev.stacks or 1) + 1)
        end
        auraCachePlayer[key] = {
            expTime = now + dur,
            stacks = nextStacks,
        }
        changed = true
    end

    if isTrackedDebuff and Compat.HasAttackableTarget() then
        local tKey = GetCurrentTargetCacheKey()
        if tKey then
            local bucket = auraCacheTarget[tKey]
            if not bucket then
                bucket = {}
                auraCacheTarget[tKey] = bucket
            end
            local prev = bucket[key]
            local nextStacks = 1
            if maxStacks > 1 and prev and (prev.expTime == 0 or prev.expTime > now) then
                nextStacks = math.min(maxStacks, (prev.stacks or 1) + 1)
            end
            bucket[key] = {
                expTime = now + dur,
                stacks = nextStacks,
            }
            changed = true
        end
    end

    if changed then
        ScheduleAuraCacheRefresh(dur + 0.1)
        if NS.Engine and NS.Engine.RefreshAuraConditions then
            NS.Engine.RefreshAuraConditions()
        end
    end
end

function Compat.QueryCombatAuraCache(unit, auraInput, isDebuff)
    local key = NormalizeAuraCacheKey(auraInput)
    if not key then
        return false, 0
    end

    local bucket = nil
    if isDebuff then
        local tKey = GetCurrentTargetCacheKey()
        if not tKey then
            return false, 0
        end
        bucket = auraCacheTarget[tKey]
    else
        bucket = auraCachePlayer
    end

    if not bucket then
        return false, 0
    end

    local entry = bucket[key]
    if not entry then
        return false, 0
    end

    if entry.expTime == 0 or entry.expTime > GetTime() then
        return true, entry.stacks or 1
    end

    bucket[key] = nil
    return false, 0
end

local auraCacheFrame = CreateFrame("Frame")
auraCacheFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
auraCacheFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
auraCacheFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
auraCacheFrame:RegisterEvent("PLAYER_DEAD")
auraCacheFrame:RegisterUnitEvent("UNIT_AURA", "player", "target")
auraCacheFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

auraCacheFrame:SetScript("OnEvent", function(self, event, arg1, arg2, arg3)
    if event == "PLAYER_DEAD" then
        auraCachePlayer = {}
        if NS.Engine and NS.Engine.RefreshAuraConditions then
            NS.Engine.RefreshAuraConditions()
        end
        return
    end

    if event == "PLAYER_TARGET_CHANGED" then
        targetEpoch = targetEpoch + 1
        if not UnitAffectingCombat("player") then
            SyncLiveUnitAuras("target", true)
        end
        return
    end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if (not Compat.IsSecret(arg1)) and arg1 == "player" then
            RecordCastIntoAuraCache(arg3)
        end
        return
    end

    if event == "PLAYER_REGEN_ENABLED" then
        auraCacheTarget = {}
        SyncLiveUnitAuras("player", false)
        SyncLiveUnitAuras("target", true)
        if NS.Engine and NS.Engine.RefreshAuraConditions then
            NS.Engine.RefreshAuraConditions()
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        if not UnitAffectingCombat("player") then
            SyncLiveUnitAuras("player", false)
            SyncLiveUnitAuras("target", true)
        end
        return
    end

    if event == "UNIT_AURA" then
        if not UnitAffectingCombat("player") then
            if arg1 == "player" then
                SyncLiveUnitAuras("player", false)
            elseif arg1 == "target" then
                SyncLiveUnitAuras("target", true)
            end
        end
    end
end)
