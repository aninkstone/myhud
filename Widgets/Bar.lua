local _, NS = ...

local BarWidget = {}

local function ClampSegments(val)
    local n = math.floor(tonumber(val) or 5)
    if n < 2 then
        return 2
    end
    if n > 15 then
        return 15
    end
    return n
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

local function UpdateBarIconAndText(bar, cfg, state, orientation, width, height)
    local iconPos = cfg.iconPosition or "none"
    local isVertical = (orientation == "VERTICAL")

    if iconPos == "start" or iconPos == "end" then
        local iconSize = isVertical and math.max(18, math.min(34, width)) or math.max(16, math.min(34, height))
        bar.iconBox:SetSize(iconSize, iconSize)
        bar.iconTex:SetTexture(state.icon or 134400)
        bar.iconBox:ClearAllPoints()

        if isVertical then
            if iconPos == "start" then
                bar.iconBox:SetPoint("TOP", bar, "BOTTOM", 0, -3)
            else
                bar.iconBox:SetPoint("BOTTOM", bar, "TOP", 0, 3)
            end
        else
            if iconPos == "start" then
                bar.iconBox:SetPoint("RIGHT", bar, "LEFT", -3, 0)
            else
                bar.iconBox:SetPoint("LEFT", bar, "RIGHT", 3, 0)
            end
        end
        bar.iconBox:Show()
    else
        bar.iconBox:Hide()
    end

    bar.valueText:ClearAllPoints()
    if isVertical and width < 48 then
        if iconPos == "start" then
            bar.valueText:SetPoint("TOP", bar.iconBox, "BOTTOM", 0, -3)
        else
            bar.valueText:SetPoint("TOP", bar, "BOTTOM", 0, -4)
        end
    else
        bar.valueText:SetPoint("CENTER", bar.textLayer, "CENTER", 0, 0)
    end

    bar.editTitle:ClearAllPoints()
    if isVertical and iconPos == "end" then
        bar.editTitle:SetPoint("BOTTOM", bar.iconBox, "TOP", 0, 4)
    else
        bar.editTitle:SetPoint("BOTTOM", bar, "TOP", 0, 3)
    end
end

local function EnsureSegmentBars(bar, count, orientation, width, height, gap, barTex, showSheen, bgAlpha, color)
    local container = bar.segContainer
    container:SetAllPoints(bar)

    for i = 1, #bar.segBars do
        bar.segBars[i]:Hide()
    end

    local isVertical = (orientation == "VERTICAL")
    local totalGap = (count - 1) * gap
    local segW = isVertical and width or math.max(2, (width - totalGap) / count)
    local segH = isVertical and math.max(2, (height - totalGap) / count) or height
    local r = color and color[1] or 0.95
    local g = color and color[2] or 0.76
    local b = color and color[3] or 0.22

    for i = 1, count do
        local sb = bar.segBars[i]
        if not sb then
            sb = CreateFrame("StatusBar", nil, container)
            sb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            sb:SetMinMaxValues(0, 1)
            NS.Compat.CreateBorder(sb, 0, 0, 0, 0.95)

            local sbg = sb:CreateTexture(nil, "BACKGROUND")
            sbg:SetAllPoints(sb)
            sbg:SetColorTexture(0.09, 0.09, 0.10, 0.65)
            sb.sbg = sbg
            sb.sheen = CreateFlatSheen(sb)

            bar.segBars[i] = sb
        end

        sb:SetStatusBarTexture(barTex)
        sb.sbg:SetColorTexture(r * 0.24, g * 0.24, b * 0.24, bgAlpha)
        if showSheen then
            sb.sheen:Show()
        else
            sb.sheen:Hide()
        end

        sb:SetOrientation(orientation)
        sb:SetSize(segW, segH)
        sb:ClearAllPoints()
        if isVertical then
            sb:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 0, (i - 1) * (segH + gap))
        else
            sb:SetPoint("TOPLEFT", container, "TOPLEFT", (i - 1) * (segW + gap), 0)
        end
        sb:Show()
    end
end

