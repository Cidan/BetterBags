-- database_migration_spec.lua -- Tests targeting the Migrate() function directly.
-- This file does NOT stub Migrate() so we can test real migration logic.

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

addon.isRetail = true
addon.isClassic = false
addon.isBCC = false
addon.isCata = false
addon.isMists = false
addon.isAnniversary = false
addon.isMidnight = false
addon.tocVersion = 110000

-- Required globals
_G.Enum = _G.Enum or {}
_G.Enum.BankType = { Character = 1, Account = 2 }
_G.Enum.BagIndex = {
  Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4,
  ReagentBag = 5, Bank = -1, Reagentbank = -3,
  BankBag_1 = 6, BankBag_2 = 7, BankBag_3 = 8, BankBag_4 = 9,
  BankBag_5 = 10, BankBag_6 = 11, BankBag_7 = 12,
  Characterbanktab = 100, CharacterBankTab_1 = 101, CharacterBankTab_2 = 102,
  CharacterBankTab_3 = 103, CharacterBankTab_4 = 104, CharacterBankTab_5 = 105,
  CharacterBankTab_6 = 106,
  AccountBankTab_1 = 200, AccountBankTab_2 = 201, AccountBankTab_3 = 202,
  AccountBankTab_4 = 203, AccountBankTab_5 = 204,
}
_G.Enum.ItemQuality = {
  Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4,
  Legendary = 5, Artifact = 6, Heirloom = 7, WoWToken = 8,
  Good = 2, Standard = 1,
}
_G.Enum.ItemClass = { Tradegoods = 7 }
_G.Enum.InventoryType = {
  IndexHeadType = 1, IndexNeckType = 2, IndexShoulderType = 3,
  IndexBodyType = 4, IndexChestType = 5, IndexWaistType = 6,
  IndexLegsType = 7, IndexFeetType = 8, IndexWristType = 9,
  IndexHandType = 10, IndexFingerType = 11, IndexTrinketType = 12,
  IndexWeaponType = 13, IndexShieldType = 14, IndexRangedType = 15,
  IndexCloakType = 16, Index2HweaponType = 17, IndexTabardType = 18,
  IndexRobeType = 20, IndexWeaponmainhandType = 21,
  IndexWeaponoffhandType = 22, IndexHoldableType = 23,
  IndexThrownType = 25, IndexRangedrightType = 26,
}

_G.C_Item = _G.C_Item or {}
if not _G.C_Item.GetItemSubClassInfo then
  _G.C_Item.GetItemSubClassInfo = function() return "MockSubClass" end
end

-- Dependencies
LoadBetterBagsModule("core/context.lua")
LoadBetterBagsModule("core/events.lua")
LoadBetterBagsModule("util/serialization.lua")
LoadBetterBagsModule("util/query.lua")

addon:GetModule("Context")
local events = addon:GetModule("Events")
events:Init()

local debug = StubBetterBagsModule("Debug")
debug.Log = function() end
debug.Inspect = function() end

local L = StubBetterBagsModule("Localization")
L.data = {}
L.locale = "enUS"
function L:G(key) return key end

-- Set up Constants
local const = StubBetterBagsModule("Constants")
const.BAG_KIND = { BACKPACK = 0, BANK = 1, UNDEFINED = -1 }
const.GLOW_INTENSITY_HALO_THRESHOLD = 60
const.GLOW_INTENSITY_MAX = 100
const.GLOW_INTENSITY_DEFAULT = 60
const.BAG_VIEW = { UNDEFINED = 0, SECTION_GRID = 2, SECTION_ALL_BAGS = 4 }
const.SECTION_SORT_TYPE = { ALPHABETICALLY = 1, SIZE_DESCENDING = 2, SIZE_ASCENDING = 3 }
const.ITEM_SORT_TYPE = { ALPHABETICALLY_THEN_QUALITY = 1, QUALITY_THEN_ALPHABETICALLY = 2, ITEM_LEVEL = 3, EXPANSION = 4,
  SELL_PRICE_STACK = 5, SELL_PRICE_EACH = 6, UPGRADE_TRACK = 7 }
const.ITEM_ORDER_KEY = {
  QUALITY = "quality", NAME = "name", ITEM_LEVEL = "itemLevel", UPGRADE_TRACK = "upgradeTrack",
  EQUIPMENT_SLOT = "equipmentSlot", ITEM_TYPE = "itemType", EXPANSION = "expansion", COUNT = "count",
  SELL_PRICE_STACK = "sellPriceStack", SELL_PRICE_EACH = "sellPriceEach",
}
const.ITEM_ORDER_DEPTH = 3
const.DEFAULT_ITEM_ORDER = { "quality" }
const.GRID_COMPACT_STYLE = { NONE = 0, SIMPLE = 1, COMPACT = 2 }
const.SEARCH_CATEGORY_GROUP_BY = { NONE = 0, TYPE = 1, SUBTYPE = 2, EXPANSION = 3 }
const.FORM_LAYOUT = { TWO_COLUMN = 1, STACKED = 2 }
const.BINDING_SCOPE = {}
const.BINDING_MAP = {}

