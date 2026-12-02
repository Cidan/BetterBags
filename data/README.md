# Data Module

The Data module is the core data management layer of BetterBags, responsible for all item-related operations including loading, caching, searching, categorization, and refresh management. This module provides the foundation for the addon's inventory management capabilities.

## Overview

The Data module provides:
- Item data loading and caching
- Category management (both custom and search-based)
- Full-text search with query parsing
- Tooltip text extraction and indexing
- Equipment set tracking
- Item binding information
- Refresh and update coordination
- Item stacking logic
- Slot management
- The guild bank as a source (`guildbank.lua`, `GuildBank`): its visits, tabs and slots, and its item and money logs
  and tabs' info text, each requested from the server one at a time, as Blizzard's guild bank frame requests
  (`LoadLogs`, `LoadTexts`, `ItemLog`, `MoneyLog`, `Text`, `SaveText`; `.claude/rules/guild-bank.md` §2)

## Core Components

### Items (`items.lua`)

The main item management module that performs all item data operations including async loading with ContinuableContainer.

#### Key Features
- **Unified Item Loading**: Uses ContinuableContainer for efficient async item data loading
- **Item Data Management**: Stores and manages all item information including stats, quality, binding status, etc.
- **Item Level Tracking**: Updates per-character max item level and notifies listeners for dynamic color scaling
- **Keystone Level**: Every slot's item info carries a keystone's level (`itemInfo.keystoneLevel`, `ItemInfoOf`), read from its link by `items:KeystoneLevel(link)` (`keystone:itemID:challengeModeID:level:...`), nil for any other item; the button draws it (`.claude/rules/keystone-level.md`)
- **Bag Type Detection**: Identifies different bag types (normal, profession, reagent, keyring). The keyring (Classic Era, TBC Anniversary, and WoW: Forever) is read with the backpack, only the slots the game opens (`GetKeyRingSize()`; the rest are padlocked), its slots are not free space, and Show Bags names it "Keyring", numbered after the last bag (`GetBagName`) and listed after every bag (`.claude/rules/keyring.md`). Each empty slot of a specialized bag carries its bag type's glyph (`itemInfo.emptySlotFamilyIcon`, `GetEmptySlotFamilyIcon` by bag family; the retail reagent bag and the keyring by bag ID; `.claude/rules/item-drawing.md` §11)
- **Item Hashing**: Generates unique hashes for item stacking
- **Category Assignment**: Determines item categories based on filters. Items not matched by any custom or search category receive their built-in category (`BuiltInCategory`), Blizzard's (`BlizzardCategory`): Junk, their equipment location, or the enabled filters joined with " - ": item type, subtype, trade skill, expansion. A subtype equal to the type before it is skipped, so quest items read "Quest", not "Quest - Quest" (settings saved under old names are moved by `DB:RenameRepeatedTypeCategories`, `.claude/rules/category-lifecycle.md` §5). An item that a category of the player's with that Blizzard name ignores, in a bag that uses the category, goes to "Everything" instead (`.claude/rules/category-lifecycle.md` §11). With Quest Items in Quest Section on, an item a quest in the log names (`QuestItems:Needs`) is worked out as an item of the Quest class, before Junk and its equipment location (`.claude/rules/quest-items.md` §3)
- **New Item Tracking**: Manages "new item" status with timers
- **Junk Mark**: Every sweep marks each item with whether Blizzard's junk coin shows on it (`junkMarked`: poor, sells for something, `MerchantFrame:IsShown()`), so opening or closing a vendor redraws only the junk (`.claude/rules/item-drawing.md` §7b)
- **Quest Outline**: Every sweep marks each item with whether the quest outline is drawn on it (`questOutline`, `QuestOutlineOf`: the setting on, and the item of the Quest class or named by a quest in the log), a draw input as the junk mark is (`.claude/rules/quest-items.md` §4)
- **Grey-Out**: Each backpack refresh sweep evaluates whether every backpack item fits the open window (`itemContextMatchResult`, `ResolveItemContextMatchResult`) by combining Blizzard's item context with BetterBags' rules for items the Warbank rejects, items ineligible for Auction House posting, and, while Feed Pet targets an item on WoW: Forever, food whose item level is 30 or more levels below the pet's level (nothing dims for the guild bank, `.claude/rules/guild-bank.md` §3a); BetterBags retains `itemContextMatchResult` until the open window changes (`contextSignature`, `.claude/rules/item-drawing.md` §8). While Feed Pet targets an item, `WatchPet` and `OnPetChanged` trigger re-evaluation of the grey-out state on every displayed item button upon pet summon, dismissal, revival, death, or level gain (`.claude/rules/feed-pet.md`)
- **Equipment Data**: Reads and caches equipped item information