local function EnsureResourceDividers(bar, count, orientation, width, height)
    for i = 1, #bar.dividers do
        bar.dividers[i]:Hide()
    end

    if count <= 1 then
        return
    end

    local isVertical = (orientation == "VERTICAL")
    local step = isVertical and (height / count) or (width / count)

    for i = 1, count - 1 do
        local line = bar.dividers[i]
        if not line then
            line = bar.divLayer:CreateTexture(nil, "OVERLAY")
            line:SetColorTexture(0, 0, 0, 0.95)
            bar.dividers[i] = line
        end

        line:ClearAllPoints()
        if isVertical then
            line:SetSize(width, 2)
            line:SetPoint("BOTTOM", bar.divLayer, "BOTTOM", 0, i * step - 1)
        else
            line:SetSize(2, height)
            line:SetPoint("LEFT", bar.divLayer, "LEFT", i * step - 1, 0)
        end
        line:Show()
    end
end

local function UpdateAuraVisual(bar, remain, duration, stacks, mode, isSegmented, segments, color, showText, bgAlpha)
    local r = color and color[1] or 0.95
    local g = color and color[2] or 0.76
    local b = color and color[3] or 0.22

    local ratio = 1
    if duration and duration > 0 and remain then
        ratio = math.max(0, math.min(1, remain / duration))
    end

    if isSegmented then
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar.bg:Hide()
        bar.divLayer:Hide()
        bar.segContainer:Show()

        for i = 1, segments do
            local sb = bar.segBars[i]
            if sb then
                sb:SetStatusBarColor(r, g, b)
                if mode == "stacks" then
                    sb:SetValue((i <= stacks) and 1 or 0)
                elseif mode == "duration" then
                    local segVal = math.max(0, math.min(1, ratio * segments - (i - 1)))
                    sb:SetValue(segVal)
                else
                    if i < stacks then
                        sb:SetValue(1)
                    elseif i == stacks then
                        sb:SetValue(ratio)
                    else
                        sb:SetValue(0)
                    end
                end
            end
        end
    else
        bar.segContainer:Hide()
        bar.divLayer:Hide()
        bar.bg:Show()
        bar.bg:SetColorTexture(r * 0.24, g * 0.24, b * 0.24, bgAlpha or 0.6)
        bar:SetStatusBarColor(r, g, b)
        if mode == "stacks" then
            bar:SetMinMaxValues(0, math.max(1, segments))
            bar:SetValue(math.min(stacks, segments))
        else
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(ratio)
        end
    end

    if showText then
        if mode == "stacks" then
            bar.valueText:SetText(tostring(stacks))
        elseif mode == "duration" then
            if remain and duration and duration > 0 then
                bar.valueText:SetText(string.format("%.1fs", remain))
            else
                bar.valueText:SetText("")
            end
        else
            if remain and duration and duration > 0 then
                bar.valueText:SetText(string.format("%.1fs (%d)", remain, stacks))
            else
                bar.valueText:SetText(tostring(stacks))
            end
        end
        bar.valueText:Show()
    else
        bar.valueText:Hide()
    end
end

