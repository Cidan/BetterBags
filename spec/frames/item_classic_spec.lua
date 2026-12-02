-- item_classic_spec.lua -- Item button drawing on Classic/Era clients and bag-kind
-- classification. Blizzard's Classic ItemButtonTemplate (Blizzard_ItemButton/Classic/
-- ItemButtonTemplate.lua on the classic_era and classic branches) implements
-- SetItemButtonQuality as:
--
--   function SetItemButtonQuality(button, quality, itemIDOrLink, suppressOverlays)
--     button.IconBorder:SetTexture([[Interface\Common\WhiteIconFrame]]);
--     button.IconOverlay:Hide();
--     --[[ quality color block is commented out in the Classic source ]]
--     button.IconBorder:Hide();
--   end
--
-- so the addon must draw the quality border itself on those clients. The Classic
-- ContainerFrameItemButtonTemplate also lacks the modern ItemButtonMixin methods
-- (UpdateCooldown, SetHasItem, ...); cooldowns must go through
-- ContainerFrame_UpdateCooldown(bagID, button).

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

LoadBetterBagsModule("core/context.lua")
LoadBetterBagsModule("core/events.lua")
LoadBetterBagsModule("core/pool.lua")

local events = addon:GetModule("Events")
events:Init()
local context = addon:GetModule("Context")

-- Mirrors the Classic SetItemButtonQuality quoted above.
local function ClassicSetItemButtonQuality(button)
  button.IconBorder:SetTexture([[Interface\Common\WhiteIconFrame]])
  button.IconOverlay:Hide()
  button.IconBorder:Hide()
end

-- Mirrors Classic SetItemButtonTexture: icon comes from button.Icon/button.icon.
local function ClassicSetItemButtonTexture(button, texture)
  local icon = button.Icon or button.icon
  if texture then
    icon:Show()
  else
    icon:Hide()
  end
  icon:SetTexture(texture)
end

local overrides = {}
local function override(tbl, key, value)
  table.insert(overrides, { tbl = tbl, key = key, original = tbl[key] })
  tbl[key] = value
end
local function restoreOverrides()
  for i = #overrides, 1, -1 do
    local o = overrides[i]
    o.tbl[o.key] = o.original
  end
  overrides = {}
end

-- Stub modules registered by this spec are torn down again so later spec files can
-- load the real module (AceAddon refuses to NewModule a name that already exists).
local createdStubs = {}
local function stubModule(name)
  local mod, created = _G.StubBetterBagsModule(name)
  if created then
    table.insert(createdStubs, name)
  end
  return mod
end
local function resetCreatedStubs()
  for i = #createdStubs, 1, -1 do
    ResetModuleStub(createdStubs[i])
  end
  createdStubs = {}
end

local const

-- Builds a decoration shaped like Classic's ContainerFrameItemButtonTemplate: a plain
-- Button with IconBorder/IconOverlay/icon textures and NO modern mixin methods.
local function newClassicDecoration(item)
  local d = CreateFrame("Button", item.button:GetName() .. "DecorationClassic")
  d.IconBorder = d:CreateTexture()
  d.IconBorder:Hide()
  d.IconOverlay = d:CreateTexture()
  d.icon = d:CreateTexture()
  d.IconQuestTexture = d:CreateTexture()
  d.ExtendedSlot = d:CreateTexture()
  d.searchOverlay = d:CreateTexture()
  d.flashAnim = { IsPlaying = function() return false end, Play = function() end, Stop = function() end }
  d.newitemglowAnim = { IsPlaying = function() return false end, Play = function() end, Stop = function() end }
  d.SetMatchesSearch = function(me, match)
    if match then me.searchOverlay:Hide() else me.searchOverlay:Show() end
  end
  return d
end

