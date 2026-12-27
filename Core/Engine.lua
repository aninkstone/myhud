local _, NS = ...

local Engine = {}
NS.Engine = Engine

local widgetRegistry = {}
local providerRegistry = {}
local runtimeFrames = {}
local groupFramesMap = {}
local groupPool = {}
local widgetPools = {}
local isEditMode = false
local previewItemId = nil
local previewEffectsEnabled = true
local pendingRebuild = false
local rangeWatchFrames = {}
local rangeTicker = CreateFrame("Frame")
rangeTicker._elapsed = 0
rangeTicker:Hide()

function NS.RegisterWidget(kind, widgetDef)
    widgetRegistry[kind] = widgetDef
end

function NS.RegisterProvider(name, providerDef)
    providerRegistry[name] = providerDef
end

function Engine.GetProvider(name)
    return providerRegistry[name]
end

function Engine.GetProvidersForKind(kind)
    local list = {}
    for name, def in pairs(providerRegistry) do
        if not def.supportedKinds or def.supportedKinds[kind] then
            table.insert(list, { value = name, label = def.displayName or name, order = def.order or 99 })
        end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.value < b.value
    end)
    return list
end

local function GetGroupAnchorPoint(layout)
    if layout == "grow_right" then
        return "LEFT"
    end
    if layout == "grow_left" then
        return "RIGHT"
    end
    if layout == "grow_up" then
        return "BOTTOM"
    end
    if layout == "grow_down" then
        return "TOP"
    end
    return "CENTER"
end

local function ShouldGroupBeVisible(cfg)
    if isEditMode then
        return true
    end
    return NS.Conditions.CheckVisibility(cfg.visibility)
end

local function SetupDraggable(frame)
    if frame._dragBound then
        return
    end
    frame._dragBound = true

    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")

    frame:SetScript("OnDragStart", function(self)
        local cfg = self.cfg
        if not isEditMode or not cfg then
            return
        end
        if InCombatLockdown() and cfg.kind == "unitframe" then
            return
        end
        if cfg.kind == "group" or cfg.independent or cfg.kind == "unitframe" or cfg.kind == "castbar" then
            self:StartMoving()
        end
    end)

    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cfg = self.cfg
        if not cfg then
            return
        end
        if cfg.kind ~= "group" and not cfg.independent and cfg.kind ~= "unitframe" and cfg.kind ~= "castbar" then
            return
        end
        if InCombatLockdown() and cfg.kind == "unitframe" then
            return
        end

        local cx, cy = self:GetCenter()
        local ux, uy = UIParent:GetCenter()
        local anchor = (cfg.kind == "group") and GetGroupAnchorPoint(cfg.layout) or "CENTER"

        if ux and uy then
            if anchor == "LEFT" then
                local left = self:GetLeft()
                if left and cy then
                    cfg.x = math.floor(left - ux + 0.5)
                    cfg.y = math.floor(cy - uy + 0.5)
                end
            elseif anchor == "RIGHT" then
                local right = self:GetRight()
                if right and cy then
                    cfg.x = math.floor(right - ux + 0.5)
                    cfg.y = math.floor(cy - uy + 0.5)
                end
            elseif anchor == "BOTTOM" then
                local bottom = self:GetBottom()
                if cx and bottom then
                    cfg.x = math.floor(cx - ux + 0.5)
                    cfg.y = math.floor(bottom - uy + 0.5)
                end
            elseif anchor == "TOP" then
                local top = self:GetTop()
                if cx and top then
                    cfg.x = math.floor(cx - ux + 0.5)
                    cfg.y = math.floor(top - uy + 0.5)
                end
            else
                if cx and cy then
                    cfg.x = math.floor(cx - ux + 0.5)
                    cfg.y = math.floor(cy - uy + 0.5)
                end
            end

            self:ClearAllPoints()
            self:SetPoint(anchor, UIParent, "CENTER", cfg.x or 0, cfg.y or 0)
        end

        if NS.ConfigPanel and NS.ConfigPanel.RefreshInspector then
            NS.ConfigPanel.RefreshInspector()
        end
    end)
