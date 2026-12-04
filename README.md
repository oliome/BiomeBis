# Biome BiS for WoW Forever

Biome BiS marks items that gain an effect in your current location. Zones can have more than one biome, so all applicable biomes count in live mode. Rotmender's pieces are marked as contributors to the four-piece bonus. The catalog also includes items with effects tied to specific named areas.

## Install and use

Copy the `BiomeBiS` folder into `World of Warcraft/_forever_/Interface/AddOns`. Restart WoW and enable **Biome BiS** in the AddOns list.

- Click the minimap icon or type `/biomebis` to open the catalog. Click a biome or zone header to expand its single-column list, sorted by item level from highest to lowest. Open **Unavailable** at the bottom to see items with unmet requirements. Hover an item to see its tooltip.
- Pick a biome in the dropdown to preview its bag and bank highlights. The indicator still shows your actual biome. Click **Reset to live** or close the catalog to end the preview.
- To move the indicator, open **Settings** in the catalog or type `/biomebis settings`. Uncheck **Lock biome indicator**, drag it into place, then check the lock again. The position is saved.
- Right-click the minimap icon to show or hide the indicator. You can also use **Show biome indicator** in Settings, `/biomebis show`, or `/biomebis hide`.
- Matching item slots and tooltips get an orange outline by default. Change it under **Settings → Highlight color**. In Baganator's icon settings, the **Biome BiS** entry controls its slot outlines. Baganator supplies the details for items it displays, including bank records it has already cached.

The addon checks your location on zone and map changes and every 90 seconds as a fallback. It uses English area names and shows **Unknown** where the current data cannot resolve a biome. Wowhead currently lists a Volcanic item but gives no confirmed Volcanic area, so that biome is available in the catalog preview.

## Catalog maintenance

The **Forever update** workflow checks Blizzard's live build against the addon's reference build. A new game patch prompts a review of the addon's Interface number. In a separate job, the workflow compares Wowhead's guide with the shipped catalog and uploads a candidate Lua file when it finds changes. Both checks report their findings in the workflow run summary.

The in-game catalog is based on [Wowhead's WoW Forever biome guide](https://www.wowhead.com/forever/guide/biomes-overview-guide) and uses the client for item tooltips. Blizzard's current UI source is mirrored in the [Forever branch of wow-ui-source](https://github.com/Gethe/wow-ui-source/tree/forever).
