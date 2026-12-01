local addonName = ... ---@type string

---@class BetterBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Sonata: AceModule
local sonata = addon:GetModule('Sonata')

---@class Constants: AceModule
local const = addon:GetModule('Constants')

---@class Events: AceModule
local events = addon:GetModule('Events')

---@class Database: AceModule
local database = addon:GetModule('Database')

---@class Tabs: AceModule
local tabs = addon:GetModule('Tabs')

---@class List: AceModule
local list = addon:GetModule('List')

---@class ItemBrowser: AceModule
local itemBrowser = addon:GetModule('ItemBrowser')

---@class PerfPane: AceModule
local perfPane = addon:GetModule('PerfPane')

---@class SimulatePane: AceModule
local simulatePane = addon:GetModule('SimulatePane')

---@class PixelPane: AceModule
local pixelPane = addon:GetModule('PixelPane')

---@class ItemProbe: AceModule
local itemProbe = addon:GetModule('ItemProbe')

---@class PerfSessions: AceModule
local perfSessions = addon:GetModule('PerfSessions')

---@class WindowModule: AceModule
local window = addon:GetModule('Window')

-- The debug window is a Flat window (window/window.lua) of a fixed size the player can move;
-- its tabs' contents fill the window's content box.
---@class DebugWindow: AceModule
---@field window BetterBagsWindow
---@field frame Frame
---@field rows number
---@field tabFrame Tab
---@field contentFrames any[]
local debugWindow = addon:NewModule('DebugWindow')

-- When the addon loaded (this file loads with it, at every login and reload): the dumps of one session share it.
local loadedAt = time()

local function sanitizeForDump(val, seen)
  seen = seen or {}
  local t = type(val)
  if t == "function" or t == "userdata" or t == "thread" then
    return nil
  end
  if t ~= "table" then
    return val
  end

  -- Detect UIObject or frame
  if val[0] and type(val[0]) == "userdata" then
    return nil
  end

  if seen[val] then
    return seen[val]
  end

  local copy = {}
  seen[val] = copy

  for k, v in pairs(val) do
    local sk = sanitizeForDump(k, seen)
    local sv = sanitizeForDump(v, seen)
    if sk ~= nil and sv ~= nil then
      copy[sk] = sv
    end
  end

  -- Strip metatables as they can't be saved
  setmetatable(copy, nil)

  return copy
end


-- probeItems adds to each dumped item what the client's APIs answered about it (debug/itemprobe.lua),
-- and returns the dump.
---@param dump table<string, table>
---@return table<string, table>
local function probeItems(dump)
  for _, item in pairs(dump) do
    if not item.isItemEmpty and item.bagid and item.slotid then
      item.apiProbe = itemProbe:Probe(item.bagid, item.slotid)
    end
  end
  return dump
end

---@param button BetterBagsDebugListButton
---@param elementData table
local function initDebugListItem(button, elementData)
  sonata:SetTextRole(button.RowNumber, "BodyLarge")
  sonata:SetTextRole(button.Category, "Title")
  sonata:SetTextRole(button.Message, "Title")
  button.RowNumber:SetText(format("%s", elementData.row))
  button.Category:SetText(elementData.title)
  button.Category:SetPoint("LEFT", button.RowNumber, "RIGHT", 10, 0)
  button.Message:SetText(elementData.message)
  button.Message:SetPoint("LEFT", button.Category, "RIGHT", 10, 0)
end

