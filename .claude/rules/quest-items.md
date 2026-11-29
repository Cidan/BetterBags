---
paths:
  - "data/questitems.lua"
  - "spec/questitems_spec.lua"
---
# Quest Items in Quest Section

## 1. What and Why
Asked (2026-11-28): an item in the bags that a quest in the quest log needs goes to the Quest category and gets the
yellow quest outline; every item in the Quest category gets the outline, forced, because Blizzard draws it only on
some of them. One toggle for every bag (not per bag), on by default. Decisions the user approved, not to reopen:
- **The outline goes on everything**: every item of Blizzard's Quest class (`Enum.ItemClass.Questitem`) and every item
  a quest names, in whatever section it shows, a category of the player's included.
- **The player's own categories win**: an item in a category of yours (search rule, added by hand), a gear set's or a
  plugin's stays there; only where Blizzard's data would file it (`Items:BlizzardCategory`) is it filed as a Quest item.
  Recent Items still comes first.
- **Finished objectives count**: the items are still needed to turn the quest in.
- The setting is "Quest Items in Quest Section", on the General page's Items section (`next/settings/content.lua`).

Before this, the Quest section came from the item's class (the Type filter, `BlizzardCategory`) and the outline from
another source, `C_Container.GetContainerItemQuestInfo` (`isQuestItem`, `questID`), which Blizzard's
`ContainerFrameItemButtonMixin:UpdateQuestItem` and `SonataElements:DrawItemQuest` read: a Quest-class item the client
did not flag drew no outline.

