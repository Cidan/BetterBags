-- tooltip_spec.lua -- Unit tests for data/tooltip.lua (TooltipScanner cache)

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

local debug = StubBetterBagsModule("Debug")
debug.Log = function() end

-- For tooltip tests, set addon as non-retail so it tries to create a GameTooltip
-- (which we'll mock). We'll test cache behavior, not extraction.
addon.isRetail = true

-- Mock WorldFrame for Classic path
_G.WorldFrame = {}

-- data/tooltip.lua resolves Events + Context at file scope and, on retail, registers
-- a TOOLTIP_DATA_UPDATE bucket during Init. Reuse the real modules if they already
-- exist; only load them (which marks them loaded so later specs don't double-register)
-- when absent. Then override the two Events methods we need to observe, restoring them
-- on teardown so nothing leaks into specs that run after this file.
local context = addon:GetModule("Context", true)
if not context then
  LoadBetterBagsModule("core/context.lua")
  context = addon:GetModule("Context")
end
if not context.New then
  context.New = function(_, name) return { _name = name, Event = name } end
end

local events = addon:GetModule("Events", true)
if not events then
  LoadBetterBagsModule("core/events.lua")
  events = addon:GetModule("Events")
end
local origBucketEvent, origSendMessage = events.BucketEvent, events.SendMessage
local capturedBucket, capturedFilter
local sentMessages = {}
local sentOptions = {}
events.BucketEvent = function(_, event, cb, filter)
  if event == "TOOLTIP_DATA_UPDATE" then
    capturedBucket = cb
    capturedFilter = filter
  end
end
events.SendMessage = function(_, _, msg, options)
  table.insert(sentMessages, msg)
  sentOptions[#sentMessages] = options
end

ResetModuleStub("TooltipScanner", "data/tooltip.lua")
LoadBetterBagsModule("data/tooltip.lua")
local tooltipScanner = addon:GetModule("TooltipScanner")

describe("TooltipScanner", function()
  local oldCTooltipInfo

  before_each(function()
    oldCTooltipInfo = _G.C_TooltipInfo
    tooltipScanner:Init()
  end)

  after_each(function()
    _G.C_TooltipInfo = oldCTooltipInfo
  end)

  teardown(function()
    events.BucketEvent = origBucketEvent
    events.SendMessage = origSendMessage
  end)

  -- ─── Cache ──────────────────────────────────────────────────────────────────

  describe("Cache", function()

    it("starts with an empty cache", function()
      assert.are.equal(0, tooltipScanner:GetCacheSize())
    end)

    it("caches tooltip text after extraction", function()
      -- Simulate cached text by inserting directly
      tooltipScanner.cache["guid-1"] = "Thunderfury tooltip text"
      assert.are.equal(1, tooltipScanner:GetCacheSize())
    end)

    it("returns cached text on repeat lookups", function()
      tooltipScanner.cache["guid-1"] = "cached tooltip"
      local text = tooltipScanner:GetTooltipText(0, 1, "guid-1")
      assert.are.equal("cached tooltip", text)
    end)

    it("RemoveFromCache removes a specific entry", function()
      tooltipScanner.cache["guid-1"] = "text1"
      tooltipScanner.cache["guid-2"] = "text2"
      tooltipScanner:RemoveFromCache("guid-1")
      assert.is_nil(tooltipScanner.cache["guid-1"])
      assert.are.equal("text2", tooltipScanner.cache["guid-2"])
      assert.are.equal(1, tooltipScanner:GetCacheSize())
    end)

    it("RemoveFromCache is safe for missing GUIDs", function()
      tooltipScanner:RemoveFromCache("nonexistent") -- should not error
    end)

    it("ClearCache removes all entries", function()
      tooltipScanner.cache["guid-1"] = "text1"
      tooltipScanner.cache["guid-2"] = "text2"
      tooltipScanner.cache["guid-3"] = "text3"
      tooltipScanner:ClearCache()
      assert.are.equal(0, tooltipScanner:GetCacheSize())
    end)

    it("GetCacheSize returns correct count", function()
      tooltipScanner.cache["a"] = "1"
      tooltipScanner.cache["b"] = "2"
      tooltipScanner.cache["c"] = "3"
      assert.are.equal(3, tooltipScanner:GetCacheSize())
    end)
  end)

  -- ─── ExtractRetail ──────────────────────────────────────────────────────────

  describe("ExtractRetail", function()

    it("returns nil and bypasses C_TooltipInfo.GetBagItem for battle pet links", function()
      local oldGetContainerItemLink = C_Container.GetContainerItemLink
      local getBagItemCalled = false
      _G.C_TooltipInfo = {
        GetBagItem = function()
          getBagItemCalled = true
          return {lines = {{leftText = "Some Battle Pet Text", rightText = ""}}}
        end,
      }
      C_Container.GetContainerItemLink = function(bagid, slotid)
        return "|cf10307ff|Hbattlepet:123:1:2:3:4:5:0000000000000000|h[Battle Pet Link]|h|r"
      end

      local text = tooltipScanner:ExtractRetail(0, 1)
      C_Container.GetContainerItemLink = oldGetContainerItemLink
      assert.is_nil(text)
      assert.is_false(getBagItemCalled)
    end)

    it("returns nil when C_TooltipInfo is unavailable", function()
      _G.C_TooltipInfo = nil
      local text = tooltipScanner:ExtractRetail(0, 1)
      assert.is_nil(text)
    end)

    it("returns nil when GetBagItem returns nil", function()
      _G.C_TooltipInfo = {
        GetBagItem = function() return nil end,
      }
      local text = tooltipScanner:ExtractRetail(0, 1)
      assert.is_nil(text)
    end)

    it("returns nil when tooltip has no lines", function()
      _G.C_TooltipInfo = {
        GetBagItem = function() return {lines = {}} end,
      }
      local text = tooltipScanner:ExtractRetail(0, 1)
      assert.is_nil(text)
    end)

    it("extracts left and right text from tooltip lines", function()
      _G.C_TooltipInfo = {
        GetBagItem = function()
          return {
            lines = {
              {leftText = "Thunderfury", rightText = ""},
              {leftText = "Item Level 80", rightText = ""},
              {leftText = "Binds when picked up", rightText = ""},
            },
          }
        end,
      }
      local text = tooltipScanner:ExtractRetail(0, 1)
      assert.is_not_nil(text)
      assert.is_truthy(text:find("Thunderfury"))
      assert.is_truthy(text:find("Item Level 80"))
    end)

    it("includes right-aligned text (stat values)", function()
      _G.C_TooltipInfo = {
        GetBagItem = function()
          return {
            lines = {
              {leftText = "Stamina", rightText = "+50"},
            },
          }
        end,
      }
      local text = tooltipScanner:ExtractRetail(0, 1)
      assert.is_truthy(text:find("Stamina"))
      assert.is_truthy(text:find("%+50"))
    end)
  end)

  -- ─── GetTooltipText caching integration ─────────────────────────────────────

  describe("GetTooltipText", function()

    it("caches results from extraction", function()
      _G.C_TooltipInfo = {
        GetBagItem = function()
          return {
            lines = {{leftText = "Test Item", rightText = ""}},
          }
        end,
      }
      local text = tooltipScanner:GetTooltipText(0, 1, "guid-new")
      assert.are.equal("Test Item", text)
      assert.are.equal("Test Item", tooltipScanner.cache["guid-new"])
    end)

    it("returns cached value without re-extracting", function()
      tooltipScanner.cache["guid-cached"] = "previously cached"
      local extractCalled = false
      _G.C_TooltipInfo = {
        GetBagItem = function()
          extractCalled = true
          return {lines = {{leftText = "Fresh", rightText = ""}}}
        end,
      }
      local text = tooltipScanner:GetTooltipText(0, 1, "guid-cached")
      assert.are.equal("previously cached", text)
      assert.is_false(extractCalled)
    end)

    it("does not cache nil/empty extraction results", function()
      _G.C_TooltipInfo = {
        GetBagItem = function() return nil end,
      }
      tooltipScanner:GetTooltipText(0, 1, "guid-nil")
      assert.is_nil(tooltipScanner.cache["guid-nil"])
    end)

    it("does not cache empty string extraction results", function()
      _G.C_TooltipInfo = {
        GetBagItem = function()
          return {lines = {{leftText = "", rightText = ""}}}
        end,
      }
      tooltipScanner:GetTooltipText(0, 1, "guid-empty")
      assert.is_nil(tooltipScanner.cache["guid-empty"])
    end)
  end)

  -- ─── TOOLTIP_DATA_UPDATE resolution (retail sparse tooltips) ────────────────

  describe("TOOLTIP_DATA_UPDATE resolution", function()
    before_each(function()
      for i = #sentMessages, 1, -1 do sentMessages[i] = nil end
      addon.atBank = false
      -- Cold scan: a sparse tooltip (name only, no "Use:" line) carrying instance 555.
      _G.C_TooltipInfo = {
        GetBagItem = function()
          return { dataInstanceID = 555, lines = {{ leftText = "Minor Healing Potion" }} }
        end,
      }
    end)

    it("records a dataInstanceID -> GUID mapping when scanning a retail tooltip", function()
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      assert.are.equal("guid-potion", tooltipScanner.instanceToGUID[555])
      assert.are.equal(555, tooltipScanner.guidToInstance["guid-potion"])
    end)

    it("invalidates the cached tooltip and recalculates the bags when its instance resolves", function()
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      assert.are.equal("Minor Healing Potion", tooltipScanner.cache["guid-potion"])
      assert.is_function(capturedBucket)

      -- Debounced TOOLTIP_DATA_UPDATE batch resolving instance 555.
      capturedBucket(context:New("t"), { { eventName = "TOOLTIP_DATA_UPDATE", args = { 555 } } })

      assert.is_nil(tooltipScanner.cache["guid-potion"], "stale cache entry must be dropped")
      assert.is_nil(tooltipScanner.instanceToGUID[555])
      assert.is_nil(tooltipScanner.guidToInstance["guid-potion"])
      -- The next sweep re-scans the item (a cache miss) without reading the bags.
      assert.are.same({ "bags/Rederive" }, sentMessages)
      assert.are.same({ backpack = true, bank = false, categoriesUnchanged = true }, sentOptions[1])
    end)

    it("re-scans warm on the next lookup after invalidation", function()
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      capturedBucket(context:New("t"), { { eventName = "TOOLTIP_DATA_UPDATE", args = { 555 } } })
      -- The spell line has now loaded; the next scan must pick up the full text.
      _G.C_TooltipInfo.GetBagItem = function()
        return { dataInstanceID = 555, lines = {
          { leftText = "Minor Healing Potion" },
          { leftText = "Use: Restores 70 to 90 health." },
        } }
      end
      local text = tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      assert.is_truthy(text:find("health"))
      assert.is_truthy(tooltipScanner.cache["guid-potion"]:find("health"))
    end)

    it("ignores updates for unknown or nil dataInstanceIDs (no invalidation, no refresh)", function()
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      capturedBucket(context:New("t"), {
        { eventName = "TOOLTIP_DATA_UPDATE", args = { 999 } }, -- unknown instance
        { eventName = "TOOLTIP_DATA_UPDATE", args = { } },     -- nil dataInstanceID
      })
      assert.are.equal("Minor Healing Potion", tooltipScanner.cache["guid-potion"])
      assert.are.equal(0, #sentMessages)
    end)

    it("recalculates the bank too, but only when at the bank", function()
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      addon.atBank = true
      capturedBucket(context:New("t"), { { eventName = "TOOLTIP_DATA_UPDATE", args = { 555 } } })
      assert.are.same({ "bags/Rederive" }, sentMessages)
      assert.are.same({ backpack = true, bank = true, categoriesUnchanged = true }, sentOptions[1])
    end)

    it("keeps the instance maps 1:1 with the cache when re-scanned under a new instance", function()
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      assert.are.equal("guid-potion", tooltipScanner.instanceToGUID[555])
      -- A later scan of the same GUID reports a different instance id; the old
      -- reverse mapping must not linger.
      tooltipScanner.cache["guid-potion"] = nil
      _G.C_TooltipInfo.GetBagItem = function()
        return { dataInstanceID = 777, lines = {{ leftText = "Minor Healing Potion" }} }
      end
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      assert.is_nil(tooltipScanner.instanceToGUID[555], "old instance mapping must be dropped")
      assert.are.equal("guid-potion", tooltipScanner.instanceToGUID[777])
      assert.are.equal(777, tooltipScanner.guidToInstance["guid-potion"])
    end)

    it("does not register the bucket again on repeated Init (no handler leak)", function()
      local count = 0
      local saved = events.BucketEvent
      events.BucketEvent = function(_, event) if event == "TOOLTIP_DATA_UPDATE" then count = count + 1 end end
      tooltipScanner:Init()
      tooltipScanner:Init()
      events.BucketEvent = saved
      assert.are.equal(0, count, "already hooked; further Inits must not re-register")
    end)

    it("filters updates at the door: only our recorded dataInstanceIDs pass", function()
      assert.is_function(capturedFilter)
      tooltipScanner:GetTooltipText(0, 1, "guid-potion")
      assert.is_true(capturedFilter("TOOLTIP_DATA_UPDATE", 555))
      assert.is_false(capturedFilter("TOOLTIP_DATA_UPDATE", 999))
      assert.is_false(capturedFilter("TOOLTIP_DATA_UPDATE", nil))
      assert.is_false(capturedFilter("TOOLTIP_DATA_UPDATE"))
    end)

    it("stops tracking an item after 3 resolution re-scans so it cannot loop refreshes", function()
      local invalidations = 0
      for _ = 1, 5 do
        tooltipScanner:GetTooltipText(0, 1, "guid-potion")
        local before = #sentMessages
        if capturedFilter("TOOLTIP_DATA_UPDATE", 555) then
          capturedBucket(context:New("t"), { { eventName = "TOOLTIP_DATA_UPDATE", args = { 555 } } })
        end
        if #sentMessages > before then invalidations = invalidations + 1 end
      end
      assert.are.equal(3, invalidations)
      assert.is_nil(tooltipScanner.instanceToGUID[555])
      assert.are.equal("Minor Healing Potion", tooltipScanner.cache["guid-potion"],
        "the text is still cached and searchable; only resolution tracking stops")
    end)
  end)

  -- ─── ExtractClassic ─────────────────────────────────────────────────────────

  describe("ExtractClassic", function()

    local originalIsRetail
    local originalScanTooltip

    before_each(function()
      originalIsRetail = addon.isRetail
      addon.isRetail = false
      -- Re-run Init so it creates the scanTooltip frame for Classic.
      tooltipScanner:Init()
      originalScanTooltip = tooltipScanner.scanTooltip
    end)

    after_each(function()
      addon.isRetail = originalIsRetail
      tooltipScanner.scanTooltip = originalScanTooltip
    end)

    it("returns nil when scanTooltip is not initialized", function()
      tooltipScanner.scanTooltip = nil
      local text = tooltipScanner:ExtractClassic(0, 1)
      assert.is_nil(text)
    end)

    it("returns nil when the tooltip has no lines", function()
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 0 end,
      }
      local text = tooltipScanner:ExtractClassic(0, 1)
      assert.is_nil(text)
    end)

    it("extracts text from left-aligned FontStrings", function()
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 2 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = {GetText = function() return "Item Name" end}
      _G["BetterBagsScanTooltipTextRight1"] = nil
      _G["BetterBagsScanTooltipTextLeft2"] = {GetText = function() return "Binds when picked up" end}
      _G["BetterBagsScanTooltipTextRight2"] = nil
      local text = tooltipScanner:ExtractClassic(0, 1)
      assert.is_not_nil(text)
      assert.is_truthy(text:find("Item Name"))
      assert.is_truthy(text:find("Binds when picked up"))
    end)

    it("extracts text from right-aligned FontStrings (stat values)", function()
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 1 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = {GetText = function() return "Stamina" end}
      _G["BetterBagsScanTooltipTextRight1"] = {GetText = function() return "+42" end}
      local text = tooltipScanner:ExtractClassic(0, 1)
      assert.is_not_nil(text)
      assert.is_truthy(text:find("Stamina"))
      assert.is_truthy(text:find("%+42"))
    end)

    it("skips FontStrings that return empty text", function()
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 2 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = {GetText = function() return "" end}
      _G["BetterBagsScanTooltipTextRight1"] = nil
      _G["BetterBagsScanTooltipTextLeft2"] = {GetText = function() return "Second Line" end}
      _G["BetterBagsScanTooltipTextRight2"] = nil
      local text = tooltipScanner:ExtractClassic(0, 1)
      assert.is_not_nil(text)
      assert.is_falsy(text:find("^%s*$"))
      assert.is_truthy(text:find("Second Line"))
    end)

    it("caps iteration at 30 lines (Classic FontString bug workaround)", function()
      -- Simulate 100 lines but only 30 should be read
      local readCount = 0
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 100 end,
      }
      for i = 1, 100 do
        _G["BetterBagsScanTooltipTextLeft" .. i] = {
          GetText = function() readCount = readCount + 1; return "line" end,
        }
        _G["BetterBagsScanTooltipTextRight" .. i] = nil
      end
      tooltipScanner:ExtractClassic(0, 1)
      assert.is_true(readCount <= 30)
    end)

    it("returns nil when all lines are empty", function()
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 2 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = {GetText = function() return "" end}
      _G["BetterBagsScanTooltipTextRight1"] = nil
      _G["BetterBagsScanTooltipTextLeft2"] = {GetText = function() return "" end}
      _G["BetterBagsScanTooltipTextRight2"] = nil
      local text = tooltipScanner:ExtractClassic(0, 1)
      assert.is_nil(text)
    end)
  end)

  -- ─── GetTooltipText Classic path ────────────────────────────────────────────

  describe("GetTooltipText (Classic)", function()

    local originalIsRetail
    local originalScanTooltip

    before_each(function()
      originalIsRetail = addon.isRetail
      addon.isRetail = false
      tooltipScanner:Init()
      originalScanTooltip = tooltipScanner.scanTooltip
    end)

    after_each(function()
      addon.isRetail = originalIsRetail
      tooltipScanner.scanTooltip = originalScanTooltip
    end)

    it("extracts via the Classic path when not on retail", function()
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 1 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = {GetText = function() return "Classic Tooltip" end}
      _G["BetterBagsScanTooltipTextRight1"] = nil
      local text = tooltipScanner:GetTooltipText(0, 1, "classic-guid")
      assert.are.equal("Classic Tooltip", text)
      assert.are.equal("Classic Tooltip", tooltipScanner.cache["classic-guid"])
    end)
  end)

  -- ─── Init ───────────────────────────────────────────────────────────────────

  describe("Init", function()

    it("creates a scanTooltip frame for non-retail clients", function()
      local originalIsRetail = addon.isRetail
      addon.isRetail = false
      local oldWorldFrame = _G.WorldFrame
      local oldCreateFrame = _G.CreateFrame
      _G.WorldFrame = {}
      local frames = {}
      _G.CreateFrame = function(_, name, _, _)
        local f = {
          SetOwner = function() end,
        }
        table.insert(frames, f)
        return f
      end
      tooltipScanner:Init()
      addon.isRetail = originalIsRetail
      _G.WorldFrame = oldWorldFrame
      _G.CreateFrame = oldCreateFrame
      assert.is_not_nil(tooltipScanner.scanTooltip)
      assert.is_true(#frames >= 1)
    end)

    it("uses nil scanTooltip on retail clients (C_TooltipInfo path)", function()
      local originalIsRetail = addon.isRetail
      addon.isRetail = true
      tooltipScanner:Init()
      addon.isRetail = originalIsRetail
      assert.is_nil(tooltipScanner.scanTooltip)
    end)

    it("resets the cache", function()
      tooltipScanner.cache["x"] = "old"
      tooltipScanner:Init()
      assert.are.equal(0, tooltipScanner:GetCacheSize())
    end)
  end)

  -- BetterBags Next's vendor (next/merchant.lua, next.md §10): a vendor item's tooltip text and
  -- the repair cost of an item, retail through C_TooltipInfo, Classic through the scan tooltip.
  -- A guild bank slot has no item GUID: its text is cached by the item's link (guild-bank.md §3).
  describe("guild bank items", function()
    local saved

    before_each(function()
      saved = { isRetail = addon.isRetail, scan = tooltipScanner.scanTooltip, info = _G.C_TooltipInfo,
        atGuildBank = addon.atGuildBank }
      for i = #sentMessages, 1, -1 do sentMessages[i] = nil end
      for i = #sentOptions, 1, -1 do sentOptions[i] = nil end
    end)

    after_each(function()
      addon.isRetail = saved.isRetail
      tooltipScanner.scanTooltip = saved.scan
      _G.C_TooltipInfo = saved.info
      addon.atGuildBank = saved.atGuildBank
      _G["BetterBagsScanTooltipTextLeft1"] = nil
    end)

    it("joins a guild bank item's tooltip lines on retail, once per link", function()
      addon.isRetail = true
      local scans = 0
      _G.C_TooltipInfo = { GetGuildBankItem = function(tab, slot)
        scans = scans + 1
        assert.are.same({ 2, 7 }, { tab, slot })
        return { lines = { { leftText = "Copper Ore", rightText = "" }, { leftText = "Crafting Reagent" } } }
      end }
      assert.are.equal("Copper Ore Crafting Reagent", tooltipScanner:GetGuildBankItemText(2, 7, "|Hitem:2770|h"))
      assert.are.equal("Copper Ore Crafting Reagent", tooltipScanner:GetGuildBankItemText(2, 7, "|Hitem:2770|h"))
      assert.are.equal(1, scans)
    end)

    it("reads a guild bank item's tooltip from the scan tooltip on Classic", function()
      addon.isRetail = false
      local set
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetGuildBankItem = function(_, tab, slot) set = { tab, slot } end,
        NumLines = function() return 1 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = { GetText = function() return "Linen Cloth" end }
      assert.are.equal("Linen Cloth", tooltipScanner:GetGuildBankItemText(1, 3, "|Hitem:2589|h"))
      assert.are.same({ 1, 3 }, set)
    end)

    it("scans again once the tooltip resolves, and recalculates the open guild bank", function()
      addon.isRetail = true
      addon.atGuildBank = true
      _G.C_TooltipInfo = { GetGuildBankItem = function()
        return { dataInstanceID = 777, lines = { { leftText = "Elixir" } } }
      end }
      tooltipScanner:GetGuildBankItemText(1, 1, "|Hitem:9|h")
      capturedBucket(context:New("t"), { { eventName = "TOOLTIP_DATA_UPDATE", args = { 777 } } })
      assert.are.same({ "bags/Rederive" }, sentMessages)
      assert.are.same({ backpack = true, bank = false, guild = true, categoriesUnchanged = true }, sentOptions[1])
      _G.C_TooltipInfo.GetGuildBankItem = function()
        return { dataInstanceID = 777, lines = { { leftText = "Elixir" }, { leftText = "Use: Agility" } } }
      end
      assert.are.equal("Elixir Use: Agility", tooltipScanner:GetGuildBankItemText(1, 1, "|Hitem:9|h"))
    end)
  end)

  describe("merchants and repair", function()
    local saved

    before_each(function()
      saved = { isRetail = addon.isRetail, scan = tooltipScanner.scanTooltip, info = _G.C_TooltipInfo }
    end)

    after_each(function()
      addon.isRetail = saved.isRetail
      tooltipScanner.scanTooltip = saved.scan
      _G.C_TooltipInfo = saved.info
      _G["BetterBagsScanTooltipTextLeft1"] = nil
      _G["BetterBagsScanTooltipTextRight1"] = nil
      _G["BetterBagsScanTooltipTextLeft2"] = nil
    end)

    it("joins a vendor item's tooltip lines on retail, as for bag items", function()
      addon.isRetail = true
      _G.C_TooltipInfo = { GetMerchantItem = function(index)
        assert.are.equal(4, index)
        return { lines = { { leftText = "Potion", rightText = "" }, { leftText = "Use: heal", rightText = "5 sec" } } }
      end }
      assert.are.equal("Potion Use: heal 5 sec", tooltipScanner:GetMerchantItemText(4))
      _G.C_TooltipInfo = { GetMerchantItem = function() return { lines = {} } end }
      assert.is_nil(tooltipScanner:GetMerchantItemText(4))
    end)

    it("reads a vendor item's tooltip from the scan tooltip on Classic", function()
      addon.isRetail = false
      local set
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetMerchantItem = function(_, index) set = index end,
        NumLines = function() return 2 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = { GetText = function() return "Arrow" end }
      _G["BetterBagsScanTooltipTextRight1"] = nil
      _G["BetterBagsScanTooltipTextLeft2"] = { GetText = function() return "Projectile" end }
      assert.are.equal("Arrow Projectile", tooltipScanner:GetMerchantItemText(3))
      assert.are.equal(3, set)
    end)

    it("reads repair costs from C_TooltipInfo on retail", function()
      addon.isRetail = true
      _G.C_TooltipInfo = {
        GetInventoryItem = function(unit, slot) assert.are.equal("player", unit) return { repairCost = slot * 10 } end,
        GetBagItem = function(bag, slot) return { repairCost = bag * 100 + slot } end,
      }
      assert.are.equal(50, tooltipScanner:GetInventoryRepairCost(5))
      assert.are.equal(203, tooltipScanner:GetBagRepairCost(2, 3))
      _G.C_TooltipInfo = { GetInventoryItem = function() return nil end, GetBagItem = function() return {} end }
      assert.are.equal(0, tooltipScanner:GetInventoryRepairCost(5))
      assert.are.equal(0, tooltipScanner:GetBagRepairCost(2, 3))
    end)

    it("reads repair costs from the scan tooltip on Classic (what its setters return)", function()
      addon.isRetail = false
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetInventoryItem = function(_, unit, slot) return true, false, slot + 1 end,
        SetBagItem = function(_, bag, slot) return false, bag + slot end,
      }
      assert.are.equal(6, tooltipScanner:GetInventoryRepairCost(5))
      assert.are.equal(5, tooltipScanner:GetBagRepairCost(2, 3))
      tooltipScanner.scanTooltip = nil
      assert.are.equal(0, tooltipScanner:GetInventoryRepairCost(5))
    end)
  end)
  -- Two of a tooltip's lines say what an item is, as whole lines: "Toy" (TOY) and "Already known"
  -- (ITEM_SPELL_KNOWN, a UsageRequirement line). Both seen on the two toys of a retail dump
  -- (spec/fixtures/dump_retail_12_1_5.lua). The joined text cannot tell a whole line from words
  -- inside one, so the scan marks them as it reads the lines.
  describe("line marks (toy, already known)", function()
    local saved

    before_each(function()
      saved = { isRetail = addon.isRetail, scan = tooltipScanner.scanTooltip, info = _G.C_TooltipInfo,
        toy = _G.TOY, known = _G.ITEM_SPELL_KNOWN }
      _G.TOY = "Toy"
      _G.ITEM_SPELL_KNOWN = "Already known"
      addon.isRetail = true
      tooltipScanner:Init()
    end)

    after_each(function()
      addon.isRetail = saved.isRetail
      tooltipScanner.scanTooltip = saved.scan
      _G.C_TooltipInfo = saved.info
      _G.TOY, _G.ITEM_SPELL_KNOWN = saved.toy, saved.known
      _G["BetterBagsScanTooltipTextLeft1"] = nil
      _G["BetterBagsScanTooltipTextLeft2"] = nil
    end)

    local function toyTooltip()
      return { lines = {
        { type = 22, leftText = "Flight Master's Whistle" },
        { type = 20, leftText = "Soulbound" },
        { type = 0, leftText = "Toy" },
        { type = 0, leftText = "Use: Adds this toy to your Toy Box." },
        { type = 43, leftText = "Already known" },
      } }
    end

    it("marks a toy and an item already known by their whole lines", function()
      _G.C_TooltipInfo = { GetBagItem = toyTooltip }
      local text, _, marks = tooltipScanner:ExtractRetail(0, 1)
      assert.is_truthy(text:find("Already known", 1, true))
      assert.are.same({ toy = true, known = true }, marks)
    end)

    -- A recipe's tooltip holds the item it makes after a NestedBlock line (TooltipDataLineType 19), in
    -- the same flat list: a toy recipe has the toy's "Toy" line. From a retail dump (12.1.5),
    -- Schematic: Stonebound Lantern, its lines as recorded.
    it("does not take a toy recipe for a toy", function()
      _G.C_TooltipInfo = { GetBagItem = function()
        return { lines = {
          { type = 22, leftText = "Schematic: Stonebound Lantern" },
          { type = 20, leftText = "Warbound" },
          { type = 19, leftText = "" },
          { type = 22, leftText = "\nStonebound Lantern" },
          { type = 0, leftText = "Toy" },
          { type = 0, leftText = "Use: Adds this toy to your Toy Box." },
          { type = 1, leftText = " " },
          { type = 44, leftText = "Place a lantern to illuminate your surroundings." },
          { type = 38, leftText = "Use: Teaches you how to make a Stonebound Lantern." },
          { type = 43, leftText = "Requires Khaz Algar Engineering (1)" },
        } }
      end }
      local _, _, marks = tooltipScanner:ExtractRetail(0, 1)
      assert.is_nil(marks)
    end)

    -- A recipe is known by its own lines only (BetterBags Next's Hide Known Items, issue #1387): the item it makes
    -- runs from the NestedBlock line to the recipe's own learn line (ItemSpellTriggerLearn, 38), the last one: the
    -- item made can have one of its own, as a pet's has (Formula: Enchanted Tiki Mask, the same dump). Each recipe
    -- below is a recorded one, with an "Already known" line added where it is tested.
    describe("a recipe already known", function()
      local function lantern(extra)
        local lines = {
          { type = 22, leftText = "Schematic: Stonebound Lantern" },
          { type = 20, leftText = "Warbound" },
          { type = 19, leftText = "" },
          { type = 22, leftText = "\nStonebound Lantern" },
          { type = 0, leftText = "Toy" },
          { type = 0, leftText = "Use: Adds this toy to your Toy Box." },
          { type = 1, leftText = " " },
          { type = 44, leftText = "Place a lantern to illuminate your surroundings." },
          { type = 38, leftText = "Use: Teaches you how to make a Stonebound Lantern." },
          { type = 43, leftText = "Requires Khaz Algar Engineering (1)" },
        }
        for _, add in ipairs(extra) do
          table.insert(lines, add.at, { type = 43, leftText = "Already known" })
        end
        return { lines = lines }
      end

      local function tikiMask(at)
        local lines = {
          { type = 22, leftText = "Formula: Enchanted Tiki Mask" },
          { type = 20, leftText = "Soulbound" },
          { type = 0, leftText = "Unique" },
          { type = 19, leftText = "" },
          { type = 22, leftText = "\nEnchanted Tiki Mask" },
          { type = 38, leftText = "Use: Teaches you how to summon this companion." },
          { type = 0, leftText = "Collected (1/3)" },
          { type = 38, leftText = "Use: Teaches you how to craft an Enchanted Tiki Mask." },
          { type = 0, leftText = "Gloom Dust (20), Umbra Shard (2)" },
          { type = 43, leftText = "Requires Kul Tiran Enchanting (125)" },
        }
        table.insert(lines, at, { type = 43, leftText = "Already known" })
        return { lines = lines }
      end

      -- Each way a retail tooltip is read: a bag item's, a merchant's item's, a guild bank item's (cached by its link,
      -- so each read gets a link of its own).
      local reads = 0
      local function marksOf(data)
        reads = reads + 1
        local out = {}
        _G.C_TooltipInfo = { GetBagItem = function() return data end, GetMerchantItem = function() return data end,
          GetGuildBankItem = function() return data end }
        local _, _, bagMarks = tooltipScanner:ExtractRetail(0, 1)
        out.bag = bagMarks
        local _, vendorMarks = tooltipScanner:GetMerchantItemText(1)
        out.vendor = vendorMarks
        local _, guildMarks = tooltipScanner:GetGuildBankItemText(1, 1, "|Hitem:" .. (900000 + reads) .. "|h")
        out.guild = guildMarks
        return out
      end

      it("is not one when only the item it makes is known", function()
        assert.are.same({}, marksOf(lantern({ { at = 9 } })))
      end)

      it("is one by its own line after the item it makes", function()
        local known = { known = true }
        assert.are.same({ bag = known, vendor = known, guild = known }, marksOf(lantern({ { at = 11 } })))
      end)

      it("is one by its own line before the item it makes", function()
        local known = { known = true }
        assert.are.same({ bag = known, vendor = known, guild = known }, marksOf(lantern({ { at = 3 } })))
      end)

      it("ends the item it makes at the recipe's own learn line, the last one, past the item's own", function()
        assert.are.same({}, marksOf(tikiMask(8)), "the pet's, between its learn line and the recipe's")
        local known = { known = true }
        assert.are.same({ bag = known, vendor = known, guild = known }, marksOf(tikiMask(11)), "the recipe's")
      end)

      it("takes every line after a nested block with no learn line after it for the nested item's", function()
        local data = lantern({ { at = 11 } })
        for i = #data.lines, 1, -1 do
          if data.lines[i].type == 38 then table.remove(data.lines, i) end
        end
        assert.are.same({}, marksOf(data))
      end)
    end)

    it("marks nothing for the words inside a line", function()
      _G.C_TooltipInfo = { GetBagItem = function()
        return { lines = { { leftText = "Toy Robot" }, { leftText = "Use: Adds this toy to your Toy Box." },
          { leftText = "Not already known" } } }
      end }
      local _, _, marks = tooltipScanner:ExtractRetail(0, 1)
      assert.is_nil(marks)
    end)

    it("keeps the marks with the cached text, and forgets them with it", function()
      local scans = 0
      _G.C_TooltipInfo = { GetBagItem = function()
        scans = scans + 1
        return toyTooltip()
      end }
      local text, marks = tooltipScanner:GetTooltipText(0, 1, "guid-toy")
      assert.is_not_nil(text)
      assert.are.same({ toy = true, known = true }, marks)
      local again, cached = tooltipScanner:GetTooltipText(0, 1, "guid-toy")
      assert.are.equal(text, again)
      assert.are.same({ toy = true, known = true }, cached)
      assert.are.equal(1, scans)
      tooltipScanner:RemoveFromCache("guid-toy")
      assert.is_nil(tooltipScanner.marks["guid-toy"])
      tooltipScanner:GetTooltipText(0, 1, "guid-toy")
      tooltipScanner:ClearCache()
      assert.is_nil(next(tooltipScanner.marks))
    end)

    -- What the legacy auction house's answer reads (items:LegacyAuctionableOf), from a Classic scan.
    describe("what keeps an item off the legacy auction house", function()
      local strings = { "ITEM_CONJURED", "ITEM_WRAPPED_BY", "ITEM_DURATION_DAYS", "ITEM_DURATION_HOURS",
        "ITEM_DURATION_MIN", "ITEM_DURATION_SEC" }
      local kept, lines

      before_each(function()
        kept = {}
        for _, name in ipairs(strings) do kept[name] = _G[name] end
        _G.ITEM_CONJURED = "Conjured Item"
        _G.ITEM_WRAPPED_BY = "|cff00ff00<Gift from %s>|r"
        _G.ITEM_DURATION_DAYS = "Duration: %d days"
        _G.ITEM_DURATION_HOURS = "Duration: %d hrs"
        _G.ITEM_DURATION_MIN = "Duration: %d min"
        _G.ITEM_DURATION_SEC = "Duration: %d sec"
        addon.isRetail = false
        tooltipScanner:Init()
        lines = {}
        tooltipScanner.scanTooltip = {
          ClearLines = function() end,
          SetBagItem = function() end,
          NumLines = function() return #lines end,
        }
      end)

      after_each(function()
        for _, name in ipairs(strings) do _G[name] = kept[name] end
        for i = 1, #lines do _G["BetterBagsScanTooltipTextLeft" .. i] = nil end
      end)

      local function marksOf(...)
        lines = { ... }
        for i, text in ipairs(lines) do
          _G["BetterBagsScanTooltipTextLeft" .. i] = { GetText = function() return text end }
        end
        local _, marks = tooltipScanner:ExtractClassic(0, 1)
        return marks
      end

      it("marks a conjured item", function()
        assert.are.same({ conjured = true }, marksOf("Conjured Water", "Conjured Item"))
      end)

      it("marks a limited duration, in every unit", function()
        for _, line in ipairs({ "Duration: 3 days", "Duration: 2 hrs", "Duration: 14 min", "Duration: 30 sec" }) do
          assert.are.same({ limited = true }, marksOf("Summoned Thing", line), line)
        end
      end)

      it("marks a wrapped gift, with its color or without", function()
        assert.are.same({ wrapped = true }, marksOf("Wrapped Thing", "|cff00ff00<Gift from Someone>|r"))
        assert.are.same({ wrapped = true }, marksOf("Wrapped Thing", "<Gift from Someone>"))
      end)

      it("marks nothing for words inside a line, or a line like one of them", function()
        assert.is_nil(marksOf("Conjured Item Case", "Use: Increases duration: 5 min of something.",
          "|cff00ff00<Made by Someone>|r", "Duration", "Lasts. Duration: 14 min", "Duration: 14 min left"))
      end)

      -- Blizzard's own strings: ruRU changes its wording with the unit and has three plurals, zhCN puts the giver's name
      -- first, and frFR on TBC Anniversary uses the |2 token ("de" or "d'").
      it("reads each client's own strings", function()
        _G.ITEM_DURATION_DAYS = "Исчезнет через %d д."
        _G.ITEM_DURATION_MIN = "Срок действия: %d |4минута:минуты:минут;"
        assert.are.same({ limited = true }, marksOf("Исчезнет через 3 д."))
        assert.are.same({ limited = true }, marksOf("Срок действия: 14 минут"))
        _G.ITEM_WRAPPED_BY = "|cff00ff00<%s的礼物>|r"
        assert.are.same({ wrapped = true }, marksOf("|cff00ff00<Someone的礼物>|r"))
        assert.is_nil(marksOf("|cff00ff00<Made by Someone>|r"), "a crafter's line is not a gift, where a gift's opens with the name")
        _G.ITEM_WRAPPED_BY = "|cff00ff00<Cadeau |2 %s>|r"
        assert.are.same({ wrapped = true }, marksOf("|cff00ff00<Cadeau de Someone>|r"))
        assert.are.same({ wrapped = true }, marksOf("|cff00ff00<Cadeau d'Someone>|r"))
      end)

      it("reads a string with a positional argument", function()
        _G.ITEM_WRAPPED_BY = "|cff00ff00<Gift (%1$s)>|r"
        assert.are.same({ wrapped = true }, marksOf("<Gift (Someone)>"))
        assert.is_nil(marksOf("<Gift Someone>"), "its own parentheses are text")
      end)

      -- The Food & Drink bar's Conjured Items First reads the conjured mark on every client (food-drink.md §2).
      it("marks a conjured item in a retail scan too, and leaves the rest out: its client answers for itself", function()
        addon.isRetail = true
        _G.C_TooltipInfo = { GetBagItem = function()
          return { lines = { { leftText = "Conjured Mana Bun" }, { leftText = "Conjured Item" },
            { leftText = "Duration: 14 min" }, { leftText = "<Gift from Someone>" } } }
        end }
        local _, _, marks = tooltipScanner:ExtractRetail(0, 1)
        assert.are.same({ conjured = true }, marks)
      end)
    end)

    it("marks the lines of a Classic scan", function()
      addon.isRetail = false
      tooltipScanner:Init()
      tooltipScanner.scanTooltip = {
        ClearLines = function() end,
        SetBagItem = function() end,
        NumLines = function() return 2 end,
      }
      _G["BetterBagsScanTooltipTextLeft1"] = { GetText = function() return "Pattern: Runecloth Bag" end }
      _G["BetterBagsScanTooltipTextLeft2"] = { GetText = function() return "Already known" end }
      local _, marks = tooltipScanner:ExtractClassic(0, 1)
      assert.are.same({ known = true }, marks)
    end)

    it("marks a guild bank item's and a vendor item's lines", function()
      _G.C_TooltipInfo = { GetGuildBankItem = toyTooltip, GetMerchantItem = toyTooltip }
      local _, guildMarks = tooltipScanner:GetGuildBankItemText(1, 1, "|Hitem:168667|h")
      assert.are.same({ toy = true, known = true }, guildMarks)
      local _, cached = tooltipScanner:GetGuildBankItemText(1, 1, "|Hitem:168667|h")
      assert.are.same({ toy = true, known = true }, cached)
      local _, vendorMarks = tooltipScanner:GetMerchantItemText(3)
      assert.are.same({ toy = true, known = true }, vendorMarks)
    end)
  end)
end)
