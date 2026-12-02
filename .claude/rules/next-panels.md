---
paths:
  - "next/panels.lua"
  - "spec/next/panels_spec.lua"
  - "spec/next/uipanels_spec.lua"
---
## 12. BetterBags Next's panels (`next/panels.lua`, `NextPanels`)

Small bags never chain; full size bags chain by a click on a title (§12h, restored 2026-12-01 for issue #1417). Asked (2026-11-29, after issue #1380 reported a vendor and the backpack at opposite edges with both tab
rails floating together in the middle of the screen): "i actually want to remove the whole chain bag mechanism. it was
clever at first, but, dumb. remove the ability to chain windows entirely, including full sized windows/docked windows
(this means removing the slide over part as well when docked + clicking the header)", and with it "ditch the 'spike'
that comes out from the side" (the title ribbon). Kept, asked: the title's hover glow. Then (the same day, with a
screenshot): "get rid of the strong sparkles that spin off the titles (but keep the general side panel floaty sparkles)
along with that point glow" (the title row's sparkles, the spark and the join puff, §12c). Then (2026-12-01, issue #1417,
a player asking for the bank beside the backpack back): "let's bring back the docked window click to slide over mechanism,
but don't add the whole docking mechanism back -- just for docked windows, the mechanism to click and slide them over to
the other side of the screen, as is" (§12h).

### 12a. What `NextPanels` does

- **The list.** `Register(panel, role)` (from `nextPanel:Create`, `opts.role`: `"backpack"` for `next/bag.lua`,
  `"companion"` for the bank, the vendor and the guild bank) sets `panel.role` and lists it. `Panels()` is the backpack
  then its companions; `Companion()` is the open one (shown and not closing), read by `NextUIPanels:Room`.
- **The events**, registered with the first panel in BetterBags Next's event scope: `UI_SCALE_CHANGED` and
  `DISPLAY_SIZE_CHANGED` (`Update(ctx, true)`), `next/ScalesChanged` (`ScalesChanged(ctx, kind)`: that bag's panel
  `ApplyScales`, every panel for no kind, then `Update(ctx, true)`), `next/FitNamesChanged` and `next/AutosizeChanged`
  (`Update(ctx, true)`), `bags/ClampChanged` (`ClampChanged`: every panel `ApplyClamp`; turned on, each open small panel
  `FitSmall` and its corner saved where it is put back).
- **`Update(ctx, snap)`**: every open full panel goes to where it rests (`RestOffset`, §12h): a chained bag waiting for its
  anchor comes in once the anchor opens (`Enter`), one whose anchor slides out is held (`Hold`), and every other one flies
  there (`FlyTo`, only when its `target` is half a pixel or more away), or with `snap` (the screen or a setting changed) is
  placed there at once (`panel:PlaceAt(to)`: the slide stopped, docked at 0, `finishShowing`). With `snap`, every open
  small panel is refitted (`FitSmall`, unless a grip sizes it). Then, always, `NextUIPanels:Update()`. The panels call it
  as they open, close (and again at the slide's end and in `OnHidden`), restyle (`ApplyStyle`) and change their tabs (the
  rail's resize handler, so a chained bag glides to the new gap), and `Click` as it changes the layout.
- A full panel rests at its own edge (offset 0) unless chained beside its anchor (§12h); its switch of size lands at its
  rest offset (`Morph`). A small panel rests at its corner (next-bag-anchor.md §30a).

### 12b. The title

- **A left click** with an item held on the cursor where the theme takes it on the title goes in a category
  (`PickCategory`, next-category-picker.md); any other left click runs `NextPanels:Click` (§12h: a full panel chains, a
  small one does nothing). A right click runs `OnTitleRightClick` (the backpack and the bank sort) and never chains.
  Dragging it moves a small panel (`StartMove`).
- **Its tooltip** (`OnEnter`): the bag's `label` (never the title, which can be secret), then `TitleMoveHint()`: a full
  panel's `NextPanels:Tooltip` (what a left click does, §12h), a small panel's "Locked in place: unlock it with its anchor
  button." while `Held`, else "Drag to move it."; then `TitleRightClickHint()`.
- **Its glow** (`lightTitle`, `Header.TitleGlow`) lights while the pointer is over it, as before.

### 12c. The title's row: the cloud alone

What the title's row draws is its hover glow (`Header.TitleGlow`), the item drop's glow (`Header.ItemDrop.Highlight`) and
the cloud's puffs breathing round the title (`Header.Cloud`, `applyCloud`: each puff's place and alpha by its own breath,
nothing else brightening it). Sparkles come from two emitters: `cloudSparkles` (`Sparkles.Cloud`: born in the cloud above
and below the title, slow, few) and `edgeSparkles` (`Sparkles.Edge`: the "side panel floaty sparkles", born up to `Reach`
out of the inner side along the whole height). `EMITTERS` lists those two; `startEffects`, `OnHidden` and `ApplyStyle`
start and stop them. Removed with the ribbon: the title row's emitter (`self.sparkles`, `Sparkles.Ribbon`: 8 a second,
up to 28 alive, sizes 6 to 15, speeds 22 to 64, born up to 70 past the hard edge, 48 on a small panel), the spark that
flared at the hard edge every `ShimmerEvery` seconds (`Header.Spark`, `playShimmer`, the Title Shimmer switch), the cloud's
swell with it (`SetCloudSwell`, `cloud.swell`, `Cloud.Swell`) and the join puff, a gold glow fixed on the hard edge
(`cloud.join`, `Cloud.Join`, `Cloud.JoinSwell`). With no spark tween always playing on an open panel, the tween driver
runs only while something moves (specs that step it read its `OnUpdate`, nil at rest).

