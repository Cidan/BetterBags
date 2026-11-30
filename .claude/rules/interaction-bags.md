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
  Blizzard also registers `Enum.PlayerInteractionType.CharacterBanker` for its bank frame
  (`BankFrame.lua`); BetterBags has never followed it, and this setting does not either.
- **Applied:** `addon.OpenInteractionWindow` (`PLAYER_INTERACTION_MANAGER_FRAME_SHOW`) and
  `addon.CloseInteractionWindow` (`_HIDE`) read the interaction's choice each time, so a choice changed
  during a visit applies as that window closes.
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

A companion (the bank, the vendor, the guild bank) opens at once from its own edge, whatever its interactions do with
the backpack: bags never chain, so no companion waits for the backpack (next-panels.md §12). The panels'
`interactions` option, read only by that wait, is gone.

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
- **Other addons:** GW2_UI shows its own character window instead and sets `CharacterFrame`'s `OnShow` script to hide it
  (`Games/*/Character/*.lua`), which drops BetterBags' `OnShow` hook when it runs after it; the `OnHide` hook remains, so
  set to Open and Close, each opening of GW2_UI's window (a show and a hide of `CharacterFrame`) closes the backpack.
  The setting does not follow GW2_UI's window and is Leave Alone by default; not built for.
- **One interaction at a time:** `openInteraction` stores one name. Two followed interactions open at once, the newer
  hiding first, would leave none recorded; the interaction manager runs one at a time, and both handover orders are
  covered.
- **Measured and inferred:** nothing captured in game (no game client here); the returns are there for the first
  capture of a player's report.
