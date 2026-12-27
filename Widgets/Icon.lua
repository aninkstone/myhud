local _, NS = ...

local IconWidget = {}

function IconWidget.Create(parent, cfg)
    local Compat = NS.Compat
    local size = cfg.size or 40

    local outerFrame = CreateFrame("Frame", nil, parent)
    outerFrame:SetSize(size, size)

    local cdFrame = CreateFrame("Frame", nil, outerFrame)
    cdFrame:SetAllPoints(outerFrame)

    local innerFrame = CreateFrame("Frame", nil, cdFrame)
    innerFrame:SetSize(size, size)
    innerFrame:SetPoint("CENTER", cdFrame, "CENTER", 0, 0)
    Compat.CreateBorder(innerFrame, 0, 0, 0, 0.9)

    local icon = innerFrame:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(innerFrame)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    innerFrame.icon = icon

    local cd = CreateFrame("Cooldown", nil, innerFrame, "CooldownFrameTemplate")
    cd:SetAllPoints(innerFrame)
    cd:SetDrawEdge(false)
    cd:SetScript("OnCooldownDone", function()
        outerFrame._localCDExpTime = nil
        if outerFrame.cfg and NS.Engine and NS.Engine.EvaluateFrame then
            NS.Engine.EvaluateFrame(outerFrame)
        end
    end)
    innerFrame.cooldown = cd

    local countText = innerFrame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    countText:SetPoint("BOTTOMRIGHT", innerFrame, "BOTTOMRIGHT", -2, 2)
    countText:SetJustifyH("RIGHT")
    countText:Hide()
    innerFrame.countText = countText

    local label = innerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("TOP", innerFrame, "BOTTOM", 0, -2)
    label:SetText(cfg.label or "")
    innerFrame.label = label

    local glowHolder = CreateFrame("Frame", nil, innerFrame)
    glowHolder:SetAllPoints(innerFrame)
    glowHolder:SetFrameLevel(innerFrame:GetFrameLevel() + 2)
    Compat.AttachGlowSuite(glowHolder)
    innerFrame.glowHolder = glowHolder

    Compat.AttachMotionSuite(innerFrame)

    outerFrame.cdFrame = cdFrame
    outerFrame.inner = innerFrame
    outerFrame._wasHighlighted = false
    return outerFrame
end

function IconWidget.Reset(outerFrame, cfg)
    local size = cfg.size or 40
    local cdFrame = outerFrame.cdFrame
    local inner = outerFrame.inner

    outerFrame:SetSize(size, size)
    outerFrame:SetAlpha(1)
    outerFrame._wasHighlighted = false
    outerFrame._hasSecretAlpha = false
    outerFrame._hasSecretCondAlpha = false
    outerFrame._hasSecretCdAlpha = false
    outerFrame._localCDExpTime = nil
    outerFrame._localCDGen = (outerFrame._localCDGen or 0) + 1

    cdFrame:SetAlpha(1)

    inner:SetScale(1)
    inner:SetSize(size, size)
    inner:ClearAllPoints()
    inner:SetPoint("CENTER", cdFrame, "CENTER", 0, 0)
    inner:SetAlpha(1)
    inner.glowHolder:SetAlpha(1)
    inner.label:SetText(cfg.label or "")
    inner.countText:SetText("")
    inner.countText:Hide()
    inner.cooldown:Clear()
    inner.icon:SetDesaturated(false)
    inner.icon:SetVertexColor(1, 1, 1)
    NS.Compat.SetAlertEffects(inner.glowHolder, "none", "none")
    NS.Compat.SetAlertEffects(inner, "none", "none")
end

