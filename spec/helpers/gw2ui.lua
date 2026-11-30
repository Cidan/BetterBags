-- gw2ui.lua -- A stand-in for GW2_UI's character window, from its source (.libraries/GW2_UI, the Mortalknight/GW2_UI clone
-- install-deps.sh makes):
--   * GW2_ADDON, the addon's namespace (Core/init.lua: GW2_ADDON = GW).
--   * GW.LoadCharacter (Games/Shared/Character/windowBase.lua): in combat it queues itself by the function it is at that
--     moment (GW.CombatQueue:Queue, Core/API/utils.lua: run by a 0.1 s ticker that skips in combat, 5 entries a tick, not
--     on PLAYER_REGEN_ENABLED); else it makes GwCharacterWindow (parent UIParent, hidden) and one tab container per
--     enabled tab, each a child of the window with CharWindow (the window) and TabFrame set, loading each tab in turn
--     (on WoW: Forever the professions tab loads Blizzard_Professions, whose ADDON_LOADED can enable BetterBags part way
--     through: opts.onTab). GW2_UI calls it as GW.LoadCharacter(), a field read at the call (Core/GW2_ui.lua).
--   * The window's secure attribute handler (GW.BuildCharacterWindowAttributeChangedHandler): windowpanelopen set to a
--     tab's panel shows that tab's container, then hides every other container, then shows the window when it is not
--     visible; set to nil, it hides the window and leaves the containers as they are.
-- The frame mock runs no script on Show and Hide, so the stand-in runs OnShow and OnHide itself where the client would:
-- after each Show or Hide, for every frame of the window whose visibility (its own flag and its parents') changed.
--
-- local gw2 = dofile("spec/helpers/gw2ui.lua").New({ tabs = { { name = "GwPaperDollDetailsFrame", panel = "paperdoll" } } })
-- gw2:Load() makes the window as GW2_UI does at login; gw2:Tick() runs one tick of GW.CombatQueue's ticker, and
-- gw2:QueueOther(n) queues other calls ahead of it;
-- gw2:Open(panel) sets windowpanelopen; gw2:SetParentShown(shown) hides or shows the window's parent (a movie hides
-- UIParent); gw2:Restore() puts back every global it set.

local GW2 = {}

