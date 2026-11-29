local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

-- Load required modules
LoadBetterBagsModule("core/context.lua")
LoadBetterBagsModule("core/events.lua")
LoadBetterBagsModule("core/pool.lua")

local events = addon:GetModule("Events")
events:Init()

-- Stub modules before loading views
local L = StubBetterBagsModule("Localization")
L.G = function(self, key) return key end

local items = StubBetterBagsModule("Items")
items.GetItemDataFromSlotKey = function() return nil end
items.GetCategory = function() return "TestCategory" end


local database = StubBetterBagsModule("Database")
-- The views draw their hints with Sonata's text roles, styled from the saved theme.
database.GetTheme = function() return "Default" end
UseSonataTextRoles()
database.GetBagSizeInfo = function()
  return { itemsPerRow = 5, columnCount = 4 }
end
database.GetBagView = function() return 2 end -- SECTION_GRID
database.GetInBagSearch = function() return false end
database.GetShowNewItemFlash = function() return false end
database.GetGroupsEnabled = function() return true end
database.GetActiveGroup = function() return 2 end -- Active Group is 2
database.GetShowBankTabs = function() return false end
database.GetShowAllFreeSpace = function() return false end
database.GetShowFreeSpace = function() return true end
database.GetStackingOptions = function()
  return {
    mergeStacks = true,
    unmergeAtShop = false,
    dontMergePartial = false,
    mergeUnstackable = false,
  }
end

local const = StubBetterBagsModule("Constants")
const.BAG_VIEW = { SECTION_GRID = 2, SECTION_ALL_BAGS = 4 }
const.BAG_KIND = { BACKPACK = 0, BANK = 1 }
const.GRID_COMPACT_STYLE = { NONE = 0 }
const.OFFSETS = {
  BAG_LEFT_INSET = 10,
  BAG_TOP_INSET = -40,
  BAG_RIGHT_INSET = -10,
  BAG_BOTTOM_INSET = 10,
  BOTTOM_BAR_HEIGHT = 20,
  BOTTOM_BAR_BOTTOM_INSET = 5,
  SCROLLBAR_WIDTH = 12,
}
const.BACKPACK_BAGS = { [0] = true, [1] = true }

local sort = StubBetterBagsModule("Sort")
sort.SortSectionsAlphabetically = function() return true end
sort.GetSectionSortFunction = function() return function() return true end end

local debug = StubBetterBagsModule("Debug")
debug.Log = function() end
debug.WalkAndFixAnchorGraph = function() end

local categories = StubBetterBagsModule("Categories")
categories.IsCategoryShown = function() return true end
categories.GetCategoryByName = function() return nil end
categories.CategoryIn = function() return nil end
categories.CreateCategory = function() end

local groups = StubBetterBagsModule("Groups")
groups.CategoryBelongsToGroup = function() return false end -- Does NOT belong to active group 2 by default

-- Stub SectionFrame
local sectionFrame = StubBetterBagsModule("SectionFrame")
local sectionProto = {
  ReleaseAllCells = function() end,
  Release = function() end,
  GetCellCount = function() return 1 end,
  SetMaxCellWidth = function() end,
  Draw = function() end,
  -- 50 x 50 at any items per row.
  Measure = function(_, _, itemsPerRow) return { itemsPerRow = itemsPerRow, width = 50, height = 50, content = {} } end,
  Arrange = function(self, kind, measured) self.arranged = measured return measured.width, measured.height end,
  GetItemsPerRowCap = function() return 1 end,
  SetTitle = function() end,
  GetAllCells = function() return {} end,
  AddCell = function() end,
  WipeOnlyContents = function() end,
}
sectionFrame.Create = function()
  local s = setmetatable({}, { __index = sectionProto })
  s.frame = CreateFrame("Frame")
  return s
end

-- Stub ItemFrame
local itemFrame = StubBetterBagsModule("ItemFrame")
itemFrame.GetButton = function(self, ctx, slotkey)
  local btn = self.Create()
  btn.slotkey = slotkey
  return btn