end

local function AcquireGroupFrame(cfg)
    local frame = table.remove(groupPool)
    if not frame then
        frame = CreateFrame("Frame", nil, UIParent)

        local overlay = frame:CreateTexture(nil, "BACKGROUND")
        overlay:SetAllPoints(frame)
        overlay:SetColorTexture(0.75, 0.55, 0.15, 0.25)
        overlay:Hide()
        frame.editOverlay = overlay

        local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("BOTTOM", frame, "TOP", 0, 3)
        title:Hide()
        frame.editTitle = title

        SetupDraggable(frame)
    end

    local anchor = GetGroupAnchorPoint(cfg.layout)
    frame:SetParent(UIParent)
    frame:SetSize(32, 32)
    frame:ClearAllPoints()
    frame:SetPoint(anchor, UIParent, "CENTER", cfg.x or 0, cfg.y or 0)
    frame.editTitle:SetText(cfg.name or "分组")
    frame.editOverlay:Hide()
    frame.editTitle:Hide()
    frame.cfg = cfg
    frame.children = {}
    frame:Show()

    return frame
end

local function AcquireWidgetFrame(kind, parentFrame, cfg, widgetDef)
    local pool = widgetPools[kind]
    if not pool then
        pool = {}
        widgetPools[kind] = pool
    end

    local wFrame = table.remove(pool)
    if wFrame then
        wFrame:SetParent(parentFrame)
        wFrame:ClearAllPoints()
        if widgetDef.Reset then
            widgetDef.Reset(wFrame, cfg)
        end
    else
        wFrame = widgetDef.Create(parentFrame, cfg)
    end

    wFrame.cfg = cfg
    wFrame.widgetDef = widgetDef
    return wFrame
end

