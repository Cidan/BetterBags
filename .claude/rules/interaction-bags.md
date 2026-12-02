---
paths:
  - "core/hooks.lua"
  - "core/database.lua"
  - "core/init.lua"
  - "core/constants.lua"
  - "config/catalog.lua"
  - "next/settings/content.lua"
  - "next/panels.lua"
  - "spec/core/interaction_bags_spec.lua"
  - "spec/core/interaction_refresh_spec.lua"
  - "spec/config/catalog_spec.lua"
  - "spec/next/settings/content_spec.lua"
  - "spec/next/panels_spec.lua"
  - "spec/core/init_spec.lua"
  - "spec/core/constants_spec.lua"
  - "spec/database_spec.lua"
  - "spec/integration/character_panel_spec.lua"
  - "integrations/gw2ui.lua"
  - "spec/integrations/gw2ui_spec.lua"
  - "spec/helpers/gw2ui.lua"
---
# What the Backpack Does at an Interaction

Each interaction BetterBags follows opens the backpack with its window and closes it again with it.
The player picks, for each one, whether it does: General > Interactions in the settings window.
Blizzard's Character panel has the same three choices, left alone by default (§6).

Asked: #471 ("a toggle added to turn off bags closing when leaving an NPC (shop/bank/AH, etc.)") and
#755, closed as its duplicate ("No auto open and No auto close on certain interactions": open at a
vendor, the auction house and the bank but not at a trade; close after the auction house and the bank
but not after a trade or a vendor). Decided with the player (2026-11-14): one dropdown per interaction
with three choices, and "we keep current behavior as the default".

## 1. The choices

| Choice | Saved | The window opens | The window closes |
|---|---|---|---|
| Open and Close (default) | `"openClose"` | the backpack opens | the backpack closes, whoever opened it |
| Open Only | `"open"` | the backpack opens | the backpack stays as it is |
| Leave Alone | `"none"` | the backpack stays as it is | the backpack stays as it is |

Open and Close is what the backpack always did: it closes after the window even when the player had
opened it before. Blizzard's own bags close only the bags the window opened (`OpenAllBags(frame)`
records the frame only when no bag was open, `CloseAllBags(frame)` does nothing for another frame;
`Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua`); that rule was offered as the default and turned
down, and is not one of the choices.

**One window handing over to the next in the same frame** (walking from a mailbox to a vendor): the
closing window's choice closes the backpack, and only a next window that opens it keeps it open, in
either order of the two events (`addon.OnUpdate` lets a pending open win over a pending close). So an
Open and Close window handing over to a Leave Alone one closes the backpack, as it would a frame apart;
before the setting every next window opened it, so it always stayed open. Found by the bug review;
kept on purpose, since the result then does not depend on when the client sends the two events.

Escape is not an interaction closing: `addon:CloseSpecialWindows` (Escape, the panel manager closing
everything) still closes the backpack whatever the choice, as Blizzard's `CloseAllWindows` closes the
bags with every other window.

## 2. Where it lives

- **Saved:** `profile.interactionBags`, one value per interaction by its name in
  `Enum.PlayerInteractionType` (`TradePartner`, `Banker`, `AccountBanker`, `Merchant`, `MailInfo`,
  `Auctioneer`, `GuildBanker`, `VoidStorageBanker`, `ScrappingMachine`, `ItemUpgrade`), every one
  `"openClose"` in `const.DATABASE_DEFAULTS`. Names, not the enum's numbers: the numbers are the
  client's. Beside them, `CharacterFrame` (Blizzard's Character panel, §6), `"none"` by default.
- **Read and written:** `DB:GetInteractionBags(name)` and `DB:SetInteractionBags(name, value)`
  (`core/database.lua`). Both raise on a name the defaults do not have; the setter raises on any value
  but the three.
- **The interactions followed:** `interactionEvents` (`core/hooks.lua`) maps each interaction type to
  its name. The Warband banker is followed only where the client has a Warband bank (`addon.hasWarbank`).
