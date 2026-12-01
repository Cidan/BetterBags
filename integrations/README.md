# BetterBags Integrations Module

The integrations module provides seamless compatibility with popular World of Warcraft addons, enhancing BetterBags functionality when these addons are present.

## Table of Contents

- [Overview](#overview)
- [Supported Integrations](#supported-integrations)
  - [ConsolePort](#consoleport-consoleportlua)
  - [WoW: Forever's Gamepad Interface](#wow-forevers-gamepad-interface-gamepadlua)
  - [Masque](#masque-masquelua)
  - [Pawn](#pawn-pawnlua)
  - [SimpleItemLevel](#simpleitemlevel-simpleitemlevellua)
  - [Profession Shopping List](#profession-shopping-list-professionshoppinglistlua)
  - [TradeSkillMaster](#tradeskillmaster-tradeskillmasterlua)
  - [QuickFind](#quickfind-quickfindlua)
  - [GW2_UI](#gw2_ui-gw2uilua)
- [Integration Architecture](#integration-architecture)
- [Usage](#usage)
- [Adding New Integrations](#adding-new-integrations)
- [API Reference](#api-reference)

## Overview

The integrations module automatically detects and integrates with third-party addons to provide enhanced functionality. All integrations are optional and only activate when the corresponding addon is present and loaded.

## Supported Integrations

### ConsolePort (`consoleport.lua`)

Provides gamepad/controller support through the ConsolePort addon.

**Features:**
- Adds BetterBags frames to ConsolePort's cursor system
- Enables controller navigation of bags and menus
- Modifies config to open Blizzard settings UI when using ConsolePort
- Automatic context menu cursor selection

**Key Components:**
```lua
---@class ConsolePort: AceModule
---@field private enabled boolean
```

**Activation:**
- Automatically enabled when ConsolePort addon is detected
- Adds cursor frames for both Backpack and Bank
- Registers dropdown menus dynamically

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `Add(frame)` | Add frame to ConsolePort | `Frame` | - |
| `Select(frame)` | Set cursor to frame | `Frame` | - |
| `Active()` | Check if enabled | - | `boolean` |

### WoW: Forever's Gamepad Interface (`gamepad.lua`)

Puts BetterBags' bag windows in Blizzard's own gamepad UI on WoW: Forever (issue #1180, `.claude/rules/gamepad.md`).
It is not a third-party addon: it is Blizzard's `Blizzard_GamepadSmartNavigation` and `Blizzard_GamepadSharedUtility`,
loaded on every Forever client; elsewhere the module does nothing.

**Features (while the gamepad interface style is in use; the player can switch styles at any time):**
- Every open bag window (both designs' backpack and bank, BetterBags Next's vendor and guild bank) joins Blizzard's
  window list a frame after it opens and is removed from the list as it starts to close: the d-pad cursor moves over its buttons, the
  triggers move between windows (Blizzard's trigger hints show)
- The cursor moves only to buttons the windows mark (`bbGamepad`: item, vendor, guild, tab); a native `ScrollFrame` in
  each window's scroll box excludes the addon-built box from Blizzard's navigation (`Scrollbox:SetGamepad`), and the box
  scrolls to the selected button (`Scrollbox:ScrollIntoView`)
- A presses the button, X right-clicks the selected item through a secure button (use, sell, move, place), B puts back an
  item held or closes the window; Blizzard's input legend under the window shows which
- The radial menu's Bags toggles the backpack; its Character entry opens it (never closing one already open)
- Blizzard's bank, merchant and guild bank frames BetterBags stands in for are taken out of Blizzard's window list
- In combat the windows are removed from Blizzard's window list (when the combat restriction activates, while Blizzard still accepts the
  calls) and are added again after combat ends: no bag navigation with the gamepad in combat, and no call Blizzard would reject

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `Add(window)` | Accept a bag window (`frame`, `scroll`, `Show`, `Hide`, `IsShown`, `IsClosing`); `BagSystem` calls `Add` for every window it creates | `table` | `"added"`, `"already"`, `"unavailable"` |
| `Update()` | Synchronize Blizzard's window list and every window (run a frame after any change) | - | windows in the list |
| `Dump()` | Current gamepad state, for `/bbdb`'s dump (`debugDumpExtras.gamepad`) | - | `table` |

### Masque (`masque.lua`)

Integrates with Masque for custom button skinning.

**Features:**
- Custom button skins for item buttons
- Separate groups for Backpack, Bank and BetterBags Next's Vendor, Guild Bank and Food & Drink bar
- Masque is in use (`InUse()`) in BetterBags Next always, and in the classic bags while the classic Bag Theme does not set `Masque = false` (`Sonata:UsesMasque()`). BetterBags Next's themes have no `Masque` setting, and the classic Bag Theme, applied in both designs, styles no BetterBags Next button (issue #1354)
- When Masque stops being in use (a classic Bag Theme with `Masque = false` applied, or a switch to the classic bags under one), the Masque module removes every button recorded in `self.added` (item buttons, Food & Drink buttons, vendor buttons, guild bank buttons, and bag slot buttons) from its Masque group
- Dynamic button registration/removal
- Blend mode fixes for proper display

**Key Components:**
```lua
---@class MasqueTheme: AceModule
---@field groups table<string, MasqueGroup>
```

**Groups:**
- `BetterBags/Backpack` - All backpack item buttons
- `BetterBags/Bank` - All bank item buttons
- `BetterBags/Vendor` - BetterBags Next's vendor buttons (`next/vendorbutton.lua`): their square
  button, with its parts named (`Icon`, `IconBorder`, `Count`, `Highlight`), as an `Item` button
- `BetterBags/Guild Bank` - BetterBags Next's guild bank buttons (`next/guildbutton.lua`)
- `BetterBags/Food & Drink` - BetterBags Next's Food & Drink bar (`next/fooddrinkbar.lua`): BetterBags' own item
  buttons, skinned on `item/NewButton` and `item/Updated` as the bags' are, assigned to this group
  (`item.masqueGroup`, `.claude/rules/food-drink.md` §3)

**Event Handlers:**
- `item/NewButton` - Register new item buttons
- `item/Updated` - Update button registration (sent by a full button draw; a redraw whose inputs are unchanged is skipped and sends nothing)
- `item/Clearing` - Not handled: a released item button stays in its group (buttons exist for the whole session; its next draw re-skins it)
- `bagbutton/Updated` - Add a bag slot button to the Backpack or Bank group and record the button in `self.added` so `sonata/ThemeChanged` removes the button when a theme without Masque is applied (issue #1355). Bag slot buttons exist only in the classic bags, so this handler reads `Sonata:UsesMasque()` instead of `InUse()`
- `bagbutton/Clearing` - Remove a bag slot button from its Masque group and delete its record from `self.added`
- `vendor/NewButton` - Register a new vendor button (sent once per button; vendor buttons are reused,
  and a theme that uses Masque adds back the buttons that a theme without Masque removed)
- `vendor/Updated` - Re-skin a vendor button that styled itself again for a new pixel grid (its icon,
  count and highlight drawn over the skin; `NextVendorButton:Fit`), adding it when it is not in the group
- `guild/NewButton`, `guild/Updated` - Register a guild bank button, and re-skin it after every draw or
  restyle
- `sonata/ThemeChanged`, `bags/DesignChanged` - When Masque is in use, add the vendor, guild bank and Food & Drink bar
  buttons again (no theme or design switch redraws them; the bags' item buttons are added by their next draw); when it
  is not, remove every recorded button from its group and style each removed item button again with the theme
  (`Sonata:RestyleElement`), since Masque's `RemoveButton` applies Masque's default skin. After a design switch that
  removed buttons, send `bags/Redraw` with `buttons = true`

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `AddButtonToGroup(group, button)` | Add button to Masque group | `string`, `Button` | - |
| `RemoveButtonFromGroup(group, button)` | Remove button from group | `string`, `Button` | - |
| `IsGroupEnabled(group)` | Check if group is enabled | `string` | `boolean` |
| `ReapplyBlend(button)` | Fix blend mode | `Button` | - |
| `IsSkinned(button)` | Whether the button is in one of BetterBags' Masque groups (Masque places its parts; BetterBags Next's item fitter does not modify them) | `Button` | `boolean` |
| `InUse()` | Whether BetterBags adds its buttons to its Masque groups: `true` while BetterBags Next is the design in use (`bagSystem:ActiveDesign()`), else whether the classic Bag Theme uses Masque | - | `boolean` |
| `Dump()` | Returns a `/bbdb` dump table (`debugDumpExtras.masque`) containing Masque's load state, the design in use (`design`), the current classic Bag Theme key (`theme`), whether that theme uses Masque (`themeUsesMasque`), and `InUse()` (`usesMasque`); for each group, the table includes the button count, the recorded button count, and the names of unrecorded buttons | - | `table` |

### Pawn (`pawn.lua`)

Shows item upgrade indicators using Pawn's upgrade detection, as specified by Pawn for bag addons (`PawnBags.lua`).

**Key Components:**
```lua
-- Asked about each item link; nil means past Pawn's budget, or no item data yet: check back on a timer
PawnShouldItemLinkHaveUpgradeArrow(itemLink, true)
-- RefreshAll is called when arrows may have changed. Registering also turns off Pawn's arrows on Blizzard's bag frames
PawnRegisterThirdPartyBag("BetterBags", { RefreshAll = ... })
```

**Behavior:**
- Results are stored by item link, without the player's level and spec: a sort, a re-read or a respec does not query Pawn during the read, and a read queries Pawn only for an item not yet queried
- An item Pawn has no result for yet is not treated as "not an upgrade": no `upgrade` search field, and Automation ignores it
- Pawn's signal triggers no refresh: every item in the bags is checked again a few at a time, displaying its previous arrow meanwhile
- Only an arrow that changed recalculates the bags containing that item, and no category or button is redone for it
- Nothing is checked again during combat

Details: `.claude/rules/caches.md` §2a.

### SimpleItemLevel (`simpleitemlevel.lua`)

Alternative upgrade detection using SimpleItemLevel addon.

**Features:**
- Upgrade indicators when Pawn is not available
- Uses SimpleItemLevel's upgrade API
- Equipment slot preloading
- Backpack-only functionality

**Key Components:**
```lua
-- Uses SimpleItemLevel's API
SimpleItemLevel.API.ItemIsUpgrade(itemLink)
```

**Event Handlers:**
- `bag/Rendered` - Update items after render

**Behavior:**
- Only activates when SimpleItemLevel is present
- Only processes backpack items (not bank)
- Falls back when Pawn is not available

### Profession Shopping List (`professionshoppinglist.lua`)

Buys the items required by Profession Shopping List's list from a BetterBags Next vendor
(`.claude/rules/profession-shopping-list.md`).

**Features:**
- A Shopping List section at the top of the vendor's Buy tab: what the list buys there, how many, and
  what they cost
- Docked in a green card ("Buy N items?", the total price): a double click buys it all

**Key Components:**
```lua
-- Profession Shopping List's API
ProfessionShoppingList:GetMerchantShoppingList() -- itemID = { required, owned }
ProfessionShoppingList:BuyFromMerchant()
EventRegistry "ProfessionShoppingList.OnTrackedRecipesChanged"
```

**Behavior:**
- Only activates when Profession Shopping List has both `GetMerchantShoppingList` and `BuyFromMerchant`
  (v12.1.5-02 or later)
- Retries on `ADDON_LOADED` when Profession Shopping List loads after BetterBags
- Sends `shoppingList/Changed` when the tracked recipes change

### TradeSkillMaster (`tradeskillmaster.lua`)

Swaps BetterBags Next's vendor and TradeSkillMaster's own vendor window, one at a time, as TSM swaps its window with
Blizzard's merchant frame (`.claude/rules/tradeskillmaster.md`, issue #1315).

**Features:**
- At a vendor, whichever TSM saved last opens: TSM's window alone, or BetterBags Next's vendor
- A TradeSkillMaster button on the vendor opens TSM's window, and the vendor slides out with the visit still open
- TSM's own WoW UI button restores the vendor; closing TSM's window ends the visit

**Key Components:**
```lua
-- TSM's API: only whether its vendor window is up
TSM_API.IsUIVisible("VENDORING")
-- TSM's own, read as v4.15.6 has them (it has no API to show the window)
TradeSkillMasterDB["g@ @vendoringUIContext@showDefault"] -- false: its window is its choice
-- its switch button on MerchantFrame (a Button carrying TSMSetScript), clicked to open its window
```

**Behavior:**
- Nothing without TSM: `TSM_API` absent, the button hidden, nothing followed
- While a vendor is open, the integration checks TSM's window every frame (`Follow`, `Look`) and reports changes to the vendor
- `NextUIPanels:Retake` removes the merchant frame from Blizzard's panel layout after TSM writes its width there

### QuickFind (`quickfind.lua`)

Makes the items in the backpack and bank findable from the QuickFind addon (`.claude/rules/quickfind.md`).

**Features:**
- Every item of both bags is a QuickFind entry, tagged with its type, subtype, category, equipment slot and
  location ("Backpack", "Bank"); bank items only while the bank is open (closing it clears BetterBags' bank data,
  `items:ClearBankCache`)
- Enter on one opens its bag and switches to the tab containing it through the bag's own behavior: a backpack group, or a
  bank group by the item's category and bank type (`SwitchToGroup`); with Show Bank Tabs on, the Blizzard bank tab it
  is in (`SwitchToBlizzardTab`, through the classic bank's tab slots panel, `SelectTab`)
- With In-Bag Search on, it searches for the item's exact name: `name == "Item Name"` (`NameQuery`)

**Key Components:**
```lua
-- QuickFind's API (QuickFind/API.lua): register only; a source cannot be taken back
QuickFind:RegisterSource({ name = 'BetterBags Items', get = function() return quickfind:GetItemResults() end })
```

**Behavior:**
- Registers its source whenever QuickFind is loaded, so **Enable QuickFind Integration** (the QuickFind
  settings page, on by default) switches at once: while it is off the source is empty (`GetItemResults`) and
  no login message is printed

### GW2_UI (`gw2ui.lua`)

Applies the Character Panel setting (General > Interactions, `.claude/rules/interaction-bags.md` §6b) to GW2_UI's character
window, which GW2_UI shows in place of Blizzard's Character panel (`CharacterFrame`) while its character window setting
is on.

**Features:**
- The backpack opens and closes with GW2_UI's window on the tabs that stand in for the Character panel's: Character
  (its pages included: Skills, Honor, the pet), Reputation, Currency, and Statistics on WoW: Forever
- Its spellbook, talents, glyphs, professions and Wrath PvP tabs are windows of their own in Blizzard's interface: opening
  the window on one of them opens nothing, and switching to one counts as the panel closing
- Blizzard's `CharacterFrame`, which GW2_UI hides as it shows, counts no more (`addon.ReplaceCharacterPanel`)

**Key Components:**
```lua
-- GW2_UI's namespace (Core/init.lua) and the function that makes its window (Games/Shared/Character/windowBase.lua)
GW2_ADDON.LoadCharacter
-- its window and the tab containers it makes in it, each with CharWindow set to the window
GwCharacterWindow, GwPaperDollDetailsFrame, GwReputationDetailsFrame, GwCurrencyDetailsFrame / GwCurrencyFrame,
GwStatisticsDetailsFrame
```

**Behavior:**
- Nothing without GW2_UI (`GW2_ADDON` absent), and nothing with GW2_UI's character tab off: Blizzard's panel stays in use
- Follows the window once it exists: on the frame after `Enable`, after each `GW2_ADDON.LoadCharacter`, or after a fight
  ends, looking every 0.25 s for up to 10 s (GW2_UI makes the window from its combat queue's ticker when the login happens
  in a fight)
- Reads the window's and those tabs' own shown flags after each of their `OnShow` and `OnHide`, and calls
  `addon.CharacterPanelOpened` or `addon.CharacterPanelClosed` only when the result changed: a switch between two of
  those tabs, or a movie hiding `UIParent`, changes nothing

**Methods:**
| Method | Description | Parameters | Returns |
|--------|-------------|------------|---------|
| `Enable()` | Wait for the window (`core/init.lua` calls it after hooking `CharacterFrame`) | - | `"not loaded"`, `"waiting"` |
| `Attach()` | Hook the window and the followed tabs once they exist | - | `"waiting"`, `"blizzard"`, `"attached"` |
| `LookAfterFight(tries)` | Look for the window, then every 0.25 s out of combat, up to `tries` times | `number` | the state `Attach` found |
| `Update(ctx)` | Read whether the window is open on a followed tab, and apply a change | `Context` | `"unchanged"`, or what the call returned |
| `Dump()` | What it follows, for `/bbdb`'s dump (`debugDumpExtras.gw2ui`) | - | `table` |

## Integration Architecture

### Automatic Detection

All integrations use a common pattern for detecting addon presence:

```lua
function module:OnEnable()
  if not RequiredAddon then 
    return  -- Addon not found, integration disabled
  end
  -- Integration code here
  print("BetterBags: AddonName integration enabled.")
end
```

### Event-Based Integration

Integrations typically hook into BetterBags events:

```lua
events:RegisterMessage('event/name', function(_, ...)
  -- Integration logic
end)
```

### Non-Invasive Design

- Integrations never modify the core BetterBags functionality
- All integrations can be disabled without affecting base features
- Integrations respect user preferences and theme settings

## Usage

Integrations are automatic and require no configuration:

1. **Install the third-party addon** (ConsolePort, Masque, Pawn, SimpleItemLevel, Profession Shopping List, TradeSkillMaster, QuickFind, or GW2_UI)
2. **Load BetterBags** - Integration automatically detects and activates
3. **Check chat** - Confirmation message appears when integration loads

### Disabling Integrations

Integrations can be prevented by:
- Not installing the third-party addon
- Disabling the third-party addon
- For Masque: Using a classic Bag Theme with `Masque = false` in the classic bags (BetterBags Next always uses Masque)
- For QuickFind: **Enable QuickFind Integration** off, on its settings page (at once)

## Adding New Integrations

To add support for a new addon:

1. **Create integration file** in `integrations/` folder:
```lua
local addonName = ... ---@type string
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)
local events = addon:GetModule('Events')

local myIntegration = addon:NewModule('MyIntegration')

function myIntegration:OnEnable()
  -- Check if addon exists
  if not _G.MyAddon then 
    return 
  end
  
  -- Register events
  events:RegisterMessage('event/name', function(_, ...)
    -- Integration logic
  end)
  
  print("BetterBags: MyAddon integration enabled.")
end
```

2. **Follow patterns:**
   - Check for addon presence in `OnEnable`
   - Use events for reactive integration
   - Print confirmation message
   - Check for nil or missing values

3. **Common integration points:**
   - `item/Updated` - Item button updates
   - `bag/Rendered` - After bag draw
   - `context/show` - Context menu display
   - `item/NewButton` - New button creation

## API Reference

### ConsolePort Module

```lua
-- Add frame to ConsolePort cursor system
consoleport:Add(frame)

-- Select frame with cursor
consoleport:Select(frame)

-- Check if ConsolePort is active
local isActive = consoleport:Active()
```

### Masque Module

```lua
-- Check if Masque group is enabled
local isEnabled = masque:IsGroupEnabled("Backpack")

-- Manually fix blend mode (usually automatic)
masque:ReapplyBlend(button)
```

### Integration Events

| Event | Description | Parameters |
|-------|-------------|------------|
| `item/NewButton` | New item button created | `Item`, `ItemButton` |
| `item/Updated` | Item button updated | `Item`, `ItemButton` |
| `item/Clearing` | Item button clearing | `Item`, `ItemButton` |
| `bagbutton/Updated` | Bag button updated | `BagButton` |
| `bagbutton/Clearing` | Bag button clearing | `BagButton` |
| `bag/Rendered` | Bag finished rendering | `Bag`, `SlotInfo` |
| `context/show` | Context menu shown | - |

## Best Practices

1. **Defensive Programming**: Always check for addon existence
2. **Event-Driven**: Use events rather than hooks when possible
3. **Performance**: Cache addon references, avoid repeated lookups
4. **User Feedback**: Print confirmation when integration loads
5. **Combat Safety**: Defer updates during combat when needed
6. **Theme Respect**: Honor theme settings (e.g., `Masque = false`)
7. **Graceful Degradation**: Continue working if integration fails

## Troubleshooting

### Integration Not Working

1. **Check addon is installed**: Verify third-party addon is present
2. **Check load order**: BetterBags should load after integrated addon
3. **Check chat message**: Look for "integration enabled" message
4. **Check errors**: Use `/console scriptErrors 1`

### Masque Skins Not Applying

- In the classic bags, ensure the classic Bag Theme doesn't set `Masque = false`
- Check Masque group settings in Masque config
- Try `/reload` to refresh skin application

### Upgrade Arrows Not Showing

- Verify Pawn or SimpleItemLevel is installed
- Check that item comparison data is available
- Ensure equipment slots are cached (may need to open character panel)

## Notes

- All integrations are optional and non-essential
- Integrations may affect performance depending on the third-party addon
- Some integrations (Pawn, SimpleItemLevel) are mutually exclusive
- ConsolePort integration modifies config behavior when active