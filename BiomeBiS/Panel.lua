local _, addon = ...

local iconTexture = "Interface\\Icons\\INV_Sword_39"
local liveTab = { name = "Current location" }
local zoneTab = { name = "Zone-specific" }
local listWidth, rowHeight, headerHeight = 366, 26, 24
local requestedItems = {}
local zoneNames = {}
for name in pairs(addon.zoneItemsByArea) do
    zoneNames[#zoneNames + 1] = name
end
table.sort(zoneNames)

local selected = liveTab
local catalog, readout, openGroup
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
        openGroup = nil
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

local function NewItemRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(listWidth - 12, rowHeight - 2)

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

local function AddZoneGroups(groups, areas, oncePerItem)
    local addedItems = {}
    for _, area in ipairs(areas) do
        local items = {}
        for _, item in ipairs(addon.zoneItemsByArea[area] or {}) do
            if not oncePerItem or not addedItems[item[1]] then
                items[#items + 1] = item
                addedItems[item[1]] = true
            end
        end
        if #items > 0 then
            groups[#groups + 1] = { key = "zone:" .. area, name = area, items = items }
        end
    end
end

local function CatalogGroups()
    local groups = {}
    if selected == zoneTab then
        AddZoneGroups(groups, zoneNames, false)
    elseif selected == liveTab then
        local currentBiomes, currentAreas = addon.GetLiveCatalogAreas()
        local activeBiomes = {}
        for _, name in ipairs(currentBiomes) do
            activeBiomes[name] = true
        end
        for _, biome in ipairs(addon.biomes) do
            if activeBiomes[biome.name] then
                groups[#groups + 1] = { key = biome.name, name = biome.name, items = biome.items }
            end
        end
        AddZoneGroups(groups, currentAreas, true)
    else
        groups[1] = { key = selected.name, name = selected.name, items = selected.items }
    end
    return groups
end

local function IsRequirementRed(color)
    return color and color.r >= 0.9 and color.g <= 0.25 and color.b <= 0.25
end

local function HasUnmetRequirement(itemID)
    -- Use the client's colors on requirement and equipment-type lines.
    local tooltip = C_TooltipInfo.GetItemByID(itemID)
    local lineType = Enum.TooltipDataLineType
    for _, line in ipairs(tooltip and tooltip.lines or {}) do
        if (line.type == lineType.UsageRequirement or line.type == lineType.EquipSlot)
            and (IsRequirementRed(line.leftColor) or IsRequirementRed(line.rightColor)) then
            return true
        end
    end
    return false
end

local function ItemEntry(item, level, class)
    local itemID = item[1]
    local name, _, _, itemLevel, requiredLevel = C_Item.GetItemInfo(itemID)
    if not name and not requestedItems[itemID] then
        requestedItems[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
    requiredLevel = requiredLevel or item[3]
    local unusable = (requiredLevel ~= nil and level < requiredLevel)
        or (item.requiredClass ~= nil and item.requiredClass ~= class)
        or (name ~= nil and HasUnmetRequirement(itemID))
    return { item = item, itemLevel = itemLevel or item.itemLevel, unusable = unusable }
end

local function ByItemLevel(left, right)
    local leftLevel, rightLevel = left.itemLevel or 0, right.itemLevel or 0
    if leftLevel ~= rightLevel then
        return leftLevel > rightLevel
    end
    if left.item[2] ~= right.item[2] then
        return left.item[2] < right.item[2]
    end
    return left.item[1] < right.item[1]
end

local function SortedGroups()
    local groups, entriesByID, unavailable, unavailableIDs = {}, {}, {}, {}
    local level = UnitLevel("player")
    local _, class = UnitClass("player")
    for _, group in ipairs(CatalogGroups()) do
        local entries = {}
        for _, item in ipairs(group.items) do
            local id = item[1]
            local entry = entriesByID[id] or ItemEntry(item, level, class)
            entriesByID[id] = entry
            if not entry.unusable then
                entries[#entries + 1] = entry
            elseif not unavailableIDs[id] then
                unavailable[#unavailable + 1] = entry
                unavailableIDs[id] = true
            end
        end
        if #entries > 0 then
            table.sort(entries, ByItemLevel)
            groups[#groups + 1] = { key = group.key, name = group.name, entries = entries }
        end
    end
    if #unavailable > 0 then
        table.sort(unavailable, ByItemLevel)
        groups[#groups + 1] = { key = "unavailable", name = "Unavailable", entries = unavailable }
    end
    return groups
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

local function ScrollTo(offset)
    local maximum = math.max(0, catalog.list:GetHeight() - catalog.scroll:GetHeight())
    catalog.scroll:SetVerticalScroll(math.min(maximum, offset))
end

local function NewSectionHeader(parent)
    local header = CreateFrame("Button", nil, parent)
    header:SetSize(listWidth, headerHeight - 2)

    local background = header:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.52, 0.45, 0.29, 0.18)
    local highlight = header:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(0.74, 0.63, 0.41, 0.22)

    local toggle = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    toggle:SetPoint("LEFT", 7, 0)
    toggle:SetWidth(10)
    header.toggle = toggle

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 24, 0)
    title:SetWidth(listWidth - 66)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    header.title = title

    local count = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    count:SetPoint("RIGHT", -7, 0)
    header.count = count

    header:SetScript("OnClick", function(self)
        openGroup = not self.expanded and self.groupKey or false
        addon.RefreshPanel()
        if self.expanded then
            ScrollTo(self.offset)
        end
    end)
    return header
end

local function PlaceRow(row, indent, offset)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", catalog.list, "TOPLEFT", indent, -offset)
    row:Show()
end

local function RenderItemRow(row, entry, offset)
    local item = entry.item
    local itemChanged = row.item ~= item
    row.item = item
    row.icon:SetTexture(C_Item.GetItemIconByID(item[1]) or 134400)
    row.icon:SetDesaturated(entry.unusable)
    row.icon:SetAlpha(entry.unusable and 0.5 or 1)
    row.name:SetText(item[2])
    local quality = C_Item.GetItemQualityByID(item[1])
    local color = quality and ITEM_QUALITY_COLORS[quality]
    if entry.unusable then
        row.name:SetTextColor(0.52, 0.52, 0.52)
    elseif color then
        row.name:SetTextColor(color.r, color.g, color.b)
    else
        row.name:SetTextColor(1, 1, 1)
    end
    row.name:SetWidth(listWidth - (entry.itemLevel and 86 or 50))
    row.detail:SetText(entry.itemLevel and ("iLvl " .. entry.itemLevel) or "")
    PlaceRow(row, 12, offset)
    if itemChanged and GameTooltip:IsOwned(row) then
        ShowItem(row)
    end
end

local function RenderGroups(groups)
    local knownGroups = {}
    for _, group in ipairs(groups) do
        knownGroups[group.key] = true
    end
    if openGroup and not knownGroups[openGroup] then
        openGroup = nil
    end
    local expandedKey = openGroup
    local availableCount = #groups - (knownGroups.unavailable and 1 or 0)
    if expandedKey == nil and availableCount == 1 then
        expandedKey = groups[1].key
    end

    local offset, rowIndex = 0, 0
    for index, group in ipairs(groups) do
        local header = catalog.headers[index]
        if not header then
            header = NewSectionHeader(catalog.list)
            catalog.headers[index] = header
        end
        header.groupKey = group.key
        header.expanded = group.key == expandedKey
        header.offset = offset
        header.toggle:SetText(header.expanded and "-" or "+")
        header.title:SetText(group.name)
        header.count:SetText(#group.entries)
        PlaceRow(header, 0, offset)
        offset = offset + headerHeight

        if header.expanded then
            for _, entry in ipairs(group.entries) do
                rowIndex = rowIndex + 1
                local row = catalog.rows[rowIndex]
                if not row then
                    row = NewItemRow(catalog.list)
                    catalog.rows[rowIndex] = row
                end
                RenderItemRow(row, entry, offset)
                offset = offset + rowHeight
            end
        end
    end
    for index = #groups + 1, #catalog.headers do
        catalog.headers[index]:Hide()
    end
    for index = rowIndex + 1, #catalog.rows do
        catalog.rows[index]:Hide()
    end
    catalog.empty:SetShown(#groups == 0)
    catalog.list:SetHeight(math.max(1, offset))
    ScrollTo(catalog.scroll:GetVerticalScroll())
end

function addon.RefreshPanel()
    local live, area, preview = addon.LocationText()
    if readout then
        RefreshReadout(live, preview)
    end
    if not catalog or not catalog:IsShown() then
        return
    end

    catalog.location:SetText(preview and "Previewing bag and bank highlights" or area or "Unknown location")
    catalog.reset:SetShown(preview ~= nil)
    RenderGroups(SortedGroups())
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
    local highlightColor = Settings.RegisterAddOnSetting(settingsCategory, "BIOMEBIS_highlightColor", "highlightColor",
        addon.settings, Settings.VarType.String, "Highlight color", addon.defaultHighlightColor)
    highlightColor:SetValueChangedCallback(addon.RefreshHighlightColor)
    Settings.CreateColorSwatch(settingsCategory, highlightColor, "Set the outline color for matching item slots and tooltips.")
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
    catalog:SetSize(402, 324)
    catalog:SetPoint("CENTER", UIParent, "CENTER", -145, 45)
    catalog:SetClampedToScreen(true)
    catalog:SetMovable(true)
    catalog:EnableMouse(true)
    catalog:RegisterForDrag("LeftButton")
    catalog:SetScript("OnDragStart", catalog.StartMoving)
    catalog:SetScript("OnDragStop", catalog.StopMovingOrSizing)
    catalog:Hide()
    catalog.TitleText:SetText("Biome BiS")
    catalog.rows, catalog.headers = {}, {}
    tinsert(UISpecialFrames, catalog:GetName())

    local picker = CreateFrame("DropdownButton", nil, catalog, "WowStyle1DropdownTemplate")
    picker:SetPoint("TOPLEFT", 14, -30)
    picker:SetWidth(184)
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
    location:SetWidth(listWidth)
    location:SetJustifyH("LEFT")
    location:SetWordWrap(false)
    catalog.location = location

    local divider = catalog:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.55, 0.58, 0.54, 0.25)
    divider:SetPoint("TOPLEFT", 14, -74)
    divider:SetSize(listWidth + 4, 1)

    catalog.scroll, catalog.list = MakeItemList(catalog)
    local empty = catalog:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("TOPLEFT", catalog.scroll, "TOPLEFT", 3, -6)
    empty:SetText("No catalog items match.")
    catalog.empty = empty

    catalog:SetScript("OnShow", addon.RefreshPanel)
    catalog:SetScript("OnHide", function()
        SelectTab(liveTab)
    end)
    catalog:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    catalog:RegisterEvent("PLAYER_LEVEL_UP")
    catalog:RegisterEvent("SKILL_LINES_CHANGED")
    catalog:SetScript("OnEvent", function(self, event, itemID, success)
        if event == "ITEM_DATA_LOAD_RESULT" and (not success or not requestedItems[itemID]) then
            return
        end
        if self:IsShown() and not self.refreshQueued then
            self.refreshQueued = true
            C_Timer.After(0, function()
                self.refreshQueued = false
                addon.RefreshPanel()
            end)
        end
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
    addon.RefreshHighlightColor()
    RegisterSettings()

    local button = CreateFrame("Button", "BiomeBiSMinimapButton", Minimap)
    button:SetSize(30, 30)
    button:SetPoint("BOTTOMRIGHT", Minimap, "BOTTOMRIGHT", -9, 9)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetNormalTexture(iconTexture)
    button:GetNormalTexture():ClearAllPoints()
    button:GetNormalTexture():SetPoint("CENTER")
    button:GetNormalTexture():SetSize(22, 22)
    button:GetNormalTexture():SetTexCoord(0.17, 0.83, 0.12, 0.78)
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
