local _, NS = ...

local ConfigPanel = {}
NS.ConfigPanel = ConfigPanel

local mainFrame = nil
local selectedId = nil
local searchText = ""
local dropZones = {}
local dragGhost = nil
local draggingItem = nil
local visualPickerPopup = nil
local selectPopup = nil
local ioModal = nil
local profileModal = nil
local profileSourceKey = nil
local codeStatusText = nil

local LAYOUT_OPTIONS = {
    { value = "grow_right", label = "自左向右" },
    { value = "grow_left", label = "自右向左" },
    { value = "horizontal", label = "横向居中" },
    { value = "grow_up", label = "自下向上" },
    { value = "grow_down", label = "自上向下" },
    { value = "vertical", label = "竖向居中" },
    { value = "static", label = "自由定位" },
}

local INACTIVE_OPTIONS = {
    { value = "hide", label = "隐藏" },
    { value = "desaturate", label = "变灰" },
    { value = "no_effect", label = "仅取消特效 (保持图标常亮)" },
}

local ORIENTATION_OPTIONS = {
    { value = "HORIZONTAL", label = "横向填充" },
    { value = "VERTICAL", label = "竖向填充 (自动独立定位)" },
}

local BAR_STYLE_OPTIONS = {
    { value = "continuous", label = "连续进度条" },
    { value = "segmented", label = "分段格子条" },
}

local PORTRAIT_MODE_OPTIONS = {
    { value = "none", label = "无头像 (极简纯血条)" },
    { value = "class", label = "职业头像 (NPC自动用2D)" },
    { value = "3d", label = "3D 动态头像" },
}

local BAR_ICON_POS_OPTIONS = {
    { value = "none", label = "不显示图标" },
    { value = "start", label = "起始端 (左 / 下)" },
    { value = "end", label = "末端 (右 / 上)" },
}

local PORTRAIT_SIDE_OPTIONS = {
    { value = "left", label = "头像在左侧" },
    { value = "right", label = "头像在右侧" },
}

local UF_AURA_MODE_OPTIONS = {
    { value = "auto", label = "自动 (友方Buff / 敌方Debuff)" },
    { value = "debuffs", label = "仅显示 Debuff (减益)" },
    { value = "buffs", label = "仅显示 Buff (增益)" },
    { value = "both", label = "Debuff 与 Buff 全显示" },
}

local SCRIPT_TEMPLATES = {
    {
        value = "usable",
        label = "技能可用且就绪",
        code = "return function(cfg, state, Compat, frame)\n    return Compat.IsSpellUsableAndReady(cfg.spell)\nend",
    },
    {
        value = "execute",
        label = "双阈值：目标≤20%血 且 自身≥15%资源",
        code = "return function(cfg, state, Compat, frame)\n    return Compat.EvaluateThreshold(frame, state, 20, 15, cfg.spell)\nend",
    },
    {
        value = "missing_debuff",
        label = "进战且目标缺少破甲(或层数<5)",
        code = "return function(cfg, state, Compat, frame)\n    if not Compat.InCombat() or not Compat.HasAttackableTarget() then\n        return false\n    end\n    local hasDebuff, stacks = Compat.IsDebuffUp(cfg.spell, \"target\", false)\n    return (not hasDebuff) or (stacks < 5)\nend",
    },
    {
        value = "missing_buff",
        label = "进战且自身缺少指定Buff",
        code = "return function(cfg, state, Compat, frame)\n    if not Compat.InCombat() then\n        return false\n    end\n    return not Compat.IsBuffUp(cfg.spell, \"player\", true)\nend",
    },
    {
        value = "stance_usable",
        label = "防御姿态(2)且技能可用",
        code = "return function(cfg, state, Compat, frame)\n    if Compat.GetStance() ~= 2 then\n        return false\n    end\n    return Compat.IsSpellUsableAndReady(cfg.spell)\nend",
    },
}

local function CreatePool(factoryFn, resetFn)
    local pool = {
        inactive = {},
        active = {},
    }

    function pool:Acquire(...)
        local obj = table.remove(self.inactive)
        if not obj then
            obj = factoryFn(...)
        end
        table.insert(self.active, obj)
        return obj
    end

    function pool:ReleaseAll()
        for i = #self.active, 1, -1 do
            local obj = self.active[i]
            self.active[i] = nil
            if resetFn then
                resetFn(obj)
            end
            table.insert(self.inactive, obj)
        end
    end

    return pool
end

local function GetOptionLabel(options, value)
    for i = 1, #options do
        if options[i].value == value then
            return options[i].label
        end
    end
    if options[1] then
        return options[1].label
    end
    return ""
end

local function HidePopups()
    if visualPickerPopup and visualPickerPopup:IsShown() then
        visualPickerPopup._anchorBtn = nil
        visualPickerPopup:Hide()
    end
    if selectPopup and selectPopup:IsShown() then
        selectPopup._anchorBtn = nil
        selectPopup:Hide()
    end
end

local function IsCursorOverFrame(frame)
    if not frame or not frame:IsVisible() then
        return false
    end

    if frame.IsMouseOver then
        return frame:IsMouseOver()
    end

    local left = frame:GetLeft()
    local right = frame:GetRight()
    local top = frame:GetTop()
    local bottom = frame:GetBottom()
    if not left or not right or not top or not bottom then
        return false
    end

    local x, y = GetCursorPosition()
    local scale = frame:GetEffectiveScale()
    if not scale or scale <= 0 then
        scale = 1
    end
    x = x / scale
    y = y / scale

    if x >= left and x <= right and y >= bottom and y <= top then
        return true
    end
    return false
end

local function CreateNativeButton(parent, width, height, text, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, height)
    btn:SetText(text)
    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

local function CreateNativeInput(parent, width, height, initialText, onCommit)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, height)
    box:SetAutoFocus(false)
    box:SetText(initialText or "")

    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if onCommit then
            onCommit(self:GetText())
        end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        if onCommit then
            onCommit(self:GetText())
        end
    end)

    return box
end

local function ShowIOModal(titleText, initialText, isImportMode)
    HidePopups()

    if not ioModal then
        local f = CreateFrame("Frame", "MyHUDIOModal", UIParent)
        f:SetSize(560, 340)
        f:SetPoint("CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        NS.Compat.ApplyFlatBackdrop(f, 0.07, 0.07, 0.08, 0.98, 0.78, 0.60, 0.22, 1)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
        f.title = title

        local closeBtn = CreateNativeButton(f, 56, 20, "关闭", function()
            f:Hide()
        end)
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -10)

        local boxBg = CreateFrame("Frame", nil, f)
        boxBg:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -40)
        boxBg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 48)
        NS.Compat.ApplyFlatBackdrop(boxBg, 0.04, 0.04, 0.05, 1, 0.34, 0.28, 0.18, 1)

        local scroll = CreateFrame("ScrollFrame", nil, boxBg, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", boxBg, "TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", boxBg, "BOTTOMRIGHT", -26, 6)

        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetWidth(494)
        edit:SetFontObject("ChatFontSmall")
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            f:Hide()
        end)
        scroll:SetScrollChild(edit)
        f.edit = edit

        local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 18)
        status:SetWidth(380)
        status:SetJustifyH("LEFT")
        f.status = status

        local confirmBtn = CreateNativeButton(f, 110, 22, "确认导入", function()
            local ok, msg = NS.Database.ImportString(f.edit:GetText())
            if ok then
                f.status:SetTextColor(0.35, 0.95, 0.4, 1)
                f.status:SetText(msg or "导入成功")
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshAll()
            else
                f.status:SetTextColor(1, 0.35, 0.35, 1)
                f.status:SetText("导入失败: " .. tostring(msg))
            end
        end)
        confirmBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
        f.confirmBtn = confirmBtn

        ioModal = f
    end

    ioModal.title:SetText(titleText)
    ioModal.edit:SetText(initialText or "")
    ioModal.status:SetTextColor(0.75, 0.82, 0.9, 1)

    if isImportMode then
        ioModal.confirmBtn:Show()
        ioModal.status:SetText("请粘贴 !MYHUD1: 开头的分享字符串，点击确认导入")
    else
        ioModal.confirmBtn:Hide()
        ioModal.status:SetText("已全选，按 Ctrl+C 复制字符串分享或备份")
    end

    ioModal:Show()
    ioModal.edit:SetFocus()
    if not isImportMode then
        ioModal.edit:HighlightText()
    end
end

