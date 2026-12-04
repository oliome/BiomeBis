local _, addon = ...

local baganatorAPI
local widgetRefreshReasons
local nativeContainers = {}
local bankPanel
local refreshedWhileLocked = false
local nativeBadges = setmetatable({}, { __mode = "k" })

function addon.NewBadge(button, size)
    local badge = CreateFrame("Frame", nil, button)
    badge:SetSize(size, size)
    badge:EnableMouse(false)
    local glow = badge:CreateTexture(nil, "BACKGROUND")
    glow:SetAllPoints()
    glow:SetColorTexture(0.25, 1, 0.77, 1)
    local icon = badge:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexture("Interface\\Icons\\Spell_Nature_Rejuvenation")
    icon:SetTexCoord(0.09, 0.91, 0.09, 0.91)
    badge:Hide()
    return badge
end

local function UpdateNativeButton(button, bagID, slotID)
    local show = addon.IsMatchingItem(C_Container.GetContainerItemID(bagID, slotID))
    local badge = nativeBadges[button]
    if show and not badge then
        if InCombatLockdown() then
            refreshedWhileLocked = true
            return
        end
        badge = addon.NewBadge(button, 15)
        badge:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        nativeBadges[button] = badge
    end
    if badge then
        badge:SetShown(show)
    end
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
end

function addon.RefreshDeferredInventory()
    if refreshedWhileLocked then
        refreshedWhileLocked = false
        RefreshNative()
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
        api.RegisterCornerWidget("Biome BiS", "biome_bis", function(_, details)
            return details and addon.IsMatchingItem(addon.ItemIDFromDetails(details)) or false
        end, function(button)
            return addon.NewBadge(button, 16)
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
    addon.RefreshInventory()
end