end
itemFrame.Create = function()
  return {
    SetItem = function() end,
    SetItemFromData = function() end,
    SetFreeSlots = function() end,
    UpdateCount = function() end,
    GetItemData = function() return { slotkey = "1_1" } end,
    frame = CreateFrame("Frame"),
    button = { SetHasItem = function() end },
  }
end

-- Mock Grid module
local mockGridProto = {
  HideScrollBar = function() end,
  ShowScrollBar = function() end,
  EnableMouseWheelScroll = function() end,
  Wipe = function() end,
  Sort = function() end,
  SortVertical = function() end,
  Draw = function(self, options)
    self.lastMask = options and options.mask
    return 100, 50
  end,
  -- Measure lays every cell out 100 x 50 and records what it was asked; Arrange records what it
  -- applied.
  Measure = function(self, options)
    self.lastOptions = options
    return { width = 100, height = 50, positions = {}, columnOf = {}, cells = options.cells }
  end,
  Arrange = function(self, measured)
    self.arranged = measured
    self.contentWidth, self.contentHeight = measured.width, measured.height
    return measured.width, measured.height
  end,
  GetContainer = function(self)
    if not self._container then
      self._container = CreateFrame("Frame")
    end
    return self._container
  end,
  GetScrollView = function()
    return CreateFrame("Frame")
  end,
  Show = function() end,
  Hide = function() end,
  AddCell = function() end,
  RemoveCell = function() end,
  GetCell = function() return nil end,
  WalkAndFixAnchorGraph = function() end,
}

local grid = StubBetterBagsModule("Grid")
grid.Create = function()
  local g = setmetatable({}, { __index = mockGridProto })
  g.cells = {}
  return g
end

-- Load views/views.lua first
LoadBetterBagsModule("views/views.lua")
local views = addon:GetModule("Views")

-- Load the new view implementations
LoadBetterBagsModule("views/gridview.lua")
LoadBetterBagsModule("views/bagview.lua")

local context = addon:GetModule("Context")

-- render binds a view's data and lays it out the way a bag sized to its content does: with
-- the items per row and columns from the bag's settings.
local function render(view, ctx, bag, slotInfo, callback)
  view:Bind(ctx, bag, slotInfo)
  local sizeInfo = database:GetBagSizeInfo(bag.kind, database:GetBagView(bag.kind))
  view:Layout(ctx, { itemsPerRow = sizeInfo.itemsPerRow, columns = sizeInfo.columnCount })
  if callback then callback() end
end

