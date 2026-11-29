-- items_spec.lua -- Unit tests for data/items.lua

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

-- Ensure all dependencies exist before loading items.lua
LoadBetterBagsModule("core/context.lua")
LoadBetterBagsModule("core/events.lua")
local events = addon:GetModule("Events")
events:Init()

-- Stubs for modules items.lua depends on
local debug = StubBetterBagsModule("Debug")
debug.Log = function() end
debug.Inspect = function() end

local database = StubBetterBagsModule("Database")
local const = StubBetterBagsModule("Constants")
local L = StubBetterBagsModule("Localization")
function L:G(key) return key end

local equipmentSets = StubBetterBagsModule("EquipmentSets")
equipmentSets.GetItemSets = function() return nil end
-- RunRefresh rebuilds the equipment-set location map each sweep.
equipmentSets.Update = equipmentSets.Update or function() end

local tooltipScanner = StubBetterBagsModule("TooltipScanner")
tooltipScanner.GetTooltipText = function() return "" end

LoadBetterBagsModule("util/query.lua")
LoadBetterBagsModule("util/trees/trees.lua")
LoadBetterBagsModule("util/trees/intervaltree.lua")
LoadBetterBagsModule("data/search.lua")
LoadBetterBagsModule("core/async.lua")
local async = addon:GetModule("Async")
async.Yield = function() end
LoadBetterBagsModule("data/stacks.lua")
ResetModuleStub("Binding", "data/binding.lua")
LoadBetterBagsModule("data/binding.lua")

local categories
local ok = pcall(function() return addon:GetModule("Categories") end)
if not ok then
  categories = StubBetterBagsModule("Categories")
else
  categories = addon:GetModule("Categories")
end
categories.HiddenIn = categories.HiddenIn or function() return false end
categories.CategoryIn = categories.CategoryIn or function() return nil end
categories.ConvertNamed = categories.ConvertNamed or function() return false end
categories.GetSortedSearchCategories = categories.GetSortedSearchCategories or function() return {} end
categories.GetCustomCategory = categories.GetCustomCategory or function() return nil, nil end
categories.DoesCategoryExist = categories.DoesCategoryExist or function() return false end

-- Set up constants
const.BAG_KIND = { UNDEFINED = -1, BACKPACK = 0, BANK = 1 }
const.BAG_VIEW = { UNDEFINED = 0, SECTION_GRID = 2, SECTION_ALL_BAGS = 4 }
const.BANK_BAGS = { [6] = 6, [7] = 7, [8] = 8, [9] = 9, [10] = 10, [11] = 11 }
const.ACCOUNT_BANK_BAGS = { [13] = 13, [14] = 14, [15] = 15, [16] = 16, [17] = 17 }
const.BACKPACK_BAGS = { [0] = 0, [1] = 1, [2] = 2, [3] = 3, [4] = 4 }
const.BINDING_SCOPE = {
  UNKNOWN = 0,
  NONBINDING = 1,
  BOUND = 2,
  BOE = 3,
  BOU = 4,
  QUEST = 5,
  SOULBOUND = 6,
  REFUNDABLE = 7,
  ACCOUNT = 8,
  BNET = 9,
  WUE = 10,
}
const.ITEM_QUALITY = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }
const.BAG_SUBTYPE_TO_QUALITY = { [0] = 1, [1] = 2, [2] = 2, [3] = 2, [4] = 2, [99] = 2 }
const.SEARCH_CATEGORY_GROUP_BY = { NONE = 0, TYPE = 1, SUBTYPE = 2, EXPANSION = 3 }
const.EXPANSION_MAP = { [0] = "Classic", [1] = "Burning Crusade", [2] = "Wrath", [9] = "The War Within" }
const.TRADESKILL_MAP = { [0] = "Tailoring", [1] = "Leatherworking", [2] = "Blacksmithing" }
const.BINDING_MAP = {
  [0] = "",
  [1] = "boe",
  [2] = "soulbound",
}
const.BRIEF_EXPANSION_MAP = {
  [0] = "classic",
  [1] = "bc",
  [2] = "wotlk",
  [3] = "cata",
  [9] = "tww",
}
const.INVENTORY_TYPE_TO_INVENTORY_SLOTS = {
  [1] = {1},
}

_G.Enum = _G.Enum or {}
_G.Enum.ItemClass = _G.Enum.ItemClass or { Tradegoods = 7, Container = 1 }

database.GetUpgradeIconProvider = database.GetUpgradeIconProvider or function() return "None" end
database.GetUpgradeIconProviderUserSet = function() return true end
database.GetNewItemTime = function() return 30 end
database.GetStackingOptions = function()
  return { dontMergeTransmog = false }
end
database.GetCategoryFilter = function() return false end
database.GetEnableBankBag = function() return false end
database.GetMarkRecentItems = function() return false end
database.GetShowAllFreeSpace = function() return true end
database.GetShowFreeSpace = function() return true end

addon.isRetail = true
addon.isClassic = false

-- Stub Stacks inside setups, as we're JIT-loading Stacks
local stacksMod = StubBetterBagsModule("Stacks")
stacksMod.Create = function()
  return {
    RemoveFromStack = function() end,
    AddToStack = function() end,
    Clear = function() end,
    GetStackInfo = function() return nil end,
  }
end

-- Load the new items module
ResetModuleStub("Items", "data/items.lua")
LoadBetterBagsModule("data/items.lua")
LoadBetterBagsModule("data/slots.lua")
local items = addon:GetModule("Items")

-- Every test starts from the same state, whatever ran before it (busted --shuffle runs the tests of
-- this file in any order): fresh Items and Search state (the search index is only made by Init), and,
-- once it ends, the constants as this file sets them and the ItemLocation and ItemButtonUtil mocks
-- (spec/helpers/wow_mocks.lua), which some tests replace.
local constBaseline = {}
for key, value in pairs(const) do constBaseline[key] = value end
local savedItemLocation, savedItemButtonUtil = _G.ItemLocation, _G.ItemButtonUtil

before_each(function()
  items:Init()
  addon:GetModule("Search"):Init()
end)

after_each(function()
  for key in pairs(const) do
    if constBaseline[key] == nil then const[key] = nil end
  end
  for key, value in pairs(constBaseline) do const[key] = value end
  _G.ItemLocation, _G.ItemButtonUtil = savedItemLocation, savedItemButtonUtil
end)