local function ShowSelectPopup(anchorBtn, options, currentValue, onSelect)
    if selectPopup and selectPopup:IsShown() and selectPopup._anchorBtn == anchorBtn then
        HidePopups()
        return
    end

    HidePopups()

    if not selectPopup then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        NS.Compat.ApplyFlatBackdrop(f, 0.08, 0.08, 0.09, 0.98, 0.65, 0.52, 0.22, 1)
        f.buttons = {}
        selectPopup = f
    end

    local f = selectPopup
    f._anchorBtn = anchorBtn

    local cols = (#options > 7) and 2 or 1
    local colW = (cols == 2) and 156 or math.max(anchorBtn:GetWidth(), 160)
    local rowH = 22
    local pad = 5
    local gap = 3

    for i = 1, #f.buttons do
        f.buttons[i]:Hide()
    end

    for i = 1, #options do
        local opt = options[i]
        local b = f.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, f)
            local txt = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            txt:SetPoint("LEFT", b, "LEFT", 7, 0)
            txt:SetPoint("RIGHT", b, "RIGHT", -5, 0)
            txt:SetJustifyH("LEFT")
            b.txt = txt
            f.buttons[i] = b
        end

        local rowIdx = math.floor((i - 1) / cols)
        local colIdx = (i - 1) % cols

        b:SetSize(colW, rowH)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", pad + colIdx * (colW + gap), -(pad + rowIdx * (rowH + gap)))
        b.txt:SetText(opt.label)

        if opt.value == currentValue then
            NS.Compat.ApplyFlatBackdrop(b, 0.26, 0.20, 0.10, 1, 0.95, 0.76, 0.24, 1)
        else
            NS.Compat.ApplyFlatBackdrop(b, 0.13, 0.13, 0.15, 0.95, 0.24, 0.24, 0.28, 0.85)
        end

        b:SetScript("OnClick", function()
            f._anchorBtn = nil
            f:Hide()
            if onSelect then
                onSelect(opt)
            end
        end)
        b:Show()
    end

    local totalRows = math.ceil(#options / cols)
    local totalW = pad * 2 + cols * colW + (cols - 1) * gap
    local totalH = pad * 2 + totalRows * rowH + (totalRows - 1) * gap

    f:SetSize(totalW, totalH)
    f:ClearAllPoints()
    f:SetPoint("TOPRIGHT", anchorBtn, "BOTTOMRIGHT", 0, -2)
    f:Show()
end

local function RefreshProfileModal()
    if not profileModal or not profileModal:IsShown() then
        return
    end

    local profiles = NS.Database.ListProfiles()
    local activeKey = NS.Database.GetActiveProfileKey()
    local activeName = NS.Database.GetActiveProfileName()

    profileModal.activeDrop.txt:SetText(activeName)
    profileModal.renameInput:SetText(activeName)

    local otherOptions = {}
    local sourceValid = false
    for i = 1, #profiles do
        if profiles[i].value ~= activeKey then
            table.insert(otherOptions, profiles[i])
            if profiles[i].value == profileSourceKey then
                sourceValid = true
            end
        end
    end

    if not sourceValid then
        if otherOptions[1] then
            profileSourceKey = otherOptions[1].value
        else
            profileSourceKey = nil
        end
    end

    if profileSourceKey then
        profileModal.sourceDrop.txt:SetText(GetOptionLabel(otherOptions, profileSourceKey))
    else
        profileModal.sourceDrop.txt:SetText("暂无其他方案")
    end
end

local function ShowProfileModal()
    HidePopups()

    if not profileModal then
        local f = CreateFrame("Frame", "MyHUDProfileModal", UIParent)
        f:SetSize(430, 320)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        if mainFrame then
            f:SetFrameLevel(mainFrame:GetFrameLevel() + 30)
        end
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        NS.Compat.ApplyFlatBackdrop(f, 0.07, 0.07, 0.08, 0.98, 0.78, 0.60, 0.22, 1)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
        title:SetText("配置方案管理 (Profile)")

        local closeBtn = CreateNativeButton(f, 56, 20, "关闭", function()
            HidePopups()
            f:Hide()
        end)
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -10)

        local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)
        status:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 14)
        status:SetJustifyH("LEFT")
        f.status = status

        local function SetStatus(ok, msg)
            if ok then
                f.status:SetTextColor(0.35, 0.95, 0.4, 1)
            else
                f.status:SetTextColor(1, 0.35, 0.35, 1)
            end
            f.status:SetText(msg or "")
        end

        local function CreateModalDropdown(parent, width, height)
            local btn = CreateFrame("Button", nil, parent)
            btn:SetSize(width, height)
            NS.Compat.ApplyFlatBackdrop(btn, 0.12, 0.12, 0.14, 0.96, 0.34, 0.30, 0.22, 0.95)
            local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            txt:SetPoint("LEFT", btn, "LEFT", 7, 0)
            txt:SetPoint("RIGHT", btn, "RIGHT", -18, 0)
            txt:SetJustifyH("LEFT")
            btn.txt = txt
            local arrow = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            arrow:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
            arrow:SetText("▼")
            return btn
        end

        local y = -48
        local lbl1 = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl1:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
        lbl1:SetText("当前角色方案:")

        local activeDrop = CreateModalDropdown(f, 290, 22)
        activeDrop:SetPoint("TOPLEFT", f, "TOPLEFT", 116, y + 4)
        activeDrop:SetScript("OnClick", function(self)
            local opts = NS.Database.ListProfiles()
            ShowSelectPopup(self, opts, NS.Database.GetActiveProfileKey(), function(chosen)
                if InCombatLockdown() then
                    SetStatus(false, "战斗中无法切换方案，请脱战后操作")
                    return
                end
                local ok, msg = NS.Database.SelectProfile(chosen.value)
                SetStatus(ok, msg)
                if ok then
                    selectedId = nil
                    NS.Engine.RebuildAll()
                    ConfigPanel.RefreshAll()
                    RefreshProfileModal()
                end
            end)
        end)
        f.activeDrop = activeDrop

        y = y - 38
        local lbl2 = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl2:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
        lbl2:SetText("重命名当前:")

        local renameInput = CreateNativeInput(f, 198, 22, "", nil)
        renameInput:SetPoint("TOPLEFT", f, "TOPLEFT", 122, y + 4)
        f.renameInput = renameInput

        local renameBtn = CreateNativeButton(f, 80, 22, "重命名", function()
            local ok, msg = NS.Database.RenameActiveProfile(renameInput:GetText())
            SetStatus(ok, msg)
            if ok then
                ConfigPanel.RefreshAll()
                RefreshProfileModal()
            end
        end)
        renameBtn:SetPoint("LEFT", renameInput, "RIGHT", 8, 0)

        y = y - 38
        local lbl3 = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl3:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
        lbl3:SetText("新建空白方案:")

        local newInput = CreateNativeInput(f, 198, 22, "", nil)
        newInput:SetPoint("TOPLEFT", f, "TOPLEFT", 122, y + 4)
        f.newInput = newInput

        local createBtn = CreateNativeButton(f, 80, 22, "新建切换", function()
            if InCombatLockdown() then
                SetStatus(false, "战斗中无法新建并切换方案，请脱战后操作")
                return
            end
            local ok, msg = NS.Database.CreateProfile(newInput:GetText())
            SetStatus(ok, msg)
            if ok then
                newInput:SetText("")
                selectedId = nil
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshAll()
                RefreshProfileModal()
            end
        end)
        createBtn:SetPoint("LEFT", newInput, "RIGHT", 8, 0)

        y = y - 46
        local sep = f:CreateTexture(nil, "ARTWORK")
        sep:SetHeight(1)
        sep:SetColorTexture(0.32, 0.28, 0.20, 0.85)
        sep:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y + 10)
        sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, y + 10)

        local lbl4 = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl4:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y - 4)
        lbl4:SetText("其他方案来源:")

        local sourceDrop = CreateModalDropdown(f, 290, 22)
        sourceDrop:SetPoint("TOPLEFT", f, "TOPLEFT", 116, y)
        sourceDrop:SetScript("OnClick", function(self)
            local all = NS.Database.ListProfiles()
            local activeKey = NS.Database.GetActiveProfileKey()
            local opts = {}
            for i = 1, #all do
                if all[i].value ~= activeKey then
                    table.insert(opts, all[i])
                end
            end
            if #opts == 0 then
                SetStatus(false, "当前没有其他可操作的方案")
                return
            end
            ShowSelectPopup(self, opts, profileSourceKey, function(chosen)
                profileSourceKey = chosen.value
                RefreshProfileModal()
            end)
        end)
        f.sourceDrop = sourceDrop

        y = y - 38
        local copyLayoutBtn = CreateNativeButton(f, 134, 24, "仅复制框体布局", function()
            if InCombatLockdown() then
                SetStatus(false, "战斗中无法覆盖布局，请脱战后操作")
                return
            end
            local ok, msg = NS.Database.CopyLayoutFromProfile(profileSourceKey)
            SetStatus(ok, msg)
            if ok then
                selectedId = nil
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshAll()
            end
        end)
        copyLayoutBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)

        local copyAllBtn = CreateNativeButton(f, 124, 24, "复制整套方案", function()
            if InCombatLockdown() then
                SetStatus(false, "战斗中无法覆盖方案，请脱战后操作")
                return
            end
            local ok, msg = NS.Database.CopyFromProfile(profileSourceKey)
            SetStatus(ok, msg)
            if ok then
                selectedId = nil
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshAll()
            end
        end)
        copyAllBtn:SetPoint("LEFT", copyLayoutBtn, "RIGHT", 8, 0)

        local delBtn = CreateNativeButton(f, 120, 24, "删除此源方案", function()
            local ok, msg = NS.Database.DeleteProfile(profileSourceKey)
            SetStatus(ok, msg)
            if ok then
                RefreshProfileModal()
            end
        end)
        delBtn:SetPoint("LEFT", copyAllBtn, "RIGHT", 8, 0)

        local tip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        tip:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y - 34)
        tip:SetWidth(400)
        tip:SetJustifyH("LEFT")
        tip:SetText("提示：新建其他职业小号时，选大号作为来源并点「仅复制框体布局」，可保留血条、施法条和分组位置，同时不带入大号技能。")

        profileModal = f
    end

    profileModal.status:SetTextColor(0.75, 0.82, 0.9, 1)
    profileModal.status:SetText("每个角色/专精自动记住上次绑定的配置方案")
    profileModal:Show()
    RefreshProfileModal()
end