-- Minimal defaults (same as database_spec.lua)
const.DATABASE_DEFAULTS = {
  profile = {
    firstTimeMenu = true, enabled = true, enableBagFading = false,
    showBagButton = true, enableBankBag = true, showBankTabs = false,
    debug = false, inBagSearch = true, categorySell = false,
    showKeybindWarning = true, enterToMakeCategory = true,
    upgradeIconProvider = 'None', theme = 'Default',
    showFullSectionNames = { [0] = false, [1] = false },
    showAllFreeSpace = { [0] = false, [1] = false },
    glowIntensity = { [0] = 60, [1] = 60 },
    newItems = {
      [0] = { markRecentItems = true },
      [1] = { markRecentItems = true },
    },
    stacking = {
      [0] = { mergeStacks = true, mergeUnstackable = true, unmergeAtShop = true, dontMergePartial = false, dontMergeTransmog = false },
      [1] = { mergeStacks = true, mergeUnstackable = true, unmergeAtShop = true, dontMergePartial = false, dontMergeTransmog = false },
    },
    itemLevel = {
      [0] = { enabled = true, color = true },
      [1] = { enabled = true, color = true },
    },
    itemLevelColor = {
      maxItemLevelByCharacter = {},
      colors = {
        low = { red = 0.62, green = 0.62, blue = 0.62, alpha = 1 },
        mid = { red = 1, green = 1, blue = 1, alpha = 1 },
        high = { red = 0, green = 0.55, blue = 0.87, alpha = 1 },
        max = { red = 1, green = 0.5, blue = 0, alpha = 1 },
      }
    },
    positions = { [0] = {}, [1] = {} },
    anchorPositions = { [0] = {}, [1] = {} },
    anchorState = { [0] = { enabled = false, shown = false }, [1] = { enabled = false, shown = false } },
    nextSectionSort = { [0] = { [2] = 2, [4] = 2 }, [1] = { [2] = 2, [4] = 2 } },
    nextSizeOptions = {
      [0] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true },
      [1] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true },
      [2] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true },
      [-1] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = false },
    },
    sectionSort = { [0] = { [1] = 1, [2] = 1, [3] = 1, [4] = 1 }, [1] = { [1] = 1, [2] = 1, [3] = 1, [4] = 1 } },
    itemOrder = {},
    customSectionSort = { [0] = {}, [1] = {} },
    size = {
      [1] = {
        [0] = { columnCount = 15, itemsPerRow = 15, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
        [1] = { columnCount = 1, itemsPerRow = 15, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
      },
      [2] = {
        [0] = { columnCount = 2, itemsPerRow = 7, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
        [1] = { columnCount = 2, itemsPerRow = 7, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
      },
      [3] = {
        [0] = { columnCount = 1, itemsPerRow = 15, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
        [1] = { columnCount = 5, itemsPerRow = 5, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
      },
      [4] = {
        [0] = { columnCount = 1, itemsPerRow = 15, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
        [1] = { columnCount = 1, itemsPerRow = 15, scale = 100, width = 700, height = 500, opacity = 89, sizeMode = "content" },
      },
    },
    views = { [0] = 2, [1] = 2 },
    previousViews = { [0] = 2, [1] = 2 },
    categoryOptions = {}, customCategoryFilters = {}, ephemeralCategoryFilters = {}, customCategoryIndex = {},
    categoryFilters = {
      [0] = { Type = true, Subtype = false, Expansion = false, TradeSkill = false, RecentItems = true, GearSet = true, EquipmentLocation = true },
      [1] = { Type = true, Subtype = false, Expansion = false, TradeSkill = false, RecentItems = true, GearSet = true, EquipmentLocation = true },
    },
    lockedItems = {},
    newItemTime = 300,
    groups = { [0] = { [1] = { id = 1, name = "Backpack", order = 1, kind = 0, isDefault = true } }, [1] = {} },
    groupCounter = { [0] = 1, [1] = 0 },
    categoryToGroup = { [0] = {}, [1] = {} },
    activeGroup = { [0] = 1, [1] = 1 },
    groupsEnabled = { [0] = true, [1] = true },
    __profileSystemMigrated = false,
  },
  char = {},
}

-- IMPORTANT: do NOT stub Migrate — we're testing it
ResetModuleStub("Database", "core/database.lua")
LoadBetterBagsModule("core/database.lua")
local DB = addon:GetModule("Database")

-- Initialize — Migrate() runs inside Init with valid defaults
DB:Init()

describe("Database Migration", function()

  -- ─── Bug: nil itemsPerRow crashes Migrate() ────────────────────────────────────

  -- BetterBags Next's Section Order was the classic bags' until it took a default of its own.
  describe("BetterBags Next's own section order", function()
    local GRID, ALL = const.BAG_VIEW.SECTION_GRID, const.BAG_VIEW.SECTION_ALL_BAGS

    it("carries over what a player chose, and takes the new default for what they did not", function()
      local profile = DB.data.profile
      profile.nextSectionSortSplit = nil
      profile.sectionSort[0][GRID] = const.SECTION_SORT_TYPE.SIZE_ASCENDING
      profile.sectionSort[1][GRID] = const.SECTION_SORT_TYPE.ALPHABETICALLY
      profile.nextSectionSort[0][GRID] = const.SECTION_SORT_TYPE.SIZE_DESCENDING
      profile.nextSectionSort[1][GRID] = const.SECTION_SORT_TYPE.SIZE_DESCENDING
      DB:Migrate()
      assert.are.equal(const.SECTION_SORT_TYPE.SIZE_ASCENDING, profile.nextSectionSort[0][GRID])
      assert.are.equal(const.SECTION_SORT_TYPE.SIZE_DESCENDING, profile.nextSectionSort[0][ALL])
      assert.are.equal(const.SECTION_SORT_TYPE.SIZE_DESCENDING, profile.nextSectionSort[1][GRID])
      assert.are.equal(const.SECTION_SORT_TYPE.SIZE_ASCENDING, profile.sectionSort[0][GRID], "the classic bags keep theirs")
    end)

    -- A new or reset profile has nothing to carry over; the player may choose before the next load.
    it("marks a new profile and a reset one as split, so a choice made before the next load stands", function()
      local start = DB:GetCurrentProfileName()
      DB:CreateProfile("Fresh Order")
      assert.is_true(DB.data.profile.nextSectionSortSplit)
      DB.data.profile.nextSectionSortSplit = nil
      DB:ResetCurrentProfile()
      assert.is_true(DB.data.profile.nextSectionSortSplit)
      DB:SwitchToProfile(start)
      DB.data:DeleteProfile("Fresh Order", true)
    end)

    it("carries over what a profile copied here chose, before it was ever loaded", function()
      local start = DB:GetCurrentProfileName()
      DB:CreateProfile("Copy Target")
      DB.data.sv.profiles["Old Order"] = { sectionSort = { [0] = { [GRID] = const.SECTION_SORT_TYPE.SIZE_ASCENDING } } }
      DB:CopyFromProfile("Old Order")
      assert.are.equal(const.SECTION_SORT_TYPE.SIZE_ASCENDING, DB.data.profile.nextSectionSort[0][GRID])
      assert.is_true(DB.data.profile.nextSectionSortSplit)
      DB:SwitchToProfile(start)
      DB.data:DeleteProfile("Copy Target", true)
      DB.data:DeleteProfile("Old Order", true)
    end)

    it("carries it over once, so what the player sets afterwards stands", function()
      local profile = DB.data.profile
      profile.nextSectionSortSplit = nil
      profile.sectionSort[0][GRID] = const.SECTION_SORT_TYPE.SIZE_ASCENDING
      DB:Migrate()
      profile.nextSectionSort[0][GRID] = const.SECTION_SORT_TYPE.ALPHABETICALLY
      DB:Migrate()
      assert.are.equal(const.SECTION_SORT_TYPE.ALPHABETICALLY, profile.nextSectionSort[0][GRID])
      profile.sectionSort[0][GRID] = const.SECTION_SORT_TYPE.ALPHABETICALLY
    end)
  end)

  -- Issue #108: an Item Order was one of seven orders (profile.itemSort, const.ITEM_SORT_TYPE) until an order was the
  -- keys it sorts by; each becomes the keys it sorted by, so every bag keeps the order it had.
  describe("item orders made of keys", function()
    local GRID, ALL = const.BAG_VIEW.SECTION_GRID, const.BAG_VIEW.SECTION_ALL_BAGS
    local TYPE = const.ITEM_SORT_TYPE

    after_each(function()
      DB.data.profile.itemSort = nil
      DB.data.profile.itemOrder = {}
    end)

    it("gives each bag in each view the keys its order sorted by, and drops the old order", function()
      local profile = DB.data.profile
      profile.itemSort = {
        [0] = { [GRID] = TYPE.ALPHABETICALLY_THEN_QUALITY, [ALL] = TYPE.QUALITY_THEN_ALPHABETICALLY },
        [1] = { [GRID] = TYPE.ITEM_LEVEL, [ALL] = TYPE.EXPANSION },
        [2] = { [GRID] = TYPE.SELL_PRICE_STACK, [ALL] = TYPE.SELL_PRICE_EACH },
        [-1] = { [GRID] = TYPE.UPGRADE_TRACK },
      }
      DB:Migrate()
      assert.are.same({ "name", "quality" }, DB:GetItemOrder(0, GRID))
      assert.are.same({ "quality" }, DB:GetItemOrder(0, ALL))
      assert.are.same({ "itemLevel" }, DB:GetItemOrder(1, GRID))
      assert.are.same({ "expansion" }, DB:GetItemOrder(1, ALL))
      assert.are.same({ "sellPriceStack" }, DB:GetItemOrder(2, GRID))
      assert.are.same({ "sellPriceEach" }, DB:GetItemOrder(2, ALL))
      assert.are.same({ "upgradeTrack", "itemLevel" }, DB:GetItemOrder(-1, GRID))
      assert.is_nil(profile.itemSort)
    end)

    -- An order at its old default (Quality) was never saved (AceDB strips it at logout): it is the default still.
    it("leaves an order never chosen at the default, Quality", function()
      DB.data.profile.itemSort = { [0] = { [GRID] = TYPE.ITEM_LEVEL } }
      DB:Migrate()
      assert.are.same({ "quality" }, DB:GetItemOrder(1, GRID))
      assert.are.same({ "quality" }, DB:GetItemOrder(0, ALL))
    end)

    it("keeps an order already made of keys", function()
      DB.data.profile.itemSort = { [0] = { [GRID] = TYPE.ITEM_LEVEL } }
      DB:SetItemOrder(0, GRID, { "count" })
      DB:Migrate()
      assert.are.same({ "count" }, DB:GetItemOrder(0, GRID))
      assert.is_nil(DB.data.profile.itemSort)
    end)

    it("turns the orders of a profile copied here, before it was ever loaded", function()
      local start = DB:GetCurrentProfileName()
      DB:CreateProfile("Copy Orders")
      DB.data.sv.profiles["Old Orders"] = { itemSort = { [0] = { [GRID] = TYPE.EXPANSION } } }
      DB:CopyFromProfile("Old Orders")
      assert.are.same({ "expansion" }, DB:GetItemOrder(0, GRID))
      assert.is_nil(DB.data.profile.itemSort)
      DB:SwitchToProfile(start)
      DB.data:DeleteProfile("Copy Orders", true)
      DB.data:DeleteProfile("Old Orders", true)
    end)
  end)

  -- BetterBags Next's Size tab sized every bag at once (Appearance > Size) until each bag had its own (its page's Size tab).
  -- Asked: "make sure that current user options translate to the option set for all bags (1 -> many should be the same as
  -- 1) -- defaults for all bags are the current defaults", and "the default for vendor is to have autosize off actually".
  describe("BetterBags Next's Size tab, one per bag", function()
    local KINDS = { 0, 1, 2, -1 }

    local function reset()
      for _, kind in ipairs(KINDS) do
        DB.data.profile.nextSizeOptions[kind] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false,
          autosize = kind ~= -1 }
      end
    end

    before_each(reset)
    after_each(reset)

    it("gives every bag, the vendor too, what the player chose for them all", function()
      local profile = DB.data.profile
      profile.nextIconScale, profile.nextBagScale = 120, 85
      profile.nextFitNamesWhileOpen, profile.nextAutosize = true, false
      DB:Migrate()
      for _, kind in ipairs(KINDS) do
        assert.are.same({ iconScale = 120, bagScale = 85, fitNamesWhileOpen = true, autosize = false },
          profile.nextSizeOptions[kind], kind)
      end
      for _, old in ipairs({ "nextIconScale", "nextBagScale", "nextFitNamesWhileOpen", "nextAutosize" }) do
        assert.is_nil(profile[old], old .. " dropped")
      end
    end)

    -- A setting at its default was never saved (AceDB strips it at logout) and cannot be told from one chosen: each bag
    -- takes its own default, the vendor's Autosize off.
    it("leaves each bag its own default where the player chose none, the vendor not autosized", function()
      local profile = DB.data.profile
      profile.nextIconScale, profile.nextAutosize = 100, true
      DB:Migrate()
      for _, kind in ipairs({ 0, 1, 2 }) do
        assert.are.same({ iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true },
          profile.nextSizeOptions[kind], kind)
      end
      assert.are.same({ iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = false },
        profile.nextSizeOptions[-1], "the vendor's")
      assert.is_nil(profile.nextIconScale)
      assert.is_nil(profile.nextAutosize)
    end)

    it("carries it over once, so what the player sets for a bag afterwards stands", function()
      local profile = DB.data.profile
      profile.nextIconScale = 120
      DB:Migrate()
      profile.nextSizeOptions[1].iconScale = 90
      DB:Migrate()
      assert.are.equal(90, profile.nextSizeOptions[1].iconScale)
      assert.are.equal(120, profile.nextSizeOptions[0].iconScale)
    end)

    -- Found by the bug review: the profile system's migration, later in the same load, switches a character still on
    -- its own profile to an existing Default, which may hold the old keys.
    it("gives the Default profile the load switches to what it chose for every bag", function()
      local start = DB:GetCurrentProfileName()
      local own = UnitName("player") .. " - " .. GetRealmName()
      DB.data:SetProfile(own)
      DB.data.profile.__profileSystemMigrated = false
      DB.data.sv.profiles["Default"] = { nextIconScale = 120, nextAutosize = false, __profileSystemMigrated = true }
      DB:Migrate()
      assert.are.equal("Default", DB:GetCurrentProfileName())
      for _, kind in ipairs(KINDS) do
        assert.are.equal(120, DB:GetNextIconScale(kind), kind)
        assert.is_false(DB:GetNextAutosize(kind), kind)
      end
      assert.is_nil(DB.data.profile.nextIconScale)
      DB:SetNextIconScale(1, 90)
      DB:Migrate()
      assert.are.equal(90, DB:GetNextIconScale(1), "what the player set for a bag since stands")
      DB.data:DeleteProfile(own, true)
      reset()
      DB:SwitchToProfile(start)
    end)

    it("carries over what a profile copied here chose, before it was ever loaded", function()
      local start = DB:GetCurrentProfileName()
      DB:CreateProfile("Size Target")
      DB.data.sv.profiles["Old Size"] = { nextBagScale = 70, nextAutosize = false }
      DB:CopyFromProfile("Old Size")
      for _, kind in ipairs(KINDS) do
        assert.are.equal(70, DB.data.profile.nextSizeOptions[kind].bagScale, kind)
        assert.is_false(DB.data.profile.nextSizeOptions[kind].autosize, kind)
        assert.are.equal(100, DB.data.profile.nextSizeOptions[kind].iconScale, kind)
      end
      assert.is_nil(DB.data.profile.nextBagScale)
      DB:SwitchToProfile(start)
      DB.data:DeleteProfile("Size Target", true)
      DB.data:DeleteProfile("Old Size", true)
    end)
  end)

  describe("size fix migration (line 1021)", function()

    it("handles nil itemsPerRow gracefully (no crash)", function()
      DB.data.profile.size[const.BAG_VIEW.SECTION_GRID][const.BAG_KIND.BACKPACK].itemsPerRow = nil

      -- With the fix: (nil and ...) → short-circuits to nil (falsy), no crash
      DB:Migrate()
      -- nil itemsPerRow is left alone; AceDB defaults will fill it from DATABASE_DEFAULTS
      assert.is_nil(DB.data.profile.size[const.BAG_VIEW.SECTION_GRID][const.BAG_KIND.BACKPACK].itemsPerRow)
    end)

    it("handles itemsPerRow = 0 correctly (not affected by the bug)", function()
      DB.data.profile.size[const.BAG_VIEW.SECTION_GRID][const.BAG_KIND.BACKPACK].itemsPerRow = 0
      -- 0 < 1 is true, so it should be fixed to 7 without error
      DB:Migrate()
      assert.are.equal(7, DB.data.profile.size[const.BAG_VIEW.SECTION_GRID][const.BAG_KIND.BACKPACK].itemsPerRow)
    end)

    it("handles itemsPerRow = 35 correctly", function()
      DB.data.profile.size[const.BAG_VIEW.SECTION_GRID][const.BAG_KIND.BANK].itemsPerRow = 35
      DB:Migrate()
      assert.are.equal(7, DB.data.profile.size[const.BAG_VIEW.SECTION_GRID][const.BAG_KIND.BANK].itemsPerRow)
    end)

    it("leaves valid itemsPerRow alone", function()
      local original = DB.data.profile.size[const.BAG_VIEW.SECTION_ALL_BAGS][const.BAG_KIND.BACKPACK].itemsPerRow
      DB:Migrate()
      assert.are.equal(original, DB.data.profile.size[const.BAG_VIEW.SECTION_ALL_BAGS][const.BAG_KIND.BACKPACK].itemsPerRow)
    end)
  end)

  describe("retail bank view persistence", function()
    it("preserves SECTION_ALL_BAGS view state across migration in retail", function()
      addon.isRetail = true
      DB.data.profile.views[const.BAG_KIND.BANK] = const.BAG_VIEW.SECTION_ALL_BAGS
      DB:Migrate()
      assert.are.equal(const.BAG_VIEW.SECTION_ALL_BAGS, DB.data.profile.views[const.BAG_KIND.BANK])
    end)
  end)

  describe("extra glowy boolean -> glow intensity migration", function()
    it("maps the old per-kind boolean to an intensity (true->100, false->60) and drops the old field", function()
      DB.data.profile.extraGlowyButtons = { [const.BAG_KIND.BACKPACK] = true, [const.BAG_KIND.BANK] = false }
      DB:Migrate()
      assert.equal(100, DB.data.profile.glowIntensity[const.BAG_KIND.BACKPACK])
      assert.equal(60, DB.data.profile.glowIntensity[const.BAG_KIND.BANK])
      assert.is_nil(DB.data.profile.extraGlowyButtons)
    end)

    it("leaves glowIntensity at its default when there is no legacy field", function()
      DB.data.profile.extraGlowyButtons = nil
      DB.data.profile.glowIntensity = { [const.BAG_KIND.BACKPACK] = 85, [const.BAG_KIND.BANK] = 60 }
      DB:Migrate()
      assert.equal(85, DB.data.profile.glowIntensity[const.BAG_KIND.BACKPACK])
      assert.equal(60, DB.data.profile.glowIntensity[const.BAG_KIND.BANK])
    end)
  end)

  -- The Moonlight themes were first released as MoonlightDark and MoonlightParchment; a
  -- profile that chose one keeps it under its new key.
  describe("renamed Moonlight theme keys", function()
    it("moves a saved Moonlight theme to its new key", function()
      for old, new in pairs({ MoonlightDark = "Dark", MoonlightParchment = "Parchment" }) do
        DB.data.profile.theme = old
        DB:Migrate()
        assert.are.equal(new, DB.data.profile.theme, old)
      end
    end)

    it("leaves every other saved theme alone", function()
      for _, key in ipairs({ "Default", "SimpleDark", "Dark", "elvui", "SomeoneElsesTheme" }) do
        DB.data.profile.theme = key
        DB:Migrate()
        assert.are.equal(key, DB.data.profile.theme)
      end
    end)
  end)

  -- Removed settings: their saved state is dropped from every profile.
  describe("removed settings", function()
    -- Category automation sells everything in waves now (asked): the 12-item limit setting is gone.
    it("drops the retired autoSellLimit setting", function()
      DB.data.profile.autoSellLimit = false
      DB:Migrate()
      assert.is_nil(DB.data.profile.autoSellLimit)
    end)

    it("drops the saved collapsedSections table", function()
      DB.data.profile.collapsedSections = { [const.BAG_KIND.BACKPACK] = { Junk = true }, [const.BAG_KIND.BANK] = {} }
      DB:Migrate()
      assert.is_nil(DB.data.profile.collapsedSections)
    end)
  end)

  describe("default Warbank group gating (no warbank on Forever)", function()
    local savedHasWarbank

    before_each(function()
      savedHasWarbank = addon.hasWarbank
      -- Reset the bank groups so Migrate() re-seeds the defaults from scratch.
      DB.data.profile.groups[const.BAG_KIND.BANK] = {}
      DB.data.profile.groupCounter[const.BAG_KIND.BANK] = 0
      DB.data.profile.activeGroup[const.BAG_KIND.BANK] = nil
    end)

    after_each(function()
      addon.hasWarbank = savedHasWarbank
    end)

    local function defaultGroupOfType(bankType)
      for _, g in pairs(DB.data.profile.groups[const.BAG_KIND.BANK]) do
        if g.isDefault and g.bankType == bankType then return true end
      end
      return false
    end

    it("creates a default Warbank group when the client has a warbank", function()
      addon.hasWarbank = true
      DB:Migrate()
      assert.is_true(defaultGroupOfType(Enum.BankType.Account))
      assert.is_true(defaultGroupOfType(Enum.BankType.Character))
    end)

    it("creates only the Character bank group when the client has no warbank (Forever)", function()
      addon.hasWarbank = false
      DB:Migrate()
      assert.is_false(defaultGroupOfType(Enum.BankType.Account))
      assert.is_true(defaultGroupOfType(Enum.BankType.Character))
    end)
  end)

  -- Issue #1107: Migrate runs on every load, and used to drop every pin whose category is
  -- neither custom nor persisted-ephemeral: every built-in category ("Armor", "Junk").
  describe("pinned categories across a load", function()
    it("keeps the pinned order of built-in and custom categories", function()
      local profile = DB.data.profile
      profile.customCategoryFilters = { Midnight = { name = "Midnight", itemList = {} } }
      profile.ephemeralCategoryFilters = {}
      profile.customSectionSort = {
        [const.BAG_KIND.BACKPACK] = { Armor = 1, Junk = 2, Midnight = 3 },
        [const.BAG_KIND.BANK] = { Reagent = 1 },
      }
      DB:Migrate()
      assert.are.same({ Armor = 1, Junk = 2, Midnight = 3 }, profile.customSectionSort[const.BAG_KIND.BACKPACK])
      assert.are.same({ Reagent = 1 }, profile.customSectionSort[const.BAG_KIND.BANK])
    end)
  end)

  -- Issue #183: GetCategory no longer repeats a subtype equal to its type, so "Quest - Quest"
  -- is now "Quest". Settings saved under the old name follow the category to its new name.
  describe("category names that repeated their item type", function()
    local profile

    before_each(function()
      profile = DB.data.profile
      profile.categoryOptions = {}
      profile.customCategoryFilters = {}
      profile.ephemeralCategoryFilters = {}
      profile.categoryToGroup = { [const.BAG_KIND.BACKPACK] = {}, [const.BAG_KIND.BANK] = {} }
      profile.customSectionSort = { [const.BAG_KIND.BACKPACK] = {}, [const.BAG_KIND.BANK] = {} }
    end)

    it("moves the pinned order to the new name", function()
      profile.customSectionSort[const.BAG_KIND.BACKPACK] = { ["Quest - Quest"] = 4, Armor = 1 }
      profile.customSectionSort[const.BAG_KIND.BANK] = { ["Key - Key"] = 2 }
      DB:Migrate()
      assert.are.same({ Quest = 4, Armor = 1 }, profile.customSectionSort[const.BAG_KIND.BACKPACK])
      assert.are.same({ Key = 2 }, profile.customSectionSort[const.BAG_KIND.BANK])
    end)

    it("moves group assignments, including the per-bank-type ones", function()
      profile.categoryToGroup[const.BAG_KIND.BACKPACK]["Quest - Quest"] = 2
      profile.categoryToGroup[const.BAG_KIND.BANK][Enum.BankType.Character] = { ["Key - Key - Classic"] = 3 }
      DB:Migrate()
      assert.are.equal(2, profile.categoryToGroup[const.BAG_KIND.BACKPACK]["Quest"])
      assert.is_nil(profile.categoryToGroup[const.BAG_KIND.BACKPACK]["Quest - Quest"])
      local character = profile.categoryToGroup[const.BAG_KIND.BANK][Enum.BankType.Character]
      assert.are.equal(3, character["Key - Classic"])
      assert.is_nil(character["Key - Key - Classic"])
    end)

    it("skips legacy group assignments saved outside the bag kinds", function()
      -- Profiles from before groups were split by bag kind keep name = group entries at the
      -- top level, next to the per-kind tables; nothing reads them.
      profile.categoryToGroup["Quest - Quest"] = 3
      assert.has_no.errors(function() DB:Migrate() end)
      assert.are.equal(3, profile.categoryToGroup["Quest - Quest"])
    end)

    it("keeps a setting already saved under the new name", function()
      profile.customSectionSort[const.BAG_KIND.BACKPACK] = { Quest = 1, ["Quest - Quest"] = 2 }
      DB:Migrate()
      assert.are.same({ Quest = 1 }, profile.customSectionSort[const.BAG_KIND.BACKPACK])
    end)

    it("leaves other names and custom categories alone", function()
      profile.customSectionSort[const.BAG_KIND.BACKPACK] = { ["Weapon - One-Handed Swords"] = 1, ["Loot - Loot"] = 2 }
      profile.customCategoryFilters["Loot - Loot"] = { name = "Loot - Loot", itemList = {} }
      profile.ephemeralCategoryFilters["Gear - Gear"] = { name = "Gear - Gear", dynamic = true }
      profile.categoryToGroup[const.BAG_KIND.BACKPACK]["Gear - Gear"] = 2
      DB:Migrate()
      assert.are.same({ ["Weapon - One-Handed Swords"] = 1, ["Loot - Loot"] = 2 },
        profile.customSectionSort[const.BAG_KIND.BACKPACK])
      assert.are.equal(2, profile.categoryToGroup[const.BAG_KIND.BACKPACK]["Gear - Gear"])
      assert.is_nil(profile.categoryToGroup[const.BAG_KIND.BACKPACK]["Gear"])
    end)
  end)

  -- Categories are one kind (a rule, items placed by hand, or both), defined once and applied to each
  -- bag (category-lifecycle.md §6). Every load (and every import) brings saved categories to that
  -- shape; the cases come from real profiles (test.lua).
  -- AND binds tighter than OR (docs/vendor-compat.md, "Decisions"). Saved rules were written when
  -- they had one precedence and grouped left to right; each profile's are rewritten once to keep
  -- their meaning, and the profile records it (searchRuleVersion).
  describe("search rules written before AND bound tighter than OR", function()
    local profile, QueryParser

    local function rule(name)
      local f = profile.customCategoryFilters[name]
      return f.searchCategory and f.searchCategory.query
    end

    before_each(function()
      QueryParser = addon:GetModule("QueryParser")
      profile = DB.data.profile
      profile.searchRuleVersion = nil
      profile.customCategoryFilters = {
        Mixed = { name = "Mixed", itemList = {}, searchCategory = { query = "type = armor OR type = weapon AND ilvl > 200" } },
        Plain = { name = "Plain", itemList = {}, searchCategory = { query = "tradeskill AND (exp = tww)" } },
        Listed = { name = "Listed", itemList = { [5] = true } },
      }
      profile.customCategoryIndex = { [5] = "Listed" }
    end)

    it("rewrites a rule that mixes them, keeping its meaning, and leaves the others alone", function()
      DB:Migrate()
      assert.are.equal("(type = armor OR type = weapon) AND ilvl > 200", rule("Mixed"))
      assert.are.equal("tradeskill AND (exp = tww)", rule("Plain"))
      assert.is_nil(rule("Listed"))
      assert.are.equal(QueryParser.VERSION, profile.searchRuleVersion)
    end)

    it("does it once: a rule written afterwards keeps the precedence it was written for", function()
      DB:Migrate()
      profile.customCategoryFilters.Mixed.searchCategory.query = "a OR b AND c"
      DB:Migrate()
      assert.are.equal("a OR b AND c", rule("Mixed"))
    end)

    it("leaves a profile already on the current version alone", function()
      profile.searchRuleVersion = QueryParser.VERSION
      DB:Migrate()
      assert.are.equal("type = armor OR type = weapon AND ilvl > 200", rule("Mixed"))
    end)

    -- A new or reset profile has no old rules; the player may write some before the next load.
    it("marks a new profile and a reset one as current", function()
      local start = DB:GetCurrentProfileName()
      DB:CreateProfile("Fresh Rules")
      assert.are.equal(QueryParser.VERSION, DB.data.profile.searchRuleVersion)
      DB.data.profile.searchRuleVersion = nil
      DB:ResetCurrentProfile()
      assert.are.equal(QueryParser.VERSION, DB.data.profile.searchRuleVersion)
      DB:SwitchToProfile(start)
      DB.data:DeleteProfile("Fresh Rules", true)
    end)

    it("rewrites the rules of an old profile copied into this one", function()
      DB.data.sv.profiles["Old Rules"] = {
        customCategoryFilters = { Old = { name = "Old", itemList = {}, searchCategory = { query = "a OR b AND c" } } },
      }
      profile.searchRuleVersion = QueryParser.VERSION
      DB:CopyFromProfile("Old Rules")
      profile = DB.data.profile
      assert.are.equal("(a OR b) AND c", rule("Old"))
      assert.are.equal(QueryParser.VERSION, profile.searchRuleVersion)
      DB.data.sv.profiles["Old Rules"] = nil
    end)
  end)

  describe("unified categories", function()
    local profile

    before_each(function()
      const.BAG_KIND.GUILD = 2
      profile = DB.data.profile
      profile.customCategoryFilters = {}
      profile.ephemeralCategoryFilters = {}
      profile.customCategoryIndex = {}
    end)

    after_each(function()
      const.BAG_KIND.GUILD = nil
    end)

    it("applies every category to every bag the same way: a bag it does not name, it is used in", function()
      profile.customCategoryFilters = {
        Mats = { name = "Mats", itemList = {}, enabled = { [0] = true, [1] = false } },
        Gems = { name = "Gems", itemList = {} },
        Old = { name = "Old", itemList = {}, enabled = false },
      }
      profile.ephemeralCategoryFilters = { Openable = { name = "Openable", dynamic = true, enabled = { [0] = false } } }
      DB:Migrate()
      assert.are.same({ [0] = true, [1] = false, [2] = true }, profile.customCategoryFilters.Mats.enabled)
      assert.are.same({ [0] = true, [1] = true, [2] = true }, profile.customCategoryFilters.Gems.enabled)
      assert.are.same({ [0] = false, [1] = false, [2] = false }, profile.customCategoryFilters.Old.enabled,
        "a category saved off everywhere stays off everywhere")
      assert.are.same({ [0] = false, [1] = true, [2] = true }, profile.ephemeralCategoryFilters.Openable.enabled)
    end)

    it("gives every category an item list, and no rule for an empty search", function()
      profile.customCategoryFilters = {
        Test1 = { name = "Test1" },
        Blank = { name = "Blank", itemList = {}, searchCategory = { query = "   " } },
        Kept = { name = "Kept", itemList = {}, searchCategory = { query = "type = armor" } },
      }
      DB:Migrate()
      assert.are.same({}, profile.customCategoryFilters.Test1.itemList)
      assert.is_true(profile.customCategoryFilters.Test1.save, "a saved category says so")
      assert.is_nil(profile.customCategoryFilters.Blank.searchCategory)
      assert.are.same({ query = "type = armor" }, profile.customCategoryFilters.Kept.searchCategory)
    end)

    it("makes group by the category's own, from the rule or a clause left in its search", function()
      profile.customCategoryFilters = {
        Midnight = { name = "Midnight", itemList = {}, searchCategory = { query = "exp = mid", groupBy = 1 } },
        Clause = { name = "Clause", itemList = {}, searchCategory = { query = "type = armor group by Subtype" } },
        Only = { name = "Only", itemList = { [5] = true }, searchCategory = { query = "group by expansion" } },
        Word = { name = "Word", itemList = {}, searchCategory = { query = "name = regroup by type" } },
      }
      DB:Migrate()
      local f = profile.customCategoryFilters
      assert.are.equal(1, f.Midnight.groupBy)
      assert.are.same({ query = "exp = mid" }, f.Midnight.searchCategory)
      assert.are.equal(2, f.Clause.groupBy)
      assert.are.same({ query = "type = armor" }, f.Clause.searchCategory)
      assert.are.equal(3, f.Only.groupBy, "grouping items placed by hand, with no search")
      assert.is_nil(f.Only.searchCategory)
      assert.is_nil(f.Word.groupBy, "a word ending in group is not a clause")
      assert.are.same({ query = "name = regroup by type" }, f.Word.searchCategory)
    end)

    -- Asked (issue #1278): a category made from a Blizzard category never groups, "including on search strings! we just
    -- ignore the group clause".
    it("drops a group by clause from a category made from a Blizzard category, without grouping it", function()
      profile.customCategoryFilters = {
        Junk = { name = "Junk", itemList = {}, blizzard = true, searchCategory = { query = "rarity = poor group by type" } },
        Only = { name = "Only", itemList = {}, blizzard = true, searchCategory = { query = "group by expansion" } },
      }
      DB:Migrate()
      local f = profile.customCategoryFilters
      assert.are.same({ query = "rarity = poor" }, f.Junk.searchCategory)
      assert.is_nil(f.Junk.groupBy)
      assert.is_nil(f.Only.searchCategory)
      assert.is_nil(f.Only.groupBy)
    end)

    -- Found by the bug review: a plugin may still pass group by where it was, in the rule (searchCategory.groupBy); a
    -- category made from a Blizzard category must not take it back at the next load.
    it("never gives a category made from a Blizzard category the group by left in its rule", function()
      profile.customCategoryFilters = {
        Junk = { name = "Junk", itemList = {}, blizzard = true, searchCategory = { query = "x", groupBy = 1 } },
      }
      DB:Migrate()
      assert.is_nil(profile.customCategoryFilters.Junk.groupBy)
      assert.are.same({ query = "x" }, profile.customCategoryFilters.Junk.searchCategory)
    end)

    it("files every listed item where its list says, as the real profiles needed", function()
      profile.customCategoryFilters = {
        Midnight = { name = "Midnight", itemList = { [202395] = true }, priority = 2 },
        Test = { name = "Test", itemList = { [58259] = true } },
      }
      -- Default: Midnight listed 202395 with no index entry; Not Max Level: 58259 indexed to "ddd", gone.
      profile.customCategoryIndex = { [58259] = "ddd", [777] = "Test" }
      DB:Migrate()
      assert.are.same({ [202395] = "Midnight", [58259] = "Test" }, profile.customCategoryIndex)
    end)

    it("keeps an item listed twice in one category: the one its index names, else the lowest priority", function()
      profile.customCategoryFilters = {
        A = { name = "A", itemList = { [1] = true, [2] = true, [3] = true }, priority = 5 },
        B = { name = "B", itemList = { [1] = true, [2] = true, [3] = true }, priority = 2 },
        C = { name = "C", itemList = { [3] = true }, priority = 2 },
      }
      profile.customCategoryIndex = { [1] = "A" }
      DB:Migrate()
      local f = profile.customCategoryFilters
      assert.are.same({ [1] = "A", [2] = "B", [3] = "B" }, profile.customCategoryIndex,
        "the index's, else the lowest priority, else the first name")
      assert.are.same({ [1] = true }, f.A.itemList)
      assert.are.same({ [2] = true, [3] = true }, f.B.itemList)
      assert.are.same({}, f.C.itemList)
    end)

    -- A category's own item order (issue #108) is a list of the keys BetterBags has, each once, at most three.
    it("keeps a category's own item order only of keys BetterBags has", function()
      profile.customCategoryFilters = {
        Gear = { name = "Gear", itemList = {}, itemOrder = { "itemLevel", "nope", "itemLevel", "name" } },
        Mats = { name = "Mats", itemList = {}, itemOrder = {} },
      }
      profile.ephemeralCategoryFilters = { Openable = { name = "Openable", itemList = {}, itemOrder = { "count" } } }
      DB:Migrate()
      assert.are.same({ "itemLevel", "name" }, profile.customCategoryFilters.Gear.itemOrder)
      assert.is_nil(profile.customCategoryFilters.Mats.itemOrder)
      assert.are.same({ "count" }, profile.ephemeralCategoryFilters.Openable.itemOrder)
    end)

    it("drops what hiding sections saved: no section is hidden any more", function()
      profile.categoryOptions = { Junk = { shown = false } }
      DB:Migrate()
      assert.is_nil(profile.categoryOptions)
    end)

    -- Asked: "remove the ability to chain windows entirely", and the title ribbon with it ("ditch the 'spike' that comes
    -- out from the side"). The full size bags' slide came back (#1417: "just for docked windows, the mechanism to click
    -- and slide them over to the other side of the screen"): its saved layout stays, on every load.
    it("drops the small chain layout and the Braid, Title Ribbon and Title Shimmer switches saved, and keeps the full size layout and the others", function()
      profile.nextChain = "left"
      profile.nextSmallChain = "backpack"
      profile.nextAnimation = { braid = false, ribbon = false, shimmer = false, sparkles = false }
      DB:Migrate()
      assert.are.equal("left", rawget(profile, "nextChain"))
      assert.is_nil(rawget(profile, "nextSmallChain"))
      assert.are.same({ sparkles = false }, profile.nextAnimation)
      DB:Migrate()
      assert.are.equal("left", rawget(profile, "nextChain"), "a second load")
      profile.nextAnimation = nil
      profile.nextChain = nil
    end)

    it("changes nothing a second time", function()
      profile.customCategoryFilters = {
        Midnight = { name = "Midnight", itemList = { [202395] = true }, searchCategory = { query = "x group by type" } },
      }
      DB:Migrate()
      local first = DB:GetAllItemCategories().Midnight
      local copy = { enabled = {}, itemList = {} }
      for k, v in pairs(first.enabled) do copy.enabled[k] = v end
      DB:Migrate()
      assert.are.same(copy.enabled, first.enabled)
      assert.are.same({ query = "x" }, first.searchCategory)
      assert.are.equal(1, first.groupBy)
    end)
  end)
end)
