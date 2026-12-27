local _, NS = ...

local IconWidget = {}

local function NormalizeShakeAnimations(targetFrame)
    if not targetFrame or not targetFrame.GetAnimationGroups then
        return
    end

    local groups = { targetFrame:GetAnimationGroups() }
    for i = 1, #groups do
        local ag = groups[i]
        if ag and ag.GetAnimations then
            local anims = { ag:GetAnimations() }
            local count = #anims
            if count >= 1 then
                table.sort(anims, function(a, b)
                    return (a:GetOrder() or 1) < (b:GetOrder() or 1)
                end)

                local allHorizontal = true
                local curX = 0
                local minX = 0
                local maxX = 0
                local totalDur = 0

                for j = 1, count do
                    local a = anims[j]
                    if a:GetObjectType() ~= "Translation" then
                        allHorizontal = false
                        break
                    end
                    local dx, dy = a:GetOffset()
                    dx = tonumber(dx) or 0
                    dy = tonumber(dy) or 0
                    if dy ~= 0 or dx == 0 then
                        allHorizontal = false
                        break
                    end
                    curX = curX + dx
                    if curX < minX then
                        minX = curX
                    end
                    if curX > maxX then
                        maxX = curX
                    end
                    totalDur = totalDur + (tonumber(a:GetDuration()) or 0.1)
                end

                if allHorizontal and ((minX < 0 and maxX == 0) or (minX == 0 and maxX > 0)) then
                    local span = math.max(math.abs(minX), math.abs(maxX))
                    local amp = math.max(2, math.floor(span * 0.5 + 0.5))
                    local cycleDur = (count == 1) and (totalDur * 2) or totalDur
                    local quarterDur = math.max(0.06, cycleDur * 0.25)

                    local a1 = anims[1]
                    local a2 = anims[2] or ag:CreateAnimation("Translation")
                    local a3 = anims[3] or ag:CreateAnimation("Translation")

                    for j = 4, count do
                        anims[j]:SetOffset(0, 0)
                        anims[j]:SetDuration(0)
                        anims[j]:SetOrder(4)
                    end

                    a1:SetOrder(1)
                    a1:SetOffset(-amp, 0)
                    a1:SetDuration(quarterDur)
                    if a1.SetSmoothing then
                        a1:SetSmoothing("IN_OUT")
                    end

                    a2:SetOrder(2)
                    a2:SetOffset(amp * 2, 0)
                    a2:SetDuration(quarterDur * 2)
                    if a2.SetSmoothing then
                        a2:SetSmoothing("IN_OUT")
                    end

                    a3:SetOrder(3)
                    a3:SetOffset(-amp, 0)
                    a3:SetDuration(quarterDur)
                    if a3.SetSmoothing then
                        a3:SetSmoothing("IN_OUT")
                    end

                    if ag.SetLooping then
                        ag:SetLooping("REPEAT")
                    end
                end
            end
        end
    end
end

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
    NormalizeShakeAnimations(innerFrame)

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