local function ShowVisualPickerPopup(anchorBtn, titleText, mode, options, currentValue, spellTexture, onSelect)
    if visualPickerPopup and visualPickerPopup:IsShown() and visualPickerPopup._anchorBtn == anchorBtn then
        HidePopups()
        return
    end

    HidePopups()

    if not visualPickerPopup then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        NS.Compat.ApplyFlatBackdrop(f, 0.07, 0.07, 0.08, 0.98, 0.78, 0.60, 0.22, 1)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
        f.title = title

        local closeBtn = CreateNativeButton(f, 52, 20, "关闭", function()
            f._anchorBtn = nil
            f:Hide()
        end)
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)

        f.cards = {}
        f:SetScript("OnHide", function(self)
            self._anchorBtn = nil
            for i = 1, #self.cards do
                local card = self.cards[i]
                if card.previewFrame then
                    NS.Compat.SetAlertEffects(card.previewFrame, "none", "none")
                end
            end
        end)

        visualPickerPopup = f
    end

    local f = visualPickerPopup
    f._anchorBtn = anchorBtn
    f.title:SetText(titleText)

    local cols = 2
    local cardW = 196
    local cardH = 58
    local gap = 10
    local padX = 12
    local topOffset = 36

    for i = 1, #f.cards do
        local c = f.cards[i]
        NS.Compat.SetAlertEffects(c.previewFrame, "none", "none")
        c:Hide()
    end

    for i = 1, #options do
        local opt = options[i]
        local card = f.cards[i]
        if not card then
            card = CreateFrame("Button", nil, f)
            card:SetSize(cardW, cardH)

            local holder = CreateFrame("Frame", nil, card)
            holder:SetSize(36, 36)
            holder:SetPoint("LEFT", card, "LEFT", 14, 0)

            local pf = CreateFrame("Frame", nil, holder)
            pf:SetSize(36, 36)
            pf:SetPoint("CENTER", holder, "CENTER", 0, 0)
            NS.Compat.CreateBorder(pf, 0, 0, 0, 0.9)

            local tex = pf:CreateTexture(nil, "ARTWORK")
            tex:SetAllPoints(pf)
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            pf.icon = tex

            NS.Compat.AttachGlowSuite(pf)
            NS.Compat.AttachMotionSuite(pf)
            card.previewFrame = pf

            local label = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("LEFT", holder, "RIGHT", 16, 0)
            label:SetPoint("RIGHT", card, "RIGHT", -8, 0)
            label:SetJustifyH("LEFT")
            card.label = label

            f.cards[i] = card
        end

        local rowIdx = math.floor((i - 1) / cols)
        local colIdx = (i - 1) % cols
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", f, "TOPLEFT", padX + colIdx * (cardW + gap), -(topOffset + rowIdx * (cardH + gap)))

        if opt.value == currentValue then
            NS.Compat.ApplyFlatBackdrop(card, 0.26, 0.20, 0.10, 1, 0.98, 0.78, 0.22, 1)
        else
            NS.Compat.ApplyFlatBackdrop(card, 0.12, 0.12, 0.14, 0.95, 0.30, 0.28, 0.24, 0.9)
        end

        card.previewFrame.icon:SetTexture(spellTexture or 134400)
        card.label:SetText(opt.label)

        if mode == "glow" then
            NS.Compat.SetAlertEffects(card.previewFrame, opt.value, "none")
        else
            NS.Compat.SetAlertEffects(card.previewFrame, "none", opt.value)
        end

        card:SetScript("OnClick", function()
            f._anchorBtn = nil
            f:Hide()
            if onSelect then
                onSelect(opt.value)
            end
        end)

        card:Show()
    end

    local totalRows = math.ceil(#options / cols)
    local totalW = padX * 2 + cols * cardW + (cols - 1) * gap
    local totalH = topOffset + totalRows * cardH + (totalRows - 1) * gap + 12

    f:SetSize(totalW, totalH)
    f:ClearAllPoints()
    f:SetPoint("TOPRIGHT", anchorBtn, "BOTTOMRIGHT", 0, -4)
    f:Show()
end

local headerPool = CreatePool(
    function(parent)
        local header = CreateFrame("Button", nil, parent)

        local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("LEFT", header, "LEFT", 8, 0)
        header.title = title

        local visTag = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        visTag:SetPoint("RIGHT", header, "RIGHT", -24, 0)
        header.visTag = visTag

        local toggleBtn = CreateFrame("Button", nil, header)
        toggleBtn:SetSize(18, 18)
        toggleBtn:SetPoint("RIGHT", header, "RIGHT", -3, 0)
        local toggleTxt = toggleBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        toggleTxt:SetPoint("CENTER")
        toggleBtn.txt = toggleTxt
        header.toggleBtn = toggleBtn

        return header
    end,
    function(header)
        header:Hide()
        header:ClearAllPoints()
        header:SetScript("OnClick", nil)
        header.toggleBtn:SetScript("OnClick", nil)
        header.visTag:SetText("")
    end
)

local bodyPool = CreatePool(
    function(parent)
        local body = CreateFrame("Frame", nil, parent)
        local emptyTxt = body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        emptyTxt:SetPoint("CENTER")
        emptyTxt:SetText("将下方技能图标拖拽至此分组")
        emptyTxt:Hide()
        body.emptyTxt = emptyTxt
        return body
    end,
    function(body)
        body:Hide()
        body:ClearAllPoints()
        body.emptyTxt:Hide()
    end
)

local slotPool = CreatePool(
    function(parent)
        local btn = CreateFrame("Button", nil, parent)
        btn:SetSize(34, 34)
        btn:RegisterForDrag("LeftButton")

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn.icon = icon

        local badge = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        btn.badge = badge

        return btn
    end,
    function(btn)
        btn:Hide()
        btn:ClearAllPoints()
        btn:SetScript("OnClick", nil)
        btn:SetScript("OnDragStart", nil)
        btn:SetScript("OnDragStop", nil)
        btn:SetScript("OnEnter", nil)
        btn:SetScript("OnLeave", nil)
        btn.badge:SetText("")
    end
)

local barRowPool = CreatePool(
    function(parent)
        local row = CreateFrame("Button", nil, parent)

        local barPreview = row:CreateTexture(nil, "ARTWORK")
        barPreview:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
        barPreview:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 2)
        barPreview:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
        row.barPreview = barPreview

        local txt = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", row, "LEFT", 6, 0)
        row.txt = txt

        return row
    end,
    function(row)
        row:Hide()
        row:ClearAllPoints()
        row:SetScript("OnClick", nil)
        row.txt:SetText("")
    end
)

local dynButtonPool = CreatePool(
    function(parent)
        return CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    end,
    function(btn)
        btn:Hide()
        btn:ClearAllPoints()
        btn:SetScript("OnClick", nil)
    end
)

local inspTextPool = CreatePool(
    function(parent)
        return parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    end,
    function(fs)
        fs:Hide()
        fs:ClearAllPoints()
        fs:SetWidth(0)
        fs:SetTextColor(1, 0.82, 0, 1)
        fs:SetText("")
    end
)

local inspTexPool = CreatePool(
    function(parent)
        local tex = parent:CreateTexture(nil, "ARTWORK")
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return tex
    end,
    function(tex)
        tex:Hide()
        tex:ClearAllPoints()
    end
)

local inspLinePool = CreatePool(
    function(parent)
        local tex = parent:CreateTexture(nil, "ARTWORK")
        tex:SetHeight(1)
        tex:SetColorTexture(0.32, 0.28, 0.20, 0.75)
        return tex
    end,
    function(tex)
        tex:Hide()
        tex:ClearAllPoints()
    end
)

local inspCardPool = CreatePool(
    function(parent)
        local card = CreateFrame("Frame", nil, parent)
        NS.Compat.ApplyFlatBackdrop(card, 0.09, 0.09, 0.11, 0.92, 0.26, 0.24, 0.20, 0.85)
        local typeLabel = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        typeLabel:SetPoint("LEFT", card, "LEFT", 7, 0)
        typeLabel:SetTextColor(0.92, 0.80, 0.45, 1)
        card.typeLabel = typeLabel
        return card
    end,
    function(card)
        card:Hide()
        card:ClearAllPoints()
        card.typeLabel:SetText("")
    end
)

local inspDropdownPool = CreatePool(
    function(parent)
        local btn = CreateFrame("Button", nil, parent)
        NS.Compat.ApplyFlatBackdrop(btn, 0.12, 0.12, 0.14, 0.96, 0.34, 0.30, 0.22, 0.95)

        local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", btn, "LEFT", 7, 0)
        txt:SetPoint("RIGHT", btn, "RIGHT", -18, 0)
        txt:SetJustifyH("LEFT")
        btn.txt = txt

        local arrow = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        arrow:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
        arrow:SetText("▼")
        btn.arrow = arrow

        btn:SetScript("OnEnter", function(self)
            NS.Compat.ApplyFlatBackdrop(self, 0.17, 0.16, 0.18, 1, 0.75, 0.60, 0.25, 1)
        end)
        btn:SetScript("OnLeave", function(self)
            NS.Compat.ApplyFlatBackdrop(self, 0.12, 0.12, 0.14, 0.96, 0.34, 0.30, 0.22, 0.95)
        end)

        return btn
    end,
    function(btn)
        btn:Hide()
        btn:ClearAllPoints()
        btn:SetScript("OnClick", nil)
        btn.txt:SetText("")
    end
)

local inspFlatBtnPool = CreatePool(
    function(parent)
        local btn = CreateFrame("Button", nil, parent)
        NS.Compat.ApplyFlatBackdrop(btn, 0.14, 0.14, 0.16, 0.96, 0.36, 0.32, 0.24, 0.95)

        local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn.txt = txt

        btn:SetScript("OnEnter", function(self)
            NS.Compat.ApplyFlatBackdrop(self, 0.22, 0.20, 0.18, 1, 0.80, 0.65, 0.28, 1)
        end)
        btn:SetScript("OnLeave", function(self)
            NS.Compat.ApplyFlatBackdrop(self, 0.14, 0.14, 0.16, 0.96, 0.36, 0.32, 0.24, 0.95)
        end)

        return btn
    end,
    function(btn)
        btn:Hide()
        btn:ClearAllPoints()
        btn:SetScript("OnClick", nil)
        btn.txt:SetText("")
    end
)

local inspCheckPool = CreatePool(
    function(parent)
        local btn = CreateFrame("Button", nil, parent)
        btn:SetHeight(20)

        local box = CreateFrame("Frame", nil, btn)
        box:SetSize(15, 15)
        box:SetPoint("LEFT", btn, "LEFT", 0, 0)
        NS.Compat.ApplyFlatBackdrop(box, 0.08, 0.08, 0.10, 1, 0.42, 0.36, 0.24, 1)

        local mark = box:CreateTexture(nil, "OVERLAY")
        mark:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
        mark:SetColorTexture(0.95, 0.78, 0.22, 1)
        mark:Hide()
        btn.mark = mark

        local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", box, "RIGHT", 7, 0)
        txt:SetJustifyH("LEFT")
        btn.txt = txt

        return btn
    end,
    function(btn)
        btn:Hide()
        btn:ClearAllPoints()
        btn:SetScript("OnClick", nil)
        btn.mark:Hide()
        btn.txt:SetText("")
    end
)

local inspActionBtnPool = CreatePool(
    function(parent)
        return CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    end,
    function(btn)
        btn:Hide()
        btn:ClearAllPoints()
        btn:SetScript("OnClick", nil)
    end
)

local inspInputPool = CreatePool(
    function(parent)
        local box = CreateFrame("EditBox", nil, parent)
        box:SetAutoFocus(false)
        box:SetFontObject("ChatFontSmall")
        box:SetTextInsets(6, 6, 0, 0)
        NS.Compat.ApplyFlatBackdrop(box, 0.07, 0.07, 0.09, 1, 0.34, 0.30, 0.22, 0.95)

        local ph = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        ph:SetPoint("LEFT", box, "LEFT", 6, 0)
        ph:SetJustifyH("LEFT")
        box.placeholder = ph

        box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
        end)
        box:SetScript("OnEditFocusGained", function(self)
            NS.Compat.ApplyFlatBackdrop(self, 0.09, 0.09, 0.12, 1, 0.85, 0.68, 0.25, 1)
            self.placeholder:Hide()
        end)
        return box
    end,
    function(box)
        box:ClearFocus()
        box:Hide()
        box:ClearAllPoints()
        box:SetScript("OnEnterPressed", nil)
        box:SetScript("OnEditFocusLost", nil)
        box:SetText("")
        box.placeholder:SetText("")
        box.placeholder:Hide()
        NS.Compat.ApplyFlatBackdrop(box, 0.07, 0.07, 0.09, 1, 0.34, 0.30, 0.22, 0.95)
    end
)

local inspCodePool = CreatePool(
    function(parent)
        local bg = CreateFrame("Frame", nil, parent)
        bg:SetSize(400, 210)
        NS.Compat.ApplyFlatBackdrop(bg, 0.05, 0.05, 0.06, 1, 0.34, 0.28, 0.18, 1)

        local scroll = CreateFrame("ScrollFrame", nil, bg, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", bg, "TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -26, 6)

        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetWidth(362)
        edit:SetFontObject("ChatFontSmall")
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
        end)
        scroll:SetScrollChild(edit)

        bg.edit = edit
        return bg
    end,
    function(bg)
        bg.edit:ClearFocus()
        bg.edit:SetText("")
        bg:Hide()
        bg:ClearAllPoints()
    end
)

local function EnsureDragGhost()
    if dragGhost then
        return dragGhost
    end

    local g = CreateFrame("Frame", nil, UIParent)
    g:SetSize(34, 34)
    g:SetFrameStrata("TOOLTIP")
    g:EnableMouse(false)
    NS.Compat.CreateBorder(g, 0.95, 0.78, 0.25, 1)

    local tex = g:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(g)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    g.tex = tex

    g:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    end)

    g:Hide()
    dragGhost = g
    return g
end

local function CancelIconDrag()
    draggingItem = nil
    if dragGhost then
        dragGhost:Hide()
    end
end

