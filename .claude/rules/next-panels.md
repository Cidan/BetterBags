---
paths:
  - "next/panels.lua"
  - "spec/next/panels_spec.lua"
---
## 12. BetterBags Next's panels, each on its own (`next/panels.lua`, `NextPanels`)

Bags never chain. Asked (2026-11-29, after issue #1380 reported a vendor and the backpack at opposite edges with both tab
rails floating together in the middle of the screen): "i actually want to remove the whole chain bag mechanism. it was
clever at first, but, dumb. remove the ability to chain windows entirely, including full sized windows/docked windows
(this means removing the slide over part as well when docked + clicking the header)", and with it "ditch the 'spike'
that comes out from the side" (the title ribbon). Kept, asked: the title's hover glow. Then (the same day, with a
screenshot): "get rid of the strong sparkles that spin off the titles (but keep the general side panel floaty sparkles)
along with that point glow" (the title row's sparkles, the spark and the join puff, §12c).

### 12a. What `NextPanels` does

- **The list.** `Register(panel, role)` (from `nextPanel:Create`, `opts.role`: `"backpack"` for `next/bag.lua`,
  `"companion"` for the bank, the vendor and the guild bank) sets `panel.role` and lists it. `Panels()` is the backpack
  then its companions; `Companion()` is the open one (shown and not closing), read by `NextUIPanels:Room`.
- **The events**, registered with the first panel in BetterBags Next's event scope: `UI_SCALE_CHANGED` and
  `DISPLAY_SIZE_CHANGED` (`Update(ctx, true)`), `next/ScalesChanged` (`ScalesChanged(ctx, kind)`: that bag's panel
  `ApplyScales`, every panel for no kind, then `Update(ctx, true)`), `next/FitNamesChanged` and `next/AutosizeChanged`
  (`Update(ctx, true)`), `bags/ClampChanged` (`ClampChanged`: every panel `ApplyClamp`; turned on, each open small panel
  `FitSmall` and its corner saved where it is put back).
- **`Update(ctx, snap)`**: with `snap` (the screen or a setting changed), every open full panel goes to its edge at once
  (`panel:PlaceAtEdge()`: the slide stopped, `target` 0, docked, `finishShowing`) and every open small panel is refitted
  (`FitSmall`, unless a grip sizes it); then, always, `NextUIPanels:Update()`. The panels call it as they open, close
  (and again at the slide's end and in `OnHidden`), restyle (`ApplyStyle`) and change their tabs (the rail's resize
  handler), so Blizzard's panel manager follows the open companion.
- A full panel always rests at offset 0 at its own edge: its slides go from and to `HiddenOffset` (`moveIn`, `Hide`), its
  switch of size lands at 0 (`Morph`). A small panel rests at its corner (next-bag-anchor.md §30a).

### 12b. The title

- **A left click does nothing** but take an item held on the cursor where the theme takes it on the title
  (`PickCategory`, next-category-picker.md). A right click runs `OnTitleRightClick` (the backpack and the bank sort).
  Dragging it moves a small panel (`StartMove`).
