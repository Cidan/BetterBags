-- A text sits a quarter pixel right of and above its whole pixel (next-pixel-perfect.md §2); one pixel is one unit here.
local TEXT = 0.25
-- theme_panel_spec.lua -- BetterBags Next's panels drawn from a Next theme (next-themes.md): the
-- body, feathers, wash, edge, title, cloud, ribbon, spark, header buttons, search box, footer,
-- sparkles, braid, sizes and animations, all restyled live when SonataNext applies a theme. Run on
-- the real backpack and bank panels.
local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

LoadBetterBagsModule("core/context.lua")

local createdStubs = {}
local function trackStub(name)
  local mod, created = StubBetterBagsModule(name)
  if created then table.insert(createdStubs, name) end
  return mod
end

local const = trackStub("Constants")
const.BAG_KIND = const.BAG_KIND or { BACKPACK = 0, BANK = 1 }
local BACKPACK, BANK = const.BAG_KIND.BACKPACK, const.BAG_KIND.BANK

local stubs = {
  L = trackStub("Localization"),
  itemFrame = trackStub("ItemFrame"),
  items = trackStub("Items"),
  database = trackStub("Database"),
  groups = trackStub("Groups"),
  events = trackStub("Events"),
  searchBox = trackStub("SearchBox"),
  sonata = trackStub("Sonata"),
  money = trackStub("MoneyFrame"),
  cursorPlacement = trackStub("CursorPlacement"),
  backpackBehavior = trackStub("BackpackBehavior"),
  bankBehavior = trackStub("BankBehavior"),
  bankSlots = trackStub("BankSlots"),
  menuButton = trackStub("BagMenuButton"),
  -- The bank asks a Warbank deposit's question in it (next/bank.lua); nothing here asks one.
  dialog = trackStub("NextDialog"),
  sectionFrame = trackStub("SectionFrame"),
  categories = trackStub("Categories"),
  bagButton = trackStub("BagButton"),
  bagSystem = trackStub("BagSystem"),
}
if stubs.dialog.IsShown == nil then
  function stubs.dialog:IsShown() return false end
end

local replaced = {}
local function override(tbl, key, value)
  table.insert(replaced, { tbl, key, rawget(tbl, key) })
  tbl[key] = value
end
local function restore()
  for i = #replaced, 1, -1 do
    replaced[i][1][replaced[i][2]] = replaced[i][3]
  end
  replaced = {}
end

LoadBetterBagsModule("render/render.lua")
LoadBetterBagsModule("render/drawable.lua")
LoadBetterBagsModule("render/scrollbox.lua")
-- The classic bags' anchor (frames/anchor.lua), whose square a small bag's anchor shows (docs/next-bag-anchor.md); it saves
-- the classic anchor's place with LibWindow-1.1.
local libWindow = LibStub:NewLibrary("LibWindow-1.1", 1) or LibStub("LibWindow-1.1")
libWindow.RegisterConfig = libWindow.RegisterConfig or function() end
libWindow.RestorePosition = libWindow.RestorePosition or function() end
libWindow.SavePosition = libWindow.SavePosition or function() end
local modules = { { "Anchor", "frames/anchor.lua" }, { "NextStyle", "next/style.lua" }, { "NextTween", "next/tween.lua" },
  { "NextFrameArt", "next/frameart.lua" }, { "NextFill", "next/fill.lua" }, { "NextControls", "next/controls/base.lua" }, { "NextScrollBar", "next/controls/scrollbar.lua" },
  { "NextSparkles", "next/sparkles.lua" }, { "NextLift", "next/lift.lua" }, { "NextTabs", "next/tabs.lua" }, { "NextContent", "next/content.lua" },
  { "NextDockCard", "next/dockcard.lua" }, { "NextDock", "next/dock.lua" }, { "NextDrag", "next/drag.lua" }, { "NextChain", "next/chain.lua" }, { "NextUIPanels", "next/uipanels.lua" },
  { "NextOrnaments", "next/ornaments.lua" }, { "NextMenuButton", "next/menubutton.lua" }, { "NextGlitch", "next/glitch.lua" }, { "NextRain", "next/rain.lua" }, { "NextShatter", "next/shatter.lua" }, { "NextSnow", "next/snow.lua" }, { "NextThreads", "next/threads.lua" }, { "NextSmoke", "next/smoke.lua" }, { "NextBats", "next/bats.lua" }, { "NextBeam", "next/beam.lua" }, { "NextStopMotion", "next/stopmotion.lua" }, { "NextPaper", "next/paper.lua" }, { "NextGlass", "next/glass.lua" }, { "NextSheen", "next/sheen.lua" }, { "NextPanel", "next/panel.lua" },
  { "Currencies", "data/currencies.lua" }, { "NextCurrencyEntry", "next/currencyentry.lua" },
  { "NextCurrencyDrag", "next/currencydrag.lua" },
  { "NextScreenCard", "next/screencard.lua" }, { "NextCurrencyTracker", "next/currencytracker.lua" }, { "NextCurrencyStrip", "next/currencystrip.lua" }, { "Async", "core/async.lua" }, { "FoodDrink", "data/fooddrink.lua" }, { "NextFoodDrinkBar", "next/fooddrinkbar.lua" }, { "NextBag", "next/bag.lua" }, { "NextBank", "next/bank.lua" } }
for _, m in ipairs(modules) do
  ResetModuleStub(m[1], m[2])
  LoadBetterBagsModule(m[2])
end

local nextBag = addon:GetModule("NextBag")
local nextBank = addon:GetModule("NextBank")
local nextDrag = addon:GetModule("NextDrag")
local chain = addon:GetModule("NextChain")
local style = addon:GetModule("NextStyle")
local tween = addon:GetModule("NextTween")
local render = addon:GetModule("Render")
local motion = addon:GetModule("Motion")
local context = addon:GetModule("Context")
local sonataNext = addon:GetModule("SonataNext")

local SECTION_GRID = 2

