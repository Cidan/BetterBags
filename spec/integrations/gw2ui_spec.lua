-- gw2ui_spec.lua -- The GW2_UI integration (integrations/gw2ui.lua, .claude/rules/interaction-bags.md §6b): with GW2_UI's
-- character window in use, Character Panel follows that window on the tabs that stand in for Blizzard's Character panel's,
-- over the GW2_UI stand-in made from its source (spec/helpers/gw2ui.lua). Asked: "can you add gw2 ui support for this as
-- well?" (#1378).
local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

LoadBetterBagsModule("core/context.lua")

local createdStubs = {}
local function trackStub(name)
  local mod, created = StubBetterBagsModule(name)
  if created then table.insert(createdStubs, name) end
  return mod
end

local events = trackStub("Events")
local GW2 = dofile("spec/helpers/gw2ui.lua")

local replaced = {}
local function override(tbl, key, value)
  table.insert(replaced, { tbl, key, rawget(tbl, key) })
  tbl[key] = value
end

describe("the GW2_UI integration", function()
  local gw2ui, gw2, calls, registered, timers, delays

  before_each(function()
    calls, registered, timers, delays = {}, {}, {}, {}
    override(addon, "CharacterPanelOpened", function() table.insert(calls, "opened") return "opened" end)
    override(addon, "CharacterPanelClosed", function() table.insert(calls, "closed") return "closed" end)
    override(addon, "ReplaceCharacterPanel", function() table.insert(calls, "replaced") end)
    override(events, "RegisterEvent", function(_, name, fn)
      registered[name] = registered[name] or {}
      table.insert(registered[name], fn)
    end)
    override(_G, "C_Timer", setmetatable({ After = function(delay, fn)
      table.insert(timers, fn)
      table.insert(delays, delay)
    end }, { __index = _G.C_Timer }))
    override(_G, "GW2_ADDON", nil)
    override(_G, "GwCharacterWindow", nil)
    ResetModuleStub("GW2UI", "integrations/gw2ui.lua")
    LoadBetterBagsModule("integrations/gw2ui.lua")
    gw2ui = addon:GetModule("GW2UI")
  end)

  after_each(function()
    if gw2 then gw2:Restore() end
    gw2 = nil
    for i = #replaced, 1, -1 do replaced[i][1][replaced[i][2]] = replaced[i][3] end
    replaced = {}
  end)

  teardown(function()
    ResetModuleStub("GW2UI", "integrations/gw2ui.lua")
    for i = #createdStubs, 1, -1 do ResetModuleStub(createdStubs[i]) end
  end)

  local function fire(name)
    for _, fn in ipairs(registered[name] or {}) do fn({}) end
  end

  local function runTimers()
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
  end

  local function since(n)
    local out = {}
    for i = n + 1, #calls do table.insert(out, calls[i]) end
    return out
  end

  -- enable enables the integration and runs the next frame, on which it looks for the window.
  local function enable()
    local state = gw2ui:Enable()
    runTimers()
    return state
  end

  it("does nothing without GW2_UI", function()
    assert.are.equal("not loaded", gw2ui:Enable())
    assert.are.same({}, calls)
    assert.are.same({}, registered)
    assert.are.same({}, timers)
  end)

  it("follows GW2_UI's window on the Character panel's tabs, and not on its others", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    gw2:Load()
    assert.are.equal("waiting", enable())
    assert.are.equal("attached", gw2ui.state)
    assert.are.same({ "replaced" }, calls, "Blizzard's Character panel no longer counts")
    gw2:Open("paperdoll")
    assert.are.same({ "opened" }, since(1))
    gw2:Open("reputation")
    gw2:Open("currency")
    assert.are.same({ "opened" }, since(1), "a tab switch within the Character panel's tabs changes nothing")
    gw2:Open("professions")
    assert.are.same({ "opened", "closed" }, since(1), "professions is a window of its own in Blizzard's interface")
    gw2:Open("reputation")
    assert.are.same({ "opened", "closed", "opened" }, since(1))
    gw2:Open(nil)
    assert.are.same({ "opened", "closed", "opened", "closed" }, since(1))
  end)

  it("opens nothing for its window opened on another tab", function()
    gw2 = GW2.New({ tabs = GW2.TABS.forever })
    gw2:Load()
    enable()
    gw2:Open("spellbook")
    gw2:Open("talents")
    gw2:Open(nil)
    assert.are.same({ "replaced" }, calls)
    gw2:Open("statistics")
    assert.are.same({ "replaced", "opened" }, calls, "WoW: Forever's Character panel has a Statistics tab")
  end)

  -- Found by the bug review: no spec attached to a window already open.
  it("opens the backpack for a window already open on a Character panel tab as it attaches", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    gw2:Load()
    gw2:Open("currency")
    enable()
    assert.are.same({ "replaced", "opened" }, calls)
  end)

  -- A movie hides UIParent (MovieFrameMixin:OnShow), the window's parent, and shows it again: every own flag stays set.
  it("neither closes nor opens as only the window's parent hides it and shows it again", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    gw2:Load()
    enable()
    gw2:Open("paperdoll")
    local n = #calls
    gw2:SetParentShown(false)
    gw2:SetParentShown(true)
    assert.are.same({}, since(n))
    gw2:Open(nil)
    assert.are.same({ "closed" }, since(n))
  end)

  -- Wrath and Mists make GwCurrencyDetailsFrame inside the currency tab (GwCurrencyFrame); only the tab counts.
  it("counts the window's tabs, not a frame of the same name inside one", function()
    gw2 = GW2.New({ tabs = GW2.TABS.wrath })
    gw2:Load()
    enable()
    gw2:Open("spellbook")
    gw2:Open("pvp")
    assert.are.same({ "replaced" }, calls, "Wrath's PvP is a window of its own in Blizzard's interface")
    gw2:Open("currency")
    assert.are.same({ "replaced", "opened" }, calls)
  end)

  it("follows a window GW2_UI makes after BetterBags enables", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    assert.are.equal("waiting", enable())
    assert.are.same({}, calls)
    gw2:Load()
    assert.are.same({ "replaced" }, calls)
    gw2:Open("paperdoll")
    assert.are.same({ "replaced", "opened" }, calls)
  end)

  -- Found by the bug review: on WoW: Forever, GW2_UI's professions tab loads Blizzard_Professions, whose ADDON_LOADED
  -- has AceAddon enable BetterBags part way through GW.LoadCharacter when GW2_UI's login runs first; attached then, only
  -- the Character tab existed.
  it("follows every tab of a window GW2_UI is still making as BetterBags enables", function()
    gw2 = GW2.New({ tabs = GW2.TABS.forever, onTab = function(index)
      if index == 4 then gw2ui:Enable() end
    end })
    gw2:Load()
    runTimers()
    gw2:Open("reputation")
    assert.are.same({ "replaced", "opened" }, calls)
  end)

  -- GW2_UI's login in a fight queues GW.LoadCharacter by the function it was then (GW.CombatQueue), run by a 0.1 s ticker
  -- after the fight, not on PLAYER_REGEN_ENABLED: queued before BetterBags hooks it, the hook never runs, so after each
  -- fight the window is looked for until it is made. Found by the bug review: one look on the next frame came before the
  -- ticker.
  it("follows a window GW2_UI makes once a fight ends, queued before or after BetterBags enables", function()
    for _, queuedFirst in ipairs({ true, false }) do
      calls, timers = {}, {}
      gw2 = GW2.New({ tabs = GW2.TABS.mainline })
      override(_G, "InCombatLockdown", function() return gw2.inCombat end)
      gw2.inCombat = true
      if queuedFirst then gw2:Load() end
      assert.are.equal("waiting", enable())
      if not queuedFirst then gw2:Load() end
      gw2:EndCombat()
      fire("PLAYER_REGEN_ENABLED")
      runTimers()
      runTimers()
      assert.are.same({}, calls, "the ticker has not run yet")
      gw2:Tick()
      -- Queued after BetterBags hooked it, the queue runs the hooked function: followed at once.
      assert.are.same(queuedFirst and {} or { "replaced" }, calls, "as the ticker runs it")
      runTimers()
      assert.are.same({ "replaced" }, calls, queuedFirst and "queued first" or "hooked first")
      gw2:Open("paperdoll")
      assert.are.same({ "replaced", "opened" }, calls)
      gw2:Restore()
      ResetModuleStub("GW2UI", "integrations/gw2ui.lua")
      LoadBetterBagsModule("integrations/gw2ui.lua")
      gw2ui = addon:GetModule("GW2UI")
      registered = {}
    end
  end)

  -- GW2_UI's login queues other calls before its window's (5 run a tick): the looks go on across the ticks.
  it("follows a window queued behind other calls of GW2_UI's login", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    override(_G, "InCombatLockdown", function() return gw2.inCombat end)
    gw2.inCombat = true
    gw2:QueueOther(30)
    gw2:Load()
    enable()
    gw2:EndCombat()
    fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 6 do
      gw2:Tick()
      runTimers()
    end
    assert.are.equal("waiting", gw2ui.state, "30 calls ahead: six ticks")
    gw2:Tick()
    runTimers()
    assert.are.equal("attached", gw2ui.state)
  end)

  it("looks for the window after a fight for a while, and not in the next fight", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    enable()
    assert.are.same({ 0 }, delays, "on the next frame")
    delays = {}
    fire("PLAYER_REGEN_ENABLED")
    local looks = 0
    while #timers > 0 do
      looks = looks + 1
      runTimers()
    end
    assert.are.equal(39, looks, "40 looks in all, 0.25 s apart: one as the fight ends, 39 after")
    for _, delay in ipairs(delays) do
      assert.are.equal(0.25, delay)
    end
    fire("PLAYER_REGEN_ENABLED")
    override(_G, "InCombatLockdown", function() return true end)
    runTimers()
    assert.are.same({}, timers, "no look in a fight")
    assert.are.equal("waiting", gw2ui.state)
  end)

  it("leaves Blizzard's Character panel in use with GW2_UI's character tabs off", function()
    gw2 = GW2.New({ tabs = GW2.TABS.noCharacter })
    gw2:Load()
    enable()
    assert.are.equal("blizzard", gw2ui.state)
    gw2:Open("spellbook")
    assert.are.same({}, calls)
  end)

  it("hooks the window once", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    gw2:Load()
    enable()
    enable()
    assert.are.equal("attached", gw2ui:Attach())
    gw2:Open("paperdoll")
    assert.are.same({ "replaced", "opened" }, calls)
  end)

  -- What Update did, for a capture's call trace (data-driven.md).
  it("returns what each update did", function()
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    gw2:Load()
    enable()
    assert.are.equal("unchanged", gw2ui:Update({}))
    gw2:Open("paperdoll")
    assert.are.equal("unchanged", gw2ui:Update({}))
    gw2.window:Hide()
    assert.are.equal("closed", gw2ui:Update({}))
  end)

  -- For /bbdb's dump (debugDumpExtras.gw2ui): whether GW2_UI is loaded, whether its window is followed, and the window's
  -- and each followed tab's own shown flags.
  it("dumps what it follows", function()
    assert.are.same({ loaded = false, state = "not loaded" }, gw2ui:Dump())
    gw2 = GW2.New({ tabs = GW2.TABS.mainline })
    gw2:Load()
    enable()
    gw2:Open("reputation")
    assert.are.same({ loaded = true, state = "attached", open = true, window = true,
      tabs = { GwPaperDollDetailsFrame = false, GwReputationDetailsFrame = true, GwCurrencyDetailsFrame = false } },
      gw2ui:Dump())
  end)
end)