function Engine.ApplyGroupLayout(groupFrame)
    if not groupFrame or not groupFrame.cfg then
        return
    end

    local cfg = groupFrame.cfg
    local rawChildren = groupFrame.children
    local spacing = cfg.spacing or 6
    local layout = cfg.layout or "grow_right"
    local anchor = GetGroupAnchorPoint(layout)

    groupFrame:ClearAllPoints()
    groupFrame:SetPoint(anchor, UIParent, "CENTER", cfg.x or 0, cfg.y or 0)

    local children = {}
    if isEditMode or not cfg.dynamicLayout then
        for i = 1, #rawChildren do
            table.insert(children, rawChildren[i])
        end
    else
        local tierVisible = {}
        local tierSecretCd = {}
        local tierSecretCond = {}
        for i = 1, #rawChildren do
            local child = rawChildren[i]
            if child:IsShown() then
                if child._hasSecretCondAlpha then
                    table.insert(tierSecretCond, child)
                elseif child._hasSecretCdAlpha then
                    table.insert(tierSecretCd, child)
                else
                    table.insert(tierVisible, child)
                end
            end
        end

        for i = 1, #tierVisible do
            table.insert(children, tierVisible[i])
        end
        for i = 1, #tierSecretCd do
            table.insert(children, tierSecretCd[i])
        end
        for i = 1, #tierSecretCond do
            table.insert(children, tierSecretCond[i])
        end
    end

    local count = #children
    if count == 0 then
        groupFrame:SetSize(32, 32)
        return
    end

    if layout == "grow_right" or layout == "grow_left" or layout == "horizontal" then
        local totalW = 0
        local maxH = 0
        for i = 1, count do
            local child = children[i]
            totalW = totalW + child:GetWidth()
            if child:GetHeight() > maxH then
                maxH = child:GetHeight()
            end
        end
        totalW = totalW + (count - 1) * spacing
        groupFrame:SetSize(math.max(totalW, 16), math.max(maxH, 16))

        if layout == "grow_right" then
            local offsetX = 0
            for i = 1, count do
                local child = children[i]
                local w = child:GetWidth()
                child:ClearAllPoints()
                child:SetPoint("LEFT", groupFrame, "LEFT", offsetX, 0)
                offsetX = offsetX + w + spacing
            end
        elseif layout == "grow_left" then
            local offsetX = 0
            for i = 1, count do
                local child = children[i]
                local w = child:GetWidth()
                child:ClearAllPoints()
                child:SetPoint("RIGHT", groupFrame, "RIGHT", -offsetX, 0)
                offsetX = offsetX + w + spacing
            end
        else
            local offsetX = -(totalW / 2)
            for i = 1, count do
                local child = children[i]
                local w = child:GetWidth()
                child:ClearAllPoints()
                child:SetPoint("CENTER", groupFrame, "CENTER", offsetX + (w / 2), 0)
                offsetX = offsetX + w + spacing
            end
        end
    elseif layout == "grow_up" or layout == "grow_down" or layout == "vertical" then
        local maxW = 0
        local totalH = 0
        for i = 1, count do
            local child = children[i]
            totalH = totalH + child:GetHeight()
            if child:GetWidth() > maxW then
                maxW = child:GetWidth()
            end
        end
        totalH = totalH + (count - 1) * spacing
        groupFrame:SetSize(math.max(maxW, 16), math.max(totalH, 16))

        if layout == "grow_up" then
            local offsetY = 0
            for i = 1, count do
                local child = children[i]
                local h = child:GetHeight()
                child:ClearAllPoints()
                child:SetPoint("BOTTOM", groupFrame, "BOTTOM", 0, offsetY)
                offsetY = offsetY + h + spacing
            end
        elseif layout == "grow_down" then
            local offsetY = 0
            for i = 1, count do
                local child = children[i]
                local h = child:GetHeight()
                child:ClearAllPoints()
                child:SetPoint("TOP", groupFrame, "TOP", 0, -offsetY)
                offsetY = offsetY + h + spacing
            end
        else
            local offsetY = (totalH / 2)
            for i = 1, count do
                local child = children[i]
                local h = child:GetHeight()
                child:ClearAllPoints()
                child:SetPoint("CENTER", groupFrame, "CENTER", 0, offsetY - (h / 2))
                offsetY = offsetY - h - spacing
            end
        end
    else
        groupFrame:SetSize(32, 32)
        for i = 1, count do
            local child = children[i]
            child:ClearAllPoints()
            child:SetPoint("CENTER", groupFrame, "CENTER", child.cfg.x or 0, child.cfg.y or 0)
        end
    end
end

function Engine.DumpLayout()
    local Compat = NS.Compat
    for _, gFrame in pairs(groupFramesMap) do
        local gCfg = gFrame.cfg
        if gCfg and gCfg.category ~= "bars" then
            local gx = gFrame:GetLeft() or 0
            local gy = gFrame:GetBottom() or 0
            print(string.format(
                "|cff33ff99[MyHUD 布局]|r 组=%s layout=%s dynamic=%s shown=%s 坐标=(%.0f, %.0f)",
                tostring(gCfg.name),
                tostring(gCfg.layout),
                tostring(gCfg.dynamicLayout),
                tostring(gFrame:IsShown()),
                gx,
                gy
            ))

            local list = gFrame.children or {}
            for i = 1, #list do
                local c = list[i]
                local cCfg = c.cfg or {}
                local cx = c:GetLeft() or 0
                local cy = c:GetBottom() or 0
                local ix = (c.inner and c.inner:GetLeft()) or 0
                local iy = (c.inner and c.inner:GetBottom()) or 0

                local outA = c:GetAlpha()
                local cdA = c.cdFrame and c.cdFrame:GetAlpha() or 1
                local outStr = Compat.IsSecret(outA) and "SECRET" or string.format("%.1f", tonumber(outA) or 0)
                local cdStr = Compat.IsSecret(cdA) and "SECRET" or string.format("%.1f", tonumber(cdA) or 0)

                print(string.format(
                    "  #%d %s | shown=%s secret=%s | outA=%s cdA=%s | outer=(%.0f,%.0f) inner=(%.0f,%.0f)",
                    i,
                    tostring(cCfg.name or cCfg.spell),
                    tostring(c:IsShown()),
                    tostring(c._hasSecretAlpha),
                    outStr,
                    cdStr,
                    cx,
                    cy,
                    ix,
                    iy
                ))
            end
        end
    end
