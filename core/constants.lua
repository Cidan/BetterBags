---@diagnostic disable: duplicate-set-field,duplicate-doc-field,duplicate-doc-alias
local addonName = ... ---@type string
---@class BetterBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Localization: AceModule
local L = addon:GetModule('Localization')

---@class Constants: AceModule
local const = addon:NewModule('Constants')

---@class AnchorState
---@field enabled boolean
---@field shown boolean
---@field staticPoint? string

-- WoW: Forever (codename Camelot) is a mainline retail fork and runs the retail code
-- paths. Builds before 1.60.1 (70170) report WOW_PROJECT_MAINLINE. From 70170 on,
-- Blizzard_ProjectConstants/Camelot/ProjectConstants.lua sets WOW_PROJECT_ID to
-- WOW_PROJECT_CAMELOT (18), a global that only exists on the camelot game type.
local isCamelotProject = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

-- Constants for detecting WoW version.
addon.isRetail = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or isCamelotProject
addon.isClassic = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
addon.isBCC = WOW_PROJECT_ID == WOW_PROJECT_BURNING_CRUSADE_CLASSIC
addon.isCata = WOW_PROJECT_ID == WOW_PROJECT_CATACLYSM_CLASSIC
addon.isMists = WOW_PROJECT_ID == WOW_PROJECT_MISTS_CLASSIC
addon.isAnniversary = WOW_PROJECT_ID == 5

-- addon.isForever is set by core/forever.lua, which is listed only in
-- BetterBags_Camelot.toc and loads before this file; that is the only signal on
-- pre-70170 builds, where the project ID is indistinguishable from live retail. The
-- Camelot project ID is also honored. Normalize to a boolean here so every downstream
-- consumer can treat it as a plain flag.
addon.isForever = addon.isForever == true or isCamelotProject

-- Whether the client has an Account bank (Warbank / Warband bank). It exists on
-- live retail but NOT on WoW: Forever (Camelot), which is a retail fork that
-- ships no warbank even though its Enum.BagIndex still declares AccountBankTab_N
-- members. Every warbank-specific path gates on this predicate; the account bag
-- tables below are also built only when it is true, so table-driven warbank sites
-- (data sweep, tab slots panel, quickfind) go inert on Forever with no per-site branch.
addon.hasWarbank = addon.isRetail and not addon.isForever

-- Get the interface/TOC version for patch-specific feature gating
-- Format: 110207 for patch 11.0.207, 120000 for 12.0.0 (Midnight), etc.
local _, _, _, tocVersion = GetBuildInfo()
addon.tocVersion = tocVersion

-- Helper to check if we're running Midnight (12.x) or later
addon.isMidnight = addon.isRetail and tocVersion >= 120000

-- Whether the client has a guild bank. Blizzard defines GuildBankFrame_LoadUI where it does: the
-- guild bank's bootstrap file on retail and WoW: Forever (Blizzard_GuildBankUI_Bootstrap.lua), the
-- TBC, Wrath, Cata and Mists UIParent on Classic; never on Classic Era, whose game type loads none
-- of them (guild-bank.md §1).
addon.hasGuildBank = _G.GuildBankFrame_LoadUI ~= nil

---@enum BagKind
const.BAG_KIND = {
  UNDEFINED = -1,
  BACKPACK = 0,
  BANK = 1,
  -- The guild bank, read only by BetterBags Next (guild-bank.md).
  GUILD = 2,
}

