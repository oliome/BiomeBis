local addonName, addon = ...

local aliases = {
    ["Ahn'Qiraj Temple"] = "Temple of Ahn'Qiraj",
    ["Barrens"] = "The Barrens",
    ["Dalaran City"] = "City of Dalaran",
    ["Deadmines"] = "The Deadmines",
    ["Dire Maul - East"] = "Dire Maul",
    ["Dire Maul - North"] = "Dire Maul",
    ["Dire Maul - West"] = "Dire Maul",
    ["Stockades"] = "The Stockade",
    ["Stormwind"] = "Stormwind City",
    ["Sunken Temple"] = "The Temple of Atal'Hakkar",
    ["The Stockades"] = "The Stockade",
}

local shortNames = {
    ["Forest and Grassland"] = "Forest/Grassland",
    ["Marsh and Swamp"] = "Swamp",
    ["Cavernous or Underground"] = "Underground",
    ["Stronghold or City"] = "City",
}

local setPieces = {
    ["Rotmender's Raiment"] = {
        { 286978, "Rotmender's Garb", 18, itemLevel = 23 },
        { 286979, "Rotmender's Gloves", 17, itemLevel = 22 },
        { 271207, "Rotmender's Leggings", 17, itemLevel = 22 },
        { 286980, "Rotmender's Sash", 17, itemLevel = 22 },
        { 271214, "Rotmender's Treads", 19, itemLevel = 24 },
    },
}

local biomeByName = {}
local zoneItemsByArea = {}
addon.zoneItemsByArea = zoneItemsByArea
local noBiomes, liveBiomes = {}, {}
local liveArea, liveSubZone, liveZone, preview
local activeItems = {}

for _, biome in ipairs(addon.biomes) do
    biomeByName[biome.name] = biome
    biome.shortName = shortNames[biome.name] or biome.name
    biome.itemIDs = {}
    for _, item in ipairs(biome.items) do
        biome.itemIDs[item[1]] = true
    end
    for name, tags in pairs(addon.biomeSets) do
        if setPieces[name] and tags:find(biome.name, 1, true) then
            for _, piece in ipairs(setPieces[name]) do
                biome.items[#biome.items + 1] = { piece[1], piece[2], piece[3], nil, name, itemLevel = piece.itemLevel }
                biome.itemIDs[piece[1]] = true
            end
        end
    end
end

for _, item in ipairs(addon.zoneItems) do
    for _, area in ipairs(item[4]) do
        zoneItemsByArea[area] = zoneItemsByArea[area] or {}
        zoneItemsByArea[area][#zoneItemsByArea[area] + 1] = item
    end
end

local function Public(value)
    if not issecretvalue or not issecretvalue(value) then
        return value
    end
end

local function CanonicalArea(name)
    name = Public(name)
    if type(name) == "string" and name ~= "" then
        return aliases[name] or name
    end
end

local function ReadLocation()
    local subZone = CanonicalArea(GetSubZoneText())
    local zone = CanonicalArea(GetRealZoneText())
    local inside = Public(IsInInstance())
    local instance = inside and CanonicalArea(GetInstanceInfo()) or nil

    local mapName, parentName
    local mapID = Public(C_Map.GetBestMapForUnit("player"))
    for _ = 1, 8 do
        local info = mapID and C_Map.GetMapInfo(mapID)
        if not info then
            break
        end
        local name = CanonicalArea(info.name)
        if addon.areas[name] then
            parentName = name
            break
        end
        mapName = mapName or name
        mapID = Public(info.parentMapID)
        if mapID == 0 then
            break
        end
    end

    -- A named town or wing can have its own biome list. Instance names come
    -- before outdoor map fallbacks, even if the client also reports a map.
    local area = (addon.areas[subZone] and subZone)
        or (addon.areas[instance] and instance)
        or (addon.areas[zone] and zone)
        or (not inside and parentName)
    return area or instance or zone or mapName, addon.areas[area] or noBiomes,
        subZone, instance or zone
end

local function ItemsChanged(nextItems)
    for itemID in pairs(nextItems) do
        if not activeItems[itemID] then
            return true
        end
    end
    for itemID in pairs(activeItems) do
        if not nextItems[itemID] then
            return true
        end
    end
    return false
end

function addon.GetLiveCatalogAreas()
    return liveBiomes, { liveSubZone or "", liveZone or "", liveArea or "" }
end

local function RebuildMatches()
    local nextItems = {}
    if preview then
        nextItems = preview.itemIDs
    else
        local biomes, areas = addon.GetLiveCatalogAreas()
        for _, name in ipairs(biomes) do
            for itemID in pairs(biomeByName[name].itemIDs) do
                nextItems[itemID] = true
            end
        end
        for _, area in ipairs(areas) do
            for _, item in ipairs(zoneItemsByArea[area] or noBiomes) do
                nextItems[item[1]] = true
            end
        end
    end
    if ItemsChanged(nextItems) then
        activeItems = nextItems
        addon.RefreshInventory()
    end
end

function addon.RefreshLocation()
    local area, biomes, subZone, zone = ReadLocation()
    if area == liveArea and biomes == liveBiomes and subZone == liveSubZone and zone == liveZone then
        return
    end
    liveArea, liveBiomes, liveSubZone, liveZone = area, biomes, subZone, zone
    RebuildMatches()
    addon.RefreshPanel()
end

function addon.SetPreview(biome)
    if preview ~= biome then
        preview = biome
        RebuildMatches()
    end
    addon.RefreshPanel()
end

function addon.IsMatchingItem(itemID)
    itemID = Public(itemID)
    return itemID ~= nil and activeItems[itemID] == true
end

function addon.ItemIDFromDetails(details)
    local itemID = Public(details.itemID)
    if type(itemID) == "number" then
        return itemID
    end
    local link = Public(details.itemLink)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

function addon.LocationText()
    local names = {}
    for _, name in ipairs(liveBiomes) do
        names[#names + 1] = biomeByName[name].shortName
    end
    return #names > 0 and table.concat(names, " / ") or "Unknown", liveArea, preview
end

local pending = false
local function QueueLocationCheck()
    if not pending then
        pending = true
        C_Timer.After(0, function()
            pending = false
            addon.RefreshLocation()
        end)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_MAP_CHANGED")
events:RegisterEvent("ZONE_CHANGED")
events:RegisterEvent("ZONE_CHANGED_INDOORS")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, loadedName)
    if event == "ADDON_LOADED" then
        if loadedName == addonName then
            BiomeBiSDB = type(BiomeBiSDB) == "table" and BiomeBiSDB or {}
            addon.settings = BiomeBiSDB
        elseif addon.settings and (loadedName == "Baganator" or loadedName == "Blizzard_UIPanels_Game") then
            addon.SetupInventory()
        end
    elseif event == "PLAYER_LOGIN" then
        addon.CreateMinimapControls()
        addon.SetupInventory()
        QueueLocationCheck()
        C_Timer.NewTicker(90, QueueLocationCheck)
    elseif event == "PLAYER_REGEN_ENABLED" then
        addon.RefreshDeferredInventory()
    else
        QueueLocationCheck()
    end
end)
