local addonName = ... ---@type string

---@class BetterBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Events: AceModule
local events = addon:GetModule('Events')

---@class Context: AceModule
local context = addon:GetModule('Context')

-- GW2UI is the GW2_UI integration (Mortalknight's GW2_UI, .claude/rules/interaction-bags.md §6b): with GW2_UI's character
-- window in use, it stands in for Blizzard's Character panel, and Character Panel follows it. GW2_UI shows that window
-- (GwCharacterWindow) in place of CharacterFrame, hides CharacterFrame whenever it shows, and binds the Character Info key
-- to its own window, so Blizzard's panel neither shows nor hides as the player opens and closes GW2_UI's.
---@class GW2UI: AceModule
---@field window? Frame GwCharacterWindow, once followed.
---@field tabs? Frame[] Its tabs that stand in for the Character panel's, once followed.
---@field open boolean Whether the window was open on one of those tabs at the last Update.
---@field enabled? boolean Enable ran with GW2_UI loaded.
---@field state string What Enable and Attach found: "not loaded", "waiting", "blizzard" or "attached".
local gw2ui = addon:NewModule('GW2UI')
gw2ui.open = false
gw2ui.state = "not loaded"

-- The tabs of GW2_UI's character window that stand in for the tabs of Blizzard's Character panel (CHARACTERFRAME_SUBFRAMES:
-- Character, Reputation, Currency, and WoW: Forever's Statistics; Skills, Honor and the pet are pages of GW2_UI's
-- Character tab), by their global names (windowsList FrameName, Games/*/Character/windowManager.lua): currency's is
-- GwCurrencyDetailsFrame on retail and WoW: Forever, GwCurrencyFrame on Wrath and Mists of Pandaria. The spellbook,
-- talents, glyphs, professions and Wrath's PvP tabs are windows of their own in Blizzard's interface, and are not followed.
local CHARACTER_TABS = { "GwPaperDollDetailsFrame", "GwReputationDetailsFrame", "GwCurrencyDetailsFrame", "GwCurrencyFrame",
  "GwStatisticsDetailsFrame" }

-- Attach follows GW2_UI's character window once it exists: its show and hide, and those of each tab that stands in for one
-- of the Character panel's, which GW2_UI's secure attribute handler shows and hides as the player switches tabs. A frame
-- counts as a tab only with its CharWindow set to the window (GW.LoadCharacter): Wrath and Mists of Pandaria make a
-- GwCurrencyDetailsFrame inside their currency tab. With GW2_UI's character tab off (GW.settings.windows.character), the
-- window has none of these tabs, GW2_UI leaves Blizzard's panel in use, and so does BetterBags. It returns the state it
-- found: "attached", "blizzard" or "waiting" (no window yet).
---@return string
function gw2ui:Attach()
  if self.window ~= nil or self.state == "blizzard" then
    return self.state
  end
  local window = _G.GwCharacterWindow
  if window == nil then
    return "waiting"
  end
  local tabs = {}
  for _, name in ipairs(CHARACTER_TABS) do
    local tab = _G[name]
    if tab ~= nil and tab.CharWindow == window then
      table.insert(tabs, tab)
    end
  end
  if #tabs == 0 then
    self.state = "blizzard"
    return self.state
  end
  self.window, self.tabs, self.state = window, tabs, "attached"
  addon.ReplaceCharacterPanel()
  local function update(ctx) self:Update(ctx) end
  for _, frame in ipairs({ window, unpack(tabs) }) do
    addon.HookScript(frame, "OnShow", update)
    addon.HookScript(frame, "OnHide", update)
  end
  self:Update(context:New('GW2UI_Attach'))
  return self.state
end

-- Update reads whether GW2_UI's window is open on one of the Character panel's tabs, by the frames' own shown flags (a
-- parent's hide, a movie hiding UIParent, leaves them set), and calls addon.CharacterPanelOpened or
-- addon.CharacterPanelClosed when that changed. A switch between two of those tabs (the new one shown before the old one
-- hides) changes nothing. It returns "unchanged", or what the call returned.
---@param ctx Context
---@return string
function gw2ui:Update(ctx)
  local open = false
  if self.window:IsShown() then
    for _, tab in ipairs(self.tabs) do
      if tab:IsShown() then
        open = true
        break
      end
    end
  end
  if open == self.open then
    return "unchanged"
  end
  self.open = open
  if open then
    return addon.CharacterPanelOpened(ctx)
  end
  return addon.CharacterPanelClosed(ctx)
end

-- How often, and how many times, the window is looked for after a fight ends (LookAfterFight): 10 s in all.
local LOOK_INTERVAL, LOOKS = 0.25, 40

-- Enable follows GW2_UI's window when GW2_UI is loaded (GW2_ADDON, its namespace). GW2_UI makes the window in
-- GW.LoadCharacter at its login, before or after BetterBags enables. On WoW: Forever that call can enable BetterBags
-- part way through (its professions tab loads Blizzard_Professions, whose ADDON_LOADED has AceAddon enable addons once
-- logged in), so Enable looks for the window on the next frame, once GW.LoadCharacter is done, and after each
-- GW.LoadCharacter. Logged in during a fight, GW2_UI queues that call (GW.CombatQueue) by the function it was then, which
-- may be the one BetterBags did not hook, and runs it from a ticker once the fight is over: so after each fight Enable
-- looks for it a while (LookAfterFight). It returns "waiting", or "not loaded".
---@return string
function gw2ui:Enable()
  local gw = _G.GW2_ADDON
  if gw == nil or self.enabled then
    return self.state
  end
  self.state, self.enabled = "waiting", true
  hooksecurefunc(gw, "LoadCharacter", function() self:Attach() end)
  events:RegisterEvent('PLAYER_REGEN_ENABLED', function() self:LookAfterFight(LOOKS) end)
  C_Timer.After(0, function() self:Attach() end)
  return self.state
end

-- LookAfterFight looks for the window, then again every LOOK_INTERVAL while it is not found, out of combat, up to tries
-- times: GW.CombatQueue's ticker runs every 0.1 s out of combat, 5 queued entries a tick (Core/API/utils.lua), after
-- whatever else GW2_UI's login queued. It returns the state Attach found.
---@param tries number
---@return string
function gw2ui:LookAfterFight(tries)
  local state = self:Attach()
  if state == "waiting" and tries > 1 and not InCombatLockdown() then
    C_Timer.After(LOOK_INTERVAL, function() self:LookAfterFight(tries - 1) end)
  end
  return state
end

-- Dump returns what it follows, for /bbdb's dump (debugDumpExtras.gw2ui, data-driven.md): whether GW2_UI is loaded, the
-- state, and once attached whether the window counted as open, the window's own shown flag and each followed tab's.
---@return table
function gw2ui:Dump()
  local dump = { loaded = _G.GW2_ADDON ~= nil, state = self.state }
  if self.window ~= nil then
    dump.open = self.open
    dump.window = self.window:IsShown() and true or false
    dump.tabs = {}
    for _, tab in ipairs(self.tabs) do
      dump.tabs[tab:GetName()] = tab:IsShown() and true or false
    end
  end
  return dump
end
