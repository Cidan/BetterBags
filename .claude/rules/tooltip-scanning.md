---
paths:
  - "data/tooltip.lua"
  - "spec/tooltip_spec.lua"
---
# Tooltip Text Scanning & Sparse-Tooltip Resolution

BetterBags scans each item's tooltip body into `itemInfo.tooltipText` (Phase 2 harvest,
`data/items.lua` → `tooltipScanner:GetTooltipText`) and indexes it under the `tooltip`
search field (`data/search.lua`). This documents how the scan is cached and how the
**retail sparse-tooltip race** is resolved.

## 1. The race: a cold scan can cache a partial tooltip forever

`tooltipScanner` (`data/tooltip.lua`) caches scanned text keyed by **item GUID**
(`self.cache`) and short-circuits `GetTooltipText` on a cache hit. The retail scan uses
`C_TooltipInfo.GetBagItem`, whose returned `TooltipData` can be **sparse**: an item's
"Use:" spell line (`Enum.TooltipDataLineType.ItemSpellTriggerOnUse`, 12.1.0) and spell
description are loaded on a **separate async channel** (`C_Spell.RequestLoadSpellData` →
`SPELL_DATA_LOAD_RESULT`) from the item's base data (`C_Item.RequestLoadItemDataByID` →
`ITEM_DATA_LOAD_RESULT`). The `ItemLoader` `ContinuableContainer` barrier
(`data/loader.lua`) waits only on the **item** channel, so the harvest can scan a tooltip
whose name line is present but whose "Use:" line is still cold.

`GetTooltipText` caches any **non-empty** result, so a cold, name-only scan is cached and
— because nothing invalidated the cache (`ClearCache`/`RemoveFromCache` had **zero**
production callers, and no `TOOLTIP_DATA_UPDATE` listener existed) — it stuck until a
`/reload`. Symptom: searching a word that lives only in the tooltip body (e.g. `health`
from "Use: Restores 70 to 90 health.") **intermittently** failed to match, depending on
whether spell data happened to be warm at scan time. Confirmed on WoW: Forever 1.60.1
(a mainline fork, `addon.isRetail == true`): `GetBagItem` returned the type-44 "Use:" line
in `leftText` directly (no `TooltipUtil.SurfaceArgs` needed), so capture worked *when warm*
— the defect was purely the cold-scan + never-invalidated cache.

## 2. The fix (retail only): resolve via `TOOLTIP_DATA_UPDATE`

`TOOLTIP_DATA_UPDATE` fires (with a `dataInstanceID`) when a previously-sparse tooltip
resolves — this is how Blizzard's own `GameTooltip` rebuilds itself
(`Blizzard_GameTooltip/Mainline/GameTooltip.lua`). BetterBags mirrors it:

- **Instance map.** `GetTooltipText` records the tooltip's `dataInstanceID` (surfaced as
  `ExtractRetail`'s second return) against the item GUID it cached under, via
  `RecordInstance`. Two maps (`instanceToGUID`, `guidToInstance`) are kept **strictly 1:1
  with `cache`**: `RecordInstance` drops any prior instance id for a GUID, and
  `RemoveFromCache`/`ClearCache` clear the map entries too — so they can never leak an
  entry for a GUID whose text is gone.
- **Listener (retail, once).** `Init` registers `events:BucketEvent('TOOLTIP_DATA_UPDATE',
  …)` **only when `addon.isRetail`** and **guarded by `self._tooltipUpdateHooked`** so
  repeated `Init` calls (tests) never leak duplicate handlers. The event exists on Classic
  too, but `C_TooltipInfo`/`dataInstanceID` do **not** (retail-only API, verified via the
  wiki "Game Types" badge), so Classic keeps its unchanged `GameTooltip:SetBagItem`
  FontString scan and is not wired to this path.
- **Filtered at the door.** `TOOLTIP_DATA_UPDATE` fires for **every** tooltip in the game
  (units, spells, action buttons, `#showtooltip` macros), not just our bag items; the
  payload is a nilable `dataInstanceID` (`TooltipInfoDocumentation.lua`). The listener
  passes `BucketEvent` a filter, `dataInstanceID ~= nil and self.instanceToGUID[dataInstanceID]
  ~= nil`, so every other fire costs one table lookup and records, allocates, and schedules
  nothing. This mirrors Blizzard's own `GameTooltipDataMixin:OnEvent`, which only checks the
  id and sets a flag. Before the filter, each fire built a Context and an argument record
  and cancelled/re-created a timer, and during continuous fires the pending argument list
  grew without bound (see event-buckets.md).
- **`OnTooltipDataResolved(resolved)`** iterates the batch; for each resolved
  `dataInstanceID` that maps to one of our cached GUIDs it `RemoveFromCache`s the stale
  entry (so the next sweep re-scans it warm) and, if anything was invalidated, asks for a
  recalculation (`bags/Rederive`, refresh-scheduler.md §10) of the backpack (always) and the
  bank (**only when `addon.atBank`**), which re-scans without reading the bags. Unknown/`nil` instance ids are
  still ignored here too (the map can change between a fire and its flush).
- **Bounded re-scans.** Each resolution-driven invalidation increments
  `resolveRescans[guid]`; once a GUID reaches `MAX_RESOLVE_RESCANS` (3, `data/tooltip.lua`),
  `GetTooltipText` stops recording its instance id, so its tooltip is no longer tracked and
  can never trigger another refresh. Without the cap, a tooltip whose data keeps resolving
  (dynamic text) would loop re-scan → new instance → resolve → refresh. Three allows for the
  item and spell data channels resolving separately. The cached text stays searchable.

