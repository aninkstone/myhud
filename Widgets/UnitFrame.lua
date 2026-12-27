local _, NS = ...

local UnitFrameWidget = {}

local blizzHiddenState = {}
local blizzKeepAlive = {}
local blizzHooked = {}
local activePortraitFrames = {}

local nativeTargetAuraOwner = nil
local nativeTargetAuraHooked = false
local nativePlayerAuraOwner = nil
local savedBuffFramePos = nil

local function ApplyOutlinedFont(fs, size)
    if fs._appliedFontSize == size then
        return
    end
    fs._appliedFontSize = size

    local fontPath = GameFontNormal and select(1, GameFontNormal:GetFont())
    if not fontPath then
        fontPath = STANDARD_TEXT_FONT
    end
    fs:SetFont(fontPath, size, "OUTLINE")
    fs:SetShadowOffset(0, 0)
end

local function GetBlizzardFrameForUnit(unit)
    if unit == "player" then
        return PlayerFrame
    end
    if unit == "target" then
        return TargetFrame
    end
    if unit == "targettarget" then
        return TargetFrameToT
    end
    return nil
end

local function SetFrameMouseTree(blizzFrame, enabled)
    if InCombatLockdown() or not blizzFrame then
        return
    end
    pcall(blizzFrame.EnableMouse, blizzFrame, enabled)
    if blizzFrame.TargetFrameContainer and blizzFrame.TargetFrameContainer.EnableMouse then
        pcall(blizzFrame.TargetFrameContainer.EnableMouse, blizzFrame.TargetFrameContainer, enabled)
    end
    if blizzFrame.TargetFrameContent and blizzFrame.TargetFrameContent.EnableMouse then
        pcall(blizzFrame.TargetFrameContent.EnableMouse, blizzFrame.TargetFrameContent, enabled)
    end
end

local function SyncBlizzardFrameVisibility(unit, shouldHide, keepAliveForAuras)
    local blizzFrame = GetBlizzardFrameForUnit(unit)
    if not blizzFrame then
        return
    end

    blizzHiddenState[unit] = shouldHide and true or false
    blizzKeepAlive[unit] = (shouldHide and keepAliveForAuras) and true or false

    if not blizzHooked[unit] and hooksecurefunc then
        blizzHooked[unit] = true
        hooksecurefunc(blizzFrame, "Show", function(self)
            if blizzHiddenState[unit] then
                self:SetAlpha(0)
                if (not blizzKeepAlive[unit]) and (not InCombatLockdown()) then
                    SetFrameMouseTree(self, false)
                    self:Hide()
                end
            end
        end)
        hooksecurefunc(blizzFrame, "SetAlpha", function(self, alpha)
            if blizzHiddenState[unit] and alpha and alpha > 0 then
                self:SetAlpha(0)
            end
        end)
    end

    if shouldHide then
        pcall(function()
            blizzFrame:SetAlpha(0)
            if not InCombatLockdown() then
                SetFrameMouseTree(blizzFrame, false)
                if blizzKeepAlive[unit] then
                    if unit == "player" or UnitExists(unit) then
                        blizzFrame:Show()
                    end
                else
                    blizzFrame:Hide()
                end
            end
        end)
    else
        pcall(function()
            blizzFrame:SetAlpha(1)
            if not InCombatLockdown() then
                SetFrameMouseTree(blizzFrame, true)
                if unit == "player" or UnitExists(unit) then
                    blizzFrame:Show()
                end
            end
        end)
    end
end

local function CreateFlatSheen(statusBar)
    local sheen = statusBar:CreateTexture(nil, "ARTWORK", nil, 2)
    sheen:SetAllPoints(statusBar)
    sheen:SetColorTexture(1, 1, 1, 1)
    sheen:SetBlendMode("ADD")

    local ok = false
    if CreateColor and sheen.SetGradient then
        local cTop = CreateColor(1, 1, 1, 0.20)
        local cBot = CreateColor(1, 1, 1, 0.0)
        ok = pcall(sheen.SetGradient, sheen, "VERTICAL", cBot, cTop)
    end

    if not ok then
        sheen:SetColorTexture(1, 1, 1, 0.08)
    end

    sheen:Hide()
    return sheen
end

