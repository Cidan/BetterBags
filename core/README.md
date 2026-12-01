# Core Module

This folder contains the core systems and foundational modules that power the BetterBags addon. These modules provide essential functionality including event handling, data management, UI hooks, and cross-version compatibility.

## Overview

The core module provides the fundamental infrastructure for BetterBags, including initialization, event management, database operations, and system-wide utilities. It serves as the backbone that all other modules depend on.

## Files

### async.lua

Provides asynchronous execution capabilities using coroutines to prevent UI freezing during heavy operations.

#### Key Functions

- **`Do(ctx, fn, event)`**: Runs a coroutine function with no delay between yields
- **`DoWithDelay(ctx, delay, fn, event)`**: Runs a coroutine with specified delay between yields
- **`Each(ctx, list, fn, event)`**: Iterates over a list, processing one item per frame
- **`Batch(ctx, count, list, fn, event)`**: Processes items in batches per frame
- **`StableIterate(ctx, delta, list, fn, event)`**: Adjusts iteration speed based on framerate
- **`Chain(ctx, event, ...)`**: Executes functions sequentially, one per frame
- **`Until(ctx, fn, event)`**: Repeatedly calls function until it returns true
- **`AfterCombat(ctx, cb)`**: Delays execution until player leaves combat
- **`Yield()`**: Wrapper for coroutine.yield()

### boot.lua

Performs the initial bootstrapping of the addon and creates the root module.

- Creates the main BetterBags addon using AceAddon-3.0
- Sets default module state to disabled
- Defines keybinding names for bag toggle and search

### constants.lua

Contains all constant values, enumerations, and configuration defaults used throughout the addon.

#### Key Constants

- **Bag Types**: `BAG_KIND` (BACKPACK, BANK)
- **Bag Lists**: `BACKPACK_BAGS`, `BANK_BAGS`, `ACCOUNT_BANK_BAGS` and their variants: which container IDs each bag window reads. On WoW: Forever the keyring (`Enum.BagIndex.Keyring`, -1) is a backpack bag while `C_ActionBar.ShouldShowKeyring()` is true, with no bag slot button (`.claude/rules/camelot-forever.md` §7)
- **Bank Tabs**: Definitions for different bank tab types
- **View Modes**: `BAG_VIEW` (ONE_BAG, SECTION_GRID, LIST, SECTION_ALL_BAGS)
- **Sort Types**: `SECTION_SORT_TYPE`; `ITEM_ORDER_KEY`, the keys an item order is a list of (`DEFAULT_ITEM_ORDER`, at most `ITEM_ORDER_DEPTH`; `.claude/rules/item-sort.md`); `ITEM_SORT_TYPE`, the seven orders a profile saved before, which `DB:MigrateItemOrders` turns into keys
- **Item Quality**: Quality levels and color mappings
- **Expansions**: Expansion type mappings
- **Bag Families**: Specialty bag type definitions, and `EMPTY_SLOT_FAMILY_ICON`: each bag family's glyph file for its empty slots (`EMPTY_SLOT_FAMILY_ICON_DEFAULT`, the reagent bag's, for a family with none; `.claude/rules/item-drawing.md` §11)
- **UI Offsets**: Layout constants for UI positioning
- **Database Defaults**: Default configuration values

### context.lua

Provides a context system for passing state between function calls, similar to Go's context package.

#### Key Methods

- **`New(event)`**: Creates a new context object
- **`Set(key, value)`**: Stores a value in the context
- **`Get(key)`**: Retrieves a value from the context
- **`Event()`**: Returns the event that created the context
- **`Cancel()`**: Cancels the context
- **`Timeout(seconds, callback)`**: Auto-cancels context after timeout
- **`Copy()`**: Creates a copy of the context

### database.lua

Manages all persistent data storage and settings using AceDB-3.0.

#### Key Functions

- **Bag Settings**: Position, view, size, opacity, scale management
- **Category Management**: Custom category creation, deletion, and item assignment
- **Filter Settings**: Category filters, stacking options, sorting preferences
- **Item Settings**: Item level display, new item marking, item locking, and per-character max item level tracking (emits `itemLevel/MaxChanged` for color refresh)
- **Interactions**: what the backpack does at each interaction, by its name in `Enum.PlayerInteractionType`, and
  with Blizzard's Character panel, `"CharacterFrame"` (`GetInteractionBags`, `SetInteractionBags`: `"openClose"` by
  default, `"none"` for the Character panel, `"open"`; `.claude/rules/interaction-bags.md`)
