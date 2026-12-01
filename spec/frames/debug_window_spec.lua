-- debug_window_spec.lua -- The /bbdb debug window's tabs (frames/debug.lua).

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

-- Earlier spec files stub or patch the shared Context and Events modules without restoring
-- them; these tests need real message delivery, so they load fresh copies.
local context = LoadFreshBetterBagsModule("Context", "core/context.lua")
local events = LoadFreshBetterBagsModule("Events", "core/events.lua")

-- Stub modules registered here are torn down again so later spec files can load the real
-- ones (AceAddon refuses to NewModule a name that already exists).
local createdStubs = {}
local function stubModule(name)
  local mod, created = StubBetterBagsModule(name)
  if created then
    table.insert(createdStubs, name)
  end
  return mod
end

local constants = stubModule("Constants")
local database = stubModule("Database")
local fonts = stubModule("Fonts")
fonts.UnitFrame12Yellow = fonts.UnitFrame12Yellow or CreateFont("BetterBagsDebugSpecYellow")
local tabs = stubModule("Tabs")
local list = stubModule("List")
local itemBrowser = stubModule("ItemBrowser")
local perfPane = stubModule("PerfPane")
local simulatePane = stubModule("SimulatePane")
local pixelPane = stubModule("PixelPane")
local itemsModule = stubModule("Items")
local perfSessions = stubModule("PerfSessions")
local gamepad = stubModule("Gamepad")
gamepad.Dump = gamepad.Dump or function() return { available = false } end
local questItems = stubModule("QuestItems")
questItems.Dump = questItems.Dump or function() return { enabled = false } end
local gw2ui = stubModule("GW2UI")
gw2ui.Dump = gw2ui.Dump or function() return { loaded = false, state = "not loaded" } end
local masque = stubModule("Masque")
masque.Dump = masque.Dump or function() return { loaded = false, usesMasque = true } end
perfSessions.GetArmedLoads = perfSessions.GetArmedLoads or function() return 0 end
perfSessions.ArmDiagnostics = perfSessions.ArmDiagnostics or function() end
ResetModuleStub("ItemProbe", "debug/itemprobe.lua")
LoadBetterBagsModule("debug/itemprobe.lua")
local itemProbe = addon:GetModule("ItemProbe")

local libWindow = LibStub:NewLibrary("LibWindow-1.1", 1) or LibStub("LibWindow-1.1")
libWindow.RegisterConfig = libWindow.RegisterConfig or function() end
libWindow.RestorePosition = libWindow.RestorePosition or function() end
libWindow.SavePosition = libWindow.SavePosition or function() end

LoadBetterBagsModule("render/render.lua")
LoadBetterBagsModule("render/drawable.lua")
LoadBetterBagsModule("sonata/engine.lua")
LoadBetterBagsModule("sonata/apply.lua")
LoadBetterBagsModule("sonata/decoration.lua")
LoadBetterBagsModule("window/window.lua")
ResetModuleStub("DebugWindow", "frames/debug.lua")
LoadBetterBagsModule("frames/debug.lua")

local debugWindow = addon:GetModule("DebugWindow")
local sonata = addon:GetModule("Sonata")
local render = addon:GetModule("Render")