### 12d. What was removed

So that a stale mention in an older rules file can be read: every one of these is gone, and no code reads it.
- **Modules and files:** `next/chain.lua` (`NextChain`), `spec/next/chain_spec.lua`, `.claude/rules/next-chain.md`.
- **Full Size Bags:** removed 2026-11-29, restored 2026-12-01 in `NextPanels` (§12h); nothing of it is gone now but the
  coupling below. `PlaceAtEdge` (2026-11-29 to 2026-12-01) is `PlaceAt(to)` again.
- **Small Bags:** the small chain (`backpack`/`companion`), `chain:Dropped` (the snap), `Follower`, `Detach`, `Unchain`,
  `SmallAnchorOf`, `SmallPair`, `ChainedPlace`, `ChainedSide` (the grip hidden on the facing side), `SmallGap`,
  `Settle`, `Released`, `UpdateGrips` (the chain's); the panel's `SettleSpot`, `FollowReach`, `reachLater`, `reachKey`,
  `released`, `spotMoved`, `spotGlide`, `glideCut`, `chainedPartner` (a pair gliding one at a time), the held edge read
  from an anchor, being held by a locked partner (`Held` is the bag's own lock).
- **The coupling and the braid:** `chain:UpdateCoupling`, `Arrived`, `LetGo`, `Turn`, the driver; the panel's
  `BuildBraid`, `styleBraid`, `SetCoupling`, `applyBraid`, `growFeather`, `BurstKnot`, `knotSparkles`, `coupled`.
- **The ribbon:** `ribbonLines`, `ribbonPool`, `ribbon`, `ribbonLength`, `RibbonBase`, `fitRibbon`, `style.RIBBON_LENGTH`,
  the morph's beam length.
- **The spark, the join puff and the title row's sparkles** (§12c): `spark`, `sparkSize`, `playShimmer`, `SetCloudSwell`,
  `cloud.swell`, `cloud.join`, `sparkles` (the emitter), `sparkSpread`, `SparkSpreadBase`.
- **Theme keys:** `Chain`'s braid keys (every theme; Default's `Stagger`, `AnchorWait`, `TabMargin`, `OuterFeather` and
  `Motion.Time`/`Motion.Ease` `Fly` and `Enter`, with ElvUI's, Plain's and Quiet's `Enter`, came back in §12h), `Header.Ribbon`, `Sparkles.Knot`, `Small.Ribbon`, `Small.SnapReach`,
  `Small.SnapRise`, `Small.MinGap`, `Motion.Time` and `Motion.Ease` `Couple`, `Uncouple`, the palette's
  `Bead` and Papercraft's `Twine`, `BeadColor` and `KnotColor` in `SonataNext`'s color keys. `outBackSoft`
  stays (four themes' Cascade and Open eases, and Default's `Enter`). With the spark: `Header.Spark`, `Sparkles.Ribbon`, `Small.SparkSpread`,
  `Cloud.Join`, `Cloud.Swell`, `Cloud.JoinSwell`, `Motion.Time.Shimmer`, `ShimmerEvery`, `Absorb` (every theme).
- **Settings and saved data:** `nextSmallChain` (`DB:Get/SetNextSmallChain`), the Animation switches Braid (`nextBraid`,
  `braid`), Title Ribbon (`nextTitleRibbon`, `ribbon`) and Title Shimmer (`nextShimmer`, `shimmer`). `DB:Migrate` clears
  the saved `nextSmallChain`, `nextAnimation.braid`, `nextAnimation.ribbon` and `nextAnimation.shimmer` (do not remove
  before Q3'27). `nextChain` (`DB:Get/SetNextChain`) was removed and cleared on 2026-11-29 and came back on 2026-12-01
  (§12h); `DB:Migrate` no longer clears it, so a layout saved by a client that never ran the removal still applies.
- **Help:** the "Chaining Bags" article (`next-chain`) was removed on 2026-11-29 and came back on 2026-12-01 as "Panel
  Chaining", for full size panels only (§12h). Between the two its search queries in `spec/help/queries.tsv` pointed at
  `next-panels` (questions "How do I place my bank next to my backpack?", "How do I place my backpack right next to my bank
  or vendor window?"; keywords attach, dock windows, snap bags, overlap); all of it was put back as it was before the
  removal. Rebased on #1400 and #1401, removing
  the article (fewer documents, other word statistics) moved "i cant figure out how to filter out crafting mats or unlearned
  collectibles" (round 2) from third to fourth, 0.0016 behind Shopping List, and round 2's top three to 0.8975; Boolean
  Fields (`search-flags`) took the player's words for what it already answers, keywords "unlearned" and "crafting mats":
  0.7275/0.9075, 0.7125/0.90, 0.72/0.8575 for rounds 1 to 3, every floor met.

### 12e. Issue #1380

Not reproduced, not captured. Each tab rail is a child of its own panel's body (`nextTabs:Create(self.body, self.side)`),
so a rail cannot leave its body; what the player saw at the screen's edges was concluded to be something other than the
bodies, from code alone. The only code that placed a full panel away from its edge was the chain, removed then. Restoring
the full size chain (§12h) restores that code path as it was; #1380's report stays unexplained (§12h, "Open").

### 12f. Coverage

`spec/next/panels_spec.lua` (the list and the roles; the open companion; both at their edges with both open while apart; a
companion sliding in from its own edge at once, before the backpack, and saying it has shown once in place; each sliding
out through its own edge while apart; labels, never a secret title; the glow; a screen or UI scale change putting each
open bag at its edge at once; the full size chain, §12h's coverage), `spec/next/small_spec.lua` ("leaves a bag dropped beside its partner where it was dropped, each moving
alone", "locks only its own bag, never the bag beside it", "neither moves nor resizes while locked ... and says so"),
`spec/next/theme_panel_spec.lua` ("draws no ribbon out of the window, whatever its theme sets"; "draws no title-row
sparkles, spark or join puff, whatever its theme sets", the edge's and the cloud's sparkles still running), `spec/next/bag_spec.lua`
and `spec/next/bank_spec.lua` (the shimmer flaring at the hard edge), `spec/database_spec.lua`,
`spec/database_migration_spec.lua` ("drops the small chain layout and the Braid, Title Ribbon and Title Shimmer switches
saved, and keeps the full size layout and the others"), `spec/core/constants_spec.lua`, `spec/config/settings_effects_spec.lua` ("offers no Braid, Title
Ribbon or Title Shimmer switch"), `spec/next/style_theme_spec.lua` (v0.7.0's values, the removed keys absent). Each new test was
seen failing first: `panels_spec` run against the old `next/chain.lua` with a saved layout failed 7 of 11.

### 12g. Bug review (2026-11-29)

- **Found and fixed (test-first):** `GlideTo` read `SmallPlace()` once as it set out, so a refit during its 0.24 s glide
  (a screen or UI scale change, a Bag Scale, Fit Names While Open or Autosize Bags turned on or off: `NextPanels:Update`
  with snap, `FitSmall`) was overwritten by the next frame, and the bag ended at its corner's place on the old screen
  until it moved again. Only `FollowTabs` starts that glide (Clamp Bags to Screen on). The removed chained branch re-read
  the place on every frame for every unchained bag; `GlideTo` does again. Covered by "ends a glide to its place where its
  place is now, when the screen changes on the way" (small_spec, with Clamp Bags to Screen, its tabs).
- **Tests that asserted less than their names, strengthened:** the spark's whole anchor (point, body, corner, x and y at
  the title's middle) in the backpack's and the bank's shimmer tests; "draws no ribbon out of the window" counts the shown
  textures with a ribbon theme against one with `Ribbon = false`; the screen test in `panels_spec` counts `onShown` (a slide
  cut short by `PlaceAtEdge` still says the panel has shown). Mutations, each caught: the spark's y at 0, the spark's
  corner swapped, `PlaceAtEdge` without `finishShowing`, `GlideTo` reading its place once.
- Checked and sound by the review: no code reads a removed field, function, setting or theme key; grips without
  `chain:Arrived` (`ApplyGeometry`, `UpdateAnchor`, `SetAnchorState` update them); `Show`, `Hide`, `OnHidden`, `Morph`,
  `PrepareResize`, `paintFeathers`, `SetDocked`, `PlaceAtEdge`, `Update`, `clampPlace`, `HeldEdge`, `saveSized`, `ResetSize`,
  `StopMove`, `StopSizing`, `snapTo`, `FollowNames`, `FollowHeight`, `Held`, `Room` unchanged for bags that were never
  chained; stale saved keys harmless (`sonataNext:effective` iterates `ANIMATION_OFF`, never the saved table).
- Not reviewed again: the fix restores what the code did before for every bag, on a path only `FollowTabs` uses.
- **The title row's removal (§12c), its own review:** no behaviour bug. Checked: every shipped theme at both sizes, both
  sides, through Alt+Z, a theme applied while open and a close; nothing left drawn at the hard edge but the two title glows
  (alpha 0 at rest); the cloud's puffs within `1 ± Depth` of their alpha; NextTween's driver idle between tweens (Glitch
  bursts run on `C_Timer`; themes without a spark already ran so); no reader of a removed name; stale saved
  `nextAnimation.shimmer` unread. Fixed: a stale comment in `BuildSparkles`, Quiet's description ("no sparkles or
  shimmer"), and "draws no title-row sparkles, spark or join puff" now checks what is drawn (no shown texture at the hard
  edge or past it but the glows, and exactly the two emitters by any name), not only the removed field names; a texture
  brought back at the edge under another name fails it.

### 12h. The full size chain (restored 2026-12-01, issue #1417)

Issue #1417 asked for the bank beside the backpack again ("Having the windows be adjacent means you don't have to move your
mouse as far ... The wider your aspect ratio the worse this is"; "perhaps behind a setting"). The user: "let's bring back
the docked window click to slide over mechanism, but don't add the whole docking mechanism back -- just for docked windows,
the mechanism to click and slide them over to the other side of the screen, as is". Restored from the commit before
8aab15ce (`next/chain.lua`, next-chain.md §12a to §12c) into `NextPanels`, behavior for behavior; the `chain:*` names are
`NextPanels:*`, `chainRole` is `role`. It is off until the player clicks a title (`nextChain` defaults to `"apart"`), so no
separate setting was added.

**Three layouts**, saved as the profile's `nextChain` (`DB:GetNextChain`/`SetNextChain`, default `"apart"`, anything else
an error). The backpack faces left (title and tabs on its left), its companion (the open bank, vendor or guild bank) right:

| Layout | Left edge | Right edge |
|---|---|---|
| `apart` | the companion | the backpack |
| `left` | the companion (the anchor), the backpack beside it facing it | |
| `right` | | the backpack (the anchor), the companion beside it facing it |

- **A left click on a full panel's title** (`NextPanels:Click`, returns what it did for profiler traces): apart, the panel
  flies to its partner (`"chained"`: the backpack makes `left`, a companion `right`); the chained panel goes back to its
  edge (`"unchained"`); the anchor moves both across (`"moved"`: `left` and `right` swap, both fly together with the same
  duration and ease, so the gap holds all the way). No partner open: `"alone"`, nothing. A screen too narrow for both
  bodies and the gap (`Distance` below 0): the error "The screen is too narrow to chain the bags." (red, `UIErrorsFrame`)
  and `"no room"`. A small panel: `"small"`, nothing.
- **The tooltip** (`NextPanels:Tooltip`, through `TitleMoveHint`): alone, "To chain Backpack beside Bank, Vendor, or Guild
  Bank, open one of those panels." (the backpack) or "To chain this panel to Backpack, open Backpack." (a companion);
  apart, "Left-click to chain this panel beside %s." (the partner's `label`); chained, "Left-click to slide this panel back
  to its screen edge."; the anchor, "Left-click to slide both panels to the opposite side of the screen.".
- **`Pair(layout)`**: the anchor and the chained panel when the layout chains, the backpack and a companion are open, both
  full size, and `Distance >= 0`. Otherwise every panel rests at its edge, the saved layout unchanged (a screen made too
  narrow keeps the choice).
- **Spacing.** `Gap(a, b)`: both tab rails (`tabs:Width()`, each plus `TAB_HOVER` and `RAIL_OUT`) and `Chain.TabMargin`
  (24), never under two feathers (192). `Distance`: the screen less both bodies (`WIDTH - FEATHER` each) and the gap.
  `RestOffset(panel)`: `Outward() * Distance` for the chained panel, else 0. A tab renamed re-lists the rail; its resize
  handler runs `Update`, and the chained panel glides to the new gap.
- **The far edge.** Away from its screen edge a full panel's far side faces the middle of the screen: `SetDocked(false)`
  stops the fill and the wash at the frame and shows `outerFeather` (`Chain.OuterFeather`, 48, the body's color fading out,
  `paintFeathers(inner, outer)`); docked again at 0, the fill and wash reach `OVERREACH` past the edge. `Morph` fades the far
  feather with the near one (`at.outer`) and lands a full panel at its rest offset.
- **Opening** (`Show`): alone, at its own edge (asked earlier: "option a"). Opened beside its open anchor (`AnchorOf`), it
  comes in from beyond the anchor's edge (`Enter`, `EntranceOffset`: `Outward() * (screen + FEATHER)`), 100 levels beneath
  the anchor, back at `PANEL_LEVEL` in place, over `Time.Enter` (0.5) with `Ease.Enter` (`outBackSoft`; ElvUI, Plain and
  Quiet `outCubic`, Quiet 0.35 s), `Chain.Stagger` (0.08 s) after an anchor still coming in (`EntranceDelay`). Chained
  `right` with the backpack closed, a companion whose interactions open the backpack (`opts.interactions`, `opensBackpack`,
  interaction-bags.md §3) waits out of sight beyond the backpack's edge (`WaitsForAnchor`, `WaitForAnchor`, `waiting`) and
  comes in after it (`Update`); if the backpack has not opened within `Chain.AnchorWait` (0.25 s) it opens alone from its own
  edge. An open backpack flies to a companion that opens (`FlyTo`, `Time.Fly` 0.45, `Ease.Fly` `inOutCubic`); a flight
  that takes over an opening slide still runs `finishShowing` (a bank loads then, refresh-scheduler.md §11).
- **Closing** (`Hide`): beside a shown anchor (`ShownAnchorOf`: open or sliding out), it leaves through the anchor's edge,
  100 levels beneath it (`ExitOffset`); else through its own. Out of sight beyond the far edge (`BeyondFarEdge`: waiting or
  before its entrance), it leaves through its own edge without crossing the screen. While its anchor slides out, a chained
  panel is held where it is (`Holds`, `Hold`), so the backpack chained `left` leaves after the bank through the bank's edge
  as the interaction closes it a frame later; one that stays open flies home once the anchor has gone (the slide-out's
  `Update`, and `OnHidden`'s).
- **The screen** (`UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED`, `next/ScalesChanged` and the other refit messages: `Update`
  with snap) places every full panel at its rest offset at once (`PlaceAt(to)`), a slide cut short there saying it has
  shown.
- **Blizzard's panels** (`NextUIPanels:Room`, next-uipanels.md §27b): chained `left`, they open past the backpack (both
  bodies, the gap and `Chain.OuterFeather`); chained `right` or waiting to go there, the left edge is theirs.
- **Theme keys:** Default's `Chain = { Stagger, AnchorWait, TabMargin, OuterFeather }`, `Motion.Time.Fly`/`Enter`,
  `Motion.Ease.Fly`/`Enter`; `style.Chain` reads `theme.Chain`.

**Not restored**, with why: the small chain (dropping one small bag beside another to attach them; "don't add the whole
docking mechanism back": small bags are each placed on their own, §12d); the coupling, which draws only (the braid, the
knot and its sparkles, the inner feathers growing into the gap, `chain:Arrived`/`UpdateCoupling`): it twisted the two
title ribbons together, and the ribbons were removed at the player's request (§12, §12c); the Braid switch with it. The pair
rests side by side with each panel's own feathers, the gap between them as wide as before.

**Coverage.** `spec/next/panels_spec.lua` (the gap from the tabs and the feathers; each click: flying either way with the
choice saved, quickly with `inOutCubic`, putting back, moving across together with the gap held, alone, no room, a tab
renamed, the screen's size or the UI scale changing (placed at once), a screen too narrow keeping the choice; opening alone
at its edge, flying to a companion that opens, coming in from behind its anchor, staggered after an anchor coming in,
falling into place, its sections cascading in only then, a companion waiting for the backpack and coming in after it, under
a sheen theme, saying it has shown only once in place, coming in alone when the backpack does not open, coming in at once
when its interaction leaves the backpack alone and waiting while either bank interaction opens it, closing while waiting,
flying home from its own edge when its anchor closes before it came in, not waiting for an open backpack, the bank beside
the backpack, flying home when the anchor closes or is hidden; closing through the anchor's edge beneath it, held while
the anchor leaves then leaving after it, going home once the anchor has gone, sliding in at its own edge while the anchor
leaves, through its own edge on a screen too narrow, on its way home after the anchor was hidden (both layouts), as the
anchor of a pair moving across, alone at it; `onShown` across a flight; the far edge both ways; the title's tooltip in
every state, a right click never chaining), `spec/next/uipanels_spec.lua` (Blizzard's panels past the chained backpack, the
left edge theirs chained right or waiting, the merchant frame taken again after TradeSkillMaster's width, a narrow screen),
`spec/next/small_spec.lua` (small panels never chained nor waiting with a layout saved, closing toward their own edge; a
burst on a chained full panel ended by a new screen), `spec/next/pixel_perfect_spec.lua` (chained full bags on whole pixels),
`spec/next/theme_panel_spec.lua` (`PlaceAt` ending a burst), `spec/next/vendor_spec.lua`, `spec/next/bank_spec.lua`,
`spec/next/guildbank_spec.lua` (each companion's `interactions`; the vendor's title click reaching `NextPanels:Click`),
`spec/next/drag_spec.lua` (a click with no item held reaching it), `spec/database_spec.lua`, `spec/core/constants_spec.lua`,
`spec/database_migration_spec.lua` (`nextChain` kept on every load), `spec/next/style_theme_spec.lua` (v0.7.0's `Fly`,
`Enter` and `Chain` spacing values, its braid keys absent), `spec/sonata/next_themes_spec.lua` (Quiet's `Enter`). Each was
seen failing before the restore (46 errors and failures in `panels_spec` alone). The nine panel specs gained the
`GetNextChain` stub they had before 8aab15ce.

**Test flake found on the way:** `style_theme_spec`'s "says how many font objects a theme's set made" created two font
strings without keeping them; `style.texts` is weak-keyed, so a garbage collection between `CreateText` and `newFonts`
left nothing to count (about one run in three once this change's allocations moved the collector's timing; never on the
commit before). The test keeps them to its end.

**Open:** #1380 (a chained vendor and backpack at opposite edges with both tab rails in the middle of the screen) was never
reproduced; this restores the code path it was reported against unchanged. Nothing here is captured in game.

### 12i. Bug review (2026-12-01)

Five findings, each reproduced against the real modules; all five were in the mechanism before 8aab15ce too.
- **Fixed (test-first):**
  - A left click on the title of a panel sliding out saved a layout (`Pair` was nil for the closing panel, so the click
    read as "chained") and the next open came up chained with nothing seen. `Click` returns `"closed"` for a panel that is
    not open. Covered by "changes nothing on a click on the title of a bag sliding out".
  - The gap changing during a chained bag's stagger (a tab renamed, the guild bank's tab names arriving,
    `GUILDBANK_UPDATE_TABS`) ran `FlyTo(newTo)` on a bag still beyond its anchor's edge, and `FlyTo` started any such bag
    from its own edge, so it crossed the screen. `FlyTo` comes from the own edge only when going home (`to == 0`); headed
    beside the anchor, it goes on from beyond the anchor's edge, still beneath it. Covered by "brings the chained bag in
    from beyond its anchor's edge when the gap changes on its way in" (both layouts).
  - An open effect that has the panel where it rests from the start, unseen (Glitch, Shatter, Smoke, Beam, Paper, Sheen:
    `moveIn`), left a chained bag in its stagger at its chained place: its anchor closing (`Hold` stopped the effect,
    whose end shows the panel at full where it stands) or hidden with Escape (`FlyTo(0)` from there) showed it beside the
    leaving anchor and flew it across the screen. `EnteringUnseen` (an in-place open effect, and the frame still lowered
    beneath its anchor, which every entrance's end puts back to `PANEL_LEVEL`): `Hold` sends such a bag back beyond its
    anchor's edge, and `FlyTo(0)` brings it home from its own edge. A bag part way in by the plain slide is held where it
    is, as before (sending it out of sight would make it vanish). Covered by "keeps a chained bag Glitch/Sheen has not
    shown yet out of sight when its anchor closes/is hidden" (4 tests).
- **Not fixed, reported:**
  - Alt+Z (a parent's hide) part way through a flight stops the tween (`OnHidden`), and the panel's `OnShow` puts back
    small panels only, so the bag stays where the flight stopped until a click, a close or a screen change. The same gap
    is older than this change for a full panel's opening slide (out of scope: behavior this change does not alter); the
    fix would change that shared path for every full panel.
  - The screen widening during a companion's 0.25 s wait beyond the backpack's edge can show it at the new screen's edge
    for the rest of the wait (`WaitForAnchor` rewrites the offset computed for the old width). It corrects itself when the
    backpack opens (`Enter` from the new `EntranceOffset`) or the wait ends; a window under a quarter second.
- **By design:** the bank waits for the backpack while either of its interactions opens it (interaction-bags.md §3).
- Checked and sound by the review: `finishShowing` exactly once for an entrance, a timed-out wait, a flight taking over
  a slide or an effect, `PlaceAt`, a held bag going home; size switches chained, mid-flight, waiting and held; a theme
  applied while chained; `NextUIPanels:Room` for both layouts and a waiting companion; `setOffset` with dock insets; the
  snap paths (`SortButtonChanged`, scales, Fit Names While Open, Autosize Bags, the screen events); the companions'
  interaction names against `core/hooks.lua`; every theme inheriting Default's `Chain`. #1380: no cause found.
