local addonName = ... or "SpellDisplay"

local DEFAULT_CONFIG = {
    locked = false, -- When false, the anchor can be dragged with the left mouse button.
    iconSize = 44,
    spacing = 6,
    labelSize = 16,
    labelOffset = 0,
    hidden = false,
    anchor = {
        point = "CENTER",
        relativeTo = "UIParent",
        relativePoint = "CENTER",
        x = 0,
        y = -120,
    },
    spells = {
        { spellID = 2061, label = "Left", note = "Flash Heal" },           -- Flash Heal
        { spellID = 17, label = "Right", note = "Power Word: Shield" },     -- Power Word: Shield
    },
    minimap = {
        hide = false,
        radius = 0, -- additional offset from the minimap rim
        angle = 200,
    },
}

local function CopyTable(source)
    if type(source) ~= "table" then
        return source
    end

    local copy = {}
    for key, value in pairs(source) do
        if type(value) == "table" then
            copy[key] = CopyTable(value)
        else
            copy[key] = value
        end
    end

    return copy
end

local function EnsureConfig()
    SpellDisplayCharacterConfig = SpellDisplayCharacterConfig or CopyTable(DEFAULT_CONFIG)
    local cfg = SpellDisplayCharacterConfig

    if cfg.locked == nil then
        cfg.locked = DEFAULT_CONFIG.locked
    end
    if cfg.iconSize == nil then
        cfg.iconSize = DEFAULT_CONFIG.iconSize
    end
    if cfg.spacing == nil then
        cfg.spacing = DEFAULT_CONFIG.spacing
    end
    if cfg.labelSize == nil then
        cfg.labelSize = DEFAULT_CONFIG.labelSize
    end
    if cfg.labelOffset == nil then
        cfg.labelOffset = DEFAULT_CONFIG.labelOffset
    end
    if cfg.hidden == nil then
        cfg.hidden = DEFAULT_CONFIG.hidden
    end

    cfg.anchor = cfg.anchor or CopyTable(DEFAULT_CONFIG.anchor)
    if type(cfg.spells) ~= "table" or not next(cfg.spells) then
        cfg.spells = CopyTable(DEFAULT_CONFIG.spells)
    end

    if type(cfg.minimap) ~= "table" then
        cfg.minimap = CopyTable(DEFAULT_CONFIG.minimap)
    else
        cfg.minimap.radius = cfg.minimap.radius or DEFAULT_CONFIG.minimap.radius
        if math.abs(cfg.minimap.radius) > 40 then
            cfg.minimap.radius = DEFAULT_CONFIG.minimap.radius
        end
        cfg.minimap.angle = cfg.minimap.angle or DEFAULT_CONFIG.minimap.angle
        if cfg.minimap.hide == nil then
            cfg.minimap.hide = DEFAULT_CONFIG.minimap.hide
        end
    end

    SpellDisplayConfig = cfg -- keep a convenient reference for drag logic
    return cfg
end

local SpellDisplay = {}
local iconButtons = {}
local container
local dragOverlayFrame
local dragOverlay
local dragLabel
local lockButton
local minimapButton
local configFrame
local CONFIG_ROW_HEIGHT = 36
local isDragging = false

local function UpdateConfigFrameState()
    if not configFrame then
        return
    end

    if configFrame.lockButton then
        if SpellDisplayConfig.locked then
            configFrame.lockButton:SetText("Unlock Frame")
        else
            configFrame.lockButton:SetText("Lock Frame")
        end
    end

    if configFrame.visibilityButton then
        if SpellDisplayConfig.hidden then
            configFrame.visibilityButton:SetText("Show Display")
        else
            configFrame.visibilityButton:SetText("Hide Display")
        end
    end
end

local function PrintMessage(text)
    local prefix = string.format("|cff79c0ff%s:|r ", addonName or "SpellDisplay")
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(prefix .. text)
    else
        print(prefix .. text)
    end
end

local function Trim(text)
    if not text then
        return ""
    end
    return text:match("^%s*(.-)%s*$")
end

