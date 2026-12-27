local _, NS = ...

local NativeAuraBridge = {}
NS.NativeAuraBridge = NativeAuraBridge

local nativeTargetAuraOwner = nil
local nativeTargetAuraHooked = false
local nativePlayerAuraOwner = nil
local savedBuffFramePos = nil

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

function NativeAuraBridge.HasNativeTargetContainer()
    return GetNativeTargetAuraContainer() ~= nil
end

function NativeAuraBridge.AttachTarget(frame)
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

function NativeAuraBridge.DetachTarget(frame)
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

function NativeAuraBridge.AttachPlayer(frame)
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

    local anchorPt = "TOPRIGHT"
    if BuffFrame.AuraContainer and BuffFrame.AuraContainer.addIconsToRight then
        anchorPt = "TOPLEFT"
    end

    pcall(function()
        BuffFrame:SetScale(scale)
        BuffFrame:ClearAllPoints()
        BuffFrame:SetPoint(anchorPt, frame.auraContainer, anchorPt, 0, 0)
    end)

    return true
end

function NativeAuraBridge.DetachPlayer(frame)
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