- **The character banker** (#1375): `Enum.PlayerInteractionType.CharacterBanker` (67) maps to `"Banker"`, so it
  follows the Bank choice; it has no setting or saved value of its own. A banker that opens the bank with no gossip
  first sends it instead of `Banker` (8): on WoW: Forever, the Ironforge, Darnassus, Ratchet and Thunder Bluff
  bankers (reports on the issue, a player's event log `PLAYER_INTERACTION_MANAGER_FRAME_SHOW 67`, and the user's own
  test), while Stormwind's, Orgrimmar's and Valanaar's, which show a gossip first, opened the backpack before the fix.
  It sets `atInteracting`, never `atWarbank`.
  Blizzard's bank frame opens for `Banker`, `CharacterBanker` and `AccountBanker` on every client
  (live `Mainline/BankFrame.lua`, forever `Mainline/BankFrameTemplates.lua`, the Classic clients'
  `Shared/PlayerInteractionFrameManager.lua`), so the map has no client gate. Before the fix those banks opened the
  bank window (it opens on `BANKFRAME_OPENED`, `data/refresh.lua`) and left the backpack, `atInteracting` and its
  recalculation alone. Which type a gossip banker sends was not captured; the player's log shows a direct banker sends
  only 67. Not built for (found by the bug review, not seen in a client): a client that sent both types for one visit.
  One after the other, the second show and hide set the same flags again and send one more recalculation each.
  Interleaved (show 8, show 67, hide 67, hide 8), the first hide closes the backpack and clears `atInteracting` while
  the other type's window still counts as open, and the second hide hides the closed backpack again.
- **Applied:** `addon.OpenInteractionWindow` (`PLAYER_INTERACTION_MANAGER_FRAME_SHOW`) and
  `addon.CloseInteractionWindow` (`_HIDE`) read the interaction's choice each time, so a choice changed
  during a visit applies as that window closes. `addon:OnEnable` (`core/init.lua`) registers each event with a
  function that looks the handler up by name as it runs, so the wrappers a capture puts on the root addon are reached
  and the call trace records what each did (perf-profiler.md §2). Each returns what it did and then the name whose
  choice it read: the show `"opened"`, `"unchanged"` (Leave Alone) or `"game menu"`; the hide `"closed"`,
  `"unchanged"` (Open Only, Leave Alone) or `"character panel"` (§6); either returns `"not followed"` alone for a type
  not in `interactionEvents`. The dispatcher's `[event]` entry records the type the client sent (`core/events.lua`).
  - Opening, unless Leave Alone: `backpackShouldOpen` and `bags/OpenClose` a frame later, as before;
    `addon.OnUpdate` shows the backpack and recalculates it for the window.
  - Opening, Leave Alone: the same recalculation (`bags/Rederive`, `interactionRecalculation`) is sent
    at once, in the event, since `OnUpdate` does not run: an already open backpack dims what the window
    cannot take, and the bank unmerges at a shop. A backpack the player opens during the visit is
    recalculated again as it opens (`OnUpdate` while `atInteracting`).
  - Closing: the recalculation is sent for every choice (it clears the grey-out, the junk coin,
    item-drawing.md, and stack unmerging from a backpack that stays open), then only Open and Close
    sets `backpackShouldClose` and sends `bags/OpenClose` later.
  - `atInteracting`, `atWarbank` and `atAuctionHouse` are set and cleared for every choice.
- **The setting:** eleven dropdowns in the settings catalog (`interactionOption`, `config/catalog.lua`:
  `interactionTrade`, `interactionBank`, `interactionWarbank`, `interactionVendor`, `interactionMail`,
  `interactionAuctionHouse`, `interactionGuildBank`, `interactionVoidStorage`, `interactionScrapper`,
  `interactionItemUpgrade`, and `interactionCharacter`, §6), items Open and Close, Open Only, Leave Alone. Choosing sends nothing: the
  hooks read it at the next window.
- **Shown:** the General page's Interactions section (`next/settings/content.lua`, next-settings.md §4),
  for both designs, a row only for an interaction the client has: the Warband bank where
  `addon.hasWarbank`; the guild bank where `addon.hasGuildBank`; Void Storage on Cataclysm and Mists
  Classic (warcraft.wiki.gg: added in patch 4.3.0, removed from retail in 11.2.0; no Void Storage UI in
  retail's source); the Scrapper on retail (added in 8.0.1); Item Upgrade on retail and Mists Classic
  (`Blizzard_ItemUpgradeUI` loads on the mainline and mists game types). WoW: Forever runs retail's
  code (`addon.isRetail`) in Vanilla's world (camelot-forever.md), so it shows none of the Warband bank,
  the Scrapper, Item Upgrade and Void Storage. Character Panel is shown on every client, last.

## 3. BetterBags Next's companions

A full size companion chained to the backpack (layout "right") that opens while the backpack is closed waits out of sight
for the backpack, which its interaction opens a frame later (next-panels.md §12h). A companion whose interactions all leave
the backpack alone opens at once from its own edge instead of waiting `style.Chain.AnchorWait` for a backpack that is not
coming (`NextPanels:WaitsForAnchor`, `opensBackpack`). Each companion names its interactions
(`NextPanelOptions.interactions`): the vendor `Merchant`, the guild bank `GuildBanker`, the bank `Banker` and, where the
client has a Warband bank, `AccountBanker`. Removed with the chain on 2026-11-29 (next-panels.md §12), restored with the
full size chain on 2026-12-01 (#1417). Small bags never chain, so a small companion never waits.

- **Left as it is:** the bank waits while either of its interactions opens the backpack, since which banker opened it is
  not asked. With Bank and Warband Bank set differently, the bank chained right waits up to 0.25 s at the banker left
  alone, then comes in from its own edge, as it always did when the backpack did not open.
- A backpack that stays open after its companion closes goes home once the companion has gone (next-panels.md §12h:
  `NextPanels:Holds`, then the slide-out's update).

## 4. Measured and inferred

Nothing here was captured in game. The refresh work at an interaction is the same in kind as before
(one recalculation as it opens, one as it closes); for Leave Alone the opening one is sent a frame
earlier, in the event. That a recalculation sent in the hide event clears the junk coin of a backpack
left open is item-drawing.md's (Phase 6 runs after the sweep's yield, from the code, not yet seen in a
capture).

Not built for (the bug review, unreproduced): the closing recalculation's grey-out reads `addon.atBank`,
which only `BANKFRAME_CLOSED` clears (`data/refresh.lua`), not the banker interaction's hide. A backpack
left open after the bank would keep the Warband's grey-out only if `BANKFRAME_CLOSED` came more than a
frame after the hide; no capture has shown that order.

## 5. Coverage

`spec/core/interaction_bags_spec.lua` (every interaction opening and closing by default, one the player
opened first included; Open Only; Leave Alone with the backpack open and closed, its recalculations, the
Auction House flag, a backpack opened during the visit; each interaction's own choice for all ten; a
choice changed during a visit; one window handing over to the next in the same frame, in both orders;
an interaction not followed), `spec/core/interaction_refresh_spec.lua` (the recalculations),
`spec/database_spec.lua` ("GetInteractionBags / SetInteractionBags"), `spec/core/constants_spec.lua`
(the default), `spec/config/catalog_spec.lua` (the ten dropdowns), `spec/next/settings/content_spec.lua`
(the section, and the rows each client shows), `spec/next/panels_spec.lua` (a companion slides in at
once, before the backpack opens). Mutation-tested: 15 mutations
of the hooks, the chain, the bank's interactions, the rows' clients, the choices, the database check and
the default, all caught; the 15th (the bank reading only its Warband banker) survived the first specs and
led to the banker case of the bank's wait.

The Character panel (§6): `spec/core/interaction_bags_spec.lua` ("the Character panel": each choice, a choice changed
while it is open, a vendor the player is at, its parent's hide and show, and each overlap with an interaction window,
the next window's show before the last one's hide among them), `spec/core/init_spec.lua` (the hooks, looked up by
name), `spec/integration/character_panel_spec.lua` (both designs on the whole addon: the default, Open and Close, a
parent's hide), and `spec/integration/help_coverage_spec.lua` (its help). Added after the bug review: a backpack already
open at a vendor asked nothing, an interaction's hide in the same frame, the panel counted as open under Leave Alone,
and an interaction behind the game menu counted as none. The review's mutation run of `core/hooks.lua` and
`core/init.lua` (15 mutations) found these last two uncaught; two more were equivalent (the parent flag cleared at the
panel's own hide or at the parent's show: each covers for the other). The second review, of the already-open check
alone, found its `IsClosing` clause uncaught by the whole suite: a backpack sliding out as the panel opens is now held
in both specs (unit, and the whole addon in both designs), each failing without the clause.

## 6. Blizzard's Character panel

Asked: #1378 (the bags opening and closing with the Character panel, as Baganator's "Open with Character Panel" does,
for a player on a gamepad changing gear). The reporter's fork PR (SSyl/BetterBags#2) was not taken: the user had it
built here (2026-11-29), with the overlap rule below.

- **Saved:** `interactionBags.CharacterFrame`, the same three choices, read and written through `DB:GetInteractionBags`
  and `DB:SetInteractionBags`. `"none"` by default: before the setting the panel did nothing to the backpack. The name is
  the frame's, not one of `Enum.PlayerInteractionType`: the panel is no interaction (no
  `PLAYER_INTERACTION_MANAGER_FRAME_SHOW`).
- **The setting:** `interactionCharacter` (Character Panel), last in General > Interactions, on every client.
- **Followed:** `addon.HookScript(CharacterFrame, "OnShow" / "OnHide")` in `addon:OnEnable` (`core/init.lua`), with no
  guard: every client makes `CharacterFrame` at startup (live `Blizzard_UIPanels_Game_Mainline.toc`,
  `Mainline/CharacterFrame.xml`; forever `Camelot/CharacterFrame.xml`; the Classic clients' `Blizzard_CharacterFrame`,
  not load on demand; each `parent="UIParent" hidden="true"`). Each hook calls `addon.CharacterPanelShown` and
  `addon.CharacterPanelHidden` by name as it runs, so the wrappers a capture puts on the root addon are reached and the
  call trace records their returns (perf-profiler.md §2: a function reference registered before a capture is not
  measured).
  - Every tab: switching tabs (`CharacterFrame:ShowSubFrame`, from `ToggleCharacter`) shows and hides the sub frames,
    not `CharacterFrame`, so it opens and closes nothing.
  - Not `ToggleCharacter`, which Baganator hooks: the panel also closes by its close button
    (`UIPanelCloseButton_OnClick`), Escape and the panel manager (`HideUIPanel`), none of which goes through it.
- **Applied:** `CharacterPanelShown`, unless Leave Alone, sets `backpackShouldOpen` and sends `bags/OpenClose` a frame
  later, as an interaction does; at a vendor, `addon.OnUpdate` recalculates the backpack for it (`atInteracting`). The
  panel dims nothing, so it sends no recalculation of its own and leaves `atInteracting`, `atWarbank` and
  `atAuctionHouse` as they are. A backpack already open (shown, not closing) is asked nothing (`"already open"`): at an
  interaction, opening it again sent the interaction's recalculation, whose `resetLayout` dropped the kept item gaps
  and sorted the backpack afresh (found by the bug review; Preserve Item Gaps is on by default). A close asked for in
  the same frame (`backpackShouldClose`, an interaction's hide) still gets the open, which wins in `OnUpdate`. It
  returns `"opened"`, `"unchanged"`, `"already open"` or `"parent"`. `CharacterPanelHidden`, set to Open
  and Close, sets `backpackShouldClose` and sends `bags/OpenClose` later; it returns `"closed"`, `"unchanged"` (Open
  Only, Leave Alone), `"interaction"` (below) or `"parent"`. Each reads the choice as it runs.
- **A parent's hide** (a movie: `MovieFrameMixin:OnShow` hides `UIParent`; the screenshot mode frame too): `OnHide`
  with `CharacterFrame:IsShown()` still true returns `"parent"` and closes nothing, and the next `OnShow`, the parent
  showing it again, returns `"parent"` and opens nothing, as `panelProto:OnHidden`'s `hiddenByParent`
  (`next/panel.lua`). The panel counts as open meanwhile. Alt+Z is not one: the `TOGGLEUI` binding calls
  `CloseAllWindows` before `SetUIVisibility(false)` (live `Bindings_Standard.xml`, forever `Bindings_Camelot.xml`,
  Classic `Bindings_Cata.xml`), so the panel's own hide comes first and `CloseSpecialWindows` closes the backpack, as
  before the setting.
  Not built for (not seen in a client): closing the panel while `UIParent` is hidden. If the client fires no `OnHide`
  for a frame already out of sight, nothing records that close: the panel's next show reads as the parent's and opens
  nothing, once, and `characterPanelOpen` stays set until its next own hide, so an Open and Close interaction closing
  meanwhile leaves the backpack open. On live, `UIParent`'s show runs `CloseAllWindows` (`UIParent.lua`,
  `Blizzard_Game/Shared/Game.lua`), which closes the panel again after a movie; whether that hide fires `OnHide` before
  the panel's own `OnShow` is the client's, not seen either.
- **Open with an interaction window.** The panel is the first trigger that can be open while an interaction window is.
  Decided with the user (2026-11-29): the backpack closes only once no open window whose choice opens it remains.
  - `openInteraction` (`core/hooks.lua`): the open interaction's name, set by `OpenInteractionWindow` (past its
    `GameMenuFrame` return) and cleared by `CloseInteractionWindow` only for its own name, so walking from a mailbox to
    a vendor with the vendor's show first still leaves the vendor open. (`atInteracting` is cleared by either hide, as
    before.) `characterPanelOpen`: set by the panel's own show, cleared by its own hide; a parent's hide leaves it set.
  - The panel closing, set to Open and Close, with an interaction open whose choice is not Leave Alone: `"interaction"`,
    left open; that window's own choice applies as it closes.
  - An Open and Close interaction closing with the panel open and not set to Leave Alone: left open; the panel's own
    choice applies as it closes.
  - Escape (`CloseSpecialWindows`) still closes the backpack (§1), and closes the panel and the window too.