local function FormatSpellInput(entry)
    if not entry then
        return ""
    end
    if entry.spellName and entry.spellName ~= "" then
        return entry.spellName
    end
    if entry.spellID then
        return tostring(entry.spellID)
    end
    return ""
end

local function FormatLabelInput(entry)
    if not entry or not entry.label then
        return ""
    end
    return entry.label:gsub("\n", "\\n")
end

local function SetEntrySpellSource(entry, text)
    if not entry then
        return
    end

    local clean = Trim(text)
    if clean == "" then
        entry.spellName = nil
        entry.spellID = nil
        return
    end

    local numeric = tonumber(clean)
    if numeric then
        entry.spellID = numeric
        entry.spellName = nil
    else
        entry.spellName = clean
        entry.spellID = nil
    end
end

local function SetEntryLabel(entry, text)
    if not entry then
        return
    end
    local clean = Trim(text or "")
    clean = clean:gsub("|n", "\n")
    clean = clean:gsub("\\n", "\n")
    if clean == "" then
        entry.label = nil
    else
        entry.label = clean
    end
end

local function UpdateSliderDisplay(slider, value)
    if not slider or not slider.Text then
        return
    end
    if slider.labelPrefix and slider.valueFormatter then
        slider.Text:SetText(string.format("%s: %s", slider.labelPrefix, slider.valueFormatter(value)))
    else
        slider.Text:SetText(tostring(value))
    end
end

local function SetSliderValue(slider, value)
    if not slider then
        return
    end
    slider.isUpdating = true
    slider:SetValue(value)
    slider.isUpdating = false
    UpdateSliderDisplay(slider, value)
end

local function SafeGetSpellTexture(spell)
    if not spell then
        return nil
    end

    if C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(spell)
        if tex then
            return tex
        end
    end

    if type(GetSpellTexture) == "function" then
        local tex = GetSpellTexture(spell)
        if tex then
            return tex
        end
    end

    return nil
end

local function SafeGetSpellName(spellID)
    if not spellID then
        return nil
    end

    if C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(spellID)
        if name then
            return name
        end
    end

    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if info and info.name then
            return info.name
        end
    end

    if type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok and name then
            return name
        end
    end

    return nil
end

local function GetAnchorTarget(name)
    return _G[name] or UIParent
end

local function ResolveIcon(data)
    if data.icon then
        return data.icon
    end

    if data.spellID then
        local icon = SafeGetSpellTexture(data.spellID)
        if icon then
            return icon
        end
    end

    if data.spellName then
        local icon = SafeGetSpellTexture(data.spellName)
        if icon then
            return icon
        end
    end

    return 134400 -- question mark
end

local function ConfigureButton(button, data, cfg)
    local size = cfg.iconSize or DEFAULT_CONFIG.iconSize
    button:SetSize(size, size)
    button.texture:SetTexture(ResolveIcon(data))
    button.label:SetText(data.label or "")
    local labelSize = math.max(8, cfg.labelSize or math.max(12, size * 0.4))
    button.label:SetFont(button.label:GetFont(), labelSize, "OUTLINE")
    button.label:ClearAllPoints()
    button.label:SetPoint("CENTER", button, "CENTER", 0, cfg.labelOffset or 0)

    button.spellID = data.spellID
    button.spellName = data.spellName or SafeGetSpellName(data.spellID) or data.note
    button.note = data.note
end

local function OnEnter(self)
    if not self.spellID and not self.spellName and not self.note then
        return
    end

    GameTooltip_SetDefaultAnchor(GameTooltip, self)
    if self.spellID and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(self.spellID)
    elseif self.spellName then
        GameTooltip:SetText(self.spellName)
    elseif self.note then
        GameTooltip:SetText(self.note)
    end
end

local function OnLeave()
    GameTooltip:Hide()
end

local function CreateIconButton(index, cfg)
    local button = CreateFrame("Button", addonName .. "Icon" .. index, container, BackdropTemplateMixin and "BackdropTemplate" or nil)
    button.texture = button:CreateTexture(nil, "BACKGROUND")
    button.texture:SetAllPoints(true)

    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    button.label:SetPoint("CENTER")
    button.label:SetTextColor(1, 1, 1)

    button:SetScript("OnEnter", OnEnter)
    button:SetScript("OnLeave", OnLeave)

    iconButtons[index] = button
    return button