local function stubModules()
  local L = stubModule("Localization")
  override(L, "G", function(_, key) return key end)

  local debug = stubModule("Debug")
  override(debug, "Log", function() end)
  override(debug, "ShowItemTooltip", function() end)
  override(debug, "HideItemTooltip", function() end)

  const = stubModule("Constants")
  override(const, "BAG_KIND", { UNDEFINED = -1, BACKPACK = 0, BANK = 1 })
  override(const, "ITEM_QUALITY", { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4 })
  override(const, "ITEM_QUALITY_COLOR", {
    [0] = { 0.62, 0.62, 0.62, 1 },
    [1] = { 1, 1, 1, 1 },
    [2] = { 0.12, 1, 0, 1 },
    [3] = { 0, 0.44, 0.87, 1 },
    [4] = { 0.64, 0.21, 0.93, 1 },
  })
  override(const, "BACKPACK_BAGS", { [0] = 0, [1] = 1 })
  override(const, "BANK_BAGS", { [6] = 6 })
  override(const, "ACCOUNT_BANK_BAGS", { [13] = 13 })
  override(const, "BACKPACK_ONLY_REAGENT_BAGS", {})
  override(const, "GLOW_INTENSITY_HALO_THRESHOLD", 60)
  override(const, "GLOW_INTENSITY_MAX", 100)
  override(const, "GLOW_INTENSITY_DEFAULT", 60)

  local database = stubModule("Database")
  override(database, "GetItemLevelOptions", function() return { enabled = false, color = false } end)
  override(database, "GetStackingOptions", function() return { mergeUnstackable = false } end)
  override(database, "GetGlowIntensity", function() return 100 end)
  override(database, "GetShowAllFreeSpace", function() return false end)
  override(database, "GetShowFreeSpace", function() return true end)

  local color = stubModule("Color")
  override(color, "GetItemLevelColor", function() return 1, 1, 1 end)

  local items = stubModule("Items")
  override(items, "GetSlotKeyFromBagAndSlot", function(_, bagid, slotid) return bagid .. "_" .. slotid end)
  override(items, "GetStackData", function() return nil end)
  override(items, "IsNewItem", function() return false end)

  -- Sonata: no theme draws quality or quest art here, so BetterBags' own drawing shows.
  local sonata = stubModule("Sonata")
  override(sonata, "GetGeneration", function() return 0 end)
  override(sonata, "RegisterElement", function() end)
  local elements = stubModule("SonataElements")
  override(elements, "DrawItemQuality", function() return false end)
  override(elements, "DrawItemQuest", function() end)
  override(elements, "DrawItemIcon", function() end)
  override(elements, "EmptySlotArt", function() return nil end)
  override(elements, "DrawFamilyIcon", function() end)
end

-- decorate makes an item's decoration; useItemModule loads a fresh ItemFrame whose
-- decorations it makes.
local decorate = newClassicDecoration
local function useItemModule()
  ResetModuleStub("ItemFrame", "frames/item.lua")
  LoadBetterBagsModule("frames/item.lua")
  local itemFrame = addon:GetModule("ItemFrame")
  itemFrame.CreateDecoration = function(_, item) return decorate(item) end
  return itemFrame
end

local function itemData(bagid, slotid, quality)
  return {
    slotkey = bagid .. "_" .. slotid,
    bagid = bagid,
    slotid = slotid,
    isItemEmpty = false,
    questInfo = { isQuestItem = false, questID = nil, isActive = false },
    containerInfo = { isReadable = false, isFiltered = false, hasNoValue = false },
    itemInfo = {
      isBound = false,
      itemID = 12345,
      itemIcon = 136235,
      itemQuality = quality,
      itemLink = "item:12345",
      isNewItem = false,
      currentItemCount = 1,
      currentItemLevel = 0,
      classID = 15,
    },
  }
end

