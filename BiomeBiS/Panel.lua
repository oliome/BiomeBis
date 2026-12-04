local _, addon = ...

local iconTexture = "Interface\\Icons\\Spell_Nature_Rejuvenation"
local liveTab = { name = "Current location" }
local zoneTab = { name = "Zone-specific", items = addon.zoneItems }
local listWidth, rowHeight, columnGap = 484, 26, 12
local selected = liveTab
local catalog, readout
local settingsCategory, visibilitySetting

local function NewButton(parent, label, width, action)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(label)
    button:SetScript("OnClick", action)
    return button
end

local function SelectTab(tab)
    local changed = selected ~= tab
    selected = tab
    if changed and catalog then
        catalog.scroll:SetVerticalScroll(0)
        catalog.picker:SignalUpdate()
    end
    addon.SetPreview(tab.itemIDs and tab or nil)
end

local function ShowItem(row)
    local item = row.item
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. item[1])
    if not GameTooltip:IsShown() then
        GameTooltip:SetText(item[2])
    end
    if item[4] then
        GameTooltip:AddLine(table.concat(item[4], ", "), 0.49, 0.9, 0.73, true)
    elseif item[5] then
        GameTooltip:AddLine("Part of the 4-piece " .. item[5] .. " bonus.", 0.49, 0.9, 0.73, true)
    end
    GameTooltip:Show()
end

local function NewItemRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    local columnWidth = (listWidth - columnGap) / 2
    local offset = index - 1
    row:SetPoint("TOPLEFT", (offset % 2) * (columnWidth + columnGap), -math.floor(offset / 2) * rowHeight)
    row:SetSize(columnWidth, rowHeight - 2)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(0.36, 0.65, 0.56, 0.16)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(21, 21)
    icon:SetPoint("LEFT", 2, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row.name = name

    local detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    detail:SetPoint("RIGHT", -4, 0)
    row.detail = detail

    row:SetScript("OnEnter", ShowItem)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnHide", function()
        if GameTooltip:IsOwned(row) then
            GameTooltip:Hide()
        end
    end)
    return row
end