end

local function ApplyAnchor(cfg)
    local anchor = cfg.anchor or {}
    local point = anchor.point or "CENTER"
    local relative = GetAnchorTarget(anchor.relativeTo)
    local relativePoint = anchor.relativePoint or point
    local x = anchor.x or 0
    local y = anchor.y or 0

    container:ClearAllPoints()
    container:SetPoint(point, relative, relativePoint, x, y)
end

local function LayoutIcons(cfg)
    local spells = cfg.spells or {}
    local count = #spells
    if count == 0 then
        container:SetWidth(cfg.iconSize)
        container:SetHeight(cfg.iconSize)
        for _, btn in ipairs(iconButtons) do
            btn:Hide()
        end
        container:Hide()
        return
    end

    local totalWidth = (cfg.iconSize * count) + (cfg.spacing * (count - 1))
    container:SetSize(totalWidth, cfg.iconSize)
    container:Show()

    for i, data in ipairs(spells) do
        if type(data) == "table" then
            local button = iconButtons[i] or CreateIconButton(i, cfg)
            ConfigureButton(button, data, cfg)
            button:ClearAllPoints()
            if i == 1 then
                button:SetPoint("LEFT", container, "LEFT", 0, 0)
            else
                button:SetPoint("LEFT", iconButtons[i - 1], "RIGHT", cfg.spacing, 0)
            end
            button:Show()
        end
    end

    for i = count + 1, #iconButtons do
        iconButtons[i]:Hide()
    end
end

local function SaveContainerPosition()
    local point, relative, relativePoint, x, y = container:GetPoint(1)
    SpellDisplayConfig.anchor = SpellDisplayConfig.anchor or {}
    SpellDisplayConfig.anchor.point = point
    SpellDisplayConfig.anchor.relativeTo = relative and relative:GetName() or "UIParent"
    SpellDisplayConfig.anchor.relativePoint = relativePoint
    SpellDisplayConfig.anchor.x = x
    SpellDisplayConfig.anchor.y = y
end

local function EndFrameDrag()
    if not container then
        return
    end
    if isDragging then
        container:StopMovingOrSizing()
        SaveContainerPosition()
    end
    isDragging = false
end

local function BeginFrameDrag(self, button)
    if button and button ~= "LeftButton" then
        return
    end
    if SpellDisplayConfig and SpellDisplayConfig.locked then
        return
    end
    container:StartMoving()
    isDragging = true
end

local function InitializeContainer(cfg)
    container = CreateFrame("Frame", addonName .. "Container", UIParent)
    container:SetClampedToScreen(true)
    container:SetMovable(true)
    container:EnableMouse(true)
    container:RegisterForDrag("LeftButton")
    container:SetFrameStrata("MEDIUM")

    dragOverlayFrame = CreateFrame("Frame", nil, container)
    dragOverlayFrame:SetAllPoints(container)
    dragOverlayFrame:SetFrameLevel(container:GetFrameLevel() + 5)
    dragOverlayFrame:EnableMouse(true)
    dragOverlayFrame:RegisterForDrag("LeftButton")
    dragOverlayFrame:Hide()

    dragOverlay = dragOverlayFrame:CreateTexture(nil, "BACKGROUND")
    dragOverlay:SetColorTexture(0, 0, 0, 0.55)
    dragOverlay:SetPoint("TOPLEFT", dragOverlayFrame, "TOPLEFT", -6, 6)
    dragOverlay:SetPoint("BOTTOMRIGHT", dragOverlayFrame, "BOTTOMRIGHT", 6, -6)

    dragLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    dragLabel:SetPoint("BOTTOM", container, "TOP", 0, 4)
    dragLabel:SetText("SpellDisplay")
    dragLabel:Hide()
    lockButton = CreateFrame("Button", addonName .. "LockButton", container, "UIPanelButtonTemplate")
    lockButton:SetSize(56, 20)
    lockButton:SetPoint("TOP", container, "BOTTOM", 0, -8)
    lockButton:SetText("Lock")
    lockButton:Hide()
    lockButton:SetScript("OnClick", function()
        SpellDisplay:SetLocked(true)
        PrintMessage("Display locked.")
    end)

    container:SetScript("OnDragStart", BeginFrameDrag)
    container:SetScript("OnMouseDown", BeginFrameDrag)
    container:SetScript("OnDragStop", EndFrameDrag)
    container:SetScript("OnMouseUp", EndFrameDrag)
    container:SetScript("OnHide", EndFrameDrag)
    container:SetScript("OnUpdate", function()
        if isDragging and not IsMouseButtonDown("LeftButton") then
            EndFrameDrag()
        end
    end)

    dragOverlayFrame:SetScript("OnDragStart", BeginFrameDrag)
    dragOverlayFrame:SetScript("OnMouseDown", BeginFrameDrag)
    dragOverlayFrame:SetScript("OnDragStop", EndFrameDrag)
    dragOverlayFrame:SetScript("OnMouseUp", EndFrameDrag)
    dragOverlayFrame:SetScript("OnHide", EndFrameDrag)

    ApplyAnchor(cfg)
