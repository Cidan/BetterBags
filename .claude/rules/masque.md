---
paths:
  - "integrations/masque.lua"
  - "spec/integrations/masque_spec.lua"
---
# The Masque integration (`integrations/masque.lua`, module `Masque`)

Masque skins buttons by group. BetterBags makes five groups under "BetterBags" and adds its buttons to them while Masque
is in use (`Masque:InUse()`, §3): always in BetterBags Next, and in the classic bags unless the classic Bag Theme sets
`Masque = false` (`Sonata:UsesMasque()`, sonata.md §2), which keeps Masque off every one of them.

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
| Item decoration (bags, Food & Drink bar) | `item/NewButton`, `item/Updated` | `item.masqueGroup`, else `Bank` for a bank item, else `Backpack` | `ReSkin` on each full draw when already recorded in that group (item-drawing.md); the Food & Drink bar's also on `sonata/ThemeChanged` and `bags/DesignChanged` (`self.groupItems`, §3) |
| Vendor button (`next/vendorbutton.lua`) | `vendor/NewButton` | `Vendor`, regions named, type `"Item"` | `vendor/Updated`, `sonata/NextThemeChanged`, `sonata/ThemeChanged` |
| Guild bank button (`next/guildbutton.lua`) | `guild/NewButton`, `guild/Updated` | `Guild Bank` | each `guild/Updated`, `sonata/ThemeChanged` |
| Bag slot button (classic bags, `frames/bagbutton.lua`) | `bagbutton/Updated` | `Bank` when `bag.kind` is the bank, else `Backpack` | `ReSkin` on each draw when already recorded in that group: live 12.1.7's and Forever's `SetItemButtonTexture` reset the icon's texture coordinates, which Masque sets only as it skins (`Core/Regions/Icon.lua`), so a skin's icon crop was lost on the first redraw (camelot-forever.md §11e) |

`bagbutton/Clearing` removes a bag slot button and deletes its record. `item/Clearing` is not handled: a released item
button remains in its group (the comment in the file has the measurement). `IsSkinned(button)` reads the record
(`next/itemfit.lua`).

## 3. A theme without Masque, and the design

Every handler but the bag slot buttons' first asks `InUse()`: `true` when `bagSystem:ActiveDesign()` is BetterBags
Next, else `Sonata:UsesMasque()`. BagSystem is looked up when asked: `core/bagsystem.lua` loads after this file. The
integration is enabled in `addon:OnEnable`, after `OnInitialize` made the saved design's bags and called
`bagSystem:Use` (`core/init.lua`), so the design in use is never nil when a handler runs. Bag slot buttons are the
classic bags' alone and ask `Sonata:UsesMasque()`: a switch to the classic bags draws them as it activates the bags,
before `Use` makes the classic design the one in use, when `InUse()` would still answer for BetterBags Next.

**Why the design (issue #1354).** BetterBags Next's themes have no `Masque` setting, and Next styles its item buttons
itself (`SetElementStyleOverride`, sonata.md §2). The classic Bag Theme is still applied in both designs
(`Sonata:OnEnable`, `core/init.lua`), while Next hides its section (`design = "classic"`,
`next/settings/content.lua`). Before the fix every handler asked `Sonata:UsesMasque()`, so a saved classic ElvUI Bag
Theme (with ElvUI loaded) kept Masque off every BetterBags Next button, from a setting Next does not show. Found by
reading the code; reproduced in specs; not seen in game.

On `sonata/ThemeChanged` and on `bags/DesignChanged` (`bagSystem:Switch`, a switch without a reload), when Masque is
not in use, the integration removes every recorded button from its group and deletes the record; while it is not in
use no handler adds anything. `RemoveButton` skins the button with Masque's default skin (Masque `Core/Group.lua`,
`SkinButton(Button, Regions, false)`: the icon's and quality border's texture coordinates, size and points), over the
theme's style, so each button taken out is styled again (`Sonata:RestyleElement("ItemButton", button)`, which does
nothing for a button that is no `ItemButton` element: vendor and bag slot buttons). After a theme, `Sonata:ApplyTheme`
redraws the bags itself; after a switch, which drew the new design's bags before announcing it, the handler sends
`bags/Redraw` with `buttons = true` when it took any button out, so the parts the draw sets (the quality border's
texture and coordinates) are drawn again. When Masque is in use, the buttons are added again:

- vendor, guild bank and Food & Drink bar buttons by the `sonata/ThemeChanged` and `bags/DesignChanged` handler itself
  (no theme or switch redraws them: the bar draws as the backpack activates, before `Use`, and not again; its item
  buttons are recorded in `self.groupItems` as they draw, by decoration, whether or not Masque is in use; an entry is
  never collected, as its item refers to its decoration, and the bar keeps its buttons for the session);
- the bags' item buttons by the full draw after the theme (an apply bumps the draw generation, caches.md §4;
  `bags/Redraw`), and after a switch by the new design's draw (`bagSystem:Switch` draws the backpack after `Use`,
  before `bags/DesignChanged`; the bank as it draws);