end

local function ClearRuntime()
    NS.EventBus.ClearAll()
    rangeWatchFrames = {}
    rangeTicker:Hide()

    for _, frame in pairs(runtimeFrames) do
        local cfg = frame.cfg
        if cfg and cfg.kind == "group" then
            frame:StopMovingOrSizing()
            frame:EnableMouse(false)
            frame:Hide()
            frame:ClearAllPoints()
            frame.cfg = nil
            frame.children = nil
            table.insert(groupPool, frame)
        else
            frame:StopMovingOrSizing()
            if cfg and cfg.kind ~= "unitframe" then
                frame:EnableMouse(false)
            end
            if frame.editOverlay then
                frame.editOverlay:Hide()
            end
            if frame.editTitle then
                frame.editTitle:Hide()
            end
            if frame.widgetDef and frame.widgetDef.Destroy then
                frame.widgetDef.Destroy(frame)
            end
            if NS.CombatAuraSim then
                NS.CombatAuraSim.Clear(frame)
            end
            if not InCombatLockdown() then
                frame:Hide()
                frame:ClearAllPoints()
            end
            local kind = cfg and cfg.kind or nil
            frame.cfg = nil
            frame.providerDef = nil
            frame.parentGroup = nil
            frame._condCurves = nil
            frame._compiledSource = nil
            frame._compiledFn = nil
            frame._compileError = nil
            frame._localDuration = nil
            frame._localExpTime = nil
            frame._localStacks = nil
            frame._localCDExpTime = nil
            frame._localCDGen = (frame._localCDGen or 0) + 1
            frame._hasSecretAlpha = nil
            frame._hasSecretCondAlpha = nil
            frame._hasSecretCdAlpha = nil
            frame._trackedAuraID = nil
            frame._pendingCastTime = nil
            frame._bindTime = nil
            frame._recentAuraID = nil
            frame._recentAuraTime = nil
            frame._auraSim = nil
            if kind then
                if not widgetPools[kind] then
                    widgetPools[kind] = {}
                end
                table.insert(widgetPools[kind], frame)
            end
        end
    end

    runtimeFrames = {}
    groupFramesMap = {}
end

