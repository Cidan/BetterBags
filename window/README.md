# Window

Every BetterBags window (bags, forms, dialogs, slots panels, changelog, search overlay, and debug window) is built on `Window` (`window/window.lua`). The module creates and manages the frame, registers Sonata window chrome, insets the content container, coordinates layout through the render pipeline, and implements dragging, resizing, screen clamping, showing, and hiding.

## Window creation

`window:Create(opts)` returns a `BetterBagsWindow` (prototype `WindowFrame`, extending `Drawable`). The frame inherits `BackdropTemplate`, starts hidden and mouse-enabled, and registers with Sonata. `Window` installs `OnDragStart`, `OnDragStop`, `OnSizeChanged`, `OnShow`, and `OnHide` through `addon.SetScript` and `addon.HookScript`; callers use the options table or hook scripts rather than overwriting those handlers.

| Option | Behavior |
|---|---|
| `Kind` | Required Sonata window kind: `Bag`, `Panel`, `Flat`, `Dialog`, `Slots`, or `Search` |
| `Name` | Global frame name; required when `Escape` is `true` |
| `Title`, `Parent`, `Strata`, `Level`, `Toplevel` | Frame metadata and layering (`Parent` defaults to `UIParent`) |
| `Movable`, `CanMove`, `OnMoveStart`, `OnMoved` | Drag behavior; `Movable = false` disables dragging |
| `Position`, `Points` | `LibWindow-1.1` position table, or fallback anchor points (defaults to `CENTER`) |
| `Escape` | Adds `Name` to `UISpecialFrames` for Escape closing |
| `Opacity`, `Scale` | Callbacks for background opacity (`0` to `100`, default `100`) and frame scale |
| `SizeMode`, `Size`, `Resizable`, `OnResized`, `SnapToContent` | Layout mode (`"content"` default or `"window"`), saved dimensions, grip toggle, and snap-on-release |
| `MinWidth`, `MinHeight`, `MinContentWidth`, `MinContentHeight` | Frame and content-box minimums (number, callback, or `false`) |
| `Fade`, `Clamp` | `Fade` returning `false` disables animations; `Clamp` returning `false` disables screen clamping |
| `Reach` | Portion of the window, in `UIParent` units, that remains on the screen on each axis after a drop, a grip release, an open, or a screen change while `Clamp` returns `false` (bags pass `const.BAG_REACH`, 32); no strip is applied when unset |
| `OnClose`, `CloseClicks` | Close button handler (defaults to `Hide`) and click list (defaults to `{ "LeftButtonUp" }`) |
| `OnRendered`, `OnDecorated`, `OnShow`, `OnHide`, `Content` | Render, theme, visibility hooks, and initial content drawable |

## Content and layout

`SetContent(content)` detaches and hides any previous content drawable, parents the new drawable inside `w.content`, updates the render plan (`PRE`, `DEP` on content, `SELF`), and invalidates the window. `w.content` is inset from `w.frame` by the theme's decoration insets plus any space reserved by `SetExtraInsets`. `OnDecorated` re-anchors `w.content`, rebuilds animations, invokes `opts.OnDecorated`, updates size mode, and invalidates.

`PreRender` and `Render` run one of two size modes (`GetSizeMode`):

- **Content mode (default)**: `PreRender` passes `MaxHeight` equal to 90% of scaled screen height minus vertical insets. `Render` sets the frame size to the content's `Width` and `Height` plus insets, floored at `minimumSize()`.
- **Window mode**: `PreRender` passes inner box `Width` and `Height` rounded to hundredths (`SIZE_PRECISION = 100`) to avoid client float-error layout shifts; `Render` leaves the frame size unchanged. `OnSizeChanged` invalidates the window in this mode.

`ShouldRender()` returns `self.frame:IsShown()`, leaving invalidated hidden windows `renderPending` until `Show` renders them via `render:RenderNow`.

## Moving and saved positions

When `opts.Movable ~= false`, `WatchDrag` enables left-button dragging and executes `KeepOnScreen`, `SavePosition`, and `opts.OnMoved` on drop. `SavePosition` saves `LibWindow-1.1` coordinates and records `Position.offScreen = not self:IsOnScreen() or nil`, where `IsOnScreen` checks all four frame edges against `screenSize()` within 0.5 units. `RestorePosition` restores the `LibWindow-1.1` position and reapplies `opts.Scale`.

