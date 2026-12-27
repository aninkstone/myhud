local _, NS = ...

local CastBarWidget = {}

local blizzCastHidden = {}
local blizzCastHooked = {}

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

local function CreateFlatSheen(statusBar)
    local sheen = statusBar:CreateTexture(nil, "ARTWORK", nil, 2)
    sheen:SetAllPoints(statusBar)
    sheen:SetColorTexture(1, 1, 1, 1)
    sheen:SetBlendMode("ADD")

    local ok = false
    if CreateColor and sheen.SetGradient then
        local cTop = CreateColor(1, 1, 1, 0.22)
        local cBot = CreateColor(1, 1, 1, 0.0)
        ok = pcall(sheen.SetGradient, sheen, "VERTICAL", cBot, cTop)
    end

    if not ok then
        sheen:SetColorTexture(1, 1, 1, 0.08)
    end

    sheen:Hide()
    return sheen
end

local function GetBlizzardCastFrame(unit)
    if unit == "player" then
        return PlayerCastingBarFrame or CastingBarFrame
    end
    if unit == "target" then
        return TargetFrameSpellBar
    end
    return nil
end

local function SyncBlizzardCastVisibility(unit, shouldHide)
    local blizzFrame = GetBlizzardCastFrame(unit)
    if not blizzFrame then
        return
    end

    blizzCastHidden[unit] = shouldHide and true or false

    if not blizzCastHooked[unit] and hooksecurefunc then
        blizzCastHooked[unit] = true
        hooksecurefunc(blizzFrame, "Show", function(self)
            if blizzCastHidden[unit] then
                self:SetAlpha(0)
                if not InCombatLockdown() then
                    self:Hide()
                end
            end
        end)
        hooksecurefunc(blizzFrame, "SetAlpha", function(self, alpha)
            if blizzCastHidden[unit] and alpha and alpha > 0 then
                self:SetAlpha(0)
            end
        end)
    end

    if shouldHide then
        pcall(function()
            blizzFrame:SetAlpha(0)
            if not InCombatLockdown() then
                blizzFrame:Hide()
            end
        end)
    else
        pcall(function()
            blizzFrame:SetAlpha(1)
        end)
    end
end

local function FormatCastTimerText(remain, lagMS)
    if lagMS and lagMS > 0 then
        return string.format("%.1fs |cffff6666(%dms)|r", remain, math.floor(lagMS + 0.5))
    end
    return string.format("%.1fs", remain)
end

local function LayoutCastBar(frame, cfg)
    local w = math.max(100, tonumber(cfg.width) or 240)
    local h = math.max(12, tonumber(cfg.height) or 18)
    local showIcon = (cfg.showIcon ~= false)
    local texKey = cfg.barTexture or "flat_grad"
    local barTex = NS.Compat.GetBarTexture(texKey)
    local bgAlpha = math.max(0, math.min(100, tonumber(cfg.bgAlpha) or 60)) / 100

    frame:SetSize(w, h)
    frame.bar:SetStatusBarTexture(barTex)
    frame._bgAlpha = bgAlpha

    if texKey == "flat_grad" then
        frame.sheen:Show()
    else
        frame.sheen:Hide()
    end

    frame.iconBox:ClearAllPoints()
    frame.barWrap:ClearAllPoints()

    if showIcon then
        frame.iconBox:SetSize(h, h)
        frame.iconBox:SetPoint("LEFT", frame, "LEFT", 0, 0)
        frame.iconBox:Show()

        frame.barWrap:SetPoint("TOPLEFT", frame.iconBox, "TOPRIGHT", 2, 0)
        frame.barWrap:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    else
        frame.iconBox:Hide()
        frame.barWrap:SetAllPoints(frame)
    end

    local fontSize = math.max(9, math.min(13, math.floor(h * 0.60)))
    ApplyOutlinedFont(frame.spellText, fontSize)
    ApplyOutlinedFont(frame.timeText, fontSize)
    frame.spark:SetSize(3, h)

    local barW = showIcon and math.max(20, w - h - 2) or w
    local reserveTimerW = 0
    if cfg.showTimer ~= false then
        if (cfg.unit or "player") == "player" then
            reserveTimerW = 86
        else
            reserveTimerW = 42
        end
    end
    local spellMaxW = math.max(30, barW - reserveTimerW - 10)
    frame.spellText:SetWidth(spellMaxW)
    frame.spellText:SetHeight(fontSize + 4)