- **WoW: Forever's gamepad radial** (gamepad.md §7): its Character entry (`ToggleCharacterAndOpenBags`,
  `Blizzard_Gamepad/UI/Radials/GamepadRadial.lua`) calls `ToggleBackpack` when Blizzard's hidden backpack reads closed
  (and `PaperDollFrame.hidden` is not set), then `ToggleCharacter("PaperDollFrame")`; BetterBags' backpack follows
  Blizzard's then. Nothing BetterBags does closes Blizzard's backpack (its own close button, B, Character Panel's Open
  and Close; Next's `Hide` calls `ForceHideBlizzardBags`, bags 1 and up), so after the first use the entry shows the
  panel alone and, set to Leave Alone, the backpack stays closed (the bug review's whole-addon run). Set to Open and
  Close or Open Only, the panel's show opens it every time; the help says so. Closing the panel from the entry calls
  `ToggleCharacter` alone, which the gamepad support does not act on (its radial flag is set only by
  `ToggleBackpack_Combined`). The radial's open and the panel's in the same frame open it once: the second finds
  `backpackShouldOpen` cleared, or the backpack already open.
- **Other addons:** GW2_UI's character window stands in for the panel (§6b).
- **One interaction at a time:** `openInteraction` stores one name. Two followed interactions open at once, the newer
  hiding first, would leave none recorded; the interaction manager runs one at a time, and both handover orders are
  covered.
- **Measured and inferred:** nothing captured in game (no game client here); the returns are there for the first
  capture of a player's report.

## 6b. GW2_UI's character window

Asked (2026-11-29): "can you add gw2 ui support for this as well?". Before, the setting did not follow GW2_UI's window.

- **Why Blizzard's panel shows nothing then:** with GW2_UI's character window in use (its `windows.character` setting),
  GW2_UI shows `GwCharacterWindow` instead (`Games/Shared/Character/windowBase.lua`), sets `CharacterFrame`'s `OnShow`
  to `HideUIPanel(CharacterFrame)` (`Games/{Mainline,Forever}/Character/paperdoll.lua`,
  `Games/ClassicShared/Character/heroPanel.lua` `KeepCharacterFrameHidden`), hooks `ToggleCharacter` to open its own
  window, and binds the Character Info key to its window's secure button (`SetOverrideBinding`, `click_OnEvent`): the
  key calls no `ToggleCharacter`, and `CharacterFrame` neither shows nor hides.
- **The window:** a secure frame (`GwCharacterWindowTemplate`: state, attribute and show/hide handler templates) whose
  `windowpanelopen` attribute selects a panel. Its handler (`GW.BuildCharacterWindowAttributeChangedHandler`) shows the
  selected panel's tab container, then hides every other container, then shows the window when it is not visible; `nil`
  hides the window and leaves the containers' flags as they are. Every open, close and tab switch goes through it, in
  combat too (secure clicks and bindings). The containers (`windowsList` `FrameName`, `Games/*/Character/windowManager.lua`)
  are children of the window with `CharWindow` (the window) and `TabFrame` set by `GW.LoadCharacter`.
- **The tabs followed** (`CHARACTER_TABS`, `integrations/gw2ui.lua`): those standing in for Blizzard's Character panel's tabs
  (`CHARACTERFRAME_SUBFRAMES`: retail Character, Reputation, Currency; Forever adds PvP rank, Skills, Statistics; Classic Era
  Character, pet, Reputation, Skills, Honor; Wrath Currency in place of Honor): `GwPaperDollDetailsFrame` (GW2_UI's
  Character tab, whose pages are Skills, Honor and the pet), `GwReputationDetailsFrame`, the currency tab
  (`GwCurrencyDetailsFrame` on retail and Forever, `GwCurrencyFrame` on Wrath and Mists) and Forever's
  `GwStatisticsDetailsFrame`. A frame counts only with `CharWindow` set to the window: Wrath and Mists make a
  `GwCurrencyDetailsFrame` inside their currency tab, whose own flag stays set. Not followed: the spellbook, talents,
  glyphs and professions tabs, and Wrath's PvP tab: Blizzard's interface shows each in a window of its own. So a switch from
  the Character tab to the spellbook closes the backpack (Open and Close), and back opens it.
- **Followed by own flags** (`GW2UI:Update`, run from each `OnShow` and `OnHide` of the window and those tabs): open is the
  window's own shown flag and any followed tab's. Only a change calls `addon.CharacterPanelOpened` or
  `addon.CharacterPanelClosed` (core/hooks.lua): a switch between two followed tabs (the new one shown before the old one
  hides) changes nothing, and a parent's hide (a movie hiding `UIParent`) leaves every flag set, so no parent flag is
  needed here. The hooks are `addon.HookScript`, as GW2_UI's own on the same window (`escape:Show()` from its `OnShow`).
- **Blizzard's panel replaced:** `addon.ReplaceCharacterPanel` (called once the window is followed) makes `CharacterFrame`'s
  handlers return `"replaced"` and counts the panel closed until GW2_UI's window opens. `CharacterFrame` still shows for a
  moment whenever `ToggleCharacter` runs (GW2_UI's `OnShow` hides it), and for good when GW2_UI's Outfitter or MyRolePlay
  button opens it (`hideCharframe = false`); neither counts.
- **When the window appears:** `GW.LoadCharacter` makes it at GW2_UI's login (`PLAYER_LOGIN`; Classic Era its
  `ADDON_LOADED`, always before BetterBags' `OnEnable`), before or after BetterBags' `OnEnable` elsewhere. GW2_UI embeds no
  AceAddon and loads before BetterBags (its optional dependency), so with no Ace addon loaded before GW2_UI, GW2_UI's
  `PLAYER_LOGIN` handler runs first; on Forever its professions tab calls `C_AddOns.LoadAddOn("Blizzard_Professions")`
  (load on demand there), whose `ADDON_LOADED` has AceAddon enable BetterBags part way through `GW.LoadCharacter`, before
  the reputation, currency and statistics tabs exist. So `GW2UI:Enable` attaches on the next frame (`C_Timer.After(0)`), and
  after each `GW2_ADDON.LoadCharacter` (`GW2_ADDON = GW`, `Core/init.lua`). In a fight GW2_UI queues the call
  (`GW.CombatQueue:Queue("load_character_window", GW.LoadCharacter)`) by the function `GW.LoadCharacter` is then, and runs it
  from a 0.1 s ticker that skips in combat, 5 queued entries a tick (`Core/API/utils.lua`), not on `PLAYER_REGEN_ENABLED`. A
  login queued before the hook (always on Classic Era) calls the original, which no hook sees, so each `PLAYER_REGEN_ENABLED`
  starts `GW2UI:LookAfterFight`: a look at once, then every 0.25 s out of combat, 40 in all (10 s), until it attaches.
  Found by the bug review: one look on the frame after the event came before the ticker, and nothing was followed until
  the next fight ended. With GW2_UI's character tab off, the window (made for its spellbook or talents) has none of the
  followed tabs: `"blizzard"`, and Blizzard's panel stays in use, as GW2_UI leaves it.
- **Not built for (the bug review; nothing seen in a client):** the window closed while `UIParent` is hidden fires no
  `OnHide`, so it counts open until its next show and hide (the UI hidden in a fight with the window open, then its key's
  toggle-close); Blizzard's panel behaves alike (§6). A Blizzard panel open as a late attach replaces it (a login in a fight
  with `CharacterFrame` opened during it) counts closed, so with Open and Close the backpack it opened stays open when it
  closes.
- **Not built for (the second review, of the timing; no order seen in a client):**
  - A fight that ends between GW2_UI's `ADDON_LOADED` login and BetterBags' `PLAYER_LOGIN` (Classic Era only) with the
    unhooked call queued: no `PLAYER_REGEN_ENABLED` reaches BetterBags, and the window is followed after the next fight.
    Running `LookAfterFight` from `Enable`'s next frame would cover it.
  - 40 looks cover about 480 calls queued ahead of the window's at 0.1 s a tick (the review's simulation); GW2_UI's login
    queues far fewer (its estimate: under 250, one entry per key). If frames take 0.25 s or more, each look covers one
    tick (inferred). Reading `GW2_ADDON.CombatQueue.byKey.load_character_window` would end the count, but it is GW2_UI's
    internal state, which differs across its releases; not taken.
  - With GW2_UI making no window at all (every window setting off), each fight's end runs 40 lookups of
    `GwCharacterWindow`; the dump reads `"waiting"`.
  - A fight starting within 0.25 s of the ticker making the window would hook its secure frames in combat (`Attach` runs
    before `LookAfterFight`'s combat check); whether the client allows `HookScript` there was not confirmed.
- **Returns and dump** (data-driven.md): `Enable` returns `"not loaded"` or `"waiting"`, `Attach` and `LookAfterFight` the
  state (`"waiting"`, `"blizzard"`, `"attached"`), `Update` returns `"unchanged"` or what it called returned, and `/bbdb`'s dump records `GW2UI:Dump()` as
  `debugDumpExtras.gw2ui` (loaded, state, and once attached whether it counted the window open and each frame's own flag).
- **Measured and inferred:** nothing captured in game (no game client here); built from GW2_UI's source
  (`.libraries/GW2_UI`, commit 78c4eeec, 2026-11-25). Coverage: `spec/integrations/gw2ui_spec.lua` over the stand-in
  `spec/helpers/gw2ui.lua` (made from that source: `GW.LoadCharacter` with its fight queue, the attribute handler's order,
  and the client's `OnShow`/`OnHide` for each frame whose visibility changed, which the frame mock does not run): retail's
  tabs, Forever's statistics and spellbook, Wrath's currency child and PvP, a window already open as it attaches, a
  parent's hide, the window made after BetterBags enables, part way through `GW.LoadCharacter`, and from the combat queue's
  ticker after a fight in both orders and behind 30 other queued calls, the looks after a fight (their delays) and none in
  one, the character tab off, one attach, the returns and the dump;
  `spec/core/interaction_bags_spec.lua` ("replaced by another addon's window"), `spec/core/init_spec.lua` (enabled after
  Blizzard's panel is hooked), `spec/integration/character_panel_spec.lua` (both designs on the whole addon) and
  `spec/frames/debug_window_spec.lua` (the dump).