For content-sized bags, `Fit(left, bottom)` clamps growth back onto the screen when `Position.offScreen` is unset, and returns `Reach(left, bottom)` when `Position.offScreen` is set. `Follow(left, bottom, width, height)` translates stored coordinates from a prior `UIParent` size (`width` by `height`) onto the current screen along the edges of `Position.point` (`RIGHT` with the right edge, `TOP` with the top edge, centered axes by half the delta, `"CENTER"` when `x` or `y` is nil, `"BOTTOMLEFT"` when `point` is nil), scaled into the frame's units. `Reach(left, bottom, w, h)` returns the bottom-left coordinates shifted the minimum distance required so that `opts.Reach` `UIParent` units of the window (converted into the frame's units at its scale, or the entire window on an axis where the window is smaller) remain on the screen on each axis, using the specified size `w` by `h` or the frame's current size; when `opts.Reach` is unset, `Reach` returns the coordinates unchanged. While the window is unclamped, `reachDrop` applies `Reach` on a drop (in `OnDragStop`) and on a grip release (in `finishResize`) before calling `SavePosition`. `KeepReachable()` targets a window placed by its saved position alone (a bag sized by the player, invoked by the bag after each render): it returns `"clamped"`, `"anchored"` (when no saved position exists or the frame is anchored to another frame), or `"busy"` (while moving, sizing, or snapping). Otherwise it calls `RestorePosition` first when the screen size differs from the size at its previous call, then moves the window with `Reach` without saving; it returns `"reached"` when `Reach` moved the window, `"restored"` when only `RestorePosition` ran, and `"kept"` when neither changed it. Its first call records the screen size without calling `RestorePosition`.

## Screen clamping

`Clamped()` returns `true` unless `opts.Clamp` returns `false` (used by bags and slots panels to read **Clamp Bags to Screen**). `KeepOnScreen` resets clamp insets to zero and toggles `SetClampedToScreen` according to `Clamped()`. `FitToScreen` caps resize bounds in `"window"` mode at `screenSize()` and shrinks frames larger than the screen. Both methods return immediately while `self.sizing` is `true`.

`window:Init()` registers `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED` to call `FitToScreen`, `KeepOnScreen`, and `Invalidate` on every tracked window. It also listens for `bags/ClampChanged` to reapply `KeepOnScreen` and call `SavePosition` on any shown window with a `Clamp` option that is now clamped.

## Resizing

In `"window"` mode, `UpdateSizeMode` sets resize bounds, applies `opts.Size` clamped to those bounds, and shows the resize grip when `opts.Resizable ~= false`. `styleResizeGrip` styles the grip from the theme's `Resize` table or `DEFAULT_GRIP` (Blizzard's chat grabber shown on hover), layered two levels above the overlay. Left-button press clears any running snap, sets `self.sizing = true`, and calls `StartSizing("BOTTOMRIGHT", true)` (`alwaysStartFromMouse`).

Upon grip release, if `opts.SnapToContent` returns `true` and content `FitWidth` or `FitHeight` is at least 0.5 units smaller than the frame, `startSnap` pins `TOPLEFT` to `UIParent` and starts a 0.35-second `Motion` bounce toward the snapped size. When the window is unclamped and `Reach` is set, if a `TOPLEFT` pin would leave less than the `Reach` strip of the snapped size on the screen (because the window extends past the left edge or top edge), `startSnap` pins the on-screen edge instead (`TOPRIGHT`, `BOTTOMLEFT`, or `BOTTOMRIGHT`) at the coordinates that `Reach` computes for the snapped size; during that bounce, the off-screen edge moves while the on-screen portion of the window remains stationary. `FinishSnap` ends the animation upon completion, hide, move, or a subsequent resize. `finishResize` calls `reachDrop` before `KeepOnScreen`, `SavePosition`, `opts.OnResized`, and `Invalidate`.

## Showing and hiding

`buildAnimations` caches one pair of `AnimationGroup` objects (`Show` and `Hide`) per Sonata theme from `Animations` (`Alpha`, `Translation`, `Scale`), finishing active animations when the theme changes. `fades()` is `true` unless `opts.Fade` returns `false`. `Show(ctx, callback)` stops any hide animation, renders pending or dirty content first, plays the show animation when fading is active, runs `callback` once shown, and returns whether it rendered. `Hide(ctx, callback)` finishes any snap, stops any show animation without running its callbacks, and fades out or hides immediately. `Toggle(ctx)` alternates based on `IsShown()` and `IsClosing()`. `opts.OnShow` and `opts.OnHide` hook the frame directly so they run when `Escape` closes the frame.

## Diagnostics

While `perf.active` is true, move and resize steps call `Geometry(step)`, returning formatted anchors, frame rectangle, effective scale, clamp state, and cursor coordinates for the profiler's call trace. When `RenderRecorder` is active, resize and move steps record `WindowStep`, and `Render` records `WindowRendered`.

The complete rules are documented in `.claude/rules/window.md`.
