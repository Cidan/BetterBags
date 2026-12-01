-- search_overlay_spec.lua -- The overlay search panel (frames/search.lua, searchBox:Create): the
-- box the search keybinding toggles above the backpack. It is a Search window
-- (window/window.lua) of a fixed size, drawn and animated by the theme (sonata.md section 3b).
local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

LoadBetterBagsModule("core/context.lua")
LoadBetterBagsModule("core/events.lua")
local events = addon:GetModule("Events")
events:Init()
local context = addon:GetModule("Context")

local createdStubs = {}
local function stubModule(name)
  local mod, created = StubBetterBagsModule(name)
  if created then table.insert(createdStubs, name) end
  return mod
end

local const = stubModule("Constants")
const.BAG_KIND = const.BAG_KIND or { UNDEFINED = -1, BACKPACK = 0, BANK = 1 }
local database = stubModule("Database")
local search = stubModule("Search")
local fonts = stubModule("Fonts")
fonts.UnitFrame12Yellow = fonts.UnitFrame12Yellow or CreateFont("BetterBagsSearchOverlaySpecYellow")

local libWindow = LibStub:NewLibrary("LibWindow-1.1", 1) or LibStub("LibWindow-1.1")
libWindow.RegisterConfig = libWindow.RegisterConfig or function() end
libWindow.RestorePosition = libWindow.RestorePosition or function() end
libWindow.SavePosition = libWindow.SavePosition or function() end

ResetModuleStub("Animations", "animations/fade.lua")
LoadBetterBagsModule("animations/fade.lua")
LoadBetterBagsModule("render/render.lua")
LoadBetterBagsModule("render/drawable.lua")
LoadBetterBagsModule("sonata/engine.lua")
LoadBetterBagsModule("sonata/apply.lua")
LoadBetterBagsModule("sonata/decoration.lua")
LoadBetterBagsModule("window/window.lua")
ResetModuleStub("SearchBox", "frames/search.lua")
LoadBetterBagsModule("frames/search.lua")

local sonata = addon:GetModule("Sonata")
local render = addon:GetModule("Render")
local searchBox = addon:GetModule("SearchBox")

