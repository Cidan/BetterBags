---
paths:
  - "frames/item.lua"
  - "tools/textures/next_icons.py"
  - "frames/itemrow.lua"
  - "spec/frames/item_spec.lua"
  - "spec/frames/item_classic_spec.lua"
  - "spec/itemrow_spec.lua"
---
# Pure Presentation Item Button Drawing Rules

This document defines the architectural guidelines, design decisions, and API contracts for item button drawing in BetterBags.

## Architectural Guidelines

### 1. Pure Presentation Principle (Dumb Visual Layers)
Item buttons (e.g. `frames/item.lua` and `frames/era/item.lua`) must act as pure presentation layers with zero business logic.
- **Rule:** An item button does not decide *how* many items are stacked, *whether* a vendor is open, or *if* a slot is an upgrade. It only accepts a pre-resolved, pre-computed `ItemData` node and updates its visual elements (icon, count text, item level, quest glow, cooldown) synchronously.

### 2. Fully Decoupled API Signatures
Historically, item buttons queried the central inventory database (`data/items.lua`) on-the-fly inside their internal drawing methods. This caused state leakage, race conditions, and heavy overhead.
- **Rule:** All drawing methods on `itemProto` (e.g., `UpdateCount`, `DrawItemLevel`, `UpdateCooldown`, `UpdateUpgrade`, `UpdateNewItem`) must accept an optional `data` parameter.
- **Fallback:** If `data` is omitted, the method can safely fallback to `self:GetItemData()` for backward compatibility, but all internal drawing sequences within the refresh pipeline must pass `data` directly.

### 3. Upstream Pre-computations (Zero On-the-Fly Database Queries)
Attributes like stacked counts or upgrade arrows are computationally heavy and highly dependent on active options (e.g., merging partial stacks, merging unstackables, merchant interaction state, simple item level options).
- **Rule:** The displayed count (`data.stackedCount`) and upgrade status (`data.isUpgrade`) must be computed upstream during the Stacking and Farming phases (Phases 2 & 3).
- **Count Text:** Inside `UpdateCount(ctx, data)`, the count text is populated directly from `data.stackedCount or data.itemInfo.currentItemCount`. No database stacking state is evaluated.
- **Upgrade Icon:** Inside `UpdateUpgrade(ctx, data)`, the upgrade icon uses `data.isUpgrade` directly. The data layer (`data/items.lua`) pre-computes `data.isUpgrade` using registered upgrade providers (e.g. BetterBags, Pawn, SimpleItemLevel) upstream, ensuring no raw slotkey-to-database queries are made during layout rendering.

### 4. Code Consistency and Unification Across SKU Environments
BetterBags supports multiple World of Warcraft environments (Classic/Era vs. Retail) utilizing a single, unified codebase for its item frames (`frames/item.lua`).
- **Rule:** We do not maintain separate `frames/era` files. Both environments must utilize the exact same decoupled, parameter-passing design in `frames/item.lua`.

### 5. Handling Classic vs Retail ItemButtonMixin Divergence
While Blizzard backported the `ContainerFrameItemButtonTemplate` XML to Classic/Era, they did **not** backport all of the modern Lua `ItemButtonMixin` methods. This causes silent failures or nil-reference crashes if not handled carefully.
- **Rule:** All modern `ItemButtonMixin` method calls must be explicitly guarded. Do not assume `decoration:UpdateQuestItem()` exists.
  ```lua
  if decoration.UpdateQuestItem then decoration:UpdateQuestItem(false, nil, nil) end
  ```
  A free or reset slot then calls `SonataElements:DrawItemQuest(decoration, nil)`, so a theme's quest art comes off
  where the guard does nothing (sonata.md §3a).
- **Texture Setting:** Classic does not have `decoration:SetItemButtonTexture(tex)`. You must fallback to the global function:
  ```lua
  if decoration.SetItemButtonTexture then
      decoration:SetItemButtonTexture(tex)
  else
      SetItemButtonTexture(decoration, tex)
  end
  ```
