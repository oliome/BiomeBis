local _, addon = ...

local baganatorAPI
local widgetRefreshReasons
local nativeContainers = {}
local bankPanel
local refreshedWhileLocked = false
local nativeOutlines = setmetatable({}, { __mode = "k" })
local outlineEdges = setmetatable({}, { __mode = "k" })
local tooltipItems, tooltipOutlines = {}, {}
local tooltipHooksInstalled = false

addon.defaultHighlightColor = "ffff6600"
local red, green, blue = CreateColorFromHexString(addon.defaultHighlightColor):GetRGB()

function addon.RefreshHighlightColor()
    local hex = addon.settings.highlightColor
    if type(hex) ~= "string" or #hex ~= 8 or hex:find("%X") then
        hex = addon.defaultHighlightColor
        addon.settings.highlightColor = hex
    end
    red, green, blue = CreateColorFromHexString(hex):GetRGB()
    for _, edges in pairs(outlineEdges) do
        for _, edge in ipairs(edges) do
            edge:SetColorTexture(red, green, blue, 1)
        end
    end
end

local function NewOutline(parent, target)
    local outline = CreateFrame("Frame", nil, parent)
    outline:SetAllPoints(target)
    outline:SetFrameLevel(target:GetFrameLevel() + 3)
    outline:EnableMouse(false)

    local top = outline:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(2)
    local bottom = outline:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(2)
    local left = outline:CreateTexture(nil, "OVERLAY")
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(2)
    local right = outline:CreateTexture(nil, "OVERLAY")
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(2)

    local edges = { top, bottom, left, right }
    outlineEdges[outline] = edges
    for _, edge in ipairs(edges) do
        edge:SetColorTexture(red, green, blue, 1)
    end
    return outline
end

local function UpdateNativeButton(button, bagID, slotID)
    local show = addon.IsMatchingItem(C_Container.GetContainerItemID(bagID, slotID))
    local outline = nativeOutlines[button]
    if show and not outline then
        if InCombatLockdown() then
            refreshedWhileLocked = true
            return
        end
        outline = NewOutline(button, button)
        nativeOutlines[button] = outline
    end
    if outline then
        outline:SetShown(show)
    end
end

local function UpdateBaganatorOutline(widget, details)
    local show = details and addon.IsMatchingItem(addon.ItemIDFromDetails(details)) or false
    if show and not widget.outline then
        if InCombatLockdown() then
            refreshedWhileLocked = true
            return false
        end
        widget.outline = NewOutline(widget, widget.itemButton)
    end
    widget:SetShown(show)
    -- The outline follows the widget's lifetime while leaving the corner available.
    return false
end

local function RefreshTooltipOutline(tooltip)
    local show = addon.IsMatchingItem(tooltipItems[tooltip])
    local outline = tooltipOutlines[tooltip]
    if show and not outline then
        outline = NewOutline(tooltip, tooltip)
        tooltipOutlines[tooltip] = outline
    end
    if outline then
        outline:SetShown(show)
    end
end

local function ClearTooltipOutline(tooltip)
    tooltipItems[tooltip] = nil
    RefreshTooltipOutline(tooltip)
end

local function SetupTooltipOutlines()
    if tooltipHooksInstalled then
        return
    end
    tooltipHooksInstalled = true
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        tooltip:HookScript("OnTooltipCleared", ClearTooltipOutline)
        tooltip:HookScript("OnHide", ClearTooltipOutline)
    end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if (tooltip == GameTooltip or tooltip == ItemRefTooltip) and tooltip:GetPrimaryTooltipData() == data then
            tooltipItems[tooltip] = data.id
            RefreshTooltipOutline(tooltip)
        end
    end)
end

local function RefreshContainer(container)
    if container:IsVisible() then
        for _, button in container:EnumerateValidItems() do
            UpdateNativeButton(button, button:GetBagID(), button:GetID())
        end
    end
end

local function RefreshBank(panel)
    if panel:IsVisible() then
        for button in panel:EnumerateValidItems() do
            UpdateNativeButton(button, button:GetBankTabID(), button:GetContainerSlotID())
        end
    end
end

local function RefreshNative()
    for container in pairs(nativeContainers) do
        RefreshContainer(container)
    end
    if bankPanel then
        RefreshBank(bankPanel)
    end
end

function addon.RefreshInventory()
    if baganatorAPI and baganatorAPI.RequestItemButtonsRefresh then
        baganatorAPI.RequestItemButtonsRefresh(widgetRefreshReasons)
    end
    RefreshNative()
    for tooltip in pairs(tooltipItems) do
        RefreshTooltipOutline(tooltip)
    end
end

function addon.RefreshDeferredInventory()
    if refreshedWhileLocked then
        refreshedWhileLocked = false
        addon.RefreshInventory()
    end
end

local function HookContainer(container)
    if container and container.UpdateItems and container.EnumerateValidItems and not nativeContainers[container] then
        nativeContainers[container] = true
        hooksecurefunc(container, "UpdateItems", RefreshContainer)
    end
end

function addon.SetupInventory()
    local api = Baganator and Baganator.API
    if not baganatorAPI and api and api.RegisterCornerWidget then
        api.RegisterCornerWidget("Biome BiS", "biome_bis", UpdateBaganatorOutline, function(button)
            local widget = CreateFrame("Frame", nil, button)
            widget:SetSize(1, 1)
            widget:EnableMouse(false)
            widget.itemButton = button
            return widget
        end, { corner = "top_left", priority = 1 }, true)
        baganatorAPI = api
        local reasons = Baganator.Constants and Baganator.Constants.RefreshReason
        if reasons and reasons.ItemWidgets then
            widgetRefreshReasons = { reasons.ItemWidgets }
        end
    end

    for index = 1, NUM_CONTAINER_FRAMES or 7 do
        HookContainer(_G["ContainerFrame" .. index])
    end
    HookContainer(ContainerFrameCombinedBags)

    local panel = BankFrame and BankFrame.BankPanel
    if panel and panel ~= bankPanel and panel.EnumerateValidItems
        and panel.RefreshAllItemsForSelectedTab and panel.GenerateItemSlotsForSelectedTab then
        bankPanel = panel
        hooksecurefunc(panel, "RefreshAllItemsForSelectedTab", RefreshBank)
        hooksecurefunc(panel, "GenerateItemSlotsForSelectedTab", RefreshBank)
        panel:HookScript("OnShow", RefreshBank)
    end
    SetupTooltipOutlines()
    addon.RefreshInventory()
end
