-- content_spec.lua -- NextSettingsContent (next/settings/content.lua): the pages of BetterBags Next's
-- settings window (next-settings.md §4): where every setting goes, Appearance's theme pickers, Item
-- Colors, Profiles, Import / Export, QuickFind, and a page per plugin built from its AceConfig options.
-- The pages are opened in the real window, on the real settings catalog.
local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

local const = StubBetterBagsModule("Constants")
const.NEXT_SECTION_COLUMNS_MAX = const.NEXT_SECTION_COLUMNS_MAX or 4
const.BAG_KIND = const.BAG_KIND or { UNDEFINED = -1, BACKPACK = 0, BANK = 1 }
const.BAG_KIND.GUILD = const.BAG_KIND.GUILD or 2
const.BAG_VIEW = const.BAG_VIEW or { UNDEFINED = 0, SECTION_GRID = 2, SECTION_ALL_BAGS = 4 }
const.SEARCH_CATEGORY_GROUP_BY = const.SEARCH_CATEGORY_GROUP_BY or { NONE = 0, TYPE = 1, SUBTYPE = 2, EXPANSION = 3 }
const.SECTION_SORT_TYPE = const.SECTION_SORT_TYPE or { ALPHABETICALLY = 1, SIZE_DESCENDING = 2, SIZE_ASCENDING = 3 }
const.ITEM_ORDER_KEY = const.ITEM_ORDER_KEY or {
  QUALITY = "quality", NAME = "name", ITEM_LEVEL = "itemLevel", UPGRADE_TRACK = "upgradeTrack",
  EQUIPMENT_SLOT = "equipmentSlot", ITEM_TYPE = "itemType", EXPANSION = "expansion", COUNT = "count",
  SELL_PRICE_STACK = "sellPriceStack", SELL_PRICE_EACH = "sellPriceEach",
}
const.DEFAULT_ITEM_ORDER = const.DEFAULT_ITEM_ORDER or { "quality" }

LoadBetterBagsModule("core/context.lua")
LoadBetterBagsModule("render/render.lua")
LoadBetterBagsModule("render/drawable.lua")
LoadBetterBagsModule("render/scrollbox.lua")
local L = StubBetterBagsModule("Localization")
L.G = L.G or function(_, key) return key end
local events = StubBetterBagsModule("Events")
local db = StubBetterBagsModule("Database")
-- The saved BetterBags Next theme (DB:GetNextTheme), which SonataNext reads.
db.GetNextTheme = db.GetNextTheme or function() return "Default" end
db.GetNextSectionColumns = db.GetNextSectionColumns or function() return 1 end
db.GetNextSectionFill = db.GetNextSectionFill or function() return "across" end
db.GetNextSectionSpan = db.GetNextSectionSpan or function() return true end
db.GetNextSectionCompact = db.GetNextSectionCompact or function() return false end
db.GetNextSectionGap = db.GetNextSectionGap or function() return false end
db.GetNextSectionWideRows = db.GetNextSectionWideRows or function() return 2 end
-- The Animation switches (next-themes.md §20), all on, which SonataNext lays over the theme it uses.
db.GetNextAnimation = db.GetNextAnimation or function() return true end
-- A glass theme's tint (next-themes-glass.md §26), read by its row on the Theme tab.
db.GetNextGlassTint = db.GetNextGlassTint or function() return 60 end
-- Each bag's Sort Button (#1342), and whether the client can sort the bank, which shows the bank's.
db.GetNextSortButton = db.GetNextSortButton or function() return true end
local nextBankModule = StubBetterBagsModule("NextBank")
nextBankModule.CanSort = nextBankModule.CanSort or function() return true end
StubBetterBagsModule("Bucket")
local bagSystem = StubBetterBagsModule("BagSystem")
StubBetterBagsModule("Items")
StubBetterBagsModule("Categories")
StubBetterBagsModule("Search")
StubBetterBagsModule("SearchCompletion")
LoadBetterBagsModule("util/query.lua")
StubBetterBagsModule("ItemRowFrame")
local sonata = StubBetterBagsModule("Sonata")
local debugModule = StubBetterBagsModule("Debug")
debugModule.Log = debugModule.Log or function() end
for _, m in ipairs({ { "Sort", "util/sort.lua" }, { "SettingsCatalog", "config/catalog.lua" }, { "NextStyle", "next/style.lua" },
  { "NextTween", "next/tween.lua" }, { "NextFrameArt", "next/frameart.lua" }, { "NextFill", "next/fill.lua" }, { "NextControls", "next/controls/base.lua" },
  { "NextScrollBar", "next/controls/scrollbar.lua" }, { "NextButton", "next/controls/button.lua" },
  { "NextToggle", "next/controls/toggle.lua" }, { "NextInput", "next/controls/input.lua" },
  { "NextSlider", "next/controls/slider.lua" }, { "NextMenu", "next/controls/menu.lua" },
  { "NextDropdown", "next/controls/dropdown.lua" }, { "NextSwatch", "next/controls/swatch.lua" },
  { "NextTopTabs", "next/controls/toptabs.lua" }, { "NextLift", "next/lift.lua" }, { "NextDialog", "next/controls/dialog.lua" },
  { "NextItemGrid", "next/controls/itemgrid.lua" },
  { "NextSettingsRows", "next/settings/rows.lua" }, { "NextSettingsPage", "next/settings/page.lua" },
  { "NextSettingsPages", "next/settings/pages.lua" }, { "HelpSearch", "help/search.lua" }, { "HelpArticles", "help/articles.lua" }, { "NextSettingsNav", "next/settings/nav.lua" }, { "NextSettings", "next/settings/window.lua" },
  { "NextSettingsCards", "next/settings/cards.lua" }, { "NextSettingsThemes", "next/settings/themes.lua" }, { "NextListReorder", "next/settings/reorder.lua" },
  { "NextSettingsItemsTab", "next/settings/itemstab.lua" },
  { "NextSettingsCategories", "next/settings/categories.lua" },
  { "NextSettingsBagCategories", "next/settings/bagcategories.lua" },
  { "Currencies", "data/currencies.lua" },
  { "NextSettingsCurrency", "next/settings/currency.lua" },
  { "NextSettingsCurrencies", "next/settings/currencies.lua" },
  { "NextSettingsCards", "next/settings/cards.lua" }, { "NextHelpArticle", "next/settings/article.lua" },
  { "NextSettingsHelp", "next/settings/help.lua" }, { "NextSettingsContent", "next/settings/content.lua" } }) do
  ResetModuleStub(m[1], m[2])
  LoadBetterBagsModule(m[2])
end

local content = addon:GetModule("NextSettingsContent")
local settings = addon:GetModule("NextSettings")
local pages = addon:GetModule("NextSettingsPages")
local catalog = addon:GetModule("SettingsCatalog")
local nextDialog = addon:GetModule("NextDialog")
local nextMenu = addon:GetModule("NextMenu")
local controls = addon:GetModule("NextControls")
local render = addon:GetModule("Render")
local tween = addon:GetModule("NextTween")
local sonataNext = addon:GetModule("SonataNext")