local function FinishIconDrag()
    if not draggingItem then
        return
    end

    local movedItem = draggingItem
    CancelIconDrag()

    for i = 1, #dropZones do
        local z = dropZones[i]
        if z.kind == "icon" and IsCursorOverFrame(z.frame) then
            if z.itemId ~= movedItem.id then
                NS.Database.MoveItemToGroup(movedItem.id, z.groupId, z.itemId)
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshAll()
                return
            end
        end
    end

    for i = 1, #dropZones do
        local z = dropZones[i]
        if z.kind == "section" and IsCursorOverFrame(z.frame) then
            NS.Database.MoveItemToGroup(movedItem.id, z.groupId, nil)
            NS.Engine.RebuildAll()
            ConfigPanel.RefreshAll()
            return
        end
    end
end

local function ReleaseDynamicWidgets()
    headerPool:ReleaseAll()
    bodyPool:ReleaseAll()
    slotPool:ReleaseAll()
    barRowPool:ReleaseAll()
    dynButtonPool:ReleaseAll()
    dropZones = {}
end

local function ReleaseInspectorWidgets()
    inspTextPool:ReleaseAll()
    inspTexPool:ReleaseAll()
    inspLinePool:ReleaseAll()
    inspCardPool:ReleaseAll()
    inspDropdownPool:ReleaseAll()
    inspFlatBtnPool:ReleaseAll()
    inspCheckPool:ReleaseAll()
    inspActionBtnPool:ReleaseAll()
    inspInputPool:ReleaseAll()
    inspCodePool:ReleaseAll()
    codeStatusText = nil
end

local function AcquireInspText(panel, fontObj, text)
    local fs = inspTextPool:Acquire(panel)
    fs:SetFontObject(fontObj or "GameFontNormalSmall")
    fs:SetText(text or "")
    fs:Show()
    return fs
end

local function AcquireDropdown(panel, width, height, text, onClick)
    local btn = inspDropdownPool:Acquire(panel)
    btn:SetParent(panel)
    btn:SetSize(width, height)
    btn.txt:SetText(text or "")
    btn:SetScript("OnClick", onClick)
    btn:Show()
    return btn
end

local function AcquireFlatBtn(panel, width, height, text, onClick)
    local btn = inspFlatBtnPool:Acquire(panel)
    btn:SetParent(panel)
    btn:SetSize(width, height)
    btn.txt:SetText(text or "")
    btn:SetScript("OnClick", onClick)
    btn:Show()
    return btn
end

local function AcquireCheckbox(panel, width, text, checked, onToggle)
    local btn = inspCheckPool:Acquire(panel)
    btn:SetParent(panel)
    btn:SetWidth(width)
    btn.txt:SetText(text or "")
    if checked then
        btn.mark:Show()
    else
        btn.mark:Hide()
    end
    btn:SetScript("OnClick", onToggle)
    btn:Show()
    return btn
end

local function AcquireActionBtn(panel, width, height, text, onClick)
    local btn = inspActionBtnPool:Acquire(panel)
    btn:SetParent(panel)
    btn:SetSize(width, height)
    btn:SetText(text or "")
    btn:SetScript("OnClick", onClick)
    btn:Show()
    return btn
end

local function AcquireInspInput(panel, width, height, initialText, placeholderText, onCommit)
    local box = inspInputPool:Acquire(panel)
    box:SetParent(panel)
    box:SetSize(width, height)
    local init = initialText or ""
    box:SetText(init)
    box:SetCursorPosition(0)
    box.placeholder:SetText(placeholderText or "")
    if init == "" and placeholderText and placeholderText ~= "" then
        box.placeholder:Show()
    else
        box.placeholder:Hide()
    end

    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if onCommit then
            onCommit(self:GetText())
        end
    end)
    box:SetScript("OnEditFocusLost", function(self)
        NS.Compat.ApplyFlatBackdrop(self, 0.07, 0.07, 0.09, 1, 0.34, 0.30, 0.22, 0.95)
        if self:GetText() == "" and placeholderText and placeholderText ~= "" then
            self.placeholder:Show()
        else
            self.placeholder:Hide()
        end
        if onCommit then
            onCommit(self:GetText())
        end
    end)
    box:Show()
    return box
end

local function RenderSectionDivider(panel, y, titleText)
    local line = inspLinePool:Acquire(panel)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y - 4)
    line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, y - 4)
    line:Show()

    local title = AcquireInspText(panel, "GameFontNormalSmall", titleText)
    title:SetTextColor(0.85, 0.72, 0.38, 1)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y - 10)
    return y - 28
end

local function MatchesSearch(item)
    if not searchText or searchText == "" then
        return true
    end
    local kw = string.lower(searchText)
    local name = string.lower(item.name or "")
    local spell = string.lower(item.spell or "")
    if string.find(name, kw, 1, true) then
        return true
    end
    if string.find(spell, kw, 1, true) then
        return true
    end
    return false
end

