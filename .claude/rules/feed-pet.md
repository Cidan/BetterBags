---
paths:
  - "data/items.lua"
  - "spec/refresh_pipeline_spec.lua"
---
# Feed Pet's Grey-Out (WoW: Forever, issue #1385)

While Feed Pet's targeting cursor is up, the bags dim what the pet cannot eat. The item context and its match are
Blizzard's; BetterBags adds a level rule and asks the buttons again when the pet changes. Implemented without a capture,
at the user's request (2026-11-29): "this is a relatively well documented and straight forward implementation". The
tooling that can confirm it is in data-driven.md ("The hunter pet and Feed Pet's dimming") and perf-profiler.md §3a.

## 1. Blizzard's contract (forever branch of `.libraries/wow-ui-source`)
- `Blizzard_FrameXMLUtil/ItemUtil.lua`: `local FEED_PET_SPELL_ID = 6991`; `ItemButtonUtil.GetItemContext()` returns
  `ItemContextEnum.FeedPet` (17) when `C_Spell.GetTargetSpellID() == FEED_PET_SPELL_ID`, after every other context;
  `GetItemContextMatchResultForItem` answers `CheckMatch(C_PetInfo.CanPetEatItem(C_Item.GetItemID(itemLocation)))`.
- `C_PetInfo.CanPetEatItem(itemID) -> canEat` (`PetInfoDocumentation.lua`): an item ID only, no level.
- Blizzard fires `ItemContextChanged` for a spell's targeting only on `CURRENT_SPELL_CAST_CHANGED` and
  `UPDATE_SPELL_TARGET_ITEM_CONTEXT` (`Blizzard_Game/Mainline/EventImplementation.lua`), never on a pet change.
- Only the forever branch has `ItemContextEnum.FeedPet`, `C_Spell.GetTargetSpellID` and `C_PetInfo.CanPetEatItem` (live,
  classic_era, classic_anniversary, classic, classic_titan checked). On every other client none of this runs.

## 2. Food too low for the pet (`tooLowForPet`, in `items:ResolveItemContextMatchResult`)
- **Rule:** while Feed Pet targets an item (`feedingPet()`: `GetItemContext() == ItemContextEnum.FeedPet`, the enum
  value nil-checked first, since `GetItemContext()` is nil with no context), an item Blizzard matches is a mismatch when
  `UnitLevel("pet") - data.itemInfo.itemLevel >= PET_FOOD_LEVEL_GAP` (30). It applies only where Blizzard answered
  `Match`, before the early return; a mismatch stays Blizzard's.
- **The level** is `C_Item.GetItemInfo`'s item level (`itemInfo.itemLevel`, `ReadItemProperties`), not the required level.
  An item level of 0 (`ReadItemProperties` fills one the client has no data for with 0, and the item is read again)
  dims nothing.
- **Where the number comes from.** Not from Blizzard's source, which has no level rule. The game's refusal is
  `SPELL_FAILED_FOOD_LOWLEVEL`, "That food's level is not high enough for your pet" (Zockify's WoW: Forever feeding
  guide lists it). Sources for the gap, which disagree:
  - Feed-O-Matic (`fizzwidget/feed-o-matic`, `FeedOMatic.lua`): `FOM_DELTA_EATS = 30`, `levelDelta = petLevel -
    foodItemLevel`; its feeding list and tooltip refuse at `levelDelta >= 30`. Used.
  - Petopia's feeding guide: "Pets won't eat food that is 30 or more levels below them". Agrees.
  - The vanilla-era wiki (via search snippets; the page returns 403): 35 happiness within 15 levels, 17 at 15–25, 8 at
    25–35 below. Implies a larger gap.
  - vmangos and cmangos-classic `Pet::GetCurrentFoodBenefitLevel`: refuse at more than 14 below; their own comments
    call the tiers "pure guess". Not used.
  If a `/bbdb` dump shows `CanPetEatItem` already false for food the pet refuses, or a capture shows the refusal at
  another gap, this constant is what changes.
- Coverage: `spec/refresh_pipeline_spec.lua` ("while Feed Pet targets an item": 30 and 35 below dimmed, 29 below and
  above not, Blizzard's mismatch kept, an unread level, another context, none of the bank's items, the backpack's
  sweep).

## 3. The pet changing (`items:WatchPet`, `items:OnPetChanged`)
- **Failure mode (reported):** with the bags open, a pet summoned or revived while Feed Pet's cursor was up left the
  dimming as it was, since nothing fired `ItemContextChanged` (§1).
- **Rule:** `items:OnEnable` calls `WatchPet`, which, only on a client with `ItemContextEnum.FeedPet`, makes one frame
  (`items.petFrame`) registered for `UNIT_PET` ("player"), `PET_UI_UPDATE`, and `UNIT_LEVEL`, `UNIT_HEALTH` and
  `UNIT_FLAGS` ("pet"), and seeds `_petDead` with `UnitIsDead("pet")`. Unit events for their unit only
  (`RegisterUnitEvent`): the events module registers for every unit, and the pet's health changes often in combat.
- `OnPetChanged(event)` reads `UnitIsDead("pet")` on every event and stores it; for `UNIT_HEALTH` and `UNIT_FLAGS` it
  returns `"unchanged"` unless the death state changed (a revive fires none of the other events). Otherwise, while Feed
  Pet targets an item, it calls `addon.TriggerItemContextChanged()` (`core/hooks.lua`, the call BetterBags already makes
  at the bank and backpack) and returns `"asked"`; else `"not feeding"`. Every shown decoration then asks
  `GetItemContextMatchResult` again, which asks `ResolveItemContextMatchResult` live while a context is active
  (item-drawing.md §8), so both Blizzard's match and §2 are read for the new pet. The return is in the call trace.
- Coverage: `spec/refresh_pipeline_spec.lua` ("the pet changing": summon, dismiss and level ask; death and revive ask,
  other health changes do not; the death state read on every event; `OnEnable` starting it; nothing while not targeting
  or in another context; the frame's events, each with its one unit, and its `OnEvent`; nothing on a client without the
  context). A mutation of each (no `WatchPet` in `OnEnable`, the rule above the bank's early return, the death state
  stored only on health events) fails its test (bug review).
- **Left as is (bug review, speculative):** whether `UnitLevel("pet")` and `CanPetEatItem` already answer for a new pet
  when `UNIT_PET` fires (if not, `PET_UI_UPDATE` or the next targeting change corrects it); a summon can send two or three
  `ItemContextChanged` dispatches, each a live ask per shown button, only while Feed Pet targets, not measured; the
  trigger runs Blizzard's callbacks under BetterBags' taint, as `bags/backpack.lua` and `core/hooks.lua` already do, and
  no protected code reads what they set.
- **Not seen in game:** whether Feed Pet's cursor can be up while the pet is dead or not yet summoned, and which of
  these events the client fires as a pet appears or is revived. The capture in data-driven.md shows both.