local function EvaluateInstance(frame, event, ...)
    local provider = frame.providerDef
    local widget = frame.widgetDef
    local cfg = frame.cfg
    if not provider or not widget or not cfg then
        return
    end

    local wasShown = frame:IsShown()
    local wasSecretCond = frame._hasSecretCondAlpha and true or false
    local wasSecretCd = frame._hasSecretCdAlpha and true or false
    local state = {}
    local forcePreview = isEditMode and previewEffectsEnabled and (cfg.id == previewItemId)

    if (not isEditMode) and (not NS.Conditions.CheckVisibility(cfg.visibility)) then
        state.active = false
        state.highlight = false
        widget.ApplyState(frame, state, isEditMode, forcePreview)
        if frame.parentGroup and frame.parentGroup.cfg and frame.parentGroup.cfg.dynamicLayout then
            local nowSecretCond = frame._hasSecretCondAlpha and true or false
            local nowSecretCd = frame._hasSecretCdAlpha and true or false
            if (wasShown ~= frame:IsShown()) or (wasSecretCond ~= nowSecretCond) or (wasSecretCd ~= nowSecretCd) then
                Engine.ApplyGroupLayout(frame.parentGroup)
            end
        end
        return
    end

    provider.Evaluate(cfg, state, frame, event, ...)

    if cfg.kind == "icon" and type(cfg.conditions) == "table" and #cfg.conditions > 0 then
        local condPassed = NS.Conditions.Evaluate(cfg, state, frame)
        if not condPassed then
            if cfg.inactiveBehavior == "no_effect" then
                state.highlight = false
                state.outerAlpha = 1
                state.innerAlpha = 1
            elseif cfg.inactiveBehavior == "desaturate" then
                state.active = true
                state.desaturate = true
                state.highlight = false
                state.outerAlpha = 1
                state.innerAlpha = 1
            else
                state.active = false
                state.desaturate = true
                state.highlight = false
                state.outerAlpha = 0
                state.innerAlpha = 0
            end
        end
    end

    if (not isEditMode) and cfg.kind == "icon" and frame.parentGroup and frame.parentGroup.cfg and frame.parentGroup.cfg.hideUnavailable then
        if state.desaturate and not state.highlight then
            state.active = false
        end
    end

    widget.ApplyState(frame, state, isEditMode, forcePreview)

    if frame.parentGroup and frame.parentGroup.cfg and frame.parentGroup.cfg.dynamicLayout then
        local nowSecretCond = frame._hasSecretCondAlpha and true or false
        local nowSecretCd = frame._hasSecretCdAlpha and true or false
        if (wasShown ~= frame:IsShown()) or (wasSecretCond ~= nowSecretCond) or (wasSecretCd ~= nowSecretCd) then
            Engine.ApplyGroupLayout(frame.parentGroup)
        end
    end
end

function Engine.EvaluateFrame(frame)
    if frame and frame.cfg then
        EvaluateInstance(frame)
    end
end

function Engine.RefreshAuraConditions()
    for _, frame in pairs(runtimeFrames) do
        local cfg = frame.cfg
        if cfg and cfg.kind == "icon" and type(cfg.conditions) == "table" and #cfg.conditions > 0 then
            for i = 1, #cfg.conditions do
                local t = cfg.conditions[i].type
                if t == "player_buff" or t == "target_debuff" then
                    EvaluateInstance(frame)
                    break
                end
            end
        end
    end
end

rangeTicker:SetScript("OnUpdate", function(self, dt)
    self._elapsed = self._elapsed + dt
    if self._elapsed < 0.10 then
        return
    end
    self._elapsed = 0

    if not UnitExists("target") then
        return
    end

    for i = 1, #rangeWatchFrames do
        local frame = rangeWatchFrames[i]
        if frame and frame.cfg then
            EvaluateInstance(frame)
        end
    end
end)

local function UpdateGroupVisibilities()
    for _, gFrame in pairs(groupFramesMap) do
        local wasShown = gFrame:IsShown()
        if ShouldGroupBeVisible(gFrame.cfg) then
            gFrame:Show()
            if not wasShown and gFrame.children then
                for i = 1, #gFrame.children do
                    EvaluateInstance(gFrame.children[i])
                end
                Engine.ApplyGroupLayout(gFrame)
            end
        else
            gFrame:Hide()
        end
    end
end