local function CreateSpellSlot(parent, item, groupId)
    local btn = slotPool:Acquire(parent)
    btn:SetParent(parent)
    btn:Show()

    local isSelected = (item.id == selectedId)
    if isSelected then
        NS.Compat.ApplyFlatBackdrop(btn, 0.12, 0.10, 0.08, 1, 0.98, 0.78, 0.22, 1)
    else
        NS.Compat.ApplyFlatBackdrop(btn, 0.08, 0.07, 0.06, 1, 0.30, 0.26, 0.20, 1)
    end

    btn.icon:SetTexture(NS.Compat.GetSpellIcon(item.spell))

    if groupId == "hidden" then
        btn.icon:SetDesaturated(true)
        btn.icon:SetVertexColor(0.75, 0.75, 0.75)
    else
        btn.icon:SetDesaturated(false)
        btn.icon:SetVertexColor(1, 1, 1)
    end

    if item.provider == "aura" then
        btn.badge:SetText("A")
    elseif item.provider == "custom" then
        btn.badge:SetText("L")
    elseif type(item.conditions) == "table" and #item.conditions > 0 then
        btn.badge:SetText("C")
    else
        btn.badge:SetText("")
    end

    btn:SetScript("OnClick", function()
        HidePopups()
        selectedId = item.id
        NS.Engine.SetPreview(selectedId, nil)
        ConfigPanel.RefreshAll()
    end)

    btn:SetScript("OnDragStart", function()
        HidePopups()
        draggingItem = item
        local g = EnsureDragGhost()
        g.tex:SetTexture(NS.Compat.GetSpellIcon(item.spell))
        g:Show()
    end)

    btn:SetScript("OnDragStop", function()
        FinishIconDrag()
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local shown = false
        if item.spellID and GameTooltip.SetSpellByID then
            local ok = pcall(GameTooltip.SetSpellByID, GameTooltip, item.spellID)
            if ok then
                shown = true
            end
        end
        if not shown then
            GameTooltip:SetText(item.name or item.spell or "技能", 1, 0.85, 0.2)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("左键点击：右侧调整特效 / 音效 / 附加条件", 0.7, 0.9, 0.7)
        GameTooltip:AddLine("按住拖拽：移动到其他分组或调整顺序", 0.7, 0.85, 1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    table.insert(dropZones, { kind = "icon", frame = btn, groupId = groupId, itemId = item.id })
    return btn
end

local function RenderCategorySection(container, y, titleText, groupId, groupCfg, sectionType)
    local sectionWidth = 398
    local isCollapsed = false
    if groupCfg then
        isCollapsed = groupCfg.collapsed and true or false
    else
        isCollapsed = NS.Database.GetProfile().hiddenCollapsed and true or false
    end

    local header = headerPool:Acquire(container)
    header:SetParent(container)
    header:SetSize(sectionWidth, 21)
    header:SetPoint("TOPLEFT", container, "TOPLEFT", 4, y)
    header:Show()

    local isSelected = groupCfg and (groupCfg.id == selectedId)
    if isSelected then
        NS.Compat.ApplyFlatBackdrop(header, 0.25, 0.19, 0.10, 0.95, 0.95, 0.75, 0.22, 1)
    else
        NS.Compat.ApplyFlatBackdrop(header, 0.12, 0.10, 0.08, 0.9, 0.30, 0.24, 0.16, 1)
    end

    header.title:SetText(titleText)

    if groupCfg and sectionType ~= "unitframes" and sectionType ~= "castbars" then
        header.visTag:SetText(GetOptionLabel(NS.Conditions.VISIBILITY_OPTIONS, groupCfg.visibility or "always"))
    else
        header.visTag:SetText("")
    end

    header.toggleBtn.txt:SetText(isCollapsed and "+" or "-")
    header.toggleBtn:SetScript("OnClick", function()
        HidePopups()
        if groupCfg then
            groupCfg.collapsed = not groupCfg.collapsed
        else
            local p = NS.Database.GetProfile()
            p.hiddenCollapsed = not p.hiddenCollapsed
        end
        ConfigPanel.RefreshListOnly()
    end)

    header:SetScript("OnClick", function()
        HidePopups()
        if groupCfg and sectionType ~= "unitframes" and sectionType ~= "castbars" then
            selectedId = groupCfg.id
            NS.Engine.SetPreview(nil, nil)
            ConfigPanel.RefreshAll()
        end
    end)

    y = y - 22

    if isCollapsed then
        if sectionType == "icons" then
            table.insert(dropZones, { kind = "section", frame = header, groupId = groupId })
        end
        return y - 5
    end

    local items = NS.Database.GetItems()
    local list = {}
    for i = 1, #items do
        local it = items[i]
        if it.kind ~= "group" and (it.groupId or "hidden") == groupId then
            if MatchesSearch(it) then
                table.insert(list, it)
            end
        end
    end

    local body = bodyPool:Acquire(container)
    body:SetParent(container)
    body:SetPoint("TOPLEFT", container, "TOPLEFT", 4, y)
    body:SetWidth(sectionWidth)
    body:Show()
    NS.Compat.ApplyFlatBackdrop(body, 0.05, 0.05, 0.05, 0.65, 0.22, 0.18, 0.12, 0.7)

    local bodyHeight = 38

    if sectionType == "unitframes" or sectionType == "castbars" then
        local rowH = 19
        local rowGap = 3
        for i = 1, #list do
            local it = list[i]
            local row = barRowPool:Acquire(body)
            row:SetParent(body)
            row:SetSize(sectionWidth - 12, rowH)
            row:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -5 - (i - 1) * (rowH + rowGap))
            row:Show()

            local rowSelected = (it.id == selectedId)
            if rowSelected then
                NS.Compat.ApplyFlatBackdrop(row, 0.25, 0.19, 0.10, 1, 0.95, 0.75, 0.22, 1)
            else
                NS.Compat.ApplyFlatBackdrop(row, 0.14, 0.11, 0.08, 1, 0.34, 0.26, 0.16, 1)
            end

            if it.enabled == false then
                row.barPreview:SetVertexColor(0.28, 0.28, 0.28, 0.7)
            elseif sectionType == "castbars" then
                if it.unit == "player" then
                    row.barPreview:SetVertexColor(0.88, 0.68, 0.22, 0.85)
                else
                    row.barPreview:SetVertexColor(0.92, 0.45, 0.15, 0.85)
                end
            elseif it.unit == "player" then
                row.barPreview:SetVertexColor(0.76, 0.59, 0.40, 0.85)
            elseif it.unit == "target" then
                row.barPreview:SetVertexColor(0.75, 0.25, 0.22, 0.85)
            else
                row.barPreview:SetVertexColor(0.55, 0.45, 0.75, 0.85)
            end

            local tags = ""
            if it.enabled == false then
                tags = " [已关闭]"
            elseif sectionType == "unitframes" then
                if it.portraitMode == "class" then
                    tags = " [职业头像]"
                elseif it.portraitMode == "3d" then
                    tags = " [3D头像]"
                else
                    tags = " [无头像]"
                end
            end
            row.txt:SetText((it.name or "组件") .. tags)

            row:SetScript("OnClick", function()
                HidePopups()
                selectedId = it.id
                NS.Engine.SetPreview(nil, nil)
                ConfigPanel.RefreshAll()
            end)
        end

        bodyHeight = math.max(30, 8 + #list * (rowH + rowGap))

    elseif sectionType == "bars" then
        local rowH = 18
        local rowGap = 3
        for i = 1, #list do
            local it = list[i]
            local row = barRowPool:Acquire(body)
            row:SetParent(body)
            row:SetSize(sectionWidth - 12, rowH)
            row:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -5 - (i - 1) * (rowH + rowGap))
            row:Show()

            local rowSelected = (it.id == selectedId)
            if rowSelected then
                NS.Compat.ApplyFlatBackdrop(row, 0.25, 0.19, 0.10, 1, 0.95, 0.75, 0.22, 1)
            else
                NS.Compat.ApplyFlatBackdrop(row, 0.14, 0.11, 0.08, 1, 0.34, 0.26, 0.16, 1)
            end

            if it.provider == "aura_bar" then
                row.barPreview:SetVertexColor(0.85, 0.68, 0.18, 0.85)
            elseif it.resourceType == "player_health" then
                row.barPreview:SetVertexColor(0.2, 0.72, 0.25, 0.85)
            elseif it.resourceType == "target_health" then
                row.barPreview:SetVertexColor(0.75, 0.2, 0.2, 0.85)
            else
                row.barPreview:SetVertexColor(0.85, 0.45, 0.15, 0.9)
            end

            local tags = ""
            if it.independent then
                tags = tags .. " [独立]"
            end
            if it.orientation == "VERTICAL" then
                tags = tags .. " [竖]"
            end
            if it.barStyle == "segmented" then
                tags = tags .. " [" .. tostring(it.segments or 5) .. "段]"
            end
            row.txt:SetText((it.name or "状态条") .. tags)

            row:SetScript("OnClick", function()
                HidePopups()
                selectedId = it.id
                NS.Engine.SetPreview(nil, nil)
                ConfigPanel.RefreshAll()
            end)
        end

        local addResBarBtn = dynButtonPool:Acquire(body)
        addResBarBtn:SetParent(body)
        addResBarBtn:SetSize(98, 19)
        addResBarBtn:SetText("+ 新增资源条")
        addResBarBtn:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -7 - #list * (rowH + rowGap))
        addResBarBtn:SetScript("OnClick", function()
            HidePopups()
            local bar = NS.Database.CreateBar(groupId, "resource")
            selectedId = bar.id
            NS.Engine.RebuildAll()
            ConfigPanel.RefreshAll()
        end)
        addResBarBtn:Show()

        local addAuraBarBtn = dynButtonPool:Acquire(body)
        addAuraBarBtn:SetParent(body)
        addAuraBarBtn:SetSize(124, 19)
        addAuraBarBtn:SetText("+ 新增光环分段条")
        addAuraBarBtn:SetPoint("LEFT", addResBarBtn, "RIGHT", 6, 0)
        addAuraBarBtn:SetScript("OnClick", function()
            HidePopups()
            local bar = NS.Database.CreateBar(groupId, "aura_bar")
            selectedId = bar.id
            NS.Engine.RebuildAll()
            ConfigPanel.RefreshAll()
        end)
        addAuraBarBtn:Show()

        bodyHeight = math.max(36, 30 + #list * (rowH + rowGap))

    else
        local cols = 9
        local slotSize = 34
        local gap = 8
        local pad = 8

        if #list == 0 then
            body.emptyTxt:Show()
            bodyHeight = 36
        else
            body.emptyTxt:Hide()
            for i = 1, #list do
                local rowIdx = math.floor((i - 1) / cols)
                local colIdx = (i - 1) % cols
                local slot = CreateSpellSlot(body, list[i], groupId)
                slot:SetPoint("TOPLEFT", body, "TOPLEFT", pad + colIdx * (slotSize + gap), -(pad + rowIdx * (slotSize + gap)))
            end
            local totalRows = math.ceil(#list / cols)
            bodyHeight = pad * 2 + totalRows * slotSize + (totalRows - 1) * gap
        end

        table.insert(dropZones, { kind = "section", frame = body, groupId = groupId })
    end

    body:SetHeight(bodyHeight)
    return y - bodyHeight - 7
end

function ConfigPanel.RefreshListOnly()
    if not mainFrame then
        return
    end

    ReleaseDynamicWidgets()

    local container = mainFrame.listContent
    local y = -4

    local items = NS.Database.GetItems()
    for i = 1, #items do
        local cfg = items[i]
        if cfg.kind == "group" then
            local secType = "icons"
            if cfg.category == "bars" then
                secType = "bars"
            elseif cfg.category == "unitframes" then
                secType = "unitframes"
            elseif cfg.category == "castbars" then
                secType = "castbars"
            end
            y = RenderCategorySection(container, y, cfg.name or "分组", cfg.id, cfg, secType)
        end
    end

    y = RenderCategorySection(container, y, "不显示 (拖拽到上方分组以启用)", "hidden", nil, "icons")

    container:SetHeight(math.max(580, math.abs(y) + 16))
end

local function RenderInspectorField(panel, item, field, y)
    local ctrlX = 104
    local ctrlW = 304

    if field.type == "checkbox" or field.type == "toggle" then
        local checked = item[field.key] and true or false
        local cb = AcquireCheckbox(panel, 360, field.label, checked, function()
            item[field.key] = not item[field.key]
            if field.onChange then
                field.onChange(item[field.key])
            end
            NS.Engine.RebuildAll()
            ConfigPanel.RefreshAll()
        end)
        cb:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y + 3)
        return y - 24
    end

    local label = AcquireInspText(panel, "GameFontNormalSmall", field.label .. ":")
    label:SetTextColor(0.82, 0.80, 0.74, 1)
    label:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)

    if field.type == "text" or field.type == "number" or field.type == "spell" then
        local w = (field.type == "number") and 80 or ctrlW
        local box = AcquireInspInput(panel, w, 20, tostring(item[field.key] or ""), field.placeholder, function(val)
            if field.type == "number" then
                local num = tonumber(val)
                if num and num ~= item[field.key] then
                    item[field.key] = num
                    NS.Engine.RebuildAll()
                    ConfigPanel.RefreshListOnly()
                end
            else
                if val ~= item[field.key] then
                    item[field.key] = val
                    NS.Engine.RebuildAll()
                    ConfigPanel.RefreshListOnly()
                end
            end
        end)
        box:SetPoint("TOPLEFT", panel, "TOPLEFT", ctrlX, y + 4)
        return y - 25

    elseif field.type == "aura_input" then
        local box = AcquireInspInput(panel, ctrlW - 42, 20, tostring(item[field.key] or ""), field.placeholder or "光环名或ID", function(val)
            if val ~= item[field.key] then
                item[field.key] = val
                NS.Engine.RebuildAll()
            end
        end)
        box:SetPoint("TOPLEFT", panel, "TOPLEFT", ctrlX, y + 4)

        local pickBtn = AcquireFlatBtn(panel, 36, 20, "选", function(self)
            local target = item.auraTarget or "player_buff"
            local unit = (target == "target_debuff" or target == "target_buff") and "target" or "player"
            local filter = (target == "target_debuff" or target == "player_debuff") and "HARMFUL" or "HELPFUL"
            local auras = NS.Compat.ScanUnitAuras(unit, filter)
            if #auras == 0 then
                auras = { { value = "", label = "当前目标无匹配光环" } }
            end
            ShowSelectPopup(self, auras, item[field.key], function(chosen)
                if chosen.value and chosen.value ~= "" then
                    item[field.key] = chosen.value
                    NS.Engine.RebuildAll()
                    ConfigPanel.RefreshInspector()
                end
            end)
        end)
        pickBtn:SetPoint("LEFT", box, "RIGHT", 6, 0)
        return y - 25

    elseif field.type == "stepper" then
        local minV = field.min or 1
        local maxV = field.max or 100
        local step = field.step or 1
        local curV = tonumber(item[field.key]) or minV

        local minusBtn = AcquireFlatBtn(panel, 24, 20, "-", function()
            local nextV = math.max(minV, (tonumber(item[field.key]) or minV) - step)
            if nextV ~= item[field.key] then
                item[field.key] = nextV
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end
        end)
        minusBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", ctrlX, y + 4)

        local box = AcquireInspInput(panel, 54, 20, tostring(curV), nil, function(val)
            local num = tonumber(val)
            if num then
                num = math.max(minV, math.min(maxV, math.floor(num + 0.5)))
                if num ~= item[field.key] then
                    item[field.key] = num
                    NS.Engine.RebuildAll()
                    ConfigPanel.RefreshInspector()
                end
            end
        end)
        box:SetPoint("LEFT", minusBtn, "RIGHT", 4, 0)

        local plusBtn = AcquireFlatBtn(panel, 24, 20, "+", function()
            local nextV = math.min(maxV, (tonumber(item[field.key]) or minV) + step)
            if nextV ~= item[field.key] then
                item[field.key] = nextV
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end
        end)
        plusBtn:SetPoint("LEFT", box, "RIGHT", 4, 0)

        return y - 25

    elseif field.type == "select" then
        local opts = field.options
        local btn = AcquireDropdown(panel, ctrlW, 20, GetOptionLabel(opts, item[field.key]), function(self)
            ShowSelectPopup(self, opts, item[field.key], function(chosen)
                local prevVal = item[field.key]
                item[field.key] = chosen.value
                if field.onChange then
                    field.onChange(chosen.value, prevVal)
                end
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshAll()
            end)
        end)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", ctrlX, y + 4)
        return y - 25

    elseif field.type == "sound" then
        local opts = NS.Compat.SOUND_OPTIONS
        local btn = AcquireDropdown(panel, ctrlW - 56, 20, GetOptionLabel(opts, item[field.key]), function(self)
            ShowSelectPopup(self, opts, item[field.key], function(chosen)
                item[field.key] = chosen.value
                NS.Compat.PlayAlertSound(chosen.value)
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", ctrlX, y + 4)

        local testBtn = AcquireFlatBtn(panel, 50, 20, "试听", function()
            NS.Compat.PlayAlertSound(item[field.key])
        end)
        testBtn:SetPoint("LEFT", btn, "RIGHT", 6, 0)
        return y - 25

    elseif field.type == "glow_picker" then
        local opts = NS.Compat.GLOW_OPTIONS
        local btn = AcquireDropdown(panel, ctrlW, 20, GetOptionLabel(opts, item[field.key]), function(self)
            local tex = NS.Compat.GetSpellIcon(item.spell)
            ShowVisualPickerPopup(self, "选择光晕样式 (实时预览)", "glow", opts, item[field.key], tex, function(val)
                item[field.key] = val
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", ctrlX, y + 4)
        return y - 25

    elseif field.type == "motion_picker" then
        local opts = NS.Compat.MOTION_OPTIONS
        local curVal = item[field.key] or "none"
        local btn = AcquireDropdown(panel, ctrlW, 20, GetOptionLabel(opts, curVal), function(self)
            local tex = NS.Compat.GetSpellIcon(item.spell)
            ShowVisualPickerPopup(self, "选择激活动作 (实时预览)", "motion", opts, curVal, tex, function(val)
                item[field.key] = val
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", ctrlX, y + 4)
        return y - 25

    elseif field.type == "code" then
        local bg = inspCodePool:Acquire(panel)
        bg:SetParent(panel)
        bg:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y - 20)
        bg.edit:SetText(item[field.key] or "")
        bg:Show()

        local tmplBtn = AcquireDropdown(panel, 130, 20, "插入快捷模板", function(self)
            ShowSelectPopup(self, SCRIPT_TEMPLATES, nil, function(chosen)
                bg.edit:SetText(chosen.code)
                item[field.key] = chosen.code
                NS.Engine.RebuildAll()
                if codeStatusText then
                    codeStatusText:SetTextColor(0.35, 0.9, 0.4, 1)
                    codeStatusText:SetText("已应用模板: " .. chosen.label)
                end
            end)
        end)
        tmplBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, y + 4)

        local applyBtn = AcquireActionBtn(panel, 92, 20, "校验并应用", function()
            local src = bg.edit:GetText()
            local customProv = NS.Engine.GetProvider("custom")
            if customProv and customProv.ValidateCode then
                local ok, err = customProv.ValidateCode(src)
                if not ok then
                    if codeStatusText then
                        codeStatusText:SetTextColor(1, 0.3, 0.3, 1)
                        codeStatusText:SetText("语法错误: " .. tostring(err))
                    end
                    return
                end
            end

            item[field.key] = src
            NS.Engine.RebuildAll()
            if codeStatusText then
                codeStatusText:SetTextColor(0.35, 0.9, 0.4, 1)
                codeStatusText:SetText("脚本校验通过并已生效")
            end
        end)
        applyBtn:SetPoint("TOPLEFT", bg, "BOTTOMLEFT", 0, -6)

        local status = AcquireInspText(panel, "GameFontHighlightSmall", "工具: Compat.IsBuffUp / IsDebuffUp / GetStance")
        status:SetPoint("LEFT", applyBtn, "RIGHT", 8, 0)
        status:SetWidth(298)
        status:SetTextColor(0.65, 0.74, 0.85, 1)
        codeStatusText = status

        return y - 262
    end

    return y - 24
end

local function RenderConditionCard(panel, item, rule, idx, y)
    local card = inspCardPool:Acquire(panel)
    card:SetParent(panel)
    card:SetSize(398, 28)
    card:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y)
    card:Show()

    local t = rule.type
    card.typeLabel:SetText(GetOptionLabel(NS.Conditions.TYPE_OPTIONS, t))

    local delBtn = AcquireFlatBtn(panel, 20, 18, "×", function()
        table.remove(item.conditions, idx)
        NS.Engine.RebuildAll()
        ConfigPanel.RefreshAll()
    end)
    delBtn:SetPoint("RIGHT", card, "RIGHT", -5, 0)

    if t == "target_hp" or t == "player_hp" or t == "player_power" then
        local opBtn = AcquireDropdown(panel, 50, 19, GetOptionLabel(NS.Conditions.NUM_OP_OPTIONS, rule.op or "lte"), function(self)
            ShowSelectPopup(self, NS.Conditions.NUM_OP_OPTIONS, rule.op or "lte", function(chosen)
                rule.op = chosen.value
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        opBtn:SetPoint("LEFT", card, "LEFT", 90, 0)

        local valBox = AcquireInspInput(panel, 54, 19, tostring(rule.val or 20), "数值", function(val)
            local num = tonumber(val)
            if num and num ~= rule.val then
                rule.val = num
                NS.Engine.RebuildAll()
            end
        end)
        valBox:SetPoint("LEFT", opBtn, "RIGHT", 6, 0)

        local pct = AcquireInspText(panel, "GameFontHighlightSmall", "%")
        pct:SetPoint("LEFT", valBox, "RIGHT", 5, 0)

    elseif t == "player_buff" or t == "target_debuff" then
        local opVal = rule.op or "has"
        local opBtn = AcquireDropdown(panel, 68, 19, GetOptionLabel(NS.Conditions.AURA_OP_OPTIONS, opVal), function(self)
            ShowSelectPopup(self, NS.Conditions.AURA_OP_OPTIONS, opVal, function(chosen)
                rule.op = chosen.value
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        opBtn:SetPoint("LEFT", card, "LEFT", 86, 0)

        local needStack = (opVal == "stacks_lt" or opVal == "stacks_gte")
        local nameW = needStack and 112 or 148
        local nameBox = AcquireInspInput(panel, nameW, 19, rule.name or "", "光环名或ID", function(val)
            if val ~= rule.name then
                rule.name = val
                NS.Engine.RebuildAll()
            end
        end)
        nameBox:SetPoint("LEFT", opBtn, "RIGHT", 5, 0)

        local lastAnchor = nameBox
        if needStack then
            local stackBox = AcquireInspInput(panel, 32, 19, tostring(rule.stacks or 1), "层", function(val)
                local num = tonumber(val)
                if num and num ~= rule.stacks then
                    rule.stacks = num
                    NS.Engine.RebuildAll()
                end
            end)
            stackBox:SetPoint("LEFT", nameBox, "RIGHT", 4, 0)
            lastAnchor = stackBox
        end

        local pickBtn = AcquireFlatBtn(panel, 34, 19, "选", function(self)
            local unit = (t == "player_buff") and "player" or "target"
            local filter = (t == "player_buff") and "HELPFUL" or "HARMFUL"
            local auras = NS.Compat.ScanUnitAuras(unit, filter)
            if #auras == 0 then
                auras = { { value = "", label = (unit == "player") and "自身当前无 Buff" or "目标当前无 Debuff" } }
            end
            ShowSelectPopup(self, auras, rule.name, function(chosen)
                if chosen.value and chosen.value ~= "" then
                    rule.name = chosen.value
                    NS.Engine.RebuildAll()
                    ConfigPanel.RefreshInspector()
                end
            end)
        end)
        pickBtn:SetPoint("LEFT", lastAnchor, "RIGHT", 4, 0)

    elseif t == "stance" then
        local stances = NS.Compat.GetPlayerStances()
        if #stances == 0 then
            stances = {
                { value = "1", label = "姿态 / 形态 1" },
                { value = "2", label = "姿态 / 形态 2" },
                { value = "3", label = "姿态 / 形态 3" },
            }
        end
        local stBtn = AcquireDropdown(panel, 190, 19, GetOptionLabel(stances, tostring(rule.val or "1")), function(self)
            ShowSelectPopup(self, stances, tostring(rule.val or "1"), function(chosen)
                rule.val = chosen.value
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        stBtn:SetPoint("LEFT", card, "LEFT", 112, 0)

    elseif t == "spell_state" then
        local spBtn = AcquireDropdown(panel, 170, 19, GetOptionLabel(NS.Conditions.SPELL_STATE_OPTIONS, rule.val or "usable"), function(self)
            ShowSelectPopup(self, NS.Conditions.SPELL_STATE_OPTIONS, rule.val or "usable", function(chosen)
                rule.val = chosen.value
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        spBtn:SetPoint("LEFT", card, "LEFT", 90, 0)

    elseif t == "spell_range" then
        local rngBtn = AcquireDropdown(panel, 170, 19, GetOptionLabel(NS.Conditions.RANGE_OPTIONS, rule.val or "in_range"), function(self)
            ShowSelectPopup(self, NS.Conditions.RANGE_OPTIONS, rule.val or "in_range", function(chosen)
                rule.val = chosen.value
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        rngBtn:SetPoint("LEFT", card, "LEFT", 90, 0)

    elseif t == "combat" then
        local cbBtn = AcquireDropdown(panel, 170, 19, GetOptionLabel(NS.Conditions.COMBAT_OPTIONS, rule.val or "in_combat"), function(self)
            ShowSelectPopup(self, NS.Conditions.COMBAT_OPTIONS, rule.val or "in_combat", function(chosen)
                rule.val = chosen.value
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshInspector()
            end)
        end)
        cbBtn:SetPoint("LEFT", card, "LEFT", 90, 0)
    end

    return y - 32
end

local function RenderConditionSection(panel, item, y)
    local line = inspLinePool:Acquire(panel)
    line:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y - 4)
    line:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, y - 4)
    line:Show()

    local title = AcquireInspText(panel, "GameFontNormalSmall", "附加条件")
    title:SetTextColor(0.85, 0.72, 0.38, 1)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, y - 13)

    local logicBtn = AcquireDropdown(panel, 86, 20, GetOptionLabel(NS.Conditions.LOGIC_OPTIONS, item.condLogic or "all"), function(self)
        ShowSelectPopup(self, NS.Conditions.LOGIC_OPTIONS, item.condLogic or "all", function(chosen)
            item.condLogic = chosen.value
            NS.Engine.RebuildAll()
            ConfigPanel.RefreshInspector()
        end)
    end)
    logicBtn:SetPoint("LEFT", title, "RIGHT", 10, 0)

    local addBtn = AcquireActionBtn(panel, 86, 20, "+ 添加条件", function(self)
        local opts = {}
        local hasStances = #NS.Compat.GetPlayerStances() > 0
        for i = 1, #NS.Conditions.TYPE_OPTIONS do
            local opt = NS.Conditions.TYPE_OPTIONS[i]
            if opt.value ~= "stance" or hasStances then
                table.insert(opts, opt)
            end
        end
        ShowSelectPopup(self, opts, nil, function(chosen)
            if type(item.conditions) ~= "table" then
                item.conditions = {}
            end
            table.insert(item.conditions, NS.Conditions.CreateDefaultRule(chosen.value))
            NS.Engine.RebuildAll()
            ConfigPanel.RefreshAll()
        end)
    end)
    addBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, y - 9)

    y = y - 36

    if type(item.conditions) ~= "table" or #item.conditions == 0 then
        local empty = AcquireInspText(panel, "GameFontDisableSmall", "无附加条件（点击右上角「+ 添加条件」可叠加多 Buff/血量/资源/姿态）")
        empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
        empty:SetWidth(392)
        return y - 24
    end

    for i = 1, #item.conditions do
        y = RenderConditionCard(panel, item, item.conditions[i], i, y)
    end

    return y - 6
end

function ConfigPanel.RefreshInspector()
    if not mainFrame then
        return
    end

    ReleaseInspectorWidgets()
    local panel = mainFrame.inspectorContent
    local item = NS.Database.GetItemById(selectedId)

    if not item then
        local hint = AcquireInspText(
            panel,
            "GameFontDisableSmall",
            "点击左侧任意【技能图标】、【状态条】、【角色与目标框体】或【分组标题】，在此配置：\n\n• 玩家 / 目标 / 目标的目标独立血条（支持职业/3D/无头像）\n• 6 种光晕与 6 种丝滑激活动作（带实时预览弹窗）\n• 独立定位状态条 + 分段式光环计时与次数条\n• 自由叠加多 Buff / Debuff / 血量 / 资源 / 姿态条件"
        )
        hint:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -180)
        hint:SetWidth(374)
        panel:SetHeight(580)
        return
    end

    local y = -10

    if item.kind == "group" then
        local head = AcquireInspText(panel, "GameFontNormal", "分组设置")
        head:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)

        local expBtn = AcquireFlatBtn(panel, 68, 20, "导出此项", function()
            local str = NS.Database.ExportItem(item.id)
            if str then
                ShowIOModal("导出分组: " .. (item.name or ""), str, false)
            end
        end)
        expBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y + 3)
        y = y - 26

        y = RenderInspectorField(panel, item, { key = "name", label = "分组名称", type = "text" }, y)
        y = RenderInspectorField(panel, item, { key = "visibility", label = "显示时机", type = "select", options = NS.Conditions.VISIBILITY_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "layout", label = "排列方向", type = "select", options = LAYOUT_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "dynamicLayout", label = "自动动态排布 (取消勾选则保持固定位置)", type = "checkbox" }, y)
        if item.category ~= "bars" then
            y = RenderInspectorField(panel, item, { key = "hideUnavailable", label = "隐藏不可用/冷却中的技能", type = "checkbox" }, y)
            y = RenderInspectorField(panel, item, { key = "iconSize", label = "图标尺寸", type = "number" }, y)
        end
        y = RenderInspectorField(panel, item, { key = "spacing", label = "元素间距", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "x", label = "X 坐标", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "y", label = "Y 坐标", type = "number" }, y)

        if item.isCustom then
            y = y - 10
            local delBtn = AcquireActionBtn(panel, 100, 22, "删除此分组", function()
                NS.Database.DeleteGroup(item.id)
                selectedId = nil
                NS.Engine.RebuildAll()
                ConfigPanel.RefreshAll()
            end)
            delBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
            y = y - 30
        end

    elseif item.kind == "unitframe" then
        local head = AcquireInspText(panel, "GameFontNormal", item.name or "单位框体")
        head:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)

        local expBtn = AcquireFlatBtn(panel, 68, 20, "导出此项", function()
            local str = NS.Database.ExportItem(item.id)
            if str then
                ShowIOModal("导出单位框体: " .. (item.name or ""), str, false)
            end
        end)
        expBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y + 3)
        y = y - 26

        y = RenderSectionDivider(panel, y, "基础设置")
        y = RenderInspectorField(panel, item, { key = "enabled", label = "启用此单位框体 (支持左键选中/右键菜单)", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "hideBlizzard", label = "隐藏系统默认头像框体", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "visibility", label = "显示时机", type = "select", options = NS.Conditions.VISIBILITY_OPTIONS }, y)

        y = RenderSectionDivider(panel, y, "头像与材质外观")
        y = RenderInspectorField(panel, item, { key = "portraitMode", label = "头像模式", type = "select", options = PORTRAIT_MODE_OPTIONS }, y)
        if item.portraitMode == "class" or item.portraitMode == "3d" then
            y = RenderInspectorField(panel, item, { key = "portraitSide", label = "头像位置", type = "select", options = PORTRAIT_SIDE_OPTIONS }, y)
        end
        y = RenderInspectorField(panel, item, { key = "barTexture", label = "条体材质", type = "select", options = NS.Compat.BAR_TEXTURE_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "bgAlpha", label = "背景透明度%", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "hpColorMode", label = "血条颜色", type = "select", options = NS.Compat.UNIT_HP_COLOR_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "pwColorMode", label = "能量条颜色", type = "select", options = NS.Compat.UNIT_PW_COLOR_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "width", label = "总宽度", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "height", label = "总高度", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "showPower", label = "显示底部能量 / 怒气 / 法力条", type = "checkbox" }, y)
        if item.showPower then
            y = RenderInspectorField(panel, item, { key = "powerRatio", label = "能量条占比%", type = "number" }, y)
        end

        y = RenderSectionDivider(panel, y, "下侧光环 (Buff / Debuff)")
        y = RenderInspectorField(panel, item, { key = "showAuras", label = "在框体下侧显示 Buff / Debuff", type = "checkbox" }, y)
        if item.showAuras then
            y = RenderInspectorField(panel, item, { key = "auraFilterMode", label = "光环类型", type = "select", options = UF_AURA_MODE_OPTIONS }, y)
            if item.auraFilterMode ~= "buffs" then
                y = RenderInspectorField(panel, item, { key = "auraOnlyMine", label = "仅显示自己施放的 Debuff", type = "checkbox" }, y)
            end
            y = RenderInspectorField(panel, item, { key = "auraShowTimer", label = "显示光环倒计时数字", type = "checkbox" }, y)
            y = RenderInspectorField(panel, item, { key = "auraSize", label = "光环图标大小", type = "stepper", min = 10, max = 36, step = 1 }, y)
            y = RenderInspectorField(panel, item, { key = "auraFontSize", label = "光环文字大小", type = "stepper", min = 6, max = 14, step = 1 }, y)
            y = RenderInspectorField(panel, item, { key = "auraMax", label = "最大数量", type = "stepper", min = 1, max = 24, step = 1 }, y)
        end

        y = RenderSectionDivider(panel, y, "文字与坐标")
        y = RenderInspectorField(panel, item, { key = "showNameLevel", label = "顶部显示单位名字与等级", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "showPercent", label = "左侧显示百分比 (100%)", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "showValue", label = "右侧显示当前值与最大值", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "x", label = "X 坐标", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "y", label = "Y 坐标", type = "number" }, y)

    elseif item.kind == "castbar" then
        local head = AcquireInspText(panel, "GameFontNormal", item.name or "施法条")
        head:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)

        local expBtn = AcquireFlatBtn(panel, 68, 20, "导出此项", function()
            local str = NS.Database.ExportItem(item.id)
            if str then
                ShowIOModal("导出施法条: " .. (item.name or ""), str, false)
            end
        end)
        expBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y + 3)
        y = y - 26

        y = RenderSectionDivider(panel, y, "基础设置")
        y = RenderInspectorField(panel, item, { key = "enabled", label = "启用此施法条", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "hideBlizzard", label = "隐藏系统默认施法条", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "showIcon", label = "左侧显示法术图标", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "showSpellName", label = "显示法术名称 (不可打断带[锁])", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, { key = "showTimer", label = "右侧显示剩余读条时间", type = "checkbox" }, y)

        y = RenderSectionDivider(panel, y, "外观与坐标")
        y = RenderInspectorField(panel, item, { key = "barTexture", label = "条体材质", type = "select", options = NS.Compat.BAR_TEXTURE_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "bgAlpha", label = "背景透明度%", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "width", label = "总宽度", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "height", label = "总高度", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "x", label = "X 坐标", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "y", label = "Y 坐标", type = "number" }, y)

    elseif item.kind == "icon" then
        local previewIcon = inspTexPool:Acquire(panel)
        previewIcon:SetSize(26, 26)
        previewIcon:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y + 2)
        previewIcon:SetTexture(NS.Compat.GetSpellIcon(item.spell))
        previewIcon:Show()

        local head = AcquireInspText(panel, "GameFontNormal", item.name or item.spell or "技能")
        head:SetPoint("LEFT", previewIcon, "RIGHT", 8, 0)

        local expBtn = AcquireFlatBtn(panel, 62, 20, "导出", function()
            local str = NS.Database.ExportItem(item.id)
            if str then
                ShowIOModal("导出技能: " .. (item.name or item.spell or ""), str, false)
            end
        end)
        expBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y + 1)

        local previewOn = NS.Engine.IsPreviewEnabled()
        local prevBtn = AcquireFlatBtn(panel, 88, 20, previewOn and "屏幕预览: 开" or "屏幕预览: 关", function()
            NS.Engine.SetPreview(item.id, not NS.Engine.IsPreviewEnabled())
            ConfigPanel.RefreshInspector()
        end)
        prevBtn:SetPoint("RIGHT", expBtn, "LEFT", -6, 0)
        y = y - 32

        y = RenderSectionDivider(panel, y, "外观与提示")
        y = RenderInspectorField(panel, item, { key = "glowStyle", label = "光晕样式", type = "glow_picker" }, y)
        y = RenderInspectorField(panel, item, { key = "motionStyle", label = "激活动作", type = "motion_picker" }, y)
        y = RenderInspectorField(panel, item, { key = "sound", label = "触发提示音", type = "sound" }, y)
        y = RenderInspectorField(panel, item, { key = "label", label = "下方标签", type = "text", placeholder = "留空则不显示" }, y)

        y = RenderSectionDivider(panel, y, "基础监控")
        y = RenderInspectorField(panel, item, { key = "visibility", label = "显示时机", type = "select", options = NS.Conditions.VISIBILITY_OPTIONS }, y)

        local providerOpts = NS.Engine.GetProvidersForKind("icon")
        y = RenderInspectorField(panel, item, { key = "provider", label = "监控来源", type = "select", options = providerOpts }, y)

        if item.provider ~= "custom" then
            y = RenderInspectorField(panel, item, { key = "inactiveBehavior", label = "未满足时", type = "select", options = INACTIVE_OPTIONS }, y)
        end

        local providerDef = NS.Engine.GetProvider(item.provider)
        if providerDef and providerDef.schema then
            for i = 1, #providerDef.schema do
                local f = providerDef.schema[i]
                if f.key ~= "spell" then
                    y = RenderInspectorField(panel, item, f, y)
                end
            end
        end

        if item.provider ~= "custom" then
            y = RenderConditionSection(panel, item, y)
        end

    elseif item.kind == "bar" then
        local head = AcquireInspText(panel, "GameFontNormal", "状态条属性")
        head:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)

        local expBtn = AcquireFlatBtn(panel, 68, 20, "导出此项", function()
            local str = NS.Database.ExportItem(item.id)
            if str then
                ShowIOModal("导出状态条: " .. (item.name or ""), str, false)
            end
        end)
        expBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y + 3)
        y = y - 26

        y = RenderSectionDivider(panel, y, "数据与监控")
        y = RenderInspectorField(panel, item, { key = "name", label = "显示名称", type = "text" }, y)
        y = RenderInspectorField(panel, item, { key = "visibility", label = "显示时机", type = "select", options = NS.Conditions.VISIBILITY_OPTIONS }, y)

        local barProviders = NS.Engine.GetProvidersForKind("bar")
        y = RenderInspectorField(panel, item, { key = "provider", label = "监控来源", type = "select", options = barProviders }, y)

        local barProvDef = NS.Engine.GetProvider(item.provider or "resource")
        if barProvDef and barProvDef.schema then
            for i = 1, #barProvDef.schema do
                y = RenderInspectorField(panel, item, barProvDef.schema[i], y)
            end
        end

        y = RenderSectionDivider(panel, y, "样式与定位")
        y = RenderInspectorField(panel, item, { key = "barStyle", label = "条体样式", type = "select", options = BAR_STYLE_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "iconPosition", label = "技能图标位置", type = "select", options = BAR_ICON_POS_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "barTexture", label = "条体材质", type = "select", options = NS.Compat.BAR_TEXTURE_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "barColor", label = "条体颜色", type = "select", options = NS.Compat.BAR_COLOR_OPTIONS }, y)
        y = RenderInspectorField(panel, item, { key = "bgAlpha", label = "背景透明度%", type = "number" }, y)

        if item.barStyle == "segmented" then
            y = RenderInspectorField(panel, item, { key = "segments", label = "分段格数", type = "number" }, y)
            y = RenderInspectorField(panel, item, { key = "segmentGap", label = "分段间距", type = "number" }, y)
        end

        y = RenderInspectorField(panel, item, {
            key = "orientation",
            label = "填充方向",
            type = "select",
            options = ORIENTATION_OPTIONS,
            onChange = function(newVal, oldVal)
                if newVal ~= oldVal then
                    local oldW = item.width or 240
                    local oldH = item.height or 12
                    item.width = oldH
                    item.height = oldW
                end
                if newVal == "VERTICAL" and not item.independent then
                    item.independent = true
                    if (item.x or 0) == 0 and (item.y or 0) == 0 then
                        item.x = -160
                        item.y = -80
                    end
                end
            end,
        }, y)

        y = RenderInspectorField(panel, item, { key = "width", label = "宽度", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "height", label = "高度", type = "number" }, y)
        y = RenderInspectorField(panel, item, { key = "showText", label = "在状态条显示数值 / 计时", type = "checkbox" }, y)
        y = RenderInspectorField(panel, item, {
            key = "independent",
            label = "独立自由定位 (脱离分组单独拖动)",
            type = "checkbox",
            onChange = function(isIndep)
                if isIndep and (item.x or 0) == 0 and (item.y or 0) == 0 then
                    item.x = 0
                    item.y = -90
                end
            end,
        }, y)

        if item.independent then
            y = RenderInspectorField(panel, item, { key = "x", label = "独立 X 坐标", type = "number" }, y)
            y = RenderInspectorField(panel, item, { key = "y", label = "独立 Y 坐标", type = "number" }, y)
        end

        y = y - 10
        local delBtn = AcquireActionBtn(panel, 100, 22, "删除状态条", function()
            NS.Database.DeleteItem(item.id)
            selectedId = nil
            NS.Engine.RebuildAll()
            ConfigPanel.RefreshAll()
        end)
        delBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
        y = y - 30
    end

    panel:SetHeight(math.max(580, math.abs(y) + 24))