-- enumerateBagIndices walks contiguous Enum.BagIndex members named
-- "<prefix>1", "<prefix>2", ... and returns their values in order, stopping at
-- the first missing index. Live retail exposes CharacterBankTab_1..6 and
-- AccountBankTab_1..5; WoW: Forever (codename Camelot) exposes _1..9 for both.
-- Probing the enum keeps every derived bank table correctly sized on any client
-- without hard-coding the tab count, so the retail bank paths adapt to Camelot's
-- 9+9 tabs automatically (and to any future tab additions on either client).
local function enumerateBagIndices(prefix)
  local ids = {}
  local n = 1
  while Enum.BagIndex[prefix .. n] ~= nil do
    ids[#ids + 1] = Enum.BagIndex[prefix .. n]
    n = n + 1
  end
  return ids
end

if addon.isRetail then
  -- BankTab is an enum for the different bank tabs.
  ---@enum BankTab
  const.BANK_TAB = {
    [Enum.BagIndex.Characterbanktab] = Enum.BagIndex.Characterbanktab,
  }
  for _, id in ipairs(enumerateBagIndices("CharacterBankTab_")) do
    const.BANK_TAB[id] = id
  end
  for _, id in ipairs(enumerateBagIndices("AccountBankTab_")) do
    const.BANK_TAB[id] = id
  end
  -- Named aliases used as context markers by UpdateFreeSlots to distinguish
  -- character bank from account bank (warbank) mode. The retail BANK_TAB table
  -- uses integer enum keys only, so these named keys are required for the
  -- ctx:Set("bagid", ...) calls in RefreshBags to produce non-nil values.
  const.BANK_TAB.BANK = Enum.BagIndex.Characterbanktab
  const.BANK_TAB.ACCOUNT_BANK_1 = Enum.BagIndex.AccountBankTab_1
else
  -- BankTab is an enum for the different bank tabs.
  ---@enum BankTab
  const.BANK_TAB = {
    BANK = Enum.BagIndex.Bank,
    REAGENT = Enum.BagIndex.Reagentbank,
    ACCOUNT_BANK_1 = Enum.BagIndex.AccountBankTab_1,
    ACCOUNT_BANK_2 = Enum.BagIndex.AccountBankTab_2,
    ACCOUNT_BANK_3 = Enum.BagIndex.AccountBankTab_3,
    ACCOUNT_BANK_4 = Enum.BagIndex.AccountBankTab_4,
    ACCOUNT_BANK_5 = Enum.BagIndex.AccountBankTab_5,
  }
end
---@enum MovementFlowType
const.MOVEMENT_FLOW = {
  UNDEFINED = -1,
  BANK = 0,
  WARBANK = 2,
  SENDMAIL = 3,
  TRADE = 4,
  NPCSHOP = 5
}

---@enum BindingScope  -- similar. but distinct from ItemBind
const.BINDING_SCOPE = {
  UNKNOWN = -1,
  NONBINDING = 0,
  BOUND = 1,
  BOE = 2,
  BOU = 3,
  QUEST = 4,
  SOULBOUND = 5,
  REFUNDABLE = 6,
  ACCOUNT = 7,
  BNET = 8,
  WUE = 9,
}

---@class BindingMap
---@type table<number, string>
const.BINDING_MAP = {
  [const.BINDING_SCOPE.UNKNOWN] = "",
  [const.BINDING_SCOPE.NONBINDING] = "nonbinding",
  [const.BINDING_SCOPE.BOUND] = "",
  [const.BINDING_SCOPE.BOE] = "boe",
  [const.BINDING_SCOPE.BOU] = "bou",
  [const.BINDING_SCOPE.QUEST] = "quest",
  [const.BINDING_SCOPE.SOULBOUND] = "soulbound",
  [const.BINDING_SCOPE.REFUNDABLE] = "refundable",
  [const.BINDING_SCOPE.ACCOUNT] = "warbound",
  [const.BINDING_SCOPE.BNET] = "bnet",
  [const.BINDING_SCOPE.WUE] = "wue",
}

if addon.isRetail then
  -- BANK_BAGS carries the main Characterbanktab container plus every character
  -- bank tab; BANK_ONLY_BAGS / _LIST are the tabs alone (see enumerateBagIndices).
  const.BANK_BAGS = {
    [Enum.BagIndex.Characterbanktab] = Enum.BagIndex.Characterbanktab,
  }
  const.BANK_ONLY_BAGS = {}
  const.BANK_ONLY_BAGS_LIST = {}
  for _, id in ipairs(enumerateBagIndices("CharacterBankTab_")) do
    const.BANK_BAGS[id] = id
    const.BANK_ONLY_BAGS[id] = id
    const.BANK_ONLY_BAGS_LIST[#const.BANK_ONLY_BAGS_LIST + 1] = id
  end
else
-- BANK_BAGS contains all the bags that are part of the bank, including
-- the main bank view.
  const.BANK_BAGS = {
    [Enum.BagIndex.Bank] = Enum.BagIndex.Bank,
    [Enum.BagIndex.BankBag_1] = Enum.BagIndex.BankBag_1,
    [Enum.BagIndex.BankBag_2] = Enum.BagIndex.BankBag_2,
    [Enum.BagIndex.BankBag_3] = Enum.BagIndex.BankBag_3,
    [Enum.BagIndex.BankBag_4] = Enum.BagIndex.BankBag_4,
    [Enum.BagIndex.BankBag_5] = Enum.BagIndex.BankBag_5,
    [Enum.BagIndex.BankBag_6] = Enum.BagIndex.BankBag_6,
    [Enum.BagIndex.BankBag_7] = Enum.BagIndex.BankBag_7,
  }
  const.BANK_ONLY_BAGS = {
    [Enum.BagIndex.BankBag_1] = Enum.BagIndex.BankBag_1,
    [Enum.BagIndex.BankBag_2] = Enum.BagIndex.BankBag_2,
    [Enum.BagIndex.BankBag_3] = Enum.BagIndex.BankBag_3,
    [Enum.BagIndex.BankBag_4] = Enum.BagIndex.BankBag_4,
    [Enum.BagIndex.BankBag_5] = Enum.BagIndex.BankBag_5,
    [Enum.BagIndex.BankBag_6] = Enum.BagIndex.BankBag_6,
    [Enum.BagIndex.BankBag_7] = Enum.BagIndex.BankBag_7,
  }
  const.BANK_ONLY_BAGS_LIST = {
    Enum.BagIndex.BankBag_1,
    Enum.BagIndex.BankBag_2,
    Enum.BagIndex.BankBag_3,
    Enum.BagIndex.BankBag_4,
    Enum.BagIndex.BankBag_5,
    Enum.BagIndex.BankBag_6,
    Enum.BagIndex.BankBag_7,
  }
end

if addon.hasWarbank then
  -- ACCOUNT_BANK_BAGS is the account (warband) bank tabs, sized off the enum so
  -- Camelot's extra tabs are included automatically (see enumerateBagIndices).
  -- ACCOUNT_BANK_BAGS_LIST is the same tabs in tab-index order, the account-bank
  -- counterpart to BANK_ONLY_BAGS_LIST (consumed by the bank tab slots panel).
  const.ACCOUNT_BANK_BAGS = {}
  const.ACCOUNT_BANK_BAGS_LIST = {}
  for _, id in ipairs(enumerateBagIndices("AccountBankTab_")) do
    const.ACCOUNT_BANK_BAGS[id] = id
    const.ACCOUNT_BANK_BAGS_LIST[#const.ACCOUNT_BANK_BAGS_LIST + 1] = id
  end
elseif addon.isRetail then
  -- Retail-shaped client with no warbank (WoW: Forever / Camelot). Keep the tables
  -- present but empty so every table-driven warbank site iterates/tests nothing and
  -- goes inert, without needing an addon.isForever branch of its own. Enum.BagIndex
  -- still declares AccountBankTab_N here, so this must be explicit — the enum probe
  -- above would otherwise populate 9 phantom account tabs.
  const.ACCOUNT_BANK_BAGS = {}
  const.ACCOUNT_BANK_BAGS_LIST = {}
end

-- BACKPACK_BAGS contains all the bags that are part of the backpack, including
-- the main backpack bag.
const.BACKPACK_BAGS = {
  [Enum.BagIndex.Backpack] = Enum.BagIndex.Backpack,
  [Enum.BagIndex.Bag_1] = Enum.BagIndex.Bag_1,
  [Enum.BagIndex.Bag_2] = Enum.BagIndex.Bag_2,
  [Enum.BagIndex.Bag_3] = Enum.BagIndex.Bag_3,
  [Enum.BagIndex.Bag_4] = Enum.BagIndex.Bag_4,
  [Enum.BagIndex.ReagentBag] = Enum.BagIndex.ReagentBag,
}

-- BACKPACK_ONLY_BAGS contains all the bags that are part of the backpack, excluding
-- the main backpack bag.
const.BACKPACK_ONLY_BAGS = {
  [Enum.BagIndex.Bag_1] = Enum.BagIndex.Bag_1,
  [Enum.BagIndex.Bag_2] = Enum.BagIndex.Bag_2,
  [Enum.BagIndex.Bag_3] = Enum.BagIndex.Bag_3,
  [Enum.BagIndex.Bag_4] = Enum.BagIndex.Bag_4,
  [Enum.BagIndex.ReagentBag] = Enum.BagIndex.ReagentBag,
}

const.BACKPACK_ONLY_BAGS_LIST = {
  Enum.BagIndex.Bag_1,
  Enum.BagIndex.Bag_2,
  Enum.BagIndex.Bag_3,
  Enum.BagIndex.Bag_4,
  Enum.BagIndex.ReagentBag,
}

-- WoW: Forever has a keyring (Enum.BagIndex.Keyring, -1), read with the backpack as on
-- Classic Era and TBC Anniversary (core/era/constants.lua), and like Blizzard's own bags
-- only while the game enables it. It has no bag
-- slot button. Live retail's enum has a Keyring member too, but no keyring.
if addon.isForever and C_ActionBar.ShouldShowKeyring() then
  const.BACKPACK_BAGS[Enum.BagIndex.Keyring] = Enum.BagIndex.Keyring
  const.BACKPACK_ONLY_BAGS[Enum.BagIndex.Keyring] = Enum.BagIndex.Keyring
end

const.BACKPACK_ONLY_REAGENT_BAGS = {
  [Enum.BagIndex.ReagentBag] = Enum.BagIndex.ReagentBag,
}

-- The guild bank's tabs are the data engine's containers for the guild kind (guild-bank.md §1).
-- A tab is not a bag, so it has no bag index: each gets a container id of its own, counted from the
-- first multiple of 1000 above every bag index the client declares (1000 on every client: their
-- indices are well under 100), so a guild slot's key ("1001_5") never names a bag slot and every
-- "<container>_<slot>" reader still works. GUILD_BANK_BAGS maps a container to its tab,
-- GUILD_BANK_TAB_CONTAINER a tab to its container, GUILD_BANK_BAGS_LIST is the containers in tab
-- order. MAX_GUILDBANK_TABS is Blizzard's (Constants.lua: 8; 6 on TBC Anniversary).
do
  local highest = 0
  for _, id in pairs(Enum.BagIndex) do
    if type(id) == "number" and id > highest then
      highest = id
    end
  end
  local base = (math.floor(highest / 1000) + 1) * 1000
  const.GUILD_BANK_BAGS = {}
  const.GUILD_BANK_TAB_CONTAINER = {}
  const.GUILD_BANK_BAGS_LIST = {}
  for tab = 1, _G.MAX_GUILDBANK_TABS or 8 do
    local container = base + tab
    const.GUILD_BANK_BAGS[container] = tab
    const.GUILD_BANK_TAB_CONTAINER[tab] = container
    const.GUILD_BANK_BAGS_LIST[tab] = container
  end
end
-- Slots per guild bank tab (Blizzard's MAX_GUILDBANK_SLOTS_PER_TAB, local to its guild bank UI).
const.GUILD_BANK_SLOTS = 98
-- The tab id of the guild bank's combined view, every tab's items in categories. It is never a
-- container id.
const.GUILD_BANK_ALL_TAB = 1

const.ITEM_BAG_FAMILY = {
  [0] = L:G("Bags"),
  [1] = L:G("Quiver"),
  [2] = L:G("Ammo Pouch"),
  [4] = L:G("Soul Bag"),
  [8] = L:G("Leatherworking Bag"),
  [16] = L:G("Inscription Bag"),
  [32] = L:G("Herb Bag"),
  [64] = L:G("Enchanting Bag"),
  [128] = L:G("Engineering Bag"),
  [256] = L:G("Keyring"),
  [512] = L:G("Gem Bag"),
  [1024] = L:G("Mining Bag"),
}

-- The glyphs drawn, small, centered and faint, in the empty slots of a specialized (non-zero bag
-- family) bag: BetterBags' own files (tools/textures/next_icons.py, item-drawing.md §11), drawn
-- with Texture:SetTexture.
local BAG_TYPE_GLYPHS = "Interface\\AddOns\\BetterBags\\textures\\next\\icons\\"

-- EMPTY_SLOT_FAMILY_ICON_DEFAULT is the glyph of a specialized bag whose family has none of its
-- own: the reagent bag's.
const.EMPTY_SLOT_FAMILY_ICON_DEFAULT = BAG_TYPE_GLYPHS .. "reagentbag.png"

-- On retail the dedicated Reagent Bag (bag id 5) is identified by id, not by a bag-family bit
-- (C_Container.GetContainerNumFreeSlots reports family 0 for it), so it is keyed in
-- EMPTY_SLOT_FAMILY_ICON by this symbolic key instead of a numeric family. Classic profession
-- bags keep their real numeric family bits.
const.REAGENT_BAG_FAMILY_KEY = "ReagentBag"

-- EMPTY_SLOT_FAMILY_ICON maps a bag-family bit value, or the symbolic REAGENT_BAG_FAMILY_KEY, to
-- its glyph: every family a bag holds (warcraft.wiki.gg ItemFamily: the quiver and ammo pouch, the
-- profession bags, the keyring, the tackle box and the cooking bag). Resolved by
-- items:GetEmptySlotFamilyIcon.
const.EMPTY_SLOT_FAMILY_ICON = {
  [1] = BAG_TYPE_GLYPHS .. "quiver.png",
  [2] = BAG_TYPE_GLYPHS .. "ammopouch.png",
  [4] = BAG_TYPE_GLYPHS .. "soulbag.png",
  [8] = BAG_TYPE_GLYPHS .. "leatherworking.png",
  [16] = BAG_TYPE_GLYPHS .. "inscription.png",
  [32] = BAG_TYPE_GLYPHS .. "herb.png",
  [64] = BAG_TYPE_GLYPHS .. "enchanting.png",
  [128] = BAG_TYPE_GLYPHS .. "engineering.png",
  [256] = BAG_TYPE_GLYPHS .. "keyring.png",
  [512] = BAG_TYPE_GLYPHS .. "gem.png",
  [1024] = BAG_TYPE_GLYPHS .. "mining.png",
  [32768] = BAG_TYPE_GLYPHS .. "tacklebox.png",
  [65536] = BAG_TYPE_GLYPHS .. "cooking.png",
  [const.REAGENT_BAG_FAMILY_KEY] = BAG_TYPE_GLYPHS .. "reagentbag.png",
}

---@enum WindowKind
const.WINDOW_KIND = {
  UNDEFINED = 0,
  PORTRAIT = 1,
  SIMPLE = 2,
  FLAT = 3,
}

---@enum BagView
const.BAG_VIEW = {
  UNDEFINED = 0,
  SECTION_GRID = 2,
  SECTION_ALL_BAGS = 4,
}

---@enum GridCompactStyle
const.GRID_COMPACT_STYLE = {
  NONE = 0,
  SIMPLE = 1,
  COMPACT = 2,
}

-- How much of a bag, in UIParent's units, remains on the screen on each axis while Clamp Bags to Screen is off, after a drop,
-- an open or a screen change (window.md §3a): of a classic bag's window, of the part of a small BetterBags Next panel's title
-- row that drags it (next-bag-anchor.md §30a); all of it on an axis it is smaller on.
const.BAG_REACH = 32

---@enum SectionSortType
-- The most columns of sections a bag of BetterBags Next can be set to (next.md §7a).
const.NEXT_SECTION_COLUMNS_MAX = 4
const.NEXT_SECTION_COLUMNS_DEFAULT = 2

const.SECTION_SORT_TYPE = {
  ALPHABETICALLY = 1,
  SIZE_DESCENDING = 2,
  SIZE_ASCENDING = 3,
}

---@enum SearchCategoryGroupBy
const.SEARCH_CATEGORY_GROUP_BY = {
  NONE = 0,
  TYPE = 1,
  SUBTYPE = 2,
  EXPANSION = 3,
}

-- The Item Order a profile saved before an order was a list of keys (profile.itemSort), which DB:MigrateItemOrders
-- turns into the keys it sorted by.
---@enum ItemSortType
const.ITEM_SORT_TYPE = {
  ALPHABETICALLY_THEN_QUALITY = 1,
  QUALITY_THEN_ALPHABETICALLY = 2,
  ITEM_LEVEL = 3,
  EXPANSION = 4,
  SELL_PRICE_STACK = 5,
  SELL_PRICE_EACH = 6,
  UPGRADE_TRACK = 7,
}

-- The keys an item order is made of (util/sort.lua, item-sort.md §1), as saved: an order is a list of them, the first
-- deciding, each next one breaking the ties of those before it.
---@enum ItemOrderKey
const.ITEM_ORDER_KEY = {
  QUALITY = "quality",
  NAME = "name",
  ITEM_LEVEL = "itemLevel",
  UPGRADE_TRACK = "upgradeTrack",
  EQUIPMENT_SLOT = "equipmentSlot",
  ITEM_TYPE = "itemType",
  EXPANSION = "expansion",
  COUNT = "count",
  SELL_PRICE_STACK = "sellPriceStack",
  SELL_PRICE_EACH = "sellPriceEach",
}

-- The most keys an item order has: Item Order, Then By and And Then By.
const.ITEM_ORDER_DEPTH = 3

-- A bag's item order until one is chosen: Quality.
---@type ItemOrderKey[]
const.DEFAULT_ITEM_ORDER = { const.ITEM_ORDER_KEY.QUALITY }

---@enum ExpansionType
const.EXPANSION_TYPE = {
  LE_EXPANSION_CLASSIC = 0,
  LE_EXPANSION_BURNING_CRUSADE = 1,
  LE_EXPANSION_WRATH_OF_THE_LICH_KING = 2,
  LE_EXPANSION_CATACLYSM = 3,
  LE_EXPANSION_MISTS_OF_PANDARIA = 4,
  LE_EXPANSION_WARLORDS_OF_DRAENOR = 5,
  LE_EXPANSION_LEGION = 6,
  LE_EXPANSION_BATTLE_FOR_AZEROTH = 7,
  LE_EXPANSION_SHADOWLANDS = 8,
  LE_EXPANSION_DRAGONFLIGHT = 9,
  LE_EXPANSION_WAR_WITHIN = 10,
  LE_EXPANSION_MIDNIGHT = 11,
}

const.OFFSETS = {
  -- Width allocated for the scrollbar when it appears.
  SCROLLBAR_WIDTH = 14,
  -- The left inset for the search box.
  SEARCH_LEFT_INSET = 46,
  -- The right inset for the search box.
  SEARCH_RIGHT_INSET = -46,
  -- The top inset for the search box.
  SEARCH_TOP_INSET = -30,

  -- This is the offset from the top of the bag window to the start of the
  -- content frame.
  BAG_TOP_INSET = -42,
  -- This is the offset from the left of the bag window to the start of the
  -- content frame.
  BAG_LEFT_INSET = 6,
  -- This is the offset from the right of the bag window to the start of the
  -- content frame.
  BAG_RIGHT_INSET = -6,
  -- This is the offset from the bottom of the bag window to the start of the
  -- content frame.
  BAG_BOTTOM_INSET = 3,

  -- This is the height of the bag window bottom bar.
  BOTTOM_BAR_HEIGHT = 20,
  -- This is how far the bottom bar is inset from the bottom of the bag window.
  BOTTOM_BAR_BOTTOM_INSET = 6,
  -- This is how far the bottom bar is inset from the left of the bag window.
  BOTTOM_BAR_LEFT_INSET = 6,
  -- This is how far the bottom bar is inset from the right of the bag window.
  BOTTOM_BAR_RIGHT_INSET = -6,
}

---@enum ItemQuality
const.ITEM_QUALITY = {
  Poor = Enum.ItemQuality.Poor,
  Common = Enum.ItemQuality.Common,
  Uncommon = Enum.ItemQuality.Uncommon,
  Rare = Enum.ItemQuality.Rare,
  Epic = Enum.ItemQuality.Epic,
  Legendary = Enum.ItemQuality.Legendary,
  Artifact = Enum.ItemQuality.Artifact,
  Heirloom = Enum.ItemQuality.Heirloom,
  WoWToken = Enum.ItemQuality.WoWToken,
}

if addon.isMists or addon.isClassic or addon.isAnniversary then
  const.ITEM_QUALITY.Good = Enum.ItemQuality.Good
  const.ITEM_QUALITY.Uncommon = Enum.ItemQuality.Good

  const.ITEM_QUALITY.Standard = Enum.ItemQuality.Standard
  const.ITEM_QUALITY.Common = Enum.ItemQuality.Standard
end

const.BAG_SUBTYPES = {
  ["Bag"] = 0,
  ["Soul Bag"] = 1,
  ["Herb Bag"] = 2,
  ["Enchanting Bag"] = 3,
  ["Engineering Bag"] = 4,
  ["Gem Bag"] = 5,
  ["Mining Bag"] = 6,
  ["Leatherworking Bag"] = 7,
  ["Inscription Bag"] = 8,
  ["Tackle Box"] = 9,
  ["Cooking Bag"] = 10,
}

---@type table<number, ItemQuality>
const.BAG_SUBTYPE_TO_QUALITY = {
  [0] = const.ITEM_QUALITY.Poor,
  [1] = const.ITEM_QUALITY.Epic,
  [2] = const.ITEM_QUALITY.Uncommon,
  [3] = const.ITEM_QUALITY.Rare,
  [4] = const.ITEM_QUALITY.Artifact,
  [5] = const.ITEM_QUALITY.Heirloom,
  [6] = const.ITEM_QUALITY.Common,
  [7] = const.ITEM_QUALITY.Common,
  [8] = const.ITEM_QUALITY.Common,
  [9] = const.ITEM_QUALITY.Common,
  [10] = const.ITEM_QUALITY.Common,
  [99] = const.ITEM_QUALITY.Common
}

---@type table<string, ItemQuality>
const.ITEM_QUALITY_TO_ENUM = {
  ITEM_QUALITY0_DESC = const.ITEM_QUALITY.Poor,
  ITEM_QUALITY1_DESC = const.ITEM_QUALITY.Common,
  ITEM_QUALITY2_DESC = const.ITEM_QUALITY.Uncommon,
  ITEM_QUALITY3_DESC = const.ITEM_QUALITY.Rare,
  ITEM_QUALITY4_DESC = const.ITEM_QUALITY.Epic,
  ITEM_QUALITY5_DESC = const.ITEM_QUALITY.Legendary,
  ITEM_QUALITY6_DESC = const.ITEM_QUALITY.Artifact,
  ITEM_QUALITY7_DESC = const.ITEM_QUALITY.Heirloom,
  ITEM_QUALITY8_DESC = const.ITEM_QUALITY.WoWToken,
}

const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY0_DESC)] = const.ITEM_QUALITY.Poor
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY1_DESC)] = const.ITEM_QUALITY.Common
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY2_DESC)] = const.ITEM_QUALITY.Uncommon
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY3_DESC)] = const.ITEM_QUALITY.Rare
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY4_DESC)] = const.ITEM_QUALITY.Epic
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY5_DESC)] = const.ITEM_QUALITY.Legendary
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY6_DESC)] = const.ITEM_QUALITY.Artifact
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY7_DESC)] = const.ITEM_QUALITY.Heirloom
const.ITEM_QUALITY_TO_ENUM[string.lower(ITEM_QUALITY8_DESC)] = const.ITEM_QUALITY.WoWToken