end

local function ApplyBarColors(frame, isHostile, isChannel, notInterruptible, bgAlpha)
    local r, g, b
    local bdR, bdG, bdB = 0, 0, 0

    if notInterruptible then
        -- 不可打断：低饱和灰钢色
        r, g, b = 0.50, 0.52, 0.56
        bdR, bdG, bdB = 0.25, 0.25, 0.28
    elseif isHostile then
        -- 敌方可打断：醒目亮橙金 + 高亮外框
        r, g, b = 1.00, 0.68, 0.14
        bdR, bdG, bdB = 1.00, 0.85, 0.25
    elseif isChannel then
        -- 自身引导：清亮冰蓝
        r, g, b = 0.28, 0.68, 0.96
    else
        -- 自身普通读条：暖金色
        r, g, b = 0.92, 0.72, 0.24
    end

    frame.bar:SetStatusBarColor(r, g, b)
    frame.barBg:SetColorTexture(r * 0.22, g * 0.22, b * 0.22, bgAlpha or 0.6)
    frame.barBorder:SetColorTexture(bdR, bdG, bdB, 1)
    frame.iconBorder:SetColorTexture(bdR, bdG, bdB, 1)
end

local function UpdateSparkPosition(frame, ratio)
    local barW = frame.bar:GetWidth()
    if not barW or barW <= 0 then
        return
    end
    local clamped = math.max(0, math.min(1, ratio))
    frame.spark:ClearAllPoints()
    frame.spark:SetPoint("CENTER", frame.bar, "LEFT", barW * clamped, 0)
    frame.spark:Show()
end

function CastBarWidget.Create(parent, cfg)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(cfg.width or 240, cfg.height or 18)

    local iconBox = CreateFrame("Frame", nil, frame)
    local iconBorder = NS.Compat.CreateBorder(iconBox, 0, 0, 0, 1)
    local iconTex = iconBox:CreateTexture(nil, "ARTWORK")
    iconTex:SetAllPoints(iconBox)
    iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    frame.iconBox = iconBox
    frame.iconBorder = iconBorder
    frame.iconTex = iconTex

    local barWrap = CreateFrame("Frame", nil, frame)
    local barBorder = NS.Compat.CreateBorder(barWrap, 0, 0, 0, 1)
    frame.barWrap = barWrap
    frame.barBorder = barBorder

    local bar = CreateFrame("StatusBar", nil, barWrap)
    bar:SetAllPoints(barWrap)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    frame.bar = bar

    local barBg = bar:CreateTexture(nil, "BACKGROUND")
    barBg:SetAllPoints(bar)
    barBg:SetColorTexture(0.08, 0.08, 0.09, 0.6)
    frame.barBg = barBg

    frame.sheen = CreateFlatSheen(bar)

    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetColorTexture(1, 1, 1, 0.85)
    spark:SetBlendMode("ADD")
    spark:Hide()
    frame.spark = spark

    local textLayer = CreateFrame("Frame", nil, barWrap)
    textLayer:SetAllPoints(barWrap)
    textLayer:SetFrameLevel(barWrap:GetFrameLevel() + 4)

    local timeText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timeText:SetPoint("RIGHT", textLayer, "RIGHT", -5, 0)
    timeText:SetJustifyH("RIGHT")
    timeText:SetWordWrap(false)
    frame.timeText = timeText

    local spellText = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    spellText:SetPoint("LEFT", textLayer, "LEFT", 5, 0)
    spellText:SetJustifyH("LEFT")
    spellText:SetWordWrap(false)
    if spellText.SetNonSpaceWrap then
        spellText:SetNonSpaceWrap(false)
    end
    frame.spellText = spellText

    local editTitle = textLayer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    editTitle:SetPoint("BOTTOM", frame, "TOP", 0, 4)
    editTitle:Hide()
    frame.editTitle = editTitle

    local driver = CreateFrame("Frame", nil, frame)
    driver:Hide()
    driver:SetScript("OnUpdate", function(self)
        local startT = frame._startTime
        local endT = frame._endTime
        local dur = frame._duration
        if not startT or not endT or not dur or dur <= 0 then
            self:Hide()
            return
        end

        local now = GetTime()
        local remain = endT - now
        if remain <= 0 then
            self:Hide()
            frame._startTime = nil
            frame._endTime = nil
            frame._duration = nil
            frame._lagMS = 0
            if not frame._isEditMode then
                frame:Hide()
            end
            return
        end

        local ratio = frame._isChannel and (remain / dur) or ((now - startT) / dur)
        ratio = math.max(0, math.min(1, ratio))
        frame.bar:SetValue(ratio)
        UpdateSparkPosition(frame, ratio)

        if frame.cfg and frame.cfg.showTimer ~= false then
            frame.timeText:SetText(FormatCastTimerText(remain, frame._lagMS))
            frame.timeText:Show()
        else
            frame.timeText:Hide()
        end
    end)
    frame.driver = driver

    return frame
