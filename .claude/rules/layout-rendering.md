---
paths:
  - "frames/bag.lua"
  - "frames/bagcanvas.lua"
  - "frames/grid.lua"
  - "views/*.lua"
  - "spec/frames/bag_draw_ownership_spec.lua"
  - "spec/frames/bagcanvas_spec.lua"
  - "spec/frames/grid_spec.lua"
  - "spec/views/*_spec.lua"
  - "spec/integration/empty_group_hint_spec.lua"
---
# Layout Rendering and the Bag's Scroll Box

This document defines the architecture, design guidelines, and API contracts for layout rendering, tab containers, and global scrolling components within BetterBags.

## Architectural Guidelines

### 1. Unified Global ScrollBox Architecture (Zero-Reparenting Secure Frame Design)
Historically, each individual Tab View created its own `WowScrollBox` and scrollbar, and rendered special sections (`Recent Items` and `Free Space`) as internal header/footer cells inside that specific view's scrollbox. Because WoW secure item frames are bound to unique physical slot keys and cannot be reparented or dynamically moved between views during active combat without causing fatal "Action blocked" taint errors, we decouple the scrolling and special sections from individual tab views.
- **Rule:** The entire Bag window must contain exactly **one scroll box**: the `Scrollbox` drawable (`render/scrollbox.lua`, one `WowScrollBox` and `MinimalScrollBar`), which is the content of the bag's `Window` (window.md §7).
- **Hierarchy:**
  ```
  Bag Window (window/window.lua; frames/bag.lua BuildWindow)
    └── Content box (the theme's insets, plus the search box and footer rows)
         └── Scrollbox (render/scrollbox.lua)
              └── Scroll child
                   └── Bag canvas (frames/bagcanvas.lua)
                        ├── Header Container (Recent Items section)
                        ├── Tab Container (Active Tab View layout grid)
                        └── Footer Container (Free Space section)
  ```