describe("ItemFrame on Classic clients", function()
  local itemFrame
  local savedGlobals = {}
  local cooldownCalls

  before_each(function()
    stubModules()
    savedGlobals.SetItemButtonQuality = _G.SetItemButtonQuality
    savedGlobals.SetItemButtonTexture = _G.SetItemButtonTexture
    savedGlobals.SetItemButtonCount = _G.SetItemButtonCount
    savedGlobals.SetItemButtonDesaturated = _G.SetItemButtonDesaturated
    savedGlobals.ClearItemButtonOverlay = _G.ClearItemButtonOverlay
    savedGlobals.ContainerFrame_UpdateCooldown = _G.ContainerFrame_UpdateCooldown
    savedGlobals.GetOwner = _G.GameTooltip.GetOwner
    savedGlobals.NEW_ITEM_ATLAS_BY_QUALITY = _G.NEW_ITEM_ATLAS_BY_QUALITY
    savedGlobals.isRetail = addon.isRetail

    cooldownCalls = {}
    _G.SetItemButtonQuality = ClassicSetItemButtonQuality
    _G.SetItemButtonTexture = ClassicSetItemButtonTexture
    _G.SetItemButtonCount = function() end
    _G.SetItemButtonDesaturated = function() end
    _G.ClearItemButtonOverlay = nil
    _G.ContainerFrame_UpdateCooldown = function(bagID, button)
      table.insert(cooldownCalls, { bagID = bagID, button = button })
    end
    _G.GameTooltip.GetOwner = function() return nil end
    _G.NEW_ITEM_ATLAS_BY_QUALITY = { [1] = "bags-glow-white", [2] = "bags-glow-green" }
    addon.isRetail = false

    decorate = newClassicDecoration
    itemFrame = useItemModule()
    itemFrame:Init()
  end)

  after_each(function()
    ResetModuleStub("ItemFrame", "frames/item.lua")
    restoreOverrides()
    _G.SetItemButtonQuality = savedGlobals.SetItemButtonQuality
    _G.SetItemButtonTexture = savedGlobals.SetItemButtonTexture
    _G.SetItemButtonCount = savedGlobals.SetItemButtonCount
    _G.SetItemButtonDesaturated = savedGlobals.SetItemButtonDesaturated
    _G.ClearItemButtonOverlay = savedGlobals.ClearItemButtonOverlay
    _G.ContainerFrame_UpdateCooldown = savedGlobals.ContainerFrame_UpdateCooldown
    _G.GameTooltip.GetOwner = savedGlobals.GetOwner
    _G.NEW_ITEM_ATLAS_BY_QUALITY = savedGlobals.NEW_ITEM_ATLAS_BY_QUALITY
    addon.isRetail = savedGlobals.isRetail
    resetCreatedStubs()
  end)

  -- Found by a bug review: Classic's item button has no overlay for an item context, so a mismatch drew nothing.
  describe("dimming what does not fit an item context", function()
    local MATCH, MISMATCH, DOES_NOT_APPLY = 1, 2, 3

    before_each(function()
      override(_G, "ItemButtonUtil", { ItemContextMatchResult = { Match = MATCH, Mismatch = MISMATCH, DoesNotApply = DOES_NOT_APPLY } })
      decorate = function(item)
        local d = newClassicDecoration(item)
        d.SetMatchesSearch = nil
        itemFrame:AddClassicOverlay(d)
        return d
      end
    end)

    local function overlayOf(item)
      return item._decoration.searchOverlay:IsShown()
    end

    local function draw(item, result, search)
      local data = itemData(0, 1, 2)
      data.itemContextMatchResult, data.isSearchResult = result, search
      item:SetItemFromData(context:New("test"), data)
    end

    it("dims an item that does not fit, and not one that does", function()
      local item = itemFrame:GetButton(context:New("test"), "0_1")
      draw(item, MISMATCH)
      assert.is_true(overlayOf(item))
      draw(item, DOES_NOT_APPLY)
      assert.is_false(overlayOf(item), "the Auction House closed")
      draw(item, MATCH)
      assert.is_false(overlayOf(item))
    end)

    it("dims for either a search's miss or a mismatch, and clears only when neither holds", function()
      local item = itemFrame:GetButton(context:New("test"), "0_1")
      draw(item, MISMATCH, true)
      assert.is_true(overlayOf(item), "the search found it, but it does not fit")
      draw(item, DOES_NOT_APPLY, false)
      assert.is_true(overlayOf(item), "it fits, but the search missed it")
      draw(item, MISMATCH, false)
      assert.is_true(overlayOf(item))
      draw(item, DOES_NOT_APPLY, true)
      assert.is_false(overlayOf(item))
    end)

    it("keeps a mismatch dimmed through a live search, and a search's miss until it clears", function()
      local ctx = context:New("test")
      local item = itemFrame:GetButton(ctx, "0_1")
      draw(item, MISMATCH)
      item:UpdateSearch(ctx, false)
      assert.is_true(overlayOf(item))
      item:UpdateSearch(ctx, true)
      assert.is_true(overlayOf(item), "the search box cleared, and it still does not fit")
      draw(item, DOES_NOT_APPLY)
      item:UpdateSearch(ctx, false)
      assert.is_true(overlayOf(item), "the search missed it")
      item:UpdateSearch(ctx, true)
      assert.is_false(overlayOf(item))
    end)

    -- Found by a bug review: a search's miss stayed on a slot that became a free slot, and clearing the search walks
    -- only items, so it stayed dim until the slot held one again.
    it("undims a button drawn as a free slot, after a mismatch or a search's miss", function()
      local ctx = context:New("test")
      for _, setup in ipairs({ { MISMATCH }, { DOES_NOT_APPLY, false } }) do
        local item = itemFrame:GetButton(ctx, "0_1")
        draw(item, setup[1], setup[2])
        assert.is_true(overlayOf(item))
        item:SetFreeSlots(ctx, { slotkey = "0_1", bagid = 0, slotid = 1,
          itemInfo = { emptySlotName = "Bag", itemQuality = const.ITEM_QUALITY.Common } }, 4)
        assert.is_false(overlayOf(item))
      end
    end)

    it("undims a released button", function()
      local ctx = context:New("test")
      local item = itemFrame:GetButton(ctx, "0_1")
      draw(item, DOES_NOT_APPLY, false)
      item:ClearItem(ctx)
      assert.is_false(overlayOf(item))
    end)

    it("gives Classic's real button the overlay's dimming, and leaves retail's alone", function()
      ResetModuleStub("ItemFrame", "frames/item.lua")
      LoadBetterBagsModule("frames/item.lua")
      local real = addon:GetModule("ItemFrame")
      local function decoration(name)
        local item = { frame = CreateFrame("Frame"), button = CreateFrame("Button", name) }
        return real:CreateDecoration(item)
      end
      local classic = decoration("ClassicOverlayButton")
      classic.searchOverlay = classic.searchOverlay or classic:CreateTexture()
      classic.GetItemContextMatchResult = function() return MISMATCH end
      classic:UpdateItemContextMatching()
      assert.is_true(classic.searchOverlay:IsShown())
      addon.isRetail = true
      assert.is_nil(rawget(decoration("RetailOverlayButton"), "UpdateItemContextMatching"), "retail's mixin has its own")
      addon.isRetail = false
    end)
  end)

  it("draws no quality border at glow intensity 0", function()
    local database = addon:GetModule("Database")
    override(database, "GetGlowIntensity", function() return 0 end)

    local ctx = context:New("classic_border_zero")
    local item = itemFrame:GetButton(ctx, "0_1")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 1, const.ITEM_QUALITY.Rare))
    assert.is_false(decoration.IconBorder:IsShown(), "intensity 0 must draw no border at all")
  end)

  -- BetterBags Next's guild bank buttons are not item buttons of a bag (guild-bank.md §5); they glow
  -- by the guild bank's own setting through the same drawing.
  it("draws the glow of another kind's buttons by that kind's intensity", function()
    local database = addon:GetModule("Database")
    local asked
    override(database, "GetGlowIntensity", function(_, kind)
      asked = kind
      return kind == 2 and 100 or 0
    end)
    local border = CreateFrame("Frame"):CreateTexture()
    border:Hide()
    itemFrame:DrawQualityGlowFor(2, { IconBorder = border }, const.ITEM_QUALITY.Rare)
    assert.are.equal(2, asked)
    assert.is_true(border:IsShown())
    assert.equal("ADD", border._blendMode)
  end)

  it("draws a solid colored border (no additive halo) at intensity 60", function()
    local database = addon:GetModule("Database")
    override(database, "GetGlowIntensity", function() return 60 end)

    local ctx = context:New("classic_border_60")
    local item = itemFrame:GetButton(ctx, "0_1")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 1, const.ITEM_QUALITY.Rare))

    assert.is_true(decoration.IconBorder:IsShown(), "rare item must show a solid quality border at 60")
    assert.equal([[Interface\Common\WhiteIconFrame]], decoration.IconBorder._texturePath)
    assert.equal("BLEND", decoration.IconBorder._blendMode)
    local vc = decoration.IconBorder._vertexColor
    assert.equal(0, vc.r)
    assert.equal(0.44, vc.g)
    assert.equal(0.87, vc.b)
    -- 60 is the threshold: the flat border is at full alpha, the halo has not begun.
    assert.equal(1, vc.a)
  end)

  it("fades the solid border alpha with intensity below 60", function()
    local database = addon:GetModule("Database")
    override(database, "GetGlowIntensity", function() return 30 end)

    local ctx = context:New("classic_border_30")
    local item = itemFrame:GetButton(ctx, "0_1")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 1, const.ITEM_QUALITY.Rare))
    assert.is_true(decoration.IconBorder:IsShown())
    assert.equal([[Interface\Common\WhiteIconFrame]], decoration.IconBorder._texturePath)
    assert.equal("BLEND", decoration.IconBorder._blendMode)
    -- 30/60 -> half alpha.
    assert.equal(0.5, decoration.IconBorder._vertexColor.a)
  end)

  it("switches to the additive halo above 60 (extra glowy at 61)", function()
    local database = addon:GetModule("Database")
    override(database, "GetGlowIntensity", function() return 61 end)

    local ctx = context:New("classic_border_61")
    local item = itemFrame:GetButton(ctx, "0_1")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 1, const.ITEM_QUALITY.Rare))
    assert.is_true(decoration.IconBorder:IsShown())
    assert.equal([[Interface\Buttons\UI-ActionButton-Border]], decoration.IconBorder._texturePath)
    assert.equal("ADD", decoration.IconBorder._blendMode)
    -- Just above the threshold the halo is already clearly present, but not full.
    local a = decoration.IconBorder._vertexColor.a
    assert.is_true(a >= 0.4 and a < 1, "halo must be clearly present but below full just above 60")
  end)

  it("uses a full-intensity additive halo at 100", function()
    local database = addon:GetModule("Database")
    override(database, "GetGlowIntensity", function() return 100 end)

    local ctx = context:New("classic_border_glowy")
    local item = itemFrame:GetButton(ctx, "0_5")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 5, const.ITEM_QUALITY.Rare))
    assert.is_true(decoration.IconBorder:IsShown())
    assert.equal([[Interface\Buttons\UI-ActionButton-Border]], decoration.IconBorder._texturePath)
    assert.equal("ADD", decoration.IconBorder._blendMode)
    assert.equal(1, decoration.IconBorder._vertexColor.a)
  end)

  it("colors the glow per quality on Classic", function()
    local ctx = context:New("classic_border_epic")
    local item = itemFrame:GetButton(ctx, "0_2")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 2, const.ITEM_QUALITY.Epic))
    assert.is_true(decoration.IconBorder:IsShown())
    assert.equal(0.64, decoration.IconBorder._vertexColor.r)
    assert.equal(0.21, decoration.IconBorder._vertexColor.g)
    assert.equal(0.93, decoration.IconBorder._vertexColor.b)

    item:SetItemFromData(ctx, itemData(0, 2, const.ITEM_QUALITY.Uncommon))
    assert.is_true(decoration.IconBorder:IsShown())
    assert.equal(0.12, decoration.IconBorder._vertexColor.r)
    assert.equal(1, decoration.IconBorder._vertexColor.g)
    assert.equal(0, decoration.IconBorder._vertexColor.b)
  end)

  it("draws no quality border for common items (matches Blizzard)", function()
    local ctx = context:New("classic_border_common")
    local item = itemFrame:GetButton(ctx, "0_6")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 6, const.ITEM_QUALITY.Common))
    assert.is_false(decoration.IconBorder:IsShown(), "common items must not draw a quality border")
  end)

  it("shows a bag-quality border for special (uncommon+) free slots on Classic", function()
    local ctx = context:New("classic_free_slot")
    local item = itemFrame:GetButton(ctx, "0_3")
    local decoration = item._decoration

    item:SetFreeSlots(ctx, {
      slotkey = "0_3",
      bagid = 0,
      slotid = 3,
      itemInfo = { emptySlotName = "Bag", itemQuality = const.ITEM_QUALITY.Uncommon },
    }, 4)

    assert.is_true(item.isFreeSlot)
    assert.is_true(decoration.IconBorder:IsShown(), "special-bag free slot must show the bag quality border on Classic")
    assert.same({ r = 0.12, g = 1, b = 0, a = 1 }, decoration.IconBorder._vertexColor)
  end)

  it("does NOT border a plain (common) free slot — avoids the double border on the empty-slot texture", function()
    local ctx = context:New("classic_free_slot_common")
    local item = itemFrame:GetButton(ctx, "0_7")
    local decoration = item._decoration

    item:SetFreeSlots(ctx, {
      slotkey = "0_7",
      bagid = 0,
      slotid = 7,
      itemInfo = { emptySlotName = "Bag", itemQuality = const.ITEM_QUALITY.Common },
    }, 4)

    assert.is_true(item.isFreeSlot)
    assert.is_false(decoration.IconBorder:IsShown(),
      "a common/normal free slot must not draw a quality border over the empty-slot texture")
  end)

  it("hides the border again when the button is cleared", function()
    local ctx = context:New("classic_clear")
    local item = itemFrame:GetButton(ctx, "0_4")
    local decoration = item._decoration

    item:SetItemFromData(ctx, itemData(0, 4, const.ITEM_QUALITY.Rare))
    assert.is_true(decoration.IconBorder:IsShown())
    item:ClearItem(ctx)
    assert.is_false(decoration.IconBorder:IsShown())
  end)

  it("draws the cooldown via ContainerFrame_UpdateCooldown at draw time when the mixin method is missing", function()
    local ctx = context:New("classic_cooldown")
    local item = itemFrame:GetButton(ctx, "1_1")
    local decoration = item._decoration
    assert.is_nil(decoration.UpdateCooldown)

    item:SetItemFromData(ctx, itemData(1, 1, const.ITEM_QUALITY.Common))

    assert.equal(1, #cooldownCalls, "ContainerFrame_UpdateCooldown must be called once during SetItemFromData")
    assert.equal(1, cooldownCalls[1].bagID)
    assert.equal(decoration, cooldownCalls[1].button)
  end)

  -- A button made for no slot of its own, pointed at one and then another (the Food & Drink bar's, food-drink.md §3):
  -- Classic's container button reads its bag from its parent's ID and its slot from its own (no Initialize).
  it("points a button made for no slot at a bag slot, and at another", function()
    local ctx = context:New("classic_set_slot")
    local item = itemFrame:Create(ctx)
    item:SetSlot(ctx, 1, 7)
    assert.are.equal(1, item.frame:GetID())
    assert.are.equal(7, item.button:GetID())
    assert.are.equal(1, item.button.bagID)
    assert.are.equal(7, item._decoration:GetID())
    assert.are.equal(1, item._decoration.bagID)
    item:SetSlot(ctx, 0, 3)
    assert.are.equal(0, item.frame:GetID())
    assert.are.equal(3, item.button:GetID())
    assert.are.equal(0, item.button.bagID)
    assert.are.equal(3, item._decoration:GetID())
  end)

  -- Retail's container button keeps its bag through SetBagID (ContainerFrame.lua: an attribute, so the bag ID taints
  -- nothing) and its slot through SetID, never through Initialize, whose UpdateExtended writes isExtended, which live
  -- 12.1.7's OnClick reads before UseContainerItem (issue #1420).
  it("points a retail button at a slot without its Initialize", function()
    override(addon, "isRetail", true)
    override(addon, "isForever", false)
    local ctx = context:New("retail_set_slot")
    local item = itemFrame:Create(ctx)
    local calls = {}
    -- The decoration made here is Classic's; retail's carries ContainerFrameItemButtonMixin's SetBagID and GetBagID.
    local decoration = item:GetDecoration(ctx)
    decoration.SetBagID = function(me, id) me.bagID = id end
    decoration.GetBagID = function(me) return me.bagID end
    for _, b in ipairs({ item.button, decoration }) do
      b.Initialize = function(me) table.insert(calls, me) end
    end
    item:SetSlot(ctx, 2, 5)
    assert.are.same({}, calls)
    assert.are.equal(2, item.frame:GetID())
    assert.are.equal(2, item.button:GetAttribute("bagid"))
    for _, b in ipairs({ item.button, item._decoration }) do
      assert.are.equal(5, b:GetID())
      assert.are.equal(2, b:GetBagID())
      assert.is_true(b:IsShown())
      assert.is_nil(rawget(b, "isExtended"))
    end
  end)
end)