local function SubscribeProviderEvents(wFrame, providerDef, cfg)
    local callback = function(event, ...)
        EvaluateInstance(wFrame, event, ...)
    end

    local subscribed = {}
    local function AddSub(event, unit)
        if not event then
            return
        end
        local key = event .. "|" .. (unit or "")
        if subscribed[key] then
            return
        end
        subscribed[key] = true
        NS.EventBus.Subscribe(event, callback, unit)
    end

    if providerDef.GetSubscriptions then
        local subs = providerDef.GetSubscriptions(cfg)
        if subs then
            for i = 1, #subs do
                local sub = subs[i]
                if type(sub) == "table" then
                    AddSub(sub.event, sub.unit)
                else
                    AddSub(sub, nil)
                end
            end
        end
    elseif providerDef.events then
        for i = 1, #providerDef.events do
            AddSub(providerDef.events[i], nil)
        end
    end

    local condSubs = NS.Conditions.GetSubscriptions(cfg)
    for i = 1, #condSubs do
        local sub = condSubs[i]
        if type(sub) == "table" then
            AddSub(sub.event, sub.unit)
        else
            AddSub(sub, nil)
        end
    end

    if type(cfg.conditions) == "table" then
        for i = 1, #cfg.conditions do
            if cfg.conditions[i].type == "spell_range" then
                table.insert(rangeWatchFrames, wFrame)
                rangeTicker:Show()
                break
            end
        end
    end
end

function Engine.RebuildAll()
    if InCombatLockdown() then
        pendingRebuild = true
        return
    end
    pendingRebuild = false

    ClearRuntime()

    local items = NS.Database.GetItems()

    for i = 1, #items do
        local cfg = items[i]
        if cfg.kind == "group" and cfg.category ~= "unitframes" and cfg.category ~= "castbars" then
            local gFrame = AcquireGroupFrame(cfg)
            runtimeFrames[cfg.id] = gFrame
            groupFramesMap[cfg.id] = gFrame
        end
    end

    for i = 1, #items do
        local cfg = items[i]
        if cfg.kind ~= "group" and cfg.groupId and cfg.groupId ~= "" and cfg.groupId ~= "hidden" then
            local widgetDef = widgetRegistry[cfg.kind]
            local providerDef = providerRegistry[cfg.provider]

            if widgetDef and providerDef then
                if cfg.kind == "unitframe" or cfg.kind == "castbar" then
                    if cfg.enabled ~= false then
                        local wFrame = AcquireWidgetFrame(cfg.kind, UIParent, cfg, widgetDef)
                        wFrame.providerDef = providerDef
                        wFrame.parentGroup = nil
                        wFrame:ClearAllPoints()
                        wFrame:SetPoint("CENTER", UIParent, "CENTER", cfg.x or 0, cfg.y or 0)
                        SetupDraggable(wFrame)

                        runtimeFrames[cfg.id] = wFrame
                        SubscribeProviderEvents(wFrame, providerDef, cfg)
                        EvaluateInstance(wFrame)
                    end
                elseif cfg.kind == "bar" and cfg.independent then
                    local wFrame = AcquireWidgetFrame(cfg.kind, UIParent, cfg, widgetDef)
                    wFrame.providerDef = providerDef
                    wFrame.parentGroup = nil
                    wFrame:ClearAllPoints()
                    wFrame:SetPoint("CENTER", UIParent, "CENTER", cfg.x or 0, cfg.y or 0)
                    SetupDraggable(wFrame)

                    runtimeFrames[cfg.id] = wFrame
                    SubscribeProviderEvents(wFrame, providerDef, cfg)
                    EvaluateInstance(wFrame)
                else
                    local parentGroup = groupFramesMap[cfg.groupId]
                    if parentGroup then
                        if cfg.kind == "icon" and parentGroup.cfg.iconSize then
                            cfg.size = parentGroup.cfg.iconSize
                        end

                        local wFrame = AcquireWidgetFrame(cfg.kind, parentGroup, cfg, widgetDef)
                        wFrame.providerDef = providerDef
                        wFrame.parentGroup = parentGroup

                        table.insert(parentGroup.children, wFrame)
                        runtimeFrames[cfg.id] = wFrame

                        SubscribeProviderEvents(wFrame, providerDef, cfg)
                        EvaluateInstance(wFrame)
                    end
                end
            end
        end
    end

    for _, gFrame in pairs(groupFramesMap) do
        Engine.ApplyGroupLayout(gFrame)
    end

    Engine.SetEditMode(isEditMode)
end

function Engine.IsEditMode()
    return isEditMode