describe("the overlay search panel", function()
  local saved, originalThemes, savedBags, bagShows, searches, resets, parent

  local function override(tbl, key, value)
    table.insert(saved, { tbl, key, rawget(tbl, key) })
    tbl[key] = value
  end

  before_each(function()
    saved = {}
    render:Init()
    originalThemes = sonata.themes
    sonata.themes = {}
    sonata:Init()
    assert(loadfile("sonata/themes/base.lua"))("BetterBags")
    assert(loadfile("sonata/themes/default.lua"))("BetterBags")
    override(database, "GetTheme", function() return "Default" end)
    override(database, "SetTheme", function() end)
    override(database, "GetEnterToMakeCategory", function() return false end)
    override(search, "Search", function(_, text) return { query = text } end)
    sonata:ApplyTheme(context:New("spec"), "Default")
    bagShows, searches, resets = 0, {}, 0
    savedBags = addon.Bags
    addon.Bags = { Backpack = {
      Show = function() bagShows = bagShows + 1 end,
      Search = function(_, _, results) table.insert(searches, results.query) end,
      ResetSearch = function() resets = resets + 1 end,
    } }
    parent = CreateFrame("Frame", nil, UIParent)
  end)

  after_each(function()
    sonata.themes = originalThemes
    addon.Bags = savedBags
    for i = #saved, 1, -1 do
      saved[i][1][saved[i][2]] = saved[i][3]
    end
  end)

  teardown(function()
    ResetModuleStub("SearchBox", "frames/search.lua")
    for i = #createdStubs, 1, -1 do ResetModuleStub(createdStubs[i]) end
  end)

  local function create()
    return searchBox:Create(context:New("spec"), parent)
  end

  it("is a Search window of a fixed size above the backpack, hidden until toggled", function()
    local sf = create()
    local w = sf.window
    assert.are.equal("Search", w.kind)
    assert.are.equal(w.frame, sf.frame)
    assert.are.equal("BetterBagsSearchFrame", w.frame:GetName())
    assert.are.equal("HIGH", w.frame:GetFrameStrata())
    assert.are.equal(700, w.frame:GetFrameLevel())
    assert.are.same({ 400, 75 }, { w.frame:GetWidth(), w.frame:GetHeight() })
    assert.is_false(w.frame._resizable)
    assert.are.same({ "BOTTOM", parent, "TOP", 0, 10 }, { w.frame:GetPoint(1) })
    assert.is_nil(w.frame:GetScript("OnDragStart"))
    assert.is_false(w.frame:IsShown())
    assert.are.equal(sf, searchBox.searchFrame)
  end)

  it("lays its box and labels out in the window's content box", function()
    local sf = create()
    local content = sf.window.content
    assert.are.equal(content, sf.textBox:GetParent())
    assert.are.same({ "TOPLEFT", content, "TOPLEFT", 0, 0 }, { sf.textBox:GetPoint(1) })
    assert.are.same({ "BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0 }, { sf.textBox:GetPoint(2) })
    assert.are.same({ "BOTTOMRIGHT", content, "BOTTOMRIGHT", 6, 6 }, { sf.enterLabel:GetPoint(1) })
  end)

  -- The panel draws on its window's background, so a theme colors its text.
  it("draws its typed text and hints with text roles", function()
    local sf = create()
    assert.are.equal(sonata:GetTextFont("Search"), sf.textBox:GetFontObject())
    assert.is_nil(sf.textBox._textColor)
    assert.are.equal(sonata:GetTextFont("Muted"), sf.enterLabel:GetFontObject())
    assert.are.equal(sonata:GetTextFont("Empty"), sf.helpText:GetFontObject())
    assert.are.equal("BetterBagsSearchHelpText", sf.helpText:GetName())
  end)

  -- A BetterBagsNext backpack has no overlay panel: the keybinding asks it to search
  -- (next.md §1).
  it("leaves the search keybinding to a backpack that searches itself", function()
    local toggled = 0
    addon.Bags.Backpack.ToggleSearch = function() toggled = toggled + 1 end
    BetterBags_ToggleSearch()
    assert.are.equal(1, toggled)
  end)

  it("toggles the overlay from the search keybinding for the classic backpack", function()
    local sf = create()
    BetterBags_ToggleSearch()
    assert.are.equal(1, bagShows)
    assert.is_true(sf.frame:IsShown())
  end)

  it("opens the backpack and fades in, focusing the box once shown", function()
    local sf = create()
    sf:Toggle(context:New("spec"))
    assert.are.equal(1, bagShows)
    assert.is_true(sf.frame:IsShown())
    assert.is_true(sf.window.showAnimation:IsPlaying())
    assert.is_false(sf.textBox:HasFocus())
    sf.window.showAnimation:_complete()
    assert.is_true(sf.textBox:HasFocus())
  end)

  it("fades out on the next toggle, then empties the box and shows its help again", function()
    local sf = create()
    sf:Toggle(context:New("spec"))
    sf.window.showAnimation:_complete()
    sf.textBox:SetText("herb")
    sf.helpText:Hide()
    sf:Toggle(context:New("spec"))
    assert.is_true(sf.window:IsClosing())
    assert.is_false(sf.textBox:HasFocus())
    sf.window.hideAnimation:_complete()
    assert.is_false(sf.frame:IsShown())
    assert.are.equal("", sf.textBox:GetText())
    assert.is_true(sf.helpText:IsShown())
  end)

  it("closes with the other special windows, and when the backpack closes", function()
    local sf = create()
    sf:Toggle(context:New("spec"))
    sf.window.showAnimation:_complete()
    events:SendMessage(context:New("spec"), "addon/CloseSpecialWindows")
    assert.is_true(sf.window:IsClosing())
    sf.window.hideAnimation:_complete()
    sf:Toggle(context:New("spec"))
    sf.window.showAnimation:_complete()
    sf:Hide()
    assert.is_true(sf.window:IsClosing())
  end)

  it("searches both bags as the player types", function()
    local sf = create()
    sf:Toggle(context:New("spec"))
    sf.textBox:SetText("herb")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    assert.are.same({ "herb" }, searches)
    sf.textBox:SetText("")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    assert.are.equal(1, resets)
  end)

  -- The hint names what Enter does, so it shows only while Enter to Make Category is on (#1352).
  it("shows the Enter to Make Category hint while it holds a search, only while the setting is on", function()
    local on = false
    override(database, "GetEnterToMakeCategory", function() return on end)
    local sf = create()
    sf:Toggle(context:New("spec"))
    sf.textBox:SetText("herb")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    assert.is_false(sf.enterLabel:IsShown(), "the setting is off")
    on = true
    sf.textBox:SetText("herbs")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    assert.is_true(sf.enterLabel:IsShown(), "the setting is on")
    sf.enterLabelFadeIn:_complete()
    sf.textBox:SetText("herbs!")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    assert.is_false(sf.enterLabelFadeIn:IsPlaying(), "already shown: not faded in again")
    sf.textBox:SetText("")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    sf.enterLabelFadeOut:_complete()
    assert.is_false(sf.enterLabel:IsShown(), "the box is empty")
  end)

  it("shows or hides the hint as soon as the setting changes", function()
    local on = true
    override(database, "GetEnterToMakeCategory", function() return on end)
    local sf = create()
    sf:Toggle(context:New("spec"))
    sf.window.showAnimation:_complete()
    sf.textBox:SetText("herb")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    sf.enterLabelFadeIn:_complete()
    on = false
    events:SendMessage(context:New("spec"), "search/EnterToMakeCategory", false)
    sf.enterLabelFadeOut:_complete()
    assert.is_false(sf.enterLabel:IsShown(), "turned off")
    on = true
    events:SendMessage(context:New("spec"), "search/EnterToMakeCategory", true)
    assert.is_true(sf.enterLabel:IsShown(), "turned on")
  end)

  -- Its fade out still playing, the hint reads as shown, so the fade out is stopped rather than left to hide it.
  it("keeps the hint when the setting is turned off and on again within one fade", function()
    local on = true
    override(database, "GetEnterToMakeCategory", function() return on end)
    local sf = create()
    sf:Toggle(context:New("spec"))
    sf.window.showAnimation:_complete()
    sf.textBox:SetText("herb")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    sf.enterLabelFadeIn:_complete()
    on = false
    events:SendMessage(context:New("spec"), "search/EnterToMakeCategory", false)
    assert.is_true(sf.enterLabelFadeOut:IsPlaying(), "fading out")
    on = true
    events:SendMessage(context:New("spec"), "search/EnterToMakeCategory", true)
    sf.enterLabelFadeOut:_complete()
    assert.is_true(sf.enterLabel:IsShown())
  end)

  -- A box off the screen (a closed bag, the design not in use) shows or hides its hint at once, so it is right when the
  -- box shows again.
  it("shows or hides the hint without a fade while the box is not on the screen", function()
    local on = true
    override(database, "GetEnterToMakeCategory", function() return on end)
    local sf = create()
    sf.textBox:SetText("herb")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    assert.is_true(sf.enterLabel:IsShown(), "shown")
    assert.is_false(sf.enterLabelFadeIn:IsPlaying(), "shown without a fade")
    assert.are.equal(1, sf.enterLabel:GetAlpha())
    on = false
    events:SendMessage(context:New("spec"), "search/EnterToMakeCategory", false)
    assert.is_false(sf.enterLabel:IsShown(), "hidden")
    assert.is_false(sf.enterLabelFadeOut:IsPlaying(), "hidden without a fade")
  end)

  it("keeps the hint through a search typed, emptied and typed again within one fade", function()
    override(database, "GetEnterToMakeCategory", function() return true end)
    local sf = create()
    sf:Toggle(context:New("spec"))
    sf.window.showAnimation:_complete()
    sf.textBox:SetText("o")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    sf.enterLabelFadeIn:_complete()
    sf.textBox:SetText("")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    assert.is_true(sf.enterLabelFadeOut:IsPlaying(), "fading out")
    sf.textBox:SetText("p")
    sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    sf.enterLabelFadeOut:_complete()
    sf.enterLabelFadeIn:_complete()
    assert.is_true(sf.enterLabel:IsShown())
  end)

  -- Specs have no time: a fade still playing when the box shows again stands for a client that did not run it while
  -- the box was off the screen. The setting changed meanwhile decides what shows, not the fade left part way.
  describe("a fade left part way as the box goes off the screen", function()
    local on, sf

    local function typeText(text)
      sf.textBox:SetText(text)
      sf.textBox:GetScript("OnTextChanged")(sf.textBox, true)
    end

    local function setting(value)
      on = value
      events:SendMessage(context:New("spec"), "search/EnterToMakeCategory", value)
    end

    local function shownAgain()
      sf.frame:Show()
      sf.enterLabelFadeIn:_complete()
      sf.enterLabelFadeOut:_complete()
    end

    before_each(function()
      on = true
      override(database, "GetEnterToMakeCategory", function() return on end)
      sf = create()
      sf:Toggle(context:New("spec"))
      sf.window.showAnimation:_complete()
    end)

    it("shows the hint at full alpha after its fade in was stopped part way", function()
      typeText("o")
      assert.is_true(sf.enterLabelFadeIn:IsPlaying(), "fading in")
      assert.are.equal(0, sf.enterLabel:GetAlpha(), "the fade in starts at alpha 0")
      sf.frame:Hide()
      setting(false)
      setting(true)
      shownAgain()
      assert.is_true(sf.enterLabel:IsShown())
      assert.are.equal(1, sf.enterLabel:GetAlpha())
    end)

    it("keeps the hint turned on again while its fade out was left part way", function()
      typeText("ore")
      sf.enterLabelFadeIn:_complete()
      setting(false)
      assert.is_true(sf.enterLabelFadeOut:IsPlaying(), "fading out")
      sf.frame:Hide()
      setting(true)
      shownAgain()
      assert.is_true(sf.enterLabel:IsShown())
    end)

    it("keeps the hint hidden, turned off while its fade in was left part way", function()
      typeText("o")
      assert.is_true(sf.enterLabelFadeIn:IsPlaying(), "fading in")
      sf.frame:Hide()
      setting(false)
      shownAgain()
      assert.is_false(sf.enterLabel:IsShown())
    end)
  end)
end)