- **Its tooltip** (`OnEnter`): the bag's `label` (never the title, which can be secret), then `TitleMoveHint()` for a small
  panel ("Locked in place: unlock it with its anchor button." while `Held`, else "Drag to move it."; nil for a full
  panel), then `TitleRightClickHint()`.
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
- **Full Size Bags:** the layouts `apart`/`left`/`right`, `chain:Click`, `Pair`, `Gap`, `Distance`, `RestOffset`,
  `EntranceOffset`, `EntranceDelay`, `WaitsForAnchor`, `ShownAnchorOf`, `Holds`, `ExitOffset`, `AnchorOf`, `Partner`;
  the panel's `FlyTo`, `Hold`, `PlaceAt` (now `PlaceAtEdge`), `BeyondFarEdge`, `Enter`, `WaitForAnchor`, `waiting`,
  `RestOffset`, `outerFeather` (the far edge's feather; `paintFeathers` takes one strength), the 100-level lowering beneath
  an anchor, the "not enough room" error.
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
- **Theme keys:** `Chain` (every theme), `Header.Ribbon`, `Sparkles.Knot`, `Small.Ribbon`, `Small.SnapReach`,
  `Small.SnapRise`, `Small.MinGap`, `Motion.Time` and `Motion.Ease` `Fly`, `Enter`, `Couple`, `Uncouple`, the palette's
  `Bead` and Papercraft's `Twine`, `BeadColor` and `KnotColor` in `SonataNext`'s color keys; `style.Chain`. `outBackSoft`
  stays (four themes' Cascade and Open eases). With the spark: `Header.Spark`, `Sparkles.Ribbon`, `Small.SparkSpread`,
  `Cloud.Join`, `Cloud.Swell`, `Cloud.JoinSwell`, `Motion.Time.Shimmer`, `ShimmerEvery`, `Absorb` (every theme).
- **Settings and saved data:** `nextChain`, `nextSmallChain` (`DB:Get/SetNextChain`, `DB:Get/SetNextSmallChain`), the
  Animation switches Braid (`nextBraid`, `braid`), Title Ribbon (`nextTitleRibbon`, `ribbon`) and Title Shimmer
  (`nextShimmer`, `shimmer`). `DB:Migrate` clears the saved `nextChain`, `nextSmallChain`, `nextAnimation.braid`,
  `nextAnimation.ribbon` and `nextAnimation.shimmer` (do not remove before Q3'27).
- **A companion's `interactions`** (`NextPanelOptions.interactions`), read only by the wait for the backpack.
- **Help:** the "Chaining Bags" article (`next-chain`); its search queries in `spec/help/queries.tsv` point at
  `next-panels`, which says panels never attach (questions "How do I place my bank next to my backpack?", "How do I place
  my backpack right next to my bank or vendor window?"; keywords attach, dock windows, snap bags, overlap; "put" and "next
  to" as keywords cost the search quality floors, `spec/help/quality_spec.lua`, measured). Rebased on #1400 and #1401, removing
  the article (fewer documents, other word statistics) moved "i cant figure out how to filter out crafting mats or unlearned
  collectibles" (round 2) from third to fourth, 0.0016 behind Shopping List, and round 2's top three to 0.8975; Boolean
  Fields (`search-flags`) took the player's words for what it already answers, keywords "unlearned" and "crafting mats":
  0.7275/0.9075, 0.7125/0.90, 0.72/0.8575 for rounds 1 to 3, every floor met.

### 12e. Issue #1380

Not reproduced, not captured. Each tab rail is a child of its own panel's body (`nextTabs:Create(self.body, self.side)`),
so a rail cannot leave its body; what the player saw at the screen's edges was concluded to be something other than the
bodies, from code alone. The only code that placed a full panel away from its edge was the chain, now removed.

### 12f. Coverage

`spec/next/panels_spec.lua` (the list and the roles; the open companion; both at their edges with both open; a companion
sliding in from its own edge at once, before the backpack, and saying it has shown once in place; each sliding out
through its own edge; a left click on a title moving neither bag and raising no error; the tooltip naming the bag and
the right click only; labels, never a secret title; the glow; a screen or UI scale change putting each open bag at its
edge at once), `spec/next/small_spec.lua` ("leaves a bag dropped beside its partner where it was dropped, each moving
alone", "locks only its own bag, never the bag beside it", "neither moves nor resizes while locked ... and says so"),
`spec/next/theme_panel_spec.lua` ("draws no ribbon out of the window, whatever its theme sets"; "draws no title-row
sparkles, spark or join puff, whatever its theme sets", the edge's and the cloud's sparkles still running), `spec/next/bag_spec.lua`
and `spec/next/bank_spec.lua` (the shimmer flaring at the hard edge), `spec/database_spec.lua`,
`spec/database_migration_spec.lua` ("drops the chain layouts and the Braid, Title Ribbon and Title Shimmer switches
saved, and keeps the others"), `spec/core/constants_spec.lua`, `spec/config/settings_effects_spec.lua` ("offers no Braid, Title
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