-- Quality glow intensity slider (0-100). At or below this threshold the item
-- button draws a flat colored quality border (alpha scaled by intensity/threshold);
-- above it, the additive "glowing halo" fades in. See frames/item.lua:DrawQualityGlow.
const.GLOW_INTENSITY_HALO_THRESHOLD = 60
-- The "on" and "off" states of the retired boolean "Extra Glowy" option map onto
-- these intensities during migration (on -> full blinding halo, off -> flat border
-- at the halo threshold). Do not remove: DB:Migrate references them.
const.GLOW_INTENSITY_MAX = 100
const.GLOW_INTENSITY_DEFAULT = const.GLOW_INTENSITY_HALO_THRESHOLD

const.ITEM_QUALITY_COLOR = {
  [const.ITEM_QUALITY.Poor] = {0.62, 0.62, 0.62, 1},
  [const.ITEM_QUALITY.Common] = {1, 1, 1, 1},
  [const.ITEM_QUALITY.Uncommon] = {0.12, 1, 0, 1},
  [const.ITEM_QUALITY.Rare] = {0.00, 0.44, 0.87, 1},
  [const.ITEM_QUALITY.Epic] = {0.64, 0.21, 0.93, 1},
  [const.ITEM_QUALITY.Legendary] = {1, 0.50, 0, 1},
  [const.ITEM_QUALITY.Artifact] = {0.90, 0.80, 0.50, 1},
  [const.ITEM_QUALITY.Heirloom] = {0, 0.8, 1, 1},
  [const.ITEM_QUALITY.WoWToken] = {0, 0.8, 1, 1},
}

