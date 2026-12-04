local _, addon = ...

local iconTexture = "Interface\\Icons\\Spell_Nature_Rejuvenation"
local liveTab = { name = "Current location" }
local zoneTab = { name = "Zone-specific", items = addon.zoneItems }
local selected = liveTab
local catalog, readout

local function NewButton(parent, label, width, action)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(label)
    button:SetScript("OnClick", action)
    return button
end

local function SelectTab(tab)
    selected = tab
    if catalog then
        catalog.scroll:SetVerticalScroll(0)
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
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 29)
    row:SetPoint("TOPRIGHT", 0, -(index - 1) * 29)
    row:SetHeight(27)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(23, 23)
    icon:SetPoint("LEFT", 3, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    name:SetWidth(210)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row.name = name

    local detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    detail:SetPoint("RIGHT", -6, 0)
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

function addon.RefreshPanel()
    local live, area, preview = addon.LocationText()
    if readout then
        readout:SetShown(addon.settings.showReadout ~= false)
        readout.text:SetText("Biome: " .. live)
        readout.text:ClearAllPoints()
        readout.text:SetPoint("TOP", readout, "TOP", preview and -24 or 0, 0)
        readout.reset:SetShown(preview ~= nil)
    end
    if not catalog or not catalog:IsShown() then
        return
    end

    catalog.location:SetText((area or "Current location") .. "  |  " .. live)
    catalog.heading:SetText(selected.name)
    catalog.status:SetText(preview and "Previewing bag and bank highlights"
        or selected == zoneTab and "These items match specific areas"
        or "Items that match your current location")
    catalog.visibility:SetText(addon.settings.showReadout == false and "Show readout" or "Hide readout")
    catalog.reset:SetEnabled(selected ~= liveTab)
    for tab, button in pairs(catalog.tabs) do
        if selected == tab then
            button:LockHighlight()
        else
            button:UnlockHighlight()
        end
    end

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
        row.detail:SetText(item[5] and "Set bonus" or item[3] and ("Lv. " .. item[3]) or "")
        row:Show()
    end
    for index = #items + 1, #catalog.rows do
        catalog.rows[index]:Hide()
    end
    catalog.list:SetHeight(math.max(1, #items * 29))
end

local function ToggleReadout()
    addon.settings.showReadout = addon.settings.showReadout == false
    addon.RefreshPanel()
end

local function AddTab(sidebar, tab, index)
    local button = CreateFrame("Button", nil, sidebar)
    button:SetPoint("TOPLEFT", 0, -(index - 1) * 26)
    button:SetSize(147, 25)
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", 6, 0)
    label:SetText(tab.shortName or tab.name)
    button:SetScript("OnClick", function() SelectTab(tab) end)
    catalog.tabs[tab] = button
end

local function MakeScroll(parent, left, top, width, height)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", left, top)
    scroll:SetSize(width, height)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(width, 1)
    scroll:SetScrollChild(child)
    return scroll, child
end

local function CreateCatalog()
    catalog = CreateFrame("Frame", "BiomeBiSCatalog", UIParent, "BasicFrameTemplateWithInset")
    catalog:SetSize(532, 445)
    catalog:SetPoint("CENTER", UIParent, "CENTER", -165, 35)
    catalog:SetClampedToScreen(true)
    catalog:SetMovable(true)
    catalog:EnableMouse(true)
    catalog:RegisterForDrag("LeftButton")
    catalog:SetScript("OnDragStart", catalog.StartMoving)
    catalog:SetScript("OnDragStop", catalog.StopMovingOrSizing)
    catalog:Hide()
    catalog.TitleText:SetText("Biome BiS")
    catalog.tabs, catalog.rows = {}, {}
    tinsert(UISpecialFrames, catalog:GetName())

    local location = catalog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    location:SetPoint("TOPLEFT", 16, -34)
    location:SetWidth(500)
    location:SetJustifyH("LEFT")
    location:SetWordWrap(false)
    catalog.location = location

    local divider = catalog:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.7, 0.63, 0.46, 0.25)
    divider:SetPoint("TOPLEFT", 182, -61)
    divider:SetSize(1, 335)

    local _, sidebar = MakeScroll(catalog, 14, -64, 145, 328)
    AddTab(sidebar, liveTab, 1)
    for index, biome in ipairs(addon.biomes) do
        AddTab(sidebar, biome, index + 1)
    end
    AddTab(sidebar, zoneTab, #addon.biomes + 2)
    sidebar:SetHeight((#addon.biomes + 2) * 26)

    local heading = catalog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    heading:SetPoint("TOPLEFT", 198, -63)
    catalog.heading = heading

    local status = catalog:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -7)
    catalog.status = status

    catalog.scroll, catalog.list = MakeScroll(catalog, 196, -108, 301, 286)
    local empty = catalog:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    empty:SetPoint("TOPLEFT", catalog.scroll, "TOPLEFT", 3, -6)
    empty:SetText("No catalog items match.")
    catalog.empty = empty

    catalog.visibility = NewButton(catalog, "Hide readout", 106, ToggleReadout)
    catalog.visibility:SetPoint("BOTTOMLEFT", 14, 14)
    catalog.reset = NewButton(catalog, "Reset to live", 104, function() SelectTab(liveTab) end)
    catalog.reset:SetPoint("BOTTOMRIGHT", -14, 14)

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

function addon.CreateMinimapControls()
    readout = CreateFrame("Frame", nil, Minimap)
    readout:SetSize(180, 30)
    readout:SetPoint("TOP", Minimap, "BOTTOM", 0, -12)
    local text = readout:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOP", 0, 0)
    text:SetWidth(180)
    text:SetJustifyH("CENTER")
    readout.text = text
    readout.reset = NewButton(readout, "Reset", 47, function() SelectTab(liveTab) end)
    readout.reset:SetPoint("LEFT", text, "RIGHT", 2, 0)
    readout.reset:SetHeight(18)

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
            ToggleReadout()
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
            addon.settings.showReadout = input == "show"
            addon.RefreshPanel()
        elseif input == "reset" then
            SelectTab(liveTab)
        else
            ToggleCatalog()
        end
    end
    addon.RefreshPanel()
end