#### Key Functions
```lua
-- Refresh all items in backpack
items:RefreshBackpack(ctx)

-- Refresh all items in bank
items:RefreshBank(ctx)

-- Get item data from a slot key
items:GetItemDataFromSlotKey(slotkey)

-- Mark an item as new (starts its Recent Items timer; the next refresh shows it there)
items:MarkItemAsNew(ctx, data)

-- Get item category
items:GetCategory(ctx, data)

-- What a vendor pays for one, in copper: the link's price once loaded, else the base item's; 0 for an
-- item no merchant buys (hasNoValue). Auto Sell's total and the Sell Price item orders read it.
items:SellPriceOf(data)

-- Restack items (internal sort)
items:Restack(ctx, kind, callback)
```

#### Item Data Structure
```lua
---@class ItemData
---@field itemInfo ExpandedItemInfo    -- Core item information
---@field containerInfo ContainerItemInfo -- Container-specific data
---@field questInfo ItemQuestInfo      -- Quest item information
---@field transmogInfo TransmogInfo    -- Transmog appearance data
---@field bindingInfo BindingInfo      -- Binding status
---@field bagid number                 -- Bag ID
---@field slotid number                -- Slot ID
---@field slotkey string               -- Unique bag_slot identifier
---@field itemHash string              -- Hash for stacking
---@field category string              -- Assigned category
```

### Categories (`categories.lua`)

Manages both custom user-defined categories and dynamic search categories.

#### Features
- **Custom Categories**: User-defined item groups
- **Search Categories**: Dynamic categories based on search queries
- **Priority System**: Categories can have priorities for ordering
- **Per-Bag Enable/Disable**: Categories can be toggled per bag type. Whether a bag uses a category determines everything it does there: its color, Hide In, automation, Ignored Items and own item order are looked up through `CategoryIn(name, kind)`, which returns nothing in a bag that does not use it
- **Blizzard Categories Made Yours**: `Convert(ctx, name)` makes a Blizzard category (one BetterBags names from item data) a category of the player's with the same name, marked `blizzard`, so Blizzard's items continue to be sorted into it; it never groups, and renaming it makes an ordinary category (`.claude/rules/category-lifecycle.md` §11)
- **Ephemeral Categories**: Temporary runtime categories
- **Category Functions**: Plugin system for dynamic categorization

#### Key Functions
```lua
-- Create a new category
categories:CreateCategory(ctx, {
  name = "Category Name",
  itemList = {},
  enabled = {[BAG_KIND.BACKPACK] = true},
  priority = 100
})

-- Add item to category
categories:AddItemToCategory(ctx, itemID, categoryName)

-- Register a category function for dynamic categorization
categories:RegisterCategoryFunction(id, func)

-- Get all categories
categories:GetAllCategories()

-- The category whose settings a section of this name takes in a bag (a group by's section: its
-- category), or nil for a Blizzard category or a bag that does not use it
categories:CategoryIn(name, kind)

-- What a category does on its own in a bag (a group by's sections as their category): Auto Sell
-- ("sell", "destroy" or nil), whether its sale waits for the player, and where Auto Deposit puts its
-- items ("bank", "warbank" or nil)
categories:AutomationOf(name, kind)
categories:ConfirmsSaleOf(name, kind)
categories:DepositOf(name, kind)
categories:UpdateCategory(ctx, name, { automation = "sell", confirmSale = false, deposit = "warbank" })

-- A category's items' own order in a bag (a group by's sections as their category), or nil for the bag's
-- (.claude/rules/item-sort.md §5); whether any category a bag uses has one
categories:ItemOrderOf(name, kind)
categories:HasItemOrders(kind)
categories:UpdateCategory(ctx, name, { itemOrder = { "equipmentSlot", "itemLevel" } }) -- false: the bag's

-- Make a Blizzard category the player's (false for a name a category has); the caller recalculates the bags
categories:Convert(ctx, name)

-- Add a category shared as text (DB:ReadImport's category) as one of yours named name, or with replace put it in
-- place of yours of that name (keeping its place and what it does on its own); its items move to it, the bags are
-- recalculated. False for a name taken, or to replace one that is not yours (.claude/rules/import-export.md §7)
categories:ImportCategory(ctx, shared, name, replace)
-- How many of its items are filed in a category of yours other than name now (nil: a new one)
categories:MovesOnImport(shared, name)

-- After every committed read: categories of the player's named as a Blizzard category the read's items have
-- become converted ones (their group by and its sections go), the bags recalculated once if any did
categories:ConvertNamed(ctx, names)
```