describe("BetterBags Next's panels and themes", function()
  local db, sent, buttons, slots, placed

  local function ctx() return context:New("spec") end

  local function finishTweens()
    for _ = 1, 400 do
      local update = tween.driver and tween.driver:GetScript("OnUpdate")
      if update == nil then return end
      update(tween.driver, 0.05)
    end
  end

  local function fakeButton(slotkey)
    local b = { slotkey = slotkey, frame = CreateFrame("Frame") }
    b.frame:SetSize(37, 37)
    function b:SetItemFromData(_, data) self.data = data end
    function b:SetFreeSlots(_, data) self.data = data end
    function b:SetSize(_, w, h) self.frame:SetSize(w, h) end
    function b:GetItemData() return self.data end
    function b:UpdateSearch() end
    function b:UpdateCooldown() return "unchanged" end
    function b:Release() end
    return b
  end

  local function item(slotkey, category)
    return { slotkey = slotkey, itemInfo = { category = category } }
  end

  before_each(function()
    UseNextCurrencies(stubs.database, override)
    UseNextFoodDrink(stubs.database, override)
    render:Init()
    tween:Init()
    motion:Init()
    nextDrag:Init()
    chain:Init()
    sent, buttons, placed = {}, {}, {}
    db = { size = "full", theme = "Default", animation = {}, places = {}, smallChain = "apart", view = { [BACKPACK] = SECTION_GRID, [BANK] = SECTION_GRID },
      active = { [BACKPACK] = 1, [BANK] = 10 } }
    slots = {
      [BACKPACK] = { sortedItems = {}, tabs = { [1] = { categories = { { name = "Herbs" } }, items = { item("0_1", "Herbs") } } } },
      [BANK] = { sortedItems = {}, tabs = { [10] = { categories = { { name = "Ore" } }, items = { item("6_1", "Ore") } } } },
    }
    UIParent:_SetRect(0, 0, 1920, 1200)
    override(addon, "isRetail", true)
    override(addon, "isForever", false)
    override(addon, "hasWarbank", true)
    override(addon, "atBank", false)
    override(const, "BANK_TAB", { BANK = -2, ACCOUNT_BANK_1 = 12 })
    override(const, "BAG_VIEW", { SECTION_GRID = SECTION_GRID, SECTION_ALL_BAGS = 4 })
    override(const, "ACCOUNT_BANK_BAGS", { [12] = 12 })
    override(stubs.L, "G", function(_, key) return key end)
    override(stubs.itemFrame, "GetButton", function(_, _, slotkey)
      buttons[slotkey] = buttons[slotkey] or fakeButton(slotkey)
      return buttons[slotkey]
    end)
    override(stubs.items, "GetAllSlotInfo", function() return slots end)
    override(stubs.items, "ExpireRecentItems", function() return false end)
    override(stubs.items, "ClearBankCache", function() end)
    override(stubs.database, "GetNextTheme", function() return db.theme end)
    override(stubs.database, "GetNextAnimation", function(_, name) return db.animation[name] ~= false end)
    override(stubs.database, "GetNextGlassTint", function() return db.glassTint or 60 end)
    override(stubs.database, "GetNextIconScale", function() return 100 end)
    override(stubs.database, "GetNextBagScale", function() return 100 end)
    override(stubs.database, "GetNextFitNamesWhileOpen", function() return false end)
    override(stubs.database, "GetNextAutosize", function() return false end)
    override(stubs.database, "SetNextTheme", function(_, key) db.theme = key end)
    override(stubs.database, "GetNextSize", function() return db.size end)
    override(stubs.database, "GetNextSectionColumns", function() return 1 end)
    override(stubs.database, "GetNextSectionFill", function() return "across" end)
    override(stubs.database, "GetNextSectionSpan", function() return false end)
    override(stubs.database, "GetNextSectionCompact", function() return false end)
    override(stubs.database, "GetNextSectionGap", function() return false end)
    override(stubs.database, "GetNextSectionWideRows", function() return 2 end)
    override(stubs.database, "SetNextSize", function(_, size) db.size = size end)
    -- Where a small panel was left before it held its bottom corner, and the corner it holds (docs/next-bag-anchor.md).
    override(stubs.database, "GetNextSmallPlace", function(_, kind)
      local p = db.places[kind]
      if p then return p[1], p[2] end
    end)
    override(stubs.database, "ClearNextSmallPlace", function(_, kind) db.places[kind] = nil end)
    db.corners, db.screens = {}, {}
    override(stubs.database, "GetNextSmallCorner", function(_, kind)
      local c, s = db.corners[kind], db.screens[kind] or {}
      if c then return c[1], c[2], c[3], c[4] or "BOTTOM", s[1], s[2] end
    end)
    override(stubs.database, "SetNextSmallCorner", function(_, kind, x, y, side, edge, width, height)
      db.corners[kind] = { x, y, side, edge }
      db.screens[kind] = { width, height }
    end)
    db.anchors = {}
    override(stubs.database, "GetNextAnchorState", function(_, kind) return db.anchors[kind] or "free" end)
    override(stubs.database, "SetNextAnchorState", function(_, kind, state) db.anchors[kind] = state end)
    -- Clamp Bags to Screen (window.md §3a): small panels kept on the screen.
    override(stubs.database, "GetClampBagsToScreen", function() return true end)
    override(stubs.database, "GetNextSmallSize", function() return nil end)
    override(stubs.database, "SetNextSmallSize", function() end)
    override(stubs.database, "GetNextSmallChain", function() return db.smallChain end)
    override(stubs.database, "SetNextSmallChain", function(_, layout) db.smallChain = layout end)
    override(stubs.database, "GetNextChain", function() return "apart" end)
    -- No tab order saved (docs/next-batch-2.md §5).
    override(stubs.database, "GetNextTabOrder", function() return {} end)
    override(stubs.database, "GetGroupsEnabled", function() return false end)
    override(stubs.database, "GetActiveGroup", function(_, kind) return db.active[kind] end)
    override(stubs.database, "SetActiveGroup", function(_, kind, id) db.active[kind] = id end)
    override(stubs.database, "GetInBagSearch", function() return true end)
    override(stubs.database, "GetShowBankTabs", function() return false end)
    override(stubs.database, "GetBagView", function(_, kind) return db.view[kind] end)
    override(stubs.database, "SetBagView", function(_, kind, view) db.view[kind] = view end)
    override(stubs.groups, "GetAllGroups", function() return {} end)
    override(stubs.groups, "GetGroup", function(_, kind, id)
      if kind == BANK and id == 10 then return { id = 10, name = "Bank", bankType = 1, isDefault = true } end
    end)
    override(stubs.groups, "GetDefaultBankGroup", function() return { id = 10, name = "Bank", bankType = 1, isDefault = true } end)
    override(stubs.groups, "IsDefaultGroup", function() return true end)
    override(stubs.events, "SendMessage", function(_, _, name, opts) table.insert(sent, { name, opts }) end)
    override(stubs.events, "RegisterMessage", function() end)
    override(stubs.events, "RegisterEvent", function() end)
    override(stubs.events, "BucketEvent", function() end)
    override(stubs.searchBox, "CreateBox", function(_, kind, parent)
      local box = { kind = kind, frame = CreateFrame("Frame", nil, parent) }
      box.textBox = CreateFrame("EditBox", nil, box.frame, "BagSearchBoxTemplate")
      box.helpText = box.textBox.Instructions
      return box
    end)
    override(stubs.sonata, "UnregisterElement", function() end)
    override(stubs.money, "Create", function()
      return { frame = CreateFrame("Frame"), Update = function() end }
    end)
    override(stubs.cursorPlacement, "PlaceCursorItem", function(_, kind) table.insert(placed, kind) return "placed" end)
    override(stubs.backpackBehavior, "Create", function() return {} end)
    override(stubs.bankBehavior, "SuppressBlizzardBankPanel", function() end)
    override(stubs.bankBehavior, "proto", { UpdatePurchaseBankButton = function() end })
    override(stubs.bankSlots, "GetBagSocketIndex", function() return nil end)
    override(C_Bank, "FetchPurchasedBankTabData", function() return {} end)
    override(C_Bank, "FetchNextPurchasableBankTabData", function() return nil end)
    override(C_Bank, "CloseBankFrame", function() end)
    override(addon, "SetBlizzardBankType", function() end)
    override(addon, "TriggerItemContextChanged", function() end)
    override(addon, "ForceHideBlizzardBags", function() end)
    override(_G, "PlaySound", function() end)
    override(_G, "InCombatLockdown", function() return false end)
    _G._cursorHasItem = false
    _G._cursorType = nil
    sonataNext:Init()
  end)

  after_each(function()
    UseNextTheme(nil)
    restore()
    _G._cursorHasItem = false
    _G._cursorType = nil
  end)

  teardown(function()
    for i = #modules, 1, -1 do ResetModuleStub(modules[i][1]) end
    for i = #createdStubs, 1, -1 do ResetModuleStub(createdStubs[i]) end
    FreshNextThemes()
  end)


  -- apply registers t as the theme "Spec" and applies it, as the theme pane's preview does.
  local function apply(t)
    sonataNext.themes.Spec = nil
    t.Name = "Spec"
    sonataNext:RegisterTheme(t)
    sonataNext:ApplyTheme(ctx(), "Spec", false)
  end

  local function backToDefault()
    sonataNext:ApplyTheme(ctx(), "Default", false)
  end

  local function opened(create)
    local panel = create(ctx())
    panel:Show(ctx())
    finishTweens()
    return panel
  end

  local function rgba(c) return { c.r, c.g, c.b, c.a } end

  -- The Plain theme draws the original bags' window (asked: "the stone window background ... same texture please. just
  -- like the What's New window", and "the bag icon we use in our original bags"; docs/next-plain-theme.md, round two):
  -- Sonata's Default bag window, DefaultPanelTemplate (Blizzard_SharedXML/<Family>/SharedUIPanelTemplates.xml) with its
  -- NineSlice raised over the content, and the menu button's art (frames/menubutton.lua), on every client.
  describe("the Plain theme", function()
    local FLAGS = { "isRetail", "isForever", "isClassic", "isBCC", "isMists", "isAnniversary", "isCata" }
    local CLIENTS = {
      Retail = { flags = { isRetail = true }, layouts = "Retail", sizes = "Retail", corner = "UI-Frame-Metal-CornerTopLeft" },
      Era = { flags = { isClassic = true }, layouts = "Classic", sizes = "Era", corner = "UI-Frame-TopLeftCornerNoPortrait" },
      Forever = { flags = { isForever = true }, layouts = "Forever", sizes = "Forever", corner = "UI-Frame-Metal-CornerTopLeft" },
    }
    local function plain(client)
      for _, flag in ipairs(FLAGS) do override(addon, flag, client.flags[flag] == true) end
      UseNineSliceLayouts(client.layouts)
      ResetMockAtlases()
      UseRealAtlasSizes(client.sizes)
      db.size = "small"
      sonataNext:ApplyTheme(ctx(), "Plain", false)
    end
    after_each(function()
      UseNineSliceLayouts("Retail")
      ResetMockAtlases()
      backToDefault()
    end)
    local function near(a, b) return math.abs(a - b) < 0.01 end

    for _, name in ipairs({ "Retail", "Era" }) do
      local client = CLIENTS[name]
      it("draws the original bags' window on " .. name .. ": the stone 6, 21, 2 and 2 in, the frame over the content, the streaks", function()
        plain(client)
        local bag = opened(function(c) return nextBag:Create(c) end)
        assert.are.equal("Interface\\FrameGeneral\\UI-Background-Rock", bag.fill:GetTexture())
        assert.is_true(bag.fill:GetHorizTile() and bag.fill:GetVertTile(), "tiled both ways")
        assert.are.same({ 1, 1, 1, 1 }, { bag.fill:GetVertexColor() }, "untinted and solid")
        local p, rel, rp, x, y = bag.fill:GetPoint(1)
        assert.are.same({ "TOPLEFT", bag.frame, "TOPLEFT" }, { p, rel, rp })
        assert.is_true(near(x, 6) and near(y, -21), x .. "," .. y)
        p, rel, rp, x, y = bag.fill:GetPoint(2)
        assert.are.same({ "BOTTOMRIGHT", bag.frame, "BOTTOMRIGHT" }, { p, rel, rp })
        assert.is_true(near(x, -2) and near(y, 2), x .. "," .. y)
        local corner = bag.frameArt.pieces.TopLeftCorner
        assert.are.equal(client.corner, corner:GetAtlas(), "ButtonFrameTemplateNoPortrait, the client's own")
        assert.is_true(corner:IsShown())
        assert.are.equal(bag.overlay, corner:GetParent(), "over the content")
        local streaks = bag.frameArt.bands[1]
        assert.is_true(streaks:IsShown())
        assert.is_true(streaks:GetHorizTile())
        assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 6, -21 }, { streaks:GetPoint(1) })
        assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -2, -21 }, { streaks:GetPoint(2) })
        if name == "Retail" then
          assert.are.equal("_UI-Frame-TopTileStreaks", streaks:GetAtlas())
          assert.are.equal(43, streaks:GetHeight())
          assert.is_false(bag.frameArt.bands[2] ~= nil and bag.frameArt.bands[2]:IsShown(), "retail draws no title band")
        else
          assert.are.equal("Interface\\FrameGeneral\\_UI-Frame", streaks:GetTexture())
          local _, top, _, bottom = streaks:GetTexCoord()
          assert.are.same({ 0.671875, 0.9609375 }, { top, bottom })
          assert.are.equal(37, streaks:GetHeight())
          local band = bag.frameArt.bands[2]
          assert.is_true(band:IsShown())
          assert.are.equal("Interface\\FrameGeneral\\_UI-Frame", band:GetTexture())
          assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 7, -4 }, { band:GetPoint(1) })
          assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -24, -4 }, { band:GetPoint(2) })
          assert.are.equal(17, band:GetHeight())
        end
      end)

      -- Round three (asked: "remove all top bar buttons ... bring back the drop down menu with these options, just like the
      -- original bags"): the bag is a button holding the header's actions; only the close stays in the header.
      it("draws the original bags' bag button on " .. name .. ", holding the header's actions, the close alone in the header", function()
        plain(client)
        local bag = opened(function(c) return nextBag:Create(c) end)
        local button = bag.menuButton.frame
        assert.is_true(button:IsShown())
        local p, rel, rp, x, y = button:GetPoint(1)
        assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT" }, { p, rel, rp })
        assert.is_true(near(x, -12) and near(y, 15), x .. "," .. y)
        assert.is_true(near(button:GetWidth(), 40) and near(button:GetHeight(), 40))
        assert.is_true(button:GetFrameLevel() > bag.overlay:GetFrameLevel(), "over the frame and the search box")
        local icon = bag.menuButton.layers[1]
        assert.are.equal("Interface\\Containerframe\\Bagslots2x", icon:GetTexture())
        local ulx, uly, _, lly, urx = icon:GetTexCoord()
        assert.are.same({ 0, 0.2, 0, 1 }, { ulx, urx, uly, lly })
        -- 48 x 60, 14 out and 17 above the corner, as the original's art.
        p, rel, rp, x, y = icon:GetPoint(1)
        assert.are.same({ "TOPLEFT", button, "TOPLEFT" }, { p, rel, rp })
        assert.is_true(near(x, -2) and near(y, 2), x .. "," .. y)
        local glow = bag.menuButton.highlight
        assert.are.equal("Interface\\Containerframe\\Bagslots2x", glow:GetTexture())
        ulx, _, _, _, urx = glow:GetTexCoord()
        assert.are.same({ 0.2, 0.3992 }, { ulx, urx }, "its gold glow")
        for _, b in ipairs(bag.headerButtons) do
          assert.are.equal(b == bag.closeButton, b:IsVisible(), b.key)
        end
        local bank = opened(function(c) return nextBank:Create(c) end)
        p, rel, rp, x, y = bank.menuButton.frame:GetPoint(1)
        assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT" }, { p, rel, rp })
        assert.is_true(near(x, 12) and near(y, 15), "the bank's too, as the original's: " .. x .. "," .. y)
        ulx, _, _, _, urx = bank.menuButton.layers[1]:GetTexCoord()
        assert.are.same({ 0, 0.2 }, { ulx, urx }, "never flipped")
      end)
    end

    -- Docked at full height, its art stood past the screen's top and bottom: Blizzard's frame 16 above its body and 3 below (8
    -- on WoW: Forever, none on Classic), the bag button 17 above. Asked: the bag button "in a better place ... equal on both
    -- sides", the visible gap (8 agreed): the body stands in from each edge by what reaches past it there, and 8 more.
    local DOCKED = { Retail = { 25, 11 }, Forever = { 25, 16 }, Era = { 25, 8 } }
    for _, name in ipairs({ "Retail", "Forever", "Era" }) do
      it("docks its full bags with their art 8 clear of the screen's top and bottom on " .. name, function()
        plain(CLIENTS[name])
        db.size = "full"
        local top, bottom = DOCKED[name][1], DOCKED[name][2]
        local bag = opened(function(c) return nextBag:Create(c) end)
        local bank = opened(function(c) return nextBank:Create(c) end)
        assert.are.same({ "TOPRIGHT", UIParent, "TOPRIGHT", 0, -top }, { bag.frame:GetPoint(1) })
        assert.are.same({ "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, bottom }, { bag.frame:GetPoint(2) })
        assert.are.same({ "TOPLEFT", UIParent, "TOPLEFT", 0, -top }, { bank.frame:GetPoint(1) })
        assert.are.same({ "BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, bottom }, { bank.frame:GetPoint(2) })
        assert.are.equal(1200 - top - bottom, bag:Height())
        local _, y, h = bag:BodyRect()
        assert.are.same({ 1200 - top, 1200 - top - bottom }, { y, h })
      end)
    end

    -- Found by the bug review, measuring the art drawn: at some UI scales the gap above was a pixel off the gap below (15 and 16
    -- at 3840x2160 and 0.65), the art drawn on whole pixels and its reach measured without them. The resolver measures where
    -- each shown piece of the frame and of the bag button is on the screen, in screen pixels.
    it("leaves the same gap seen above its art as below it, in whole pixels, at every UI scale", function()
      local layout = dofile("spec/helpers/layout.lua")
      local function gaps(panel)
        local rects = {}
        for _, pieces in pairs(panel.frameArt.hosts) do
          for _, t in pairs(pieces) do
            if t:IsShown() then table.insert(rects, layout.Rect(t)) end
          end
        end
        for _, t in ipairs(panel.menuButton.layers) do
          if t:IsShown() then table.insert(rects, layout.Rect(t)) end
        end
        if panel.menuButton.highlight:IsShown() then table.insert(rects, layout.Rect(panel.menuButton.highlight)) end
        local screen, top, bottom = layout.Rect(UIParent), -math.huge, math.huge
        for _, r in ipairs(rects) do
          top, bottom = math.max(top, r.top), math.min(bottom, r.bottom)
        end
        local ppu = layout.PixelsPerUnit()
        return (screen.top - top) * ppu, (bottom - screen.bottom) * ppu
      end
      for _, screen in ipairs({ { 3840, 2160, 0.65 }, { 1920, 1080, 0.9 }, { 3840, 2160, 0.53 }, { 1920, 1080, 1 } }) do
        for _, name in ipairs({ "Retail", "Forever", "Era" }) do
          local undo = layout.UseScreen(screen[1], screen[2], screen[3])
          local ok, err = pcall(function()
            plain(CLIENTS[name])
            db.size = "full"
            local bag = opened(function(c) return nextBag:Create(c) end)
            local bank = opened(function(c) return nextBank:Create(c) end)
            for _, panel in ipairs({ bag, bank }) do
              local above, below = gaps(panel)
              local where = name .. " " .. panel.side .. " at " .. table.concat(screen, ", ")
              assert.is_true(math.abs(above - below) < 1e-6, where .. ": " .. above .. " above, " .. below .. " below")
              assert.is_true(math.abs(above - math.floor(above + 0.5)) < 1e-6, where .. ": whole pixels")
              assert.is_true(above >= 8 * screen[3] * screen[2] / 768 - 1e-6, where .. ": at least the margin")
            end
            bag:Hide(ctx())
            bank:Hide(ctx())
            finishTweens()
          end)
          undo()
          if not ok then error(err, 0) end
        end
      end
    end)

    it("docks its full bags at the screen's top and bottom again for a theme that reaches both", function()
      plain(CLIENTS.Retail)
      db.size = "full"
      local bag = opened(function(c) return nextBag:Create(c) end)
      backToDefault()
      assert.are.same({ "TOPRIGHT", UIParent, "TOPRIGHT", 0, 0 }, { bag.frame:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0 }, { bag.frame:GetPoint(2) })
      assert.are.equal(1200, bag:Height())
    end)

    it("switches to small and back to where it docks, clear of the screen's top and bottom", function()
      plain(CLIENTS.Retail)
      db.size = "full"
      local bag = opened(function(c) return nextBag:Create(c) end)
      local nextPanel = addon:GetModule("NextPanel")
      nextPanel:SetSize(ctx(), "small")
      finishTweens()
      nextPanel:SetSize(ctx(), "full")
      finishTweens()
      assert.are.same({ "TOPRIGHT", UIParent, "TOPRIGHT", 0, -25 }, { bag.frame:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 11 }, { bag.frame:GetPoint(2) })
    end)
  end)

  describe("the body", function()
    -- Reported in game, opening the bank with Guild Wars 2 applied: "next/panel.lua:2075: attempt to index upvalue
    -- 'from' (a nil value)" in SetWash, from bank.lua useBankType. A panel made under a theme without a wash
    -- (Guild Wars 2, Parchment, Quiet) never painted one, so it had no wash color to fade from.
    it("changes its wash under a theme without one, and shows it in that color once a theme has one", function()
      apply({ Panel = { Wash = false } })
      local bank = nextBank:Create(ctx())
      bank:Show(ctx())
      bank:SetWash("Warbank")
      finishTweens()
      assert.is_false(bank.wash:IsShown())
      backToDefault()
      assert.is_true(bank.wash:IsShown())
      local r, g, b, a = style:RGBA(style.Theme.Panel.Washes.Warbank)
      assert.are.same({ r, g, b, a }, bank.washColor, "the Warbank's, which it showed meanwhile")
      bank:SetWash("Default")
      finishTweens()
      assert.are.same({ style:RGBA(style.Theme.Panel.Washes.Default) }, bank.washColor)
    end)

    -- GW2_UI's windows start their painting below their header (CreateFrameHeaderWithBody), so the header art is
    -- drawn over whatever is behind the window. Asked: "the top window border ... should be somewhat transparent".
    -- Blizzard insets a window's fill into its frame (PortraitFrameFlatBaseTemplate: 2, 20, 2, 3); GW2_UI starts its
    -- painting below its header. Fill.Inset is drawn for the backpack, whose inner side is on the left, mirrored on the
    -- bank; while docked, the side at the screen edge reaches past it instead (the opening bounce, SetDocked).
    it("insets its fill into its body, mirrored on the bank, past the screen edge while docked", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Panel = { Fill = { Color = "Body", Inset = { Left = 2, Right = 3, Top = 20, Bottom = 4 } } } })
      local function corners(panel)
        local _, _, _, x1, y1 = panel.fill:GetPoint(1)
        local _, _, _, x2, y2 = panel.fill:GetPoint(2)
        return { x1, y1, x2, y2 }
      end
      local feather = style.FEATHER
      bag:SetDocked(false)
      bank:SetDocked(false)
      assert.are.same({ feather + 2, -20, -3, 4 }, corners(bag), "inner side left")
      assert.are.same({ 3, -20, -(feather + 2), 4 }, corners(bank), "inner side right")
      local reach = style.OVERREACH
      bag:SetDocked(true)
      bank:SetDocked(true)
      assert.are.same({ feather + 2, -20, reach, 4 }, corners(bag))
      assert.are.same({ -reach, -20, -(feather + 2), 4 }, corners(bank))
      backToDefault()
      bag:SetDocked(false)
      assert.are.same({ feather, 0, 0, 0 }, corners(bag), "a theme without")
    end)

    -- The Plain theme (docs/next-plain-theme.md): Blizzard's own frame round the body, one of the client's nine-slice
    -- layouts by name (NextFrameArt), mirrored on the bank as its ornaments are.
    it("draws a frame round its body, mirrored on the bank, and none for a theme without", function()
      ResetMockAtlases()
      MockAtlas("ui-frame-portraitmetal-cornertopleftsmall", 64, 64)
      MockAtlas("UI-Frame-Metal-CornerTopRight", 32, 32)
      MockAtlas("UI-Frame-Metal-CornerBottomLeft", 16, 16)
      MockAtlas("UI-Frame-Metal-CornerBottomRight", 16, 16)
      MockAtlas("_UI-Frame-Metal-EdgeTop", 32, 32, true, false)
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Panel = { Frame = { Layout = "HeldBagLayout" } } })
      local corner = bag.frameArt.pieces.TopLeftCorner
      assert.are.equal("ui-frame-portraitmetal-cornertopleftsmall", corner:GetAtlas())
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", -13, 16 }, { corner:GetPoint(1) })
      assert.is_true(corner:IsShown())
      local mirrored = bank.frameArt.pieces.TopRightCorner
      assert.are.equal("ui-frame-portraitmetal-cornertopleftsmall", mirrored:GetAtlas(), "the portrait corner at its inner side")
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", 13, 16 }, { mirrored:GetPoint(1) })
      backToDefault()
      assert.is_false(corner:IsShown())
      assert.is_false(mirrored:IsShown())
      ResetMockAtlases()
    end)

    -- The original bags' border is above their content (Sonata's Default: NineSlice at +500), their title and close
    -- button above it (TitleContainer and the close at +510): a frame that says Above is drawn on the panel's overlay, a
    -- frame over the content, and the title and the header's buttons sit above that.
    it("draws a frame that says Above over its content, its title and header buttons over the frame", function()
      ResetMockAtlases()
      MockAtlas("UI-Frame-Metal-CornerTopLeft", 75, 75)
      local bag = nextBag:Create(ctx())
      apply({ Panel = { Frame = { Layout = "ButtonFrameTemplateNoPortrait", Above = true } } })
      local corner = bag.frameArt.pieces.TopLeftCorner
      assert.are.equal(bag.overlay, corner:GetParent())
      assert.is_true(corner:IsShown())
      assert.is_false(bag.overlay:IsMouseEnabled(), "the window stays the drop target")
      assert.is_true(bag.overlay:GetFrameLevel() > bag.content.frame:GetFrameLevel() + 10, "over the content and its sections")
      assert.are.equal(bag.overlay, bag.title:GetParent(), "the title on it, drawn over its art")
      assert.are.same("OVERLAY", (bag.title:GetDrawLayer()))
      assert.is_true(bag.closeButton:GetFrameLevel() > bag.overlay:GetFrameLevel())
      assert.is_true(bag.bagsButton:GetFrameLevel() > bag.overlay:GetFrameLevel())
      backToDefault()
      assert.is_false(corner:IsShown())
      ResetMockAtlases()
    end)

    it("restyles every panel when a theme is applied", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Palette = { Body = { 0.2, 0.1, 0.05, 0.9 } } })
      assert.are.same({ 0.2, 0.1, 0.05, 0.9 }, rgba(bag.fill._colorTexture))
      assert.are.same({ 0.2, 0.1, 0.05, 0.9 }, rgba(bank.fill._colorTexture))
    end)

    it("fills the body with art when the theme names some, tiled and tinted, and back", function()
      local bag = nextBag:Create(ctx())
      apply({ Textures = { Marble = "Interface\\FrameGeneral\\UI-Background-Marble" },
        Palette = { Stone = { 0.8, 0.8, 0.9, 1 } },
        Panel = { Fill = { Texture = "Marble", Color = "Stone", HorizTile = true, VertTile = true } } })
      assert.are.equal("Interface\\FrameGeneral\\UI-Background-Marble", bag.fill:GetTexture())
      assert.are.equal("REPEAT", bag.fill._wrapH)
      assert.is_true(bag.fill:GetHorizTile())
      assert.are.same({ 0.8, 0.8, 0.9, 1 }, { bag.fill:GetVertexColor() })
      backToDefault()
      assert.is_nil(bag.fill:GetTexture())
      assert.are.same(style.Color.Body, rgba(bag.fill._colorTexture))
      assert.is_false(bag.fill:GetHorizTile())
      assert.are.same({ 1, 1, 1, 1 }, { bag.fill:GetVertexColor() })
    end)

    it("feathers its inner edge in its color, or not at all", function()
      local bag = nextBag:Create(ctx())
      apply({ Palette = { Ink = { 0.1, 0.2, 0.3, 0.5 } }, Panel = { Feather = { Color = "Ink" } } })
      local g = bag.feather._gradient
      assert.are.same({ 0.1, 0.2, 0.3, 0.5 }, { g.max.r, g.max.g, g.max.b, g.max.a })
      assert.are.equal(0, g.min.a)
      apply({ Panel = { Feather = false } })
      assert.are.equal(0, bag.feather._gradient.max.a)
      assert.are.equal(0, bag.outerFeather._gradient.min.a)
    end)

    it("washes its top in the color for what it shows, at its height and blend, or not at all", function()
      local bank = nextBank:Create(ctx())
      bank:SetWash("Warbank", true)
      apply({ Palette = { Sea = { 0, 0.5, 0.6, 0.3 } }, Panel = { Wash = { Height = 100, BlendMode = "BLEND" },
        Washes = { Warbank = "Sea" } } })
      assert.are.same({ 0, 0.5, 0.6, 0.3 }, bank.washColor)
      assert.are.equal(0.3, bank.wash._gradient.max.a)
      assert.are.equal(100, bank.wash:GetHeight())
      assert.are.equal("BLEND", bank.wash:GetBlendMode())
      assert.is_true(bank.wash:IsShown())
      apply({ Panel = { Wash = false } })
      assert.is_false(bank.wash:IsShown())
      backToDefault()
      assert.is_true(bank.wash:IsShown())
      assert.are.same(style.Color.WarbankWash, bank.washColor)
    end)

    it("draws its border in its color, alpha and size, on full panels too when it says, or never", function()
      db.size = "small"
      local bag = nextBag:Create(ctx())
      apply({ Panel = { Edge = { Color = "Gold", Alpha = 0.8, Size = 2 } } })
      local top, left = bag.edges[1], bag.edges[3]
      assert.are.same({ 1, 0.84, 0.5, 0.8 }, { top:GetVertexColor() })
      assert.are.equal(2, top:GetHeight())
      assert.are.equal(2, left:GetWidth())
      assert.is_true(top:IsShown())
      apply({ Panel = { Edge = false } })
      assert.is_false(top:IsShown())
      db.size = "full"
      local full = nextBag:Create(ctx())
      assert.is_false(full.edges[1]:IsShown())
      apply({ Panel = { Edge = { Full = true } } })
      assert.is_true(full.edges[1]:IsShown())
    end)

    -- ElvUI outside its pixel mode draws a black line inside and one outside every edge (General/Toolkit.lua,
    -- SetTemplate): the body's border draws its Outlines (NextControls' outlines) with it, shown, faded and gone with it.
    it("draws its border's outlines with its border, at its strength, and none without them", function()
      db.size = "small"
      local bag = nextBag:Create(ctx())
      apply({ Panel = { Edge = { Color = "Gold", Alpha = 1, Size = 1,
        Outlines = { { Offset = 1, Color = "Black", Size = 1 }, { Offset = -1, Color = "Black", Size = 1 } } } } })
      local rings = bag.edgeOutlines.rings
      assert.are.equal(2, #rings)
      for _, ring in ipairs(rings) do
        for _, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do
          assert.is_true(ring[side]:IsShown(), side)
          assert.are.equal(1, ring[side]._colorTexture.a, side)
        end
      end
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", -1, 1 }, { rings[1].Top:GetPoint(1) })
      bag:paintEdges(0.5)
      assert.are.equal(0.5, rings[2].Left._colorTexture.a, "faded with the border")
      apply({ Panel = { Edge = { Color = "Gold", Alpha = 1, Size = 1 } } })
      assert.is_false(rings[1].Top:IsShown(), "a border without outlines")
      apply({ Panel = { Edge = false } })
      assert.is_false(rings[1].Top:IsShown(), "no border")
      db.size = "full"
      local full = nextBag:Create(ctx())
      apply({ Panel = { Edge = { Outlines = { { Offset = 1, Color = "Black", Size = 1 } } } } })
      assert.is_false(full.edgeOutlines.rings[1].Top:IsShown(), "a full panel without its border")
      apply({ Panel = { Edge = { Full = true, Outlines = { { Offset = 1, Color = "Black", Size = 1 } } } } })
      assert.is_true(full.edgeOutlines.rings[1].Top:IsShown(), "a full panel with it")
    end)

    -- Found in review: no spec took the outlines through a size switch.
    it("shows its border's outlines with its border through a size switch, and not on a full panel without it", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      apply({ Panel = { Edge = { Color = "Gold", Size = 1, Outlines = { { Offset = 1, Color = "Black", Size = 1 } } } } })
      local ring = bag.edgeOutlines.rings[1]
      assert.is_false(ring.Top:IsShown(), "a full panel without its border")
      bag.sizeButton:GetScript("OnClick")(bag.sizeButton, "LeftButton")
      tween.driver:GetScript("OnUpdate")(tween.driver, style.Time.Morph / 2)
      assert.are.equal(bag.edges[1]:IsShown(), ring.Top:IsShown(), "with the border through the switch")
      finishTweens()
      assert.is_true(bag:IsSmall())
      assert.is_true(ring.Top:IsShown(), "small")
      bag.sizeButton:GetScript("OnClick")(bag.sizeButton, "LeftButton")
      tween.driver:GetScript("OnUpdate")(tween.driver, style.Time.Morph / 2)
      assert.is_true(bag.edges[1]:IsShown(), "the border fading out on the way back")
      assert.is_true(ring.Top:IsShown(), "and its outlines with it")
      assert.is_true(select(4, ring.Top:GetVertexColor()) <= 1)
      finishTweens()
      assert.is_false(ring.Top:IsShown(), "full again")
    end)

    it("keeps a border it draws at both sizes through a switch", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      apply({ Panel = { Edge = { Full = true } } })
      bag.sizeButton:GetScript("OnClick")(bag.sizeButton, "LeftButton")
      tween.driver:GetScript("OnUpdate")(tween.driver, style.Time.Morph / 2)
      assert.are.equal(0.35, bag.edges[1]:GetAlpha(), "never fades")
      finishTweens()
      assert.is_true(bag.edges[1]:IsShown())
      assert.are.equal(0.35, bag.edges[1]:GetAlpha())
    end)

    it("lights a drop target in its glow, or not at all", function()
      local bag = nextBag:Create(ctx())
      apply({ Panel = { DropGlow = { Color = "Gold", Alpha = 0.4, BlendMode = "BLEND" } } })
      bag:SetDropGlow(true)
      finishTweens()
      assert.are.equal(0.4, bag.dropGlow:GetAlpha())
      local r, g, b = bag.dropGlow:GetVertexColor()
      assert.are.same({ 1, 0.84, 0.5 }, { r, g, b })
      assert.are.equal("BLEND", bag.dropGlow:GetBlendMode())
      bag:SetDropGlow(false)
      finishTweens()
      apply({ Panel = { DropGlow = false } })
      bag:SetDropGlow(true)
      finishTweens()
      assert.is_false(bag.dropGlow:IsShown())
    end)
  end)

  -- A texture's alpha is its vertex color's (next-themes.md §10, FloatingChatFrame.lua): coloring a
  -- texture must never undo the alpha it shows, and a fade must never undo its theme's alpha.
  describe("alphas", function()
    it("keeps the title's glow dark through a theme applied, and lit while hovered", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.are.equal(0, bag.titleGlow:GetAlpha())
      apply({ Header = { TitleGlow = { Color = "White" } } })
      assert.are.equal(0, bag.titleGlow:GetAlpha(), "still dark")
      bag.titleButton:GetScript("OnEnter")(bag.titleButton)
      finishTweens()
      apply({ Header = { TitleGlow = { Color = "Gold" } } })
      assert.are.equal(0.3, bag.titleGlow:GetAlpha(), "still lit")
      local r, g, b = bag.titleGlow:GetVertexColor()
      assert.are.same({ 1, 0.84, 0.5 }, { r, g, b })
    end)

    it("draws a small panel's border at its theme's alpha after a size switch, fading by it on the way", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag.sizeButton:GetScript("OnClick")(bag.sizeButton, "LeftButton")
      tween.driver:GetScript("OnUpdate")(tween.driver, style.Time.Morph + 0.001)
      tween.driver:GetScript("OnUpdate")(tween.driver, style.Time.MorphFade / 2)
      local fading = select(4, bag.edges[1]:GetVertexColor())
      assert.is_true(fading > 0 and fading < 0.35, "part of 0.35 on the way: " .. fading)
      finishTweens()
      for _, edge in ipairs(bag.edges) do
        assert.are.equal(0.35, edge:GetAlpha())
      end
      bag.sizeButton:GetScript("OnClick")(bag.sizeButton, "LeftButton")
      finishTweens()
      bag.sizeButton:GetScript("OnClick")(bag.sizeButton, "LeftButton")
      finishTweens()
      assert.are.equal(0.35, bag.edges[1]:GetAlpha(), "the same after any number of switches")
    end)

    it("keeps the spark dark through a theme applied while the shimmer waits", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      -- A shimmer starting over: it waits before the spark glides in, the spark dark meanwhile.
      tween:Stop(bag.spark)
      apply({ Header = { Spark = { Color = "Lavender" } } })
      assert.is_true(tween:IsPlaying(bag.spark))
      assert.are.equal(0, bag.spark:GetAlpha())
      apply({ Header = { Spark = { Color = "White" } } })
      assert.are.equal(0, bag.spark:GetAlpha())
    end)

    it("keeps a hidden drop glow dark through a theme applied, and fades it in from nothing", function()
      local bag = nextBag:Create(ctx())
      apply({ Panel = { DropGlow = { Color = "White" } } })
      assert.are.equal(0, bag.dropGlow:GetAlpha())
      bag:SetDropGlow(true)
      tween.driver:GetScript("OnUpdate")(tween.driver, 0.01)
      assert.is_true(bag.dropGlow:GetAlpha() < 0.12)
    end)

    it("lets the cloud settle when a theme turns the spark off mid-shimmer", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag.cloud.swell = 0.8
      apply({ Header = { Spark = false } })
      assert.are.equal(0, bag.cloud.swell)
    end)
  end)

  describe("the header", function()
    it("writes the title in its role, where its layout puts it", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Fonts = { Big = { Size = 30, Color = "Gold" } }, Header = { Title = { Font = "Big" } },
        Layout = { TitleInset = 10, TitleTop = 30 } })
      assert.are.equal(style:Font("Big"), bag.title:GetFontObject())
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", style.PAD + 10 + TEXT, -30 + TEXT }, { bag.title:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -(style.PAD + 10) + TEXT, -30 + TEXT }, { bank.title:GetPoint(1) })
    end)

    it("lights the title's glow on hover, by its alpha and spread, or not at all", function()
      local bag = nextBag:Create(ctx())
      apply({ Header = { TitleGlow = { Texture = "Glow", Color = "White", Alpha = 0.5, X = 10, Y = 5 } } })
      local glow = bag.titleGlow
      -- From the body's corner by whole pixels (docs/next-pixel-perfect.md): the title's place less the
      -- spread, as wide as its text (rounded up) and as tall as its font, plus the spread on each side.
      local inset = style.PAD + style.TITLE_INSET
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", inset - 10, -(style.TITLE_TOP - 5) }, { glow:GetPoint(1) })
      local _, fontHeight = bag.title:GetFont()
      assert.are.same({ math.ceil(bag.title:GetStringWidth()) + 20, fontHeight + 10 }, { glow:GetSize() })
      local r, g, b = glow:GetVertexColor()
      assert.are.same({ 1, 1, 1 }, { r, g, b })
      bag.titleButton:GetScript("OnEnter")(bag.titleButton)
      finishTweens()
      assert.are.equal(0.5, glow:GetAlpha())
      bag.titleButton:GetScript("OnLeave")(bag.titleButton)
      finishTweens()
      apply({ Header = { TitleGlow = false } })
      bag.titleButton:GetScript("OnEnter")(bag.titleButton)
      finishTweens()
      assert.are.equal(0, glow:GetAlpha())
      assert.is_false(glow:IsShown())
    end)

    it("draws its cloud's puffs, as many as it lists, or no cloud", function()
      local bag = nextBag:Create(ctx())
      local built = #bag.cloud.puffs
      apply({ Header = { Cloud = { Puffs = {
        { F = 0.2, Y = 0, W = 40, H = 30, Color = "White", A = 0.3 },
        { F = 0.6, Y = 4, W = 20, H = 20, Color = "Gold", A = 0.2 },
      } } } })
      assert.are.equal(2, #bag.cloud.puffs)
      local r, g, b = bag.cloud.puffs[1].texture:GetVertexColor()
      assert.are.same({ 1, 1, 1 }, { r, g, b })
      assert.are.equal(40, bag.cloud.puffs[1].texture:GetWidth())
      local hidden = 0
      for _, t in ipairs(bag.cloud.pool) do
        if not t:IsShown() then hidden = hidden + 1 end
      end
      assert.are.equal(built - 2, hidden, "the puffs it no longer lists are hidden")
      apply({ Header = { Cloud = false } })
      for _, t in ipairs(bag.cloud.pool) do assert.is_false(t:IsShown()) end
      assert.is_false(bag.cloud.join:IsShown())
      bag.cloud.driver:GetScript("OnUpdate")(bag.cloud.driver, 0.1)
      backToDefault()
      assert.are.equal(built, #bag.cloud.puffs)
      assert.is_true(bag.cloud.join:IsShown())
    end)

    it("draws its ribbon's lines, as many as it lists, at its length and thickness, or none", function()
      local bag = nextBag:Create(ctx())
      apply({ Header = { Ribbon = { Length = 200, Thickness = 4, Color = "Lavender", Glow = { { 0, 1 }, { 3, 0.2 } } } } })
      assert.are.equal(2, #bag.ribbonLines)
      local line = bag.ribbonLines[2]
      assert.are.equal(200, line:GetWidth())
      assert.are.equal(4, line:GetHeight())
      local g = line._gradient
      assert.are.same({ 0.78, 0.72, 1.0, 0.2 }, { g.max.r, g.max.g, g.max.b, g.max.a })
      assert.are.equal(bag.ribbonLines[1], bag.ribbon)
      local shown = 0
      for _, l in ipairs(bag.ribbonPool) do if l:IsShown() then shown = shown + 1 end end
      assert.are.equal(2, shown)
      apply({ Header = { Ribbon = false } })
      for _, l in ipairs(bag.ribbonPool) do assert.is_false(l:IsShown()) end
    end)

    it("glides its spark in at its size and color, or never", function()
      local bag = nextBag:Create(ctx())
      apply({ Header = { Spark = { Texture = "Sparkle", Size = 40, Growth = 0, Color = "White", BlendMode = "ADD" } } })
      assert.are.equal(40, bag.spark:GetWidth())
      local r, g, b = bag.spark:GetVertexColor()
      assert.are.same({ 1, 1, 1 }, { r, g, b })
      apply({ Header = { Spark = false } })
      bag:Show(ctx())
      assert.is_false(tween:IsPlaying(bag.spark))
      assert.is_false(bag.spark:IsShown())
    end)

    it("sizes, spaces and tints its buttons, with its own icons by key, and back", function()
      local bag = nextBag:Create(ctx())
      apply({ Layout = { HeaderButton = 30, HeaderButtonGap = 4, HeaderButtonTop = 20 },
        Header = { Buttons = { Color = "Gold", HoverColor = "Lavender",
          Icons = { bagsButton = { Atlas = "my-bags" }, sizeButtonFull = { Texture = "Interface\\Small" } } } } })
      local first, second = bag.headerButtons[1], bag.headerButtons[2]
      assert.are.equal(30, first:GetWidth())
      assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -style.PAD, -20 }, { first:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", first, "TOPLEFT", -4, 0 }, { second:GetPoint(1) })
      assert.are.same({ 1, 0.84, 0.5, 1 }, { first.icon:GetVertexColor() })
      first:GetScript("OnEnter")(first)
      assert.are.same({ 0.78, 0.72, 1.0, 1 }, { first.icon:GetVertexColor() })
      first:GetScript("OnLeave")(first)
      assert.are.same({ 1, 0.84, 0.5, 1 }, { first.icon:GetVertexColor() })
      assert.are.equal("my-bags", bag.bagsButton.icon:GetAtlas())
      assert.are.equal("Interface\\Small", bag.sizeButton.icon:GetTexture())
      backToDefault()
      assert.are.equal("bags", NextIconName(bag.bagsButton))
      assert.is_nil(bag.bagsButton.icon:GetAtlas())
      assert.are.equal("small", NextIconName(bag.sizeButton))
      assert.are.same({ 0.85, 0.82, 1, 1 }, { first.icon:GetVertexColor() })
    end)
  end)

  -- Every header button is a glyph in the gear's style (asked: "make icons for each button we use ...
  -- in the same style"; "these buttons should be colorable via themes, and even replacable with custom
  -- art"). A tint suits a white glyph and darkens full-color art into a silhouette (asked with a
  -- Parchment screenshot), so a theme's own art says which it is (Glyph = false: art).
  -- The Plain theme (docs/next-plain-theme.md): Blizzard's close button sits in the window's top corner; the other
  -- header buttons go in the title bar beside it, the row starting RowStart in from the outer edge.
  describe("a header row starting past a pinned button (RowStart)", function()
    it("starts the row RowStart in, and leaves the title the room the row and the pins take, once", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      apply({ Header = { Title = { Font = "Title", Justify = "CENTER" }, Buttons = { RowStart = 30,
        Pinned = { closeButton = { Point = "TOPOUTER", X = 1, Y = 0 } } } } })
      local first
      for _, button in ipairs(bag.headerButtons) do
        if button:IsShown() and button ~= bag.closeButton then
          first = first or button
        end
      end
      local point, rel, relPoint, x = first:GetPoint(1)
      assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -30 }, { point, rel, relPoint, x })
      local inset = bag:InnerPad() + style.TITLE_INSET
      local room = 30 + bag:headerButtonsWidth()
      assert.are.equal(bag:BodyWidth() - inset - room - 12, bag.title:GetWidth())
    end)
  end)

  -- The Plain theme (docs/next-plain-theme.md, round three; asked: "remove all top bar buttons, make sure our bag title
  -- is always correctly centered from the right of the bag button, to the left of the close button", and "bring back
  -- the drop down menu with these options, just like the original bags"): a theme can put its header's row in a menu
  -- on a bag button at a corner (Header.Buttons.Menu, NextMenuButton).
  describe("a header row in a menu (Header.Buttons.Menu)", function()
    local BAGSLOTS = "Interface\\Containerframe\\Bagslots2x"
    local function menuTheme()
      apply({ Header = { Title = { Font = "Title", Justify = "CENTER" }, Buttons = {
        Menu = { Point = "TOPINNER", X = -12, Y = -15, Width = 40, Height = 40,
          Layers = { { Texture = BAGSLOTS, TexCoords = { 0, 0.2, 0, 1 } } } },
        Pinned = { closeButton = { Point = "TOPOUTER", X = 1, Y = 0 } } } } })
    end

    after_each(function()
      backToDefault()
    end)

    it("takes its row's buttons out of the header, keeping whether the panel shows them, and puts them back after", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local level = bag.bagsButton:GetFrameLevel()
      menuTheme()
      assert.is_true(bag.menuButton.frame:IsShown())
      assert.are.equal(bag.menuHolder, bag.bagsButton:GetParent())
      assert.is_true(bag.bagsButton:IsShown(), "still shown by the panel, for the menu")
      assert.is_false(bag.bagsButton:IsVisible())
      assert.are.equal(bag.frame, bag.closeButton:GetParent(), "a pinned button stays")
      assert.is_true(bag.closeButton:IsVisible())
      backToDefault()
      assert.is_false(bag.menuButton.frame:IsShown())
      assert.are.equal(bag.frame, bag.bagsButton:GetParent())
      assert.is_true(bag.bagsButton:IsVisible())
      assert.is_true(bag.bagsButton:GetFrameLevel() > bag.overlay:GetFrameLevel(), "over the frame above the content again")
      assert.are.equal(level, bag.bagsButton:GetFrameLevel(), "at the level it was made at")
    end)

    -- A new parent changes a frame's level (Blizzard's LFDFrame.lua, FrameUtil.SetParentMaintainRenderLayering), and a
    -- button back from the holder at one above the panel sat under a small panel's mover, which lies over the title row
    -- and took its clicks (reported: after the Plain theme and back, the header buttons did nothing until a reload).
    it("gives its row's buttons back their clicks over a small panel's mover", function()
      db.size = "small"
      local bag = opened(function(c) return nextBag:Create(c) end)
      menuTheme()
      backToDefault()
      for _, key in ipairs({ "settingsButton", "anchorButton", "bagsButton", "sizeButton" }) do
        assert.is_true(bag[key]:GetFrameLevel() > bag.mover:GetFrameLevel(), key)
        assert.is_true(bag[key]:GetFrameLevel() > bag.overlay:GetFrameLevel(), key)
      end
    end)

    it("centers its title between the bag button and the close button, on either side", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local bank = opened(function(c) return nextBank:Create(c) end)
      menuTheme()
      -- The bag button reaches 28 in (12 out, 40 wide); the close takes its width less the pixel it sits past the edge.
      local close = style.HEADER_BUTTON - 1
      local p, rel, rp, x = bag.title:GetPoint(1)
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 28 + TEXT }, { p, rel, rp, x })
      assert.are.equal(bag:BodyWidth() - 28 - close, bag.title:GetWidth())
      assert.are.equal("CENTER", bag.title:GetJustifyH())
      p, rel, rp, x = bank.title:GetPoint(1)
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -28 + TEXT }, { p, rel, rp, x })
      assert.are.equal(bank:BodyWidth() - 28 - close, bank.title:GetWidth())
    end)

    it("lists the backpack's actions in its menu, Open Options Screen last, its toggles checked as they are", function()
      local list
      override(StubBetterBagsModule("ContextMenu"), "Show", function(_, _, entries) list = entries end)
      local bag = opened(function(c) return nextBag:Create(c) end)
      menuTheme()
      bag.menuButton:Open(ctx())
      local names = {}
      for i = 2, #list do
        names[i - 1] = list[i].text
      end
      -- Its anchor only while small (docs/next-bag-anchor.md); its sort, a right click on its title, in the menu too (asked: "add
      -- the missing button interactions to the plain drop down menu").
      assert.are.same({ "Show Blizzard Bags", "Small Bags", "Sort Bags", "Open Options Screen" }, names)
      assert.is_false(list[2].checked())
      assert.are.equal(bag:IsSmall(), list[3].checked())
      sent = {}
      list[4].func()
      assert.are.same({ "bags/SortBackpack" }, { sent[1] and sent[1][1] }, "sorted as a right click on its title sorts")
    end)

    -- Reported: "right clicking the bag button on plain doesn't seem to sort bags like it does on the other themes".
    it("sorts the backpack on a right click of its bag button, as on its title, and says so", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      menuTheme()
      local frame = bag.menuButton.frame
      sent = {}
      frame:GetScript("OnClick")(frame, "RightButton")
      assert.are.same({ "bags/SortBackpack" }, { sent[1] and sent[1][1] })
      frame:GetScript("OnEnter")(frame)
      local line = GameTooltip.doubleLines[2]
      assert.are.same({ "Right Click", "Sort Bags" }, { line and line.left, line and line.right })
      frame:GetScript("OnLeave")(frame)
    end)

    -- Every bag switches size together (nextPanel:SetSize); only the backpack has a size button, so the bank's menu has the
    -- switch of its own (asked: "minimize/maximize bags, etc, whatever is missing").
    it("lists the switch to small bags in the bank's menu, switching every bag", function()
      local list
      override(StubBetterBagsModule("ContextMenu"), "Show", function(_, _, entries) list = entries end)
      local bag = opened(function(c) return nextBag:Create(c) end)
      local bank = opened(function(c) return nextBank:Create(c) end)
      menuTheme()
      bank.menuButton:Open(ctx())
      local size = list[#list - 1]
      assert.are.equal("Small Bags", size.text)
      assert.are.equal("Open Options Screen", list[#list].text)
      assert.is_false(size.checked())
      size.func()
      finishTweens()
      assert.are.equal("small", db.size)
      assert.is_true(bag:IsSmall() and bank:IsSmall())
      assert.are.equal("sizeButtonSmall", bag.sizeButton.iconKey, "the backpack's size button says so")
      bank.menuButton:Open(ctx())
      assert.is_true(list[#list - 1].checked())
      list[#list - 1].func()
      finishTweens()
      assert.are.equal("full", db.size, "and back")
      assert.is_false(bag:IsSmall() or bank:IsSmall())
      assert.are.equal("sizeButtonFull", bag.sizeButton.iconKey)
    end)

    -- Its anchor's entry names what a click does next (docs/next-bag-anchor.md), as its button's tooltip does.
    it("lists a small backpack's anchor in its menu, named for what a click does next", function()
      db.size = "small"
      local list
      override(StubBetterBagsModule("ContextMenu"), "Show", function(_, _, entries) list = entries end)
      local bag = opened(function(c) return nextBag:Create(c) end)
      menuTheme()
      bag.menuButton:Open(ctx())
      local names = {}
      for i = 2, #list do
        names[i - 1] = list[i].text
      end
      assert.are.same({ "Show Bag Anchor", "Show Blizzard Bags", "Small Bags", "Sort Bags", "Open Options Screen" }, names)
      assert.is_true(list[2].notCheckable)
      list[2].func()
      bag.menuButton:Open(ctx())
      assert.are.equal("Lock Bag", list[2].text)
    end)

    it("draws its bag button again each time it shows (a vendor's portrait)", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      menuTheme()
      local painted = 0
      override(bag.menuButton, "Paint", function() painted = painted + 1 end)
      bag:Hide(ctx())
      finishTweens()
      bag:Show(ctx())
      assert.are.equal(1, painted)
    end)
  end)

  -- The Plain theme (docs/next-plain-theme.md): Blizzard centers a window's title in the room its buttons leave
  -- (PortraitFrameBaseTemplate's TitleContainer). Its click area and glow follow the text where it is drawn.
  describe("a centered title", function()
    it("centers the title in the room the header buttons leave, its button over the text, mirrored on the bank", function()
      local bag, bank = opened(function(c) return nextBag:Create(c) end), opened(function(c) return nextBank:Create(c) end)
      apply({ Header = { Title = { Font = "Title", Justify = "CENTER" } } })
      for _, panel in ipairs({ bag, bank }) do
        local title = panel.title
        assert.are.equal("CENTER", title:GetJustifyH())
        assert.is_false(title:CanWordWrap())
        local inset = panel:InnerPad() + style.TITLE_INSET
        local room = panel:BodyWidth() - inset - (style.PAD + panel:headerButtonsWidth()) - panel:pinnedRoom() - 12
        assert.are.equal(room, title:GetWidth())
        local shift = math.floor((room - math.ceil(title:GetStringWidth())) / 2)
        local point, rel, relPoint, x = panel.titleButton:GetPoint(1)
        if panel.side == "LEFT" then
          assert.are.same({ "TOPRIGHT", panel.body, "TOPRIGHT", -(inset + shift - 8) }, { point, rel, relPoint, x })
        else
          assert.are.same({ "TOPLEFT", panel.body, "TOPLEFT", inset + shift - 8 }, { point, rel, relPoint, x })
        end
      end
      backToDefault()
      assert.are.equal("LEFT", bag.title:GetJustifyH())
      assert.are.equal(bag.title:GetStringWidth(), bag.title:GetWidth(), "as long as it is again")
      assert.is_false(bag.title:IsTruncated())
    end)
  end)

  describe("header icons", function()
    local function color(button)
      local r, g, b = button.icon:GetVertexColor()
      return { r, g, b }
    end

    local function every(panel, fn)
      for _, button in ipairs(panel.headerButtons) do fn(button) end
    end

    it("draws every button in Default's icon color", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      for _, panel in ipairs({ bag, bank }) do
        every(panel, function(button)
          assert.are.same({ 0.85, 0.82, 1, 1 }, { button.icon:GetVertexColor() }, button.key)
          assert.is_false(button.icon:IsDesaturated(), button.key)
        end)
      end
    end)

    it("draws every glyph in the theme's colors, hovered and not", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Palette = { Ink = { 0.2, 0.1, 0.05, 1 }, Wax = { 0.6, 0.1, 0.1, 1 } },
        Header = { Buttons = { Color = "Ink", HoverColor = "Wax" } } })
      for _, panel in ipairs({ bag, bank }) do
        every(panel, function(button) assert.are.same({ 0.2, 0.1, 0.05 }, color(button), button.key) end)
      end
      bag.bagsButton:GetScript("OnEnter")(bag.bagsButton)
      assert.are.same({ 0.6, 0.1, 0.1 }, color(bag.bagsButton))
      bag.bagsButton:GetScript("OnLeave")(bag.bagsButton)
      assert.are.same({ 0.2, 0.1, 0.05 }, color(bag.bagsButton))
    end)

    it("draws a theme's own art in its art colors, and its own glyph in the glyph colors", function()
      local bag = nextBag:Create(ctx())
      apply({ Palette = { Ink = { 0.2, 0.1, 0.05, 1 }, Plain = { 0.9, 0.9, 0.9, 1 } },
        Header = { Buttons = { Color = "Ink", ArtColor = "Plain", ArtHoverColor = "Gold",
          Icons = { anchorButtonFree = { Atlas = "my-art", Glyph = false },
            settingsButton = { Texture = "Interface\\MyGear" },
            bagsButton = { Texture = "Interface\\Sheet", TexCoords = { 0.5, 1, 0, 0.5 }, Glyph = false } } } } })
      assert.are.equal("my-art", bag.anchorButton.icon:GetAtlas())
      assert.are.same({ 0.9, 0.9, 0.9 }, color(bag.anchorButton))
      bag.anchorButton:GetScript("OnEnter")(bag.anchorButton)
      assert.are.same({ 1, 0.84, 0.5 }, color(bag.anchorButton), "art brightens in its own hover color")
      bag.anchorButton:GetScript("OnLeave")(bag.anchorButton)
      assert.are.equal("Interface\\MyGear", bag.settingsButton.icon:GetTexture())
      assert.are.same({ 0.2, 0.1, 0.05 }, color(bag.settingsButton), "a glyph unless it says otherwise")
      assert.are.equal("Interface\\Sheet", bag.bagsButton.icon:GetTexture())
      assert.are.same({ 0.5, 1, 0, 0.5 }, bag.bagsButton.icon._texCoords)
      assert.are.same({ 0.9, 0.9, 0.9 }, color(bag.bagsButton))
      backToDefault()
      assert.are.equal("anchor", NextIconName(bag.anchorButton))
      assert.are.same({ 0, 1, 0, 1 }, bag.bagsButton.icon._texCoords)
    end)

    it("colors one button its own way", function()
      local bank = nextBank:Create(ctx())
      apply({ Palette = { Wax = { 0.6, 0.1, 0.1, 1 } },
        Header = { Buttons = { Icons = { closeButton = { Color = "Wax", HoverColor = "Gold" } } } } })
      assert.are.same({ 0.6, 0.1, 0.1 }, color(bank.closeButton))
      bank.closeButton:GetScript("OnEnter")(bank.closeButton)
      assert.are.same({ 1, 0.84, 0.5 }, color(bank.closeButton))
      bank.closeButton:GetScript("OnLeave")(bank.closeButton)
      assert.are.same({ 0.85, 0.82, 1 }, color(bank.settingsButton), "the others in the theme's")
      assert.are.equal("close", NextIconName(bank.closeButton), "its art kept")
    end)

    -- ElvUI's bag buttons are squares on its default template, their edge in its value color under the pointer
    -- (Modules/Bags/Bags.lua, Modules/Skins/Skins.lua; docs/next-elvui-theme.md): a theme puts every header button on a
    -- backdrop (Header.Buttons.Backdrop), Default on none.
    it("draws every button on the theme's backdrop, its edge lit under the pointer while enabled, and none in Default", function()
      local bag = nextBag:Create(ctx())
      every(bag, function(button)
        assert.is_false(button.fill:IsShown(), button.key)
        assert.is_false(button.edge.Top:IsShown(), button.key)
      end)
      apply({ Palette = { Slate = { 0.1, 0.1, 0.1, 1 }, Ink = { 0, 0, 0, 1 }, Lit = { 0.1, 0.5, 0.8, 1 } },
        Header = { Buttons = { Backdrop = { Fill = { Color = "Slate" }, Edge = { Color = "Ink", Size = 1 },
          HoverEdge = { Color = "Lit", Size = 1 } } } } })
      every(bag, function(button)
        assert.is_true(button.fill:IsShown(), button.key)
        assert.are.same({ 0.1, 0.1, 0.1, 1 }, rgba(button.fill._colorTexture), button.key)
        assert.are.same({ "TOPLEFT", button, "TOPLEFT", 0, 0 }, { button.fill:GetPoint(1) }, button.key)
        for _, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do
          assert.is_true(button.edge[side]:IsShown(), button.key .. " " .. side)
          assert.are.same({ 0, 0, 0, 1 }, rgba(button.edge[side]._colorTexture), button.key .. " " .. side)
        end
      end)
      local settings = bag.settingsButton
      settings:GetScript("OnEnter")(settings)
      assert.are.same({ 0.1, 0.5, 0.8, 1 }, rgba(settings.edge.Top._colorTexture), "lit under the pointer")
      settings:GetScript("OnLeave")(settings)
      assert.are.same({ 0, 0, 0, 1 }, rgba(settings.edge.Top._colorTexture))
      bag:SetHeaderButtonEnabled(settings, false)
      settings:GetScript("OnEnter")(settings)
      assert.are.same({ 0, 0, 0, 1 }, rgba(settings.edge.Top._colorTexture), "not while disabled")
      settings:GetScript("OnLeave")(settings)
      bag:SetHeaderButtonEnabled(settings, true)
      -- ElvUI's close button is bare (Modules/Skins/Skins.lua, HandleCloseButton): an icon's own Backdrop wins, false none.
      apply({ Palette = { Slate = { 0.1, 0.1, 0.1, 1 } },
        Header = { Buttons = { Backdrop = { Fill = { Color = "Slate" }, Edge = { Color = "Black", Size = 1 } },
          Icons = { closeButton = { Backdrop = false } } } } })
      assert.is_false(bag.closeButton.fill:IsShown())
      assert.is_false(bag.closeButton.edge.Top:IsShown())
      assert.is_true(bag.settingsButton.fill:IsShown(), "the others on the buttons' backdrop")
      backToDefault()
      every(bag, function(button)
        assert.is_false(button.fill:IsShown(), button.key)
        assert.is_false(button.edge.Left:IsShown(), button.key)
      end)
    end)

    -- A white glyph looks the same desaturated, so a disabled button fades (DisabledAlpha) instead,
    -- art desaturated too; under the pointer it stays disabled.
    it("fades a disabled button, glyph or art, hovered or not, and brings it back", function()
      local bank = nextBank:Create(ctx())
      local alpha = style.Theme.Header.Buttons.DisabledAlpha
      assert.is_true(alpha > 0 and alpha < 1)
      bank:SetHeaderButtonEnabled(bank.settingsButton, false)
      assert.is_false(bank.settingsButton:IsEnabled())
      assert.are.same({ 0.85, 0.82, 1, alpha }, { bank.settingsButton.icon:GetVertexColor() })
      assert.is_false(bank.settingsButton.icon:IsDesaturated())
      bank.settingsButton:GetScript("OnEnter")(bank.settingsButton)
      assert.are.same({ 0.85, 0.82, 1, alpha }, { bank.settingsButton.icon:GetVertexColor() })
      bank.settingsButton:GetScript("OnLeave")(bank.settingsButton)
      bank:SetHeaderButtonEnabled(bank.settingsButton, true)
      assert.are.same({ 0.85, 0.82, 1, 1 }, { bank.settingsButton.icon:GetVertexColor() })
      apply({ Header = { Buttons = { DisabledAlpha = 0.5, Icons = { settingsButton = { Atlas = "my-art", Glyph = false } } } } })
      bank:SetHeaderButtonEnabled(bank.settingsButton, false)
      local _, _, _, a = bank.settingsButton.icon:GetVertexColor()
      assert.are.equal(0.5, a)
      assert.is_true(bank.settingsButton.icon:IsDesaturated())
      bank:SetHeaderButtonEnabled(bank.settingsButton, true)
      assert.is_false(bank.settingsButton.icon:IsDesaturated())
    end)

    it("keeps a button disabled through a theme switch", function()
      local bank = nextBank:Create(ctx())
      bank:SetHeaderButtonEnabled(bank.settingsButton, false)
      apply({ Header = { Buttons = { DisabledAlpha = 0.4 } } })
      local _, _, _, a = bank.settingsButton.icon:GetVertexColor()
      assert.are.equal(0.4, a)
    end)

    -- Asked: "we need to scale our icons as part of the quiet theme (icon scale should be part of
    -- theme spec in sonata)". An icon's size is a share of its button (Header.Buttons.Scale, times its
    -- own Scale), centered in it; the button, its click area and its place stay the layout's. Both in
    -- whole pixels, the icon centered by its top left with the odd pixel to the right and bottom
    -- (docs/next-pixel-perfect.md).
    local function iconSize(button)
      return { button.icon:GetWidth(), button.icon:GetHeight() }
    end

    it("draws every icon its button's size in Default, centered on it", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      for _, panel in ipairs({ bag, bank }) do
        every(panel, function(button)
          assert.are.same({ style.HEADER_BUTTON, style.HEADER_BUTTON }, iconSize(button), button.key)
          assert.are.same({ "TOPLEFT", button, "TOPLEFT", 0, 0 }, { button.icon:GetPoint(1) }, button.key)
        end)
      end
    end)

    it("scales every icon in its button by the theme's Scale, one icon by its own too", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Header = { Buttons = { Scale = 0.5, Icons = { closeButton = { Scale = 0.5 } } } } })
      assert.are.same({ 11, 11 }, iconSize(bag.settingsButton))
      assert.are.same({ 11, 11 }, iconSize(bag.sizeButton))
      assert.are.same({ 6, 6 }, iconSize(bank.closeButton), "5.5 rounded to a whole pixel")
      assert.are.equal(22, bag.settingsButton:GetWidth(), "the button keeps its size")
      assert.are.same({ "TOPLEFT", bag.settingsButton, "TOPLEFT", 5, -5 }, { bag.settingsButton.icon:GetPoint(1) })
      assert.are.same({ "TOPLEFT", bank.closeButton, "TOPLEFT", 8, -8 }, { bank.closeButton.icon:GetPoint(1) })
      bag:UpdateSizeButton()
      assert.are.same({ 11, 11 }, iconSize(bag.sizeButton), "through a size switch")
      apply({ Layout = { HeaderButton = 30 }, Header = { Buttons = { Scale = 0.5 } } })
      assert.are.same({ 15, 15 }, iconSize(bag.settingsButton), "a share of the layout's button")
      backToDefault()
      assert.are.same({ 22, 22 }, iconSize(bag.settingsButton))
      assert.are.same({ 22, 22 }, iconSize(bank.closeButton))
    end)

    -- GW2_UI highlights its buttons by drawing art over their icon while hovered (a button's highlight texture: its
    -- bag's `-down` art, its micro menu's own icon again, Micromenu/micromenu.lua). Asked: one highlight for every
    -- side button, as the Show Blizzard Bags one does.
    it("draws an icon's highlight over it under the pointer, in its blend mode, never while disabled", function()
      local bag = nextBag:Create(ctx())
      apply({ Header = { Buttons = { Icons = {
        closeButton = { Texture = "Interface\\Spec\\close.png", Glyph = false,
          Highlight = { Texture = "Interface\\Spec\\close-hover.png" } },
        anchorButtonFree = { Atlas = "spec-anchor", Highlight = { Atlas = "spec-anchor", BlendMode = "ADD" } },
      } } } })
      local close, anchor = bag.closeButton, bag.anchorButton
      assert.are.equal("Interface\\Spec\\close.png", close.icon:GetTexture())
      assert.is_false(close.highlight:IsShown())
      close:GetScript("OnEnter")(close)
      assert.are.equal("Interface\\Spec\\close.png", close.icon:GetTexture(), "the icon stays")
      assert.is_true(close.highlight:IsShown())
      assert.are.equal("Interface\\Spec\\close-hover.png", close.highlight:GetTexture())
      assert.are.equal("BLEND", close.highlight:GetBlendMode())
      assert.are.same({ close.icon:GetPoint(1) }, { close.highlight:GetPoint(1) }, "over it")
      assert.are.same({ close.icon:GetSize() }, { close.highlight:GetSize() })
      close:GetScript("OnLeave")(close)
      assert.is_false(close.highlight:IsShown())
      anchor:GetScript("OnEnter")(anchor)
      assert.are.equal("spec-anchor", anchor.highlight:GetAtlas())
      assert.are.equal("ADD", anchor.highlight:GetBlendMode())
      anchor:GetScript("OnLeave")(anchor)
      bag:SetHeaderButtonEnabled(close, false)
      close:GetScript("OnEnter")(close)
      assert.is_false(close.highlight:IsShown(), "disabled")
      close:GetScript("OnLeave")(close)
      backToDefault()
      close:GetScript("OnEnter")(close)
      assert.is_false(close.highlight:IsShown(), "a theme without one")
      close:GetScript("OnLeave")(close)
    end)

    -- The Plain theme (docs/next-plain-theme.md): Blizzard's close button has art of its own pressed and disabled
    -- (UIPanelCloseButtonNoScripts: RedButton-exit-pressed, RedButton-Exit-Disabled).
    it("draws an icon's own art while pressed and while disabled, its disabled art neither dimmed nor grayed", function()
      local bag = nextBag:Create(ctx())
      apply({ Header = { Buttons = { Icons = { closeButton = { Atlas = "RedButton-Exit", Glyph = false,
        Pushed = { Atlas = "RedButton-exit-pressed" }, Disabled = { Atlas = "RedButton-Exit-Disabled" } } } } } })
      local close = bag.closeButton
      assert.are.equal("RedButton-Exit", close.icon:GetAtlas())
      close:GetScript("OnMouseDown")(close, "LeftButton")
      assert.are.equal("RedButton-exit-pressed", close.icon:GetAtlas())
      close:GetScript("OnMouseUp")(close, "LeftButton")
      assert.are.equal("RedButton-Exit", close.icon:GetAtlas())
      close:GetScript("OnMouseDown")(close, "LeftButton")
      close:GetScript("OnLeave")(close)
      assert.are.equal("RedButton-Exit", close.icon:GetAtlas(), "not once the pointer leaves")
      bag:SetHeaderButtonEnabled(close, false)
      assert.are.equal("RedButton-Exit-Disabled", close.icon:GetAtlas())
      assert.is_false(close.icon:IsDesaturated())
      local _, _, _, a = close.icon:GetVertexColor()
      assert.are.equal(select(4, style:RGBA(style.Theme.Header.Buttons.ArtColor)), a, "not dimmed")
      close:GetScript("OnMouseDown")(close, "LeftButton")
      assert.are.equal("RedButton-Exit-Disabled", close.icon:GetAtlas(), "not pressed while disabled")
      close:GetScript("OnMouseUp")(close, "LeftButton")
      bag:SetHeaderButtonEnabled(close, true)
      assert.are.equal("RedButton-Exit", close.icon:GetAtlas())
      backToDefault()
      bag:SetHeaderButtonEnabled(close, false)
      assert.are.equal(style:TexturePath(style.Theme.Header.Buttons.Icons.closeButton.Texture), close.icon:GetTexture(),
        "a theme without: its icon, dimmed")
      bag:SetHeaderButtonEnabled(close, true)
    end)

    it("names the button whose icon the theme does not give", function()
      local bag = nextBag:Create(ctx())
      assert.has_error(function() bag:SetHeaderIcon(bag.bagsButton, "nopeButton") end,
        "the Next theme has no icon for nopeButton")
    end)
  end)

  -- Asked, for the Guild Wars 2 theme: "you can move the top icon buttons to be side buttons, and side buttons
  -- can be left on backpack, and right on other bags" (docs/next-gw2-theme.md).
  describe("a side rail (Header.Buttons.Rail)", function()
    local RAIL = { Width = 40, Top = 64, Gap = 6,
      Fill = { Texture = "Interface\\AddOns\\Spec\\rail.png", TexCoords = { 0, 1, 0, 0.5 } } }

    local function shown(panel)
      local out = {}
      for _, button in ipairs(panel.headerButtons) do
        if button:IsShown() then table.insert(out, button) end
      end
      return out
    end

    local function coords(texture)
      local ulx, uly, _, lly, urx = texture:GetTexCoord()
      return { ulx, urx, uly, lly }
    end

    it("puts the header buttons down the backpack's left and the bank's right, from its top, centered across it", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Header = { Buttons = { Rail = RAIL } } })
      local x, step = math.floor((40 - style.HEADER_BUTTON) / 2), style.HEADER_BUTTON + 6
      assert.is_true(#shown(bag) > 1 and #shown(bank) > 1)
      for i, button in ipairs(shown(bag)) do
        assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", x, -(64 + (i - 1) * step) }, { button:GetPoint(1) }, button.key)
      end
      for i, button in ipairs(shown(bank)) do
        assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -x, -(64 + (i - 1) * step) }, { button:GetPoint(1) }, button.key)
      end
    end)

    it("closes the gap a hidden button leaves, and takes the header's gap without its own", function()
      local bag = nextBag:Create(ctx())
      apply({ Header = { Buttons = { Rail = { Width = 40, Top = 64 } } } })
      local list = shown(bag)
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 9, -(64 + style.HEADER_BUTTON + style.HEADER_BUTTON_GAP) },
        { list[2]:GetPoint(1) })
      list[1]:Hide()
      bag:LayoutHeader()
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 9, -64 }, { list[2]:GetPoint(1) })
    end)

    it("draws its strip down the inner side in its art, mirrored on the bank, and none without art or a rail", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      assert.is_false(bag.rail:IsShown(), "Default has no rail")
      apply({ Header = { Buttons = { Rail = RAIL } } })
      assert.is_true(bag.rail:IsShown())
      assert.are.equal("Interface\\AddOns\\Spec\\rail.png", bag.rail:GetTexture())
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 0, 0 }, { bag.rail:GetPoint(1) })
      assert.are.same({ "BOTTOMLEFT", bag.body, "BOTTOMLEFT", 0, 0 }, { bag.rail:GetPoint(2) })
      assert.are.equal(40, bag.rail:GetWidth())
      assert.are.same({ 0, 1, 0, 0.5 }, coords(bag.rail))
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", 0, 0 }, { bank.rail:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", bank.body, "BOTTOMRIGHT", 0, 0 }, { bank.rail:GetPoint(2) })
      assert.are.same({ 1, 0, 0, 0.5 }, coords(bank.rail), "mirrored")
      apply({ Header = { Buttons = { Rail = { Width = 40, Top = 64, Fill = false } } } })
      assert.is_false(bag.rail:IsShown(), "room for the buttons, no art")
      backToDefault()
      assert.is_false(bag.rail:IsShown())
      assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -style.PAD, -style.HEADER_BUTTON_TOP }, { shown(bag)[1]:GetPoint(1) },
        "back across the header")
    end)

    it("widens the body by the strip, everything inside keeping its room on the inner side", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      local width = style.BODY_WIDTH
      apply({ Header = { Buttons = { Rail = RAIL } } })
      assert.are.equal(width + 40, style.BODY_WIDTH)
      assert.are.equal(style.FEATHER + style.BODY_WIDTH, bag.frame:GetWidth())
      assert.are.equal(width - 2 * style.PAD, bag.root:PreRender().Width, "the content as wide as without one")
      assert.are.equal(width - 2 * style.PAD, bag.root:PreRender().LayoutWidth)
      local inner, pad = style.PAD + 40, style.PAD
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", inner, -style.CONTENT_TOP }, { bag.scroll.frame:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", bag.body, "BOTTOMRIGHT", -pad, bag:ContentBottom() }, { bag.scroll.frame:GetPoint(2) })
      assert.are.same({ "TOPLEFT", bank.body, "TOPLEFT", pad, -style.CONTENT_TOP }, { bank.scroll.frame:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", bank.body, "BOTTOMRIGHT", -inner, bank:ContentBottom() }, { bank.scroll.frame:GetPoint(2) })
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", inner + style.TITLE_INSET + TEXT, -style.TITLE_TOP + TEXT }, { bag.title:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -(inner + style.TITLE_INSET) + TEXT, -style.TITLE_TOP + TEXT }, { bank.title:GetPoint(1) })
      local search = bag.searchBox.frame
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", inner, -style.SEARCH_TOP }, { search:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -pad, -style.SEARCH_TOP }, { search:GetPoint(2) })
      local bankSearch = bank.searchBox.frame
      assert.are.same({ "TOPLEFT", bank.body, "TOPLEFT", pad, -style.SEARCH_TOP }, { bankSearch:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -inner, -style.SEARCH_TOP }, { bankSearch:GetPoint(2) })
      assert.are.same({ "BOTTOMLEFT", bag.body, "BOTTOMLEFT", inner, style.FOOTER - 4 }, { bag.footerLine:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", bag.body, "BOTTOMRIGHT", -pad, style.FOOTER - 4 }, { bag.footerLine:GetPoint(2) })
      assert.are.same({ "BOTTOMRIGHT", bank.body, "BOTTOMRIGHT", -inner, style.FOOTER - 4 }, { bank.footerLine:GetPoint(2) })
      assert.are.same({ "BOTTOMLEFT", bag.body, "BOTTOMLEFT", inner + style.TITLE_INSET + TEXT, style.FOOTER_TEXT + TEXT }, { bag.freeText:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", bank.body, "BOTTOMRIGHT", -(inner + style.TITLE_INSET) + TEXT, style.FOOTER_TEXT + TEXT },
        { bank.freeText:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", bag.body, "BOTTOMRIGHT", -pad, style.FOOTER_MONEY }, { bag.moneyFrame.frame:GetPoint(1) },
        "the money stays on the outer side")
      assert.are.same({ "LEFT", -(inner + style.TITLE_INSET), 1 }, { bag:TitleJoin() })
      assert.are.same({ "RIGHT", inner + style.TITLE_INSET, -1 }, { bank:TitleJoin() })
      backToDefault()
      assert.are.equal(width, style.BODY_WIDTH)
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", pad, -style.CONTENT_TOP }, { bag.scroll.frame:GetPoint(1) })
    end)

    it("keeps what is drawn about the title with it: its glow behind it, its cloud across it", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      local span = bag:CloudSpan()
      apply({ Header = { Buttons = { Rail = RAIL } } })
      local G = style.Theme.Header.TitleGlow
      local inset = style.PAD + 40 + style.TITLE_INSET
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", inset - G.X, -(style.TITLE_TOP - G.Y) }, { bag.titleGlow:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -(inset - G.X), -(style.TITLE_TOP - G.Y) }, { bank.titleGlow:GetPoint(1) })
      assert.are.equal(span + 40, bag:CloudSpan(), "from the window's edge, past the strip")
    end)

    -- The ribbon starts at the window's hard edge, the strip or not, a theme applied after the panel was made too.
    it("starts its sparkles where the ribbon starts, at the window's edge", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      override(math, "random", function() return 0 end)
      local function starts(panel)
        local x = panel.sparkles.options.Spawn()
        return x
      end
      assert.are.equal(bag:BodyLeft(), starts(bag))
      assert.are.equal(bank:BodyLeft() + bank:BodyWidth(), starts(bank))
      apply({ Header = { Buttons = { Rail = RAIL } } })
      assert.are.equal(bag:BodyLeft(), starts(bag))
      assert.are.equal(bank:BodyLeft() + bank:BodyWidth(), starts(bank))
    end)

    -- GW2_UI's side panel stands beside its windows, outside them (docs/next-gw2-theme.md, round two).
    describe("outside the body (Outside)", function()
      local OUTSIDE = { Width = 40, Top = 64, Gap = 6, Outside = true, Fill = RAIL.Fill }

      it("stands the strip beside the body's inner edge, the body and its content keeping their room", function()
        local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
        local width = style.BODY_WIDTH
        apply({ Header = { Buttons = { Rail = OUTSIDE } } })
        assert.are.equal(width, style.BODY_WIDTH)
        assert.are.same({ "TOPRIGHT", bag.body, "TOPLEFT", 0, 0 }, { bag.rail:GetPoint(1) })
        assert.are.same({ "BOTTOMRIGHT", bag.body, "BOTTOMLEFT", 0, 0 }, { bag.rail:GetPoint(2) })
        assert.are.same({ "TOPLEFT", bank.body, "TOPRIGHT", 0, 0 }, { bank.rail:GetPoint(1) })
        assert.are.same({ "BOTTOMLEFT", bank.body, "BOTTOMRIGHT", 0, 0 }, { bank.rail:GetPoint(2) })
        assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", style.PAD, -style.CONTENT_TOP }, { bag.scroll.frame:GetPoint(1) })
        assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", style.PAD + style.TITLE_INSET + TEXT, -style.TITLE_TOP + TEXT }, { bag.title:GetPoint(1) })
        local step = style.HEADER_BUTTON + 6
        for i, button in ipairs(shown(bag)) do
          assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", -(40 - 9), -(64 + (i - 1) * step) }, { button:GetPoint(1) }, button.key)
        end
        for i, button in ipairs(shown(bank)) do
          assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", 40 - 9, -(64 + (i - 1) * step) }, { button:GetPoint(1) }, button.key)
        end
      end)

      -- GW2_UI's side panel runs from its window's top line (GwWindowLeftPanel), the middle of its header.
      it("starts the strip's art Start below the body's top", function()
        local bag = nextBag:Create(ctx())
        apply({ Header = { Buttons = { Rail = { Width = 40, Top = 64, Outside = true, Start = 42, Fill = RAIL.Fill } } } })
        assert.are.same({ "TOPRIGHT", bag.body, "TOPLEFT", 0, -42 }, { bag.rail:GetPoint(1) })
        assert.are.same({ "BOTTOMRIGHT", bag.body, "BOTTOMLEFT", 0, 0 }, { bag.rail:GetPoint(2) })
      end)

      it("hangs the tabs past the strip, and spaces a chained pair for both strips", function()
        local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
        -- A narrow feather and no small minimum, so the tab rails (not the feathers) set the gaps.
        apply({ Layout = { Feather = 10 }, Small = { MinGap = 0 } })
        local gap, small = chain:Gap(bag, bank), chain:SmallGap(bag, bank)
        apply({ Layout = { Feather = 10 }, Small = { MinGap = 0 }, Header = { Buttons = { Rail = OUTSIDE } } })
        assert.are.same({ "TOPRIGHT", bag.body, "TOPLEFT", -40, -style.CONTENT_TOP }, { bag.tabs.frame:GetPoint(1) })
        assert.are.same({ "TOPLEFT", bank.body, "TOPRIGHT", 40, -style.CONTENT_TOP }, { bank.tabs.frame:GetPoint(1) })
        assert.are.equal(gap + 80, chain:Gap(bag, bank))
        assert.are.equal(small + 80, chain:SmallGap(bag, bank))
        backToDefault()
        assert.are.same({ "TOPRIGHT", bag.body, "TOPLEFT", 0, -style.CONTENT_TOP }, { bag.tabs.frame:GetPoint(1) })
      end)
    end)

    -- Asked: "X button should still be top right" (docs/next-gw2-theme.md, round two).
    describe("pinned buttons (Pinned)", function()
      local PINNED = { closeButton = { Point = "TOPRIGHT", X = -5, Y = -4 } }

      it("puts a pinned button at its corner of the body on every panel, by WoW offsets, apart from the rail", function()
        local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
        apply({ Header = { Buttons = { Rail = RAIL, Pinned = PINNED } } })
        assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -5, -4 }, { bag.closeButton:GetPoint(1) })
        assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -5, -4 }, { bank.closeButton:GetPoint(1) })
        local first = shown(bag)[1] == bag.closeButton and shown(bag)[2] or shown(bag)[1]
        assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 9, -64 }, { first:GetPoint(1) }, "the rail starts past it")
        local step = style.HEADER_BUTTON + 6
        local y = 64
        for _, button in ipairs(shown(bank)) do
          if button ~= bank.closeButton then
            assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", -9, -y }, { button:GetPoint(1) }, button.key)
            y = y + step
          end
        end
      end)

      -- A corner named by its side (as ornaments name theirs, next-themes.md §12): drawn for the backpack, whose inner
      -- side is on the left, mirrored on the panels whose inner side is on the right.
      it("pins a button to its top outer corner, top right on the backpack and top left mirrored", function()
        local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
        apply({ Header = { Buttons = { Rail = RAIL, Pinned = { closeButton = { Point = "TOPOUTER", X = -6, Y = -6 } } } } })
        assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -6, -6 }, { bag.closeButton:GetPoint(1) })
        assert.are.same({ "TOPLEFT", bank.body, "TOPLEFT", 6, -6 }, { bank.closeButton:GetPoint(1) })
        apply({ Header = { Buttons = { Pinned = { closeButton = { Point = "BOTTOMINNER", X = 3, Y = 4 } } } } })
        assert.are.same({ "BOTTOMLEFT", bag.body, "BOTTOMLEFT", 3, 4 }, { bag.closeButton:GetPoint(1) })
        assert.are.same({ "BOTTOMRIGHT", bank.body, "BOTTOMRIGHT", -3, 4 }, { bank.closeButton:GetPoint(1) })
      end)

      it("pins a button out of the header row too, and the row closes up without it", function()
        local bag = nextBag:Create(ctx())
        apply({ Header = { Buttons = { Pinned = PINNED } } })
        assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -5, -4 }, { bag.closeButton:GetPoint(1) })
        local rest = {}
        for _, button in ipairs(shown(bag)) do
          if button ~= bag.closeButton then table.insert(rest, button) end
        end
        assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -style.PAD, -style.HEADER_BUTTON_TOP }, { rest[1]:GetPoint(1) })
        assert.are.same({ "TOPRIGHT", rest[1], "TOPLEFT", -style.HEADER_BUTTON_GAP, 0 }, { rest[2]:GetPoint(1) })
        -- The row is as wide as its own buttons, the pinned one not among them.
        local row = #rest * style.HEADER_BUTTON + (#rest - 1) * style.HEADER_BUTTON_GAP
        assert.are.equal(row, bag:headerButtonsWidth())
      end)
    end)

    it("shows a button's tooltip away from the panel, beside the strip", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Header = { Buttons = { Rail = RAIL } } })
      bag.settingsButton:GetScript("OnEnter")(bag.settingsButton)
      assert.are.equal("ANCHOR_LEFT", GameTooltip._anchor)
      bank.closeButton:GetScript("OnEnter")(bank.closeButton)
      assert.are.equal("ANCHOR_RIGHT", GameTooltip._anchor)
      backToDefault()
      bag.settingsButton:GetScript("OnEnter")(bag.settingsButton)
      assert.are.equal("ANCHOR_BOTTOMLEFT", GameTooltip._anchor)
    end)
  end)

  describe("the search box", function()
    -- Blizzard's magnifier is gray only while the box is empty and not typed in, white while it holds a search or is
    -- typed in (SearchBoxTemplate_OnEditFocusLost and OnEditFocusGained, InputBoxTemplates.lua).
    it("draws its magnifier in ActiveColor while it holds a search", function()
      local bag = nextBag:Create(ctx())
      apply({ Palette = { Gray = { 0.6, 0.6, 0.6, 1 } },
        Search = { Icon = { Color = "Gray", Idle = 1, Active = 1, FocusColor = "White", ActiveColor = "White" } } })
      local t = bag.searchBox.textBox
      local icon = t.searchIcon
      assert.are.same({ 0.6, 0.6, 0.6, 1 }, { icon:GetVertexColor() }, "idle")
      t:GetScript("OnEnter")(t)
      assert.are.same({ 0.6, 0.6, 0.6, 1 }, { icon:GetVertexColor() }, "under the pointer, empty")
      t:GetScript("OnLeave")(t)
      t:SetText("potion")
      t:GetScript("OnTextChanged")(t)
      assert.are.same({ 1, 1, 1, 1 }, { icon:GetVertexColor() }, "holding a search")
      t:GetScript("OnEnter")(t)
      assert.are.same({ 1, 1, 1, 1 }, { icon:GetVertexColor() }, "holding a search, under the pointer")
      t:GetScript("OnLeave")(t)
      t:SetText("")
      t:GetScript("OnTextChanged")(t)
      assert.are.same({ 0.6, 0.6, 0.6, 1 }, { icon:GetVertexColor() }, "empty again")
    end)

    -- ElvUI's search box, outside its pixel mode, has a black line inside and one outside its border (SetTemplate).
    it("draws its edge's outlines at their own strength, none without them or on the template's look", function()
      local bag = nextBag:Create(ctx())
      apply({ Search = { Edge = { Color = "Gold", Size = 1, Idle = 0.3, Hover = 0.6, Focus = 1,
        Outlines = { { Offset = 1, Color = "Black", Size = 1 } } } } })
      local ring = bag.searchOutlines.rings[1]
      assert.are.same({ "TOPLEFT", bag.searchBox.frame, "TOPLEFT", -1, 1 }, { ring.Top:GetPoint(1) })
      assert.is_true(ring.Top:IsShown())
      local t = bag.searchBox.textBox
      t:GetScript("OnEnter")(t)
      finishTweens()
      assert.are.equal(1, ring.Top._colorTexture.a, "not the edge's hover strength")
      t:GetScript("OnLeave")(t)
      apply({ Search = { Edge = { Color = "Gold", Size = 1, Idle = 0.3, Hover = 0.6, Focus = 1 } } })
      assert.is_false(ring.Top:IsShown())
      apply({ Search = { Template = true, Edge = { Outlines = { { Offset = 1, Color = "Black", Size = 1 } } } } })
      assert.is_false(ring.Top:IsShown(), "the template's own look")
    end)

    -- The Plain theme (docs/next-plain-theme.md): Blizzard's own bag search box (BagSearchBoxTemplate's border,
    -- InputBoxVisualTemplate), not Next's fill and edges.
    it("keeps its template's own border for a theme that says so, and Next's look for one that does not", function()
      local bag = nextBag:Create(ctx())
      apply({ Search = { Template = true } })
      local t = bag.searchBox.textBox
      for _, key in ipairs({ "Left", "Middle", "Right" }) do
        assert.are.equal(1, t[key]:GetAlpha(), key)
      end
      assert.is_false(bag.searchFill:IsShown())
      for _, edge in ipairs(bag.searchEdges) do
        assert.is_false(edge:IsShown())
      end
      t:GetScript("OnEditFocusGained")(t)
      assert.is_false(bag.searchFill:IsShown(), "focused too")
      t:GetScript("OnEditFocusLost")(t)
      backToDefault()
      for _, key in ipairs({ "Left", "Middle", "Right" }) do
        assert.are.equal(0, t[key]:GetAlpha(), key)
      end
      assert.is_true(bag.searchFill:IsShown())
      assert.is_true(bag.searchEdges[1]:IsShown())
    end)

    -- SearchBoxTemplate's insides (InputBoxTemplates.xml, every client): the magnifier 10 x 10 at LEFT 1, -1, the help and
    -- what is typed 16 in and 20 from the right (TextInsets; Instructions at 16, 0 to -20, 0), the clear button at
    -- RIGHT -3; and the box where the original BetterBags put it (sonata/themes/base.lua: 20 in, 10 from the right),
    -- mirrored on the bank. Reported in game: "search box is completely off" (docs/next-plain-theme.md, round two).
    it("sits Inset in from its body's sides and lays its insides out as its theme says", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Layout = { SearchTop = 30, SearchHeight = 20 }, Search = { Template = true, Inset = { Left = 20, Right = 10 },
        Inner = { IconX = 1, IconY = -1, IconSize = 10, TextLeft = 16, TextRight = 20, ClearRight = 3 },
        HelpColor = { 0.35, 0.35, 0.35, 1 } } })
      local frame = bag.searchBox.frame
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 20, -30 }, { frame:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", bag.body, "TOPRIGHT", -10, -30 }, { frame:GetPoint(2) })
      assert.are.same({ "TOPLEFT", bank.body, "TOPLEFT", 10, -30 }, { bank.searchBox.frame:GetPoint(1) }, "its sides swapped on the bank")
      local t = bag.searchBox.textBox
      assert.are.same({ 10, 10 }, { t.searchIcon:GetSize() })
      assert.are.same({ "LEFT", t, "LEFT", 1, -1 }, { t.searchIcon:GetPoint(1) })
      assert.are.same({ 16 + TEXT, 20 - TEXT, -TEXT, TEXT }, { t:GetTextInsets() })
      assert.are.same({ "TOPLEFT", t, "TOPLEFT", 16 + TEXT, TEXT }, { t.Instructions:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", t, "BOTTOMRIGHT", -20 + TEXT, TEXT }, { t.Instructions:GetPoint(2) })
      assert.are.same("MIDDLE", t.Instructions:GetJustifyV())
      assert.are.same({ "RIGHT", t, "RIGHT", -3, 0 }, { t.clearButton:GetPoint(1) })
      -- InputBoxInstructionsTemplate's own color for its help (its XML <Color>), over the role's.
      assert.are.same({ 0.35, 0.35, 0.35, 1 }, { t.Instructions:GetTextColor() })
      backToDefault()
      assert.are.same(style.Color.Muted, { t.Instructions:GetTextColor() }, "the role's again")
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", style.PAD, -style.SEARCH_TOP }, { frame:GetPoint(1) }, "back to its pads")
      assert.are.equal("TOPLEFT", (t.searchIcon:GetPoint(1)), "Next's own layout again")
    end)

    it("sits where its layout says, in its fill, border and magnifier colors", function()
      local bag = nextBag:Create(ctx())
      apply({ Layout = { SearchTop = 80, SearchHeight = 30 }, Palette = { Field = { 0.3, 0.3, 0.3, 1 } },
        Search = { Fill = "Field", Edge = { Color = "Gold", Size = 2, Idle = 0.5 }, Icon = { Color = "White", Idle = 0.7 } } })
      local frame = bag.searchBox.frame
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", style.PAD, -80 }, { frame:GetPoint(1) })
      assert.are.equal(30, frame:GetHeight())
      assert.are.same({ 0.3, 0.3, 0.3, 1 }, { bag.searchFill:GetVertexColor() })
      assert.are.same({ 1, 0.84, 0.5, 0.5 }, { bag.searchEdges[1]:GetVertexColor() })
      assert.are.equal(2, bag.searchEdges[1]:GetHeight())
      assert.are.equal(2, bag.searchEdges[3]:GetWidth())
      assert.are.same({ 1, 1, 1, 0.7 }, { bag.searchBox.textBox.searchIcon:GetVertexColor() })
      apply({ Search = { Edge = false } })
      for _, edge in ipairs(bag.searchEdges) do assert.is_false(edge:IsShown()) end
    end)

    -- Blizzard's search template gives its help text a color of its own (InputBoxInstructionsTemplate's
    -- XML <Color>, 0.35 gray), so the help's role color is set on it too, with every theme.
    -- GW2_UI's search bar art (bag\\bagsearchbg.png).
    it("fills the box with art when its fills are art, focused too, and with a color after", function()
      local bag = nextBag:Create(ctx())
      apply({ Search = { Fill = { Texture = "Interface\\Spec\\search.png", Color = "White" },
        FocusFill = { Texture = "Interface\\Spec\\search-focus.png", Color = "White" } } })
      assert.are.equal("Interface\\Spec\\search.png", bag.searchFill:GetTexture())
      bag.searchBox.textBox:SetFocus()
      bag:UpdateSearchLook(true)
      assert.are.equal("Interface\\Spec\\search-focus.png", bag.searchFill:GetTexture())
      bag.searchBox.textBox:ClearFocus()
      backToDefault()
      bag:UpdateSearchLook(true)
      assert.is_nil(bag.searchFill:GetTexture())
      assert.are.same(style.Color.SearchFill, { bag.searchFill:GetVertexColor() })
    end)

    it("writes what is typed and its help in its roles' colors, the help's over the template's", function()
      local bag = nextBag:Create(ctx())
      local t = bag.searchBox.textBox
      apply({ Fonts = { SearchText = { Size = 15, Color = "Gold" }, Search = { Size = 11, Color = "White" } } })
      assert.are.equal(style:Font("SearchText"), t:GetFontObject())
      assert.are.same({ 1, 0.84, 0.5, 1 }, { t:GetTextColor() })
      assert.are.equal(style:Font("Search"), t.Instructions:GetFontObject())
      assert.are.same({ 1, 1, 1, 1 }, { t.Instructions:GetTextColor() })
      backToDefault()
      assert.are.same(style.Color.Text, { t:GetTextColor() })
      assert.are.same(style.Color.Muted, { t.Instructions:GetTextColor() })
    end)
  end)

  describe("its tabs and sections", function()
    it("restyles its tab rail and its sections with the panel", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:Draw(ctx(), slots[BACKPACK])
      local bank = opened(function(c) return nextBank:Create(c) end)
      -- Tabs of its own: this bank has no groups or tabs bought.
      bank.tabs:SetTabs({ { id = 1, name = "One" }, { id = 2, name = "Two" } })
      local section = bag.content.order[1]
      assert.is_not_nil(section)
      apply({ Fonts = { Small = { Size = 9 } }, Tabs = { Font = "Small", SelectedFont = "Small" },
        Sections = { Line = false } })
      for _, tab in ipairs(bank.tabs.tabs) do
        assert.are.equal(style:Font("Small"), tab.text:GetFontObject())
      end
      assert.is_true(#bank.tabs.tabs > 0)
      assert.is_false(section.line:IsShown())
    end)
  end)

  describe("the footer and content", function()
    it("writes the gold in the theme's footer font, following the theme", function()
      local fonts = {}
      override(addon:GetModule("NextCoins"), "Style", function(_, _, font) table.insert(fonts, font) end)
      override(stubs.money, "Create", function()
        return { frame = CreateFrame("Frame"), Update = function() end, Place = function() end }
      end)
      nextBag:Create(ctx())
      assert.are.equal(style:Font("Footer"), fonts[#fonts])
      apply({ Fonts = { Footer = { Size = 9 } } })
      assert.are.equal(style:Font("Footer"), fonts[#fonts])
    end)

    it("draws its line in its colors and size, or none, and its text in its roles", function()
      local bag = nextBag:Create(ctx())
      apply({ Fonts = { Small = { Size = 9 } }, Footer = { Line = { Color = "Gold", Inner = 0.1, Outer = 0.9, Size = 2 },
        Font = "Small", EmptyFont = "Small" } })
      local g = bag.footerLine._gradient
      assert.are.equal(0.9, g.min.a, "toward the screen edge on the backpack")
      assert.are.equal(0.1, g.max.a)
      assert.are.equal(2, bag.footerLine:GetHeight())
      assert.are.equal(style:Font("Small"), bag.freeText:GetFontObject())
      assert.are.equal(style:Font("Small"), bag.emptyText:GetFontObject())
      apply({ Footer = { Line = false } })
      assert.is_false(bag.footerLine:IsShown())
    end)

    it("draws its line in art when it names some, mirrored on the panels on the right, and a color after", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      apply({ Footer = { Line = { Texture = "Interface\\Spec\\sep.png", TexCoords = { 0, 1, 0, 0.5 }, Size = 3 } } })
      assert.are.equal("Interface\\Spec\\sep.png", bag.footerLine:GetTexture())
      assert.is_nil(bag.footerLine._gradient)
      assert.are.equal(3, bag.footerLine:GetHeight())
      local ulx, uly, _, lly, urx = bag.footerLine:GetTexCoord()
      assert.are.same({ 0, 1, 0, 0.5 }, { ulx, urx, uly, lly })
      ulx, uly, _, lly, urx = bank.footerLine:GetTexCoord()
      assert.are.same({ 1, 0, 0, 0.5 }, { ulx, urx, uly, lly })
      backToDefault()
      assert.is_nil(bag.footerLine:GetTexture())
      assert.is_not_nil(bag.footerLine._gradient)
    end)

    it("lays its content out between its header and footer, by its layout", function()
      local bag = nextBag:Create(ctx())
      apply({ Layout = { Pad = 10, ContentTop = 120, Footer = 50, FooterText = 20 } })
      local scroll = bag.scroll.frame
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 10, -120 }, { scroll:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", bag.body, "BOTTOMRIGHT", -10, 50 }, { scroll:GetPoint(2) })
      assert.are.same({ "BOTTOMLEFT", bag.body, "BOTTOMLEFT", 10 + style.TITLE_INSET + TEXT, 20 + TEXT }, { bag.freeText:GetPoint(1) })
    end)

    it("takes its sizes at once: the body, the feather, and its buttons drawn again at its icon size", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:Draw(ctx(), slots[BACKPACK])
      apply({ Layout = { Icon = 36, PerRow = 6, Pad = 10, Feather = 40 } })
      assert.are.equal(6 * 36 + 5 * style.GAP + style.GUTTER + 20, style.BODY_WIDTH)
      assert.are.equal(40 + style.BODY_WIDTH, bag.frame:GetWidth())
      assert.are.same({ 40, 0, 0, 0 }, { bag.frame:GetHitRectInsets() })
      assert.are.equal(36, buttons["0_1"].frame:GetWidth())
    end)

    it("draws a hidden panel's content at its sizes when it shows", function()
      local bag = nextBag:Create(ctx())
      bag:Draw(ctx(), slots[BACKPACK])
      apply({ Layout = { Icon = 30 } })
      bag:Show(ctx())
      finishTweens()
      assert.are.equal(30, buttons["0_1"].frame:GetWidth())
    end)
  end)

  describe("sparkles", function()
    it("gives each emitter its rate, life, size and look, or turns it off", function()
      local bag = nextBag:Create(ctx())
      apply({ Sparkles = { Colors = { "White" }, Ribbon = { Rate = 1, Max = 2, Life = { 1, 2 }, Size = { 3, 4 },
        Speed = { 5, 6 }, Rise = { 0, 1 }, Wobble = 0, Spin = 0, Alpha = 0.5, Spread = 30 }, Edge = false } })
      local o = bag.sparkles.options
      assert.are.same({ 1, 2, { 1, 2 }, { 3, 4 }, 0.5 }, { o.Rate, o.Max, o.Life, o.Size, o.Alpha })
      assert.are.equal(30, bag.sparkSpread)
      bag:Show(ctx())
      assert.is_nil(bag.edgeSparkles.frame:GetScript("OnUpdate"), "its edge sparkles are off")
      assert.is_not_nil(bag.sparkles.frame:GetScript("OnUpdate"))
      backToDefault()
      assert.is_not_nil(bag.edgeSparkles.frame:GetScript("OnUpdate"), "back on while it shows")
    end)

    it("stops an emitter a theme turns off while the panel shows", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      apply({ Sparkles = { Cloud = false } })
      assert.is_nil(bag.cloudSparkles.frame:GetScript("OnUpdate"))
    end)
  end)

  describe("the braid", function()
    it("twists as many segments as it says, in its colors, or never", function()
      local bag = nextBag:Create(ctx())
      apply({ Chain = { Segments = 4, Beads = 1, Color = "Lavender" } })
      assert.are.equal(4, #bag.braid.strands[1])
      assert.are.equal(1, #bag.braid.beads)
      assert.are.same({ 0.78, 0.72, 1.0, 1 }, { bag.braid.strands[1][1]:GetVertexColor() })
      bag:SetCoupling(1, 100, true, 0, 0, 120)
      assert.is_true(bag.braid.strands[1][1]:IsShown())
      apply({ Chain = { Segments = 2 } })
      bag:SetCoupling(1, 100, true, 0, 0, 120)
      for i, line in ipairs(bag.braid.linePools[1]) do
        assert.are.equal(i <= 2, line:IsShown(), "segment " .. i)
      end
      apply({ Chain = { Braid = false } })
      bag:SetCoupling(1, 100, true, 0, 0, 120)
      for _, strand in ipairs(bag.braid.strands) do
        for _, line in ipairs(strand) do assert.is_false(line:IsShown()) end
      end
      assert.is_false(bag.braid.knot:IsShown())
    end)
  end)

  -- A theme's ornaments (Panel.Ornaments, next-themes.md §12) on the real panels: drawn for an inner side on the
  -- left, mirrored on the bank (its inner side is on the right), at their size, moving only while the panel shows.
  describe("ornaments", function()
    local LEAF = "Interface\\AddOns\\BetterBags\\textures\\next\\themes\\spec\\leaf.png"
    local function withOrnaments()
      apply({ Textures = { Leaf = LEAF }, Panel = { Ornaments = {
        { Texture = "Leaf", Point = "INNER", Width = 12, Tile = 40 },
        { Texture = "Leaf", Point = "TOPINNER", Width = 10, Height = 10, Motion = { Sway = 4, Period = 3 } },
        { Texture = "Leaf", Point = "TOPOUTER", Width = 10, Height = 10, Sizes = "Small" },
      } } })
    end

    it("draws a theme's ornaments on every panel's body, mirrored on the bank, and none in Default", function()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      withOrnaments()
      local roots = bag.ornaments.pieces[1].texture
      assert.are.equal(LEAF, roots:GetTexture())
      local point, rel, relPoint = roots:GetPoint(1)
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT" }, { point, rel, relPoint }, "the backpack's inner side: left")
      point, rel, relPoint = bank.ornaments.pieces[1].texture:GetPoint(1)
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT" }, { point, rel, relPoint }, "the bank's: right")
      assert.are.equal(bag.frame, roots:GetParent())
      backToDefault()
      assert.is_false(roots:IsShown())
    end)

    it("moves them only while the panel shows, through a theme applied meanwhile", function()
      withOrnaments()
      local bag = nextBag:Create(ctx())
      local sway = bag.ornaments.pieces[2].groups.Sway
      assert.is_false(sway:IsPlaying(), "hidden")
      bag:Show(ctx())
      finishTweens()
      assert.is_true(sway:IsPlaying(), "shown")
      withOrnaments()
      assert.is_true(bag.ornaments.pieces[2].groups.Sway:IsPlaying(), "a theme applied while it shows")
      bag:Hide(ctx())
      finishTweens()
      -- The client runs a frame's OnHide as it hides; the mock does not.
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.is_false(bag.ornaments.pieces[2].groups.Sway:IsPlaying(), "hidden again")
    end)

    it("shows each at its size, switching with the panel", function()
      withOrnaments()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local smallOnly = bag.ornaments.pieces[3].texture
      assert.is_false(smallOnly:IsShown())
      addon:GetModule("NextPanel"):SetSize(ctx(), "small")
      finishTweens()
      assert.is_true(bag:IsSmall())
      assert.is_true(smallOnly:IsShown())
      assert.is_true(bag.ornaments.pieces[2].groups.Sway:IsPlaying(), "still moving")
    end)

    it("leaves its moving ones out of the pixel checks", function()
      withOrnaments()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local skip = bag:MovingParts()
      assert.is_true(skip[bag.ornaments.pieces[2].texture])
      assert.is_nil(skip[bag.ornaments.pieces[1].texture])
    end)
  end)

  -- Panel.Rain (next-themes.md §21): the data rain on real panels.
  -- The Frost theme's engine (next-themes.md §22): its bags freeze together from shards of ice as they open and shatter
  -- as they close (NextShatter), snow drifts across them (NextSnow) and threads of light run round them (NextThreads).
  describe("shattering, snow and threads (Panel.Shatter, Panel.Snow, Panel.Threads)", function()
    local shatter = addon:GetModule("NextShatter")
    local savedRandom, savedCursor, cursor, begun

    local SHATTER = {
      Shards = { Size = 150, Jitter = 0.3, Texture = "Glow", Color = "White", Alpha = 1 },
      Frost = { Texture = "Glow", Color = "White", Alpha = 0.6, BlendMode = "ADD" },
      Seams = { Color = "White", Alpha = 0.9, Thickness = 2, BlendMode = "ADD" },
      Open = { Time = 0.3, Stagger = 0.1, Clear = 0.2, Spread = { 100, 200 }, Spin = 90 },
      Close = { Frost = 0.2, Crack = 0.1, Time = 0.5, Speed = { 200, 400 }, Spin = 360, Gravity = 900, Lift = 100 },
    }
    local THREADS = { { Anchor = "TOP", Points = { { 0, 20 }, { 1, 40 } }, Segments = 6, Width = 4, Texture = "Glow",
      Color = "Gold", Alpha = 0.8, BlendMode = "ADD", Draw = 0.4 } }
    local SNOW = { Flakes = { { Where = "Body", Texture = "Glow", Count = 5, Size = { 3, 6 }, Fall = { 10, 20 },
      Drift = 5, Alpha = { 0.3, 0.5 } } } }

    local function frosty(without)
      local panel = { Shatter = SHATTER, Snow = SNOW, Threads = THREADS }
      for _, key in ipairs(without or {}) do
        panel[key] = nil
      end
      apply({ Panel = panel })
    end

    local function step(dt)
      tween.driver:GetScript("OnUpdate")(tween.driver, dt)
    end

    -- The shards a run has drawn on the layer that show.
    local function showing(run)
      local n = 0
      for _, sh in ipairs(run.shards) do
        if sh.art:IsShown() then n = n + 1 end
      end
      return n
    end

    before_each(function()
      savedRandom = shatter.Random
      local seed = 5
      shatter.Random = function()
        seed = (seed * 16807) % 2147483647
        return seed / 2147483647
      end
      shatter:Init()
      savedCursor = _G.GetCursorPosition
      cursor = { -1000, -1000 }
      _G.GetCursorPosition = function() return cursor[1], cursor[2] end
      begun = {}
      local begin = shatter.Begin
      override(shatter, "Begin", function(self, panel, focus)
        local run = begin(self, panel, focus)
        table.insert(begun, { run = run, focus = focus })
        return run
      end)
      frosty()
    end)

    after_each(function()
      shatter.Random = savedRandom
      _G.GetCursorPosition = savedCursor
      shatter:Init()
    end)

    it("opens where it rests, freezing together from shards cut where its body is, unseen until they thaw", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      assert.are.equal(0, bag.offset, "in place, not sliding in")
      assert.are.equal(0, bag.frame:GetAlpha())
      local run = begun[1].run
      assert.is_nil(begun[1].focus)
      local left, top, height, width = bag:BodyRect()
      local corners = 0
      for _, v in ipairs(run.mesh.verts) do
        for _, c in ipairs({ { left, top }, { left + width, top }, { left, top - height }, { left + width, top - height } }) do
          if math.abs(v.x - c[1]) < 1e-6 and math.abs(v.y - c[2]) < 1e-6 then corners = corners + 1 end
        end
      end
      assert.are.equal(4, corners, "the shards tile its body")
      assert.is_true(showing(run) > 0)
      step(0.35)
      assert.are.equal(0, bag.frame:GetAlpha(), "unseen while its shards fly in")
      step(0.15)
      local alpha = bag.frame:GetAlpha()
      assert.is_true(alpha > 0 and alpha < 1, "showing under them as they thaw: " .. alpha)
      assert.is_nil(shownAt)
      finishTweens()
      assert.is_true(shownAt, "says it has shown once in place")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, #run.shards, "its shards given back")
    end)

    -- The Frost theme's own open (asked: "a sort of... frost storm that grows from the bottom left to the top right and
    -- the bag appears"): the panel unseen while the storm crosses it and its shards form, its threads and sections from
    -- when they all have.
    it("opens out of a frost storm growing from its bottom inner corner", function()
      local storm = {}
      for k, v in pairs(SHATTER) do storm[k] = v end
      storm.Open = { Time = 0.4, Clear = 0.2, Storm = { From = "BOTTOMINNER", Appear = 0.1,
        Flakes = { Texture = "Glow", Count = 40, Size = { 4, 8 }, Life = { 0.2, 0.4 }, Speed = { 100, 200 }, Swirl = 3 },
        Mist = { Texture = "Glow", Count = 6, Size = { 60, 90 }, Growth = 1.5, Life = { 0.2, 0.4 }, Speed = { 30, 60 },
          Alpha = 0.3 } } }
      apply({ Panel = { Shatter = storm, Threads = THREADS } })
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      local run = begun[1].run
      assert.is_not_nil(run.storm)
      local left, top, height = bag:BodyRect()
      assert.are.same({ left, top - height }, { run.storm.x, run.storm.y }, "from the backpack's bottom left")
      step(0.2)
      local d = bag.threads.driver
      d:GetScript("OnUpdate")(d, 0.2)
      assert.are.equal(0, bag.frame:GetAlpha())
      assert.is_true(#run.storm.particles > 0, "storming")
      assert.are.equal(0, bag.threads.reveal, "its threads wait for every shard to form")
      finishTweens()
      assert.is_true(shownAt)
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, #run.storm.particles, "the storm given back")
    end)

    it("closes where it stands: frost, then cracks from the pointer, then it shatters and hides at once", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local left, top, height, width = bag:BodyRect()
      cursor = { left + width / 2, top - height / 3 }
      bag:Hide(ctx())
      local entry = begun[#begun]
      assert.are.same({ x = left + width / 2, y = top - height / 3 }, entry.focus, "it breaks from the pointer")
      local run = entry.run
      step(0.1)
      assert.are.equal(1, bag.frame:GetAlpha(), "still showing under its frost")
      assert.is_true(run.shards[1].frost:GetAlpha() > 0)
      assert.is_true(bag.frame:IsShown())
      step(0.15)
      local cracked = 0
      for _, line in ipairs(run.seams) do
        if line:IsShown() then cracked = cracked + 1 end
      end
      assert.is_true(cracked > 0, "cracking")
      finishTweens()
      assert.is_false(bag.frame:IsShown(), "gone as it shatters")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.is_true(showing(run) > 0, "its shards fly on")
      assert.is_true(shatter.flying[run])
    end)

    it("breaks from its middle when the pointer is elsewhere", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:Hide(ctx())
      assert.is_nil(begun[#begun].focus)
    end)

    it("stops at rest when Escape hides it mid-open, its shards given back", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.1)
      local run = begun[1].run
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.are.equal(0, #run.shards)
      assert.are.equal(1, bag.frame:GetAlpha())
    end)

    it("shows plainly when its theme goes mid-open, and still says it has shown", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      step(0.1)
      local run = begun[1].run
      frosty({ "Shatter" })
      step(0.05)
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, #run.shards)
      finishTweens()
      assert.is_true(shownAt)
    end)

    it("slides in and out as any theme's without its shatter", function()
      frosty({ "Shatter" })
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      assert.are_not.equal(0, bag.offset, "sliding in")
      assert.are.equal(0, #begun)
      finishTweens()
      bag:Hide(ctx())
      finishTweens()
      assert.are.equal(0, #begun)
    end)

    it("draws its threads in once its shards have locked, and unravels them as it closes", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      local threads = bag.threads
      assert.are.equal(0, threads.reveal)
      step(0.3)
      assert.are.equal(0, threads.reveal, "waiting for the shards to lock")
      local d = threads.driver
      d:GetScript("OnUpdate")(d, 0.45)
      assert.is_true(threads.reveal > 0)
      finishTweens()
      for _ = 1, 20 do
        local u = d:GetScript("OnUpdate")
        if u == nil then break end
        u(d, 0.05)
      end
      assert.are.equal(1, threads.reveal)
      bag:Hide(ctx())
      d:GetScript("OnUpdate")(d, 0.15)
      assert.is_true(threads.reveal < 1, "unravelling")
    end)

    it("lets its snow fall while it shows and stops it as it hides, flakes and lines moving parts", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.are.equal(5, #bag.snow.flakes)
      assert.is_not_nil(bag.snow.driver:GetScript("OnUpdate"))
      local skip = bag:MovingParts()
      assert.is_true(skip[bag.snow.flakes[1].texture])
      assert.is_true(skip[bag.threads.threads[1].lines[1]])
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.is_nil(bag.snow.driver:GetScript("OnUpdate"))
    end)
  end)

  -- The Halloween theme's engine (next-themes.md §23): its bags come in out of smoke (NextSmoke) and break up into bats as
  -- they close, a few fluttering out of the header while they show (NextBats).
  describe("smoke and bats (Panel.Smoke, Panel.Bats)", function()
    local smokeModule = addon:GetModule("NextSmoke")
    local batsModule = addon:GetModule("NextBats")
    local savedSmokeRandom, savedBatsRandom, begun

    local SMOKE = {
      Puffs = { Texture = "Glow", Colors = { "White" }, Size = { 160, 160 }, Alpha = { 0.6, 0.6 }, BlendMode = "BLEND" },
      Open = { Rise = 0.3, Spacing = 150, Life = { 0.4, 0.4 }, Start = 0.5, Growth = 2, FadeIn = 0.1, Lift = { 10, 10 },
        Spread = { 10, 10 }, Reveal = { 0.05, 0.25 } },
    }
    local BATS = {
      Texture = "Glow", Frames = 4, FrameRate = 10,
      Close = { Count = { 10, 10 }, Pieces = { Texture = "Glow", Color = "White" }, Shudder = 0.1, Tremble = 3,
        Break = 0.1, Gap = 8, Morph = 0.2, Delay = { 0, 0.1 }, Size = { 30, 30 }, Speed = { 300, 300 }, Accel = 1,
        Life = 2 },
      Flutter = { Every = { 4, 4 }, Count = { 1, 1 }, Size = { 20, 20 }, Speed = { 80, 80 }, Travel = 200,
        Band = { 30, 50 }, OnOpen = true },
    }
    local THREADS = { { Anchor = "TOP", Points = { { 0, 20 }, { 1, 40 } }, Segments = 6, Width = 4, Texture = "Glow",
      Color = "Gold", Alpha = 0.8, BlendMode = "ADD", Draw = 0.4 } }

    local function spooky(without)
      local panel = { Smoke = SMOKE, Bats = BATS, Threads = THREADS }
      for _, key in ipairs(without or {}) do
        panel[key] = nil
      end
      apply({ Panel = panel })
    end

    local function step(dt)
      tween.driver:GetScript("OnUpdate")(tween.driver, dt)
    end

    local function lingering()
      local n = 0
      for _ in pairs(smokeModule.living) do n = n + 1 end
      return n
    end

    -- The runs a close began, and where it broke from.
    local broken

    before_each(function()
      savedSmokeRandom, savedBatsRandom = smokeModule.Random, batsModule.Random
      local seed = 9
      local function random()
        seed = (seed * 16807) % 2147483647
        return seed / 2147483647
      end
      smokeModule.Random, batsModule.Random = random, random
      smokeModule:Init()
      batsModule:Init()
      begun = {}
      local begin = smokeModule.Begin
      override(smokeModule, "Begin", function(self, panel)
        local run = begin(self, panel)
        table.insert(begun, run)
        return run
      end)
      broken = {}
      local beginBats = batsModule.Begin
      override(batsModule, "Begin", function(self, panel, focus)
        local run = beginBats(self, panel, focus)
        table.insert(broken, { run = run, focus = focus })
        return run
      end)
      spooky()
    end)

    after_each(function()
      smokeModule.Random, batsModule.Random = savedSmokeRandom, savedBatsRandom
      smokeModule:Init()
      batsModule:Init()
    end)

    it("opens where it rests out of smoke over its body, shown under it, the smoke clearing on its own after", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      assert.are.equal(0, bag.offset, "in place, not sliding in")
      assert.are.equal(0, bag.frame:GetAlpha())
      local run = begun[1]
      local left, top, height, width = bag:BodyRect()
      for _, p in ipairs(run.puffs) do
        assert.is_true(p.x >= left - 150 and p.x <= left + width + 150)
        assert.is_true(p.y >= top - height - 1e-6 and p.y <= top + 1e-6, "over its body, from its bottom to its top")
      end
      step(0.15)
      local alpha = bag.frame:GetAlpha()
      assert.is_true(alpha > 0 and alpha < 1, "showing under the smoke: " .. alpha)
      assert.is_nil(shownAt)
      finishTweens()
      assert.is_true(shownAt, "says it has shown once it has fully appeared")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(1, lingering(), "its smoke lingering on its own")
      local d = smokeModule:Layer().driver
      for _ = 1, 20 do
        local u = d:GetScript("OnUpdate")
        if u == nil then break end
        u(d, 0.05)
      end
      assert.are.equal(0, #run.puffs, "its smoke given back once it has cleared")
      assert.are.equal(0, lingering())
    end)

    it("draws its threads in once the smoke covers it", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      local threads = bag.threads
      local d = threads.driver
      d:GetScript("OnUpdate")(d, 0.2)
      assert.are.equal(0, threads.reveal, "waiting for the smoke to cover it")
      d:GetScript("OnUpdate")(d, 0.2)
      assert.is_true(threads.reveal > 0)
    end)

    it("stops at rest when Escape hides it mid-open, its smoke given back", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.1)
      local run = begun[1]
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.are.equal(0, #run.puffs)
      assert.are.equal(1, bag.frame:GetAlpha())
    end)

    it("shows plainly when its theme goes mid-open, and still says it has shown", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      step(0.1)
      local run = begun[1]
      spooky({ "Smoke" })
      step(0.05)
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, #run.puffs)
      finishTweens()
      assert.is_true(shownAt)
    end)

    -- Asked: "no puff of smokes: how the frost theme shatters, we want the bag break up *and morph* into bats".
    it("closes by trembling where it stands, then breaking into pieces of its art that fly on as bats, no smoke", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local base = bag.offset
      local smokes = #begun
      bag:Hide(ctx())
      local run = broken[#broken].run
      local _, _, height, width = bag:BodyRect()
      local area = 0
      for _, p in ipairs(run.pieces) do
        local cs = p.corners
        for k = 1, 4 do
          local a, b = cs[k], cs[k % 4 + 1]
          area = area + (a[1] * b[2] - b[1] * a[2]) / 2
        end
        assert.is_false(p.art:IsShown(), "not yet")
      end
      assert.is_true(math.abs(math.abs(area) - width * height) < 1e-3, "pieces of its body, tiling it")
      step(0.02)
      assert.are_not.equal(base, bag.offset, "trembling")
      assert.is_true(bag.frame:IsShown())
      assert.are.equal(1, bag.frame:GetAlpha())
      finishTweens()
      assert.is_false(bag.frame:IsShown(), "gone as it breaks")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.is_true(batsModule.flying[run], "its pieces flying on")
      assert.is_true(run.pieces[1].art:IsShown())
      assert.are.equal(smokes, #begun, "no smoke")
    end)

    it("unravels its threads as it trembles, before it breaks", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local over
      local unravel = bag.threads.Unravel
      bag.threads.Unravel = function(set, time)
        over = time
        return unravel(set, time)
      end
      bag:Hide(ctx())
      assert.are.equal(BATS.Close.Shudder, over)
    end)

    it("breaks from the pointer when it is over its body, else from its middle", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local left, top, height, width = bag:BodyRect()
      local savedCursor = _G.GetCursorPosition
      _G.GetCursorPosition = function() return left + width / 2, top - height / 3 end
      bag:Hide(ctx())
      _G.GetCursorPosition = savedCursor
      assert.are.same({ x = left + width / 2, y = top - height / 3 }, broken[#broken].focus)
      finishTweens()
      local again = opened(function(c) return nextBag:Create(c) end)
      _G.GetCursorPosition = function() return -1000, -1000 end
      again:Hide(ctx())
      _G.GetCursorPosition = savedCursor
      assert.is_nil(broken[#broken].focus)
    end)

    it("closes plainly when its theme goes as it trembles", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:Hide(ctx())
      local run = broken[#broken].run
      step(0.03)
      spooky({ "Bats" })
      step(0.02)
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(bag:HiddenOffset(), bag.offset, "out of sight, done trembling")
      assert.is_nil(next(batsModule.flying), "no bats")
      assert.are.equal(0, #run.pieces, "its pieces given back")
    end)

    it("slides in and out as any theme's without them", function()
      spooky({ "Smoke", "Bats" })
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      assert.are_not.equal(0, bag.offset, "sliding in")
      assert.are.equal(0, #begun)
      finishTweens()
      bag:Hide(ctx())
      finishTweens()
      assert.are.equal(0, #broken)
      assert.is_nil(next(batsModule.flying))
    end)

    it("flutters bats out of its header while it shows, and stops as it hides, its bats moving parts", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.are.equal(1, #bag.bats.flutters, "one as it opens")
      assert.is_not_nil(bag.bats.driver:GetScript("OnUpdate"))
      local skip = bag:MovingParts()
      assert.is_true(skip[bag.bats.flutters[1].texture])
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.are.equal(0, #bag.bats.flutters)
      assert.is_nil(bag.bats.driver:GetScript("OnUpdate"))
    end)

    it("lets its fluttering bats go when a theme without them applies while it shows", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local texture = bag.bats.flutters[1].texture
      spooky({ "Bats" })
      assert.are.equal(0, #bag.bats.flutters)
      assert.is_false(texture:IsShown())
      assert.is_nil(bag.bats.driver:GetScript("OnUpdate"))
    end)
  end)

  -- A body with rounded corners (Panel.Corners, next-themes.md §24; reported with the Make It So theme: the window's
  -- square corners "peak out around the LCARS ... we need a way to shape the window itself"): on a small panel, each
  -- corner a theme rounds cuts everything drawn across the body (its fill, its wash, its edge, its side rail's strip, the
  -- glow a drop lights) with a mask its radius twice across at that corner, white outside it.
  -- A mask's own coordinates are ignored by the client, and a texture takes at most 3 (spec/helpers/wow_mocks.lua): each
  -- corner is an image of its own, and no texture is given a fourth. Reported: "lower left corner not masked. top left is
  -- perfect though", the lower left's mask flipped by its coordinates, and the body's fill refusing a fourth corner.
  describe("a body with rounded corners (Panel.Corners)", function()
    local function cornerArt(corner)
      return "Interface\\AddOns\\BetterBags\\textures\\next\\corner_" .. corner:lower() .. ".png"
    end

    local function shaped(corners)
      apply({ Panel = { Corners = corners, Edge = { Color = "Gold", Size = 1 } },
        Header = { Buttons = { Rail = { Width = 40, Top = 60, Fill = { Color = "Gold" } } } } })
    end

    local function parts(bag)
      local list = { bag.fill, bag.wash, bag.dropGlow, bag.rail }
      for _, e in ipairs(bag.edges) do table.insert(list, e) end
      return list
    end

    local function masksOf(t)
      local out = {}
      for i = 1, t:GetNumMaskTextures() do out[t:GetMaskTexture(i)] = true end
      return out
    end

    local function small(bag)
      addon:GetModule("NextPanel"):SetSize(ctx(), "small")
      finishTweens()
      assert.is_true(bag:IsSmall())
    end

    after_each(function()
      addon:GetModule("NextPanel"):SetSize(ctx(), "full")
      finishTweens()
      backToDefault()
    end)

    -- The border's outlines are cut with it; a ring made while a corner's mask is on gets it too (shapeCorners puts a
    -- mask on once), and every one comes off with the corners. Found in review: no spec looked.
    it("cuts its border's outlines with its corners, a ring made later too, and takes them off with the corners", function()
      local RING = { Offset = -1, Color = "Black", Size = 1 }
      apply({ Panel = { Corners = { TOPINNER = 20 }, Edge = { Color = "Gold", Size = 1, Outlines = { RING } } } })
      local bag = opened(function(c) return nextBag:Create(c) end)
      small(bag)
      local top = bag.cornerMasks.TOPINNER
      local rings = bag.edgeOutlines.rings
      assert.are.same({ [top] = true }, masksOf(rings[1].Left))
      apply({ Panel = { Corners = { TOPINNER = 20 }, Edge = { Color = "Gold", Size = 1, Outlines = { RING, RING } } } })
      assert.are.same(masksOf(bag.fill), masksOf(rings[2].Top), "a ring made with the mask on")
      assert.are.same({ [top] = true }, masksOf(rings[2].Top))
      apply({ Panel = { Edge = { Color = "Gold", Size = 1, Outlines = { RING, RING } } } })
      for _, ring in ipairs(rings) do
        for _, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do
          assert.are.same({}, masksOf(ring[side]), side)
        end
      end
    end)

    it("rounds a small panel's corners, each a mask over every part across its body", function()
      shaped({ TOPINNER = 20, BOTTOMOUTER = 12 })
      local bag = opened(function(c) return nextBag:Create(c) end)
      small(bag)
      local top, bottom = bag.cornerMasks.TOPINNER, bag.cornerMasks.BOTTOMOUTER
      for _, t in ipairs(parts(bag)) do
        assert.are.same({ [top] = true, [bottom] = true }, masksOf(t))
      end
      assert.is_true(top:IsShown())
      assert.are.equal(cornerArt("TOPLEFT"), top:GetTexture())
      assert.are.same({ "CLAMPTOWHITE", "CLAMPTOWHITE" }, { top._wrapH, top._wrapV }, "nothing cut past it")
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT", 0, 0 }, { top:GetPoint(1) })
      assert.are.same({ 40, 40 }, { top:GetWidth(), top:GetHeight() })
      assert.are.equal(cornerArt("BOTTOMRIGHT"), bottom:GetTexture(), "an image cut at its own corner")
      assert.are.same({ "BOTTOMRIGHT", bag.body, "BOTTOMRIGHT", 0, 0 }, { bottom:GetPoint(1) })
      assert.are.same({ 24, 24 }, { bottom:GetWidth(), bottom:GetHeight() })
    end)

    it("cuts every corner with an image of its own: the lower left with the lower left's", function()
      shaped({ TOPINNER = 20, BOTTOMINNER = 16, BOTTOMOUTER = 12 })
      local bag = opened(function(c) return nextBag:Create(c) end)
      small(bag)
      for side, corner in pairs({ TOPINNER = "TOPLEFT", BOTTOMINNER = "BOTTOMLEFT", BOTTOMOUTER = "BOTTOMRIGHT" }) do
        local mask = bag.cornerMasks[side]
        assert.are.equal(cornerArt(corner), mask:GetTexture(), side)
        assert.are.same({ corner, bag.body, corner, 0, 0 }, { mask:GetPoint(1) }, side)
      end
    end)

    it("rounds at most three corners, the client's most masks on a texture, in order", function()
      shaped({ TOPINNER = 20, BOTTOMINNER = 16, TOPOUTER = 12, BOTTOMOUTER = 12 })
      local bag = opened(function(c) return nextBag:Create(c) end)
      small(bag)
      local masks = bag.cornerMasks
      for _, t in ipairs(parts(bag)) do
        assert.are.same({ [masks.TOPINNER] = true, [masks.BOTTOMINNER] = true, [masks.TOPOUTER] = true }, masksOf(t))
      end
      assert.is_true(masks.BOTTOMOUTER == nil or not masks.BOTTOMOUTER:IsShown(), "the fourth left square")
    end)

    it("takes a theme's corners off before rounding the next theme's, never four on a texture at once", function()
      shaped({ BOTTOMINNER = 16, TOPOUTER = 12, BOTTOMOUTER = 12 })
      local bag = opened(function(c) return nextBag:Create(c) end)
      small(bag)
      shaped({ TOPINNER = 20, BOTTOMINNER = 16, TOPOUTER = 12 })
      local masks = bag.cornerMasks
      assert.are.same({ [masks.TOPINNER] = true, [masks.BOTTOMINNER] = true, [masks.TOPOUTER] = true },
        masksOf(bag.fill))
      assert.is_false(masks.BOTTOMOUTER:IsShown())
    end)

    it("rounds them mirrored on a panel whose inner side is on the right", function()
      shaped({ TOPINNER = 20 })
      local bank = opened(function(c) return nextBank:Create(c) end)
      small(bank)
      local top = bank.cornerMasks.TOPINNER
      assert.are.same({ "TOPRIGHT", bank.body, "TOPRIGHT", 0, 0 }, { top:GetPoint(1) })
      assert.are.equal(cornerArt("TOPRIGHT"), top:GetTexture(), "the top right's own")
      assert.is_true(masksOf(bank.fill)[top])
    end)

    -- A full panel stands against the screen's top and bottom, beside its feathered edge: its corners stay square.
    it("leaves a full panel square, and takes its masks off for a full size or a theme without corners", function()
      shaped({ TOPINNER = 20 })
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.are.equal(0, bag.fill:GetNumMaskTextures(), "full")
      small(bag)
      local top = bag.cornerMasks.TOPINNER
      assert.are.equal(1, bag.fill:GetNumMaskTextures())
      addon:GetModule("NextPanel"):SetSize(ctx(), "full")
      finishTweens()
      assert.are.equal(0, bag.fill:GetNumMaskTextures(), "full again")
      assert.is_false(top:IsShown())
      small(bag)
      assert.are.equal(1, bag.fill:GetNumMaskTextures())
      backToDefault()
      for _, t in ipairs(parts(bag)) do
        assert.are.equal(0, t:GetNumMaskTextures())
      end
      assert.is_false(top:IsShown())
    end)
  end)

  -- The Make It So theme's transporter (next-themes.md §24; asked: "the bags obviously need the star trek beam down, and
  -- beam up animation for appearing and closing").
  describe("a sheet of paper (Panel.Paper)", function()
    local paperModule = addon:GetModule("NextPaper")
    local savedRandom, begun

    local PAPER = {
      Front = { Texture = "Glow", Color = "White" },
      Back = { Texture = "Glow", Color = "White" },
      Rate = 10,
      Open = { From = "TOPOUTER", Cells = 2, Lit = 0.6, Reveal = 2, Quarter = { {} }, Half = { 90, 0 }, Full = { 90, 0 } },
      Close = { Grab = 2, Tremble = 3, Cell = 200, Ball = 40, Poses = { 0.5, 1 },
        Toss = { Up = 100, Gravity = 1000, Drift = { 0, 0 }, Tumble = { 1, 1 }, Life = 2 } },
    }
    local LOCK = 5 / 10
    local THREADS = { { Anchor = "TOP", Points = { { 0, 20 }, { 1, 40 } }, Segments = 6, Width = 4, Texture = "Glow",
      Color = "Gold", Alpha = 0.8, BlendMode = "ADD", Draw = 0.4 } }

    local function papered(without)
      local panel = { Paper = PAPER, Threads = THREADS }
      if without then panel.Paper = nil end
      apply({ Panel = panel })
    end

    local function step(dt)
      tween.driver:GetScript("OnUpdate")(tween.driver, dt)
    end

    local function living()
      local n = 0
      for _ in pairs(paperModule.living) do n = n + 1 end
      return n
    end

    local function clear()
      local d = paperModule:Layer().driver
      for _ = 1, 80 do
        local u = d:GetScript("OnUpdate")
        if u == nil then return end
        u(d, 0.05)
      end
    end

    before_each(function()
      savedRandom = paperModule.Random
      local seed = 3
      paperModule.Random = function()
        seed = (seed * 16807) % 2147483647
        return seed / 2147483647
      end
      paperModule:Init()
      begun = {}
      local begin = paperModule.Begin
      override(paperModule, "Begin", function(self, panel, phase)
        local run = begin(self, panel, phase)
        table.insert(begun, { run = run, phase = phase, panel = panel })
        return run
      end)
      papered()
    end)

    after_each(function()
      paperModule.Random = savedRandom
      paperModule:Init()
    end)

    it("unfolds where it rests, unseen until the sheet lies flat, which then goes over it on its own", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      assert.are.equal(0, bag.offset, "in place, not sliding in")
      assert.are.equal(0, bag.frame:GetAlpha())
      assert.are.equal("Open", begun[1].phase)
      assert.are.equal(bag, begun[1].panel)
      step(0.3)
      assert.are.equal(0, bag.frame:GetAlpha(), "still unfolding")
      assert.is_nil(shownAt)
      finishTweens()
      assert.is_true(shownAt, "says it has shown once it lies flat")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(1, living(), "its sheet going over it")
      local cell = begun[1].run.cells
      clear()
      assert.are.equal(0, living())
      assert.are.equal(0, #begun[1].run.cells, "given back")
      local _ = cell
    end)

    it("steps itself: the panel's tween is not one more thing a stop motion holds", function()
      apply({ Motion = { StopMotion = { FPS = 10 } }, Panel = { Paper = PAPER } })
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.05)
      local run = begun[1].run
      assert.are.equal(0, run.frame, "its first pose, on the first frame")
    end)

    it("stays unseen until it lies flat, whatever shows it meanwhile", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.05)
      bag.frame:SetAlpha(1) -- A small panel placed by its chain: its place shows it.
      step(0.05)
      assert.are.equal(0, bag.frame:GetAlpha())
    end)

    it("is shaken as its sheet says while it is grabbed", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      clear()
      begun = {}
      bag:Hide(ctx())
      begun[1].run.Grab = function() return 2 end
      step(0.05)
      assert.are.equal(2, bag.offset)
      finishTweens()
      clear()
    end)

    it("lists the items in its scroll area for the sheet to print, in the screen's units", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      clear()
      bag.frame:SetScale(0.5)
      bag.scroll.scrollBox:_SetRect(0, 100, 300, 500)
      local function button(left, bottom, file)
        local frame = CreateFrame("Frame", nil, bag.frame)
        frame:_SetRect(left, bottom, 40, 40)
        local holder = CreateFrame("Frame")
        holder.icon = holder:CreateTexture()
        holder.icon:SetTexture(file)
        return { frame = frame, _decoration = holder }
      end
      local kept = bag.content.buttons
      bag.content.buttons = { inside = button(50, 200, 111), above = button(50, 580, 222), below = button(50, 90, 333) }
      local out = bag:PaperDecals()
      bag.content.buttons = kept
      bag.frame:SetScale(1)
      assert.are.same({ { left = 25, top = 120, width = 20, height = 20, texture = 111 } }, out)
    end)

    it("draws its threads in and cascades its sections once it lies flat", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      local threads = bag.threads
      local d = threads.driver
      d:GetScript("OnUpdate")(d, LOCK - 0.05)
      assert.are.equal(0, threads.reveal, "waiting for it to unfold")
      d:GetScript("OnUpdate")(d, 0.1)
      assert.is_true(threads.reveal > 0)
    end)

    it("stops at rest when Escape hides it mid-fold, its sheet given back", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.1)
      local run = begun[1].run
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.are.equal(0, #run.cells)
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, living())
    end)

    it("shows plainly when its theme goes mid-fold, and still says it has shown", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      step(0.1)
      local run = begun[1].run
      papered(true)
      step(0.05)
      assert.are.equal(0, #run.cells)
      assert.are.equal(1, bag.frame:GetAlpha())
      finishTweens()
      assert.is_true(shownAt)
    end)

    it("is grabbed where it stands, trembling, then gone as the sheet crumples on its own and falls off the screen", function()
      local bag = opened(nextBag.Create and function(c) return nextBag:Create(c) end)
      clear()
      begun = {}
      bag:Hide(ctx())
      assert.are.equal("Close", begun[1].phase)
      assert.is_true(bag.frame:IsShown(), "still there as it is grabbed")
      assert.is_true(bag:IsClosing())
      assert.are.equal(0, living())
      local run = begun[1].run
      step(0.1)
      assert.is_true(math.abs(bag.offset) <= 3, "trembling where it stands: " .. bag.offset)
      finishTweens()
      assert.is_false(bag.frame:IsShown(), "gone as the sheet takes its place")
      assert.is_false(bag:IsClosing())
      assert.are.equal(1, living(), "the sheet crumpling on its own")
      assert.is_true(run.tris[1].texture:IsShown())
      clear()
      assert.are.equal(0, living(), "given back once it has fallen")
    end)

    it("unravels its threads over the grab", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      clear()
      local threads = bag.threads
      local seen
      override(threads, "Unravel", function(_, time) seen = time end)
      bag:Hide(ctx())
      assert.is_true(math.abs(seen - 0.2) < 1e-6)
    end)

    it("closes plainly when its theme goes as it is grabbed", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      clear()
      begun = {}
      bag:Hide(ctx())
      local run = begun[1].run
      papered(true)
      step(0.05)
      assert.are.equal(0, #run.tris)
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.are.equal(0, living())
    end)

    it("slides without a sheet", function()
      papered(true)
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      assert.are.equal(0, #begun)
      assert.is_true(bag.offset ~= 0, "sliding in")
    end)

    it("slides in, and unfolds only with an Open; slides out, and crumples only with a Close", function()
      local spec = {}
      for k, v in pairs(PAPER) do spec[k] = v end
      spec.Open = nil
      apply({ Panel = { Paper = spec } })
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      assert.are.equal(0, #begun)
      finishTweens()
      bag:Hide(ctx())
      assert.are.equal(1, #begun)
      assert.are.equal("Close", begun[1].phase)
    end)

    describe("what it prints on the sheet", function()
      it("lists the items shown, with their icons, where they are on the screen", function()
        local bag = opened(function(c) return nextBag:Create(c) end)
        clear()
        local b = CreateFrame("Frame", nil, bag.frame)
        b:SetSize(44, 44)
        b:Show()
        local deco = { icon = CreateFrame("Frame"):CreateTexture() }
        deco.icon:SetTexture(4242)
        override(b, "GetLeft", function() return 1000 end)
        override(b, "GetTop", function() return 800 end)
        override(b, "GetRight", function() return 1044 end)
        override(b, "GetBottom", function() return 756 end)
        override(b, "IsVisible", function() return true end)
        bag.content.buttons = { ["0_1"] = { frame = b, _decoration = deco } }
        override(bag.scroll.scrollBox, "GetTop", function() return 900 end)
        override(bag.scroll.scrollBox, "GetBottom", function() return 100 end)
        local list = bag:PaperDecals()
        assert.are.equal(1, #list)
        assert.are.equal(4242, list[1].texture)
        assert.are.equal(1000, list[1].left)
        assert.are.equal(800, list[1].top)
        assert.are.equal(44, list[1].width)
        assert.are.equal(44, list[1].height)
      end)

      it("leaves out what is scrolled out of sight, not shown, or has no icon", function()
        local bag = opened(function(c) return nextBag:Create(c) end)
        clear()
        local function button(top, visible, file)
          local b = CreateFrame("Frame", nil, bag.frame)
          override(b, "GetLeft", function() return 1000 end)
          override(b, "GetTop", function() return top end)
          override(b, "GetRight", function() return 1044 end)
          override(b, "GetBottom", function() return top - 44 end)
          override(b, "IsVisible", function() return visible end)
          local icon = CreateFrame("Frame"):CreateTexture()
          icon:SetTexture(file)
          return { frame = b, _decoration = { icon = icon } }
        end
        bag.content.buttons = { a = button(950, true, 1), b = button(600, false, 2), c = button(600, true, nil),
          d = button(120, true, 3) }
        override(bag.scroll.scrollBox, "GetTop", function() return 900 end)
        override(bag.scroll.scrollBox, "GetBottom", function() return 100 end)
        assert.are.equal(0, #bag:PaperDecals())
      end)
    end)
  end)

  describe("a transporter's beam (Panel.Beam)", function()
    local beamModule = addon:GetModule("NextBeam")
    local savedRandom, begun

    local BEAM = {
      Sparkles = { Texture = "Glow", Colors = { "White" }, Density = 1, Size = { 8, 8 }, Alpha = { 0.8, 0.8 },
        Twinkle = { 4, 4 }, Drift = { 20, 20 } },
      Column = { Texture = "Glow", Color = "White", Alpha = 0.5, Spread = 20 },
      Glow = { Texture = "Glow", Color = "White", Alpha = 0.6 },
      Open = { Reveal = { 0.2, 0.5 }, Sparkles = { 0, 0.1, 0.4, 0.8 }, Column = { 0, 0.1, 0.5, 0.9 },
        Glow = { 0.1, 0.3, 0.4, 0.6 } },
      Close = { Fade = { 0.15, 0.4 }, Sparkles = { 0, 0.1, 0.4, 0.7 }, Column = { 0, 0.1, 0.4, 0.8 },
        Glow = { 0, 0.15, 0.3, 0.5 } },
    }
    local THREADS = { { Anchor = "TOP", Points = { { 0, 20 }, { 1, 40 } }, Segments = 6, Width = 4, Texture = "Glow",
      Color = "Gold", Alpha = 0.8, BlendMode = "ADD", Draw = 0.4 } }

    local function beaming(without)
      local panel = { Beam = BEAM, Threads = THREADS }
      if without then panel.Beam = nil end
      apply({ Panel = panel })
    end

    local function step(dt)
      tween.driver:GetScript("OnUpdate")(tween.driver, dt)
    end

    local function lingering()
      local n = 0
      for _ in pairs(beamModule.living) do n = n + 1 end
      return n
    end

    local function clear()
      local d = beamModule:Layer().driver
      for _ = 1, 40 do
        local u = d:GetScript("OnUpdate")
        if u == nil then return end
        u(d, 0.05)
      end
    end

    before_each(function()
      savedRandom = beamModule.Random
      local seed = 3
      beamModule.Random = function()
        seed = (seed * 16807) % 2147483647
        return seed / 2147483647
      end
      beamModule:Init()
      begun = {}
      local begin = beamModule.Begin
      override(beamModule, "Begin", function(self, panel, phase)
        local run = begin(self, panel, phase)
        table.insert(begun, { run = run, phase = phase })
        return run
      end)
      beaming()
    end)

    after_each(function()
      beamModule.Random = savedRandom
      beamModule:Init()
    end)

    it("beams down where it rests, shown under the shimmer over its body, the shimmer going out on its own after", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      assert.are.equal(0, bag.offset, "in place, not sliding in")
      assert.are.equal(0, bag.frame:GetAlpha())
      assert.are.equal("Open", begun[1].phase)
      local run = begun[1].run
      local left, top, height, width = bag:BodyRect()
      for _, s in ipairs(run.sparkles) do
        assert.is_true(s.x >= left - 1e-6 and s.x <= left + width + 1e-6, "across its body")
        assert.is_true(s.y >= top - height - 1e-6 and s.y <= top + 1e-6, "down it")
      end
      step(0.3)
      local alpha = bag.frame:GetAlpha()
      assert.is_true(alpha > 0 and alpha < 1, "materializing: " .. alpha)
      assert.is_true(run.glow:IsShown(), "glowing as it does")
      assert.is_nil(shownAt)
      finishTweens()
      assert.is_true(shownAt, "says it has shown once it has fully materialized")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(1, lingering(), "its shimmer lingering on its own")
      local column = run.column
      clear()
      assert.are.equal(0, lingering())
      assert.is_false(column:IsShown(), "given back once it has gone out")
    end)

    it("draws its threads in and cascades its sections once it has materialized", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      local threads = bag.threads
      local d = threads.driver
      d:GetScript("OnUpdate")(d, 0.45)
      assert.are.equal(0, threads.reveal, "waiting for it to materialize")
      d:GetScript("OnUpdate")(d, 0.1)
      assert.is_true(threads.reveal > 0)
    end)

    it("stops at rest when Escape hides it mid-beam, its shimmer given back", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.1)
      local run = begun[1].run
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.are.equal(0, #run.sparkles)
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, lingering())
    end)

    it("shows plainly when its theme goes mid-beam, and still says it has shown", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      step(0.1)
      local run = begun[1].run
      beaming(true)
      step(0.05)
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, #run.sparkles)
      finishTweens()
      assert.is_true(shownAt)
    end)

    it("beams up where it stands: fading out under the shimmer, gone at its Fade's end, the shimmer lingering", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local base = bag.offset
      clear()
      bag:Hide(ctx())
      assert.are.equal("Close", begun[#begun].phase)
      local run = begun[#begun].run
      step(0.1)
      assert.are.equal(base, bag.offset, "where it stands")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.is_true(run.glow:IsShown(), "lighting up")
      step(0.15)
      local alpha = bag.frame:GetAlpha()
      assert.is_true(alpha > 0 and alpha < 1, "dematerializing: " .. alpha)
      assert.is_true(bag.frame:IsShown())
      finishTweens()
      assert.is_false(bag.frame:IsShown(), "gone")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(1, lingering(), "its shimmer going out on its own")
      clear()
      assert.are.equal(0, #run.sparkles)
    end)

    it("unravels its threads as it beams up", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local over
      local unravel = bag.threads.Unravel
      bag.threads.Unravel = function(set, time)
        over = time
        return unravel(set, time)
      end
      bag:Hide(ctx())
      assert.are.equal(0.4, over)
    end)

    it("closes plainly when its theme goes as it beams up", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      clear()
      bag:Hide(ctx())
      local run = begun[#begun].run
      step(0.2)
      beaming(true)
      step(0.05)
      assert.are.equal(1, bag.frame:GetAlpha(), "shown plainly")
      assert.are.equal(0, #run.sparkles, "its shimmer given back")
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, lingering())
    end)

    it("slides in and out as any theme's without a beam", function()
      beaming(true)
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      assert.are_not.equal(0, bag.offset, "sliding in")
      finishTweens()
      bag:Hide(ctx())
      finishTweens()
      assert.are.equal(0, #begun)
    end)
  end)

  -- The Make It So theme's LCARS frame (next-themes.md §24): the side bar's blocks (its header buttons) and its elbows
  -- fit together, the comm badge stands where the close button is, and nothing else runs into them.
  describe("the Make It So theme's LCARS frame", function()
    local layout = dofile("spec/helpers/layout.lua")
    local beamModule = addon:GetModule("NextBeam")
    local undoScreen

    before_each(function()
      -- 768 pixels high at a UI scale of 1: a unit is a pixel, so its sizes are exact.
      undoScreen = layout.UseScreen(1366, 768, 1)
      beamModule:Init()
      sonataNext:ApplyTheme(ctx(), "MakeItSo", false)
    end)

    after_each(function()
      undoScreen()
      beamModule:Init()
      backToDefault()
    end)

    local function piece(panel, texture)
      for _, p in ipairs(panel.ornaments.pieces) do
        if p.spec and p.spec.Texture == texture then return p end
      end
    end

    local function near(a, b) return math.abs(a - b) < 1e-6 end

    -- How far a rect is in from the body's inner side (the backpack's left, the bank's right), and down from its top.
    local function inner(panel, r, body)
      if panel.side == "LEFT" then return body.right - r.right end
      return r.left - body.left
    end

    it("stands the comm badge over the close button where it is pinned, centered on it, on the backpack and the mirrored bank", function()
      for _, panel in ipairs({ opened(function(c) return nextBag:Create(c) end),
        opened(function(c) return nextBank:Create(c) end) }) do
        local badge = layout.Rect(piece(panel, "CommBadge").texture)
        local close = layout.Rect(panel.closeButton)
        -- 44 across over a button 36 across: 4 past it on every side.
        for _, side in ipairs({ "left", "bottom" }) do
          assert.is_true(near(badge[side], close[side] - 4), panel.side .. " " .. side)
        end
        for _, side in ipairs({ "right", "top" }) do
          assert.is_true(near(badge[side], close[side] + 4), panel.side .. " " .. side)
        end
        local body = layout.Rect(panel.body)
        assert.is_true(badge.top <= body.top and badge.bottom >= body.top - 50, "at the top, inside the body")
      end
    end)

    it("stacks its header buttons down the side bar below the top elbow, block under block", function()
      for _, panel in ipairs({ opened(function(c) return nextBag:Create(c) end),
        opened(function(c) return nextBank:Create(c) end) }) do
        local body = layout.Rect(panel.body)
        local elbow = layout.Rect(piece(panel, "ElbowTop").texture)
        assert.is_true(near(body.top - elbow.bottom, 66), "the elbow 66 tall")
        assert.is_true(near(inner(panel, elbow, body), 0), "from the inner corner")
        local tops = {}
        for _, button in ipairs(panel.headerButtons) do
          if button:IsShown() and button ~= panel.closeButton then
            local r = layout.Rect(button)
            local icon = layout.Rect(button.icon)
            assert.is_true(near(inner(panel, icon, body), 0), "its block the side bar's width, from its inner side")
            assert.is_true(near(icon.right - icon.left, 52))
            table.insert(tops, body.top - r.top)
          end
        end
        table.sort(tops)
        assert.is_true(#tops >= 3)
        assert.is_true(near(tops[1], 70), "the first 4 under the elbow, its black band between")
        for i = 2, #tops do
          assert.is_true(near(tops[i] - tops[i - 1], 40), "each 4 under the one above")
        end
      end
    end)

    it("keeps its title and search box clear of the side bar, the top bar and the comm badge", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:SetTitle("Backpack")
      local body = layout.Rect(bag.body)
      -- The title, by where it hangs from the body (a text has no rect of its own in the specs' frames).
      local point, rel, relPoint, x, y = bag.title:GetPoint(1)
      assert.are.same({ "TOPLEFT", bag.body, "TOPLEFT" }, { point, rel, relPoint })
      local badge = layout.Rect(piece(bag, "CommBadge").texture)
      local search = layout.Rect(bag.searchBox.frame)
      assert.is_true(x >= 52, "right of the side bar")
      assert.is_true(-y >= 18, "under the top bar")
      assert.is_true(body.left + x + bag.title:GetStringWidth() <= badge.left, "short of the badge")
      assert.is_true(search.left >= body.left + 52)
      assert.is_true(body.top - search.top >= -y + 32, "under the title")
    end)

    -- A small bag goes as narrow as 216 (its title's room, its footer, a column of items beside the side bar), on a grid
    -- step (next.md §14g): three cells and the room beside them (2 * 18, the side bar's 52 and the scroll bar's 28), 260.
    -- The pieces along its top and bottom, the comm badge among them, never run into each other, at that width or at a
    -- full bag's.
    it("never runs the pieces along its top or bottom into each other, as narrow as a small bag goes", function()
      override(stubs.database, "GetNextSmallSize", function() return 1, 400 end)
      local bag = opened(function(c) return nextBag:Create(c) end)
      local function check(label)
        local body = layout.Rect(bag.body)
        for _, edge in ipairs({ "top", "bottom" }) do
          local spans = {}
          for _, p in ipairs(bag.ornaments.pieces) do
            local o = p.spec
            -- The glint over the badge is light, not a piece of the frame.
            if o ~= nil and p.texture:IsShown() and o.Texture ~= "Glint" then
              local r = layout.Rect(p.texture)
              local at = edge == "top" and body.top - r.top or r.bottom - body.bottom
              if at < 4 then
                assert.is_true(r.right - r.left >= 0, label .. ": " .. o.Texture .. " a length")
                table.insert(spans, { r.left, r.right, o.Texture })
              end
            end
          end
          table.sort(spans, function(a, b) return a[1] < b[1] end)
          for i = 2, #spans do
            assert.is_true(spans[i][1] >= spans[i - 1][2] - 1e-6,
              label .. ": " .. spans[i - 1][3] .. " runs into " .. spans[i][3] .. " along the " .. edge)
          end
          assert.is_true(#spans >= 2, label .. ": its " .. edge)
        end
      end
      check("full")
      addon:GetModule("NextPanel"):SetSize(ctx(), "small")
      finishTweens()
      assert.are.equal(260, layout.Rect(bag.body).right - layout.Rect(bag.body).left, "as narrow as it goes")
      assert.are.equal(bag.content:RowWidth(3) + bag:ContentRoom(), 260)
      check("small")
      addon:GetModule("NextPanel"):SetSize(ctx(), "full")
      finishTweens()
    end)

    it("keeps its footer's text above the bottom bar", function()
      local bank = opened(function(c) return nextBank:Create(c) end)
      local body = layout.Rect(bank.body)
      local free = layout.Rect(bank.freeText)
      local bar = layout.Rect(piece(bank, "ElbowBottom").texture)
      assert.is_true(near(bar.bottom, body.bottom))
      assert.is_true(free.bottom >= body.bottom + 12, "above the bar")
      assert.is_true(free.right <= bar.left or free.left >= body.left, "beside the elbow")
    end)
  end)

  describe("data rain (Panel.Rain)", function()
    local rainModule = addon:GetModule("NextRain")
    local layout = dofile("spec/helpers/layout.lua")
    local savedRandom, undoScreen

    local function rainy()
      apply({
        Fonts = { RainGlyph = { Size = 14, Color = "Gold" }, RainHead = { Size = 14, Color = "White" } },
        Panel = { Rain = {
          { Where = "Feather", Font = "RainGlyph", HeadFont = "RainHead", Glyphs = "01", Spacing = 24, Speed = { 10, 10 },
            Trail = { 6, 6 }, Alpha = 0.7, Swap = 4 },
          { Where = "Body", Font = "RainGlyph", HeadFont = "RainHead", Glyphs = "01", Spacing = 60, Speed = { 8, 8 },
            Trail = { 4, 4 }, Alpha = 0.2, Swap = 0 },
        } },
      })
    end

    local function fall(bag, dt)
      local d = bag.rain.driver
      d:GetScript("OnUpdate")(d, dt)
    end

    local function wheres(bag)
      local out = {}
      for _, column in ipairs(bag.rain.columns) do
        out[column.rain.Where] = (out[column.rain.Where] or 0) + 1
      end
      return out
    end

    before_each(function()
      savedRandom = rainModule.Random
      rainModule.Random = function() return 0.5 end
      -- Frames sized by their anchors report the size the anchors give them, as in the client: a full panel's height.
      undoScreen = layout.UseScreen(1920, 1200, 1)
    end)

    after_each(function()
      rainModule.Random = savedRandom
      undoScreen()
    end)

    it("falls down the feather beside the body's inner side and behind the content, on the panel's frame", function()
      rainy()
      local bag, bank = nextBag:Create(ctx()), nextBank:Create(ctx())
      assert.are.same({ Feather = 4, Body = math.floor(bag:BodyWidth() / 60) }, wheres(bag))
      local feather = bag.rain.columns[1]
      assert.is_true(feather.x >= 0 and feather.x + feather.cell <= bag:BodyLeft(), "left of the backpack's body")
      local bankFeather = bank.rain.columns[1]
      assert.is_true(bankFeather.x >= bank:BodyLeft() + bank:BodyWidth(), "right of the bank's body")
      assert.are.equal(bag.frame, feather.glyphs[1]:GetParent())
      backToDefault()
      assert.are.equal(0, #bag.rain.columns)
    end)

    it("falls only while the panel shows, through a theme applied meanwhile", function()
      rainy()
      local bag = nextBag:Create(ctx())
      assert.is_nil(bag.rain.driver:GetScript("OnUpdate"), "hidden")
      bag:Show(ctx())
      finishTweens()
      assert.is_not_nil(bag.rain.driver:GetScript("OnUpdate"), "shown")
      local column = bag.rain.columns[1]
      assert.is_true(column.rows > 50, "the screen's height in rows: " .. column.rows)
      fall(bag, 3)
      local lit = 0
      for _, g in ipairs(bag.rain.columns[1].glyphs) do
        if g:IsShown() then lit = lit + 1 end
      end
      assert.is_true(lit > 0, "falling")
      rainy()
      assert.is_not_nil(bag.rain.driver:GetScript("OnUpdate"), "a theme applied while it shows")
      bag:Hide(ctx())
      finishTweens()
      -- The client runs a frame's OnHide as it hides; the mock does not.
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.is_nil(bag.rain.driver:GetScript("OnUpdate"), "hidden again")
      for _, each in ipairs(bag.rain.columns) do
        for _, g in ipairs(each.glyphs) do
          assert.is_false(g:IsShown())
        end
      end
    end)

    it("leaves the feather dry on a small panel, and rains on it again once full", function()
      rainy()
      local bag = opened(function(c) return nextBag:Create(c) end)
      addon:GetModule("NextPanel"):SetSize(ctx(), "small")
      finishTweens()
      assert.is_true(bag:IsSmall())
      assert.is_nil(wheres(bag).Feather)
      assert.is_true((wheres(bag).Body or 0) > 0)
      addon:GetModule("NextPanel"):SetSize(ctx(), "full")
      finishTweens()
      assert.are.equal(4, wheres(bag).Feather)
    end)

    it("leaves its glyphs out of the pixel checks", function()
      rainy()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local skip = bag:MovingParts()
      assert.is_true(skip[bag.rain.columns[1].glyphs[1]])
    end)
  end)

  -- The Rainy Window theme's glass and its sheen (next-themes-glass.md §26; asked: "that rainy glass pane was... chefs
  -- kiss", then of a fog and a wash first tried for its open and close: "something more... elegant?").
  describe("glass (Panel.Glass) and its sheen (Panel.Sheen)", function()
    local sheenModule = addon:GetModule("NextSheen")
    local layout = dofile("spec/helpers/layout.lua")
    local begun, undoScreen

    local GLASS = {
      Tint = { Color = "Smoke", Strength = 0.5, Veil = { Color = "White", Alpha = 0.2 } },
      Lamp = { Texture = "Glow", Color = "White", Alpha = 0.2, Size = 200, Reach = 150 },
      Rain = { Texture = "Glow", Color = "White", Alpha = 0.9, Density = 0.2, Size = { 4, 8 },
        Runners = { Count = 1, Size = { 8, 8 }, Speed = { 50, 50 }, Wait = { 1, 1 }, Slide = { 0.5, 0.5 },
          Catch = { 0.2, 0.2 }, Every = 10, Beads = 4, BeadSize = { 2, 2 }, BeadLife = { 4, 4 } } },
      Lightning = { Every = { 10, 10 }, Time = 0.4, Color = "White", Alpha = 0.4 },
    }
    local SHEEN = {
      Band = { Texture = "Glow", Color = "White", Alpha = 0.5, BlendMode = "ADD", Width = 200, Angle = 30 },
      Glow = { Color = "White", Alpha = 0.08, BlendMode = "ADD" },
      Open = { Time = 0.5, Reveal = 0.3 },
      Close = { Time = 0.4, Fade = 0.25 },
    }
    local THREADS = { { Anchor = "TOP", Points = { { 0, 20 }, { 1, 40 } }, Segments = 6, Width = 4, Texture = "Glow",
      Color = "Gold", Alpha = 0.8, BlendMode = "ADD", Draw = 0.4 } }

    local function glazed(withoutSheen)
      apply({ Palette = { Smoke = { 0.2, 0.3, 0.4, 1 } },
        Panel = { Glass = GLASS, Sheen = not withoutSheen and SHEEN or nil, Threads = THREADS } })
    end

    local function step(dt)
      tween.driver:GetScript("OnUpdate")(tween.driver, dt)
    end

    local function lingering()
      local n = 0
      for _ in pairs(sheenModule.living) do n = n + 1 end
      return n
    end

    before_each(function()
      sheenModule:Init()
      begun = {}
      local begin = sheenModule.Begin
      override(sheenModule, "Begin", function(self, panel, phase, strength)
        local run = begin(self, panel, phase, strength)
        table.insert(begun, { run = run, phase = phase, strength = strength })
        return run
      end)
      -- Frames sized by their anchors report the size the anchors give them, as in the client: a full panel's height.
      undoScreen = layout.UseScreen(1920, 1200, 1)
      glazed()
    end)

    after_each(function()
      undoScreen()
      sheenModule:Init()
    end)

    it("draws its glass over the bag's own fill and its rain behind its content, moving only while it shows", function()
      local bag = nextBag:Create(ctx())
      local G = bag.glass
      assert.is_true(G.tint:IsShown())
      assert.are.equal(bag.fill, select(2, G.tint:GetPoint(1)), "over the fill, past the screen edge with it")
      assert.are.equal("MOD", G.tint:GetBlendMode())
      assert.are.equal(bag.body, select(2, G.lamp:GetPoint(1)))
      assert.is_true(#G.drops > 0)
      for _, d in ipairs(G.drops) do
        assert.are.equal(bag.frame, d.body:GetParent(), "the panel's own frame: under its tabs and content")
        assert.are.same({ "BORDER", 3 }, { d.body:GetDrawLayer() })
      end
      assert.is_nil(G.driver:GetScript("OnUpdate"))
      bag:Show(ctx())
      finishTweens()
      assert.is_not_nil(G.driver:GetScript("OnUpdate"), "moving while it shows")
      local skip = bag:MovingParts()
      assert.is_true(skip[G.drops[1].body], "its drops left out of the pixel checks")
      bag:Hide(ctx())
      finishTweens()
      -- The client runs a frame's OnHide as it hides; the mock leaves it to the spec.
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.is_nil(G.driver:GetScript("OnUpdate"), "still once it has gone")
    end)

    it("takes the player's tint at once, and its glass goes with another theme", function()
      local bag = nextBag:Create(ctx())
      local r = bag.glass.tint:GetVertexColor()
      assert.is_true(math.abs(r - (1 - 0.6 * 0.8)) < 1e-6, "the saved 60%, not the theme's own 50%: " .. r)
      db.glassTint = 100
      assert.is_true(sonataNext:ApplyGlassTint(ctx()))
      r = bag.glass.tint:GetVertexColor()
      assert.is_true(math.abs(r - 0.2) < 1e-6, "the smoke itself at 100%: " .. r)
      backToDefault()
      assert.is_false(bag.glass.tint:IsShown())
      assert.are.equal(0, #bag.glass.drops)
    end)

    -- Found in review: with the bag open, a theme without glass previewed in the theme pane, then this one again, left the
    -- glass still until the bag was closed and opened.
    it("keeps its glass moving on an open bag through a theme without glass and back", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      finishTweens()
      backToDefault()
      glazed()
      assert.is_not_nil(bag.glass.driver:GetScript("OnUpdate"), "moving again")
    end)

    -- Found in review: the bag key pressed twice quickly jumped the bag to full, or to nothing, and faded from there.
    -- turnBack closes a bag as it opens and opens it again as it closes, each from where it was. A small bag is fitted
    -- as its items are drawn while it opens, which gives it its slide's alpha until the sheen draws again.
    local function turnBack(bag, what)
      bag:Show(ctx())
      step(0.15)
      local opening = bag.frame:GetAlpha()
      assert.is_true(opening > 0 and opening < 1, what)
      if bag:IsSmall() then
        bag:FitSmall()
      end
      bag:Hide(ctx())
      assert.is_true(math.abs(bag.frame:GetAlpha() - opening) < 1e-9, what .. ": closing from where it was: "
        .. bag.frame:GetAlpha() .. " for " .. opening)
      assert.is_true(math.abs(bag.glass.presence - opening) < 1e-9, what)
      step(0.05)
      assert.is_true(bag.frame:GetAlpha() < opening, what .. ": and fading out")
      finishTweens()
      bag.frame:GetScript("OnHide")(bag.frame)
      bag:Show(ctx())
      finishTweens()
      bag:Hide(ctx())
      step(0.1)
      local closing = bag.frame:GetAlpha()
      assert.is_true(closing > 0 and closing < 1, what)
      bag:Show(ctx())
      assert.is_true(math.abs(bag.frame:GetAlpha() - closing) < 1e-9, what .. ": opening from where it was: "
        .. bag.frame:GetAlpha() .. " for " .. closing)
      step(0.05)
      assert.is_true(bag.frame:GetAlpha() > closing, what .. ": and fading in")
      finishTweens()
      assert.are.equal(1, bag.frame:GetAlpha(), what)
    end

    -- Found in review: the bag key pressed twice quickly jumped the bag to full, or to nothing, and faded from there; and
    -- a small bag opened again as it closed jumped to full (its fitting as it opens sets its alpha for its slide).
    it("turns back part way from where it is: closed as it opens, opened again as it closes", function()
      turnBack(nextBag:Create(ctx()), "full")
    end)

    it("turns back part way from where it is on a small bag too", function()
      local bag = nextBag:Create(ctx())
      addon:GetModule("NextPanel"):SetSize(ctx(), "small")
      finishTweens()
      assert.is_true(bag:IsSmall())
      turnBack(bag, "small")
    end)

    -- Found in review: a bag closed before any of it showed (closed the moment it opened, a chained bag in its stagger)
    -- played the second half of its band over nothing.
    it("closes a bag not yet seen at once, with no band", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      bag:Hide(ctx())
      assert.are.equal(0, bag.frame:GetAlpha(), "kept unseen until it hides, not put back at full")
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.are.equal(0, lingering())
      for _, b in ipairs(begun) do
        assert.is_false(b.run.band ~= nil and b.run.band:IsShown(), b.phase)
      end
    end)

    local function escape(bag)
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
    end

    -- Found in the third review: nothing showed that an open or a close ended or stopped forgets what its sheen drew, so
    -- a bag hidden by Escape (at rest, opening or closing) would open again from where it was, not from nothing.
    it("opens again from nothing after Escape, at rest, opening or closing", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      finishTweens()
      escape(bag)
      bag:Show(ctx())
      assert.are.equal(0, bag.frame:GetAlpha(), "after Escape at rest")
      step(0.15)
      escape(bag)
      bag:Show(ctx())
      assert.are.equal(0, bag.frame:GetAlpha(), "after Escape as it opened")
      finishTweens()
      bag:Hide(ctx())
      step(0.1)
      escape(bag)
      bag:Show(ctx())
      assert.are.equal(0, bag.frame:GetAlpha(), "after Escape as it closed")
    end)

    it("closes from full with its band when its open was stopped part way", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.15)
      tween:Stop(bag)
      bag:Hide(ctx())
      assert.are.equal(1, bag.frame:GetAlpha(), "from full")
      assert.are.equal("Close", begun[#begun].phase)
      step(0.05)
      local band = begun[#begun].run.band
      assert.is_true(band:IsShown(), "with its band")
      assert.is_true(math.abs(band:GetAlpha() - 0.5) < 1e-9, "at full strength: " .. band:GetAlpha())
    end)

    -- Found in the third review: a close a frame or two into its open (two presses 33 ms apart) played its band at full
    -- over a bag about to vanish; its band is as strong as the bag was.
    it("draws a close's band only as strongly as the bag showed", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(2 / 60)
      local shown = bag.frame:GetAlpha()
      assert.is_true(shown > 0.01 and shown < 0.1, "barely there: " .. shown)
      bag:Hide(ctx())
      local close = begun[#begun]
      assert.are.equal("Close", close.phase)
      step(1 / 60)
      local band = close.run.band
      assert.is_true(math.abs(band:GetAlpha() - 0.5 * shown) < 1e-9, "as faint as the bag: " .. band:GetAlpha())
    end)

    -- Found in the third review: a close whose theme went and came back held the bag at its starting alpha, bandless.
    it("goes on fading out with its band when its theme comes back as it closes", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      finishTweens()
      bag:Hide(ctx())
      step(0.05)
      glazed(true)
      step(1 / 60)
      glazed()
      step(1 / 60)
      local after = bag.frame:GetAlpha()
      step(2 / 60)
      assert.is_true(bag.frame:GetAlpha() < after, "fading on: " .. bag.frame:GetAlpha() .. " from " .. after)
      local close = begun[#begun]
      assert.are.equal("Close", close.phase)
      assert.is_true(close.run.band ~= nil and close.run.band:IsShown(), "its band again")
    end)

    it("catches the light as it opens, where it rests, fading in with its glass under the band", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      assert.are.equal(0, bag.offset, "in place, not sliding in")
      assert.are.equal(0, bag.frame:GetAlpha())
      assert.are.equal("Open", begun[1].phase)
      step(0.15)
      local alpha = bag.frame:GetAlpha()
      assert.is_true(alpha > 0 and alpha < 1, "fading in: " .. alpha)
      assert.are.equal(alpha, bag.glass.presence, "its smoke with it")
      assert.is_true(begun[1].run.band:IsShown())
      assert.is_nil(shownAt)
      finishTweens()
      assert.is_true(shownAt, "says it has shown once revealed")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(1, bag.glass.presence)
      assert.are.equal(1, lingering(), "its band crossing on by itself")
    end)

    it("draws its threads in once revealed", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      local threads = bag.threads
      local d = threads.driver
      d:GetScript("OnUpdate")(d, 0.25)
      assert.are.equal(0, threads.reveal, "waiting for the reveal")
      d:GetScript("OnUpdate")(d, 0.1)
      assert.is_true(threads.reveal > 0)
    end)

    it("catches the light as it closes: gone once faded, the band crossing on after", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      finishTweens()
      sheenModule:Init()
      bag:Hide(ctx())
      assert.are.equal("Close", begun[#begun].phase)
      step(0.1)
      local alpha = bag.frame:GetAlpha()
      assert.is_true(alpha > 0 and alpha < 1, "fading out: " .. alpha)
      assert.are.equal(alpha, bag.glass.presence)
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.are.equal(1, lingering())
      assert.are.equal(1, bag.glass.presence, "at full strength for when it opens again")
    end)

    it("is back at full strength, its glass too, when its sheen is cut short", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.15)
      tween:Stop(bag)
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(1, bag.glass.presence)
    end)

    it("slides in and out as any theme's without a sheen", function()
      glazed(true)
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      assert.are.equal(0, #begun)
      assert.are_not.equal(0, bag.offset, "sliding in")
      finishTweens()
      bag:Hide(ctx())
      finishTweens()
      assert.are.equal(0, #begun)
    end)
  end)

  -- Appearance > Animation (next-themes.md §20): each switch turned off takes its effect away on an open bag at once,
  -- whatever the theme, and turned on brings it back; no font object is made anew.
  describe("the Animation switches", function()
    local function switch(name, on)
      db.animation[name] = on
      sonataNext:ApplyAnimation(ctx())
    end

    it("stops every sparkle on an open bag, and starts them again", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local font = bag.title:GetFontObject()
      assert.is_not_nil(bag.sparkles.frame:GetScript("OnUpdate"))
      switch("sparkles", false)
      for _, key in ipairs({ "sparkles", "edgeSparkles", "cloudSparkles", "knotSparkles" }) do
        assert.is_nil(bag[key].frame:GetScript("OnUpdate"), key)
        assert.are.equal(0, #bag[key].alive, key)
      end
      bag.knotSparkles:Burst(5)
      assert.are.equal(0, #bag.knotSparkles.alive, "nor from the knot")
      assert.are.equal(font, bag.title:GetFontObject(), "the same font objects")
      switch("sparkles", true)
      for _, key in ipairs({ "sparkles", "edgeSparkles", "cloudSparkles" }) do
        assert.is_not_nil(bag[key].frame:GetScript("OnUpdate"), key .. " again")
      end
    end)

    it("keeps them off through a theme applied, and on a bag made later", function()
      switch("sparkles", false)
      apply({ Palette = { Gold = { 1, 0.5, 0, 1 } } })
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.is_nil(bag.sparkles.frame:GetScript("OnUpdate"))
    end)

    it("stops the title's shimmer and brings it back", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.is_true(bag.spark:IsShown())
      switch("shimmer", false)
      assert.is_false(bag.spark:IsShown())
      assert.is_false(tween:IsPlaying(bag.spark))
      switch("shimmer", true)
      assert.is_true(bag.spark:IsShown())
      assert.is_true(tween:IsPlaying(bag.spark), "gliding again")
    end)

    -- Reported: "turning off title shimmer causes the background behind the word Backpack to BLIND ME". Turned off,
    -- the shimmer settled the cloud's swell before the cloud's new puffs were laid out: drawing them failed (each
    -- widget restyles in a protected call, so silently), and the cloud's driver failed every frame after, leaving the
    -- puffs at full strength, added as light. No shipped theme has a cloud without a spark.
    it("leaves the title's cloud breathing at its own strength when the shimmer is turned off", function()
      local errors = {}
      override(_G, "geterrorhandler", function() return function(e) table.insert(errors, tostring(e)) end end)
      local bag = opened(function(c) return nextBag:Create(c) end)
      switch("shimmer", false)
      bag.cloud.driver:GetScript("OnUpdate")(bag.cloud.driver, 0.1)
      assert.are.same({}, errors)
      local C = style.Cloud
      assert.is_true(#bag.cloud.puffs > 0)
      for i, puff in ipairs(bag.cloud.puffs) do
        assert.is_true(puff.texture:GetAlpha() <= C.Puffs[i].A * (1 + C.Depth) + 1e-6, "puff " .. i .. " as it breathes")
      end
    end)

    it("settles a cloud the shimmer was swelling when the shimmer is turned off", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:SetCloudSwell(1)
      switch("shimmer", false)
      assert.are.equal(0, bag.cloud.swell)
      assert.are.equal(style.Cloud.Join.A, bag.cloud.join:GetAlpha(), "the join's puff at its own strength")
    end)

    -- Every combination of the switches on an open bag draws without an error, every frame: each switch takes a
    -- part away that some theme leaves out, but not every theme leaves out the same ones together.
    it("draws an open bag under every combination of the switches, without an error", function()
      local errors = {}
      override(_G, "geterrorhandler", function() return function(e) table.insert(errors, tostring(e)) end end)
      local bag = opened(function(c) return nextBag:Create(c) end)
      local names = { "sparkles", "shimmer", "titleCloud", "ribbon", "braid", "ornaments" }
      for mask = 0, 2 ^ #names - 1 do
        for i, name in ipairs(names) do
          db.animation[name] = math.floor(mask / 2 ^ (i - 1)) % 2 == 0
        end
        sonataNext:ApplyAnimation(ctx())
        bag.cloud.driver:GetScript("OnUpdate")(bag.cloud.driver, 0.1)
        assert.are.same({}, errors, "mask " .. mask)
      end
    end)

    -- Asked: "can we have another option to turn off the spike that comes off of the bag?" (the ribbon).
    it("takes the title's ribbon away and brings it back", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.is_true(#bag.ribbonLines > 0)
      switch("ribbon", false)
      assert.are.equal(0, #bag.ribbonLines)
      for _, line in ipairs(bag.ribbonPool) do assert.is_false(line:IsShown()) end
      assert.is_true(#bag.cloud.puffs > 0, "the cloud stays")
      switch("ribbon", true)
      assert.is_true(#bag.ribbonLines > 0)
      assert.is_true(bag.ribbonLines[1]:IsShown())
    end)

    it("takes the title's cloud away and brings it back", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.is_true(#bag.cloud.puffs > 0)
      switch("titleCloud", false)
      assert.are.equal(0, #bag.cloud.puffs)
      for _, puff in ipairs(bag.cloud.pool) do assert.is_false(puff:IsShown()) end
      assert.is_false(bag.cloud.join:IsShown())
      assert.is_true(bag.ribbon:IsShown(), "the ribbon stays")
      switch("titleCloud", true)
      assert.is_true(#bag.cloud.puffs > 0)
    end)

    it("leaves a coupled pair's ribbons apart, and twists them again", function()
      local bag = nextBag:Create(ctx())
      bag:SetCoupling(1, 100, true, 0, 0, 120)
      assert.is_true(bag.braid.strands[1][1]:IsShown())
      switch("braid", false)
      bag:SetCoupling(1, 100, true, 0, 0, 120)
      for _, strand in ipairs(bag.braid.strands) do
        for _, line in ipairs(strand) do assert.is_false(line:IsShown()) end
      end
      switch("braid", true)
      bag:SetCoupling(1, 100, true, 0, 0, 120)
      assert.is_true(bag.braid.strands[1][1]:IsShown())
    end)

    it("stills a theme's moving ornaments, keeping their art, and moves them again", function()
      apply({ Textures = { Leaf = "Interface\\AddOns\\BetterBags\\textures\\next\\themes\\spec\\leaf.png" },
        Panel = { Ornaments = { { Texture = "Leaf", Point = "TOPINNER", Width = 10, Height = 10, Motion = { Sway = 4 } } } } })
      local bag = opened(function(c) return nextBag:Create(c) end)
      local piece = bag.ornaments.pieces[1]
      assert.is_true(piece.groups.Sway:IsPlaying())
      switch("ornaments", false)
      piece = bag.ornaments.pieces[1]
      assert.is_true(piece.groups.Sway == nil or not piece.groups.Sway:IsPlaying(), "still")
      assert.is_true(piece.texture:IsShown(), "its art stays")
      assert.is_nil(bag:MovingParts()[piece.texture], "no longer left out of the pixel checks")
      switch("ornaments", true)
      assert.is_true(bag.ornaments.pieces[1].groups.Sway:IsPlaying(), "moving again")
    end)
  end)

  -- Every theme BetterBags ships, applied in turn to open bags at both sizes, draws without an error
  -- (SonataNext reports a widget's failure to the error handler and carries on).
  describe("every shipped theme", function()
    it("applies to open, drawn bags at both sizes, in turn, and back to Default", function()
      local errors = {}
      override(_G, "geterrorhandler", function() return function(e) table.insert(errors, tostring(e)) end end)
      -- Guild Wars 2 is offered while GW2_UI is loaded, ElvUI while ElvUI is.
      override(_G, "_loadedAddOns", { GW2_UI = true, ElvUI = true })
      for _, size in ipairs({ "full", "small" }) do
        db.size = size
        sonataNext:Init()
        local bag = opened(function(c) return nextBag:Create(c) end)
        local bank = opened(function(c) return nextBank:Create(c) end)
        bag:Draw(ctx(), slots[BACKPACK])
        bank:Draw(ctx(), slots[BANK])
        local keys = {}
        for key in pairs(sonataNext:GetThemes()) do table.insert(keys, key) end
        table.sort(keys)
        assert.is_true(#keys >= 4)
        for _, key in ipairs(keys) do
          sonataNext:ApplyTheme(ctx(), key, false)
          finishTweens()
          assert.are.equal(bag:Width(), bag.frame:GetWidth(), key .. ": shaped for its sizes")
          assert.are.equal(bank:Width(), bank.frame:GetWidth(), key)
        end
        backToDefault()
        finishTweens()
        assert.are.same({}, errors, size)
        assert.are.same(style.Color.Body, rgba(bag.fill._colorTexture))
      end
    end)
  end)

  -- The Glitch theme (next-themes.md §21): a panel glitches into place instead of sliding (a CRT's beam opening, then
  -- flickering into view while it tears, jumps and splits) and glitches out (flickering, then a CRT turning off), and
  -- now and then glitches while open. Panel.Glitch; none in Default, which slides.
  describe("glitching (Panel.Glitch)", function()
    local glitch = addon:GetModule("NextGlitch")
    local layout = dofile("spec/helpers/layout.lua")
    local savedRandom, timers, undoScreen

    local GLITCH = {
      Open = { Time = 0.4, PowerOn = 0.2 },
      Close = { Time = 0.2, PowerOff = 0.2 },
      Bursts = { Every = 10, Time = 0.2 },
      Step = 0.05,
      Jitter = 10,
      Flicker = { 0.2, 1 },
      Sections = 20,
      Ghosts = 6,
      Tears = { Count = 3, Texture = "Glow", Height = { 2, 10 }, Alpha = 0.8, BlendMode = "ADD" },
      Blocks = { Count = 2, Texture = "Glow", Size = { 20, 60 }, Colors = { "Gold", "Lavender" }, Alpha = 0.5, BlendMode = "ADD" },
      Noise = { Texture = "Glow", Color = "White", Alpha = 0.3, BlendMode = "ADD" },
      Corrupt = { Glyphs = "#@", Chance = 0.4 },
      Beam = { Color = "White", Alpha = 1, Height = 2, BlendMode = "ADD" },
    }

    local function glitchy()
      apply({
        Fonts = { GhostA = { Size = 26, Color = "Gold" }, GhostB = { Size = 26, Color = "Lavender" } },
        Header = { Title = { Font = "Title", Ghosts = { { Font = "GhostA", X = -2, Alpha = 0.5 }, { Font = "GhostB", X = 2, Alpha = 0.5 } } } },
        Panel = { Glitch = GLITCH },
      })
    end

    local function step(dt)
      tween.driver:GetScript("OnUpdate")(tween.driver, dt)
    end

    local function fire(delay)
      for i, t in ipairs(timers) do
        if math.abs(t.delay - delay) < 1e-9 then
          table.remove(timers, i)
          t.fn()
          return true
        end
      end
      return false
    end

    local function shown(list)
      local n = 0
      for _, t in ipairs(list) do
        if t:IsShown() then n = n + 1 end
      end
      return n
    end

    local function ghostX(bag, i)
      return select(4, bag.ghosts[i]:GetPoint(1))
    end

    before_each(function()
      savedRandom = glitch.Random
      glitch.Random = function() return 0.5 end
      -- Frames sized by their anchors report the size the anchors give them, as in the client.
      undoScreen = layout.UseScreen(1920, 1200, 1)
      timers = {}
      override(C_Timer, "After", function(delay, fn) table.insert(timers, { delay = delay, fn = fn }) end)
      glitchy()
    end)

    after_each(function()
      glitch.Random = savedRandom
      undoScreen()
    end)

    it("opens where it rests: a beam across its body opening to its height, then flickering into view", function()
      local bag = nextBag:Create(ctx())
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      assert.are.equal(0, bag.offset, "in place, not sliding in")
      assert.are.equal(0, bag.frame:GetAlpha(), "nothing yet but the beam")
      local layer, beam = bag.glitch.frame, bag.glitch.beam
      assert.is_false(layer:IsShown(), "the line starts from nothing: no dot of it")
      assert.is_true(layer:IsIgnoringParentAlpha(), "seen while the panel is not")
      local w, h = bag.body:GetWidth(), bag.body:GetHeight()
      step(0.04)
      assert.is_true(layer:IsShown())
      assert.is_true(beam:IsShown())
      assert.is_true(beam:GetWidth() > 0 and beam:GetWidth() < w, "a line growing across")
      assert.are.equal(addon:GetModule("NextPixel"):Length(beam, 2), beam:GetHeight())
      step(0.1)
      assert.is_true(beam:GetHeight() > 2 and beam:GetHeight() < h, "opening to its height")
      assert.is_nil(shownAt)
      step(0.1)
      assert.is_false(beam:IsShown(), "warmed up")
      -- 0.04 into its flicker, at 0.9 of its strength: seen at a chance of 1 - 0.7 * 0.9, under the roll of 0.5.
      assert.are.equal(GLITCH.Flicker[1], bag.frame:GetAlpha(), "mostly dark as it starts")
      assert.is_true(shown(bag.glitch.tears) > 0, "tearing")
      step(0.26)
      assert.are.equal(1, bag.frame:GetAlpha(), "mostly lit as it settles (0.25 of its strength)")
      finishTweens()
      assert.is_true(shownAt, "says it has shown once in place")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.is_false(layer:IsShown(), "at rest")
      assert.are.equal(0, bag.offset)
    end)

    it("flickers within its range and jumps sideways on whole pixels while it opens", function()
      glitch.Random = function() return 0.95 end
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      step(0.25)
      assert.are.equal(GLITCH.Flicker[1], bag.frame:GetAlpha(), "dark at 0.95 (above the chance of being seen)")
      local unit = addon:GetModule("NextPixel"):Unit(bag.frame)
      assert.is_true(bag.offset ~= 0, "jumped")
      assert.is_true(math.abs(bag.offset) <= GLITCH.Jitter + unit)
      assert.is_true(math.abs(bag.offset / unit - math.floor(bag.offset / unit + 0.5)) < 1e-6, "on whole pixels")
      finishTweens()
      assert.are.equal(0, bag.offset, "back in place")
    end)

    it("tears, statics, splits its title's colours and corrupts its letters while it glitches, all gone at rest", function()
      glitch.Random = function() return 0.1 end
      local bag = nextBag:Create(ctx())
      bag:SetTitle("Backpack")
      local rest = { ghostX(bag, 1), ghostX(bag, 2) }
      bag:Show(ctx())
      step(0.25)
      -- A moment 0.05 into its 0.4 of glitching: at 0.875 of its strength.
      local strength = 0.875
      assert.are.equal("########", bag.title:GetText(), "every letter swapped at 0.1, under the chance")
      assert.are.equal("########", bag.ghosts[1]:GetText(), "its ghosts with it")
      assert.are_not.equal(rest[1], ghostX(bag, 1), "the ghosts split")
      assert.is_true(bag.glitch.noise:IsShown() and bag.glitch.noise:GetAlpha() > 0)
      assert.are.equal(math.floor(GLITCH.Tears.Count * strength + 0.1), shown(bag.glitch.tears))
      assert.is_true(shown(bag.glitch.blocks) > 0)
      -- Their art repeats where their coordinates run past it (found by the adversarial review: loaded clamped, the
      -- client stretches the art's edge texels over the rest, as Slate's marble did, sonata.md §3).
      for _, t in ipairs({ bag.glitch.noise, bag.glitch.tears[1], bag.glitch.blocks[1] }) do
        assert.are.same({ "REPEAT", "REPEAT" }, { t._wrapH, t._wrapV })
      end
      finishTweens()
      assert.are.equal("Backpack", bag.title:GetText())
      assert.are.equal("Backpack", bag.ghosts[1]:GetText())
      assert.are.same(rest, { ghostX(bag, 1), ghostX(bag, 2) })
      assert.are.equal(0, shown(bag.glitch.tears))
      assert.is_false(bag.glitch.noise:IsShown())
    end)

    -- Drawn after the panel's draw turned the client's sharpening off on its textures (texture-sharpening.md): each new
    -- texture of a glitch is drawn without it too.
    -- The Glitch theme's HUD brackets (reported in game: the bottom two sat outside the bag, below its corners, while the
    -- top two sat inside): a corner piece's Y is down whatever its corner (next-themes.md §12), so a bottom corner's
    -- piece goes in with a Y up. Each the same way in from its corner, on the backpack and the mirrored bank.
    it("sets the Glitch theme's four brackets inside the body, each as far in from its corner", function()
      style:Use(addon:GetModule("SonataNext"):Resolve("Glitch"))
      for _, panel in ipairs({ nextBag:Create(ctx()), nextBank:Create(ctx()) }) do
        local body = layout.Rect(panel.body)
        local seen = 0
        for _, piece in ipairs(panel.ornaments.pieces) do
          if piece.spec and piece.spec.Texture == "Bracket" then
            seen = seen + 1
            local r = layout.Rect(piece.texture)
            local inX = math.min(r.left - body.left, body.right - r.right)
            local inY = math.min(body.top - r.top, r.bottom - body.bottom)
            assert.is_true(inX > 0 and inY > 0, piece.spec.Point .. " inside the body")
            assert.is_true(math.abs(inX - inY) < 1e-6, piece.spec.Point .. " as far in both ways")
          end
        end
        assert.are.equal(4, seen)
      end
      backToDefault()
    end)

    it("draws its CRT's beam without the client's sharpening, before any moment", function()
      local bag = nextBag:Create(ctx())
      assert.is_nil(bag.glitch, "never glitched")
      glitch:Beam(bag, 0.5, 0.5, 1)
      assert.is_false(bag.glitch.beam:IsSnappingToPixelGrid())
      glitch:Rest(bag)
    end)

    it("draws its glitch without the client's sharpening", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      glitch.Random = function() return 0.1 end
      glitch:Roll(bag, 1, false, false)
      for _, t in ipairs({ bag.glitch.noise, bag.glitch.beam, bag.glitch.tears[1], bag.glitch.blocks[1] }) do
        assert.is_false(t:IsSnappingToPixelGrid())
        assert.are.equal(0, t:GetTexelSnappingBias())
      end
      glitch:Rest(bag)
    end)

    -- Found by the adversarial review: a parent hiding (Alt+Z hides UIParent) runs the panel's OnHide, which stops
    -- everything that moves, and nothing started it again when the parent showed.
    it("starts its rain, sparkles and bursts again when a parent that hid it shows it again", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.is_false(bag.rain.running)
      assert.is_nil(bag.sparkles.frame:GetScript("OnUpdate"))
      timers = {}
      bag.frame:GetScript("OnShow")(bag.frame)
      assert.is_true(bag.rain.running, "raining")
      assert.is_not_nil(bag.sparkles.frame:GetScript("OnUpdate"), "sparkling")
      assert.is_not_nil(timers[#timers], "a burst scheduled")
    end)

    it("draws a moment's static in its color when it names no art", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      apply({ Panel = { Glitch = { Open = GLITCH.Open, Step = 0.05, Noise = { Color = "Gold", Alpha = 0.3 } } } })
      glitch:Roll(bag, 1, false, false)
      local noise = bag.glitch.noise
      assert.is_not_nil(noise._colorTexture, "a color, not a cleared texture")
      assert.is_true(noise:IsShown())
      glitch:Rest(bag)
    end)

    it("corrupts letters and shoves sections as much as its moment is strong", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:Draw(ctx(), slots[BACKPACK], function() end)
      bag:SetTitle("Backpack")
      local section = bag.content.order[1]
      glitch.Random = function() return 0.3 end
      glitch:Roll(bag, 0.5, true, false)
      assert.are.equal("Backpack", bag.title:GetText(), "0.3 is past the chance at half strength")
      assert.is_nil(bag.glitch.sections[section.frame], "nor shoved")
      glitch:Roll(bag, 1, true, false)
      assert.are.equal("########", bag.title:GetText(), "under it at full strength")
      assert.is_true(bag.glitch.sections[section.frame]:IsPlaying(), "and shoved")
      glitch:Rest(bag)
    end)

    -- A title with the client's escape sequences (a colour, |cAARRGGBB ... |r; a texture, |T...|t) is shown as it is:
    -- swapping their letters would show the raw codes. Found by the adversarial review.
    it("leaves a title with escape sequences as it is", function()
      glitch.Random = function() return 0.1 end
      assert.are.equal("|cffff0000Red|r", glitch:Corrupt("|cffff0000Red|r", "#", 1))
      assert.are.equal("###", glitch:Corrupt("Red", "#", 1))
    end)

    it("corrupts a title with whole characters, its glyphs read as characters, not bytes", function()
      local picks = { 0.1, 0.9, 0.1, 0.4 }
      local n = 0
      glitch.Random = function()
        n = n + 1
        return picks[(n - 1) % #picks + 1]
      end
      -- Two letters, each swapped (0.1, under the chance): the first for the second glyph (0.9), the second for the
      -- first (0.4).
      assert.are.equal("ｲｱ", glitch:Corrupt("AB", "ｱｲ", 0.5))
    end)

    it("never corrupts a title it may not read: a secret, as a vendor's name in a dungeon", function()
      glitch.Random = function() return 0.1 end
      override(_G, "issecretvalue", function(v) return v == "Merchant" end)
      local bag = nextBag:Create(ctx())
      bag:SetTitle("Merchant")
      bag:Show(ctx())
      step(0.25)
      assert.are.equal("Merchant", bag.title:GetText())
      finishTweens()
    end)

    -- Found by the adversarial review: a vendor's name in an instance is a secret, and its ghosts were given the title's
    -- width read back from the title, a secret too, which SetWidth refuses from addon code: the vendor never opened.
    it("glitches in and out with a secret title, its ghosts as wide as the title was cut, never measuring it", function()
      override(_G, "issecretvalue", IsMockSecret)
      local bag = nextBag:Create(ctx())
      bag.fitsTitle = true
      bag:SetTitle(MockSecret("Mira the Smith"))
      bag:Show(ctx())
      finishTweens()
      -- What it was given (its width reads back secret while it shows the secret, as the title's does).
      assert.are.equal(bag.titleCut, bag.ghosts[1]._width)
      assert.is_false(bag.ghosts[1]:CanWordWrap(), "on one line, as the title")
      assert.is_true(IsMockSecret(bag.ghosts[1]:GetText()), "the ghosts show the name, uncorrupted")
      bag:Hide(ctx())
      finishTweens()
      assert.is_false(bag.frame:IsShown())
    end)

    it("shoves its sections sideways while it opens, and puts them back", function()
      glitch.Random = function() return 0.1 end
      local bag = nextBag:Create(ctx())
      bag:Draw(ctx(), slots[BACKPACK], function() end)
      bag:Show(ctx())
      step(0.25)
      local section = bag.content.order[1]
      local group = bag.glitch.sections[section.frame]
      assert.is_not_nil(group)
      assert.is_true(group:IsPlaying(), "shoved")
      local jump = group.jump._offset
      assert.are.equal(addon:GetModule("NextPixel"):Snap(section.frame, -0.8 * GLITCH.Sections * 0.875), jump.x)
      finishTweens()
      assert.is_false(group:IsPlaying(), "back in its place")
    end)

    it("closes where it is: flickering out, then a CRT turning off to a point, then hidden", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:Hide(ctx())
      assert.is_true(bag:IsClosing())
      assert.are.equal(0, bag.offset, "not sliding out")
      step(0.1)
      assert.is_true(shown(bag.glitch.tears) > 0)
      step(0.12)
      local beam = bag.glitch.beam
      local w, h = bag.body:GetWidth(), bag.body:GetHeight()
      assert.are.equal(0, bag.frame:GetAlpha(), "off")
      assert.is_true(beam:IsShown())
      assert.is_true(beam:GetHeight() < h and beam:GetWidth() == w, "squashing to a line")
      step(0.12)
      assert.is_true(beam:GetWidth() < w, "the line shrinking to a point")
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.is_false(bag:IsClosing())
      assert.are.equal(1, bag.frame:GetAlpha(), "ready to open again")
      assert.is_false(bag.glitch.frame:IsShown())
    end)

    -- Found by the adversarial review: a glitch replacing another (opened again while it glitches out, or closed while
    -- it glitches in) lost its place to the one it replaced, and came to rest where its last moment had jumped it.
    it("comes to rest in its place when opened again while it glitches out", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      glitch.Random = function() return 0.95 end
      bag:Hide(ctx())
      step(0.1)
      bag:Show(ctx())
      step(0.21)
      step(0.35)
      step(0.1)
      finishTweens()
      assert.are.equal(0, bag.offset, "at its edge")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.is_true(bag.frame:IsShown())
    end)

    it("gives its ghosts the title's width again once the title is no longer cut short", function()
      db.size = "small"
      local bag = nextBag:Create(ctx())
      bag:SetTitle("Backpack")
      assert.is_not_nil(bag.titleCut, "a small panel's title is cut short")
      assert.are.equal(bag.titleCut, bag.ghosts[1]._width)
      addon:GetModule("NextPanel"):SetSize(ctx(), "full")
      finishTweens()
      assert.is_false(bag:IsSmall())
      assert.is_nil(bag.titleCut)
      assert.are.equal(0, bag.ghosts[1]._width, "as long as it is")
      assert.is_true(bag.ghosts[1]:CanWordWrap())
    end)

    it("is put back in the place it was glitching in to when it is hidden mid-glitch", function()
      local bag = nextBag:Create(ctx())
      bag:SetDocked(false)
      bag:moveIn(bag:HiddenOffset(), -300, 0.5, "linear", 0)
      step(0.25)
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.are.equal(-300, bag.offset)
    end)

    it("stays where the glitch that replaced its closing put it, not where the closing began", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:PlaceAt(-40)
      bag:Hide(ctx())
      step(0.1)
      bag:Show(ctx())
      assert.are.equal(0, bag.offset, "where it opens, at once")
    end)

    it("ends in its hidden place when closed while it glitches in", function()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      glitch.Random = function() return 0.95 end
      step(0.25)
      bag:Hide(ctx())
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.are.equal(bag:HiddenOffset(), bag.offset)
    end)

    it("cleans up a glitch cut short: hidden at once mid-open", function()
      glitch.Random = function() return 0.1 end
      local bag = nextBag:Create(ctx())
      bag:SetTitle("Backpack")
      bag:Draw(ctx(), slots[BACKPACK], function() end)
      local rest = { ghostX(bag, 1), ghostX(bag, 2) }
      bag:Show(ctx())
      step(0.25)
      local group = bag.glitch.sections[bag.content.order[1].frame]
      assert.is_true(group:IsPlaying(), "shoved")
      assert.are_not.same(rest, { ghostX(bag, 1), ghostX(bag, 2) }, "split")
      bag.frame:Hide()
      bag.frame:GetScript("OnHide")(bag.frame)
      assert.is_false(group:IsPlaying(), "its sections back")
      assert.are.same(rest, { ghostX(bag, 1), ghostX(bag, 2) }, "its ghosts back")
      assert.are.equal("Backpack", bag.title:GetText())
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.is_false(bag.glitch.frame:IsShown())
      assert.are.equal(0, bag.offset)
    end)

    it("glitches now and then while open: tears and a jump, never in combat, never moving what is under the pointer", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      -- Its first burst Every * (0.4 + 1.2 * 0.5) seconds after it has shown.
      local wait = GLITCH.Bursts.Every
      glitch.Random = function() return 0.9 end
      assert.is_true(fire(wait))
      step(0.1)
      assert.is_true(shown(bag.glitch.tears) > 0, "tearing")
      assert.is_true(bag.offset ~= 0, "a jump")
      finishTweens()
      assert.are.equal(0, bag.offset)
      assert.are.equal(0, shown(bag.glitch.tears))
      -- The next is scheduled; under the pointer, nothing that takes a click moves.
      local next = timers[#timers]
      assert.is_not_nil(next)
      override(bag.frame, "IsMouseOver", function() return true end)
      table.remove(timers)
      next.fn()
      step(0.1)
      assert.is_true(shown(bag.glitch.tears) > 0)
      assert.are.equal(0, bag.offset, "still under the pointer")
      finishTweens()
      -- In combat, it waits for the next.
      override(_G, "InCombatLockdown", function() return true end)
      next = table.remove(timers)
      next.fn()
      assert.is_false(tween:IsPlaying(bag.glitch), "none in combat")
      assert.is_not_nil(timers[#timers], "the next scheduled")
    end)

    -- Found by the adversarial review: a burst moved a small panel through setOffset, which fades a small panel by its
    -- distance and ends a size glide or switch; and it put back a panel something else had placed meanwhile.
    local function burstNow(bag)
      local last = table.remove(timers)
      assert.is_not_nil(last, "a burst scheduled")
      last.fn()
      assert.is_true(tween:IsPlaying(bag.glitch), "bursting")
    end

    it("never fades a small panel as it bursts", function()
      db.size = "small"
      local bag = opened(function(c) return nextBag:Create(c) end)
      assert.is_true(bag:IsSmall())
      glitch.Random = function() return 0.95 end
      burstNow(bag)
      step(0.05)
      step(0.05)
      assert.are.equal(1, bag.frame:GetAlpha())
      finishTweens()
      assert.are.equal(1, bag.frame:GetAlpha())
    end)

    it("waits for a size glide, and stops for one that starts while it bursts, leaving it gliding", function()
      db.size = "small"
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag.sizeGliding = true
      local last = table.remove(timers)
      last.fn()
      assert.is_false(tween:IsPlaying(bag.glitch), "not while it glides")
      bag.sizeGliding = false
      burstNow(bag)
      for _, flag in ipairs({ "sizeGliding", "moving", "morph" }) do
        bag[flag] = true
        step(0.05)
        assert.is_false(tween:IsPlaying(bag.glitch), "stopped for " .. flag)
        assert.is_true(bag[flag] and true, flag .. " left alone")
        assert.is_false(bag.glitch.frame:IsShown())
        bag[flag] = nil
        if flag == "sizeGliding" then bag.sizeGliding = false end
        timers = {}
        bag:ApplyStyle(ctx())
        burstNow(bag)
      end
    end)

    it("stops for a panel something else placed while it bursts, and leaves it there", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      glitch.Random = function() return 0.95 end
      burstNow(bag)
      step(0.05)
      bag:PlaceAt(-40)
      step(0.05)
      finishTweens()
      assert.are.equal(-40, bag.offset)
      assert.is_false(bag.glitch.frame:IsShown())
    end)

    it("ends a glitch at rest after its theme changed under it, ghosts and all", function()
      local bag = nextBag:Create(ctx())
      bag:SetTitle("Backpack")
      bag:Show(ctx())
      step(0.25)
      style:Use(addon:GetModule("SonataNext"):Resolve("Default"))
      bag:FlyTo(0)
      finishTweens()
      assert.is_false(bag.glitch.frame:IsShown())
      backToDefault()
    end)

    it("stops glitching when it closes", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      local pending = timers[#timers]
      bag:Hide(ctx())
      finishTweens()
      pending.fn()
      assert.is_false(tween:IsPlaying(bag.glitch), "a burst scheduled before it closed does nothing")
    end)

    -- A glitch under way when its theme goes (another theme applied, Appearance > Animation > Glitch Effects off):
    -- found by reading the burst's code, every frame of it would have read a glitch the theme no longer has.
    it("finishes opening without a glitch when its theme goes mid-glitch, shown and at rest", function()
      local bag = nextBag:Create(ctx())
      bag:SetTitle("Backpack")
      local shownAt
      bag:Show(ctx(), nil, function() shownAt = true end)
      step(0.1)
      backToDefault()
      bag:ApplyStyle(ctx())
      step(0.01)
      assert.are.equal(1, bag.frame:GetAlpha(), "shown plainly at once")
      finishTweens()
      assert.is_true(shownAt, "it says it has shown")
      assert.are.equal(1, bag.frame:GetAlpha())
      assert.are.equal(0, bag.offset)
      assert.is_false(bag.glitch.frame:IsShown())
      assert.are.equal("Backpack", bag.title:GetText())
    end)

    it("ends a burst under way when its theme goes, and bursts no more", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:SetTitle("Backpack")
      glitch.Random = function() return 0.1 end
      assert.is_true(fire(GLITCH.Bursts.Every * (0.4 + 1.2 * 0.5)))
      step(0.05)
      assert.is_true(bag.glitch.frame:IsShown(), "glitching")
      backToDefault()
      bag:ApplyStyle(ctx())
      step(0.05)
      assert.is_false(bag.glitch.frame:IsShown(), "at rest at once")
      assert.are.equal(0, shown(bag.glitch.tears))
      finishTweens()
      assert.is_false(bag.glitch.frame:IsShown())
      assert.are.equal("Backpack", bag.title:GetText(), "its letters back")
      assert.are.equal(0, bag.offset)
      for _, t in ipairs(timers) do
        t.fn()
      end
      assert.is_false(tween:IsPlaying(bag.glitch), "no burst once its theme has none")
    end)

    it("closes without a glitch when its theme goes mid-glitch, hidden at the end", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      bag:Hide(ctx())
      step(0.1)
      backToDefault()
      bag:ApplyStyle(ctx())
      finishTweens()
      assert.is_false(bag.frame:IsShown())
      assert.is_false(bag.glitch.frame:IsShown())
    end)

    it("bursts again once its theme glitches again while it shows", function()
      backToDefault()
      local bag = opened(function(c) return nextBag:Create(c) end)
      timers = {}
      glitchy()
      bag:ApplyStyle(ctx())
      -- The burst scheduled last (an earlier one is dropped by the one after it).
      local last = table.remove(timers)
      assert.are.equal(GLITCH.Bursts.Every * (0.4 + 1.2 * 0.5), last.delay, "a burst scheduled")
      last.fn()
      step(0.05)
      assert.is_true(tween:IsPlaying(bag.glitch))
    end)

    it("draws its title's colour ghosts at rest: in their roles, beside the title, with its text", function()
      local bag = nextBag:Create(ctx())
      bag:SetTitle("Backpack")
      assert.are.equal(2, #bag.ghosts)
      local font = style:Font("GhostA")
      assert.are.equal(font, bag.ghosts[1]:GetFontObject())
      assert.are.equal("Backpack", bag.ghosts[1]:GetText())
      assert.are.equal(0.5, bag.ghosts[1]:GetAlpha())
      local tx = select(4, bag.title:GetPoint(1))
      local pixel = addon:GetModule("NextPixel")
      assert.is_true(math.abs((ghostX(bag, 1) - tx) - pixel:Snap(bag.body, -2)) < 1e-6, "2 left")
      assert.is_true(math.abs((ghostX(bag, 2) - tx) - pixel:Snap(bag.body, 2)) < 1e-6, "2 right")
      backToDefault()
      assert.are.equal(0, #bag.ghosts)
      assert.is_false(bag.ghostPool[1]:IsShown(), "a theme without ghosts hides them")
    end)

    it("waits out a chained bag's delay unseen, then glitches in", function()
      local bag = nextBag:Create(ctx())
      bag:SetDocked(false)
      bag:moveIn(bag:HiddenOffset(), 0, 0.5, "linear", 0.3)
      assert.are.equal(0, bag.frame:GetAlpha())
      -- Nothing of the beam either (found by the adversarial review: a dot of it showed through the delay).
      assert.is_false(bag.glitch.frame:IsShown(), "no beam yet")
      step(0.2)
      assert.are.equal(0, bag.frame:GetAlpha(), "still waiting")
      assert.is_false(bag.glitch.frame:IsShown(), "no beam yet")
      assert.are.equal(0, bag.offset, "in place already")
      finishTweens()
      assert.are.equal(1, bag.frame:GetAlpha())
    end)

    it("slides as before without Panel.Glitch", function()
      backToDefault()
      local bag = nextBag:Create(ctx())
      bag:Show(ctx())
      assert.are.equal(bag:HiddenOffset(), bag.offset)
    end)
  end)

  describe("animations", function()
    it("opens in its time and ease", function()
      local bag = nextBag:Create(ctx())
      apply({ Motion = { Time = { Open = 1 }, Ease = { Open = "linear" } } })
      bag:Show(ctx())
      local from = bag:HiddenOffset()
      tween.driver:GetScript("OnUpdate")(tween.driver, 0.5)
      assert.is_true(math.abs(bag.offset - from / 2) < 1e-6, "halfway, linearly: " .. bag.offset)
      assert.are.equal(4, style.OVERREACH, "no overshoot to cover")
    end)

    it("closes in its time and ease", function()
      local bag = opened(function(c) return nextBag:Create(c) end)
      apply({ Motion = { Time = { Close = 1 }, Ease = { Close = "linear" } } })
      bag:Hide(ctx())
      tween.driver:GetScript("OnUpdate")(tween.driver, 0.25)
      assert.is_true(math.abs(bag.offset - bag:HiddenOffset() / 4) < 1e-6)
    end)
  end)
end)