describe("Items (New Data Farming Engine)", function()
  before_each(function()
    items:Init()
  end)

  describe("Initialization & Stubs", function()
    it("initializes empty slots, caches and lists safely", function()
      assert.is_not_nil(items.searchCache)
      assert.is_not_nil(items.categoryPriorityCache)
      assert.is_not_nil(items._newItemTimers)
      assert.is_not_nil(items.slotInfo)
    end)

    it("has stubs for all legacy methods to prevent crash on boot", function()
      -- Assert stubs exist and can be called safely
      assert.is_nil(items:GetSearchCategory(0, "0_1"))
      assert.is_nil(items:GetStackData({}))

      local called = false
      items:Restack({}, 0, function() called = true end)
      assert.is_true(called)
    end)
  end)

  describe("Utility Methods", function()
    it("GetSlotKey formats bag and slot", function()
      local data = { bagid = 3, slotid = 5 }
      assert.are.equal("3_5", items:GetSlotKey(data))
    end)

    it("GetBagKindFromBagID matches backpack and bank bags", function()
      assert.are.equal(const.BAG_KIND.BACKPACK, items:GetBagKindFromBagID(1))
      assert.are.equal(const.BAG_KIND.BANK, items:GetBagKindFromBagID(6))
    end)
  end)

  -- The vendor price of one item, as Auto Sell's total and the Sell Price item orders (issue #1303) read it.
  describe("sell price (items:SellPriceOf)", function()
    it("is the price of the item in the slot, its link's, once its data has loaded", function()
      local data = MockData.ItemData({ sellPrice = 5, traits = { sellPrice = 120, stats = {} } })
      assert.are.equal(120, items:SellPriceOf(data))
    end)

    it("is its base item's price, by item ID, for an item read cold", function()
      local data = MockData.ItemData({ sellPrice = 5 })
      assert.are.equal(5, items:SellPriceOf(data))
    end)

    it("is 0 when the client gave no price", function()
      local data = MockData.ItemData({})
      data.itemInfo.sellPrice = nil
      assert.are.equal(0, items:SellPriceOf(data))
    end)

    -- The retail 12.1.5 capture's Mark of Honor (137642): a price of 1 copper, flagged as one no merchant buys
    -- (automation.md §2), as Auto Sell reads it.
    it("is 0 for an item no merchant buys (the slot's hasNoValue), whatever its price", function()
      local data = MockData.ItemData({ sellPrice = 1, traits = { sellPrice = 1, stats = {} } })
      data.containerInfo.hasNoValue = true
      assert.are.equal(0, items:SellPriceOf(data))
    end)
  end)

  describe("Harvesting Engine", function()
    local savedContainerIDToInventoryID
    local savedGetItemSubClassInfo
    local savedGetInventoryItemLink
    local savedGetContainerNumSlots
    local savedGetContainerItemID
    local savedGetContainerItemLink
    local savedGetContainerItemInfo

    before_each(function()
      savedContainerIDToInventoryID = _G.C_Container.ContainerIDToInventoryID
      savedGetItemSubClassInfo = _G.C_Item.GetItemSubClassInfo
      savedGetInventoryItemLink = _G.GetInventoryItemLink
      savedGetContainerNumSlots = _G.C_Container.GetContainerNumSlots
      savedGetContainerItemID = _G.C_Container.GetContainerItemID
      savedGetContainerItemLink = _G.C_Container.GetContainerItemLink
      savedGetContainerItemInfo = _G.C_Container.GetContainerItemInfo

      _G.C_Container.ContainerIDToInventoryID = function() return nil end
      _G.C_Item.GetItemSubClassInfo = function() return "MockSubClass" end
      _G.GetInventoryItemLink = function() return nil end

      -- Default mock container state (empty bag)
      _G.C_Container.GetContainerNumSlots = function(bagid) return 2 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return nil end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return nil end
      _G.C_Container.GetContainerItemInfo = function(bagid, slotid) return nil end
    end)

    after_each(function()
      _G.C_Container.ContainerIDToInventoryID = savedContainerIDToInventoryID
      _G.C_Item.GetItemSubClassInfo = savedGetItemSubClassInfo
      _G.GetInventoryItemLink = savedGetInventoryItemLink
      _G.C_Container.GetContainerNumSlots = savedGetContainerNumSlots
      _G.C_Container.GetContainerItemID = savedGetContainerItemID
      _G.C_Container.GetContainerItemLink = savedGetContainerItemLink
      _G.C_Container.GetContainerItemInfo = savedGetContainerItemInfo
    end)

    it("harvests correct physical data from a mocked bag configuration", function()
      -- Stub C_Container calls to return a valid item in bag 0 slot 1
      _G.C_Container.GetContainerItemID = function(bagid, slotid)
        if bagid == 0 and slotid == 1 then return 12345 end
        return nil
      end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid)
        if bagid == 0 and slotid == 1 then return "|cff0070dd|Hitem:12345|h[Test Sword]|h|r" end
        return nil
      end

      -- Mock C_Item.GetItemInfo
      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        return "Test Sword", "|cff0070dd|Hitem:12345|h[Test Sword]|h|r", 3, 100, 1, "Weapon", "One-Handed Swords", 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      local itemsMap = items:Harvest(const.BAG_KIND.BACKPACK, { [0] = 0 })

      _G.C_Item.GetItemInfo = savedGetItemInfo

      -- Check harvested items map
      assert.is_not_nil(itemsMap)
      assert.is_not_nil(itemsMap["0_1"])
      assert.is_false(itemsMap["0_1"].isItemEmpty)
      assert.are.equal(12345, itemsMap["0_1"].itemInfo.itemID)
      assert.are.equal("Test Sword", itemsMap["0_1"].itemInfo.itemName)

      -- Check slot 2 which was mocked empty
      assert.is_not_nil(itemsMap["0_2"])
      assert.is_true(itemsMap["0_2"].isItemEmpty)
    end)

    -- Issue #202: a keystone read from its bag slot carries its level, from the slot's own link.
    it("reads a keystone's level from its bag slot's link", function()
      _G.C_Container.GetContainerItemID = function(bagid, slotid)
        if bagid == 0 and slotid <= 2 then return slotid == 1 and 180653 or 12345 end
      end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid)
        if bagid == 0 and slotid == 1 then return "|cnIQ4:|Hkeystone:180653:503:12:10:0:0:0|h[Keystone: Ara-Kara (12)]|h|r" end
        if bagid == 0 and slotid == 2 then return "|cff0070dd|Hitem:12345|h[Test Sword]|h|r" end
      end
      local itemsMap = items:Harvest(const.BAG_KIND.BACKPACK, { [0] = 0 })
      assert.are.equal(12, itemsMap["0_1"].itemInfo.keystoneLevel)
      assert.is_nil(itemsMap["0_2"].itemInfo.keystoneLevel)
    end)
  end)

  -- Regression for issue #1090: on login with very full bags the item cache is cold,
  -- so C_Item.GetItemInfo(itemID) returns nil type/subtype and every affected item was
  -- dumped into "Everything". The categorization-relevant fields (itemType, itemSubType,
  -- itemEquipLoc, classID, subclassID) are ALL available from C_Item.GetItemInfoInstant,
  -- which never queries the server and always returns for a valid item, so categorization
  -- must be sourced from it and stay correct even when GetItemInfo is cold.
  describe("Cold item cache categorization (login, issue #1090)", function()
    local savedGetItemInfo
    local savedGetItemInfoInstant
    local savedGetContainerNumSlots
    local savedGetContainerItemID
    local savedGetContainerItemLink
    local savedGetContainerItemInfo
    local savedGetCategoryFilter

    before_each(function()
      savedGetItemInfo = _G.C_Item.GetItemInfo
      savedGetItemInfoInstant = _G.C_Item.GetItemInfoInstant
      savedGetContainerNumSlots = _G.C_Container.GetContainerNumSlots
      savedGetContainerItemID = _G.C_Container.GetContainerItemID
      savedGetContainerItemLink = _G.C_Container.GetContainerItemLink
      savedGetContainerItemInfo = _G.C_Container.GetContainerItemInfo
      savedGetCategoryFilter = database.GetCategoryFilter

      -- A single valid item in bag 0 slot 1.
      _G.C_Container.GetContainerNumSlots = function(bagid) return bagid == 0 and 1 or 0 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid)
        if bagid == 0 and slotid == 1 then return 12345 end
        return nil
      end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid)
        if bagid == 0 and slotid == 1 then return "|cff0070dd|Hitem:12345|h[Cold Sword]|h|r" end
        return nil
      end
      _G.C_Container.GetContainerItemInfo = function() return nil end

      -- COLD CACHE: GetItemInfo returns nothing (exactly what an uncached item returns
      -- during the login sweep).
      _G.C_Item.GetItemInfo = function() return nil end

      -- GetItemInfoInstant is cold-proof and returns the instant fields:
      -- itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subClassID.
      _G.C_Item.GetItemInfoInstant = function()
        return 12345, "Weapon", "One-Handed Swords", "INVTYPE_WEAPON", 134400, 2, 7
      end

      -- Only the Type filter is on, so a warm categorization yields exactly "Weapon".
      database.GetCategoryFilter = function(_, _, filter)
        return filter == "Type"
      end
    end)

    after_each(function()
      _G.C_Item.GetItemInfo = savedGetItemInfo
      _G.C_Item.GetItemInfoInstant = savedGetItemInfoInstant
      _G.C_Container.GetContainerNumSlots = savedGetContainerNumSlots
      _G.C_Container.GetContainerItemID = savedGetContainerItemID
      _G.C_Container.GetContainerItemLink = savedGetContainerItemLink
      _G.C_Container.GetContainerItemInfo = savedGetContainerItemInfo
      database.GetCategoryFilter = savedGetCategoryFilter
    end)

    it("categorizes a cold-cache item by its instant type, not into Everything", function()
      local ctx = { Get = function() return nil end, Set = function() end }
      local itemsMap = items:Harvest(const.BAG_KIND.BACKPACK, { [0] = 0 })
      local data = itemsMap["0_1"]

      assert.is_not_nil(data)
      assert.is_false(data.isItemEmpty)
      -- The instant type/subtype must have been captured despite the cold GetItemInfo.
      assert.are.equal("Weapon", data.itemInfo.itemType)
      assert.are.equal("One-Handed Swords", data.itemInfo.itemSubType)
      assert.are.equal("INVTYPE_WEAPON", data.itemInfo.itemEquipLoc)
      assert.are.equal(2, data.itemInfo.classID)
      assert.are.equal(7, data.itemInfo.subclassID)

      -- The bug: this resolved to "Everything". It must be the real type.
      assert.are.equal("Weapon", items:GetCategory(ctx, data))
    end)
  end)

  -- Show Bags names each backpack bag "#<n>: <name>"; the keyring comes after the last bag.
  describe("keyring section name (Show Bags)", function()
    local savedBags, savedKeyring

    before_each(function()
      savedBags = const.BACKPACK_BAGS
      savedKeyring = Enum.BagIndex.Keyring
    end)

    after_each(function()
      const.BACKPACK_BAGS = savedBags
      Enum.BagIndex.Keyring = savedKeyring
    end)

    it("numbers the Classic Era keyring after bags 0-4", function()
      Enum.BagIndex.Keyring = -2
      const.BACKPACK_BAGS = { [0] = 0, [1] = 1, [2] = 2, [3] = 3, [4] = 4, [-2] = -2 }
      assert.are.equal("#6: Keyring", items:GetBagName(-2))
    end)

    -- Issue #1121: Forever has a reagent bag (bag 5, "#6") as well as a keyring.
    it("numbers the Forever keyring after the reagent bag", function()
      Enum.BagIndex.Keyring = -1
      const.BACKPACK_BAGS = { [0] = 0, [1] = 1, [2] = 2, [3] = 3, [4] = 4, [5] = 5, [-1] = -1 }
      assert.are.equal("#7: Keyring", items:GetBagName(-1))
    end)
  end)

  -- The quality search field: an item's crafting quality tier (docs/vendor-compat.md).
  describe("crafting quality", function()
    local saved

    before_each(function()
      saved = { api = _G.C_TradeSkillUI, reagent = C_TradeSkillUI.GetItemReagentQualityByItemInfo,
        crafted = C_TradeSkillUI.GetItemCraftedQualityByItemInfo }
    end)

    after_each(function()
      _G.C_TradeSkillUI = saved.api
      C_TradeSkillUI.GetItemReagentQualityByItemInfo = saved.reagent
      C_TradeSkillUI.GetItemCraftedQualityByItemInfo = saved.crafted
    end)

    it("is a reagent's tier, else a crafted item's, as Blizzard's item buttons read it", function()
      local asked, askedCrafted = {}, {}
      C_TradeSkillUI.GetItemReagentQualityByItemInfo = function(info)
        table.insert(asked, info)
        return info == "reagent" and 2 or nil
      end
      C_TradeSkillUI.GetItemCraftedQualityByItemInfo = function(info)
        table.insert(askedCrafted, info)
        return 4
      end
      assert.are.equal(2, items:CraftingQualityOf("reagent"))
      assert.are.equal(4, items:CraftingQualityOf("crafted"))
      assert.are.same({ "reagent", "crafted" }, asked)
      assert.are.same({ "crafted" }, askedCrafted, "a reagent's crafted tier is never asked for")
      C_TradeSkillUI.GetItemCraftedQualityByItemInfo = function() return nil end
      assert.is_nil(items:CraftingQualityOf("plain"))
    end)

    it("is nothing on a client without crafting quality", function()
      C_TradeSkillUI.GetItemReagentQualityByItemInfo = nil
      C_TradeSkillUI.GetItemCraftedQualityByItemInfo = nil
      assert.is_nil(items:CraftingQualityOf(42))
      _G.C_TradeSkillUI = nil
      assert.is_nil(items:CraftingQualityOf(42))
    end)
  end)

  -- What the search knows of an item beyond its name and type (docs/vendor-compat.md, "Proposed:
  -- new fields"): read from the slot's link, and only once the item's data has loaded (rule #1,
  -- data-loader.md §19). An item read cold has no traits until it is read again.
  describe("item traits", function()
    local saved, link, base
    local function savedOf(t, k) return { t, k, t[k] } end

    before_each(function()
      link = "|cffa335ee|Hitem:42::::::::80::::2:6652:10390::::|h[Gleaming Blade]|h|r"
      base = "|cffffffff|Hitem:42::::::::80:::::|h[Gleaming Blade]|h|r"
      saved = {
        savedOf(_G, "C_TradeSkillUI"), savedOf(_G, "C_PetJournal"),
        savedOf(C_Item, "GetItemInfo"), savedOf(C_Item, "GetItemStats"), savedOf(C_Item, "IsEquippableItem"),
        savedOf(C_Item, "GetItemSpell"), savedOf(C_Item, "IsCosmeticItem"), savedOf(C_Item, "GetItemUpgradeInfo"),
        savedOf(C_Item, "GetDetailedItemLevelInfo"),
        savedOf(_G, "ITEM_MOD_CRIT_RATING_SHORT"), savedOf(_G, "ITEM_MOD_HASTE_RATING_SHORT"),
        savedOf(_G, "C_TransmogCollection"),
      }
      _G.ITEM_MOD_CRIT_RATING_SHORT = "Critical Strike"
      _G.ITEM_MOD_HASTE_RATING_SHORT = "Haste"
      -- The link describes the item in the slot, the item ID its base item: they answer differently.
      C_Item.GetItemInfo = function(info)
        if info == link then
          return "Gleaming Blade", link, 4, 600, 70, "Weapon", "Swords", 1, "INVTYPE_WEAPON", 1, 52000, 2, 7, 2, 10
        end
        return "Gleaming Blade", base, 4, 580, 68, "Weapon", "Swords", 1, "INVTYPE_WEAPON", 1, 41000, 2, 7, 1, 10
      end
      C_Item.GetItemStats = function(l)
        if l == link then
          return { ITEM_MOD_HASTE_RATING_SHORT = 120, ITEM_MOD_CRIT_RATING_SHORT = 80, ITEM_MOD_NOT_A_GLOBAL_SHORT = 1 }
        end
        return {}
      end
      C_Item.IsEquippableItem = function(l) return l == link end
      C_Item.GetItemSpell = function(l) if l == link then return "Gleam", 1234 end end
      C_Item.IsCosmeticItem = function(l) return l == link and false or nil end
      C_Item.GetItemUpgradeInfo = function(l)
        if l == link then
          return { currentLevel = 3, maxLevel = 6, maxItemLevel = 619, trackString = "Hero", trackStringID = 1 }
        end
      end
      _G.C_PetJournal = { GetPetInfoByItemID = function() return nil end }
      _G.C_TradeSkillUI = { GetItemReagentQualityByItemInfo = function() return nil end,
        GetItemCraftedQualityByItemInfo = function(l) return l == link and 3 or 1 end }
      -- A retail capture: nothing for an item without an appearance, the two IDs for the cloak.
      _G.C_TransmogCollection = { GetItemInfo = function(l) if l == link then return 1001, 2002 end end }
    end)

    after_each(function()
      for i = #saved, 1, -1 do saved[i][1][saved[i][2]] = saved[i][3] end
    end)

    it("reads the required level, max stack and sell price from the slot's link", function()
      local props = items:ReadItemProperties(42, link)
      assert.are.equal(70, props.traits.minLevel)
      assert.are.equal(1, props.traits.stackSize)
      assert.are.equal(52000, props.traits.sellPrice)
      assert.are.equal(2, props.bindType, "the link's bind type, as before")
      assert.are.equal(68, props.itemMinLevel, "the fields read by item ID stay as they were")
    end)

    it("reads what the item is from its link", function()
      local t = items:ReadItemProperties(42, link).traits
      assert.are.equal(3, t.craftingQuality, "a crafted item's tier is its own")
      assert.is_true(t.isEquipment)
      assert.is_true(t.hasUse)
      assert.is_false(t.isCosmetic)
      assert.is_false(t.isPet)
      assert.are.same({ "Critical Strike", "Haste" }, t.stats, "the stats' names, sorted, unknown keys left out")
      assert.is_true(t.transmoggable, "it has an appearance")
      assert.are.same({ 1001, 2002 }, { t.appearanceID, t.sourceID })
      _G.C_TransmogCollection.GetItemInfo = function() end
      assert.is_false(items:ReadItemProperties(42, link).traits.transmoggable)
    end)

    it("reads the upgrade track of equipment, as Vendor does", function()
      local t = items:ReadItemProperties(42, link).traits
      assert.are.equal("Hero", t.upgradeTrack)
      assert.are.equal(3, t.upgradeLevel)
      assert.are.equal(6, t.upgradeMax)
      assert.are.equal(619, t.upgradeMaxItemLevel)
      local asked = 0
      C_Item.IsEquippableItem = function() return false end
      C_Item.GetItemUpgradeInfo = function() asked = asked + 1 end
      t = items:ReadItemProperties(42, link).traits
      assert.is_nil(t.upgradeTrack)
      assert.are.equal(0, asked, "not asked for an item that is not equipment")
    end)

    it("has no upgrade track for equipment the client gives none", function()
      C_Item.GetItemUpgradeInfo = function() return { currentLevel = 0, maxLevel = 0, maxItemLevel = 600 } end
      local t = items:ReadItemProperties(42, link).traits
      assert.is_nil(t.upgradeTrack)
      assert.is_nil(t.upgradeMaxItemLevel)
    end)

    -- Issue #1332: Midnight's client answers 0 for the item level a track reaches (Vendor works it out
    -- since, itemproperties.lua getMaxItemLevelForUpgradeInfo), which put every track level with every
    -- other under Upgrade Track. The item's own level and rank give it: each rank adds 3 item levels, 4
    -- from a level of 12 modulo 13. Each track's item levels by rank, 1/6 to 6/6: Season 2's published
    -- ranges (Adventurer 266-282 ... Myth 318-334) and Season 1's Hero and Myth (259-276, 272-289).
    describe("the item level a track reaches, when the client answers 0", function()
      local TRACKS = {
        { "Adventurer", { 266, 269, 272, 276, 279, 282 } },
        { "Veteran", { 279, 282, 285, 289, 292, 295 } },
        { "Champion", { 292, 295, 298, 302, 305, 308 } },
        { "Hero", { 305, 308, 311, 315, 318, 321 } },
        { "Myth", { 318, 321, 324, 328, 331, 334 } },
        { "Hero", { 259, 263, 266, 269, 272, 276 } },
        { "Myth", { 272, 276, 279, 282, 285, 289 } },
      }

      -- The client as Midnight's answers: the track and its ranks, 0 for the item level it reaches, and the
      -- link's item level (the base item's by item ID, as ReadItemProperties asks too).
      local function answer(track, rank, level)
        C_Item.GetItemUpgradeInfo = function(l)
          if l == link then
            return { currentLevel = rank, maxLevel = 6, maxItemLevel = 0, trackString = track, trackStringID = 974 }
          end
        end
        C_Item.GetDetailedItemLevelInfo = function(info)
          if info == link then return level, false, level end
          return 580, false, 580
        end
      end

      it("is the item level at the track's last rank, from any rank", function()
        for _, entry in ipairs(TRACKS) do
          local track, levels = entry[1], entry[2]
          for rank, level in ipairs(levels) do
            answer(track, rank, level)
            local t = items:ReadItemProperties(42, link).traits
            assert.are.equal(track, t.upgradeTrack)
            assert.are.equal(levels[6], t.upgradeMaxItemLevel,
              track .. " " .. rank .. "/6 at " .. level .. " reaches " .. levels[6])
          end
        end
      end)

      it("has the issue's Hero 1/6 at 305 reach 321, past the 308 of a Champion 6/6 at 308", function()
        answer("Hero", 1, 305)
        local hero = items:ReadItemProperties(42, link).traits.upgradeMaxItemLevel
        answer("Champion", 6, 308)
        local champion = items:ReadItemProperties(42, link).traits.upgradeMaxItemLevel
        assert.are.same({ 321, 308 }, { hero, champion })
      end)

      it("is the client's own when it gives one, without asking the link's item level", function()
        local asked = 0
        C_Item.GetDetailedItemLevelInfo = function(info)
          if info == link then asked = asked + 1 end
          return 580, false, 580
        end
        assert.are.equal(619, items:ReadItemProperties(42, link).traits.upgradeMaxItemLevel)
        assert.are.equal(0, asked)
      end)

      it("stays the client's 0 when the link has no item level", function()
        answer("Hero", 1, 305)
        C_Item.GetDetailedItemLevelInfo = function(info)
          if info ~= link then return 580, false, 580 end
        end
        local t = items:ReadItemProperties(42, link).traits
        assert.are.equal("Hero", t.upgradeTrack)
        assert.are.equal(0, t.upgradeMaxItemLevel)
      end)
    end)

    -- A retail dump's Adventurer cloak (spec/fixtures/dump_retail_12_1_5.lua): a track string with
    -- no levels, and no upgrade line in its tooltip. Not a track the game shows.
    it("has no upgrade track for a track string with no levels", function()
      C_Item.GetItemUpgradeInfo = function()
        return { currentLevel = 0, maxLevel = 0, maxItemLevel = 0, trackString = "Adventurer", trackStringID = 971 }
      end
      local t = items:ReadItemProperties(42, link).traits
      assert.is_nil(t.upgradeTrack)
      assert.is_nil(t.upgradeMaxItemLevel)
    end)

    -- How many of a pet species the account has: C_PetJournal.GetNumCollectedInfo returns numOwned,
    -- maxAllowed (Blizzard_PetBattleUI.lua). A login capture had C_PetJournal.GetNumPets report 0
    -- owned until PET_JOURNAL_LIST_UPDATE, so nothing is asked before the journal has loaded.
    it("knows a pet's counts only once the pet journal has loaded", function()
      local asked = 0
      _G.C_PetJournal = { GetNumCollectedInfo = function(species)
        asked = asked + 1
        return species == 635 and 2 or 0, 3
      end }
      items._petJournalLoaded = false
      _G.C_PetJournal.GetNumPets = function() return 2014, 0 end
      assert.is_nil(items:PetCountsOf(635))
      assert.are.equal(0, asked)
      items._petJournalLoaded = true
      assert.are.same({ 2, 3 }, { items:PetCountsOf(635) })
      assert.is_nil(items:PetCountsOf(nil), "no species, no counts")
      _G.C_PetJournal = {}
      assert.is_nil(items:PetCountsOf(635), "a client without the API")
      items._petJournalLoaded = false
    end)

    -- Whether an item's appearance is collected, every way Vendor asks (itemproperties.lua): its own
    -- source, any source of the appearance, the item itself. Captures had the collection count 0
    -- until the player entered the world, then 3,083 (on a login and a reload).
    describe("appearances", function()
      local savedApis, cloak, traits, counts, own, others, byItem

      before_each(function()
        savedApis = { _G.C_TransmogCollection, _G.GetTime }
        cloak = "|cff0070dd|Hitem:42::::::::80:::::|h[Cloak]|h|r"
        traits = { appearanceID = 1001, sourceID = 2002 }
        counts, own, others, byItem = 3083, false, false, false
        _G.C_TransmogCollection = {
          GetCategoryCollectedCount = function(category) return category == 1 and counts or 0 end,
          PlayerHasTransmogItemModifiedAppearance = function(source) return source == 2002 and own end,
          GetAppearanceSources = function(appearance)
            return { { sourceID = 2002, isCollected = own }, { sourceID = 2003, isCollected = others } }
          end,
          PlayerHasTransmogByItemInfo = function(l) return l == cloak and byItem end,
        }
        items._appearancesLoaded = false
      end)

      after_each(function()
        _G.C_TransmogCollection, _G.GetTime = savedApis[1], savedApis[2]
        items._appearancesLoaded = false
      end)

      it("says nothing before the collection has loaded", function()
        counts = 0
        assert.is_nil(items:AppearanceStateOf(traits, cloak))
        counts = 3083
        _G.GetTime = function() return 2 end
        assert.are.same({ false, false }, { items:AppearanceStateOf(traits, cloak) })
      end)

      it("asks whether the collection has loaded once a frame until it has", function()
        counts = 0
        local asked = 0
        local count = _G.C_TransmogCollection.GetCategoryCollectedCount
        _G.C_TransmogCollection.GetCategoryCollectedCount = function(c) asked = asked + 1 return count(c) end
        _G.GetTime = function() return 5 end
        items:AppearanceStateOf(traits, cloak)
        local once = asked
        items:AppearanceStateOf(traits, cloak)
        assert.are.equal(once, asked, "the same frame")
        _G.GetTime = function() return 6 end
        counts = 3083
        assert.are.same({ false, false }, { items:AppearanceStateOf(traits, cloak) })
        asked = 0
        _G.GetTime = function() return 7 end
        assert.are.same({ false, false }, { items:AppearanceStateOf(traits, cloak) })
        assert.are.equal(0, asked, "loaded for good")
      end)

      it("does not take the None category for a collection", function()
        _G.C_TransmogCollection.GetCategoryCollectedCount = function(category) return category == 0 and 5 or 0 end
        assert.is_nil(items:AppearanceStateOf(traits, cloak))
      end)

      it("knows the appearance through its own source, another source, or the item", function()
        own = true
        assert.are.same({ true, true }, { items:AppearanceStateOf(traits, cloak) })
        own, others = false, true
        assert.are.same({ true, false }, { items:AppearanceStateOf(traits, cloak) })
        others, byItem = false, true
        assert.are.same({ true, false }, { items:AppearanceStateOf(traits, cloak) })
        byItem = false
        assert.are.same({ false, false }, { items:AppearanceStateOf(traits, cloak) })
      end)

      it("says nothing for an item without an appearance", function()
        assert.is_nil(items:AppearanceStateOf({}, cloak))
        assert.is_nil(items:AppearanceStateOf(nil, cloak))
      end)
    end)

    -- A /reload capture: the journal answered 234 owned from its first sample, before its event.
    it("knows the pet journal has loaded when the account owns a pet", function()
      _G.C_PetJournal = { GetNumPets = function() return 2045, 234 end,
        GetNumCollectedInfo = function() return 1, 3 end }
      items._petJournalLoaded = false
      assert.are.same({ 1, 3 }, { items:PetCountsOf(635) })
      assert.is_true(items._petJournalLoaded)
      items._petJournalLoaded = false
    end)

    -- C_PetJournal.GetPetInfoByItemID only takes an item ID (the wiki: a link raises an error).
    it("asks whether it teaches a pet by item ID", function()
      local asked
      _G.C_PetJournal = { GetPetInfoByItemID = function(id)
        asked = id
        return "Albino Snake", 1, 1, 1, "", "", false, true, true, false, true, 1, 635
      end }
      local t = items:ReadItemProperties(42, link).traits
      assert.are.equal(42, asked)
      assert.is_true(t.isPet)
      assert.are.equal(635, t.petSpeciesID)
    end)

    it("reads nothing a client does not have", function()
      C_Item.IsCosmeticItem = nil
      C_Item.GetItemUpgradeInfo = nil
      C_Item.GetItemSpell = nil
      _G.C_PetJournal = nil
      _G.C_TransmogCollection = nil
      local t = items:ReadItemProperties(42, link).traits
      assert.is_nil(t.transmoggable)
      assert.is_nil(t.isCosmetic)
      assert.is_nil(t.upgradeTrack)
      assert.is_nil(t.hasUse)
      assert.is_nil(t.isPet)
      assert.is_true(t.isEquipment)
    end)

    -- Rule #1: no item data is read before the item's data has loaded.
    it("has no traits, and reads none, while the item's data has not loaded", function()
      local asked = 0
      local function count() asked = asked + 1 end
      C_Item.GetItemStats, C_Item.IsEquippableItem, C_Item.GetItemSpell = count, count, count
      C_Item.IsCosmeticItem, C_Item.GetItemUpgradeInfo = count, count
      _G.C_PetJournal = { GetPetInfoByItemID = count }
      _G.C_TransmogCollection = { GetItemInfo = count }
      _G.C_TradeSkillUI = { GetItemReagentQualityByItemInfo = count, GetItemCraftedQualityByItemInfo = count }
      C_Item.GetItemInfo = function() return nil end
      local props = items:ReadItemProperties(42, link)
      assert.is_true(props.incomplete)
      assert.is_nil(props.traits)
      assert.are.equal(0, asked)
    end)

    -- The base item can be loaded while the item in the slot is not; the read is incomplete then, so
    -- it is read again.
    it("has no traits while the slot's link has not loaded, though its item ID has", function()
      local idOnly = C_Item.GetItemInfo
      C_Item.GetItemInfo = function(info)
        if info == link then return nil end
        return idOnly(info)
      end
      local props = items:ReadItemProperties(42, link)
      assert.is_true(props.incomplete)
      assert.is_nil(props.traits)
    end)

    -- A caged battle pet's link is a battlepet: link; it is read by item ID, as its bind type was.
    it("reads an item whose link is not an item link by its item ID", function()
      local pet = "|cff0070dd|Hbattlepet:635:1:3:152:13:12:0000000000000000|h[Adder]|h|r"
      local byID = C_Item.GetItemInfo
      C_Item.GetItemInfo = function(info)
        assert.are_not.equal(pet, info, "GetItemInfo takes an item ID or an item link")
        return byID(info)
      end
      local props = items:ReadItemProperties(42, pet)
      assert.is_false(props.incomplete)
      assert.are.equal(68, props.traits.minLevel)
      assert.are.equal(41000, props.traits.sellPrice)
      assert.are.equal(1, props.bindType)
    end)

    -- Every caged pet's item is the same Pet Cage, which teaches no pet of its own: its species is the first
    -- value of its link (Blizzard's BattlePetToolTip_UnpackBattlePetLink).
    it("knows a caged pet's species from its link, whatever the Pet Cage's item says", function()
      local pet = "|cff0070dd|Hbattlepet:635:1:3:152:13:12:0000000000000000|h[Adder]|h|r"
      _G.C_PetJournal = { GetPetInfoByItemID = function() return nil end }
      local props = items:ReadItemProperties(42, pet)
      assert.is_true(props.traits.isPet)
      assert.are.equal(635, props.traits.petSpeciesID)
    end)

    it("asks the pet journal about an item that teaches a pet, by its item ID", function()
      _G.C_PetJournal = {
        GetPetInfoByItemID = function(id)
          if id == 42 then return "Adder", 1, 1, 1, "", "", false, true, true, false, true, 1, 635 end
        end,
      }
      local props = items:ReadItemProperties(42, "|cffffffff|Hitem:42::::::::|h[Adder]|h|r")
      assert.is_true(props.traits.isPet)
      assert.are.equal(635, props.traits.petSpeciesID)
    end)
  end)

  -- Issue #202: a keystone's level, from its link: keystone:itemID:challengeModeID:level:affixes
  -- (warcraft.wiki.gg Hyperlinks), the same for every keystone item.
  describe("keystone level (issue #202)", function()
    it("reads a keystone's level from its link", function()
      assert.are.equal(12, items:KeystoneLevel("|cnIQ4:|Hkeystone:180653:503:12:10:0:0:0|h[Keystone: Ara-Kara (12)]|h|r"))
      -- The wiki's example.
      assert.are.equal(15, items:KeystoneLevel(
        "|cffa335ee|Hkeystone:180653:375:15:10:8:12:121|h[Keystone: Mists of Tirna Scithe (15)]|h|r"))
      -- The Timeworn Keystone's item ID in the same format.
      assert.are.equal(8, items:KeystoneLevel("|cffa335ee|Hkeystone:187786:200:8:0:0:0:0|h[Keystone: Halls of Valor (8)]|h|r"))
    end)

    it("reads no level from any other link", function()
      assert.is_nil(items:KeystoneLevel("|cff0070dd|Hitem:12345::::::::|h[Test Sword]|h|r"))
      assert.is_nil(items:KeystoneLevel("|cff0070dd|Hbattlepet:635:1:3:152:13:12:0000000000000000|h[Adder]|h|r"))
      assert.is_nil(items:KeystoneLevel(nil))
    end)

    it("gives every slot's item info its keystone's level", function()
      local link = "|cnIQ4:|Hkeystone:180653:503:12:10:0:0:0|h[Keystone: Ara-Kara (12)]|h|r"
      assert.are.equal(12, items:ItemInfoOf({ itemID = 180653, itemLink = link }, {}).keystoneLevel)
      assert.is_nil(items:ItemInfoOf({ itemID = 12345, itemLink = "|cff0070dd|Hitem:12345|h[Test Sword]|h|r" }, {})
        .keystoneLevel)
    end)
  end)

  -- The bagname search field: a bag's name as Show Bags shows it, without its number.
  describe("plain bag names", function()
    local savedBags, savedKeyring, savedName

    before_each(function()
      savedBags, savedKeyring, savedName = const.BACKPACK_BAGS, Enum.BagIndex.Keyring, C_Container.GetBagName
      const.BACKPACK_BAGS = { [0] = 0, [1] = 1, [-2] = -2 }
      Enum.BagIndex.Keyring = -2
      C_Container.GetBagName = function(bagid)
        return ({ [0] = "Backpack", [1] = "Herb Satchel", [7] = "Large Bank Sack" })[bagid]
      end
    end)

    after_each(function()
      const.BACKPACK_BAGS, Enum.BagIndex.Keyring, C_Container.GetBagName = savedBags, savedKeyring, savedName
    end)

    it("names each bag as Show Bags does, without the number", function()
      assert.are.equal("Backpack", items:GetPlainBagName(0))
      assert.are.equal("#1: Backpack", items:GetBagName(0))
      assert.are.equal("Herb Satchel", items:GetPlainBagName(1))
      assert.are.equal("#2: Herb Satchel", items:GetBagName(1))
      assert.are.equal("Keyring", items:GetPlainBagName(-2))
      assert.are.equal("Bank", items:GetPlainBagName(-1))
      assert.are.equal("#1: Bank", items:GetBagName(-1))
      assert.are.equal("Reagent Bank", items:GetPlainBagName(-3))
      assert.are.equal("#1: Reagent Bank", items:GetBagName(-3))
      assert.are.equal("Large Bank Sack", items:GetPlainBagName(7))
      assert.are.equal("#3: Large Bank Sack", items:GetBagName(7))
    end)

    it("names a bag the client has no name for as Show Bags does", function()
      C_Container.GetBagName = function() return nil end
      assert.are.equal("Unknown", items:GetPlainBagName(1))
      assert.are.equal("Bank Bag", items:GetPlainBagName(7))
    end)
  end)

  -- Issue #183: quest items are type "Quest" and subtype "Quest", which read
  -- "Quest - Quest" with the Type and Subtype filters both on.
  describe("Category names from type and subtype (issue #183)", function()
    local savedGetCategoryFilter
    local ctx = { Get = function() return nil end, Set = function() end }

    local function withFilters(enabled)
      database.GetCategoryFilter = function(_, _, filter)
        return enabled[filter] == true
      end
    end

    local function itemOf(itemType, itemSubType)
      return {
        kind = const.BAG_KIND.BACKPACK,
        slotkey = "0_1",
        isItemEmpty = false,
        containerInfo = { quality = const.ITEM_QUALITY.Common },
        itemInfo = {
          itemType = itemType,
          itemSubType = itemSubType,
          classID = 12,
          subclassID = 0,
          expacID = 0,
        },
      }
    end

    before_each(function()
      savedGetCategoryFilter = database.GetCategoryFilter
    end)

    after_each(function()
      database.GetCategoryFilter = savedGetCategoryFilter
    end)

    it("names a subtype equal to its type once", function()
      withFilters({ Type = true, Subtype = true })
      assert.are.equal("Quest", items:GetCategory(ctx, itemOf("Quest", "Quest")))
    end)

    it("keeps the expansion after a deduplicated name", function()
      withFilters({ Type = true, Subtype = true, Expansion = true })
      assert.are.equal("Quest - Classic", items:GetCategory(ctx, itemOf("Quest", "Quest")))
    end)

    it("still joins a subtype that differs from its type", function()
      withFilters({ Type = true, Subtype = true })
      assert.are.equal("Weapon - One-Handed Swords", items:GetCategory(ctx, itemOf("Weapon", "One-Handed Swords")))
    end)

    it("names the subtype alone when the Type filter is off", function()
      withFilters({ Subtype = true })
      assert.are.equal("Quest", items:GetCategory(ctx, itemOf("Quest", "Quest")))
    end)
  end)

  describe("Category Enrichment & Search Cache", function()
    local savedContainerIDToInventoryID
    local savedGetItemSubClassInfo
    local savedGetInventoryItemLink
    local savedGetContainerNumSlots
    local savedGetContainerItemID
    local savedGetContainerItemLink
    local savedGetContainerItemInfo

    before_each(function()
      savedContainerIDToInventoryID = _G.C_Container.ContainerIDToInventoryID
      savedGetItemSubClassInfo = _G.C_Item.GetItemSubClassInfo
      savedGetInventoryItemLink = _G.GetInventoryItemLink
      savedGetContainerNumSlots = _G.C_Container.GetContainerNumSlots
      savedGetContainerItemID = _G.C_Container.GetContainerItemID
      savedGetContainerItemLink = _G.C_Container.GetContainerItemLink
      savedGetContainerItemInfo = _G.C_Container.GetContainerItemInfo

      _G.C_Container.ContainerIDToInventoryID = function() return nil end
      _G.C_Item.GetItemSubClassInfo = function() return "MockSubClass" end
      _G.GetInventoryItemLink = function() return nil end

      _G.C_Container.GetContainerNumSlots = function(bagid) return 2 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return nil end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return nil end
      _G.C_Container.GetContainerItemInfo = function(bagid, slotid) return nil end

      local search = addon:GetModule("Search")
      search:Init()
    end)

    after_each(function()
      _G.C_Container.ContainerIDToInventoryID = savedContainerIDToInventoryID
      _G.C_Item.GetItemSubClassInfo = savedGetItemSubClassInfo
      _G.GetInventoryItemLink = savedGetInventoryItemLink
      _G.C_Container.GetContainerNumSlots = savedGetContainerNumSlots
      _G.C_Container.GetContainerItemID = savedGetContainerItemID
      _G.C_Container.GetContainerItemLink = savedGetContainerItemLink
      _G.C_Container.GetContainerItemInfo = savedGetContainerItemInfo
    end)

    it("updates and cleans search cache, resolving search categories priority-wise", function()
      local search = addon:GetModule("Search")
      local originalSearch = search.Search
      search.Search = function(self, query)
        if query == "potion" then
          return { ["0_1"] = true }
        end
        return {}
      end

      local originalGetSortedSearchCategories = categories.GetSortedSearchCategories
      categories.GetSortedSearchCategories = function()
        return {
          {
            name = "CustomSearchCat",
            enabled = { [const.BAG_KIND.BACKPACK] = true, [const.BAG_KIND.BANK] = true },
            searchCategory = { query = "potion", groupBy = const.SEARCH_CATEGORY_GROUP_BY.NONE },
            priority = 5,
          }
        }
      end

      items:RefreshSearchCache(const.BAG_KIND.BACKPACK)
      assert.are.equal("CustomSearchCat", items:GetSearchCategory(const.BAG_KIND.BACKPACK, "0_1"))

      items:WipeSearchCache(const.BAG_KIND.BACKPACK)
      assert.is_nil(items:GetSearchCategory(const.BAG_KIND.BACKPACK, "0_1"))

      search.Search = originalSearch
      categories.GetSortedSearchCategories = originalGetSortedSearchCategories
    end)

    it("assigns categories dynamically during ProcessRefresh after search indexing", function()
      _G.C_Container.GetContainerNumSlots = function(bagid) return 1 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return 12345 end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return "|cff0070dd|Hitem:12345|h[Test Sword]|h|r" end

      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        return "Test Sword", "|cff0070dd|Hitem:12345|h[Test Sword]|h|r", 3, 100, 1, "Weapon", "One-Handed Swords", 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      local search = addon:GetModule("Search")
      local originalSearch = search.Search
      search.Search = function(self, query)
        if query == "sword" then
          return { ["0_1"] = true }
        end
        return {}
      end

      local originalGetSortedSearchCategories = categories.GetSortedSearchCategories
      categories.GetSortedSearchCategories = function()
        return {
          {
            name = "MySwordCategory",
            enabled = { [const.BAG_KIND.BACKPACK] = true },
            searchCategory = { query = "sword", groupBy = const.SEARCH_CATEGORY_GROUP_BY.NONE },
            priority = 1,
          }
        }
      end

      local ctx = addon:GetModule("Context"):New("TestRefresh")
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      local slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]
      local item = slotInfo.itemsBySlotKey["0_1"]
      assert.is_not_nil(item)
      assert.are.equal("MySwordCategory", item.itemInfo.category)

      _G.C_Item.GetItemInfo = savedGetItemInfo
      search.Search = originalSearch
      categories.GetSortedSearchCategories = originalGetSortedSearchCategories
    end)

    it("pre-computes currentItem.isUpgrade correctly during ProcessRefresh", function()
      _G.C_Container.GetContainerNumSlots = function(bagid) return 1 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return 12345 end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return "|cff0070dd|Hitem:12345|h[Test Sword]|h|r" end

      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        return "Test Sword", "|cff0070dd|Hitem:12345|h[Test Sword]|h|r", 3, 100, 1, "Weapon", "One-Handed Swords", 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      local DB = addon:GetModule("Database")
      local originalGetUpgradeIconProvider = DB.GetUpgradeIconProvider
      DB.GetUpgradeIconProvider = function() return "BetterBags" end

      local originalGetCurrentItemLevel = _G.C_Item.GetCurrentItemLevel
      _G.C_Item.GetCurrentItemLevel = function() return 100 end

      -- Let's mock GetItemDataFromInventorySlot
      local originalGetItemDataFromInventorySlot = items.GetItemDataFromInventorySlot
      items.GetItemDataFromInventorySlot = function(self, slot)
        return {
          isItemEmpty = false,
          itemInfo = {
            currentItemLevel = 90
          }
        }
      end

      local ctx = addon:GetModule("Context"):New("TestRefresh")
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      local slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]
      local item = slotInfo.itemsBySlotKey["0_1"]
      assert.is_not_nil(item)
      assert.is_true(item.isUpgrade)

      -- Clean up
      _G.C_Item.GetItemInfo = savedGetItemInfo
      _G.C_Item.GetCurrentItemLevel = originalGetCurrentItemLevel
      DB.GetUpgradeIconProvider = originalGetUpgradeIconProvider
      items.GetItemDataFromInventorySlot = originalGetItemDataFromInventorySlot
    end)
  end)

  describe("Bug 2: Warbank free space counts by splitting empty slots", function()
    it("should split emptySlots by bag id and populate emptySlotsByBag", function()
      addon.isRetail = true
      const.BANK_BAGS = { [6] = 6, [7] = 7 }
      const.ACCOUNT_BANK_BAGS = { [13] = 13, [14] = 14 }
      const.BANK_TAB = { BANK = -1, ACCOUNT_BANK_1 = -3 }

      local originalGetContainerNumFreeSlots = _G.C_Container.GetContainerNumFreeSlots
      _G.C_Container.GetContainerNumFreeSlots = function(bagid)
        if bagid == 6 then return 5 end
        if bagid == 7 then return 3 end
        if bagid == 13 then return 10 end
        if bagid == 14 then return 12 end
        return 0
      end

      local originalGetItemSubClassInfo = _G.C_Item.GetItemSubClassInfo
      _G.C_Item.GetItemSubClassInfo = function(class, subclass)
        return "Bag"
      end

      local originalGetInventoryItemLink = _G.GetInventoryItemLink
      _G.GetInventoryItemLink = function(player, invid)
        return nil -- Fallback to general subclass container 0
      end

      local ctx = addon:GetModule("Context"):New("TestFreeSlots")
      items:WipeSlotInfo(const.BAG_KIND.BANK)
      local _, emptySlotsByBag = items:Phase5_UpdateFreeSlots(ctx, const.BAG_KIND.BANK)

      assert.is_not_nil(emptySlotsByBag)
      assert.are.equal(5, emptySlotsByBag[6].count)
      assert.are.equal("Bag", emptySlotsByBag[6].name)
      assert.are.equal(3, emptySlotsByBag[7].count)
      assert.are.equal(10, emptySlotsByBag[13].count)
      assert.are.equal(12, emptySlotsByBag[14].count)

      -- Restore mocks
      _G.C_Container.GetContainerNumFreeSlots = originalGetContainerNumFreeSlots
      _G.C_Item.GetItemSubClassInfo = originalGetItemSubClassInfo
      _G.GetInventoryItemLink = originalGetInventoryItemLink
    end)
  end)

  describe("Synthesis of sortedCategories", function()
    it("should synthesize and sort categories after ProcessRefresh", function()
      _G.C_Container.GetContainerNumSlots = function(bagid) return 2 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return 1000 + slotid end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return "|cff0070dd|Hitem:"..(1000+slotid).."|h[Item "..slotid.."]|h|r" end

      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        local id = tonumber(itemID)
        if not id and type(itemID) == "string" then
          id = tonumber(string.match(itemID, "item:(%d+)"))
        end
        id = id or 1001
        local name = "Item " .. (id - 1000)
        local quality = 1
        local class = "Weapon"
        local subclass = "One-Handed Swords"
        if id == 1001 then
          class = "Armor"
          subclass = "Shields"
        end
        return name, "|cff0070dd|Hitem:"..id.."|h["..name.."]|h|r", quality, 100, 1, class, subclass, 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      -- Stub Database to return simple alphabetical sort for sections
      local DB = addon:GetModule("Database")
      DB.GetSectionSortType = function() return const.SECTION_SORT_TYPE.ALPHABETICALLY end
      DB.GetCustomSectionSort = function() return {} end
      local originalGetCategoryFilter = DB.GetCategoryFilter
      function DB:GetCategoryFilter(kind, filter)
        return filter == "Type"
      end

      local ctx = addon:GetModule("Context"):New("TestCategorySynthesis")
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      local slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]
      assert.is_not_nil(slotInfo.sortedCategories)
      assert.is_true(#slotInfo.sortedCategories > 0)

      -- Verify we have categories and they are sorted alphabetically by default
      local hasWeapon = false
      local hasArmor = false
      for _, cat in ipairs(slotInfo.sortedCategories) do
        if cat.name == "Weapon" then hasWeapon = true end
        if cat.name == "Armor" then hasArmor = true end
      end
      -- Weapons and Armor categories should have been synthesized from class names
      assert.is_true(hasWeapon or hasArmor)

      -- Restore mocks
      _G.C_Item.GetItemInfo = savedGetItemInfo
      DB.GetCategoryFilter = originalGetCategoryFilter
    end)

    it("should retain physical order of categories in SECTION_ALL_BAGS mode and not sort them alphabetically", function()
      -- Set up SECTION_ALL_BAGS view
      local DB = addon:GetModule("Database")
      local originalGetBagView = DB.GetBagView
      DB.GetBagView = function() return const.BAG_VIEW.SECTION_ALL_BAGS end

      -- Mock bags and their names
      local savedGetBagName = _G.C_Container.GetBagName
      _G.C_Container.GetBagName = function(bagid)
        if bagid == 1 then return "#1: Bag 1" end
        if bagid == 2 then return "#2: Bag 2" end
        if bagid == 10 then return "#10: Bag 10" end
        return nil
      end

      -- Mock items across those bag IDs
      -- We return 1 slot for bags 1, 2, and 10
      local savedGetContainerNumSlots = _G.C_Container.GetContainerNumSlots
      _G.C_Container.GetContainerNumSlots = function(bagid)
        if bagid == 1 or bagid == 2 or bagid == 10 then return 1 end
        return 0
      end

      local savedGetContainerItemID = _G.C_Container.GetContainerItemID
      _G.C_Container.GetContainerItemID = function(bagid, slotid)
        if bagid == 1 or bagid == 2 or bagid == 10 then return 1000 + bagid end
        return nil
      end

      local savedGetContainerItemLink = _G.C_Container.GetContainerItemLink
      _G.C_Container.GetContainerItemLink = function(bagid, slotid)
        if bagid == 1 or bagid == 2 or bagid == 10 then
          return "|cff0070dd|Hitem:"..(1000+bagid).."|h[Item "..bagid.."]|h|r"
        end
        return nil
      end

      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        local id = tonumber(itemID)
        if not id and type(itemID) == "string" then
          id = tonumber(string.match(itemID, "item:(%d+)"))
        end
        id = id or 1001
        return "Item " .. id, "|cff0070dd|Hitem:"..id.."|h[Item "..id.."]|h|r", 1, 100, 1, "Misc", "Junk", 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      -- Force Sort module to be active with standard alphabetical category sort
      local sortModule = StubBetterBagsModule("Sort")
      sortModule.SortItemDataBySlot = function(a, b)
        if not a then return false end
        if not b then return true end
        if a.bagid ~= b.bagid then
          return a.bagid < b.bagid
        end
        return a.slotid < b.slotid
      end
      local originalGetCategoryDataSortFunction = sortModule.GetCategoryDataSortFunction
      sortModule.GetCategoryDataSortFunction = function()
        -- Return standard alphabetical sort logic for categories
        return function(a, b)
          return a.name < b.name
        end
      end

      local ctx = addon:GetModule("Context"):New("TestPhysicalCategoryOrder")
      items:WipeSlotInfo(const.BAG_KIND.BACKPACK)

      -- Let's construct a list of active bags including 1, 2, 10
      local activeBags = { [1] = 1, [2] = 2, [10] = 10 }

      -- We override BACKPACK_BAGS temporarily so that ProcessRefresh knows these bags are active
      local originalBackpackBags = const.BACKPACK_BAGS
      const.BACKPACK_BAGS = activeBags

      -- Let's use ProcessRefresh which internally calls Harvest and assigns categories
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      local slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]
      assert.is_not_nil(slotInfo.sortedCategories)

      -- If physical ordering is preserved, the order should be: Bag 1, Bag 2, Bag 10
      -- If alphabetical sort was applied, Bag 10 would sort before Bag 2
      local order = {}
      for _, cat in ipairs(slotInfo.sortedCategories) do
        table.insert(order, cat.name)
      end

      assert.are.equal("#2: #1: Bag 1", order[1])
      assert.are.equal("#3: #2: Bag 2", order[2])
      assert.are.equal("#11: #10: Bag 10", order[3])

      -- Restore all mocks
      DB.GetBagView = originalGetBagView
      _G.C_Container.GetBagName = savedGetBagName
      _G.C_Container.GetContainerNumSlots = savedGetContainerNumSlots
      _G.C_Container.GetContainerItemID = savedGetContainerItemID
      _G.C_Container.GetContainerItemLink = savedGetContainerItemLink
      _G.C_Item.GetItemInfo = savedGetItemInfo
      sortModule.GetCategoryDataSortFunction = originalGetCategoryDataSortFunction
      const.BACKPACK_BAGS = originalBackpackBags
    end)
  end)

  describe("Tab Partitioning (Phase 4.5)", function()
    it("pre-partitions slotInfo.tabs based on active groups and configurations", function()
      -- Enable groups in Database
      local DB = addon:GetModule("Database")
      local originalGetGroupsEnabled = DB.GetGroupsEnabled
      DB.GetGroupsEnabled = function() return true end

      local originalGetCategoryFilter = DB.GetCategoryFilter
      DB.GetCategoryFilter = function(self, kind, filter)
        return filter == "Type"
      end

      -- Mock a group
      local groups = addon:GetModule("Groups", true)
      if not groups then
        ResetModuleStub("Groups", "data/groups.lua")
        LoadBetterBagsModule("data/groups.lua")
        groups = addon:GetModule("Groups")
      end
      local originalGetAllGroups = groups.GetAllGroups
      groups.GetAllGroups = function(self, kind)
        return {
          [1] = { id = 1, name = "Default Group", isDefault = true },
          [100] = { id = 100, name = "Custom Group" }
        }
      end

      local originalCategoryBelongsToGroup = groups.CategoryBelongsToGroup
      groups.CategoryBelongsToGroup = function(self, kind, category, tabID)
        if tabID == 100 and category == "Quest" then
          return true
        elseif tabID == 1 and category ~= "Quest" then
          return true
        end
        return false
      end

      -- Mock some items in container
      _G.C_Container.GetContainerNumSlots = function(bagid) return 2 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return 1000 + slotid end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return "|cff0070dd|Hitem:"..(1000+slotid).."|h[Item "..slotid.."]|h|r" end

      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        local id = tonumber(itemID)
        if not id and type(itemID) == "string" then
          id = tonumber(string.match(itemID, "item:(%d+)"))
        end
        id = id or 1001
        local name = "Item " .. id
        local class = "Quest"
        if id == 1001 then
          class = "Armor"
        end
        return name, "|cff0070dd|Hitem:"..id.."|h["..name.."]|h|r", 1, 100, 1, class, class, 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      local ctx = addon:GetModule("Context"):New("TestTabPartitioning")
      items:WipeSlotInfo(const.BAG_KIND.BACKPACK)
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      local slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]

      -- Assertions for partitioning
      assert.is_not_nil(slotInfo.tabs)
      assert.is_not_nil(slotInfo.tabs[1])
      assert.is_not_nil(slotInfo.tabs[100])

      -- Item 1001 (Armor) belongs to default group (tab 1)
      -- Item 1002 (Quest) belongs to Custom Group (tab 100)
      local hasArmorInTab1 = false
      for _, item in ipairs(slotInfo.tabs[1].items) do
        if item.itemInfo and item.itemInfo.category == "Armor" then
          hasArmorInTab1 = true
        end
      end
      assert.is_true(hasArmorInTab1)

      local hasQuestInTab100 = false
      for _, item in ipairs(slotInfo.tabs[100].items) do
        if item.itemInfo and item.itemInfo.category == "Quest" then
          hasQuestInTab100 = true
        end
      end
      assert.is_true(hasQuestInTab100)

      -- Clean up mocks
      DB.GetGroupsEnabled = originalGetGroupsEnabled
      DB.GetCategoryFilter = originalGetCategoryFilter
      groups.GetAllGroups = originalGetAllGroups
      groups.CategoryBelongsToGroup = originalCategoryBelongsToGroup
      _G.C_Item.GetItemInfo = savedGetItemInfo
    end)

    -- Hiding sections was retired (category-lifecycle.md §6): a plugin saying a category is hidden
    -- changes nothing.
    it("shows every category, whatever IsCategoryShown says", function()
      -- Enable groups in Database
      local DB = addon:GetModule("Database")
      local originalGetGroupsEnabled = DB.GetGroupsEnabled
      DB.GetGroupsEnabled = function() return true end

      local originalGetCategoryFilter = DB.GetCategoryFilter
      DB.GetCategoryFilter = function(self, kind, filter)
        return filter == "Type"
      end

      -- Mock a group
      local groups = addon:GetModule("Groups", true) or StubBetterBagsModule("Groups")
      local originalGetAllGroups = groups.GetAllGroups
      groups.GetAllGroups = function(self, kind)
        return {
          [1] = { id = 1, name = "Default Group", isDefault = true },
          [100] = { id = 100, name = "Custom Group" }
        }
      end

      local originalCategoryBelongsToGroup = groups.CategoryBelongsToGroup
      groups.CategoryBelongsToGroup = function(self, kind, category, tabID)
        if tabID == 100 and category == "Quest" then
          return true
        elseif tabID == 1 and category ~= "Quest" then
          return true
        end
        return false
      end

      -- Mock category shown state (Quest is hidden)
      local originalIsCategoryShown = categories.IsCategoryShown
      categories.IsCategoryShown = function(self, category)
        if category == "Quest" then return false end
        return true
      end

      -- Mock some items in container
      _G.C_Container.GetContainerNumSlots = function(bagid) return 2 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return 1000 + slotid end
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return "|cff0070dd|Hitem:"..(1000+slotid).."|h[Item "..slotid.."]|h|r" end

      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        local id = tonumber(itemID)
        if not id and type(itemID) == "string" then
          id = tonumber(string.match(itemID, "item:(%d+)"))
        end
        id = id or 1001
        local name = "Item " .. id
        local class = "Quest"
        if id == 1001 then
          class = "Armor"
        end
        return name, "|cff0070dd|Hitem:"..id.."|h["..name.."]|h|r", 1, 100, 1, class, class, 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      local ctx = addon:GetModule("Context"):New("TestHiddenTabPartitioning")
      items:WipeSlotInfo(const.BAG_KIND.BACKPACK)
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      local slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]

      -- Assertions for partitioning
      assert.is_not_nil(slotInfo.tabs)
      assert.is_not_nil(slotInfo.tabs[1])
      assert.is_not_nil(slotInfo.tabs[100])

      -- Item 1001 (Armor) belongs to default group (tab 1) and is shown
      local hasArmorInTab1 = false
      for _, item in ipairs(slotInfo.tabs[1].items) do
        if item.itemInfo and item.itemInfo.category == "Armor" then
          hasArmorInTab1 = true
        end
      end
      assert.is_true(hasArmorInTab1)

      -- Item 1002 (Quest) belongs to Custom Group (tab 100), and shows there.
      local hasQuestInTab100 = false
      for _, item in ipairs(slotInfo.tabs[100].items) do
        if item.itemInfo and item.itemInfo.category == "Quest" then
          hasQuestInTab100 = true
        end
      end
      assert.is_true(hasQuestInTab100)
      assert.are.equal(1, #slotInfo.tabs[100].categories)

      -- Clean up mocks
      DB.GetGroupsEnabled = originalGetGroupsEnabled
      DB.GetCategoryFilter = originalGetCategoryFilter
      groups.GetAllGroups = originalGetAllGroups
      groups.CategoryBelongsToGroup = originalCategoryBelongsToGroup
      categories.IsCategoryShown = originalIsCategoryShown
      _G.C_Item.GetItemInfo = savedGetItemInfo
    end)

    it("pre-evaluates Free Space settings and populates tabData.freeSpace", function()
      -- Enable groups in Database
      local DB = addon:GetModule("Database")
      local originalGetGroupsEnabled = DB.GetGroupsEnabled
      DB.GetGroupsEnabled = function() return true end

      local originalGetShowAllFreeSpace = DB.GetShowAllFreeSpace
      DB.GetShowAllFreeSpace = function(self, kind) return true end -- Test with showAll = true

      -- Mock a group
      local groups = addon:GetModule("Groups", true) or StubBetterBagsModule("Groups")
      local originalGetAllGroups = groups.GetAllGroups
      groups.GetAllGroups = function(self, kind)
        return {
          [1] = { id = 1, name = "Default Group", isDefault = true }
        }
      end

      local originalCategoryBelongsToGroup = groups.CategoryBelongsToGroup
      groups.CategoryBelongsToGroup = function(self, kind, category, tabID)
        return true
      end

      -- Isolate BACKPACK_BAGS to only contain bag 0
      local originalBackpackBags = const.BACKPACK_BAGS
      const.BACKPACK_BAGS = { [0] = 0 }

      -- Mock bags and free slots
      local originalGetContainerNumFreeSlots = _G.C_Container.GetContainerNumFreeSlots
      _G.C_Container.GetContainerNumFreeSlots = function(bagid)
        if bagid == 0 then return 2 end
        return 0
      end

      -- Mock item data
      _G.C_Container.GetContainerNumSlots = function(bagid) return 2 end
      _G.C_Container.GetContainerItemID = function(bagid, slotid) return nil end -- empty slots
      _G.C_Container.GetContainerItemLink = function(bagid, slotid) return nil end

      local ctx = addon:GetModule("Context"):New("TestFreeSpacePartitioning")
      items:WipeSlotInfo(const.BAG_KIND.BACKPACK)
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      local slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]

      -- Assertions for freeSpace payload
      assert.is_not_nil(slotInfo.tabs)
      assert.is_not_nil(slotInfo.tabs[1])
      assert.is_not_nil(slotInfo.tabs[1].freeSpace)
      assert.is_true(slotInfo.tabs[1].freeSpace.showAll)
      assert.are.equal(2, #slotInfo.tabs[1].freeSpace.buttons)
      assert.are.equal("0_1", slotInfo.tabs[1].freeSpace.buttons[1].slotkey)
      assert.is_true(slotInfo.tabs[1].freeSpace.buttons[1].isIndividual)

      -- Now test with showAll = false
      DB.GetShowAllFreeSpace = function(self, kind) return false end
      items:WipeSlotInfo(const.BAG_KIND.BACKPACK)
      items:ProcessRefresh(ctx, const.BAG_KIND.BACKPACK)

      slotInfo = items.slotInfo[const.BAG_KIND.BACKPACK]
      assert.is_not_nil(slotInfo.tabs[1].freeSpace)
      assert.is_false(slotInfo.tabs[1].freeSpace.showAll)
      assert.are.equal(1, #slotInfo.tabs[1].freeSpace.buttons) -- only 1 aggregated button for subclass
      assert.is_false(slotInfo.tabs[1].freeSpace.buttons[1].isIndividual)
      assert.are.equal(2, slotInfo.tabs[1].freeSpace.buttons[1].count)

      -- Clean up mocks
      DB.GetGroupsEnabled = originalGetGroupsEnabled
      DB.GetShowAllFreeSpace = originalGetShowAllFreeSpace
      _G.C_Container.GetContainerNumFreeSlots = originalGetContainerNumFreeSlots
      groups.GetAllGroups = originalGetAllGroups
      groups.CategoryBelongsToGroup = originalCategoryBelongsToGroup
      const.BACKPACK_BAGS = originalBackpackBags
    end)

    -- The Free Space section is drawn only when the tab's data carries freeSpace, so a tab
    -- with nothing to show in it carries none: full bags (Phase 5 records them with a 0
    -- count), and a bag kind with no containers at all (a bank before its first tab).
    it("leaves freeSpace out of a tab with no free slots, in both free space modes", function()
      local DB = addon:GetModule("Database")
      local originalGetGroupsEnabled = DB.GetGroupsEnabled
      local originalGetShowAllFreeSpace = DB.GetShowAllFreeSpace
      DB.GetGroupsEnabled = function() return false end

      local ctx = addon:GetModule("Context"):New("TestNoFreeSpace")
      local fullBag = { [0] = { name = "Bag", count = 0, family = 0 } }
      for _, showAll in ipairs({ true, false }) do
        DB.GetShowAllFreeSpace = function() return showAll end

        local tabs = items:Phase10_PartitionIntoTabs(ctx, const.BAG_KIND.BACKPACK, {}, {}, fullBag, {}, {})
        assert.is_nil(tabs[1].freeSpace, "full bags (showAll " .. tostring(showAll) .. ")")

        tabs = items:Phase10_PartitionIntoTabs(ctx, const.BAG_KIND.BACKPACK, {}, {}, {}, {}, {})
        assert.is_nil(tabs[1].freeSpace, "no bags (showAll " .. tostring(showAll) .. ")")
      end

      DB.GetGroupsEnabled = originalGetGroupsEnabled
      DB.GetShowAllFreeSpace = originalGetShowAllFreeSpace
    end)

    -- Issue #1393: with Show Free Space off the tab keeps its Free Space entries, marked hidden: no bag draws a Free
    -- Space section for them, and BetterBags Next's footer still counts their slots.
    it("marks a tab's Free Space hidden while Show Free Space is off, in both free space modes", function()
      local DB = addon:GetModule("Database")
      local saved = {
        groups = DB.GetGroupsEnabled, showAll = DB.GetShowAllFreeSpace, shown = DB.GetShowFreeSpace,
        bags = const.BACKPACK_BAGS,
      }
      DB.GetGroupsEnabled = function() return false end
      const.BACKPACK_BAGS = { [0] = 0 }
      local ctx = addon:GetModule("Context"):New("TestHiddenFreeSpace")
      local empties = { { bagid = 0, slotid = 2, slotkey = "0_2", itemInfo = { emptySlotName = "Bag" } } }
      local byBag = { [0] = { name = "Bag", count = 1, family = 0 } }
      local function free()
        return items:Phase10_PartitionIntoTabs(ctx, const.BAG_KIND.BACKPACK, {}, empties, byBag, { [0] = "0_2" }, {})[1]
          .freeSpace
      end
      local asked = {}
      for _, showAll in ipairs({ true, false }) do
        DB.GetShowAllFreeSpace = function() return showAll end
        DB.GetShowFreeSpace = function(_, kind)
          asked[kind] = true
          return false
        end
        local hidden = free()
        assert.is_true(hidden.hidden, "showAll " .. tostring(showAll))
        assert.are.equal(showAll, hidden.showAll)
        assert.are.same({ "0_2", 1 }, { hidden.buttons[1].slotkey, hidden.buttons[1].count })
        DB.GetShowFreeSpace = function() return true end
        assert.is_nil(free().hidden, "shown, showAll " .. tostring(showAll))
      end
      assert.are.same({ [const.BAG_KIND.BACKPACK] = true }, asked, "the bag's own setting")

      -- Each bag reads its own: the bank's Free Space shows while the backpack's is hidden.
      DB.GetShowAllFreeSpace = function() return false end
      DB.GetShowFreeSpace = function(_, kind) return kind ~= const.BAG_KIND.BACKPACK end
      local bankEmpties = { { bagid = -1, slotid = 3, slotkey = "-1_3", itemInfo = { emptySlotName = "Bag" } } }
      local bank = items:Phase10_PartitionIntoTabs(ctx, const.BAG_KIND.BANK, {}, bankEmpties,
        { [-1] = { name = "Bag", count = 1, family = 0 } }, { [-1] = "-1_3" }, {})[1].freeSpace
      assert.are.same({ "-1_3", 1 }, { bank.buttons[1].slotkey, bank.buttons[1].count })
      assert.is_nil(bank.hidden, "the bank's own setting")
      assert.is_true(free().hidden, "the backpack's own setting")

      DB.GetGroupsEnabled, DB.GetShowAllFreeSpace, DB.GetShowFreeSpace = saved.groups, saved.showAll, saved.shown
      const.BACKPACK_BAGS = saved.bags
    end)
  end)

  -- "Show free slots" (database:GetShowAllFreeSpace) draws a button for each free slot.
  describe("Free slots shown one by one", function()
    local DB, saved
    before_each(function()
      DB = addon:GetModule("Database")
      saved = {
        groups = DB.GetGroupsEnabled, showAll = DB.GetShowAllFreeSpace,
        bags = const.BACKPACK_BAGS, keyring = _G.Enum.BagIndex.Keyring,
      }
      DB.GetGroupsEnabled = function() return false end
      DB.GetShowAllFreeSpace = function() return true end
    end)
    after_each(function()
      DB.GetGroupsEnabled, DB.GetShowAllFreeSpace = saved.groups, saved.showAll
      const.BACKPACK_BAGS = saved.bags
      _G.Enum.BagIndex.Keyring = saved.keyring
    end)

    local function slotkeys(tabs)
      local out = {}
      for _, button in ipairs(tabs[1].freeSpace.buttons) do table.insert(out, button.slotkey) end
      return out
    end

    -- WoW: Forever reads its keyring (bag -1) with the backpack. Its slots hold only keys, so
    -- they are not free space: Phase 5 leaves them out of the counts, and they are not shown one
    -- by one either (they showed as free slots, and past the first 4 with Blizzard's padlock).
    it("leaves the keyring out", function()
      _G.Enum.BagIndex.Keyring = -1
      const.BACKPACK_BAGS = { [-1] = -1, [0] = 0 }
      local ctx = addon:GetModule("Context"):New("TestKeyringFreeSlots")
      local empties = {
        { bagid = -1, slotid = 1, slotkey = "-1_1", itemInfo = { emptySlotName = "Keyring" } },
        { bagid = -1, slotid = 2, slotkey = "-1_2", itemInfo = { emptySlotName = "Keyring" } },
        { bagid = 0, slotid = 2, slotkey = "0_2", itemInfo = { emptySlotName = "Bag" } },
      }
      local tabs = items:Phase10_PartitionIntoTabs(ctx, const.BAG_KIND.BACKPACK, {}, empties,
        { [0] = { name = "Bag", count = 1, family = 0 } }, {}, {})
      assert.are.same({ "0_2" }, slotkeys(tabs))
    end)

    -- Like the combined free space button, a free slot carries its bag's name and glyph but not
    -- its bag's quality: the reagent bag's quality drew a colored border around each of its slots.
    it("shows each free slot with its bag's name and glyph, and no quality", function()
      const.BACKPACK_BAGS = { [0] = 0, [5] = 5 }
      local ctx = addon:GetModule("Context"):New("TestFreeSlotQuality")
      local empties = {
        { bagid = 5, slotid = 1, slotkey = "5_1",
          itemInfo = { emptySlotName = "Reagent Bag", emptySlotFamilyIcon = "Mobile-Herbalism", itemQuality = 2 } },
      }
      local tabs = items:Phase10_PartitionIntoTabs(ctx, const.BAG_KIND.BACKPACK, {}, empties,
        { [5] = { name = "Reagent Bag", count = 1, family = "ReagentBag" } }, {}, {})
      local info = tabs[1].freeSpace.buttons[1].itemInfo
      assert.is_nil(info.itemQuality)
      assert.are.equal("Mobile-Herbalism", info.emptySlotFamilyIcon)
      assert.are.equal("Reagent Bag", info.emptySlotName)
      assert.are.equal(2, empties[1].itemInfo.itemQuality)
    end)
  end)

  -- The slot-order view (Show Bags, a bank or guild tab by itself) draws a bag's empty slots in
  -- place. A Free Space entry's button is one of those slots (an aggregated entry takes the bag's
  -- first free slot), and a slot has one button, so the section took it out of its place and left a
  -- gap. That view carries no Free Space for the bags it draws in place.
  describe("Free Space in the slot-order view", function()
    local DB, saved

    before_each(function()
      DB = addon:GetModule("Database")
      saved = {
        groups = DB.GetGroupsEnabled, showAll = DB.GetShowAllFreeSpace, view = DB.GetBagView,
        bagName = _G.C_Container.GetBagName, bags = const.BACKPACK_BAGS,
      }
      DB.GetGroupsEnabled = function() return false end
      DB.GetBagView = function() return const.BAG_VIEW.SECTION_ALL_BAGS end
      const.BACKPACK_BAGS = { [0] = 0, [1] = 1 }
    end)

    after_each(function()
      DB.GetGroupsEnabled, DB.GetShowAllFreeSpace, DB.GetBagView = saved.groups, saved.showAll, saved.view
      _G.C_Container.GetBagName = saved.bagName
      const.BACKPACK_BAGS = saved.bags
    end)

    local empties = {
      { bagid = 0, slotid = 2, slotkey = "0_2", itemInfo = { emptySlotName = "Bag" } },
      { bagid = 1, slotid = 5, slotkey = "1_5", itemInfo = { emptySlotName = "Bag" } },
    }
    local byBag = { [0] = { name = "Bag", count = 1, family = 0 }, [1] = { name = "Bag", count = 1, family = 0 } }
    local freeKeys = { [0] = "0_2", [1] = "1_5" }

    local function partition()
      local ctx = addon:GetModule("Context"):New("TestSlotOrderFreeSpace")
      return items:Phase10_PartitionIntoTabs(ctx, const.BAG_KIND.BACKPACK, {}, empties, byBag, freeKeys, {})
    end

    it("carries no Free Space when every bag's empty slots are drawn in place, in both free space modes", function()
      _G.C_Container.GetBagName = function() return "Bag" end
      for _, showAll in ipairs({ true, false }) do
        DB.GetShowAllFreeSpace = function() return showAll end
        assert.is_nil(partition()[1].freeSpace, "showAll " .. tostring(showAll))
      end
    end)

    it("keeps the free slots of a bag whose empty slots are not drawn in place", function()
      _G.C_Container.GetBagName = function(bag) return bag == 0 and "Backpack" or nil end
      DB.GetShowAllFreeSpace = function() return true end
      local keys = {}
      for _, button in ipairs(partition()[1].freeSpace.buttons) do table.insert(keys, button.slotkey) end
      assert.are.same({ "1_5" }, keys)
      DB.GetShowAllFreeSpace = function() return false end
      local free = partition()[1].freeSpace
      assert.are.equal(1, #free.buttons)
      assert.are.same({ "1_5", 1 }, { free.buttons[1].slotkey, free.buttons[1].count })
    end)

    it("keeps Free Space in the category view", function()
      DB.GetBagView = function() return const.BAG_VIEW.SECTION_GRID end
      _G.C_Container.GetBagName = function() return "Bag" end
      DB.GetShowAllFreeSpace = function() return false end
      assert.are.equal(2, partition()[1].freeSpace.buttons[1].count)
    end)
  end)

  describe("GetItemData API", function()
    it("should retrieve formatted item data asynchronously using ContinuableContainer", function()
      local savedGetItemInfo = _G.C_Item.GetItemInfo
      _G.C_Item.GetItemInfo = function(itemID)
        return "Test Item " .. itemID, "|cff0070dd|Hitem:"..itemID.."|h[Test Item "..itemID.."]|h|r", 3, 100, 1, "Weapon", "One-Handed Swords", 1, "INVTYPE_WEAPON", 134400, 100, 2, 0, 1, 0, 0, false
      end

      local ctx = addon:GetModule("Context"):New("TestGetItemData")
      local callbackCtx, callbackData
      items:GetItemData(ctx, { 12345, 67890 }, function(ectx, dataList)
        callbackCtx = ectx
        callbackData = dataList
      end)

      assert.is_not_nil(callbackCtx)
      assert.are.equal(ctx, callbackCtx)
      assert.is_not_nil(callbackData)
      assert.are.equal(2, #callbackData)
      assert.are.equal(12345, callbackData[1].itemInfo.itemID)
      assert.are.equal("Test Item 12345", callbackData[1].itemInfo.itemName)
      assert.are.equal(67890, callbackData[2].itemInfo.itemID)
      assert.are.equal("Test Item 67890", callbackData[2].itemInfo.itemName)

      _G.C_Item.GetItemInfo = savedGetItemInfo
    end)
  end)

  describe("ProcessRefresh Functional Phase Isolation", function()
    it("Phase1_DetermineBags returns the expected bag list", function()
      local ctx = addon:GetModule("Context"):New("TestPhase1")
      local backpackBags = items:Phase1_DetermineBags(ctx, const.BAG_KIND.BACKPACK)
      assert.are.equal(const.BACKPACK_BAGS, backpackBags)
    end)

    -- The bank is read tab by tab as it opens, as the guild bank is (refresh-scheduler.md §11):
    -- while only some tabs are loaded, a read of the bank reads only those, as a guild bank read
    -- reads only the tabs received (LoadedContainers). nil means every bank bag.
    describe("the bank's tabs loaded so far", function()
      local Context, savedOnlyBags, savedToInventory

      before_each(function()
        Context = addon:GetModule("Context")
        addon.isRetail = true
        const.BANK_TAB = const.BANK_TAB or {}
        -- Other specs leave their own bank bag tables and container mocks behind.
        savedOnlyBags = const.BANK_ONLY_BAGS
        const.BANK_ONLY_BAGS = {}
        savedToInventory = _G.C_Container.ContainerIDToInventoryID
        _G.C_Container.ContainerIDToInventoryID = function() return nil end
      end)

      after_each(function()
        items:SetLoadedBankBags(nil)
        const.BANK_ONLY_BAGS = savedOnlyBags
        _G.C_Container.ContainerIDToInventoryID = savedToInventory
      end)

      it("lists the bank's bags as a read of it reads them: every character and Warbank tab", function()
        local bags = items:BankBags()
        local expected = {}
        for bag in pairs(const.BANK_BAGS) do expected[bag] = bag end
        for bag in pairs(const.ACCOUNT_BANK_BAGS) do expected[bag] = bag end
        assert.are.same(expected, bags)
        assert.are.same(bags, items:Phase1_DetermineBags(Context:New("T"), const.BAG_KIND.BANK))
      end)

      describe("whatever the bank shows", function()
        local savedBags, savedActiveGroup, savedGroup

        before_each(function()
          savedBags = addon.Bags
          savedActiveGroup, savedGroup = rawget(database, "GetActiveGroup"), rawget(database, "GetGroup")
          database.GetActiveGroup = function() return 2 end
          database.GetGroup = function() return { id = 2, bankType = Enum.BankType.Account } end
        end)

        after_each(function()
          addon.Bags = savedBags
          database.GetActiveGroup, database.GetGroup = savedActiveGroup, savedGroup
          addon.isRetail = true
        end)

        it("reads every character and Warbank tab on retail, for the character bank, with a Warbank tab shown",
          function()
            const.BANK_TAB = { BANK = -2, ACCOUNT_BANK_1 = 13 }
            addon.Bags = { Bank = { blizzardBankTab = 13, bankTab = 13 } }
            local ctx = Context:New("T")
            local expected = {}
            for bag in pairs(const.BANK_BAGS) do expected[bag] = bag end
            for bag in pairs(const.ACCOUNT_BANK_BAGS) do expected[bag] = bag end
            assert.are.same(expected, items:BankBags(ctx))
            assert.are.equal(-2, ctx:Get("bagid"))
          end)

        it("reads the bank, its bags and the reagent bank on Classic, for the bank, with a Warbank group active",
          function()
            addon.isRetail = false
            const.BANK_TAB = { BANK = -1, REAGENT = -3, ACCOUNT_BANK_1 = 99 }
            const.BANK_BAGS = { [-1] = -1, [5] = 5, [6] = 6 }
            const.ACCOUNT_BANK_BAGS = { [13] = 13 }
            addon.Bags = { Bank = { bankTab = -1 } }
            local ctx = Context:New("T")
            assert.are.same({ [-1] = -1, [5] = 5, [6] = 6, [-3] = -3 }, items:BankBags(ctx))
            assert.are.equal(-1, ctx:Get("bagid"))
          end)
      end)

      it("reads only the tabs loaded, even when a read names others", function()
        items:SetLoadedBankBags({ [7] = true, [13] = true })
        assert.are.same({ [7] = 7, [13] = 13 }, items:Phase1_DetermineBags(Context:New("T"), const.BAG_KIND.BANK))
        local ctx = Context:New("T")
        ctx:Set("targetedBags", { [7] = true, [8] = true })
        assert.are.same({ [7] = 7 }, items:Phase1_DetermineBags(ctx, const.BAG_KIND.BANK))
        assert.are.same({ [7] = true, [13] = true }, items:LoadedBankBags())
        assert.are.same(const.BACKPACK_BAGS, items:Phase1_DetermineBags(Context:New("T"), const.BAG_KIND.BACKPACK),
          "never the backpack's")
      end)

      it("reads every bank bag again once nothing limits it", function()
        items:SetLoadedBankBags({})
        assert.are.same({}, items:Phase1_DetermineBags(Context:New("T"), const.BAG_KIND.BANK))
        items:SetLoadedBankBags(nil)
        assert.is_nil(items:LoadedBankBags())
        assert.are.same(items:BankBags(), items:Phase1_DetermineBags(Context:New("T"), const.BAG_KIND.BANK))
      end)
    end)

    it("Phase4_ClearMovedItemGlows clears new item status on the moved item's harvested data", function()
      local ctx = addon:GetModule("Context"):New("TestPhase3")
      local clearedData = nil
      local originalClearNewItemFromData = items.ClearNewItemFromData
      items.ClearNewItemFromData = function(self, ectx, data)
        clearedData = data
      end

      local previous = {
        ["0_1"] = {
          isItemEmpty = false,
          slotkey = "0_1",
          itemInfo = { itemGUID = "GUID_123" }
        }
      }
      local current = {
        ["0_2"] = {
          isItemEmpty = false,
          slotkey = "0_2",
          itemInfo = { itemGUID = "GUID_123" }
        }
      }

      items:Phase4_ClearMovedItemGlows(ctx, previous, current)
      -- The harvested data for the new slot is cleared directly; the committed
      -- SlotInfo still holds the previous occupant of that slot (or nothing at all).
      assert.are.equal(current["0_2"], clearedData)

      items.ClearNewItemFromData = originalClearNewItemFromData
    end)

    it("Phase7_ApplyVirtualStacks calculates stack data correctly", function()
      local stacks = addon:GetModule("Stacks")
      local originalCreate = stacks.Create
      stacks.Create = function()
        local s = {
          stacksByItemHash = {},
          AddToStack = function(self, item)
            self.stacksByItemHash[item.itemHash] = {count = 1, rootItem = item.slotkey, slotkeys = {}}
          end,
          GetStackInfo = function(self, hash)
            return self.stacksByItemHash[hash]
          end
        }
        return s
      end

      items:WipeSlotInfo(const.BAG_KIND.BACKPACK)
      local itemData = {
        ["0_1"] = {
          isItemEmpty = false,
          slotkey = "0_1",
          itemHash = "hash123",
          itemInfo = { currentItemCount = 5, itemStackCount = 20 }
        }
      }

      local visibleMap, stackData = items:Phase7_ApplyVirtualStacks(const.BAG_KIND.BACKPACK, itemData)
      assert.is_not_nil(visibleMap["0_1"])
      assert.is_not_nil(stackData)
      local stackInfo = stackData:GetStackInfo("hash123")
      assert.is_not_nil(stackInfo)
      assert.are.equal("0_1", stackInfo.rootItem)

      stacks.Create = originalCreate
    end)

    it("GetItemDataFromSlotKey does not read from _tempSlotInfo", function()
      items:WipeSlotInfo(const.BAG_KIND.BACKPACK)
      items._tempSlotInfo = {
        [const.BAG_KIND.BACKPACK] = {
          itemsBySlotKey = {
            ["0_1"] = { slotkey = "0_1", isItemEmpty = false }
          }
        }
      }
      assert.is_nil(items:GetItemDataFromSlotKey("0_1"))
      items._tempSlotInfo = nil
    end)

    it("Phase6_EnrichData pre-computes itemContextMatchResult on itemData", function()
      _G.ItemLocation = {
        CreateFromBagAndSlot = function(bagid, slotid)
          return {
            HasAnyLocation = function() return true end,
            IsBagAndSlot = function() return true end,
            IsValid = function() return true end,
          }
        end
      }
      _G.ItemButtonUtil = {
        ItemContextMatchResult = { Match = 1, Mismatch = 2, DoesNotApply = 0 },
        GetItemContextMatchResultForItem = function() return 1 end,
      }

      local itemData = {
        ["0_1"] = {
          slotkey = "0_1",
          bagid = 0,
          slotid = 1,
          isItemEmpty = false,
          itemInfo = {},
        }
      }

      local ctx = addon:GetModule("Context"):New("test_enrich_context")
      items:Phase6_EnrichData(ctx, const.BAG_KIND.BACKPACK, itemData)

      assert.is_not_nil(itemData["0_1"].itemContextMatchResult)
      assert.equal(1, itemData["0_1"].itemContextMatchResult)
    end)

    it("should pre-compute isSearchResult during Phase8_EnrichCategories once the fresh index exists", function()
      local search = addon:GetModule("Search")
      local origSearch = search.Search
      search.Search = function(_, text)
        if text == "potion" then
          return { ["0_1"] = true, ["0_2"] = false }
        end
        return {}
      end

      local searchBox = StubBetterBagsModule("SearchBox")
      searchBox.GetSearchText = function() return "potion" end

      local itemData = {
        ["0_1"] = MockData.ItemData({ slotkey = "0_1", bagid = 0, slotid = 1 }),
        ["0_2"] = MockData.ItemData({ slotkey = "0_2", bagid = 0, slotid = 2 }),
      }

      local ctx = addon:GetModule("Context"):New("test_search_enrich")
      items:Phase8_EnrichCategories(ctx, const.BAG_KIND.BACKPACK, itemData, {})

      assert.is_true(itemData["0_1"].isSearchResult)
      assert.is_false(itemData["0_2"].isSearchResult)

      search.Search = origSearch
    end)

    it("resolves the query via the kind-aware GetSearchText, not the overlay-only GetText (in-bag search bug)", function()
      local search = addon:GetModule("Search")
      local origSearch = search.Search
      search.Search = function(_, text)
        if text == "ink" then
          return { ["0_1"] = true, ["0_2"] = false }
        end
        return {}
      end

      local searchBox = StubBetterBagsModule("SearchBox")
      -- The overlay box is empty (the user typed into the per-kind in-bag box).
      -- Phase8 must consult GetSearchText(kind), which returns the in-bag query;
      -- reading GetText() would reset the filter on this redraw.
      searchBox.GetText = function() return "" end
      searchBox.GetSearchText = function(_, kind)
        assert.equal(const.BAG_KIND.BACKPACK, kind)
        return "ink"
      end

      local itemData = {
        ["0_1"] = MockData.ItemData({ slotkey = "0_1", bagid = 0, slotid = 1 }),
        ["0_2"] = MockData.ItemData({ slotkey = "0_2", bagid = 0, slotid = 2 }),
      }

      local ctx = addon:GetModule("Context"):New("test_search_inbag")
      items:Phase8_EnrichCategories(ctx, const.BAG_KIND.BACKPACK, itemData, {})

      assert.is_true(itemData["0_1"].isSearchResult)
      assert.is_false(itemData["0_2"].isSearchResult)

      search.Search = origSearch
    end)

    it("should leave isSearchResult unset in Phase6_EnrichData so buttons never draw against a stale index", function()
      local searchBox = StubBetterBagsModule("SearchBox")
      local origGetSearchText = searchBox.GetSearchText
      searchBox.GetSearchText = function() return "potion" end

      local itemData = {
        ["0_1"] = MockData.ItemData({ slotkey = "0_1", bagid = 0, slotid = 1 }),
      }

      local ctx = addon:GetModule("Context"):New("test_search_phase6")
      items:Phase6_EnrichData(ctx, const.BAG_KIND.BACKPACK, itemData)

      assert.is_nil(itemData["0_1"].isSearchResult)

      searchBox.GetSearchText = origGetSearchText
    end)
  end)

  describe("Scoped Recent Items Tracking", function()
    before_each(function()
      items:Init()
    end)

    it("initializes _newItemTimers scoped by BAG_KIND", function()
      assert.is_table(items._newItemTimers)
      assert.is_table(items._newItemTimers[const.BAG_KIND.BACKPACK])
      assert.is_table(items._newItemTimers[const.BAG_KIND.BANK])
    end)

    it("correctly tracks new items separately per BAG_KIND", function()
      local ctx = addon:GetModule("Context"):New("TestScopedNewItems")
      local backpackData = {
        kind = const.BAG_KIND.BACKPACK,
        bagid = 0,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BACKPACK_1" }
      }
      local bankData = {
        kind = const.BAG_KIND.BANK,
        bagid = 6,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BANK_1" }
      }

      items:MarkItemAsNew(ctx, backpackData)
      items:MarkItemAsNew(ctx, bankData)

      assert.is_true(items:IsNewItem(backpackData))
      assert.is_true(items:IsNewItem(bankData))

      local fakeBackpackWithBankGUID = {
        kind = const.BAG_KIND.BACKPACK,
        bagid = 0,
        slotid = 2,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BANK_1" }
      }
      assert.is_false(items:IsNewItem(fakeBackpackWithBankGUID))
    end)

    it("ClearNewItems(BACKPACK) only clears backpack recent items", function()
      local ctx = addon:GetModule("Context"):New("TestClearBackpackNewItems")
      local backpackData = {
        kind = const.BAG_KIND.BACKPACK,
        bagid = 0,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BP" }
      }
      local bankData = {
        kind = const.BAG_KIND.BANK,
        bagid = 6,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BANK" }
      }

      items:MarkItemAsNew(ctx, backpackData)
      items:MarkItemAsNew(ctx, bankData)

      items:ClearNewItems(const.BAG_KIND.BACKPACK)

      assert.is_false(items:IsNewItem(backpackData))
      assert.is_true(items:IsNewItem(bankData))
    end)

    it("ClearNewItems(BANK) only clears bank recent items", function()
      local ctx = addon:GetModule("Context"):New("TestClearBankNewItems")
      local backpackData = {
        kind = const.BAG_KIND.BACKPACK,
        bagid = 0,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BP" }
      }
      local bankData = {
        kind = const.BAG_KIND.BANK,
        bagid = 6,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BANK" }
      }

      items:MarkItemAsNew(ctx, backpackData)
      items:MarkItemAsNew(ctx, bankData)

      items:ClearNewItems(const.BAG_KIND.BANK)

      assert.is_true(items:IsNewItem(backpackData))
      assert.is_false(items:IsNewItem(bankData))
    end)

    it("ClearNewItems() with no arguments clears both backpack and bank recent items", function()
      local ctx = addon:GetModule("Context"):New("TestClearAllNewItems")
      local backpackData = {
        kind = const.BAG_KIND.BACKPACK,
        bagid = 0,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BP" }
      }
      local bankData = {
        kind = const.BAG_KIND.BANK,
        bagid = 6,
        slotid = 1,
        isItemEmpty = false,
        itemInfo = { itemGUID = "GUID_BANK" }
      }

      items:MarkItemAsNew(ctx, backpackData)
      items:MarkItemAsNew(ctx, bankData)

      items:ClearNewItems()

      assert.is_false(items:IsNewItem(backpackData))
      assert.is_false(items:IsNewItem(bankData))
    end)
  end)

  -- Recent Items membership is the timer alone, and timers only end when the bag closes
  -- (items:ExpireRecentItems), so nothing leaves Recent Items while the bag is open.
  describe("Recent Items timer rule", function()
    local savedTime, savedIsNewItem, savedRemoveNewItem
    local now, flagged, removed

    local function newItem(bagid, slotid, guid, kind)
      return {
        kind = kind or const.BAG_KIND.BACKPACK,
        bagid = bagid,
        slotid = slotid,
        slotkey = bagid .. "_" .. slotid,
        isItemEmpty = false,
        itemInfo = { itemGUID = guid },
      }
    end

    before_each(function()
      items:Init()
      savedTime = _G.time
      savedIsNewItem, savedRemoveNewItem = _G.C_NewItems.IsNewItem, _G.C_NewItems.RemoveNewItem
      now, flagged, removed = 1000, {}, {}
      _G.time = function() return now end
      _G.C_NewItems.IsNewItem = function(bagid, slotid) return flagged[bagid .. "_" .. slotid] == true end
      _G.C_NewItems.RemoveNewItem = function(bagid, slotid)
        flagged[bagid .. "_" .. slotid] = nil
        table.insert(removed, bagid .. "_" .. slotid)
      end
    end)

    after_each(function()
      _G.time = savedTime
      _G.C_NewItems.IsNewItem, _G.C_NewItems.RemoveNewItem = savedIsNewItem, savedRemoveNewItem
    end)

    -- Category automation acts on an item by its own category, whether or not it is recent.
    it("gives an item's category without Recent Items when asked", function()
      local ctx = addon:GetModule("Context"):New("TestIgnoreRecent")
      local item = newItem(0, 1, "GUID_A")
      item.containerInfo = { quality = 0 }
      items:MarkItemAsNew(ctx, item)
      local filter = database.GetCategoryFilter
      database.GetCategoryFilter = function(_, _, name) return name == "RecentItems" end
      local recent, own = items:GetCategory(ctx, item), items:GetCategory(ctx, item, false, true)
      database.GetCategoryFilter = filter
      assert.are.equal("Recent Items", recent)
      assert.are.equal("Junk", own)
    end)

    it("keeps an item recent after its duration has passed, until the bag closes", function()
      local ctx = addon:GetModule("Context"):New("TestTimerOnly")
      local item = newItem(0, 1, "GUID_A")
      items:MarkItemAsNew(ctx, item)

      now = now + 31 -- the configured duration is 30 seconds
      assert.is_true(items:IsNewItem(item))
    end)

    it("does not make an item recent from the client's new-item flag alone", function()
      flagged["0_1"] = true
      assert.is_false(items:IsNewItem(newItem(0, 1, "GUID_A")))
    end)

    -- Captures record a method's arguments and return value, so these two are methods that
    -- say what they decided: whether the client flagged a slot, and what that did to its
    -- timer (data-driven.md).
    it("reports the client's new-item flag for a slot", function()
      flagged["0_1"] = true
      assert.is_true(items:ClientNewItemFlag(0, 1))
      assert.is_false(items:ClientNewItemFlag(0, 2))
    end)

    it("reports what starting a timer did: started, running, not new, or no guid", function()
      local item = newItem(0, 1, "GUID_A")
      item.itemInfo.isNewItem = true
      assert.equal("started", items:SeedNewItemTimer(const.BAG_KIND.BACKPACK, item))
      assert.is_true(items:IsNewItem(item))
      now = now + 10
      assert.equal("running", items:SeedNewItemTimer(const.BAG_KIND.BACKPACK, item))
      assert.equal(1000, items._newItemTimers[const.BAG_KIND.BACKPACK]["GUID_A"], "a running timer is not restarted")

      local unflagged = newItem(0, 2, "GUID_B")
      unflagged.itemInfo.isNewItem = false
      assert.equal("not new", items:SeedNewItemTimer(const.BAG_KIND.BACKPACK, unflagged))
      assert.is_false(items:IsNewItem(unflagged))

      local guidless = newItem(0, 3, "")
      guidless.itemInfo.isNewItem = true
      assert.equal("no guid", items:SeedNewItemTimer(const.BAG_KIND.BACKPACK, guidless))
    end)

    it("never makes an item without a GUID recent", function()
      local ctx = addon:GetModule("Context"):New("TestEmptyGUID")
      local item = newItem(0, 1, "")
      items:MarkItemAsNew(ctx, item)

      assert.is_nil(items._newItemTimers[const.BAG_KIND.BACKPACK][""])
      assert.is_false(items:IsNewItem(item))
    end)

    it("ExpireRecentItems ends only the timers at least the configured duration old", function()
      local ctx = addon:GetModule("Context"):New("TestExpire")
      local old = newItem(0, 1, "GUID_OLD")
      items:MarkItemAsNew(ctx, old)
      now = now + 10
      local young = newItem(0, 2, "GUID_YOUNG")
      items:MarkItemAsNew(ctx, young)

      now = now + 20 -- old is exactly 30 seconds old, young is 20
      assert.is_true(items:ExpireRecentItems(const.BAG_KIND.BACKPACK))
      assert.is_false(items:IsNewItem(old))
      assert.is_true(items:IsNewItem(young))

      assert.is_false(items:ExpireRecentItems(const.BAG_KIND.BACKPACK), "nothing else has expired")
    end)

    it("ExpireRecentItems clears the client flag of an expired item, so the harvest does not restart its timer", function()
      local ctx = addon:GetModule("Context"):New("TestExpireFlag")
      local old = newItem(0, 1, "GUID_OLD")
      local young = newItem(0, 2, "GUID_YOUNG")
      flagged["0_1"], flagged["0_2"] = true, true
      items:MarkItemAsNew(ctx, old)
      now = now + 10
      items:MarkItemAsNew(ctx, young)
      items.slotInfo[const.BAG_KIND.BACKPACK] = { itemsBySlotKey = { ["0_1"] = old, ["0_2"] = young } }

      now = now + 25
      items:ExpireRecentItems(const.BAG_KIND.BACKPACK)

      assert.same({ "0_1" }, removed)
      assert.is_nil(flagged["0_1"])
      assert.is_true(flagged["0_2"], "an item that has not expired keeps its flag")
    end)

    it("ExpireRecentItems only touches its own bag kind", function()
      local ctx = addon:GetModule("Context"):New("TestExpireScope")
      local backpackItem = newItem(0, 1, "GUID_BP")
      local bankItem = newItem(6, 1, "GUID_BANK", const.BAG_KIND.BANK)
      items:MarkItemAsNew(ctx, backpackItem)
      items:MarkItemAsNew(ctx, bankItem)

      now = now + 60
      assert.is_true(items:ExpireRecentItems(const.BAG_KIND.BACKPACK))
      assert.is_false(items:IsNewItem(backpackItem))
      assert.is_true(items:IsNewItem(bankItem))
    end)
  end)
end)

-- ─── Item stat hashing (Catalyst) ─────────────────────────────────────────────
-- The 12.1 Catalyst retains a source item's secondary stats, so two pieces can
-- share the same itemID, item level and bonus IDs yet differ only in their stat
-- allocation. That difference is invisible to the item link's hashed fields but
-- is reported by C_Item.GetItemStats, so the hash must fold in a stat digest or
-- the two pieces collide and get virtually stacked into one slot.
describe("GenerateItemHash (Catalyst item stats)", function()
  local savedGetItemStats
  before_each(function()
    _G.C_Item = _G.C_Item or {}
    savedGetItemStats = _G.C_Item.GetItemStats
  end)
  after_each(function()
    _G.C_Item.GetItemStats = savedGetItemStats
  end)

  -- Both fists share itemID, item level and bonus IDs; only the itemLink (used to
  -- look up live stats) and the reported stats differ.
  local function makeData(link)
    return {
      kind = const.BAG_KIND.BACKPACK,
      itemLinkInfo = {
        itemID = 271520,
        bonusIDs = { "6652", "13440", "13691", "13697", "12846" },
        relic1BonusIDs = {}, relic2BonusIDs = {}, relic3BonusIDs = {},
      },
      bindingInfo = { binding = const.BINDING_SCOPE.SOULBOUND },
      itemInfo = { currentItemLevel = 321, itemLink = link },
      transmogInfo = {},
    }
  end

  it("GenerateItemStatHash returns a deterministic, sorted digest", function()
    _G.C_Item.GetItemStats = function()
      return { ITEM_MOD_HASTE_RATING_SHORT = 50, ITEM_MOD_CRIT_RATING_SHORT = 93 }
    end
    assert.are.equal(
      "ITEM_MOD_CRIT_RATING_SHORT=93,ITEM_MOD_HASTE_RATING_SHORT=50",
      items:GenerateItemStatHash("anylink")
    )
  end)

  it("GenerateItemStatHash returns empty string when stats are unavailable", function()
    _G.C_Item.GetItemStats = function() return nil end
    assert.are.equal("", items:GenerateItemStatHash("anylink"))
    _G.C_Item.GetItemStats = function() return {} end
    assert.are.equal("", items:GenerateItemStatHash("anylink"))
  end)

  it("produces different hashes for two catalyst items that differ only in secondary stats", function()
    _G.C_Item.GetItemStats = function(link)
      if link == "linkHaste" then
        return {
          ITEM_MOD_CRIT_RATING_SHORT = 93, ITEM_MOD_HASTE_RATING_SHORT = 50,
          ITEM_MOD_STAMINA_SHORT = 2527, RESISTANCE0_NAME = 101, ITEM_MOD_AGILITY_SHORT = 125,
        }
      elseif link == "linkVers" then
        return {
          ITEM_MOD_CRIT_RATING_SHORT = 84, ITEM_MOD_VERSATILITY = 59,
          ITEM_MOD_STAMINA_SHORT = 2527, RESISTANCE0_NAME = 101, ITEM_MOD_AGILITY_SHORT = 125,
        }
      end
      return nil
    end

    local hashHaste = items:GenerateItemHash(makeData("linkHaste"))
    local hashVers = items:GenerateItemHash(makeData("linkVers"))
    assert.are_not.equal(hashHaste, hashVers)
  end)

  it("produces identical hashes for two items with identical stats (still stackable)", function()
    -- The item link itself is not hashed, only the parsed link fields plus the
    -- stat digest; two items with identical stats must remain mergeable.
    _G.C_Item.GetItemStats = function()
      return { ITEM_MOD_CRIT_RATING_SHORT = 93, ITEM_MOD_HASTE_RATING_SHORT = 50 }
    end
    assert.are.equal(items:GenerateItemHash(makeData("linkA")), items:GenerateItemHash(makeData("linkB")))
  end)
end)

-- Load the Pawn and SimpleItemLevel integration modules so their OnEnable
-- provider registration can be exercised directly.
LoadBetterBagsModule("integrations/pawn.lua")
LoadBetterBagsModule("integrations/simpleitemlevel.lua")
local pawn = addon:GetModule("Pawn")
local simpleItemLevel = addon:GetModule("SimpleItemLevel")

describe("Upgrade Icon Providers", function()
  -- INVSLOT globals the built-in BetterBags provider references. wow_mocks only
  -- defines FIRST/LAST_EQUIPPED, not MAINHAND/OFFHAND.
  local savedMainhand, savedOffhand, savedIsEquippable
  local savedPawnAsk, savedPawnRegisterBag
  local savedSimpleItemLevel

  local savedUserSet, savedGetProvider

  before_each(function()
    items:Init()
    -- Reset the integration modules' one-shot registration guard so each test
    -- exercises a clean OnEnable.
    pawn._registered = nil
    simpleItemLevel._registered = nil

    savedMainhand = _G.INVSLOT_MAINHAND
    savedOffhand = _G.INVSLOT_OFFHAND
    savedIsEquippable = _G.C_Item.IsEquippableItem
    savedPawnAsk = _G.PawnShouldItemLinkHaveUpgradeArrow
    savedPawnRegisterBag = _G.PawnRegisterThirdPartyBag
    savedSimpleItemLevel = _G.SimpleItemLevel
    savedUserSet = database.GetUpgradeIconProviderUserSet
    savedGetProvider = database.GetUpgradeIconProvider

    _G.INVSLOT_MAINHAND = 16
    _G.INVSLOT_OFFHAND = 17
    _G.C_Item.IsEquippableItem = function() return true end
    -- Default: the user made an explicit provider choice, so precedence does
    -- not kick in. Precedence tests override this to false.
    database.GetUpgradeIconProviderUserSet = function() return true end
  end)

  after_each(function()
    _G.INVSLOT_MAINHAND = savedMainhand
    _G.INVSLOT_OFFHAND = savedOffhand
    _G.C_Item.IsEquippableItem = savedIsEquippable
    _G.PawnShouldItemLinkHaveUpgradeArrow = savedPawnAsk
    _G.PawnRegisterThirdPartyBag = savedPawnRegisterBag
    _G.SimpleItemLevel = savedSimpleItemLevel
    database.GetUpgradeIconProviderUserSet = savedUserSet
    database.GetUpgradeIconProvider = savedGetProvider
  end)

  -- Register the Pawn provider with a controllable verdict.
  local function enablePawn(verdict)
    _G.PawnShouldItemLinkHaveUpgradeArrow = function() return verdict end
    _G.PawnRegisterThirdPartyBag = function() end
    pawn._registered = nil
    pawn:Forget()
    pawn:OnEnable()
  end

  -- Build a minimal equippable item that the providers can consume.
  ---@param opts table
  local function equippableItem(opts)
    return {
      isItemEmpty = false,
      inventorySlots = opts.inventorySlots or { 5 },
      itemInfo = {
        itemID = opts.itemID,
        itemLink = opts.itemLink or "|cff0070dd|Hitem:1000|h[Test]|h|r",
        currentItemLevel = opts.currentItemLevel or 100,
        itemMinLevel = opts.itemMinLevel,
        itemEquipLoc = opts.itemEquipLoc or "INVTYPE_CHEST",
      },
    }
  end

  -- An equipped item as stored in items.equipmentCache (keyed by inventory slot).
  local function equippedItem(ilvl, equipLoc, itemID)
    return {
      isItemEmpty = false,
      itemInfo = { currentItemLevel = ilvl, itemEquipLoc = equipLoc or "INVTYPE_CHEST", itemID = itemID },
    }
  end

  describe("BetterBags (built-in) provider", function()
    before_each(function()
      database.GetUpgradeIconProvider = function() return "BetterBags" end
    end)

    it("is registered by items:Init()", function()
      assert.is_function(items.upgradeProviders["BetterBags"])
    end)

    it("returns false for non-equippable items", function()
      _G.C_Item.IsEquippableItem = function() return false end
      items.equipmentCache = { [5] = equippedItem(90) }
      local data = equippableItem({ inventorySlots = { 5 }, currentItemLevel = 200 })
      assert.is_false(items:ResolveUpgrade(data))
    end)

    it("returns true when the bag item out-levels the equipped item in its slot", function()
      items.equipmentCache = { [5] = equippedItem(90) }
      local data = equippableItem({ inventorySlots = { 5 }, currentItemLevel = 100 })
      assert.is_true(items:ResolveUpgrade(data))
    end)

    it("returns false when the bag item ilvl equals the equipped item", function()
      items.equipmentCache = { [5] = equippedItem(100) }
      local data = equippableItem({ inventorySlots = { 5 }, currentItemLevel = 100 })
      assert.is_false(items:ResolveUpgrade(data))
    end)

    it("returns false when the bag item ilvl is below the equipped item", function()
      items.equipmentCache = { [5] = equippedItem(120) }
      local data = equippableItem({ inventorySlots = { 5 }, currentItemLevel = 100 })
      assert.is_false(items:ResolveUpgrade(data))
    end)

    it("does not arrow an offhand when a 2H weapon is equipped in the mainhand", function()
      items.equipmentCache = {
        [16] = equippedItem(90, "INVTYPE_2HWEAPON"),
        [17] = equippedItem(90, "INVTYPE_WEAPONOFFHAND"),
      }
      local data = equippableItem({
        inventorySlots = { 17 }, currentItemLevel = 200, itemEquipLoc = "INVTYPE_WEAPONOFFHAND",
      })
      assert.is_false(items:ResolveUpgrade(data))
    end)

    -- An empty equipped slot is filled by any item for it. Before the gear has been read
    -- (equipmentCache is nil) every slot would look empty, so nothing is an upgrade.
    describe("empty equipped slots", function()
      it("arrows an item for an empty slot", function()
        items.equipmentCache = {}
        assert.is_true(items:ResolveUpgrade(equippableItem({ inventorySlots = { 5 }, currentItemLevel = 10 })))
      end)

      it("arrows nothing before the equipped gear has been read", function()
        items.equipmentCache = nil
        assert.is_false(items:ResolveUpgrade(equippableItem({ inventorySlots = { 5 }, currentItemLevel = 10 })))
      end)

      it("arrows a ring when one of the two ring slots is empty", function()
        items.equipmentCache = { [11] = equippedItem(300, "INVTYPE_FINGER", 700) }
        local ring = equippableItem({ inventorySlots = { 11, 12 }, currentItemLevel = 100,
          itemEquipLoc = "INVTYPE_FINGER", itemID = 701 })
        assert.is_true(items:ResolveUpgrade(ring))
      end)

      it("does not count the empty slot for a copy of the ring or trinket already worn", function()
        items.equipmentCache = { [11] = equippedItem(237, "INVTYPE_FINGER", 700) }
        local ring = equippableItem({ inventorySlots = { 11, 12 }, currentItemLevel = 237,
          itemEquipLoc = "INVTYPE_FINGER", itemID = 700 })
        assert.is_false(items:ResolveUpgrade(ring))

        items.equipmentCache = { [14] = equippedItem(237, "INVTYPE_TRINKET", 800) }
        local trinket = equippableItem({ inventorySlots = { 13, 14 }, currentItemLevel = 237,
          itemEquipLoc = "INVTYPE_TRINKET", itemID = 800 })
        assert.is_false(items:ResolveUpgrade(trinket))
      end)

      it("never arrows a shirt or a tabard", function()
        items.equipmentCache = {}
        assert.is_false(items:ResolveUpgrade(equippableItem({ inventorySlots = { 4 }, itemEquipLoc = "INVTYPE_BODY" })))
        assert.is_false(items:ResolveUpgrade(equippableItem({ inventorySlots = { 19 }, itemEquipLoc = "INVTYPE_TABARD" })))
      end)
    end)

    -- Handedness, as Pawn rules it: a two-hander (or a ranged weapon) in the main hand rules
    -- out one-handers, off-hand weapons, shields and held items; a one-hander in the main hand
    -- rules out two-handers. A one-hander is compared with the off hand only for a character
    -- that can dual wield.
    describe("handedness", function()
      local savedDualWield
      before_each(function()
        savedDualWield = _G.CanDualWield
      end)
      after_each(function()
        _G.CanDualWield = savedDualWield
      end)

      it("does not arrow a one-hander while a two-hander is equipped", function()
        items.equipmentCache = { [16] = equippedItem(200, "INVTYPE_2HWEAPON") }
        local oneHander = equippableItem({ inventorySlots = { 16, 17 }, currentItemLevel = 224,
          itemEquipLoc = "INVTYPE_WEAPON" })
        assert.is_false(items:ResolveUpgrade(oneHander))
        local mainHand = equippableItem({ inventorySlots = { 16 }, currentItemLevel = 224,
          itemEquipLoc = "INVTYPE_WEAPONMAINHAND" })
        assert.is_false(items:ResolveUpgrade(mainHand))
      end)

      it("does not arrow a shield or held item while a ranged weapon is in the main hand", function()
        items.equipmentCache = { [16] = equippedItem(200, "INVTYPE_RANGED") }
        local shield = equippableItem({ inventorySlots = { 17 }, currentItemLevel = 220, itemEquipLoc = "INVTYPE_SHIELD" })
        assert.is_false(items:ResolveUpgrade(shield))
        local held = equippableItem({ inventorySlots = { 17 }, currentItemLevel = 220, itemEquipLoc = "INVTYPE_HOLDABLE" })
        assert.is_false(items:ResolveUpgrade(held))
      end)

      it("does not arrow a two-hander while a one-hander is equipped", function()
        items.equipmentCache = {
          [16] = equippedItem(200, "INVTYPE_WEAPON"),
          [17] = equippedItem(200, "INVTYPE_SHIELD"),
        }
        local twoHander = equippableItem({ inventorySlots = { 16 }, currentItemLevel = 300,
          itemEquipLoc = "INVTYPE_2HWEAPON" })
        assert.is_false(items:ResolveUpgrade(twoHander))
      end)

      -- On Classic a bow goes in the ranged slot, not the main hand, so a one-hander in the
      -- main hand says nothing about it.
      it("does not rule out a ranged weapon because a one-hander is equipped", function()
        items.equipmentCache = { [16] = equippedItem(10, "INVTYPE_WEAPON") }
        local bow = equippableItem({ inventorySlots = { 16 }, currentItemLevel = 20, itemEquipLoc = "INVTYPE_RANGED" })
        assert.is_true(items:ResolveUpgrade(bow))
      end)

      it("still compares a two-hander with an equipped two-hander", function()
        items.equipmentCache = { [16] = equippedItem(200, "INVTYPE_2HWEAPON") }
        local twoHander = equippableItem({ inventorySlots = { 16 }, currentItemLevel = 300,
          itemEquipLoc = "INVTYPE_2HWEAPON" })
        assert.is_true(items:ResolveUpgrade(twoHander))
      end)

      it("compares a one-hander with the off hand only when the character can dual wield", function()
        items.equipmentCache = {
          [16] = equippedItem(300, "INVTYPE_WEAPON"),
          [17] = equippedItem(100, "INVTYPE_WEAPON"),
        }
        local oneHander = equippableItem({ inventorySlots = { 16, 17 }, currentItemLevel = 224,
          itemEquipLoc = "INVTYPE_WEAPON" })
        _G.CanDualWield = function() return false end
        assert.is_false(items:ResolveUpgrade(oneHander))
        -- Learning Dual Wield fires LEARNED_SPELL_IN_SKILL_LINE, which invalidates kept verdicts.
        _G.CanDualWield = function() return true end
        items:InvalidateUpgrades(false)
        assert.is_true(items:ResolveUpgrade(oneHander))
      end)

      it("does not fill an empty off hand with a one-hander for a character that cannot dual wield", function()
        _G.CanDualWield = function() return false end
        items.equipmentCache = { [16] = equippedItem(300, "INVTYPE_WEAPON") }
        local oneHander = equippableItem({ inventorySlots = { 16, 17 }, currentItemLevel = 224,
          itemEquipLoc = "INVTYPE_WEAPON" })
        assert.is_false(items:ResolveUpgrade(oneHander))
      end)
    end)

    it("does not arrow an item above the character's level", function()
      local savedLevel = _G.UnitLevel
      _G.UnitLevel = function() return 80 end
      items.equipmentCache = { [17] = equippedItem(200, "INVTYPE_SHIELD") }
      -- Voidbreaker's Wall (a real retail drop): item level 220, requires level 90.
      local wall = equippableItem({ inventorySlots = { 17 }, currentItemLevel = 220,
        itemEquipLoc = "INVTYPE_SHIELD", itemMinLevel = 90 })
      assert.is_false(items:ResolveUpgrade(wall))
      -- Levelling up fires PLAYER_LEVEL_UP, which invalidates kept verdicts.
      _G.UnitLevel = function() return 90 end
      items:InvalidateUpgrades(false)
      assert.is_true(items:ResolveUpgrade(wall))
      _G.UnitLevel = savedLevel
    end)

    -- An item that carries primary stats, none of them the current spec's, is not an
    -- upgrade (an Intellect cloak for a Strength warrior). Stat keys are GetItemStats' global
    -- strings; a multi-primary item lists each primary (a real retail shield reports both
    -- ITEM_MOD_STRENGTH_SHORT and ITEM_MOD_INTELLECT_SHORT), and the "Agility or Intellect"
    -- style keys are read too. Items with no primary stat (rings, many trinkets) are not
    -- gated, nor is anything when the client reports no primary stat for the spec.
    describe("spec primary stat", function()
      local savedSpecInfo, savedGetItemStats, primaryStat, stats
      before_each(function()
        savedSpecInfo = _G.C_SpecializationInfo
        savedGetItemStats = _G.C_Item.GetItemStats
        primaryStat = _G.LE_UNIT_STAT_STRENGTH
        stats = {}
        _G.C_SpecializationInfo = {
          GetSpecialization = function() return 3 end,
          GetSpecializationInfo = function(index)
            assert.are.equal(3, index)
            return 70, "Retribution", "", 135873, "DAMAGER", primaryStat
          end,
        }
        _G.C_Item.GetItemStats = function(link) return stats[link] end
        items.equipmentCache = { [15] = equippedItem(200, "INVTYPE_CLOAK"), [17] = equippedItem(200, "INVTYPE_SHIELD"),
          [11] = equippedItem(200, "INVTYPE_FINGER", 1), [12] = equippedItem(200, "INVTYPE_FINGER", 2) }
      end)
      after_each(function()
        _G.C_SpecializationInfo = savedSpecInfo
        _G.C_Item.GetItemStats = savedGetItemStats
      end)

      local function cloak(link, itemStats)
        stats[link] = itemStats
        return equippableItem({ inventorySlots = { 15 }, currentItemLevel = 230, itemEquipLoc = "INVTYPE_CLOAK", itemLink = link })
      end

      it("does not arrow an item whose primary stat is not the spec's", function()
        local item = cloak("int-cloak", { ITEM_MOD_INTELLECT_SHORT = 500, ITEM_MOD_STAMINA_SHORT = 900 })
        assert.is_false(items:ResolveUpgrade(item))
      end)

      it("arrows an item with the spec's primary stat", function()
        -- Voidfused Wing Cloak (real): Haste, Stamina, Strength, Versatility.
        local item = cloak("str-cloak", { ITEM_MOD_HASTE_RATING_SHORT = 1, ITEM_MOD_STAMINA_SHORT = 1,
          ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_VERSATILITY = 1 })
        assert.is_true(items:ResolveUpgrade(item))
      end)

      it("arrows a multi-primary item that includes the spec's primary stat", function()
        -- Voidbreaker's Wall (real): reports both Strength and Intellect.
        stats["wall"] = { ITEM_MOD_CRIT_RATING_SHORT = 1, ITEM_MOD_INTELLECT_SHORT = 1, ITEM_MOD_STAMINA_SHORT = 1,
          ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_VERSATILITY = 1 }
        local wall = equippableItem({ inventorySlots = { 17 }, currentItemLevel = 220, itemEquipLoc = "INVTYPE_SHIELD", itemLink = "wall" })
        assert.is_true(items:ResolveUpgrade(wall))
        -- A spec change fires PLAYER_SPECIALIZATION_CHANGED, which invalidates kept verdicts.
        primaryStat = _G.LE_UNIT_STAT_AGILITY
        items:InvalidateUpgrades(false)
        assert.is_false(items:ResolveUpgrade(wall))
      end)

      it("reads combined primary-stat keys", function()
        local item = cloak("agi-or-int", { ITEM_MOD_AGILITY_OR_INTELLECT_SHORT = 500 })
        assert.is_false(items:ResolveUpgrade(item))
        primaryStat = _G.LE_UNIT_STAT_INTELLECT
        items:InvalidateUpgrades(false)
        assert.is_true(items:ResolveUpgrade(item))
        local any = cloak("any", { ITEM_MOD_AGILITY_OR_STRENGTH_OR_INTELLECT_SHORT = 500 })
        primaryStat = _G.LE_UNIT_STAT_STRENGTH
        items:InvalidateUpgrades(false)
        assert.is_true(items:ResolveUpgrade(any))
      end)

      it("does not gate an item with no primary stat", function()
        -- Preyseeker's Signet (real): Haste, Mastery, Stamina.
        stats["ring"] = { ITEM_MOD_HASTE_RATING_SHORT = 1, ITEM_MOD_MASTERY_RATING_SHORT = 1, ITEM_MOD_STAMINA_SHORT = 1 }
        local ring = equippableItem({ inventorySlots = { 11, 12 }, currentItemLevel = 237,
          itemEquipLoc = "INVTYPE_FINGER", itemLink = "ring", itemID = 3 })
        assert.is_true(items:ResolveUpgrade(ring))
      end)

      it("does not gate anything when the client reports no primary stat for the spec", function()
        local item = cloak("int-cloak", { ITEM_MOD_INTELLECT_SHORT = 500 })
        primaryStat = nil
        assert.is_true(items:ResolveUpgrade(item))
        primaryStat = 0
        items:InvalidateUpgrades(false)
        assert.is_true(items:ResolveUpgrade(item))
        _G.C_SpecializationInfo.GetSpecialization = function() return nil end
        items:InvalidateUpgrades(false)
        assert.is_true(items:ResolveUpgrade(item))
        _G.C_SpecializationInfo = nil
        items:InvalidateUpgrades(false)
        assert.is_true(items:ResolveUpgrade(item))
      end)
    end)

    -- When the usability APIs are unavailable (e.g. Classic, where the tooltip
    -- flags are not exposed), the built-in provider falls back to a pure
    -- item-level comparison and will arrow a higher-ilvl piece regardless of
    -- armor type. This documents that graceful-degradation path.
    it("falls back to naive ilvl comparison when usability APIs are unavailable", function()
      assert.is_nil(_G.IsItemPreferredArmorType)
      assert.is_nil(_G.C_PlayerInfo and _G.C_PlayerInfo.CanUseItem)
      items.equipmentCache = { [5] = equippedItem(100, "INVTYPE_CHEST") }
      local clothChest = equippableItem({ inventorySlots = { 5 }, currentItemLevel = 110 })
      assert.is_true(items:ResolveUpgrade(clothChest))
    end)
  end)

  describe("BetterBags provider — usability gating (retail APIs)", function()
    local savedCanUse, savedPreferred, savedArmorSub, savedClassArmor, savedClassWeapon, savedDoesItemExist

    before_each(function()
      database.GetUpgradeIconProvider = function() return "BetterBags" end
      -- The preferred-armor check asks about the item where it is, so its slot must hold it (ItemLocation:IsValid).
      savedDoesItemExist = _G.C_Item.DoesItemExist
      _G.C_Item.DoesItemExist = function() return true end
      savedCanUse = _G.C_PlayerInfo
      savedPreferred = _G.IsItemPreferredArmorType
      savedArmorSub = _G.Enum.ItemArmorSubclass
      savedClassArmor = _G.Enum.ItemClass.Armor
      savedClassWeapon = _G.Enum.ItemClass.Weapon

      _G.C_PlayerInfo = { CanUseItem = function() return true end }
      _G.IsItemPreferredArmorType = function() return true end
      _G.Enum.ItemClass.Armor = 4
      _G.Enum.ItemClass.Weapon = 2
      _G.Enum.ItemArmorSubclass = {
        Generic = 0, Cloth = 1, Leather = 2, Mail = 3, Plate = 4, Cosmetic = 5, Shield = 6,
      }
    end)

    after_each(function()
      _G.C_Item.DoesItemExist = savedDoesItemExist
      _G.C_PlayerInfo = savedCanUse
      _G.IsItemPreferredArmorType = savedPreferred
      _G.Enum.ItemArmorSubclass = savedArmorSub
      _G.Enum.ItemClass.Armor = savedClassArmor
      _G.Enum.ItemClass.Weapon = savedClassWeapon
    end)

    -- A wearable-armor bag item: plate wearer's slot with a higher-ilvl piece.
    local function armorItem(subclassID, equipLoc)
      items.equipmentCache = { [5] = equippedItem(100, equipLoc or "INVTYPE_CHEST") }
      return {
        isItemEmpty = false,
        bagid = 0, slotid = 3,
        inventorySlots = { 5 },
        itemInfo = {
          itemID = 55555,
          itemLink = "|cff0070dd|Hitem:55555|h[Chest]|h|r",
          currentItemLevel = 200,
          itemEquipLoc = equipLoc or "INVTYPE_CHEST",
          classID = 4,
          subclassID = subclassID,
        },
      }
    end

    it("arrows a higher-ilvl item the character can use and prefers", function()
      assert.is_true(items:ResolveUpgrade(armorItem(4))) -- Plate, preferred
    end)

    it("does NOT arrow an item the character cannot use (proficiency)", function()
      _G.C_PlayerInfo.CanUseItem = function() return false end
      assert.is_false(items:ResolveUpgrade(armorItem(4)))
    end)

    it("does NOT arrow wearable armor of a non-preferred type (cloth on a plate wearer)", function()
      _G.IsItemPreferredArmorType = function() return false end
      assert.is_false(items:ResolveUpgrade(armorItem(1))) -- Cloth, not preferred
    end)

    it("still arrows a cloak even though cloaks are subclass Cloth", function()
      -- Cloaks are armor subclass Cloth but wearable by every class, so the
      -- preferred-armor gate must never suppress them.
      _G.IsItemPreferredArmorType = function() return false end
      assert.is_true(items:ResolveUpgrade(armorItem(1, "INVTYPE_CLOAK")))
    end)

    it("does not apply the preferred-armor gate to shields", function()
      -- Shield is subclass 6, not one of the four wearable armor types.
      _G.IsItemPreferredArmorType = function() return false end
      assert.is_true(items:ResolveUpgrade(armorItem(6, "INVTYPE_SHIELD")))
    end)

    it("does not apply the preferred-armor gate to non-armor (weapons)", function()
      _G.IsItemPreferredArmorType = function() return false end
      local weapon = armorItem(7, "INVTYPE_WEAPONMAINHAND")
      weapon.itemInfo.classID = 2 -- Weapon
      assert.is_true(items:ResolveUpgrade(weapon))
      -- A one-handed mace's subclass is the number plate's is.
      local mace = armorItem(4, "INVTYPE_WEAPONMAINHAND")
      mace.itemInfo.classID = 2
      assert.is_true(items:ResolveUpgrade(mace))
    end)
  end)

  -- The integration itself, its queue and Pawn's signal are in spec/integrations/pawn_spec.lua; this is how it meets the real
  -- ResolveUpgrade and the real upgrade generation.
  describe("Pawn provider", function()
    local verdict

    before_each(function()
      verdict = true
      enablePawn(nil)
      _G.PawnShouldItemLinkHaveUpgradeArrow = function() return verdict end
      database.GetUpgradeIconProvider = function() return "Pawn" end
    end)

    it("registers a 'Pawn' provider when Pawn is loaded at OnEnable time", function()
      assert.is_function(items.upgradeProviders["Pawn"])
    end)

    it("shows Pawn's answer", function()
      assert.is_true(items:ResolveUpgrade(equippableItem({ currentItemLevel = 1 })))
      pawn:Forget()
      verdict = false
      assert.is_false(items:ResolveUpgrade(equippableItem({ currentItemLevel = 1 })))
    end)

    it("keeps no verdict on the item: a read asks the integration, which keeps answers by link", function()
      local data = equippableItem({})
      items.equipmentCache = {}
      items:ResolveUpgrade(data)
      assert.is_nil(data.upgradeVerdict)
      assert.is_nil(data.upgradeGeneration)
      items.equipmentCache = nil
    end)

    it("draws no arrow while Pawn is not sure, and shows its answer once it is", function()
      local data = equippableItem({})
      verdict = nil
      assert.is_false(items:ResolveUpgrade(data))
      verdict = true
      assert.is_true(items:ResolveUpgrade(data))
    end)

    -- An item Pawn has no answer for yet is not "not an upgrade": no rule may take it as one, and Auto Sell leaves it alone.
    it("marks an item with no answer as not known, until it has one", function()
      local data = equippableItem({})
      verdict = nil
      assert.is_false(items:ResolveUpgrade(data))
      assert.is_true(data.upgradeUnknown)
      verdict = false
      assert.is_false(items:ResolveUpgrade(data))
      assert.is_nil(data.upgradeUnknown)
    end)

    it("does not mark an item as not known when no provider is in use, or none is registered", function()
      local data = equippableItem({})
      verdict = nil
      items:ResolveUpgrade(data)
      assert.is_true(data.upgradeUnknown)
      database.GetUpgradeIconProvider = function() return "None" end
      items:ResolveUpgrade(data)
      assert.is_nil(data.upgradeUnknown)
      data.upgradeUnknown = true
      database.GetUpgradeIconProvider = function() return "NotRegistered" end
      items:ResolveUpgrade(data)
      assert.is_nil(data.upgradeUnknown)
    end)

    it("does not mark an item as not known for a provider that has answered", function()
      local data = equippableItem({})
      assert.is_true(items:ResolveUpgrade(data))
      assert.is_nil(data.upgradeUnknown)
    end)

    it("gives the provider the upgrade generation an invalidation starts", function()
      local before = items:GetUpgradeGeneration()
      items:InvalidateUpgrades(false)
      assert.are.equal(before + 1, items:GetUpgradeGeneration())
    end)

    -- A generation only makes an answer wait to be checked again: the old arrow stays until then.
    it("keeps showing Pawn's answer when a new generation starts", function()
      local data = equippableItem({})
      assert.is_true(items:ResolveUpgrade(data))
      verdict = false
      items:InvalidateUpgrades(false)
      assert.is_true(items:ResolveUpgrade(data))
    end)

    it("returns false for empty items without calling Pawn", function()
      local called = false
      _G.PawnShouldItemLinkHaveUpgradeArrow = function() called = true; return true end
      -- ResolveUpgrade short-circuits empty items before hitting the provider.
      assert.is_false(items:ResolveUpgrade({ isItemEmpty = true }))
      assert.is_false(called)
    end)

    -- Robustness against the reported "Pawn is not in the dropdown" symptom: if
    -- the Pawn addon has not populated its globals by the time BetterBags enables
    -- its modules (load-order race), OnEnable must not give up permanently. It
    -- registers an ADDON_LOADED retry so the provider appears once Pawn loads.
    it("registers late via ADDON_LOADED when Pawn loads after BetterBags enables", function()
      items.upgradeProviders["Pawn"] = nil
      pawn._registered = nil
      _G.PawnShouldItemLinkHaveUpgradeArrow = nil
      _G.PawnRegisterThirdPartyBag = nil
      pawn:OnEnable()
      -- Not registered yet: Pawn's globals do not exist.
      assert.is_nil(items.upgradeProviders["Pawn"])

      -- Pawn finishes loading; its globals appear and ADDON_LOADED fires. The
      -- retry registers the provider and requests one refresh so drawn arrows
      -- re-resolve against Pawn.
      _G.PawnShouldItemLinkHaveUpgradeArrow = function() return true end
      _G.PawnRegisterThirdPartyBag = function() end
      local refreshed = 0
      events:RegisterMessage('bags/Rederive', function() refreshed = refreshed + 1 end)
      local handler = events._eventMap["ADDON_LOADED"]
      assert.is_not_nil(handler)
      handler.fn("ADDON_LOADED", "Pawn")

      assert.is_function(items.upgradeProviders["Pawn"])
      assert.are.equal(1, refreshed)

      -- A subsequent ADDON_LOADED must not re-register or re-refresh.
      handler.fn("ADDON_LOADED", "SomethingElse")
      assert.are.equal(1, refreshed)
    end)
  end)

  describe("provider precedence (restores automatic Pawn/SimpleItemLevel)", function()
    -- The user never explicitly picked a provider (legacy default), so an
    -- available external provider should win automatically — restoring the
    -- pre-#1036 behavior where Pawn drew arrows without any dropdown selection.
    before_each(function()
      database.GetUpgradeIconProviderUserSet = function() return false end
    end)

    it("prefers a registered Pawn provider over the saved 'None' value", function()
      database.GetUpgradeIconProvider = function() return "None" end
      enablePawn(true)
      assert.are.equal("Pawn", items:GetActiveUpgradeProvider())
      assert.is_true(items:ResolveUpgrade(equippableItem({ currentItemLevel = 1 })))
    end)

    it("prefers a registered Pawn provider over the saved 'BetterBags' value", function()
      database.GetUpgradeIconProvider = function() return "BetterBags" end
      enablePawn(false)
      assert.are.equal("Pawn", items:GetActiveUpgradeProvider())
      -- Pawn says not-an-upgrade, so no arrow even though BetterBags (naive)
      -- would have arrowed this higher-ilvl item.
      items.equipmentCache = { [5] = equippedItem(90) }
      assert.is_false(items:ResolveUpgrade(equippableItem({ inventorySlots = { 5 }, currentItemLevel = 200 })))
    end)

    it("prefers Pawn over SimpleItemLevel when both are registered", function()
      database.GetUpgradeIconProvider = function() return "None" end
      enablePawn(true)
      _G.SimpleItemLevel = { API = { ItemIsUpgrade = function() return true end } }
      simpleItemLevel._registered = nil
      simpleItemLevel:OnEnable()
      assert.are.equal("Pawn", items:GetActiveUpgradeProvider())
    end)

    it("uses SimpleItemLevel when it is the only external provider", function()
      database.GetUpgradeIconProvider = function() return "None" end
      _G.SimpleItemLevel = { API = { ItemIsUpgrade = function() return true end } }
      simpleItemLevel._registered = nil
      simpleItemLevel:OnEnable()
      assert.are.equal("SimpleItemLevel", items:GetActiveUpgradeProvider())
    end)

    it("falls back to the saved value when no external provider is registered", function()
      database.GetUpgradeIconProvider = function() return "BetterBags" end
      assert.are.equal("BetterBags", items:GetActiveUpgradeProvider())
    end)

    it("honors an explicit user choice over external-provider precedence", function()
      database.GetUpgradeIconProviderUserSet = function() return true end
      database.GetUpgradeIconProvider = function() return "None" end
      enablePawn(true)
      -- The user explicitly chose 'None'; Pawn must NOT override it.
      assert.are.equal("None", items:GetActiveUpgradeProvider())
      assert.is_false(items:ResolveUpgrade(equippableItem({ currentItemLevel = 1 })))
    end)
  end)

  describe("SimpleItemLevel provider", function()
    it("registers a 'SimpleItemLevel' provider when the addon is loaded", function()
      _G.SimpleItemLevel = { API = { ItemIsUpgrade = function() return true end } }
      simpleItemLevel:OnEnable()
      assert.is_function(items.upgradeProviders["SimpleItemLevel"])
    end)

    it("does not register when the SimpleItemLevel addon is absent", function()
      _G.SimpleItemLevel = nil
      simpleItemLevel:OnEnable()
      assert.is_nil(items.upgradeProviders["SimpleItemLevel"])
    end)
  end)

  describe("ResolveUpgrade selection", function()
    it("returns false when the provider is 'None'", function()
      database.GetUpgradeIconProvider = function() return "None" end
      items.equipmentCache = { [5] = equippedItem(1) }
      local data = equippableItem({ currentItemLevel = 999 })
      assert.is_false(items:ResolveUpgrade(data))
    end)

    it("returns false when the selected provider is not registered (no fallback)", function()
      -- e.g. a saved 'Pawn' value while the Pawn provider failed to register.
      database.GetUpgradeIconProvider = function() return "Pawn" end
      items.upgradeProviders["Pawn"] = nil
      items.equipmentCache = { [5] = equippedItem(1) }
      local data = equippableItem({ currentItemLevel = 999 })
      assert.is_false(items:ResolveUpgrade(data))
    end)

    it("returns false for empty item data", function()
      database.GetUpgradeIconProvider = function() return "BetterBags" end
      assert.is_false(items:ResolveUpgrade({ isItemEmpty = true }))
      assert.is_false(items:ResolveUpgrade(nil))
    end)
  end)
end)

describe("Empty slot family icons (specialized bags)", function()
  before_each(function()
    addon.isRetail = true
  end)

  it("GetEmptySlotFamilyIcon returns nil for generic bags and a texture for specialized bags", function()
    const.EMPTY_SLOT_FAMILY_ICON_DEFAULT = [[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]]
    const.EMPTY_SLOT_FAMILY_ICON = {}

    assert.is_nil(items:GetEmptySlotFamilyIcon(nil))
    assert.is_nil(items:GetEmptySlotFamilyIcon(0))
    -- Any non-zero family with no explicit override falls back to the shared default.
    assert.are.equal([[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]], items:GetEmptySlotFamilyIcon(4))

    -- A per-family override is honored (sets us up for distinct icons later).
    const.EMPTY_SLOT_FAMILY_ICON[32] = [[Interface\Icons\INV_Misc_Herb_01]]
    assert.are.equal([[Interface\Icons\INV_Misc_Herb_01]], items:GetEmptySlotFamilyIcon(32))
  end)

  it("Phase5_UpdateFreeSlots records the bag family per bag", function()
    const.BANK_BAGS = { [6] = 6, [7] = 7 }
    const.ACCOUNT_BANK_BAGS = {}
    const.BANK_TAB = { BANK = -1, ACCOUNT_BANK_1 = -3 }

    local origFree = _G.C_Container.GetContainerNumFreeSlots
    _G.C_Container.GetContainerNumFreeSlots = function(bagid)
      if bagid == 6 then return 5, 0 end    -- generic bag
      if bagid == 7 then return 3, 32 end   -- herb bag (family bit 32)
      return 0, 0
    end
    local origSub = _G.C_Item.GetItemSubClassInfo
    _G.C_Item.GetItemSubClassInfo = function() return "Bag" end
    local origLink = _G.GetInventoryItemLink
    _G.GetInventoryItemLink = function() return nil end

    local c = addon:GetModule("Context"):New("TestFamilyPhase5")
    items:WipeSlotInfo(const.BAG_KIND.BANK)
    local _, emptySlotsByBag = items:Phase5_UpdateFreeSlots(c, const.BAG_KIND.BANK)

    assert.are.equal(0, emptySlotsByBag[6].family)
    assert.are.equal(32, emptySlotsByBag[7].family)

    _G.C_Container.GetContainerNumFreeSlots = origFree
    _G.C_Item.GetItemSubClassInfo = origSub
    _G.GetInventoryItemLink = origLink
  end)

  it("Phase5_UpdateFreeSlots flags the retail reagent bag by id (family 0 from the API)", function()
    -- On retail the reagent bag (id 5) is identified purely by its id; GetContainerNumFreeSlots
    -- returns family 0 for it, so it must be flagged via BACKPACK_ONLY_REAGENT_BAGS instead.
    addon.isRetail = true
    const.BACKPACK_BAGS = { [0] = 0, [5] = 5 }
    const.BACKPACK_ONLY_REAGENT_BAGS = { [5] = 5 }
    const.REAGENT_BAG_FAMILY_KEY = "ReagentBag"

    local origFree = _G.C_Container.GetContainerNumFreeSlots
    _G.C_Container.GetContainerNumFreeSlots = function(bagid)
      if bagid == 0 then return 4, 0 end    -- generic backpack bag
      if bagid == 5 then return 6, 0 end    -- reagent bag: API reports family 0
      return 0, 0
    end
    local origSub = _G.C_Item.GetItemSubClassInfo
    _G.C_Item.GetItemSubClassInfo = function() return "Bag" end
    local origLink = _G.GetInventoryItemLink
    _G.GetInventoryItemLink = function() return nil end

    local c = addon:GetModule("Context"):New("TestReagentPhase5")
    items:WipeSlotInfo(const.BAG_KIND.BACKPACK)
    local _, emptySlotsByBag = items:Phase5_UpdateFreeSlots(c, const.BAG_KIND.BACKPACK)

    assert.are.equal(0, emptySlotsByBag[0].family)
    assert.are.equal("ReagentBag", emptySlotsByBag[5].family)
    -- The reagent-bag key resolves to a (default) glyph.
    const.EMPTY_SLOT_FAMILY_ICON_DEFAULT = [[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]]
    const.EMPTY_SLOT_FAMILY_ICON = {}
    assert.are.equal([[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]], items:GetEmptySlotFamilyIcon("ReagentBag"))

    _G.C_Container.GetContainerNumFreeSlots = origFree
    _G.C_Item.GetItemSubClassInfo = origSub
    _G.GetInventoryItemLink = origLink
  end)

  it("Phase6_EnrichData resolves the family icon onto empty-slot itemInfo", function()
    const.EMPTY_SLOT_FAMILY_ICON_DEFAULT = [[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]]
    const.EMPTY_SLOT_FAMILY_ICON = {}
    const.BACKPACK_BAGS = { [0] = 0 }

    local origIID = _G.C_Container.ContainerIDToInventoryID
    _G.C_Container.ContainerIDToInventoryID = function() return nil end
    local origSub = _G.C_Item.GetItemSubClassInfo
    _G.C_Item.GetItemSubClassInfo = function() return "Herb Bag" end
    local origLink = _G.GetInventoryItemLink
    _G.GetInventoryItemLink = function() return nil end

    local itemData = {
      ["0_1"] = { bagid = 0, slotid = 1, slotkey = "0_1", isItemEmpty = true, itemInfo = {} },
      ["0_2"] = { bagid = 0, slotid = 2, slotkey = "0_2", isItemEmpty = true, itemInfo = {} },
    }
    -- Bag 0 is a specialized (herb, family 32) bag in this scenario.
    local emptySlotsByBag = { [0] = { name = "Herb Bag", count = 2, family = 32 } }

    local c = addon:GetModule("Context"):New("TestFamilyPhase6")
    items:Phase6_EnrichData(c, const.BAG_KIND.BACKPACK, itemData, emptySlotsByBag)

    assert.are.equal([[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]], itemData["0_1"].itemInfo.emptySlotFamilyIcon)
    assert.are.equal([[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]], itemData["0_2"].itemInfo.emptySlotFamilyIcon)

    _G.C_Container.ContainerIDToInventoryID = origIID
    _G.C_Item.GetItemSubClassInfo = origSub
    _G.GetInventoryItemLink = origLink
  end)

  it("Phase6_EnrichData leaves the family icon nil for a generic (family 0) bag", function()
    const.EMPTY_SLOT_FAMILY_ICON_DEFAULT = [[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]]
    const.EMPTY_SLOT_FAMILY_ICON = {}
    const.BACKPACK_BAGS = { [0] = 0 }

    local origIID = _G.C_Container.ContainerIDToInventoryID
    _G.C_Container.ContainerIDToInventoryID = function() return nil end
    local origSub = _G.C_Item.GetItemSubClassInfo
    _G.C_Item.GetItemSubClassInfo = function() return "Bag" end
    local origLink = _G.GetInventoryItemLink
    _G.GetInventoryItemLink = function() return nil end

    local itemData = {
      ["0_1"] = { bagid = 0, slotid = 1, slotkey = "0_1", isItemEmpty = true, itemInfo = {} },
    }
    local emptySlotsByBag = { [0] = { name = "Bag", count = 1, family = 0 } }

    local c = addon:GetModule("Context"):New("TestFamilyPhase6Generic")
    items:Phase6_EnrichData(c, const.BAG_KIND.BACKPACK, itemData, emptySlotsByBag)

    assert.is_nil(itemData["0_1"].itemInfo.emptySlotFamilyIcon)

    _G.C_Container.ContainerIDToInventoryID = origIID
    _G.C_Item.GetItemSubClassInfo = origSub
    _G.GetInventoryItemLink = origLink
  end)

  -- The keyring is left out of free space (emptySlotsByBag), so Phase6 gives its slots the keys' family itself; only
  -- the backpack's keyring: live retail's enum has a Keyring member (-1) and no keyring, and on the Classic clients
  -- -1 is the bank (keyring.md).
  it("Phase6_EnrichData gives the backpack keyring's empty slots the keys' glyph, and no other bag", function()
    const.EMPTY_SLOT_FAMILY_ICON_DEFAULT = "REAGENT"
    const.EMPTY_SLOT_FAMILY_ICON = { [256] = "KEY" }
    local origBackpack, origKeyring = const.BACKPACK_BAGS, _G.Enum.BagIndex.Keyring
    _G.Enum.BagIndex.Keyring = -1
    const.BACKPACK_BAGS = { [-1] = -1, [0] = 0 }
    local origIID = _G.C_Container.ContainerIDToInventoryID
    _G.C_Container.ContainerIDToInventoryID = function() return nil end
    local origSub = _G.C_Item.GetItemSubClassInfo
    _G.C_Item.GetItemSubClassInfo = function() return "Bag" end
    local origLink = _G.GetInventoryItemLink
    _G.GetInventoryItemLink = function() return nil end

    local function enrich(kind)
      local itemData = { ["-1_1"] = { bagid = -1, slotid = 1, slotkey = "-1_1", isItemEmpty = true, itemInfo = {} } }
      items:Phase6_EnrichData(addon:GetModule("Context"):New("TestKeyringGlyph"), kind, itemData, {})
      return itemData["-1_1"].itemInfo.emptySlotFamilyIcon
    end
    local backpack = enrich(const.BAG_KIND.BACKPACK)
    const.BACKPACK_BAGS = { [0] = 0 }
    local bank = enrich(const.BAG_KIND.BANK)

    const.BACKPACK_BAGS, _G.Enum.BagIndex.Keyring = origBackpack, origKeyring
    _G.C_Container.ContainerIDToInventoryID = origIID
    _G.C_Item.GetItemSubClassInfo = origSub
    _G.GetInventoryItemLink = origLink
    assert.are.equal("KEY", backpack)
    assert.is_nil(bank)
  end)
end)
