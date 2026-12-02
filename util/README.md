# BetterBags Utilities Module

The utilities module provides essential helper functions, data structures, and algorithms that support various aspects of the BetterBags addon functionality.

## Table of Contents

- [Overview](#overview)
- [Core Utilities](#core-utilities)
  - [Bucket System](#bucket-system-bucketlua)
  - [Color Interpolation](#color-interpolation-colorlua)
  - [Cursor Placement](#cursor-placement-cursorplacementlua)
  - [Movement Flow Detection](#movement-flow-detection-movementflowlua)
  - [Query Parser](#query-parser-querylua)
  - [Serialization](#serialization-serializationlua)
  - [Sorting System](#sorting-system-sortlua)
- [Data Structures](#data-structures)
  - [Interval Tree](#interval-tree-treesintervaltreelua)
  - [Trees Module](#trees-module-treestreeslua)
- [Usage Examples](#usage-examples)
- [API Reference](#api-reference)

## Overview

The utilities module provides fundamental services including:
- Timer management and delayed execution
- Color calculations for item level display
- Context detection for item movement
- Placing the item on the cursor into a free bag slot
- Search query parsing and evaluation
- Frame resizing functionality
- Comprehensive sorting algorithms
- Window state management
- Advanced data structures

## Core Utilities

### Bucket System (`bucket.lua`)

Provides a system for delayed function execution with automatic cancellation of duplicate calls.

**Purpose:**
- Prevent rapid repeated function calls
- Batch operations for performance
- Debounce event handlers

**Key Features:**
```lua
---@class BucketFunction
---@field name string
---@field func fun()
---@field delay number
```

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `Later(name, delay, func)` | Schedule delayed execution | `string`, `number`, `function` | - |

**Usage Example:**
```lua
-- Debounce rapid updates
bucket:Later("UpdateItems", 0.5, function()
  -- This will only run once even if called multiple times
  RefreshAllItems()
end)
```

### Color Interpolation (`color.lua`)

Calculates appropriate colors for item level display using discrete tiers (low/mid/high/max) based on dynamic breakpoints.

**Color Table:**
```lua
-- Item level to RGB color mapping
[1] = {0.62, 0.62, 0.62},    -- Gray
[300] = {0, 0.55, 0.87},      -- Blue
[420] = {1, 1, 1},            -- White
[489] = {1, 0.5, 0}           -- Orange
```

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `GetItemLevelColor(itemLevel)` | Get RGB color for item level | `number` | `r, g, b` |

**Algorithm:**
- Finds lower and upper bounds for given value
- Performs linear interpolation between colors
- Handles edge cases gracefully

### Cursor Placement (`cursorplacement.lua`)

Puts the item on the cursor into a free slot of the bags a bag window shows, the way dropping it on that slot does. Bag windows call it when an item is dropped anywhere on them, or when they are left-clicked while one is held (`bagProto:WatchMouse`, `frames/bag.lua`); section titles call it for a drop without Shift.

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `PlaceCursorItem(kind, bankTab)` | Process an item dropped on a window | `BagKind`, active bank tab or `nil` | `"placed"`, `"returned"`, `"full"` or `"ignored"` |
| `TargetBags(kind, bankTab)` | The bags a drop can fill, in the order checked | `BagKind`, `number?` | `number[]` |
| `FindFreeSlot(bags, itemID)` | The slot an item is placed in | `number[]`, `number` | `bagid?, slotid?` |
| `ShowsWarbank(kind, bankTab)` | Whether the window shows the Warbank | `BagKind`, `number?` | `boolean` |
| `IsWindowBag(kind, bagid)` | Whether a window shows a bag | `BagKind`, `number` | `boolean` |

**Rules:**
- Only items (`GetCursorInfo()` type `"item"`); vendor items and money are ignored.
- An item picked up from the same window returns to its slot (`ClearCursor`); the bank window counts both bank types.
- The backpack window fills `BACKPACK_BAGS`; the bank window fills the Warbank while its active tab is a Warbank tab, else the character bank, active tab first.
- A bag made for the item is selected first (a profession bag of its family, the reagent bag for a crafting reagent, the keyring for a key on Classic Era, TBC Anniversary and WoW: Forever), else the first bag that accepts any item, backpack first. A specialized bag the item does not fit is never used; bag items are placed only in plain bags.
- Free slots are read from the client at the drop (`C_Container.GetContainerFreeSlots`), never from committed data.
- A refundable item is left on the cursor while the bank shows the Warbank.
- No room: `UIErrorsFrame` shows `ERR_INV_FULL` (`ERR_BANK_FULL` for the bank).
- Placement is `C_Container.PickupContainerItem(bag, slot)`, which is not protected; nothing Blizzard's code reads is written, so a drop taints nothing. See `.claude/rules/bag-drop-zone.md`.

### Movement Flow Detection (`movementflow.lua`)

Detects the current context for item movement operations.

**Movement Flow Types:**
```lua
MOVEMENT_FLOW = {
  UNDEFINED = -1,
  BANK = 0,
  WARBANK = 2,
  SENDMAIL = 3,
  TRADE = 4,
  NPCSHOP = 5
}
```

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `GetMovementFlow()` | Get current movement context | - | `MovementFlowType` |
| `AtSendMail()` | Check if at mail | - | `boolean` |
| `AtTradeWindow()` | Check if trading | - | `boolean` |
| `AtNPCShopWindow()` | Check if at vendor | - | `boolean` |

**Context Detection:**
- Checks open UI frames
- At the bank: `WARBANK` while the bank's `bankTab` is a Warbank tab, else `BANK`
- Accounts for retail and classic differences
- No flow names a reagent bank: no supported client has one (`.claude/rules/patterns-state.md`)

### Query Parser (`query.lua`)

A complete lexer and parser for search query syntax, supporting complex boolean expressions.

**Supported Syntax:**
- Boolean operators: `AND`, `OR`, `NOT`
- Conditions written one after another with nothing between them are joined by `AND`: `Ruby Ring` is `Ruby AND Ring`, `salt not pepper` is `salt AND NOT pepper` (an unquoted word right before `(` is a function call, so `AND` is required before a group there)
- Comparison operators: `=`, `!=`, `<`, `<=`, `>`, `>=`, `%=`
- Parentheses for grouping
- Quoted strings for exact matches
- A trailing `group by <none|type|subtype|expansion|exp>` clause is left out of the search (`GroupByClause`)

**Query Node Types:**
```lua
---@class QueryNode
---@field type string      -- "term", "logical", "comparison", "paren"
---@field value? string
---@field left? QueryNode
---@field right? QueryNode
---@field operator? string
---@field field? string
---@field expression? QueryNode
```

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `Query(input)` | Parse query string, without a trailing `group by` clause | `string` | `QueryNode?` (`nil` when it does not parse) |
| `GroupByClause(input)` | Splits a rule's trailing `group by <word>` clause from it (`DB:NormalizeCategories` moves it to the category's Group By) | `string` | `string, number?` (the rule without the clause, and the group by it names from `GROUP_BY_WORDS`; `nil` for none) |
| `Context(input, cursor)` | Returns the syntactic context at `cursor` (a byte offset): whether the query accepts a condition, an operator, a value, `AND`, `OR`, or nothing; the word at `cursor` and the byte range a suggestion replaces; and the field and operator of a value. Derived from lexer tokens alone so partially typed queries resolve. Used by the Search Rule tab's suggestions (`.claude/rules/search-completion.md` §1). | `string`, `number` | `QueryContext?` (`nil` when the lexer cannot read `input`) |

**Example Queries:**
```lua
-- Simple search
"sword"

-- Field comparison
"ilvl >= 400"

-- Complex boolean
"(type = 'Armor' AND ilvl > 350) OR quality = 'Epic'"

-- With NOT operator
"NOT soulbound AND tradeable"
```

### Serialization (`serialization.lua`)

The text a player shares their categories, or one category, as (`DB:ExportSettings`, `DB:ExportCategory`, `DB:ReadImport`; `.claude/rules/import-export.md`).
Pasted text is untrusted, so it is read as data and never run.

| Function | Description | Returns |
|----------|-------------|---------|
| `Encode(value)` | CBOR, compressed with Deflate, in Base64 (`C_EncodingUtil`, every client) | `string` |
| `Decode(text)` | Reads what `Encode` wrote; rejects text that is not Base64, not compressed, not CBOR or not a table | `table` or `nil, reason` |
| `DecodeLegacy(text)` | Reads a `!BB` string exported before #1317 (Base64 of a Lua table constructor) with a parser for exactly what the old writer wrote | `table` or `nil, reason` |
| `DeepCopy(value)` | A copy of a table and everything in it, metatables included | `any` |

### Sorting System (`sort.lua`)

Comprehensive sorting algorithms for both sections and items.

**Sort Types:**

**Section Sorting:**
```lua
SECTION_SORT_TYPE = {
  ALPHABETICALLY = 1,
  SIZE_ASCENDING = 2,
  SIZE_DESCENDING = 3
}
```

**Item Orders** (`.claude/rules/item-sort.md`): an order is a list of keys (`const.ITEM_ORDER_KEY`), the first deciding,
each next one breaking the ties of those before it, then the name (when not one of them), the bigger pile and the GUID.
A bag has one in each view (`DB:GetItemOrder`, chosen with Item Order, Then By and And Then By on its Layout tab); a
category may have its own (`Categories:ItemOrderOf`, its Item Order tab).

| Key | Name in the dropdowns | Order |
|-----|-----------------------|-------|
| `name` | Name | A to Z |
| `quality` | Quality | highest first |
| `itemLevel` | Item Level | current item level, highest first |
| `upgradeTrack` | Upgrade Track | the item level the track upgrades to, highest first; no track last (offered only where the client has `C_Item.GetItemUpgradeInfo`) |
| `equipmentSlot` | Equipment Slot | the character sheet's order, then weapons, then what is equipped elsewhere; not equipment last |
| `itemType` | Item Type | class ID, then subclass ID |
| `expansion` | Expansion | oldest first |
| `count` | Count | the count the button shows, highest first |
| `sellPriceStack` | Sell Price (Stack) | what the stack the button shows sells for (`items:SellPriceOf` times its count), highest first |
| `sellPriceEach` | Sell Price (Each) | what one sells for, highest first |

**Key Functions:**

| Function | Description | Parameters | Returns |
|----------|-------------|------------|---------|
| `GetSectionSortFunction(kind, view)` | Get section sort function | `BagKind`, `BagView` | `function` |
| `GetItemDataSortFunction(kind, view)` | What the data pipeline sorts a bag's items with: each category's own order where it has one, else the bag's | `BagKind`, `BagView` | `function` |
| `ItemDataComparator(order)` | The comparison of two items' data an order makes | `ItemOrderKey[]` | `function` |
| `ItemOrderKeys()` | The keys an order is chosen from on this client, in the dropdowns' order | - | `ItemOrderKey[]` |
| `OffersItemOrderKey(key)` | Whether this client offers a key | `ItemOrderKey` | `boolean` |
| `ItemOrderKeyName(key)` | A key's name in the dropdowns | `ItemOrderKey` | `string` |
| `ItemOrderChoices(order, tier)` | What a tier's dropdown lists: every key for the first, None and the keys not taken above for a later one | `ItemOrderKey[]`, `number` | `string[]` |
| `ItemOrderChoice(order, tier)` | What a tier's dropdown shows | `ItemOrderKey[]`, `number` | `string` |
| `WithItemOrderChoice(order, tier, choice)` | A new order with a tier set: a key is removed from the tier below that contained it, and None removes a later tier | `ItemOrderKey[]`, `number`, `string` | `ItemOrderKey[]` |
| `SortSectionsByPriority(kind, a, b)` | Priority-based section sort | `BagKind`, `Section`, `Section` | `boolean, boolean` |

**Sort Algorithms:**

**Sections:**
- Alphabetical with special handling for "Recent Items" and "Free Space"
- Size-based (ascending/descending) with item count
- Custom priority pinning

The sell price is Auto Sell's: the item's link's price once loaded, else its base item's, and 0 for an item no merchant buys (`hasNoValue`), so those go last.

**Special Cases:**
- Free slots and gaps always sort last; two items either of which lacks its data are left unordered
- Slot order (Show Bags, `SortItemDataBySlot`): by bag, then slot, the backpack's keyring (Classic Era, TBC Anniversary, WoW: Forever) after every bag
- Recent Items section always first
- Fill-width sections sort separately
- Invalid data handling

## Data Structures

### Interval Tree (`trees/intervaltree.lua`)

A binary search tree optimized for interval queries and range operations.

**Features:**
- O(log n) insertion
- Efficient range queries
- Metadata storage per node
- Min/max tracking

**IntervalTreeNode:**
```lua
---@class IntervalTreeNode
---@field value number
---@field left? IntervalTreeNode
---@field right? IntervalTreeNode
---@field min number
---@field max number
---@field data? table<any, any>
```

**Methods:**

| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `Insert(value, data)` | Add value with metadata | `number`, `table` | - |
| `LessThan(value)` | Find nodes < value | `number` | `IntervalTreeNode[]` |
| `LessThanEqual(value)` | Find nodes ≤ value | `number` | `IntervalTreeNode[]` |
| `GreaterThan(value)` | Find nodes > value | `number` | `IntervalTreeNode[]` |
| `GreaterThanEqual(value)` | Find nodes ≥ value | `number` | `IntervalTreeNode[]` |
| `ExactMatch(value)` | Find exact value | `number` | `IntervalTreeNode?` |
| `RemoveData(value, key)` | Remove metadata | `number`, `any` | - |

**Use Cases:**
- Item level range queries
- Price range filtering
- Time-based lookups

### Trees Module (`trees/trees.lua`)

Factory module for creating tree data structures.

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `NewIntervalTree()` | Create interval tree | - | `IntervalTree` |

## Usage Examples

### Bucket Timer Example
```lua
-- Batch multiple rapid updates
function OnItemUpdate()
  bucket:Later("RefreshDisplay", 0.1, function()
    -- Will only execute once after 0.1 seconds
    -- even if OnItemUpdate is called 100 times
    RefreshEntireDisplay()
  end)
end
```

### Color Interpolation Example
```lua
-- Get color for item level 385
local r, g, b = color:GetItemLevelColor(385)
itemLevelText:SetTextColor(r, g, b)
```

### Movement Flow Example
```lua
-- Detect current context
local flow = movementFlow:GetMovementFlow()
if flow == const.MOVEMENT_FLOW.NPCSHOP then
  -- At vendor, enable sell mode
  EnableQuickSell()
elseif flow == const.MOVEMENT_FLOW.WARBANK then
  -- At warbank, show account-wide items
  ShowAccountItems()
end
```

### Query Parser Example
```lua
-- Parse complex search query
local ast = QueryParser:Query("ilvl >= 400 AND (type = 'Weapon' OR type = 'Armor')")
if ast then
  -- Evaluate AST against items
  EvaluateQuery(ast, item)
end
```

### Sorting Example
```lua
-- The backpack's items, each category's by its own order where it has one
local sortFunc = sort:GetItemDataSortFunction(
  const.BAG_KIND.BACKPACK,
  const.BAG_VIEW.SECTION_GRID
)
table.sort(itemDataList, sortFunc)

-- Gear by slot, then item level
table.sort(gear, sort:ItemDataComparator({ const.ITEM_ORDER_KEY.EQUIPMENT_SLOT, const.ITEM_ORDER_KEY.ITEM_LEVEL }))
```

### Interval Tree Example
```lua
-- Create tree for item level ranges
local ilvlTree = trees.NewIntervalTree()

-- Insert items with their item levels
ilvlTree:Insert(385, {itemID = 12345, name = "Epic Sword"})
ilvlTree:Insert(400, {itemID = 67890, name = "Legendary Axe"})

-- Find all items with ilvl >= 390
local highLevel = ilvlTree:GreaterThanEqual(390)
for _, node in ipairs(highLevel) do
  print(node.data.name, node.value)
end
```

## API Reference

### Bucket Module
```lua
bucket:Later(name: string, delay: number, func: function)
```

### Color Module
```lua
color:GetItemLevelColor(itemLevel: number): number, number, number
```

### CursorPlacement Module
```lua
cursorPlacement:PlaceCursorItem(kind: BagKind, bankTab: number?): string
cursorPlacement:TargetBags(kind: BagKind, bankTab: number?): number[]
cursorPlacement:FindFreeSlot(bags: number[], itemID: number): number?, number?
cursorPlacement:ShowsWarbank(kind: BagKind, bankTab: number?): boolean
cursorPlacement:IsWindowBag(kind: BagKind, bagid: number): boolean
```

### MovementFlow Module
```lua
movementFlow:GetMovementFlow(): MovementFlowType
movementFlow:AtSendMail(): boolean
movementFlow:AtTradeWindow(): boolean
movementFlow:AtNPCShopWindow(): boolean
```

### QueryParser Module
```lua
QueryParser:Query(input: string): QueryNode?
QueryParser:GroupByClause(input: string): string, number?
QueryParser:Context(input: string, cursor: number): QueryContext?
```

### Serialization Module
```lua
serialization:Encode(value: table): string
serialization:Decode(text: string): table?, string?
serialization:DecodeLegacy(text: string): table?, string?
serialization:DeepCopy(value: any): any
```

### Sort Module
```lua
sort:GetSectionSortFunction(kind: BagKind, view: BagView): function
sort:GetItemDataSortFunction(kind: BagKind, view: BagView): function
sort:ItemDataComparator(order: ItemOrderKey[]): function
sort:ItemOrderKeys(): ItemOrderKey[]
sort:OffersItemOrderKey(key: ItemOrderKey): boolean
sort:ItemOrderKeyName(key: ItemOrderKey): string
sort:ItemOrderChoices(order: ItemOrderKey[], tier: number): string[]
sort:ItemOrderChoice(order: ItemOrderKey[], tier: number): string
sort:WithItemOrderChoice(order: ItemOrderKey[], tier: number, choice: string): ItemOrderKey[]
```

### Trees Module
```lua
trees.NewIntervalTree(): IntervalTree
IntervalTree:Insert(value: number, data: table)
IntervalTree:LessThan(value: number): IntervalTreeNode[]
IntervalTree:GreaterThan(value: number): IntervalTreeNode[]
IntervalTree:ExactMatch(value: number): IntervalTreeNode?
```

## Best Practices

### Performance
- Use bucket timers for expensive operations
- Cache sort functions when possible
- Reuse interval trees for repeated queries
- Minimize query parsing in hot paths

### Error Handling
- Query parser returns nil on invalid syntax
- Movement flow defaults to UNDEFINED
- Sort functions guard against invalid data
- Window groups require fadeIn/fadeOut animations

### Memory Management
- Clear interval trees when data changes significantly
- Release window group references when done
- Bucket timers auto-cleanup after execution

## Integration with Other Modules

- **Items Module**: Uses sorting for item organization
- **Search Module**: Uses query parser for search syntax
- **Frames Module**: Uses cursor placement for drops on bag windows and section titles
- **Data Module**: Uses movement flow for context
- **Views Module**: Uses window groups for panels
- **Database Module**: Stores sort preferences

## Common Patterns

### Debouncing
```lua
-- Prevent rapid repeated calls
function OnFrequentEvent()
  bucket:Later("UniqueKey", 0.5, ExpensiveOperation)
end
```

### Context-Aware Actions
```lua
-- Different behavior based on context
local flow = movementFlow:GetMovementFlow()
local handler = flowHandlers[flow] or defaultHandler
handler:Execute()
```

### Progressive Sorting
```lua
-- Multi-level sort
table.sort(items, function(a, b)
  -- Primary: Quality
  if a.quality ~= b.quality then
    return a.quality > b.quality
  end
  -- Secondary: Name
  if a.name ~= b.name then
    return a.name < b.name
  end
  -- Tertiary: Count
  return a.count > b.count
end)
```

## Debugging

### Query Parser Validation
```lua
local ast = QueryParser:Query(userInput)
if not ast then
  print("Invalid query syntax")
else
  -- Valid query
end
```

### Movement Flow Logging
```lua
local flow = movementFlow:GetMovementFlow()
local flowNames = {
  [const.MOVEMENT_FLOW.BANK] = "Bank",
  [const.MOVEMENT_FLOW.WARBANK] = "Warbank",
  -- etc.
}
print("Current context:", flowNames[flow] or "Unknown")
```

## Notes

- All utilities are designed to be stateless where possible
- Most functions are pure and side-effect free
- Performance-critical code is optimized
- Retail/Classic compatibility is maintained