### Search (`search.lua`)

Provides a powerful full-text search engine with query parsing capabilities.

#### Features
- **Multiple Index Types**:
  - String indexes (name, type, category, etc.)
  - Number indexes (level, rarity, id, etc.)
  - Boolean indexes (bound, quest, reagent)
- **Query Operators**:
  - `=` (equals)
  - `!=` (not equals)
  - `>`, `<`, `>=`, `<=` (comparisons)
  - `%=` (substring match on text fields; matches nothing on number fields, rarity included)
- **Logical Operators**: AND, OR, NOT
- **N-gram Indexing**: Fast prefix searching (except the `tooltip` index, which stores full text only; `=`/`!=` on it are substring matches)
- **Interval Trees**: Efficient number range queries

#### Search Query Examples
```lua
-- Simple text search
"Potion"

-- Field-specific search
"name=sword"
"level>=60"
"rarity=epic"

-- Complex queries
"type=weapon AND level>=60"
"bound=true OR quest=true"
"NOT reagent=true"
```

#### What the Search Rule Suggestions Read
`search:Fields()` and `search:FieldOf(word)` list every field and alias read by queries from the evaluator's own tables. Given slot keys in `within`, `search:ValuesOf(word, within)` returns the values a field has among those items ordered most common first, `search:ValuesBySlot(word, within)` returns each item's value, and `search:HasValue(word, within)` returns the items that have a value. `search.PLAYER_VALUES` lists the `player.` names, and `EvaluateAST` accepts a `set` node supplying items in place of a condition. See `.claude/rules/search-completion.md` §2.

#### Search Rules View and Own Categories
The search index stores each item's own category in `owncategory` alongside the shown category in which each item displays. Phase 6 assigns `derived.ownCategory` before search categories and Recent Items apply. For search rules, `search:Rules()` returns a read-only view of the search index. On the `search:Rules()` view, the `category` field matches `owncategory` both by field name and in bare-word queries; directly on the index, the `category` field matches the shown category used by the bags' search boxes. Saved rules (`items:RefreshSearchCache`), the Search Rule tab's Search Results, the Search Rule tab's suggestions (`SearchCompletion`), and the Vendor window's search categories query the `search:Rules()` view. An item without `derived.ownCategory` has no own category in the index, so a rule's `category` field matches nothing for that item. No query field names `owncategory` directly. See `.claude/rules/search-indexing.md` §20.

### Search Completion (`searchcompletion.lua`)

`SearchCompletion:Suggest(text, cursor, within)` returns candidate completions valid at `cursor` in a search rule: fields, `NOT`, player values, and functions at a condition start; operators accepted by a field; comparison values (every rarity, expansion, binding, and true-or-false value for those fields, and the values present on the items in `within` otherwise); and `AND` and `OR` after a complete condition. Each suggestion includes the resulting query, the updated cursor position, and the count of matching items in `within` (for a field, the count of items remaining after the rest of the rule that have a value for that field; `0` for suggestions that do not form a complete rule). Value counts are computed by evaluating the rest of the rule once (`ValueCounter`), and numeric field counts are computed by binary search over the field's item values. The Search Rule tab displays these suggestions (`next/settings/categories.lua`); see `.claude/rules/search-completion.md`.

#### Key Functions
```lua
-- Search for items
search:Search("query string")

-- Match a search rule (category = each item's own category)
search:Rules():Search("category = junk")

-- Add item to search index
search:Add(itemData)

-- Remove item from index
search:Remove(itemData)

-- Check if item matches query
search:Find(query, item)
```

### Tooltip Scanner (`tooltip.lua`)

Extracts and caches tooltip text from items for search indexing, enabling users to search for items by text that appears in their tooltips.

#### Features
- **Dual API Support**:
  - Retail: Uses modern `C_TooltipInfo.GetBagItem()` API
  - Classic/Era: Uses GameTooltip scanning with FontString iteration
- **GUID-Based Caching**: Prevents repeated expensive tooltip extractions
- **Automatic Integration**: Tooltip text automatically indexed during item loading
- **Memory Efficient**: ~150KB cache for 500 items