describe("Phase 6 View Placement and Rendering Tests", function()
  before_each(function()
    -- Each test's after_each unregisters Database; Sonata reads the saved theme from it.
    StubBetterBagsModule("Database").GetTheme = function() return "Default" end
    UseSonataTextRoles()
  end)

  after_each(function()
    ResetModuleStub("Localization", "core/localization.lua")
    ResetModuleStub("Items", "data/items.lua")
    ResetModuleStub("Database", "core/database.lua")
    ResetModuleStub("Constants", "core/constants.lua")
    ResetModuleStub("Sort", "util/sort.lua")
    ResetModuleStub("Debug", "debug/debug.lua")
    ResetModuleStub("Categories", "data/categories.lua")
    ResetModuleStub("Groups", "data/groups.lua")
    ResetModuleStub("SectionFrame", "frames/section.lua")
    ResetModuleStub("ItemFrame", "frames/item.lua")
    ResetModuleStub("Grid", "frames/grid.lua")
    ResetModuleStub("Views", "views/views.lua")
  end)

  it("should support polymorphic NewGrid views and place items in appropriate categories", function()
    local parent = CreateFrame("Frame")
    local view = views:NewGrid(parent, const.BAG_KIND.BACKPACK)
    assert.are.equal(view.bagview, const.BAG_VIEW.SECTION_GRID)

    local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }

    local item1 = {
      bagid = 0,
      slotid = 1,
      slotkey = "0_1",
      itemHash = "hash1",
      isItemEmpty = false,
      itemInfo = {
        itemID = 1234,
        currentItemCount = 10,
        itemStackCount = 20,
        itemQuality = 1,
        itemIcon = 136,
        isBound = false,
      },
      questInfo = { isQuestItem = false },
    }

    local mockSlotInfo = {
      GetChangeset = function() return { item1 }, {}, {} end,
      GetCurrentItems = function() return { ["0_1"] = item1 } end,
      emptySlots = {},
      freeSlotKeys = {},
      emptySlotsSorted = {},
      emptySlotByBagAndSlot = {},
      stacks = {
        GetStackInfo = function() return nil end
      }
    }

    local rendered = false
    render(view, context:New("test"), bag, mockSlotInfo, function()
      rendered = true
    end)

    assert.is_true(rendered)
  end)

  it("should pass correct options to view.content:Draw and correctly update bag frame size (Phase 8)", function()
    local parent = CreateFrame("Frame")
    local view = views:NewGrid(parent, const.BAG_KIND.BACKPACK)
    local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }

    local item1 = {
      bagid = 0,
      slotid = 1,
      slotkey = "0_1",
      itemHash = "hash1",
      isItemEmpty = false,
      itemInfo = {
        itemID = 1234,
        currentItemCount = 10,
        itemStackCount = 20,
        itemQuality = 1,
        itemIcon = 136,
        isBound = false,
      },
      questInfo = { isQuestItem = false },
    }

    local mockSlotInfo = {
      GetChangeset = function() return { item1 }, {}, {} end,
      GetCurrentItems = function() return { ["0_1"] = item1 } end,
      emptySlots = {},
      freeSlotKeys = {},
      emptySlotsSorted = {},
      emptySlotByBagAndSlot = {},
      stacks = {
        GetStackInfo = function() return nil end
      }
    }

    local rendered = false
    render(view, context:New("test"), bag, mockSlotInfo, function()
      rendered = true
    end)

    assert.is_true(rendered)
    -- Assert on the layout's parameters (Phase 8 contracts)
    local options = view.content.lastOptions
    assert.are.equal(221, options.maxWidthPerRow) -- ((37 + 4) * 5) + 16
    assert.are.equal(4, options.columns) -- sizeInfo.columnCount
    assert.is_not_nil(view.content.arranged)
  end)

  it("lays out again with new limits without binding again", function()
    local parent = CreateFrame("Frame")
    local view = views:NewGrid(parent, const.BAG_KIND.BACKPACK)
    local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }
    local item1 = {
      bagid = 0, slotid = 1, slotkey = "0_1", itemHash = "hash1", isItemEmpty = false,
      itemInfo = { itemID = 1234, currentItemCount = 10, itemStackCount = 20, itemQuality = 1, itemIcon = 136,
        isBound = false, category = "Things" },
      questInfo = { isQuestItem = false },
    }
    local slotInfo = {
      tabs = { [1] = { items = { item1 }, categories = { { name = "Things" } } } },
      stacks = { GetStackInfo = function() return nil end },
    }
    view:Bind(context:New("test"), bag, slotInfo)
    assert.is_false(view.rendering, "binding ends the pass")
    local section = view:GetSection("Things")
    local added, widths = 0, {}
    section.AddCell = function() added = added + 1 end
    local measure = section.Measure
    section.Measure = function(s, kind, itemsPerRow)
      table.insert(widths, itemsPerRow)
      return measure(s, kind, itemsPerRow)
    end

    view:Layout(context:New("test"), { itemsPerRow = 3, columns = 1 })
    view:Layout(context:New("test"), { itemsPerRow = 9, columns = 2 })

    assert.are.equal(0, added)
    assert.are.same({ 3, 9 }, widths)
    local last = view.content.lastOptions
    assert.are.equal((37 + 4) * 9 + 16, last.maxWidthPerRow)
    assert.are.equal(2, last.columns)
  end)

  -- Measure works the layout out from the sections' measures and moves nothing; Arrange applies
  -- it (render-pipeline.md, the layout engine). The canvas measures several layouts and arranges
  -- one (frames/bagcanvas.lua).
  it("measures a layout without moving anything, then arranges the measure it is given", function()
    local view = views:NewGrid(CreateFrame("Frame"), const.BAG_KIND.BACKPACK)
    local item1 = {
      bagid = 0, slotid = 1, slotkey = "0_1", itemHash = "hash1", isItemEmpty = false,
      itemInfo = { itemID = 1234, currentItemCount = 10, itemStackCount = 20, itemQuality = 1, itemIcon = 136,
        isBound = false, category = "Things" },
      questInfo = { isQuestItem = false },
    }
    view:Bind(context:New("test"), { kind = const.BAG_KIND.BACKPACK }, {
      tabs = { [1] = { items = { item1 }, categories = { { name = "Things" } } } },
      stacks = { GetStackInfo = function() return nil end },
    })
    local section = view:GetSection("Things")
    view.content.arranged, section.arranged = nil, nil
    local measured = view:Measure(7, 2)
    assert.is_nil(view.content.arranged)
    assert.is_nil(section.arranged)
    assert.are.same({ 7, 2, 100, 50 }, { measured.itemsPerRow, measured.columns, measured.width, measured.height })
    -- The grid lays each section out at its measured size, not its frame's.
    assert.are.same({ 50, 50 }, { view.content.lastOptions.sizeOf(section) })
    assert.are.same({ 100, 50 }, { view:Arrange(measured) })
    assert.are.equal(measured.sections[section], section.arranged)
    assert.are.equal(measured.content, view.content.arranged)
  end)

  -- Motion carries an item that changes section from where it was, worked out from where its new
  -- section is anchored at that moment: the sections are placed before their items, so a section
  -- that just appeared is already where it goes (render/motion.lua).
  it("places its sections before their items", function()
    local view = views:NewGrid(CreateFrame("Frame"), const.BAG_KIND.BACKPACK)
    local item1 = {
      bagid = 0, slotid = 1, slotkey = "0_1", itemHash = "hash1", isItemEmpty = false,
      itemInfo = { itemID = 1, currentItemCount = 1, itemStackCount = 1, itemQuality = 1, itemIcon = 1, isBound = false,
        category = "Things" },
      questInfo = { isQuestItem = false },
    }
    view:Bind(context:New("test"), { kind = const.BAG_KIND.BACKPACK }, {
      tabs = { [1] = { items = { item1 }, categories = { { name = "Things" } } } },
      stacks = { GetStackInfo = function() return nil end },
    })
    local section = view:GetSection("Things")
    local order = {}
    local arrangeSections, arrangeItems = view.content.Arrange, section.Arrange
    view.content.Arrange = function(...) table.insert(order, "sections") return arrangeSections(...) end
    section.Arrange = function(...) table.insert(order, "items") return arrangeItems(...) end
    view:Arrange(view:Measure(7, 2))
    assert.are.same({ "sections", "items" }, order)
  end)

  -- A measure function from the canvas replaces the sections' own (it caches them across layouts).
  it("measures its sections with the function it is given", function()
    local view = views:NewGrid(CreateFrame("Frame"), const.BAG_KIND.BACKPACK)
    local item1 = {
      bagid = 0, slotid = 1, slotkey = "0_1", itemHash = "hash1", isItemEmpty = false,
      itemInfo = { itemID = 1, currentItemCount = 1, itemStackCount = 1, itemQuality = 1, itemIcon = 1, isBound = false,
        category = "Things" },
      questInfo = { isQuestItem = false },
    }
    view:Bind(context:New("test"), { kind = const.BAG_KIND.BACKPACK }, {
      tabs = { [1] = { items = { item1 }, categories = { { name = "Things" } } } },
      stacks = { GetStackInfo = function() return nil end },
    })
    local asked = {}
    local measured = view:Measure(4, 1, function(section, itemsPerRow)
      table.insert(asked, { section, itemsPerRow })
      return { itemsPerRow = itemsPerRow, width = 77, height = 33, content = {} }
    end)
    assert.are.same({ { view:GetSection("Things"), 4 } }, asked)
    assert.are.same({ 77, 33 }, { view.content.lastOptions.sizeOf(view:GetSection("Things")) })
    local _ = measured
  end)

  it("returns the size it laid out to", function()
    local view = views:NewGrid(CreateFrame("Frame"), const.BAG_KIND.BACKPACK)
    view:Bind(context:New("test"), { kind = const.BAG_KIND.BACKPACK }, { tabs = { [1] = { items = {}, categories = {} } } })
    view.content.Measure = function(_, options)
      return { width = 123, height = 45, positions = {}, columnOf = {}, cells = options.cells }
    end
    local w, h = view:Layout(context:New("test"), { itemsPerRow = 5, columns = 1 })
    assert.are.same({ 123, 45 }, { w, h })
  end)

  -- An empty group's hint is what its view shows (#1216): it takes 260 across, as wide as a bag's content at its
  -- narrowest, and its text's height with 20 above and below, read each time it is measured.
  describe("an empty group's hint", function()
    local HINT = "Drag a section header to this tab at the bottom of the window to add a section to this group!"

    local function hintOf(view)
      for _, region in ipairs({ view.emptyGroupFrame:GetRegions() }) do
        if region.GetText and region:GetText() == HINT then
          return region
        end
      end
    end

    local function bound(tabID, tabCategories)
      local view = views:NewGrid(CreateFrame("Frame"), const.BAG_KIND.BACKPACK, tabID)
      view:Bind(context:New("test"), { kind = const.BAG_KIND.BACKPACK },
        { tabs = { [tabID] = { items = {}, categories = tabCategories } } })
      return view
    end

    it("measures the hint as the view's size while it shows", function()
      local view = bound(2, {})
      assert.is_true(view.emptyGroupFrame:IsShown())
      local hint = hintOf(view)
      assert.are.equal(220, hint:GetWidth())
      local measured = view:Measure(5, 1)
      assert.are.same({ 260, hint:GetStringHeight() + 40 }, { measured.width, measured.height })
      assert.are.same({ 100, 50 }, { measured.content.width, measured.content.height })
    end)

    it("reads the hint's height each time, as a theme's font may have changed it", function()
      local view = bound(2, {})
      hintOf(view).GetStringHeight = function() return 99 end
      assert.are.equal(139, view:Measure(5, 1).height)
    end)

    -- Data with no tabs has never been read, and the bag shows Loading... where the hint would be (frames/bag.lua).
    it("does not show before the bag's data was ever read", function()
      local view = views:NewGrid(CreateFrame("Frame"), const.BAG_KIND.BACKPACK, 2)
      view:Bind(context:New("test"), { kind = const.BAG_KIND.BACKPACK }, {})
      assert.is_false(view.emptyGroupFrame:IsShown())
      view:Bind(context:New("test"), { kind = const.BAG_KIND.BACKPACK }, { tabs = {} })
      assert.is_true(view.emptyGroupFrame:IsShown())
    end)

    it("keeps the content's size where the hint does not show", function()
      for _, case in ipairs({ { 1, {} }, { 2, { { name = "Things" } } } }) do
        local view = bound(case[1], case[2])
        assert.is_false(view.emptyGroupFrame:IsShown())
        local measured = view:Measure(5, 1)
        assert.are.same({ 100, 50 }, { measured.width, measured.height })
      end
    end)
  end)

  it("should support polymorphic NewBagView views and place items correctly", function()
    local parent = CreateFrame("Frame")
    local view = views:NewBagView(parent, const.BAG_KIND.BACKPACK)
    assert.are.equal(view.bagview, const.BAG_VIEW.SECTION_ALL_BAGS)

    local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }

    local item1 = {
      bagid = 0,
      slotid = 1,
      slotkey = "0_1",
      itemHash = "hash1",
      isItemEmpty = false,
      itemInfo = {
        itemID = 1234,
        currentItemCount = 10,
        itemStackCount = 20,
        itemQuality = 1,
        itemIcon = 136,
        isBound = false,
      },
      questInfo = { isQuestItem = false },
    }

    local mockSlotInfo = {
      GetChangeset = function() return { item1 }, {}, {} end,
      GetCurrentItems = function() return { ["0_1"] = item1 } end,
      emptySlots = {},
      freeSlotKeys = {},
      emptySlotsSorted = {},
      emptySlotByBagAndSlot = {},
      stacks = {
        GetStackInfo = function() return nil end
      }
    }

    local rendered = false
    render(view, context:New("test"), bag, mockSlotInfo, function()
      rendered = true
    end)

    assert.is_true(rendered)
  end)

  it("should filter out Recent Items and Free Space items in SECTION_GRID view", function()
    local parent = CreateFrame("Frame")
    local view = views:NewGrid(parent, const.BAG_KIND.BACKPACK)
    local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }

    items.GetItemDataFromSlotKey = function(self, slotkey)
      return { slotkey = slotkey }
    end

    local item1 = {
      bagid = 0,
      slotid = 1,
      slotkey = "0_1",
      isItemEmpty = false,
      itemInfo = {
        category = "Recent Items",
        itemID = 1234,
      },
    }

    local mockSlotInfo = {
      GetChangeset = function() return { item1 }, {}, {} end,
      GetCurrentItems = function() return { ["0_1"] = item1 } end,
      emptySlots = {},
      freeSlotKeys = {},
      emptySlotsSorted = {},
      emptySlotByBagAndSlot = {},
      stacks = {
        GetStackInfo = function() return nil end
      }
    }

    local rendered = false
    render(view, context:New("test"), bag, mockSlotInfo, function()
      rendered = true
    end)

    assert.is_true(rendered)
    assert.is_nil(view.sections["Recent Items"])
  end)

  it("should bypass Recent Items and Free Space filters in SECTION_ALL_BAGS view", function()
    local parent = CreateFrame("Frame")
    local view = views:NewBagView(parent, const.BAG_KIND.BACKPACK)
    local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }

    items.GetItemDataFromSlotKey = function(self, slotkey)
      return { slotkey = slotkey }
    end

    _G.C_Container = _G.C_Container or {}
    _G.C_Container.GetBagName = function(bagid)
      return "Backpack"
    end

    local item1 = {
      bagid = 0,
      slotid = 1,
      slotkey = "0_1",
      isItemEmpty = false,
      itemInfo = {
        category = "#1: Backpack",
        itemID = 1234,
      },
    }

    local mockSlotInfo = {
      GetChangeset = function() return { item1 }, {}, {} end,
      GetCurrentItems = function() return { ["0_1"] = item1 } end,
      emptySlots = {},
      freeSlotKeys = {},
      emptySlotsSorted = {},
      emptySlotByBagAndSlot = {},
      stacks = {
        GetStackInfo = function() return nil end
      },
      tabs = {
        [view.tabID] = {
          items = { item1 },
          categories = {
            { name = "#1: Backpack", shown = true }
          }
        }
      }
    }

    local rendered = false
    render(view, context:New("test"), bag, mockSlotInfo, function()
      rendered = true
    end)

    assert.is_true(rendered)
    assert.is_not_nil(view.sections["#1: Backpack"])
  end)

  it("should restrict retail bank items mathematically to the viewed bank type in SECTION_ALL_BAGS view for Bug 3", function()
    addon.isRetail = true
    const.ACCOUNT_BANK_BAGS = { [13] = 13, [14] = 14 }
    const.BANK_TAB = { BANK = -1 }

    local parent = CreateFrame("Frame")
    local view = views:NewBagView(parent, const.BAG_KIND.BANK)
    view.tabID = const.BANK_TAB.BANK -- character bank
    local bag = { kind = const.BAG_KIND.BANK, frame = CreateFrame("Frame") }

    items.GetItemDataFromSlotKey = function(self, slotkey)
      return { slotkey = slotkey }
    end

    _G.C_Container = _G.C_Container or {}
    _G.C_Container.GetBagName = function(bagid)
      if bagid == -1 then return "Character Bank" end
      return "Warbank Tab " .. (bagid - 12)
    end

    local itemCharacter = {
      bagid = -1,
      slotid = 1,
      slotkey = "-1_1",
      isItemEmpty = false,
      itemInfo = { category = "#1: Bank", itemID = 11 },
    }
    local itemWarbank1 = {
      bagid = 13,
      slotid = 1,
      slotkey = "13_1",
      isItemEmpty = false,
      itemInfo = { category = "#9: Warbank Tab 1", itemID = 12 },
    }

    local mockSlotInfo = {
      GetChangeset = function() return { itemCharacter, itemWarbank1 }, {}, {} end,
      GetCurrentItems = function() return { ["-1_1"] = itemCharacter, ["13_1"] = itemWarbank1 } end,
      emptySlots = {},
      freeSlotKeys = {},
      emptySlotsSorted = {},
      emptySlotByBagAndSlot = {},
      stacks = {
        GetStackInfo = function() return nil end
      },
      tabs = {
        [-1] = {
          items = { itemCharacter },
          categories = {
            { name = "#1: Bank", shown = true }
          }
        },
        [13] = {
          items = { itemWarbank1 },
          categories = {
            { name = "#9: Warbank Tab 1", shown = true }
          }
        }
      }
    }

    local rendered = false
    render(view, context:New("test"), bag, mockSlotInfo, function()
      rendered = true
    end)

    assert.is_true(rendered)
    -- Under character bank tabID = -1, ONLY character bank section should be rendered!
    assert.is_not_nil(view.sections["#1: Bank"])
    assert.is_nil(view.sections["#9: Warbank Tab 1"])

    -- Now let's switch tabID to 13 (Warbank Tab 1) and render again
    local view2 = views:NewBagView(parent, const.BAG_KIND.BANK)
    view2.tabID = 13
    rendered = false
    render(view2, context:New("test"), bag, mockSlotInfo, function()
      rendered = true
    end)

    assert.is_true(rendered)
    -- Under Warbank tabID = 13, ONLY warbank tab 13 should be rendered!
    assert.is_nil(view2.sections["#1: Bank"])
    assert.is_not_nil(view2.sections["#9: Warbank Tab 1"])

    -- Reset to clean up state
    addon.isRetail = nil
    const.ACCOUNT_BANK_BAGS = nil
    const.BANK_TAB = nil
  end)

  describe("Pre-sorted rendering path", function()
    it("should instantiate sections in correct pre-sorted order when sortedCategories is present", function()
      local originalCategoryBelongsToGroup = groups.CategoryBelongsToGroup
      groups.CategoryBelongsToGroup = function() return true end

      local parent = CreateFrame("Frame")
      local view = views:NewGrid(parent, const.BAG_KIND.BACKPACK)
      local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }

      local item1 = {
        bagid = 0,
        slotid = 1,
        slotkey = "0_1",
        isItemEmpty = false,
        itemInfo = { category = "Weapons", itemID = 1 },
      }
      local item2 = {
        bagid = 0,
        slotid = 2,
        slotkey = "0_2",
        isItemEmpty = false,
        itemInfo = { category = "Armor", itemID = 2 },
      }

      items.GetItemDataFromSlotKey = function(self, slotkey)
        if slotkey == "0_1" then return item1 end
        if slotkey == "0_2" then return item2 end
        return nil
      end

      local mockSlotInfo = {
        sortedItems = { item1, item2 },
        sortedCategories = {
          { name = "Weapons", count = 1 },
          { name = "Armor", count = 1 }
        },
        emptySlots = {},
        freeSlotKeys = {},
        emptySlotsSorted = {},
        emptySlotByBagAndSlot = {},
        totalItems = 2,
        stacks = {
          GetStackInfo = function() return nil end
        },
        tabs = {
          [view.tabID] = {
            items = { item1, item2 },
            categories = {
              { name = "Weapons", shown = true },
              { name = "Armor", shown = true }
            }
          }
        }
      }

      -- Pre-create/mock section structure
      view.sections = {}
      local createdOrder = {}
      view.GetOrCreateSection = function(self, ctx, category)
        table.insert(createdOrder, category)
        local sec = setmetatable({}, { __index = sectionProto })
        sec.frame = CreateFrame("Frame")
        view.sections[category] = sec
        -- Mock content:AddCell to trace addition order
        if not view.content.cells then view.content.cells = {} end
        table.insert(view.content.cells, sec)
        return sec
      end

      local rendered = false
      render(view, context:New("test"), bag, mockSlotInfo, function()
        rendered = true
      end)

      assert.is_true(rendered)
      -- The order of category creation must strictly follow sortedCategories: Weapons first, then Armor!
      assert.are.equal("Weapons", createdOrder[1])
      assert.are.equal("Armor", createdOrder[2])

      groups.CategoryBelongsToGroup = originalCategoryBelongsToGroup
    end)
  end)

  describe("Persistent item gaps", function()
    -- Builds a view whose GetOrCreateSection returns recording sections (one per
    -- category) that capture AddCell calls, and swaps ItemFrame:GetButton for a
    -- recorder, so we can assert how the view routes an isItemGap entry.
    local function renderWithGaps(newView)
      local parent = CreateFrame("Frame")
      local view = newView(parent, const.BAG_KIND.BACKPACK)
      local bag = { kind = const.BAG_KIND.BACKPACK, frame = CreateFrame("Frame") }

      local addedCells = {}
      local sections = {}
      view.sections = {}
      view.GetOrCreateSection = function(self, _, category)
        if not sections[category] then
          local sec = setmetatable({
            SetMaxCellWidth = function() end,
            RemoveHeader = function() end,
            Draw = function() return 50, 50 end,
            Measure = function(_, _, n) return { itemsPerRow = n, width = 50, height = 50, content = {} } end,
            Arrange = function() return 50, 50 end,
            GetItemsPerRowCap = function() return 1 end,
            GetAllCells = function() return {} end,
            AddCell = function(_, id, cell)
              table.insert(addedCells, { id = id, cell = cell })
            end,
          }, {})
          sec.frame = CreateFrame("Frame")
          sections[category] = sec
          self.sections[category] = sec
          if not self.content.cells then self.content.cells = {} end
          table.insert(self.content.cells, sec)
        end
        return sections[category]
      end

      local requestedButtons = {}
      local originalGetButton = itemFrame.GetButton
      itemFrame.GetButton = function(s, _, slotkey)
        table.insert(requestedButtons, slotkey)
        return s.Create()
      end
      finally(function() itemFrame.GetButton = originalGetButton end)

      local tabID = view.tabID or 1
      view.tabID = tabID
      local normal = {
        slotkey = "0_0",
        isItemEmpty = false,
        itemInfo = { category = "Cat", currentItemCount = 1, itemQuality = 1 },
        questInfo = { isQuestItem = false },
      }
      local gap = { isItemGap = true, slotkey = "gap:0_1", itemInfo = { category = "Cat" } }
      local slotInfo = {
        tabs = { [tabID] = { items = { normal, gap }, categories = { { name = "Cat" } } } },
        totalItems = 1,
        sectionLayouts = {},
      }

      local rendered = false
      render(view, context:New("gap"), bag, slotInfo, function() rendered = true end)

      return rendered, addedCells, requestedButtons
    end

    local function findCell(addedCells, id)
      for _, e in ipairs(addedCells) do
        if e.id == id then return e.cell end
      end
      return nil
    end

    local function requested(list, slotkey)
      for _, sk in ipairs(list) do
        if sk == slotkey then return true end
      end
      return false
    end

    it("routes a gap to a frameless cell and requests no button (grid view)", function()
      local rendered, addedCells, requestedButtons = renderWithGaps(function(p, k)
        return views:NewGrid(p, k)
      end)
      assert.is_true(rendered)

      local gapCell = findCell(addedCells, "gap:0_1")
      assert.is_not_nil(gapCell)
      assert.is_true(gapCell.isGap == true)
      assert.are.equal(37, gapCell.width)
      assert.are.equal(37, gapCell.height)

      assert.is_true(requested(requestedButtons, "0_0"))
      assert.is_false(requested(requestedButtons, "gap:0_1"))
    end)

    it("routes a gap to a frameless cell and requests no button (bag view)", function()
      local rendered, addedCells, requestedButtons = renderWithGaps(function(p, k)
        return views:NewBagView(p, k)
      end)
      assert.is_true(rendered)

      local gapCell = findCell(addedCells, "gap:0_1")
      assert.is_not_nil(gapCell)
      assert.is_true(gapCell.isGap == true)

      assert.is_true(requested(requestedButtons, "0_0"))
      assert.is_false(requested(requestedButtons, "gap:0_1"))
    end)
  end)
end)