end

function Engine.ToggleEditMode()
    Engine.SetEditMode(not isEditMode)
    return isEditMode
end

function Engine.SetEditMode(enabled)
    isEditMode = enabled and true or false

    for _, frame in pairs(runtimeFrames) do
        local cfg = frame.cfg
        if cfg and cfg.kind == "group" then
            frame:EnableMouse(isEditMode)
            if isEditMode then
                frame.editOverlay:Show()
                frame.editTitle:Show()
            else
                frame.editOverlay:Hide()
                frame.editTitle:Hide()
            end
        else
            if cfg and cfg.kind == "unitframe" then
                if frame.editTitle then
                    if isEditMode then
                        frame.editTitle:SetText(cfg.name or "单位框体")
                        frame.editTitle:Show()
                    else
                        frame.editTitle:Hide()
                    end
                end
            elseif cfg and (cfg.kind == "castbar" or (cfg.kind == "bar" and cfg.independent)) then
                frame:EnableMouse(isEditMode)
                if frame.editOverlay then
                    if isEditMode then
                        frame.editOverlay:Show()
                    else
                        frame.editOverlay:Hide()
                    end
                end
                if frame.editTitle then
                    if isEditMode then
                        frame.editTitle:SetText(cfg.name or "独立组件")
                        frame.editTitle:Show()
                    else
                        frame.editTitle:Hide()
                    end
                end
            else
                frame:EnableMouse(false)
                if frame.editOverlay then
                    frame.editOverlay:Hide()
                end
                if frame.editTitle then
                    frame.editTitle:Hide()
                end
            end

            EvaluateInstance(frame)
        end
    end

    for _, gFrame in pairs(groupFramesMap) do
        Engine.ApplyGroupLayout(gFrame)
    end

    UpdateGroupVisibilities()

    if NS.MinimapButton and NS.MinimapButton.UpdateState then
        NS.MinimapButton.UpdateState()
    end
end

function Engine.SetPreview(itemId, enabled)
    previewItemId = itemId
    if enabled ~= nil then
        previewEffectsEnabled = enabled
    end

    for _, frame in pairs(runtimeFrames) do
        if frame.cfg and frame.cfg.kind ~= "group" then
            EvaluateInstance(frame)
        end
    end
end

function Engine.IsPreviewEnabled()
    return previewEffectsEnabled
end

local stateFrame = CreateFrame("Frame")
stateFrame:RegisterEvent("PLAYER_LOGIN")
stateFrame:RegisterEvent("SPELLS_CHANGED")
stateFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
stateFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
stateFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
pcall(stateFrame.RegisterEvent, stateFrame, "PLAYER_SPECIALIZATION_CHANGED")
pcall(stateFrame.RegisterEvent, stateFrame, "ACTIVE_TALENT_GROUP_CHANGED")

stateFrame:SetScript("OnEvent", function(self, event, unit)
    if event == "PLAYER_LOGIN" then
        NS.Database.Init()
        Engine.RebuildAll()
        if NS.MinimapButton and NS.MinimapButton.Init then
            NS.MinimapButton.Init()
        end
        return
    end

    if event == "PLAYER_REGEN_ENABLED" and pendingRebuild then
        Engine.RebuildAll()
        return
    end

    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if event == "PLAYER_SPECIALIZATION_CHANGED" and unit and unit ~= "player" then
            return
        end
        NS.Database.SwitchToCurrentSpec()
        Engine.RebuildAll()
        if NS.ConfigPanel and NS.ConfigPanel.RefreshAll then
            NS.ConfigPanel.RefreshAll()
        end
        return
    end

    if event == "SPELLS_CHANGED" then
        NS.Database.SyncClassSpells()
        if NS.ConfigPanel and NS.ConfigPanel.RefreshAll then
            NS.ConfigPanel.RefreshAll()
        end
        return
    end

    UpdateGroupVisibilities()
end)