local function EnsureAuraButton(frame, index)
    local btn = frame.auraButtons[index]
    if btn then
        return btn
    end

    btn = CreateFrame("Frame", nil, frame.auraContainer)
    btn:EnableMouse(true)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0, 0, 0, 1)
    btn.border = border

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(btn)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    local cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    cd:SetAllPoints(btn)
    cd:SetDrawEdge(false)
    cd:SetReverse(true)
    btn.cooldown = cd

    local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    count:SetJustifyH("RIGHT")
    btn.count = count

    btn:SetScript("OnEnter", function(self)
        if not self._auraData or not self._unit or not UnitExists(self._unit) then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        local d = self._auraData
        local shown = false
        if d.auraInstanceID then
            if d.isHarmful and GameTooltip.SetUnitDebuffByAuraInstanceID then
                shown = pcall(GameTooltip.SetUnitDebuffByAuraInstanceID, GameTooltip, self._unit, d.auraInstanceID)
            elseif (not d.isHarmful) and GameTooltip.SetUnitBuffByAuraInstanceID then
                shown = pcall(GameTooltip.SetUnitBuffByAuraInstanceID, GameTooltip, self._unit, d.auraInstanceID)
            end
        end
        if not shown and d.index and GameTooltip.SetUnitAura then
            pcall(GameTooltip.SetUnitAura, GameTooltip, self._unit, d.index, d.filter)
        end
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    btn:Hide()
    frame.auraButtons[index] = btn
    return btn
end

local function ApplyAuraButtonFonts(btn, size, fontSize, showTimer)
    local fSize = math.max(6, math.min(14, tonumber(fontSize) or math.max(7, math.floor(size * 0.42))))

    ApplyOutlinedFont(btn.count, fSize)

    if btn.cooldown then
        btn.cooldown.noCooldownCount = not showTimer
        if btn.cooldown.SetHideCountdownNumbers then
            btn.cooldown:SetHideCountdownNumbers(not showTimer)
        end

        local regions = { btn.cooldown:GetRegions() }
        for i = 1, #regions do
            local r = regions[i]
            if r and r.GetObjectType and r:GetObjectType() == "FontString" then
                ApplyOutlinedFont(r, fSize)
            end
        end
    end
end

local function GetNativeTargetAuraContainer()
    if TargetFrame and TargetFrame.GetAuraContainer then
        local ok, container = pcall(TargetFrame.GetAuraContainer, TargetFrame)
        if ok and container then
            return container
        end
    end
    return nil
end

local function RepositionNativeTargetAuras()
    local frame = nativeTargetAuraOwner
    if not frame or not frame.auraContainer then
        return
    end

    local container = GetNativeTargetAuraContainer()
    if not container then
        return
    end

    if container.IsProtected and container:IsProtected() and InCombatLockdown() then
        return
    end

    local cfg = frame.cfg or {}
    local size = math.max(10, math.min(36, tonumber(cfg.auraSize) or 16))
    local scale = math.max(0.55, math.min(1.8, size / 21))

    pcall(function()
        if container.SetIgnoreParentAlpha then
            container:SetIgnoreParentAlpha(true)
        end
        container:SetAlpha(1)
        container:SetScale(scale)
        container:ClearAllPoints()
        container:SetPoint("TOPLEFT", frame.auraContainer, "TOPLEFT", 0, 0)
    end)
end

local function AttachNativeTargetAuras(frame)
    local container = GetNativeTargetAuraContainer()
    if not container then
        return false
    end

    nativeTargetAuraOwner = frame

    if (not nativeTargetAuraHooked) and hooksecurefunc and TargetFrame then
        nativeTargetAuraHooked = true
        if TargetFrame.AnchorAuraContainer then
            hooksecurefunc(TargetFrame, "AnchorAuraContainer", function()
                if nativeTargetAuraOwner then
                    RepositionNativeTargetAuras()
                end
            end)
        end
        if TargetFrame.UpdateAuraContainerAnchors then
            hooksecurefunc(TargetFrame, "UpdateAuraContainerAnchors", function()
                if nativeTargetAuraOwner then
                    RepositionNativeTargetAuras()
                end
            end)
        end
    end

    RepositionNativeTargetAuras()
    return true
end

local function DetachNativeTargetAuras(frame)
    if nativeTargetAuraOwner ~= frame then
        return
    end
    nativeTargetAuraOwner = nil

    local container = GetNativeTargetAuraContainer()
    if container and ((not container.IsProtected) or (not container:IsProtected()) or (not InCombatLockdown())) then
        pcall(function()
            if container.SetIgnoreParentAlpha then
                container:SetIgnoreParentAlpha(false)
            end
            container:SetScale(1)
            if TargetFrame and TargetFrame.UpdateAuraContainerAnchors then
                TargetFrame:UpdateAuraContainerAnchors()
            end
        end)
    end
end

local function AttachNativePlayerAuras(frame)
    if not BuffFrame or not BuffFrame.auraFrames then
        return false
    end

    nativePlayerAuraOwner = frame

    if InCombatLockdown() then
        return true
    end

    if not savedBuffFramePos then
        local pt, relTo, relPt, x, y = BuffFrame:GetPoint(1)
        savedBuffFramePos = {
            point = pt or "TOPRIGHT",
            relTo = relTo or UIParent,
            relPoint = relPt or "TOPRIGHT",
            x = x or -205,
            y = y or -13,
            scale = BuffFrame:GetScale() or 1,
        }
    end

    local cfg = frame.cfg or {}
    local size = math.max(10, math.min(36, tonumber(cfg.auraSize) or 16))
    local scale = math.max(0.45, math.min(1.5, size / 30))

    pcall(function()
        BuffFrame:SetScale(scale)
        BuffFrame:ClearAllPoints()
        BuffFrame:SetPoint("TOPLEFT", frame.auraContainer, "TOPLEFT", 0, 0)
    end)

    return true
end

local function DetachNativePlayerAuras(frame)
    if nativePlayerAuraOwner ~= frame then
        return
    end
    nativePlayerAuraOwner = nil

    if BuffFrame and savedBuffFramePos and (not InCombatLockdown()) then
        pcall(function()
            BuffFrame:SetScale(savedBuffFramePos.scale or 1)
            BuffFrame:ClearAllPoints()
            BuffFrame:SetPoint(
                savedBuffFramePos.point,
                savedBuffFramePos.relTo,
                savedBuffFramePos.relPoint,
                savedBuffFramePos.x,
                savedBuffFramePos.y
            )
        end)
    end
end

local function RenderUnitAuras(frame, cfg, state, isEditMode)
    local unit = cfg.unit or "player"

    if not cfg.showAuras then
        if unit == "target" then
            DetachNativeTargetAuras(frame)
        elseif unit == "player" then
            DetachNativePlayerAuras(frame)
        end
        frame.auraContainer:Hide()
        return
    end

    if unit == "target" and state.exists and AttachNativeTargetAuras(frame) then
        frame.auraContainer:Show()
        for i = 1, #frame.auraButtons do
            frame.auraButtons[i]:Hide()
        end
        return
    end

    if unit == "player" and (not isEditMode or state.exists) and AttachNativePlayerAuras(frame) then
        frame.auraContainer:Show()
        for i = 1, #frame.auraButtons do
            frame.auraButtons[i]:Hide()
        end
        return
    end

    local auras = state.auras
    if (not state.exists) and isEditMode then
        auras = {
            { icon = 132110, countText = "2", isHarmful = false },
            { icon = 132363, countText = "5", isHarmful = true },
            { icon = 132333, countText = "", isHarmful = false },
            { icon = 132154, countText = "", isHarmful = true },
        }
    end

    if not auras or #auras == 0 then
        frame.auraContainer:Hide()
        return
    end

    local Compat = NS.Compat
    local size = math.max(10, math.min(36, tonumber(cfg.auraSize) or 16))
    local fontSize = tonumber(cfg.auraFontSize) or 8
    local showTimer = (cfg.auraShowTimer ~= false)
    local gap = 2
    local totalW = math.max(80, tonumber(cfg.width) or 220)
    local perRow = math.max(1, math.floor((totalW + gap) / (size + gap)))

    frame.auraContainer:Show()
    for i = 1, #frame.auraButtons do
        frame.auraButtons[i]:Hide()
    end

    for i = 1, #auras do
        local d = auras[i]
        local btn = EnsureAuraButton(frame, i)
        local rowIdx = math.floor((i - 1) / perRow)
        local colIdx = (i - 1) % perRow

        btn:SetSize(size, size)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", frame.auraContainer, "TOPLEFT", colIdx * (size + gap), -rowIdx * (size + gap))

        if d.icon ~= nil then
            local okTex = pcall(btn.icon.SetTexture, btn.icon, d.icon)
            if not okTex then
                btn.icon:SetTexture(134400)
            end
        else
            btn.icon:SetTexture(134400)
        end

        btn._unit = unit
        btn._auraData = state.exists and d or nil

        ApplyAuraButtonFonts(btn, size, fontSize, showTimer)

        if d.isHarmful then
            btn.border:SetColorTexture(0.85, 0.16, 0.16, 1)
        else
            btn.border:SetColorTexture(0.15, 0.15, 0.18, 1)
        end

        if d.countText ~= nil then
            local okCnt = pcall(btn.count.SetText, btn.count, d.countText)
            if okCnt then
                btn.count:Show()
            else
                btn.count:SetText("")
                btn.count:Hide()
            end
        else
            btn.count:SetText("")
            btn.count:Hide()
        end

        if d.durationObj ~= nil and btn.cooldown.SetCooldownFromDurationObject then
            local okCd = pcall(btn.cooldown.SetCooldownFromDurationObject, btn.cooldown, d.durationObj)
            if not okCd then
                btn.cooldown:Clear()
            end
        elseif d.duration ~= nil and d.expirationTime ~= nil and (not Compat.IsSecret(d.duration)) and (not Compat.IsSecret(d.expirationTime)) then
            if d.duration > 0 and d.expirationTime > 0 then
                btn.cooldown:SetCooldown(d.expirationTime - d.duration, d.duration)
            else
                btn.cooldown:Clear()
            end
        else
            btn.cooldown:Clear()
        end

        btn:Show()
    end
end

local function UpdateNameTextWidth(frame)
    local barAreaW = frame._barAreaW or 180
    local levelW = 0

    if frame.levelText and frame.levelText:IsShown() then
        local ok, w = pcall(frame.levelText.GetStringWidth, frame.levelText)
        if ok and w ~= nil and (not NS.Compat.IsSecret(w)) and w > 0 then
            levelW = math.ceil(w)
        end
    end

    local reserve = (levelW > 0) and (levelW + 12) or 8
    local nameMaxW = math.max(40, barAreaW - reserve)
    frame.nameText:SetWidth(nameMaxW)
end

local function LayoutUnitFrame(frame, cfg)
    local w = math.max(80, tonumber(cfg.width) or 220)
    local h = math.max(20, tonumber(cfg.height) or 44)
    local showPower = cfg.showPower and true or false
    local pRatio = math.max(15, math.min(50, tonumber(cfg.powerRatio) or 34)) / 100
    local portraitMode = cfg.portraitMode or "none"
    local hasPortrait = (portraitMode == "class" or portraitMode == "3d")
    local portraitSide = cfg.portraitSide or "left"
    local pGap = 2

    if not InCombatLockdown() then
        frame:SetSize(w, h)
    end

    local texKey = cfg.barTexture or "flat"
    local barTex = NS.Compat.GetBarTexture(texKey)
    local bgAlpha = math.max(0, math.min(100, tonumber(cfg.bgAlpha) or 55)) / 100

    frame.hpBar:SetStatusBarTexture(barTex)
    frame.pwBar:SetStatusBarTexture(barTex)
    frame.portraitBg:SetColorTexture(0.05, 0.05, 0.06, math.max(0.55, bgAlpha))

    if texKey == "flat_grad" then
        frame.hpSheen:Show()
        frame.pwSheen:Show()
    else
        frame.hpSheen:Hide()
        frame.pwSheen:Hide()
    end

    local barArea = frame.barArea
    local portraitBox = frame.portraitBox
    barArea:ClearAllPoints()
    portraitBox:ClearAllPoints()

    if hasPortrait then
        portraitBox:SetSize(h, h)
        if portraitSide == "right" then
            portraitBox:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
            barArea:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            barArea:SetPoint("BOTTOMRIGHT", portraitBox, "BOTTOMLEFT", -pGap, 0)
        else
            portraitBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            barArea:SetPoint("TOPLEFT", portraitBox, "TOPRIGHT", pGap, 0)
            barArea:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        end
        portraitBox:Show()
    else
        portraitBox:Hide()
        barArea:SetAllPoints(frame)
    end

    local hpBar = frame.hpBar
    local pwBar = frame.pwBar
    hpBar:ClearAllPoints()
    pwBar:ClearAllPoints()

    if showPower then
        local pwH = math.max(6, math.floor(h * pRatio + 0.5))
        hpBar:SetPoint("TOPLEFT", barArea, "TOPLEFT", 0, 0)
        hpBar:SetPoint("TOPRIGHT", barArea, "TOPRIGHT", 0, 0)
        hpBar:SetPoint("BOTTOMRIGHT", barArea, "BOTTOMRIGHT", 0, pwH + 1)

        pwBar:SetPoint("BOTTOMLEFT", barArea, "BOTTOMLEFT", 0, 0)
        pwBar:SetPoint("BOTTOMRIGHT", barArea, "BOTTOMRIGHT", 0, 0)
        pwBar:SetHeight(pwH)
        pwBar:Show()

        frame.midDivider:ClearAllPoints()
        frame.midDivider:SetPoint("BOTTOMLEFT", pwBar, "TOPLEFT", 0, 0)
        frame.midDivider:SetPoint("BOTTOMRIGHT", pwBar, "TOPRIGHT", 0, 0)
        frame.midDivider:Show()
    else
        hpBar:SetAllPoints(barArea)
        pwBar:Hide()
        frame.midDivider:Hide()
    end

    local mainFontSize = math.max(10, math.min(14, math.floor(h * 0.28)))
    local subFontSize = math.max(9, math.min(12, math.floor(h * 0.24)))
    ApplyOutlinedFont(frame.nameText, mainFontSize)
    ApplyOutlinedFont(frame.levelText, mainFontSize)
    ApplyOutlinedFont(frame.hpPctText, mainFontSize)
    ApplyOutlinedFont(frame.hpValText, mainFontSize)
    ApplyOutlinedFont(frame.pwPctText, subFontSize)
    ApplyOutlinedFont(frame.pwValText, subFontSize)

    local barAreaW = hasPortrait and math.max(40, w - h - pGap) or w
    frame._barAreaW = barAreaW
    frame.nameText:SetHeight(0)
    UpdateNameTextWidth(frame)
end

local function CanRender3DUnit(targetUnit)
    if not targetUnit or not UnitExists(targetUnit) then
        return false
    end

    local vis = UnitIsVisible(targetUnit)
    if NS.Compat.IsSecret(vis) or not vis then
        return false
    end

    local conn = UnitIsConnected(targetUnit)
    if NS.Compat.IsSecret(conn) or not conn then
        return false
    end

    return true
end

local function Apply2DFallbackPortrait(frame, targetUnit)
    local model = frame.portraitModel
    local tex = frame.portraitTex

    model._usingFallback2D = true
    model:Hide()
    tex:Show()

    if targetUnit and UnitExists(targetUnit) and SetPortraitTexture then
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local ok = pcall(SetPortraitTexture, tex, targetUnit)
        if not ok then
            tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
    else
        tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

local function Apply3DCamera(model)
    if not model or not model:IsVisible() then
        return
    end

    pcall(function()
        if model.SetCamera then
            model:SetCamera(0)
        end
        if model.SetPortraitZoom then
            model:SetPortraitZoom(1)
        end
        if model.SetFacing then
            model:SetFacing(0)
        end
    end)
end

local function Apply3DModelUnit(model, targetUnit)
    if not model or not targetUnit then
        return
    end

    if not model:IsVisible() then
        return
    end

    local w = model:GetWidth() or 0
    local h = model:GetHeight() or 0
    if w < 2 or h < 2 then
        return
    end

    if not CanRender3DUnit(targetUnit) then
        if model._ownerFrame and UnitExists(targetUnit) then
            Apply2DFallbackPortrait(model._ownerFrame, targetUnit)
        end
        return
    end

    pcall(function()
        model:ClearModel()
        model:SetUnit(targetUnit)
    end)
    Apply3DCamera(model)
    model._initialized = true
end

local function Schedule3DModelRefresh(frame, delaySec)
    if not frame or not frame.portraitModel then
        return
    end

    local model = frame.portraitModel
    local targetUnit = model._targetUnit
    if not targetUnit or not UnitExists(targetUnit) then
        return
    end

    if not CanRender3DUnit(targetUnit) then
        Apply2DFallbackPortrait(frame, targetUnit)
        return
    end

    if model._usingFallback2D then
        model._usingFallback2D = false
        frame.portraitTex:Hide()
        model:Show()
    end

    model._refreshGen = (model._refreshGen or 0) + 1
    local gen = model._refreshGen
    local waitTime = delaySec or 0

    if C_Timer and C_Timer.After then
        C_Timer.After(waitTime, function()
            if model._refreshGen ~= gen then
                return
            end
            if not activePortraitFrames[frame] then
                return
            end
            Apply3DModelUnit(model, model._targetUnit)
        end)
    else
        Apply3DModelUnit(model, targetUnit)
    end
end

local portraitEventFrame = CreateFrame("Frame")
portraitEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
portraitEventFrame:RegisterEvent("DISPLAY_SIZE_CHANGED")
portraitEventFrame:RegisterEvent("UI_SCALE_CHANGED")
portraitEventFrame:RegisterEvent("PORTRAITS_UPDATED")
portraitEventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
portraitEventFrame:RegisterEvent("UNIT_MODEL_CHANGED")
portraitEventFrame:RegisterEvent("UNIT_PORTRAIT_UPDATE")
portraitEventFrame:RegisterEvent("UNIT_CONNECTION")

portraitEventFrame:SetScript("OnEvent", function(self, event, arg1)
    local isGlobalReset = (
        event == "PLAYER_ENTERING_WORLD"
        or event == "DISPLAY_SIZE_CHANGED"
        or event == "UI_SCALE_CHANGED"
        or event == "PORTRAITS_UPDATED"
    )
    local isTargetChange = (event == "PLAYER_TARGET_CHANGED")
    local eventUnit = nil
    if (not isGlobalReset) and (not isTargetChange) then
        if arg1 ~= nil and (not NS.Compat.IsSecret(arg1)) then
            eventUnit = arg1
        end
    end

    for frame in pairs(activePortraitFrames) do
        local cfg = frame.cfg
        local model = frame.portraitModel
        if cfg and cfg.portraitMode == "3d" and model and model._targetUnit then
            local targetUnit = model._targetUnit
            if isGlobalReset then
                model._initialized = false
                Schedule3DModelRefresh(frame, event == "PLAYER_ENTERING_WORLD" and 0.35 or 0.05)
            elseif isTargetChange then
                if targetUnit == "target" or targetUnit == "targettarget" then
                    model._lastKey = nil
                    model._initialized = false
                    Schedule3DModelRefresh(frame, 0)
                end
            elseif eventUnit and eventUnit == targetUnit then
                model._initialized = false
                Schedule3DModelRefresh(frame, 0)
            end
        end
    end
end)

local function UpdatePortraitVisual(frame, cfg, state, isEditMode)
    local mode = cfg.portraitMode or "none"
    local unit = cfg.unit or "player"

    if mode == "none" then
        activePortraitFrames[frame] = nil
        frame.portraitTex:Hide()
        frame.portraitModel:Hide()
        return
    end

    if mode == "class" then
        activePortraitFrames[frame] = nil
        frame.portraitModel:Hide()
        frame.portraitTex:Show()

        local classFile = state.classFile
        if not classFile and isEditMode then
            _, classFile = UnitClass("player")
        end

        if classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile] then
            local l, r, t, b = unpack(CLASS_ICON_TCOORDS[classFile])
            local inset = 0.025
            frame.portraitTex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
            frame.portraitTex:SetTexCoord(l + inset, r - inset, t + inset, b - inset)
        elseif UnitExists(unit) and SetPortraitTexture then
            frame.portraitTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            pcall(SetPortraitTexture, frame.portraitTex, unit)
        else
            frame.portraitTex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
            frame.portraitTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        return
    end

    if mode == "3d" then
        activePortraitFrames[frame] = true
        local model = frame.portraitModel
        local targetUnit = UnitExists(unit) and unit or (isEditMode and "player" or nil)
        model._targetUnit = targetUnit

        if not targetUnit then
            frame.portraitTex:Hide()
            model:Hide()
            return
        end

        if not CanRender3DUnit(targetUnit) then
            Apply2DFallbackPortrait(frame, targetUnit)
            return
        end

        local wasFallback = model._usingFallback2D and true or false
        model._usingFallback2D = false
        frame.portraitTex:Hide()
        model:Show()

        local rawGuid = UnitGUID(targetUnit)
        local cacheKey = nil
        if rawGuid ~= nil and (not NS.Compat.IsSecret(rawGuid)) then
            cacheKey = rawGuid
        else
            cacheKey = targetUnit
        end

        if wasFallback or model._lastKey ~= cacheKey or (not model._initialized) then
            model._lastKey = cacheKey
            Schedule3DModelRefresh(frame, 0)
        end
    end