## 2. Reading the Quest Log (`data/questitems.lua`, `QuestItems`)
No API names the item an objective asks for (`QuestObjectiveInfo`: text, type, finished, numFulfilled, numRequired,
objectiveType; QuestLogDocumentation.lua). Addons that do this match the objective's text against item names
(Better Quest Items, QuestItemCleaner, Questie's QuestLogCache); so does BetterBags.
- **The name** (`QuestItems:ObjectiveItemName`): an objective of type `"item"`, its text without its own count
  (`numFulfilled .. "/" .. numRequired`) at the start (retail: "3/10 Wolf Pelt") or the end (Classic: "Wolf Pelt:
  3/10"), then without spaces and colons at either end, the full-width one (U+FF1A, Chinese and Japanese) included
  ("Peau de loup : 3/10", "狼皮：3/10"). Nil for another type, or text the client has not loaded ("" or the bare
  count). Matched against `itemInfo.itemName` (`GetItemInfo`'s name, localized as the objective text is).
- **The log**: retail and WoW: Forever list it with `C_QuestLog.GetNumQuestLogEntries` and `C_QuestLog.GetInfo` (both
  only there, per the wiki's game types); the Classic clients with `GetNumQuestLogEntries` and `GetQuestLogTitle`
  (questID its 8th return, as ElvUI's DataTexts/Quests.lua and Questie read it). Chosen by whether
  `C_QuestLog.GetInfo` exists. `C_QuestLog.IsOnQuest` and `C_QuestLog.GetQuestObjectives` exist on every client.
- **Collapsed headers**: a collapsed header's quests are not among the shown entries (Blizzard's quest search expands
  every collapsed header to read them, `QuestSearcher:SaveHeaderStates`, QuestMapFrame.lua). BetterBags does not
  expand headers (that changes the player's quest log and fires more `QUEST_LOG_UPDATE`s); it keeps every quest it
  read by ID (`quests`) and asks about it by ID while `IsOnQuest` says it is in the log. `QUEST_ACCEPTED` records the
  quest's ID (`Accepted`: the payload's last value; `(questId)` on retail since 9.0.1, `(questLogIndex, questId)` on
  Classic), so a quest accepted under a collapsed header is read too.
- **An answer that is not whole** keeps the names read before for that quest (`namesOf` returns nil): no objectives
  at all (between leaving and entering the world the client answers none, Questie's QuestLogCache.lua), or an item
  objective whose text has not loaded.
- **When**: `OnEnable` (before `Refresh`, core/init.lua) reads once; `QUEST_LOG_UPDATE` is bucketed
  (`events:BucketEvent`, 0.2 s) into `Update(ctx)`, which returns, for the call trace, `"off"` (the setting is off:
  nothing is read), `"unchanged"`, or `"changed"`: the names changed, `generation` went up, and it sent
  `bags/Rederive` `{ backpack = true, bank = atBank, guild = atGuildBank, resetLayout = true }` (as
  `EQUIPMENT_SETS_CHANGED` does, refresh.lua). A count changing changes no name and recalculates nothing.

## 3. The Category
`Items:BlizzardCategory` asks `QuestItems:Needs(itemName)` (false while the setting is off). A needed item is worked
out as a Quest-class item: class `Enum.ItemClass.Questitem`, type and subtype `QuestItems:ClassName()`
(`C_Item.GetItemClassInfo(Enum.ItemClass.Questitem)`, read once), before the Junk and Equipment Location returns, so a
poor or wearable item a quest names goes to Quest; the bag's Type, Subtype and Expansion filters name it as they name
a Quest item ("Quest", "Quest - Classic"); Trade Skill no longer applies. `KnowsBlizzardCategory("Quest")` is then true,
so a category of the player's named Quest is one made from it (category-lifecycle.md §11), as for any Quest item.
- **The own category is Blizzard's data alone**: `GetCategory` with `own` (the category search rules are matched
  against, data-loader.md §8) calls `BuiltInCategory(data, own)`, which calls `BlizzardCategory(data, true)`: no
  quest move. A rule of the player's selecting by the category field (`category = "trade goods"`, a Sell rule's
  `category = "junk"`) keeps an item a quest names; `category = "quest"` matches Blizzard's Quest items, not the items a
  quest names. Only the shown category (Phase 8's `base` and `final`, `NaturalCategory`), `d.blizzard`
  (`ConvertNamed`) and `KnowsBlizzardCategory` have the move. Found by the first bug review: matched against the moved
  category, such a rule lost the item to Quest, against the approved "your own categories keep their items".
- **The stamp**: `Items:categoryStamp(kind)` includes `QuestItems:Stamp()` ("off", or the generation), so a kept item's
  category is worked out again after the names changed, by any later sweep of its bag, a recalculation saying
  `categoriesUnchanged` and a closed bank's next read included (data-loader.md §18).
- `items.lua` looks the module up by name (`addon:GetModule('QuestItems', true)`), nil read as off: the ten spec files
  that load `data/items.lua` run without it.

## 4. The Outline
`Items:QuestOutlineOf(data)`, every sweep in `Phase6_EnrichData` (as `junkMarked`): with the setting on, the item is of
the Quest class or `Needs` its name. Stored as `data.questOutline`, a draw input (`DrawInputChanged` returns
`"questOutline"`, item-drawing.md §7b). `SetItemFromData` draws an outlined item that the client did not flag as a
quest item: `UpdateQuestItem(true, questID, isActive)` (Blizzard shows `TEXTURE_ITEM_QUEST_BORDER`) and
`DrawItemQuest` with a copy `{ isQuestItem = true, questID, isActive }`; `data.questInfo` is left as the client
reported it (the Classic auction check `LegacyAuctionableOf` and the search field `quest` read it). A quest starter
(`questID` and not active) still draws Blizzard's "!".
- **The guild bank's buttons** (`next/guildbutton.lua`, guild-bank.md §5) drew no quest art at all; found by the first
  bug review, an outlined guild item showed in Quest without it. They now have the template's `IconQuestTexture` and
  draw `data.questOutline` as a bag button does (`drawQuest`): Blizzard's `ContainerFrameItemButtonMixin.UpdateQuestItem`
  on retail, then `DrawItemQuest`; on Classic the theme's art alone, as on Classic bag buttons. The second review found
  a free slot kept the quest color on a theme drawing quality on the button's edge (the classic ElvUI theme's
  Backdrop): `SetFreeSlots` now clears the theme's quality as a bag button's reset does. Not acted on: a theme change
  leaves the previous theme's quest art on guild buttons until the guild bank draws again, as their quality border
  already did (guild buttons are not redrawn on a theme change, integrations/masque.lua).
- **The vendor panel** groups a merchant's goods with `GetCategory` (next/merchant.lua), so a good a quest names is
  listed under Quest there too.

## 5. The Setting
`questItemsInQuestSection` (config/catalog.lua): a toggle with no bag, `DB:GetQuestItemsInQuestSection` /
`DB:SetQuestItemsInQuestSection`, profile default `true` (core/constants.lua). Nothing reads the quest log while it is
off, so turning it on calls `QuestItems:Read()` first; either way it sends the settings' `bags/Rederive`
(`resetLayout`, `buttons`). Help: the Quest Items article (`help/articles/categories.lua`, `quest-items`),
and the Blizzard Categories article's Junk sentence.

## 6. Diagnostics (data-driven.md)
`QuestItems:Dump()` is in the `/bbdb` dump (`debugDumpExtras.questItems`, frames/debug.lua): the setting, the
generation, the Quest class's name, which API listed the log, its shown entries, every quest read with its objectives
exactly as `GetQuestObjectives` returned them and the names read from them, and every name asked for. `Update`'s
return names what each quest log update did. Not captured yet: no game client here. A dump settles what the parse
assumes from other addons and the wiki: the objective text's format per client and locale, and whether
`GetItemClassInfo(Questitem)` equals the type `GetItemInfo` gives Quest items (the dump's `apiProbe` has the latter).

## 7. Known Limits, Not Acted On
- Matching is by name: two different items of the same name both match.
- A quest under a header that was collapsed before login, never expanded and not accepted this session, is not read.
- The search field `quest` still reads the client's `isQuestItem`; the setting does not change it.
- On the Classic clients' buttons (no `UpdateQuestItem`) the outline is the theme's (`QuestBorderColor`), as for any
  quest item before this.
- A retail objective whose text is a description rather than the item's name never matches.
- Found by the first bug review, not built for, as nobody has seen them (CLAUDE.md, Prime Directive #2): text whose
  count differs from `numFulfilled/numRequired` (a capped "10/10" with 12 held) keeps the count in the name and never
  matches; a no-break space (U+00A0, U+202F) before a French colon is not trimmed; a read where `IsOnQuest` answers
  false for every quest (a loading screen) drops every quest read under a collapsed header; `Accepted()` with no payload
  raises (`QUEST_ACCEPTED` always has one). The dump (§6) shows the first two and the third.

## Coverage
`spec/questitems_spec.lua` (the parse per client and locale, the log on retail and Classic, collapsed headers,
accepted quests, answers not whole, `Needs`/`Stamp`/`ClassName`, the events, `Update`'s recalculations, the dump),
`spec/refresh_pipeline_spec.lua` ("an item a quest asks for, and the Quest section's outline"),
`spec/frames/item_spec.lua` (the draw, the `questOutline` input), `spec/next/guildbutton_spec.lua` ("the quest
outline"), `spec/config/catalog_spec.lua`,
`spec/next/settings/content_spec.lua`, `spec/database_spec.lua`, `spec/core/constants_spec.lua`,
`spec/core/init_spec.lua`, `spec/frames/debug_window_spec.lua`; quest log mocks in `spec/helpers/wow_mocks.lua`
(`_G._questLog`).
