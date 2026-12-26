local _, NS = ...

local UnitFrameWidget = {}

local blizzHiddenState = {}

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

local function SyncBlizzardFrameVisibility(unit, shouldHide)
    if InCombatLockdown() then
        return
    end

    local blizzFrame = nil
    if unit == "player" then
        blizzFrame = PlayerFrame
    elseif unit == "target" then
        blizzFrame = TargetFrame
    end

    if not blizzFrame then
        return
    end

    if shouldHide and not blizzHiddenState[unit] then
        blizzHiddenState[unit] = true
        pcall(function()
            blizzFrame:SetAlpha(0)
            blizzFrame:EnableMouse(false)
        end)
    elseif (not shouldHide) and blizzHiddenState[unit] then
        blizzHiddenState[unit] = false
        pcall(function()
            blizzFrame:SetAlpha(1)
            blizzFrame:EnableMouse(true)
        end)
    end
end

local function CreateEditHighlightBorder(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", -2, 2)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 2, -2)
    f:SetFrameLevel(parent:GetFrameLevel() + 8)

    local edges = {}
    local top = f:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    top:SetHeight(2)
    edges[1] = top

    local bottom = f:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(2)
    edges[2] = bottom

    local left = f:CreateTexture(nil, "OVERLAY")
    left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    left:SetWidth(2)
    edges[3] = left

    local right = f:CreateTexture(nil, "OVERLAY")
    right:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(2)
    edges[4] = right

    for i = 1, 4 do
        edges[i]:SetColorTexture(0.95, 0.78, 0.22, 0.9)
    end

    f:Hide()
    return f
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

    local barTex = NS.Compat.GetBarTexture(cfg.barTexture or "flat")
    local bgAlpha = math.max(0, math.min(100, tonumber(cfg.bgAlpha) or 55)) / 100

    frame.hpBar:SetStatusBarTexture(barTex)
    frame.pwBar:SetStatusBarTexture(barTex)
    frame.hpBg:SetColorTexture(0.06, 0.06, 0.07, bgAlpha)
    frame.pwBg:SetColorTexture(0.05, 0.04, 0.04, bgAlpha)
    frame.portraitBg:SetColorTexture(0.05, 0.05, 0.06, math.max(0.55, bgAlpha))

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
end

local function Apply3DModelUnit(model, targetUnit)
    if not model or not model:IsShown() or not targetUnit or not UnitExists(targetUnit) then
        return
    end

    pcall(function()
        model:ClearModel()
        model:SetUnit(targetUnit)
        if model.SetPortraitZoom then
            model:SetPortraitZoom(1)
        end
        if model.SetFacing then
            model:SetFacing(0)
        end
    end)
end

local function UpdatePortraitVisual(frame, cfg, state, isEditMode)
    local mode = cfg.portraitMode or "none"
    local unit = cfg.unit or "player"

    if mode == "none" then
        frame.portraitTex:Hide()
        frame.portraitModel:Hide()
        return
    end

    if mode == "class" then
        frame.portraitModel:Hide()
        frame.portraitTex:Show()

        local classFile = state.classFile
        if not classFile and isEditMode then
            _, classFile = UnitClass("player")
        end

        if classFile and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile] then
            local l, r, t, b = unpack(CLASS_ICON_TCOORDS[classFile])
            -- 向内裁切掉暴雪职业图标自带的银色斜角外框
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
        frame.portraitTex:Hide()
        local model = frame.portraitModel
        local targetUnit = UnitExists(unit) and unit or (isEditMode and "player" or nil)
        model._targetUnit = targetUnit
        model:Show()

        if targetUnit then
            local guid = UnitGUID(targetUnit) or targetUnit
            if model._lastGuid ~= guid or not model._initialized then
                model._lastGuid = guid
                model._initialized = true
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        Apply3DModelUnit(model, model._targetUnit)
                    end)
                else
                    Apply3DModelUnit(model, targetUnit)
                end
            end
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

    -- 头像容器（独立纯黑 1px 边框）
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
    pModel:SetScript("OnShow", function(self)
        if self._targetUnit then
            if C_Timer and C_Timer.After then
                C_Timer.After(0, function()
                    Apply3DModelUnit(self, self._targetUnit)
                end)
            else
                Apply3DModelUnit(self, self._targetUnit)
            end
        end
    end)
    pModel:SetScript("OnModelLoaded", function(self)
        pcall(function()
            if self.SetPortraitZoom then
                self:SetPortraitZoom(1)
            end
            if self.SetFacing then
                self:SetFacing(0)
            end
        end)
    end)
    pModel:Hide()

    portraitBox:Hide()
    frame.portraitBox = portraitBox
    frame.portraitTex = pTex
    frame.portraitModel = pModel

    -- 血量与能量条容器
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

    local pwBar = CreateFrame("StatusBar", nil, barArea)
    pwBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    pwBar:SetMinMaxValues(0, 1)
    pwBar:SetValue(0)
    local pwBg = pwBar:CreateTexture(nil, "BACKGROUND")
    pwBg:SetAllPoints(pwBar)
    pwBg:SetColorTexture(0.05, 0.04, 0.04, 0.55)
    frame.pwBar = pwBar
    frame.pwBg = pwBg

    local midDivider = barArea:CreateTexture(nil, "BORDER")
    midDivider:SetHeight(1)
    midDivider:SetColorTexture(0, 0, 0, 0.95)
    frame.midDivider = midDivider

    -- 文字覆盖层
    local overlayLayer = CreateFrame("Frame", nil, barArea)
    overlayLayer:SetAllPoints(barArea)
    overlayLayer:SetFrameLevel(barArea:GetFrameLevel() + 5)

    local levelText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    levelText:SetPoint("RIGHT", hpBar, "TOPRIGHT", -3, 1)
    levelText:SetJustifyH("RIGHT")
    levelText:SetWordWrap(false)
    frame.levelText = levelText

    -- 显式绑定左右锚点并禁止换行，防止中文长名被截断
    local nameText = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameText:SetPoint("LEFT", hpBar, "TOPLEFT", 4, 1)
    nameText:SetPoint("RIGHT", levelText, "LEFT", -6, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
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

    -- 仅绘制外围金框作为编辑提示，不叠加黄色蒙版干扰血条真实颜色
    frame.editOverlay = CreateEditHighlightBorder(frame)

    local editTitle = overlayLayer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    editTitle:SetPoint("BOTTOM", frame, "TOP", 0, 9)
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
    frame.totDriver:Hide()
    frame.portraitModel._lastGuid = nil
    frame.portraitModel._initialized = false
    frame.portraitModel._targetUnit = nil
    frame._isEditMode = false

    if not InCombatLockdown() then
        if UnregisterUnitWatch then
            pcall(UnregisterUnitWatch, frame)
        end
        frame:SetAttribute("unit", cfg.unit or "player")
    end

    frame.editOverlay:Hide()
    frame.editTitle:Hide()
end

function UnitFrameWidget.ApplyState(frame, state, isEditMode)
    local cfg = frame.cfg
    local unit = cfg.unit or "player"
    frame._isEditMode = isEditMode and true or false

    LayoutUnitFrame(frame, cfg)
    SyncBlizzardFrameVisibility(unit, cfg.hideBlizzard and true or false)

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
            return
        end
        local c = { 0.78, 0.61, 0.43 }
        frame.hpBar:SetStatusBarColor(c[1], c[2], c[3])
        frame.hpBar:SetMinMaxValues(0, 100)
        frame.hpBar:SetValue(100)
        frame.pwBar:SetStatusBarColor(0.85, 0.25, 0.18)
        frame.pwBar:SetMinMaxValues(0, 100)
        frame.pwBar:SetValue(35)

        if cfg.showNameLevel then
            frame.nameText:SetText(cfg.name or unit)
            frame.nameText:SetTextColor(c[1], c[2], c[3], 1)
            frame.levelText:SetText("60")
            frame.levelText:SetTextColor(c[1], c[2], c[3], 1)
            frame.nameText:Show()
            frame.levelText:Show()
        else
            frame.nameText:Hide()
            frame.levelText:Hide()
        end

        frame.hpPctText:SetText(cfg.showPercent and "100%" or "")
        frame.hpValText:SetText(cfg.showValue and "3250 3250" or "")
        frame.pwPctText:SetText((cfg.showPower and cfg.showPercent) and "35%" or "")
        frame.pwValText:SetText((cfg.showPower and cfg.showValue) and "35 100" or "")
        UpdatePortraitVisual(frame, cfg, state, true)
        return
    end

    local hpC = state.hpColor or { 0.78, 0.61, 0.43 }
    local nameC = state.nameColor or hpC
    local pwC = state.powerColor or { 0.85, 0.25, 0.18 }

    frame.hpBar:SetStatusBarColor(hpC[1], hpC[2], hpC[3])
    if state.maxHp ~= nil then
        frame.hpBar:SetMinMaxValues(0, state.maxHp)
    end
    if state.hp ~= nil then
        frame.hpBar:SetValue(state.hp)
    end

    if cfg.showPower then
        frame.pwBar:SetStatusBarColor(pwC[1], pwC[2], pwC[3])
        if state.maxPower ~= nil then
            frame.pwBar:SetMinMaxValues(0, state.maxPower)
        end
        if state.power ~= nil then
            frame.pwBar:SetValue(state.power)
        end
    end

    if cfg.showNameLevel then
        frame.nameText:SetText(state.name or "")
        frame.nameText:SetTextColor(nameC[1], nameC[2], nameC[3], 1)
        frame.levelText:SetText(state.level or "")
        frame.levelText:SetTextColor(nameC[1], nameC[2], nameC[3], 1)
        frame.nameText:Show()
        frame.levelText:Show()
    else
        frame.nameText:Hide()
        frame.levelText:Hide()
    end

    -- 使用 C++ 原生 SetFormattedText，完美兼容机密数值与普通数值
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
end

function UnitFrameWidget.Destroy(frame)
    frame.totDriver:Hide()
    if not InCombatLockdown() then
        if UnregisterUnitWatch then
            pcall(UnregisterUnitWatch, frame)
        end
        frame:Hide()
    end
end

NS.RegisterWidget("unitframe", UnitFrameWidget)