const.ITEM_QUALITY_HIGHLIGHT = {
  [const.ITEM_QUALITY.Poor] = {0.682, 0.682, 0.682, 1},
  [const.ITEM_QUALITY.Common] = {1, 1, 1, 1},
  [const.ITEM_QUALITY.Uncommon] = {0.132, 1, 0, 1},
  [const.ITEM_QUALITY.Rare] = {0, 0.484, 0.957, 1},
  [const.ITEM_QUALITY.Epic] = {0.704, 0.231, 1, 1},
  [const.ITEM_QUALITY.Legendary] = {1, 0.55, 0, 1},
  [const.ITEM_QUALITY.Artifact] = {0.99, 0.88, 0.55, 1},
  [const.ITEM_QUALITY.Heirloom] = {0, 0.88, 1, 1},
  [const.ITEM_QUALITY.WoWToken] = {0, 0.88, 1, 1},
}
const.ITEM_QUALITY_COLOR_HIGH = {
  [const.ITEM_QUALITY.Poor] = {0.558, 0.558, 0.558, 0.3},
  [const.ITEM_QUALITY.Common] = {0.9, 0.9, 0.9, 0.3},
  [const.ITEM_QUALITY.Uncommon] = {0.108, 0.9, 0, 0.3},
  [const.ITEM_QUALITY.Rare] = {0, 0.396, 0.783, 0.3},
  [const.ITEM_QUALITY.Epic] = {0.576, 0.189, 0.837, 0.3},
  [const.ITEM_QUALITY.Legendary] = {0.9, 0.45, 0, 0.3},
  [const.ITEM_QUALITY.Artifact] = {0.81, 0.72, 0.45, 0.3},
  [const.ITEM_QUALITY.Heirloom] = {0, 0.72, 0.9, 0.3},
  [const.ITEM_QUALITY.WoWToken] = {0, 0.72, 0.9, 0.3},
}