end

local function UpdateDragOverlay(cfg)
    if not dragOverlayFrame then
        return
    end

    local shouldShow = cfg and (cfg.locked == false)
    if shouldShow then
        dragOverlayFrame:Show()
        if dragLabel then
            dragLabel:Show()
        end
        if lockButton then
            lockButton:Show()
        end
    else
        dragOverlayFrame:Hide()
        if dragLabel then
            dragLabel:Hide()
        end
        if lockButton then
            lockButton:Hide()
        end
    end
end

local function EnsureConfigFrame()
    if configFrame then
        return configFrame
    end

    configFrame = CreateFrame("Frame", addonName .. "ConfigFrame", UIParent, "BasicFrameTemplateWithInset")
    configFrame:SetSize(600, 600)
    configFrame:SetPoint("CENTER")
    configFrame:SetFrameStrata("DIALOG")
    configFrame:Hide()

    configFrame.title = configFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    configFrame.title:SetPoint("TOP", 0, -12)
    configFrame.title:SetText("SpellDisplay")

    configFrame.lockButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
    configFrame.lockButton:SetSize(150, 24)
    configFrame.lockButton:SetPoint("TOPLEFT", 20, -34)
    configFrame.lockButton:SetMotionScriptsWhileDisabled(true)
    configFrame.lockButton:SetScript("OnClick", function()
        SpellDisplay:SetLocked(not SpellDisplayConfig.locked)
    end)

    configFrame.visibilityButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
    configFrame.visibilityButton:SetSize(150, 24)
    configFrame.visibilityButton:SetPoint("LEFT", configFrame.lockButton, "RIGHT", 12, 0)
    configFrame.visibilityButton:SetScript("OnClick", function()
        SpellDisplay:ToggleVisibility()
    end)

    local function CreateSlider(name, label, minVal, maxVal, step, formatter, onChanged, anchorFrame, offsetY)
        local slider = CreateFrame("Slider", name, configFrame, "OptionsSliderTemplate")
        slider:SetWidth(360)
        if anchorFrame then
            slider:SetPoint("TOPLEFT", anchorFrame, "BOTTOMLEFT", 0, offsetY or -20)
        else
            slider:SetPoint("TOPLEFT", configFrame.lockButton, "BOTTOMLEFT", 0, -14)
        end
        slider:SetMinMaxValues(minVal, maxVal)
        slider:SetValueStep(step or 1)
        slider:SetObeyStepOnDrag(true)
        slider.labelPrefix = label
        slider.valueFormatter = formatter
        if slider.Low then
            slider.Low:SetText(tostring(minVal))
        end
        if slider.High then
            slider.High:SetText(tostring(maxVal))
        end
        slider:SetScript("OnValueChanged", function(self, value)
            value = math.floor(value + 0.5)
            UpdateSliderDisplay(self, value)
            if self.isUpdating then
                return
            end
            onChanged(value)
        end)
        return slider
    end

    configFrame.iconSizeSlider = CreateSlider(
        addonName .. "IconSizeSlider",
        "Icon Size",
        24,
        96,
        2,
        function(value)
            return string.format("%d px", value)
        end,
        function(value)
            SpellDisplay:SetIconSize(value)
        end,
        configFrame.lockButton,
        -12
    )

    configFrame.labelSizeSlider = CreateSlider(
        addonName .. "LabelSizeSlider",
        "Label Size",
        10,
        32,
        1,
        function(value)
            return string.format("%d px", value)
        end,
        function(value)
            SpellDisplay:SetLabelSize(value)
        end,
        configFrame.iconSizeSlider,
        -28
    )

    configFrame.labelOffsetSlider = CreateSlider(
        addonName .. "LabelOffsetSlider",
        "Label Vertical Offset",
        -20,
        20,
        1,
        function(value)
            return string.format("%+d px", value)
        end,
        function(value)
            SpellDisplay:SetLabelOffset(value)
        end,
        configFrame.labelSizeSlider,
        -28
    )

    configFrame.nameHeader = configFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