#### Use Cases
Users can search for:
- Profession skill items by searching "Study"
- Equipment by slot type: "Hand", "Waist", "Weapon"
- Crafting reagents by profession name
- Any text that appears in item tooltips

#### Key Functions
```lua
-- Extract tooltip text for an item (with caching)
tooltipScanner:GetTooltipText(bagid, slotid, itemGUID)

-- Clear entire cache (called on item cache wipe)
tooltipScanner:ClearCache()

-- Remove specific item from cache
tooltipScanner:RemoveFromCache(itemGUID)

-- Get cache size for monitoring
tooltipScanner:GetCacheSize()
```

#### Implementation Details
- **Retail Extraction**: Uses `C_TooltipInfo.GetBagItem()` to retrieve structured TooltipData with lines array
- **Classic Extraction**: Creates hidden GameTooltip, populates with `SetBagItem()`, reads FontStrings
- **Text Concatenation**: All tooltip lines (left and right text) joined with spaces
- **Classic Line Limit**: Capped at 30 lines to avoid WoW's 9+ line FontString naming bug
- **Search Integration**: Tooltip text added to search index as "tooltip" field, included in default search

#### Example Usage
```lua
-- Automatically happens during item loading:
local tooltipText = tooltipScanner:GetTooltipText(bagid, slotid, itemGUID)
-- Result: "Item Name\nBinds when picked up\n+15 Agility\n..."

-- Users can then search:
-- "study" - finds profession skill items
-- "tooltip%=equip" - finds items with "equip" in tooltip
-- "name:sword AND NOT tooltip:bind" - swords that don't bind
```

### Refresh (`refresh.lua`)

Coordinates bag updates and refresh operations.

#### Features
- **Event Batching**: Groups multiple update events
- **Combat Safety**: Defers certain operations during combat
- **Sort Integration**: Executes item restacking/sorting
- **Update Queue**: Manages pending updates
- **Draw Coordination**: Triggers UI redraws after data updates

#### Update Flow
1. WoW events trigger updates (BAG_UPDATE, etc.)
2. Events are queued in UpdateQueue
3. StartUpdate processes the queue
4. Items module refreshes data
5. Draw operations update the UI

### Equipment Sets (`equipmentsets.lua`)

Tracks which items belong to equipment sets, and makes each set's category.