---@param ctx Context
function debugWindow:Create(ctx)
  self.cells = {}
  self.rows = 0
  self.provider = CreateDataProvider()
  self.window = window:Create({
    Kind = "Flat",
    Name = "BetterBagsDebugWindow",
    -- Above BetterBags Next's panels (HIGH), which it is used beside while profiling.
    Strata = "DIALOG",
    Title = "BetterBags Debug Window",
    SizeMode = function() return "window" end,
    Resizable = false,
    Fade = function() return false end,
    CloseClicks = { "LeftButtonUp", "RightButtonUp" },
    -- Left click turns debug mode off (closing the window); right click clears the log.
    OnClose = function(ectx, button)
      if button == "RightButton" then
        events:SendMessage(ectx, 'debug/ClearLog')
      else
        database:SetDebugMode(false)
        events:SendMessage(ectx, 'config/DebugMode', false)
      end
    end,
  })
  self.frame = self.window.frame
  self.frame:SetSize(800, 600)

  -- Create tab frame
  self.tabFrame = tabs:Create(self.frame)
  -- Shift tabs right to align with frame edge
  self.tabFrame.frame:ClearAllPoints()
  self.tabFrame.frame:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", 10, 2)
  self.tabFrame.frame:SetPoint("TOPRIGHT", self.frame, "BOTTOMRIGHT", 0, 2)
  self.tabFrame:SetClickHandler(function(_, id, button)
    if button == "LeftButton" then
      self:SwitchTab(id)
      return true
    end
    return false
  end)

  -- Add default "Debug Log", "Items", "Dump", "Performance", "Simulate" and "Pixels" tabs
  self.tabFrame:AddTab(ctx, "Debug Log")
  self.tabFrame:AddTab(ctx, "Items")
  self.tabFrame:AddTab(ctx, "Dump")
  self.tabFrame:AddTab(ctx, "Performance")
  self.tabFrame:AddTab(ctx, "Simulate")
  self.tabFrame:AddTab(ctx, "Pixels")
  self.tabFrame:SetTabByIndex(ctx, 1)

  -- Create content frames for each tab
  self.contentFrames = {}
  self.contentFrames[1] = self:CreateDebugLogFrame()
  self.contentFrames[2] = self:CreateItemsFrame()
  self.contentFrames[3] = self:CreateDumpFrame()
  self.contentFrames[4] = self:CreatePerformanceFrame()
  self.contentFrames[5] = self:CreateSimulateFrame()
  self.contentFrames[6] = self:CreatePixelsFrame()

  events:GroupBucketEvent({}, {'debug/LogAdded'}, function()
    self.contentFrames[1]:InsertTable(self.cells)
    self.contentFrames[1]:ScrollToEnd()
    wipe(self.cells)
  end)

  events:RegisterMessage('config/DebugMode', function(ectx, enabled)
    if enabled then
      self.window:Show(ectx)
    else
      self.window:Hide(ectx)
    end
  end)

  -- The pixel check run in game (debug/pixelaudit.lua) found parts off the grid: its log pops up.
  events:RegisterMessage('pixelAudit/Found', function(ectx)
    self:ShowPixels(ectx)
  end)

  events:RegisterMessage('debug/ClearLog', function()
    self.contentFrames[1]:Wipe()
    self.cells = {}
    self.rows = 0
  end)

  if database:GetDebugMode() then
    self.window:Show(ctx)
  end
  self:AddLogLine(ctx, "Debug", "debug window created")
end

---@param ctx Context
---@param title string
---@param message? string
function debugWindow:AddLogLine(ctx, title, message)
  if not self.frame:IsVisible() then
    return
  end
  table.insert(self.cells, {
    row=self.rows,
    title=title,
    message=message
  })
  self.rows = self.rows + 1
  events:SendMessage(ctx, 'debug/LogAdded')
end

---CreateDebugLogFrame creates the frame for the debug log tab.
---@return ListFrame
function debugWindow:CreateDebugLogFrame()
  local box = self.window.content
  local frame = list:Create(box)
  frame.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  frame.frame:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
  frame:SetupDataSource("BetterBagsDebugListButton", initDebugListItem, function()end)
  return frame
end

---CreateItemsFrame creates the frame for the Items tab.
---@return ItemBrowserFrame
function debugWindow:CreateItemsFrame()
  local box = self.window.content
  local frame = itemBrowser:Create(box)
  frame:GetFrame():SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  frame:GetFrame():SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
  frame:Hide() -- Hide by default as Debug Log is the initial tab
  return frame