configFrame.nameHeader:SetPoint("TOPLEFT", configFrame.labelOffsetSlider, "BOTTOMLEFT", 2, -24)
    configFrame.nameHeader:SetText("Spell Name or ID")

    configFrame.labelHeader = configFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    configFrame.labelHeader:SetPoint("LEFT", configFrame.nameHeader, "RIGHT", 236, 0)
    configFrame.labelHeader:SetText("Label")

    configFrame.scrollFrame = CreateFrame("ScrollFrame", addonName .. "ConfigScroll", configFrame, "UIPanelScrollFrameTemplate")
    configFrame.scrollFrame:SetPoint("TOPLEFT", configFrame.nameHeader, "BOTTOMLEFT", -2, -6)
    configFrame.scrollFrame:SetPoint("BOTTOMRIGHT", -46, 56)

    configFrame.scrollChild = CreateFrame("Frame", nil, configFrame.scrollFrame)
    configFrame.scrollChild:SetSize(1, 1)
    configFrame.scrollFrame:SetScrollChild(configFrame.scrollChild)
    configFrame.rows = {}

    configFrame.addButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
    configFrame.addButton:SetSize(110, 24)
    configFrame.addButton:SetPoint("BOTTOMLEFT", 20, 20)
    configFrame.addButton:SetText("Add Spell Icon")
    configFrame.addButton:SetScript("OnClick", function()
        SpellDisplay:AddSpellEntry()
    end)

    configFrame.closeButton = CreateFrame("Button", nil, configFrame, "UIPanelButtonTemplate")
    configFrame.closeButton:SetSize(80, 22)
    configFrame.closeButton:SetPoint("BOTTOMRIGHT", -20, 20)
    configFrame.closeButton:SetText("Close")
    configFrame.closeButton:SetScript("OnClick", function()
        configFrame:Hide()
    end)

    configFrame.instructions = configFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    configFrame.instructions:SetPoint("BOTTOM", configFrame, "BOTTOM", 0, 48)
    configFrame.instructions:SetJustifyH("CENTER")
    configFrame.instructions:SetWidth(360)
    configFrame.instructions:SetText("Enter a spell name (or ID) plus short label text, then click outside the box to apply. Type \\n (or |n) in the label to force a line break. Use the sliders above to adjust icon/label size or vertical offset.")

    local cfg = EnsureConfig()
    SetSliderValue(configFrame.iconSizeSlider, cfg.iconSize or DEFAULT_CONFIG.iconSize)
    SetSliderValue(configFrame.labelSizeSlider, cfg.labelSize or DEFAULT_CONFIG.labelSize)
    SetSliderValue(configFrame.labelOffsetSlider, cfg.labelOffset or DEFAULT_CONFIG.labelOffset)
    UpdateConfigFrameState()

    return configFrame
end

local function ToggleConfigFrame()
    local frame = EnsureConfigFrame()
    if frame:IsShown() then
        frame:Hide()
    else
        SpellDisplay:RefreshConfigUI()
        frame:Show()
    end
end