---@class GW2StandInTab
---@field name string The container's global name (windowsList FrameName).
---@field panel string The windowpanelopen value that shows it.
---@field children? string[] Global names of frames made inside it (Wrath's GwCurrencyDetailsFrame in GwCurrencyFrame).

---@param opts {tabs: GW2StandInTab[], parent?: Frame, onTab?: fun(index: number)}
function GW2.New(opts)
  local gw2 = { tabs = opts.tabs, parent = opts.parent or CreateFrame("Frame"), saved = {}, frames = {}, queue = {},
    inCombat = false, containers = {}, onTab = opts.onTab }

  function gw2:setGlobal(name, value)
    table.insert(self.saved, { name, rawget(_G, name) })
    _G[name] = value
  end

  -- named makes a named frame, which the frame mock makes a global as the client does, the global's value before kept.
  function gw2:named(frameType, name, parent)
    table.insert(self.saved, { name, rawget(_G, name) })
    local frame = CreateFrame(frameType, name, parent)
    _G[name] = frame
    return frame
  end

  function gw2:Restore()
    for i = #self.saved, 1, -1 do
      _G[self.saved[i][1]] = self.saved[i][2]
    end
    self.saved = {}
  end

  -- setShown shows or hides a frame, then runs OnShow or OnHide for each frame of the window whose visibility changed,
  -- parents first.
  function gw2:setShown(frame, shown)
    local before = {}
    for i, f in ipairs(self.frames) do before[i] = f:IsVisible() end
    if shown then frame:Show() else frame:Hide() end
    for i, f in ipairs(self.frames) do
      local now = f:IsVisible()
      if now ~= before[i] then
        local script = f:GetScript(now and "OnShow" or "OnHide")
        if script then script(f) end
      end
    end
  end

  local api = {}
  gw2.api = api
  function api.LoadCharacter()
    if gw2.inCombat then
      table.insert(gw2.queue, api.LoadCharacter)
      return
    end
    if _G.GwCharacterWindow ~= nil then
      return
    end
    local window = gw2:named("Frame", "GwCharacterWindow", gw2.parent)
    window:Hide()
    gw2.window = window
    gw2.frames = { gw2.parent, window }
    for index, tab in ipairs(gw2.tabs) do
      local container = gw2:named("Frame", tab.name, window)
      container.CharWindow = window
      container.TabFrame = CreateFrame("Button", nil, window)
      gw2.containers[tab.panel] = container
      table.insert(gw2.frames, container)
      for _, childName in ipairs(tab.children or {}) do
        local child = gw2:named("Frame", childName, container)
        table.insert(gw2.frames, child)
      end
      if gw2.onTab then gw2.onTab(index) end
    end
  end
  gw2:setGlobal("GW2_ADDON", api)

  -- Load runs GW.LoadCharacter as GW2_UI's login does.
  function gw2:Load()
    api.LoadCharacter()
  end

  -- QueueOther queues n of the other calls GW2_UI's login queues in a fight (GW.CombatQueue:Queue, one per key).
  function gw2:QueueOther(n)
    for _ = 1, n do table.insert(self.queue, function() end) end
  end

  -- EndCombat ends the fight; GW.CombatQueue runs what it queued at its ticker's next tick (Tick).
  function gw2:EndCombat()
    self.inCombat = false
  end

  -- Tick runs one tick of GW.CombatQueue's ticker: nothing in combat, else up to 5 queued entries in order.
  function gw2:Tick()
    if self.inCombat then return end
    for _ = 1, 5 do
      local fn = table.remove(self.queue, 1)
      if fn == nil then return end
      fn()
    end
  end

  -- Open sets windowpanelopen, as the window's secure attribute handler applies it.
  ---@param panel? string
  function gw2:Open(panel)
    local window = self.window
    if panel == nil then
      self:setShown(window, false)
      return
    end
    local selected = self.containers[panel]
    assert(selected, "no tab for " .. panel)
    self:setShown(selected, true)
    for _, container in pairs(self.containers) do
      if container ~= selected then
        self:setShown(container, false)
      end
    end
    if not window:IsVisible() then
      self:setShown(window, true)
    end
  end

  -- SetParentShown hides or shows the window's parent, its own flag and its tabs' kept.
  function gw2:SetParentShown(shown)
    self:setShown(self.parent, shown)
  end

  return gw2
end

-- The tabs GW2_UI makes on each client (Games/*/Character/windowManager.lua, windowsList), every window setting on.
GW2.TABS = {
  mainline = {
    { name = "GwPaperDollDetailsFrame", panel = "paperdoll" },
    { name = "GwProfessionsDetailsFrame", panel = "professions" },
    { name = "GwCurrencyDetailsFrame", panel = "currency" },
    { name = "GwReputationDetailsFrame", panel = "reputation" },
  },
  forever = {
    { name = "GwPaperDollDetailsFrame", panel = "paperdoll" },
    { name = "GwSpellbookFrame", panel = "spellbook" },
    { name = "GwTalentsFrame", panel = "talents" },
    { name = "GwProfessionsDetailsFrame", panel = "professions" },
    { name = "GwReputationDetailsFrame", panel = "reputation" },
    { name = "GwCurrencyDetailsFrame", panel = "currency" },
    { name = "GwStatisticsDetailsFrame", panel = "statistics" },
  },
  wrath = {
    { name = "GwPaperDollDetailsFrame", panel = "paperdoll" },
    { name = "GwReputationDetailsFrame", panel = "reputation" },
    { name = "GwTalentsFrame", panel = "talents" },
    { name = "GwSpellbookFrame", panel = "spellbook" },
    { name = "GwGlyphsFrame", panel = "glyphes" },
    -- Games/Wrath/Character/currency.lua makes GwCurrencyDetailsFrame inside its tab.
    { name = "GwCurrencyFrame", panel = "currency", children = { "GwCurrencyDetailsFrame" } },
    { name = "GwPvpFrame", panel = "pvp" },
  },
  -- GW2_UI's character window setting off: only the spellbook and talents tabs (GW.settings.windows[v.window].enabled).
  noCharacter = {
    { name = "GwTalentsFrame", panel = "talents" },
    { name = "GwSpellbookFrame", panel = "spellbook" },
  },
}

return GW2