end

---CreateDumpFrame creates the frame for the Dump tab.
---@return Frame
function debugWindow:CreateDumpFrame()
  local box = self.window.content
  local f = CreateFrame("Frame", nil, box)
  f:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  f:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
  f:Hide()

  -- Add title and description
  local title = sonata:CreateText(f, "Title")
  title:SetPoint("TOPLEFT", 20, -20)
  title:SetText("Debug Data Dump")

  local desc = sonata:CreateText(f, "Body")
  desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
  desc:SetWidth(760)
  desc:SetJustifyH("LEFT")
  desc:SetText("Dump your current full backpack item data to saved variables, with what the game returned for each item, your worn gear, your character, every bag's name and your equipment sets; at a bank, the bank's items too. Each dump's equipment sets are also stored beside the earlier dumps', across characters. This data will be serialized into the WTF folder configuration, which can be extracted and used as a test harness.")

  -- Status Label
  local status = sonata:CreateText(f, "Field")
  status:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -30)
  f.status = status

  -- Function to update status text
  function f.Update()
    local dump = database:GetDebugBackpackDump()
    local count = 0
    if dump then
      for _ in pairs(dump) do
        count = count + 1
      end
    end
    status:SetText(format("Current Dumped Items Count: %d · Equipment set captures: %d", count,
      #database:GetDebugEquipmentSets()))
    local loads = perfSessions:GetArmedLoads()
    if loads > 0 then
      f.diagnosticsStatus:SetText(format("Diagnostics armed: the next %d loads will be captured.", loads))
    else
      f.diagnosticsStatus:SetText("Diagnostics not armed.")
    end
  end

  -- Dump Button
  local dumpButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  dumpButton:SetSize(200, 35)
  dumpButton:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -20)
  dumpButton:SetText("Dump Backpack Items")
  f.dumpButton = dumpButton

  addon.SetScript(dumpButton, "OnClick", function(_ctx)
    local itemsModule = addon:GetModule("Items")
    local slotInfo = itemsModule.slotInfo and itemsModule.slotInfo[const.BAG_KIND.BACKPACK]
    local backpackItems = slotInfo and slotInfo.itemsBySlotKey
    if backpackItems then
      local sanitized = sanitizeForDump(backpackItems)
      probeItems(sanitized)
      local extras = {
        player = itemProbe:Player(),
        equipped = itemProbe:ProbeEquipment(),
        bagNames = itemProbe:BagNames(),
        equipmentSets = itemProbe:EquipmentSets(),
        -- WoW: Forever's gamepad interface: its style, Blizzard's window list and cursor, each bag window's state
        -- (integrations/gamepad.lua, which loads after this file).
        gamepad = addon:GetModule('Gamepad'):Dump(),
        -- The quest log's objectives as the client answered them, and the item names read from them
        -- (data/questitems.lua, quest-items.md).
        questItems = addon:GetModule('QuestItems'):Dump(),
        -- The hunter pet and what decides the dimming for Feed Pet (issue #1385).
        pet = itemProbe:Pet(),
        -- GW2_UI's character window, when Character Panel follows it in place of Blizzard's (integrations/gw2ui.lua,
        -- interaction-bags.md §6b).
        gw2ui = addon:GetModule('GW2UI'):Dump(),
        -- Which buttons BetterBags' Masque groups contain, and which of them a theme without Masque takes out
        -- (integrations/masque.lua, issue #1355).
        masque = addon:GetModule('Masque'):Dump(),
      }
      -- The bank's items exist only while it is open.
      local bankInfo = itemsModule.slotInfo[const.BAG_KIND.BANK]
      if addon.atBank and bankInfo and bankInfo.itemsBySlotKey then
        extras.bank = probeItems(sanitizeForDump(bankInfo.itemsBySlotKey))
      end
      local client = itemProbe:Client()
      database:SetDebugBackpackDump(sanitized, client, extras)
      -- Kept beside earlier dumps' sets, whoever took them (issue #1333).
      database:AddDebugEquipmentSets({
        time = time(),
        loaded = loadedAt,
        character = extras.player.fullName,
        realm = GetRealmName(),
        profile = database:GetCurrentProfileName(),
        client = client,
        sets = extras.equipmentSets,
      })
      f.Update()
      print("BetterBags: Dumped backpack items to saved variables!")
    else
      print("BetterBags Error: Backpack items not loaded or unavailable!")
    end
  end)

  -- Clear Button
  local clearButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  clearButton:SetSize(200, 35)
  clearButton:SetPoint("LEFT", dumpButton, "RIGHT", 20, 0)
  clearButton:SetText("Clear Dumped Data")
  f.clearButton = clearButton

  addon.SetScript(clearButton, "OnClick", function(_ctx)
    database:SetDebugBackpackDump({})
    database:ClearDebugEquipmentSets()
    f.Update()
    print("BetterBags: Cleared dumped backpack items!")
  end)

  -- A diagnostics run (PerfSessions:ArmDiagnostics): one play session that answers every open
  -- in-game question.
  local diagnosticsButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  diagnosticsButton:SetSize(200, 35)
  diagnosticsButton:SetPoint("TOPLEFT", dumpButton, "BOTTOMLEFT", 0, -30)
  diagnosticsButton:SetText("Capture Diagnostics")
  f.diagnosticsButton = diagnosticsButton

  f.diagnosticsStatus = sonata:CreateText(f, "Field")
  f.diagnosticsStatus:SetPoint("LEFT", diagnosticsButton, "RIGHT", 20, 0)

  local diagnosticsHelp = sonata:CreateText(f, "Body")
  diagnosticsHelp:SetPoint("TOPLEFT", diagnosticsButton, "BOTTOMLEFT", 0, -10)
  diagnosticsHelp:SetWidth(760)
  diagnosticsHelp:SetJustifyH("LEFT")
  diagnosticsHelp:SetText("Capture Diagnostics records your next two loads with the profiler: quit and start the game, then /reload. Each capture stops by itself a minute after you enter the world.")

  addon.SetScript(diagnosticsButton, "OnClick", function(_ctx)
    perfSessions:ArmDiagnostics()
    f.Update()
    print("BetterBags: Diagnostics armed. Quit and start the game, then /reload.")
  end)

  return f
end

---CreatePerformanceFrame creates the profiler's Performance tab.
---@return PerfPaneFrame
function debugWindow:CreatePerformanceFrame()
  local box = self.window.content
  local pane = perfPane:Create(box)
  pane.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  pane.frame:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
  pane:Hide()
  return pane
end

---CreateSimulateFrame creates the event simulator's Simulate tab.
---@return SimulatePaneFrame
function debugWindow:CreateSimulateFrame()
  local box = self.window.content
  local pane = simulatePane:Create(box)
  pane.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  pane.frame:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
  pane:Hide()
  return pane
end

---CreatePixelsFrame creates the pixel check's Pixels tab.
---@return PixelPaneFrame
function debugWindow:CreatePixelsFrame()
  local box = self.window.content
  local pane = pixelPane:Create(box)
  pane.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  pane.frame:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
  pane:Hide()
  return pane
end

---ShowPixels opens the window on the Pixels tab, turning debug mode on as /bbdb does when it is off.
---@param ctx Context
function debugWindow:ShowPixels(ctx)
  if not database:GetDebugMode() then
    database:SetDebugMode(true)
    events:SendMessage(ctx, 'config/DebugMode', true)
  end
  self.tabFrame:SetTabByIndex(ctx, 6)
  self:SwitchTab(6)
end

---SwitchTab switches to the specified tab.
---@param tabId number
function debugWindow:SwitchTab(tabId)
  for id, frame in pairs(self.contentFrames) do
    if id == tabId then
      frame:Show()
      if id >= 2 then
        frame:Update()
      end
    else
      frame:Hide()
    end
  end
end