const.ITEM_QUALITY_COLOR_LOW = {
  [const.ITEM_QUALITY.Poor] = {0.558, 0.558, 0.558, 0.1},
  [const.ITEM_QUALITY.Common] = {0.9, 0.9, 0.9, 0.1},
  [const.ITEM_QUALITY.Uncommon] = {0.108, 0.9, 0, 0.1},
  [const.ITEM_QUALITY.Rare] = {0, 0.396, 0.783, 0.1},
  [const.ITEM_QUALITY.Epic] = {0.576, 0.189, 0.837, 0.1},
  [const.ITEM_QUALITY.Legendary] = {0.9, 0.45, 0, 0.1},
  [const.ITEM_QUALITY.Artifact] = {0.81, 0.72, 0.45, 0.1},
  [const.ITEM_QUALITY.Heirloom] = {0, 0.72, 0.9, 0.1},
  [const.ITEM_QUALITY.WoWToken] = {0, 0.72, 0.9, 0.1},
}
---@class ExpansionMap
---@type table<number, string>
const.EXPANSION_MAP = {
  [_G.LE_EXPANSION_CLASSIC] = _G.EXPANSION_NAME0,
  [_G.LE_EXPANSION_BURNING_CRUSADE] = _G.EXPANSION_NAME1,
  [_G.LE_EXPANSION_WRATH_OF_THE_LICH_KING] = _G.EXPANSION_NAME2,
  [_G.LE_EXPANSION_CATACLYSM] = _G.EXPANSION_NAME3,
  [_G.LE_EXPANSION_MISTS_OF_PANDARIA] = _G.EXPANSION_NAME4,
  [_G.LE_EXPANSION_WARLORDS_OF_DRAENOR] = _G.EXPANSION_NAME5,
  [_G.LE_EXPANSION_LEGION] = _G.EXPANSION_NAME6,
  [_G.LE_EXPANSION_BATTLE_FOR_AZEROTH] = _G.EXPANSION_NAME7,
  [_G.LE_EXPANSION_SHADOWLANDS] = _G.EXPANSION_NAME8,
  [_G.LE_EXPANSION_DRAGONFLIGHT] = _G.EXPANSION_NAME9,
}

if addon.isRetail then
  const.EXPANSION_MAP[_G.LE_EXPANSION_WAR_WITHIN] = _G.EXPANSION_NAME10
  const.EXPANSION_MAP[_G.LE_EXPANSION_MIDNIGHT] = _G.EXPANSION_NAME11
end

-- TBC Anniversary uses special expansion ID 254 for TBC items
if addon.isAnniversary then
  const.EXPANSION_MAP[254] = "The Burning Crusade"
end

---@class BriefExpansionMap
---@type table<number, string>
const.BRIEF_EXPANSION_MAP = {
  [_G.LE_EXPANSION_CLASSIC] = "classic",
  [_G.LE_EXPANSION_BURNING_CRUSADE] = "bc",
  [_G.LE_EXPANSION_WRATH_OF_THE_LICH_KING] = "wotlk",
  [_G.LE_EXPANSION_CATACLYSM] = "cata",
  [_G.LE_EXPANSION_MISTS_OF_PANDARIA] = "mop",
  [_G.LE_EXPANSION_WARLORDS_OF_DRAENOR] = "wod",
  [_G.LE_EXPANSION_LEGION] = "legion",
  [_G.LE_EXPANSION_BATTLE_FOR_AZEROTH] = "bfa",
  [_G.LE_EXPANSION_SHADOWLANDS] = "sl",
  [_G.LE_EXPANSION_DRAGONFLIGHT] = "df",
}

if addon.isRetail then
  const.BRIEF_EXPANSION_MAP[_G.LE_EXPANSION_WAR_WITHIN] = "tww"
  const.BRIEF_EXPANSION_MAP[_G.LE_EXPANSION_MIDNIGHT] = "midnight"
end

-- TBC Anniversary uses special expansion ID 254 for TBC items
if addon.isAnniversary then
  const.BRIEF_EXPANSION_MAP[254] = "bc"
end

---@class TradeSkillMap
---@type table<number, string>
const.TRADESKILL_MAP = {
	[ 0] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 0),   -- "Trade Goods (OBSOLETE)"
	[ 1] = L:G("Engineering"),                                         -- "Parts"
	[ 2] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 2),   -- "Explosives (OBSOLETE)"
	[ 3] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 3),   -- "Devices (OBSOLETE)"
	[ 4] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 4),   -- "Jewelcrafting"
	[ 5] = L:G("Tailoring"),                                           -- "Cloth"
	[ 6] = L:G("Leatherworking"),                                      -- "Leather"
	[ 7] = L:G("Mining"),                                              -- "Metal & Stone"
	[ 8] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 8),   -- "Cooking"
	[ 9] = L:G("Herbalism"),                                           -- "Herb"
	[10] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 10),  -- "Elemental"
	[11] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 11),  -- "Other"
	[12] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 12),  -- "Enchanting"
	[13] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 13),  -- "Materials (OBSOLETE)"
	[14] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 14),  -- "Item Enchantment (OBSOLETE)"
	[15] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 15),  -- "Weapon Enchantment - Obsolete"
	[16] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 16),  -- "Inscription"
	[17] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 17),  -- "Explosives and Devices (OBSOLETE)"
	[18] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 18),  -- "Optional Reagents"
	[19] = C_Item.GetItemSubClassInfo(Enum.ItemClass.Tradegoods, 19),  -- "Finishing Reagents"
}

---@class EquipmentSlotsMap
---@type number[]
const.EQUIPMENT_SLOTS = {
  INVSLOT_AMMO,
  INVSLOT_BACK,
  INVSLOT_BODY,
  INVSLOT_CHEST,
  INVSLOT_FEET,
  INVSLOT_FINGER1,
  INVSLOT_FINGER2,
  INVSLOT_HAND,
  INVSLOT_HEAD,
  INVSLOT_LEGS,
  INVSLOT_MAINHAND,
  INVSLOT_NECK,
  INVSLOT_OFFHAND,
  INVSLOT_RANGED,
  INVSLOT_SHOULDER,
  INVSLOT_TABARD,
  INVSLOT_TRINKET1,
  INVSLOT_TRINKET2,
  INVSLOT_WAIST,
  INVSLOT_WRIST,
}