end

function UnitFrameWidget.Create(parent, cfg)
    local ok, frame = pcall(CreateFrame, "Button", nil, parent, "SecureUnitButtonTemplate")
    if not ok or not frame then
        frame = CreateFrame("Button", nil, parent)
    end

    frame:SetSize(cfg.width or 220, cfg.height or 44)
    frame:RegisterForClicks("AnyUp")
    frame:SetAttribute("unit", cfg.unit or "player")
    frame:SetAttribute("type1", "target")
    frame:SetAttribute("type2", "togglemenu")

    local portraitBox = CreateFrame("Frame", nil, frame)
    NS.Compat.CreateBorder(portraitBox, 0, 0, 0, 1)
    local pBg = portraitBox:CreateTexture(nil, "BACKGROUND")
    pBg:SetAllPoints(portraitBox)
    pBg:SetColorTexture(0.05, 0.05, 0.06, 0.65)
    frame.portraitBg = pBg

    local pTex = portraitBox:CreateTexture(nil, "ARTWORK")
    pTex:SetAllPoints(portraitBox)
    pTex:Hide()

    local pModel = CreateFrame("PlayerModel", nil, portraitBox)
    pModel:SetAllPoints(portraitBox)
    pModel:SetFrameLevel(portraitBox:GetFrameLevel() + 2)
    pModel._ownerFrame = frame
    pModel._refreshGen = 0
    pModel:SetScript("OnShow", function(self)
        if self._ownerFrame and self._targetUnit then
            Schedule3DModelRefresh(self._ownerFrame, 0)
        end
    end)
    pModel:SetScript("OnSizeChanged", function(self)
        if self._ownerFrame and self._targetUnit and self:IsVisible() then
            Schedule3DModelRefresh(self._ownerFrame, 0.05)
        end
    end)
    pModel:SetScript("OnModelLoaded", function(self)
        Apply3DCamera(self)
    end)
    pModel:Hide()

    portraitBox:Hide()
    frame.portraitBox = portraitBox
    frame.portraitTex = pTex
    frame.portraitModel = pModel

    local barArea = CreateFrame("Frame", nil, frame)
    barArea:SetAllPoints(frame)
    NS.Compat.CreateBorder(barArea, 0, 0, 0, 1)
    frame.barArea = barArea

    local hpBar = CreateFrame("StatusBar", nil, barArea)
    hpBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    hpBar:SetMinMaxValues(0, 1)
    hpBar:SetValue(1)
    local hpBg = hpBar:CreateTexture(nil, "BACKGROUND")
    hpBg:SetAllPoints(hpBar)
    hpBg:SetColorTexture(0.06, 0.06, 0.07, 0.55)
    frame.hpBar = hpBar
    frame.hpBg = hpBg
    frame.hpSheen = CreateFlatSheen(hpBar)

    local pwBar = CreateFrame("StatusBar", nil, barArea)
    pwBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    pwBar:SetMinMaxValues(0, 1)
    pwBar:SetValue(0)
    local pwBg = pwBar:CreateTexture(nil, "BACKGROUND")
    pwBg:SetAllPoints(pwBar)
    pwBg:SetColorTexture(0.05, 0.04, 0.04, 0.55)
    frame.pwBar = pwBar
    frame.pwBg = pwBg
    frame.pwSheen = CreateFlatSheen(pwBar)

    local midDivider = barArea:CreateTexture(nil, "BORDER")
    midDivider:SetHeight(1)
    midDivider:SetColorTexture(0, 0, 0, 0.95)
    frame.midDivider = midDivider

    local overlayLayer = CreateFrame("Frame", nil, barArea)
    overlayLayer:SetAllPoints(barArea)
    overlayLayer:SetFrameLevel(barArea:GetFrameLevel() + 5)

    local levelText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    levelText:SetPoint("RIGHT", hpBar, "TOPRIGHT", -3, 1)
    levelText:SetJustifyH("RIGHT")
    levelText:SetWordWrap(false)
    if levelText.SetMaxLines then
        levelText:SetMaxLines(1)
    end
    frame.levelText = levelText

    local nameText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameText:SetPoint("LEFT", hpBar, "TOPLEFT", 4, 1)
    nameText:SetJustifyH("LEFT")
    if nameText.SetJustifyV then
        nameText:SetJustifyV("MIDDLE")
    end
    nameText:SetWordWrap(false)
    if nameText.SetNonSpaceWrap then
        nameText:SetNonSpaceWrap(false)
    end
    if nameText.SetMaxLines then
        nameText:SetMaxLines(1)
    end
    frame.nameText = nameText

    local hpPctText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hpPctText:SetPoint("LEFT", hpBar, "LEFT", 5, -2)
    hpPctText:SetJustifyH("LEFT")
    hpPctText:SetWordWrap(false)
    hpPctText:SetTextColor(1, 1, 1, 1)
    frame.hpPctText = hpPctText

    local hpValText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    hpValText:SetPoint("RIGHT", hpBar, "RIGHT", -5, -2)
    hpValText:SetJustifyH("RIGHT")
    hpValText:SetWordWrap(false)
    hpValText:SetTextColor(1, 1, 1, 1)
    frame.hpValText = hpValText

    local pwPctText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pwPctText:SetPoint("LEFT", pwBar, "LEFT", 5, 0)
    pwPctText:SetJustifyH("LEFT")
    pwPctText:SetWordWrap(false)
    pwPctText:SetTextColor(1, 1, 1, 1)
    frame.pwPctText = pwPctText

    local pwValText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pwValText:SetPoint("RIGHT", pwBar, "RIGHT", -5, 0)
    pwValText:SetJustifyH("RIGHT")
    pwValText:SetWordWrap(false)
    pwValText:SetTextColor(1, 1, 1, 1)
    frame.pwValText = pwValText

    local auraContainer = CreateFrame("Frame", nil, frame)
    auraContainer:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -4)
    auraContainer:SetSize(220, 48)
    auraContainer:Hide()
    frame.auraContainer = auraContainer
    frame.auraButtons = {}

    local editTitle = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    editTitle:SetPoint("BOTTOM", frame, "TOP", 0, 14)
    editTitle:Hide()
    frame.editTitle = editTitle

    local totDriver = CreateFrame("Frame", nil, frame)
    totDriver._elapsed = 0
    totDriver:Hide()
    totDriver:SetScript("OnUpdate", function(self, dt)
        self._elapsed = self._elapsed + dt
        if self._elapsed < 0.15 then
            return
        end
        self._elapsed = 0
        if frame.cfg and frame.cfg.unit == "targettarget" and frame.providerDef then
            local st = {}
            frame.providerDef.Evaluate(frame.cfg, st, frame)
            UnitFrameWidget.ApplyState(frame, st, frame._isEditMode)
        end
    end)
    frame.totDriver = totDriver

    return frame