Because `RemoveFromCache` only drops the invalidated GUID, the triggered recalculation
re-scans just that item; every other item hits the warm cache. The recalculation reads no bag
slot: it refreshes each committed item still in its slot (`items:RefreshKeptItem`), including
`tooltipText` from `GetTooltipText`, and re-reads one that was read without its data (most
resolutions are of such items: the client had not loaded them yet), precisely so this re-scan lands (data-loader.md §16,
refresh-scheduler.md §10). Its new text drops what was kept about that item (data-loader.md §18),
so its category is worked out again and `search:SyncKind` re-indexes it, and only it
(search-indexing.md §1). The recalculation says `categoriesUnchanged`: no other item's category
reads the tooltip.

**History:** until the `BucketEvent` fix (event-buckets.md), this listener's callback was
discarded after its first flush, so the re-scan only ever worked for the first burst after
login. It is now live for the whole session, which is why the filter and the cap above are
required.

## 3. `BucketEvent` coalesces per-fire args (reusable primitive)

`TOOLTIP_DATA_UPDATE` fires in bursts as data warms; the batching **and** the collection of
each fire's `dataInstanceID` belong in the Events module, not a hand-rolled timer in the
scanner. `events:BucketEvent(event, callback, filter)` (`core/events.lua`) passes the
callback an `EventArg[]` as its **second** argument (each entry `{ eventName, args = {…} }`;
`args[1]` is the first payload — e.g. the `dataInstanceID`). `ctx` is still the first arg,
and callbacks that ignore the second arg are unaffected. The full contract (0.2s windows
that are never starved, persistent callbacks, the filter, no per-fire allocation) is in
event-buckets.md. Coverage: `spec/events_spec.lua` ("passes the collected per-fire event
arguments to the callback").

## 3a. Guild bank items

A guild bank slot has no item GUID: `TooltipScanner:GetGuildBankItemText(tab, slot, link)` caches by
link under `"guild:" .. link` (`C_TooltipInfo.GetGuildBankItem` on retail, the scan tooltip's
`SetGuildBankItem` on Classic). A sparse retail tooltip is recorded and resolves as a bag item's; a
resolution recalculates the guild bank too while it is open (`bags/Rederive { guild }`).
guild-bank.md §3.

## 4. Coverage

`spec/tooltip_spec.lua` ("TOOLTIP_DATA_UPDATE resolution"): records the instance map,
invalidates + recalculates the bags on resolution, re-scans warm on next lookup, ignores
unknown/`nil` ids, gates the bank refresh on `addon.atBank`, keeps the maps 1:1 with the
cache across re-scan, asserts the bucket registers exactly once across repeated `Init`
(no handler leak), that the filter only admits recorded instance ids ("filters updates at
the door"), and that an item stops being tracked after three resolution re-scans ("stops
tracking an item after 3 resolution re-scans"). The spec reuses the real `Events`/`Context` modules when present (only
loading them when absent, to avoid double-`NewModule` collisions) and restores the two
overridden `Events` methods on teardown.

## 5. Line marks

Besides the joined text, each scan notes the whole left lines equal to `TOY` ("Toy"),
`ITEM_SPELL_KNOWN` ("Already known") or `ITEM_CONJURED` ("Conjured Item") as marks (`markLine`:
`toy`, `known`, `conjured`), cached with the text under the same key
(`self.marks`, kept 1:1 with `cache`: `RemoveFromCache` and `ClearCache` drop both) and returned as
the second value of `GetTooltipText`, `GetGuildBankItemText` and `GetMerchantItemText`. A
resolution re-scan replaces both. `toy` and `known` feed the search fields of those names
(search-indexing.md §12), `known` the vendor's Hide Known Items too (next-vendor.md §10b); `conjured` feeds the Food & Drink bar's Conjured Items First on every client (food-drink.md
§2, issue #1379; before it, only a Classic scan marked it) and the legacy auction house's answer. `ITEM_CONJURED` has no
color codes on any client, so the raw line is compared. On retail no line of the item a recipe makes marks anything (`nestedLines`: from the
`NestedBlock` line to the recipe's last `ItemSpellTriggerLearn` line, search-indexing.md §12); `ExtractRetail` and
`joinRetailLines` both read it. A bag slot's Classic scan also marks `limited` (`ITEM_DURATION_*`) and `wrapped` (`ITEM_WRAPPED_BY`), for the legacy auction house's answer (search-indexing.md §18), matched by a pattern made from each client's string, whose wording and word order differ by locale (`linePattern`: colors, `|4` plurals, frFR's `|2` article, positional arguments); retail's scan leaves them out, since its client answers for itself. Coverage: `spec/tooltip_spec.lua` ("line marks").

## 6. A scan made before the item's data loaded

Off retail nothing can replace a cached scan (no `TOOLTIP_DATA_UPDATE`), so `AttachItemInfo` drops one made during a cold read (`props.incomplete`), and the item's next read scans again: its bag read again, or a recalculation, which re-reads a cold item. Nothing off retail asks for that read when the data arrives. Retail keeps its path above. **Left as it is:** the guild bank's scan (`GetGuildBankItemText`) has the same gap on TBC and Mists, for a tab read after its load timeout; it costs that stack's tooltip search for the session, and it predates this. Coverage: `spec/refresh_pipeline_spec.lua` ("a tooltip scanned before the item's data loaded").