end

function ConfigPanel.RefreshAll()
    if mainFrame and mainFrame.profileBtn then
        mainFrame.profileBtn:SetText("方案: " .. NS.Database.GetActiveProfileName())
    end
    ConfigPanel.RefreshListOnly()
    ConfigPanel.RefreshInspector()
end

local function SetClassPortrait(frame)
    local portrait = nil
    if frame.PortraitContainer and frame.PortraitContainer.portrait then
        portrait = frame.PortraitContainer.portrait
    elseif frame.portrait then
        portrait = frame.portrait
    end

    if not portrait then
        return
    end

    local classFile = NS.Database.GetActiveClassFile()
    portrait:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classFile] then
        portrait:SetTexCoord(unpack(CLASS_ICON_TCOORDS[classFile]))
    end
end

local function BuildMainFrame()
    local ok, f = pcall(CreateFrame, "Frame", "MyHUDConfigFrame", UIParent, "PortraitFrameTemplate")
    if not ok or not f then
        f = CreateFrame("Frame", "MyHUDConfigFrame", UIParent, "BasicFrameTemplateWithInset")
    end

    f:SetSize(920, 710)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    if UISpecialFrames then
        table.insert(UISpecialFrames, "MyHUDConfigFrame")
    end

    if f.SetTitle then
        f:SetTitle("冷却管理器增强版 (MyHUD)")
    elseif f.TitleText then
        f.TitleText:SetText("冷却管理器增强版 (MyHUD)")
    end

    SetClassPortrait(f)

    local searchBox = CreateNativeInput(f, 276, 20, "", nil)
    searchBox:SetPoint("TOPLEFT", f, "TOPLEFT", 64, -32)
    searchBox:SetScript("OnTextChanged", function(self)
        searchText = self:GetText() or ""
        ConfigPanel.RefreshListOnly()
    end)

    local searchHint = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    searchHint:SetPoint("LEFT", searchBox, "LEFT", 6, 0)
    searchHint:SetText("输入技能名称搜索...")
    searchBox:SetScript("OnEditFocusGained", function()
        searchHint:Hide()
    end)
    searchBox:SetScript("OnEditFocusLost", function(self)
        if self:GetText() == "" then
            searchHint:Show()
        end
    end)

    local addGroupBtn = CreateNativeButton(f, 94, 20, "+ 新增分组", function()
        HidePopups()
        local grp = NS.Database.CreateGroup()
        selectedId = grp.id
        NS.Engine.RebuildAll()
        ConfigPanel.RefreshAll()
    end)
    addGroupBtn:SetPoint("LEFT", searchBox, "RIGHT", 10, 0)

    local leftBox = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
    leftBox:SetSize(436, 608)
    leftBox:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -58)

    local scroll = CreateFrame("ScrollFrame", nil, leftBox, "UIPanelScrollFrameTemplate")
    scroll:SetSize(406, 598)
    scroll:SetPoint("TOPLEFT", leftBox, "TOPLEFT", 4, -5)

    local listContent = CreateFrame("Frame", nil, scroll)
    listContent:SetSize(406, 598)
    scroll:SetScrollChild(listContent)
    f.listContent = listContent

    local inspTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    inspTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 458, -36)
    inspTitle:SetText("属性配置 (外观 / 监控 / 附加条件)")

    local inspectorPane = CreateFrame("Frame", nil, f, "InsetFrameTemplate")
    inspectorPane:SetSize(454, 608)
    inspectorPane:SetPoint("TOPLEFT", f, "TOPLEFT", 454, -58)
    f.inspectorPane = inspectorPane

    local inspScroll = CreateFrame("ScrollFrame", nil, inspectorPane, "UIPanelScrollFrameTemplate")
    inspScroll:SetSize(424, 598)
    inspScroll:SetPoint("TOPLEFT", inspectorPane, "TOPLEFT", 4, -5)

    local inspectorContent = CreateFrame("Frame", nil, inspScroll)
    inspectorContent:SetSize(424, 598)
    inspScroll:SetScrollChild(inspectorContent)
    f.inspectorContent = inspectorContent

    local profileBtn = CreateNativeButton(f, 156, 20, "方案: " .. NS.Database.GetActiveProfileName(), function()
        ShowProfileModal()
    end)
    profileBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 11)
    f.profileBtn = profileBtn

    local exportBtn = CreateNativeButton(f, 76, 20, "导出方案", function()
        ShowIOModal("导出整套配置方案: " .. NS.Database.GetActiveProfileName(), NS.Database.ExportProfile(), false)
    end)
    exportBtn:SetPoint("LEFT", profileBtn, "RIGHT", 8, 0)

    local importBtn = CreateNativeButton(f, 76, 20, "导入配置", function()
        ShowIOModal("导入配置 (支持单项或整套方案)", "", true)
    end)
    importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 6, 0)

    local resetBtn = CreateNativeButton(f, 76, 20, "恢复默认", function()
        HidePopups()
        NS.Database.ResetProfile()
        selectedId = nil
        NS.Engine.RebuildAll()
        ConfigPanel.RefreshAll()
    end)
    resetBtn:SetPoint("LEFT", importBtn, "RIGHT", 6, 0)

    local dragTip = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dragTip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 15)
    dragTip:SetText("打开设置时可直接拖动分组、独立条与角色框体 | ESC 关闭")

    f:SetScript("OnShow", function()
        f.profileBtn:SetText("方案: " .. NS.Database.GetActiveProfileName())
        NS.Engine.SetEditMode(true)
        ConfigPanel.RefreshAll()
    end)

    f:SetScript("OnHide", function()
        HidePopups()
        if ioModal and ioModal:IsShown() then
            ioModal:Hide()
        end
        if profileModal and profileModal:IsShown() then
            profileModal:Hide()
        end
        CancelIconDrag()
        NS.Engine.SetPreview(nil, nil)
        NS.Engine.SetEditMode(false)
    end)

    f:Hide()
    mainFrame = f