- **UpdateCooldown:** Classic uses `ContainerFrame_UpdateCooldown(bagid, button)` instead of the mixin `UpdateCooldown` method. `SetItemFromData` must always go through `itemProto:UpdateCooldown(ctx, data)` (which picks the right one) rather than calling `decoration:UpdateCooldown` behind an existence guard — the guard silently skipped cooldowns on Classic at draw time, so they only appeared after the next `BAG_UPDATE_COOLDOWN`.
- **Quality Borders / glow:** Blizzard's Classic `SetItemButtonQuality` (`Blizzard_ItemButton/Classic/ItemButtonTemplate.lua`, classic_era and classic branches) has its quality-color block commented out and unconditionally ends with `button.IconBorder:Hide()`, so Classic's own bags draw **no** quality border at all. Retail's `SetItemButtonQuality_Base` only draws a border when `ColorManager.GetColorDataForBagItemQuality(quality)` returns a color — i.e. Uncommon+ only; Poor/Common get none. BetterBags therefore draws its own quality indicator on both clients, unless the theme draws quality itself: a theme whose `ItemButton` style sets `QualityBorder = "Backdrop"` colors its backdrop edge instead, and one that gives `QualityBorder` as art draws the icon's border in that art (`SonataElements:DrawItemQuality(decoration, color, quality)` returns true, sonata.md §3a, for items and free slots alike; the reset of a button returns the edge to the style's border color). The color handed to the theme is the quality color for Uncommon and above, none for Poor and Common. After Blizzard's `UpdateQuestItem`, `SonataElements:DrawItemQuest(decoration, questInfo)` swaps the quest art for the theme's. Otherwise:
  - **No BetterBags Next theme draws quality on the edge** (next-themes.md §6); the ElvUI classic theme does, with Masque off.
  - **A style applied without a draw leaves what the last draw put on the edge** (`decoration.sonataEdgeDrawn`, `StyleItemButton`). **Failure mode (fixed, reported):** on themes with `QualityBorder = "Backdrop"` (Frost, Glitch, Halloween, Make It So), items came up with no quality border on a fresh load; a sort brought back some and a full redraw all. BetterBags Next's layout styles a button again on a pixel grid it was not styled on (`NextItemFit:Fit`: a button waits unparented until drawn, so its first layout is usually such a grid), and styling repainted the edge in the style's border color. Nothing drew it again: the draw record said the button already showed that quality (§7b), so only a button whose item changed (a sort) or a full redraw (a setting) put it back. A Bag Scale change did the same to every button. Coverage: `spec/sonata/elements_spec.lua` ("drawn on the backdrop's edge, through a restyle with no draw").
  - BetterBags Next's guild bank buttons, which are not item buttons of a bag, glow through the same drawing by the guild bank's own setting: `ItemFrame:DrawQualityGlowFor(kind, button, quality)`, which `DrawQualityGlow` itself calls with the button's kind (guild-bank.md §5).
  - **Items → `itemProto:DrawQualityGlow(decoration, quality)`** (called from `SetItemFromData` after `SetItemButtonQuality`, retail and Classic alike), driven by the per-kind **"Quality Glow Intensity" slider** (`database:GetGlowIntensity(kind)`, 0–100). This slider replaced the old binary "Extra Glowy Item Buttons" checkbox (`GetExtraGlowyButtons`). The mapping (all colored by `const.ITEM_QUALITY_COLOR[quality]`, **Uncommon+** only — **Poor/Common** always `IconBorder:Hide()`):
    - **intensity 0** → hide the border entirely (no color, no glow).
    - **1 … `const.GLOW_INTENSITY_HALO_THRESHOLD` (60)** → a **flat colored border** (`Interface\Common\WhiteIconFrame`, `BlendMode "BLEND"`, full 0–1 texcoord), alpha = `intensity / threshold`, so it fades in and is a **solid** border at exactly 60 — no glow yet.
    - **61 … `const.GLOW_INTENSITY_MAX` (100)** → the **additive glowing halo** (`Interface\Buttons\UI-ActionButton-Border`, `BlendMode "ADD"`, center texcoord), alpha ramping from a clearly-visible floor `HALO_MIN_ALPHA` (0.4, `frames/item.lua`) at 61 up to a blinding `1.0` at 100. The floor makes the halo obviously present the instant it turns on ("extra glowy at 61%") rather than fading up from invisible.
    - **Migration** (`DB:Migrate`, Q3'27 block): the retired per-kind boolean `extraGlowyButtons` maps once to `glowIntensity` — **on → `GLOW_INTENSITY_MAX` (100)**, **off → `GLOW_INTENSITY_DEFAULT` (60)** — then the old field is dropped. Default for fresh profiles is **60** (`const.DATABASE_DEFAULTS.profile.glowIntensity`). `DB:SetGlowIntensity` rounds and clamps to `[0, 100]`.
    - **Classic phantom-frame obscuring the glow (the real "no border on Classic" cause):** `DrawQualityGlow` writes to `decoration.IconBorder`, and the decoration is anchored **one frame level below** the interaction button (`decoration:SetFrameLevel(self.button:GetFrameLevel() - 1)` in `SetItemFromData`). On Classic, `self.button`'s own `NormalTexture` (`Interface\Buttons\UI-Quickslot2`, a 64×64 beveled slot frame) is **re-shown by Blizzard's drag/update logic** after our creation-time `Hide()`, and being on the higher frame level it draws **over** the decoration's border/glow, hiding it — so the quality indicator looked completely missing on Classic even though `DrawQualityGlow` ran correctly. A plain `Hide()` loses to the re-show; the fix (end of `SetItemFromData`, gated `not addon.isRetail`) clears the **texture value** itself — `self.button:GetNormalTexture():SetTexture(nil)` — so nothing renders even when Blizzard re-shows the region. With the obscuring frame gone, the flat border and additive halo (and the whole intensity slider) are visible on Classic **exactly as on retail** (no Classic-specific glow/border code path is needed — retail and Classic both rely on `DrawQualityGlow`). Retail has no such re-show and is left untouched by the gate.
  - **Free slots → `itemProto:DrawClassicQualityBorder(decoration, quality)`** (called from `SetFreeSlots` on non-retail with the bag's quality). It draws a thin colored `WhiteIconFrame` border **only for Uncommon+** bag quality (special bags), and **hides** it for Poor/Common. Previously it showed a **white** border for Common free slots, which double-bordered the `UI-Backpack-EmptySlot` texture (its own frame) and read as an offset/double frame on Classic — the reported free-slot bug.
  - `spec/frames/item_classic_spec.lua` carries a source-faithful mock of the Classic `SetItemButtonQuality`; fix the code, not the mock. Coverage: the same spec ("draws no quality border at glow intensity 0", "draws a solid colored border (no additive halo) at intensity 60", "fades the solid border alpha with intensity below 60", "switches to the additive halo above 60 (extra glowy at 61)", "uses a full-intensity additive halo at 100", "draws no quality border for common items", "does NOT border a plain (common) free slot"), plus `spec/database_spec.lua` ("glow intensity") and `spec/database_migration_spec.lua` ("extra glowy boolean -> glow intensity migration").
- **Bag Kind:** `item.kind` drives item-level options, the quality glow intensity, and Masque groups. It is derived from the bag ID via `const.BANK_BAGS` **and** `const.ACCOUNT_BANK_BAGS`; checking only `BANK_BAGS` classified every Warbank button as backpack.
- **UpdateExtended:** BetterBags never calls `UpdateExtended()`. On Classic clients it flagged the button as an extended slot (e.g. Reagent bag), which applied a blue `ExtendedOverlay` tint to the item. On retail it writes `isExtended`, which live 12.1.7's `OnClick` reads before `UseContainerItem`, so calling it from addon code taints every click (issue #1420, camelot-forever.md §11f). No slot BetterBags draws is an extended slot.
- **Bank tooltip dispatch (main bank container, bag id -1):** BetterBags renders every bank slot — including the 28 main-bank container slots (bag id `-1`) — with `ContainerFrameItemButtonTemplate` buttons. On non-retail clients the template's native `OnEnter`/`UpdateTooltip` shows the tooltip via `GameTooltip:SetBagItem(GetParent():GetID(), GetID())`, i.e. `SetBagItem(-1, slot)` for the main bank. Blizzard's own Classic/TBC bank UI never uses that path; `BankFrameItemButton_OnEnter` (`Blizzard_UIPanels_Game/TBC/BankFrame.lua`) uses `GameTooltip:SetInventoryItem("player", BankButtonIDToInvSlotID(slot))` instead. Feeding a main-bank slot through `SetBagItem(-1, ...)` on a cold/evicted item cache produces a degenerate "vendor price only" tooltip (the sell price is a money child-frame that survives a sparse `tooltipData`, while the name/stat lines are missing), and Classic never registers `TOOLTIP_DATA_UPDATE`, so the 0.2s tooltip poll just re-runs the same broken call. **Rule:** on `not addon.isRetail`, replace the button's `OnEnter` and `UpdateTooltip` with `itemProto:UpdateTooltip`, which calls `BankFrameItemButton_OnEnter(self.button)` when `self.button:GetParent():GetID() == -1` and `ContainerFrameItemButton_OnEnter(self.button)` otherwise, and install `button.GetInventorySlot = ButtonInventorySlot` so the bank handler can translate the slot. The `SetScript("OnEnter", ...)` is set *before* the highlight and `i:OnEnter` `HookScript`s so those still layer on top. Retail's `ItemButtonMixin:OnEnter` resolves bank slots correctly (via `GetSlotAndBagID`) and is left untouched. This dispatcher was lost when `frames/era/item.lua` was folded into the unified `frames/item.lua` (commit `aa6eeeb`, PR #1044) and restored afterward; coverage in `spec/frames/item_classic_spec.lua` ("bank tooltip dispatch on Classic").

### 6. The "Blue Glow" Empty Slot Taint (Classic UI Quirk)
In Classic clients, free/empty slots must be handled explicitly to prevent default XML textures from bleeding through as a glowing blue ring.
- **Missing Backgrounds:** Retail gives the decoration an `ItemSlotBackground` texture in the `bags-item-slot64` atlas for empty slots (live 12.1.7 and Forever removed `ItemSlotBackgroundCombinedBagsTemplate`, camelot-forever.md §11b). Classic does not have this. When setting a free slot in Classic, you **must** explicitly set the icon texture to `[[Interface\PaperDoll\UI-Backpack-EmptySlot]]` or the slot will be completely transparent.
- **Bleed-through Textures:** `ContainerFrameItemButtonTemplate` natively includes a `NormalTexture`, `PushedTexture`, `BattlepayItemTexture`, and `NewItemTexture`. If the slot is empty (transparent), these default textures will bleed through and create a persistent blue glow.
- **Rule:** When instantiating the blank `decoration` frame (`itemFrame:CreateDecoration`, `frames/item.lua`), you must immediately and explicitly hide all of these textures:
  ```lua
  if button.GetNormalTexture and button:GetNormalTexture() then
    button:GetNormalTexture():SetTexture("")
    button:GetNormalTexture():Hide()
  end
  if button.GetPushedTexture and button:GetPushedTexture() then
    button:GetPushedTexture():SetTexture("")
    button:GetPushedTexture():Hide()
  end
  if button.BattlepayItemTexture then button.BattlepayItemTexture:Hide() end
  if button.NewItemTexture then button.NewItemTexture:Hide() end
  ```
- Additionally, explicitly call `decoration.ExtendedSlot:Hide()` during `SetFreeSlots()` to suppress the default quickslot background glow.

### 7. Zero Dynamic Frame Allocations (Virtual Item Button Pool)
Virtual slot keys (like `"Container"`, `"Reagent Bag"`, or aggregated free space buttons) must never trigger `CreateFrame` dynamically on the fly during layout drawing.
- **Pre-allocation:** All virtual item buttons are pre-allocated during `itemFrame:OnEnable()` into `itemFrame.virtualPool`.
- **Every physical button exists from boot (taint).** `itemFrame:OnEnable()` also creates a button for every bag and slot the player could ever have: 40 slots for each backpack bag and Classic bank bag, 98 for each retail character bank tab (`const.BANK_ONLY_BAGS`; a capture of opening the bank showed slots 41-98 of every character tab created at runtime, 265 buttons, when boot made only 40), each Warbank tab and the reagent bank. Item buttons cannot be created on the fly: creating them later taints. So buttons are never created lazily, not even for the bank, although this is most of BetterBags' remaining login cost (a captured login: about 256 ms for 1,010 buttons, inside the loading screen, where it is not a visible hitch). On retail 12.1.5 that is 1,358 slots (240 backpack, 280 + 348 character bank, 490 Warbank), each with two `ContainerFrameItemButtonTemplate` buttons (the clickable one and the decoration).
- **Hidden until drawn.** `itemFrame:_DoCreate` creates each slot's holder frame (`item.frame`) hidden, before the Blizzard buttons inside it exist. Blizzard's item buttons react to being visible: `EnchantingItemButtonAnimMixin:OnShow` subscribes the button to `ENCHANT_SPELL_COMPLETED` and `ItemButtonMixin:PostOnShow` re-checks item context matching and subscribes to the `ItemContextChanged` callback (`Blizzard_ItemButton`, 12.1.5) when the button has `GetItemContextMatchResult`, which a free slot's decoration does not, so `SetItemFromData` subscribes a shown decoration it draws an item into (§8); their hide handlers undo it. `initializeSlotButton` ends with `Show()` on retail, as Blizzard's `ContainerFrameItemButtonMixin:Initialize` does, and `CreateDecoration` shows the decoration, so the buttons' own shown flags are set; the hidden holder keeps them from being visible. Only a draw shows the holder (`FinishItemDraw` and the free-slot draw paths), layout parents it inside a section's grid (`frames/grid.lua`), and a release hides and unparents it again (`Wipe`, `ClearItem`), so a button is visible only while drawn into a shown bag, and closing the bag hides it with its window.
  - **Failure mode (fixed):** the holder used to be created shown with no parent and was never hidden until drawn and released, so every slot made at boot was visible to the game from login: about 2,700 Blizzard item buttons subscribed to `ENCHANT_SPELL_COMPLETED` and the item context callback with the bags closed. Evokers in raids and Mythic+ stuttered while casting Dream Breath, the stutter stopped with BetterBags disabled, and BetterBags' own measured time in the stutter frames was under 0.06 ms (Blizzard's handlers run on our frames, outside the profiler's wrappers).
  - The settings pane's item rows (`frames/itemrow.lua`) create their holder hidden the same way; a row draw shows it.
  - Coverage: `spec/frames/item_spec.lua` ("leaves every slot hidden and unparented until it is drawn", "makes the drawing button inside the hidden holder", "is visible once drawn into an open bag, not while the bag is closed, and not after release"), `spec/frames/bag_draw_ownership_spec.lua` ("leaves visible only the buttons it drew, and none once the bag closes"), `spec/itemrow_spec.lua` ("keeps a new row hidden until it is drawn"). `initializeSlotButton` shows the buttons as Blizzard's `Initialize` does, so the tests see the buttons' own shown flags set inside a hidden holder.
- **Bag and slot are set once, never by Blizzard's `Initialize`.** `itemFrame:GetButton` sets up a physical slot's clickable button and its decoration with `initializeSlotButton`: on live retail 12.1.7 and WoW: Forever, whose buttons have `Initialize(containerFrame, bag, slot)`, it does that work itself (`SetBagID`, `SetID`, `Show`) with no container and no extended state, because `Initialize`'s `UpdateExtended` writes `isExtended`, which 12.1.7's `OnClick` reads before `UseContainerItem` (camelot-forever.md §11a, §11f; issue #1420); on Classic, whose buttons have no `Initialize`, `SetID` with `bagID`. Neither retail client has `ItemSlotBackgroundCombinedBagsTemplate`, so the decoration's empty slot background is a plain texture in the `bags-item-slot64` atlas there (§11b).
- **A button pointed at one slot, then another** (`item:SetSlot(ctx, bag, slot)`): a button made for no slot of its own
  (`itemFrame:Create`), pointed by the caller, binds its holder's ID, its clickable button and its decoration with the same
  `initializeSlotButton`. The Food & Drink bar's buttons move this way as what they offer moves (food-drink.md §3). Coverage:
  `spec/frames/item_classic_spec.lua` ("points a button made for no slot at a bag slot, and at another", "points a retail
  button at a slot without its Initialize").
- **A static draw shows no new-item glow** (`SetStaticItemFromData`: it calls `ClearFlashItem` where an item draw calls
  `UpdateNewItem`). On a button pointed at a bag slot (the Food & Drink bar's; asked: no new-item glow on those buttons),
  Blizzard's own `UpdateNewItem`, which `ResetVisuals` calls on the button's first draw, lights the glow for a slot the
  client flags new (`ContainerFrameItemButtonMixin:UpdateNewItem`, Mainline/ContainerFrame.lua: `C_NewItems.IsNewItem`) and
  loops it until something stops it; a bag's own buttons and the item rows (on no real slot) are unchanged. Coverage:
  `spec/frames/item_spec.lua` ("leaves no new-item glow on a static draw of a slot the client flags new").
- **Acquisition & Release:** `itemFrame:GetButton(ctx, slotkey)` acquires a virtual button from `virtualPool` via `itemFrame:AcquireVirtualItem(ctx, slotkey)`. When views wipe or release item frames (`item:Wipe(ctx)`), virtual buttons are unmapped from `buttonsBySlotkey` and returned to `virtualPool`.

### 7a. Redrawing a Button Without Releasing It
A button drawn in consecutive passes is no longer released in between (layout-rendering.md §1), so the reset the release used to do before every draw (`ClearItem`) no longer happens.
- **Mode tracking:** `item.drawnAs` records what the button last showed: `"item"`, `"empty"` (`SetItemFromData` with `isItemEmpty`) or `"free"` (`SetFreeSlots`). When a draw changes it, the draw first calls `item:ResetVisuals(ctx)`, the visual half of `ClearItem` (textures, quality, count, quest/junk/new-item state, cooldown, overlay, enable state, item level text, upgrade icon, free-slot fields, `currentData`/`kind`). `ClearItem` is now `item/Clearing` + take the frame off screen + `ResetVisuals` + `ResetSize` + clearing `stacks`/`staticData`; size and static data stay out of `ResetVisuals` because item rows set them before their first draw (`SetSize` then `SetStaticItemFromData`).
- **A released button is not reset twice.** `ResetVisuals` marks the button `blank`, and a draw skips its mode-change reset for a blank button: the release (`ClearItem`) already reset it. Captures showed every button reset twice, on release and on its next draw (146 resets turning Show Bags on, 465 in a bank tab switch). Anything that changes the button's look outside a full draw clears `blank` (`Lock`, `Unlock`, `UpdateSearch`, `UpdateCooldown`, `SetAlpha`, `ClearFlashItem`, `SetStaticItemFromData` and the per-part setters), so a touched button is reset as before. Coverage: `spec/frames/item_spec.lua` ("does not reset a released button again on its next draw", "resets a released button that was locked / searched / faded").
- **Same-kind redraws set everything themselves.** `SetItemFromData` sets every visual an item can have; `SetFreeSlots` sets every free-slot visual, and when drawn without a count (`nocount`, the "show all free space" path) it clears a count left by the previous draw with `minDisplayCount` 1 before setting -1, because Blizzard's `SetItemButtonCount` shows any count above the minimum (`Blizzard_ItemButton/Mainline/ItemButtonTemplate.lua`), so 0 would read "0" under -1. Any new visual added to one of the two must be set on every draw of that kind, or reset in `ResetVisuals`.
- **Idempotent release:** `item:Wipe` does nothing when the button has not been drawn since its last release (`item.released`, cleared by every draw and by `AcquireVirtualItem`).
- **One decoration per button, styled by the theme.** `item:GetDecoration(ctx)` returns the button's decoration, made once by `itemFrame:CreateDecoration(item)` (a `ContainerFrameItemButtonTemplate` behind the interaction button, cached as `item._decoration`), registered with Sonata as an `ItemButton` element (sonata.md §3a) and announced once with `item/NewButton` (Masque adds it to its group). A theme restyles that same decoration; no theme builds its own, so nothing is hidden or re-shown on a theme change and lookups are a field read. (The old `themes:GetItemButton` resolved a decoration per theme, re-showing it and re-sending `item/NewButton` once per theme generation, and asked a theme with its own `ItemButton` (ElvUI) on every lookup so it could re-pin its backdrop's level; that re-lookup after `FinishItemDraw` is gone with it.) Specs stub `itemFrame.CreateDecoration`.
- **Masque re-skins redrawn buttons.** Masque's `AddButton` returns early for a button already in the group (Masque 12.1.0 `Core/Group.lua`), and a button is no longer removed (`item/Clearing`) before each redraw. The integration remembers which group each decoration was added to and calls `group:ReSkin(decoration)` on `item/Updated` (sent by both `SetItemFromData` and `SetFreeSlots` after `item.kind` is set) for a decoration already in it, so Masque's skin is re-applied over BetterBags' quality border on every full draw, as the old remove-then-add did. A skipped redraw (§7b) sends no `item/Updated` and needs no re-skin, because it does not touch the border either. A released button stays in its group: item buttons exist for the whole session, and Masque's `RemoveButton` is a full skin pass restoring the default look that the button's next draw undoes with another (leaving Show Bags spent 9.5 ms un-skinning 145 empty-slot buttons). The integration does not listen to `item/Clearing`; a released button's next draw re-skins it, or `AddButton` moves it when it is reused for the other bag. Coverage: `spec/integrations/masque_spec.lua`.

### 7c. Drawn Without the Client's Sharpening
Each full draw of an item button (`SetItemFromData`, `SetFreeSlots`) ends, after `item/Updated` (Masque makes a skin's
textures as it skins the button), by turning the client's texture sharpening off on every texture of the button
(`Texels:Unsharpen(self.frame)`). The holder is marked as drawing itself (`Texels:DrawsItself`, in
`itemFrame:_DoCreate`), so the walk of the bag it is drawn in leaves it out. A skipped redraw does nothing: what it shows
is unchanged. Why and where else: texture-sharpening.md. Coverage: `spec/frames/item_spec.lua` ("drawing without the
client's sharpening").

### 7b. Skipping a Redraw Whose Inputs Are Unchanged
After a one-slot change (using a potion) every button on screen was still redrawn in full: `SetItemFromData` costs roughly 70 µs per button in the client (about 2 ms for 29 buttons in a profiled refresh), all but one of them redrawing exactly what they showed.
- **Rule:** each button records in `item.drawState` the inputs of its last full draw, and a redraw whose inputs all match skips the setters (`item:DrawInputChanged` / `item:FreeDrawInputChanged`, `frames/item.lua`, which return the name of the first input that differs, or nil to skip). They are `Item` methods so the profiler's call trace records the reason for every draw (data-driven.md).
- **Item inputs:** the item's `itemHash` (item ID, enchant, gems, bonus IDs, binding, item level and stats; `itemHash` itself is untouched, since virtual stacks, `BuildOrderedItems` and the stack-sell lookup key on it), plus every other field the setters read: link (a keystone's level is read from it, so it has no field of its own, keystone-level.md §2), icon, quality, bound, current item level, class (item level display), the count shown (`stackedCount or currentItemCount`, a virtual stack's total or the item's own count) and whether the stack hides an armor or weapon piece's item level (`stackHidesItemLevel`, shared with `DrawItemLevel`) rather than the raw stack total: a single pile records its own count as its stack total in the normal view and none in Show Bags (stacking off), and recording the raw value redrew all 32 item buttons on each Show Bags toggle in a capture with nothing on screen changed, new and battle-pay flags, quest item/ID/active, readable, no-value, the applied search match (the live result, else the client's filter), `isUpgrade`, `itemContextMatchResult`, the junk mark `junkMarked` (below), the quest outline mark `questOutline` (quest-items.md §4: an outlined item is drawn as a quest item, `UpdateQuestItem` and `SonataElements:DrawItemQuest` handed `isQuestItem = true` with the client's quest ID and state, the item's own `questInfo` left as the client reported it), the bag ID, and `drawGeneration` (data-loader.md §17: a new one after every wipe sweep). Also `itemFrame.styleGeneration`, bumped by `itemFrame:RestyleButtons()` when a setting the setters read changes with no new data (glow intensity, item level display; refresh-scheduler.md §9), and the decoration object and Sonata's generation, so a theme change redraws. Free slots record the style and decoration generations too.
- **Free-slot inputs:** count, whether the count is shown, empty-slot name, family glyph, quality, bag ID, decoration and theme generation (Sonata's).
- **What still runs on a skip:** `currentData`, `slotkey`, `kind` and the decoration's `_itemData` point at the new data; `FinishItemDraw` keeps the decoration one level below the interaction button, clears the Classic slot texture Blizzard re-shows, and shows the frames; and a new item still goes through `UpdateNewItem`, because a full draw replays the one-shot flash whenever the looping glow has stopped.
- **What clears the record:** `ResetVisuals` (a release, or a change between item, free slot and empty slot), `Lock`, and `SetSize` with a new size (Masque sizes its skin to the button when it skins it and re-skins on `item/Updated`, which only a full draw sends; next-themes.md §6). Every guard here is pinned by a test that fails without it. `UpdateSearch` (the live search box applying a result imperatively) updates the record's search match to what it applied, so a later sweep compares against what the button actually shows. Item rows (`staticData`) never skip.
- **Cooldowns** are not part of the inputs: they change without the item changing and are refreshed by `BAG_UPDATE_COOLDOWN` and on bag open (event-buckets.md §3).
- **`item/Updated`** is now sent only by full draws, i.e. when a button actually changed (the integrations README notes this).
- Any new visual a setter applies must either be derived from a recorded input or be added to the record; otherwise a skipped redraw leaves it stale.
- **The junk coin.** Blizzard's `ContainerFrameItemButtonMixin:UpdateJunkItem(quality, noValue)` (`Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua`) shows it on a poor item that sells for something while `MerchantFrame:IsShown()`, which it reads itself; BetterBags Next's vendor keeps that frame shown under a hidden parent (next-vendor.md §10a). Every sweep marks each item with what the coin would be (`data.junkMarked`, `Phase6_EnrichData`, from the same `itemInfo.itemQuality` and `containerInfo.hasNoValue` the draw hands Blizzard, and `MerchantFrame:IsShown()` read once per sweep), and the record holds it. Opening and closing a vendor recalculates the backpack (`core/hooks.lua`, refresh-scheduler.md §10), so only the junk draws in full. Its Phase 6 runs after the sweep's yield, a frame or more after the interaction event, by when Blizzard's interaction manager has shown or hidden the frame on that same event (`PlayerInteractionFrameManager.lua`; from the code, not yet seen in a capture). `UpdateJunkItem` is guarded (Classic's template may lack it); the mark is worked out there too, and only redraws its poor items.
  - **Failure mode (fixed, reported #1284):** at a vendor, junk items showed the coin inconsistently, and an item showed it once moved. Nothing a button recorded depended on the vendor, so the recalculation opening it skipped every unchanged button: only a button with no record, or whose item changed (moved, new, picked up), drew the coin. Closing the vendor left the coin on the same way. Coverage: `spec/frames/item_spec.lua` ("the junk coin"; "junk mark" in the per-input redraws) and `spec/refresh_pipeline_spec.lua` ("the junk mark": marked on the recalculation opening and closing a vendor, not for an item that sells for nothing or is not poor, and on items a targeted read carried over).
  - **Left as is (review):** the record holds the sweep's mark, not the coin the draw showed. A full draw for another reason between a vendor opening or closing and its own recalculation (a frame or two) draws the coin from the frame's new state against the old mark; the recalculation then changes the mark and redraws it, unless the vendor changed back before it landed, which leaves the coin wrong until the next vendor open or close. Nobody has seen a vendor open and close within that gap, so nothing is built for it. On a client whose template has no `UpdateJunkItem` (Classic's is not in the source here), the mark still redraws its poor items at each vendor open and close, with nothing on screen changed: a few buttons.
- **Coverage:** `spec/frames/item_spec.lua` ("skipping a redraw whose inputs are unchanged": one redraw per changed input, theme generation, decoration identity, release, Classic texture; "skipping a free-slot redraw…") and `spec/frames/bag_draw_ownership_spec.lua` ("fully redraws only the button whose item changed (using a potion)").
- Coverage: `spec/frames/item_spec.lua` ("redrawing without a release", idempotent release tests), `spec/frames/bag_draw_ownership_spec.lua` (free-slot count and enable state across passes), `spec/frames/item_spec.lua` ("decoration": made once, styled by Sonata, announced).

### 8. Upstream Pre-Computation of ItemContextMatchResult
Evaluating whether an item is valid for active interactions (e.g. bank, merchant, scrapping, or account bank tabs) is pre-computed during data enrichment (`Phase6_EnrichData`) and stored as `data.itemContextMatchResult`.
- **Pure Drawing, with no spell targeting:** `itemFrame.GetItemContextMatchResult(item)` reads `data.itemContextMatchResult` directly when no item context is involved. It then makes no `ItemLocation:CreateFromBagAndSlot`, no `C_Bank.IsItemAllowedInBankType` and no `ItemButtonUtil.GetItemContextMatchResultForItem` call; its one query is `ItemButtonUtil.GetItemContext()`.
- **A spell targeting an item is asked about live** (issue #1290; the fix first proposed by SSyl). Feed Pet (WoW: Forever's `ItemContextEnum.FeedPet`, matched with `C_PetInfo.CanPetEatItem`), an enchant (`Enchanting`) and a sharpening stone or oil (`CheckItemCondition`) are item contexts that start and end with **no bag refresh**: Blizzard fires `ItemContextChanged` on `CURRENT_SPELL_CAST_CHANGED` (`Blizzard_Game/Mainline/EventImplementation.lua`, `HandleCurrentSpellCastChanged`, loaded on retail and WoW: Forever), and every shown decoration asks `GetItemContextMatchResult` again (`ItemButtonMixin:UpdateItemContextMatching`). Reading the sweep's answer there showed the answer from before the cast, so nothing dimmed; before #1054 the function asked Blizzard every time. So `GetItemContextMatchResult` asks `items:ResolveItemContextMatchResult(data)` again (Blizzard's answer, with BetterBags' Auction House and Warbank rules) when either:
  - an item context is active now (`ItemButtonUtil.GetItemContext()` not nil): the targeting started after the sweep; or
  - `data.itemContextResolvedInContext` is set: the sweep's answer was worked out while a context was active (Phase 6 sets it, data-loader.md §18), so it holds only while that context does. Without it, a refresh during the cast (the pet eating, a stone used) left its items dimmed once the targeting ended.
  - **Every shown item button must be signed up for `ItemContextChanged`.** Blizzard signs a button up only as it shows, and only when it has `GetItemContextMatchResult` then (`ItemButtonMixin:PostOnShow`); `PostOnHide` signs it off. The decoration's copy of the mixin's method is an instance field, and a free slot has none (`SetFreeSlots` and `ResetVisuals` set it to nil), so a slot free when the bag opened and drawn as an item in place (Show Bags draws every empty slot; Next tabs in slot order; loot into an empty slot) never heard a spell start or end. `SetItemFromData` signs the decoration up itself (`ItemButtonUtil.RegisterCallback(ItemContextChanged, decoration.OnItemContextChanged, decoration)`) when it sets the function on a decoration that had none, has `OnItemContextChanged` (retail and WoW: Forever; Classic's plain `Button` has none) and `IsVisible()`. `IsVisible`, not `IsShown`: a decoration shown under a hidden bag gets its `OnShow`, so `PostOnShow`, when the bag opens, and signing it up now would leave it called on every cast while the bag is closed. A brand-new decoration has the template's method, so it is left to `PostOnShow` (`CreateDecoration` shows it). Blizzard's registry keeps one callback per owner (`CallbackRegistryMixin:RegisterCallback` unregisters the owner first, and defers a sign-up made during a dispatch), so signing up a button still signed up does no harm. Found by the bug review of #1290, which modelled the real `CallbackRegistry` and `ItemButtonMixin` from the Forever client: an item looted into an open bag's empty slot did not dim without it.
  - **Cost:** with no context involved, one `GetItemContext()` per decoration per `ItemContextChanged`, which Blizzard fires on every cast change while the bags are shown; the interaction button beside each decoration already pays the same through Blizzard's own `ContainerFrameItemButtonMixin:GetItemContextMatchResult`. **Not measured yet:** capture casting with the bags open, before and after.
  - **Classic, TBC and Mists are not covered:** their decoration is a plain `Button` (`AddClassicOverlay`, below) that never subscribes to `ItemContextChanged`, so a spell's targeting does not reach it. Not looked at in game.
  - **Feed Pet's matches follow the pet** (issue #1385, feed-pet.md): `ResolveItemContextMatchResult` dims food 30 or more levels below the pet, which Blizzard's `C_PetInfo.CanPetEatItem` matches by item ID alone, and `items:OnPetChanged` fires `ItemContextChanged` when the pet is summoned, dismissed, revived, dies or levels while Feed Pet targets, which Blizzard does not. Both reach the button through the live ask above.
  - Coverage: `spec/frames/item_spec.lua` ("while a spell targets an item", with "a free slot drawn as an item in place"), `spec/refresh_pipeline_spec.lua` ("marks the grey-out it worked out while an item context was active").
- **What cannot be posted dims at the Auction House** (`addon.atAuctionHouse`, set by the Auctioneer interaction, `core/hooks.lua`; in `contextSignature`, so kept grey-out is worked out again): an item whose `isAuctionable` is false is a mismatch, one with no answer is left alone, and a window's own item context wins (search-indexing.md §18). Left as is (bug review of #768): with the game menu showing as the Auction House opens, `OpenInteractionWindow` (`core/hooks.lua`) returns before it sets the flag, so nothing dims all visit. Making the early return set it for one window would split it by case; nobody has reported opening the Auction House behind the game menu.
- **Nothing dims for the guild bank** (issues #768, #1364): v0.9.4 dimmed a backpack item for which `C_Bank.IsItemAllowedInBankType(Enum.BankType.Guild, itemLocation)` was false while the guild bank was open; a player saw the check refuse tradable inks the guild bank takes, and every item dimmed. v0.9.5 removed the rule until what the check answers is captured (guild-bank.md §3a, §7): `ResolveItemContextMatchResult` does not ask the check, and `contextSignature` does not hold `addon.atGuildBank`, so opening or closing the guild bank works no kept grey-out out again. Blizzard has no item context for the guild bank (`ItemButtonUtil.GetItemContext` stops at `BankDepositing`). Coverage: `spec/refresh_pipeline_spec.lua` ("at the guild bank"), `spec/integration/guild_bank_spec.lua` ("dims none of the backpack's items while the guild bank is open", with both bag designs).
- **Bank-tab switches must re-sweep the backpack.** `items:ResolveItemContextMatchResult` (`data/items.lua`) resolves a backpack item's grey-out against the *currently active bank tab*: it reads `addon.atBank`, `addon.Bags.Bank.bankTab`, and (for Warbank tabs) `C_Bank.IsItemAllowedInBankType(Enum.BankType.Account, ...)`. Because that resolution happens only during a backpack data sweep (`Phase6_EnrichData`) and is then frozen into `data.itemContextMatchResult`, changing the active bank tab does **not** by itself update the backpack grey-out. Firing `ItemButtonUtil.TriggerEvent(ItemButtonUtil.Event.ItemContextChanged)` re-runs each drawn button's `UpdateItemContextMatching`, but that only re-reads the already-committed (now stale) `data.itemContextMatchResult` — so the grey stays put.
  - **Failure mode (fixed):** open bags, open bank on the Warbank group tab (backpack items disallowed in the Warbank correctly grey out), then click the Bank (Character) group tab — the grey stayed until a manual bag Sort forced a backpack refresh.
  - **Rule:** every retail bank-tab switch path (`bank.proto:SwitchToGroup` and `bank.proto:SwitchToBlizzardTab`, `bags/bank.lua`) must set `self.bag.bankTab` to the newly active tab *and* `events:SendMessage(ctx, 'bags/Rederive', { backpack = true, bank = false })` (gated on `addon.atBank`; a recalculation, refresh-scheduler.md §10) after updating the bank type, so the backpack re-sweeps and recomputes `itemContextMatchResult` against the new tab. `SwitchToGroup` already set `bankTab` from `group.bankType`; `SwitchToBlizzardTab` did not (it only set `blizzardBankTab`), so it now also assigns `bankTab = bagIndex`. The extra backpack refresh is a stateless, idempotent clean-sweep, so the redundant refresh triggered by the initial-open `SwitchToGroup` call redraws identical content (no flicker). Coverage: `spec/bags/bank_context_refresh_spec.lua`.

- **Classic has no item context overlay.** Its `ContainerFrameItemButtonTemplate` inherits Classic's `ItemButtonTemplate`, with no `ItemButtonMixin`, `UpdateItemContextMatching` or `ItemContextOverlay`. `itemFrame:AddClassicOverlay` draws a mismatch with the button's `searchOverlay`, shown while either a search missed it or it does not fit, so one clearing does not hide the other. It dims any context's mismatch there, so also Mists' item upgrade NPC (`ItemUtil.lua`, `ItemUpgradeFrame`), the one other context that can be active on those clients; not seen in game. `ResetVisuals` clears a search's miss on every client: it stayed on a slot that became a free slot, since clearing a search walks only items. Coverage: `spec/frames/item_classic_spec.lua`.

### 9. Upstream Pre-Computation of Search Filtering
Active search query evaluation is performed upstream during the data sweep phase (`Phase8_EnrichCategories`, right after `search:SyncKind` brought the index up to date for this sweep) and attached to item nodes as `data.isSearchResult`. It must not run in `Phase6_EnrichData`, which executes before re-indexing and would evaluate the query against the previous sweep's index.
- **No Draw-Phase Search Execution:** Late-stage search evaluations at the end of frame drawing (e.g., querying `searchBox:GetText()` inside `bag.lua` during `Draw`) are completely removed. Item buttons update their search alpha synchronously from `data.isSearchResult`.
- **`isSearchResult` must be sourced from the box that actually applied the live filter — use `searchBox:GetSearchText(kind)`, never `searchBox:GetText()`.** There are two search inputs: the module-level **overlay** box (`searchBox:Create`, `kind == nil`, toggled by the search keybind, stored as `searchBox.searchFrame`) and the **per-kind in-bag** boxes (`searchBox:CreateBox`, one per bag, kept by its bag as `bag.searchBox` (window.md §7; `searchBox:GetInBagBox(kind)` finds it)). In-bag search is the default (`database:GetInBagSearch()`), and its live filter is applied imperatively by `bagProto:Search` from the in-bag box's `OnTextChanged`. `searchBox:GetText()` reads **only** the overlay box, so Phase8 reading it saw an empty query whenever in-bag search was active and reset `isSearchResult` to `nil` for every item; on the next redraw `SetItemFromData` then took the `else` branch (`SetMatchesSearch(not isFiltered)`) and un-dimmed everything — i.e. **any redraw silently cleared the visible filter** (the reported "right-click an item to send it to the bank clears the search" bug). `searchBox:GetSearchText(kind)` (frames/search.lua) resolves the active query for that bag kind: the per-kind in-bag box when in-bag search is on and it holds text, otherwise the overlay box. Coverage: `spec/frames/search_spec.lua` (resolution: in-bag vs overlay, per-kind, empty-fallback, in-bag-disabled) and `spec/items_spec.lua` ("resolves the query via the kind-aware GetSearchText, not the overlay-only GetText").

### 10. Zero Database Mutation in Views
The view rendering layer (`views/views.lua`) is strictly read-only and presentation-driven.
- **Rule:** Methods like `GetOrCreateSection` must never mutate database state or call `categories:CreateCategory`. All dynamic category creation and search-group resolution must occur upstream in the data sweep phase before `slotInfo` is dispatched to views.

### 11. Empty-Slot Bag-Type Glyph (Specialized Bags, All Clients)
Empty slots that belong to a **specialized** bag — one with a non-zero *bag family* (the reagent
bag on retail; quivers, ammo pouches, soul/herb/enchanting/… bags on classic; the keyring) — draw a
small, centered, semi-transparent glyph of their bag type, so the slot's restriction is visible at a
glance. Generic bags (family `0`) draw nothing.
- **The glyphs** (issue #1300: a quiver's empty slots drew the herb leaf, the one glyph every
  specialized bag shared; asked: "can we make our own icons for the reagent bag types? all of the
  possible ones. we should generate it like we do all our other art"). BetterBags' own files, made by
  `tools/textures/next_icons.py` with the header glyphs (next-themes.md §11): `textures/next/icons/*.png`,
  64 × 64, white, the shape in the alpha, the same 20-unit grid and 1.5-unit stroke. One for every
  family a bag holds (warcraft.wiki.gg ItemFamily) and the retail Reagent Bag, in
  `const.EMPTY_SLOT_FAMILY_ICON`: `1` quiver (an arrow), `2` ammo pouch (two cartridges), `4` soul bag
  (a skull: a soul shard's crystal would read as the gem bag's, and both are on TBC), `8` leatherworking
  (a stretched hide), `16` inscription (a quill), `32` herb (a three-leaf sprig), `64` enchanting
  (sparkles), `128` engineering (a wrench: the gear is the settings button's), `256` keyring (a key),
  `512` gem (a cut gem), `1024` mining (a pickaxe), `32768` tackle box (a fishing hook), `65536`
  cooking (a pot with steam), `"ReagentBag"` (a mortar and pestle). The other ItemFamily bits
  (soulbound equipment, pets, currency, quest items, toys, the retail professions) are families of
  items, not of bags.
- **A family with no glyph draws the reagent bag's** (`const.EMPTY_SLOT_FAMILY_ICON_DEFAULT`; asked:
  "bags we don't know should just get the general glyph for a reagent"). Families match exactly. Not
  seen in game: whether a retail profession bag reports its one bit or more than one (a herb bag
  `0x20` with Alchemy's `0x200000`); one reporting more draws the reagent glyph. A `/bbdb` dump answers
  it: its `bagNames` record `C_Container.GetContainerNumFreeSlots`' family for every bag
  (data-driven.md, `ItemProbe:BagNames`).
- **Detection is by bag family, not bag id.** `C_Container.GetContainerNumFreeSlots(bagID)`
  returns `numFreeSlots, bagFamily` (verified in the API docs; `bagFamily` is `Nilable`). Classic
  profession bags (quiver, soul/herb/enchanting/…) all report a non-zero family, so no per-client
  branch is needed for them.
- **The retail Reagent Bag is id-based, not family-based.** Blizzard's
  own `ContainerFrame_IsReagentBag(id)` is literally `return id == 5`, and
  `GetContainerNumFreeSlots(5)` reports family **0**. A family-only check therefore silently skips
  it (the bug behind "no icon on retail"). `Phase5_UpdateFreeSlots` substitutes the symbolic
  `const.REAGENT_BAG_FAMILY_KEY` (`"ReagentBag"`) as the family when `bagFamily == 0` and
  `const.BACKPACK_ONLY_REAGENT_BAGS[bagid]` is set. The resolver and the glyph map treat that string
  key exactly like a numeric family. The substitution only fires when the API family is 0, so if a
  client ever reports a real family for the reagent bag, the numeric path wins unchanged.
- **The keyring is id-based too.** It is not free space (`IncludeBagInFreeSpace`, keyring.md), so
  `Phase5` leaves it out of `emptySlotsByBag` and its family never reached its slots: they drew no
  glyph. `Phase6_EnrichData` gives the backpack keyring's empty slots (`isBackpackKeyring`:
  `Enum.BagIndex.Keyring`, read with the backpack, as every keyring check asks) the keys' family,
  `256`, so its open slots in Show Bags draw the key (asked).
- **Resolution is data-phase, per the Pure Presentation Principle (§1) — the draw layer never
  resolves it.** `items:GetEmptySlotFamilyIcon(family)` (`data/items.lua`) maps a family key to a
  glyph **file**: `nil` for family `0`/`nil` (no glyph), `const.EMPTY_SLOT_FAMILY_ICON[family]`, else
  `const.EMPTY_SLOT_FAMILY_ICON_DEFAULT`. (The glyph was first the file
  `Interface\PaperDoll\UI-PaperDoll-Slot-Bag`, then Blizzard's `Mobile-Herbalism` atlas, a green herb
  leaf, for every specialized bag.)
- **Threading (data phase).** `Phase5_UpdateFreeSlots` captures the family into
  `emptySlotsByBag[bagid].family`. `Phase6_EnrichData` (now taking `emptySlotsByBag`) resolves and
  stores the ready glyph file on each empty slot's `itemInfo.emptySlotFamilyIcon`. This one field
  reaches **all four** empty-slot render paths: the individual free-space buttons (reuse the
  harvested `itemInfo`), the aggregated/combined free-space "stack" button (`Phase10_PartitionIntoTabs`
  builds it a **fresh** `itemInfo` with `emptySlotName` + `emptySlotFamilyIcon` from
  `familyForSubclass[name]`, and **no `itemQuality`** — see the border note below), and the in-place
  empty slots of the Show-Bags view — whose dummy `itemInfo` is built fresh in `Phase9_Sort`, so it
  copies `emptySlotFamilyIcon` from the harvested empty item it iterates.
- **The aggregated "stack" button carries no quality (no border).** A specialized bag's harvested
  empty-slot `itemInfo` carries the bag's `itemQuality` (from `const.BAG_SUBTYPE_TO_QUALITY`). Reusing
  it for the aggregate counter leaked that quality and painted a colored `IconBorder` around the stack
  button (the reported reagent-bag border), unlike the plain-bag stack. So `Phase10` builds the stack
  button a fresh `itemInfo` **without `itemQuality`** (nil), and `SetFreeSlots` no longer coerces a
  missing quality to `Common` (Blizzard's `ColorManager` returns a color for `Common`, so `Common`
  *would* draw a border; **nil** is what clears it — `SetItemButtonQuality(nil)` and
  `DrawClassicQualityBorder(nil)` both hide the border). **The free slots shown one by one** ("show
  free slots") reused the harvested `itemInfo` too, so each slot of a specialized bag kept its border
  (seen on Forever); `Phase10` now builds each of them a fresh `itemInfo` with only `emptySlotName`
  and `emptySlotFamilyIcon`, the two fields besides the quality that `SetFreeSlots` and its draw
  record read. Show-Bags empties carry `itemQuality = -1`. Coverage: `spec/frames/item_spec.lua`
  ("passes nil (not Common) to SetItemButtonQuality when a free slot has no itemQuality"),
  `spec/items_spec.lua` ("Free slots shown one by one": "shows each free slot with its bag's name and
  glyph, and no quality").
- **Draw (`frames/item.lua`).** `SetFreeSlots` reads `data.itemInfo.emptySlotFamilyIcon` and, when
  set, shows a lazily-created `OVERLAY` texture on the **themed decoration** (`decoration.BetterBagsFamilyIcon`
  via `getFamilyIconTexture`) via `SetTexture(file, nil, nil, "TRILINEAR")` — 24×24 (`SetSize`
  after the texture), centered — else hides it. `TRILINEAR`
  (`SimpleTextureBaseAPIDocumentation`'s `filterMode`, on every client's branch) keeps the 64-pixel
  glyph smooth drawn at a third of its size, as the header glyphs. The render recorder names it
  `glyph=<file name>` (render-recorder.md). The overlay lives on the **decoration** (the visual layer), not `self.button` (the interaction
  layer), and in the `OVERLAY` layer so it sits above the empty-slot art. It is hidden in
  `SetItemFromData` (any real item drawn into the slot) and `ClearItem`. No `items:`/database call
  happens at draw time.
- **Its color is the theme's (issue #1327).** The glyph files are white art. They were drawn white
  at a fixed `0.4` alpha, and vanished on Papercraft's light empty slot (reported with a
  screenshot: "white on white"). The item button theme now says the color, alpha included
  (`ItemButton.FamilyIcon = { Color }`, sonata.md §3a; white at 0.4 when a theme leaves it out,
  Papercraft's ink at 0.4). `getFamilyIconTexture` has Sonata tint the glyph when it makes it
  (`SonataElements:DrawFamilyIcon`), and every restyle of the decoration tints it again, so a
  theme switch recolors a glyph already showing without a draw; a draw never sets its color.
  Coverage: `spec/frames/item_spec.lua` ("Empty slot family icon overlay": tinted when made),
  `spec/sonata/elements_spec.lua`, `spec/integration/papercraft_spec.lua`.
- **Left as they are (found in review).** The `SetSize(24, 24)` after the texture undoes nothing
  `SetTexture` does (it was there because `SetAtlas` could take the atlas's size); it is kept so the
  glyph is 24×24 on every draw, as before. On Next it also resets the whole-pixel size `NextItemFit`
  gave the glyph until the grid is fitted again, as the `SetAtlas` draw did (next-pixel-perfect.md).
  And on Classic Era and TBC Anniversary the keyring's empty slots are drawn in place in Show Bags
  only when `C_Container.GetBagName(-2)` names the keyring (`drawsEmptySlotsInPlace`); Blizzard
  titles the keyring itself on both (`Classic/ContainerFrame_Shared.lua`), so whether they show the
  key needs an in-game check. On WoW: Forever they are drawn (keyring.md §1: a Forever screenshot
  showed them).
- **Coverage:** `spec/core/constants_spec.lua` ("gives every specialized bag type a glyph of its own,
  shipped with BetterBags": the map, the default, each file a 64 × 64 RGBA PNG), `spec/items_spec.lua`
  ("Empty slot family icons (specialized bags)": resolver semantics, `Phase5` family capture, `Phase6`
  icon resolution incl. the generic-bag nil case, the backpack keyring's key and no other bag's),
  `spec/refresh_pipeline_spec.lua` ("draws the key glyph in the keyring's open slots", through the whole
  read into Show Bags) and `spec/frames/item_spec.lua` ("Empty slot family icon overlay": the file drawn
  smooth, shown on specialized slots, hidden on generic slots and when the slot is redrawn as an item).