---@type table<number, number[]>
const.INVENTORY_TYPE_TO_INVENTORY_SLOTS = {
  [Enum.InventoryType.IndexHeadType] = {INVSLOT_HEAD},
  [Enum.InventoryType.IndexNeckType] = {INVSLOT_NECK},
  [Enum.InventoryType.IndexShoulderType] = {INVSLOT_SHOULDER},
  [Enum.InventoryType.IndexBodyType] = {INVSLOT_BODY},
  [Enum.InventoryType.IndexChestType] = {INVSLOT_CHEST},
  [Enum.InventoryType.IndexWaistType] = {INVSLOT_WAIST},
  [Enum.InventoryType.IndexLegsType] = {INVSLOT_LEGS},
  [Enum.InventoryType.IndexFeetType] = {INVSLOT_FEET},
  [Enum.InventoryType.IndexWristType] = {INVSLOT_WRIST},
  [Enum.InventoryType.IndexHandType] = {INVSLOT_HAND},
  [Enum.InventoryType.IndexFingerType] = {INVSLOT_FINGER1, INVSLOT_FINGER2},
  [Enum.InventoryType.IndexTrinketType] = {INVSLOT_TRINKET1, INVSLOT_TRINKET2},
  [Enum.InventoryType.IndexWeaponType] = {INVSLOT_MAINHAND, INVSLOT_OFFHAND},
  [Enum.InventoryType.IndexShieldType] = {INVSLOT_OFFHAND},
  [Enum.InventoryType.IndexRangedType] = {INVSLOT_MAINHAND},
  [Enum.InventoryType.IndexCloakType] = {INVSLOT_BACK},
  [Enum.InventoryType.Index2HweaponType] = {INVSLOT_MAINHAND},
  [Enum.InventoryType.IndexTabardType] = {INVSLOT_TABARD},
  [Enum.InventoryType.IndexRobeType] = {INVSLOT_CHEST},
  [Enum.InventoryType.IndexWeaponmainhandType] = {INVSLOT_MAINHAND},
  [Enum.InventoryType.IndexWeaponoffhandType] = {INVSLOT_OFFHAND},
  [Enum.InventoryType.IndexHoldableType] = {INVSLOT_OFFHAND},
  [Enum.InventoryType.IndexThrownType] = {INVSLOT_MAINHAND},
  [Enum.InventoryType.IndexRangedrightType] = {INVSLOT_MAINHAND},
}

-- FormLayout defines the layout type for a form.
---@enum FormLayoutType
const.FORM_LAYOUT = {
  -- TwoColumn is a form layout that has the section titles
  -- on the left and form elements on the right. The section
  -- title is pinned to the top as you scroll.
  TWO_COLUMN = 1,
  -- A stacked form is a simple form layout with all form
  -- elements stacked on top of each other. Section titles
  -- pin to the top as you scroll.
  STACKED = 2,
}

---@class SizeInfo
---@field columnCount number
---@field itemsPerRow number Used when the window fits its contents (sizeMode "content").
---@field scale number
---@field width number The window's width when the player sizes it (sizeMode "window").
---@field height number
---@field opacity number
---@field sizeMode WindowSizeMode
---@field snapToContent boolean After a resize the window shrinks to its content's width (sizeMode "window").

---@class (exact) CategoryOptions
---@field shown boolean

---@class (exact) Group
---@field id number Unique auto-incremented ID
---@field name string Display name for the tab
---@field order number Sort order for tab positioning