end

function CastBarWidget.Reset(frame, cfg)
    frame.driver:Hide()
    frame._startTime = nil
    frame._endTime = nil
    frame._duration = nil
    frame._lagMS = 0
    frame._isEditMode = false
    frame.spark:Hide()
    if frame.safeZone then
        frame.safeZone:Hide()
    end
    frame.editTitle:Hide()
    frame.bar:SetValue(0)
    frame.spellText:SetText("")
    frame.timeText:SetText("")
    LayoutCastBar(frame, cfg)
end


local function EnsureSafeZone(frame)
    if frame.safeZone then
        return frame.safeZone
    end

    local sz = frame.bar:CreateTexture(nil, "ARTWORK", nil, 3)
    sz:SetColorTexture(0.85, 0.16, 0.16, 0.62)
    sz:Hide()
    frame.safeZone = sz
    return sz
end

local function UpdateSafeZone(frame, cfg, unit, duration, isChannel, isPreview)
    local sz = EnsureSafeZone(frame)
    frame._lagMS = 0

    if unit ~= "player" then
        sz:Hide()
        return 0
    end

    local barW = frame.bar:GetWidth()
    if not barW or barW <= 1 then
        local totalW = math.max(100, tonumber(cfg.width) or 240)
        local h = math.max(12, tonumber(cfg.height) or 18)
        if cfg.showIcon ~= false then
            barW = math.max(20, totalW - h - 2)
        else
            barW = totalW
        end
    end

    local ratio = 0
    local lagMS = 0
    if isPreview then
        ratio = 0.12
        lagMS = 42
    elseif duration and duration > 0 and GetNetStats then
        local _, _, latencyHome, latencyWorld = GetNetStats()
        lagMS = latencyWorld
        if not lagMS or lagMS <= 0 then
            lagMS = latencyHome or 0
        end
        if lagMS > 0 then
            ratio = (lagMS / 1000) / duration
        end
    end

    frame._lagMS = lagMS

    if ratio <= 0 then
        sz:Hide()
        return lagMS
    end

    if ratio > 0.5 then
        ratio = 0.5
    end

    local szW = barW * ratio
    if szW < 1 then
        sz:Hide()
        return lagMS
    end

    sz:ClearAllPoints()
    if isChannel then
        sz:SetPoint("TOPLEFT", frame.bar, "TOPLEFT", 0, 0)
        sz:SetPoint("BOTTOMLEFT", frame.bar, "BOTTOMLEFT", 0, 0)
    else
        sz:SetPoint("TOPRIGHT", frame.bar, "TOPRIGHT", 0, 0)
        sz:SetPoint("BOTTOMRIGHT", frame.bar, "BOTTOMRIGHT", 0, 0)
    end
    sz:SetWidth(szW)
    sz:Show()
    return lagMS
end