#### Features
- **Set Detection**: Identifies items in equipment sets (`GetItemSets(bag, slot)`, a map rebuilt every sweep)
- **Multi-Set Support**: Items can belong to multiple sets
- **Cross-Version Support**: Works on Retail and Classic
- **Gear Set Categories**: `Update(ctx)` lists every set (`GetSets()`: `{ id, name }`) and hands them to
  `Categories:SyncGearSets`, which makes a `Gear: <set>` category for each from what the profile saved for the set's ID
  (`DB:GetGearSet`). A set's category receives its items in the order of the Categories list and updates when the set
  is renamed. A set another category (yours or a plugin's) is named after receives none, and its items go to that category
  instead. After `EQUIPMENT_SETS_CHANGED` (`SetsChanged`), a set the last read listed and this one does not was
  deleted: `Categories:ForgetGearSets` deletes what was saved for it first (`.claude/rules/category-lifecycle.md` §12)

### Quest Items (`questitems.lua`)

Reads the item objectives of the quests in the quest log (`.claude/rules/quest-items.md`).

#### Features
- **Item Names**: `ObjectiveItemName(objective)` is an `"item"` objective's text without its count and the colon beside
  it ("3/10 Wolf Pelt", "Wolf Pelt: 3/10" are "Wolf Pelt"); no API names the item an objective asks for
- **The Log**: `Read()` reads every quest shown in the log (`C_QuestLog.GetInfo` on retail and WoW: Forever,
  `GetQuestLogTitle` on the Classic clients) and every quest read before that is still in it (`C_QuestLog.IsOnQuest`),
  so a quest under a collapsed header remains read; `QUEST_ACCEPTED` (`Accepted`) adds the quest accepted. It returns
  whether the names asked for changed, and a change starts a new `generation`
- **What the Bags Read**: `Enabled()` (Quest Items in Quest Section), `Needs(name)`, `Stamp()` (part of every item's
  category stamp: "off" or the generation) and `ClassName()` (Blizzard's name for the Quest item class)
- **Updates**: `QUEST_LOG_UPDATE`, bucketed, runs `Update(ctx)`: `"off"`, `"unchanged"`, or `"changed"` with a
  recalculation of the backpack and the open bank and guild bank (`bags/Rederive`)
- **Diagnostics**: `Dump()`, in the `/bbdb` dump (`debugDumpExtras.questItems`)

### Binding (`binding.lua`)

Determines item binding status and scope.

#### Binding Types
- `NONBINDING` - Never binds
- `BOE` - Bind on Equip
- `BOU` - Bind on Use
- `BNET` - Battle.net bound
- `WUE` - Warbound until Equipped (Retail)
- `SOULBOUND` - Bound to character
- `ACCOUNT` - Account-bound/Warbound
- `QUEST` - Quest item
- `REFUNDABLE` - Can be refunded

### Loader (`loader.lua`)

Performs asynchronous item data loading.

#### Features
- **Batch Processing**: Loads items in batches for performance
- **Continuable Pattern**: Uses WoW's async loading API
- **Equipment Support**: Special handling for equipped items
- **Memory Efficient**: Cleans up after loading

### Slots (`slots.lua`)

Manages slot information and change tracking.

#### Features
- **Change Detection**: Tracks added/removed/updated items
- **Empty Slot Management**: Maintains lists of free slots
- **Stack Integration**: Coordinates with stacking system
- **Changeset Generation**: Provides item change information

### Stacks (`stacks.lua`)

Manages item stacking logic.

#### Features
- **Stack Tracking**: Groups stackable items
- **Root Item Selection**: Selects primary stack item
- **Dynamic Updates**: Adjusts as items are added/removed
- **Count Management**: Tracks total stack counts

### Automation (`automation.lua`)

Actions applied automatically to a category's backpack items, set in its Automation tab
(`.claude/rules/automation.md`). Every list reads the bags' last read; the client is queried about a slot
only when acting on it (`StillThere`).

#### Features
- **Auto Sell** (`OnMerchantShow`, `SellList`): sells a category's items when a merchant opens, through
  the Seller (`seller.lua`), one item at a time; a category that confirms is placed in BetterBags Next's
  vendor dock (`SaleOffer`)
- **Destroy What Can't Be Sold** (`DestroyQueue`, `DestroyNext`): destroys what no merchant buys, one
  item per click or key press
- **Auto Deposit** (`OnBankShow`, `DepositList`, `StartDeposit`): when the bank opens, deposits a
  category's items into the character's bank or the Warbank, the frame after, all at once; Shift held
  prevents depositing them, and what the Warbank rejects stays in the bags
- **Blocked items** (`BlockedReason`): items whose data has not loaded, whose upgrade state is unknown, in
  an equipment set, or still refundable

### Food & Drink (`fooddrink.lua`)

Which items BetterBags Next's Food & Drink bar selects (`.claude/rules/food-drink.md` §1, §2).

- **What counts**: `FoodDrink:Kind(data)` returns "food", "drink", "both" or nothing for an item in the bags, by the spell it
  casts when used (`C_Item.GetItemSpell`): its name compared with what the client calls three reference spells in its
  own language (Food 433, Drink 430, Food & Drink 369166, read once with `C_Spell.GetSpellName`), and a mage's conjured
  food by its spell ID (it is named Refreshment, as buff food is). Only consumables count; buff food and alcohol never do.
- **The pick**: `FoodDrink:Picks()` returns `{ food = pick?, drink = pick? }`, where each pick is the stack of the
  selected item and the count of every stack of that item. Selection order: with `nextFoodDrink.conjuredFirst` on
  (default on), a conjured item (whose `itemInfo.tooltipMarks.conjured` is true, set by `TooltipScanner` on every
  client when a tooltip line equals `ITEM_CONJURED`, "Conjured Item") before any non-conjured item; then
  `nextFoodDrink.pick` (highest or lowest item level); then the lower item ID; of that item, the smallest stack,
  then the first bag and slot.
- **When**: on every committed read of the backpack (`items/RefreshBackpack/Done`) and `fooddrink/OptionsChanged`;
  `fooddrink/Changed` is sent only when a pick changed. In combat nothing changes, and one read is delayed until combat ends
  (`Async:AfterCombat`).

### Groups (`groups.lua`)

A bag's tabs of categories (`.claude/rules/groups.md`): creating, renaming and deleting groups,
assigning a category to one, and the group shown. The data is saved by `core/database.lua`; which tab
each category is on is worked out when a bag is recalculated (`items:Phase10_PartitionIntoTabs`).

`HiddenGroups(kind, tabs, shownID)` returns which groups' tabs Hide Empty Groups leaves out (groups.md §3): with
the bag's setting on, every group but its default ones and the one shown with no item in the bag's data by
tab (`slotInfo.tabs`, each tab's `totalItems`), unless a category was assigned to it since that data was worked
out (`AssignCategoryToGroup` records the data it was assigned against, so a group a section was just dropped on
retains its tab until the bag is recalculated). `SameGroups(a, b)` compares two such sets.

#### Messages
- `groups/Created (ctx, group)`, `groups/Changed (ctx, groupID, name, oldName, kind)`
- `groups/Deleted (ctx, groupID, groupName, kind, wasActive)`: sent once the database has deleted the
  group and, if it was shown, made the default group active; `wasActive` indicates whether it was the one
  shown, so a bag switches to the default group
- `groups/CategoryAssigned`, `groups/CategoryRemoved`, `groups/ActiveChanged`
- `groups/HideEmptyChanged (ctx, kind, value)`: a bag's Hide Empty Groups was set (the settings catalog sends
  it); the bag lists its tabs again

## Usage Examples

### Refreshing Bags
```lua
local ctx = Context:New()
items:RefreshBackpack(ctx)
items:RefreshBank(ctx)
```

### Creating Custom Categories
```lua
categories:CreateCategory(ctx, {
  name = "Consumables",
  itemList = {[12345] = true}, -- Item IDs
  enabled = {
    [const.BAG_KIND.BACKPACK] = true,
    [const.BAG_KIND.BANK] = true
  }
})
```

### Searching Items
```lua
-- Find all epic items above level 60
local results = search:Search("rarity=epic AND level>60")

-- Find items by name
local potions = search:Search("name%=potion")
```

### Tracking Equipment Sets
```lua
local sets = equipmentSets:GetItemSets(bagID, slotID)
if sets then
  print("Item belongs to:", table.concat(sets, ", "))
end
```

## Architecture

### Data Flow
1. **Event System** → Triggers refresh
2. **Refresh Module** → Coordinates updates
3. **Loader** → Asynchronously loads item data
4. **Items Module** → Processes and caches data
5. **Search/Categories** → Index and categorize
6. **UI Layer** → Displays organized items

### Performance Considerations
- **Async Loading**: Prevents UI freezing
- **Batch Processing**: Reduces frame drops
- **Indexed Search**: O(1) lookups for most queries
- **Change Detection**: Only updates modified items
- **Smart Caching**: Minimizes API calls

## Events

### Incoming Events
- `BAG_UPDATE` - Bag contents changed
- `BAG_UPDATE_DELAYED` - Batched bag updates
- `EQUIPMENT_SETS_CHANGED` - Equipment sets modified
- `MERCHANT_SHOW` / `BANKFRAME_OPENED` - Category automation sells or deposits
- `bags/RefreshAll` - Manual refresh request
- `bags/SortBackpack` - Sort request

### Outgoing Events
- `items/RefreshBackpack/Done` - Backpack refresh complete
- `items/RefreshBank/Done` - Bank refresh complete
- `categories/Changed` - Categories modified
- `bags/Draw/Backpack/Done` - UI draw complete

## Dependencies

### Required Modules
- **Context**: Context management
- **Events**: Event system
- **Constants**: Constant definitions
- **Database**: Persistent storage
- **Debug**: Debugging utilities
- **Async**: Asynchronous operations
- **Trees**: Interval tree for search
- **QueryParser**: Search query parsing
- **Localization**: String translations

## Configuration

The Data module respects various database settings:
- `GetMarkRecentItems()` - Track new items
- `GetNewItemTime()` - New item duration
- `GetStackingOptions()` - Stacking preferences
- `GetCategoryFilter()` - Category display options

## Best Practices

1. **Always use Context**: Pass context through operations for tracing
2. **Batch Operations**: Group multiple changes when possible
3. **Check Combat State**: Defer heavy operations during combat
4. **Clean Up Resources**: Clear caches when appropriate
5. **Validate Data**: Check for nil/empty before processing

## Technical Notes

- **Slot Keys**: Format is `bagID_slotID` (e.g., "0_1")
- **Item Hashing**: Includes item ID, enchants, gems, binding
- **N-gram Index**: Supports incremental prefix search
- **Interval Trees**: Red-black trees for number ranges
- **Equipment Slots**: Special handling for worn items

## Debugging

Enable debug logging:
```lua
debug:Enable("Items")
debug:Enable("Search")
```

Common debug points:
- Item loading delays
- Category assignment issues
- Search index mismatches
- Stacking problems
- Refresh timing
