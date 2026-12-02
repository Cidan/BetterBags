local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

-- Required globals for constants loading
_G.Enum = _G.Enum or {}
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
  Keyring = -2,
}
_G.Enum.ItemQuality = {
  Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4,
  Legendary = 5, Artifact = 6, Heirloom = 7, WoWToken = 8,
  Good = 2, Standard = 1,
}
_G.Enum.ItemClass = {
  Tradegoods = 7,
}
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

_G.INVSLOT_HEAD = 1
_G.INVSLOT_NECK = 2
_G.INVSLOT_SHOULDER = 3
_G.INVSLOT_BODY = 4
_G.INVSLOT_CHEST = 5
_G.INVSLOT_WAIST = 6
_G.INVSLOT_LEGS = 7
_G.INVSLOT_FEET = 8
_G.INVSLOT_WRIST = 9
_G.INVSLOT_HAND = 10
_G.INVSLOT_FINGER1 = 11
_G.INVSLOT_FINGER2 = 12
_G.INVSLOT_TRINKET1 = 13
_G.INVSLOT_TRINKET2 = 14
_G.INVSLOT_BACK = 15
_G.INVSLOT_MAINHAND = 16
_G.INVSLOT_OFFHAND = 17
_G.INVSLOT_RANGED = 18
_G.INVSLOT_TABARD = 19

_G.C_Item = _G.C_Item or {}
_G.C_Item.GetItemSubClassInfo = function(_, subclassID)
  return "SubClass " .. tostring(subclassID)
end

_G.ITEM_QUALITY0_DESC = "Poor"
_G.ITEM_QUALITY1_DESC = "Common"
_G.ITEM_QUALITY2_DESC = "Uncommon"
_G.ITEM_QUALITY3_DESC = "Rare"
_G.ITEM_QUALITY4_DESC = "Epic"
_G.ITEM_QUALITY5_DESC = "Legendary"
_G.ITEM_QUALITY6_DESC = "Artifact"
_G.ITEM_QUALITY7_DESC = "Heirloom"
_G.ITEM_QUALITY8_DESC = "WoWToken"

_G.LE_EXPANSION_CLASSIC = 0
_G.LE_EXPANSION_BURNING_CRUSADE = 1
_G.LE_EXPANSION_WRATH_OF_THE_LICH_KING = 2
_G.LE_EXPANSION_CATACLYSM = 3
_G.LE_EXPANSION_MISTS_OF_PANDARIA = 4
_G.LE_EXPANSION_WARLORDS_OF_DRAENOR = 5
_G.LE_EXPANSION_LEGION = 6
_G.LE_EXPANSION_BATTLE_FOR_AZEROTH = 7
_G.LE_EXPANSION_SHADOWLANDS = 8
_G.LE_EXPANSION_DRAGONFLIGHT = 9
_G.LE_EXPANSION_WAR_WITHIN = 10
_G.LE_EXPANSION_MIDNIGHT = 11

_G.EXPANSION_NAME0 = "Classic"
_G.EXPANSION_NAME1 = "Burning Crusade"
_G.EXPANSION_NAME2 = "Wrath of the Lich King"
_G.EXPANSION_NAME3 = "Cataclysm"
_G.EXPANSION_NAME4 = "Mists of Pandaria"
_G.EXPANSION_NAME5 = "Warlords of Draenor"
_G.EXPANSION_NAME6 = "Legion"
_G.EXPANSION_NAME7 = "Battle for Azeroth"
_G.EXPANSION_NAME8 = "Shadowlands"
_G.EXPANSION_NAME9 = "Dragonflight"
_G.EXPANSION_NAME10 = "The War Within"
_G.EXPANSION_NAME11 = "Midnight"

-- Stub dependencies
local L = StubBetterBagsModule("Localization")
L.G = function(self, key) return key end