- **Design and Integration Switches**: `GetNextEnabled`; BetterBags Next's vendor and guild bank windows
  (`GetNextVendorEnabled`, `GetNextGuildBankEnabled`, `.claude/rules/next-bagsystem.md` §11g); the QuickFind
  integration (`GetQuickFindEnabled`, `.claude/rules/quickfind.md`); each on by default but BetterBags Next
- **Migration**: Applies database schema updates between versions (`DB:Migrate`, run at every load). Among them, `RenameRepeatedTypeCategories` moves the hidden state (`categoryOptions`), pinned order (`customSectionSort`) and group assignments (`categoryToGroup`) saved under a built-in category name that repeated its item type ("Quest - Quest") to its current name ("Quest"), skipping custom categories and preserving a setting already saved under the current name. Migrations never drop a pin because its category has no stored filter: built-in categories have none (issue #1107, `.claude/rules/category-lifecycle.md` §3). `SplitSizeOptions` assigns every BetterBags Next bag, the vendor too, the Size tab settings the player chose when one set sized every bag (`nextIconScale`, `nextBagScale`, `nextFitNamesWhileOpen`, `nextAutosize`, now `nextSizeOptions[kind]`), leaving each bag its own default where none was chosen, and drops the old keys; it runs after a profile copy too (`.claude/rules/next-bag-settings.md` §4)

### bagsystem.lua

Makes the bags in one of the two designs, the classic bags or BetterBags Next, each in an event scope of its own,
and switches between them without a reload (`Switch`, `.claude/rules/next-bagsystem.md` §11). With BetterBags Next
in use, its vendor and guild bank, which stand in for Blizzard's merchant and guild bank frames, are each switched
off and on at once (`SetVendorEnabled`, `SetGuildBankEnabled`, §11g): off, the panel answers nothing and Blizzard's
frame shows the vendor or the guild bank. Every switch is rejected where an affected frame is open
(at a vendor, at the guild bank; the design switch also in combat and at the bank). Every bag window it makes is handed
to the gamepad support as it is made (`Gamepad:Add`, `integrations/gamepad.lua`, `.claude/rules/gamepad.md`), which
`init.lua` starts before the bags are made.

### events.lua

Comprehensive event handling system built on AceEvent-3.0.

#### Key Features

- **`RegisterMessage(event, callback)`**: Registers addon message handlers
- **`RegisterEvent(event, callback)`**: Registers WoW event handlers
- **`SendMessage(ctx, event, ...)`**: Sends messages with context
- **`BucketEvent(event, callback)`**: Batches rapid events (0.2s delay)
- **`GroupBucketEvent(events, messages, callback)`**: Groups multiple events
- **`CatchUntil(caughtEvent, finalEvent, callback)`**: Collects events until a final event

### fonts.lua

Defines custom fonts used throughout the addon.

- **`UnitFrame12White`**: White 12pt font for unit frames
- **`UnitFrame12Yellow`**: Yellow 12pt font for highlighting

### hooks.lua

Manages UI hooks and interaction with the default Blizzard interface.

#### Key Features

- Intercepts bag toggle commands
- Responds to NPC interaction windows (vendor, bank, mail, etc.): each opens the backpack and closes it again, only
  opens it, or leaves it unchanged, as the player picks per interaction (`DB:GetInteractionBags`, General >
  Interactions, `.claude/rules/interaction-bags.md`); every one recalculates the bags for the window as it opens
  and closes. A banker that opens the bank with no gossip window first sends `CharacterBanker`, which applies the
  Bank choice. `OpenInteractionWindow` and `CloseInteractionWindow` return the action they performed and the name of
  the choice they read, for the profiler's call trace
- Responds to Blizzard's Character panel (`CharacterPanelShown`, `CharacterPanelHidden`, hooked on `CharacterFrame`
  by `init.lua`) with the same three choices, Leave Alone by default; while the panel and an interaction window are
  both open, the backpack closes only once neither of them that opens it is open (interaction-bags.md §6)
