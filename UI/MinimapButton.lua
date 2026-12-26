local _, NS = ...

local MinimapButton = {}
NS.MinimapButton = MinimapButton

local button = nil
local isDragging = false

local function GetSavedAngle()
    if MyHUDDB and type(MyHUDDB.minimapAngle) == "number" then
        return MyHUDDB.minimapAngle
    end
    return 220
end

local function SaveAngle(deg)
    if not MyHUDDB then
        MyHUDDB = {}
    end
    MyHUDDB.minimapAngle = deg
end

local function UpdatePosition(angleDeg)
    if not button or not Minimap then
        return
    end
    local rad = math.rad(angleDeg or 220)
    local radius = (Minimap:GetWidth() or 140) / 2 + 8
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MinimapButton.UpdateState()
    if not button then
        return
    end
    local unlocked = NS.Engine and NS.Engine.IsEditMode and NS.Engine.IsEditMode()
    if unlocked then
        button.border:SetVertexColor(1, 0.82, 0.22, 1)
    else
        button.border:SetVertexColor(1, 1, 1, 1)
    end
end

function MinimapButton.Init()
    if button or not Minimap then
        return
    end

    local btn = CreateFrame("Button", "MyHUDMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetMovable(true)
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    btn.border = border

    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:SetScript("OnUpdate", function()
            local mx, my = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if scale and scale > 0 then
                mx = mx / scale
                my = my / scale
            end
            local cx, cy = Minimap:GetCenter()
            if cx and cy then
                local deg = math.deg(math.atan2(my - cy, mx - cx))
                SaveAngle(deg)
                UpdatePosition(deg)
            end
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        isDragging = false
        self:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnClick", function(self, mouseBtn)
        if isDragging then
            return
        end
        if mouseBtn == "RightButton" then
            if NS.Engine and NS.Engine.ToggleEditMode then
                local nowUnlocked = NS.Engine.ToggleEditMode()
                if nowUnlocked then
                    print("|cff33ff99MyHUD:|r 已解锁屏幕拖拽，可直接拖动分组、独立条、角色框体与施法条")
                else
                    print("|cff33ff99MyHUD:|r 已锁定屏幕位置")
                end
            end
        else
            if NS.ConfigPanel and NS.ConfigPanel.Toggle then
                NS.ConfigPanel.Toggle()
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("MyHUD 冷却与框体管理器", 1, 0.85, 0.2)
        GameTooltip:AddLine("左键点击：打开 / 关闭设置面板", 0.85, 0.95, 0.85)
        GameTooltip:AddLine("右键点击：一键锁定 / 解锁屏幕拖拽", 0.75, 0.88, 1)
        GameTooltip:AddLine("按住拖动：调整小地图按钮位置", 0.65, 0.65, 0.65)
        local unlocked = NS.Engine and NS.Engine.IsEditMode and NS.Engine.IsEditMode()
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(unlocked and "当前状态：拖拽已解锁" or "当前状态：已锁定", unlocked and 1 or 0.6, unlocked and 0.8 or 0.9, unlocked and 0.2 or 0.6)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    button = btn
    UpdatePosition(GetSavedAngle())
    MinimapButton.UpdateState()
end