end

function ConfigPanel.Toggle()
    if not mainFrame then
        BuildMainFrame()
    end

    if mainFrame:IsShown() then
        mainFrame:Hide()
    else
        mainFrame:Show()
    end
end

SLASH_MYHUD1 = "/mwh"
SlashCmdList["MYHUD"] = function(msg)
    local cmd, arg = string.match(msg or "", "^(%S+)%s*(.-)$")
    if cmd == "layout" then
        if NS.Engine and NS.Engine.DumpLayout then
            NS.Engine.DumpLayout()
        end
        return
    end

    if cmd == "test" then
        local spellName = (arg and arg ~= "") and arg or "盾牌格挡"
        local sid = NS.Compat.ResolveSpellID(spellName)
        print("|cff33ff99MyHUD 诊断:|r 查询=" .. tostring(spellName) .. ", SpellID=" .. tostring(sid) .. ", 战斗中=" .. tostring(UnitAffectingCombat("player")))

        if sid and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            local ok, data = pcall(C_UnitAuras.GetPlayerAuraBySpellID, sid)
            print("  GetPlayerAuraBySpellID: ok=" .. tostring(ok) .. ", found=" .. tostring(data ~= nil))
        end

        if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", spellName, "HELPFUL|PLAYER")
            print("  GetAuraDataBySpellName: ok=" .. tostring(ok) .. ", found=" .. tostring(data ~= nil))
        end

        local aura, isSecret = NS.Compat.FindUnitAura("player", spellName, "HELPFUL", true)
        print("  FindUnitAura: found=" .. tostring(aura ~= nil) .. ", isSecret=" .. tostring(isSecret))
        if aura then
            print("  stacks=" .. tostring(aura.stacks) .. ", countText=" .. tostring(aura.countText) .. ", hasDurObj=" .. tostring(aura.durationObj ~= nil))
        end
        return
    end

    ConfigPanel.Toggle()
end