describe("NextSettingsContent", function()
  local sent, calls, saved, timers, reloads, handlers, design

  local function override(tbl, key, value)
    table.insert(saved, { tbl, key, rawget(tbl, key) })
    tbl[key] = value
  end

  local function call(name)
    return function(_, ...)
      table.insert(calls, { name, ... })
    end
  end

  -- idsOf lists a page's sections and their rows' settings, marking what shows for one design only.
  local function idsOf(page)
    local function marked(text, thing)
      return thing.design and (text .. " [" .. thing.design .. "]") or text
    end
    local list = {}
    for _, tab in ipairs(page.tabs) do
      for _, section in ipairs(pages:Sections(tab)) do
        local ids = {}
        for _, row in ipairs(section.rows) do
          table.insert(ids, marked(row.setting or row.title or (row.option and row.option.title) or row.text or "?", row))
        end
        table.insert(list, { tab.title, marked(section.title, section), ids })
      end
    end
    return list
  end

  local function rowsShown()
    local list = {}
    for _, section in ipairs(settings.page.sections) do
      for _, row in ipairs(section.rows) do
        table.insert(list, row)
      end
    end
    return list
  end

  local function rowTitled(title)
    for _, row in ipairs(rowsShown()) do
      if row.label and row.label:GetText() == title then return row end
    end
  end

  local function button(text)
    for _, row in ipairs(rowsShown()) do
      for _, b in ipairs(row.buttons or {}) do
        if b.label:GetText() == text then return b end
      end
    end
    error("no button " .. text)
  end

  local function click(b)
    b.frame:GetScript("OnClick")(b.frame, "LeftButton")
  end

  -- answer clicks the dialog's button labelled text.
  local function answer(text)
    assert.is_true(nextDialog:IsShown(), "a dialog is shown")
    for i, spec in ipairs(nextDialog.opts.buttons) do
      if spec.text == text then
        click(nextDialog.buttons[i])
        return
      end
    end
    error("the dialog has no button " .. text)
  end

  before_each(function()
    sent, calls, saved, timers, reloads, handlers = {}, {}, {}, {}, 0, {}
    override(_G, "UISpecialFrames", {})
    override(C_Timer, "After", function(_, fn) table.insert(timers, fn) end)
    override(_G, "ReloadUI", function() reloads = reloads + 1 end)
    override(events, "SendMessage", function(_, _, message, ...) table.insert(sent, { message, ... }) end)
    override(events, "RegisterMessage", function(_, message, fn) handlers[message] = fn end)
    override(events, "RegisterEvent", function(_, event, fn) handlers[event] = fn end)
    override(addon, "hasGuildBank", false)
    design = "next"
    override(bagSystem, "ActiveDesign", function() return design end)
    controls.escape = {}
    render:Init()
    tween:Init()
    UseNextCurrencies(db, override)
    UseNextFoodDrink(db, override)
    pages:Clear()
    settings:Init()
    content:Init()
  end)

  after_each(function()
    settings:Close()
    nextMenu:Close()
    nextDialog:Hide()
    for i = #saved, 1, -1 do
      saved[i][1][saved[i][2]] = saved[i][3]
    end
  end)

  describe("the pages", function()
    it("lists BetterBags, the bags, Profiles and Integrations, in that order", function()
      local list = {}
      for _, page in ipairs(pages:List()) do
        table.insert(list, page.group .. ": " .. page.title)
      end
      assert.are.same({ "BetterBags: General", "BetterBags: Appearance", "BetterBags: Item Colors",
        "BetterBags: Categories", "BetterBags: Currencies", "BetterBags: Food & Drink", "Bags: Backpack", "Bags: Bank",
        "Bags: Vendor", "Profiles: Profiles",
        "Integrations: QuickFind", "Help: Help" }, list)
    end)

    -- Asked: "we need to add a bag menu for all our bag windows, so we have Backpack, Bank, and Guild Bank, we need to add
    -- Vendor as well". BetterBags Next's vendor (the classic bags leave vendors to Blizzard), after the guild bank.
    it("lists the vendor's page after the guild bank's, while BetterBags Next is in use", function()
      addon.hasGuildBank = true
      local bags = {}
      for _, page in ipairs(pages:List()) do
        if page.group == "Bags" then table.insert(bags, page.id) end
      end
      assert.are.same({ "backpack", "bank", "guild", "vendor" }, bags)
      local page = pages:Get("vendor")
      assert.are.same({ name = "Vendor", kind = const.BAG_KIND.UNDEFINED }, page.bag)
      assert.are.equal("next", page.design)
      design = "classic"
      assert.is_false(pages:IsShown(page), "the classic bags have no vendor window")
    end)

    -- The vendor shows a merchant's items: whether BetterBags Next shows vendors at all, whether it hides what is
    -- already known (issue #1387), and how big its window is.
    it("gives the vendor a General tab and a Size tab, bound to it", function()
      assert.are.same({
        { "General", "Vendor Window", { "nextVendor", "nextVendorHideKnown" } },
        { "Size", "Size", { "nextIconScale", "nextBagScale", "nextAutosize", "nextFitNamesWhileOpen" } },
      }, idsOf(pages:Get("vendor")))
    end)


    -- Categories are defined once, on their own page (category-lifecycle.md §6), for both designs; a
    -- bag arranges them on its Categories tab.
    -- Categories are defined once, on their own page (category-lifecycle.md §6, next-settings.md §5): its
    -- list in the sidebar, its heading and buttons in the header, and three tabs, for both designs.
    it("defines every category on the Categories page: its list, heading, buttons and three tabs", function()
      local made = {}
      local editor = addon:GetModule("NextSettingsCategories")
      local rows = addon:GetModule("NextSettingsRows")
      local chosen, rule, blizzard, gearSet = true, true, false, false
      override(editor, "BlizzardChosen", function() return blizzard end)
      override(editor, "GearSetChosen", function() return gearSet end)
      override(editor, "AddedItemsTabShown", function() return chosen and not gearSet end)
      override(editor, "CreateList", function(_, parent, owner)
        made.list = { parent = parent, owner = owner }
        local list = { frame = CreateFrame("Frame", nil, parent) }
        function list:Place() end
        function list:Refresh() end
        return list
      end)
      override(editor, "CreateActions", function(_, parent, owner)
        made.actions = { parent = parent, owner = owner }
        local a = { frame = CreateFrame("Frame", nil, parent) }
        function a:Refresh() end
        return a
      end)
      override(editor, "Heading", function() return "Mats", "2 added items" end)
      override(editor, "RuleTabShown", function() return rule end)
      override(editor, "ItemsTabShown", function() return chosen end)
      override(editor, "AutomationTabShown", function() return chosen end)
      override(editor, "ItemOrderTabShown", function() return chosen end)
      for _, name in ipairs({ "CreateSettingsTab", "CreateRuleTab", "CreateItemsTab", "CreateBlizzardTab" }) do
        override(editor, name, function(_, parent, owner, bags, mode)
          made[mode and (name .. ":" .. mode) or name] = { owner = owner, bags = bags }
          return rows:CreateText(parent, name)
        end)
      end
      override(db, "GetMaxItemLevel", function() return 100 end)
      settings:Open("categories")
      assert.are.equal("categories", settings.pageId)
      assert.are.equal(settings.frame, made.list.owner)
      assert.are.equal(settings.header, made.actions.parent)
      assert.are.equal("Mats", settings.title:GetText())
      local function tabs()
        local list = {}
        for _, t in ipairs(settings.tabs.list) do table.insert(list, t.text) end
        return list
      end
      -- Asked: "a new tab next to 'Added Items' called 'Ignored Items'".
      assert.are.same({ "Settings", "Search Rule", "Added Items", "Ignored Items", "Automation", "Item Order" }, tabs())
      assert.are.equal(settings.frame, made.CreateSettingsTab.owner)
      local function kinds(name)
        local list = {}
        for _, bag in ipairs(made[name].bags()) do table.insert(list, bag.kind) end
        return list
      end
      assert.are.same({ const.BAG_KIND.BACKPACK, const.BAG_KIND.BANK }, kinds("CreateSettingsTab"))
      addon.hasGuildBank = true
      assert.are.same({ const.BAG_KIND.BACKPACK, const.BAG_KIND.BANK, const.BAG_KIND.GUILD }, kinds("CreateSettingsTab"),
        "the guild bank like any bag; the vendor's page files no items in categories")
      design = "classic"
      assert.are.same({ const.BAG_KIND.BACKPACK, const.BAG_KIND.BANK }, kinds("CreateSettingsTab"), "the classic bags have none")
      design = "next"
      settings:Select("categories", "rule")
      assert.are.same({ const.BAG_KIND.BACKPACK, const.BAG_KIND.BANK, const.BAG_KIND.GUILD }, kinds("CreateRuleTab"))
      -- The Automation tab is a section of settings rows, as every other page draws its settings.
      local automation
      for _, t in ipairs(pages:Get("categories").tabs) do
        if t.id == "automation" then automation = t end
      end
      local sections = pages:Sections(automation)
      assert.are.equal(3, #sections)
      assert.are.equal("Merchants", sections[1].title)
      local automationRows = sections[1].rows
      local rowTitles = {}
      for i, row in ipairs(automationRows) do rowTitles[i] = row.option.title end
      assert.are.same({ "Auto Sell", "Confirm Auto Sell", "Destroy What Can't Be Sold" }, rowTitles)
      -- Asked (#1280): Auto Deposit, and the bank it deposits into where there is a Warbank to choose.
      assert.are.equal("Bank", sections[2].title)
      assert.are.same({ "Auto Deposit", "Deposit Into" },
        { sections[2].rows[1].option.title, sections[2].rows[2].option.title })
      assert.are.equal(2, #sections[2].rows)
      assert.is_nil(sections[2].rows[1].hidden)
      override(addon, "hasWarbank", true)
      assert.is_false(sections[2].rows[2].hidden())
      addon.hasWarbank = false
      assert.is_true(sections[2].rows[2].hidden(), "only the bank where there is no Warbank")
      -- Asked: Skip Recent Items "under automation for categories (not under 'merchant' though)".
      assert.are.equal("Recent Items", sections[3].title)
      assert.are.same({ "Skip Recent Items" }, { sections[3].rows[1].option.title })
      assert.are.equal(1, #sections[3].rows)
      -- Issue #1333: nothing in a gear set is sold, destroyed or deposited (Automation:BlockedReason), so a gear set's
      -- category has no such rows; its items still skip Recent Items as any category's can. Its items come from its set:
      -- no Added Items.
      local function tabOf(id)
        for _, t in ipairs(pages:Get("categories").tabs) do
          if t.id == id then return t end
        end
      end
      assert.is_false(sections[1].hidden() or sections[2].hidden())
      assert.is_true(tabOf("items").shown())
      gearSet = true
      assert.is_true(sections[1].hidden())
      assert.is_true(sections[2].hidden())
      assert.is_nil(sections[3].hidden)
      assert.is_false(tabOf("items").shown())
      assert.is_true(tabOf("ignored").shown())
      gearSet = false
      -- Asked (issue #108): "each category can have it's own sort order": its own switch, and the three dropdowns a
      -- bag's Layout tab chooses its order with, as settings rows.
      local itemOrder
      for _, t in ipairs(pages:Get("categories").tabs) do
        if t.id == "order" then itemOrder = t end
      end
      local orderSections = pages:Sections(itemOrder)
      assert.are.equal(1, #orderSections)
      assert.are.equal("Order", orderSections[1].title)
      local orderTitles = {}
      for i, row in ipairs(orderSections[1].rows) do orderTitles[i] = row.option.title end
      assert.are.same({ "Own Item Order", "Item Order", "Then By", "And Then By" }, orderTitles)
      settings:Select("categories", "ignored")
      assert.are.equal(settings.frame, made["CreateItemsTab:ignored"].owner)
      assert.are.same({ const.BAG_KIND.BACKPACK, const.BAG_KIND.BANK, const.BAG_KIND.GUILD },
        kinds("CreateItemsTab:ignored"))
      settings:Select("categories", "items")
      assert.are.equal(settings.frame, made.CreateItemsTab.owner)
      local titles = {}
      for _, title in ipairs(settings.page.titles) do
        if title:IsShown() then table.insert(titles, title:GetText()) end
      end
      assert.are.same({}, titles, "the tab's name says it: no section title")
      rule, chosen = false, false
      settings:Select("categories", "rule")
      assert.are.equal("settings", settings.tabId)
      assert.is_false(settings.tabs.frame:IsShown(), "one tab: no tab bar")
      -- Issue #1278: a Blizzard category chosen shows what it is and a button that makes it yours, a tab of its own
      -- filling the content, instead of every tab.
      blizzard = true
      settings:Select("categories", "settings")
      assert.are.equal("blizzard", settings.tabId)
      assert.is_false(settings.tabs.frame:IsShown(), "one tab: no tab bar")
      assert.are.equal(settings.frame, made.CreateBlizzardTab.owner)
      local shownTitles = {}
      for _, title in ipairs(settings.page.titles) do
        if title:IsShown() then table.insert(shownTitles, title:GetText()) end
      end
      assert.are.same({}, shownTitles, "no section title over it")
      blizzard = false
      settings:Select("categories", "blizzard")
      assert.are.equal("settings", settings.tabId, "only for a Blizzard category")
    end)

    -- The classic bags' currency icons (frames/currency.lua): on clients with currencies (retail, WoW:
    -- Forever, Mists Classic; the classic window showed "not available" on TBC and Era).
    it("lists the classic bags' pages: Currency after Item Colors, on a client with currencies", function()
      design = "classic"
      for _, flag in ipairs({ "isRetail", "isMists", "isBCC", "isClassic" }) do
        override(addon, flag, false)
      end
      local function listed()
        local list = {}
        for _, page in ipairs(pages:List()) do table.insert(list, page.title) end
        return list
      end
      addon.isRetail = true
      assert.are.same({ "General", "Appearance", "Item Colors", "Categories", "Currency", "Backpack", "Bank",
        "Profiles", "QuickFind", "Help" }, listed(), "no vendor page: the classic bags leave vendors to Blizzard")
      addon.isRetail = false
      addon.isMists = true
      assert.are.equal("Currency", listed()[5])
      addon.isMists = false
      addon.isBCC = true
      assert.are.equal("Backpack", listed()[5], "none on TBC")
      addon.isBCC, addon.isClassic = false, true
      assert.are.equal("Backpack", listed()[5], "none on Era")
      addon.isClassic, addon.isRetail = false, true
      design = "next"
      assert.are.equal("Currencies", listed()[5], "BetterBags Next has its own Currencies page (currency.md §6)")
      for _, title in ipairs(listed()) do
        assert.are_not.equal("Currency", title, "not the classic bags'")
      end
      addon.isRetail, addon.isClassic = false, true
      assert.are.equal("Currencies", listed()[5], "items are tracked on every client")
    end)

    it("shows every currency on the Currency page, and finds it by name", function()
      design = "classic"
      override(addon, "isRetail", true)
      local made = 0
      local currency = addon:GetModule("NextSettingsCurrency")
      override(currency, "Create", function(_, parent)
        made = made + 1
        return addon:GetModule("NextSettingsRows"):CreateText(parent, "currencies")
      end)
      override(db, "GetMaxItemLevel", function() return 100 end)
      settings:Open("currency")
      assert.are.equal("currency", settings.pageId)
      assert.are.equal(1, made)
      settings:Search(addon:GetModule("Context"):New("spec"), "currenc")
      assert.are.equal("Currency", settings.page.sections[1].title)
    end)

    it("shows the guild bank's page on a client with one, while BetterBags Next is in use", function()
      assert.is_false(pages:IsShown(pages:Get("guild")))
      addon.hasGuildBank = true
      assert.is_true(pages:IsShown(pages:Get("guild")))
      assert.are.equal("Guild Bank", pages:Get("guild").bag.name)
      design = "classic"
      assert.is_false(pages:IsShown(pages:Get("guild")), "the classic bags have no guild bank")
    end)

    it("puts the bags' general settings on General, the classic bags' own only for them", function()
      assert.are.same({
        { "General", "Bags", { "nextEnabled", "showBagButton", "clampBagsToScreen", "bagFading [classic]",
          "animateItemMovement [classic]" } },
        { "General", "Interactions", { "interactionTrade", "interactionBank", "interactionWarbank", "interactionVendor",
          "interactionMail", "interactionAuctionHouse", "interactionGuildBank", "interactionVoidStorage",
          "interactionScrapper", "interactionItemUpgrade", "interactionCharacter" } },
        { "General", "Search", { "inBagSearch", "enterToMakeCategory" } },
        { "General", "Items", { "upgradeProvider", "newItemDuration", "categorySell", "questItemsInQuestSection" } },
        { "General", "What's New", { "changelogOnLogin" } },
      }, idsOf(pages:Get("general")))
    end)

    -- Both designs' search boxes are searchBox:CreateBox's, which makes a category on Enter while the setting is on
    -- (#1352: BetterBags Next's acted on it with no row to turn it off).
    it("shows Enable Enter to Make Category with either design", function()
      design = "next"
      assert.is_true(pages:ShowsSetting("enterToMakeCategory"))
      design = "classic"
      assert.is_true(pages:ShowsSetting("enterToMakeCategory"))
    end)

    -- Only the interactions the player's client has (interaction-bags.md): the Warband bank where there is one, the
    -- guild bank where there is one, Void Storage on Cataclysm and Mists Classic (patch 4.3.0 to 11.2.0 on retail),
    -- the Scrapper on retail (8.0.1), Item Upgrade on retail and Mists Classic (Blizzard_ItemUpgradeUI's game types).
    -- WoW: Forever runs retail's code in Vanilla's world (camelot-forever.md). Blizzard's Character panel is on every
    -- client (#1378).
    it("lists only the interactions the player's client has", function()
      local section
      for _, s in ipairs(pages:Sections(pages:Get("general").tabs[1])) do
        if s.title == "Interactions" then
          section = s
        end
      end
      local function listed(flags)
        for _, key in ipairs({ "isRetail", "isForever", "isClassic", "isBCC", "isCata", "isMists", "hasWarbank",
          "hasGuildBank" }) do
          override(addon, key, flags[key] == true)
        end
        local out = {}
        for _, row in ipairs(section.rows) do
          if not (row.hidden and row.hidden()) then
            table.insert(out, (row.setting:gsub("^interaction", "")))
          end
        end
        return out
      end
      assert.are.same({ "Trade", "Bank", "Warbank", "Vendor", "Mail", "AuctionHouse", "GuildBank", "Scrapper",
        "ItemUpgrade", "Character" }, listed({ isRetail = true, hasWarbank = true, hasGuildBank = true }), "retail")
      assert.are.same({ "Trade", "Bank", "Vendor", "Mail", "AuctionHouse", "Character" },
        listed({ isRetail = true, isForever = true }), "WoW: Forever")
      assert.are.same({ "Trade", "Bank", "Vendor", "Mail", "AuctionHouse", "GuildBank", "VoidStorage", "ItemUpgrade",
        "Character" }, listed({ isMists = true, hasGuildBank = true }), "Mists Classic")
      assert.are.same({ "Trade", "Bank", "Vendor", "Mail", "AuctionHouse", "GuildBank", "VoidStorage", "Character" },
        listed({ isCata = true, hasGuildBank = true }), "Cataclysm Classic")
      assert.are.same({ "Trade", "Bank", "Vendor", "Mail", "AuctionHouse", "GuildBank", "Character" },
        listed({ isBCC = true, hasGuildBank = true }), "TBC Classic")
      assert.are.same({ "Trade", "Bank", "Vendor", "Mail", "AuctionHouse", "Character" }, listed({ isClassic = true }),
        "Classic Era")
    end)

    -- Asked: "all the enable/disable toggles in general need to move to a general tab in each respective bag menu", and
    -- "every appearance -> size option needs to become per-bag, and move to a size tab in each respective bag".
    it("gives every bag its general settings, layout, size, items and categories, bound to it", function()
      local page = pages:Get("bank")
      assert.are.equal(const.BAG_KIND.BANK, page.bag.kind)
      assert.are.same({
        { "General", "Bank Window", { "enableBankBags" } },
        { "General", "Warbank", { "bankAutoDepositReagents" } },
        { "Layout", "Order", { "sectionOrder", "itemOrder", "itemOrderThen", "itemOrderLast" } },
        { "Layout", "Sections [next]", { "sectionColumns", "sectionCompact", "sectionGap", "sectionFill", "sectionSpan",
          "sectionWideRows" } },
        { "Layout", "Tabs", { "enableGroups", "hideEmptyGroups" } },
        { "Layout", "Slots", { "showFreeSpace", "showAllFreeSpace", "preserveGaps" } },
        { "Layout", "Header [next]", { "nextSortButton" } },
        { "Layout", "Window [classic]", { "resizableWindow", "snapToContent", "itemsPerRow", "columns", "opacity",
          "scale" } },
        { "Layout", "Sections [classic]", { "fullSectionNames" } },
        { "Size", "Size", { "nextIconScale", "nextBagScale", "nextAutosize", "nextFitNamesWhileOpen" } },
        { "Items", "Item Level", { "itemLevel", "itemLevelColor", "keystoneLevel" } },
        { "Items", "Quality", { "glowIntensity" } },
        { "Items", "Stacking", { "markRecentItems", "mergeStacks", "mergeUnstackable", "dontMergePartial",
          "dontMergeTransmog", "unmergeAtShop" } },
        { "Categories", "Automatic", { "filterEquipmentLocation", "filterExpansion", "filterGearSet",
          "filterRecentItems", "filterTradeSkill", "filterType", "filterSubtype" } },
        { "Order", "Category Order", { "Category Order" } },
      }, idsOf(page))
      local tabs = {}
      for _, tab in ipairs(page.tabs) do
        table.insert(tabs, tab.id .. (tab.design and (" [" .. tab.design .. "]") or ""))
      end
      assert.are.same({ "general", "layout", "size [next]", "items", "categories", "order" }, tabs)
    end)

    -- The backpack is always BetterBags' (it has no switch to leave it to Blizzard), so it has no General tab; the guild
    -- bank's has Enable Guild Bank Window.
    it("gives the guild bank its switch on its General tab, and the backpack none", function()
      local tabs = {}
      for _, tab in ipairs(pages:Get("backpack").tabs) do table.insert(tabs, tab.id) end
      assert.are.same({ "layout", "size", "items", "categories", "order" }, tabs)
      local guild = idsOf(pages:Get("guild"))
      assert.are.same({ "General", "Guild Bank Window", { "nextGuildBank" } }, guild[1])
      assert.are.same({ "Size", "Size", { "nextIconScale", "nextBagScale", "nextAutosize", "nextFitNamesWhileOpen" } },
        guild[9])
    end)

    -- Issue #202: keystones are retail's (Mythic+), so Show Keystone Level shows on retail only.
    it("shows Show Keystone Level on retail only", function()
      local row
      for _, tab in ipairs(pages:Get("backpack").tabs) do
        for _, section in ipairs(pages:Sections(tab)) do
          for _, r in ipairs(section.rows) do
            if r.setting == "keystoneLevel" then row = r end
          end
        end
      end
      override(addon, "isRetail", true)
      assert.is_false(row.hidden())
      addon.isRetail = false
      assert.is_true(row.hidden())
    end)

    it("turns a bag's fill order and wide sections on and off as its columns change", function()
      local columns = 1
      override(db, "GetNextSectionColumns", function() return columns end)
      override(db, "GetNextSectionFill", function() return "across" end)
      override(db, "GetNextSectionSpan", function() return true end)
      for _, name in ipairs({ "GetSectionSortType", "GetBagView", "GetGroupsEnabled",
        "GetHideEmptyGroups", "GetShowAllFreeSpace", "GetShowFreeSpace", "GetPreserveItemGaps" }) do
        override(db, name, function() return 1 end)
      end
      override(db, "GetItemOrder", function() return { "quality" } end)
      design = "next"
      settings:Open("backpack", "layout")
      content:OnEnable()
      local fill, span = rowTitled("Fill Order"), rowTitled("Wide Sections Span Columns")
      local limit = rowTitled("Wide Column Limit")
      assert.is_false(limit.control.track:IsEnabled())
      assert.is_false(fill.control.frame:IsEnabled())
      assert.is_false(span.control.frame:IsEnabled())
      columns = 2
      handlers["next/SectionColumnsChanged"](nil, 0)
      assert.is_true(fill.control.frame:IsEnabled())
      assert.is_true(span.control.frame:IsEnabled())
      assert.is_true(limit.control.track:IsEnabled())
    end)

    -- Issue #1393: Show All Free Space Slots has no section to draw its slots in while the bag's Free Space is hidden.
    it("disables Show All Free Space Slots while the bag's Free Space is hidden, and enables it again", function()
      local shown = { [0] = true, [1] = true, [2] = true }
      override(db, "GetShowFreeSpace", function(_, kind) return shown[kind] end)
      override(db, "SetShowFreeSpace", function(_, kind, value) shown[kind] = value end)
      for _, name in ipairs({ "GetSectionSortType", "GetBagView", "GetGroupsEnabled",
        "GetHideEmptyGroups", "GetShowAllFreeSpace", "GetPreserveItemGaps" }) do
        override(db, name, function() return 1 end)
      end
      override(db, "GetItemOrder", function() return { "quality" } end)
      settings:Open("backpack", "layout")
      local free, all = rowTitled("Show Free Space"), rowTitled("Show All Free Space Slots")
      assert.is_true(free.control:GetChecked())
      assert.is_true(all.control.frame:IsEnabled())
      free.control.frame:GetScript("OnClick")(free.control.frame, "LeftButton")
      assert.is_false(shown[const.BAG_KIND.BACKPACK])
      assert.is_true(shown[const.BAG_KIND.BANK], "the bank's stays")
      assert.is_false(all.control.frame:IsEnabled())
      free.control.frame:GetScript("OnClick")(free.control.frame, "LeftButton")
      assert.is_true(shown[const.BAG_KIND.BACKPACK])
      assert.is_true(all.control.frame:IsEnabled())
    end)

    it("orders the categories on a bag's Order tab, bound to it, the tab beside Categories", function()
      local made
      local manager = addon:GetModule("NextSettingsBagCategories")
      override(manager, "Create", function(_, parent, windowFrame, bag)
        made = { parent = parent, owner = windowFrame, bag = bag }
        return addon:GetModule("NextSettingsRows"):CreateText(parent, "manager")
      end)
      for _, name in ipairs({ "GetCategoryFilters" }) do
        override(db, name, function() return {} end)
      end
      local tabs = {}
      for _, tab in ipairs(pages:Get("bank").tabs) do
        table.insert(tabs, tab.id)
      end
      assert.are.same({ "general", "layout", "size", "items", "categories", "order" }, tabs)
      settings:Open("bank", "categories")
      assert.is_nil(made, "not on the Categories tab")
      settings:Open("bank", "order")
      assert.are.equal(settings.frame, made.owner)
      assert.are.equal(const.BAG_KIND.BANK, made.bag.kind)
    end)

    it("makes the list the whole of the Order tab, its section's title hidden", function()
      local sections = pages:Sections(pages:Get("bank").tabs[6])
      assert.are.equal(1, #sections)
      assert.is_true(sections[1].titleHidden())
      assert.are.equal(1, #sections[1].rows)
    end)

    it("is found by the words a player would look for it by", function()
      local row = pages:Sections(pages:Get("bank").tabs[6])[1].rows[1]
      local words = {}
      for _, word in ipairs(row.keywords) do
        words[word] = true
      end
      assert.is_true(words.order and words.pin and words.pinned and words.categories)
      assert.is_nil(words.used, "whether a bag uses a category is the Categories page's")
    end)

    it("names only settings the catalog has, for the page's bag; the classic bags' own only for them", function()
      local classicOnly = { bagFading = true, animateItemMovement = true, fullSectionNames = true,
        resizableWindow = true, snapToContent = true, itemsPerRow = true, columns = true, opacity = true, scale = true }
      local nextOnly = { nextIconScale = true, nextBagScale = true, nextAutosize = true, nextFitNamesWhileOpen = true,
        nextSortButton = true, nextSparkles = true,
        nextTitleCloud = true, nextOrnamentMotion = true, nextGlitch = true,
        nextRain = true, nextShatter = true, nextSnow = true, nextSmoke = true, nextBats = true, nextBeam = true,
        nextPaper = true, nextStopMotion = true, nextGlassRain = true, nextLightning = true, nextSheen = true,
        nextGlassTint = true, nextVendor = true, nextGuildBank = true,
        nextCurrencyCapBars = true, nextCurrencyGains = true, nextCurrencyHideEmpty = true,
        nextCurrencyItemsEverywhere = true, nextCurrencyTracker = true, nextCurrencyLayout = true,
        nextCurrencyScale = true, nextCurrencyBackground = true, nextCurrencyHideInCombat = true,
        nextCurrencyGrow = true, nextFoodDrinkBar = true, nextFoodDrinkPick = true, nextFoodDrinkConjuredFirst = true,
        nextFoodDrinkLayout = true,
        nextFoodDrinkGrow = true, nextFoodDrinkScale = true, nextFoodDrinkBackground = true,
        nextFoodDrinkHideInCombat = true, sectionGap = true }
      addon.hasGuildBank = true
      content:Init()
      local named = 0
      for _, page in ipairs(pages.list) do
        for _, tab in ipairs(page.tabs) do
          for _, section in ipairs(pages:Sections(tab)) do
            for _, row in ipairs(section.rows) do
              if row.setting then
                named = named + 1
                if classicOnly[row.setting] then
                  assert.are.equal("classic", row.design or section.design, row.setting)
                end
                if nextOnly[row.setting] then
                  assert.are.equal("next", row.design or section.design or tab.design or page.design, row.setting)
                end
                if catalog:Has(row.setting, page.bag) then
                  assert.has_no.errors(function() catalog:Get(row.setting, page.bag) end, row.setting)
                elseif row.setting == "keystoneLevel" then
                  -- The guild bank takes no bound item, so never a keystone (issue #202).
                  assert.are.equal(const.BAG_KIND.GUILD, page.bag.kind, "only the guild bank has no Show Keystone Level")
                elseif row.setting == "hideEmptyGroups" then
                  -- The guild bank's tabs are its own, never groups (#1321).
                  assert.are.equal(const.BAG_KIND.GUILD, page.bag.kind, "only the guild bank has no Hide Empty Groups")
                elseif row.setting == "nextSortButton" then
                  -- The guild bank's header has no sort button (#1342).
                  assert.are.equal(const.BAG_KIND.GUILD, page.bag.kind, "only the guild bank has no Sort Button")
                else
                  assert.are.equal("enableGroups", row.setting, "only Enable Groups is a backpack's alone")
                end
              end
            end
          end
        end
      end
      -- The general pages' 40 (Character Panel the latest, #1378, after the ten Interactions; the Animation tab's Title
      -- Shimmer gone with the point glow, Braid and Title Ribbon with chaining;
      -- Quest Items in Quest Section the latest before, quest-items.md; the ten Interactions before it,
      -- interaction-bags.md; Enable QuickFind Integration, #1262;
      -- Enable Bank Bags, Enable Vendor Window and Enable Guild Bank Window moved to their bags, and the Size tab's four to
      -- every bag), the Currencies page's 10 (currency.md §6), the Food & Drink page's 8 (Conjured Items First the latest,
      -- #1379; food-drink.md §5), each bag's 44
      -- (Sort Button the latest added, #1342, which the guild bank's page lists and its catalog leaves out; Flash Stacks
      -- gone, #1350; Show Free Space before Sort Button, #1393; Then By and And Then By before it, #108; Hide Empty Groups
      -- before them, #1321;
      -- Gap Between Sections before it,
      -- next-columns.md §7c; its Size tab's four before that, Show Keystone Level before them, #202), the bank's and the
      -- guild bank's switch on their General tabs, the bank's Include Tradeable Reagents beside its switch (#750,
      -- warbank-deposit.md), and the vendor's 6 (its switch, Hide Known Items beside it, #1387, and its Size tab).
      assert.are.equal(40 + 10 + 8 + 3 * 44 + 2 + 1 + 6, named)
    end)

    -- The Food & Drink bar's options (food-drink.md §5): a page of their own after Currencies, BetterBags Next only.
    it("puts the Food & Drink bar's options on a page of their own after Currencies, for BetterBags Next", function()
      content:Init()
      local ids = {}
      for _, page in ipairs(pages.list) do
        table.insert(ids, page.id)
      end
      local at
      for i, id in ipairs(ids) do
        if id == "fooddrink" then at = i end
      end
      assert.is_not_nil(at)
      assert.are.equal("currencies", ids[at - 1])
      local page = pages:Get("fooddrink")
      assert.are.equal("next", page.design)
      assert.are.equal(1, #page.tabs)
      assert.are.equal("display", page.tabs[1].id)
      local settingsShown = {}
      for _, section in ipairs(pages:Sections(page.tabs[1])) do
        for _, row in ipairs(section.rows) do
          table.insert(settingsShown, row.setting)
        end
      end
      assert.are.same({ "nextFoodDrinkBar", "nextFoodDrinkPick", "nextFoodDrinkConjuredFirst", "nextFoodDrinkLayout",
        "nextFoodDrinkGrow", "nextFoodDrinkScale", "nextFoodDrinkBackground", "nextFoodDrinkHideInCombat" }, settingsShown)
    end)

    -- The bank's Tabs hold its own Hide Empty Groups (#1321), never the backpack's Enable Groups.
    -- The bank has a sort button only where the client can sort the bank (#1342, NextBank:CanSort): elsewhere its Sort
    -- Button row is left out, and the Header section with it.
    it("shows the bank's Sort Button only where the client can sort the bank", function()
      for _, name in ipairs({ "GetSectionSortType", "GetBagView", "GetGroupsEnabled",
        "GetHideEmptyGroups", "GetShowAllFreeSpace", "GetShowFreeSpace", "GetPreserveItemGaps" }) do
        override(db, name, function() return 1 end)
      end
      override(db, "GetItemOrder", function() return { "quality" } end)
      local bank, backpack = { name = "Bank", kind = const.BAG_KIND.BANK }, { name = "Backpack", kind = const.BAG_KIND.BACKPACK }
      assert.is_true(pages:ShowsSetting("nextSortButton", bank))
      override(nextBankModule, "CanSort", function() return false end)
      assert.is_false(pages:ShowsSetting("nextSortButton", bank))
      assert.is_true(pages:ShowsSetting("nextSortButton", backpack), "the backpack's stays")
      -- A section whose rows are all hidden is left out as the page is laid out (NextSettingsPage).
      settings:Open("bank", "layout")
      local header = settings.page.sections[#settings.page.sections]
      assert.are.equal("Header", header.title)
      assert.are.equal(1, #header.rows)
      assert.is_true(header.rows[1].hidden())
    end)

    it("shows the bank's Layout without the backpack's Enable Groups, with its own Hide Empty Groups", function()
      for _, name in ipairs({ "GetSectionSortType", "GetBagView", "GetGroupsEnabled",
        "GetHideEmptyGroups", "GetShowAllFreeSpace", "GetShowFreeSpace", "GetPreserveItemGaps" }) do
        override(db, name, function() return 1 end)
      end
      override(db, "GetItemOrder", function() return { "quality" } end)
      settings:Open("bank", "layout")
      local sections = {}
      for _, section in ipairs(settings.page.sections) do table.insert(sections, section.title) end
      assert.are.same({ "Order", "Sections", "Tabs", "Slots", "Header" }, sections)
      assert.is_nil(rowTitled("Enable Groups"))
      assert.is_not_nil(rowTitled("Hide Empty Groups"))
      settings:Open("backpack", "layout")
      assert.is_not_nil(rowTitled("Enable Groups"))
      assert.is_not_nil(rowTitled("Hide Empty Groups"))
    end)

    -- Asked: rows and columns in the classic bags' Layout, and not in BetterBags Next's.
    it("shows a bag's window, rows and columns in the classic bags' Layout only", function()
      for _, name in ipairs({ "GetSectionSortType", "GetBagView", "GetGroupsEnabled",
        "GetHideEmptyGroups", "GetShowAllFreeSpace", "GetShowFreeSpace", "GetPreserveItemGaps", "GetBagSnapToContent",
        "GetShowFullSectionNames" }) do
        override(db, name, function() return 1 end)
      end
      override(db, "GetItemOrder", function() return { "quality" } end)
      override(db, "GetBagSizeMode", function() return "content" end)
      override(db, "GetBagSizeInfo", function() return { itemsPerRow = 7, columnCount = 2, opacity = 100, scale = 100 } end)
      settings:Open("bank", "layout")
      assert.is_nil(rowTitled("Items Per Row"))
      assert.is_nil(rowTitled("Columns"))
      settings:Close()
      tween:Step(1)
      design = "classic"
      settings:Open("bank", "layout")
      local sections = {}
      for _, section in ipairs(settings.page.sections) do table.insert(sections, section.title) end
      assert.are.same({ "Order", "Tabs", "Slots", "Window", "Sections" }, sections)
      assert.are.equal(7, rowTitled("Items Per Row").control:GetValue())
      assert.are.equal(2, rowTitled("Columns").control:GetValue())
    end)
  end)

  describe("Appearance", function()
    before_each(function()
      override(sonata, "GetThemes", function() return {} end)
      override(sonata, "IsAvailable", function() return true end)
      override(sonata, "IsSelectable", function() return true end)
      override(sonata, "GetSavedThemeKey", function() return "Default" end)
      override(sonata, "GetCurrentThemeKey", function() return "Default" end)
      override(sonata, "RestoreSavedTheme", function() end)
    end)

    local function shownTabIds()
      local ids = {}
      for _, tab in ipairs(pages:ShownTabs(pages:Get("appearance"))) do table.insert(ids, tab.id) end
      return ids
    end

    -- Asked: no classic (item button) themes while BetterBags Next is in use.
    it("picks BetterBags Next's theme alone while Next is in use", function()
      settings:Open("appearance")
      assert.are.equal("theme", settings.tabId)
      render:Flush()
      -- A glass theme's tint is left out with Default in use.
      local rows = {}
      for _, row in ipairs(rowsShown()) do
        if row.frame:IsShown() then table.insert(rows, row) end
      end
      assert.are.equal(1, #rows)
      assert.are.equal(sonataNext, rows[1].engine)
      assert.are.equal("Theme", settings.page.sections[1].title)
    end)

    it("picks the bags' theme, then this window's, for the classic bags", function()
      design = "classic"
      settings:Open("appearance")
      local rows = rowsShown()
      assert.are.equal(2, #rows)
      assert.are.equal(sonata, rows[1].engine)
      assert.are.equal(sonataNext, rows[2].engine)
      assert.are.same({ "Bag Theme", "Settings Window" }, { settings.page.sections[1].title, settings.page.sections[2].title })
    end)

    -- The Size tab was Appearance's (asked: "make 'Theme' here a tab, and add a tab for 'Size'", docs/next-appearance-size.md)
    -- until each bag had its own (asked: "every appearance -> size option needs to become per-bag, and move to a size tab
    -- in each respective bag, and remove Size from the Appearance menu").
    it("has a Theme tab and, with BetterBags Next, an Animation tab, and no Size tab", function()
      assert.are.same({ "theme", "animation" }, shownTabIds())
      settings:Open("appearance", "size")
      assert.are.equal("theme", settings.tabId, "no Size tab to open")
    end)

    -- Each bag's Size tab shows its own Icon Scale, Bag Scale, Autosize and Fit Names While Open, and writes its own.
    it("shows each bag's Size tab with its own values, and writes that bag's", function()
      local scales = { [const.BAG_KIND.BACKPACK] = 120, [const.BAG_KIND.UNDEFINED] = 85 }
      local written = {}
      override(db, "GetNextIconScale", function(_, kind) return scales[kind] end)
      override(db, "SetNextIconScale", function(_, kind, value) written[#written + 1] = { kind, value } end)
      override(db, "GetNextBagScale", function(_, kind) return kind == const.BAG_KIND.UNDEFINED and 70 or 100 end)
      override(db, "GetNextAutosize", function(_, kind) return kind ~= const.BAG_KIND.UNDEFINED end)
      override(db, "GetNextFitNamesWhileOpen", function(_, kind) return kind == const.BAG_KIND.UNDEFINED end)
      settings:Open("backpack", "size")
      assert.are.equal("size", settings.tabId)
      local titles = {}
      for _, row in ipairs(rowsShown()) do table.insert(titles, row.label:GetText()) end
      assert.are.same({ "Icon Scale", "Bag Scale", "Autosize", "Fit Names While Open" }, titles)
      assert.are.equal(120, rowTitled("Icon Scale").control:GetValue())
      assert.is_true(rowTitled("Autosize").control:GetChecked())
      assert.is_false(rowTitled("Fit Names While Open").control:GetChecked())
      settings:Open("vendor", "size")
      assert.are.equal(85, rowTitled("Icon Scale").control:GetValue())
      assert.are.equal(70, rowTitled("Bag Scale").control:GetValue())
      assert.is_false(rowTitled("Autosize").control:GetChecked(), "the vendor's")
      assert.is_true(rowTitled("Fit Names While Open").control:GetChecked())
      rowTitled("Icon Scale").option.set(addon:GetModule("Context"):New("spec"), 110)
      assert.are.same({ { const.BAG_KIND.UNDEFINED, 110 } }, written)
    end)

    it("has only the Theme tab with the classic bags, which size themselves on each bag's page", function()
      design = "classic"
      assert.are.same({ "theme" }, shownTabIds())
      settings:Open("appearance", "size")
      assert.are.equal("theme", settings.tabId)
      assert.is_false(settings.tabs.frame:IsShown())
      override(db, "GetMaxItemLevel", function() return 100 end)
      settings:Search(addon:GetModule("Context"):New("spec"), "icon scale")
      assert.are.same({}, settings.page.sections, "no Size tab to find")
    end)

    -- Asked: "we need a way to disable sparkles etc on any theme ... a new option under appearance with a new tab",
    -- then: "title it 'Animation'". A switch per effect, each on until turned off (next-themes.md §20).
    it("has an Animation tab with BetterBags Next, a switch per effect showing whether it is on", function()
      local on = { sparkles = true, titleCloud = true, ornaments = false,
        glitch = true, rain = false, shatter = true, snow = false, smoke = true, bats = false, beam = true,
        paper = true, stopMotion = false, glassRain = true, lightning = false, sheen = true }
      override(db, "GetNextAnimation", function(_, name) return on[name] end)
      settings:Open("appearance", "animation")
      assert.are.equal("animation", settings.tabId)
      assert.are.equal("Effects", settings.page.sections[1].title)
      local titles = {}
      for _, row in ipairs(rowsShown()) do table.insert(titles, row.label:GetText()) end
      assert.are.same({ "Sparkles", "Title Cloud", "Moving Ornaments",
        "Glitch Effects", "Data Rain", "Ice Shatter", "Snow, Leaves and Stars", "Smoke Puff", "Bats", "Transporter",
        "Paper Folding", "Stop Motion", "Rain on Glass", "Lightning", "Glass Sheen" },
        titles)
      assert.is_true(rowTitled("Rain on Glass").control:GetChecked())
      assert.is_false(rowTitled("Lightning").control:GetChecked())
      assert.is_true(rowTitled("Glass Sheen").control:GetChecked())
      assert.is_true(rowTitled("Sparkles").control:GetChecked())
      assert.is_false(rowTitled("Moving Ornaments").control:GetChecked())
      assert.is_true(rowTitled("Glitch Effects").control:GetChecked())
      assert.is_false(rowTitled("Data Rain").control:GetChecked())
      assert.is_true(rowTitled("Ice Shatter").control:GetChecked())
      assert.is_false(rowTitled("Snow, Leaves and Stars").control:GetChecked())
      assert.is_true(rowTitled("Smoke Puff").control:GetChecked())
      assert.is_false(rowTitled("Bats").control:GetChecked())
      assert.is_true(rowTitled("Transporter").control:GetChecked())
      assert.is_true(rowTitled("Paper Folding").control:GetChecked())
      assert.is_false(rowTitled("Stop Motion").control:GetChecked())
    end)

    -- Asked, of a glass theme: "let's let people adjust the tint strength". A section of the Theme tab, shown only while
    -- the theme in use (or previewed) is glass: on any other theme the slider would do nothing.
    it("shows Glass Tint on the Theme tab only while a glass theme is in use", function()
      override(db, "GetNextGlassTint", function() return 60 end)
      local glassy = false
      override(sonataNext, "GetCurrentTheme", function()
        return { Panel = glassy and { Glass = { Tint = { Color = "White", Strength = 0.6 } } } or {} }
      end)
      local function shown()
        render:Flush()
        local row = rowTitled("Glass Tint")
        return row ~= nil and row.frame:IsShown()
      end
      settings:Open("appearance", "theme")
      assert.is_false(shown(), "left out with no glass theme in use")
      glassy = true
      settings:Open("appearance", "theme")
      assert.is_true(shown(), "shown with a glass theme in use")
      glassy = false
      settings:Open("appearance", "theme")
      assert.is_false(shown())
    end)

    it("has no Animation tab with the classic bags, and finds the switches with BetterBags Next", function()
      override(db, "GetMaxItemLevel", function() return 100 end)
      override(db, "GetNextAnimation", function() return true end)
      design = "classic"
      settings:Open("appearance")
      settings:Search(addon:GetModule("Context"):New("spec"), "sparkles")
      assert.are.same({}, settings.page.sections, "nothing to find for the classic bags")
      design = "next"
      settings:Open("appearance")
      settings:Search(addon:GetModule("Context"):New("spec"), "sparkles")
      assert.are.equal("Appearance > Animation", settings.page.sections[1].title)
    end)

    it("finds each bag's Icon Scale with BetterBags Next", function()
      override(db, "GetMaxItemLevel", function() return 100 end)
      override(db, "GetNextIconScale", function() return 100 end)
      override(db, "GetNextBagScale", function() return 100 end)
      -- Its search box is in the window.
      settings:Open("appearance")
      settings:Search(addon:GetModule("Context"):New("spec"), "icon scale")
      local found = {}
      for _, section in ipairs(settings.page.sections) do table.insert(found, section.title) end
      assert.are.same({ "Backpack > Size", "Bank > Size", "Vendor > Size" }, found)
    end)
  end)

  describe("Item Colors", function()
    local colors

    before_each(function()
      colors = {
        low = { red = 0.6, green = 0.6, blue = 0.6, alpha = 1 }, mid = { red = 1, green = 1, blue = 1, alpha = 1 },
        high = { red = 0, green = 0.55, blue = 0.87, alpha = 1 }, max = { red = 1, green = 0.5, blue = 0, alpha = 1 },
      }
      override(db, "GetMaxItemLevel", function() return 100 end)
      override(db, "GetItemLevelColors", function() return colors end)
      override(db, "SetItemLevelColor", function(_, key, color) colors[key] = color end)
      override(db, "ResetItemLevelColors", function() table.insert(calls, { "ResetItemLevelColors" })
        colors.low = { red = 0.1, green = 0.1, blue = 0.1, alpha = 1 } end)
      override(db, "ResetMaxItemLevel", call("ResetMaxItemLevel"))
      ColorPickerFrame:Hide()
    end)

    it("names each color with its range of item levels, from the highest seen", function()
      settings:Open("itemcolors")
      assert.is_not_nil(rowTitled("Low Item Level Color (1-60)"))
      assert.is_not_nil(rowTitled("Mid Item Level Color (61-85)"))
      assert.is_not_nil(rowTitled("High Item Level Color (86-99)"))
      assert.is_not_nil(rowTitled("Max Item Level Color (100+)"))
      assert.are.same({ 0, 0.55, 0.87, 1 }, rowTitled("High Item Level Color (86-99)").control:GetColor())
    end)

    it("saves a color picked and has the buttons show it; cancelling puts the saved one back too", function()
      settings:Open("itemcolors")
      local row = rowTitled("Low Item Level Color (1-60)")
      click(row.control)
      ColorPickerFrame:_Pick(0.2, 0.3, 0.4, 0.5)
      assert.are.same({ red = 0.2, green = 0.3, blue = 0.4, alpha = 0.5 }, colors.low)
      assert.are.same({ "itemLevel/MaxChanged", 100 }, sent[#sent])
      ColorPickerFrame:_Cancel()
      assert.are.same({ red = 0.6, green = 0.6, blue = 0.6, alpha = 1 }, colors.low)
    end)

    it("resets the colors and the highest item level seen", function()
      settings:Open("itemcolors")
      click(button("Reset Colors"))
      assert.are.same({ "ResetItemLevelColors" }, calls[1])
      assert.are.same({ "itemLevel/MaxChanged", 100 }, sent[#sent])
      assert.are.same({ 0.1, 0.1, 0.1, 1 }, rowTitled("Low Item Level Color (1-60)").control:GetColor())
      click(button("Reset Max Item Level"))
      assert.are.equal("ResetMaxItemLevel", calls[2][1])
    end)

    it("names the ranges again when the highest item level seen changes while it shows", function()
      settings:Open("itemcolors")
      content:OnEnable()
      override(db, "GetMaxItemLevel", function() return 200 end)
      handlers["itemLevel/MaxChanged"](nil, 200)
      assert.is_not_nil(rowTitled("Max Item Level Color (200+)"))
    end)
  end)

  describe("Profiles", function()
    local current, profiles

    before_each(function()
      current, profiles = "Raid", { "Default", "Raid" }
      override(db, "GetCurrentProfileName", function() return current end)
      override(db, "GetAvailableProfiles", function() return profiles end)
      override(db, "GetProfileCharacterCounts", function() return { Default = 2, Raid = 1, Unused = 0 } end)
      override(db, "SwitchToProfile", call("SwitchToProfile"))
      override(db, "CreateProfile", function(_, name)
        table.insert(calls, { "CreateProfile", name })
        if name == "Raid" then return false, "A profile with this name already exists" end
        return true, "ok"
      end)
      override(db, "CopyFromProfile", function(_, name) table.insert(calls, { "CopyFromProfile", name }) return true, "ok" end)
      override(db, "RenameProfile", function(_, a, b) table.insert(calls, { "RenameProfile", a, b }) return true, "ok" end)
      override(db, "DeleteProfile", function(_, name) table.insert(calls, { "DeleteProfile", name }) return true, "ok" end)
      override(db, "ResetCurrentProfile", call("ResetCurrentProfile"))
      settings:Open("profiles", "profiles")
    end)

    it("shows the active profile and how many characters use each", function()
      local row = rowTitled("Active Profile")
      assert.are.equal("Raid", row.control.text:GetText())
      local found = false
      for _, r in ipairs(rowsShown()) do
        if r.label and r.label:GetText() == "Characters: Default: 2 characters  |  Raid: 1 character" then found = true end
      end
      assert.is_true(found)
    end)

    it("asks before switching profiles, then switches and reloads", function()
      local row = rowTitled("Active Profile")
      click(row.control)
      local menuRows = nextMenu:Rows()
      menuRows[1].frame:GetScript("OnClick")(menuRows[1].frame, "LeftButton")
      assert.are.equal("Raid", row.control.text:GetText(), "still the active one until the reload")
      answer("Cancel")
      assert.are.same({}, calls)
      click(row.control)
      nextMenu:Rows()[1].frame:GetScript("OnClick")(nextMenu:Rows()[1].frame, "LeftButton")
      answer("Switch")
      assert.are.same({ { "SwitchToProfile", "Default" } }, calls)
      assert.are.equal(1, reloads)
    end)

    it("keeps asking while no name is given", function()
      click(button("New Profile"))
      nextDialog.input.frame:SetText("   ")
      answer("Create")
      assert.is_true(nextDialog:IsShown())
      assert.are.equal("Name the new profile:", nextDialog.text:GetText())
      assert.are.same({}, calls)
    end)

    it("makes a new profile and offers to switch to it, or says why it cannot", function()
      click(button("New Profile"))
      nextDialog.input.frame:SetText("Mythic")
      answer("Create")
      assert.are.same({ "CreateProfile", "Mythic" }, calls[1])
      answer("Switch")
      assert.are.same({ "SwitchToProfile", "Mythic" }, calls[2])
      assert.are.equal(1, reloads)
      click(button("New Profile"))
      nextDialog.input.frame:SetText("Raid")
      answer("Create")
      assert.are.equal("A profile with this name already exists", nextDialog.text:GetText())
    end)

    it("copies the active profile to a new one, then reloads", function()
      click(button("Copy Profile"))
      nextDialog.input.frame:SetText("Raid Copy")
      answer("Copy")
      assert.are.same({ { "CreateProfile", "Raid Copy" }, { "CopyFromProfile", "Raid" } }, calls)
      answer("Reload")
      assert.are.equal(1, reloads)
    end)

    it("renames the active profile, but never Default", function()
      click(button("Rename Profile"))
      assert.are.equal("Raid", nextDialog.input:GetText())
      nextDialog.input.frame:SetText("Heroic")
      answer("Rename")
      assert.are.same({ { "RenameProfile", "Raid", "Heroic" } }, calls)
      assert.are.equal(1, reloads)
      current = "Default"
      click(button("Rename Profile"))
      assert.are.equal("The Default profile cannot be renamed.", nextDialog.text:GetText())
    end)

    it("deletes the active profile after asking, switching to Default first, but never Default", function()
      click(button("Delete Profile"))
      answer("Delete")
      assert.are.same({ { "SwitchToProfile", "Default" }, { "DeleteProfile", "Raid" } }, calls)
      assert.are.equal(1, reloads)
      current = "Default"
      click(button("Delete Profile"))
      assert.are.equal("The Default profile cannot be deleted.", nextDialog.text:GetText())
    end)

    it("resets the active profile after asking", function()
      click(button("Reset to Defaults"))
      answer("Cancel")
      assert.are.same({}, calls)
      click(button("Reset to Defaults"))
      answer("Reset")
      assert.are.same({ { "ResetCurrentProfile" } }, calls)
      assert.are.equal(1, reloads)
    end)
  end)

  describe("Import / Export", function()
    local read, whole, done

    before_each(function()
      whole = { version = 3, customCategoryFilters = {} }
      read, done = { whole }, nil
      override(db, "ExportSettings", function() return "!BB:exported" end)
      override(db, "ReadImport", function(_, text)
        table.insert(calls, { "ReadImport", text })
        return read[1], read[2]
      end)
      override(db, "ApplyImport", function(_, data)
        table.insert(calls, { "ApplyImport", data })
        return true, "Category configuration imported successfully"
      end)
      override(addon:GetModule("NextSettingsCategories"), "AskImport", function(_, over, category, onImported)
        table.insert(calls, { "AskImport", over, category })
        done = onImported
      end)
      settings:Open("profiles", "transfer")
    end)

    it("exports the categories into its text area, selected to copy", function()
      click(button("Export Categories"))
      assert.are.equal("!BB:exported", content.exportArea.area:GetText())
      assert.is_true(content.exportArea.area.editBox:HasFocus())
    end)

    it("imports the categories pasted after asking, and offers to reload", function()
      content.importArea.area:SetText("!BB:pasted")
      click(button("Import Categories"))
      assert.are.same({ { "ReadImport", "!BB:pasted" } }, calls)
      answer("Import")
      assert.are.same({ { "ReadImport", "!BB:pasted" }, { "ApplyImport", whole } }, calls)
      assert.are.equal("", content.importArea.area:GetText())
      answer("Reload")
      assert.are.equal(1, reloads)
    end)

    it("says what is wrong, before asking anything: nothing pasted, or a string it cannot read", function()
      click(button("Import Categories"))
      assert.are.equal("Paste a category configuration string to import first.", nextDialog.text:GetText())
      answer("OK")
      read = { nil, "bad string" }
      content.importArea.area:SetText("junk")
      click(button("Import Categories"))
      assert.are.equal("The categories could not be imported: bad string", nextDialog.text:GetText())
      answer("OK")
      assert.are.same({ { "ReadImport", "junk" } }, calls)
      assert.are.equal("junk", content.importArea.area:GetText())
    end)

    -- #1250: a string of one category is added, as the Categories page asks.
    it("hands a string of one category to the Categories page, emptying the box once it is imported", function()
      local category = { name = "Herbs", itemList = {} }
      read = { { version = 3, category = category } }
      content.importArea.area:SetText("!BB2:one")
      click(button("Import Categories"))
      assert.are.same({ { "ReadImport", "!BB2:one" }, { "AskImport", settings.frame, category } }, calls)
      assert.are.equal("!BB2:one", content.importArea.area:GetText())
      done(nil, "Herbs")
      assert.are.equal("", content.importArea.area:GetText())
    end)
  end)

  -- Enable Vendor Window and Enable Guild Bank Window (#1262): BetterBags Next's, the guild bank's only on a client
  -- with one, as its page is.
  describe("the vendor and guild bank windows", function()
    -- What General's settings read (config/catalog.lua), as a fresh profile has them.
    before_each(function()
      local function per(value)
        return function() return value end
      end
      for name, value in pairs({
        GetNextEnabled = per(true), GetEnableBankBag = per(true), GetNextVendorEnabled = per(true),
        GetNextVendorHideKnown = per(false),
        GetNextGuildBankEnabled = per(true), GetShowBagButton = per(true), GetClampBagsToScreen = per(false),
        GetEnableBagFading = per(false), GetAnimateItemMovement = per(false), GetInBagSearch = per(true),
        GetEnterToMakeCategory = per(true), GetCategorySell = per(false), GetChangelogAutoOpen = per(true),
        GetQuestItemsInQuestSection = per(true),
        GetData = per({ profile = { newItemTime = 300 } }), GetInteractionBags = per("openClose"),
      }) do
        override(db, name, value)
      end
      override(addon:GetModule("Items"), "GetActiveUpgradeProvider", per("None"))
    end)

    -- shown says whether the page lays out the row titled so (a row its hidden function hides is made, not shown).
    local function shown(title)
      local row = rowTitled(title)
      return row ~= nil and row.frame:IsShown()
    end

    -- Asked: "all the enable/disable toggles in general need to move to a general tab in each respective bag menu".
    it("shows each bag's switch on its own page's General tab, and none on General", function()
      settings:Open("general")
      render:Flush()
      assert.is_false(shown("Enable Bank Bags"))
      assert.is_false(shown("Enable Vendor Window"))
      assert.is_false(shown("Enable Guild Bank Window"))
      settings:Open("bank", "general")
      render:Flush()
      assert.is_true(shown("Enable Bank Bags"))
      settings:Open("vendor", "general")
      render:Flush()
      assert.is_true(shown("Enable Vendor Window"))
      settings:Close()
      addon.hasGuildBank = true
      settings:Open("guild", "general")
      render:Flush()
      assert.are.equal("guild", settings.pageId)
      assert.is_true(shown("Enable Guild Bank Window"))
    end)

    -- The vendor's header button switches Hide Known Items (next-vendor.md §10b) while the page may show.
    it("shows Hide Known Items again when the vendor's button changes it while the window shows", function()
      local hide = false
      override(db, "GetNextVendorHideKnown", function() return hide end)
      settings:Open("vendor", "general")
      render:Flush()
      content:OnEnable()
      local row = rowTitled("Hide Known Items")
      assert.is_false(row.control:GetChecked())
      hide = true
      handlers["vendor/HideKnownChanged"](nil)
      assert.is_true(row.control:GetChecked())
    end)

    -- Hide Known Items (issue #1387): beside Enable Vendor Window, on the vendor's General tab only.
    it("shows Hide Known Items beside Enable Vendor Window, on the vendor's General tab only", function()
      settings:Open("general")
      render:Flush()
      assert.is_false(shown("Hide Known Items"))
      settings:Open("vendor", "general")
      render:Flush()
      assert.is_true(shown("Enable Vendor Window"))
      assert.is_true(shown("Hide Known Items"))
    end)

    it("shows only the bank's while the classic bags are in use, which leave vendors and the guild bank to Blizzard", function()
      design = "classic"
      addon.hasGuildBank = true
      settings:Open("bank", "general")
      render:Flush()
      assert.is_true(shown("Enable Bank Bags"))
      local listed = {}
      for _, page in ipairs(pages:List()) do listed[page.id] = true end
      assert.is_nil(listed.vendor)
      assert.is_nil(listed.guild)
    end)
  end)

  -- Blizzard's Include tradeable reagents checkbox under its Warbank (issue #750, warbank-deposit.md), on the bank's General
  -- tab beside its switch (asked, of BetterBags Next: "in the settings page"), for both designs: one settings window.
  describe("the Warbank's deposit", function()
    before_each(function()
      override(db, "GetEnableBankBag", function() return true end)
      override(_G, "_cvars", { bankAutoDepositReagents = "1" })
      override(addon, "hasWarbank", true)
    end)

    local function shown(title)
      local row = rowTitled(title)
      return row ~= nil and row.frame:IsShown()
    end

    local function shownTitles()
      local list = {}
      for _, title in ipairs(settings.page.titles) do
        if title:IsShown() then table.insert(list, title:GetText()) end
      end
      return list
    end

    it("switches the client's Include tradeable reagents from the bank's General tab, under Warbank", function()
      settings:Open("bank", "general")
      render:Flush()
      local row = rowTitled("Include Tradeable Reagents")
      assert.is_true(shown("Include Tradeable Reagents"))
      assert.is_true(row.control:GetChecked())
      assert.are.same({ "BANK WINDOW", "WARBANK" }, shownTitles())
      row.control.frame:GetScript("OnClick")(row.control.frame, "LeftButton")
      assert.are.equal("0", _G._cvars.bankAutoDepositReagents)
      settings:Close()
      design = "classic"
      settings:Open("bank", "general")
      render:Flush()
      assert.is_true(shown("Include Tradeable Reagents"), "the classic bags' too")
      assert.is_false(rowTitled("Include Tradeable Reagents").control:GetChecked())
    end)

    -- The classic bank's menu, Blizzard's own bank or the console may change the client's setting while the page shows.
    it("shows the client's setting again when it changes elsewhere while the window shows", function()
      settings:Open("bank", "general")
      render:Flush()
      content:OnEnable()
      local row = rowTitled("Include Tradeable Reagents")
      assert.is_true(row.control:GetChecked())
      -- As Events dispatches an event (core/events.lua): the context, the event's name, then what the client sent.
      _G._cvars.bankAutoDepositReagents = "0"
      handlers["CVAR_UPDATE"](nil, "CVAR_UPDATE", "bankAutoDepositReagents", "0")
      assert.is_false(row.control:GetChecked())
      _G._cvars.bankAutoDepositReagents = "1"
      handlers["CVAR_UPDATE"](nil, "CVAR_UPDATE", "someOtherCVar", "1")
      assert.is_false(row.control:GetChecked(), "another CVar shows nothing again")
    end)

    -- Without a Warbank the client keeps no such setting: GetCVarBool answers nil.
    it("leaves it out where there is no Warbank, its section's title too", function()
      addon.hasWarbank = false
      _G._cvars = {}
      settings:Open("bank", "general")
      render:Flush()
      assert.is_true(shown("Enable Bank Bags"))
      local row = rowTitled("Include Tradeable Reagents")
      assert.is_not_nil(row, "made, then left out")
      assert.is_false(row.frame:IsShown())
      assert.is_false(row.control:GetChecked())
      assert.are.same({ "BANK WINDOW" }, shownTitles())
    end)
  end)

  describe("QuickFind", function()
    -- Its switch is in its integration's page (asked: "quickfind integration toggle should be in it's integration
    -- entry"), first, then what the integration does.
    it("switches the integration first, then says what it does", function()
      local on = true
      override(db, "GetQuickFindEnabled", function() return on end)
      override(db, "SetQuickFindEnabled", function(_, value) on = value end)
      settings:Open("quickfind")
      assert.are.same({ "QuickFind", "How it works" }, (function()
        local titles = {}
        for _, section in ipairs(settings.page.sections) do table.insert(titles, section.title) end
        return titles
      end)())
      local row = rowsShown()[1]
      assert.are.equal("Enable QuickFind Integration", row.label:GetText())
      assert.is_true(row.control:GetChecked())
      assert.is_true(#rowsShown() >= 4)
      assert.is_true(rowsShown()[2].label:GetText():find("QuickFind") ~= nil)
    end)
  end)

  describe("a plugin's page", function()
    local state, handler

    local function plugin()
      state = { enabled = true, mode = "b", size = 5, name = "x", notes = "hi", color = { 1, 0, 0, 0.5 }, ran = 0 }
      handler = { info = {} }
      function handler:GetSize(info) table.insert(self.info, info) return state.size end
      function handler:SetSize(info, value) table.insert(self.info, info) state.size = value end
      return {
        enabled = { type = "toggle", name = "Enabled", desc = "Turns it on.", order = 1,
          get = function(info) assert.are.equal("enabled", info[#info]) return state.enabled end,
          set = function(_, value) state.enabled = value end },
        mode = { type = "select", name = "Mode", order = 2,
          values = { a = "Echo", b = "Delta", c = "Charlie", d = "Bravo", e = "Alpha" },
          get = function() return state.mode end, set = function(_, value) state.mode = value end },
        sorted = { type = "select", name = "Sorted", order = 2.5, values = { x = "Ex", y = "Why", z = "Zed" },
          sorting = { "z", "x", "y" }, get = function() return "x" end, set = function() end },
        hidden = { type = "toggle", name = "Hidden", hidden = true, get = function() return true end, set = function() end },
        run = { type = "execute", name = "Run", order = 3, func = function() state.ran = state.ran + 1 end },
        about = { type = "description", name = "Some words.", order = 0 },
        look = { type = "group", name = "Look", order = 10, handler = handler, get = "GetSize", set = "SetSize", args = {
          size = { type = "range", name = "Size", min = 1, max = 10, step = 1, order = 1 },
          tint = { type = "color", name = "Tint", hasAlpha = true, order = 2,
            get = function() return unpack(state.color) end,
            set = function(_, r, g, b, a) state.color = { r, g, b, a } end },
          label = { type = "input", name = "Label", order = 3, get = function() return state.name end,
            set = function(_, value) state.name = value end,
            validate = function(_, value) return value ~= "" or "Label: it needs a name" end },
          notes = { type = "input", name = "Notes", multiline = true, order = 4, get = function() return state.notes end,
            set = function(_, value) state.notes = value end },
          danger = { type = "execute", name = "Wipe", order = 5, confirm = true, confirmText = "Wipe everything?",
            func = function() state.ran = state.ran + 10 end },
        } },
      }
    end

    before_each(function()
      content:AddPlugin("Some Plugin", plugin())
      settings:Open("plugin:Some Plugin")
    end)

    it("is a page under Integrations, after QuickFind, a section per group in AceConfig's order", function()
      local page = pages:Get("plugin:Some Plugin")
      assert.are.equal("Integrations", page.group)
      local list = pages:List()
      assert.are.equal(page, list[#list])
      -- What is laid out: a hidden option (order 100, after Look) is left out, and its section with it.
      local titles = {}
      for _, title in ipairs(settings.page.titles) do
        if title:IsShown() then table.insert(titles, title:GetText()) end
      end
      assert.are.same({ "SOME PLUGIN", "LOOK" }, titles)
      local labels = {}
      for _, row in ipairs(settings.page.sections[1].rows) do
        if row.frame:IsShown() then
          table.insert(labels, row.label and row.label:GetText() or (row.buttons and row.buttons[1].label:GetText()))
        end
      end
      assert.are.same({ "Some words.", "Enabled", "Mode", "Sorted", "Run" }, labels, "by order")
      local hidden = rowTitled("Hidden")
      assert.is_false(hidden.frame:IsShown(), "hidden left out")
    end)

    it("reads and writes a toggle with AceConfig's info", function()
      local row = rowTitled("Enabled")
      assert.is_true(row.control:GetChecked())
      click(row.control)
      assert.is_false(state.enabled)
    end)

    it("shows a select's names and writes its keys", function()
      local row = rowTitled("Mode")
      assert.are.equal("Delta", row.control.text:GetText())
      click(row.control)
      local names = {}
      for _, r in ipairs(nextMenu:Rows()) do table.insert(names, r.label:GetText()) end
      assert.are.same({ "Echo", "Delta", "Charlie", "Bravo", "Alpha" }, names, "sorted by key, as AceConfig sorts them")
      nextMenu:Rows()[1].frame:GetScript("OnClick")(nextMenu:Rows()[1].frame, "LeftButton")
      assert.are.equal("a", state.mode)
    end)

    it("lists a select's names in its own sorting when it has one", function()
      local row = rowTitled("Sorted")
      click(row.control)
      local names = {}
      for _, r in ipairs(nextMenu:Rows()) do table.insert(names, r.label:GetText()) end
      assert.are.same({ "Zed", "Ex", "Why" }, names)
    end)

    it("calls a handler's methods named by a group, for its options", function()
      local row = rowTitled("Size")
      assert.are.equal(5, row.control:GetValue())
      row.control.value.frame:SetText("7")
      row.control.value.frame:GetScript("OnEnterPressed")(row.control.value.frame)
      assert.are.equal(7, state.size)
      local info = handler.info[#handler.info]
      assert.are.same({ "look", "size" }, { info[1], info[2] })
      assert.are.equal("range", info.type)
      assert.are.equal(handler, info.handler)
    end)

    it("reads and writes a color, with its alpha", function()
      local row = rowTitled("Tint")
      assert.are.same({ 1, 0, 0, 0.5 }, row.control:GetColor())
      click(row.control)
      ColorPickerFrame:_Pick(0, 1, 0, 0.25)
      assert.are.same({ 0, 1, 0, 0.25 }, state.color)
    end)

    it("refuses a value its validate rejects, saying why", function()
      local row = rowTitled("Label")
      row.control.frame:SetText("")
      row.control.frame:GetScript("OnEnterPressed")(row.control.frame)
      assert.are.equal("x", state.name)
      assert.are.equal("Label: it needs a name", nextDialog.text:GetText())
      answer("OK")
      assert.are.equal("x", row.control:GetText(), "the field shows the value again")
      row.control.frame:SetText("y")
      row.control.frame:GetScript("OnEnterPressed")(row.control.frame)
      assert.are.equal("y", state.name)
    end)

    it("writes a multi-line input when Accept is clicked", function()
      local area
      for _, row in ipairs(rowsShown()) do
        if row.area then area = row end
      end
      assert.are.equal("hi", area.area:GetText())
      area.area:SetText("new notes")
      click(button("Accept"))
      assert.are.equal("new notes", state.notes)
    end)

    it("runs an execute, asking first when it must be confirmed", function()
      click(button("Run"))
      assert.are.equal(1, state.ran)
      click(button("Wipe"))
      assert.are.equal("Wipe everything?", nextDialog.text:GetText())
      answer("Cancel")
      assert.are.equal(1, state.ran)
      click(button("Wipe"))
      answer("Accept")
      assert.are.equal(11, state.ran)
    end)

    it("takes an AceConfig group as well as its args", function()
      content:AddPlugin("Grouped", { type = "group", args = { on = { type = "toggle", name = "On",
        get = function() return true end, set = function() end } } })
      settings:Open("plugin:Grouped")
      assert.is_not_nil(rowTitled("On"))
    end)

    -- AceConfigDialog reads hidden, disabled and names again after every change. Real plugins rely on
    -- it: BetterBags_ImportExport shows its "Unknown Items" header, list and Recheck button only once an
    -- export found unknown items. The classic window ignored hidden; read once, they never showed.
    describe("what a plugin shows, hides and disables as it changes", function()
      local live

      local function shownTitles()
        local list = {}
        for _, title in ipairs(settings.page.titles) do
          if title:IsShown() then table.insert(list, title:GetText()) end
        end
        return list
      end

      local function rowWith(text)
        for _, row in ipairs(rowsShown()) do
          for _, b in ipairs(row.buttons or {}) do
            if b.label:GetText() == text then return row, b end
          end
        end
      end

      before_each(function()
        live = { errors = "", name = "Recheck Items", locked = true }
        local function unknown() return live.errors == "" end
        content:AddPlugin("Export", {
          export = { type = "execute", name = "Export", order = 1, func = function() live.errors = "1,2," end },
          errorsection = { type = "header", name = "Unknown Items", order = 2, hidden = unknown },
          errors = { type = "input", multiline = 3, name = "Items with no name", order = 3, hidden = unknown,
            get = function() return live.errors end, set = function() end },
          recheck = { type = "execute", name = function() return live.name end, order = 4, hidden = unknown,
            disabled = function() return live.locked end, func = function() live.ran = true end },
          gone = { type = "group", inline = true, name = "Gone", order = 5, hidden = true, args = {
            inner = { type = "toggle", name = "Inner", hidden = false, get = function() return true end,
              set = function() end },
            sub = { type = "group", inline = true, name = "Sub", hidden = false, args = {
              deep = { type = "toggle", name = "Deep", get = function() return true end, set = function() end },
            } },
          } },
          quiet = { type = "header", name = "Quiet Header", order = 6, hidden = true },
          after = { type = "toggle", name = "After Quiet", order = 7, get = function() return true end,
            set = function() end },
        })
        settings:Open("plugin:Export")
      end)

      it("shows what it hid once a change makes it shown", function()
        assert.are.same({ "EXPORT" }, shownTitles())
        assert.is_false((rowWith("Recheck Items")).frame:IsShown())
        local _, export = rowWith("Export")
        export.frame:GetScript("OnClick")(export.frame, "LeftButton")
        render:Flush()
        assert.are.same({ "EXPORT", "UNKNOWN ITEMS" }, shownTitles())
        assert.is_true((rowWith("Recheck Items")).frame:IsShown())
      end)

      it("never shows what is in a hidden group, whatever it says of itself", function()
        local _, export = rowWith("Export")
        export.frame:GetScript("OnClick")(export.frame, "LeftButton")
        render:Flush()
        for _, name in ipairs({ "Inner", "Deep" }) do
          local row = rowTitled(name)
          assert.is_false(row ~= nil and row.frame:IsShown(), name)
        end
        for _, title in ipairs(shownTitles()) do
          assert.are_not.equal("GONE", title)
          assert.are_not.equal("SUB", title)
        end
      end)

      -- A header is a line: hiding it hides the line, never the options after it (AceConfigDialog).
      it("hides only the line of a hidden header, not the options after it", function()
        assert.is_true(rowTitled("After Quiet").frame:IsShown())
        for _, title in ipairs(shownTitles()) do
          assert.are_not.equal("QUIET HEADER", title)
        end
      end)

      it("disables a button while the plugin says so, and names it as the plugin does now", function()
        local _, export = rowWith("Export")
        export.frame:GetScript("OnClick")(export.frame, "LeftButton")
        local _, recheck = rowWith("Recheck Items")
        assert.is_false(recheck.frame:IsEnabled())
        live.locked, live.name = false, "Check Again"
        settings:Refresh()
        assert.is_true(recheck.frame:IsEnabled())
        assert.are.equal("Check Again", recheck.label:GetText())
        recheck.frame:GetScript("OnClick")(recheck.frame, "LeftButton")
        assert.is_true(live.ran)
      end)
    end)
  end)

  -- BetterBags Next, pixel perfect (docs/next-pixel-perfect.md): every page and tab of the settings window,
  -- at rest, on whole screen pixels, on the reporter's window at 65% and 70%, a common screen at 64% and a
  -- large one at 115% (where the window scales itself down to fit), for both designs.
  describe("on the screen's pixels", function()
    local layout = dofile("spec/helpers/layout.lua")
    local pixel = addon:GetModule("NextPixel")
    local undo

    after_each(function()
      if undo then undo() undo = nil end
      settings:Close()
      for _ = 1, 3 do tween:Step(5) end
    end)

    local function settle()
      for _ = 1, 3 do
        tween:Step(5)
        render:Flush()
      end
    end

    local function offGrid()
      settle()
      return layout.PixelCheck(settings.frame, { owners = { settings = settings } })
    end

    -- Every setting the real catalog and panes read (config/catalog.lua, next/settings/*.lua), at
    -- core/constants.lua's defaults, so every page opens with what a fresh profile shows.
    before_each(function()
      local function per(value)
        return function() return value end
      end
      local stacking = { mergeStacks = true, mergeUnstackable = true, unmergeAtShop = true, dontMergePartial = false,
        dontMergeTransmog = false }
      local size = { columnCount = 2, itemsPerRow = 7, scale = 100, width = 700, height = 500, opacity = 89,
        sizeMode = "content", snapToContent = true }
      local filters = { Type = true, Subtype = false, Expansion = false, TradeSkill = false, RecentItems = true,
        GearSet = true, EquipmentLocation = true }
      local colors = { low = { red = 0.62, green = 0.62, blue = 0.62, alpha = 1 }, mid = { red = 1, green = 1, blue = 1, alpha = 1 },
        high = { red = 0, green = 0.55, blue = 0.87, alpha = 1 }, max = { red = 1, green = 0.5, blue = 0, alpha = 1 } }
      local profile = { newItemTime = 300 }
      for name, value in pairs({
        GetAnimateItemMovement = per(false), GetClampBagsToScreen = per(false), GetBagSizeInfo = per(size), GetBagSizeMode = per("content"),
        GetBagSnapToContent = per(true), GetBagView = per(2), GetCategoryFilters = per(filters),
        GetCategorySell = per(false), GetChangelogAutoOpen = per(true), GetCustomSectionSort = per({}),
        GetData = per({ profile = profile }), GetEnableBagFading = per(false), GetEnableBankBag = per(true),
        GetEnterToMakeCategory = per(true), GetGlowIntensity = per(60), GetGroupsEnabled = per(false),
        GetHideEmptyGroups = per(false),
        GetInBagSearch = per(true), GetItemLevelColors = per(colors), GetItemLevelOptions = per({ enabled = true, color = true }),
        GetItemOrder = per({ "quality" }), GetMarkRecentItems = per(false), GetMaxItemLevel = per(1), GetNextBagScale = per(100),
        GetNextEnabled = per(design == "next"), GetNextIconScale = per(100), GetNextFitNamesWhileOpen = per(false),
        GetNextAutosize = per(true), GetNextVendorEnabled = per(true), GetNextVendorHideKnown = per(false),
        GetNextGuildBankEnabled = per(true), GetNextSortButton = per(true),
        GetQuickFindEnabled = per(true), GetQuestItemsInQuestSection = per(true),
        GetPreserveItemGaps = per(true),
        GetSectionSortType = per(1), GetShowAllFreeSpace = per(false), GetShowFreeSpace = per(true),
        GetShowBagButton = per(true),
        GetShowFullSectionNames = per(false), GetStackingOptions = per(stacking),
        GetCurrentProfileName = per("Default"), GetAvailableProfiles = per({ "Default" }),
        GetProfileCharacterCounts = per({ Default = 1 }), GetInteractionBags = per("openClose"),
      }) do
        override(db, name, value)
      end
      local items = addon:GetModule("Items")
      override(items, "GetActiveUpgradeProvider", per("None"))
      -- Two categories: one of added items, one by a search rule (data/categories.lua's shapes).
      local cats = addon:GetModule("Categories")
      local categoryFilters = {
        Mats = { name = "Mats", itemList = { [2589] = true, [2592] = true }, enabled = { [0] = true, [1] = true },
          priority = 10 },
        Potions = { name = "Potions", itemList = {}, searchCategory = { query = "type = consumable" },
          enabled = { [0] = true, [1] = true }, priority = 20 },
      }
      override(cats, "GetOrder", per({ "Mats", "Potions" }))
      override(cats, "GetAllCategories", per(categoryFilters))
      override(cats, "GetCategoryByName", function(_, name) return categoryFilters[name] end)
      override(cats, "DoesCategoryExist", function(_, name) return categoryFilters[name] ~= nil end)
      override(cats, "GetMergedCategory", function(_, name)
        return { name = name, itemList = categoryFilters[name] and categoryFilters[name].itemList or {} }
      end)
      override(cats, "RuleOf", function(_, filter)
        return filter and filter.searchCategory and filter.searchCategory.query or nil
      end)
      override(cats, "GetIgnoredItems", per({}))
      override(cats, "IgnoresItem", per(false))
      -- The classic bags' themes (Sonata), for their picker on Appearance.
      local classicThemes = {
        Default = { Name = "Default", DisplayName = "Default", Description = "Blizzard's look." },
        SimpleDark = { Name = "SimpleDark", DisplayName = "Simple Dark", Description = "A dark, flat look." },
      }
      override(sonata, "GetThemes", per(classicThemes))
      override(sonata, "IsAvailable", per(true))
      override(sonata, "IsSelectable", per(true))
      override(sonata, "GetCurrentThemeKey", per("Default"))
      override(sonata, "GetSavedThemeKey", per("Default"))
      override(sonata, "RestoreSavedTheme", function() end)
      override(sonata, "ApplyTheme", function() end)
      -- A client with currencies (retail), for the classic bags' Currency page: Blizzard's list, a heading
      -- and two currencies (CurrencyConstantsDocumentation's CurrencyInfo fields).
      override(addon, "isRetail", true)
      local currencies = {
        { name = "Dungeon and Raid", isHeader = true, isHeaderExpanded = true },
        { name = "Valor", quantity = 1234, maxQuantity = 3000, iconFileID = 101, isShowInBackpack = true },
        { name = "Honor", quantity = 50, maxQuantity = 0, iconFileID = 102, isShowInBackpack = false },
      }
      override(_G, "C_CurrencyInfo", setmetatable({
        GetCurrencyListSize = function() return #currencies end,
        GetCurrencyListInfo = function(i) return currencies[i] end,
        ExpandCurrencyList = function() end,
        SetCurrencyBackpack = function() end,
      }, { __index = _G.C_CurrencyInfo }))
    end)

    for _, screen in ipairs({ { 3396, 1362, 0.65 }, { 3396, 1362, 0.70 }, { 1920, 1080, 0.64 }, { 2560, 1440, 1.15 } }) do
      for _, which in ipairs({ "next", "classic" }) do
        local name = string.format("%dx%d at %d%%, %s", screen[1], screen[2], screen[3] * 100, which)
        it("draws every page and tab on whole pixels, " .. name, function()
          design = which
          undo = layout.UseScreen(screen[1], screen[2], screen[3])
          local problems = {}
          local listed = {}
          for _, page in ipairs(pages:List()) do listed[page.id] = true end
          assert.are.equal(which == "classic", listed.currency == true, "the classic bags' Currency page")
          for _, page in ipairs(pages:List()) do
            for _, tab in ipairs(pages:ShownTabs(page)) do
              settings:Open(page.id, tab.id)
              for _, line in ipairs(offGrid()) do
                table.insert(problems, page.id .. "/" .. tab.id .. ": " .. line)
              end
              -- Scrolled partway: its content, and the list of pages.
              settings.scroll.scrollBox._scrollRange = pixel:Length(settings.frame, 517)
              settings.scroll.scrollBox:SetScrollPercentage(0.37, true)
              settings.navBox._scrollRange = pixel:Length(settings.frame, 83)
              settings.navBox:SetScrollPercentage(0.61, true)
              for _, line in ipairs(offGrid()) do
                table.insert(problems, page.id .. "/" .. tab.id .. " scrolled: " .. line)
              end
              settings.scroll.scrollBox._scrollRange, settings.navBox._scrollRange = nil, nil
              settings.scroll.scrollBox:SetScrollPercentage(0, true)
              settings.navBox:SetScrollPercentage(0, true)
            end
          end
          assert.are.same({}, problems)
        end)
      end

      -- Every kind of row it has: pinned, a leftover's Remove link, a note, a heading.
      it("draws a bag's Order tab on whole pixels with every kind of row, " .. screen[1] .. "x" .. screen[2], function()
        design = "next"
        undo = layout.UseScreen(screen[1], screen[2], screen[3])
        local pinned = { Armor = 1, Gone = 2 }
        override(addon:GetModule("Database"), "GetCustomSectionSort", function() return pinned end)
        local filters = addon:GetModule("Categories"):GetAllCategories()
        for i = 1, 20 do
          local name = "Spec " .. i
          filters[name] = { name = name, save = true, itemList = {},
            enabled = i % 2 == 0 and { [const.BAG_KIND.BACKPACK] = false } or nil }
        end
        settings:Open("backpack", "order")
        assert.are.same({}, offGrid())
        settings.scroll.scrollBox._scrollRange = pixel:Length(settings.frame, 517)
        settings.scroll.scrollBox:SetScrollPercentage(0.37, true)
        assert.are.same({}, offGrid(), "scrolled partway")
        settings.scroll.scrollBox._scrollRange = nil
        settings.scroll.scrollBox:SetScrollPercentage(0, true)
      end)
    end
  end)
end)