---@class databaseOptions
const.DATABASE_DEFAULTS = {
  profile = {
    firstTimeMenu = true,
    enabled = true,
    enableBagFading = false,
    animateItemMovement = false,
    -- Whether every bag is kept on the screen (window.md §3a): off, bags may be moved off it.
    clampBagsToScreen = false,
    -- What the backpack does at each interaction BetterBags follows (General > Interactions, interaction-bags.md),
    -- by the interaction's name in Enum.PlayerInteractionType: "openClose" opens it with the interaction's window and
    -- closes it with it, "open" only opens it, "none" leaves it as it is. "CharacterFrame" is Blizzard's Character
    -- panel (interaction-bags.md §6), left as it is by default, as before the setting. These are the only names there are.
    interactionBags = { TradePartner = "openClose", Banker = "openClose", AccountBanker = "openClose",
      Merchant = "openClose", MailInfo = "openClose", Auctioneer = "openClose", GuildBanker = "openClose",
      VoidStorageBanker = "openClose", ScrappingMachine = "openClose", ItemUpgrade = "openClose",
      CharacterFrame = "none" },
    nextEnabled = false,
    -- Whether BetterBags Next's vendor and guild bank stand in for Blizzard's merchant and guild bank frames (Enable
    -- Vendor Window, Enable Guild Bank Window; next-bagsystem.md §11g); off, Blizzard's frame shows the vendor or the guild bank.
    nextVendorEnabled = true,
    nextGuildBankEnabled = true,
    -- Whether BetterBags Next's vendor leaves items already known out of its Buy tab (Hide Known Items, next-vendor.md
    -- §10b).
    nextVendorHideKnown = false,
    -- How BetterBags Next's full size backpack and its companion (the bank, a vendor or the guild bank) sit: "apart" on
    -- opposite edges, chained "left" (the companion at the left edge, the backpack beside it) or "right" (the backpack at
    -- the right edge, the companion beside it). next-panels.md §12h.
    nextChain = "apart",
    -- The order the player moved each BetterBags Next tab rail's tabs to, by rail ("backpack", "bank",
    -- "bankTabs", "guild", "vendor"): tab ids, those not in it after them (docs/next-batch-2.md §5).
    nextTabOrder = {},
    -- Each BetterBags Next bag's Size tab (its settings page, docs/next-appearance-size.md), by its kind, the vendor's under
    -- UNDEFINED (next/vendor.lua): its item buttons at the theme's icon size times iconScale and its small panel at bagScale,
    -- in percent (a full panel is always at 100); whether its small panel follows what it shows while it is open, widening
    -- when a section's name or its title would be cut short and narrowing back once it fits (fitNamesWhileOpen, next.md
    -- §14g; off, it fits as it opens and as a grip is let go); and whether it is as tall as what it shows (autosize,
    -- next-small-autosize.md), growing and shrinking with it while open (off, the height the player gave it, or a share of
    -- the screen). The vendor is not autosized until turned on (asked).
    nextSizeOptions = {
      [const.BAG_KIND.BACKPACK] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true },
      [const.BAG_KIND.BANK] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true },
      [const.BAG_KIND.GUILD] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true },
      [const.BAG_KIND.UNDEFINED] = { iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = false },
    },
    -- BetterBags Next's panels: "small" movable ones, the default, or "full" height on the screen's
    -- edges (docs/next-small-mode.md); where each kind's small panel was left before it held its bottom corner (its top
    -- left, read once), the corner it holds (docs/next-bag-anchor.md), its anchor ("free" saves nothing), and the
    -- size the player gave it with its grips (next.md §14g).
    nextSize = "small",
    nextSmallPlaces = {},
    nextSmallCorners = {},
    nextAnchorStates = {},
    nextSmallSizes = {},
    -- The kinds whose BetterBags Next header hides its sort button (#1342): false for each turned off, shown saves nothing.
    nextSortButtons = {},
    -- BetterBags Next's theme (SonataNext, .claude/rules/next-themes.md).
    nextTheme = "Default",
    -- BetterBags Next's Animation switches (Appearance > Animation, next-themes.md §20): each effect on until the player
    -- turns it off, on any theme. These are the only names there are.
    nextAnimation = { sparkles = true, titleCloud = true, ornaments = true,
      glitch = true, rain = true, shatter = true, snow = true, smoke = true, bats = true, beam = true, paper = true,
      stopMotion = true, glassRain = true, lightning = true, sheen = true },
    -- How dark a glass theme's bags are (Appearance > Theme > Glass Tint, next-themes-glass.md §26), in percent of the way
    -- from clear glass to its smoke.
    nextGlassTint = 60,
    -- BetterBags Next's currencies (.claude/rules/currency.md): what is tracked, in order ({ kind, id }, a currency
    -- or an item); how the strip at the bottom of the backpack and the tracker dragged out of it show (these are the
    -- only names there are); whether the tracker is out, and where it was left (its top left in UIParent's units).
    nextCurrencies = {},
    nextCurrency = { capBars = false, gains = true, hideEmpty = true, itemsEverywhere = true, layout = "row",
      scale = 100, background = true, hideInCombat = false, growX = "left", growY = "down" },
    nextCurrencyTracker = { out = false },
    -- BetterBags Next's Food & Drink bar (.claude/rules/food-drink.md): which item level it picks, whether conjured items
    -- come first, how it shows (these are the only names there are), and whether it is out and where it was left.
    nextFoodDrink = { pick = "highest", conjuredFirst = true, layout = "row", growX = "left", growY = "down", scale = 100,
      background = true, hideInCombat = true },
    nextFoodDrinkBar = { out = false },
    showBagButton = true,
    enableBankBag = true,
    showBankTabs = false,
    -- The guild bank shows its own tabs one at a time instead of every tab in categories
    -- (guild-bank.md §4).
    showGuildBankTabs = false,
    debug = false,
    inBagSearch = true,
    -- Whether the items in the backpack and bank can be found from the QuickFind addon (quickfind.md).
    quickFindEnabled = true,
    categorySell = false,
    -- Items a quest in the log asks for go to the Quest section, and every item there is outlined, in every bag
    -- (quest-items.md).
    questItemsInQuestSection = true,
    showKeybindWarning = true,
    enterToMakeCategory = true,
    upgradeIconProvider = 'None',
    -- False until the user explicitly picks a provider in the config dropdown.
    -- While false, an available external provider (Pawn/SimpleItemLevel) takes
    -- precedence so upgrade arrows keep working automatically for existing users.
    upgradeIconProviderUserSet = false,
    theme = 'Default',
    showFullSectionNames = {
      [const.BAG_KIND.BACKPACK] = false,
      [const.BAG_KIND.BANK] = false,
      [const.BAG_KIND.GUILD] = false,
    },
    showFreeSpace = {
      [const.BAG_KIND.BACKPACK] = true,
      [const.BAG_KIND.BANK] = true,
      [const.BAG_KIND.GUILD] = true,
    },
    showAllFreeSpace = {
      [const.BAG_KIND.BACKPACK] = false,
      [const.BAG_KIND.BANK] = false,
      [const.BAG_KIND.GUILD] = false,
    },
    nextSectionColumns = {
      [const.BAG_KIND.BACKPACK] = const.NEXT_SECTION_COLUMNS_DEFAULT,
      [const.BAG_KIND.BANK] = const.NEXT_SECTION_COLUMNS_DEFAULT,
      [const.BAG_KIND.GUILD] = const.NEXT_SECTION_COLUMNS_DEFAULT,
    },
    nextSectionFill = {
      [const.BAG_KIND.BACKPACK] = "across",
      [const.BAG_KIND.BANK] = "across",
      [const.BAG_KIND.GUILD] = "across",
    },
    nextSectionWideRows = {
      [const.BAG_KIND.BACKPACK] = 2,
      [const.BAG_KIND.BANK] = 2,
      [const.BAG_KIND.GUILD] = 2,
    },
    nextSectionSpan = {
      [const.BAG_KIND.BACKPACK] = true,
      [const.BAG_KIND.BANK] = true,
      [const.BAG_KIND.GUILD] = true,
    },
    nextSectionCompact = {
      [const.BAG_KIND.BACKPACK] = false,
      [const.BAG_KIND.BANK] = false,
      [const.BAG_KIND.GUILD] = false,
    },
    nextSectionGap = {
      [const.BAG_KIND.BACKPACK] = false,
      [const.BAG_KIND.BANK] = false,
      [const.BAG_KIND.GUILD] = false,
    },
    preserveItemGaps = {
      [const.BAG_KIND.BACKPACK] = true,
      [const.BAG_KIND.BANK] = true,
      [const.BAG_KIND.GUILD] = true,
    },
    glowIntensity = {
      [const.BAG_KIND.BACKPACK] = 60,
      [const.BAG_KIND.BANK] = 60,
      [const.BAG_KIND.GUILD] = 60,
    },
    newItems = {
      [const.BAG_KIND.BACKPACK] = {
        markRecentItems = true,
      },
      [const.BAG_KIND.BANK] = {
        markRecentItems = true,
      },
      [const.BAG_KIND.GUILD] = {
        markRecentItems = true,
      },
    },
    stacking = {
      [const.BAG_KIND.BACKPACK]  = {
        mergeStacks = true,
        mergeUnstackable = true,
        unmergeAtShop = true,
        dontMergePartial = false,
        dontMergeTransmog = false,
      },
      [const.BAG_KIND.BANK]  = {
        mergeStacks = true,
        mergeUnstackable = true,
        unmergeAtShop = true,
        dontMergePartial = false,
        dontMergeTransmog = false,
      },
      [const.BAG_KIND.GUILD]  = {
        mergeStacks = true,
        mergeUnstackable = true,
        unmergeAtShop = true,
        dontMergePartial = false,
        dontMergeTransmog = false,
      },
    },
    itemLevel = {
      [const.BAG_KIND.BACKPACK] = {
        enabled = true,
        color = true,
        keystone = true
      },
      [const.BAG_KIND.BANK] = {
        enabled = true,
        color = true,
        keystone = true
      },
      [const.BAG_KIND.GUILD] = {
        enabled = true,
        color = true,
        keystone = true
      },
    },
    itemLevelColor = {
      maxItemLevelByCharacter = {},  -- Per-character max item level tracking
      colors = {
        low = { red = 0.62, green = 0.62, blue = 0.62, alpha = 1 },   -- Gray
        mid = { red = 1, green = 1, blue = 1, alpha = 1 },            -- White
        high = { red = 0, green = 0.55, blue = 0.87, alpha = 1 },     -- Blue
        max = { red = 1, green = 0.5, blue = 0, alpha = 1 }           -- Orange
      }
    },
    positions = {
      [const.BAG_KIND.BACKPACK] = {},
      [const.BAG_KIND.BANK] = {},
      [const.BAG_KIND.GUILD] = {},
    },
    anchorPositions = {
      [const.BAG_KIND.BACKPACK] = {},
      [const.BAG_KIND.BANK] = {},
      [const.BAG_KIND.GUILD] = {},
    },
    ---@type table<BagKind, AnchorState>
    anchorState = {
      [const.BAG_KIND.BACKPACK] = {
        enabled = false,
        shown = false,
      },
      [const.BAG_KIND.BANK] = {
        enabled = false,
        shown = false,
      },
      [const.BAG_KIND.GUILD] = {
        enabled = false,
        shown = false,
      },
    },
    sectionSort = {
      [const.BAG_KIND.BACKPACK] = {
        [const.BAG_VIEW.SECTION_GRID] = const.SECTION_SORT_TYPE.ALPHABETICALLY,
        [const.BAG_VIEW.SECTION_ALL_BAGS] = const.SECTION_SORT_TYPE.ALPHABETICALLY,
      },
      [const.BAG_KIND.BANK] = {
        [const.BAG_VIEW.SECTION_GRID] = const.SECTION_SORT_TYPE.ALPHABETICALLY,
        [const.BAG_VIEW.SECTION_ALL_BAGS] = const.SECTION_SORT_TYPE.ALPHABETICALLY,
      },
      [const.BAG_KIND.GUILD] = {
        [const.BAG_VIEW.SECTION_GRID] = const.SECTION_SORT_TYPE.ALPHABETICALLY,
        [const.BAG_VIEW.SECTION_ALL_BAGS] = const.SECTION_SORT_TYPE.ALPHABETICALLY,
      },
    },
    nextSectionSort = {
      [const.BAG_KIND.BACKPACK] = {
        [const.BAG_VIEW.SECTION_GRID] = const.SECTION_SORT_TYPE.SIZE_DESCENDING,
        [const.BAG_VIEW.SECTION_ALL_BAGS] = const.SECTION_SORT_TYPE.SIZE_DESCENDING,
      },
      [const.BAG_KIND.BANK] = {
        [const.BAG_VIEW.SECTION_GRID] = const.SECTION_SORT_TYPE.SIZE_DESCENDING,
        [const.BAG_VIEW.SECTION_ALL_BAGS] = const.SECTION_SORT_TYPE.SIZE_DESCENDING,
      },
      [const.BAG_KIND.GUILD] = {
        [const.BAG_VIEW.SECTION_GRID] = const.SECTION_SORT_TYPE.SIZE_DESCENDING,
        [const.BAG_VIEW.SECTION_ALL_BAGS] = const.SECTION_SORT_TYPE.SIZE_DESCENDING,
      },
    },
    -- Each bag's item order in each view, chosen (DB:GetItemOrder): a list of ITEM_ORDER_KEY, by kind, then view. An
    -- order not chosen is DEFAULT_ITEM_ORDER, never a default here: AceDB strips a default's entries one by one.
    ---@type table<BagKind, table<BagView, ItemOrderKey[]>>
    itemOrder = {},
    customSectionSort = {
      ---@type table<string, number>
      [const.BAG_KIND.BACKPACK] = {},
      ---@type table<string, number>
      [const.BAG_KIND.BANK] = {},
      ---@type table<string, number>
      [const.BAG_KIND.GUILD] = {},
    },
    size = {
      ---@type SizeInfo[]
      [const.BAG_VIEW.SECTION_GRID] = {
        [const.BAG_KIND.BACKPACK] = {
          columnCount = 2,
          itemsPerRow = 7,
          scale = 100,
          width = 700,
          height = 500,
          opacity = 89,
          sizeMode = "content",
          snapToContent = true,
        },
        [const.BAG_KIND.BANK] = {
          columnCount = 2,
          itemsPerRow = 7,
          scale = 100,
          width = 700,
          height = 500,
          opacity = 89,
          sizeMode = "content",
          snapToContent = true,
        },
        [const.BAG_KIND.GUILD] = {
          columnCount = 2,
          itemsPerRow = 7,
          scale = 100,
          width = 700,
          height = 500,
          opacity = 89,
          sizeMode = "content",
          snapToContent = true,
        },
      },
      [const.BAG_VIEW.SECTION_ALL_BAGS] = {
        [const.BAG_KIND.BACKPACK] = {
          columnCount = 1,
          itemsPerRow = 15,
          scale = 100,
          width = 700,
          height = 500,
          opacity = 89,
          sizeMode = "content",
          snapToContent = true,
        },
        [const.BAG_KIND.BANK] = {
          columnCount = 1,
          itemsPerRow = 15,
          scale = 100,
          width = 700,
          height = 500,
          opacity = 89,
          sizeMode = "content",
          snapToContent = true,
        },
        [const.BAG_KIND.GUILD] = {
          columnCount = 1,
          itemsPerRow = 15,
          scale = 100,
          width = 700,
          height = 500,
          opacity = 89,
          sizeMode = "content",
          snapToContent = true,
        },
      },
    },
    views = {
      [const.BAG_KIND.BACKPACK] = const.BAG_VIEW.SECTION_GRID,
      [const.BAG_KIND.BANK] = const.BAG_VIEW.SECTION_GRID,
      [const.BAG_KIND.GUILD] = const.BAG_VIEW.SECTION_GRID,
    },
    previousViews = {
      [const.BAG_KIND.BACKPACK] = const.BAG_VIEW.SECTION_GRID,
      [const.BAG_KIND.BANK] = const.BAG_VIEW.SECTION_GRID,
      [const.BAG_KIND.GUILD] = const.BAG_VIEW.SECTION_GRID,
    },
    ---@type table<string, CustomCategoryFilter>
    customCategoryFilters = {},
    ---@type table<string, CustomCategoryFilter>
    ephemeralCategoryFilters = {},
    -- Each equipment set's category, by the set's ID: what the player set for it and the name it last had (DB:GetGearSet,
    -- category-lifecycle.md §12).
    ---@type table<number, GearSetRecord>
    gearSets = {},
    ---@type table<number, string>
    customCategoryIndex = {},
    categoryFilters = {
      [const.BAG_KIND.BACKPACK] = {
        Type = true,
        Subtype = false,
        Expansion = false,
        TradeSkill = false,
        RecentItems = true,
        GearSet = true,
        EquipmentLocation = true,
      },
      [const.BAG_KIND.BANK] = {
        Type = true,
        Subtype = false,
        Expansion = false,
        TradeSkill = false,
        RecentItems = true,
        GearSet = true,
        EquipmentLocation = true,
      },
      [const.BAG_KIND.GUILD] = {
        Type = true,
        Subtype = false,
        Expansion = false,
        TradeSkill = false,
        RecentItems = true,
        GearSet = true,
        EquipmentLocation = true,
      },
    },
    ---@type table<string, boolean>
    lockedItems = {},
    ---@type number
    newItemTime = 300,
    -- Groups feature: virtual tabs for organizing categories in backpack
    ---@type table<BagKind, table<number, Group>>
    groups = {
      [const.BAG_KIND.BACKPACK] = {
        [1] = {
          id = 1,
          name = "Backpack",
          order = 1,
          kind = const.BAG_KIND.BACKPACK,
          isDefault = true,
        },
      },
      [const.BAG_KIND.BANK] = {},
      [const.BAG_KIND.GUILD] = {},
    },
    ---@type table<BagKind, number>
    groupCounter = {
      [const.BAG_KIND.BACKPACK] = 1,
      [const.BAG_KIND.BANK] = 0,
      [const.BAG_KIND.GUILD] = 0,
    },
    ---@type table<BagKind, table<string, number>|table<number, table<string, number>>>
    categoryToGroup = {
      [const.BAG_KIND.BACKPACK] = {},
      [const.BAG_KIND.BANK] = addon.isRetail and {
        [Enum.BankType and Enum.BankType.Character or 0] = {},
        [Enum.BankType and Enum.BankType.Account or 2] = {},
      } or {},
      [const.BAG_KIND.GUILD] = {},
    },
    ---@type table<BagKind, number>
    activeGroup = {
      [const.BAG_KIND.BACKPACK] = 1,
      [const.BAG_KIND.BANK] = 1,
      [const.BAG_KIND.GUILD] = 1,
    },
    ---@type table<BagKind, boolean>
    groupsEnabled = {
      [const.BAG_KIND.BACKPACK] = true,
      [const.BAG_KIND.BANK] = true,
      [const.BAG_KIND.GUILD] = false,
    },
    -- Hide Empty Groups: a bag leaves out the tab of a group with nothing in it (groups.md §3).
    ---@type table<BagKind, boolean>
    hideEmptyGroups = {
      [const.BAG_KIND.BACKPACK] = false,
      [const.BAG_KIND.BANK] = false,
      [const.BAG_KIND.GUILD] = false,
    },
    -- Profile system migration flag
    __profileSystemMigrated = false,
    -- Bank categories scoped by bankType migration flag
    __bankCategoriesScopedByBankType = false,
    -- Saved backpack dump for testing and debugging
    debugBackpackDump = {},
  },
  -- Account wide: shared by every character and profile.
  global = {
    -- The newest changelog release the player has seen (its id), and whether the changelog
    -- opens by itself on login when there is a release they have not seen.
    changelog = { lastSeen = 0, autoOpen = true },
    -- What each /bbdb dump read of the character's equipment sets, kept across dumps, characters and profiles
    -- (DB:AddDebugEquipmentSets).
    debugEquipmentSets = {},
  },
  char = {}
}