function CastBarWidget.ApplyState(frame, state, isEditMode)
    local cfg = frame.cfg
    local unit = cfg.unit or "player"
    frame._isEditMode = isEditMode and true or false

    LayoutCastBar(frame, cfg)
    SyncBlizzardCastVisibility(unit, cfg.hideBlizzard and true or false)

    if not state.active then
        frame.driver:Hide()
        if not isEditMode then
            UpdateSafeZone(frame, cfg, unit, nil, false, false)
            frame:Hide()
            return
        end

        frame:Show()
        frame.iconTex:SetTexture(unit == "target" and 135812 or 132355)
        ApplyBarColors(frame, unit == "target", false, false, frame._bgAlpha)
        frame.bar:SetMinMaxValues(0, 1)
        frame.bar:SetValue(0.65)
        UpdateSparkPosition(frame, 0.65)
        local lagMS = UpdateSafeZone(frame, cfg, unit, nil, false, true)

        if cfg.showSpellName ~= false then
            frame.spellText:SetText(unit == "target" and "火球术 (可打断高亮预览)" or "猛击 (施法预览)")
            frame.spellText:Show()
        else
            frame.spellText:Hide()
        end

        if cfg.showTimer ~= false then
            frame.timeText:SetText(FormatCastTimerText(1.4, lagMS))
            frame.timeText:Show()
        else
            frame.timeText:Hide()
        end
        return
    end

    frame:Show()
    if state.icon ~= nil then
        frame.iconTex:SetTexture(state.icon)
    else
        frame.iconTex:SetTexture(134400)
    end
    ApplyBarColors(frame, state.isHostile, state.isChannel, state.notInterruptible, frame._bgAlpha)

    if cfg.showSpellName ~= false then
        if state.spellName ~= nil then
            if state.notInterruptible then
                local okFmt = pcall(frame.spellText.SetFormattedText, frame.spellText, "[锁] %s", state.spellName)
                if not okFmt then
                    frame.spellText:SetText(state.spellName)
                end
            else
                frame.spellText:SetText(state.spellName)
            end
        else
            frame.spellText:SetText("")
        end
        frame.spellText:Show()
    else
        frame.spellText:Hide()
    end

    if state.startTime and state.endTime and state.duration then
        frame._startTime = state.startTime
        frame._endTime = state.endTime
        frame._duration = state.duration
        frame._isChannel = state.isChannel and true or false

        local now = GetTime()
        local remain = math.max(0, state.endTime - now)
        local ratio = frame._isChannel and (remain / state.duration) or ((now - state.startTime) / state.duration)
        ratio = math.max(0, math.min(1, ratio))

        frame.bar:SetMinMaxValues(0, 1)
        frame.bar:SetValue(ratio)
        UpdateSparkPosition(frame, ratio)
        local lagMS = UpdateSafeZone(frame, cfg, unit, state.duration, frame._isChannel, false)

        if cfg.showTimer ~= false then
            frame.timeText:SetText(FormatCastTimerText(remain, lagMS))
            frame.timeText:Show()
        else
            frame.timeText:Hide()
        end

        frame.driver:Show()
    elseif state.durationObj and frame.bar.SetTimerDuration then
        frame.driver:Hide()
        frame._startTime = nil
        frame._endTime = nil
        frame._duration = nil
        frame.spark:Hide()
        frame.timeText:Hide()
        UpdateSafeZone(frame, cfg, unit, nil, false, false)

        local applied = false
        if Enum and Enum.StatusBarInterpolation and Enum.StatusBarTimerDirection then
            local dir = state.isChannel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime
            applied = pcall(frame.bar.SetTimerDuration, frame.bar, state.durationObj, Enum.StatusBarInterpolation.Immediate, dir)
        end
        if not applied then
            pcall(frame.bar.SetTimerDuration, frame.bar, state.durationObj)
        end
    else
        frame.driver:Hide()
        frame._startTime = nil
        frame._endTime = nil
        frame._duration = nil
        frame.bar:SetMinMaxValues(0, 1)
        frame.bar:SetValue(1)
        frame.spark:Hide()
        frame.timeText:Hide()
        UpdateSafeZone(frame, cfg, unit, nil, false, false)
    end
end

function CastBarWidget.Destroy(frame)
    frame.driver:Hide()
    frame._lagMS = 0
    if frame.safeZone then
        frame.safeZone:Hide()
    end
    if frame.cfg and frame.cfg.unit then
        SyncBlizzardCastVisibility(frame.cfg.unit, false)
    end
    frame:Hide()
end

NS.RegisterWidget("castbar", CastBarWidget)