function BarWidget.Create(parent, cfg)
    local Compat = NS.Compat
    local width = cfg.width or 240
    local height = cfg.height or 12
    local orientation = cfg.orientation or "HORIZONTAL"

    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height)
    bar:SetOrientation(orientation)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar.borderBg = Compat.CreateBorder(bar, 0, 0, 0, 0.9)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0.1, 0.1, 0.1, 0.6)
    bar.bg = bg
    bar.sheen = CreateFlatSheen(bar)

    local iconBox = CreateFrame("Frame", nil, bar)
    iconBox:SetSize(18, 18)
    Compat.CreateBorder(iconBox, 0, 0, 0, 0.95)
    local iconTex = iconBox:CreateTexture(nil, "ARTWORK")
    iconTex:SetAllPoints(iconBox)
    iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconBox:Hide()
    bar.iconBox = iconBox
    bar.iconTex = iconTex

    local segContainer = CreateFrame("Frame", nil, bar)
    segContainer:SetAllPoints(bar)
    segContainer:SetFrameLevel(bar:GetFrameLevel() + 2)
    segContainer:Hide()
    bar.segContainer = segContainer
    bar.segBars = {}

    local divLayer = CreateFrame("Frame", nil, bar)
    divLayer:SetAllPoints(bar)
    divLayer:SetFrameLevel(bar:GetFrameLevel() + 3)
    divLayer:Hide()
    bar.divLayer = divLayer
    bar.dividers = {}

    local textLayer = CreateFrame("Frame", nil, bar)
    textLayer:SetAllPoints(bar)
    textLayer:SetFrameLevel(bar:GetFrameLevel() + 5)
    bar.textLayer = textLayer

    local text = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", textLayer, "CENTER", 0, 0)
    bar.valueText = text

    local editOverlay = textLayer:CreateTexture(nil, "BACKGROUND")
    editOverlay:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
    editOverlay:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -3)
    editOverlay:SetColorTexture(0.82, 0.62, 0.16, 0.25)
    editOverlay:Hide()
    bar.editOverlay = editOverlay

    local editTitle = textLayer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    editTitle:SetPoint("BOTTOM", bar, "TOP", 0, 3)
    editTitle:Hide()
    bar.editTitle = editTitle

    local timerDriver = CreateFrame("Frame", nil, bar)
    timerDriver:Hide()
    timerDriver:SetScript("OnUpdate", function(self)
        local expTime = bar._expTime
        local dur = bar._duration
        if not expTime or not dur or dur <= 0 then
            self:Hide()
            return
        end

        local remain = expTime - GetTime()
        if remain <= 0 then
            self:Hide()
            bar._expTime = nil
            bar._duration = nil
            if NS.CombatAuraSim then
                NS.CombatAuraSim.Clear(bar)
            end
            if not bar._isEditMode then
                bar:Hide()
            end
            return
        end

        if bar._barMode == "stacks" then
            return
        end

        UpdateAuraVisual(
            bar,
            remain,
            dur,
            bar._stacks or 1,
            bar._barMode or "duration_stacks",
            bar._isSegmented,
            bar._segments or 5,
            bar._color,
            bar.cfg and bar.cfg.showText,
            bar._bgAlpha or 0.6
        )
    end)
    bar.timerDriver = timerDriver

    return bar
end

function BarWidget.Reset(bar, cfg)
    bar.timerDriver:Hide()
    bar._expTime = nil
    bar._duration = nil
    bar._stacks = nil
    if NS.CombatAuraSim then
        NS.CombatAuraSim.Clear(bar)
    end
    bar._auraSim = nil
    bar._isEditMode = false

    bar:SetSize(cfg.width or 240, cfg.height or 12)
    bar:SetOrientation(cfg.orientation or "HORIZONTAL")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar.bg:Show()
    bar.borderBg:Show()
    bar.sheen:Hide()
    bar.iconBox:Hide()
    bar.segContainer:Hide()
    bar.divLayer:Hide()
    bar.valueText:SetText("")
    bar.valueText:Hide()
    bar.editOverlay:Hide()
    bar.editTitle:Hide()
end