end

function UnitFrameWidget.Reset(frame, cfg)
    activePortraitFrames[frame] = nil
    DetachNativeTargetAuras(frame)
    DetachNativePlayerAuras(frame)
    frame.totDriver:Hide()
    frame.auraContainer:Hide()

    local model = frame.portraitModel
    model._refreshGen = (model._refreshGen or 0) + 1
    model._lastKey = nil
    model._initialized = false
    model._usingFallback2D = false
    model._targetUnit = nil
    pcall(model.ClearModel, model)

    frame._isEditMode = false

    if not InCombatLockdown() then
        if UnregisterUnitWatch then
            pcall(UnregisterUnitWatch, frame)
        end
        frame:SetAttribute("unit", cfg.unit or "player")
    end

    frame.editTitle:Hide()
end

function UnitFrameWidget.ApplyState(frame, state, isEditMode)
    local cfg = frame.cfg
    local unit = cfg.unit or "player"
    local bgAlpha = math.max(0, math.min(100, tonumber(cfg.bgAlpha) or 55)) / 100
    frame._isEditMode = isEditMode and true or false

    LayoutUnitFrame(frame, cfg)
    local keepAliveForAuras = (unit == "target" and cfg.showAuras and GetNativeTargetAuraContainer() ~= nil)
    SyncBlizzardFrameVisibility(unit, cfg.hideBlizzard and true or false, keepAliveForAuras)

    if unit == "targettarget" then
        frame.totDriver:Show()
    else
        frame.totDriver:Hide()
    end

    if not InCombatLockdown() then
        if isEditMode then
            if UnregisterUnitWatch then
                pcall(UnregisterUnitWatch, frame)
            end
            frame:Show()
        else
            if unit == "player" then
                if UnregisterUnitWatch then
                    pcall(UnregisterUnitWatch, frame)
                end
                if state.active then
                    frame:Show()
                else
                    frame:Hide()
                end
            else
                if RegisterUnitWatch then
                    pcall(RegisterUnitWatch, frame)
                else
                    if state.active or UnitExists(unit) then
                        frame:Show()
                    else
                        frame:Hide()
                    end
                end
            end
        end
    end

    if not state.exists then
        if not isEditMode then
            frame.auraContainer:Hide()
            return
        end
        local c = { 0.78, 0.61, 0.43 }
        local pc = { 0.85, 0.25, 0.18 }
        frame.hpBar:SetStatusBarColor(c[1], c[2], c[3])
        frame.hpBg:SetColorTexture(c[1] * 0.24, c[2] * 0.24, c[3] * 0.24, bgAlpha)
        frame.hpBar:SetMinMaxValues(0, 100)
        frame.hpBar:SetValue(100)

        frame.pwBar:SetStatusBarColor(pc[1], pc[2], pc[3])
        frame.pwBg:SetColorTexture(pc[1] * 0.28, pc[2] * 0.28, pc[3] * 0.28, bgAlpha)
        frame.pwBar:SetMinMaxValues(0, 100)
        frame.pwBar:SetValue(35)

        if cfg.showNameLevel then
            frame.levelText:SetText("60")
            frame.levelText:SetTextColor(c[1], c[2], c[3], 1)
            frame.levelText:Show()

            frame.nameText:SetText(cfg.name or unit)
            frame.nameText:SetTextColor(c[1], c[2], c[3], 1)
            frame.nameText:Show()
            UpdateNameTextWidth(frame)
        else
            frame.nameText:Hide()
            frame.levelText:Hide()
        end

        frame.hpPctText:SetText(cfg.showPercent and "100%" or "")
        frame.hpValText:SetText(cfg.showValue and "3250 3250" or "")
        frame.pwPctText:SetText((cfg.showPower and cfg.showPercent) and "35%" or "")
        frame.pwValText:SetText((cfg.showPower and cfg.showValue) and "35 100" or "")
        UpdatePortraitVisual(frame, cfg, state, true)
        RenderUnitAuras(frame, cfg, state, true)
        return
    end

    local hpC = state.hpColor or { 0.78, 0.61, 0.43 }
    local nameC = state.nameColor or hpC
    local pwC = state.powerColor or { 0.85, 0.22, 0.18 }

    frame.hpBar:SetStatusBarColor(hpC[1], hpC[2], hpC[3])
    frame.hpBg:SetColorTexture(hpC[1] * 0.24, hpC[2] * 0.24, hpC[3] * 0.24, bgAlpha)
    if state.maxHp ~= nil then
        frame.hpBar:SetMinMaxValues(0, state.maxHp)
    end
    if state.hp ~= nil then
        frame.hpBar:SetValue(state.hp)
    end

    if cfg.showPower then
        frame.pwBar:SetStatusBarColor(pwC[1], pwC[2], pwC[3])
        frame.pwBg:SetColorTexture(pwC[1] * 0.30, pwC[2] * 0.30, pwC[3] * 0.30, bgAlpha)
        if state.maxPower ~= nil then
            frame.pwBar:SetMinMaxValues(0, state.maxPower)
        end
        if state.power ~= nil then
            frame.pwBar:SetValue(state.power)
        end
    end

    if cfg.showNameLevel then
        if state.level ~= nil then
            frame.levelText:SetText(state.level)
        else
            frame.levelText:SetText("")
        end
        frame.levelText:SetTextColor(nameC[1], nameC[2], nameC[3], 1)
        frame.levelText:Show()

        if state.name ~= nil then
            frame.nameText:SetText(state.name)
        else
            frame.nameText:SetText("")
        end
        frame.nameText:SetTextColor(nameC[1], nameC[2], nameC[3], 1)
        frame.nameText:Show()

        UpdateNameTextWidth(frame)
    else
        frame.nameText:Hide()
        frame.levelText:Hide()
    end

    if cfg.showPercent and state.hpPct ~= nil then
        local okPct = pcall(frame.hpPctText.SetFormattedText, frame.hpPctText, "%.0f%%", state.hpPct)
        if not okPct then
            frame.hpPctText:SetText("")
        end
        frame.hpPctText:Show()
    else
        frame.hpPctText:SetText("")
        frame.hpPctText:Hide()
    end

    if cfg.showValue and state.hp ~= nil then
        local okVal = false
        if state.maxHp ~= nil then
            okVal = pcall(frame.hpValText.SetFormattedText, frame.hpValText, "%s %s", state.hp, state.maxHp)
        end
        if not okVal then
            frame.hpValText:SetText(state.hp)
        end
        frame.hpValText:Show()
    else
        frame.hpValText:SetText("")
        frame.hpValText:Hide()
    end

    if cfg.showPower and cfg.showPercent and state.powerPct ~= nil then
        local okPwPct = pcall(frame.pwPctText.SetFormattedText, frame.pwPctText, "%.0f%%", state.powerPct)
        if not okPwPct then
            frame.pwPctText:SetText("")
        end
        frame.pwPctText:Show()
    else
        frame.pwPctText:SetText("")
        frame.pwPctText:Hide()
    end

    if cfg.showPower and cfg.showValue and state.power ~= nil then
        local okPwVal = false
        if state.maxPower ~= nil then
            okPwVal = pcall(frame.pwValText.SetFormattedText, frame.pwValText, "%s %s", state.power, state.maxPower)
        end
        if not okPwVal then
            frame.pwValText:SetText(state.power)
        end
        frame.pwValText:Show()
    else
        frame.pwValText:SetText("")
        frame.pwValText:Hide()
    end

    UpdatePortraitVisual(frame, cfg, state, isEditMode)
    RenderUnitAuras(frame, cfg, state, isEditMode)
end

function UnitFrameWidget.Destroy(frame)
    activePortraitFrames[frame] = nil
    DetachNativeTargetAuras(frame)
    DetachNativePlayerAuras(frame)
    frame.totDriver:Hide()
    frame.auraContainer:Hide()

    local model = frame.portraitModel
    if model then
        model._refreshGen = (model._refreshGen or 0) + 1
        model._lastKey = nil
        model._initialized = false
        model._usingFallback2D = false
        model._targetUnit = nil
        pcall(model.ClearModel, model)
    end

    if frame.cfg and frame.cfg.unit then
        SyncBlizzardFrameVisibility(frame.cfg.unit, false, false)
    end
    if not InCombatLockdown() then
        if UnregisterUnitWatch then
            pcall(UnregisterUnitWatch, frame)
        end
        frame:Hide()
    end
end

NS.RegisterWidget("unitframe", UnitFrameWidget)
