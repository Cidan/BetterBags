-- panels_spec.lua -- NextPanels (next/panels.lua): BetterBags Next's open panels, the backpack and its companions (the
-- bank, the vendor, the guild bank), each at its own edge of the screen, placed again as the screen, the scales and the
-- clamp change. Bags never chain (asked: "remove the ability to chain windows entirely, including full sized
-- windows/docked windows (this means removing the slide over part as well when docked + clicking the header)").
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
  local buttons, sent, db, backpackGroups, bankGroups, slots, backpack, bank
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

  before_each(function()
    UseNextCurrencies(stubs.database, override)
    UseNextFoodDrink(stubs.database, override)
    render:Init()
    tween:Init()
    motion:Init()
    panels:Init()
    eventHandlers = {}
    buttons, sent = {}, {}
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
    override(stubs.database, "GetInteractionBags", function() return "openClose" end)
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

    it("keeps each bag at its own edge of the screen with both open", function()
      open(bank)
      open(backpack)
      settle()
      assert.are.equal(0, offset(bank))
      assert.are.equal(0, offset(backpack))
      assert.is_true(bank.docked and backpack.docked)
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

  describe("the title", function()
    -- Asked: no "slide over part as well when docked + clicking the header".
    it("moves neither bag on a left click on its title", function()
      open(bank)
      open(backpack)
      settle()
      click(backpack)
      click(bank)
      assert.is_false(tween:IsPlaying(backpack))
      assert.is_false(tween:IsPlaying(bank))
      settle()
      assert.are.equal(0, offset(backpack))
      assert.are.equal(0, offset(bank))
      assert.is_true(bank.docked and backpack.docked)
      assert.are.equal(0, #UIErrorsFrame._messages)
    end)

    it("names the bag and what a right click does, and nothing about chaining", function()
      open(bank)
      open(backpack)
      settle()
      local header, lines = tip(backpack)
      assert.are.equal("Backpack", header)
      assert.are.same({ backpack:TitleRightClickHint() }, lines)
      header, lines = tip(bank)
      assert.are.equal("Bank", header)
      assert.are.same({ bank:TitleRightClickHint() }, lines)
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