local function MinimapButton_UpdatePosition(cfg)
    if not minimapButton or not cfg then
        return
    end

    local angle = math.rad(cfg.minimap.angle or DEFAULT_CONFIG.minimap.angle)
    local baseRadius = Minimap:GetWidth() / 2
    local edgeRadius = minimapButton:GetWidth() / 2
    local offset = cfg.minimap.radius or 0
    local radius = baseRadius + edgeRadius + offset
    local cos = math.cos(angle)
    local sin = math.sin(angle)

    minimapButton:SetPoint(
        "CENTER",
        Minimap,
        "CENTER",
        cos * radius,
        sin * radius
    )
end

local function MinimapButton_OnDragStart()
    minimapButton:SetScript("OnUpdate", function(btn)
        local mx, my = Minimap:GetCenter()
        local px, py = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        px = px / scale
        py = py / scale

        local angle = math.deg(math.atan2(py - my, px - mx))
        SpellDisplayConfig.minimap.angle = angle
        MinimapButton_UpdatePosition(SpellDisplayConfig)
    end)
end

local function MinimapButton_OnDragStop()
    minimapButton:SetScript("OnUpdate", nil)
    MinimapButton_UpdatePosition(SpellDisplayConfig)
end

local function CreateMinimapButton(cfg)
    if minimapButton then
        return
    end

    minimapButton = CreateFrame("Button", addonName .. "MinimapButton", Minimap)
    minimapButton:SetSize(28, 28)
    minimapButton:SetFrameStrata("MEDIUM")
    minimapButton:SetClampedToScreen(true)

    local icon = minimapButton:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(135907) -- Flash Heal icon
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    minimapButton.icon = icon

    if icon.AddMaskTexture then
        local mask = minimapButton:CreateMaskTexture(nil, "BACKGROUND")
        mask:SetTexture("Interface\\Buttons\\WHITE8X8")
        mask:SetAllPoints(minimapButton)
        icon:AddMaskTexture(mask)
        minimapButton.mask = mask
    end

    local highlight = minimapButton:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetColorTexture(1, 1, 1, 0.2)
    highlight:SetAllPoints(minimapButton)

    minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimapButton:RegisterForDrag("LeftButton")
    minimapButton:SetScript("OnDragStart", MinimapButton_OnDragStart)
    minimapButton:SetScript("OnDragStop", MinimapButton_OnDragStop)
    minimapButton:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            SpellDisplay:SetLocked(not SpellDisplayConfig.locked)
            PrintMessage(string.format("Display %s.", SpellDisplayConfig.locked and "locked" or "unlocked (drag the overlay to move)"))
        else
            ToggleConfigFrame()
        end
    end)
    minimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("SpellDisplay")
        GameTooltip:AddLine("Left-click: Open settings", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click: Lock/unlock frame", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Drag: Move button", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    minimapButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    MinimapButton_UpdatePosition(cfg)
    minimapButton:Show()
end

function SpellDisplay:UpdateMinimapButton()
    local cfg = EnsureConfig()
    if cfg.minimap.hide then
        if minimapButton then
            minimapButton:Hide()
        end
        return
    end

    if not minimapButton then
        CreateMinimapButton(cfg)
    end

    MinimapButton_UpdatePosition(cfg)
    minimapButton:Show()
end

local function AcquireConfigRow(index)
    local frame = configFrame or EnsureConfigFrame()
    if frame.rows[index] then
        return frame.rows[index]
    end

    local row = CreateFrame("Frame", nil, frame.scrollChild)
    row:SetHeight(CONFIG_ROW_HEIGHT)

    row.nameBox = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.nameBox:SetSize(210, 22)
    row.nameBox:SetAutoFocus(false)
    row.nameBox:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.nameBox:SetScript("OnEnterPressed", function(edit)
        edit:ClearFocus()
    end)
    row.nameBox:SetScript("OnEditFocusLost", function(edit)
        SpellDisplay:UpdateSpellEntryName(row.index, edit:GetText())
    end)

    row.labelBox = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.labelBox:SetSize(90, 22)
    row.labelBox:SetAutoFocus(false)
    row.labelBox:SetPoint("LEFT", row.nameBox, "RIGHT", 8, 0)
    row.labelBox:SetScript("OnEnterPressed", function(edit)
        edit:ClearFocus()
    end)
    row.labelBox:SetScript("OnEditFocusLost", function(edit)
        SpellDisplay:UpdateSpellEntryLabel(row.index, edit:GetText())
    end)

    row.removeButton = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.removeButton:SetSize(24, 22)
    row.removeButton:SetPoint("LEFT", row.labelBox, "RIGHT", 8, 0)
    row.removeButton:SetText("X")
    row.removeButton:SetScript("OnClick", function()
        SpellDisplay:RemoveSpellEntry(row.index)
    end)

    frame.rows[index] = row
    return row
end

function SpellDisplay:RefreshConfigUI()
    if not configFrame then
        return
    end

    local cfg = EnsureConfig()
    UpdateConfigFrameState()
    SetSliderValue(configFrame.iconSizeSlider, cfg.iconSize or DEFAULT_CONFIG.iconSize)
    SetSliderValue(configFrame.labelSizeSlider, cfg.labelSize or DEFAULT_CONFIG.labelSize)
    SetSliderValue(configFrame.labelOffsetSlider, cfg.labelOffset or DEFAULT_CONFIG.labelOffset)

    local spells = cfg.spells or {}
    for i, entry in ipairs(spells) do
        local row = AcquireConfigRow(i)
        row.index = i
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", configFrame.scrollChild, "TOPLEFT", 0, -((i - 1) * CONFIG_ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", configFrame.scrollChild, "TOPRIGHT", 0, -((i - 1) * CONFIG_ROW_HEIGHT))
        row.nameBox:SetText(FormatSpellInput(entry))
        row.labelBox:SetText(FormatLabelInput(entry))
        row:Show()
    end

    if configFrame.rows then
        for i = #spells + 1, #configFrame.rows do
            if configFrame.rows[i] then
                configFrame.rows[i]:Hide()
            end
        end
    end

    local height = math.max(#spells * CONFIG_ROW_HEIGHT, configFrame.scrollFrame:GetHeight())
    configFrame.scrollChild:SetHeight(height)
end

function SpellDisplay:AddSpellEntry()
    local cfg = EnsureConfig()
    table.insert(cfg.spells, { spellName = "", label = "" })
    self:Refresh()
    self:RefreshConfigUI()
end

function SpellDisplay:UpdateSpellEntryName(index, text)
    local cfg = EnsureConfig()
    local entry = cfg.spells and cfg.spells[index]
    if not entry then
        return
    end
    SetEntrySpellSource(entry, text)
    self:Refresh()
    self:RefreshConfigUI()
end

function SpellDisplay:UpdateSpellEntryLabel(index, text)
    local cfg = EnsureConfig()
    local entry = cfg.spells and cfg.spells[index]
    if not entry then
        return
    end
    SetEntryLabel(entry, text)
    self:Refresh()
    self:RefreshConfigUI()
end

function SpellDisplay:RemoveSpellEntry(index)
    local cfg = EnsureConfig()
    if not cfg.spells then
        return
    end
    table.remove(cfg.spells, index)
    self:Refresh()
    self:RefreshConfigUI()
end

function SpellDisplay:Refresh()
    local cfg = EnsureConfig()

    if not container then
        InitializeContainer(cfg)
    end

    if cfg.hidden then
        container:Hide()
    else
        container:Show()
        ApplyAnchor(cfg)
        LayoutIcons(cfg)
        UpdateDragOverlay(cfg)
    end

    SpellDisplay:UpdateMinimapButton()
end

function SpellDisplay:ResetToDefaults()
    SpellDisplayCharacterConfig = CopyTable(DEFAULT_CONFIG)
    SpellDisplayConfig = SpellDisplayCharacterConfig
    self:Refresh()
    self:RefreshConfigUI()
end

function SpellDisplay:SetLocked(state)
    local cfg = EnsureConfig()
    cfg.locked = state and true or false
    UpdateDragOverlay(cfg)
    UpdateConfigFrameState()
end

function SpellDisplay:ToggleVisibility()
    local cfg = EnsureConfig()
    cfg.hidden = not cfg.hidden
    if cfg.hidden then
        container:Hide()
    else
        container:Show()
        self:Refresh()
    end
    UpdateConfigFrameState()
end

function SpellDisplay:SetIconSize(value)
    local cfg = EnsureConfig()
    local size = math.floor(tonumber(value) or DEFAULT_CONFIG.iconSize)
    size = math.max(24, math.min(96, size))
    if cfg.iconSize ~= size then
        cfg.iconSize = size
        self:Refresh()
    end
    SetSliderValue(configFrame and configFrame.iconSizeSlider, size)
end

function SpellDisplay:SetLabelSize(value)
    local cfg = EnsureConfig()
    local size = math.floor(tonumber(value) or DEFAULT_CONFIG.labelSize)
    size = math.max(10, math.min(32, size))
    if cfg.labelSize ~= size then
        cfg.labelSize = size
        self:Refresh()
    end
    SetSliderValue(configFrame and configFrame.labelSizeSlider, size)
end

function SpellDisplay:SetLabelOffset(value)
    local cfg = EnsureConfig()
    local offset = math.floor(tonumber(value) or DEFAULT_CONFIG.labelOffset)
    offset = math.max(-20, math.min(20, offset))
    if cfg.labelOffset ~= offset then
        cfg.labelOffset = offset
        self:Refresh()
    end
    SetSliderValue(configFrame and configFrame.labelOffsetSlider, offset)
end

local slashRegistered = false

local function RegisterSlashCommands()
    if slashRegistered then
        return
    end

    if type(SlashCmdList) ~= "table" then
        _G.SlashCmdList = _G.SlashCmdList or {}
        SlashCmdList = _G.SlashCmdList
    end

    if type(SlashCmdList) ~= "table" then
        return -- cannot register yet; will retry on next event
    end

    SLASH_SPELLDISPLAY1 = "/spelldisplay"
    SLASH_SPELLDISPLAY2 = "/spdisp"
    SlashCmdList.SPELLDISPLAY = function(msg)
        msg = (msg or ""):lower():match("^%s*(.-)%s*$")
        if msg == "reset" then
            SpellDisplay:ResetToDefaults()
            PrintMessage("Configuration reset to defaults for this character.")
        elseif msg == "show" or msg == "refresh" or msg == "" then
            SpellDisplay:Refresh()
            local cfg = EnsureConfig()
            PrintMessage(string.format("Display refreshed. Icons configured: %d.", #cfg.spells))
        elseif msg == "lock" then
            SpellDisplay:SetLocked(true)
            PrintMessage("Display locked. Use /spelldisplay unlock to move it again.")
        elseif msg == "unlock" then
            SpellDisplay:SetLocked(false)
            PrintMessage("Display unlocked. Drag the overlay to move it.")
        elseif msg == "config" or msg == "options" then
            ToggleConfigFrame()
        elseif msg == "status" then
            local cfg = EnsureConfig()
            PrintMessage(string.format("Locked: %s | Icons: %d | Anchor: %s -> %s (%d, %d)",
                cfg.locked and "Yes" or "No",
                #cfg.spells,
                cfg.anchor.point or "CENTER",
                cfg.anchor.relativePoint or "CENTER",
                cfg.anchor.x or 0,
                cfg.anchor.y or 0
            ))
        else
            PrintMessage("Commands: /spelldisplay [show|reset|lock|unlock|status|config]")
        end
    end

    slashRegistered = true
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            EnsureConfig()
            RegisterSlashCommands()
            PrintMessage("Loaded. Use /spelldisplay to configure.")
        end
        return
    end

    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        if not slashRegistered then
            RegisterSlashCommands()
        end
        SpellDisplay:Refresh()
        if event == "PLAYER_LOGIN" then
            self:UnregisterEvent("PLAYER_LOGIN")
        end
    end
end)

local function LateInitialize()
    if not slashRegistered then
        RegisterSlashCommands()
        PrintMessage("Late init: slash commands registered.")
    end
    SpellDisplay:Refresh()
end

if C_Timer and C_Timer.After then
    C_Timer.After(3, LateInitialize)
end