- **Benefits:** Since `Recent Items` (Header) and `Free Space` (Footer) are attached globally to the scroll child of the Bag frame and never hidden or reparented on tab switches, they scroll seamlessly together with the active tab's items as a single unified canvas. Tab switching simply toggles visibility of the active tab view's layout grid inside the `Tab Container` with zero secure reparenting or combat taint.
- **Claim, Then Sweep (Shared Button Ownership):** Every physical slot has exactly one static item button (`itemFrame.buttonsBySlotkey`), and that button is shared by the global sections and by every tab view. A `bagProto:Draw` pass releases **nothing** up front:
  1. It starts a claim table and begins a pass on the global sections (`BeginGlobalSections`) and on every view in `tabViews` (`view:BeginRender(ctx, claims)`). Beginning sets last pass's sections aside for reuse and clears the views' cell lists; no frame is hidden, unparented or released.
  2. `BindGlobalSections` and the **active** view's `Bind` draw (bind data to buttons and cells; the canvas measures and arranges them afterwards, render-pipeline.md §4b). Every button they draw is recorded as claimed (`GetOrCreateItemButton`, `GetOrCreateGlobalItemButton`), and a category drawn again goes into the same section object (`GetOrCreateSection` / `GetOrCreateGlobalSection` call `section:PrepareForReuse()`, the pool reset minus `Hide`/`ClearAllPoints`/`SetParent(nil)`).
  3. `FinishDrawPass` (start of the render callback, after every renderer) finishes every view (`FinishRender` releases sections not drawn again, and every section of a view that was not rendered), releases stale global sections, and releases each button the previous pass drew (`bag.drawnButtons`) that no renderer claimed. Section releases never release their item cells; buttons are released only by this sweep.
  - **Why:** the old pass wiped every view and global section first, so every displayed button was hidden, unparented and reset, then shown again, on every redraw. Hiding and showing an item button runs Blizzard Lua on both the interaction button and its decoration (`ContainerFrameItemButtonMixin:OnHide`, `EnchantingItemButtonAnimMixin:OnShow`/`OnHide` (un)registering events, `ItemButtonMixin:PostOnShow`/`PostOnHide` (un)registering `ItemContextChanged` and re-running `UpdateItemContextMatching`). A profiled redraw on WoW: Forever spent ~5.4 ms of 13 ms releasing 31 buttons and sections. A button drawn again is now never hidden or unparented, and sections stay shown, so their children do not get OnHide/OnShow either.
  - **The invariant this keeps:** no renderer can release a button another renderer drew in the same pass (the bug the old release-first rule fixed: Free Space / Recent Items buttons vanishing when an item moved into or out of their slot), because buttons are only released after every renderer has run and only if unclaimed.
  - **Only the active tab renders.** Background rendering of the other tabs of the current layout was added (#989) when views were updated incrementally, so hidden tabs would not miss changes. Views now rebuild from scratch, and every tab switch (`SwitchToGroup`, bank `SwitchToBlizzardTab`) calls `bag:Draw`.
  - **Teardown is still a full release:** `bag:Wipe` (bank close) releases the global sections, wipes **every** view in `tabViews`, and releases every button in `drawnButtons` and in an unfinished pass's `claims`; `DeleteTabView` wipes the deleted views. `view:Wipe` also releases the cells of sections a failed pass set aside, before returning those sections to the shared pool (a section must never go back to the pool with shown buttons inside it: the next `SectionFrame:Create`, possibly for the other bag, would hand them out). `item:Wipe` is a no-op on a button not drawn since its last release, so a teardown followed by a sweep cannot release a button twice (a virtual button would otherwise enter its pool twice).
  - **Failure recovery:** if a pass errors before its sweep, the next `Draw` adds the failed pass's claims to `drawnButtons` and finishes any view or global pass left open before beginning.
  - **Visibility belongs to the draw pass.** A button that is not drawn is hidden and unparented: that is how one is created (item-drawing.md §7, "Hidden until drawn") and how a release leaves it. A draw shows it, layout parents it inside its section's grid, and the bag window's visibility then decides whether it is visible. Nothing else shows an item button.
  - `frames/grid.lua` `layoutSingleColumn` only calls `SetParent` when the cell is not already parented to the grid. Coverage: `spec/frames/bag_draw_ownership_spec.lua` ("claim, then sweep"), `spec/views/views_spec.lua` ("Views render passes"), `spec/views/persistent_tabs_spec.lua`, `spec/frames/grid_spec.lua`.
- **Recent Items order and gaps come from `slotInfo.sortedItems`, never from a `pairs()` scan.** The global `Recent Items` header section is the only section rendered outside the tab views (`ItemBelongsToTab` returns `false` for `Recent Items` and `Free Space`), so it does not receive `tabData.items`. It must still honor the **ordered, gap-carrying** layout the data pipeline committed in `slotInfo.sortedItems` (produced by `items:BuildOrderedItems`, § data-loader 13): `BindGlobalSections` iterates `slotInfo.sortedItems` in order, keeps entries whose `itemInfo.category == "Recent Items"` (including `isItemGap` clones, whose category is preserved by `CloneAsGap`), and renders gap entries as frameless `{ isGap = true, width = 37, height = 37 }` cells exactly like the tab views. **Failure mode (fixed):** the section previously iterated the unordered visible-item map (`slotInfo:GetVisibleItems()`, a hash) via `pairs()`, so Recent Items rendered in an arbitrary hash-iteration order that re-shuffled on every sweep, and because gaps live only in `sortedItems` (never in the visible map) a consumed item collapsed its slot instead of leaving a persistent gap — even with "Preserve Empty Slots as Gaps" on. Coverage: `spec/frames/bag_draw_ownership_spec.lua` ("renders Recent Items in slotInfo.sortedItems order…" and "preserves a consumed Recent Items slot as an in-place gap…").

### 2. Dumb, Pure-Grid Tab Views
- **Rule:** Individual tab views (like `SECTION_GRID` and `SECTION_ALL_BAGS`) must act as purely static layout grids with zero scrolling behavior.
- **Grid Creation:** Views must initialize their grids with `grid:Create(parent, false)`, which disables standard scrollbox wrapping and outputs a raw, lightweight layout Frame.
- **Parent Anchoring:** Views must anchor themselves exclusively to `bag.tabContainer` using `view.content:GetContainer():SetAllPoints(parent)`.
- **Dumb Rendering:** Views do not calculate or render `Recent Items` or `Free Space` categories, and they omit the `header` and `footer` parameters in their `content:Draw()` calls. They strictly render categories belonging directly to their tab index.

### 3. Sizing Through the Render Pipeline
- **Rule:** No view and no bag code computes the bag window's size. A draw binds data, then the bag's window renders its tree (`render:RenderNow`, render-pipeline.md), and each drawable sizes itself from what its children returned: the canvas from the sections, the scroll box from the canvas, the window from the scroll box plus the theme's insets.
- **Draw Flow (`bagProto:Draw`):**
  - `BindGlobalSections(ctx, slotInfo)` puts the global `Recent Items` and `Free Space` data into their sections (it draws `Free Space` only when the current tab's data carries `freeSpace` not marked `hidden` (the bag's Show Free Space off, issue #1393), data-loader.md §8, and never makes up free-space data of its own; a Free Space section from the previous pass is then released by `FinishGlobalSections`, and its buttons by the pass's sweep), and the canvas measures them with each layout it tries (`MeasureGlobalSections`) and arranges the chosen one (`ArrangeGlobalSections`, which returns `headerW`, `headerH`, `footerW`, `footerH` and sizes the header and footer containers). Coverage: `spec/frames/bag_draw_ownership_spec.lua` ("Free Space only when the data carries it", with "draws no Free Space section for hidden Free Space").
  - `view:Bind(ctx, self, slotInfo)` binds the active tab's data; then `FinishDrawPass` sweeps the buttons nobody claimed.
  - `ApplySizeSettings` gives the window the view's scale and opacity, and its size mode when that or the view changed (window.md §7).
  - `render:RenderNow(self.window, { ctx = ctx })` lays everything out in this frame: the canvas (`frames/bagcanvas.lua`) plans a layout (`MeasureGlobalSections` and `view:Measure` at an items per row, render-pipeline.md §4b), arranges it (`ArrangeGlobalSections`, `view:Arrange`) and stacks the three containers, each hung from the header's top at the plan's offset (an empty container is 1 pixel tall but never pushes the next one down); the containers are hung first, then the global sections and the view are arranged, and every placement goes through Motion, so what changed place travels there (render-pipeline.md §4c) (total width the widest of them, height their sum), centered together in the canvas width (window.md §3b); the scroll box keeps the bar's room on both sides, sizes its child, caps its own height at the window's `MaxHeight` (90% of the screen in the window's scale), and its bar exists only when the content is taller and shows only while used; the window adds the theme's insets and its parts' rows, never going below its minimums (260 x 100 of content, the tabs' width, the slots panel's width).
  - A window the player sized (size mode `"window"`) instead hands the content its inner box, and the canvas takes the densest layout no wider than it (render-pipeline.md §4b): every items per row from the one past which nothing changes down to one, the same candidates for any width, so the layout at the snapped width (`FitWidth`, the layout's own width) is the same layout. Content-sized and player-sized bags pack rows of sections the same way (`41 * N + 16`). Coverage: `spec/frames/bagcanvas_spec.lua`.
- **A shown bag is drawn once.** `bagProto:Draw` on a hidden bag only defers (`drawPendingOnShow`), and `bagProto:Show(ctx, slotInfo)` draws the deferred draw (with the caller's `slotInfo` when given) and returns whether it drew. The bank's `items/RefreshBank/Done` handler (`core/init.lua`) draws only when showing did not: a captured bank open drew the whole bank twice in one frame (the second pass skipped every button but still cost 19 ms). Coverage: `spec/core/init_spec.lua` ("bank refresh draw"), `spec/frames/bag_draw_ownership_spec.lua` ("showing a bag (Show)").
- **Tab-Swap Sizing:** switching groups or tabs draws again through the same flow, so the window takes the new tab's size at once with nothing cached.

### 4. Absolute Position Grid and Mathematical Gap Handling
To support visual gaps and spacers without polluting the UI with thousands of invisible frame regions or heavy unused `ItemButton` objects, the Grid layout engine uses a mathematically calculated absolute-position layout system.
- **Rule:** The `Grid` module does not chain cells relative to previous cell frames. Instead, `layoutSingleColumn` computes the precise `(currentX, currentY)` coordinates for each cell relative to its parent container frame (`self.inner`) using pure mathematical offsets.
- **Whole-pixel measurement:** the grid reads every cell's size through `cellSize` (`frames/grid.lua`), rounded to whole pixels, in `calculateColumns` and `layoutSingleColumn`. A frame reports its size back with float noise (scale conversions; seen at a bag scale of 0.65), and the grid's decisions are comparisons against limits that cells often hit exactly: at 6 items per row, two 3-item sections (131 + 131) exactly fill a 262-wide row. A size a hair over its whole value wrapped the second section, the extra row moved a section to the other column, and the moved frames measured differently again, so the layout flipped between two states on every redraw (a render recording, render-recorder.md: a bank whose grip was clicked repeatedly at the same size, scroll child 2200 / 2170 alternating). Cells are 37-pixel buttons and sections built from them; a section as wide as its title's text moves by less than half a pixel. Coverage: `spec/frames/grid_spec.lua` ("Grid layout under measurement noise": the exact case, and 1000 random layouts with and without sub-pixel noise that must match).
- **Gap Objects:** A gap or spacer is represented as a lightweight, stateless cell table with `isGap = true` (e.g. `{ isGap = true, width = 37, height = 37 }`), bypassing frame creation completely.
- **Data Layer Contract:** The data layer specifies spacer locations in `tabData.items` by setting `isItemGap = true`. Such items are omitted from item count metrics (`tabData.totalItems`).
- **View Layer Contract:** In both `GridView` and `BagView` rendering pipelines, if an item is a gap (`item.isItemGap == true`), we do not request or draw an `ItemButton`. Instead, we add a mathematical gap cell to the corresponding section via `section:AddCell(slotkey, { isGap = true, width = 37, height = 37 })`.
- **Linter & Test Verification:** All calculations must remain free of warnings under `luacheck` and fully covered by layout-specific and edge-case unit tests.

### 5. The Empty Group's Hint Is the View's Content
The classic backpack's grid view for a group with no category (`tabID > 1`, no categories in its tab) shows a hint instead
of sections: "Drag a section header to this tab at the bottom of the window to add a section to this group!"
(`views/gridview.lua`, `view.emptyGroupFrame` filling the tab container, its text `view.emptyGroupHint` centered on it).
- **Reported (#1216, v0.8.12):** "clipped on its left, so only the end of each line shows". **Measured** on the whole addon
  on a resolved screen (`spec/integration/empty_group_hint_spec.lua` before the fix): in a bag sized to its content, 94 of
  the hint's 220 units were past the scroll box's left edge (46 with a Free Space section 100 wide), and in every size
  mode its top half was above the scroll box's top. **The cause:** the empty view measured as an empty grid (4 x 0), so
  the canvas made the tab container 1 unit tall and only as wide as the rest of the content. A bag sized to its content
  hands its canvas no width (window.md §7), so the canvas is only as wide as its content and hangs 14 units in from the
  scroll box's left (the bar's room, window.md §3b), while the window is held at its minimum: the hint, centered on that
  strip, went past the scroll box's left and top, which clip (`WowScrollBox` inherits `ScrollBoxBaseTemplate`,
  `clipChildren="true"`), and its bottom half lay over Free Space, hung right below the view.
- **Rule:** while the hint shows, the view measures at least the room the hint takes (`views.viewProto:Measure`, through
  `view.EmptyGroupSizeHandler`, set by `views/gridview.lua` as `WipeHandler` is): `HINT_WIDTH + 2 * HINT_MARGIN` across
  (220 + 40 = 260) and the text's height plus `2 * HINT_MARGIN`, read on every measure (`GetStringHeight` on a font string
  with a set width and no set height, as `frames/groupdialog.lua` and `frames/question.lua` size theirs), so a theme's font
  is followed. The canvas then gives the view that room like any section: the tab container is as tall as the hint, Free
  Space hangs below it, Recent Items above it, and the hint is centered in the canvas. `measured.content` stays the
  grid's own measure. Views with no hint (the bank's, `views/bagview.lua`) have neither field.
- **Why 260 across:** it is the bag's narrowest content (`MIN_CONTENT_WIDTH`, `frames/bag.lua`), so in a bag sized to its
  content at its minimum the canvas is exactly the room inside the scroll bar's gutters and the hint is in the middle.
  A player-sized window is never narrower (its minimum is the same 260 plus the gutters, sizes rounded to 0.01 unit,
  `withoutFloatError`), so the hint never makes a layout wider than the width it is planned for. The two numbers are kept
  apart; the integration spec fails if they drift.
- **Not before the first read:** the hint shows only for data that was read (`slotInfo.tabs ~= nil`), the same test the
  bag uses for Loading... (`bagProto:Draw`, `self.loading`). Loading... is centered on the scroll box, where the hint now is;
  found by the change's bug review, which opened the backpack on an empty group before its first read and saw the two
  drawn over each other.
- **Left as it is (approved design, reported to the user):** a tab bar wider than 260 (3 groups or more) or the bag slots
  panel makes a window sized to its content wider than its narrowest. The canvas still has no width there and hangs at
  the scroll box's left, as all content narrower than such a window does (out of this change's scope), so the hint sits
  left of the middle (25 units with 3 groups, 70 with 4, measured in the mock): whole, never clipped. Centering narrow
  content in a window sized to its content would move every nearly empty bag's content, and was not taken.
- **Not measured in game:** the client's line breaks and font heights differ from the mock's (6 units a character), so the
  hint's height in game is the client's `GetStringHeight`, not the mock's.
- Coverage: `spec/integration/empty_group_hint_spec.lua` (whole, in the middle, above Free Space: sized to its content, a
  400 x 300 window, a window as small as it goes; whole beside a wide tab bar; not under Loading... before the first read;
  no room taken in the default group), `spec/views/gridview_spec.lua` ("an empty group's hint"),
  `spec/views/persistent_tabs_spec.lua` (shown on tab 2 only). Seven mutations of the guards, all caught.