local function VisibleItems()
    if selected.items then
        return selected.items
    end
    local items, added = {}, {}
    for _, biome in ipairs(addon.biomes) do
        for _, item in ipairs(biome.items) do
            if not added[item[1]] and addon.IsMatchingItem(item[1]) then
                added[item[1]] = true
                items[#items + 1] = item
            end
        end
    end
    for _, item in ipairs(addon.zoneItems) do
        if not added[item[1]] and addon.IsMatchingItem(item[1]) then
            added[item[1]] = true
            items[#items + 1] = item
        end
    end
    table.sort(items, function(left, right)
        if left[2] == right[2] then
            return (left[3] or 0) < (right[3] or 0)
        end
        return left[2] < right[2]
    end)
    return items
end

local function AnchorReadout()
    local position = addon.settings.readoutPosition
    readout:ClearAllPoints()
    if type(position) == "table"
        and type(position.x) == "number" and position.x >= 0 and position.x <= 1
        and type(position.y) == "number" and position.y >= 0 and position.y <= 1 then
        readout:SetPoint("CENTER", UIParent, "BOTTOMLEFT", position.x * UIParent:GetWidth(), position.y * UIParent:GetHeight())
    else
        readout:SetPoint("TOP", Minimap, "BOTTOM", 0, -29)
    end
end

local function StopReadoutDrag(self)
    if not self.dragging then
        return
    end
    self.dragging = false
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local width, height = UIParent:GetSize()
    if x and y and width > 0 and height > 0 then
        addon.settings.readoutPosition = {
            x = math.min(1, math.max(0, x / width)),
            y = math.min(1, math.max(0, y / height)),
        }
        AnchorReadout()
    end
end

local function RefreshReadout(live, preview)
    local unlocked = addon.settings.readoutLocked == false
    local visible = addon.settings.showReadout ~= false
    if not unlocked or not visible then
        StopReadoutDrag(readout)
    end
    readout:EnableMouse(unlocked)
    readout.grip:SetShown(unlocked)
    readout.text:SetText(live)
    readout:SetWidth(math.min(250, math.max(38, readout.text:GetUnboundedStringWidth() + 14)))
    readout:SetShown(visible)
    readout.reset:SetShown(preview ~= nil)

    if preview then
        readout.reset:ClearAllPoints()
        local right = readout:GetRight()
        if right and UIParent:GetWidth() - right < 54 then
            readout.reset:SetPoint("RIGHT", readout, "LEFT", -3, 0)
        else
            readout.reset:SetPoint("LEFT", readout, "RIGHT", 3, 0)
        end
    end
end

function addon.RefreshPanel()
    local live, area, preview = addon.LocationText()
    if readout then
        RefreshReadout(live, preview)
    end
    if not catalog or not catalog:IsShown() then
        return
    end

    local location = area and area .. "  ·  " .. live or live
    catalog.location:SetText(preview and "Previewing bag and bank highlights" or location)
    catalog.reset:SetShown(preview ~= nil)
    local items = VisibleItems()
    catalog.empty:SetShown(#items == 0)
    for index, item in ipairs(items) do
        local row = catalog.rows[index]
        if not row then
            row = NewItemRow(catalog.list, index)
            catalog.rows[index] = row
        end
        row.item = item
        row.icon:SetTexture(C_Item.GetItemIconByID(item[1]) or 134400)
        row.name:SetText(item[2])
        local quality = C_Item.GetItemQualityByID(item[1])
        local color = quality and ITEM_QUALITY_COLORS[quality]
        if color then
            row.name:SetTextColor(color.r, color.g, color.b)
        else
            row.name:SetTextColor(1, 1, 1)
        end
        local previous, following = items[index - 1], items[index + 1]
        local showLevel = item[3] and ((previous and previous[2] == item[2]) or (following and following[2] == item[2]))
        row.name:SetWidth((listWidth - columnGap) / 2 - (showLevel and 75 or 37))
        row.detail:SetText(showLevel and ("Lv. " .. item[3]) or "")
        row:Show()
    end
    for index = #items + 1, #catalog.rows do
        catalog.rows[index]:Hide()
    end
    local contentHeight = math.max(1, math.ceil(#items / 2) * rowHeight)
    catalog.list:SetHeight(contentHeight)
    local maximumOffset = math.max(0, contentHeight - catalog.scroll:GetHeight())
    if catalog.scroll:GetVerticalScroll() > maximumOffset then
        catalog.scroll:SetVerticalScroll(maximumOffset)
    end
end

local function OpenSettings()
    Settings.OpenToCategory(settingsCategory:GetID())
end

local function RegisterSettings()
    settingsCategory = Settings.RegisterVerticalLayoutCategory("Biome BiS")
    local function AddCheckbox(key, label, tooltip)
        local setting = Settings.RegisterAddOnSetting(settingsCategory, "BIOMEBIS_" .. key, key,
            addon.settings, Settings.VarType.Boolean, label, true)
        setting:SetValueChangedCallback(addon.RefreshPanel)
        Settings.CreateCheckbox(settingsCategory, setting, tooltip)
        return setting
    end
    visibilitySetting = AddCheckbox("showReadout", "Show biome indicator", "Display your current biome on screen.")
    AddCheckbox("readoutLocked", "Lock biome indicator", "Uncheck to drag the indicator. Its position is saved.")
    Settings.RegisterAddOnCategory(settingsCategory)
end

local function MakeItemList(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -78)
    scroll:SetSize(listWidth, rowHeight * 9)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(listWidth, 1)
    scroll:SetScrollChild(child)
    return scroll, child
end

local function CreateCatalog()
    catalog = CreateFrame("Frame", "BiomeBiSCatalog", UIParent, "BasicFrameTemplateWithInset")
    catalog:SetSize(520, 324)
    catalog:SetPoint("CENTER", UIParent, "CENTER", -145, 45)
    catalog:SetClampedToScreen(true)
    catalog:SetMovable(true)
    catalog:EnableMouse(true)
    catalog:RegisterForDrag("LeftButton")
    catalog:SetScript("OnDragStart", catalog.StartMoving)
    catalog:SetScript("OnDragStop", catalog.StopMovingOrSizing)
    catalog:Hide()
    catalog.TitleText:SetText("Biome BiS")
    catalog.rows = {}
    tinsert(UISpecialFrames, catalog:GetName())

    local picker = CreateFrame("DropdownButton", nil, catalog, "WowStyle1DropdownTemplate")
    picker:SetPoint("TOPLEFT", 14, -30)
    picker:SetWidth(206)
    picker:SetupMenu(function(_, menu)
        local function IsSelected(tab)
            return selected == tab
        end
        menu:CreateRadio(liveTab.name, IsSelected, SelectTab, liveTab)
        menu:CreateDivider()
        for _, biome in ipairs(addon.biomes) do
            menu:CreateRadio(biome.name, IsSelected, SelectTab, biome)
        end
        menu:CreateDivider()
        menu:CreateRadio(zoneTab.name, IsSelected, SelectTab, zoneTab)
    end)
    catalog.picker = picker

    local settingsButton = NewButton(catalog, "Settings", 70, OpenSettings)
    settingsButton:SetPoint("TOPRIGHT", -14, -31)
    catalog.reset = NewButton(catalog, "Reset to live", 93, function() SelectTab(liveTab) end)
    catalog.reset:SetPoint("LEFT", picker, "RIGHT", 7, 0)

    local location = catalog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    location:SetPoint("TOPLEFT", 16, -60)
    location:SetWidth(482)
    location:SetJustifyH("LEFT")
    location:SetWordWrap(false)
    catalog.location = location

    local divider = catalog:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.55, 0.58, 0.54, 0.25)
    divider:SetPoint("TOPLEFT", 14, -74)
    divider:SetSize(490, 1)

    catalog.scroll, catalog.list = MakeItemList(catalog)
    local empty = catalog:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("TOPLEFT", catalog.scroll, "TOPLEFT", 3, -6)
    empty:SetText("No catalog items match.")
    catalog.empty = empty

    catalog:SetScript("OnShow", addon.RefreshPanel)
    catalog:SetScript("OnHide", function()
        SelectTab(liveTab)
    end)
end

local function ToggleCatalog()
    if not catalog then
        CreateCatalog()
    end
    catalog:SetShown(not catalog:IsShown())
end

local function CreateReadout()
    readout = CreateFrame("Frame", "BiomeBiSReadout", UIParent)
    readout:SetSize(100, 20)
    readout:SetClampedToScreen(true)
    readout:SetMovable(true)
    readout:RegisterForDrag("LeftButton")
    AnchorReadout()

    local grip = readout:CreateTexture(nil, "BACKGROUND")
    grip:SetAllPoints()
    grip:SetColorTexture(0.07, 0.18, 0.15, 0.86)
    readout.grip = grip

    local text = readout:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", 7, 0)
    text:SetPoint("RIGHT", -7, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    text:SetText("Unknown")
    readout.text = text
    readout.reset = NewButton(readout, "Reset", 47, function() SelectTab(liveTab) end)
    readout.reset:SetHeight(18)
    readout.reset:Hide()

    readout:SetScript("OnDragStart", function(self)
        if addon.settings.readoutLocked == false then
            self.dragging = true
            self:StartMoving()
        end
    end)
    readout:SetScript("OnDragStop", function(self)
        StopReadoutDrag(self)
        addon.RefreshPanel()
    end)
    readout:SetScript("OnHide", StopReadoutDrag)
    UIParent:HookScript("OnSizeChanged", function()
        if not readout.dragging then
            AnchorReadout()
        end
    end)
end

function addon.CreateMinimapControls()
    CreateReadout()
    RegisterSettings()

    local button = CreateFrame("Button", "BiomeBiSMinimapButton", Minimap)
    button:SetSize(30, 30)
    button:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -9, 9)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetNormalTexture(iconTexture)
    button:GetNormalTexture():ClearAllPoints()
    button:GetNormalTexture():SetPoint("CENTER")
    button:GetNormalTexture():SetSize(19, 19)
    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetSize(52, 52)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            visibilitySetting:SetValue(addon.settings.showReadout == false, true)
        else
            ToggleCatalog()
        end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Biome BiS")
        GameTooltip:AddLine("Left-click to open the catalog.", 1, 1, 1)
        GameTooltip:AddLine("Right-click to show or hide the biome readout.", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    SLASH_BIOMEBIS1 = "/biomebis"
    SlashCmdList.BIOMEBIS = function(input)
        if input == "show" or input == "hide" then
            visibilitySetting:SetValue(input == "show", true)
        elseif input == "reset" then
            SelectTab(liveTab)
        elseif input == "settings" then
            OpenSettings()
        else
            ToggleCatalog()
        end
    end
    addon.RefreshPanel()
end
