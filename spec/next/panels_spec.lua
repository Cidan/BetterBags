-- panels_spec.lua -- NextPanels (next/panels.lua): BetterBags Next's open panels, the backpack and its companions (the
-- bank, the vendor, the guild bank), apart on opposite edges of the screen or chained together on one, placed again as
-- the screen, the scales and the clamp change. Small bags never chain (asked: "remove the ability to chain windows
-- entirely"). Full size bags chain again by a click on a title (#1417; asked: "let's bring back the docked window click to
-- slide over mechanism, but don't add the whole docking mechanism back -- just for docked windows, the mechanism to click
-- and slide them over to the other side of the screen, as is"): an anchor bag on the left or the right; clicking a bag's
-- name flies it to the other; clicking a chained bag's name puts it back; clicking the anchor's name moves both to the
-- other side; kept across sessions; vendors, banks and the backpack alike. Each bag keeps its orientation, and the backpack
-- alone opens at its own edge, joining its companion when it opens.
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
local modules = { { "NextStyle", "next/style.lua" }, { "NextTween", "next/tween.lua" },
  { "NextFrameArt", "next/frameart.lua" }, { "NextFill", "next/fill.lua" }, { "NextControls", "next/controls/base.lua" }, { "NextScrollBar", "next/controls/scrollbar.lua" },
  { "NextSparkles", "next/sparkles.lua" }, { "NextLift", "next/lift.lua" }, { "NextTabs", "next/tabs.lua" }, { "NextContent", "next/content.lua" },
  { "NextDockCard", "next/dockcard.lua" }, { "NextDock", "next/dock.lua" }, { "NextDrag", "next/drag.lua" }, { "NextPanels", "next/panels.lua" }, { "NextUIPanels", "next/uipanels.lua" }, { "NextOrnaments", "next/ornaments.lua" }, { "NextMenuButton", "next/menubutton.lua" }, { "NextGlitch", "next/glitch.lua" }, { "NextRain", "next/rain.lua" }, { "NextShatter", "next/shatter.lua" }, { "NextSnow", "next/snow.lua" }, { "NextThreads", "next/threads.lua" }, { "NextSmoke", "next/smoke.lua" }, { "NextBats", "next/bats.lua" }, { "NextBeam", "next/beam.lua" }, { "NextStopMotion", "next/stopmotion.lua" }, { "NextPaper", "next/paper.lua" }, { "NextGlass", "next/glass.lua" }, { "NextSheen", "next/sheen.lua" }, { "NextPanel", "next/panel.lua" },
  { "Currencies", "data/currencies.lua" }, { "NextCurrencyEntry", "next/currencyentry.lua" },
  { "NextCurrencyDrag", "next/currencydrag.lua" },
  { "NextScreenCard", "next/screencard.lua" }, { "NextCurrencyTracker", "next/currencytracker.lua" }, { "NextCurrencyStrip", "next/currencystrip.lua" }, { "Async", "core/async.lua" }, { "FoodDrink", "data/fooddrink.lua" }, { "NextFoodDrinkBar", "next/fooddrinkbar.lua" }, { "NextBag", "next/bag.lua" }, { "NextBank", "next/bank.lua" } }
for _, m in ipairs(modules) do
  ResetModuleStub(m[1], m[2])
  LoadBetterBagsModule(m[2])
end

local nextBag = addon:GetModule("NextBag")
local nextBank = addon:GetModule("NextBank")
local panels = addon:GetModule("NextPanels")
local style = addon:GetModule("NextStyle")
local tween = addon:GetModule("NextTween")
local render = addon:GetModule("Render")
local motion = addon:GetModule("Motion")
local context = addon:GetModule("Context")

local CHAR, ACCOUNT = 1, 2
local SECTION_GRID = 2
local SCREEN = 1920

describe("NextPanels", function()
  local buttons, sent, db, backpackGroups, bankGroups, slots, layout, backpack, bank, interactionBags
  local eventHandlers = {}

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

  local function tab(names, items)
    local categories = {}
    for _, n in ipairs(names) do table.insert(categories, { name = n }) end
    return { categories = categories, items = items }
  end

  local function ctx() return context:New("spec") end

  -- step runs the tweens and the panels' own frame drivers seconds along, in 1/60 s frames.
  local function step(seconds)
    local frames = math.max(1, math.floor(seconds * 60 + 0.5))
    for _ = 1, frames do
      local update = tween.driver and tween.driver:GetScript("OnUpdate")
      if update then update(tween.driver, 1 / 60) end
      for _, panel in ipairs({ backpack, bank }) do
        local driver = panel.cloud.driver
        local drive = driver:GetScript("OnUpdate")
        if panel.frame:IsShown() and drive then drive(driver, 1 / 60) end
      end
    end
  end

  local function settle() step(3) end

  local function offset(panel)
    local _, _, _, x = panel.frame:GetPoint(1)
    return x
  end

  local function open(panel, onShown)
    panel:Show(ctx(), nil, onShown)
    panel:Draw(ctx(), slots[panel.kind], function() end)
  end

  local function close(panel)
    panel:Hide(ctx())
  end

  local function escape(panel)
    panel.frame:Hide()
    panel.frame:GetScript("OnHide")(panel.frame)
  end

  local function click(panel)
    panel.titleButton:GetScript("OnClick")(panel.titleButton, "LeftButton")
  end

  local function tip(panel)
    GameTooltip.lines = {}
    panel.titleButton:GetScript("OnEnter")(panel.titleButton)
    local texts = {}
    for _, line in ipairs(GameTooltip.lines) do table.insert(texts, line.text) end
    panel.titleButton:GetScript("OnLeave")(panel.titleButton)
    return GameTooltip._header, texts
  end

  -- The gap between the two bodies: both tab rails hang into it (each up to its widest tab, plus
  -- the hover slide), with a margin between them, and never less than the two feathers.
  local function gap()
    local tabs = backpack.tabs:Width() + bank.tabs:Width() + 2 * style.TAB_HOVER + style.Chain.TabMargin
    return math.max(2 * style.FEATHER, tabs)
  end

  -- How far the chained bag sits from its own edge: the screen less both bodies and the gap.
  local function distance()
    return SCREEN - 2 * (style.WIDTH - style.FEATHER) - gap()
  end

  -- Whether any of a panel's frame is on the screen.
  local function onScreen(panel)
    local left = panel.side == "LEFT" and offset(panel) or (SCREEN + offset(panel) - style.WIDTH)
    return left + style.WIDTH > 0 and left < SCREEN
  end

  -- Where each body's inner edge is on screen.
  local function bankBodyEdge() return offset(bank) + style.WIDTH - style.FEATHER end
  local function backpackBodyEdge() return SCREEN + offset(backpack) - style.WIDTH + style.FEATHER end

  before_each(function()
    UseNextCurrencies(stubs.database, override)
    UseNextFoodDrink(stubs.database, override)
    render:Init()
    tween:Init()
    motion:Init()
    panels:Init()
    eventHandlers = {}
    buttons, sent = {}, {}
    layout = "apart"
    db = { view = { [BACKPACK] = SECTION_GRID, [BANK] = SECTION_GRID }, active = { [BACKPACK] = 1, [BANK] = 10 } }
    backpackGroups = { [1] = { id = 1, name = "Backpack" } }
    bankGroups = {
      [10] = { id = 10, name = "Bank", bankType = CHAR, isDefault = true },
      [11] = { id = 11, name = "Warbank", bankType = ACCOUNT, isDefault = true },
    }
    slots = {
      [BACKPACK] = { sortedItems = {}, tabs = { [1] = tab({ "Armor" }, { item("0_1", "Armor") }) } },
      [BANK] = { sortedItems = {}, tabs = { [10] = tab({ "Cloth" }, { item("6_1", "Cloth") }),
        [11] = tab({ "Ore" }, { item("12_1", "Ore") }) } },
    }

    override(addon, "isRetail", true)
    override(addon, "isForever", false)
    override(addon, "hasWarbank", true)
    override(addon, "atBank", true)
    override(const, "BANK_TAB", { BANK = -2, ACCOUNT_BANK_1 = 12 })
    override(const, "BAG_VIEW", { SECTION_GRID = SECTION_GRID, SECTION_ALL_BAGS = 4 })
    override(const, "ACCOUNT_BANK_BAGS", { [12] = 12 })
    override(Enum.BagIndex, "Characterbanktab", -2)
    override(Enum.BagIndex, "CharacterBankTab_1", 6)
    override(Enum.BagIndex, "AccountBankTab_1", 12)
    UIParent:_SetRect(0, 0, SCREEN, 1200)

    override(stubs.L, "G", function(_, key) return key end)
    override(stubs.itemFrame, "GetButton", function(_, _, slotkey)
      buttons[slotkey] = buttons[slotkey] or fakeButton(slotkey)
      return buttons[slotkey]
    end)
    override(stubs.items, "GetAllSlotInfo", function() return slots end)
    override(stubs.items, "ExpireRecentItems", function() return false end)
    override(stubs.items, "ClearBankCache", function() end)
    override(stubs.database, "GetGroupsEnabled", function() return true end)
    override(stubs.database, "GetActiveGroup", function(_, kind) return db.active[kind] end)
    override(stubs.database, "SetActiveGroup", function(_, kind, id) db.active[kind] = id end)
    override(stubs.database, "GetInBagSearch", function() return true end)
    override(stubs.database, "GetShowBankTabs", function() return false end)
    override(stubs.database, "GetBagView", function(_, kind) return db.view[kind] end)
    override(stubs.database, "GetCustomSectionSort", function() return {} end)
    -- No tab order saved (docs/next-batch-2.md §5).
    override(stubs.database, "GetNextTabOrder", function() return {} end)
    override(stubs.database, "GetNextSize", function() return "full" end)
    -- Each bag's Icon Scale (its page's Size tab), at 100%.
    override(stubs.database, "GetNextIconScale", function() return 100 end)
    -- Its anchor (docs/next-bag-anchor.md): free; a full-size bag shows none.
    override(stubs.database, "GetNextAnchorState", function() return "free" end)
    -- Its Sort Button setting (#1342): on.
    override(stubs.database, "GetNextSortButton", function() return true end)
    override(stubs.database, "GetNextSectionColumns", function() return 1 end)
    override(stubs.database, "GetNextSectionFill", function() return "across" end)
    override(stubs.database, "GetNextSectionSpan", function() return false end)
    override(stubs.database, "GetNextSectionCompact", function() return false end)
    override(stubs.database, "GetNextSectionGap", function() return false end)
    override(stubs.database, "GetNextSectionWideRows", function() return 2 end)
    override(stubs.database, "GetNextChain", function() return layout end)
    override(stubs.database, "SetNextChain", function(_, value) layout = value end)
    -- What the backpack does at each interaction (interaction-bags.md): opened and closed, until a spec says.
    interactionBags = { Banker = "openClose", AccountBanker = "openClose", Merchant = "openClose",
      GuildBanker = "openClose" }
    override(stubs.database, "GetInteractionBags", function(_, name)
      assert.is_not_nil(interactionBags[name], "asked about " .. tostring(name))
      return interactionBags[name]
    end)
    override(stubs.groups, "GetAllGroups", function(_, kind) return kind == BANK and bankGroups or backpackGroups end)
    override(stubs.groups, "GetGroup", function(_, kind, id) return (kind == BANK and bankGroups or backpackGroups)[id] end)
    override(stubs.groups, "IsDefaultGroup", function() return true end)
    UseHiddenGroups(stubs.groups, override)
    override(stubs.groups, "GetDefaultBankGroup", function() return bankGroups[10] end)
    override(stubs.events, "SendMessage", function(_, _, name, opts) table.insert(sent, { name, opts }) end)
    override(stubs.events, "RegisterMessage", function() end)
    -- Every handler of an event, as Events keeps them: the Food & Drink bar on the screen listens to the screen too.
    override(stubs.events, "RegisterEvent", function(_, name, fn)
      eventHandlers[name] = eventHandlers[name] or {}
      table.insert(eventHandlers[name], fn)
    end)
    override(stubs.events, "BucketEvent", function() end)
    override(stubs.searchBox, "CreateBox", function(_, kind, parent)
      local box = { kind = kind, frame = CreateFrame("Frame", nil, parent) }
      -- As searchBox:CreateBox makes it (frames/search.lua): a BagSearchBoxTemplate edit box.
      box.textBox = CreateFrame("EditBox", nil, box.frame, "BagSearchBoxTemplate")
      box.helpText = box.textBox.Instructions
      return box
    end)
    override(stubs.sonata, "UnregisterElement", function() end)
    override(stubs.money, "Create", function()
      return { frame = CreateFrame("Frame"), Update = function() end }
    end)
    override(stubs.cursorPlacement, "PlaceCursorItem", function() return "placed" end)
    override(stubs.backpackBehavior, "Create", function() return {} end)
    override(stubs.bankBehavior, "SuppressBlizzardBankPanel", function() end)
    override(stubs.bankBehavior, "proto", { UpdatePurchaseBankButton = function() end })
    override(stubs.bankSlots, "GetBagSocketIndex", function() return nil end)
    override(C_Bank, "FetchPurchasedBankTabData", function(bankType)
      if bankType == CHAR then return { { ID = 6, name = "Base", icon = 1 } } end
      return { { ID = 12, name = "Shared", icon = 2 } }
    end)
    override(C_Bank, "FetchNextPurchasableBankTabData", function() return nil end)
    override(addon, "SetBlizzardBankType", function() end)
    override(addon, "TriggerItemContextChanged", function() end)
    override(addon, "ForceHideBlizzardBags", function() end)
    override(_G, "PlaySound", function() end)
    override(_G, "InCombatLockdown", function() return false end)
    UIErrorsFrame._messages = {}

    backpack = nextBag:Create(ctx())
    bank = nextBank:Create(ctx())
  end)

  after_each(function()
    restore()
  end)

  teardown(function()
    for i = #modules, 1, -1 do ResetModuleStub(modules[i][1]) end
    for i = #createdStubs, 1, -1 do ResetModuleStub(createdStubs[i]) end
  end)

  describe("the panels", function()
    it("lists the backpack first, then its companions, each by its role", function()
      assert.are.equal("backpack", backpack.role)
      assert.are.equal("companion", bank.role)
      assert.are.same({ backpack, bank }, panels:Panels())
    end)

    it("names the open companion, and none while it is closed or closing", function()
      assert.is_nil(panels:Companion())
      open(bank)
      assert.are.equal(bank, panels:Companion())
      close(bank)
      assert.is_nil(panels:Companion(), "closing")
      settle()
      assert.is_nil(panels:Companion())
    end)

    it("keeps each bag at its own edge of the screen with both open while apart", function()
      open(bank)
      open(backpack)
      settle()
      assert.are.equal(0, offset(bank))
      assert.are.equal(0, offset(backpack))
      assert.is_true(bank.docked and backpack.docked)
    end)

    it("leaves room between the bodies for both tab rails, never less than the two feathers", function()
      local width = bank.tabs.Width
      bank.tabs.Width = function() return 10 end
      assert.are.equal(2 * style.FEATHER, panels:Gap(bank, backpack), "narrow tabs")
      bank.tabs.Width = width
      bankGroups[10].name = string.rep("W", 20)
      bank:RefreshTabs()
      local wide = bank.tabs:Width() + backpack.tabs:Width() + 2 * style.TAB_HOVER + style.Chain.TabMargin
      assert.is_true(wide > 2 * style.FEATHER)
      assert.are.equal(wide, panels:Gap(bank, backpack))
      assert.are.equal(panels:Gap(bank, backpack), panels:Gap(backpack, bank))
    end)
  end)

  describe("clicking a bag's name", function()
    before_each(function()
      open(bank)
      open(backpack)
      settle()
    end)

    -- "if we link from left to right, it flies right, and vice versa"
    it("flies the right bag left to the left bag, which becomes the anchor, and keeps the choice", function()
      click(backpack)
      assert.are.equal("left", layout)
      step(style.Time.Fly / 2)
      local mid = offset(backpack)
      assert.is_true(mid < 0 and mid > -distance(), "on its way left")
      settle()
      assert.are.equal(-distance(), offset(backpack))
      assert.are.equal(0, offset(bank), "the anchor stays")
      assert.are.equal(gap(), backpackBodyEdge() - bankBodyEdge())
    end)

    it("flies the left bag right to the right bag, which becomes the anchor", function()
      click(bank)
      assert.are.equal("right", layout)
      settle()
      assert.are.equal(distance(), offset(bank))
      assert.are.equal(0, offset(backpack))
      assert.are.equal(gap(), backpackBodyEdge() - bankBodyEdge())
    end)

    -- Asked: the flight "feels too slow and... linear almost": quick, slow off the mark and into
    -- place, fast in the middle (in-out cubic).
    it("flies quickly, slow off the mark and into place, fast in the middle", function()
      assert.is_true(style.Time.Fly <= 0.45, "quick: " .. style.Time.Fly)
      click(backpack)
      local progress = {}
      for _ = 1, 3 do
        step(style.Time.Fly * 0.25)
        table.insert(progress, -offset(backpack) / distance())
      end
      local cubic = tween.Ease.inOutCubic
      for i, share in ipairs({ 0.25, 0.5, 0.75 }) do
        assert.is_true(math.abs(progress[i] - cubic(share)) < 0.06, share .. ": " .. progress[i])
      end
      step(style.Time.Fly * 0.25 + 2 / 60)
      assert.are.equal(-distance(), offset(backpack), "there on time")
    end)

    -- "if a bag is chained, clicking on it's name puts it back"
    it("puts a chained bag back on its own edge", function()
      click(backpack)
      settle()
      click(backpack)
      assert.are.equal("apart", layout)
      settle()
      assert.are.equal(0, offset(backpack))
      click(bank)
      settle()
      click(bank)
      assert.are.equal("apart", layout)
      settle()
      assert.are.equal(0, offset(bank))
    end)

    -- "if a bag is chained, clicking on the anchor's name, moves both bags to the other side"
    it("moves both bags across together when the anchor's name is clicked, the other bag now at the edge", function()
      click(backpack)
      settle()
      click(bank)
      assert.are.equal("right", layout)
      local spans = {}
      for _ = 1, 20 do
        step(style.Time.Fly / 20)
        table.insert(spans, backpackBodyEdge() - bankBodyEdge())
      end
      for _, span in ipairs(spans) do
        assert.is_true(math.abs(span - gap()) < 1e-6, "together all the way: " .. span)
      end
      settle()
      assert.are.equal(distance(), offset(bank))
      assert.are.equal(0, offset(backpack))
      click(backpack)
      assert.are.equal("left", layout)
      settle()
      assert.are.equal(0, offset(bank))
      assert.are.equal(-distance(), offset(backpack))
    end)

    it("does nothing while its bag is alone, and says why", function()
      escape(bank)
      settle()
      assert.are.equal("alone", panels:Click(ctx(), backpack))
      assert.are.equal("apart", layout)
      assert.are.equal(0, offset(backpack))
    end)

    -- Found by the bug review: a click on the title of a panel sliding out saved a layout, and the next open came up chained.
    it("changes nothing on a click on the title of a bag sliding out", function()
      close(backpack)
      step(1 / 60)
      assert.are.equal("closed", panels:Click(ctx(), backpack))
      settle()
      assert.are.equal("apart", layout)
      assert.are.equal(0, #UIErrorsFrame._messages)
    end)

    it("refuses when the screen is too narrow for both bags side by side", function()
      UIParent:_SetRect(0, 0, 2 * (style.WIDTH - style.FEATHER) + gap() - 1, 1200)
      assert.are.equal("no room", panels:Click(ctx(), backpack))
      assert.are.equal("apart", layout)
      assert.are.equal(1, #UIErrorsFrame._messages)
    end)

    it("keeps the chained bag beside its anchor when the gap changes (a tab renamed)", function()
      click(backpack)
      settle()
      bankGroups[10].name = string.rep("W", 20)
      bank:RefreshTabs()
      settle()
      assert.are.equal(-distance(), offset(backpack))
      assert.are.equal(gap(), backpackBodyEdge() - bankBodyEdge())
    end)

    -- UI_SCALE_CHANGED and DISPLAY_SIZE_CHANGED change the screen's width under the bags.
    it("places the bags at once for the new screen when its size or the UI scale changes", function()
      click(backpack)
      settle()
      for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        assert.is_true(#(eventHandlers[event] or {}) > 0, event)
      end
      UIParent:_SetRect(0, 0, 2400, 1200)
      for _, fn in ipairs(eventHandlers["UI_SCALE_CHANGED"]) do
        fn(ctx())
      end
      assert.are.equal(-(2400 - 2 * (style.WIDTH - style.FEATHER) - gap()), offset(backpack), "at once")
      assert.is_false(tween:IsPlaying(backpack))
    end)

    it("goes apart while the screen is too narrow, keeping the choice", function()
      click(backpack)
      settle()
      UIParent:_SetRect(0, 0, 1000, 1200)
      panels:Update(ctx())
      settle()
      assert.are.equal(0, offset(backpack))
      assert.are.equal("left", layout)
    end)
  end)

  describe("opening and closing", function()
    -- At a bank or a vendor the companion opens a frame before the backpack (addon.OpenInteractionWindow): it slides in
    -- from its own edge at once, never held out of sight for the backpack.
    it("slides a companion in from its own edge at once, before the backpack opens", function()
      open(bank)
      step(1 / 60)
      local first = offset(bank)
      assert.is_true(first > bank:HiddenOffset() and first < 0, "coming in from its own edge: " .. first)
      step(1 / 60)
      assert.is_true(offset(bank) > first, "moving in")
      open(backpack)
      settle()
      assert.are.equal(0, offset(bank))
      assert.are.equal(0, offset(backpack))
    end)

    it("says a companion has finished showing once it has slid into place", function()
      local shown = 0
      open(bank, function() shown = shown + 1 end)
      step(style.Time.Open / 2)
      assert.are.equal(0, shown, "still sliding in")
      settle()
      assert.are.equal(1, shown)
    end)

    it("slides each bag out through its own edge as it closes", function()
      open(bank)
      open(backpack)
      settle()
      close(bank)
      local last = offset(bank)
      for _ = 1, 40 do
        step(1 / 60)
        assert.is_true(offset(bank) <= last + 1e-6, "toward its own edge: " .. offset(bank))
        last = offset(bank)
      end
      assert.is_false(bank:IsShown())
      assert.are.equal(0, offset(backpack), "the backpack stays where it is")
      close(backpack)
      settle()
      assert.are.equal(backpack:HiddenOffset(), offset(backpack))
    end)
  end)

  describe("opening and closing chained", function()
    -- "option a": alone, the backpack sits at its own edge, and joins its companion when it opens.
    it("opens the backpack alone at its own edge even when chained left", function()
      layout = "left"
      open(backpack)
      settle()
      assert.are.equal(0, offset(backpack))
      assert.is_true(backpack.docked)
    end)

    it("flies the open backpack to its companion when the companion opens", function()
      layout = "left"
      open(backpack)
      settle()
      open(bank)
      settle()
      assert.are.equal(0, offset(bank))
      assert.are.equal(-distance(), offset(backpack))
      assert.is_false(backpack.docked)
    end)

    it("brings the backpack in beside its open companion from behind it", function()
      layout = "left"
      open(bank)
      settle()
      open(backpack)
      assert.is_true(offset(backpack) <= -SCREEN, "starts past the companion's edge: " .. offset(backpack))
      assert.is_true(backpack.frame:GetFrameLevel() < bank.frame:GetFrameLevel(), "beneath the companion")
      assert.are.equal(-distance(), backpack.target, "headed beside it")
      step(style.Time.Enter + 2 / 60)
      assert.are.equal(-distance(), offset(backpack), "in its place once the entrance ends")
    end)

    -- Asked: restoring a chain as the pair opens, "stagger them appearing from the border they are
    -- chained to? the window closest to the border first, then the chained one a few ms after, and
    -- have them fall in place". At a bank or vendor the companion opens first and the backpack a
    -- frame later (the interaction sends bags/OpenClose later).
    it("brings a chained pair in from the anchor's edge, the anchor first, the chained bag a moment after", function()
      layout = "left"
      open(bank)
      step(1 / 60)
      open(backpack)
      local held = offset(backpack)
      assert.is_true(held <= -SCREEN, "waiting beyond the anchor's edge: " .. held)
      assert.is_false(onScreen(backpack))
      assert.is_true(backpack.frame:GetFrameLevel() < bank.frame:GetFrameLevel(), "beneath the anchor")
      step(style.Chain.Stagger * 0.8)
      assert.are.equal(held, offset(backpack), "a moment after the anchor")
      assert.is_true(onScreen(bank), "the anchor is coming in")
      step(style.Chain.Stagger * 0.4)
      assert.is_true(offset(backpack) > held, "then it comes")
      settle()
      assert.are.equal(-distance(), offset(backpack))
      assert.are.equal(0, offset(bank))
      assert.are.equal(500, backpack.frame:GetFrameLevel(), "back at its own level once in place")
    end)

    -- As in game: what the backpack shows was drawn while it was hidden, and is drawn as it opens.
    it("cascades its sections in only as it starts coming in", function()
      layout = "left"
      open(bank)
      step(1 / 60)
      backpack:Draw(ctx(), slots[BACKPACK], function() end)
      backpack:Show(ctx())
      step(style.Chain.Stagger + style.Time.OpenCascadeDelay - 0.03)
      assert.are.equal(0, backpack.content.order[1].frame:GetAlpha(), "not yet")
      settle()
      assert.are.equal(1, backpack.content.order[1].frame:GetAlpha())
    end)

    -- Found by the bug review: the gap changing while the chained bag waited out its stagger beyond its anchor's edge
    -- (a tab renamed, the guild bank's tab names coming in) flew it in from its own edge, across the screen.
    for _, case in ipairs({ { layout = "left", chained = "backpack" }, { layout = "right", chained = "bank" } }) do
      it("brings the chained bag in from beyond its anchor's edge when the gap changes on its way in, chained " .. case.layout, function()
        layout = case.layout
        open(bank)
        step(1 / 60)
        open(backpack)
        local panel = case.chained == "backpack" and backpack or bank
        local out = panel:Outward()
        assert.is_true(offset(panel) * out >= SCREEN, "beyond its anchor's edge")
        bankGroups[10].name = string.rep("W", 20)
        bank:RefreshTabs()
        for _ = 1, 60 do
          step(1 / 60)
          assert.is_true(offset(panel) * out >= distance() - 0.5, "never from its own edge: " .. offset(panel))
        end
        settle()
        assert.are.equal(out * distance(), offset(panel))
      end)
    end

    -- Found by the bug review: an open effect (Glitch, Shatter, Smoke, Beam, Paper, Sheen) has a chained bag where it rests,
    -- unseen, from the moment it starts coming in; its anchor closing or hidden first showed it there at full and flew it
    -- across the screen. Unseen, it goes home from its own edge, as a sliding bag still beyond its anchor's edge does.
    local GLITCH = {
      Open = { Time = 0.4, PowerOn = 0.2 },
      Close = { Time = 0.2, PowerOff = 0.2 },
      Bursts = { Every = 10, Time = 0.2 },
      Step = 0.05, Jitter = 10, Flicker = { 0.2, 1 }, Sections = 20, Ghosts = 6,
      Tears = { Count = 3, Texture = "Glow", Height = { 2, 10 }, Alpha = 0.8, BlendMode = "ADD" },
      Blocks = { Count = 2, Texture = "Glow", Size = { 20, 60 }, Colors = { "Gold", "Lavender" }, Alpha = 0.5, BlendMode = "ADD" },
      Noise = { Texture = "Glow", Color = "White", Alpha = 0.3, BlendMode = "ADD" },
      Corrupt = { Glyphs = "#@", Chance = 0.4 },
      Beam = { Color = "White", Alpha = 1, Height = 2, BlendMode = "ADD" },
    }
    local SHEEN = { Band = { Texture = "Glow", Width = 200, Angle = 30 }, Open = { Time = 0.5, Reveal = 0.3 },
      Close = { Time = 0.4, Fade = 0.25 } }
    for name, theme in pairs({ Glitch = { Panel = { Glitch = GLITCH } }, Sheen = { Panel = { Sheen = SHEEN } } }) do
      for _, leave in ipairs({ "closes", "is hidden" }) do
        it("keeps a chained bag " .. name .. " has not shown yet out of sight when its anchor " .. leave .. ", and brings it home from its own edge", function()
          UseNextTheme(theme)
          addon:GetModule("NextSheen"):Init()
          finally(function()
            UseNextTheme(nil)
            addon:GetModule("NextSheen"):Init()
          end)
          layout = "left"
          open(bank)
          step(1 / 60)
          open(backpack)
          assert.are.equal(0, backpack.frame:GetAlpha(), "unseen in its stagger")
          if leave == "closes" then close(bank) else escape(bank) end
          for _ = 1, 90 do
            step(1 / 60)
            if backpack.frame:GetAlpha() > 0 and onScreen(backpack) then
              assert.is_true(offset(backpack) > -style.WIDTH, "seen only coming from its own edge: " .. offset(backpack))
            end
          end
          settle()
          assert.are.equal(0, offset(backpack))
          assert.is_true(backpack.docked)
          assert.are.equal(500, backpack.frame:GetFrameLevel())
        end)
      end
    end

    it("does not hold a companion for a backpack that is already open", function()
      layout = "right"
      open(backpack)
      settle()
      assert.is_false(panels:WaitsForAnchor(bank))
      escape(backpack)
      assert.is_true(panels:WaitsForAnchor(bank))
    end)

    it("falls into place: fast out from behind the anchor, settling just past its place and back", function()
      layout = "left"
      open(bank)
      settle()
      open(backpack)
      local from, to = offset(backpack), -distance()
      local furthest, first = to, nil
      for _ = 1, math.ceil(style.Time.Enter * 60) + 2 do
        step(1 / 60)
        first = first or offset(backpack)
        furthest = math.max(furthest, offset(backpack))
      end
      assert.is_true((first - from) / (to - from) > 0.05, "quick off the mark")
      local past = furthest - to
      assert.is_true(past > 0, "it settles past its place")
      assert.is_true(past < 0.04 * (to - from), "only just: " .. past)
      assert.are.equal(to, offset(backpack))
    end)

    -- Chained right, the backpack is the anchor, but the bank or vendor opens first: it waits out
    -- of sight beyond the backpack's edge, and comes in after the backpack.
    it("holds a companion chained to the backpack out of sight until the backpack opens, then brings it in after", function()
      layout = "right"
      open(bank)
      assert.is_false(onScreen(bank), "out of sight")
      assert.is_true(offset(bank) >= SCREEN, "beyond the backpack's edge: " .. offset(bank))
      step(1 / 60)
      assert.is_false(onScreen(bank), "waiting")
      open(backpack)
      local held = offset(bank)
      step(style.Chain.Stagger * 0.8)
      assert.are.equal(held, offset(bank), "after the backpack")
      assert.is_true(onScreen(backpack), "the backpack is coming in")
      settle()
      assert.are.equal(distance(), offset(bank))
      assert.are.equal(0, offset(backpack))
    end)

    -- The Rainy Window theme's sheen (next-themes-glass.md §26). Found in review: a companion held for the backpack came
    -- in at full, the band part way across, before the backpack had faded in at all.
    it("fades a companion held for the backpack in under its sheen once its turn comes", function()
      UseNextTheme({ Panel = { Sheen = { Band = { Texture = "Glow", Width = 200, Angle = 30 },
        Open = { Time = 0.5, Reveal = 0.3 }, Close = { Time = 0.4, Fade = 0.25 } } } })
      -- Started once a session (core/init.lua).
      addon:GetModule("NextSheen"):Init()
      finally(function()
        UseNextTheme(nil)
        addon:GetModule("NextSheen"):Init()
      end)
      layout = "right"
      open(bank)
      step(1 / 60)
      open(backpack)
      assert.are.equal(0, bank.frame:GetAlpha(), "unseen as the backpack starts in")
      step(style.Chain.Stagger * 0.5)
      assert.are.equal(0, bank.frame:GetAlpha(), "unseen until its turn")
      step(style.Chain.Stagger * 0.5 + 0.1)
      local alpha = bank.frame:GetAlpha()
      assert.is_true(alpha > 0 and alpha < 1, "fading in: " .. alpha)
      settle()
      assert.are.equal(1, bank.frame:GetAlpha())
    end)

    it("says the waiting companion has finished showing only once it is in place", function()
      layout = "right"
      local shown = 0
      open(bank, function() shown = shown + 1 end)
      step(1 / 60)
      open(backpack)
      step(style.Chain.Stagger + style.Time.Enter * 0.5)
      assert.are.equal(0, shown, "still coming in")
      settle()
      assert.are.equal(1, shown)
    end)

    it("brings a waiting companion in from its own edge when the backpack does not open", function()
      layout = "right"
      local shown = 0
      open(bank, function() shown = shown + 1 end)
      step(style.Chain.AnchorWait * 0.9)
      assert.is_false(onScreen(bank), "still waiting")
      step(style.Chain.AnchorWait * 0.1 + 2 / 60)
      assert.is_true(offset(bank) <= 0 and onScreen(bank), "from its own edge: " .. offset(bank))
      settle()
      assert.are.equal(0, offset(bank))
      assert.is_true(bank.docked)
      assert.are.equal(1, shown)
    end)

    -- Asked (#471): an interaction can leave the backpack alone (interaction-bags.md). Then the backpack does not
    -- open with it, so its companion has nothing to wait for and comes in at once from its own edge.
    it("brings a companion in at once from its own edge when its interaction leaves the backpack alone", function()
      layout = "right"
      interactionBags.Banker, interactionBags.AccountBanker = "none", "none"
      local shown = 0
      open(bank, function() shown = shown + 1 end)
      step(2 / 60)
      assert.is_true(offset(bank) <= 0 and onScreen(bank), "coming in from its own edge: " .. offset(bank))
      assert.is_falsy(bank.waiting)
      settle()
      assert.are.equal(0, offset(bank))
      assert.is_true(bank.docked)
      assert.are.equal(1, shown)
    end)

    -- The bank opens at a banker and at a Warband banker, and either may open the backpack.
    it("waits for the backpack while either bank interaction opens it", function()
      layout = "right"
      interactionBags.Banker = "none"
      open(bank)
      step(style.Chain.AnchorWait * 0.9)
      assert.is_false(onScreen(bank), "the Warband banker opens the backpack")
      settle()
      interactionBags.AccountBanker = "open"
      close(bank)
      settle()
      open(bank)
      step(style.Chain.AnchorWait * 0.9)
      assert.is_false(onScreen(bank), "Open Only opens it too")
      settle()
      interactionBags.Banker, interactionBags.AccountBanker = "openClose", "none"
      close(bank)
      settle()
      open(bank)
      step(style.Chain.AnchorWait * 0.9)
      assert.is_false(onScreen(bank), "the banker opens the backpack")
    end)

    it("closes a waiting companion without crossing the screen", function()
      layout = "right"
      open(bank)
      step(1 / 60)
      close(bank)
      for _ = 1, 60 do
        step(1 / 60)
        assert.is_false(onScreen(bank), "never on the screen: " .. offset(bank))
      end
      assert.is_false(bank:IsShown())
    end)

    -- Held out of sight beyond the bank's edge while the bank leaves, then home from its own edge.
    it("sends a chained bag home from its own edge when its anchor closes before it came in", function()
      layout = "left"
      open(bank)
      step(1 / 60)
      open(backpack)
      close(bank)
      for _ = 1, 60 do
        step(1 / 60)
        assert.is_true(offset(backpack) >= -0.5 or not onScreen(backpack), "never crossing the screen: " .. offset(backpack))
      end
      assert.are.equal(0, offset(backpack))
      assert.is_true(backpack.docked)
    end)

    it("brings the bank in beside the backpack when chained right", function()
      layout = "right"
      open(backpack)
      settle()
      open(bank)
      assert.is_true(offset(bank) >= SCREEN, "starts past the backpack's edge: " .. offset(bank))
      settle()
      assert.are.equal(distance(), offset(bank))
      assert.are.equal(0, offset(backpack))
    end)

    it("flies the chained bag home when its anchor closes, or is hidden with Escape", function()
      layout = "left"
      open(bank)
      open(backpack)
      settle()
      close(bank)
      settle()
      assert.are.equal(0, offset(backpack))
      assert.is_true(backpack.docked)
      layout = "right"
      open(bank)
      settle()
      assert.are.equal(distance(), offset(bank))
      escape(backpack)
      settle()
      assert.are.equal(0, offset(bank))
    end)

    -- Asked: "when closing a vendor or bank, if the bag is chained, it should also exit in the
    -- direction of the anchor (right now it flies across the screen to it's original side when we
    -- leave the vendor/bank/whatever)". Leaving, the companion closes a frame before the backpack
    -- (addon.CloseInteractionWindow sends bags/OpenClose later).
    it("leaves through its anchor's edge, beneath the anchor, when it closes beside it", function()
      layout = "right"
      open(backpack)
      open(bank)
      settle()
      close(bank)
      assert.is_true(bank.frame:GetFrameLevel() < backpack.frame:GetFrameLevel(), "beneath the anchor")
      local last = offset(bank)
      for _ = 1, 40 do
        step(1 / 60)
        assert.is_true(offset(bank) >= last - 1e-6, "toward the anchor's edge: " .. offset(bank))
        last = offset(bank)
      end
      assert.is_false(bank:IsShown())
      assert.is_true(last >= SCREEN, "out beyond it")
      assert.are.equal(500, bank.frame:GetFrameLevel(), "back at its own level once hidden")
      close(backpack)
      settle()
      assert.are.equal(backpack:HiddenOffset(), offset(backpack), "the anchor through its own edge")
    end)

    it("holds a chained backpack while its anchor leaves, then lets it leave after it through the anchor's edge", function()
      layout = "left"
      open(bank)
      open(backpack)
      settle()
      close(bank)
      step(1 / 60)
      assert.are.equal(-distance(), offset(backpack), "held where it is")
      close(backpack)
      local last = offset(backpack)
      for _ = 1, 40 do
        step(1 / 60)
        assert.is_true(offset(backpack) <= last + 1e-6, "never toward its own edge: " .. offset(backpack))
        last = offset(backpack)
      end
      assert.is_false(backpack:IsShown())
      assert.is_true(last <= -SCREEN, "out beyond the anchor's edge")
    end)

    it("goes home once its anchor has gone when it stays open", function()
      layout = "left"
      open(bank)
      open(backpack)
      settle()
      close(bank)
      step(style.Time.Close * 0.6)
      assert.are.equal(-distance(), offset(backpack), "until the anchor has gone")
      settle()
      assert.are.equal(0, offset(backpack))
      assert.is_true(backpack.docked)
    end)

    -- leavesOwnEdge closes panel and checks it goes out through its own edge, never the other way.
    local function leavesOwnEdge(panel)
      close(panel)
      local out, last = -panel:Outward(), offset(panel)
      for _ = 1, 40 do
        step(1 / 60)
        assert.is_true((offset(panel) - last) * out >= -1e-6, "through its own edge: " .. offset(panel))
        last = offset(panel)
      end
      assert.are.equal(panel:HiddenOffset(), last)
    end

    it("lets a bag slide in at its own edge while the anchor of its chain is still leaving", function()
      layout = "left"
      open(bank)
      settle()
      close(bank)
      open(backpack)
      step(style.Time.Open + 2 / 60)
      assert.are.equal(0, offset(backpack), "slid all the way in, never held")
      assert.is_true(backpack.docked)
    end)

    it("closes through its own edge when a screen too narrow to chain keeps it there", function()
      UIParent:_SetRect(0, 0, 2 * (style.WIDTH - style.FEATHER) + gap() - 1, 1200)
      layout = "left"
      open(bank)
      open(backpack)
      settle()
      leavesOwnEdge(backpack)
    end)

    it("closes through its own edge on its way home after its anchor was hidden", function()
      layout = "left"
      open(bank)
      open(backpack)
      settle()
      escape(bank)
      step(style.Time.Fly * 0.3)
      leavesOwnEdge(backpack)
      layout = "right"
      open(backpack)
      open(bank)
      settle()
      escape(backpack)
      step(style.Time.Fly * 0.3)
      leavesOwnEdge(bank)
    end)

    it("closes the anchor of a pair moving across through its own edge", function()
      layout = "left"
      open(bank)
      open(backpack)
      settle()
      click(bank)
      assert.are.equal("right", layout, "the backpack is the anchor now")
      step(style.Time.Fly * 0.3)
      leavesOwnEdge(backpack)
    end)

    it("still leaves through its own edge when it is alone at it", function()
      layout = "left"
      open(backpack)
      settle()
      close(backpack)
      local last = offset(backpack)
      for _ = 1, 30 do
        step(1 / 60)
        assert.is_true(offset(backpack) >= last - 1e-6)
        last = offset(backpack)
      end
      assert.are.equal(backpack:HiddenOffset(), last)
    end)

    -- The bank loads once it has finished showing (refresh-scheduler.md §11): a flight that
    -- replaces a panel's opening slide still says when it is done.
    it("says a panel has finished showing when a flight took over its opening slide", function()
      layout = "left"
      local shown = 0
      open(backpack, function() shown = shown + 1 end)
      step(style.Time.Open / 3)
      open(bank)
      step(style.Time.Open)
      assert.are.equal(0, shown, "still flying")
      settle()
      assert.are.equal(1, shown)
    end)
  end)

  describe("the far edge of a chained bag", function()
    it("reaches past the screen edge at its edge, and feathers out toward the middle of the screen when not", function()
      local point, _, _, reach = backpack.fill:GetPoint(2)
      assert.are.equal("BOTTOMRIGHT", point)
      assert.are.equal(style.OVERREACH, reach)
      assert.is_false(backpack.outerFeather:IsShown())
      open(bank)
      open(backpack)
      settle()
      click(backpack)
      step(1 / 60)
      assert.is_false(backpack.docked, "detached as it leaves")
      local _, _, _, detached = backpack.fill:GetPoint(2)
      assert.are.equal(0, detached)
      local feather = backpack.outerFeather
      assert.is_true(feather:IsShown())
      assert.are.same({ "TOPLEFT", backpack.frame, "TOPRIGHT", 0, 0 }, { feather:GetPoint(1) })
      -- Asked: the far edge's feathering "is too heavy. tone it down a bit".
      assert.are.equal(style.Chain.OuterFeather, feather:GetWidth())
      assert.is_true(style.Chain.OuterFeather < style.FEATHER, "lighter than the inner feather")
      local g = feather._gradient
      assert.are.equal(style.Color.Body[4], g.min.a, "the body's color at its edge")
      assert.are.equal(0, g.max.a, "nothing at the far end")
      local _, _, _, wash = backpack.wash:GetPoint(2)
      assert.are.equal(0, wash, "the wash stops at the edge too")
      settle()
      click(backpack)
      settle()
      assert.is_true(backpack.docked)
      assert.is_false(feather:IsShown())
      assert.are.equal(style.OVERREACH, select(4, backpack.fill:GetPoint(2)))
    end)

    it("mirrors on the bank", function()
      open(bank)
      open(backpack)
      settle()
      click(bank)
      step(1 / 60)
      assert.are.same({ "TOPRIGHT", bank.frame, "TOPLEFT", 0, 0 }, { bank.outerFeather:GetPoint(1) })
      assert.are.equal(0, bank.outerFeather._gradient.min.a)
      assert.are.equal(0, select(4, bank.fill:GetPoint(1)))
    end)
  end)

  describe("the title", function()
    it("says what a click on its title does", function()
      local _, lines = tip(backpack)
      assert.are.same({ "To chain Backpack beside Bank, Vendor, or Guild Bank, open one of those panels.", backpack:TitleRightClickHint() }, lines)
      open(bank)
      open(backpack)
      settle()
      local header
      header, lines = tip(backpack)
      assert.are.equal("Backpack", header)
      assert.are.same({ "Left-click to chain this panel beside Bank.", backpack:TitleRightClickHint() }, lines)
      header, lines = tip(bank)
      assert.are.equal("Bank", header)
      assert.are.same({ "Left-click to chain this panel beside Backpack.", bank:TitleRightClickHint() }, lines)
      click(backpack)
      settle()
      assert.are.equal("Left-click to slide this panel back to its screen edge.", select(2, tip(backpack))[1])
      assert.are.equal("Left-click to slide both panels to the opposite side of the screen.", select(2, tip(bank))[1])
      escape(backpack)
      assert.are.equal("To chain this panel to Backpack, open Backpack.", select(2, tip(bank))[1])
    end)

    -- A right click runs the title's own action (the backpack and the bank sort, next.md §3), never the chain.
    it("never chains on a right click on either title", function()
      open(bank)
      open(backpack)
      settle()
      override(bank, "OnTitleRightClick", function() end)
      override(backpack, "OnTitleRightClick", function() end)
      for _, panel in ipairs({ bank, backpack }) do
        panel.titleButton:GetScript("OnClick")(panel.titleButton, "RightButton")
        settle()
        assert.are.equal("apart", layout)
        assert.are.equal(0, offset(panel))
      end
    end)

    -- A vendor's title is the vendor's name, secret in an instance (UnitName is
    -- SecretWhenUnitNameIdentityRestricted), and GameTooltip's methods are not marked up to take
    -- secrets: tooltips name a bag by its label, never by its title.
    it("names bags by their labels in tooltips, never by a title that can be secret", function()
      override(_G, "issecretvalue", IsMockSecret)
      open(bank)
      bank.title:SetText(MockSecret("A Secret Name"))
      assert.are.equal("Bank", (tip(bank)))
    end)

    it("lights up while the pointer is over it", function()
      local b, glow = backpack.titleButton, backpack.titleGlow
      assert.are.equal(0, glow:GetAlpha())
      b:GetScript("OnEnter")(b)
      step(style.Time.Hover * 2)
      assert.is_true(glow:GetAlpha() > 0)
      b:GetScript("OnLeave")(b)
      step(style.Time.Hover * 2)
      assert.are.equal(0, glow:GetAlpha())
    end)
  end)

  describe("the screen", function()
    -- UI_SCALE_CHANGED and DISPLAY_SIZE_CHANGED change the screen under the bags.
    it("puts each open bag at its edge at once when the screen's size or the UI scale changes", function()
      local shown = 0
      open(bank, function() shown = shown + 1 end)
      open(backpack)
      step(style.Time.Open / 3)
      assert.are.equal(0, shown, "still sliding in")
      for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        assert.is_true(#(eventHandlers[event] or {}) > 0, event)
      end
      UIParent:_SetRect(0, 0, 2400, 1200)
      for _, fn in ipairs(eventHandlers["UI_SCALE_CHANGED"]) do
        fn(ctx())
      end
      assert.are.equal(0, offset(backpack), "at once")
      assert.are.equal(0, offset(bank))
      assert.is_false(tween:IsPlaying(backpack))
      assert.is_true(backpack.docked and bank.docked)
      -- Its slide cut short there, it has shown (a bank open loads then, refresh-scheduler.md §11).
      assert.are.equal(1, shown)
    end)
  end)
end)
