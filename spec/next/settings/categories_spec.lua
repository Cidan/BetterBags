-- categories_spec.lua -- NextSettingsCategories (next/settings/categories.lua): the Categories page
-- (next-settings.md §5, category-lifecycle.md §6), where every category is defined once: one kind of
-- category (a rule, items added by hand, or both). Its list goes in the window's sidebar, the chosen
-- category's name and Rename/Delete in the header, and three tabs show it: Settings, Rule, Added Items.
-- The window (NextSettings) is stood in for: its Reselect is recorded and its content height given.
local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

local const = StubBetterBagsModule("Constants")
const.BAG_KIND = const.BAG_KIND or { UNDEFINED = -1, BACKPACK = 0, BANK = 1 }
const.BAG_KIND.GUILD = const.BAG_KIND.GUILD or 2
const.SEARCH_CATEGORY_GROUP_BY = const.SEARCH_CATEGORY_GROUP_BY or { NONE = 0, TYPE = 1, SUBTYPE = 2, EXPANSION = 3 }
const.BAG_VIEW = const.BAG_VIEW or { SECTION_GRID = 2, SECTION_ALL_BAGS = 4 }
const.ITEM_ORDER_KEY = const.ITEM_ORDER_KEY or {
  QUALITY = "quality", NAME = "name", ITEM_LEVEL = "itemLevel", UPGRADE_TRACK = "upgradeTrack",
  EQUIPMENT_SLOT = "equipmentSlot", ITEM_TYPE = "itemType", EXPANSION = "expansion", COUNT = "count",
  SELL_PRICE_STACK = "sellPriceStack", SELL_PRICE_EACH = "sellPriceEach",
}
const.DEFAULT_ITEM_ORDER = const.DEFAULT_ITEM_ORDER or { "quality" }

LoadBetterBagsModule("core/context.lua")
local L = StubBetterBagsModule("Localization")
L.G = L.G or function(_, key) return key end
local events = StubBetterBagsModule("Events")
local database = StubBetterBagsModule("Database")
local categories = StubBetterBagsModule("Categories")
local items = StubBetterBagsModule("Items")
local search = StubBetterBagsModule("Search")
local completion = StubBetterBagsModule("SearchCompletion")
local settings = StubBetterBagsModule("NextSettings")
-- The real parser: whether a typed rule parses is the parser's answer, never the Search stub's.
LoadBetterBagsModule("util/query.lua")
for _, m in ipairs({ { "Sort", "util/sort.lua" }, { "NextStyle", "next/style.lua" }, { "NextTween", "next/tween.lua" },
  { "NextFrameArt", "next/frameart.lua" }, { "NextFill", "next/fill.lua" }, { "NextControls", "next/controls/base.lua" }, { "NextScrollBar", "next/controls/scrollbar.lua" },
  { "NextButton", "next/controls/button.lua" }, { "NextToggle", "next/controls/toggle.lua" },
  { "NextInput", "next/controls/input.lua" }, { "NextMenu", "next/controls/menu.lua" },
  { "NextDropdown", "next/controls/dropdown.lua" }, { "NextSwatch", "next/controls/swatch.lua" },
  { "NextLift", "next/lift.lua" }, { "NextDialog", "next/controls/dialog.lua" }, { "NextItemGrid", "next/controls/itemgrid.lua" },
  { "NextListReorder", "next/settings/reorder.lua" },
  { "NextSettingsItemsTab", "next/settings/itemstab.lua" }, { "NextSettingsCategories", "next/settings/categories.lua" } }) do
  ResetModuleStub(m[1], m[2])
  LoadBetterBagsModule(m[2])
end

local editor = addon:GetModule("NextSettingsCategories")
local lift = addon:GetModule("NextLift")
local tween = addon:GetModule("NextTween")
local motion = addon:GetModule("Motion")
local nextDialog = addon:GetModule("NextDialog")
local nextMenu = addon:GetModule("NextMenu")
local controls = addon:GetModule("NextControls")
local context = addon:GetModule("Context")
local style = addon:GetModule("NextStyle")

local BACKPACK, BANK, GUILD = 0, 1, 2
local GOLD = { 1, 0.82, 0 }
local CONTENT_HEIGHT = 530