describe("Constants Module Offsets", function()
  before_each(function()
    addon.modules["Constants"] = nil
    local aceAddon = LibStub("AceAddon-3.0")
    if aceAddon.addons["BetterBags_Constants"] then
      aceAddon.addons["BetterBags_Constants"] = nil
    end
  end)

  after_each(function()
    addon.modules["Constants"] = nil
    local aceAddon = LibStub("AceAddon-3.0")
    if aceAddon.addons["BetterBags_Constants"] then
      aceAddon.addons["BetterBags_Constants"] = nil
    end
  end)

  it("should have SCROLLBAR_WIDTH defined in the default constants offsets", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_not_nil(const.OFFSETS)
    assert.are.equal(14, const.OFFSETS.SCROLLBAR_WIDTH)
  end)

  -- Snap to Content (window.md, snapping) is on for every bag window in every view.
  it("snaps every bag window to its content by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local count = 0
    for _, kinds in pairs(const.DATABASE_DEFAULTS.profile.size) do
      for _, info in pairs(kinds) do
        assert.is_true(info.snapToContent)
        count = count + 1
      end
    end
    assert.is_true(count >= 4)
  end)

  -- Issue #1350: Flash Stacks (showNewItemFlash) had no reader after the views were rewritten (#1008) and was removed.
  it("defaults each bag's new items to All Items Recent alone", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local count = 0
    for _, info in pairs(const.DATABASE_DEFAULTS.profile.newItems) do
      assert.are.same({ markRecentItems = true }, info)
      count = count + 1
    end
    assert.are.equal(3, count)
  end)

  -- Issue #1300: a quiver's empty slots drew the herb leaf, the one glyph every specialized bag shared. Each bag
  -- type now has its own (item-drawing.md §11, tools/textures/next_icons.py): every bag family a bag holds, and the
  -- retail Reagent Bag, a file of its own BetterBags ships; a bag type with none draws the reagent glyph (asked:
  -- "bags we don't know should just get the general glyph for a reagent").
  it("gives every specialized bag type a glyph of its own, shipped with BetterBags", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local icons = "Interface\\AddOns\\BetterBags\\textures\\next\\icons\\"
    local names = {
      [1] = "quiver", [2] = "ammopouch", [4] = "soulbag", [8] = "leatherworking", [16] = "inscription",
      [32] = "herb", [64] = "enchanting", [128] = "engineering", [256] = "keyring", [512] = "gem",
      [1024] = "mining", [32768] = "tacklebox", [65536] = "cooking", [const.REAGENT_BAG_FAMILY_KEY] = "reagentbag",
    }
    local want = {}
    for family, name in pairs(names) do want[family] = icons .. name .. ".png" end
    assert.are.same(want, const.EMPTY_SLOT_FAMILY_ICON)
    assert.are.equal(icons .. "reagentbag.png", const.EMPTY_SLOT_FAMILY_ICON_DEFAULT)
    for family, path in pairs(const.EMPTY_SLOT_FAMILY_ICON) do
      local file = path:gsub("^Interface\\AddOns\\BetterBags\\", ""):gsub("\\", "/")
      local f = io.open(file, "rb")
      assert.is_not_nil(f, tostring(family) .. ": " .. file .. " (tools/textures/next_icons.py)")
      local data = f:read("*a")
      f:close()
      local function u32(i)
        local a, b, c, d = data:byte(i, i + 3)
        return ((a * 256 + b) * 256 + c) * 256 + d
      end
      assert.are.equal("\137PNG\r\n\26\n", data:sub(1, 8), file)
      assert.are.same({ 64, 64, 8, 6 }, { u32(17), u32(21), data:byte(25), data:byte(26) }, file .. ": 64 x 64 RGBA")
    end
  end)

  -- Asked (#471): "we keep current behavior as the default". Every interaction opens the backpack and closes it
  -- again until the player picks otherwise (interaction-bags.md). Blizzard's Character panel leaves it as it is (#1378),
  -- as it did before the setting.
  it("opens and closes the backpack at every interaction by default, and leaves it with the Character panel", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.are.same({ TradePartner = "openClose", Banker = "openClose", AccountBanker = "openClose",
      Merchant = "openClose", MailInfo = "openClose", Auctioneer = "openClose", GuildBanker = "openClose",
      VoidStorageBanker = "openClose", ScrappingMachine = "openClose", ItemUpgrade = "openClose",
      CharacterFrame = "none" },
      const.DATABASE_DEFAULTS.profile.interactionBags)
  end)

  -- Items, sections and rows only glide to their new places when the player turns it on
  -- (render-pipeline.md §4c).
  -- BetterBags Next's full size bags start on opposite edges of the screen, not chained (next-panels.md §12h, #1417);
  -- small bags never chain (asked: "don't add the whole docking mechanism back"): no small layout to save.
  it("keeps BetterBags Next's full size bags apart by default, and saves no small chain", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.are.equal("apart", const.DATABASE_DEFAULTS.profile.nextChain)
    assert.is_nil(const.DATABASE_DEFAULTS.profile.nextSmallChain)
  end)

  -- BetterBags Next's panels start small until switched to full (asked: "by default, bags in next start in minimized
  -- mode"; docs/next-small-mode.md).
  it("starts BetterBags Next's panels small, with no small places saved, by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.are.equal("small", const.DATABASE_DEFAULTS.profile.nextSize)
    assert.are.same({}, const.DATABASE_DEFAULTS.profile.nextSmallPlaces)
    -- Held corners and anchors (docs/next-bag-anchor.md): none placed, every anchor free.
    assert.are.same({}, const.DATABASE_DEFAULTS.profile.nextSmallCorners)
    assert.are.same({}, const.DATABASE_DEFAULTS.profile.nextAnchorStates)
    assert.are.same({}, const.DATABASE_DEFAULTS.profile.nextSmallSizes)
    assert.are.equal("Default", const.DATABASE_DEFAULTS.profile.nextTheme)
  end)

  -- Each BetterBags Next bag's Size tab (docs/next-appearance-size.md, next-settings.md §4), by kind, the vendor's under
  -- UNDEFINED (next/vendor.lua): the theme's icons and the bag at its size; Fit Names While Open off (next.md §14g, asked:
  -- "default disable"); Autosize on (next-small-autosize.md, asked: "it should default on i think"), but the vendor's
  -- (asked: "the default for vendor is to have autosize off actually"). Asked: "defaults for all bags are the current defaults".
  it("sizes each of BetterBags Next's bags by itself: 100%, names fitted as they open, autosized but the vendor", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local options = const.DATABASE_DEFAULTS.profile.nextSizeOptions
    local K = const.BAG_KIND
    for _, kind in ipairs({ K.BACKPACK, K.BANK, K.GUILD }) do
      assert.are.same({ iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = true }, options[kind], kind)
    end
    assert.are.same({ iconScale = 100, bagScale = 100, fitNamesWhileOpen = false, autosize = false }, options[K.UNDEFINED],
      "the vendor's")
    for _, old in ipairs({ "nextIconScale", "nextBagScale", "nextFitNamesWhileOpen", "nextAutosize" }) do
      assert.is_nil(const.DATABASE_DEFAULTS.profile[old], old .. ": one for every bag no more")
    end
  end)

  -- BetterBags Next's currencies (currency.md §6). Asked: cap bars off by default.
  it("shows BetterBags Next's currencies without cap bars, with gains, until told", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local options = const.DATABASE_DEFAULTS.profile.nextCurrency
    assert.is_false(options.capBars)
    assert.is_true(options.gains)
    assert.is_true(options.hideEmpty)
    assert.is_true(options.itemsEverywhere)
    assert.are.equal("row", options.layout)
    assert.are.equal(100, options.scale)
    assert.is_true(options.background)
    assert.is_false(options.hideInCombat)
    -- Asked: the tracker grows left from its right edge ("most people tend to be right handed"); in a column or a
    -- list, down from its top.
    assert.are.equal("left", options.growX)
    assert.are.equal("down", options.growY)
  end)

  -- BetterBags Next's Food & Drink bar (food-drink.md §5). Conjured Items First is on by default (issue #1379: the
  -- player asked for a toggle to opt out of it).
  it("picks conjured food and drink first, then the highest item level, until told", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local options = const.DATABASE_DEFAULTS.profile.nextFoodDrink
    assert.are.equal("highest", options.pick)
    assert.is_true(options.conjuredFirst)
  end)

  -- Asked: "a toggle of 'clamp bags to screen', and it should default to off" (window.md §3a).
  it("leaves clamping the bags to the screen off by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_false(const.DATABASE_DEFAULTS.profile.clampBagsToScreen)
  end)

  -- BetterBags Next's Animation switches (next-themes.md §20): every effect on until the player turns it off; these are
  -- the only names there are (DB:GetNextAnimation refuses any other).
  it("turns every BetterBags Next effect on by default, the Transporter's too", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local on = const.DATABASE_DEFAULTS.profile.nextAnimation
    local names = { "sparkles", "titleCloud", "ornaments", "glitch", "rain", "shatter",
      "snow", "smoke", "bats", "beam", "paper", "stopMotion", "glassRain", "lightning", "sheen" }
    local count = 0
    for _ in pairs(on) do count = count + 1 end
    assert.are.equal(#names, count)
    for _, name in ipairs(names) do
      assert.is_true(on[name], name)
    end
    -- A glass theme's tint (next-themes-glass.md §26): 60% until the player sets it.
    assert.are.equal(60, const.DATABASE_DEFAULTS.profile.nextGlassTint)
  end)

  -- Asked: "2 columns, side to side, wide sections on, wide column limit of 2, and sort order is descending for sections by
  -- default. do this for all bags", then: "i did mean bbn here". The classic bags keep their own, alphabetical.
  it("starts every bag in two columns, side to side, wide sections spanning them, its largest section first", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local profile = const.DATABASE_DEFAULTS.profile
    local kinds = { const.BAG_KIND.BACKPACK, const.BAG_KIND.BANK, const.BAG_KIND.GUILD }
    for _, kind in ipairs(kinds) do
      assert.are.equal(2, profile.nextSectionColumns[kind], "columns of bag " .. kind)
      assert.are.equal("across", profile.nextSectionFill[kind], "fill of bag " .. kind)
      assert.is_false(profile.nextSectionCompact[kind], "compact sections off")
      assert.is_false(profile.nextSectionGap[kind], "no gap between sections")
      assert.is_true(profile.nextSectionSpan[kind], "wide sections of bag " .. kind)
      assert.are.equal(2, profile.nextSectionWideRows[kind], "wide column limit of bag " .. kind)
      for _, view in ipairs({ const.BAG_VIEW.SECTION_GRID, const.BAG_VIEW.SECTION_ALL_BAGS }) do
        assert.are.equal(const.SECTION_SORT_TYPE.SIZE_DESCENDING, profile.nextSectionSort[kind][view],
          "section sort of bag " .. kind .. " in view " .. view)
        assert.are.equal(const.SECTION_SORT_TYPE.ALPHABETICALLY, profile.sectionSort[kind][view],
          "the classic bags' section sort of bag " .. kind .. " in view " .. view)
      end
    end
  end)

  it("leaves animating item movement off by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_false(const.DATABASE_DEFAULTS.profile.animateItemMovement)
  end)

  -- BetterBagsNext is an experiment the player turns on (next.md).
  it("leaves BetterBags Next off by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_false(const.DATABASE_DEFAULTS.profile.nextEnabled)
  end)

  -- BetterBags Next's vendor and guild bank stand in for Blizzard's frames unless switched off (#1262), and the
  -- QuickFind integration is on while QuickFind is loaded, as before these switches.
  it("leaves BetterBags Next's vendor and guild bank windows and the QuickFind integration on by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_true(const.DATABASE_DEFAULTS.profile.nextVendorEnabled)
    assert.is_true(const.DATABASE_DEFAULTS.profile.nextGuildBankEnabled)
    assert.is_true(const.DATABASE_DEFAULTS.profile.quickFindEnabled)
  end)

  -- Asked: the items quests ask for go to the Quest section, outlined, unless switched off (quest-items.md).
  it("moves the items quests ask for to the Quest section by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_true(const.DATABASE_DEFAULTS.profile.questItemsInQuestSection)
  end)

  -- Issue #202: a keystone's level shows on its button unless switched off, in the bags that can hold one.
  it("shows keystone levels in the backpack and the bank by default", function()
    loadfile("core/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    local itemLevel = const.DATABASE_DEFAULTS.profile.itemLevel
    assert.is_true(itemLevel[const.BAG_KIND.BACKPACK].keystone)
    assert.is_true(itemLevel[const.BAG_KIND.BANK].keystone)
  end)

  it("should have SCROLLBAR_WIDTH defined in the era constants offsets", function()
    loadfile("core/constants.lua")("BetterBags")
    loadfile("core/era/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_not_nil(const.OFFSETS)
    assert.are.equal(14, const.OFFSETS.SCROLLBAR_WIDTH)
  end)

  it("should have SCROLLBAR_WIDTH defined in the classic constants offsets", function()
    loadfile("core/constants.lua")("BetterBags")
    loadfile("core/classic/constants.lua")("BetterBags")
    local const = addon:GetModule("Constants")
    assert.is_not_nil(const.OFFSETS)
    assert.are.equal(14, const.OFFSETS.SCROLLBAR_WIDTH)
  end)

  describe("dynamic bank tab sizing", function()
    local addedKeys

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end

    before_each(function()
      addon.modules["Constants"] = nil
      local aceAddon = LibStub("AceAddon-3.0")
      if aceAddon.addons["BetterBags_Constants"] then
        aceAddon.addons["BetterBags_Constants"] = nil
      end
      addedKeys = {}
    end)

    after_each(function()
      -- Remove any bank tab enum members added by a test so the default 6+5
      -- retail shape is restored for other specs.
      for _, key in ipairs(addedKeys) do
        _G.Enum.BagIndex[key] = nil
      end
    end)

    it("yields the 6+5 retail shape from a live-retail enum", function()
      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")
      assert.are.equal(6, #const.BANK_ONLY_BAGS_LIST)
      assert.are.equal(6, countKeys(const.BANK_ONLY_BAGS))
      -- BANK_BAGS also carries the main Characterbanktab container (6 tabs + 1).
      assert.are.equal(7, countKeys(const.BANK_BAGS))
      assert.are.equal(5, countKeys(const.ACCOUNT_BANK_BAGS))
      assert.are.equal(5, #const.ACCOUNT_BANK_BAGS_LIST)
      -- Tabs beyond the retail cap must not be present.
      assert.is_nil(const.BANK_ONLY_BAGS[Enum.BagIndex.CharacterBankTab_6 + 1])
    end)

    it("expands to 9+9 when the enum exposes Camelot's extra tabs", function()
      -- Simulate WoW: Forever (Camelot), which adds CharacterBankTab_7..9 and
      -- AccountBankTab_6..9 to Enum.BagIndex.
      local charBase = Enum.BagIndex.CharacterBankTab_6
      for i = 7, 9 do
        local key = "CharacterBankTab_" .. i
        _G.Enum.BagIndex[key] = charBase + (i - 6)
        table.insert(addedKeys, key)
      end
      local acctBase = Enum.BagIndex.AccountBankTab_5
      for i = 6, 9 do
        local key = "AccountBankTab_" .. i
        _G.Enum.BagIndex[key] = acctBase + (i - 5)
        table.insert(addedKeys, key)
      end

      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")

      assert.are.equal(9, #const.BANK_ONLY_BAGS_LIST)
      assert.are.equal(9, countKeys(const.BANK_ONLY_BAGS))
      assert.are.equal(10, countKeys(const.BANK_BAGS))
      assert.are.equal(9, countKeys(const.ACCOUNT_BANK_BAGS))
      assert.are.equal(9, #const.ACCOUNT_BANK_BAGS_LIST)

      -- The new tabs resolve to their enum values in every derived table.
      assert.are.equal(Enum.BagIndex.CharacterBankTab_9, const.BANK_ONLY_BAGS[Enum.BagIndex.CharacterBankTab_9])
      assert.are.equal(Enum.BagIndex.CharacterBankTab_9, const.BANK_BAGS[Enum.BagIndex.CharacterBankTab_9])
      assert.are.equal(Enum.BagIndex.AccountBankTab_9, const.ACCOUNT_BANK_BAGS[Enum.BagIndex.AccountBankTab_9])
      assert.are.equal(Enum.BagIndex.AccountBankTab_9, const.ACCOUNT_BANK_BAGS_LIST[9])

      -- BANK_TAB covers every character and account tab plus the aliases.
      assert.are.equal(Enum.BagIndex.CharacterBankTab_9, const.BANK_TAB[Enum.BagIndex.CharacterBankTab_9])
      assert.are.equal(Enum.BagIndex.AccountBankTab_9, const.BANK_TAB[Enum.BagIndex.AccountBankTab_9])
      assert.are.equal(Enum.BagIndex.Characterbanktab, const.BANK_TAB.BANK)
      assert.are.equal(Enum.BagIndex.AccountBankTab_1, const.BANK_TAB.ACCOUNT_BANK_1)
    end)

    it("preserves BANK_ONLY_BAGS_LIST ordering by tab index", function()
      for i = 7, 9 do
        local key = "CharacterBankTab_" .. i
        _G.Enum.BagIndex[key] = Enum.BagIndex.CharacterBankTab_6 + (i - 6)
        table.insert(addedKeys, key)
      end
      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")
      for i = 1, 9 do
        assert.are.equal(Enum.BagIndex["CharacterBankTab_" .. i], const.BANK_ONLY_BAGS_LIST[i])
      end
    end)
  end)

  describe("addon.isForever normalization", function()
    local savedIsForever
    before_each(function() savedIsForever = addon.isForever end)
    after_each(function() addon.isForever = savedIsForever end)

    it("normalizes an unset flag to false (retail/classic are never Forever)", function()
      addon.isForever = nil
      loadfile("core/constants.lua")("BetterBags")
      assert.is_false(addon.isForever)
    end)

    it("preserves the flag set by core/forever.lua (Camelot stays Forever)", function()
      addon.isForever = true
      loadfile("core/constants.lua")("BetterBags")
      assert.is_true(addon.isForever)
    end)
  end)

  describe("warbank availability (no warbank on Forever)", function()
    local savedIsForever, savedHasWarbank

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end

    before_each(function()
      savedIsForever = addon.isForever
      savedHasWarbank = addon.hasWarbank
      addon.modules["Constants"] = nil
      local aceAddon = LibStub("AceAddon-3.0")
      if aceAddon.addons["BetterBags_Constants"] then
        aceAddon.addons["BetterBags_Constants"] = nil
      end
    end)

    after_each(function()
      addon.isForever = savedIsForever
      addon.hasWarbank = savedHasWarbank
    end)

    it("populates account bank tables and sets hasWarbank on live retail", function()
      addon.isForever = nil
      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")
      assert.is_true(addon.hasWarbank)
      assert.are.equal(5, countKeys(const.ACCOUNT_BANK_BAGS))
      assert.are.equal(5, #const.ACCOUNT_BANK_BAGS_LIST)
    end)

    it("leaves account bank tables empty and clears hasWarbank on Forever", function()
      addon.isForever = true
      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")
      assert.is_false(addon.hasWarbank)
      -- Account tables exist but are empty, so every table-driven warbank site is inert.
      assert.are.equal(0, countKeys(const.ACCOUNT_BANK_BAGS))
      assert.are.equal(0, #const.ACCOUNT_BANK_BAGS_LIST)
      -- Character bank tabs are unaffected.
      assert.are.equal(6, #const.BANK_ONLY_BAGS_LIST)
    end)
  end)

  -- Issue #1121: Forever has a keyring (Enum.BagIndex.Keyring, Blizzard's KEYRING_CONTAINER),
  -- read with the backpack as on Classic Era; live retail's enum keeps a Keyring member but
  -- the game has no keyring.
  describe("keyring (Forever only)", function()
    local savedIsForever, savedHasWarbank

    before_each(function()
      savedIsForever = addon.isForever
      savedHasWarbank = addon.hasWarbank
      addon.modules["Constants"] = nil
      local aceAddon = LibStub("AceAddon-3.0")
      if aceAddon.addons["BetterBags_Constants"] then
        aceAddon.addons["BetterBags_Constants"] = nil
      end
    end)

    after_each(function()
      addon.isForever = savedIsForever
      addon.hasWarbank = savedHasWarbank
    end)

    it("reads the keyring with the backpack on Forever, without a bag slot button", function()
      addon.isForever = true
      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")
      local keyring = Enum.BagIndex.Keyring
      assert.are.equal(keyring, const.BACKPACK_BAGS[keyring])
      assert.are.equal(keyring, const.BACKPACK_ONLY_BAGS[keyring])
      for _, bagid in ipairs(const.BACKPACK_ONLY_BAGS_LIST) do
        assert.are_not.equal(keyring, bagid)
      end
      assert.is_nil(const.BANK_BAGS[keyring])
    end)

    it("has no keyring on live retail", function()
      addon.isForever = nil
      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")
      assert.is_nil(const.BACKPACK_BAGS[Enum.BagIndex.Keyring])
      assert.is_nil(const.BACKPACK_ONLY_BAGS[Enum.BagIndex.Keyring])
    end)

    -- Blizzard's own bags leave the keyring out while the game disables it
    -- (ContainerFrame_IsHeldBag checks C_ActionBar.ShouldShowKeyring).
    it("leaves the keyring out on Forever while the game disables it", function()
      addon.isForever = true
      _G._keyringEnabled = false
      loadfile("core/constants.lua")("BetterBags")
      _G._keyringEnabled = nil
      local const = addon:GetModule("Constants")
      assert.is_nil(const.BACKPACK_BAGS[Enum.BagIndex.Keyring])
      assert.is_nil(const.BACKPACK_ONLY_BAGS[Enum.BagIndex.Keyring])
    end)
  end)

  describe("client flavor detection (WOW_PROJECT_ID)", function()
    local PROJECT_GLOBALS = {
      "WOW_PROJECT_ID", "WOW_PROJECT_MAINLINE", "WOW_PROJECT_CLASSIC",
      "WOW_PROJECT_BURNING_CRUSADE_CLASSIC", "WOW_PROJECT_CATACLYSM_CLASSIC",
      "WOW_PROJECT_MISTS_CLASSIC", "WOW_PROJECT_CAMELOT",
    }
    local ADDON_FLAGS = {
      "isRetail", "isClassic", "isBCC", "isCata", "isMists", "isAnniversary",
      "isForever", "hasWarbank", "isMidnight", "tocVersion",
    }
    local savedGlobals, savedFlags, savedBagIndex

    local function countKeys(t)
      local n = 0
      for _ in pairs(t) do n = n + 1 end
      return n
    end

    -- Enum.BagIndex exactly as WoW: Forever 1.60.1 (70170) declares it
    -- (Blizzard_APIDocumentationGenerated/BagIndexConstantsDocumentation.lua on the
    -- forever branch): retail-shaped, with no Bank / BankBag_N / Reagentbank members,
    -- -1 is the Keyring, and 9 character + 9 account bank tabs.
    local function camelotBagIndex()
      local t = {
        Accountbanktab = -3, Characterbanktab = -2, Keyring = -1,
        Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5,
      }
      for i = 1, 9 do
        t["CharacterBankTab_" .. i] = 5 + i
        t["AccountBankTab_" .. i] = 14 + i
      end
      return t
    end

    -- Blizzard_ProjectConstants/ProjectConstants.lua defines only MAINLINE and
    -- CLASSIC on retail-engine clients. Camelot/ProjectConstants.lua
    -- ([AllowLoadGameType camelot], new in 1.60.1 (70170)) adds
    -- WOW_PROJECT_CAMELOT = 18 and sets WOW_PROJECT_ID to it.
    local function setProject(projectID, camelotConstant)
      for _, name in ipairs(PROJECT_GLOBALS) do _G[name] = nil end
      _G.WOW_PROJECT_MAINLINE = 1
      _G.WOW_PROJECT_CLASSIC = 2
      _G.WOW_PROJECT_CAMELOT = camelotConstant
      _G.WOW_PROJECT_ID = projectID
    end

    before_each(function()
      savedGlobals, savedFlags = {}, {}
      for _, name in ipairs(PROJECT_GLOBALS) do savedGlobals[name] = _G[name] end
      for _, name in ipairs(ADDON_FLAGS) do savedFlags[name] = addon[name] end
      savedBagIndex = _G.Enum.BagIndex
    end)

    after_each(function()
      for _, name in ipairs(PROJECT_GLOBALS) do _G[name] = savedGlobals[name] end
      for _, name in ipairs(ADDON_FLAGS) do addon[name] = savedFlags[name] end
      _G.Enum.BagIndex = savedBagIndex
    end)

    it("treats the Camelot project (1.60.1 70170+) as a retail-engine client and loads", function()
      setProject(18, 18)
      _G.Enum.BagIndex = camelotBagIndex()
      addon.isForever = true -- set by core/forever.lua via BetterBags_Camelot.toc

      assert.has_no.errors(function()
        loadfile("core/constants.lua")("BetterBags")
      end)
      local const = addon:GetModule("Constants")

      assert.is_true(addon.isRetail)
      assert.is_false(addon.isClassic)
      assert.is_false(addon.isBCC)
      assert.is_false(addon.isCata)
      assert.is_false(addon.isMists)
      assert.is_false(addon.isAnniversary)
      assert.is_true(addon.isForever)
      assert.is_false(addon.hasWarbank)

      -- Retail-shaped bank tables: Characterbanktab + 9 character tabs, no warbank,
      -- and never the keyring (-1).
      assert.are.equal(10, countKeys(const.BANK_BAGS))
      assert.are.equal(9, #const.BANK_ONLY_BAGS_LIST)
      assert.is_nil(const.BANK_BAGS[Enum.BagIndex.Keyring])
      assert.are.equal(0, countKeys(const.ACCOUNT_BANK_BAGS))
      assert.are.equal(Enum.BagIndex.Characterbanktab, const.BANK_TAB.BANK)
    end)

    it("detects Forever from the Camelot project ID even without the TOC flag", function()
      setProject(18, 18)
      _G.Enum.BagIndex = camelotBagIndex()
      addon.isForever = nil

      loadfile("core/constants.lua")("BetterBags")

      assert.is_true(addon.isRetail)
      assert.is_true(addon.isForever)
      assert.is_false(addon.hasWarbank)
    end)

    it("still treats pre-70170 Forever builds (mainline project + TOC flag) as Forever retail", function()
      setProject(1, nil)
      _G.Enum.BagIndex = camelotBagIndex()
      addon.isForever = true

      loadfile("core/constants.lua")("BetterBags")

      assert.is_true(addon.isRetail)
      assert.is_true(addon.isForever)
      assert.is_false(addon.hasWarbank)
    end)

    it("leaves live retail detection unchanged (WOW_PROJECT_CAMELOT undefined)", function()
      setProject(1, nil)
      addon.isForever = nil

      loadfile("core/constants.lua")("BetterBags")

      assert.is_true(addon.isRetail)
      assert.is_false(addon.isClassic)
      assert.is_false(addon.isForever)
      assert.is_true(addon.hasWarbank)
    end)

    it("leaves Classic Era detection unchanged", function()
      setProject(2, nil)
      addon.isForever = nil

      loadfile("core/constants.lua")("BetterBags")
      local const = addon:GetModule("Constants")

      assert.is_false(addon.isRetail)
      assert.is_true(addon.isClassic)
      assert.is_false(addon.isForever)
      assert.is_false(addon.hasWarbank)
      assert.are.equal(Enum.BagIndex.Bank, const.BANK_BAGS[Enum.BagIndex.Bank])
    end)
  end)

  -- The guild bank is the data engine's third kind of bag (guild-bank.md §1): its tabs are
  -- containers with ids of their own, above every bag index the client has, so a guild slot's key
  -- ("<container>_<slot>") never names a bag slot.
  describe("guild bank", function()
    local savedLoadUI, savedMaxTabs, savedHasGuildBank

    local function reload()
      addon.modules["Constants"] = nil
      local aceAddon = LibStub("AceAddon-3.0")
      if aceAddon.addons["BetterBags_Constants"] then
        aceAddon.addons["BetterBags_Constants"] = nil
      end
      loadfile("core/constants.lua")("BetterBags")
      return addon:GetModule("Constants")
    end

    before_each(function()
      savedLoadUI = _G.GuildBankFrame_LoadUI
      savedMaxTabs = _G.MAX_GUILDBANK_TABS
      savedHasGuildBank = addon.hasGuildBank
    end)

    after_each(function()
      _G.GuildBankFrame_LoadUI = savedLoadUI
      _G.MAX_GUILDBANK_TABS = savedMaxTabs
      addon.hasGuildBank = savedHasGuildBank
    end)

    it("is a third kind of bag", function()
      local const = reload()
      assert.are.equal(2, const.BAG_KIND.GUILD)
    end)

    it("gives each guild bank tab a container above every bag index", function()
      _G.MAX_GUILDBANK_TABS = 8
      local const = reload()
      local highest = 0
      for _, id in pairs(Enum.BagIndex) do
        if id > highest then highest = id end
      end
      assert.are.equal(8, #const.GUILD_BANK_BAGS_LIST)
      for tab, container in ipairs(const.GUILD_BANK_BAGS_LIST) do
        assert.is_true(container > highest)
        assert.are.equal(tab, const.GUILD_BANK_BAGS[container])
        assert.are.equal(container, const.GUILD_BANK_TAB_CONTAINER[tab])
      end
      assert.are.equal(const.GUILD_BANK_BAGS_LIST[1] + 7, const.GUILD_BANK_BAGS_LIST[8])
      assert.are.equal(98, const.GUILD_BANK_SLOTS)
    end)

    it("is 1000 above tab 0 on a real client's bag indices", function()
      local savedBagIndex = _G.Enum.BagIndex
      -- WoW: Forever 1.60.1's enum: 9 character and 9 account tabs, the highest index 23.
      local forever = {
        Accountbanktab = -3, Characterbanktab = -2, Keyring = -1,
        Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5,
      }
      for i = 1, 9 do
        forever["CharacterBankTab_" .. i] = 5 + i
        forever["AccountBankTab_" .. i] = 14 + i
      end
      _G.Enum.BagIndex = forever
      local ok, const = pcall(reload)
      _G.Enum.BagIndex = savedBagIndex
      assert.is_true(ok, tostring(const))
      assert.are.equal(1001, const.GUILD_BANK_BAGS_LIST[1])
    end)

    it("has as many tabs as the client's guild bank (6 on TBC Anniversary)", function()
      _G.MAX_GUILDBANK_TABS = 6
      local const = reload()
      assert.are.equal(6, #const.GUILD_BANK_BAGS_LIST)
    end)

    it("names the tab of the combined view apart from every guild container", function()
      local const = reload()
      assert.is_nil(const.GUILD_BANK_BAGS[const.GUILD_BANK_ALL_TAB])
    end)

    it("exists where Blizzard's client has a guild bank (GuildBankFrame_LoadUI), not on Classic Era", function()
      _G.GuildBankFrame_LoadUI = function() end
      reload()
      assert.is_true(addon.hasGuildBank)
      _G.GuildBankFrame_LoadUI = nil
      reload()
      assert.is_false(addon.hasGuildBank)
    end)

    it("starts with every per-bag setting the bank has, and its tabs mode off", function()
      local const = reload()
      local profile = const.DATABASE_DEFAULTS.profile
      local GUILD, BANK = const.BAG_KIND.GUILD, const.BAG_KIND.BANK
      local perKind = 0
      for name, value in pairs(profile) do
        if type(value) == "table" and value[BANK] ~= nil and value[const.BAG_KIND.BACKPACK] ~= nil then
          perKind = perKind + 1
          assert.is_not_nil(value[GUILD], name .. " has no guild bank default")
          -- The guild bank has no groups (guild-bank.md §1).
          if name ~= "categoryToGroup" and name ~= "groups" and name ~= "groupCounter" and name ~= "groupsEnabled" then
            assert.are.same(value[BANK], value[GUILD], name)
          end
        end
      end
      for _, view in pairs(const.BAG_VIEW) do
        if profile.size[view] then
          assert.are.same(profile.size[view][BANK], profile.size[view][GUILD])
        end
      end
      assert.is_true(perKind > 15)
      assert.is_false(profile.showGuildBankTabs)
      assert.is_false(profile.groupsEnabled[GUILD])
    end)
  end)
end)