- bag slot buttons when the bag slots panel draws them (`bagSlotProto:Draw`): during the apply, as `bagProto:PlaceParts`
  redraws a panel whose own shown flag is set (`frames/bag.lua`; a classic bank closed with its panel open keeps that
  flag, so it is drawn too), before every show (`frames/contextmenu.lua`, Show Bags; `frames/bag.lua`, the all-bags
  view), and as a bag activates (`bagProto:Activate`, which draws without showing). `bags/bank.lua` draws the retail
  bank's tab panel (`frames/bankslots.lua`), which has no bag slot buttons.

Order inside `Sonata:ApplyTheme`: the new key is current, `Redecorate` runs (`PlaceParts`, so `bagbutton/Updated` reads
the new theme's `Masque`), then `sonata/ThemeChanged`, then `bags/Redraw`. Order inside `bagSystem:Switch`: the new
design's bags are made the first time, or activated (`Activate` draws the Food & Drink bar and the classic bag slots),
while `ActiveDesign()` still names the old design; `Use` makes the new design active and styles the shared item buttons
with its theme (`SonataNext:SetActive`); the backpack draws; then `bags/DesignChanged`. An item button the old design's
answer added before the switch to classic bags without Masque is removed with the others by that message.

**Left as is (bug review, not seen in game).** Under a theme without Masque, the last thing applied to a bag slot button
is Masque's base skin (`RemoveButton` → `SkinButton(Button, Regions, false)`), after the panel's draw in `PlaceParts`;
item buttons are styled again and get a full draw after it (`bags/Redraw`), bag slot buttons do not, and `SetBag` never
sets the border's size or anchors. So the border keeps the base skin's geometry (36 pixels, centred, Masque `Skins/Defaults.lua`) instead of the
template's 37 until a reload. Whether that pixel shows has not been checked in game; a redraw would not change it, and
before the fix these buttons kept Masque's full skin. The same holds for the parts of an item button taken out that
neither the restyle nor a draw places (`StyleItemButton` sets no size of the quality border, nor of NewItem,
QuestBorder, IconOverlay, Normal or Cooldown, which the base skin also places): they keep the base skin's geometry until
the button is resized (`itemProto:SetSize`, `ResetSize`). Under the classic ElvUI Bag Theme, the only theme without
Masque, an item draw hides the quality border of a button with edges (`sonata/elements.lua`), so its size does not
show. Not checked in game.

**Issue #1354 (bug review of its fix).** Three findings, reproduced against the real `BagSystem` and fixed test-first:
the Food & Drink bar's buttons stayed out of Masque after a switch to BetterBags Next (they drew before `Use`); a switch
from BetterBags Next to the classic bags under a theme without Masque left Masque's default skin over the classic
theme's style on every item button it took out (the old code never added them in Next, so never removed them); and bag
slot buttons drawn before `Use` on that switch were added, then removed with the base skin. Before the restyle, a
theme without Masque applied to the classic bags left the same default skin on item buttons; the restyle fixes that
path too.

**Issue #1355.** `bagbutton/Updated` added bag slot buttons without a record, so after a switch to the classic ElvUI Bag
Theme they kept Masque's skin until a reload, while a session started under that theme never added them; the help said
they stay in their groups. Fixed by recording them (and deleting the record on `bagbutton/Clearing`). Found by reading the
code; reproduced in specs; not seen in game.

## 4. Diagnostics (`Masque:Dump()`)

`/bbdb`'s dump stores `debugDumpExtras.masque` (data-driven.md): `{ loaded, design, theme, themeUsesMasque, usesMasque,
groups }`, where `design` is `bagSystem:ActiveDesign()`, `theme` the classic Bag Theme's key, `themeUsesMasque`
`Sonata:UsesMasque()`, `usesMasque` `InUse()`, and `groups`
(absent when Masque is not loaded) maps each group's name to `{ buttons, recorded, unrecorded }`: how many buttons the
group contains, how many of them the record names with that group, and the sorted names of the others (`"unnamed"` for a
frame without a name). In a correct state `unrecorded` is empty in every group; a name there is a button a theme without
Masque leaves skinned (another addon adding to BetterBags' groups, or an add without a record). Not captured yet.

## 5. Coverage

`spec/integrations/masque_spec.lua`, over a group stand-in that follows Masque's `Core/Group.lua` (`AddButton` returns for
a member and moves one from another group, `RemoveButton`, `ReSkin`): re-skinning on redraws, groups by kind and by
`item.masqueGroup`, a theme without Masque taking item, vendor, guild bank and bag slot buttons out and a theme with it
adding them back ("bag slot buttons"), a bag slot button skinned again on each draw, a cleared bag slot button not taken
out twice, `IsSkinned`, sharpening, and
`Dump`. "BetterBags Next" (issue #1354), over a stand-in for `ActiveDesign` and one for `Sonata:RestyleElement` that
records whether the button was still in a group: every kind of Next button skinned under a classic theme without
Masque and kept through `sonata/ThemeChanged`, a switch to the classic bags under a theme without Masque taking every
button out, each button taken out styled again after it left its group and one `bags/Redraw` with `buttons` (none
when nothing was taken out, and none from a theme, which redraws itself), the Food & Drink bar's buttons drawn before
the switch skinned by it (and skinned again under a theme with Masque), bag slot buttons drawn before a switch to the
classic bags left out, a switch back adding vendor and guild bank buttons (item buttons on their draw), and a switch
under a theme with Masque changing nothing. `spec/frames/debug_window_spec.lua` ("dumps each backpack item") checks the dump stores `masque`.