describe("NextSettingsCategories", function()
  local owner, filters, committed, sent, handlers, calls, saved, bags, matches, reselected, itemNames, refreshed, bagView

  local function override(tbl, key, value)
    table.insert(saved, { tbl, key, rawget(tbl, key) })
    tbl[key] = value
  end

  local function ctx()
    return context:New("spec")
  end

  local function click(b, mouse)
    b.frame:GetScript("OnClick")(b.frame, mouse or "LeftButton")
  end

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

  local function updates()
    local list = {}
    for _, call in ipairs(calls) do
      if call[1] == "UpdateCategory" then table.insert(list, call) end
    end
    return list
  end

  -- ids returns the item IDs of a grid's entries, in order.
  local function ids(grid)
    local list = {}
    for _, e in ipairs(grid.entries) do table.insert(list, e.itemID) end
    return list
  end

  local function entryOf(grid, itemID)
    for _, e in ipairs(grid.entries) do
      if e.itemID == itemID then return e end
    end
  end

  local function bagsFn()
    return bags
  end

  local function place(tab)
    tab:Refresh(ctx())
    tab:Place(0, 0, 720, tab:Measure(720))
    return tab
  end

  before_each(function()
    saved, sent, handlers, calls, reselected = {}, {}, {}, {}, 0
    filters = {
      Mats = { name = "Mats", save = true, priority = 5, itemList = { [11] = true, [12] = true },
        enabled = { [BACKPACK] = true, [BANK] = false, [GUILD] = true } },
      Potions = { name = "Potions", save = true, priority = 10, itemList = {}, color = { 0.2, 0.4, 0.6 },
        groupBy = 1, searchCategory = { query = "type = consumable" },
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } },
      Midnight = { name = "Midnight", save = true, priority = 2, itemList = { [7] = true },
        searchCategory = { query = "exp = mid" }, enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } },
      Empty = { name = "Empty", save = true, itemList = {}, enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } },
      Openable = { name = "Openable", priority = 1, itemList = { [99] = true }, dynamic = true,
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } },
      Ores = { name = "Ores", priority = 3, itemList = {}, searchCategory = { query = "ore" },
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } },
      ["Potions - Flask"] = { name = "Potions - Flask", isGroupBySubcategory = true, dynamic = true, itemList = {},
        enabled = { [BACKPACK] = true } },
    }
    local function item(itemID, category, extra)
      local info = { itemID = itemID, category = category, itemIcon = itemID * 10, itemName = "Item " .. itemID,
        itemLink = "|Hitem:" .. itemID .. "|h", itemQuality = 1, currentItemCount = 1 }
      for k, v in pairs(extra or {}) do info[k] = v end
      return { itemInfo = info }
    end
    committed = {
      [BACKPACK] = {
        ["0_1"] = item(50, "Potions - Flask", { itemName = "Flask" }),
        ["0_2"] = item(51, "Potions", { itemName = "Bandage", currentItemCount = 5 }),
        ["0_3"] = item(52, "Recent Items", { itemName = "Crab", blizzard = "Consumable" }),
        ["0_4"] = item(11, "Junk", { itemName = "Ore" }),
        ["0_5"] = { isItemEmpty = true, itemInfo = {} },
        ["0_6"] = item(51, "Potions", { itemName = "Bandage", currentItemCount = 3 }),
      },
      [BANK] = {
        ["6_1"] = item(53, "Potions", { itemName = "Antidote" }),
        ["6_2"] = item(54, "Elixirs", { itemName = "Elixir" }),
      },
    }
    for key, data in pairs(committed[BACKPACK]) do data.slotkey = key end
    for key, data in pairs(committed[BANK]) do data.slotkey = key end
    -- What the rule "type = consumable" matches: three show in Potions, two elsewhere.
    matches = { ["0_1"] = true, ["0_2"] = true, ["0_3"] = true, ["6_1"] = true, ["6_2"] = true }
    itemNames = { [11] = "Copper Ore", [12] = "Arcane Dust", [99] = "Lockbox" }
    bags = { { name = "Backpack", kind = BACKPACK }, { name = "Bank", kind = BANK }, { name = "Guild Bank", kind = GUILD } }
    override(_G, "UISpecialFrames", {})
    -- core/constants.lua's quality colors.
    override(const, "ITEM_QUALITY_COLOR", { [0] = { 0.62, 0.62, 0.62, 1 }, [1] = { 1, 1, 1, 1 },
      [2] = { 0.12, 1, 0, 1 }, [3] = { 0, 0.44, 0.87, 1 }, [4] = { 0.64, 0.21, 0.93, 1 } })
    controls.escape = {}
    override(events, "SendMessage", function(_, _, message, ...) table.insert(sent, { message, ... }) end)
    override(events, "RegisterMessage", function(_, message, fn)
      handlers[message] = handlers[message] or {}
      table.insert(handlers[message], fn)
    end)
    override(settings, "Reselect", function() reselected = reselected + 1 end)
    refreshed = 0
    override(settings, "Refresh", function() refreshed = refreshed + 1 end)
    override(settings, "ContentHeight", function() return CONTENT_HEIGHT end)
    override(categories, "GetAllCategories", function()
      local all = {}
      for name, f in pairs(filters) do all[name] = f end
      return all
    end)
    override(categories, "GetCategoryByName", function(_, name) return filters[name] end)
    -- As the real one: every category but a group by's sections, by priority, then by name.
    override(categories, "GetOrder", function()
      local list = {}
      for _, f in pairs(filters) do
        if not f.isGroupBySubcategory then table.insert(list, f) end
      end
      table.sort(list, function(a, b)
        if (a.priority or 10) ~= (b.priority or 10) then return (a.priority or 10) < (b.priority or 10) end
        return a.name:lower() < b.name:lower()
      end)
      local names = {}
      for i, f in ipairs(list) do names[i] = f.name end
      return names
    end)
    override(categories, "MoveCategory", function(_, _, name, after)
      table.insert(calls, { "MoveCategory", name, after })
      return true
    end)
    override(categories, "DoesCategoryExist", function(_, name) return filters[name] ~= nil end)
    -- As the real one: the category of that name (a group by's section, its category) while the bag uses it.
    override(categories, "CategoryIn", function(_, name, kind)
      local f = filters[name]
      if f and f.isGroupBySubcategory and f.groupByParent then f = filters[f.groupByParent] end
      if f == nil or f.enabled == nil or not f.enabled[kind] then return nil end
      return f
    end)
    -- As the real one: a category of yours of the name, made from Blizzard's, on top; none for a name taken.
    override(categories, "Convert", function(_, _, name)
      table.insert(calls, { "Convert", name })
      if filters[name] then return false end
      filters[name] = { name = name, save = true, blizzard = true, priority = 0, itemList = {},
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } }
      return true
    end)
    bagView = const.BAG_VIEW.SECTION_GRID
    override(database, "GetBagView", function() return bagView end)
    override(categories, "RuleOf", function(_, f)
      local q = f and f.searchCategory and f.searchCategory.query
      return q ~= nil and strtrim(q) ~= "" and strtrim(q) or nil
    end)
    override(categories, "CreateCategory", function(_, _, filter)
      table.insert(calls, { "CreateCategory", filter })
      filters[filter.name] = filter
    end)
    override(categories, "UpdateCategory", function(_, _, name, fields)
      table.insert(calls, { "UpdateCategory", name, fields })
      local f = filters[name]
      if fields.priority then f.priority = fields.priority end
      if fields.groupBy then f.groupBy = fields.groupBy end
      if fields.color ~= nil then f.color = fields.color or nil end
      if fields.rule ~= nil then f.searchCategory = fields.rule ~= "" and { query = fields.rule } or nil end
      if fields.automation ~= nil then f.automation = fields.automation or nil end
      if fields.confirmSale == false then
        f.confirmSale = false
      elseif fields.confirmSale ~= nil then
        f.confirmSale = nil
      end
      if fields.skipRecent ~= nil then f.skipRecent = fields.skipRecent == true or nil end
      if fields.itemOrder ~= nil then f.itemOrder = fields.itemOrder and { unpack(fields.itemOrder) } or nil end
      if fields.deposit ~= nil then f.deposit = fields.deposit or nil end
      for k, v in pairs(fields.enabled or {}) do f.enabled[k] = v end
      for k, v in pairs(fields.hidden or {}) do
        f.hidden = f.hidden or {}
        f.hidden[k] = v == true or nil
      end
      return true
    end)
    override(categories, "DeleteCategory", function(_, _, name)
      table.insert(calls, { "DeleteCategory", name })
      filters[name] = nil
    end)
    override(categories, "RenameCategory", function(_, _, old, new)
      table.insert(calls, { "RenameCategory", old, new })
      if filters[new] then return false end
      filters[new], filters[old] = filters[old], nil
      filters[new].name = new
      return true
    end)
    override(categories, "AddPermanentItemToCategory", function(_, _, id, name)
      table.insert(calls, { "AddPermanentItemToCategory", id, name })
      filters[name].itemList[id] = true
    end)
    override(categories, "RemoveItemFromCategory", function(_, id, name)
      table.insert(calls, { "RemoveItemFromCategory", id, name })
      filters[name].itemList[id] = nil
    end)
    override(categories, "WipeCategory", function(_, _, name)
      table.insert(calls, { "WipeCategory", name })
      filters[name].itemList = {}
    end)
    -- Ignored Items, as the real ones: kept on the category.
    override(categories, "IgnoresItem", function(_, name, id)
      local f = filters[name]
      return f ~= nil and f.ignoredItems ~= nil and f.ignoredItems[id] == true
    end)
    override(categories, "GetIgnoredItems", function(_, name)
      local list = {}
      for id in pairs(filters[name] and filters[name].ignoredItems or {}) do list[id] = true end
      return list
    end)
    override(categories, "IgnoreItem", function(_, _, id, name)
      table.insert(calls, { "IgnoreItem", id, name })
      filters[name].ignoredItems = filters[name].ignoredItems or {}
      filters[name].ignoredItems[id] = true
      return true
    end)
    override(categories, "UnignoreItem", function(_, _, id, name)
      table.insert(calls, { "UnignoreItem", id, name })
      filters[name].ignoredItems[id] = nil
      return true
    end)
    override(categories, "ClearIgnoredItems", function(_, _, name)
      table.insert(calls, { "ClearIgnoredItems", name })
      filters[name].ignoredItems = nil
      return true
    end)
    override(categories, "GetMergedCategory", function(_, name)
      local list = {}
      for id in pairs(filters[name] and filters[name].itemList or {}) do list[id] = true end
      return { name = name, itemList = list }
    end)
    override(items, "slotInfo", { [BACKPACK] = { itemsBySlotKey = committed[BACKPACK] },
      [BANK] = { itemsBySlotKey = committed[BANK] } })
    -- The category BetterBags gives an item no category takes (Items:BuiltInCategory): the one it shows in, unless the
    -- spec says otherwise (an item shown in a category of yours, in Recent Items or a gear set).
    override(items, "BuiltInCategory", function(_, data) return data.itemInfo.blizzard or data.itemInfo.category end)
    -- As the real one: a rule that does not parse matches nothing (QueryParser:Query returns nil) and raises no error.
    -- No rule the parser accepts raises since issue #1347; "raises" stands for one, for matchesOf's protected call.
    override(search, "Search", function(_, query)
      if query == "raises" then error("evaluation error") end
      if query == "type = consumable" then return matches end
      if query == "ore" then return { ["0_4"] = true } end
      -- As the bags' search box: nothing typed filters nothing.
      if query == "" then return { ["0_1"] = true, ["0_2"] = true } end
      return {}
    end)
    -- Search rules read the same index, each item's own category for the category field (Search:Rules).
    override(search, "Rules", function(self) return self end)
    override(C_Item, "GetItemNameByID", function(id) return itemNames[id] end)
    override(C_Item, "GetItemQualityByID", function(id) return id == 11 and 3 or 1 end)
    override(C_Item, "GetItemInfoInstant", function(id) return id, "", "", "", id * 100 end)
    ColorPickerFrame:Hide()
    _G._cursorType, _G._cursorItemID, _G._cursorHasItem = nil, nil, false
    editor:Init()
    owner = CreateFrame("Frame", "SpecSettingsWindow", UIParent)
    owner:Show()
  end)

  after_each(function()
    nextMenu:Close()
    nextDialog:Hide()
    for i = #saved, 1, -1 do
      saved[i][1][saved[i][2]] = saved[i][3]
    end
  end)

  describe("its list", function()
    local list

    local function listed()
      local out = {}
      for i, entry in ipairs(list.entries) do
        if entry.header then
          table.insert(out, "# " .. entry.title)
        else
          table.insert(out, entry.name .. " | " .. list.rows[i].detail:GetText())
        end
      end
      return out
    end

    before_each(function()
      list = editor:CreateList(CreateFrame("Frame"), owner, bagsFn)
      list:Place(232, 648)
      list:Refresh(ctx())
    end)

    local function finishTweens()
      for _ = 1, 400 do
        local update = tween.driver and tween.driver:GetScript("OnUpdate")
        if update == nil then return end
        update(tween.driver, 0.05)
      end
    end

    -- yOf returns where a row is in the list once its slide (Motion) has ended.
    local function yOf(name)
      motion:Step(1)
      local _, _, _, _, y = list:RowFor(name).frame:GetPoint(1)
      return -y
    end

    -- Reported: with a long list, pressing on the scroll bar's thumb grabbed the category row under it (the rows reach
    -- under the bar, deeper in the box than the bar was). The bar and its thumb are above every row.
    it("keeps its scroll bar above its rows, so the thumb takes the mouse", function()
      list:Place(232, 120)
      list:RefreshRows()
      list.box._extent = 1000
      list.box:FullUpdate(true)
      assert.is_true(list.bar.frame:IsShown(), "it scrolls")
      for _, row in ipairs(list.rows) do
        assert.is_true(list.bar.thumb:GetFrameLevel() > row.frame:GetFrameLevel(), row.name or "a row")
        for _, child in ipairs({ row.frame:GetChildren() }) do
          assert.is_true(list.bar.thumb:GetFrameLevel() > child:GetFrameLevel(), "in a row")
        end
      end
    end)

    -- Asked: priority is the order of one list, yours and the plugins' together; then: "can you just
    -- have the subtext to categories say 'x items matching' please?"
    it("lists every category in their order, each saying how many of your items it holds", function()
      assert.are.same({
        "Openable | 0 items matching",
        "Midnight | 0 items matching",
        "Ores | 0 items matching",
        "Mats | 0 items matching",
        "Empty | 0 items matching",
        "Potions | 3 items matching",
        "# Blizzard Categories",
        "Junk | Blizzard · 1 item matching",
      }, listed(), "a group by's sub-categories are not listed")
    end)

    -- Found by the bug review: a category made from a Blizzard category never groups, so a longer Blizzard name
    -- ("Consumable - Potion") is not one of its sections.
    it("counts for a category made from a Blizzard category only the items of its own name", function()
      filters.Consumable = { name = "Consumable", save = true, blizzard = true, priority = 0, itemList = {},
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } }
      committed[BACKPACK]["0_7"] = { slotkey = "0_7", itemInfo = { itemID = 70, category = "Consumable - Potion" } }
      committed[BACKPACK]["0_8"] = { slotkey = "0_8", itemInfo = { itemID = 71, category = "Consumable" } }
      list:RefreshRows()
      assert.are.equal("1 item matching", list:RowFor("Consumable").detail:GetText())
    end)

    -- Asked (issue #1278): a category of yours counts only the items of the bags that use it: elsewhere a section of
    -- its name is Blizzard's ("we don't want dual behavior for options").
    it("counts an item only in a bag that uses its category", function()
      filters.Potions.enabled[BANK] = false
      list:RefreshRows()
      assert.are.equal("2 items matching", list:RowFor("Potions").detail:GetText(), "not the bank's Antidote")
    end)

    -- Asked (issue #1278): Blizzard's categories show in the list, "only for categories currently visible in the
    -- backpack", marked as Blizzard's, under a heading in the same list: "it's one big scroll list, not two".
    describe("Blizzard's categories", function()
      before_each(function()
        committed[BACKPACK]["0_7"] = { slotkey = "0_7", itemInfo = { itemID = 60, category = "Armor - Cloth" } }
        committed[BACKPACK]["0_8"] = { slotkey = "0_8", itemInfo = { itemID = 61, category = "Gear: Tank",
          blizzard = "Armor - Plate" } }
        committed[BACKPACK]["0_9"] = { slotkey = "0_9", itemInfo = { itemID = 62, category = "Armor - Cloth" } }
        committed[BACKPACK]["0_11"] = { slotkey = "0_11", isItemEmpty = true, itemInfo = { category = "Bags" } }
        list:RefreshRows()
      end)

      -- Found by the second bug review: a merged stack shows its largest pile (in Recent Items while any pile is new);
      -- the piles it hides keep their own category, which no section shows.
      it("lists only what the backpack's sections show, not the piles a stack hides", function()
        committed[BACKPACK]["0_12"] = { slotkey = "0_12", itemInfo = { itemID = 64, category = "Trade Goods" } }
        local visible = {}
        for key, data in pairs(committed[BACKPACK]) do
          if key ~= "0_12" then visible[key] = data end
        end
        items.slotInfo[BACKPACK].visibleItemsBySlotKey = visible
        list:RefreshRows()
        for _, line in ipairs(listed()) do
          assert.is_nil(line:find("Trade Goods", 1, true), line)
        end
      end)

      -- Found by the second bug review: Everything can hold only items a category made from a Blizzard category ignores
      -- (with the type filter on, every item has a type), and the backpack shows it.
      it("lists Everything when it holds items a category made from a Blizzard category ignores", function()
        committed[BACKPACK]["0_12"] = { slotkey = "0_12", itemInfo = { itemID = 64, category = "Everything" } }
        list:RefreshRows()
        assert.are.equal("Everything | Blizzard · 1 item matching", listed()[9])
      end)

      -- Found by the second bug review: a Blizzard category groups nothing, so a longer Blizzard name ("Armor - Cloth -
      -- Plate"... or a bank's own filters) is not one of its sections.
      it("counts for each only the items of its own name", function()
        committed[BACKPACK]["0_12"] = { slotkey = "0_12", itemInfo = { itemID = 64, category = "Junk - Gray" } }
        list:RefreshRows()
        assert.are.equal("Blizzard · 1 item matching", list:RowFor("Junk").detail:GetText())
        assert.are.equal("Blizzard · 1 item matching", list:RowFor("Junk - Gray").detail:GetText(), "its own row")
      end)

      -- Found by the bug review: a category just deleted or renamed still names the backpack's items until the bags are
      -- recalculated, and is not Blizzard's: its items are not where Blizzard's data puts them.
      it("never takes a category just deleted or renamed for Blizzard's", function()
        committed[BACKPACK]["0_12"] = { slotkey = "0_12", itemInfo = { itemID = 12, category = "Mats",
          blizzard = "Trade Goods" } }
        list.frame:GetParent():Show()
        list.frame:Show()
        editor.selected = "Mats"
        filters.Mats = nil
        handlers["categories/Changed"][1](ctx())
        assert.are.equal("Openable", editor.selected)
        assert.is_false(editor:BlizzardChosen())
        list:RefreshRows()
        for _, line in ipairs(listed()) do
          assert.is_nil(line:find("Mats", 1, true), line)
        end
      end)

      it("lists those the backpack shows under their own heading, after yours, marked and counted", function()
        assert.are.same({
          "Openable | 0 items matching",
          "Midnight | 0 items matching",
          "Ores | 0 items matching",
          "Mats | 0 items matching",
          "Empty | 0 items matching",
          "Potions | 3 items matching",
          "# Blizzard Categories",
          "Armor - Cloth | Blizzard · 2 items matching",
          "Junk | Blizzard · 1 item matching",
        }, listed(), "not Recent Items, a gear set, a category's sections, or the bank's")
      end)

      it("keeps them in the list's own scroll, below yours", function()
        local K = style.Theme.Settings.Categories
        local heading = list.rows[7]
        assert.are.equal("BLIZZARD CATEGORIES", heading.label:GetText())
        assert.are.equal(list.content, heading.frame:GetParent())
        assert.are.equal(list.content, list:RowFor("Junk").frame:GetParent())
        assert.are.equal(6 * K.RowHeight, yOf("Potions") + K.RowHeight)
        assert.are.equal(6 * K.RowHeight + K.GroupHeight, yOf("Armor - Cloth"))
        assert.are.equal(8 * K.RowHeight + K.GroupHeight, list.content:GetHeight(), "one list, every row in it")
        assert.is_false(heading.frame:IsMouseEnabled())
        assert.is_false(heading.dot:IsShown())
      end)

      it("filters them with yours, the heading only while one of them shows", function()
        list.filter.frame:SetText("arm")
        list.filter.frame:GetScript("OnTextChanged")(list.filter.frame, true)
        assert.are.same({ "# Blizzard Categories", "Armor - Cloth | Blizzard · 2 items matching" }, listed())
        list.filter.frame:SetText("mid")
        list.filter.frame:GetScript("OnTextChanged")(list.filter.frame, true)
        assert.are.same({ "Midnight | 0 items matching" }, listed())
      end)

      it("lists none in the Show Bags view, where the backpack's sections are its bags", function()
        bagView = const.BAG_VIEW.SECTION_ALL_BAGS
        list:RefreshRows()
        assert.are.equal("Potions | 3 items matching", listed()[#listed()])
      end)

      it("lists one no longer once a category of yours has its name", function()
        filters.Junk = { name = "Junk", save = true, blizzard = true, priority = 0, itemList = {},
          enabled = { [BACKPACK] = false, [BANK] = true, [GUILD] = true } }
        list:RefreshRows()
        local lines = listed()
        assert.are.equal("Junk | 0 items matching", lines[1], "yours, on top, counting no item of a bag not using it")
        assert.are.equal("Armor - Cloth | Blizzard · 2 items matching", lines[#lines])
      end)

      it("drags none of them, and lands none of yours among them", function()
        local K = style.Theme.Settings.Categories
        list.box:_SetRect(0, 0, 232, 600)
        list.content.GetLeft, list.content.GetTop = function() return 0 end, function() return 600 end
        local junk = list:RowFor("Junk")
        _G._mouseButtonsDown = { LeftButton = true }
        junk.frame:GetScript("OnDragStart")(junk.frame)
        assert.is_false(list.drag:IsDragging(), "a Blizzard category has no place in the order")
        local row = list:RowFor("Openable")
        row.frame:_SetRect(0, 600 - K.RowHeight, 232, K.RowHeight)
        -- Far under every row: the last place it may land is after the last of yours.
        _G._cursorX, _G._cursorY = 20, 600 - 20 * K.RowHeight
        row.frame:GetScript("OnDragStart")(row.frame)
        assert.is_true(list.drag:IsDragging())
        list.drag:Update(0.016)
        motion:Step(1)
        local _, _, _, _, headingY = list.rows[7].frame:GetPoint(1)
        assert.are.equal(6 * K.RowHeight, -headingY, "its room opens above the heading, not among Blizzard's")
        _G._mouseButtonsDown = {}
        list.drag:Update(0.016)
        finishTweens()
        _G._cursorX, _G._cursorY = 0, 0
        assert.are.same({ "MoveCategory", "Openable", "Potions" }, calls[#calls])
      end)

      it("chooses one when clicked, and keeps it chosen", function()
        local row = list:RowFor("Junk")
        row.frame:GetScript("OnClick")(row.frame, "LeftButton")
        assert.are.equal("Junk", editor.selected)
        assert.is_true(editor:BlizzardChosen())
        list:Refresh(ctx())
        assert.are.equal("Junk", editor.selected, "not taken for a category gone")
        assert.is_true(list:RowFor("Junk").indicator:IsShown())
      end)

      it("chooses another once the one chosen leaves the backpack", function()
        list.frame:GetParent():Show()
        list.frame:Show()
        editor.selected = "Junk"
        committed[BACKPACK]["0_4"] = nil
        handlers["items/RefreshBackpack/Done"][1](ctx())
        assert.are.equal("Openable", editor.selected)
        assert.are.equal(1, reselected)
        handlers["items/RefreshBackpack/Done"][1](ctx())
        assert.are.equal(1, reselected, "not again while one of yours is chosen")
      end)
    end)

    -- The count is the Settings tab's Current Items in this Group: each item once (two Bandage stacks
    -- are one), its group by's sections with it (the Flask in "Potions - Flask"), in the bags the
    -- settings show.
    it("counts what its Settings tab shows as Current Items in this Group, one item singular", function()
      local tab = editor:CreateSettingsTab(CreateFrame("Frame"), owner, bagsFn)
      editor.selected = "Potions"
      place(tab)
      assert.are.equal(3, #tab.grid.entries)
      committed[BACKPACK]["0_7"] = { slotkey = "0_7", itemInfo = { itemID = 12, category = "Mats" } }
      committed[BACKPACK]["0_8"] = { slotkey = "0_8", itemInfo = { itemID = 12, category = "Mats - Gems" } }
      list:RefreshRows()
      assert.are.equal("1 item matching", list:RowFor("Mats").detail:GetText())
      bags = { bags[2] }
      list:RefreshRows()
      assert.are.equal("1 item matching", list:RowFor("Potions").detail:GetText(), "the bank's only")
      assert.are.equal("0 items matching", list:RowFor("Mats").detail:GetText())
    end)

    it("counts again when a bag's items are read while it shows", function()
      list.frame:GetParent():Show()
      list.frame:Show()
      committed[BANK]["6_3"] = { slotkey = "6_3", itemInfo = { itemID = 55, category = "Potions" } }
      handlers["items/RefreshBank/Done"][1](ctx())
      assert.are.equal("4 items matching", list:RowFor("Potions").detail:GetText())
      list.frame:Hide()
      committed[BANK]["6_4"] = { slotkey = "6_4", itemInfo = { itemID = 56, category = "Potions" } }
      handlers["items/RefreshBackpack/Done"][1](ctx())
      assert.are.equal("4 items matching", list:RowFor("Potions").detail:GetText(), "not while hidden")
    end)

    -- Asked: "instead of a line on drag, let's animate the move like we do categories" (NextListReorder).
    it("drags a category as the bags drag a section, moving it after the one above where it lands", function()
      local K = style.Theme.Settings.Categories
      list.box:_SetRect(0, 0, 232, 600)
      list.content.GetLeft, list.content.GetTop = function() return 0 end, function() return 600 end
      local row = list:RowFor("Potions")
      row.frame:_SetRect(0, 600 - yOf("Potions") - K.RowHeight, 232, K.RowHeight)
      -- A quarter of the way down the second row: in its top half, so after the first.
      _G._cursorX, _G._cursorY = 20, 600 - (K.RowHeight + 0.25 * K.RowHeight)
      _G._mouseButtonsDown = { LeftButton = true }
      row.frame:GetScript("OnDragStart")(row.frame)
      assert.are.equal(lift.layer, row.frame:GetParent(), "lifted")
      list.drag:Update(0.016)
      assert.are.equal(2 * K.RowHeight, yOf("Midnight"), "Midnight makes room under Openable")
      _G._mouseButtonsDown = {}
      list.drag:Update(0.016)
      finishTweens()
      _G._cursorX, _G._cursorY = 0, 0
      assert.are.same({ "MoveCategory", "Potions", "Openable" }, calls[#calls])
      assert.are.equal(list.content, row.frame:GetParent())
      assert.are.equal(K.RowHeight, yOf("Potions"), "in its new place")
      list:Drop("Potions", 0)
      list:Drop("Openable", 2)
      local moves = {}
      for _, call in ipairs(calls) do
        if call[1] == "MoveCategory" then table.insert(moves, call) end
      end
      -- The stand-in MoveCategory draws nothing again, so the list shows the order the drag left:
      -- Openable, Potions, Midnight...
      assert.are.same({ { "MoveCategory", "Potions", "Openable" }, { "MoveCategory", "Potions", nil },
        { "MoveCategory", "Openable", "Potions" } }, moves)
    end)

    -- Rows belong to their categories, so one moved in the order slides to its new place (Motion).
    it("keeps each category's row its own, as wide as the list, hiding a row it no longer lists", function()
      local K = style.Theme.Settings.Categories
      local potions, mats = list:RowFor("Potions"), list:RowFor("Mats")
      filters.Potions.priority = 0
      list:RefreshRows()
      assert.are.equal(potions, list:RowFor("Potions"))
      assert.are.equal(mats, list:RowFor("Mats"))
      assert.are.equal("Potions", potions.label:GetText())
      assert.are.equal(0, yOf("Potions"))
      assert.are.equal(232, mats.frame:GetWidth())
      list.filter.frame:SetText("pot")
      list.filter.frame:GetScript("OnTextChanged")(list.filter.frame, true)
      assert.is_nil(list:RowFor("Mats"))
      assert.is_false(mats.frame:IsShown())
      local free = #list.free
      list.filter.frame:SetText("")
      list.filter.frame:GetScript("OnTextChanged")(list.filter.frame, true)
      assert.are.equal(0, #list.free, "the rows put away are used again: " .. free)
      local _ = K
    end)

    -- A filter shows some of the order: a category dropped among them lands next to them in the whole
    -- order, the others keeping theirs.
    it("drops among the categories a filter shows next to them in the whole order", function()
      list.filter.frame:SetText("s")
      list.filter.frame:GetScript("OnTextChanged")(list.filter.frame, true)
      assert.are.same({ "Ores | 0 items matching", "Mats | 0 items matching", "Potions | 3 items matching" },
        listed())
      list:Drop("Potions", 0)
      list:Drop("Ores", 2)
      assert.are.same({ "MoveCategory", "Potions", "Midnight" }, calls[#calls - 1], "before Ores: after Midnight")
      assert.are.same({ "MoveCategory", "Ores", "Mats" }, calls[#calls])
    end)

    it("puts its filter where the window's search box is, and New Category at the bottom", function()
      local T = style.Theme.Settings
      assert.are.same({ "TOPLEFT", list.frame, "TOPLEFT", T.Sidebar.Pad, -T.Search.Gap }, { list.filter.frame:GetPoint(1) })
      assert.are.same({ "BOTTOMLEFT", list.frame, "BOTTOMLEFT", T.Sidebar.Pad, T.Version.Bottom },
        { list.newCategory.frame:GetPoint(1) })
      assert.are.equal(232 - 2 * T.Sidebar.Pad, list.newCategory.frame:GetWidth())
    end)

    it("keeps only the categories whose name has what is typed in its filter", function()
      list.filter.frame:SetText("MID")
      list.filter.frame:GetScript("OnTextChanged")(list.filter.frame, true)
      assert.are.same({ "Midnight | 0 items matching" }, listed())
    end)

    it("chooses the first category when none is, and the one clicked, marking it", function()
      assert.are.equal("Openable", editor.selected)
      local row = list:RowFor("Mats")
      row.frame:GetScript("OnClick")(row.frame, "LeftButton")
      assert.are.equal("Mats", editor.selected)
      assert.are.equal(1, reselected, "the page shows it")
      list:RefreshRows()
      assert.is_true(list:RowFor("Mats").indicator:IsShown())
      assert.is_false(list:RowFor("Openable").indicator:IsShown())
    end)

    -- The Plain theme (docs/next-plain-theme.md): Blizzard's lists mark the chosen row with its fill, no bar.
    it("marks the chosen category with no bar for a theme without one", function()
      UseNextTheme({ Settings = { Categories = { Indicator = false } } })
      list:RefreshRows()
      for _, row in ipairs(list.rows) do
        assert.is_false(row.indicator:IsShown())
      end
      UseNextTheme(nil)
      list:RefreshRows()
      assert.is_true(list:RowFor(editor.selected).indicator:IsShown())
    end)

    it("keeps a category chosen from elsewhere (a bag's tab opening it here)", function()
      editor:Show("Midnight")
      list:Refresh(ctx())
      assert.are.equal("Midnight", editor.selected)
    end)

    it("makes a new category, saved and used in every bag, chosen, asking again for a name taken or none", function()
      click(list.newCategory)
      nextDialog.input.frame:SetText("  ")
      answer("Create")
      assert.is_true(nextDialog:IsShown())
      nextDialog.input.frame:SetText("Mats")
      answer("Create")
      assert.are.equal("A category named 'Mats' already exists.", nextDialog.text:GetText())
      nextDialog.input.frame:SetText("Trash")
      answer("Create")
      assert.are.same({ "CreateCategory", { name = "Trash", itemList = {}, save = true } }, calls[#calls])
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.equal("Trash", editor.selected)
      assert.is_true(reselected > 0)
    end)

    -- The search box's Enter to Make Category (frames/search.lua, through Config).
    it("asks for a new category's name, its rule a search waiting for it, once", function()
      editor:NewFromSearch("rarity = epic")
      list:Refresh(ctx())
      nextDialog.input.frame:SetText("Epics")
      answer("Create")
      assert.are.same({ name = "Epics", itemList = {}, save = true, searchCategory = { query = "rarity = epic" } },
        calls[#calls][2])
      assert.are.equal("Epics", editor.selected)
      list:Refresh(ctx())
      assert.is_false(nextDialog:IsShown())
    end)

    it("shows the page again when a category changes while it shows, another one chosen for one gone", function()
      list.frame:GetParent():Show()
      list.frame:Show()
      editor.selected = "Mats"
      filters.Mats = nil
      handlers["categories/Changed"][1](ctx())
      assert.are.equal("Openable", editor.selected)
      assert.are.equal(1, reselected)
    end)

    -- Found by the bug review: a gear set renamed in the Equipment Manager renames its category while the page shows
    -- (Categories:SyncGearSets says it as RenameCategory does), which chose the first category instead.
    it("keeps a renamed category chosen", function()
      list.frame:GetParent():Show()
      list.frame:Show()
      editor.selected = "Mats"
      filters.Minerals, filters.Mats = filters.Mats, nil
      handlers["categories/Changed"][1](ctx(), "Minerals", "Mats")
      assert.are.equal("Minerals", editor.selected)
      assert.are.equal(1, reselected)
      editor.selected = "Ores"
      handlers["categories/Changed"][1](ctx(), "Minerals", "Mats")
      assert.are.equal("Ores", editor.selected, "another category's rename")
    end)

    -- Found by the second bug review: a set is renamed in the character pane, while the page is usually not showing; the
    -- category chosen is kept for when it shows again.
    it("keeps a category renamed while the page is not showing chosen for when it shows", function()
      list.frame:Hide()
      editor.selected = "Mats"
      filters.Minerals, filters.Mats = filters.Mats, nil
      handlers["categories/Changed"][1](ctx(), "Minerals", "Mats")
      assert.are.equal("Minerals", editor.selected)
      assert.are.equal(0, reselected, "nothing shown")
    end)
  end)

  describe("its heading and buttons", function()
    it("names the chosen category and says what is in it, or asks for one", function()
      assert.are.same({ "Categories", "Make a category to sort your items your way." }, { editor:Heading() })
      editor.selected = "Midnight"
      assert.are.same({ "Midnight", "Search Rule and 1 added item" }, { editor:Heading() })
      editor.selected = "Openable"
      assert.are.same({ "Openable", "Made by a plugin · 1 added item" }, { editor:Heading() })
    end)

    it("says what a category does on its own", function()
      override(addon, "hasWarbank", true)
      filters.Mats.automation = "sell"
      editor.selected = "Mats"
      assert.are.same({ "Mats", "2 added items · Sells at merchants" }, { editor:Heading() })
      filters.Mats.automation = "destroy"
      assert.are.same({ "Mats", "2 added items · Sells, destroys the rest" }, { editor:Heading() })
      filters.Mats.deposit = "warbank"
      assert.are.same({ "Mats", "2 added items · Sells, destroys the rest · Deposits in the Warbank" }, { editor:Heading() })
      filters.Mats.automation, filters.Mats.deposit = nil, "bank"
      assert.are.same({ "Mats", "2 added items · Deposits in the bank" }, { editor:Heading() })
    end)

    -- Found by the bug review: Import Categories brings a retail category's "warbank" to a client without one,
    -- where Deposit Into is not shown and Auto Deposit puts everything in the bank.
    it("says a category deposits in the bank where there is no Warbank, whatever it was set to", function()
      override(addon, "hasWarbank", false)
      filters.Mats.deposit = "warbank"
      editor.selected = "Mats"
      assert.are.same({ "Mats", "2 added items · Deposits in the bank" }, { editor:Heading() })
    end)

    -- Issue #1333: a gear set's category is its set's (asked: "so long as we can't rename the category in BetterBags"),
    -- its items come from the set, and nothing in it is ever sold, destroyed or deposited (Automation:BlockedReason).
    it("shows a gear set's category as made by the Equipment Manager, with no Added Items, Rename or Delete", function()
      filters["Gear: Tank"] = { name = "Gear: Tank", priority = 0, itemList = {}, gearSet = 3,
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } }
      editor.selected = "Gear: Tank"
      assert.are.same({ "Gear: Tank", "Made by the Equipment Manager" }, { editor:Heading() })
      assert.is_true(editor:GearSetChosen())
      assert.is_false(editor:AddedItemsTabShown())
      assert.is_true(editor:ItemsTabShown(), "its Ignored Items")
      assert.is_false(editor:RuleTabShown())
      assert.is_true(editor:AutomationTabShown(), "Skip Recent Items")
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      actions:Refresh(ctx())
      assert.is_false(actions.export.frame:IsShown() or actions.rename.frame:IsShown() or actions.delete.frame:IsShown())
      editor.selected = "Mats"
      assert.is_false(editor:GearSetChosen())
      assert.is_true(editor:AddedItemsTabShown())
      editor.selected = "Openable"
      assert.is_true(editor:AddedItemsTabShown(), "a plugin's, read-only")
      editor.selected = nil
      assert.is_false(editor:AddedItemsTabShown())
      assert.is_false(editor:GearSetChosen())
    end)

    it("says which tabs show: Rule for yours and a plugin's with a rule; Added Items while one is chosen", function()
      assert.is_false(editor:RuleTabShown())
      assert.is_false(editor:ItemsTabShown())
      assert.is_false(editor:AutomationTabShown())
      editor.selected = "Openable"
      assert.is_true(editor:AutomationTabShown(), "a plugin's category too: what it does is yours to choose")
      editor.selected = nil
      editor.selected = "Mats"
      assert.is_true(editor:RuleTabShown())
      assert.is_true(editor:ItemsTabShown())
      editor.selected = "Openable"
      assert.is_false(editor:RuleTabShown())
      editor.selected = "Ores"
      assert.is_true(editor:RuleTabShown())
    end)

    it("has Export, Rename and Delete for your categories only, in that order", function()
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      editor.selected = "Mats"
      actions:Refresh(ctx())
      assert.is_true(actions.export.frame:IsShown() and actions.rename.frame:IsShown() and actions.delete.frame:IsShown())
      assert.are.equal(actions.export.frame:GetWidth() + actions.rename.frame:GetWidth() + actions.delete.frame:GetWidth()
        + 2 * style.Theme.Settings.Categories.FieldGap, actions.frame:GetWidth())
      local _, renameAnchor = actions.rename.frame:GetPoint(1)
      local _, exportAnchor = actions.export.frame:GetPoint(1)
      assert.are.equal(actions.delete.frame, renameAnchor)
      assert.are.equal(actions.rename.frame, exportAnchor)
      editor.selected = "Openable"
      actions:Refresh(ctx())
      assert.is_false(actions.export.frame:IsShown() or actions.rename.frame:IsShown() or actions.delete.frame:IsShown())
      assert.are.equal(1, actions.frame:GetWidth(), "the title takes the room")
    end)

    -- #1250: a category shared as text, in the dialog every question is asked in.
    it("exports the chosen category as text, selected to copy, saying what it does on its own stays", function()
      local asked = {}
      override(database, "ExportCategory", function(_, name)
        table.insert(asked, name)
        return "!BB2!c2hhcmVk"
      end)
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      editor.selected = "Mats"
      actions:Refresh(ctx())
      click(actions.export)
      assert.are.same({ "Mats" }, asked)
      assert.are.equal("Export Category", nextDialog.title:GetText())
      assert.are.equal("!BB2!c2hhcmVk", nextDialog.input:GetText())
      assert.is_true(nextDialog.input.frame:HasFocus())
      local text = nextDialog.text:GetText()
      assert.is_truthy(text:find("'Mats'", 1, true))
      assert.is_truthy(text:find("Auto Sell", 1, true))
      assert.are.equal(1, #nextDialog.opts.buttons)
      answer("Close")
      assert.is_false(nextDialog:IsShown())
    end)

    describe("importing one shared (AskImport)", function()
      local imports, done, opened, moves, importOK, blizzard

      local function shared(name, groupBy)
        return { name = name, itemList = { [11] = true, [70] = true }, groupBy = groupBy }
      end

      before_each(function()
        imports, done, opened, moves, importOK, blizzard = {}, {}, {}, { [false] = 0 }, true, {}
        override(items, "KnowsBlizzardCategory", function(_, name) return blizzard[name] == true end)
        override(categories, "ImportCategory", function(_, _, category, name, replace)
          table.insert(imports, { category.name, name, replace == true })
          if importOK then
            filters[name] = { name = name, save = true, itemList = {}, enabled = { [BACKPACK] = true } }
          end
          return importOK
        end)
        override(categories, "MovesOnImport", function(_, _, name)
          return moves[name or false] or 0
        end)
        override(settings, "Open", function(_, page, tab) table.insert(opened, { page, tab }) end)
      end)

      local function ask(category)
        editor:AskImport(owner, category, function(_, name) table.insert(done, name) end)
      end

      it("asks first, saying how many of its items move to it, then shows it on request", function()
        moves[false] = 2
        ask(shared("Herbs"))
        assert.are.equal("Import Category", nextDialog.title:GetText())
        local text = nextDialog.text:GetText()
        assert.is_truthy(text:find("Import the category 'Herbs'?", 1, true))
        assert.is_truthy(text:find("2 of its items are in other categories of yours now", 1, true))
        answer("Import")
        assert.are.same({ { "Herbs", "Herbs", false } }, imports)
        assert.are.same({ "Herbs" }, done)
        assert.are.equal("Category Imported", nextDialog.title:GetText())
        answer("Show Category")
        assert.are.equal("Herbs", editor.selected)
        assert.are.same({ { "categories" } }, opened)
      end)

      it("says nothing of moving when none of its items is filed elsewhere, or names the one that is", function()
        ask(shared("Herbs"))
        assert.are.equal("Import the category 'Herbs'?", nextDialog.text:GetText())
        answer("Cancel")
        moves[false] = 1
        ask(shared("Herbs"))
        assert.is_truthy(nextDialog.text:GetText():find("1 of its items is in another category of yours now", 1, true))
      end)

      it("imports nothing when cancelled", function()
        ask(shared("Herbs"))
        answer("Cancel")
        assert.are.same({}, imports)
        assert.are.same({}, done)
        assert.is_false(nextDialog:IsShown())
      end)

      it("replaces a category of yours of its name after asking again, saying what stays", function()
        moves.Mats = 1
        ask(shared("Mats"))
        local text = nextDialog.text:GetText()
        assert.is_truthy(text:find("You already have a category named 'Mats'", 1, true))
        assert.are.same({ "Cancel", "Keep Both", "Replace" },
          { nextDialog.opts.buttons[1].text, nextDialog.opts.buttons[2].text, nextDialog.opts.buttons[3].text })
        answer("Replace")
        text = nextDialog.text:GetText()
        assert.is_truthy(text:find("Replace the category 'Mats'", 1, true))
        assert.is_truthy(text:find("1 of its items is in another category of yours now", 1, true))
        assert.are.same({}, imports)
        answer("Replace")
        assert.are.same({ { "Mats", "Mats", true } }, imports)
        assert.are.same({ "Mats" }, done)
      end)

      it("keeps both, asking a name of its own, a free one filled in", function()
        filters["Mats (2)"] = { name = "Mats (2)", save = true, itemList = {} }
        filters["Mats (3)"] = { name = "Mats (3)", save = true, itemList = {} }
        moves[false] = 2
        ask(shared("Mats"))
        answer("Keep Both")
        assert.are.equal("Mats (4)", nextDialog.input:GetText())
        assert.is_truthy(nextDialog.text:GetText():find("2 of its items are in other categories of yours now", 1, true))
        nextDialog.input.frame:SetText("Potions")
        answer("Import")
        assert.are.equal("A category named 'Potions' already exists.", nextDialog.text:GetText())
        nextDialog.input.frame:SetText("Herbs")
        answer("Import")
        assert.are.same({ { "Mats", "Herbs", false } }, imports)
        assert.are.same({ "Herbs" }, done)
      end)

      it("only keeps both beside a plugin's category of its name", function()
        ask(shared("Openable"))
        assert.is_truthy(nextDialog.text:GetText():find("A plugin's category is named 'Openable'", 1, true))
        assert.are.same({ "Cancel", "Keep Both" }, { nextDialog.opts.buttons[1].text, nextDialog.opts.buttons[2].text })
        assert.are.equal(2, #nextDialog.opts.buttons)
      end)

      -- Found by the bug review: a group by's section is not saved, so it read as a plugin's category.
      it("names a group by's section as one, and only keeps both beside it", function()
        ask(shared("Potions - Flask"))
        assert.are.equal("'Potions - Flask' is a section the category 'Potions' groups into. Keep both, naming the one "
          .. "imported?", nextDialog.text:GetText())
        assert.are.same({ "Cancel", "Keep Both" }, { nextDialog.opts.buttons[1].text, nextDialog.opts.buttons[2].text })
        assert.are.equal(2, #nextDialog.opts.buttons)
      end)

      -- Found by the bug review: Rename says this (category-lifecycle.md §11); importing under the name said nothing.
      it("says its Group By goes when it would become a converted category, and only then", function()
        blizzard.Junk = true
        ask(shared("Junk", 1))
        assert.is_truthy(nextDialog.text:GetText():find("can't be grouped, so its Group By will be turned off", 1, true))
        answer("Cancel")
        ask(shared("Junk", const.SEARCH_CATEGORY_GROUP_BY.NONE))
        assert.are.equal("Import the category 'Junk'?", nextDialog.text:GetText())
        answer("Cancel")
        ask(shared("Herbs", 1))
        assert.are.equal("Import the category 'Herbs'?", nextDialog.text:GetText())
        answer("Cancel")
        assert.are.same({}, imports)
      end)

      it("asks before keeping it under a Blizzard category's name, which would turn its Group By off", function()
        blizzard.Junk = true
        ask(shared("Mats", 1))
        answer("Keep Both")
        nextDialog.input.frame:SetText("Junk")
        answer("Import")
        assert.is_truthy(nextDialog.text:GetText():find("can't be grouped", 1, true))
        assert.are.same({}, imports)
        answer("Import")
        assert.are.same({ { "Mats", "Junk", false } }, imports)
        imports = {}
        ask(shared("Mats", 1))
        answer("Keep Both")
        nextDialog.input.frame:SetText("Herbs")
        answer("Import")
        assert.are.same({ { "Mats", "Herbs", false } }, imports, "no Blizzard name: no question")
      end)

      it("says its Group By goes when it replaces a converted category", function()
        filters.Junk = { name = "Junk", save = true, blizzard = true, itemList = {}, enabled = { [BACKPACK] = true } }
        ask(shared("Junk", 2))
        answer("Replace")
        assert.is_truthy(nextDialog.text:GetText():find("can't be grouped", 1, true))
        answer("Cancel")
        filters.Junk.blizzard = nil
        ask(shared("Junk", 2))
        answer("Replace")
        assert.is_falsy(nextDialog.text:GetText():find("can't be grouped", 1, true))
      end)

      -- Between the question and the answer a plugin may make a category of the name.
      it("says it could not import when the name was taken meanwhile", function()
        importOK = false
        ask(shared("Herbs"))
        answer("Import")
        assert.are.same({ { "Herbs", "Herbs", false } }, imports)
        assert.are.same({}, done)
        assert.is_truthy(nextDialog.text:GetText():find("could not be imported: a category of that name was made meanwhile",
          1, true))
      end)

      it("says it could not import when the category it replaces was deleted meanwhile", function()
        importOK = false
        ask(shared("Mats"))
        answer("Replace")
        answer("Replace")
        assert.are.same({ { "Mats", "Mats", true } }, imports)
        assert.are.same({}, done)
        assert.is_truthy(nextDialog.text:GetText():find("could not be imported: it was deleted meanwhile", 1, true))
      end)
    end)

    it("renames, keeping it chosen, or says why it cannot", function()
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      editor.selected = "Mats"
      actions:Refresh(ctx())
      click(actions.rename)
      assert.are.equal("Mats", nextDialog.input:GetText())
      nextDialog.input.frame:SetText("Potions")
      answer("Rename")
      assert.are.equal("A category named 'Potions' already exists.", nextDialog.text:GetText())
      nextDialog.input.frame:SetText("Metals")
      answer("Rename")
      assert.are.same({ "RenameCategory", "Mats", "Metals" }, calls[#calls])
      assert.are.equal("Metals", editor.selected)
      assert.are.equal(1, reselected)
    end)

    -- Asked (issue #1278): a Blizzard category chosen shows "help text + button to convert to a permanent managed
    -- category", not the tabs of yours.
    it("shows a Blizzard category as Made by Blizzard, with no tab of yours and no Rename or Delete", function()
      editor.selected = "Junk"
      assert.is_true(editor:BlizzardChosen())
      assert.are.same({ "Junk", "Made by Blizzard" }, { editor:Heading() })
      assert.is_false(editor:SettingsTabShown())
      assert.is_false(editor:RuleTabShown())
      assert.is_false(editor:ItemsTabShown())
      assert.is_false(editor:AutomationTabShown())
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      actions:Refresh(ctx())
      assert.is_false(actions.rename.frame:IsShown() or actions.delete.frame:IsShown())
      editor.selected = "Elixirs"
      assert.is_false(editor:BlizzardChosen(), "the bank's: only the backpack's are listed")
      editor.selected = "Mats"
      assert.is_false(editor:BlizzardChosen())
      assert.is_true(editor:SettingsTabShown())
    end)

    it("says what a Blizzard category is and what making it yours does", function()
      editor.selected = "Junk"
      local help = editor:BlizzardHelp()
      assert.is_truthy(help:find("Junk", 1, true))
      assert.is_truthy(help:find("Its items will still appear in it", 1, true))
    end)

    it("makes a Blizzard category yours: a category made from it, chosen, the bags recalculated", function()
      editor.selected = "Junk"
      editor:Convert(ctx())
      assert.are.same({ "Convert", "Junk" }, calls[#calls])
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.equal("Junk", editor.selected)
      assert.is_false(editor:BlizzardChosen())
      assert.are.equal(1, reselected)
      assert.are.same({ "Junk", "Converted from Blizzard · Nothing added yet" }, { editor:Heading() })
    end)

    -- Asked: "accept with a warning that it's making a new category technically".
    it("warns that renaming a category made from a Blizzard category makes a new one", function()
      filters.Junk = { name = "Junk", save = true, blizzard = true, itemList = {},
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } }
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      editor.selected = "Mats"
      actions:Refresh(ctx())
      click(actions.rename)
      assert.are.equal("Rename the category 'Mats' to:", nextDialog.text:GetText())
      answer("Cancel")
      editor.selected = "Junk"
      actions:Refresh(ctx())
      click(actions.rename)
      local text = nextDialog.text:GetText()
      assert.is_truthy(text:find("separate category", 1, true))
      assert.is_truthy(text:find("return to the built-in 'Junk' category", 1, true))
      nextDialog.input.frame:SetText("Trash")
      answer("Rename")
      assert.are.same({ "RenameCategory", "Junk", "Trash" }, calls[#calls])
      assert.are.equal("Trash", editor.selected)
    end)

    -- Asked: "naming something onto a blizzard name should work as a converted one", which never groups: renaming a
    -- category that groups onto one says its Group By goes first; one that does not group has nothing to lose.
    it("asks before renaming a grouping category onto a Blizzard category's name", function()
      override(items, "KnowsBlizzardCategory", function(_, name) return name == "Junk" end)
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      local function renames()
        local list = {}
        for _, call in ipairs(calls) do
          if call[1] == "RenameCategory" then table.insert(list, call) end
        end
        return list
      end
      editor.selected = "Potions"
      actions:Refresh(ctx())
      click(actions.rename)
      nextDialog.input.frame:SetText("Junk")
      answer("Rename")
      assert.is_truthy(nextDialog.text:GetText():find("can't be grouped", 1, true))
      answer("Cancel")
      assert.are.same({}, renames())
      click(actions.rename)
      nextDialog.input.frame:SetText("Junk")
      answer("Rename")
      answer("Rename")
      assert.are.same({ { "RenameCategory", "Potions", "Junk" } }, renames())
      assert.are.equal("Junk", editor.selected)
      editor.selected = "Mats"
      actions:Refresh(ctx())
      filters.Junk = nil
      click(actions.rename)
      nextDialog.input.frame:SetText("Junk")
      answer("Rename")
      assert.are.same({ "RenameCategory", "Mats", "Junk" }, calls[#calls], "nothing to lose: no question")
    end)

    it("deletes after asking, choosing the first category left", function()
      local actions = editor:CreateActions(CreateFrame("Frame"), owner)
      editor.selected = "Mats"
      click(actions.delete)
      answer("Cancel")
      assert.is_not_nil(filters.Mats)
      click(actions.delete)
      answer("Delete")
      assert.are.same({ "DeleteCategory", "Mats" }, calls[#calls])
      assert.are.equal("Openable", editor.selected, "the first in the order")
      assert.are.equal(1, reselected)
    end)
  end)

  -- Asked (issue #1278): a Blizzard category's explanation "bigger", and its button "in the middle of that panel
  -- entirely": a tab of its own filling the content, the text in the lead font, the text and the button centered.
  describe("the Blizzard tab", function()
    local tab, K

    before_each(function()
      K = style.Theme.Settings.Categories
      editor.selected = "Junk"
      tab = editor:CreateBlizzardTab(CreateFrame("Frame"), owner)
      place(tab)
    end)

    it("fills the page's content without scrolling, as a wide row", function()
      local C = style.Theme.Settings.Content
      assert.is_true(tab.wide)
      assert.are.equal(CONTENT_HEIGHT - C.Top - C.Bottom, tab:Measure(700))
    end)

    it("says what the category is in the lead font, bigger than the page's text, centered", function()
      assert.are.equal(editor:BlizzardHelp(), tab.text:GetText())
      assert.are.equal("CENTER", tab.text:GetJustifyH())
      local text = style:CreateText(CreateFrame("Frame"), K.TextFont)
      assert.is_true(select(2, tab.text:GetFont()) > select(2, text:GetFont()))
      assert.are.equal(K.LeadWidth, tab.text:GetWidth(), "no wider than LeadWidth on a wide page")
    end)

    it("centers the text and its button together in the middle of the tab", function()
      local textHeight = math.ceil(tab.text:GetStringHeight())
      local buttonWidth, buttonHeight = tab.convert.frame:GetWidth(), tab.convert.frame:GetHeight()
      local gap = 2 * K.FieldGap
      local top = math.floor((tab.height - (textHeight + gap + buttonHeight)) / 2)
      local _, _, _, textX, textY = tab.text:GetPoint(1)
      local _, _, _, buttonX, buttonY = tab.convert.frame:GetPoint(1)
      -- A text's anchor carries the offset that puts its glyphs on whole pixels (docs/next-pixel-perfect.md).
      local q = addon:GetModule("NextPixel"):TextOffset(tab.text)
      assert.are.same({ math.floor((720 - K.LeadWidth) / 2) + q, -top + q }, { textX, textY })
      assert.are.same({ math.floor((720 - buttonWidth) / 2), -(top + textHeight + gap) }, { buttonX, buttonY })
    end)

    it("keeps its text inside a narrow tab", function()
      tab:Place(0, 0, 300, tab:Measure(300))
      local m = { pad = K.Pad }
      assert.are.equal(300 - 2 * m.pad, tab.text:GetWidth())
    end)

    it("says it again for the category chosen next, centered again for its text", function()
      local pixel = addon:GetModule("NextPixel")
      editor.selected = string.rep("Armor ", 60)
      tab:Refresh(ctx())
      assert.is_truthy(tab.text:GetText():find("^Armor"))
      local textHeight = pixel:Ceil(tab.frame, tab.text:GetStringHeight())
      local top = pixel:Middle(tab.frame, tab.height, textHeight + 2 * K.FieldGap + tab.convert.frame:GetHeight())
      local _, _, _, _, y = tab.text:GetPoint(1)
      assert.are.equal(-top + pixel:TextOffset(tab.text), y)
    end)

    -- Found by the bug review: themes restyle their widgets in no set order, so the tab's layout could read the button's
    -- width from before the new theme sized it.
    it("centers its button for the new theme whatever is restyled first", function()
      local pixel = addon:GetModule("NextPixel")
      local B = controls:Theme("Button")
      override(B, "Padding", (B.Padding or 0) + 40)
      editor:ApplyStyle()
      addon:GetModule("NextButton"):ApplyStyle()
      local _, _, _, x = tab.convert.frame:GetPoint(1)
      assert.are.equal(pixel:Middle(tab.frame, tab.width, tab.convert.frame:GetWidth()), x)
    end)

    it("makes the category yours when its button is clicked", function()
      click(tab.convert)
      assert.are.same({ "Convert", "Junk" }, calls[#calls])
    end)
  end)

  describe("the Settings tab", function()
    local tab

    before_each(function()
      tab = editor:CreateSettingsTab(CreateFrame("Frame"), owner, bagsFn)
    end)

    it("fills the page's content without scrolling, as a wide row", function()
      local C = style.Theme.Settings.Content
      assert.is_true(tab.wide)
      assert.are.equal(CONTENT_HEIGHT - C.Top - C.Bottom, tab:Measure(700))
    end)

    it("says to make a category while there is none", function()
      place(tab)
      assert.is_true(tab.none:IsShown())
      assert.is_false(tab.toggles[BACKPACK].frame:IsShown())
      assert.is_false(tab.groupBy.frame:IsShown())
      assert.is_false(tab.grid.frame:IsShown())
    end)

    -- Asked: no priority as a number; the order of the list is it.
    it("shows the bags it is used in (the guild bank like any), group by and color, and no priority", function()
      editor.selected = "Potions"
      place(tab)
      assert.is_false(tab.none:IsShown())
      assert.is_nil(tab.priority)
      assert.is_nil(tab.labels.priority)
      assert.are.equal("Type", tab.groupBy.text:GetText())
      assert.are.same({ 0.2, 0.4, 0.6, 1 }, tab.swatch:GetColor())
      editor.selected = "Mats"
      tab:Refresh(ctx())
      assert.is_true(tab.toggles[BACKPACK]:GetChecked())
      assert.is_false(tab.toggles[BANK]:GetChecked())
      assert.is_true(tab.toggles[GUILD]:GetChecked())
      assert.are.same({ GOLD[1], GOLD[2], GOLD[3], 1 }, tab.swatch:GetColor())
      bags = { bags[1], bags[2] }
      tab:Refresh(ctx())
      assert.is_false(tab.toggles[GUILD].frame:IsShown(), "only the bags the settings show")
    end)

    it("puts its four rows of settings, then the box of what shows in it under them", function()
      editor.selected = "Mats"
      place(tab)
      local K = style.Theme.Settings.Categories
      local B = controls:Theme("Button")
      -- Each by its top left, centered on its row by whole pixels (docs/next-pixel-perfect.md).
      local function topOf(i) return K.Pad + (i - 1) * (B.Height + K.FieldGap) end
      local point, _, _, _, colorY = tab.swatch.frame:GetPoint(1)
      assert.are.equal("TOPLEFT", point)
      assert.are.equal(-(topOf(4) + math.floor((B.Height - tab.swatch.frame:GetHeight()) / 2)), colorY,
        "color is the fourth row")
      local _, _, _, _, hideY = tab.hideToggles[BACKPACK].frame:GetPoint(1)
      assert.are.equal(-(topOf(2) + math.floor((B.Height - tab.hideToggles[BACKPACK].frame:GetHeight()) / 2)), hideY,
        "hiding is the row under the bags it is used in")
      local box = K.Pad + 4 * (B.Height + K.FieldGap) + K.FieldGap + B.Height + K.FieldGap
      local _, _, _, _, gridY = tab.grid.frame:GetPoint(1)
      assert.are.equal(-box, gridY)
    end)

    -- Asked (issue #1222): a switch per bag beside Used In, asking first, since the old hide confused players.
    describe("hiding it in a bag", function()
      before_each(function()
        editor.selected = "Mats"
        place(tab)
      end)

      it("has a switch per bag the settings show, showing what is saved", function()
        filters.Mats.hidden = { [BANK] = true }
        tab:Refresh(ctx())
        assert.are.equal("Hide In", tab.labels.hide:GetText())
        assert.is_false(tab.hideToggles[BACKPACK]:GetChecked())
        assert.is_true(tab.hideToggles[BANK]:GetChecked())
        bags = { bags[1], bags[2] }
        tab:Refresh(ctx())
        assert.is_false(tab.hideToggles[GUILD].frame:IsShown(), "only the bags the settings show")
      end)

      it("asks before hiding, naming the category and the bag, and hides on Hide", function()
        click(tab.hideToggles[BACKPACK])
        assert.are.same({}, updates(), "nothing yet")
        assert.is_true(nextDialog:IsShown())
        assert.are.equal("Hide Mats?", nextDialog.title:GetText())
        assert.is_truthy(nextDialog.text:GetText():find("Backpack", 1, true))
        answer("Hide")
        local list = updates()
        assert.are.equal(1, #list)
        assert.are.same({ hidden = { [BACKPACK] = true } }, list[1][3])
      end)

      it("puts the switch back and hides nothing on Cancel", function()
        click(tab.hideToggles[BACKPACK])
        answer("Cancel")
        assert.are.same({}, updates())
        assert.is_false(tab.hideToggles[BACKPACK]:GetChecked())
      end)

      it("puts the switch back when the question is closed another way", function()
        click(tab.hideToggles[BACKPACK])
        nextDialog:Hide()
        assert.are.same({}, updates())
        assert.is_false(tab.hideToggles[BACKPACK]:GetChecked())
      end)

      it("shows a hidden category again without asking", function()
        filters.Mats.hidden = { [BACKPACK] = true }
        tab:Refresh(ctx())
        click(tab.hideToggles[BACKPACK])
        assert.is_false(nextDialog:IsShown())
        assert.are.same({ hidden = { [BACKPACK] = false } }, updates()[1][3])
      end)

      it("cannot hide it in a bag it is not used in", function()
        assert.is_false(tab.toggles[BANK]:GetChecked())
        assert.is_false(tab.hideToggles[BANK].frame:IsEnabled())
        assert.is_true(tab.hideToggles[BACKPACK].frame:IsEnabled())
      end)

      it("hides a plugin's category too", function()
        editor.selected = "Openable"
        tab:Refresh(ctx())
        assert.is_true(tab.hideToggles[BACKPACK].frame:IsShown())
      end)

      it("hides its row while no category is chosen", function()
        editor.selected = nil
        tab:Refresh(ctx())
        assert.is_false(tab.hideToggles[BACKPACK].frame:IsShown())
        assert.is_false(tab.labels.hide:IsShown())
      end)
    end)

    it("saves each setting at once: bags, group by, color and its reset", function()
      editor.selected = "Mats"
      place(tab)
      click(tab.toggles[BANK])
      click(tab.groupBy)
      nextMenu:Rows()[3].frame:GetScript("OnClick")(nextMenu:Rows()[3].frame, "LeftButton")
      tab.swatch:SetColor({ 0.5, 0.5, 0.5, 1 })
      tab.swatch.opts.onChange(ctx(), { 0.5, 0.5, 0.5, 1 })
      click(tab.resetColor)
      assert.are.same({
        { "UpdateCategory", "Mats", { enabled = { [BANK] = true } } },
        { "UpdateCategory", "Mats", { groupBy = 2 } },
        { "UpdateCategory", "Mats", { color = { 0.5, 0.5, 0.5 } } },
        { "UpdateCategory", "Mats", { color = false } },
      }, updates())
      assert.are.same({ GOLD[1], GOLD[2], GOLD[3], 1 }, tab.swatch:GetColor())
    end)

    it("has no group by for a plugin's category", function()
      editor.selected = "Openable"
      place(tab)
      assert.is_false(tab.groupBy.frame:IsShown())
      assert.is_true(tab.swatch.frame:IsShown())
    end)

    -- Asked (issue #1278): "let's disable group by on Blizzard converted categories".
    it("has no group by for a category made from a Blizzard category", function()
      filters.Junk = { name = "Junk", save = true, blizzard = true, itemList = {},
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } }
      editor.selected = "Junk"
      place(tab)
      assert.is_false(tab.groupBy.frame:IsShown())
      assert.is_false(tab.labels.groupBy:IsShown())
      assert.is_true(tab.swatch.frame:IsShown())
      assert.is_true(tab.toggles[BACKPACK].frame:IsShown())
    end)

    it("shows for a category made from a Blizzard category only the items of its own name", function()
      filters.Consumable = { name = "Consumable", save = true, blizzard = true, itemList = {},
        enabled = { [BACKPACK] = true, [BANK] = true, [GUILD] = true } }
      committed[BACKPACK]["0_7"] = { slotkey = "0_7", itemInfo = { itemID = 70, category = "Consumable - Potion",
        itemName = "Potion" } }
      committed[BACKPACK]["0_8"] = { slotkey = "0_8", itemInfo = { itemID = 71, category = "Consumable",
        itemName = "Bread" } }
      editor.selected = "Consumable"
      place(tab)
      assert.are.same({ 71 }, ids(tab.grid))
    end)

    -- A category of yours holds the items of the bags that use it: elsewhere a section of its name is Blizzard's.
    it("shows the items only of the bags that use it", function()
      filters.Potions.enabled[BANK] = false
      editor.selected = "Potions"
      place(tab)
      assert.are.equal("Backpack: 2 items", tab.inBags:GetText())
      assert.are.same({ 51, 50 }, ids(tab.grid))
    end)

    it("shows what of your bags shows in it now (its group by's sections too), an item a cell", function()
      editor.selected = "Potions"
      place(tab)
      assert.are.equal("Current Items in this Group", tab.labels.inBags:GetText())
      assert.are.equal("There are no current items in your inventory that match this category",
        tab.grid.empty:GetText())
      assert.are.equal("Backpack: 2 items · Bank: 1 item", tab.inBags:GetText())
      assert.are.same({ 53, 51, 50 }, ids(tab.grid), "by name: Antidote, Bandage, Flask")
      assert.are.equal(8, entryOf(tab.grid, 51).count, "both of its stacks")
      editor.selected = "Mats"
      tab:Refresh(ctx())
      assert.are.equal("", tab.inBags:GetText())
      assert.are.same({}, ids(tab.grid))
    end)

    it("shows what the bags hold again when they are read", function()
      editor.selected = "Potions"
      place(tab)
      tab.frame:GetParent():Show()
      tab.frame:Show()
      committed[BANK]["6_3"] = { slotkey = "6_3", itemInfo = { itemID = 60, category = "Potions", itemIcon = 600,
        itemName = "Zest", currentItemCount = 1 } }
      for _, fn in ipairs(handlers["items/RefreshBank/Done"]) do fn(ctx()) end
      assert.are.equal("Backpack: 2 items · Bank: 2 items", tab.inBags:GetText())
    end)
  end)

  describe("the Rule tab", function()
    local tab

    local function typed(text)
      tab.rule.editBox:SetText(text)
      tab.rule.editBox:GetScript("OnTextChanged")(tab.rule.editBox, true)
    end

    before_each(function()
      tab = editor:CreateRuleTab(CreateFrame("Frame"), owner, bagsFn)
      editor.selected = "Potions"
      place(tab)
    end)

    it("is the Search Rule, its matches the Search Results, counted beside their name as it is typed", function()
      assert.are.equal("Search Rule", tab.labels.rule:GetText())
      assert.are.equal("Apply Search Rule", tab.apply.label:GetText())
      assert.are.equal("type = consumable", tab.rule:GetText())
      assert.are.equal("Search Results (5 results)", tab.results:GetText())
      typed("ore")
      assert.are.equal("Search Results (1 result)", tab.results:GetText())
      typed("broken (")
      assert.are.equal("Search Results (invalid search)", tab.results:GetText())
      assert.are.same({}, ids(tab.grid))
      typed("ore")
      typed("raises")
      assert.are.equal("Search Results (invalid search)", tab.results:GetText(), "one that raises as it is evaluated")
      assert.are.same({}, ids(tab.grid))
      typed("")
      assert.are.equal("Search Results (0 results)", tab.results:GetText(), "no search rule matches nothing")
      assert.are.same({}, ids(tab.grid))
    end)

    -- Issue #1348: a rule that does not parse matched nothing and raised no error, so it showed 0 results and Apply
    -- Search Rule saved it, its category then empty.
    it("shows a rule that does not parse as an invalid search, which Apply Search Rule cannot save", function()
      for _, rule in ipairs({ "name =", "(rarity = rare AND", "sword (a OR b)", ")", "level > min(1," }) do
        typed(rule)
        assert.are.equal("Search Results (invalid search)", tab.results:GetText(), rule)
        assert.are.same({}, ids(tab.grid), rule)
        assert.is_false(tab.apply.frame:IsEnabled(), rule)
        click(tab.apply)
        assert.are.equal(0, #updates(), rule)
      end
      typed("(rarity = rare")
      assert.are.equal("Search Results (0 results)", tab.results:GetText(), "a missing ) at the end is forgiven")
      assert.is_true(tab.apply.frame:IsEnabled())
    end)

    -- Words written one after another are joined by AND (#1346), and the old category editor's group by clause
    -- (QueryParser:GroupByClause) is left out of the search: Apply Search Rule saves it, and the load makes it the
    -- category's Group By (DB:NormalizeCategories), alone or after a search.
    it("accepts words joined by AND and a trailing group by clause, alone or after a search", function()
      for _, rule in ipairs({ "alpha NOT beta", "Ruby Ring", "group by expansion", "type = consumable group by type" }) do
        typed(rule)
        assert.are_not.equal("Search Results (invalid search)", tab.results:GetText(), rule)
        assert.is_true(tab.apply.frame:IsEnabled(), rule)
      end
    end)

    it("shows a saved rule that does not parse as an invalid search, and removes it when the field is cleared", function()
      editor.selected = "Midnight"
      tab:Refresh(ctx())
      filters.Potions.searchCategory = { query = "name =" }
      editor.selected = "Potions"
      tab:Refresh(ctx())
      assert.are.equal("name =", tab.rule:GetText())
      assert.are.equal("Search Results (invalid search)", tab.results:GetText())
      assert.is_false(tab.apply.frame:IsEnabled())
      typed("")
      assert.is_true(tab.apply.frame:IsEnabled())
      click(tab.apply)
      assert.are.same({ "UpdateCategory", "Potions", { rule = "" } }, updates()[1])
    end)

    -- Issue #1349: the preview read the category each item is shown in, where a saved rule reads its own.
    it("matches the rule as a saved rule is matched: each item's own category", function()
      override(search, "Rules", function()
        return { Search = function(_, query)
          if query == "category = potions" then return { ["0_1"] = true, ["0_2"] = true } end
          return {}
        end }
      end)
      typed("category = potions")
      assert.are.equal("Search Results (2 results)", tab.results:GetText())
      assert.are.same({ 51, 50 }, ids(tab.grid), "by name: Bandage, Flask")
    end)

    -- Asked: the two item boxes slightly apart made switching between the tabs messy.
    it("keeps its results box exactly where the Settings tab keeps its own, and its name level with that one's", function()
      local settingsTab = place(editor:CreateSettingsTab(CreateFrame("Frame"), owner, bagsFn))
      -- Where a region sits in its tab: its point, the tab's point, and the offsets.
      local function at(region)
        local point, _, relativePoint, x, y = region:GetPoint(1)
        return { point, relativePoint, x, y }
      end
      assert.are.same(at(settingsTab.grid.frame), at(tab.grid.frame))
      assert.are.same({ settingsTab.grid.frame:GetSize() }, { tab.grid.frame:GetSize() })
      assert.are.same(at(settingsTab.labels.inBags), at(tab.results))
      local B = controls:Theme("Button")
      local _, _, _, _, colorMiddle = settingsTab.labels.color:GetPoint(1)
      local _, _, _, _, nameMiddle = settingsTab.labels.inBags:GetPoint(1)
      assert.is_true(-nameMiddle - B.Height / 2 >= -colorMiddle + B.Height / 2, "the box's name under the Color row")
      editor.selected = "Openable"
      settingsTab:Refresh(ctx())
      assert.are.same(at(tab.grid.frame), at(settingsTab.grid.frame), "without group by too")
    end)

    -- Asked: the results in full color; their tooltip still says where one shows.
    it("shows the items it matches in full color, those in it first, saying where the others show", function()
      assert.are.same({ 53, 51, 50, 52, 54 }, ids(tab.grid), "Antidote, Bandage, Flask; then Crab, Elixir")
      assert.is_nil(entryOf(tab.grid, 50).note, "a group by's section is the category's")
      local crab = entryOf(tab.grid, 52)
      assert.is_falsy(crab.dim)
      assert.are.equal("Shows in Recent Items.", crab.note)
    end)

    it("saves it with Apply Rule, on only when it changed and has no mistake", function()
      assert.is_false(tab.apply.frame:IsEnabled())
      typed("broken (")
      assert.is_false(tab.apply.frame:IsEnabled())
      click(tab.apply)
      assert.are.equal(0, #updates())
      typed("type = trade goods")
      assert.is_true(tab.apply.frame:IsEnabled())
      click(tab.apply)
      assert.are.same({ "UpdateCategory", "Potions", { rule = "type = trade goods" } }, updates()[1])
      assert.is_false(tab.apply.frame:IsEnabled())
      typed("  ")
      click(tab.apply)
      assert.are.same({ "UpdateCategory", "Potions", { rule = "" } }, updates()[2])
    end)

    it("keeps what is typed while the same category shows, and shows another's rule", function()
      typed("ore")
      tab:Refresh(ctx())
      assert.are.equal("ore", tab.rule:GetText())
      editor.selected = "Midnight"
      tab:Refresh(ctx())
      assert.are.equal("exp = mid", tab.rule:GetText())
    end)

    it("shows a plugin's rule read-only", function()
      editor.selected = "Ores"
      tab:Refresh(ctx())
      assert.are.equal("ore", tab.rule:GetText())
      assert.is_false(tab.rule.editBox:IsEnabled())
      assert.is_false(tab.apply.frame:IsShown())
      assert.are.same({ 11 }, ids(tab.grid))
      editor.selected = "Potions"
      tab:Refresh(ctx())
      assert.is_true(tab.rule.editBox:IsEnabled())
      assert.is_true(tab.apply.frame:IsShown())
    end)

    -- Asked: suggestions at the cursor, as an IDE's, each saying how many items match, as the Search Results count
    -- them ("N results"; 0 results where it makes no whole rule).
    it("suggests at its cursor, each counted among the items of the bags it shows, in the Search Results' words", function()
      local asked
      override(completion, "Suggest", function(_, text, cursor, within)
        asked = { text, cursor, within }
        return { { label = "rarity", kind = "field", count = 3, text = "rarity ", cursor = 7, chain = true },
          { label = "rare", kind = "value", count = 1, text = "rare ", cursor = 5 },
          { label = "NOT", kind = "keyword", count = 0, text = "NOT ", cursor = 4 } }, { from = 1 }
      end)
      local result = tab.rule.opts.complete("ra", 2)
      assert.same({ "ra", 2 }, { asked[1], asked[2] })
      assert.same({ ["0_1"] = true, ["0_2"] = true, ["0_3"] = true, ["0_4"] = true, ["0_6"] = true, ["6_1"] = true,
        ["6_2"] = true }, asked[3], "the items of the bags the settings show")
      assert.are.equal(1, result.from)
      assert.same({ "rarity", "3 results" }, { result.items[1].text, result.items[1].note })
      assert.same({ "rare", "1 result" }, { result.items[2].text, result.items[2].note })
      assert.same({ "NOT", "0 results" }, { result.items[3].text, result.items[3].note })
      assert.same({ "rarity ", 7, true }, { result.items[1].value.text, result.items[1].value.cursor,
        result.items[1].value.chain })
      override(completion, "Suggest", function() return {}, { from = 1 } end)
      assert.is_nil(tab.rule.opts.complete("zz", 2))
    end)
  end)

  -- What a category does with its items on its own (automation.md §5): Auto Sell, and Destroy What Can't
  -- Be Sold, which needs Auto Sell on ("sell"; "destroy" is both). Asked: drawn as every other page's
  -- settings, rows of a section (the window's rows, next/settings/rows.lua), not controls of its own.
  describe("the Automation tab's settings", function()
    local sellOption, confirmOption, destroyOption

    before_each(function()
      sellOption, confirmOption, destroyOption = unpack(editor:AutomationOptions())
    end)

    it("are three switches, named and described", function()
      assert.are.same({ "toggle", "toggle", "toggle" }, { sellOption.kind, confirmOption.kind, destroyOption.kind })
      assert.are.equal("Auto Sell", sellOption.title)
      assert.are.equal("Confirm Auto Sell", confirmOption.title)
      assert.are.equal("Destroy What Can't Be Sold", destroyOption.title)
      for _, option in ipairs({ sellOption, confirmOption, destroyOption }) do
        assert.truthy(option.description:find("merchant", 1, true) or option.description:find("vendor", 1, true))
        assert.truthy(#option.keywords > 0)
      end
    end)

    it("show what the chosen category does, the other two only with Auto Sell", function()
      editor.selected = "Mats"
      assert.is_false(sellOption.get())
      assert.is_true(confirmOption.get(), "on by default")
      assert.is_false(destroyOption.get())
      assert.is_true(confirmOption.disabled())
      assert.is_true(destroyOption.disabled())
      filters.Mats.automation = "sell"
      assert.is_true(sellOption.get())
      assert.is_false(destroyOption.get())
      assert.is_false(confirmOption.disabled())
      assert.is_false(destroyOption.disabled())
      filters.Mats.automation = "destroy"
      filters.Mats.confirmSale = false
      assert.is_true(sellOption.get())
      assert.is_false(confirmOption.get())
      assert.is_true(destroyOption.get())
    end)

    it("save at once, Auto Sell turned off taking Destroy with it, and show the page's rows again", function()
      editor.selected = "Mats"
      sellOption.set(ctx(), true)
      destroyOption.set(ctx(), true)
      destroyOption.set(ctx(), false)
      destroyOption.set(ctx(), true)
      sellOption.set(ctx(), false)
      confirmOption.set(ctx(), false)
      confirmOption.set(ctx(), true)
      assert.are.same({
        { "UpdateCategory", "Mats", { automation = "sell" } },
        { "UpdateCategory", "Mats", { automation = "destroy" } },
        { "UpdateCategory", "Mats", { automation = "sell" } },
        { "UpdateCategory", "Mats", { automation = "destroy" } },
        { "UpdateCategory", "Mats", { automation = false } },
        { "UpdateCategory", "Mats", { confirmSale = false } },
        { "UpdateCategory", "Mats", { confirmSale = true } },
      }, updates())
      assert.are.equal(7, refreshed, "the other switches' state follows")
      assert.is_true(destroyOption.disabled())
    end)

    it("work for a plugin's category too", function()
      editor.selected = "Openable"
      sellOption.set(ctx(), true)
      assert.are.same({ { "UpdateCategory", "Openable", { automation = "sell" } } }, updates())
    end)

    it("change nothing with no category chosen", function()
      editor.selected = nil
      assert.is_false(sellOption.get())
      sellOption.set(ctx(), true)
      confirmOption.set(ctx(), false)
      assert.are.same({}, updates())
    end)
  end)

  -- Asked (#1280): Auto Deposit, and where to (Deposit Into: the bank or the Warbank), in the Automation tab, as
  -- settings rows; independent of the merchant settings.
  describe("the Auto Deposit settings", function()
    local depositOption, intoOption

    before_each(function()
      depositOption, intoOption = unpack(editor:DepositOptions())
    end)

    it("are a switch and a choice of bank, named and described", function()
      assert.are.same({ "toggle", "dropdown" }, { depositOption.kind, intoOption.kind })
      assert.are.equal("Auto Deposit", depositOption.title)
      assert.are.equal("Deposit Into", intoOption.title)
      assert.are.same({ "Bank", "Warbank" }, intoOption.items)
      for _, option in ipairs({ depositOption, intoOption }) do
        assert.truthy(option.description:find("bank", 1, true))
        assert.truthy(#option.keywords > 0)
      end
    end)

    it("show where the chosen category deposits, the bank only with Auto Deposit on", function()
      editor.selected = "Mats"
      assert.is_false(depositOption.get())
      assert.are.equal("Bank", intoOption.get(), "the bank by default")
      assert.is_true(intoOption.disabled())
      assert.is_nil(depositOption.disabled, "never needs Auto Sell")
      filters.Mats.deposit = "warbank"
      assert.is_true(depositOption.get())
      assert.are.equal("Warbank", intoOption.get())
      assert.is_false(intoOption.disabled())
      filters.Mats.deposit = "bank"
      assert.are.equal("Bank", intoOption.get())
    end)

    it("save at once and show the page's rows again", function()
      editor.selected = "Mats"
      depositOption.set(ctx(), true)
      intoOption.set(ctx(), "Warbank")
      intoOption.set(ctx(), "Bank")
      depositOption.set(ctx(), false)
      assert.are.same({
        { "UpdateCategory", "Mats", { deposit = "bank" } },
        { "UpdateCategory", "Mats", { deposit = "warbank" } },
        { "UpdateCategory", "Mats", { deposit = "bank" } },
        { "UpdateCategory", "Mats", { deposit = false } },
      }, updates())
      assert.are.equal(4, refreshed, "the bank's state follows")
      assert.is_true(intoOption.disabled())
    end)

    it("work for a plugin's category too", function()
      editor.selected = "Openable"
      depositOption.set(ctx(), true)
      assert.are.same({ { "UpdateCategory", "Openable", { deposit = "bank" } } }, updates())
    end)

    it("change nothing with no category chosen", function()
      editor.selected = nil
      assert.is_false(depositOption.get())
      depositOption.set(ctx(), true)
      intoOption.set(ctx(), "Warbank")
      assert.are.same({}, updates())
    end)
  end)

  -- Asked (issue #108): "global order goes in the bag's layout/order section, but then each category can have it's own
  -- sort order": a switch, and the three dropdowns a bag's Layout tab chooses its order with, read and saved as the
  -- category's own order.
  describe("the Item Order settings", function()
    local sort = addon:GetModule("Sort")
    local own, first, second, third

    local function shown()
      return { first.get(), second.get(), third.get() }
    end

    before_each(function()
      own, first, second, third = unpack(editor:ItemOrderOptions())
    end)

    it("are a switch and three dropdowns, named and described", function()
      assert.are.same({ "toggle", "dropdown", "dropdown", "dropdown" }, { own.kind, first.kind, second.kind, third.kind })
      assert.are.same({ "Own Item Order", "Item Order", "Then By", "And Then By" },
        { own.title, first.title, second.title, third.title })
      for _, option in ipairs({ own, first, second, third }) do
        assert.truthy(#option.description > 0)
        assert.truthy(#option.keywords > 0)
      end
      assert.is_nil(own.disabled)
    end)

    it("show the chosen category's own order, the dropdowns off while it takes its bag's", function()
      editor.selected = "Mats"
      assert.is_false(own.get())
      assert.are.same({ "Quality", "None", "None" }, shown(), "the default order")
      assert.is_true(first.disabled())
      assert.is_true(second.disabled())
      assert.is_true(third.disabled())
      filters.Mats.itemOrder = { "equipmentSlot", "itemLevel" }
      assert.is_true(own.get())
      assert.are.same({ "Equipment Slot", "Item Level", "None" }, shown())
      assert.is_false(first.disabled())
      assert.is_false(second.disabled())
      assert.is_false(third.disabled())
      filters.Mats.itemOrder = { "count" }
      assert.is_false(second.disabled())
      assert.is_true(third.disabled(), "And Then By needs Then By")
    end)

    it("list what a bag's dropdowns list", function()
      editor.selected = "Mats"
      filters.Mats.itemOrder = { "equipmentSlot", "itemLevel" }
      assert.are.same(sort:ItemOrderChoices({ "equipmentSlot", "itemLevel" }, 1), first.itemsFunction())
      assert.are.same(sort:ItemOrderChoices({ "equipmentSlot", "itemLevel" }, 2), second.itemsFunction())
      assert.are.same(sort:ItemOrderChoices({ "equipmentSlot", "itemLevel" }, 3), third.itemsFunction())
    end)

    it("save at once and show the page's rows again, for a plugin's category too", function()
      editor.selected = "Mats"
      own.set(ctx(), true)
      second.set(ctx(), "Item Level")
      first.set(ctx(), "Item Level")
      own.set(ctx(), false)
      editor.selected = "Openable"
      own.set(ctx(), true)
      assert.are.same({
        { "UpdateCategory", "Mats", { itemOrder = { "quality" } } },
        { "UpdateCategory", "Mats", { itemOrder = { "quality", "itemLevel" } } },
        { "UpdateCategory", "Mats", { itemOrder = { "itemLevel" } } },
        { "UpdateCategory", "Mats", { itemOrder = false } },
        { "UpdateCategory", "Openable", { itemOrder = { "quality" } } },
      }, updates())
      assert.are.equal(5, refreshed)
    end)

    it("change nothing with no category chosen, or a dropdown while the category takes its bag's order", function()
      editor.selected = nil
      assert.is_false(own.get())
      own.set(ctx(), true)
      first.set(ctx(), "Name")
      editor.selected = "Mats"
      first.set(ctx(), "Name")
      assert.are.same({}, updates())
    end)

    it("are a tab of their own while a category is chosen", function()
      editor.selected = "Mats"
      assert.is_true(editor:ItemOrderTabShown())
      editor.selected = nil
      assert.is_false(editor:ItemOrderTabShown())
    end)
  end)

  -- Asked: "'Skip Recent Items' ... 100% independent of autosell, etc. can apply to any category".
  describe("the Skip Recent Items setting", function()
    local option

    before_each(function()
      option = editor:RecentOptions()[1]
    end)

    it("is a switch, named and described, on with the category's setting", function()
      assert.are.equal("toggle", option.kind)
      assert.are.equal("Skip Recent Items", option.title)
      assert.truthy(option.description:find("Recent Items", 1, true))
      assert.truthy(#option.keywords > 0)
      editor.selected = "Mats"
      assert.is_false(option.get())
      filters.Mats.skipRecent = true
      assert.is_true(option.get())
      assert.is_nil(option.disabled, "never needs Auto Sell")
    end)

    it("saves at once and shows the page's rows again, for a plugin's category too", function()
      editor.selected = "Mats"
      option.set(ctx(), true)
      editor.selected = "Openable"
      option.set(ctx(), true)
      option.set(ctx(), false)
      assert.are.same({
        { "UpdateCategory", "Mats", { skipRecent = true } },
        { "UpdateCategory", "Openable", { skipRecent = true } },
        { "UpdateCategory", "Openable", { skipRecent = false } },
      }, updates())
      assert.are.equal(3, refreshed)
    end)

    it("changes nothing with no category chosen", function()
      editor.selected = nil
      assert.is_false(option.get())
      option.set(ctx(), true)
      assert.are.same({}, updates())
    end)
  end)

  describe("the Added Items tab", function()
    local tab

    before_each(function()
      tab = editor:CreateItemsTab(CreateFrame("Frame"), owner, bagsFn)
      editor.selected = "Mats"
      place(tab)
    end)

    it("shows the items added, by name, with their icons and qualities, and how many there are", function()
      assert.are.equal("2 added items", tab.count:GetText())
      assert.are.same({ 12, 11 }, ids(tab.grid), "Arcane Dust, Copper Ore")
      local ore = entryOf(tab.grid, 11)
      assert.are.equal(1100, ore.icon)
      assert.are.equal(3, ore.quality)
      assert.is_true(tab.grid.frame:IsShown())
      assert.is_false(tab.readOnly.frame:IsShown())
    end)

    it("fades an added item in your bags that shows in another category, saying where", function()
      local ore = entryOf(tab.grid, 11)
      assert.is_true(ore.dim)
      assert.are.equal("Shows in Junk instead.", ore.note)
      assert.is_falsy(entryOf(tab.grid, 12).dim)
    end)

    it("is shown again when a bag is read while it shows, not while it is hidden", function()
      tab.frame:GetParent():Show()
      tab.frame:Show()
      committed[BACKPACK]["0_4"].itemInfo.category = "Mats"
      for _, fn in ipairs(handlers["items/RefreshBackpack/Done"]) do fn(ctx()) end
      assert.is_falsy(entryOf(tab.grid, 11).dim, "it shows in Mats now")
      tab.frame:Hide()
      committed[BACKPACK]["0_4"].itemInfo.category = "Junk"
      for _, fn in ipairs(handlers["items/RefreshBackpack/Done"]) do fn(ctx()) end
      assert.is_falsy(entryOf(tab.grid, 11).dim, "hidden: read again when shown")
    end)

    it("keeps only the items whose name has what is typed in its filter", function()
      tab.filter.frame:SetText("ore")
      tab.filter.frame:GetScript("OnTextChanged")(tab.filter.frame, true)
      assert.are.same({ 11 }, ids(tab.grid))
      assert.are.equal("1 of 2 added items", tab.count:GetText())
    end)

    it("asks for the names it does not know yet, once, and shows the items again when they arrive", function()
      local loads, finish = 0, nil
      override(ContinuableContainer, "Create", function()
        loads = loads + 1
        local c = { added = {} }
        function c:AddContinuable(i) table.insert(self.added, i) end
        function c:ContinueOnLoad(fn) finish = fn end
        return c
      end)
      itemNames[11] = nil
      tab.frame:GetParent():Show()
      tab.frame:Show()
      tab:ShowItems()
      tab:ShowItems()
      assert.are.equal(1, loads)
      assert.are.same({ 12, 11 }, ids(tab.grid), "a name not known yet last")
      itemNames[11] = "Aardvark Ore"
      finish()
      assert.are.same({ 11, 12 }, ids(tab.grid))
    end)

    it("adds an item dropped anywhere on its items, and nothing that is not an item", function()
      _G._cursorType, _G._cursorItemID, _G._cursorHasItem = "money", 5, true
      tab.grid.frame:GetScript("OnReceiveDrag")(tab.grid.frame)
      assert.are.equal(0, #calls)
      _G._cursorType, _G._cursorItemID, _G._cursorHasItem = "item", 13, true
      itemNames[13] = "Bolt"
      local cell = tab.grid.cells[1]
      cell.frame:GetScript("OnReceiveDrag")(cell.frame)
      assert.are.same({ "AddPermanentItemToCategory", 13, "Mats" }, calls[#calls])
      assert.is_false(CursorHasItem())
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.same({ 12, 13, 11 }, ids(tab.grid))
    end)

    it("removes an item from a right click on it", function()
      local cell = tab.grid.cells[2]
      assert.are.equal(11, cell.entry.itemID)
      cell.frame:GetScript("OnClick")(cell.frame, "RightButton")
      nextMenu:Rows()[1].frame:GetScript("OnClick")(nextMenu:Rows()[1].frame, "LeftButton")
      assert.are.same({ "RemoveItemFromCategory", 11, "Mats" }, calls[#calls])
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.same({ 12 }, ids(tab.grid))
    end)

    it("removes every item after asking, with Remove All, off while there is none", function()
      click(tab.removeAll)
      assert.are.equal("Remove all 2 added items from 'Mats'? This cannot be undone.", nextDialog.text:GetText())
      answer("Cancel")
      assert.are.equal(0, #calls)
      click(tab.removeAll)
      answer("Remove All")
      assert.are.same({ "WipeCategory", "Mats" }, calls[#calls])
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.same({}, ids(tab.grid))
      assert.is_false(tab.removeAll.frame:IsEnabled())
    end)

    it("shows a plugin's items read-only: no drop, no removing", function()
      editor.selected = "Openable"
      tab:Refresh(ctx())
      assert.is_false(tab.grid.frame:IsShown())
      assert.is_true(tab.readOnly.frame:IsShown())
      assert.are.same({ 99 }, ids(tab.readOnly))
      assert.is_false(tab.removeAll.frame:IsShown())
      assert.is_nil(tab.readOnly.frame:GetScript("OnReceiveDrag"))
      assert.are.equal("The plugin that made this category adds these items.", tab.help:GetText())
    end)

    it("says, simply, how to add an item", function()
      assert.are.equal("Drag an item here to manually add it to this category.", tab.help:GetText())
      assert.are.equal("No items added yet.", tab.grid.empty:GetText())
    end)

    -- An item added and ignored lands elsewhere: ignoring wins (asked: "no matter if it's added in Added
    -- Items").
    it("fades an added item the category ignores, saying so", function()
      filters.Mats.ignoredItems = { [12] = true }
      tab:Refresh(ctx())
      local dust = entryOf(tab.grid, 12)
      assert.is_true(dust.dim)
      assert.are.equal("Ignored in this category.", dust.note)
    end)
  end)

  -- Asked: "a new tab next to 'Added Items' called 'Ignored Items', same interface/layout as Added Items,
  -- but items in this are *ignored* from the category" (docs/next-batch-2.md §2).
  describe("the Ignored Items tab", function()
    local tab

    before_each(function()
      filters.Mats.ignoredItems = { [11] = true }
      tab = editor:CreateItemsTab(CreateFrame("Frame"), owner, bagsFn, "ignored")
      editor.selected = "Mats"
      place(tab)
    end)

    it("shows the items ignored, how many, and where one in your bags shows", function()
      assert.are.equal("1 ignored item", tab.count:GetText())
      assert.are.same({ 11 }, ids(tab.grid))
      local ore = entryOf(tab.grid, 11)
      assert.are.equal(1100, ore.icon)
      assert.is_falsy(ore.dim)
      assert.are.equal("Shows in Junk.", ore.note)
    end)

    it("says how to ignore an item", function()
      assert.are.equal("Drag an item here so it never shows in this category.", tab.help:GetText())
      assert.are.equal("No items ignored.", tab.grid.empty:GetText())
    end)

    it("keeps only the items whose name has what is typed in its filter", function()
      filters.Mats.ignoredItems[12] = true
      tab:ShowItems()
      tab.filter.frame:SetText("dust")
      tab.filter.frame:GetScript("OnTextChanged")(tab.filter.frame, true)
      assert.are.same({ 12 }, ids(tab.grid))
      assert.are.equal("1 of 2 ignored items", tab.count:GetText())
    end)

    it("ignores an item dropped on it, for a plugin's category too", function()
      _G._cursorType, _G._cursorItemID, _G._cursorHasItem = "item", 13, true
      itemNames[13] = "Bolt"
      tab.grid.frame:GetScript("OnReceiveDrag")(tab.grid.frame)
      assert.are.same({ "IgnoreItem", 13, "Mats" }, calls[#calls])
      assert.is_false(CursorHasItem())
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.same({ 13, 11 }, ids(tab.grid))
      editor.selected = "Openable"
      tab:Refresh(ctx())
      assert.is_true(tab.grid.frame:IsShown(), "editable")
      assert.is_false(tab.readOnly.frame:IsShown())
      assert.is_true(tab.removeAll.frame:IsShown())
      assert.are.equal("Drag an item here so it never shows in this category.", tab.help:GetText())
      _G._cursorType, _G._cursorItemID, _G._cursorHasItem = "item", 14, true
      itemNames[14] = "Gear"
      tab.grid.frame:GetScript("OnReceiveDrag")(tab.grid.frame)
      assert.are.same({ "IgnoreItem", 14, "Openable" }, calls[#calls])
    end)

    it("stops ignoring an item from a right click on it", function()
      local cell = tab.grid.cells[1]
      cell.frame:GetScript("OnClick")(cell.frame, "RightButton")
      nextMenu:Rows()[1].frame:GetScript("OnClick")(nextMenu:Rows()[1].frame, "LeftButton")
      assert.are.same({ "UnignoreItem", 11, "Mats" }, calls[#calls])
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.same({}, ids(tab.grid))
    end)

    it("stops ignoring every item after asking, with Remove All", function()
      click(tab.removeAll)
      assert.are.equal("Remove all 1 ignored item from 'Mats'? This cannot be undone.", nextDialog.text:GetText())
      answer("Remove All")
      assert.are.same({ "ClearIgnoredItems", "Mats" }, calls[#calls])
      assert.are.same({ "bags/Rederive", { resetLayout = true, buttons = true } }, sent[#sent])
      assert.are.same({}, ids(tab.grid))
      assert.is_false(tab.removeAll.frame:IsEnabled())
    end)
  end)
end)