- Forces hiding of Blizzard bag frames
- Manages button highlight states
- Coordinates bag opening/closing with game events

### init.lua

Main initialization module that coordinates addon startup.

#### Key Responsibilities

- Disables tutorial screens incompatible with BetterBags
- Sets up keybinding overrides
- Creates main bag instances (Backpack and Bank)
- Initializes all submodules in correct order
- Registers core event handlers, and hooks Blizzard's `CharacterFrame` (`OnShow`, `OnHide`) for the Character Panel
  setting (`.claude/rules/interaction-bags.md` §6); the interaction window handlers and the Character panel handlers
  are looked up by name on each call, so a profiler capture measures them
- Manages compatibility with other addons via `applyCompat()`

#### Addon Compatibility Checks (`applyCompat`)

`applyCompat()` runs deferred checks for known conflicting addons:

- **BetterBagsElvUISkin** (5s delay): Detected via `C_AddOns.IsAddOnLoaded`; disabled via `C_AddOns.DisableAddOn` and an alert shown via `question:Alert`.
- **PatchWerk** (2s delay): Detected via `C_AddOns.IsAddOnLoaded("PatchWerk")`; shows an undismissable `StaticPopupDialogs` popup (`hideOnEscape = false`, no cancel button). The single "Disable & Reload" button calls `C_AddOns.DisableAddOn("PatchWerk")` then `ReloadUI()`. PatchWerk globally patches WoW functions in a way that breaks all addons, so the user must disable it entirely.

### localization.lua

Core localization system for multi-language support.

- **`G(key)`**: Returns localized string for the given key
- Falls back to key if no translation exists
- Automatically detects client locale

### overrides.lua

Safe file for manual translation overrides.

- Allows manual correction of auto-generated translations
- Preserves custom translations across updates
- Example: `L.data["English text"]["frFR"] = "French translation"`

### pool.lua

Object pooling system for performance optimization.

- **`Create(createFn, resetFn)`**: Creates a new object pool
- **`Acquire(ctx)`**: Retrieves an object from pool or creates new
- **`Release(ctx, item)`**: Returns object to pool after reset
- Reduces garbage collection pressure

### translations.lua

Auto-generated translation file containing all localized strings.

- **DO NOT EDIT** - Generated automatically
- Contains translations for all supported languages
- Use overrides.lua for manual corrections
- Supports: deDE, esES, esMX, frFR, itIT, koKR, ptBR, ruRU, zhCN, zhTW

## Subdirectories

### era/

Contains Classic WoW specific implementations.

#### era/constants.lua
- Classic-specific constant overrides
- Adjusted bag indices for Classic
- Modified UI offsets

#### era/init.lua
- Classic-specific initialization
- Different bag hiding implementation
- Button highlight management for Classic UI

### classic/

Contains additional Classic WoW specific constants.

#### classic/constants.lua
- Classic-only constant definitions

## Integration

The core module is loaded first and provides essential services to all other modules:

```lua
-- Getting core modules
local events = addon:GetModule('Events')
local database = addon:GetModule('Database')
local context = addon:GetModule('Context')
```

## Version Compatibility

The core module accounts for differences between WoW versions:
- Retail (mainline)
- Classic Era
- Burning Crusade Classic
- Cataclysm Classic
- Mists of Pandaria Classic
- WoW: Forever (codename Camelot, a mainline fork that runs the retail paths)

Version detection is done via:
```lua
local isCamelotProject = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
addon.isRetail = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or isCamelotProject
addon.isClassic = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
-- etc.
addon.isForever = addon.isForever == true or isCamelotProject -- TOC flag from core/forever.lua
```

## Performance Considerations

- Uses object pooling to reduce garbage collection
- Implements asynchronous operations to prevent UI freezing
- Batches events to reduce processing overhead
- Adjusts iteration speed based on framerate

## Event Flow

1. **Initialization**: boot.lua → init.lua
2. **Module Loading**: All modules loaded but disabled
3. **Enable Phase**: Modules enabled in dependency order
4. **Runtime**: Events flow through the event system
5. **Context Passing**: Context objects carry state through event chains