function BarWidget.ApplyState(bar, state, isEditMode)
    local cfg = bar.cfg
    local width = cfg.width or 240
    local height = cfg.height or 12
    local orientation = cfg.orientation or "HORIZONTAL"
    local isSegmented = (cfg.barStyle == "segmented")
    local segments = ClampSegments(cfg.segments)
    local gap = tonumber(cfg.segmentGap) or 2
    local texKey = cfg.barTexture or "flat"
    local barTex = NS.Compat.GetBarTexture(texKey)
    local showSheen = (texKey == "flat_grad")
    local bgAlpha = math.max(0, math.min(100, tonumber(cfg.bgAlpha) or 60)) / 100

    bar._isEditMode = isEditMode and true or false
    bar._bgAlpha = bgAlpha
    bar:SetSize(width, height)
    bar:SetOrientation(orientation)
    bar:SetStatusBarTexture(barTex)
    UpdateBarIconAndText(bar, cfg, state, orientation, width, height)

    if state.active or isEditMode then
        bar:Show()
    else
        bar.timerDriver:Hide()
        bar:Hide()
        return
    end

    if state.isAuraBar then
        if isSegmented then
            bar.borderBg:Hide()
            bar.sheen:Hide()
            EnsureSegmentBars(bar, segments, orientation, width, height, gap, barTex, showSheen, bgAlpha, state.color)
        else
            bar.borderBg:Show()
            if showSheen then
                bar.sheen:Show()
            else
                bar.sheen:Hide()
            end
        end

        if not state.active and isEditMode then
            bar.timerDriver:Hide()
            local previewStacks = math.max(1, math.min(segments, math.ceil(segments * 0.75)))
            UpdateAuraVisual(bar, 4.2, 6.0, previewStacks, state.barMode or "duration_stacks", isSegmented, segments, state.color, cfg.showText, bgAlpha)
            return
        end

        bar._stacks = state.stacks or 1
        bar._barMode = state.barMode or "duration_stacks"
        bar._isSegmented = isSegmented
        bar._segments = segments
        bar._color = state.color

        if state.expirationTime and state.duration and state.duration > 0 then
            bar._expTime = state.expirationTime
            bar._duration = state.duration
            local remain = math.max(0, state.expirationTime - GetTime())
            UpdateAuraVisual(bar, remain, state.duration, bar._stacks, bar._barMode, isSegmented, segments, state.color, cfg.showText, bgAlpha)
            bar.timerDriver:Show()
        elseif state.durationObj and bar.SetTimerDuration then
            bar.timerDriver:Hide()
            bar._expTime = nil
            bar._duration = nil
            local c = state.color or { 0.95, 0.76, 0.22 }

            if isSegmented then
                bar:SetMinMaxValues(0, 1)
                bar:SetValue(0)
                bar.bg:Hide()
                bar.divLayer:Hide()
                bar.segContainer:Show()
                for i = 1, segments do
                    local sb = bar.segBars[i]
                    if sb then
                        sb:SetStatusBarColor(c[1], c[2], c[3])
                        if sb.SetTimerDuration then
                            pcall(sb.SetTimerDuration, sb, state.durationObj)
                        else
                            sb:SetValue(1)
                        end
                    end
                end
            else
                bar.segContainer:Hide()
                bar.divLayer:Hide()
                bar.bg:Show()
                bar.bg:SetColorTexture(c[1] * 0.24, c[2] * 0.24, c[3] * 0.24, bgAlpha)
                bar:SetStatusBarColor(c[1], c[2], c[3])
                pcall(bar.SetTimerDuration, bar, state.durationObj)
            end

            if cfg.showText and state.countText and state.countText ~= "" then
                bar.valueText:SetText(state.countText)
                bar.valueText:Show()
            else
                bar.valueText:Hide()
            end
        else
            bar.timerDriver:Hide()
            bar._expTime = nil
            bar._duration = nil
            UpdateAuraVisual(bar, nil, nil, bar._stacks, bar._barMode, isSegmented, segments, state.color, cfg.showText, bgAlpha)
        end
        return
    end

    bar.timerDriver:Hide()
    bar.segContainer:Hide()
    bar.bg:Show()
    bar.borderBg:Show()
    if showSheen then
        bar.sheen:Show()
    else
        bar.sheen:Hide()
    end

    if isSegmented then
        bar.divLayer:Show()
        EnsureResourceDividers(bar, segments, orientation, width, height)
    else
        bar.divLayer:Hide()
    end

    local c = state.color or { 0.85, 0.45, 0.2 }
    bar:SetStatusBarColor(c[1], c[2], c[3])
    bar.bg:SetColorTexture(c[1] * 0.28, c[2] * 0.28, c[3] * 0.28, bgAlpha)

    if state.maxValue then
        bar:SetMinMaxValues(0, state.maxValue)
    end

    if state.value then
        bar:SetValue(state.value)
        if cfg.showText then
            bar.valueText:SetText(state.value)
            bar.valueText:Show()
        else
            bar.valueText:Hide()
        end
    end
end

function BarWidget.Destroy(bar)
    bar.timerDriver:Hide()
    bar.iconBox:Hide()
    bar._expTime = nil
    bar._duration = nil
    if NS.CombatAuraSim then
        NS.CombatAuraSim.Clear(bar)
    end
    bar._auraSim = nil
    bar:Hide()
end

NS.RegisterWidget("bar", BarWidget)