describe("ItemFrame bag kind classification", function()
  local itemFrame
  local savedGlobals = {}

  before_each(function()
    stubModules()
    savedGlobals.SetItemButtonQuality = _G.SetItemButtonQuality
    savedGlobals.SetItemButtonTexture = _G.SetItemButtonTexture
    savedGlobals.SetItemButtonCount = _G.SetItemButtonCount
    savedGlobals.SetItemButtonDesaturated = _G.SetItemButtonDesaturated
    savedGlobals.ClearItemButtonOverlay = _G.ClearItemButtonOverlay
    savedGlobals.GetOwner = _G.GameTooltip.GetOwner
    savedGlobals.NEW_ITEM_ATLAS_BY_QUALITY = _G.NEW_ITEM_ATLAS_BY_QUALITY
    savedGlobals.isRetail = addon.isRetail

    _G.SetItemButtonQuality = function() end
    _G.SetItemButtonTexture = ClassicSetItemButtonTexture
    _G.SetItemButtonCount = function() end
    _G.SetItemButtonDesaturated = function() end
    _G.ClearItemButtonOverlay = function() end
    _G.GameTooltip.GetOwner = function() return nil end
    _G.NEW_ITEM_ATLAS_BY_QUALITY = { [1] = "bags-glow-white", [2] = "bags-glow-green" }
    addon.isRetail = true

    -- Retail's ContainerFrameItemButtonTemplate carries ContainerFrameItemButtonMixin's
    -- UpdateCooldown and GetBagID (GetButton sets the bag on the decoration).
    decorate = function(item)
      local d = newClassicDecoration(item)
      d.UpdateCooldown = function() end
      d.GetBagID = function(self) return self.bagID end
      return d
    end
    itemFrame = useItemModule()
    itemFrame:Init()
  end)

  after_each(function()
    ResetModuleStub("ItemFrame", "frames/item.lua")
    restoreOverrides()
    _G.SetItemButtonQuality = savedGlobals.SetItemButtonQuality
    _G.SetItemButtonTexture = savedGlobals.SetItemButtonTexture
    _G.SetItemButtonCount = savedGlobals.SetItemButtonCount
    _G.SetItemButtonDesaturated = savedGlobals.SetItemButtonDesaturated
    _G.ClearItemButtonOverlay = savedGlobals.ClearItemButtonOverlay
    _G.GameTooltip.GetOwner = savedGlobals.GetOwner
    _G.NEW_ITEM_ATLAS_BY_QUALITY = savedGlobals.NEW_ITEM_ATLAS_BY_QUALITY
    addon.isRetail = savedGlobals.isRetail
    resetCreatedStubs()
  end)

  it("classifies account bank (warbank) item buttons as BANK kind", function()
    local ctx = context:New("warbank_kind")
    local item = itemFrame:GetButton(ctx, "13_1")
    item:SetItemFromData(ctx, itemData(13, 1, const.ITEM_QUALITY.Common))
    assert.equal(const.BAG_KIND.BANK, item.kind)
  end)

  it("classifies account bank (warbank) free slots as BANK kind", function()
    local ctx = context:New("warbank_free_kind")
    local item = itemFrame:GetButton(ctx, "13_2")
    item:SetFreeSlots(ctx, {
      slotkey = "13_2",
      bagid = 13,
      slotid = 2,
      itemInfo = { emptySlotName = "Bag", itemQuality = const.ITEM_QUALITY.Common },
    }, 5)
    assert.equal(const.BAG_KIND.BANK, item.kind)
  end)

  it("classifies character bank and backpack buttons by their bag id", function()
    local ctx = context:New("kinds")
    local bankItem = itemFrame:GetButton(ctx, "6_1")
    bankItem:SetItemFromData(ctx, itemData(6, 1, const.ITEM_QUALITY.Common))
    assert.equal(const.BAG_KIND.BANK, bankItem.kind)

    local backpackItem = itemFrame:GetButton(ctx, "0_1")
    backpackItem:SetItemFromData(ctx, itemData(0, 1, const.ITEM_QUALITY.Common))
    assert.equal(const.BAG_KIND.BACKPACK, backpackItem.kind)
  end)
end)