describe("DebugWindow", function()
  local saved
  local tabNames
  local pane, simPane, pixPane, selected
  local debugMode, originalThemes

  local function override(tbl, key, value)
    table.insert(saved, { tbl, key, tbl[key] })
    tbl[key] = value
  end

  local function content()
    local c = { frame = CreateFrame("Frame"), updates = 0 }
    function c:Show() self.frame:Show() end
    function c:Hide() self.frame:Hide() end
    function c:IsShown() return self.frame:IsShown() end
    function c:Update() self.updates = self.updates + 1 end
    function c:GetFrame() return self.frame end
    function c:SetupDataSource(template, init) self.template, self.init = template, init end
    function c:InsertTable() end
    function c:ScrollToEnd() end
    function c:Wipe() end
    return c
  end

  before_each(function()
    saved = {}
    tabNames = {}
    events:Init()
    render:Init()
    originalThemes = sonata.themes
    sonata.themes = {}
    sonata:Init()
    assert(loadfile("sonata/themes/base.lua"))("BetterBags")
    assert(loadfile("sonata/themes/default.lua"))("BetterBags")
    debugMode = false
    override(database, "GetTheme", function() return "Default" end)
    override(database, "SetTheme", function() end)
    override(database, "SetDebugMode", function(_, enabled) debugMode = enabled end)
    sonata:ApplyTheme(context:New("Test"), "Default")
    local realCreateFrame = _G.CreateFrame
    override(_G, "CreateFrame", function(frameType, name, parent, template)
      local f = realCreateFrame(frameType, name, parent, template)
      if template == "DefaultPanelFlatTemplate" then
        function f:SetTitle(title) self._title = title end
        function f:SetMovable() end
        f.StartMoving = function() end
        f.StopMovingOrSizing = function() end
      end
      return f
    end)
    override(_G, "CreateDataProvider", function() return {} end)
    override(database, "GetDebugMode", function() return debugMode end)
    -- The equipment sets each dump keeps (issue #1333): none unless a test says so.
    override(database, "GetDebugEquipmentSets", function() return {} end)
    override(database, "AddDebugEquipmentSets", function() end)
    override(database, "ClearDebugEquipmentSets", function() end)
    override(database, "GetCurrentProfileName", function() return "Default" end)
    override(itemProbe, "EquipmentSets", function() return { sets = {} } end)
    override(tabs, "Create", function(_, parent)
      local t = { frame = CreateFrame("Frame", nil, parent) }
      function t:SetClickHandler(fn) self.click = fn end
      function t:AddTab(_, name) table.insert(tabNames, name) end
      function t:SetTabByIndex(_, index) selected = index end
      return t
    end)
    override(list, "Create", function() return content() end)
    override(itemBrowser, "Create", function() return content() end)
    override(perfPane, "Create", function()
      pane = content()
      return pane
    end)
    override(simulatePane, "Create", function()
      simPane = content()
      return simPane
    end)
    override(pixelPane, "Create", function()
      pixPane = content()
      return pixPane
    end)
    debugWindow:Create(context:New("Test"))
  end)

  after_each(function()
    for i = #saved, 1, -1 do
      saved[i][1][saved[i][2]] = saved[i][3]
    end
    sonata.themes = originalThemes
  end)

  teardown(function()
    ResetModuleStub("DebugWindow", "frames/debug.lua")
    for i = #createdStubs, 1, -1 do
      ResetModuleStub(createdStubs[i])
    end
  end)

  it("is a titled Flat window of a fixed size the player can move", function()
    local w = debugWindow.window
    assert.are.equal("Flat", w.kind)
    assert.are.equal(debugWindow.frame, w.frame)
    assert.are.equal("BetterBagsDebugWindow", w.frame:GetName())
    assert.are.equal("BetterBags Debug Window", w:GetTitle())
    assert.are.same({ 800, 600 }, { w.frame:GetWidth(), w.frame:GetHeight() })
    assert.is_false(w.frame._resizable)
    assert.is_true(w.frame._movable)
  end)

  -- Above BetterBags Next's panels (HIGH, next.md §3), which it is used beside while profiling.
  it("sits in the DIALOG strata, as the settings window does", function()
    assert.are.equal("DIALOG", debugWindow.window.frame:GetFrameStrata())
  end)

  it("puts every tab's content in the window's content box", function()
    local box = debugWindow.window.content
    for i = 1, 6 do
      local frame = debugWindow.contentFrames[i].frame or debugWindow.contentFrames[i]
      assert.are.same({ "TOPLEFT", box, "TOPLEFT", 0, 0 }, { frame:GetPoint(1) }, "tab " .. i)
      assert.are.same({ "BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0 }, { frame:GetPoint(2) }, "tab " .. i)
    end
  end)

  it("turns debug mode off on a left click of its close button, and clears the log on a right click", function()
    local received = {}
    events:RegisterMessage("config/DebugMode", function(_, enabled) table.insert(received, { "mode", enabled }) end)
    events:RegisterMessage("debug/ClearLog", function() table.insert(received, { "clear" }) end)
    local close = debugWindow.window.decoration:GetCloseButton()
    assert.are.same({ "LeftButtonUp", "RightButtonUp" }, close._registeredClicks)
    close:GetScript("OnClick")(close, "RightButton")
    assert.are.same({ { "clear" } }, received)
    close:GetScript("OnClick")(close, "LeftButton")
    assert.is_false(debugMode)
    assert.are.same({ "mode", false }, received[#received])
  end)

  it("shows and hides with debug mode, at once", function()
    events:SendMessage(context:New("Test"), "config/DebugMode", true)
    assert.is_true(debugWindow.frame:IsShown())
    assert.are.equal(1, debugWindow.frame:GetAlpha())
    events:SendMessage(context:New("Test"), "config/DebugMode", false)
    assert.is_false(debugWindow.frame:IsShown())
  end)

  -- The log's rows come from an XML template with client fonts; binding a row gives its text
  -- the text roles, so a theme restyles it.
  it("draws a log row's number, title and message with text roles", function()
    local log = debugWindow.contentFrames[1]
    assert.are.equal("BetterBagsDebugListButton", log.template)
    local row = CreateFrame("Button")
    for _, key in ipairs({ "RowNumber", "Category", "Message" }) do
      row[key] = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    end
    log.init(row, { row = 3, title = "Refresh", message = "swept the backpack" })
    assert.are.equal(sonata:GetTextFont("BodyLarge"), row.RowNumber:GetFontObject())
    assert.are.equal(sonata:GetTextFont("Title"), row.Category:GetFontObject())
    assert.are.equal(sonata:GetTextFont("Title"), row.Message:GetFontObject())
    assert.are.equal("3", row.RowNumber:GetText())
  end)

  -- A dump from the game settles what an API does (data-driven.md): each dumped item carries what
  -- the client's APIs answered about it (ItemProbe), and the dump says which client it came from.
  it("dumps each backpack item with what the client's APIs answered about it", function()
    local stored, client, extras
    override(database, "SetDebugBackpackDump", function(_, dump, c, e) stored, client, extras = dump, c, e end)
    override(itemProbe, "Player", function() return { level = { n = 1, 90 } } end)
    override(itemProbe, "ProbeEquipment", function() return { [15] = { equipmentSlot = 15 } } end)
    override(itemProbe, "BagNames", function() return { [0] = { name = "Backpack" } } end)
    override(itemProbe, "Pet", function() return { level = { n = 1, 58 } } end)
    override(database, "GetDebugBackpackDump", function() return stored or {} end)
    override(constants, "BAG_KIND", { BACKPACK = 0, BANK = 1 })
    override(itemsModule, "slotInfo", { [0] = { itemsBySlotKey = {
      ["0_1"] = { bagid = 0, slotid = 1, slotkey = "0_1", isItemEmpty = false, itemInfo = { itemID = 42 } },
      ["0_2"] = { bagid = 0, slotid = 2, slotkey = "0_2", isItemEmpty = true, itemInfo = {} },
    } }, [1] = { itemsBySlotKey = {
      ["6_1"] = { bagid = 6, slotid = 1, isItemEmpty = false, itemInfo = { itemID = 7 } },
    } } })
    override(addon, "atBank", false)
    override(itemProbe, "Probe", function(_, bag, slot) return { asked = bag .. "_" .. slot } end)
    override(itemProbe, "Client", function() return { version = "12.1.5" } end)
    override(gamepad, "Dump", function() return { available = true, on = true, shown = { "BetterBagsNextBackpack" } } end)
    override(questItems, "Dump", function() return { enabled = true, needed = { "Wolf Pelt" } } end)
    override(gw2ui, "Dump", function() return { loaded = true, state = "attached", open = false } end)
    override(masque, "Dump", function() return { loaded = true, theme = "elvui", usesMasque = false } end)
    local dump = debugWindow.contentFrames[3]
    dump.dumpButton:GetScript("OnClick")(dump.dumpButton)
    -- WoW: Forever's gamepad interface (integrations/gamepad.lua): what the gamepad support knows.
    assert.are.same({ available = true, on = true, shown = { "BetterBagsNextBackpack" } }, extras.gamepad)
    -- The quest log's objectives as the client answered them (data/questitems.lua, quest-items.md).
    assert.are.same({ enabled = true, needed = { "Wolf Pelt" } }, extras.questItems)
    -- GW2_UI's character window, when Character Panel follows it (integrations/gw2ui.lua, interaction-bags.md §6b).
    assert.are.same({ loaded = true, state = "attached", open = false }, extras.gw2ui)
    -- Which buttons BetterBags' Masque groups contain (integrations/masque.lua, issue #1355).
    assert.are.same({ loaded = true, theme = "elvui", usesMasque = false }, extras.masque)
    assert.are.same({ asked = "0_1" }, stored["0_1"].apiProbe)
    assert.are.equal(42, stored["0_1"].itemInfo.itemID, "the item as BetterBags read it, as before")
    assert.is_nil(stored["0_2"].apiProbe, "an empty slot has nothing to ask about")
    assert.are.same({ version = "12.1.5" }, client)
    -- What else one dump answers: the player values, the worn gear, every bag's name.
    assert.are.same({ level = { n = 1, 90 } }, extras.player)
    assert.are.same({ [15] = { equipmentSlot = 15 } }, extras.equipped)
    assert.are.same({ [0] = { name = "Backpack" } }, extras.bagNames)
    assert.is_nil(extras.bank, "the bank is not open")
    assert.are.same({ sets = {} }, extras.equipmentSets, "the character's equipment sets (ItemProbe:EquipmentSets)")
    assert.are.same({ level = { n = 1, 58 } }, extras.pet, "the hunter pet and the item context (ItemProbe:Pet, issue #1385)")
  end)

  -- Issue #1333: each dump keeps what it read of the character's equipment sets account wide, after those kept before,
  -- so dumps across a relog, a set deleted and another character answer whether a set keeps its ID.
  it("keeps each dump's equipment sets account wide, with who, where and when, until cleared", function()
    local history = {}
    override(database, "SetDebugBackpackDump", function() end)
    override(database, "GetDebugBackpackDump", function() return {} end)
    override(database, "GetDebugEquipmentSets", function() return history end)
    override(database, "AddDebugEquipmentSets", function(_, entry) table.insert(history, entry) end)
    override(database, "ClearDebugEquipmentSets", function() history = {} end)
    override(database, "GetCurrentProfileName", function() return "Not Max Level" end)
    override(itemProbe, "Player", function() return { fullName = { n = 2, "Someone", "Somewhere" } } end)
    override(itemProbe, "ProbeEquipment", function() return {} end)
    override(itemProbe, "BagNames", function() return {} end)
    override(itemProbe, "Client", function() return { version = "1.60.1", forever = true } end)
    override(itemProbe, "Probe", function() return {} end)
    local read = 0
    override(itemProbe, "EquipmentSets", function()
      read = read + 1
      return { ids = { n = 1, { read } } }
    end)
    override(_G, "GetRealmName", function() return "Somewhere" end)
    override(constants, "BAG_KIND", { BACKPACK = 0, BANK = 1 })
    override(itemsModule, "slotInfo", { [0] = { itemsBySlotKey = {} } })
    override(addon, "atBank", false)
    local dump = debugWindow.contentFrames[3]
    dump.dumpButton:GetScript("OnClick")(dump.dumpButton)
    dump.dumpButton:GetScript("OnClick")(dump.dumpButton)
    assert.are.equal(2, #history)
    assert.are.same({ ids = { n = 1, { 1 } } }, history[1].sets)
    assert.are.same({ ids = { n = 1, { 2 } } }, history[2].sets, "the second dump's, after the first")
    assert.are.equal("Not Max Level", history[1].profile)
    assert.are.same({ n = 2, "Someone", "Somewhere" }, history[1].character)
    assert.are.equal("Somewhere", history[1].realm)
    assert.are.same({ version = "1.60.1", forever = true }, history[1].client)
    assert.is_number(history[1].time)
    -- Found by the bug review: when the addon loaded tells a relog between two dumps apart.
    assert.is_number(history[1].loaded)
    assert.are.equal(history[1].loaded, history[2].loaded, "one load")
    assert.is_truthy(dump.status:GetText():find("Equipment set captures: 2", 1, true))
    dump.clearButton:GetScript("OnClick")(dump.clearButton)
    assert.are.same({}, history)
    assert.is_truthy(dump.status:GetText():find("Equipment set captures: 0", 1, true))
  end)

  it("dumps the bank's items with their answers while the bank is open", function()
    local extras
    override(database, "SetDebugBackpackDump", function(_, _, _, e) extras = e end)
    override(database, "GetDebugBackpackDump", function() return {} end)
    override(itemProbe, "Player", function() return {} end)
    override(itemProbe, "ProbeEquipment", function() return {} end)
    override(itemProbe, "BagNames", function() return {} end)
    override(itemProbe, "Client", function() return {} end)
    override(itemProbe, "Probe", function(_, bag, slot) return { asked = bag .. "_" .. slot } end)
    override(constants, "BAG_KIND", { BACKPACK = 0, BANK = 1 })
    override(itemsModule, "slotInfo", {
      [0] = { itemsBySlotKey = {} },
      [1] = { itemsBySlotKey = {
        ["6_1"] = { bagid = 6, slotid = 1, isItemEmpty = false, itemInfo = { itemID = 7 } },
        ["6_2"] = { bagid = 6, slotid = 2, isItemEmpty = true, itemInfo = {} },
      } },
    })
    override(addon, "atBank", true)
    local dump = debugWindow.contentFrames[3]
    dump.dumpButton:GetScript("OnClick")(dump.dumpButton)
    assert.are.same({ asked = "6_1" }, extras.bank["6_1"].apiProbe)
    assert.are.equal(7, extras.bank["6_1"].itemInfo.itemID)
    assert.is_nil(extras.bank["6_2"].apiProbe)
  end)

  -- One button starts a diagnostics run (PerfSessions:ArmDiagnostics); the tab says how many loads
  -- are left to capture.
  it("arms a diagnostics run from its button, and says how many loads are left", function()
    local armed = 0
    override(perfSessions, "ArmDiagnostics", function() armed = armed + 1 end)
    override(perfSessions, "GetArmedLoads", function() return armed > 0 and 2 or 0 end)
    override(database, "GetDebugBackpackDump", function() return {} end)
    local dump = debugWindow.contentFrames[3]
    dump.Update()
    assert.is_falsy(dump.diagnosticsStatus:GetText():find("2 loads", 1, true))
    dump.diagnosticsButton:GetScript("OnClick")(dump.diagnosticsButton)
    assert.are.equal(1, armed)
    assert.is_truthy(dump.diagnosticsStatus:GetText():find("2 loads", 1, true))
  end)

  it("has a Performance tab after the existing ones, then the Simulate and Pixels tabs", function()
    assert.are.same({ "Debug Log", "Items", "Dump", "Performance", "Simulate", "Pixels" }, tabNames)
  end)

  -- Asked: the pixel check run in game pops up its log when it finds something (debug/pixelaudit.lua).
  it("opens on the Pixels tab when the pixel check finds parts off the grid", function()
    local modes = {}
    events:RegisterMessage("config/DebugMode", function(_, enabled) table.insert(modes, enabled) end)
    assert.is_false(debugWindow.frame:IsShown())
    events:SendMessage(context:New("Test"), "pixelAudit/Found", { window = "Backpack" })
    assert.is_true(debugMode, "debug mode on, as /bbdb turns it on")
    assert.are.same({ true }, modes)
    assert.is_true(debugWindow.frame:IsShown())
    assert.are.equal(6, selected)
    assert.is_true(pixPane:IsShown())
    assert.are.equal(1, pixPane.updates)
    assert.is_false(debugWindow.contentFrames[1]:IsShown())
    events:SendMessage(context:New("Test"), "pixelAudit/Found", { window = "Bank" })
    assert.are.same({ true }, modes, "already open")
    assert.are.equal(2, pixPane.updates)
  end)

  it("keeps the Simulate pane hidden until its tab is chosen, then lists the events again", function()
    assert.is_false(simPane:IsShown())
    debugWindow:SwitchTab(5)
    assert.is_true(simPane:IsShown())
    assert.are.equal(1, simPane.updates)
    assert.is_false(pane:IsShown())
    debugWindow:SwitchTab(4)
    assert.is_false(simPane:IsShown())
  end)

  it("keeps the Performance pane hidden until its tab is chosen, then refreshes it", function()
    assert.is_false(pane:IsShown())
    debugWindow:SwitchTab(4)
    assert.is_true(pane:IsShown())
    assert.are.equal(1, pane.updates)
    debugWindow:SwitchTab(1)
    assert.is_false(pane:IsShown())
  end)
end)