function IconWidget.ApplyState(outerFrame, state, isEditMode, forcePreview)
    local Compat = NS.Compat
    local cfg = outerFrame.cfg
    local cdFrame = outerFrame.cdFrame
    local inner = outerFrame.inner

    if isEditMode then
        outerFrame._hasSecretAlpha = false
        outerFrame._hasSecretCondAlpha = false
        outerFrame._hasSecretCdAlpha = false
        outerFrame:Show()
        outerFrame:SetAlpha(1)
        cdFrame:SetAlpha(1)
        inner:SetAlpha(1)
        inner.glowHolder:SetAlpha(1)
    else
        if state.active then
            local hasSecretCond = false
            if Compat.IsSecret(state.outerAlpha) or Compat.IsSecret(state.innerAlpha) then
                hasSecretCond = true
            end

            local hasSecretCd = false
            if Compat.IsSecret(state.cdAlpha) then
                hasSecretCd = true
            end

            outerFrame._hasSecretCondAlpha = hasSecretCond
            outerFrame._hasSecretCdAlpha = hasSecretCd
            outerFrame._hasSecretAlpha = hasSecretCond or hasSecretCd

            outerFrame:Show()
            outerFrame:SetAlpha(state.outerAlpha ~= nil and state.outerAlpha or 1)
            cdFrame:SetAlpha(state.cdAlpha ~= nil and state.cdAlpha or 1)
            inner:SetAlpha(state.innerAlpha ~= nil and state.innerAlpha or 1)
            inner.glowHolder:SetAlpha(state.glowAlpha ~= nil and state.glowAlpha or 1)
        else
            outerFrame._wasHighlighted = false
            outerFrame._hasSecretAlpha = false
            outerFrame._hasSecretCondAlpha = false
            outerFrame._hasSecretCdAlpha = false
            Compat.SetAlertEffects(inner.glowHolder, "none", "none")
            Compat.SetAlertEffects(inner, "none", "none")
            outerFrame:Hide()
            return
        end
    end

    inner.icon:SetTexture(state.icon or 134400)
    inner.label:SetText(cfg.label or "")

    if state.maxCharges and state.maxCharges > 1 and state.charges ~= nil then
        inner.countText:SetText(tostring(state.charges))
        inner.countText:Show()
    elseif state.stacks and state.stacks > 1 then
        inner.countText:SetText(tostring(state.stacks))
        inner.countText:Show()
    else
        inner.countText:SetText("")
        inner.countText:Hide()
    end

    if state.durationObj and inner.cooldown.SetCooldownFromDurationObject then
        inner.cooldown:SetCooldownFromDurationObject(state.durationObj)
    elseif not Compat.IsSecret(state.startTime) and not Compat.IsSecret(state.duration) then
        if state.startTime and state.duration and state.startTime > 0 and state.duration > 0 then
            inner.cooldown:SetCooldown(state.startTime, state.duration)
        else
            inner.cooldown:Clear()
        end
    end

    if state.desaturate and not isEditMode then
        inner.icon:SetDesaturated(true)
        inner.icon:SetVertexColor(0.6, 0.6, 0.6)
    else
        inner.icon:SetDesaturated(false)
        inner.icon:SetVertexColor(1, 1, 1)
    end

    local isHighlighted = (not isEditMode) and state.highlight and true or false
    if isHighlighted and not outerFrame._wasHighlighted then
        if cfg.sound and cfg.sound ~= "none" then
            Compat.PlayAlertSound(cfg.sound)
        end
    end
    outerFrame._wasHighlighted = isHighlighted

    local glowStyle = "none"
    local motionStyle = "none"

    if forcePreview or isHighlighted then
        glowStyle = cfg.glowStyle or "inner"
        motionStyle = cfg.motionStyle or (cfg.shake and "shake_h" or "none")
    end

    if forcePreview then
        inner.glowHolder:SetAlpha(1)
    end

    Compat.SetAlertEffects(inner.glowHolder, glowStyle, "none")
    Compat.SetAlertEffects(inner, "none", motionStyle)
end

function IconWidget.Destroy(outerFrame)
    outerFrame._wasHighlighted = false
    outerFrame._hasSecretAlpha = false
    outerFrame._hasSecretCondAlpha = false
    outerFrame._hasSecretCdAlpha = false
    outerFrame._localCDExpTime = nil
    outerFrame._localCDGen = (outerFrame._localCDGen or 0) + 1
    if outerFrame.inner then
        outerFrame.inner.cooldown:Clear()
        outerFrame.inner.countText:Hide()
        NS.Compat.SetAlertEffects(outerFrame.inner.glowHolder, "none", "none")
        NS.Compat.SetAlertEffects(outerFrame.inner, "none", "none")
    end
end

NS.RegisterWidget("icon", IconWidget)
