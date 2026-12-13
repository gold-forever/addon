# The addon's windows outside the game

The preview runs the addon's real Lua (the core, and GoldForever_Professions, GoldForever_Auctions and
GoldForever_AuctionHouse loaded on demand as the client loads them) on a stand-in WoW: Forever client, plays a
scenario, and writes what the addon drew:

```sh
luajit tools/preview/preview.lua              # every scenario
luajit tools/preview/preview.lua levelling    # one (or several) by name
```

For each scenario, in `build/preview/` (ignored by Git):

- `<scenario>.json`: every widget of the windows shown (`frames`: type, parent, shown, strata, level, size,
  anchors, alpha, scale; a texture's file, atlas, colour, texture coordinates, vertex colour, gradient,
  layer; a font string's text, font, size, flags, colour, justification, wrap; backdrops; scroll children),
  each with the rectangle the layout pass gives it; `regions`, what is drawn, back to front; the textures
  drawn as approximations; the client globals the addon read that the stand-in lacks.
- `<scenario>.html`: a self-contained page that draws it with CSS.
- `<scenario>.png`: headless Chrome's picture of that page. `GF_PREVIEW_CHROME` names Chrome's binary
  (default: macOS's); `GF_PREVIEW_NO_PNG=1` skips the pictures (CI does).

The run fails when the addon records an error or a scenario shows no window. No game client is run:
automating the game is against Blizzard's terms.

## Scenarios

| Name | What it shows |
| --- | --- |
| `overview` | `/gf prof` with Alchemy (300, maxed), Tailoring (150, at its rank's cap) and Enchanting (112), each opened once first: a slim row each (addon#112), the window as tall as its page |
| `levelling` | Alchemy at 77 in Levelling with no data file plans: orange, yellow, green and grey recipes, Elixir of Minor Fortitude chosen, the path the addon worked out on the companion's prices |
| `path` | Alchemy at 77 with its own plan (worked out at 65), AH route: the path strip, the bar's stops, the current step pinned |
| `pathVendor` | the same on the vendor route |
| `pathTab` | Alchemy at 112 on the Path tab: the steps below the skill dimmed, the current one gold, the ranks between |
| `pathTrain` | Alchemy at its cap 150: train Expert first, then the step whose recipe is not yet learned |
| `noPlan` | Alchemy at 77, plans in the file but none for this character: the path the addon worked out |
| `ownPath` | Alchemy at 77 with no companion and a scan of its own: the path the addon worked out, the title line saying the companion's is better |
| `ownPathTab` | the same on the Path tab, the note on top |
| `noScan` | Alchemy at 77 with no companion and no scan: the strip says to scan the auction house first |
| `crafting` | Alchemy at 300 in Crafting, by profit, Elixir of the Mongoose chosen |
| `unlearned` | Alchemy at 150 on the Unlearned tab, with how a recipe is learned |
| `shopping` | five crafts queued (6, 4, 3, 10, 2) and the shopping list, dragged beside the window |
| `overlap` | the same, the shopping list where it first opens: beside the profession window |
| `blizzard` | Tailoring opened in ours, then the game's window, ours and the game's again: the game's window (a stand-in) where it was, the button back to ours above it |
| `cooldownLevel` | Alchemy at 290 in Levelling, Transmute: Elemental Fire 9h 35m from ready and chosen: its row dimmed with the clock, its details in red |
| `cooldownCraft` | the same at 300 in Crafting |
| `overviewCooldowns` | `/gf prof` with the account's cooldowns on this realm: one ready, this character's transmute, one in four days; another realm's left out, and a recipe the character never learned (addon#114); a row each, the panel as tall as they need |
| `cap150` | Alchemy 150 at Expert's cap 150: the bar full, train the next rank |
| `cap225` | Alchemy 150 with Artisan bought (cap 225): the bar two thirds full |
| `tabs` | Alchemy at 77 with the column of tabs along the left edge: Overview, Alchemy (shown: full brightness, the accent bar on its right edge), Smelting, Cooking (dimmed) |
| `overviewTab` | `/gf prof` with no profession open: the window on its Overview tab, the same tabs along its left edge; Find Minerals (on) a button on the page, the game's window on the right |
| `createAll` | Alchemy at 77, the client's count 0: Create all (4), what the bags make; the list's xN after each name, HAVE the bags' count over the need (14/1), air between the list's tabs and its search (addon#112) |
| `batchBar` | Create all of 33 on Elixir of Minor Fortitude, 23 crafted and the 24th half cast: the batch bar under the skill bar (time left, a segment a craft, "23 / 33 crafted", the icon), the bar and the path strip as they were |
| `batchOne` | Create of 1, half cast: the batch bar of one segment, "0 / 1 crafted" |
| `batchForty` | Create all of 40, 12 crafted: 40 segments, their dividers kept (above 60 they drop) |
| `enchant` | Enchanting at 225, Enchant Boots - Stamina chosen: an enchant's reagents (5 Vision Dust), Create all (2) from the bags, "-" for its sale and profit |
| `ahBrowse` | Gold Forever: Auction House (a concept, turned on): Browse on three scans of the character's own, Black Lotus chosen with its live listings and its candles |
| `ahCategories` | Browse with the category tree open at Armor > Cloth, its slots under it |
| `ahFiltered` | Browse filtered: Armor of levels 50 to 57, rare or better, grouped by subclass |
| `ahCandlesSite` | Browse, Black Lotus's last 14 days as the site's candles (a made-up `GoldForeverData.candles`, `G.siteCandles`), one day missing |
| `ahCandlesScans` | Browse, Black Lotus's candles built from the character's own scans: eleven days with data |
| `ahSell` | the same on Sell: ten bag items priced by the selling rules, with their deposits; the first chosen, its listings searched now in the panel under the list (addon#117) |
| `ahSellListings` | Sell with Arcanite Bar chosen: its listings searched now, cheapest first, the character's own auction marked yours; market value, floor, searched Ns ago |
| `ahSellAnyway` | the same with someone listing 25 at 70% of market value: Arcanite Bar held under the floor, its button Post anyway at that listing |
| `ahAuctions` | My auctions: five auctions checked, three undercut, the side panel turned off with `/gf ah` |
| `ahShopping` | Shopping: the Professions materials entry chosen, the materials of four crafts on the Professions shopping list |
| `ahShoppingLists` | Shopping with the player's lists down the left (two of their own, the craft queue's, a sale profile's, the materials), Raid night chosen: max price, have, cheapest in the last scan, Find; Black Lotus found, its button Buy |
| `ahDeals` | Deals: the latest scan's listings under the vendor's price or at 60% of market value or less |
| `ahScanning` | a full scan being read: its progress on the bar |
| `enchantSuggested` | Enchanting at 225, Enchant Chest - Superior Stamina chosen: the item to enchant under its reagents, the robe in the bags suggested (greyed) until clicked |
| `enchantTarget` | the same with the vest that already has an enchant chosen from the bags: the warning that this replaces its enchant |
| `enchantEmpty` | the same with no chest piece in the bags: the slot empty |
| `maxIdle` | Enchanting at 300/300: no path strip, so the lists and the detail right under the skill bar, the window shorter (addon#112) |
| `maxCrafting` | the same crafting 10 Enchant Boots - Stamina, 4 done and the 5th half cast: the batch bar in the skill bar's own row, nothing moved |
| `tooltipReagent` | Alchemy at 77, Elixir of Minor Fortitude chosen, its first reagent hovered: the game's tooltip (a stand-in: name and item level) beside the icon (addon#114) |
| `tooltipEnchant` | Enchanting at 225, Enchant Boots - Stamina chosen, its icon hovered: the recipe's spell's tooltip, as an enchant makes no item |
| `smelting` | Mining (Smelting) at 120 of 150, a profession with no guide (addon#115): no strip, no Path tab, no "No path" line; the lists under the skill bar as at the maximum, the bar's real skill and rank's cap, the recipes in their colours |

Scenarios are in `scenarios.lua`: each sets the stand-in client (professions, recipes, bags and bank; for the
auction house, bag slots, live books and the character's auctions) and plays the addon's own way there (a
profession opened, `/gf prof` typed, crafts queued, the auction house opened).

## Files

- `preview.lua`: the command; each scenario in its own luajit process, then Chrome.
- `game.lua`: the client API the addon calls, fed from the fixture; timers run frame by frame.
- `widgets.lua`: the frames. Each records what it is given; a method WoW: Forever does not document
  (`tests/widget_methods.lua`) is nil, as in game.
- `layout.lua`: anchors to rectangles, pure Lua; `tests/preview_layout_test.lua` tests it (run by `npm test`).
- `render.lua`, `png.lua`: the JSON and the page; the addon's own TGA textures as embedded PNG.
- `fixtures/data.lua`: recipes, items and prices from the site's public API (market
  forever-EU-normal-alliance), made by `python3 tools/preview/fixtures/build.py`; committed, so the preview
  runs offline but for the icons.

## What is approximated

- **Text width.** The layout estimates a string's width per character from its font size (Roboto's
  proportions: narrow, wide, capitals, digits). It matters only where the addon sizes by text
  (`GetStringWidth`: the tab labels) or where a string has no width of its own; the page draws the real font.
- **Layout rules.** Two edges on an axis stretch a region; an edge with a size places it, a centre point then
  ignored (a row at its top left and its parent's right keeps its height); a centre alone centres it.
- **Draw order.** Strata, then frame level (a child one above its parent unless set), then layer and
  sublevel, then creation order. Two windows of the same strata and level interleave, as they do in the
  client: the `overlap` scenario shows it.
- **Textures.** Icons (`Interface\Icons\<name>`, and the profession icons' file IDs) come from
  `wow.zamimg.com`, so the pictures need the network. The addon's own textures are decoded from its TGA files
  and tinted by the vertex colour. Any other Blizzard texture or atlas is a flat stand-in of its colour with
  a dashed outline, listed under `approximated` in the JSON; coin icons in text are coloured dots, and other textures in text (the cooldown clock) grey squares; a disabled
  button looks enabled. No Blizzard
  asset is committed.
- **Fonts.** The addon's own (Roboto, Exo 2) are embedded; the client's Friz Quadrata is drawn in a serif.
- **Not drawn.** Highlight layers and pushed textures (no mouse), tooltips. The game's own profession window
  is a flat stand-in with its profession's name, drawn only while it shows (the addon makes it see-through
  while its own window shows).
- **Lines.** A Line (a sparkline's segment) is drawn as a bar its thickness high from its start point to its
  end point, both read against its parent's rectangle.
- **Plans.** The levelling plan in the path scenarios is made up in `scenarios.lua`, shaped as the companion
  writes it (steps, routes, ranks, a trainer); a recipe item the fixture lacks shows as "item <id>".
- **Data.** Recipes' skill ranks and how an unlearned recipe is learned are not in the site's public data:
  `scenarios.lua` assumes the ranks (Classic's, approximately: yellow 15 points on, green 30, grey 45) and
  writes the trainer and vendor lines. Profession icons' file IDs are the client's for Alchemy, Tailoring and
  Enchanting.
- **The game's window.** The core's craft queue docks to the game's profession window, which the stand-in
  places at the screen's top left; in game it is wherever the game put it.
