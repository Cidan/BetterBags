---
paths:
  - "integrations/masque.lua"
  - "spec/integrations/masque_spec.lua"
---
# The Masque integration (`integrations/masque.lua`, module `Masque`)

Masque skins buttons by group. BetterBags makes five groups under "BetterBags" and adds its buttons to them; a theme with
`Masque = false` (`Sonata:UsesMasque()`, sonata.md §2) keeps Masque off every one of them.

## 1. Groups

`OnEnable` makes `Backpack`, `Bank`, `Vendor`, `Guild Bank` and `Food & Drink` (`Masque:Group('BetterBags', name)`), each
with `OnSkinChange` as its callback. Nothing is made when Masque is not loaded: `self.groups` and `self.added` remain nil.
A group's `Buttons` maps each button to its regions; `AddButton` returns at once for a button already in the group,
moves one from another group, and `RemoveButton` skins the button with Masque's base skin and forgets it (Masque
`Core/Group.lua`).

## 2. The record (`self.added`)

`self.added` (weak keys) maps every button the integration added to the group it added it to. **Every message handler
that adds a button records it**; a button that is not recorded is never taken out by a theme without Masque.
`AddButtonToGroup` and `RemoveButtonFromGroup` record nothing and have no callers.

| Button | Added on | Group | Again on |
|---|---|---|---|
| Item decoration (bags, Food & Drink bar) | `item/NewButton`, `item/Updated` | `item.masqueGroup`, else `Bank` for a bank item, else `Backpack` | `ReSkin` on each full draw when already recorded in that group (item-drawing.md) |
| Vendor button (`next/vendorbutton.lua`) | `vendor/NewButton` | `Vendor`, regions named, type `"Item"` | `vendor/Updated`, `sonata/NextThemeChanged`, `sonata/ThemeChanged` |
| Guild bank button (`next/guildbutton.lua`) | `guild/NewButton`, `guild/Updated` | `Guild Bank` | each `guild/Updated`, `sonata/ThemeChanged` |
| Bag slot button (classic bags, `frames/bagbutton.lua`) | `bagbutton/Updated` | `Bank` when `bag.kind` is the bank, else `Backpack` | `AddButton` on each draw (returns for a button already in the group) |

`bagbutton/Clearing` removes a bag slot button and deletes its record. `item/Clearing` is not handled: a released item
button remains in its group (the comment in the file has the measurement). `IsSkinned(button)` reads the record
(`next/itemfit.lua`).

## 3. A theme without Masque

On `sonata/ThemeChanged` under a theme with `Masque = false`, the integration removes every recorded button from its group
and deletes the record; while that theme is applied no handler adds anything. Under a theme with Masque the buttons are
added again:

- vendor and guild bank buttons by the `sonata/ThemeChanged` handler itself (no theme redraws them);
- item buttons by the full draw after the theme (an apply bumps the draw generation, caches.md §4; `bags/Redraw`);
- bag slot buttons when the bag slots panel draws them (`bagSlotProto:Draw`): during the apply, as `bagProto:PlaceParts`
  redraws a panel whose own shown flag is set (`frames/bag.lua`; a classic bank closed with its panel open keeps that
  flag, so it is drawn too), before every show (`frames/contextmenu.lua`, Show Bags; `frames/bag.lua`, the all-bags
  view), and as a bag activates (`bagProto:Activate`, which draws without showing). `bags/bank.lua` draws the retail
  bank's tab panel (`frames/bankslots.lua`), which has no bag slot buttons.

Order inside `Sonata:ApplyTheme`: the new key is current, `Redecorate` runs (`PlaceParts`, so `bagbutton/Updated` reads
the new theme's `Masque`), then `sonata/ThemeChanged`, then `bags/Redraw`.

**Left as is (bug review, not seen in game).** Under a theme without Masque, the last thing applied to a bag slot button
is Masque's base skin (`RemoveButton` → `SkinButton(Button, Regions, false)`), after the panel's draw in `PlaceParts`;
item buttons get a full draw after it (`bags/Redraw`), bag slot buttons do not, and `SetBag` never sets the border's size
or anchors. So the border keeps the base skin's geometry (36 pixels, centred, Masque `Skins/Defaults.lua`) instead of the
template's 37 until a reload. Whether that pixel shows has not been checked in game; a redraw would not change it, and
before the fix these buttons kept Masque's full skin.

**Issue #1355.** `bagbutton/Updated` added bag slot buttons without a record, so after a switch to the classic ElvUI Bag
Theme they kept Masque's skin until a reload, while a session started under that theme never added them; the help said
they stay in their groups. Fixed by recording them (and deleting the record on `bagbutton/Clearing`). Found by reading the
code; reproduced in specs; not seen in game.

## 4. Diagnostics (`Masque:Dump()`)

`/bbdb`'s dump stores `debugDumpExtras.masque` (data-driven.md): `{ loaded, theme, usesMasque, groups }`, where `groups`
(absent when Masque is not loaded) maps each group's name to `{ buttons, recorded, unrecorded }`: how many buttons the
group contains, how many of them the record names with that group, and the sorted names of the others (`"unnamed"` for a
frame without a name). In a correct state `unrecorded` is empty in every group; a name there is a button a theme without
Masque leaves skinned (another addon adding to BetterBags' groups, or an add without a record). Not captured yet.

## 5. Coverage

`spec/integrations/masque_spec.lua`, over a group stand-in that follows Masque's `Core/Group.lua` (`AddButton` returns for
a member and moves one from another group, `RemoveButton`, `ReSkin`): re-skinning on redraws, groups by kind and by
`item.masqueGroup`, a theme without Masque taking item, vendor, guild bank and bag slot buttons out and a theme with it
adding them back ("bag slot buttons"), a cleared bag slot button not taken out twice, `IsSkinned`, sharpening, and
`Dump`. `spec/frames/debug_window_spec.lua` ("dumps each backpack item") checks the dump stores `masque`.