-- On Classic/TBC, BetterBags renders every bank slot -- including the 28 main-bank
-- container slots (bag id -1) -- with ContainerFrameItemButtonTemplate buttons. The
-- template's native OnEnter runs GameTooltip:SetBagItem(GetParent():GetID(), GetID()),
-- i.e. SetBagItem(-1, slot) for the main bank. Blizzard's own TBC bank never uses that
-- path; BankFrameItemButton_OnEnter (Blizzard_UIPanels_Game/TBC/BankFrame.lua:39-68) uses
-- GameTooltip:SetInventoryItem("player", BankButtonIDToInvSlotID(slot)) instead. Feeding a
-- main-bank slot through SetBagItem(-1, ...) on a cold item cache produces the "vendor
-- price only" degenerate tooltip. So on non-retail clients the button must dispatch its
-- tooltip to BankFrameItemButton_OnEnter for the main bank container and to
-- ContainerFrameItemButton_OnEnter for every ordinary bag. ButtonInventorySlot
-- (TBC/BankFrame.lua:5-7) must be installed on the button so BankFrameItemButton_OnEnter
-- can translate the slot id via GetInventorySlot().
describe("ItemFrame bank tooltip dispatch on Classic", function()
  local itemFrame
  local savedGlobals = {}
  local bankCalls, containerCalls

  before_each(function()
    stubModules()
    savedGlobals.SetItemButtonQuality = _G.SetItemButtonQuality
    savedGlobals.SetItemButtonTexture = _G.SetItemButtonTexture
    savedGlobals.SetItemButtonCount = _G.SetItemButtonCount
    savedGlobals.SetItemButtonDesaturated = _G.SetItemButtonDesaturated
    savedGlobals.ContainerFrame_UpdateCooldown = _G.ContainerFrame_UpdateCooldown
    savedGlobals.GetOwner = _G.GameTooltip.GetOwner
    savedGlobals.NEW_ITEM_ATLAS_BY_QUALITY = _G.NEW_ITEM_ATLAS_BY_QUALITY
    savedGlobals.isRetail = addon.isRetail
    savedGlobals.BankFrameItemButton_OnEnter = _G.BankFrameItemButton_OnEnter
    savedGlobals.ContainerFrameItemButton_OnEnter = _G.ContainerFrameItemButton_OnEnter
    savedGlobals.ButtonInventorySlot = _G.ButtonInventorySlot
    savedGlobals.BankButtonIDToInvSlotID = _G.BankButtonIDToInvSlotID

    _G.SetItemButtonQuality = ClassicSetItemButtonQuality
    _G.SetItemButtonTexture = ClassicSetItemButtonTexture
    _G.SetItemButtonCount = function() end
    _G.SetItemButtonDesaturated = function() end
    _G.ContainerFrame_UpdateCooldown = function() end
    _G.GameTooltip.GetOwner = function() return nil end
    _G.NEW_ITEM_ATLAS_BY_QUALITY = { [1] = "bags-glow-white", [2] = "bags-glow-green" }
    addon.isRetail = false

    bankCalls, containerCalls = {}, {}
    _G.BankFrameItemButton_OnEnter = function(btn) table.insert(bankCalls, btn) end
    _G.ContainerFrameItemButton_OnEnter = function(btn) table.insert(containerCalls, btn) end
    _G.BankButtonIDToInvSlotID = function(id) return 50 + id end
    _G.ButtonInventorySlot = function(self) return _G.BankButtonIDToInvSlotID(self:GetID(), self.isBag) end

    decorate = newClassicDecoration
    itemFrame = useItemModule()
    itemFrame:Init()
  end)

  after_each(function()
    ResetModuleStub("ItemFrame", "frames/item.lua")
    restoreOverrides()
    _G.SetItemButtonQuality = savedGlobals.SetItemButtonQuality
    _G.SetItemButtonTexture = savedGlobals.SetItemButtonTexture
    _G.SetItemButtonCount = savedGlobals.SetItemButtonCount
    _G.SetItemButtonDesaturated = savedGlobals.SetItemButtonDesaturated
    _G.ContainerFrame_UpdateCooldown = savedGlobals.ContainerFrame_UpdateCooldown
    _G.GameTooltip.GetOwner = savedGlobals.GetOwner
    _G.NEW_ITEM_ATLAS_BY_QUALITY = savedGlobals.NEW_ITEM_ATLAS_BY_QUALITY
    addon.isRetail = savedGlobals.isRetail
    _G.BankFrameItemButton_OnEnter = savedGlobals.BankFrameItemButton_OnEnter
    _G.ContainerFrameItemButton_OnEnter = savedGlobals.ContainerFrameItemButton_OnEnter
    _G.ButtonInventorySlot = savedGlobals.ButtonInventorySlot
    _G.BankButtonIDToInvSlotID = savedGlobals.BankButtonIDToInvSlotID
    resetCreatedStubs()
  end)

  it("routes main bank (-1) hovers to BankFrameItemButton_OnEnter", function()
    local ctx = context:New("bank_tt")
    local item = itemFrame:GetButton(ctx, "-1_5")

    item.button:GetScript("OnEnter")()

    assert.equal(1, #bankCalls, "main bank hover must call BankFrameItemButton_OnEnter")
    assert.equal(item.button, bankCalls[1])
    assert.equal(0, #containerCalls, "main bank hover must not use the SetBagItem container path")
  end)

  it("routes ordinary bag hovers to ContainerFrameItemButton_OnEnter", function()
    local ctx = context:New("bag_tt")
    local item = itemFrame:GetButton(ctx, "0_1")

    item.button:GetScript("OnEnter")()

    assert.equal(1, #containerCalls, "bag hover must call ContainerFrameItemButton_OnEnter")
    assert.equal(item.button, containerCalls[1])
    assert.equal(0, #bankCalls, "bag hover must not use the bank inventory-slot path")
  end)

  it("re-polls the correct handler via UpdateTooltip for the 0.2s tooltip refresh", function()
    local ctx = context:New("bank_poll")
    local item = itemFrame:GetButton(ctx, "-1_7")

    -- GameTooltip's OnUpdate calls owner:UpdateTooltip() every TOOLTIP_UPDATE_TIME.
    item.button:UpdateTooltip()

    assert.equal(1, #bankCalls, "UpdateTooltip must re-dispatch to the bank handler for -1")
    assert.equal(0, #containerCalls)
  end)

  it("installs ButtonInventorySlot so bank slots translate to inventory slots", function()
    local ctx = context:New("bank_inv")
    local item = itemFrame:GetButton(ctx, "-1_5")

    assert.equal(_G.ButtonInventorySlot, item.button.GetInventorySlot)
    -- slot id 5 -> BankButtonIDToInvSlotID(5) -> 55 in this mock
    assert.equal(55, item.button:GetInventorySlot())
  end)
end)
