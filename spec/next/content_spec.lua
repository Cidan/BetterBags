-- A text sits a quarter pixel right of and above its whole pixel (next-pixel-perfect.md §2); one pixel is one unit here.
local TEXT = 0.25
-- content_spec.lua -- NextContent (next/content.lua): BetterBagsNext's canvas. It binds a tab's
-- data as sections in one column (Recent Items, the tab's categories in order, Free Space),
-- drawing and claiming the static item buttons, lays them out in rows of as many 44-pixel icons
-- as fit, and fades sections in one after the other (next.md §2).
local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

LoadBetterBagsModule("core/context.lua")

local createdStubs = {}
local function trackStub(name)
  local mod, created = StubBetterBagsModule(name)
  if created then table.insert(createdStubs, name) end
  return mod
end

local L = trackStub("Localization")
local originalG = L.G
L.G = function(_, key) return key end

-- The item buttons: one per slot key, as itemFrame:GetButton keeps them.
local itemFrame = trackStub("ItemFrame")
local masque = trackStub("Masque")
local originalGetButton = itemFrame.GetButton
local buttons
itemFrame.GetButton = function(_, _, slotkey)
  if buttons[slotkey] == nil then
    local b = { slotkey = slotkey, frame = CreateFrame("Frame"), drawn = {}, sized = 0 }
    b.frame:SetSize(37, 37)
    function b:SetItemFromData(_, data)
      self.data, self.isFreeSlot = data, nil
      table.insert(self.drawn, { "item", data })
    end
    function b:SetFreeSlots(_, data, count, nocount)
      self.data, self.isFreeSlot = data, true
      table.insert(self.drawn, { "free", data, count, nocount })
    end
    function b:GetItemData() return self.data end
    function b:SetSize(_, w, h)
      self.sized = self.sized + 1
      self.frame:SetSize(w, h)
    end
    buttons[slotkey] = b
  end
  return buttons[slotkey]
end

LoadBetterBagsModule("render/render.lua")
LoadBetterBagsModule("render/drawable.lua")
ResetModuleStub("NextStyle", "next/style.lua")
LoadBetterBagsModule("next/style.lua")
ResetModuleStub("NextTween", "next/tween.lua")
LoadBetterBagsModule("next/tween.lua")
ResetModuleStub("NextFill", "next/fill.lua")
LoadBetterBagsModule("next/fill.lua")
ResetModuleStub("NextContent", "next/content.lua")
LoadBetterBagsModule("next/content.lua")

local nextContent = addon:GetModule("NextContent")
local style = addon:GetModule("NextStyle")
local tween = addon:GetModule("NextTween")
local motion = addon:GetModule("Motion")
local render = addon:GetModule("Render")
local context = addon:GetModule("Context")

local STEP = style.ICON + style.GAP

describe("NextContent", function()
  local parent, canvas, claims

  before_each(function()
    render:Init()
    tween:Init()
    motion:Init()
    buttons = {}
    parent = CreateFrame("Frame")
    parent:Show()
    canvas = nextContent:Create(parent)
    claims = {}
  end)

  teardown(function()
    L.G = originalG
    itemFrame.GetButton = originalGetButton
    ResetModuleStub("NextContent", "next/content.lua")
    for i = #createdStubs, 1, -1 do ResetModuleStub(createdStubs[i]) end
  end)

  local replaced = {}
  local function override(tbl, key, value)
    table.insert(replaced, { tbl, key, rawget(tbl, key) })
    tbl[key] = value
  end

  after_each(function()
    for i = #replaced, 1, -1 do replaced[i][1][replaced[i][2]] = replaced[i][3] end
    replaced = {}
  end)

  local function item(slotkey, category)
    return { slotkey = slotkey, itemInfo = { category = category } }
  end

  local function gap(slotkey, category)
    return { slotkey = "gap:" .. slotkey, isItemGap = true, itemInfo = { category = category } }
  end

  -- data builds slot info: tab 1 with its categories in order, and Recent Items in sortedItems.
  local function data(opts)
    return {
      sortedItems = opts.recent or {},
      tabs = { [1] = { categories = opts.categories or {}, items = opts.items or {}, freeSpace = opts.free } },
    }
  end

  local function bind(slotInfo, tabID)
    canvas:Bind(context:New("spec"), slotInfo, tabID or 1, claims)
  end

  local function draw(width)
    return render:NewRenderChain(canvas, { ctx = context:New("spec") }, { Width = width or style.GRID_WIDTH })
  end

  local function names()
    local out = {}
    for _, section in ipairs(canvas.order) do table.insert(out, section.name) end
    return out
  end

  local function at(frame)
    local _, rel, _, x, y = frame:GetPoint(1)
    return rel, x, y
  end

  local function finishTweens()
    for _ = 1, 200 do
      local update = tween.driver and tween.driver:GetScript("OnUpdate")
      if update == nil then return end
      update(tween.driver, 0.05)
    end
  end

  it("binds Recent Items first, the tab's categories in their order, then Free Space", function()
    bind(data({
      recent = { item("0_9", "Recent Items"), item("0_1", "Armor") },
      categories = { { name = "Weapons" }, { name = "Empty" }, { name = "Armor" } },
      items = { item("0_1", "Armor"), item("0_2", "Weapons"), item("0_3", "Armor") },
      free = { showAll = false, buttons = { { slotkey = "1_5", count = 12, key = "Bag" } } },
    }))
    assert.are.same({ "Recent Items", "Weapons", "Armor", "Free Space" }, names(), "a category with nothing is left out")
    assert.are.equal("recent", canvas.order[1].kind)
    assert.are.equal("free", canvas.order[4].kind)
    local armor = canvas.order[3]
    assert.are.equal(buttons["0_1"], armor.entries[1].item)
    assert.are.equal(buttons["0_3"], armor.entries[2].item)
  end)

  it("shows an item whose category the tab does not list, after the listed ones", function()
    bind(data({
      categories = { { name = "Armor" } },
      items = { item("0_1", "Stray"), item("0_2", "Armor") },
    }))
    assert.are.same({ "Armor", "Stray" }, names())
  end)

  it("draws every button it shows from its data, claims it and hangs it in its section", function()
    local sword = item("0_2", "Weapons")
    local slot = { slotkey = "0_4", isFreeSlot = true, itemInfo = { category = "Weapons" } }
    bind(data({
      categories = { { name = "Weapons" } },
      items = { sword, slot },
      free = { showAll = false, buttons = { { slotkey = "1_5", count = 12, key = "Bag" } } },
    }))
    assert.are.same({ { "item", sword } }, buttons["0_2"].drawn)
    assert.are.same({ { "free", slot, -1 } }, buttons["0_4"].drawn)
    assert.are.equal(12, buttons["1_5"].drawn[1][3])
    for key in pairs({ ["0_2"] = true, ["0_4"] = true, ["1_5"] = true }) do
      assert.is_true(claims[buttons[key]], key)
    end
    assert.are.equal(canvas.order[1].cells, buttons["0_2"].frame:GetParent())
    assert.are.equal(buttons["0_2"], canvas.buttons["0_2"])
  end)

  it("draws every free slot one by one when the data shows them all", function()
    local slots = { { slotkey = "1_5", count = 1 }, { slotkey = "1_6", count = 1 } }
    bind(data({ free = { showAll = true, buttons = slots } }))
    assert.are.same({ "free", slots[1], 1, true }, buttons["1_5"].drawn[1])
    assert.are.equal("2", canvas.order[1].count:GetText())
  end)

  it("sizes its buttons to big icons, once", function()
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
    assert.are.equal(style.ICON, buttons["0_1"].frame:GetWidth())
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
    assert.are.equal(1, buttons["0_1"].sized)
  end)

  -- Its bag's Icon Scale (its page's Size tab), read as it draws.
  it("sizes its buttons to its bag's Icon Scale", function()
    canvas:SetIconSource(function() return 150 end)
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
    assert.are.equal(style:IconAt(150), buttons["0_1"].frame:GetWidth())
    canvas:SetIconSource(nil)
  end)

  it("titles each section and counts what it holds", function()
    bind(data({
      categories = { { name = "Armor" } },
      items = { item("0_1", "Armor"), gap("0_2", "Armor"), item("0_3", "Armor") },
      free = { showAll = false, buttons = { { slotkey = "1_5", count = 12 }, { slotkey = "5_1", count = 30 } } },
    }))
    assert.are.equal("Armor", canvas.order[1].title:GetText())
    assert.are.equal("2", canvas.order[1].count:GetText(), "gaps are not counted")
    assert.are.equal("42", canvas.order[2].count:GetText(), "free slots in every bag")
    assert.are.equal(42, canvas.freeTotal)
    bind(data({ categories = { { name = "Armor" } }, items = { item("0_1", "Armor") } }))
    assert.are.equal(0, canvas.freeTotal, "none without free space")
  end)

  -- Issue #1393: Show Free Space off (the data marks the tab's Free Space hidden) draws no Free Space section and claims
  -- none of its buttons; the footer still counts its free slots.
  it("draws no Free Space section for hidden Free Space, and still counts its free slots", function()
    bind(data({
      categories = { { name = "Armor" } },
      items = { item("0_1", "Armor") },
      free = { showAll = false, hidden = true, buttons = { { slotkey = "1_5", count = 12 }, { slotkey = "5_1", count = 30 } } },
    }))
    assert.are.same({ "Armor" }, names())
    assert.is_nil(canvas.byName["Free Space"])
    assert.is_nil(buttons["1_5"], "no button drawn for it")
    assert.is_nil(buttons["5_1"], "no button drawn for it")
    assert.are.equal(42, canvas.freeTotal)
    bind(data({ free = { showAll = true, hidden = true, buttons = { { slotkey = "1_5", count = 1 }, { slotkey = "1_6", count = 1 } } } }))
    assert.are.same({}, names())
    assert.are.equal(2, canvas.freeTotal)
  end)

  it("puts away the Free Space section drawn before once Free Space is hidden", function()
    local slots = { { slotkey = "1_5", count = 12 } }
    bind(data({ free = { showAll = false, buttons = slots } }))
    local section = canvas.byName["Free Space"]
    assert.is_not_nil(section)
    assert.is_true(claims[buttons["1_5"]])
    claims = {}
    bind(data({ free = { showAll = false, hidden = true, buttons = slots } }))
    assert.is_nil(canvas.byName["Free Space"])
    assert.are.same({}, names())
    assert.is_false(section.frame:IsShown())
    assert.is_nil(claims[buttons["1_5"]], "its button is not claimed again")
  end)

  it("lays its sections out in one column, in rows of as many icons as fit", function()
    local items = {}
    for i = 1, 10 do table.insert(items, item("0_" .. i, "A")) end
    table.insert(items, item("1_1", "B"))
    bind(data({ categories = { { name = "A" }, { name = "B" } }, items = items }))
    local result = draw(style.GRID_WIDTH)
    local a, b = canvas.order[1], canvas.order[2]
    assert.are.same({ canvas.frame, 0, 0 }, { at(a.frame) })
    local aHeight = style.SECTION_HEADER + 2 * STEP - style.GAP
    assert.are.same({ canvas.frame, 0, -(aHeight + style.SECTION_SPACING) }, { at(b.frame) })
    assert.are.same({ a.cells, 0, 0 }, { at(buttons["0_1"].frame) })
    assert.are.same({ a.cells, 7 * STEP, 0 }, { at(buttons["0_8"].frame) })
    assert.are.same({ a.cells, 0, -STEP }, { at(buttons["0_9"].frame) }, "eight to a row")
    local bHeight = style.SECTION_HEADER + STEP - style.GAP
    assert.are.same({ style.GRID_WIDTH, aHeight + style.SECTION_SPACING + bHeight }, { result.Width, result.Height })
  end)

  -- A small panel let go snaps to its widest row of icons (next.md §14g): the canvas says how many cells a width
  -- holds and how wide they are, in units, as it decides its rows (MeasureSection), and how many its largest section
  -- in the column holds.
  it("says how many cells its largest section in the column holds", function()
    assert.are.equal(0, canvas:Widest(), "none while it shows nothing")
    local items = {}
    for i = 1, 10 do table.insert(items, item("0_" .. i, "A")) end
    for i = 1, 3 do table.insert(items, item("1_" .. i, "B")) end
    table.insert(items, gap("1_4", "B"))
    bind(data({ categories = { { name = "A" }, { name = "B" } }, items = items }))
    draw()
    assert.are.equal(10, canvas:Widest())
    local a = canvas.byName.A
    canvas:HoldOut(a)
    assert.are.equal(4, canvas:Widest(), "a section waiting in a dock is out of the column; a gap takes a cell")
    canvas:Returning(a)
    assert.are.equal(10, canvas:Widest(), "one flying back has its room again")
    canvas:Return(a)
    canvas:MarkLeaving("A")
    assert.are.equal(4, canvas:Widest(), "one leaving is out of the column")
  end)

  it("says how many cells a width to lay out for holds, and how wide they are", function()
    assert.are.equal(8, canvas:PerRow(style.GRID_WIDTH))
    assert.are.equal(7, canvas:PerRow(style.GRID_WIDTH - 1))
    assert.are.equal(1, canvas:PerRow(1), "one, however narrow")
    assert.are.equal(style.GRID_WIDTH, canvas:RowWidth(8))
    assert.are.equal(7 * STEP - style.GAP, canvas:RowWidth(7))
    canvas:SetCards(true)
    local card = style.VENDOR_CARD_WIDTH + style.GAP
    assert.are.equal(3, canvas:PerRow(3 * card - style.GAP))
    assert.are.equal(3 * card - style.GAP, canvas:RowWidth(3))
    canvas:SetCards(false)
  end)

  it("fits fewer icons to a row in a narrower width", function()
    local items = {}
    for i = 1, 6 do table.insert(items, item("0_" .. i, "A")) end
    bind(data({ categories = { { name = "A" } }, items = items }))
    draw(5 * STEP - style.GAP)
    assert.are.same({ canvas.order[1].cells, 0, -STEP }, { at(buttons["0_6"].frame) })
  end)

  -- Reported: a panel's items moved between rows as its Bag Scale changed (next-pixel-perfect.md §3). How
  -- many go in a row comes from the width to lay out for (LayoutWidth) in units, with the theme's icon and
  -- gap, so it is the same on every grid; the items stand on the grid's whole-pixel step.
  it("decides how many icons go in a row from the width to lay out for, the same on every grid", function()
    local layout = dofile("spec/helpers/layout.lua")
    local undo = layout.UseScreen(3396, 1362, 0.65)
    -- Under UIParent, as a panel is: its grid is the UI scale times its own.
    parent:SetParent(UIParent)
    finally(function()
      parent:SetParent(nil)
      undo()
    end)
    local items = {}
    for i = 1, 13 do table.insert(items, item("0_" .. i, "A")) end
    bind(data({ categories = { { name = "A" } }, items = items }))
    -- Placed at once: a canvas shown moves what changed place.
    canvas:SetInstant(true)
    local width = 7 * STEP - style.GAP + 0.5
    for percent = 50, 150, 5 do
      parent:SetScale(percent / 100)
      render:NewRenderChain(canvas, { ctx = context:New("spec") }, { Width = width, LayoutWidth = width })
      local cells = canvas.order[1].cells
      local _, _, _, x7, y7 = buttons["0_7"].frame:GetPoint(1)
      local _, _, _, x8, y8 = buttons["0_8"].frame:GetPoint(1)
      assert.is_true(y7 == 0 and x7 > 0, "seven in the first row at " .. percent .. "%")
      assert.are.same({ cells, 0 }, { select(2, buttons["0_8"].frame:GetPoint(1)), x8 }, "the eighth starts the next row at " .. percent .. "%")
      assert.is_true(y8 < 0)
      -- The row fits the width it is drawn in, every gap the same: where the grid's rounded lengths would run
      -- past it, the gap closes by the pixel or two the rounding added.
      local section = canvas.order[1]
      local _, _, _, x2 = buttons["0_2"].frame:GetPoint(1)
      for i = 2, 7 do
        local _, _, _, x = buttons["0_" .. i].frame:GetPoint(1)
        assert.is_true(math.abs(x - (i - 1) * x2) < 1e-6, "even steps at " .. percent .. "%")
      end
      assert.is_true(x7 + buttons["0_7"].frame:GetWidth() <= section.frame:GetWidth() + 1e-6,
        string.format("the row fits at %d%%: %.3f past", percent, x7 + buttons["0_7"].frame:GetWidth() - section.frame:GetWidth()))
    end
    parent:SetScale(1)
    canvas:SetInstant(false)
  end)

  -- Reported: "resizing the window in general ... causes a ton of item icon jitter all over". Simulated with a grip
  -- dragged a pixel a frame: a pixel or two after each column was added, every icon jumped again, up to 19 pixels
  -- across and a pixel or three down, the gaps closed for the width drawn opening again. A column count keeps one
  -- layout whatever the width it is drawn in.
  it("keeps one layout for a column count whatever the width it is drawn in, on every grid", function()
    local layout = dofile("spec/helpers/layout.lua")
    local undo = layout.UseScreen(3396, 1362, 0.65)
    parent:SetParent(UIParent)
    finally(function()
      parent:SetParent(nil)
      undo()
    end)
    local items = {}
    for i = 1, 20 do table.insert(items, item("0_" .. i, "A")) end
    bind(data({ categories = { { name = "A" } }, items = items }))
    canvas:SetInstant(true)
    local function places()
      local out = {}
      for i = 1, 20 do
        local _, _, _, x, y = buttons["0_" .. i].frame:GetPoint(1)
        out[i] = x .. "," .. y
      end
      return out
    end
    for percent = 50, 150, 5 do
      parent:SetScale(percent / 100)
      local expected
      local from = canvas:RowWidth(7)
      for width = from, canvas:RowWidth(8) - 0.25, 0.25 do
        render:NewRenderChain(canvas, { ctx = context:New("spec") }, { Width = width, LayoutWidth = width })
        expected = expected or places()
        assert.are.same(expected, places(), string.format("seven to a row at %d%%, %.2f wide", percent, width))
      end
      local section = canvas.order[1]
      local _, _, _, x7 = buttons["0_7"].frame:GetPoint(1)
      render:NewRenderChain(canvas, { ctx = context:New("spec") }, { Width = from, LayoutWidth = from })
      assert.is_true(x7 + buttons["0_7"].frame:GetWidth() <= section.frame:GetWidth() + 1e-6,
        string.format("the row fits its own width at %d%%", percent))
    end
    parent:SetScale(1)
    canvas:SetInstant(false)
  end)

  -- A section laid out again with no width to lay out for (in a dock card, at the card's scale) keeps the
  -- rows it had.
  it("keeps a section's rows when it is laid out again without a width to lay out for", function()
    local items = {}
    for i = 1, 13 do table.insert(items, item("0_" .. i, "A")) end
    bind(data({ categories = { { name = "A" } }, items = items }))
    render:NewRenderChain(canvas, { ctx = context:New("spec") }, { Width = 7 * STEP, LayoutWidth = 6 * STEP - style.GAP })
    local section = canvas.order[1]
    assert.are.same({ section.cells, 0, -STEP }, { at(buttons["0_7"].frame) }, "six to a row")
    canvas:LayoutSection(section, 9 * STEP)
    assert.are.same({ section.cells, 0, -STEP }, { at(buttons["0_7"].frame) }, "still six")
  end)

  it("keeps a gap's cell empty", function()
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A"), gap("0_2", "A"), item("0_3", "A") } }))
    draw()
    assert.are.same({ canvas.order[1].cells, 2 * STEP, 0 }, { at(buttons["0_3"].frame) })
  end)

  it("reuses a section drawn again, and hides and pools one that is not", function()
    bind(data({ categories = { { name = "A" }, { name = "B" } }, items = { item("0_1", "A"), item("0_2", "B") } }))
    local a, b = canvas.order[1], canvas.order[2]
    assert.is_true(a.isNew)
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
    assert.are.equal(a, canvas.order[1])
    assert.is_false(a.isNew)
    assert.is_false(b.frame:IsShown())
    assert.are.equal(b, canvas.pool[1])
    bind(data({ categories = { { name = "A" }, { name = "C" } }, items = { item("0_1", "A"), item("0_3", "C") } }))
    assert.are.equal(b, canvas.order[2], "a pooled section is used again")
    assert.is_true(b.isNew)
    assert.are.equal("C", b.title:GetText())
  end)

  it("fades sections in one after the other, rising into place", function()
    bind(data({ categories = { { name = "A" }, { name = "B" } }, items = { item("0_1", "A"), item("0_2", "B") } }))
    draw()
    local a, b = canvas.order[1], canvas.order[2]
    canvas:Cascade(true)
    assert.are.equal(0, a.frame:GetAlpha())
    assert.are.same({ a.frame, 0, -style.RISE }, { at(a.inner) })
    tween:Step(style.Time.Stagger)
    assert.is_true(a.frame:GetAlpha() > 0)
    assert.are.equal(0, b.frame:GetAlpha(), "the next one waits its turn")
    finishTweens()
    assert.are.equal(1, a.frame:GetAlpha())
    assert.are.equal(1, b.frame:GetAlpha())
    assert.are.same({ a.frame, 0, 0 }, { at(a.inner) })
  end)

  it("fades in only the sections that are new, on an ordinary draw", function()
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
    canvas:Cascade(true)
    finishTweens()
    bind(data({ categories = { { name = "A" }, { name = "B" } }, items = { item("0_1", "A"), item("0_2", "B") } }))
    canvas:Cascade(false)
    assert.are.equal(1, canvas.order[1].frame:GetAlpha())
    assert.are.equal(0, canvas.order[2].frame:GetAlpha())
  end)

  it("moves what changed place while shown, and places at once while hidden", function()
    local function bindTwo(first)
      bind(data({ categories = { { name = "A" } }, items = { item(first, "A"), item("0_2", "A") } }))
    end
    bindTwo("0_1")
    draw()
    bind(data({ categories = { { name = "A" } }, items = { item("0_2", "A") } }))
    draw()
    assert.are.same({ STEP, 0, 0, 0 }, { motion:GetMove(buttons["0_2"].frame) })
    motion:Step(1)
    parent:Hide()
    bindTwo("0_1")
    draw()
    assert.is_nil(motion:GetMove(buttons["0_2"].frame))
    assert.are.same({ canvas.order[1].cells, STEP, 0 }, { at(buttons["0_2"].frame) })
  end)

  -- Everything that moves in answer to the player takes NextStyle.Time.Interaction (next.md §5).
  it("glides an item to its new place in the interaction time, easing in and out", function()
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A"), item("0_2", "A") } }))
    draw()
    bind(data({ categories = { { name = "A" } }, items = { item("0_2", "A") } }))
    draw()
    local frame = buttons["0_2"].frame
    motion:Step(style.Time.Interaction / 4)
    local x = select(4, frame:GetPoint(1))
    assert.is_true(math.abs(x - STEP * (1 - (3 * 0.25 ^ 2 - 2 * 0.25 ^ 3))) < 1e-6, tostring(x))
    motion:Step(style.Time.Interaction * 3 / 4)
    assert.are.equal(0, (select(4, frame:GetPoint(1))))
    assert.is_nil(motion:GetMove(frame))
  end)

  -- Reported by the adversarial review: a bank of 500 items on 6 tabs started 1,057 flights opening, each tab's read
  -- re-sorting everything while the last tab's flights were under way (refresh-scheduler.md §11a).
  it("places what a read that adds a tab moved at once, and glides again on the read after", function()
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A"), item("0_2", "A") } }))
    draw()
    local arrived = data({ categories = { { name = "A" } }, items = { item("0_2", "A"), item("0_1", "A") } })
    arrived.tabArrived, arrived.layoutResets = true, 1
    bind(arrived)
    draw()
    assert.is_nil(motion:GetMove(buttons["0_1"].frame))
    assert.is_nil(motion:GetMove(buttons["0_2"].frame))
    assert.are.equal(0, (select(4, buttons["0_2"].frame:GetPoint(1))))
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A"), item("0_2", "A") } }))
    draw()
    assert.is_not_nil(motion:GetMove(buttons["0_1"].frame))
    motion:Step(1)
  end)

  -- It stays on the committed data until the next read: a draw of that read again (a tab switched, a redraw) glides.
  it("places at once only the draw of the read that added a tab", function()
    local function read(first, second)
      local slotInfo = data({ categories = { { name = "A" } }, items = { item(first, "A"), item(second, "A") } })
      slotInfo.tabArrived, slotInfo.layoutResets = true, 1
      return slotInfo
    end
    bind(read("0_1", "0_2"))
    draw()
    bind(read("0_2", "0_1"))
    draw()
    assert.is_not_nil(motion:GetMove(buttons["0_1"].frame))
    motion:Step(1)
  end)

  -- A font string keeps the width its text took through a font change, and cuts what no longer fits (next-themes.md §14).
  it("measures a title again in the font a theme gives it", function()
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
    draw()
    local title = canvas.byName.A.title
    local widths, texts = {}, {}
    local setWidth, setText = title.SetWidth, title.SetText
    title.SetWidth = function(self, w) table.insert(widths, w) return setWidth(self, w) end
    title.SetText = function(self, t) table.insert(texts, t) return setText(self, t) end
    canvas:ApplyStyle(context:New("spec"))
    title.SetWidth, title.SetText = nil, nil
    assert.are.equal(0, widths[1])
    assert.are.equal("A", texts[1])
  end)

  it("moves an item a pose at a time under a theme's stop motion", function()
    local saved = style.StopMotion
    local stepping = { FPS = 10 }
    style.StopMotion = stepping
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A"), item("0_2", "A") } }))
    draw()
    bind(data({ categories = { { name = "A" } }, items = { item("0_2", "A") } }))
    draw()
    style.StopMotion = saved
    assert.are.equal(stepping, motion.moves[buttons["0_2"].frame].stepping)
    motion:Step(1)
  end)

  -- BetterBags Next's vendor (next.md §10) binds sections of its own buttons, taller than an icon
  -- (the price is under it).
  -- A tab shown in slot order draws its empty slots in place and carries no Free Space (the data
  -- phase leaves it out: the section took a slot's only button out of its place). The panel's
  -- footer still says how many slots are free.
  -- Reported: put an item in the backpack, sort, take it out, sort, and icons flew about though every item showed where it was. Each
  -- button belongs to a bag slot, and a sort moves items between slots. A move follows the icon, not the button.
  describe("moving what shows, not the slot behind it", function()
    local function shown(slotkey, category, hash)
      local d = item(slotkey, category)
      d.itemHash = hash
      return d
    end

    local function moving()
      local count = 0
      for _, button in pairs(buttons) do
        if motion:GetMove(button.frame) then count = count + 1 end
      end
      return count
    end

    local function place(slotkey)
      local _, _, _, x, y = buttons[slotkey].frame:GetPoint(1)
      return x, y
    end

    -- onScreen adds a frame's anchors up to the canvas.
    local function onScreen(frame)
      local x, y, f = 0, 0, frame
      while f ~= canvas.frame do
        local _, relativeTo, _, ox, oy = f:GetPoint(1)
        assert.is_not_nil(relativeTo, "anchored all the way up")
        x, y, f = x + ox, y + oy, relativeTo
      end
      return x, y
    end

    local function layout(list)
      local items = {}
      for _, entry in ipairs(list) do table.insert(items, shown(entry[1], entry[2], entry[3])) end
      return data({ categories = { { name = "A" }, { name = "B" } }, items = items })
    end

    it("moves nothing when a sort leaves every item showing where it was", function()
      bind(layout({ { "0_1", "A", "sword" }, { "0_2", "A", "axe" }, { "0_3", "A", "bow" }, { "0_4", "B", "ring" } }))
      draw()
      local x2, y2 = place("0_2")
      bind(layout({ { "1_1", "A", "sword" }, { "0_1", "A", "axe" }, { "0_2", "A", "bow" }, { "0_3", "B", "ring" } }))
      draw()
      assert.are.equal(0, moving())
      local x, y = place("0_1")
      assert.are.same({ x2, y2 }, { x, y }, "the button of slot 0_1 now stands where the axe stood")
    end)

    it("moves nothing when identical stacks change slots", function()
      bind(layout({ { "0_1", "A", "potion" }, { "0_2", "A", "potion" } }))
      draw()
      bind(layout({ { "0_2", "A", "potion" }, { "0_1", "A", "potion" } }))
      draw()
      assert.are.equal(0, moving())
    end)

    it("moves an item a sort does put somewhere else, on the button that shows it now", function()
      bind(layout({ { "0_1", "A", "sword" }, { "0_2", "A", "axe" } }))
      draw()
      local swordX, swordY = place("0_1")
      local axeX = place("0_2")
      bind(layout({ { "0_1", "A", "axe" }, { "0_2", "A", "sword" } }))
      draw()
      assert.are.same({ swordX, swordY, axeX, swordY }, { motion:GetMove(buttons["0_2"].frame) })
      assert.are.same({ axeX, swordY, swordX, swordY }, { motion:GetMove(buttons["0_1"].frame) })
    end)

    it("moves an item from its old section to its new one, on a different button", function()
      bind(layout({ { "0_1", "A", "sword" }, { "0_2", "B", "ring" } }))
      draw()
      bind(layout({ { "0_2", "A", "ring" }, { "0_1", "B", "sword" } }))
      draw()
      assert.are.equal(2, moving())
    end)

    -- The Recent Items section is released in the same draw that moves its last item out.
    it("moves an item out of Recent Items to its section when Recent Items goes away", function()
      local new = shown("0_3", L:G("Recent Items"), "gem")
      local old = shown("0_1", "A", "sword")
      bind(data({ recent = { new }, categories = { { name = "A" } }, items = { old } }))
      draw()
      assert.are.equal(L:G("Recent Items"), canvas.order[1].name)
      local wasX, wasY = onScreen(buttons["0_3"].frame)
      bind(data({ categories = { { name = "A" } }, items = { shown("0_1", "A", "sword"), shown("0_2", "A", "gem") } }))
      draw()
      assert.is_not_nil(motion:GetMove(buttons["0_2"].frame), "it flies")
      local nowX, nowY = onScreen(buttons["0_2"].frame)
      assert.are.same({ wasX, wasY }, { nowX, nowY }, "from where it showed")
      assert.is_nil(motion:GetMove(buttons["0_1"].frame), "the sword stays in its section")
    end)

    it("shows a looted stack's new count where it stands, on its own button", function()
      local before, after = shown("0_1", "A", "potion"), shown("0_1", "A", "potion")
      before.stackedCount, after.stackedCount = 5, 12
      bind(data({ categories = { { name = "A" } }, items = { before } }))
      draw()
      local x, y = place("0_1")
      bind(data({ categories = { { name = "A" } }, items = { after } }))
      draw()
      assert.are.equal(0, moving())
      assert.are.equal(12, buttons["0_1"].data.stackedCount)
      assert.are.same({ x, y }, { place("0_1") })
    end)

    -- Bank and guild bank tabs share a canvas and its sections, and hold items that look alike.
    it("flies nothing when another tab shows an item the last tab showed", function()
      local tabs = {
        [1] = { categories = { { name = "A" } }, items = { shown("6_1", "A", "herb"), shown("6_2", "A", "ore") } },
        [2] = { categories = { { name = "A" } }, items = {
          shown("7_1", "A", "cloth"), shown("7_2", "A", "leather"), shown("7_3", "A", "herb") } },
      }
      local info = { sortedItems = {}, tabs = tabs }
      bind(info, 1)
      draw()
      bind(info, 2)
      draw()
      assert.are.equal(0, moving())
    end)

    it("still flies what changed place when the same tab is drawn again", function()
      local function onTab(category)
        return { sortedItems = {}, tabs = { [2] = { categories = { { name = "A" }, { name = "B" } }, items = {
          shown("0_1", "A", "ore"), shown("0_2", category, "herb") } } } }
      end
      bind(onTab("A"), 2)
      draw()
      bind(onTab("B"), 2)
      draw()
      assert.are.equal(1, moving())
    end)

    it("places what it left of a pass another render left open, when it renders with none of its own", function()
      bind(layout({ { "0_1", "A", "sword" } }))
      draw()
      motion:BeginPass({})
      canvas:SetInstant(true)
      bind(layout({ { "0_1", "A", "sword" }, { "0_2", "A", "axe" } }))
      draw()
      canvas:SetInstant(false)
      assert.is_nil(motion.pass)
      assert.are.equal(1, buttons["0_2"].frame:GetNumPoints())
    end)

    it("still moves the items that close a gap when a sort takes it away", function()
      local sword, ax = shown("0_1", "A", "sword"), shown("0_3", "A", "axe")
      bind(data({ categories = { { name = "A" } }, items = { sword, gap("0_2", "A"), ax } }))
      draw()
      bind(layout({ { "0_1", "A", "sword" }, { "0_2", "A", "axe" } }))
      draw()
      assert.are.equal(1, moving())
      assert.is_not_nil(motion:GetMove(buttons["0_2"].frame))
    end)

    it("does not fly a free slot from where another one stood", function()
      local free = { buttons = { { slotkey = "0_9", count = 3 } } }
      bind(data({ categories = {}, items = {}, free = free }))
      draw()
      bind(data({ categories = {}, items = {}, free = { buttons = { { slotkey = "0_8", count = 2 } } } }))
      draw()
      assert.are.equal(0, moving())
    end)

    it("places everything at once on the first draw after it hid", function()
      bind(layout({ { "0_1", "A", "sword" }, { "0_2", "A", "axe" } }))
      draw()
      parent:Hide()
      draw()
      parent:Show()
      bind(layout({ { "0_1", "A", "axe" }, { "0_2", "A", "sword" } }))
      draw()
      assert.are.equal(0, moving())
    end)

    it("places everything at once while it is sized", function()
      bind(layout({ { "0_1", "A", "sword" }, { "0_2", "A", "axe" } }))
      draw()
      canvas:SetInstant(true)
      bind(layout({ { "0_1", "A", "axe" }, { "0_2", "A", "sword" } }))
      draw()
      assert.are.equal(0, moving())
      canvas:SetInstant(false)
    end)
  end)

  describe("free slots drawn in place", function()
    local function emptySlot(slotkey, category)
      return { slotkey = slotkey, isFreeSlot = true, itemInfo = { category = category } }
    end

    it("counts them in its free slots, drawn as free slots where they are", function()
      bind(data({
        categories = { { name = "#1: Bag" } },
        items = { item("0_1", "#1: Bag"), emptySlot("0_2", "#1: Bag"), emptySlot("0_3", "#1: Bag") },
      }))
      assert.are.equal(2, canvas.freeTotal)
      assert.is_nil(canvas.byName["Free Space"])
      assert.are.same({ "free", -1 }, { buttons["0_2"].drawn[1][1], buttons["0_2"].drawn[1][3] })
    end)

    it("adds them to the free slots Free Space counts", function()
      bind(data({
        categories = { { name = "#1: Bag" } },
        items = { emptySlot("0_2", "#1: Bag") },
        free = { showAll = false, buttons = { { slotkey = "1_1", count = 5, key = "Bag" } } },
      }))
      assert.are.equal(6, canvas.freeTotal)
      assert.are.equal("5", canvas.byName["Free Space"].count:GetText())
    end)
  end)

  -- The guild bank's slots are not bag slots: its canvas takes its buttons from the guild bank's own
  -- buttons (NextGuildButton) instead of the item buttons (guild-bank.md §5).
  describe("a source of buttons of its own", function()
    it("draws every button, Free Space's too, from the source it is given, and claims them", function()
      local made = {}
      local source = {
        GetButton = function(_, _, slotkey)
          made[slotkey] = made[slotkey] or { slotkey = slotkey, frame = CreateFrame("Frame"), drawn = {},
            SetItemFromData = function(self, _, d) table.insert(self.drawn, { "item", d }) end,
            SetFreeSlots = function(self, _, d, count) table.insert(self.drawn, { "free", d, count }) end,
            SetSize = function(self, _, w, h) self.frame:SetSize(w, h) end }
          return made[slotkey]
        end,
      }
      canvas:SetButtonSource(source)
      bind(data({
        categories = { { name = "Ore" } },
        items = { item("1001_1", "Ore") },
        free = { showAll = false, buttons = { { slotkey = "1001_2", bagid = 1001, slotid = 2, count = 96, key = "Gear" } } },
      }))
      assert.are.same({}, buttons, "no item button is taken")
      assert.are.equal("item", made["1001_1"].drawn[1][1])
      assert.are.same({ "free", 96 }, { made["1001_2"].drawn[1][1], made["1001_2"].drawn[1][3] })
      assert.is_true(claims[made["1001_1"]])
      assert.is_true(claims[made["1001_2"]])
      assert.are.equal(made["1001_1"], canvas.buttons["1001_1"])
    end)
  end)

  describe("sections of other buttons", function()
    local function vendorButton(key)
      local f = CreateFrame("Button")
      f:SetSize(style.ICON, style.ICON + 14)
      return { key = key, frame = f }
    end

    it("lays out the sections it is given, in their order, with their own counts", function()
      local a, b, c = vendorButton("v1"), vendorButton("v2"), vendorButton("v3")
      canvas:BindSections({
        { name = "Food", buttons = { a, b } },
        { name = "Armor", buttons = { c }, count = "9" },
      })
      draw()
      assert.are.same({ "Food", "Armor" }, { canvas.order[1].name, canvas.order[2].name })
      assert.are.equal("2", canvas.order[1].count:GetText())
      assert.are.equal("9", canvas.order[2].count:GetText())
      assert.are.equal(canvas.order[1].cells, a.frame:GetParent())
      assert.are.same({ canvas.order[1].cells, STEP, 0 }, { at(b.frame) })
      assert.are.same({ v1 = a, v2 = b, v3 = c }, canvas.buttons)
    end)

    -- The vendor's buttons are cards: an icon with its name and price beside it, in the theme's
    -- columns at the full width, and more of them in a wider small panel.
    it("steps across by its cards in the theme's columns, and down by its icons", function()
      canvas:SetCards(true)
      local width = style.VENDOR_CARD_WIDTH
      assert.are.same({ width, style.ICON }, { canvas:CellWidth(), canvas:CellHeight() })
      local list = {}
      for i = 1, 5 do list[i] = vendorButton("v" .. i) end
      canvas:BindSections({ { name = "Food", buttons = list } })
      draw()
      local columns = style.VENDOR_COLUMNS
      assert.are.same({ canvas.order[1].cells, width + style.GAP, 0 }, { at(list[2].frame) })
      local rowStep = style.ICON + style.GAP
      assert.are.same({ canvas.order[1].cells, 0, -rowStep }, { at(list[columns + 1].frame) })
      assert.are.equal(style.SECTION_HEADER + math.ceil(5 / columns) * rowStep - style.GAP, canvas.order[1].height)
      canvas:SetInstant(true)
      draw(3 * width + 2 * style.GAP)
      assert.are.same({ canvas.order[1].cells, 2 * (width + style.GAP), 0 }, { at(list[3].frame) }, "three in a wider panel")
      canvas:SetInstant(false)
      canvas:SetCards(false)
      assert.are.same({ style.ICON, style.ICON }, { canvas:CellWidth(), canvas:CellHeight() })
    end)

    -- Icon Scale sizes a card's icon too, and its name and price still need the theme's icon size (issue #1221). The scale
    -- is its bag's (its page's Size tab), read from where its panel says (SetIconSource) each time it lays out.
    it("steps down by its bag's scaled icon size, for a card never less than its text needs", function()
      local theme = style.Theme.Layout.Icon
      local scale = 150
      canvas:SetIconSource(function() return scale end)
      canvas:SetCards(true)
      assert.are.same({ style.VENDOR_CARD_WIDTH, style:IconAt(150) }, { canvas:CellWidth(), canvas:CellHeight() })
      assert.are.equal(style:IconAt(150), canvas:Icon())
      scale = 50
      assert.are.same({ style.VENDOR_CARD_WIDTH, theme }, { canvas:CellWidth(), canvas:CellHeight() })
      canvas:SetCards(false)
      assert.are.same({ style:IconAt(50), style:IconAt(50) }, { canvas:CellWidth(), canvas:CellHeight() })
      assert.are.equal(style:IconAt(50) + style.GAP, canvas:RowWidth(2) - canvas:RowWidth(1), "rows step by its icons")
      canvas:SetIconSource(nil)
      assert.are.same({ style.ICON, style.ICON }, { canvas:CellWidth(), canvas:CellHeight() }, "the theme's size without one")
    end)

    -- Each canvas its own bag's: one scaled leaves another as it was.
    it("sizes its buttons by its own bag's Icon Scale, not another's", function()
      local other = addon:GetModule("NextContent"):Create(UIParent)
      canvas:SetIconSource(function() return 150 end)
      other:SetIconSource(function() return 100 end)
      assert.are.equal(style:IconAt(150), canvas:CellWidth())
      assert.are.equal(style.ICON, other:CellWidth())
      canvas:SetIconSource(nil)
    end)

    -- BetterBags Next draws its item buttons on whole screen pixels (docs/next-pixel-perfect.md): each button
    -- it lays out is fitted (NextItemFit), its decoration with the item level text on its interaction
    -- button, or the parts a button names (a guild bank button); cards and plain frames are left alone.
    it("fits each item button it lays out, by its decoration or the parts it names", function()
      local fit = addon:GetModule("NextItemFit")
      local fitted = {}
      override(fit, "Fit", function(_, ctx, decoration, extras, fittedItem)
        table.insert(fitted, { ctx ~= nil, decoration, extras, fittedItem })
        return "placed"
      end)
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A"), item("0_2", "A") } }))
      local a, b = buttons["0_1"], buttons["0_2"]
      local decoration, ilvl = CreateFrame("Frame"), {}
      a.ilvlText = ilvl
      function a:GetDecoration() return decoration end
      local own, part = CreateFrame("Frame"), {}
      function b:PixelParts() return own, { part } end
      draw()
      assert.are.same({ { true, decoration, { ilvl }, a }, { true, own, { part }, b } }, fitted)
    end)

    -- Reported: two borders round each item with a quality border, with Masque, after a /reload. Masque
    -- skins an item button as it is announced and on every full draw (integrations/masque.lua), before the
    -- canvas lays it out; the fitter then pulled Masque's quality border in to fill the button, inside the
    -- skin's own frame (Caith's: 42 / 36 of the button, centered). Laid out, a button Masque skins keeps
    -- Masque's border where Masque put it.
    it("leaves the border Masque skinned where Masque put it as it lays a button out", function()
      override(masque, "IsSkinned", function(_, button) return button.masqued == true end)
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
      local a = buttons["0_1"]
      local decoration = CreateFrame("Button", nil, a.frame)
      decoration:SetAllPoints(a.frame)
      decoration.masqued = true
      decoration.IconBorder = decoration:CreateTexture(nil, "OVERLAY")
      decoration.IconBorder:SetSize(43, 43)
      decoration.IconBorder:SetPoint("CENTER", decoration, "CENTER", 0, 0)
      a.ilvlText = a.frame:CreateFontString(nil, "OVERLAY")
      function a:GetDecoration() return decoration end
      draw()
      local border = decoration.IconBorder
      assert.is_nil(border._allPoints, "not pulled in to fill the button")
      assert.are.same({ 1, { "CENTER", decoration, "CENTER", 0, 0 }, 43, 43 },
        { border:GetNumPoints(), { border:GetPoint(1) }, border:GetWidth(), border:GetHeight() })
    end)

    it("reuses a section of the same name and releases the rest", function()
      canvas:BindSections({ { name = "Food", buttons = { vendorButton("a") } }, { name = "Gone", buttons = {} } })
      draw()
      local food, gone = canvas.byName.Food, canvas.byName.Gone
      canvas:BindSections({ { name = "Food", buttons = { vendorButton("b") } } })
      draw()
      assert.are.equal(food, canvas.byName.Food)
      assert.is_false(food.isNew)
      assert.is_false(gone.frame:IsShown())
    end)
  end)

  -- A section can hold a frame of its caller's in place of buttons, across it under its header: the guild bank's Info
  -- view, each tab's text a section (guild-bank.md §5).
  describe("sections holding a block", function()
    -- block is a frame its height tall at any width, that remembers the widths it was laid out for.
    local function block(height)
      local b = { frame = CreateFrame("Frame"), laidOut = {} }
      function b:Height(width) return height + (width > 200 and 0 or 10) end
      function b:Layout(width)
        table.insert(self.laidOut, width)
        self.frame:SetSize(width, self:Height(width))
      end
      return b
    end

    it("lays the block out across the section under its header, the section as tall as both", function()
      local text = block(120)
      canvas:BindSections({ { name = "Gear", block = text, count = "" } })
      draw(300)
      local section = canvas.order[1]
      assert.are.equal(section.cells, text.frame:GetParent())
      assert.are.same({ "TOPLEFT", section.cells, "TOPLEFT", 0, 0 }, { text.frame:GetPoint(1) })
      assert.are.same({ 300 }, text.laidOut)
      assert.are.equal(style.SECTION_HEADER + 120, section.height)
      assert.are.equal("", section.count:GetText())
      assert.is_true(text.frame:IsShown())
    end)

    it("measures the block for the width it is laid out at", function()
      local text = block(120)
      canvas:BindSections({ { name = "Gear", block = text } })
      draw(180)
      assert.are.equal(style.SECTION_HEADER + 130, canvas.order[1].height)
    end)

    it("lays the next section out below it", function()
      canvas:BindSections({ { name = "Gear", block = block(120) }, { name = "Mats", block = block(40) } })
      canvas:SetInstant(true)
      draw(300)
      assert.are.same({ canvas.frame, 0, -(style.SECTION_HEADER + 120 + style.SECTION_SPACING) }, { at(canvas.order[2].frame) })
    end)

    it("hides a block whose section goes, or that a section of the same name no longer holds", function()
      local gear, other = block(120), block(60)
      canvas:BindSections({ { name = "Gear", block = gear }, { name = "Mats", block = other } })
      draw(300)
      canvas:BindSections({ { name = "Gear", buttons = {} } })
      draw(300)
      assert.is_false(gear.frame:IsShown(), "Gear holds no block now")
      assert.is_false(other.frame:IsShown(), "Mats is gone")
      assert.is_nil(canvas.order[1].block)
    end)

    -- Hidden and shown again, a text box the player types in could lose its focus (not seen in game): a tab's text
    -- arriving redraws Info, and must not hide the box of the tab the player is writing in.
    it("never hides a block its section is given again", function()
      local text = block(120)
      canvas:BindSections({ { name = "Gear", block = text } })
      draw(300)
      local hidden = 0
      local hide = text.frame.Hide
      text.frame.Hide = function(f) hidden = hidden + 1 hide(f) end
      canvas:BindSections({ { name = "Gear", block = text }, { name = "Mats", block = block(40) } })
      draw(300)
      assert.are.equal(0, hidden)
      assert.is_true(text.frame:IsShown())
      text.frame.Hide = hide
    end)

    -- A tab renamed while Info shows: its text's block goes to a section of the new name, the old one gone or kept.
    it("keeps a block shown that moves to a section of another name", function()
      local text, other = block(120), block(60)
      canvas:BindSections({ { name = "Gear", block = text }, { name = "Mats", block = other } })
      draw(300)
      canvas:BindSections({ { name = "Raid Gear", block = text }, { name = "Mats", block = other } })
      draw(300)
      assert.is_true(text.frame:IsShown(), "its old section went")
      assert.are.equal(canvas.byName["Raid Gear"].cells, text.frame:GetParent())
      canvas:BindSections({ { name = "Gear", buttons = {} }, { name = "Raid Gear", block = other }, { name = "Mats", block = text } })
      draw(300)
      assert.is_true(text.frame:IsShown(), "swapped between two sections drawn again")
      assert.is_true(other.frame:IsShown())
    end)

    it("hides a block when its section is bound with items again", function()
      local text = block(120)
      canvas:BindSections({ { name = "A", block = text } })
      draw(300)
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
      assert.is_false(text.frame:IsShown())
      assert.is_nil(canvas.order[1].block)
    end)

    it("takes no cells: the width it needs is its buttons'", function()
      canvas:BindSections({ { name = "Gear", block = block(120) } })
      draw(300)
      assert.are.equal(0, canvas:Widest())
    end)
  end)

  -- A section dragged by its header (next.md §7).
  describe("dragging a section", function()
    local function threeSections(opts)
      opts = opts or {}
      bind(data({
        recent = opts.recent and { item("0_9", "Recent Items") } or nil,
        categories = { { name = "A" }, { name = "B" }, { name = "C" } },
        items = { item("0_1", "A"), item("0_2", "B"), item("0_3", "C") },
        free = opts.free and { showAll = false, buttons = { { slotkey = "1_5", count = 3 } } } or nil,
      }))
      draw()
      return canvas.byName
    end

    local ONE = style.SECTION_HEADER + style.ICON + style.SECTION_SPACING

    local function y(section)
      local _, _, _, _, oy = section.frame:GetPoint(1)
      return -oy
    end

    it("keeps a gap where a section was picked up, the others staying put", function()
      local s = threeSections()
      canvas:BeginDrag(s.B)
      draw()
      assert.are.equal(0, y(s.A))
      assert.are.equal(2 * ONE, y(s.C))
      assert.is_nil(motion:GetMove(s.C.frame))
      assert.are.equal(ONE, canvas:GetDragSlotY())
    end)

    it("moves the gap where it is asked, the others sliding out of its way", function()
      local s = threeSections()
      canvas:BeginDrag(s.B)
      draw()
      canvas:SetDragIndex(1)
      draw()
      assert.are.equal(0, canvas:GetDragSlotY())
      assert.are.same({ 0, 0, 0, -ONE }, { motion:GetMove(s.A.frame) })
      assert.are.equal(2 * ONE, y(s.C))
    end)

    it("slides the others out of the gap's way faster than other moves, easing in and out", function()
      local s = threeSections()
      canvas:BeginDrag(s.B)
      draw()
      canvas:SetDragIndex(1)
      draw()
      motion:Step(style.Time.Interaction / 4)
      local moved = y(s.A)
      assert.is_true(moved > 0 and moved < ONE * 0.25, "starts slow: " .. moved)
      motion:Step(style.Time.Interaction * 3 / 4)
      assert.are.equal(ONE, y(s.A))
      assert.is_nil(motion:GetMove(s.A.frame))
    end)

    it("moves sections in the interaction time once nothing is dragged too", function()
      local s = threeSections()
      canvas:BeginDrag(s.B)
      canvas:SetDragIndex(3)
      canvas:EndDrag(true)
      draw()
      assert.is_not_nil(motion:GetMove(s.C.frame))
      motion:Step(style.Time.Interaction - 0.01)
      assert.is_not_nil(motion:GetMove(s.C.frame), "still moving")
      motion:Step(0.01)
      assert.is_nil(motion:GetMove(s.C.frame))
    end)

    it("keeps a gap after the last section", function()
      local s = threeSections()
      canvas:BeginDrag(s.A)
      canvas:SetDragIndex(3)
      draw()
      assert.are.equal(2 * ONE, canvas:GetDragSlotY())
    end)

    it("keeps the gap among the categories, after Recent Items and before Free Space", function()
      local s = threeSections({ recent = true, free = true })
      canvas:BeginDrag(s.B)
      canvas:SetDragIndex(1)
      assert.are.equal(2, canvas.drag.index)
      canvas:SetDragIndex(99)
      assert.are.equal(4, canvas.drag.index, "before Free Space")
    end)

    it("finds the insertion point under a height by the others' midpoints", function()
      local s = threeSections()
      canvas:BeginDrag(s.B)
      draw()
      assert.are.equal(1, canvas:DragIndexAt(5))
      assert.are.equal(2, canvas:DragIndexAt(ONE - 5))
      assert.are.equal(2, canvas:DragIndexAt(ONE + 5))
      assert.are.equal(3, canvas:DragIndexAt(ONE + ONE / 2 + 5))
      assert.are.equal(3, canvas:DragIndexAt(500))
      assert.are.equal(1, canvas:DragIndexAt(-50))
    end)

    it("puts a dropped section at its new place, and leaves it where it was otherwise", function()
      local s = threeSections()
      canvas:BeginDrag(s.B)
      canvas:SetDragIndex(3)
      canvas:EndDrag(true)
      assert.are.same({ "A", "C", "B" }, names())
      draw()
      motion:Step(1)
      assert.are.equal(2 * ONE, y(s.B))
      canvas:BeginDrag(s.A)
      canvas:SetDragIndex(3)
      canvas:EndDrag(false)
      assert.are.same({ "A", "C", "B" }, names())
      assert.is_nil(canvas.drag)
    end)

    it("keeps a leaving section's place when another is dropped", function()
      local s = threeSections()
      override(_G, "GetTime", function() return 100 end)
      canvas:MarkLeaving("A", 3)
      canvas:BeginDrag(s.C)
      canvas:SetDragIndex(1)
      canvas:EndDrag(true)
      local out = {}
      for _, section in ipairs(canvas.order) do table.insert(out, section.name) end
      assert.are.same({ "A", "C", "B" }, out)
    end)

    it("leaves out a leaving section until its time is up with its items still there", function()
      local s = threeSections()
      local now = 100
      override(_G, "GetTime", function() return now end)
      canvas:MarkLeaving("B", 3)
      draw()
      motion:Step(1)
      assert.is_false(s.B.frame:IsShown())
      assert.are.equal(ONE, y(s.C))
      now = 104
      draw()
      motion:Step(1)
      assert.is_true(s.B.frame:IsShown())
      assert.are.equal(2 * ONE, y(s.C))
    end)

    -- Reported: a section sold into the vendor that the merchant did not take all of stayed hidden in
    -- the backpack ("limbo"): nothing drew the bag again once its time was up.
    it("lays the column out again when a leaving section's time is up, showing it while its items are there", function()
      local s = threeSections()
      local now, timers = 100, {}
      override(_G, "GetTime", function() return now end)
      override(C_Timer, "After", function(delay, fn) table.insert(timers, { delay = delay, fn = fn }) end)
      canvas:MarkLeaving("B")
      local leavingTimer
      for _, t in ipairs(timers) do
        if t.delay == nextContent.LEAVING_SECONDS then leavingTimer = t end
      end
      assert.is_not_nil(leavingTimer)
      render:Flush()
      assert.is_false(s.B.frame:IsShown())
      now = 100 + nextContent.LEAVING_SECONDS
      leavingTimer.fn()
      assert.is_true(render:IsDirty(canvas))
      render:Flush()
      assert.is_true(s.B.frame:IsShown())
    end)

    it("does not lay the column out for a leaving section already forgotten", function()
      threeSections()
      local timers = {}
      override(C_Timer, "After", function(delay, fn) table.insert(timers, { delay = delay, fn = fn }) end)
      canvas:MarkLeaving("B", 3)
      render:Flush()
      bind(data({ categories = { { name = "A" }, { name = "C" } }, items = { item("0_1", "A"), item("0_3", "C") } }))
      render:Flush()
      for _, t in ipairs(timers) do
        if t.delay == 3 then t.fn() end
      end
      assert.is_false(render:IsDirty(canvas))
    end)

    it("keeps hiding a leaving section with nothing but gaps, and forgets it once it is gone", function()
      local now = 100
      override(_G, "GetTime", function() return now end)
      threeSections()
      canvas:MarkLeaving("B", 3)
      bind(data({ categories = { { name = "A" }, { name = "B" }, { name = "C" } },
        items = { item("0_1", "A"), gap("0_2", "B"), item("0_3", "C") } }))
      now = 104
      draw()
      assert.is_false(canvas.byName.B.frame:IsShown())
      bind(data({ categories = { { name = "A" }, { name = "C" } }, items = { item("0_1", "A"), item("0_3", "C") } }))
      assert.is_nil(canvas.leaving.B)
    end)

    it("tells the drag when the section it picked up leaves the data or is torn down", function()
      local s = threeSections()
      local lost = 0
      canvas:BeginDrag(s.B, function() lost = lost + 1 end)
      bind(data({ categories = { { name = "A" }, { name = "C" } }, items = { item("0_1", "A"), item("0_3", "C") } }))
      assert.are.equal(1, lost)
      assert.is_nil(canvas.drag)
      s = threeSections()
      canvas:BeginDrag(s.A, function() lost = lost + 1 end)
      canvas:Release()
      assert.are.equal(2, lost)
    end)

    it("does not fade in a section being dragged", function()
      local s = threeSections()
      canvas:BeginDrag(s.B)
      canvas:Cascade(true)
      assert.are.equal(1, s.B.frame:GetAlpha())
      assert.are.equal(0, s.A.frame:GetAlpha())
    end)
  end)

  -- A section waiting in another panel's dock (NextDock, next.md §7) is held out of its column; sent back,
  -- it flies to its place, which the column keeps for it, then takes it.
  describe("holding sections out", function()
    local ONE = style.SECTION_HEADER + style.ICON + style.SECTION_SPACING

    local function threeSections()
      bind(data({
        categories = { { name = "A" }, { name = "B" }, { name = "C" } },
        items = { item("0_1", "A"), item("0_2", "B"), item("0_3", "C") },
      }))
      draw()
      return canvas.byName
    end

    -- y returns where a section is in the column once its slide (Motion) has ended.
    local function y(section)
      motion:Step(1)
      local _, _, _, _, oy = section.frame:GetPoint(1)
      return -oy
    end

    it("takes a held section out of the column, the others closing up, its frame left alone", function()
      local s = threeSections()
      local dock = CreateFrame("Frame")
      canvas:HoldOut(s.B)
      s.B.frame:SetParent(dock)
      s.B.frame:ClearAllPoints()
      s.B.frame:SetPoint("TOPLEFT", dock, "TOPLEFT", 3, -4)
      draw()
      assert.are.equal(ONE, y(s.C), "C closes up")
      assert.are.same({ dock, 3, -4 }, { at(s.B.frame) })
      assert.is_true(canvas:IsAway(s.B))
      assert.are.same({ "A", "B", "C" }, names(), "still bound")
    end)

    it("keeps a returning section's room without placing it, then places it once it is back", function()
      local s = threeSections()
      canvas:HoldOut(s.B)
      draw()
      local dock = CreateFrame("Frame")
      s.B.frame:SetParent(dock)
      s.B.frame:ClearAllPoints()
      s.B.frame:SetPoint("TOPLEFT", dock, "TOPLEFT", 3, -4)
      canvas:Returning(s.B)
      draw()
      assert.are.equal(2 * ONE, y(s.C), "C makes room")
      assert.are.equal(ONE, s.B.y, "where it flies to")
      assert.are.same({ dock, 3, -4 }, { at(s.B.frame) }, "not placed while it flies")
      s.B.frame:SetParent(canvas.frame)
      canvas:Return(s.B)
      assert.are.same({ canvas.frame, 0, -ONE }, { at(s.B.frame) }, "at its place at once")
      assert.is_false(canvas:IsAway(s.B))
      draw()
      assert.is_nil(motion:GetMove(s.B.frame))
      assert.are.equal(ONE, y(s.B))
    end)

    -- Found by the pixel check in game (next-pixel-perfect.md §3): a section held in a drag is drawn shrunk, and one
    -- flying back from a dock at its card's scale, on other grids than the column's. The room either takes is its
    -- height in the column, on the column's grid: the sections below stay on whole pixels.
    for _, case in ipairs({ "held in a drag", "flying back from a dock" }) do
      it("gives a section " .. case .. " its room on the column's grid, drawn on another", function()
        local layout = dofile("spec/helpers/layout.lua")
        local undo = layout.UseScreen(3396, 1362, 0.65)
        parent:SetParent(UIParent)
        parent:SetScale(0.55)
        canvas:SetInstant(true)
        finally(function()
          canvas:SetInstant(false)
          parent:SetScale(1)
          parent:SetParent(nil)
          undo()
        end)
        local s = threeSections()
        local before = y(s.C)
        -- Drawn on another grid: on a frame at another scale, as the lift draws a held section shrunk and a dock
        -- card draws its section.
        local away = CreateFrame("Frame", nil, UIParent)
        away:SetScale(0.55 * 0.94)
        if case == "held in a drag" then
          canvas:BeginDrag(s.B)
        else
          canvas:HoldOut(s.B)
          draw()
          canvas:Returning(s.B)
        end
        s.B.frame:SetParent(away)
        s.B.frame:ClearAllPoints()
        s.B.frame:SetPoint("TOPLEFT", away, "TOPLEFT", 0, 0)
        draw()
        assert.is_true(math.abs(y(s.C) - before) < 1e-9, string.format("C at %.4f, %.4f before", y(s.C), before))
      end)
    end

    it("calls back when a held section leaves the data, before letting it go", function()
      local s = threeSections()
      local lost, shownWhenLost = 0, nil
      canvas:HoldOut(s.B, function()
        lost = lost + 1
        shownWhenLost = s.B.frame:IsShown()
      end)
      bind(data({ categories = { { name = "A" }, { name = "C" } }, items = { item("0_1", "A"), item("0_3", "C") } }))
      assert.are.equal(1, lost)
      assert.is_true(shownWhenLost)
      assert.is_false(canvas:IsAway(s.B))
    end)

    it("keeps held sections out of a drag's places, and in their place in the order when it commits", function()
      local s = threeSections()
      canvas:HoldOut(s.B)
      canvas:BeginDrag(s.C)
      assert.are.equal(2, canvas.drag.index, "after A only")
      canvas:SetDragIndex(1)
      canvas:EndDrag(true)
      assert.are.same({ "C", "B", "A" }, names(), "B keeps its place; C and A swap")
    end)

    it("never fades a held section in", function()
      local s = threeSections()
      canvas:HoldOut(s.B)
      s.B.frame:SetAlpha(1)
      canvas:Cascade(true)
      assert.is_false(tween:IsPlaying(s.B))
    end)
  end)

  -- The cards a panel's dock holds (NextDock) lead its column, above its sections.
  -- Asked: a layout option for N columns, sections sorted across rows or down columns, the window deciding
  -- each column's size. Hard rule: never disjoint rows: sections side by side share a title line.
  describe("section columns", function()
    local HEADER, SPACING = style.SECTION_HEADER, style.SECTION_SPACING

    before_each(function()
      canvas:SetInstant(true)
    end)

    -- sections binds categories of as many items as each says: { { "A", 8 }, { "B", 8 } }.
    local function sections(list, opts)
      opts = opts or {}
      local categories, items, n = {}, {}, 0
      for _, s in ipairs(list) do
        table.insert(categories, { name = s[1] })
        for _ = 1, s[2] do
          n = n + 1
          table.insert(items, item("0_" .. n, s[1]))
        end
      end
      bind(data({ categories = categories, items = items, recent = opts.recent, free = opts.free }))
    end

    local function columns(count, fill)
      canvas:SetColumnSource(function() return count, fill end)
    end

    local function place(name)
      local _, x, y = at(canvas.byName[name].frame)
      return { x, -y }
    end

    local function height(rows)
      return HEADER + rows * STEP - style.GAP
    end

    it("splits its width into whole cells, with the icon gap between the columns", function()
      columns(2, "across")
      sections({ { "A", 8 }, { "B", 8 } })
      local result = draw()
      assert.are.same({ 0, 0 }, place("A"))
      assert.are.same({ 4 * STEP, 0 }, place("B"))
      assert.are.equal(4 * STEP - style.GAP, canvas.byName.A.frame:GetWidth())
      assert.are.equal(4 * STEP - style.GAP, canvas.byName.B.frame:GetWidth())
      local _, x, y = at(buttons["0_13"].frame)
      assert.are.same({ 0, -STEP }, { x, y }, "B's fifth item starts its second row")
      assert.are.equal(height(2), result.Height)
    end)

    it("gives the cells left over to the first columns", function()
      columns(3, "across")
      sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
      draw()
      assert.are.same({ 0, 3 * STEP, 6 * STEP }, { place("A")[1], place("B")[1], place("C")[1] })
      assert.are.equal(3 * STEP - style.GAP, canvas.byName.B.frame:GetWidth())
      assert.are.equal(2 * STEP - style.GAP, canvas.byName.C.frame:GetWidth())
    end)

    it("fills side to side: across a row, then the next", function()
      columns(2, "across")
      sections({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 }, { "E", 1 } })
      draw()
      local row = height(1) + SPACING
      assert.are.same({ { 0, 0 }, { 200, 0 }, { 0, row }, { 200, row }, { 0, 2 * row } },
        { place("A"), place("B"), place("C"), place("D"), place("E") })
    end)

    it("fills top to bottom: down a column, then the next, its rows still lined up", function()
      columns(2, "down")
      sections({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 }, { "E", 1 } })
      draw()
      local row = height(1) + SPACING
      assert.are.same({ { 0, 0 }, { 0, row }, { 0, 2 * row }, { 200, 0 }, { 200, row } },
        { place("A"), place("B"), place("C"), place("D"), place("E") })
    end)

    it("makes a row as tall as its tallest section, in either fill", function()
      for _, fill in ipairs({ "across", "down" }) do
        columns(2, fill)
        sections({ { "A", 9 }, { "B", 1 }, { "C", 1 }, { "D", 1 } })
        draw()
        local second = fill == "across" and place("C") or place("B")
        assert.are.equal(height(3) + SPACING, second[2], fill)
      end
    end)

    -- The hard rule, whatever the bag holds: every section's title is on its row's line, and each row starts
    -- below the tallest section of the row above. Nothing ever stands between rows.
    it("never lets sections side by side sit on different lines, across random bags", function()
      for seed = 1, 40 do
        math.randomseed(seed)
        local count = math.random(2, 4)
        local fill = seed % 2 == 0 and "across" or "down"
        local list = {}
        for i = 1, math.random(1, 16) do list[i] = { "S" .. string.format("%02d", i), math.random(1, 30) } end
        columns(count, fill)
        sections(list)
        local result = draw()
        local rows = {}
        local byLine = {}
        for _, s in ipairs(canvas.order) do
          local x, y = unpack(place(s.name))
          assert.are.equal(s.y, y)
          assert.are.equal(s.x, x)
          if not byLine[y] then
            byLine[y] = {}
            table.insert(rows, y)
          end
          assert.is_nil(byLine[y][x], "two sections in one cell, seed " .. seed)
          byLine[y][x] = s
        end
        table.sort(rows)
        local expect = 0
        for _, y in ipairs(rows) do
          assert.are.equal(expect, y, "a row starts below the tallest of the row above, seed " .. seed)
          local tallest = 0
          for _, s in pairs(byLine[y]) do tallest = math.max(tallest, s.height) end
          expect = y + tallest + SPACING
        end
        assert.are.equal(expect - SPACING, result.Height, "seed " .. seed)
        local sorted = { unpack(canvas.order) }
        table.sort(sorted, function(a, b)
          if fill == "across" then
            return a.y < b.y or (a.y == b.y and a.x < b.x)
          end
          return a.x < b.x or (a.x == b.x and a.y < b.y)
        end)
        for i, s in ipairs(sorted) do
          assert.are.equal(canvas.order[i].name, s.name, "reading order, seed " .. seed)
        end
      end
    end)

    -- As in one column: held in a drag or flying back from a dock it is drawn on another grid, and its room is its height
    -- on the column's, so the rows below stay on whole pixels.
    for _, case in ipairs({ "held in a drag", "flying back from a dock" }) do
      it("gives a section " .. case .. " its height in its row on the column's grid, drawn on another", function()
        local layout = dofile("spec/helpers/layout.lua")
        local undo = layout.UseScreen(3396, 1362, 0.65)
        parent:SetParent(UIParent)
        parent:SetScale(0.55)
        finally(function()
          parent:SetScale(1)
          parent:SetParent(nil)
          undo()
        end)
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 9 }, { "C", 1 } })
        draw()
        local before = place("C")[2]
        local B = canvas.byName.B
        local away = CreateFrame("Frame", nil, UIParent)
        away:SetScale(0.55 * 0.94)
        if case == "held in a drag" then
          canvas:BeginDrag(B)
        else
          canvas:HoldOut(B)
          draw()
          canvas:Returning(B)
        end
        B.frame:SetParent(away)
        B.frame:ClearAllPoints()
        B.frame:SetPoint("TOPLEFT", away, "TOPLEFT", 0, 0)
        draw()
        assert.is_true(math.abs(place("C")[2] - before) < 1e-9, string.format("C at %.4f, %.4f before", place("C")[2], before))
      end)
    end

    it("keeps Recent Items above and Free Space below the columns, at the full width", function()
      columns(2, "across")
      sections({ { "A", 1 }, { "B", 1 } }, {
        recent = { item("0_9", "Recent Items") },
        free = { showAll = false, buttons = { { slotkey = "1_5", count = 3 } } },
      })
      draw()
      local row = height(1) + SPACING
      local free = canvas.order[#canvas.order]
      assert.are.equal("free", free.kind)
      assert.are.same({ 0, 0 }, place(canvas.order[1].name))
      assert.are.equal(style.GRID_WIDTH, canvas.order[1].frame:GetWidth())
      assert.are.same({ { 0, row }, { 200, row } }, { place("A"), place("B") })
      assert.are.same({ 0, 2 * row }, place(free.name))
      assert.are.equal(style.GRID_WIDTH, free.frame:GetWidth())
    end)

    it("shows fewer columns when the window cannot give each two cells", function()
      columns(4, "across")
      sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
      draw(canvas:RowWidth(5))
      assert.are.same({ 0, 3 * STEP }, { place("A")[1], place("B")[1] }, "two columns fit five cells")
      assert.are.equal(0, place("C")[1])
      draw(canvas:RowWidth(3))
      assert.are.same({ 0, 0, 0 }, { place("A")[1], place("B")[1], place("C")[1] }, "one column")
      assert.is_nil(canvas.grid)
    end)

    it("decides its columns on the width to lay out for, not the width it is drawn in", function()
      columns(2, "across")
      sections({ { "A", 5 }, { "B", 1 } })
      render:NewRenderChain(canvas, { ctx = context:New("spec") },
        { Width = canvas:RowWidth(8) - 1, LayoutWidth = canvas:RowWidth(8) })
      assert.are.equal(4 * STEP, place("B")[1])
    end)

    it("stays one column without a source, and at one column", function()
      sections({ { "A", 9 }, { "B", 1 } })
      draw()
      assert.are.equal(0, place("B")[1])
      assert.are.equal(style.GRID_WIDTH, canvas.byName.B.frame:GetWidth())
      assert.is_nil(canvas.grid)
      columns(1, "down")
      draw()
      assert.are.equal(0, place("B")[1])
      assert.is_nil(canvas.grid)
    end)

    it("goes back to the full width when the columns go", function()
      columns(2, "across")
      sections({ { "A", 8 }, { "B", 8 } })
      draw()
      assert.is_not_nil(canvas.grid)
      columns(1, "across")
      local result = draw()
      assert.are.equal(style.GRID_WIDTH, canvas.byName.B.frame:GetWidth())
      assert.are.equal(0, canvas.byName.B.x)
      assert.are.equal(2 * height(1) + SPACING, result.Height)
      local _, x = at(buttons["0_16"].frame)
      assert.are.equal(7 * STEP, x)
    end)

    describe("titles", function()
      local LONG = string.rep("x", 40)

      it("cuts a title too long for its column short, keeping its count in the column", function()
        columns(2, "across")
        sections({ { LONG, 1 }, { "B", 1 } })
        draw()
        local s = canvas.byName[LONG]
        local room = s.frame:GetWidth() - style.Theme.Sections.Title.X - style.Theme.Sections.CountGap
          - s.count:GetStringWidth()
        assert.are.equal(room, s.title:GetWidth())
        assert.is_false(s.title:CanWordWrap())
        local _, cx = at(s.count)
        assert.is_true(cx + s.count:GetStringWidth() <= s.frame:GetWidth() + 0.5)
      end)

      it("gives a title back its whole length when there is room again", function()
        columns(2, "across")
        sections({ { LONG, 1 }, { "B", 1 } })
        draw()
        local s = canvas.byName[LONG]
        columns(1, "across")
        local widths, texts = {}, {}
        local setWidth, setText = s.title.SetWidth, s.title.SetText
        s.title.SetWidth = function(self, w) table.insert(widths, w) return setWidth(self, w) end
        s.title.SetText = function(self, t) table.insert(texts, t) return setText(self, t) end
        draw()
        assert.are.same({ 0 }, widths)
        assert.are.same({ LONG }, texts)
        assert.is_nil(s.titleCut)
      end)

      it("leaves a title that fits alone", function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 } })
        spy.on(canvas.byName.A.title, "SetWidth")
        draw()
        assert.spy(canvas.byName.A.title.SetWidth).was_not.called()
      end)

      it("draws no line after a title that leaves it no room, and draws it again when there is", function()
        columns(2, "across")
        sections({ { LONG, 1 }, { "B", 1 } })
        draw()
        assert.is_false(canvas.byName[LONG].line:IsShown())
        assert.is_true(canvas.byName.B.line:IsShown())
        columns(1, "across")
        draw()
        assert.is_true(canvas.byName[LONG].line:IsShown())
      end)

      it("draws no line in a window too narrow for one, at one column too", function()
        sections({ { LONG, 1 } })
        draw(canvas:RowWidth(4))
        assert.is_false(canvas.byName[LONG].line:IsShown())
      end)

      it("leaves a theme's missing line missing", function()
        override(style.Theme.Sections, "Line", false)
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 } })
        canvas:ApplyStyle(context:New("spec"))
        draw()
        assert.is_false(canvas.byName.A.line:IsShown())
      end)
    end)

    -- Asked: wide rows consume multiple columns, as a toggle. A section past three rows in its column takes as many as
    -- keep it within three, and order is never given up to do it.
    describe("wide sections", function()
      local function spanning(count, fill, limit)
        canvas:SetColumnSource(function() return count, fill, true, limit or 4 end)
      end

      local function widthOf(name)
        return canvas.byName[name].frame:GetWidth()
      end

      it("takes the columns it needs: both of two", function()
        spanning(2, "across")
        sections({ { "A", 16 }, { "B", 1 }, { "C", 1 } })
        draw()
        assert.are.equal(style.GRID_WIDTH, widthOf("A"))
        assert.are.same({ 0, height(2) + SPACING }, place("B"))
        assert.are.same({ 4 * STEP, height(2) + SPACING }, place("C"))
      end)

      it("takes only the columns it needs: two of three, the third beside it", function()
        spanning(3, "across")
        sections({ { "A", 16 }, { "B", 1 } })
        draw()
        assert.are.equal(6 * STEP - style.GAP, widthOf("A"))
        assert.are.same({ 6 * STEP, 0 }, place("B"))
        assert.are.equal(2 * STEP - style.GAP, widthOf("B"))
      end)

      it("starts a new row rather than give up the order, leaving the rest of the row empty", function()
        spanning(2, "across")
        sections({ { "A", 1 }, { "B", 16 }, { "C", 1 } })
        draw()
        assert.are.same({ 0, 0 }, place("A"))
        assert.are.same({ 0, height(1) + SPACING }, place("B"))
        assert.are.equal(style.GRID_WIDTH, widthOf("B"))
        assert.are.same({ 0, height(1) + SPACING + height(2) + SPACING }, place("C"))
      end)

      it("takes what is left of a row when that is enough", function()
        spanning(4, "across")
        sections({ { "A", 1 }, { "B", 12 } })
        draw(canvas:RowWidth(16))
        assert.are.same({ 4 * STEP, 0 }, place("B"))
        assert.are.equal(4 * STEP - style.GAP, widthOf("B"), "exactly three rows in its column is not wide")
      end)

      it("is wide just past three rows in its column", function()
        spanning(2, "across")
        sections({ { "A", 12 }, { "B", 13 } })
        draw()
        assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
        assert.are.equal(style.GRID_WIDTH, widthOf("B"))
      end)

      it("takes every column when even they run past three rows", function()
        spanning(2, "across")
        sections({ { "A", 197 } })
        local result = draw()
        assert.are.equal(style.GRID_WIDTH, widthOf("A"))
        assert.are.equal(height(25), result.Height)
      end)

      -- Asked, of a limit of 2: "you can see tradeskill not expand out into columns" (6 items, 2 rows in a column of 4).
      it("counts as wide once it would reach the bag's limit of rows", function()
        spanning(2, "across", 2)
        sections({ { "Tradeskill", 6 }, { "Back", 1 }, { "Quest", 4 } })
        draw()
        assert.are.equal(style.GRID_WIDTH, widthOf("Tradeskill"), "two rows in its column")
        assert.are.equal(4 * STEP - style.GAP, widthOf("Back"), "one row")
        assert.are.equal(4 * STEP - style.GAP, widthOf("Quest"), "one row, its column full")
      end)

      it("takes only the columns that keep it under the limit", function()
        spanning(3, "across", 2)
        sections({ { "A", 6 }, { "B", 1 } })
        draw()
        assert.are.equal(6 * STEP - style.GAP, widthOf("A"))
        assert.are.same({ 6 * STEP, 0 }, place("B"))
      end)

      it("lets a higher limit keep more in its column", function()
        spanning(2, "across", 3)
        sections({ { "A", 8 }, { "B", 9 } })
        draw()
        assert.are.equal(4 * STEP - style.GAP, widthOf("A"), "two rows, under three")
        assert.are.equal(style.GRID_WIDTH, widthOf("B"), "three rows")
      end)

      it("decides again when the limit changes while it shows", function()
        spanning(2, "across", 3)
        sections({ { "A", 8 }, { "B", 1 } })
        draw()
        assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
        spanning(2, "across", 2)
        draw()
        assert.are.equal(style.GRID_WIDTH, widthOf("A"))
      end)

      it("stays in its column with the toggle off", function()
        canvas:SetColumnSource(function() return 2, "across", false end)
        sections({ { "A", 16 }, { "B", 1 } })
        draw()
        assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
        assert.are.same({ 4 * STEP, 0 }, place("B"))
      end)

      it("takes a row of its own filling top to bottom, the others filling down between", function()
        spanning(2, "down")
        sections({ { "A", 1 }, { "B", 1 }, { "C", 16 }, { "D", 1 }, { "E", 1 }, { "F", 1 } })
        draw()
        local row = height(1) + SPACING
        assert.are.same({ { 0, 0 }, { 4 * STEP, 0 } }, { place("A"), place("B") })
        assert.are.same({ 0, row }, place("C"))
        assert.are.equal(style.GRID_WIDTH, widthOf("C"))
        local below = row + height(2) + SPACING
        assert.are.same({ { 0, below }, { 0, below + row }, { 4 * STEP, below } }, { place("D"), place("E"), place("F") })
      end)

      -- Asked: "content changes and isn't always stable, so rows above or below it might get gapped out". What a section
      -- takes is decided once, and held until the layout starts afresh, as gaps are.
      describe("while its contents change", function()
        it("stays in its column as it grows past three rows, only growing taller", function()
          spanning(2, "across")
          sections({ { "A", 12 }, { "B", 1 }, { "C", 1 } })
          draw()
          sections({ { "A", 20 }, { "B", 1 }, { "C", 1 } })
          draw()
          assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
          assert.are.same({ 4 * STEP, 0 }, place("B"), "nothing moves sideways")
          assert.are.same({ 0, height(5) + SPACING }, place("C"), "what is below moves down for it")
        end)

        it("stays wide as it shrinks, leaving nothing to fill", function()
          spanning(2, "across")
          sections({ { "B", 1 }, { "C", 1 }, { "D", 20 }, { "E", 1 } })
          draw()
          local before = place("E")
          sections({ { "B", 1 }, { "C", 1 }, { "D", 13 }, { "E", 1 } })
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("D"))
          assert.are.equal(before[1], place("E")[1])
          sections({ { "B", 1 }, { "C", 1 }, { "D", 2 }, { "E", 1 } })
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("D"), "even down to two")
        end)

        it("gives a section new while it shows its own width, and holds it", function()
          spanning(2, "across")
          sections({ { "A", 1 } })
          draw()
          sections({ { "A", 1 }, { "B", 20 } })
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("B"))
          sections({ { "A", 1 }, { "B", 2 } })
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("B"))
        end)

        -- Reported by the second adversarial review: holding what a section needs on opening, with nothing laid out, held a
        -- width the bag did not show, and the next read moved everything. A bag opening lays out, so the two agree.
        it("lays out as it shows in columns: a section that grew while it was open takes its width then", function()
          spanning(2, "across", 2)
          sections({ { "A", 4 }, { "B", 1 } })
          draw()
          local narrow = widthOf("A")
          sections({ { "A", 5 }, { "B", 1 } })
          draw()
          assert.are.equal(narrow, widthOf("A"), "held while it shows")
          canvas.frame:GetScript("OnHide")(canvas.frame)
          assert.are.same({}, canvas.heldCells)
          canvas.frame:GetScript("OnShow")(canvas.frame)
          assert.is_true(render:IsDirty(canvas))
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"))
          sections({ { "A", 2 }, { "B", 1 } })
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"), "and holds it again")
        end)

        it("lays nothing out as it shows in one column", function()
          sections({ { "A", 4 } })
          draw()
          canvas.frame:GetScript("OnShow")(canvas.frame)
          assert.is_false(render:IsDirty(canvas))
        end)

        it("lets go of what it holds when told to, and lays out only in columns", function()
          spanning(2, "across")
          sections({ { "A", 12 }, { "B", 1 } })
          draw()
          sections({ { "A", 20 }, { "B", 1 } })
          draw()
          assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
          canvas:ReleaseWidths()
          assert.is_true(render:IsDirty(canvas))
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"))
        end)

        -- Found by the third adversarial review: released with what it held, a section coming back took a width it no longer needed.
        it("decides again for a section that left its bag's data and came back", function()
          spanning(2, "across", 2)
          sections({ { "A", 20 }, { "B", 1 }, { "C", 1 } })
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"))
          sections({ { "B", 1 }, { "C", 1 } })
          draw()
          sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
          draw()
          assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
        end)

        it("decides again once its bag closes", function()
          spanning(2, "across")
          sections({ { "A", 12 }, { "B", 1 } })
          draw()
          sections({ { "A", 20 }, { "B", 1 } })
          canvas:Settle()
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"))
        end)

        it("holds nothing while it does not show: what it holds on opening decides", function()
          spanning(2, "across")
          sections({ { "A", 12 }, { "B", 1 } })
          parent:Hide()
          draw()
          sections({ { "A", 20 }, { "B", 1 } })
          parent:Show()
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"))
        end)

        it("decides again when the bag's layout starts afresh (a sort)", function()
          spanning(2, "across")
          local function info(n, resets)
            local items = { item("0_90", "B") }
            for i = 1, n do table.insert(items, item("0_" .. i, "A")) end
            local slotInfo = data({ categories = { { name = "A" }, { name = "B" } }, items = items })
            slotInfo.layoutResets = resets
            return slotInfo
          end
          bind(info(12, 1))
          draw()
          bind(info(20, 1))
          draw()
          assert.are.equal(4 * STEP - style.GAP, widthOf("A"), "a read that keeps the layout keeps it")
          bind(info(20, 2))
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"))
        end)

        it("decides again on another tab", function()
          spanning(2, "across")
          local items = {}
          for i = 1, 20 do items[i] = item("0_" .. i, "A") end
          local slotInfo = data({ categories = { { name = "A" } }, items = { item("0_90", "A") } })
          slotInfo.tabs[2] = { categories = { { name = "A" } }, items = items }
          bind(slotInfo, 1)
          draw()
          assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
          bind(slotInfo, 2)
          draw()
          assert.are.equal(style.GRID_WIDTH, widthOf("A"))
        end)

        it("fills top to bottom by what it holds too", function()
          spanning(2, "down")
          sections({ { "A", 12 }, { "B", 1 } })
          draw()
          sections({ { "A", 20 }, { "B", 1 } })
          draw()
          assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
          assert.are.same({ 4 * STEP, 0 }, place("B"))
        end)
      end)

      -- Found by the adversarial review: filling down it asked only of the first column, so a section landing in a narrower
      -- one reached the limit. Asked of the narrowest instead, a split of 5 and 4 gave up all that columns gain.
      describe("filling down, by the column each section lands in", function()
        it("makes a section wide that reaches the limit in the narrower column", function()
          spanning(2, "down", 2)
          sections({ { "A", 1 }, { "B", 5 } })
          draw(canvas:RowWidth(9))
          assert.are.same({ 5, 4 }, canvas.grid.split)
          assert.are.equal(canvas:RowWidth(9), widthOf("B"), "it takes a row of its own")
          assert.are.equal(0, place("B")[1])
        end)

        it("leaves a section where it is that fits the wider column it lands in", function()
          spanning(2, "down", 2)
          sections({ { "A", 5 }, { "B", 1 } })
          draw(canvas:RowWidth(9))
          assert.are.equal(canvas:RowWidth(5), widthOf("A"))
          assert.is_true(place("B")[1] > 0, "B beside it")
        end)

        it("lands the sections either side of a wide one again, each run filling its own columns", function()
          spanning(2, "down", 2)
          sections({ { "A", 5 }, { "B", 4 }, { "C", 5 }, { "D", 4 } })
          draw(canvas:RowWidth(9))
          assert.are.equal(canvas:RowWidth(9), widthOf("C"), "C lands in the narrower column")
          assert.are.equal(0, place("A")[1])
          assert.is_true(place("B")[1] > 0, "A and B fill their own columns above it")
          assert.are.equal(place("A")[2], place("B")[2])
          assert.is_true(place("C")[2] > place("A")[2])
          assert.is_true(place("D")[2] > place("C")[2], "D below it")
        end)
      end)

      -- Whatever the bag holds, the hard rule holds: rows line up, nothing overlaps, and no section passes another.
      it("keeps every row on one line and the order, across random bags", function()
        for seed = 1, 40 do
          math.randomseed(seed)
          local count = math.random(2, 4)
          local fill = seed % 2 == 0 and "across" or "down"
          local list = {}
          for i = 1, math.random(1, 16) do
            list[i] = { "S" .. string.format("%02d", i), math.random() < 0.3 and math.random(13, 60) or math.random(1, 8) }
          end
          spanning(count, fill)
          sections(list)
          canvas:Settle()
          local result = draw()
          local lines, rows = {}, {}
          for _, s in ipairs(canvas.order) do
            if not lines[s.y] then
              lines[s.y] = {}
              table.insert(rows, s.y)
            end
            table.insert(lines[s.y], s)
          end
          table.sort(rows)
          local expect = 0
          for _, y in ipairs(rows) do
            assert.are.equal(expect, y, "seed " .. seed)
            table.sort(lines[y], function(a, b) return a.x < b.x end)
            local tallest, right = 0, 0
            for _, s in ipairs(lines[y]) do
              assert.is_true(s.x >= right, "no overlap, seed " .. seed)
              right = s.x + s.frame:GetWidth()
              assert.is_true(right <= style.GRID_WIDTH + 0.5, "inside the width, seed " .. seed)
              tallest = math.max(tallest, s.height)
            end
            expect = y + tallest + SPACING
          end
          assert.are.equal(expect - SPACING, result.Height, "seed " .. seed)
          if fill == "across" then
            local read = {}
            for _, y in ipairs(rows) do
              for _, s in ipairs(lines[y]) do table.insert(read, s.name) end
            end
            assert.are.same(names(), read, "reading order, seed " .. seed)
          end
        end
      end)
    end)

    -- Asked: "implement drag to reorder for columns ... we're not storing column positions, just list positions here, so
    -- what we save is still just an ordered list." The room goes to the place in the list whose slot is under the cursor.
    -- Asked: "a 'compact' mode to columns, as a single toggle", that "aggressively pulls categories together and ignores
    -- the concepts of columns", a section's start set by the icons and text before it, "always ... the nearest item grid
    -- position -- no disjoint item button placement". Test names and sizes are the mock's: 6 pixels a character.
    describe("compact", function()
      local GAP, CELLS = style.GAP, 8

      local function compact(opts)
        opts = opts or {}
        canvas:SetColumnSource(function()
          return opts.columns or 2, opts.fill or "across", opts.span ~= false, opts.rows or 2, true, opts.gap == true
        end)
      end

      local function width(name)
        return canvas.byName[name].frame:GetWidth()
      end

      local function cellsWide(n)
        return n * STEP - GAP
      end

      -- Asked, of a bag of Consumable 16 with wide sections off, Miscellaneous and Quest below it beside nothing: "in this one
      -- very, very narrow case, i'm okay violating our no disjoint rows constraint ... generally, try to compute what the most
      -- compact layout is possible, but making sure section names are always visible."
      describe("packing", function()
        local REPORTED = { { "Consumable", 16 }, { "Back", 1 }, { "Item Enhancement", 1 }, { "Miscellaneous", 1 }, { "Quest", 1 } }

        it("tucks sections into the room beside a taller one: the reported bag", function()
          compact({ span = false })
          sections(REPORTED)
          local result = draw()
          assert.are.same({ 0, 0 }, place("Consumable"))
          assert.are.equal(cellsWide(4), width("Consumable"))
          assert.are.same({ 4 * STEP, 0 }, place("Back"))
          assert.are.same({ 5 * STEP, 0 }, place("Item Enhancement"))
          assert.are.same({ 4 * STEP, height(1) + SPACING }, place("Miscellaneous"))
          assert.are.same({ 6 * STEP, height(1) + SPACING }, place("Quest"))
          assert.are.equal(height(4), result.Height, "no taller than the tall one")
        end)

        -- Asked: "why when we have compact sections, do we have a wider gap on the Y axis between sections? feels... like that
        -- defeats the purpose". A first version kept icons on a grid of rows too, each title taking a whole row of it.
        it("stands a section under another no further apart than sections ever are", function()
          compact({ span = false })
          sections({ { "A", 1 }, { string.rep("x", 60), 1 } })
          draw()
          assert.are.same({ 0, height(1) + SPACING }, place(string.rep("x", 60)))
        end)

        it("stands each section's icons in the columns of one grid, wherever it stands down the bag", function()
          compact({ span = false })
          sections(REPORTED)
          draw()
          for _, s in ipairs(REPORTED) do
            local where = place(s[1])
            for _, entry in ipairs(canvas.byName[s[1]].entries) do
              local _, ix = at(entry.item.frame)
              assert.are.equal(0, (where[1] + ix) % STEP, s[1])
            end
          end
        end)

        it("keeps every name whole", function()
          compact({ span = false })
          sections(REPORTED)
          draw()
          for _, s in ipairs(REPORTED) do
            assert.is_nil(canvas.byName[s[1]].titleCut, s[1])
          end
        end)

        it("fills a hole an earlier section left, even ahead of a section before it in the list", function()
          compact({ span = false })
          local long = string.rep("x", 60)
          sections({ { "A", 16 }, { long, 1 }, { "C", 1 } })
          draw()
          assert.are.same({ 0, height(4) + SPACING }, place(long), "too wide for the room beside A")
          assert.are.same({ 4 * STEP, 0 }, place("C"), "in the room beside A")
        end)

        it("takes a narrower shape when that ends higher, wide sections off", function()
          compact({ span = false })
          local long = string.rep("x", 40)
          sections({ { long, 1 }, { "B", 6 } })
          draw()
          assert.are.equal(cellsWide(6), width(long))
          assert.are.equal(cellsWide(2), width("B"), "two cells beside it, in three rows")
          assert.are.same({ 6 * STEP, 0 }, place("B"))
        end)

        it("keeps its usual shape when a narrower one ends no higher", function()
          compact({ span = false })
          sections({ { "A", 4 }, { "B", 4 } })
          draw()
          assert.are.equal(cellsWide(4), width("A"))
          assert.are.equal(cellsWide(4), width("B"))
          assert.are.same({ 4 * STEP, 0 }, place("B"))
        end)

        it("keeps its usual shape when a narrower one starts higher but ends lower", function()
          compact({ span = false })
          local long = string.rep("x", 40)
          sections({ { long, 1 }, { "B", 12 } })
          draw()
          assert.are.equal(cellsWide(4), width("B"), "two cells beside it would take six rows")
          assert.are.same({ 0, height(1) + SPACING }, place("B"))
        end)

        it("never narrows a section past its name", function()
          compact({ span = false })
          local long = string.rep("x", 40)
          sections({ { long, 1 }, { "Item Enhancement", 6 } })
          draw()
          assert.are.same({ 0, height(1) + SPACING }, place("Item Enhancement"), "its name takes three cells, the room beside is two")
          assert.is_nil(canvas.byName["Item Enhancement"].titleCut)
        end)

        it("keeps a section under its bag's Wide Column Limit rather than narrow it to fit a hole", function()
          compact()
          local long = string.rep("x", 40)
          sections({ { long, 1 }, { "B", 6 } })
          draw()
          assert.are.equal(cellsWide(6), width("B"))
          assert.are.same({ 0, height(1) + SPACING }, place("B"))
        end)

        -- Reported on WoW: Forever, from a backpack dump: Cooking stacked under Other past the bottom of Quest beside it, and
        -- Leatherworking under Cooking partway down Consumable. Asked: "sections should never be off grid", a section either on a
        -- row's line, or stacked beside a taller one and ending within its height.
        it("stands every section on a row's line unless it stacks within a taller one: the reported Forever bag", function()
          compact()
          sections({ { "Quest", 12 }, { "Consumable", 10 }, { "Keep", 8 }, { "Junk", 7 }, { "Mining", 5 }, { "Other", 2 },
            { "Cooking", 1 }, { "Leatherworking", 1 }, { "Miscellaneous", 1 }, { "Reagent", 1 }, { "Send For Disenchant", 1 } })
          local result = draw(canvas:RowWidth(9))
          local second = height(2) + SPACING
          local third = second + height(2) + SPACING
          local fourth = third + height(1) + SPACING
          local fifth = fourth + height(1) + SPACING
          local sixth = fifth + height(1) + SPACING
          assert.are.same({ 0, 0 }, place("Quest"))
          assert.are.same({ 6 * STEP, 0 }, place("Other"))
          assert.are.same({ 0, second }, place("Consumable"))
          assert.are.same({ 5 * STEP, second }, place("Cooking"), "under Other it ends past Quest")
          assert.are.same({ 7 * STEP, second }, place("Miscellaneous"))
          assert.are.same({ 0, third }, place("Keep"))
          assert.are.same({ 0, fourth }, place("Junk"))
          assert.are.same({ 7 * STEP, fourth }, place("Reagent"))
          assert.are.same({ 0, fifth }, place("Mining"))
          assert.are.same({ 5 * STEP, fifth }, place("Leatherworking"))
          assert.are.same({ 0, sixth }, place("Send For Disenchant"))
          assert.are.equal(sixth + height(1), result.Height)
        end)

        it("stands no section partway down another past that one's bottom", function()
          compact({ span = false })
          sections({ { "A", 16 }, { "B", 1 }, { "C", 6 }, { "D", 1 } })
          draw()
          assert.are.same({ 4 * STEP, 0 }, place("B"))
          assert.are.same({ 5 * STEP, 0 }, place("C"))
          assert.are.equal(cellsWide(3), width("C"))
          assert.are.same({ 5 * STEP, height(2) + SPACING }, place("D"), "under B it starts partway down C and ends past it")
        end)

        it("merges the rows under a section on a row's line taller than its row, stacking the sections on their lines", function()
          compact({ span = false })
          local long = string.rep("b", 30)
          sections({ { "A", 4 }, { long, 6 }, { "C", 8 } })
          draw()
          assert.are.same({ 0, height(1) + SPACING }, place(long), "under A, too wide beside it")
          assert.are.same({ 5 * STEP, 0 }, place("C"), "on the first row's line, ending past the row under A")
          assert.are.equal(cellsWide(2), width("C"))
          assert.are.same({ start = 0, cells = 5, row = 1, line = false, top = height(1) + SPACING }, canvas.heldPlaces[long],
            "now stacked under A, in the first row")
          assert.are.same({ start = 5, cells = 2, row = 1, line = true, top = 0 }, canvas.heldPlaces.C)
          draw()
          assert.are.same({ 0, height(1) + SPACING }, place(long), "the same when drawn again")
          assert.are.same({ 5 * STEP, 0 }, place("C"))
        end)

        it("merges no rows that would leave a section on a merged row's line under nothing in its cells", function()
          compact({ span = false })
          local B = "B" .. string.rep("n", 26)
          sections({ { "Annnn", 12 }, { B, 3 }, { "Cnnnnnnnnnn", 15 }, { "D", 12 }, { "E", 7 } })
          draw(canvas:RowWidth(10))
          local second = height(3) + SPACING
          assert.are.same({ 4 * STEP, 0 }, place(B))
          assert.are.same({ 0, second }, place("Cnnnnnnnnnn"), "under Annnn")
          assert.are.same({ 5 * STEP, second }, place("D"), "under nothing in its cells: B ends a row higher")
          assert.are.same({ 0, second + height(3) + SPACING }, place("E"), "on the first row's line it would merge D's row")
        end)

        it("starts the next row a spacing under the tallest of a row, never under what stacks in it", function()
          compact({ span = false })
          local long = string.rep("c", 24)
          sections({ { "A", 12 }, { "B", 1 }, { "Item Enhancement", 1 }, { long, 1 }, { "D", 1 } })
          draw()
          assert.are.same({ 4 * STEP, height(1) + SPACING }, place(long), "stacked under B and Item Enhancement, within A")
          assert.are.same({ 0, height(3) + SPACING }, place("D"), "under the long one it would start past A's bottom")
        end)

        describe("held while it shows", function()
          it("moves a section down when the one above it grows, never across", function()
            compact({ span = false })
            sections(REPORTED)
            draw()
            local grown = { { "Consumable", 16 }, { "Back", 2 }, { "Item Enhancement", 1 }, { "Miscellaneous", 1 }, { "Quest", 1 } }
            sections(grown)
            draw()
            assert.are.equal(cellsWide(1), width("Back"))
            assert.are.same({ 4 * STEP, height(2) + SPACING }, place("Miscellaneous"), "a fresh layout would move it across, beside Back")
            assert.are.same({ 6 * STEP, height(1) + SPACING }, place("Quest"))
          end)

          it("lays out afresh when told to", function()
            compact({ span = false })
            sections(REPORTED)
            draw()
            sections({ { "Consumable", 16 }, { "Back", 2 }, { "Item Enhancement", 1 }, { "Miscellaneous", 1 }, { "Quest", 1 } })
            draw()
            canvas:ReleaseWidths()
            draw()
            -- Back takes two cells now, in one row, so Item Enhancement goes under it, and this into what is left.
            assert.are.same({ 4 * STEP, height(1) + SPACING }, place("Item Enhancement"))
            assert.are.same({ 6 * STEP, 0 }, place("Miscellaneous"))
          end)

          it("packs afresh when a section goes", function()
            compact({ span = false })
            sections(REPORTED)
            draw()
            sections({ { "Consumable", 16 }, { "Item Enhancement", 1 }, { "Miscellaneous", 1 }, { "Quest", 1 } })
            draw()
            assert.are.same({ 4 * STEP, 0 }, place("Item Enhancement"))
          end)

          it("packs afresh when one section replaces another", function()
            compact({ span = false })
            sections({ { "Consumable", 16 }, { "Back", 1 } })
            draw()
            sections({ { "Consumable", 16 }, { "Quest", 1 } })
            draw()
            assert.are.same({ 4 * STEP, 0 }, place("Quest"))
          end)

          it("packs afresh for other columns, in the same cells", function()
            compact({ span = false, columns = 2 })
            sections({ { "Consumable", 16 } })
            draw()
            assert.are.equal(cellsWide(4), width("Consumable"))
            compact({ span = false, columns = 4 })
            draw()
            assert.are.equal(cellsWide(2), width("Consumable"))
          end)

          it("packs afresh when a section comes", function()
            compact({ span = false })
            sections({ { "Consumable", 16 }, { "Back", 1 } })
            draw()
            sections({ { "Consumable", 16 }, { "Quest", 1 }, { "Back", 1 } })
            draw()
            assert.are.same({ 4 * STEP, 0 }, place("Quest"))
          end)

          it("widens a section whose count has grown past its cell, its name whole", function()
            compact({ span = false })
            sections({ { "Back", 1 }, { "B", 1 } })
            draw()
            assert.are.equal(cellsWide(1), width("Back"))
            canvas.byName.Back.count.GetStringWidth = function() return 12 end
            canvas:Invalidate()
            draw()
            assert.are.equal(cellsWide(2), width("Back"))
            assert.is_nil(canvas.byName.Back.titleCut)
            assert.are.same({ 2 * STEP, 0 }, place("B"))
          end)

          it("packs afresh for a window of other cells", function()
            compact({ span = false })
            sections(REPORTED)
            draw()
            draw(canvas:RowWidth(12))
            assert.are.same({ 10 * STEP, 0 }, place("Miscellaneous"))
          end)

          it("moves the next row down with a section stacked in a row that grows past it, every row on its line", function()
            compact({ span = false })
            local long = string.rep("e", 24)
            sections({ { "A", 12 }, { "B", 1 }, { "Item Enhancement", 1 }, { "D", 1 }, { long, 1 } })
            draw()
            assert.are.same({ 4 * STEP, height(1) + SPACING }, place("D"))
            assert.are.same({ 0, height(3) + SPACING }, place(long))
            sections({ { "A", 12 }, { "B", 1 }, { "Item Enhancement", 1 }, { "D", 2 }, { long, 1 } })
            draw()
            assert.are.same({ 4 * STEP, height(1) + SPACING }, place("D"), "where it stands, never across")
            assert.are.same({ 0, height(1) + SPACING + height(2) + SPACING }, place(long), "a spacing under D, which ends past A")
          end)

          it("moves a stacked section down under one on the line that grew, whichever comes first in the list", function()
            compact({ span = false })
            sections({ { "A", 16 }, { "B", 2 }, { "Item Enhancement", 1 }, { "M", 1 } })
            draw()
            assert.are.same({ 4 * STEP, height(1) + SPACING }, place("Item Enhancement"))
            assert.are.same({ 6 * STEP, 0 }, place("M"), "on the line, above Item Enhancement")
            sections({ { "A", 16 }, { "B", 2 }, { "Item Enhancement", 1 }, { "M", 2 } })
            draw()
            assert.are.same({ 6 * STEP, 0 }, place("M"))
            assert.are.same({ 4 * STEP, height(2) + SPACING }, place("Item Enhancement"))
          end)
        end)
      end)

      it("pulls a section as far left as the icons and the text before it allow", function()
        compact()
        sections({ { "Back", 1 }, { "Item Enhancement", 1 } })
        draw()
        assert.are.same({ 0, 0 }, place("Back"))
        assert.are.equal(cellsWide(1), width("Back"), "its name and count fit over its icon")
        assert.are.same({ STEP, 0 }, place("Item Enhancement"))
        assert.are.equal(cellsWide(3), width("Item Enhancement"), "as wide as its name needs, in whole cells")
      end)

      it("starts the next section where the text before it ends, on the next grid position", function()
        compact()
        sections({ { "Item Enhancement", 1 }, { "Back", 1 } })
        draw()
        assert.are.same({ 3 * STEP, 0 }, place("Back"))
      end)

      it("pulls sections up from the next row: more in a row than it has columns", function()
        compact()
        sections({ { "Consumable", 16 }, { "Back", 1 }, { "Item Enhancement", 1 }, { "Miscellaneous", 1 }, { "Quest", 1 } })
        local result = draw()
        local row = height(2) + SPACING
        assert.are.same({ 0, 0 }, place("Consumable"))
        assert.are.equal(cellsWide(CELLS), width("Consumable"))
        assert.are.same({ 0, row }, place("Back"))
        assert.are.same({ STEP, row }, place("Item Enhancement"))
        assert.are.same({ 4 * STEP, row }, place("Miscellaneous"))
        assert.are.same({ 6 * STEP, row }, place("Quest"))
        assert.are.equal(row + height(1), result.Height)
      end)

      it("holds a name that exactly fills its cells, and one a pixel over takes another", function()
        compact()
        -- 2 in, 78 of name, 8 to the count, 6 of count: 94, two cells to the pixel.
        sections({ { "Miscellaneous", 1 }, { "Miscellaneousx", 1 } })
        draw()
        assert.are.equal(cellsWide(2), width("Miscellaneous"))
        assert.are.equal(cellsWide(3), width("Miscellaneousx"))
        assert.is_nil(canvas.byName.Miscellaneous.titleCut)
      end)

      it("keeps a gap of at least the grid's between a section's text and the next", function()
        compact()
        sections({ { "Miscellaneous", 1 }, { "Back", 1 } })
        draw()
        local A = canvas.byName.Miscellaneous
        local textEnd = style.Theme.Sections.Title.X + A.title:GetStringWidth() + style.Theme.Sections.CountGap
          + A.count:GetStringWidth()
        assert.is_true(place("Back")[1] - textEnd >= GAP)
      end)

      it("stands a section under the others when it does not fit beside them, and the next where it fits", function()
        compact()
        sections({ { "A", 4 }, { "B", 6 }, { "C", 1 } })
        local result = draw()
        assert.are.same({ 0, 0 }, place("A"))
        assert.are.same({ 0, height(1) + SPACING }, place("B"), "six do not fit in the four left")
        assert.are.same({ 4 * STEP, 0 }, place("C"), "beside A")
        assert.are.equal(2 * height(1) + SPACING, result.Height)
      end)

      it("gives a wide section only the cells its icons take, and what is left to the next", function()
        compact()
        sections({ { "A", 6 }, { "B", 1 } })
        draw()
        assert.are.equal(cellsWide(6), width("A"))
        assert.are.same({ 6 * STEP, 0 }, place("B"))
      end)

      it("takes no more cells than its rows need when it holds more than a row", function()
        compact()
        sections({ { "A", 9 }, { "B", 1 } })
        draw()
        assert.are.equal(cellsWide(5), width("A"), "two rows either way, five and four")
        assert.are.same({ 5 * STEP, 0 }, place("B"))
        local _, x, y = at(buttons["0_6"].frame)
        assert.are.same({ 0, -STEP }, { x, y }, "its sixth icon starts its second row")
      end)

      it("keeps a section of its bag's Wide Column Limit within it, in as few cells as that allows", function()
        compact({ rows = 3 })
        sections({ { "A", 6 }, { "B", 3 }, { "C", 1 } })
        draw()
        assert.are.equal(cellsWide(3), width("A"), "two rows of three: it fits a column in two rows")
        assert.are.equal(cellsWide(3), width("B"), "one row: it fits one")
        assert.are.same({ 3 * STEP, 0 }, place("B"))
        assert.are.same({ 6 * STEP, 0 }, place("C"))
      end)

      it("keeps a section within one column's width with wide sections off", function()
        compact({ span = false })
        sections({ { "A", 16 }, { "B", 1 } })
        draw()
        assert.are.equal(cellsWide(4), width("A"), "four rows of four")
        assert.are.equal(HEADER + 4 * STEP - GAP, canvas.byName.A.height)
        assert.are.same({ 4 * STEP, 0 }, place("B"))
      end)

      it("lays icons out across the width its name took", function()
        compact({ span = false })
        -- Six icons take three cells over two rows; this name takes four, so they lay out four and two.
        sections({ { "A Rather Longer Name Here", 6 }, { "B", 1 } })
        draw()
        assert.are.equal(cellsWide(4), width("A Rather Longer Name Here"))
        local _, x, y = at(buttons["0_5"].frame)
        assert.are.same({ 0, -STEP }, { x, y })
      end)

      it("cuts a name too long for the whole row, as it always has, keeping its count", function()
        compact()
        local long = string.rep("x", 90)
        sections({ { "A", 1 }, { long, 1 } })
        draw()
        assert.are.equal(cellsWide(CELLS), width(long))
        assert.is_true(canvas.byName[long].titleCut)
        assert.are.same({ 0, height(1) + SPACING }, place(long))
      end)

      it("holds a name that exactly fills its cell on a screen whose sums are not exact", function()
        local layout = dofile("spec/helpers/layout.lua")
        local undo = layout.UseScreen(3396, 1362, 0.65)
        parent:SetParent(UIParent)
        finally(function()
          parent:SetParent(nil)
          undo()
        end)
        compact()
        sections({ { "A", 1 }, { "B", 1 } })
        local pixel = addon:GetModule("NextPixel")
        local frame, S, s = canvas.frame, style.Theme.Sections, canvas.byName.A
        local fills = pixel:Length(frame, style.ICON) - pixel:Snap(frame, S.Title.X) - pixel:Snap(frame, S.CountGap)
          - pixel:Ceil(frame, s.count:GetStringWidth())
        s.title.GetStringWidth = function() return fills end
        draw()
        assert.are.equal(canvas.columnPlaces.step, canvas.byName.B.x)
      end)

      -- A section waiting in a dock card or held in a drag is drawn at another scale, where each length rounds otherwise.
      describe("drawn on another grid", function()
        local function onScreen()
          local layout = dofile("spec/helpers/layout.lua")
          local undo = layout.UseScreen(3396, 1362, 0.65)
          parent:SetParent(UIParent)
          finally(function()
            parent:SetParent(nil)
            undo()
          end)
        end

        it("keeps whole a name that fits on its column's grid", function()
          onScreen()
          compact()
          sections({ { "Miscellaneous", 1 }, { "Back", 1 } })
          draw()
          local s = canvas.byName.Miscellaneous
          assert.is_nil(s.titleCut)
          s.frame:SetScale(0.94)
          canvas:LayoutSection(s, s.width, canvas:RowWidth(2))
          assert.is_nil(s.titleCut)
        end)

        it("cuts a name a pixel over at rest, on its column's grid", function()
          onScreen()
          columns(2, "across")
          sections({ { "A", 1 }, { "B", 1 } })
          draw()
          local pixel, S, s = addon:GetModule("NextPixel"), style.Theme.Sections, canvas.byName.A
          local frame = canvas.frame
          local over = s.width + pixel:Unit(frame) - pixel:Snap(frame, S.Title.X) - pixel:Snap(frame, S.CountGap)
            - pixel:Ceil(frame, s.count:GetStringWidth())
          s.title.GetStringWidth = function() return over end
          canvas:LayoutSection(s, s.width)
          assert.is_true(s.titleCut)
        end)

        it("keeps a name cut at rest cut, however little it was over", function()
          onScreen()
          columns(2, "across")
          sections({ { "A", 1 }, { "B", 1 } })
          draw()
          local pixel, S, s = addon:GetModule("NextPixel"), style.Theme.Sections, canvas.byName.A
          local frame, given = canvas.frame, s.width
          local over = given + pixel:Unit(frame) - pixel:Snap(frame, S.Title.X) - pixel:Snap(frame, S.CountGap)
            - pixel:Ceil(frame, s.count:GetStringWidth())
          s.title.GetStringWidth = function() return over end
          for _, scale in ipairs({ 0.94, 0.7, 0.5 }) do
            s.frame:SetScale(scale)
            canvas:LayoutSection(s, given)
            assert.is_true(s.titleCut, "at " .. scale)
          end
        end)

        it("keeps whole a name that exactly fills any number of cells", function()
          onScreen()
          columns(2, "across")
          sections({ { "A", 1 } })
          draw()
          local pixel, S, s = addon:GetModule("NextPixel"), style.Theme.Sections, canvas.byName.A
          local frame = canvas.frame
          local cell, between = pixel:Length(frame, style.ICON), pixel:Length(frame, style.GAP)
          local taken = pixel:Snap(frame, S.Title.X) + pixel:Snap(frame, S.CountGap) + pixel:Ceil(frame, s.count:GetStringWidth())
          s.frame:SetScale(0.94)
          for cells = 1, 8 do
            local given = cells * (cell + between) - between
            s.title.GetStringWidth = function() return given - taken end
            canvas:LayoutSection(s, given)
            assert.is_nil(s.titleCut, cells .. " cells")
          end
        end)

        it("still cuts a name that does not fit on its column's grid", function()
          onScreen()
          compact()
          local long = string.rep("x", 200)
          sections({ { long, 1 } })
          draw()
          local s = canvas.byName[long]
          assert.is_true(s.titleCut)
          s.frame:SetScale(0.94)
          canvas:LayoutSection(s, s.width, canvas:RowWidth(2))
          assert.is_true(s.titleCut)
        end)
      end)

      it("closes up around a section waiting in a dock, and gives it its place back", function()
        compact()
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw()
        local B = canvas.byName.B
        canvas:HoldOut(B)
        draw()
        assert.are.same({ STEP, 0 }, place("C"), "the next pulled into its place")
        canvas:Returning(B)
        draw()
        assert.are.same({ 2 * STEP, 0 }, place("C"), "room made for it")
        assert.are.equal(STEP, B.x)
        canvas:Return(B)
        draw()
        assert.are.same({ STEP, 0 }, place("B"))
        assert.is_false(canvas:IsAway(B))
      end)

      it("has nothing to put side by side in a window of one cell", function()
        compact()
        sections({ { "A", 1 }, { "B", 1 } })
        draw(canvas:RowWidth(1))
        assert.is_nil(canvas.grid)
      end)

      it("rounds its name and its count up on their own, as they are drawn", function()
        compact()
        sections({ { "Back", 1 }, { "B", 1 } })
        -- 2 in, 8 between: 43.8 as measured, in a cell of 44, but 45 once each is whole, where one cell would cut the name.
        local s = canvas.byName.Back
        s.title.GetStringWidth = function() return 20.4 end
        s.count.GetStringWidth = function() return 13.4 end
        draw()
        assert.are.equal(cellsWide(2), width("Back"))
        assert.is_nil(s.titleCut)
      end)

      it("measures a name cut short in columns whole, once it is compact", function()
        columns(2, "across")
        local long = string.rep("x", 40)
        sections({ { long, 1 }, { "B", 1 } })
        draw()
        local s = canvas.byName[long]
        assert.is_true(s.titleCut)
        -- The client measures a font string cut to a width at that width.
        local measure = s.title.GetStringWidth
        s.title.GetStringWidth = function(self)
          local whole = measure(self)
          return (self._width or 0) > 0 and math.min(self._width, whole) or whole
        end
        compact()
        draw()
        assert.are.equal(cellsWide(6), width(long))
        assert.is_nil(s.titleCut)
      end)

      -- Found by the bug review: a theme restyles the pool too, which cut the old name again before the section was reused.
      it("measures a new name whole in a section it reuses after a theme, whatever name it last cut", function()
        compact()
        local long = string.rep("x", 90)
        sections({ { long, 1 } })
        draw()
        sections({ { "A", 1 } })
        draw()
        canvas:ApplyStyle(context:New("spec"))
        sections({ { "A", 1 }, { "Back", 1 } })
        draw()
        assert.are.equal(cellsWide(1), width("Back"))
        assert.is_nil(canvas.byName.Back.titleCut)
      end)

      it("measures a new name whole in a section it reuses, whatever name it last cut", function()
        compact()
        local long = string.rep("x", 90)
        sections({ { long, 1 } })
        draw()
        assert.is_true(canvas.byName[long].titleCut)
        sections({ { "Back", 1 } })
        draw()
        assert.are.equal(cellsWide(1), width("Back"))
        assert.is_nil(canvas.byName.Back.titleCut)
      end)

      it("keeps nothing overlapping on a screen whose lengths are not whole units, in 60 random bags", function()
        local layout = dofile("spec/helpers/layout.lua")
        local undo = layout.UseScreen(3396, 1362, 0.65)
        parent:SetParent(UIParent)
        finally(function()
          parent:SetParent(nil)
          undo()
        end)
        math.randomseed(1246)
        local rand = math.random
        for _ = 1, 60 do
          compact({ columns = rand(2, 4), span = rand(1, 2) > 1, rows = rand(2, 4) })
          local list = {}
          for i = 1, rand(2, 12) do
            list[i] = { "S" .. i .. string.rep("n", rand(0, 24)), rand(1, 18) }
          end
          canvas:ReleaseWidths()
          sections(list)
          local cells = rand(3, 14)
          draw(canvas:RowWidth(cells))
          local step, spacing = canvas.columnPlaces.step, canvas.columnPlaces.spacing
          local blocks = {}
          for _, entry in ipairs(list) do
            local s, where = canvas.byName[entry[1]], place(entry[1])
            local start = where[1] / step
            assert.is_true(math.abs(start - math.floor(start + 0.5)) < 1e-6, entry[1] .. " in a column of the grid")
            local block = { left = where[1], right = where[1] + s.frame:GetWidth(), top = where[2], bottom = where[2] + s.height }
            for _, other in ipairs(blocks) do
              local apart = block.right <= other.left + 1e-6 or other.right <= block.left + 1e-6
                or block.bottom + spacing <= other.top + 1e-6 or other.bottom + spacing <= block.top + 1e-6
              assert.is_true(apart, entry[1] .. " overlaps, or stands closer than the spacing")
            end
            table.insert(blocks, block)
          end
        end
      end)

      it("has no columns to fill down, so a Fill Order changes nothing", function()
        compact({ fill = "down" })
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw()
        assert.are.same({ 0, 0 }, place("A"))
        assert.are.same({ STEP, 0 }, place("B"))
        assert.are.same({ 2 * STEP, 0 }, place("C"))
      end)

      it("still pulls sections together in a window too narrow for two columns", function()
        compact()
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw(canvas:RowWidth(3))
        assert.are.same({ 2 * STEP, 0 }, place("C"))
      end)

      it("does nothing at one column", function()
        compact({ columns = 1 })
        sections({ { "A", 1 }, { "B", 1 } })
        draw()
        assert.are.same({ 0, height(1) + SPACING }, place("B"))
        assert.is_nil(canvas.grid)
      end)

      it("leaves Recent Items and Free Space at the full width", function()
        compact()
        sections({ { "A", 1 } }, { recent = { item("9_1", "Recent Items") } })
        draw()
        assert.are.equal(cellsWide(1), width("A"))
      end)

      it("packs its sections under Recent Items", function()
        compact()
        sections({ { "A", 1 }, { string.rep("x", 60), 1 } }, { recent = { item("9_1", "Recent Items") } })
        draw()
        assert.are.same({ 0, height(1) + SPACING }, place("A"))
        assert.are.same({ 0, 2 * (height(1) + SPACING) }, place(string.rep("x", 60)))
      end)

      it("keeps the usual spacing between Recent Items and Free Space with no sections between them", function()
        compact()
        sections({}, { recent = { item("9_1", "Recent Items") }, free = { showAll = true, buttons = { { slotkey = "5_1" } } } })
        draw()
        assert.are.same({ 0, height(1) + SPACING }, place("Free Space"))
      end)

      it("lays out as it did with it off", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2, false end)
        sections({ { "Back", 1 }, { "Item Enhancement", 1 } })
        draw()
        assert.are.same({ 4 * STEP, 0 }, place("Item Enhancement"))
      end)

      describe("with a theme", function()
        it("counts its title's place and the gap to its count", function()
          compact()
          override(style.Theme.Sections, "Title", { X = 10, Y = -4 })
          sections({ { "Back", 1 }, { "B", 1 } })
          draw()
          assert.are.equal(cellsWide(2), width("Back"), "48 past a cell")
        end)

        it("keeps the room it asks for after a section's text", function()
          compact()
          override(style.Theme.Sections, "Compact", { TextEnd = 5 })
          sections({ { "Back", 1 }, { "B", 1 } })
          draw()
          assert.are.equal(cellsWide(2), width("Back"), "45 past a cell")
          assert.is_nil(canvas.byName.Back.titleCut)
        end)

        it("does without any such room when it asks for none", function()
          compact()
          override(style.Theme.Sections, "Compact", false)
          sections({ { "Back", 1 }, { "B", 1 } })
          draw()
          assert.are.equal(cellsWide(1), width("Back"))
        end)

        it("stands every section on its own grid when its icons and gaps differ", function()
          compact()
          override(style, "ICON", 38)
          override(style, "GAP", 12)
          sections({ { "A", 1 }, { "Item Enhancement", 1 }, { "B", 1 } })
          draw()
          assert.are.same({ 50, 0 }, place("Item Enhancement"), "one cell of 38 and 12")
          assert.are.same({ 200, 0 }, place("B"), "its name takes three cells of 50: 138")
        end)

        it("measures its text again for a theme applied while it shows: its fonts are the theme's", function()
          compact()
          sections({ { "Back", 1 }, { "B", 1 } })
          draw()
          assert.are.equal(cellsWide(1), width("Back"))
          canvas.byName.Back.title.GetStringWidth = function() return 60 end
          canvas:ApplyStyle(context:New("spec"))
          draw()
          assert.are.equal(cellsWide(2), width("Back"))
        end)
      end)

      -- As in columns: "content changes and isn't always stable, so rows above or below it might get gapped out".
      it("gives a section back the cells a theme's fonts no longer need", function()
        compact()
        sections({ { "Item Enhancement", 1 }, { "B", 1 } })
        draw()
        assert.are.equal(cellsWide(3), width("Item Enhancement"))
        canvas.byName["Item Enhancement"].title.GetStringWidth = function() return 10 end
        canvas:ApplyStyle(context:New("spec"))
        draw()
        assert.are.equal(cellsWide(1), width("Item Enhancement"))
      end)

      describe("held while it shows", function()
        it("grows a section taller where it stands, one more item pushing nothing across the bag", function()
          compact()
          sections({ { "A", 1 }, { "B", 1 } })
          draw()
          sections({ { "A", 2 }, { "B", 1 } })
          draw()
          assert.are.equal(cellsWide(1), width("A"))
          assert.are.same({ STEP, 0 }, place("B"))
          assert.are.equal(height(2), canvas.byName.A.height)
        end)

        it("lays out afresh once it hides, and when told to", function()
          compact()
          sections({ { "A", 1 }, { "B", 1 } })
          draw()
          sections({ { "A", 2 }, { "B", 1 } })
          canvas:ReleaseWidths()
          draw()
          assert.are.equal(cellsWide(2), width("A"))
          sections({ { "A", 3 }, { "B", 1 } })
          canvas:Settle()
          draw()
          assert.are.equal(cellsWide(3), width("A"))
        end)

        local function info(a, opts)
          local items = { item("0_90", "B") }
          for i = 1, a do table.insert(items, item("0_" .. i, "A")) end
          local slotInfo = data({ categories = { { name = "A" }, { name = "B" } }, items = items })
          slotInfo.layoutResets, slotInfo.builtForView = opts.resets, opts.view
          return slotInfo
        end

        it("lays out afresh when a read starts its bag's layout over", function()
          compact()
          bind(info(1, { resets = 1 }))
          draw()
          bind(info(2, { resets = 1 }))
          draw()
          assert.are.equal(cellsWide(1), width("A"), "a read that keeps the layout keeps it")
          bind(info(2, { resets = 2 }))
          draw()
          assert.are.equal(cellsWide(2), width("A"))
        end)

        it("lays out afresh for another view", function()
          compact()
          bind(info(1, { resets = 1, view = 1 }))
          draw()
          bind(info(2, { resets = 1, view = 2 }))
          draw()
          assert.are.equal(cellsWide(2), width("A"))
        end)

        it("forgets what it held when it stops being compact", function()
          compact()
          sections({ { "A", 1 }, { "B", 1 } })
          draw()
          assert.is_not_nil(next(canvas.heldPlaces))
          canvas:SetColumnSource(function() return 2, "across", true, 2, false end)
          draw()
          assert.are.same({}, canvas.heldPlaces)
        end)

        it("holds nothing while it does not show", function()
          compact()
          canvas.frame:Hide()
          sections({ { "A", 1 }, { "B", 1 } })
          draw()
          assert.are.same({}, canvas.heldPlaces)
          canvas.frame:Show()
          sections({ { "A", 2 }, { "B", 1 } })
          draw()
          assert.are.equal(cellsWide(2), width("A"))
        end)

        it("forgets a section gone from the bag, which comes back measured afresh", function()
          compact()
          sections({ { "A", 1 }, { "B", 1 } })
          draw()
          sections({ { "B", 1 } })
          draw()
          sections({ { "A", 3 }, { "B", 1 } })
          draw()
          assert.are.equal(cellsWide(3), width("A"))
        end)

        it("still follows the window: a section holding more than a row takes the wider row", function()
          compact()
          sections({ { "A", 16 } })
          draw()
          assert.are.equal(cellsWide(8), width("A"))
          draw(canvas:RowWidth(12))
          assert.are.equal(cellsWide(8), width("A"), "two rows of eight at twelve as well: it needs no more")
          draw(canvas:RowWidth(16))
          assert.are.equal(cellsWide(16), width("A"), "one row")
        end)

      end)

      -- What a small panel snaps to: every row stays as it is (next.md §14g).
      describe("how wide it needs to be", function()
        it("says its widest row, in cells", function()
          compact()
          sections({ { "Back", 1 }, { "Item Enhancement", 1 } })
          draw(canvas:RowWidth(12))
          assert.are.equal(4, canvas:Widest(canvas:RowWidth(12)))
        end)

        it("says none while it lays out none", function()
          compact()
          sections({ { "A", 1 } })
          draw(canvas:RowWidth(12))
          canvas:HoldOut(canvas.byName.A)
          assert.are.equal(0, canvas:Widest(canvas:RowWidth(12)))
        end)

        it("needs two cells for a section of one: a window of one has no grid", function()
          compact()
          sections({ { "A", 1 } })
          draw(canvas:RowWidth(12))
          assert.are.equal(2, canvas:Widest(canvas:RowWidth(12)))
        end)

        it("packs afresh for a window other than the one it shows them in", function()
          compact({ span = false })
          sections({ { "A", 16 } })
          draw()
          assert.are.equal(cellsWide(4), width("A"))
          assert.are.equal(11, canvas:Widest(canvas:RowWidth(12)), "six by three there, in a first column of six")
        end)

        it("packs afresh for sections other than the ones it holds places for", function()
          compact()
          sections({ { "A", 3 }, { "B", 3 } })
          draw(canvas:RowWidth(12))
          canvas:HoldOut(canvas.byName.A)
          assert.are.equal(3, canvas:Widest(canvas:RowWidth(12)), "B alone, at the left")
        end)

        it("says a window a section's rows fill needs all of it", function()
          compact()
          sections({ { "A", 16 } })
          draw()
          assert.are.equal(8, canvas:Widest(canvas:RowWidth(8)))
        end)

        it("keeps what a narrower window would change: a column's width, with wide sections off", function()
          compact({ span = false })
          sections({ { "A", 16 } })
          draw(canvas:RowWidth(16))
          assert.are.equal(15, canvas:Widest(canvas:RowWidth(16)), "two rows of eight need a first column of eight")
          compact({ span = false, columns = 4 })
          canvas:ReleaseWidths()
          draw(canvas:RowWidth(16))
          assert.are.equal(13, canvas:Widest(canvas:RowWidth(16)), "four rows of four need a first column of four")
        end)

        it("leaves out a section waiting in a dock or leaving", function()
          compact()
          sections({ { "A", 3 }, { "B", 3 } })
          draw(canvas:RowWidth(12))
          canvas:HoldOut(canvas.byName.A)
          draw(canvas:RowWidth(12))
          assert.are.equal(3, canvas:Widest(canvas:RowWidth(12)))
        end)

        it("counts Recent Items and Free Space, at the full width", function()
          compact()
          sections({ { "A", 1 } }, { free = { showAll = true, buttons = { { slotkey = "5_1" }, { slotkey = "5_2" },
            { slotkey = "5_3" } } } })
          draw(canvas:RowWidth(12))
          assert.are.equal(3, canvas:Widest(canvas:RowWidth(12)))
        end)
      end)

      -- Whatever the bag holds, what was asked: every icon on one grid, no text run into the next section, rows on one
      -- line, the order kept, each section as far left as it can go, and a snap changing none of it.
      describe("whatever the bag holds", function()
        local function randomBag(rand)
          local list = {}
          for i = 1, rand(1, 12) do
            table.insert(list, { "S" .. i .. string.rep("n", rand(0, 40)), rand(1, 22) })
          end
          return list
        end

        -- What a section takes: its cells across, and its height down.
        local function blockOf(name)
          local where, s = place(name), canvas.byName[name]
          return { name = name, start = where[1] / STEP, cells = (s.frame:GetWidth() + GAP) / STEP, top = where[2], height = s.height }
        end

        -- With a gap between sections, one empty cell stands between two sections side by side.
        local function clash(a, b, apart)
          apart = apart or 0
          return not (a.start + a.cells + apart <= b.start or b.start + b.cells + apart <= a.start
            or a.top + a.height + SPACING <= b.top or b.top + b.height + SPACING <= a.top)
        end

        local function partway(top, block)
          return block.top < top and top < block.top + block.height
        end

        -- broken returns the rule block b breaks among blocks, or nil: a block that starts partway down another ends within it
        -- and is directly under a block in its own cells (or the cell beside them, with a gap between sections); a block on a
        -- row's line is at the top, or one spacing below everything above it.
        local function broken(blocks, b, apart)
          local nested = false
          for _, o in ipairs(blocks) do
            if o ~= b then
              if partway(b.top, o) then
                nested = true
                if b.top + b.height > o.top + o.height then
                  return "starts partway down " .. o.name .. " and ends past it"
                end
              end
              if partway(o.top, b) and o.top + o.height > b.top + b.height then
                return o.name .. " starts partway down it and ends past it"
              end
            end
          end
          if nested then
            for _, o in ipairs(blocks) do
              if o ~= b and o.start < b.start + b.cells + apart and b.start < o.start + o.cells + apart
                and o.top + o.height + SPACING == b.top then
                return nil
              end
            end
            return "stands partway down a row under nothing"
          end
          local above
          for _, o in ipairs(blocks) do
            if o ~= b and o.top < b.top then
              above = math.max(above or 0, o.top + o.height)
            end
          end
          if (above == nil and b.top ~= 0) or (above ~= nil and b.top ~= above + SPACING) then
            return "starts between two rows"
          end
          return nil
        end

        for _, case in ipairs({ { apart = 0, seed = 1244, title = "" }, { apart = 1, seed = 1312, title = ", a gap between sections" } }) do
        it("keeps what was asked, in 400 random bags" .. case.title, function()
          math.randomseed(case.seed)
          local rand = math.random
          local apart = case.apart
          for _ = 1, 400 do
            local opts = { columns = rand(2, 4), span = rand(1, 3) > 1, rows = rand(2, 4), gap = apart == 1 }
            compact(opts)
            local cells = rand(2, 14)
            local list = randomBag(rand)
            canvas:ReleaseWidths()
            sections(list)
            draw(canvas:RowWidth(cells))
            local blocks = {}
            for _, entry in ipairs(list) do
              local name = entry[1]
              local s, where = canvas.byName[name], place(name)
              local block = blockOf(name)
              assert.are.equal(0, where[1] % STEP, name .. " on a grid position across")
              assert.are.equal(0, (s.frame:GetWidth() + GAP) % STEP, "a whole number of cells")
              assert.is_true(block.start + block.cells <= cells, "not past the row")
              local T = style.Theme.Sections
              local text = T.Title.X + #name * 6 + T.CountGap + s.count:GetStringWidth()
              if block.cells < cells then
                assert.is_true(text <= s.frame:GetWidth(), name .. " has its whole name")
                assert.is_nil(s.titleCut)
              end
              for _, e in ipairs(s.entries) do
                local _, ix = at(e.item.frame)
                assert.are.equal(0, (where[1] + ix) % STEP, "every icon on one grid across")
              end
              for _, other in ipairs(blocks) do
                assert.is_false(clash(block, other, apart), name .. " and " .. other.name
                  .. " overlap, or stand closer than the spacing or the gap")
              end
              -- As high as it can stand, in its shape, with what stands before it in the list: right at the top, or right under one,
              -- unless that breaks the rows.
              local tops = { 0 }
              for _, other in ipairs(blocks) do
                table.insert(tops, other.top + other.height + SPACING)
              end
              for start = 0, cells - block.cells do
                for _, top in ipairs(tops) do
                  if top < block.top then
                    local higher = { name = name .. " higher", start = start, cells = block.cells, top = top, height = block.height }
                    local blocked = false
                    for _, other in ipairs(blocks) do
                      blocked = blocked or clash(higher, other, apart)
                    end
                    if not blocked then
                      local with = { higher }
                      for _, other in ipairs(blocks) do
                        table.insert(with, other)
                      end
                      for _, b in ipairs(with) do
                        blocked = blocked or broken(with, b, apart) ~= nil
                      end
                    end
                    assert.is_true(blocked, name .. " would fit higher, at " .. start .. "," .. top)
                  end
                end
              end
              table.insert(blocks, block)
            end
            for _, block in ipairs(blocks) do
              local why = broken(blocks, block, apart)
              assert.is_nil(why, block.name .. " " .. tostring(why))
            end
          end
        end)
        end

        for _, case in ipairs({ { gap = false, seed = 1245, title = "" }, { gap = true, seed = 1313, title = ", a gap between sections" } }) do
        it("keeps every section where it stands when a window snaps to what it says it needs" .. case.title, function()
          math.randomseed(case.seed)
          local rand = math.random
          for _ = 1, 300 do
            compact({ columns = rand(2, 4), span = rand(1, 3) > 1, rows = rand(2, 4), gap = case.gap })
            local cells = rand(4, 20)
            local list = randomBag(rand)
            canvas:ReleaseWidths()
            sections(list)
            draw(canvas:RowWidth(cells))
            local before = {}
            for _, s in ipairs(list) do
              before[s[1]] = { place(s[1])[1], place(s[1])[2], width(s[1]) }
            end
            local snapped = math.min(cells, canvas:Widest(canvas:RowWidth(cells)))
            canvas:ReleaseWidths()
            draw(canvas:RowWidth(snapped))
            for _, s in ipairs(list) do
              assert.are.same(before[s[1]], { place(s[1])[1], place(s[1])[2], width(s[1]) }, s[1] .. " at " .. cells
                .. " snapped to " .. snapped)
            end
            assert.are.equal(snapped, math.min(snapped, canvas:Widest(canvas:RowWidth(snapped))), "and it stays there")
          end
        end)
        end

        for _, case in ipairs({ { gap = false, seed = 1381, title = "" }, { gap = true, seed = 1382, title = ", a gap between sections" } }) do
        it("draws the places it packed again while it shows, and moves sections only down as others grow" .. case.title, function()
          math.randomseed(case.seed)
          local rand = math.random
          local apart = case.gap and 1 or 0
          for _ = 1, 300 do
            compact({ columns = rand(2, 4), span = rand(1, 3) > 1, rows = rand(2, 4), gap = case.gap })
            local cells = rand(4, 16)
            local list = randomBag(rand)
            canvas:ReleaseWidths()
            sections(list)
            draw(canvas:RowWidth(cells))
            local packed = {}
            for _, s in ipairs(list) do
              packed[s[1]] = blockOf(s[1])
            end
            draw(canvas:RowWidth(cells))
            for _, s in ipairs(list) do
              assert.are.same(packed[s[1]], blockOf(s[1]), s[1] .. " drawn again")
            end
            -- A count that gains a digit packs the bag afresh (its name's cells), so each count grows within its digits.
            local grown = {}
            for i, s in ipairs(list) do
              local more = s[2] + (rand(1, 3) == 1 and rand(1, 6) or 0)
              grown[i] = { s[1], #tostring(more) == #tostring(s[2]) and more or s[2] }
            end
            sections(grown)
            draw(canvas:RowWidth(cells))
            local blocks, lowest = {}, {}
            for _, s in ipairs(grown) do
              local block, was = blockOf(s[1]), packed[s[1]]
              assert.are.same({ was.start, was.cells }, { block.start, block.cells }, s[1] .. " never across")
              assert.is_true(block.top >= was.top, s[1] .. " only down")
              for _, other in ipairs(blocks) do
                assert.is_false(clash(block, other, apart), s[1] .. " and " .. other.name .. " overlap")
              end
              table.insert(blocks, block)
              local row = canvas.heldPlaces[s[1]].row
              lowest[row] = math.max(lowest[row] or 0, block.top + block.height)
            end
            for _, block in ipairs(blocks) do
              local held = canvas.heldPlaces[block.name]
              if held.line then
                assert.are.equal(held.row == 1 and 0 or lowest[held.row - 1] + SPACING, block.top, block.name
                  .. " on its row's line, a spacing under the row before")
              end
            end
            sections(list)
            draw(canvas:RowWidth(cells))
            for _, s in ipairs(list) do
              assert.are.same(packed[s[1]], blockOf(s[1]), s[1] .. " where it was packed once the items are gone again")
            end
          end
        end)
        end
      end)

      describe("reordering by drag", function()
        local function slot()
          return { canvas:GetDragSlotX(), canvas:GetDragSlotY() }
        end

        local function moveTo(x, y)
          canvas:SetDragIndex(canvas:DragIndexAt(y, x))
          draw()
        end

        before_each(function()
          compact()
          sections({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 } })
          draw()
        end)

        it("keeps its room where it was until the cursor moves", function()
          canvas:BeginDrag(canvas.byName.C)
          draw()
          assert.are.same({ 2 * STEP, 0 }, slot())
          assert.are.same({ STEP, 0 }, place("B"))
          assert.are.same({ 3 * STEP, 0 }, place("D"))
        end)

        it("moves its room along the grid, the others making way", function()
          canvas:BeginDrag(canvas.byName.C)
          draw()
          moveTo(5, 5)
          assert.are.same({ 0, 0 }, slot())
          assert.are.same({ STEP, 0 }, place("A"))
          assert.are.same({ 2 * STEP, 0 }, place("B"))
          moveTo(3 * STEP + 5, 5)
          assert.are.same({ 3 * STEP, 0 }, slot())
          assert.are.same({ 2 * STEP, 0 }, place("D"))
        end)

        it("takes its place in the order when it lands", function()
          canvas:BeginDrag(canvas.byName.C)
          draw()
          moveTo(5, 5)
          canvas:EndDrag(true)
          draw()
          assert.are.same({ "C", "A", "B", "D" }, names())
          assert.are.same({ 0, 0 }, place("C"))
        end)

        it("gives its room the shape it will have there", function()
          sections({ { "A", 1 }, { "Item Enhancement", 1 }, { "B", 1 } })
          draw()
          canvas:BeginDrag(canvas.byName["Item Enhancement"])
          draw()
          local slots = canvas:dragSlots()
          assert.are.equal(3, #slots)
          for i, x in ipairs({ 0, STEP, 2 * STEP }) do
            assert.are.equal(x, slots[i].x)
            assert.are.equal(cellsWide(3), slots[i].width)
          end
        end)

        -- Found by the bug review: measuring a cut name set it back to whole, and no render follows a drag's slots to cut it again.
        it("leaves a name cut for the whole row cut while it works out a drag's slots", function()
          compact()
          local long = string.rep("x", 90)
          sections({ { long, 1 }, { "B", 1 } })
          draw()
          local s = canvas.byName[long]
          assert.is_true(s.titleCut)
          canvas:BeginDrag(canvas.byName.B)
          draw()
          canvas:dragSlots()
          assert.is_true(s.titleCut)
          canvas:EndDrag(false)
        end)

        it("stands a slot under what comes before it in the list", function()
          compact({ span = false })
          local long = string.rep("x", 60)
          sections({ { long, 1 }, { "B", 1 } })
          draw()
          canvas:BeginDrag(canvas.byName.B)
          draw()
          local slots = canvas:dragSlots()
          assert.are.same({ 0, 0 }, { slots[1].x, slots[1].y }, "before it")
          assert.are.same({ 0, height(1) + SPACING }, { slots[2].x, slots[2].y }, "after it")
          canvas:EndDrag(false)
        end)

        it("stands its slots under Recent Items, each as tall as the section will be there", function()
          compact()
          sections({ { "A", 1 }, { "B", 1 } }, { recent = { item("9_1", "Recent Items") } })
          draw()
          canvas:BeginDrag(canvas.byName.B)
          draw()
          local slots, under = canvas:dragSlots(), height(1) + SPACING
          assert.are.equal(under, slots[1].y, "before A")
          assert.are.equal(height(1), slots[1].height)
          assert.are.same({ STEP, under }, { slots[2].x, slots[2].y }, "after A")
          canvas:EndDrag(false)
        end)

        it("works each section's width out once to find its slots, not once per place", function()
          canvas:BeginDrag(canvas.byName.C)
          draw()
          local asked = 0
          local shapes = canvas.compactShapes
          override(canvas, "compactShapes", function(...)
            asked = asked + 1
            return shapes(...)
          end)
          canvas:dragSlots()
          assert.are.equal(4, asked)
        end)

        it("starts over when it no longer holds the same slots", function()
          canvas:BeginDrag(canvas.byName.C)
          draw()
          local slots = canvas:dragSlots()
          canvas:SetColumnSource(function() return 2, "across", true, 2, false end)
          draw()
          assert.are_not.equal(slots, canvas:dragSlots())
        end)
      end)
    end)

    describe("reordering by drag", function()
      local function indexAt(x, y)
        return canvas:DragIndexAt(y, x)
      end

      local function moveTo(x, y)
        canvas:SetDragIndex(indexAt(x, y))
        draw()
      end

      local function slot()
        return { canvas:GetDragSlotX(), canvas:GetDragSlotY() }
      end

      local ROW = height(1) + SPACING
      local COLUMN = 4 * STEP

      before_each(function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 } })
        draw()
      end)

      it("keeps its room where it was until the cursor moves, the others staying put", function()
        canvas:BeginDrag(canvas.byName.C)
        draw()
        assert.are.same({ 0, ROW }, slot())
        assert.are.same({ COLUMN, 0 }, place("B"))
        assert.are.same({ COLUMN, ROW }, place("D"))
      end)

      it("moves its room to the slot under the cursor, in a row and between rows, the others making way", function()
        canvas:BeginDrag(canvas.byName.C)
        draw()
        moveTo(COLUMN + 20, 10)
        assert.are.same({ COLUMN, 0 }, slot(), "beside A")
        assert.are.same({ 0, 0 }, place("A"))
        assert.are.same({ 0, ROW }, place("B"), "B goes to the next row")
        assert.are.same({ COLUMN, ROW }, place("D"))
        moveTo(10, 10)
        assert.are.same({ 0, 0 }, slot(), "first")
        assert.are.same({ COLUMN, 0 }, place("A"))
        moveTo(COLUMN + 20, ROW + 10)
        assert.are.same({ COLUMN, ROW }, slot(), "last")
        assert.are.same({ 0, ROW }, place("D"))
      end)

      it("takes its place in the one list when it ends", function()
        canvas:BeginDrag(canvas.byName.D)
        draw()
        moveTo(COLUMN + 20, 10)
        canvas:EndDrag(true)
        assert.are.same({ "A", "D", "B", "C" }, names())
      end)

      it("keeps the place it had when it is cancelled", function()
        canvas:BeginDrag(canvas.byName.D)
        draw()
        moveTo(COLUMN + 20, 10)
        canvas:EndDrag(false)
        assert.are.same({ "A", "B", "C", "D" }, names())
      end)

      it("goes to the slot nearest a cursor outside every slot", function()
        canvas:BeginDrag(canvas.byName.A)
        draw()
        assert.are.equal(1, indexAt(-50, -50))
        assert.are.equal(4, indexAt(COLUMN + 50, 10000))
      end)

      it("goes to the slot nearest across as well as down, from under a column's last section", function()
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw()
        canvas:BeginDrag(canvas.byName.C)
        draw()
        moveTo(COLUMN + 60, ROW + 5)
        assert.are.same({ COLUMN, 0 }, slot(), "beside A, not back under it a column away")
      end)

      it("stands its room and its slots under Recent Items", function()
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 } }, { recent = { item("0_50", "Recent Items") } })
        draw()
        local top = place("A")[2]
        assert.is_true(top > 0)
        canvas:BeginDrag(canvas.byName.D)
        draw()
        assert.are.same({ COLUMN, top + ROW }, slot())
        moveTo(10, top + 10)
        assert.are.same({ 0, top }, slot(), "first of the list, under Recent Items")
        assert.are.same({ COLUMN, top }, place("A"))
        moveTo(COLUMN + 10, top + 10)
        assert.are.same({ COLUMN, top }, slot(), "second")
        assert.are.same({ 0, top }, place("A"))
      end)

      -- The room moving must not change where the cursor sends it: it would flip between two places every frame.
      it("gives one answer for a cursor wherever the room stands", function()
        canvas:BeginDrag(canvas.byName.A)
        draw()
        for _, cursor in ipairs({ { 10, 10 }, { COLUMN + 10, 10 }, { 10, ROW + 10 }, { COLUMN + 10, ROW + 10 }, { COLUMN, ROW } }) do
          local first = indexAt(cursor[1], cursor[2])
          canvas:SetDragIndex(first)
          draw()
          assert.are.equal(first, indexAt(cursor[1], cursor[2]))
        end
      end)

      it("fills down when its bag does, the room in the column under the cursor", function()
        columns(2, "down")
        draw()
        canvas:BeginDrag(canvas.byName.D)
        draw()
        assert.are.same({ COLUMN, ROW }, slot())
        moveTo(10, 10)
        assert.are.same({ 0, 0 }, slot())
        assert.are.same({ 0, ROW }, place("A"), "down its column")
        assert.are.same({ COLUMN, 0 }, place("B"))
        canvas:EndDrag(true)
        assert.are.same({ "D", "A", "B", "C" }, names())
      end)

      it("passes a section spanning its columns, either side of it", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "A", 1 }, { "W", 20 }, { "B", 1 } })
        draw()
        canvas:BeginDrag(canvas.byName.B)
        draw()
        local wide = place("W")
        assert.are.same({ 0, ROW }, wide, "W starts a row of its own")
        moveTo(10, 10)
        assert.are.same({ 0, 0 }, slot(), "above it, first")
        assert.are.same({ COLUMN, 0 }, place("A"))
        moveTo(COLUMN + 10, 10)
        assert.are.same({ COLUMN, 0 }, slot(), "beside A, above it")
        assert.are.same({ 0, ROW }, place("W"))
        canvas:EndDrag(true)
        assert.are.same({ "A", "B", "W" }, names())
      end)

      -- Reported, with Back, Consumable (spanning) and Quest: "i can't drag a span section under the last single item
      -- section ... quest doesn't move above consumable". After Back and after Quest it stands in the same place, as Quest
      -- beside Back leaves the row it starts the same.
      describe("a section spanning its columns, whose places can stand in one spot", function()
        local function wide(list)
          canvas:SetColumnSource(function() return 2, "across", true, 2 end)
          sections(list)
          draw()
        end

        local function index()
          return canvas.drag.index
        end

        it("goes under the section after it, which moves up beside the one before", function()
          wide({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          local where = slot()
          assert.are.same({ 0, ROW }, where)
          moveTo(20, where[2] + canvas.byName.W.height + 5)
          assert.are.same(where, slot(), "it stands where it stood")
          assert.are.same({ COLUMN, 0 }, place("Quest"), "Quest moves up beside Back")
          canvas:EndDrag(true)
          assert.are.same({ "Back", "Quest", "W" }, names())
        end)

        it("stays there with the cursor held still", function()
          wide({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          local cursorY = slot()[2] + canvas.byName.W.height + 5
          for _ = 1, 4 do
            moveTo(20, cursorY)
            assert.are.equal(3, index())
          end
        end)

        it("does not move when picked up, with or without a hole above it", function()
          wide({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          local where = slot()
          assert.are.equal(2, indexAt(where[1] + 20, where[2] + 8), "a hole beside Back: as it was saved")
          canvas:EndDrag(false)
          wide({ { "Back", 1 }, { "Quest", 1 }, { "W", 20 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          where = slot()
          assert.are.equal(3, indexAt(where[1] + 20, where[2] + 8), "no hole")
        end)

        it("stays in its place while the cursor moves around inside its slot", function()
          wide({ { "Back", 1 }, { "Quest", 1 }, { "W", 20 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          local where = slot()
          local tall = canvas.byName.W.height
          for _, y in ipairs({ 2, tall / 2, tall - 2 }) do
            assert.are.equal(3, indexAt(COLUMN + 5, where[2] + y))
          end
        end)

        it("comes into a spot from elsewhere at its place with no hole", function()
          wide({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 }, { "W", 20 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          moveTo(20, 10)
          assert.are.equal(1, index())
          moveTo(20, ROW + 10)
          assert.are.equal(3, index(), "A and B above it, not A with a hole beside it")
          assert.are.same({ COLUMN, 0 }, place("B"))
        end)

        it("reaches the last place from anywhere below", function()
          wide({ { "A", 1 }, { "W", 20 }, { "B", 1 }, { "C", 1 }, { "D", 1 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          assert.are.equal(5, indexAt(20, 100000))
        end)

        it("holds its place among three that share a spot, and leaves it only past the bottom", function()
          canvas:SetColumnSource(function() return 3, "across", true, 2 end)
          sections({ { "A", 1 }, { "B", 1 }, { "W", 20 }, { "C", 1 } })
          draw()
          canvas:BeginDrag(canvas.byName.W)
          draw()
          local where = slot()
          assert.are.equal(3, indexAt(where[1] + 20, where[2] + 8))
          assert.are.equal(4, indexAt(where[1] + 20, where[2] + canvas.byName.W.height + 5))
        end)

        it("goes by where the section is, the cursor less the point grabbed", function()
          wide({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
          canvas:BeginDrag(canvas.byName.W)
          draw()
          local bottom = slot()[2] + canvas.byName.W.height
          assert.are.equal(2, canvas:DragIndexAt(bottom + 5, 20, 20, 10), "the cursor is past the bottom, the section's top not")
          assert.are.equal(3, canvas:DragIndexAt(bottom + 15, 20, 20, 10))
        end)

        it("does not move for a cursor just above the spot: a nudge reorders nothing", function()
          canvas:SetColumnSource(function() return 2, "across", true, 3 end)
          sections({ { "T", 8 }, { "U", 8 }, { "W", 9 } })
          draw()
          canvas:BeginDrag(canvas.byName.W)
          draw()
          local where = slot()
          assert.are.equal(3, indexAt(20, where[2] + 8))
          assert.are.equal(3, indexAt(20, where[2] - 2))
          canvas:EndDrag(false)
          sections({ { "T", 8 }, { "W", 9 }, { "U", 8 } })
          draw()
          canvas:BeginDrag(canvas.byName.W)
          draw()
          where = slot()
          assert.are.equal(2, indexAt(20, where[2] - 2), "nor with a hole above it")
        end)

        -- A spanning section a row tall leaves a gap between its slots, where the first place used to be taken.
        it("ends in one place however fast the cursor moves", function()
          for _, frames in ipairs({ 1, 2, 4, 8, 16, 40 }) do
            wide({ { "Wide", 8 }, { "Alpha", 1 }, { "Beta", 1 } })
            canvas:BeginDrag(canvas.byName.Wide)
            draw()
            for i = 1, frames do
              moveTo(20, 10 + ROW * i / frames)
            end
            assert.are.equal(3, index(), frames .. " frames")
            canvas:EndDrag(false)
            draw()
          end
        end)

        it("goes by a place's nearest corner, whatever it spans", function()
          wide({ { "A", 1 }, { "W", 20 }, { "B", 1 } })
          canvas:BeginDrag(canvas.byName.B)
          draw()
          assert.are.equal(1, indexAt(COLUMN / 2 - 1, 10), "nearer the first")
          assert.are.equal(2, indexAt(COLUMN / 2 + 1, 10), "nearer the second, inside the first's width")
        end)

        it("is no spot where the next place at that corner is another size", function()
          canvas:SetColumnSource(function() return 3, "down", true, 2 end)
          sections({ { "S01", 2 }, { "S02", 1 }, { "S03", 3 }, { "S04", 2 } })
          local width = canvas:RowWidth(7)
          draw(width)
          canvas:BeginDrag(canvas.byName.S03)
          draw(width)
          local slots = canvas:dragSlots()
          assert.are.same({ slots[2].x, slots[2].y }, { slots[3].x, slots[3].y })
          assert.is_true(slots[2].width ~= slots[3].width)
          canvas:SetDragIndex(1)
          draw(width)
          assert.are.equal(2, indexAt(slots[2].x + 2, slots[2].y + 2))
        end)

        it("spans only the places side by side in the list and of one size, filling down", function()
          canvas:SetColumnSource(function() return 3, "down", true, 3 end)
          sections({ { "A", 41 }, { "B", 5 }, { "C", 9 }, { "D", 8 }, { "E", 9 }, { "F", 1 }, { "G", 8 }, { "H", 1 } })
          local width = canvas:RowWidth(14)
          draw(width)
          canvas:BeginDrag(canvas.byName.C)
          draw(width)
          local slots = canvas:dragSlots()
          local shared = false
          for i, spot in ipairs(slots) do
            for j, other in ipairs(slots) do
              shared = shared or (i ~= j and other.x == spot.x and other.y == spot.y and other.width ~= spot.width)
            end
          end
          assert.is_true(shared, "the bag has a corner two sizes share")
          for i, spot in ipairs(slots) do
            local to = indexAt(spot.x + 2, spot.y + 2)
            local first
            for _, other in ipairs(slots) do
              if other.x == spot.x and other.y == spot.y then
                first = first or other
              end
            end
            for _, between in ipairs(slots) do
              if between.index >= first.index and between.index <= to then
                assert.are.same({ first.x, first.y, first.width }, { between.x, between.y, between.width }, "place " .. i)
              end
            end
          end
        end)

        it("reaches every spot in random bags, and a pick-up never moves it", function()
          for seed = 1, 60 do
            math.randomseed(seed)
            canvas:SetColumnSource(function() return 2 + seed % 2, seed % 3 == 0 and "down" or "across", true, 2 end)
            local list = {}
            for i = 1, math.random(3, 9) do
              list[i] = { "S" .. string.format("%02d", i), ({ 1, 2, 3, 20, 25 })[math.random(1, 5)] }
            end
            sections(list)
            draw()
            local dragged = canvas.byName[list[math.random(1, #list)][1]]
            canvas:BeginDrag(dragged)
            draw()
            local start = canvas.drag.index
            local where = slot()
            assert.are.equal(start, indexAt(where[1] + 20, where[2] + 8), "picked up, seed " .. seed)
            local spots, reached = {}, 0
            for k = 1, #list do
              canvas:SetDragIndex(k)
              draw()
              spots[slot()[1] .. ":" .. slot()[2]] = slot()
            end
            for _, spot in pairs(spots) do
              canvas:SetDragIndex(indexAt(spot[1] + 3, spot[2] + 3))
              draw()
              assert.are.same(spot, slot(), "spot, seed " .. seed)
              reached = reached + 1
            end
            assert.is_true(reached > 0)
            canvas:SetDragIndex(indexAt(20, 100000))
            draw()
            canvas:EndDrag(false)
            draw()
          end
        end)
      end)

      -- Reported of the review: a section narrowing over a column of fewer cells hopped sideways, off the cursor.
      it("keeps the shape it was picked up in while held, taking its place's when it ends", function()
        canvas:SetColumnSource(function() return 3, "across", false, 2 end)
        sections({ { "A", 3 }, { "B", 1 }, { "C", 1 } })
        draw()
        local a = canvas.byName.A
        local wide, tall = a.frame:GetWidth(), a.frame:GetHeight()
        assert.are.equal(3 * STEP - style.GAP, wide)
        assert.are.equal(height(1), tall)
        canvas:BeginDrag(a)
        draw()
        canvas:SetDragIndex(3)
        draw()
        assert.are.equal(6 * STEP, slot()[1], "over the narrow third column")
        assert.are.same({ wide, tall }, { a.frame:GetWidth(), a.frame:GetHeight() })
        assert.are.equal(height(2), canvas.drag.height, "its room as tall as it will be there")
        canvas:EndDrag(true)
        draw()
        assert.are.same({ 2 * STEP - style.GAP, height(2) }, { a.frame:GetWidth(), a.frame:GetHeight() })
      end)

      it("keeps its height through a drag, so the scroll box never pulls it out from under the cursor", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        local before = draw().Height
        canvas:BeginDrag(canvas.byName.W)
        assert.are.equal(before, draw().Height)
        canvas:SetDragIndex(3)
        assert.are.equal(before, draw().Height, "Quest moved up, the bag no shorter")
        assert.are.equal(before, canvas.frame:GetHeight())
        canvas:EndDrag(true)
        assert.is_true(draw().Height < before, "shorter once it ends")
      end)

      it("lets its height go over the time it is told, to where the rows end", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        local before = draw().Height
        canvas:BeginDrag(canvas.byName.W)
        draw()
        canvas:SetDragIndex(3)
        draw()
        assert.are.equal(ROW, canvas:HeldHeightExtra(), "Quest went up a row")
        canvas:ReleaseHeight(0.2)
        draw()
        tween.driver:GetScript("OnUpdate")(tween.driver, 0.1)
        local partWay = draw().Height
        assert.is_true(partWay < before)
        finishTweens()
        local after = draw().Height
        assert.is_true(after < partWay)
        assert.are.equal(0, canvas:HeldHeightExtra())
        canvas:EndDrag(true)
        assert.are.equal(after, draw().Height)
      end)

      -- A drop can move the room and ask for the height in one frame, before any render has seen the room's new place.
      it("comes down to where the rows end after a room moved just before it was asked", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        local before = draw().Height
        canvas:BeginDrag(canvas.byName.W)
        draw()
        canvas:SetDragIndex(3)
        canvas:ReleaseHeight(0.2)
        assert.are.equal(before, draw().Height, "starts from what it held")
        tween.driver:GetScript("OnUpdate")(tween.driver, 0.1)
        local partWay = draw().Height
        assert.is_true(partWay < before)
        finishTweens()
        assert.are.equal(before - ROW, draw().Height)
      end)

      it("is down in the time it is told, rendered every step of the way", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        local before = draw().Height
        canvas:BeginDrag(canvas.byName.W)
        draw()
        canvas:SetDragIndex(3)
        draw()
        canvas:ReleaseHeight(0.2)
        draw()
        for _ = 1, 5 do
          local update = tween.driver:GetScript("OnUpdate")
          if update ~= nil then
            update(tween.driver, 0.05)
          end
          draw()
        end
        assert.are.equal(before - ROW, draw().Height)
      end)

      it("asks for no render when the height it holds is where the rows end", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "A", 1 }, { "B", 1 } })
        draw()
        canvas:BeginDrag(canvas.byName.A)
        draw()
        canvas:ReleaseHeight(0.2)
        draw()
        local real, asked = canvas.Invalidate, 0
        canvas.Invalidate = function(...)
          asked = asked + 1
          return real(...)
        end
        finishTweens()
        canvas.Invalidate = nil
        assert.are.equal(0, asked)
      end)

      it("lays it out once for a read that lands while it lands", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        draw()
        local w = canvas.byName.W
        canvas:BeginDrag(w)
        draw()
        canvas:ReleaseHeight(0.2)
        draw()
        local real, laidOut = canvas.LayoutSection, 0
        canvas.LayoutSection = function(self, section, ...)
          if section == w then
            laidOut = laidOut + 1
          end
          return real(self, section, ...)
        end
        sections({ { "Back", 1 }, { "W", 22 }, { "Quest", 1 } })
        draw()
        assert.are.equal(1, laidOut, "its new items placed")
        draw()
        canvas.LayoutSection = nil
        assert.are.equal(1, laidOut, "and left alone again")
      end)

      it("does not bounce when a read lands while it comes down", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        draw()
        canvas:BeginDrag(canvas.byName.W)
        draw()
        canvas:SetDragIndex(3)
        draw()
        canvas:ReleaseHeight(0.2)
        draw()
        tween.driver:GetScript("OnUpdate")(tween.driver, 0.05)
        draw()
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        local atTheRead = draw().Height
        if tween.driver and tween.driver:GetScript("OnUpdate") then
          tween.driver:GetScript("OnUpdate")(tween.driver, 0.05)
        end
        assert.is_true(draw().Height <= atTheRead)
      end)

      -- Its frame changes scale as it lands: laid out on each frame's new grid it would restyle every button, every frame.
      it("leaves the section alone while it lands", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        draw()
        local w = canvas.byName.W
        canvas:BeginDrag(w)
        draw()
        canvas:SetDragIndex(3)
        draw()
        canvas:ReleaseHeight(0.2)
        local real, laidOut = canvas.LayoutSection, 0
        canvas.LayoutSection = function(self, section, ...)
          if section == w then
            laidOut = laidOut + 1
          end
          return real(self, section, ...)
        end
        draw()
        tween.driver:GetScript("OnUpdate")(tween.driver, 0.1)
        draw()
        assert.are.equal(0, laidOut)
        canvas:EndDrag(true)
        draw()
        canvas.LayoutSection = nil
        assert.are.equal(1, laidOut, "once it is back")
      end)

      it("works its slots out again when its fill, wide sections or limit change, with no read", function()
        for _, source in ipairs({ { 2, "down", true, 2, 1 }, { 2, "across", false, 2, 12 }, { 2, "across", true, 5, 12 } }) do
          canvas:SetColumnSource(function() return 2, "across", true, 2 end)
          sections({ { "W", source[5] }, { "V", source[5] == 1 and 1 or 7 }, { "B", 1 }, { "C", 1 } })
          draw()
          canvas:BeginDrag(canvas.byName.C)
          draw()
          indexAt(10, 10)
          canvas:SetColumnSource(function() return source[1], source[2], source[3], source[4] end)
          canvas.heldCells = {}
          draw()
          for _, spot in ipairs(canvas:dragSlots()) do
            canvas:SetDragIndex(spot.index)
            draw()
            assert.are.same({ spot.x, spot.y }, slot(), source[2] .. " place " .. spot.index)
          end
          canvas:EndDrag(false)
          draw()
        end
      end)

      it("lets its height go when a read changes what its sections hold", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "Back", 1 }, { "W", 20 }, { "Quest", 1 } })
        local before = draw().Height
        canvas:BeginDrag(canvas.byName.W)
        draw()
        sections({ { "Back", 1 }, { "W", 1 }, { "Quest", 1 } })
        assert.is_true(draw().Height < before)
      end)

      it("works its slots out again when it lets go of the widths it holds", function()
        canvas:SetColumnSource(function() return 2, "across", true, 3 end)
        sections({ { "A", 9 }, { "B", 1 }, { "C", 1 } })
        draw()
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw()
        canvas:BeginDrag(canvas.byName.C)
        draw()
        indexAt(10, 10)
        canvas:ReleaseWidths()
        draw()
        canvas:SetDragIndex(indexAt(COLUMN + 5, 5))
        draw()
        assert.are.same({ COLUMN, 0 }, slot(), "A no longer spans")
      end)

      it("keeps the room's height for a report", function()
        canvas:SetColumnSource(function() return 2, "across", true, 2 end)
        sections({ { "A", 4 }, { "B", 1 } })
        draw()
        canvas:BeginDrag(canvas.byName.A)
        canvas.drag.height = 0
        draw()
        assert.are.equal(height(1), canvas.drag.height)
      end)

      it("never passes Recent Items or Free Space", function()
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } }, {
          recent = { item("0_50", "Recent Items") },
          free = { showAll = true, buttons = { { slotkey = "0_60", data = item("0_60", "Free Space") } } },
        })
        draw()
        assert.are.equal("Recent Items", names()[1])
        canvas:BeginDrag(canvas.byName.B)
        draw()
        moveTo(10, -100)
        canvas:EndDrag(true)
        local after = names()
        assert.are.same({ "Recent Items", "B", "A", "C" }, { after[1], after[2], after[3], after[4] })
        canvas:BeginDrag(canvas.byName.B)
        draw()
        moveTo(COLUMN + 10, 100000)
        canvas:EndDrag(true)
        after = names()
        assert.are.equal("B", after[#after - 1], "before Free Space")
      end)

      it("works its slots out again when a read changes what its sections hold", function()
        canvas:BeginDrag(canvas.byName.D)
        draw()
        indexAt(10, ROW + 10)
        sections({ { "A", 9 }, { "B", 9 }, { "C", 1 }, { "D", 1 } })
        draw()
        local tall = canvas.byName.A.height + SPACING
        assert.is_true(tall > ROW)
        canvas:SetDragIndex(indexAt(10, tall + 5))
        draw()
        assert.are.equal(tall, slot()[2])
        canvas:SetDragIndex(indexAt(10, ROW + 5))
        draw()
        assert.are.same({ 0, 0 }, slot(), "where the second row was is the first row's now")
      end)

      it("works its slots out again when its columns change, with no read", function()
        canvas:BeginDrag(canvas.byName.D)
        draw()
        indexAt(10, 10)
        columns(3, "across")
        draw()
        canvas:SetDragIndex(indexAt(3 * STEP + 5, 5))
        draw()
        assert.are.same({ 3 * STEP, 0 }, slot(), "beside A, in a narrower column")
      end)

      it("works its slots out once, however often the cursor moves, asked before its first render too", function()
        canvas:BeginDrag(canvas.byName.D)
        indexAt(10, 10)
        draw()
        local real, measured = canvas.MeasureSection, 0
        canvas.MeasureSection = function(...)
          measured = measured + 1
          return real(...)
        end
        indexAt(COLUMN + 10, 10)
        indexAt(10, ROW + 10)
        canvas.MeasureSection = nil
        assert.are.equal(0, measured)
      end)

      -- The hard rule holds with the room in any place, in both fills: rows line up and nothing overlaps.
      it("keeps every row on its line with the room anywhere, its slot where it said, across random bags", function()
        for seed = 1, 40 do
          math.randomseed(seed)
          local fill = seed % 2 == 0 and "across" or "down"
          canvas:SetColumnSource(function() return 2 + seed % 3, fill, seed % 4 ~= 0, 2, false, seed % 5 < 2 end)
          local list = {}
          for i = 1, math.random(2, 12) do list[i] = { "S" .. string.format("%02d", i), math.random(1, 30) } end
          sections(list)
          draw()
          local dragged = canvas.byName[list[math.random(1, #list)][1]]
          canvas:BeginDrag(dragged)
          draw()
          for k = 1, #list do
            canvas:SetDragIndex(k)
            draw()
            local rx, ry = canvas:GetDragSlotX(), canvas:GetDragSlotY()
            local seen = {}
            seen[rx .. ":" .. ry] = true
            for _, s in ipairs(canvas.order) do
              if s ~= dragged then
                local key = s.x .. ":" .. s.y
                assert.is_nil(seen[key], "two in one place, seed " .. seed)
                seen[key] = true
              end
            end
            -- The cursor on the slot sends it to a place with that slot.
            local to = indexAt(rx + 2, ry + 2)
            canvas:SetDragIndex(to)
            draw()
            assert.are.same({ rx, ry }, { canvas:GetDragSlotX(), canvas:GetDragSlotY() }, "seed " .. seed .. " place " .. k)
          end
          canvas:EndDrag(false)
          draw()
        end
      end)

      it("still reads a height in one column", function()
        columns(1, "across")
        draw()
        canvas:BeginDrag(canvas.byName.C)
        draw()
        assert.are.equal(1, indexAt(0, 0))
        canvas:EndDrag(false)
      end)
    end)

    describe("what moves", function()
      it("keeps a dragged section's place in its column, the others staying put", function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw()
        assert.is_not_nil(canvas.grid)
        canvas:BeginDrag(canvas.byName.B)
        draw()
        assert.are.same({ 4 * STEP, 0 }, { canvas:GetDragSlotX(), canvas:GetDragSlotY() })
        assert.are.same({ 0, 0 }, place("A"))
        assert.are.same({ 0, height(1) + SPACING }, place("C"))
        canvas:EndDrag(false)
        draw()
        assert.are.same({ 4 * STEP, 0 }, place("B"))
      end)

      it("lands a drag at the left in one column", function()
        sections({ { "A", 1 }, { "B", 1 } })
        draw()
        assert.are.equal(0, canvas.byName.B.x)
      end)

      it("closes up over a section held out, and keeps its room while it flies back", function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw()
        local b = canvas.byName.B
        canvas:HoldOut(b)
        draw()
        assert.are.equal(4 * STEP, canvas.byName.C.x, "C takes B's place")
        canvas:Returning(b)
        draw()
        assert.are.equal(4 * STEP, b.x)
        assert.are.equal(0, canvas.byName.C.x)
        canvas:Return(b)
        assert.are.same({ canvas.frame, 4 * STEP, 0 }, { at(b.frame) })
      end)

      it("closes up over a section leaving", function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        canvas:MarkLeaving("A", 3)
        draw()
        assert.is_false(canvas.byName.A.frame:IsShown())
        assert.are.same({ 0, 0 }, place("B"))
        assert.are.same({ 4 * STEP, 0 }, place("C"))
      end)
    end)

    describe("how wide it needs to be", function()
      it("needs its columns' cells, at most its largest section's in each", function()
        columns(2, "across")
        sections({ { "A", 3 }, { "B", 1 } })
        draw()
        assert.are.equal(6, canvas:Widest(canvas:RowWidth(12)))
      end)

      it("never needs so little its columns would go", function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 } })
        draw()
        assert.are.equal(4, canvas:Widest(canvas:RowWidth(12)))
      end)

      it("needs what Recent Items holds, at the full width", function()
        columns(2, "across")
        local recent = {}
        for i = 1, 7 do recent[i] = item("0_9" .. i, "Recent Items") end
        sections({ { "A", 1 }, { "B", 1 } }, { recent = recent })
        draw()
        assert.are.equal(7, canvas:Widest(canvas:RowWidth(12)))
      end)

      it("needs its largest section's at one column", function()
        sections({ { "A", 3 }, { "B", 1 } })
        draw()
        assert.are.equal(3, canvas:Widest(canvas:RowWidth(12)))
        assert.are.equal(3, canvas:Widest())
      end)
    end)

    -- Asked, of sections side by side running together: "let's have an option for 'leave a gap between sections' which keeps
    -- things 1 icon grid apart", in each bag's layout, off by default. One empty cell of the icon grid stands between two
    -- sections side by side, so every icon stays on the bag's one grid.
    describe("a gap between sections", function()
      local function apart(count, fill, wide, rows)
        canvas:SetColumnSource(function() return count, fill, wide, rows, false, true end)
      end

      local function widthOf(name)
        return canvas.byName[name].frame:GetWidth()
      end

      it("leaves one empty cell between columns, the spare cells in the first", function()
        apart(2, "across")
        sections({ { "A", 8 }, { "B", 8 } })
        local result = draw()
        assert.are.same({ 4, 3 }, canvas.grid.split, "eight cells less the one between")
        assert.are.same({ 0, 0 }, place("A"))
        assert.are.same({ 5 * STEP, 0 }, place("B"), "a cell further on than without it")
        assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
        assert.are.equal(3 * STEP - style.GAP, widthOf("B"))
        local _, x, y = at(buttons["0_12"].frame)
        assert.are.same({ 0, -STEP }, { x, y }, "B's fourth item starts its second row")
        assert.are.equal(height(3), result.Height)
      end)

      it("keeps every icon on the bag's one grid", function()
        apart(3, "across")
        sections({ { "A", 3 }, { "B", 5 }, { "C", 2 } })
        draw()
        for _, name in ipairs({ "A", "B", "C" }) do
          local x = place(name)[1]
          for _, entry in ipairs(canvas.byName[name].entries) do
            local _, ix = at(entry.item.frame)
            assert.are.equal(0, (x + ix) % STEP, name)
          end
        end
      end)

      it("shows fewer columns where the gaps leave no room for them", function()
        apart(4, "across")
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 } })
        draw()
        assert.are.same({ 2, 2, 2 }, canvas.grid.split, "four columns of two need eleven cells")
        assert.are.same({ { 0, 0 }, { 3 * STEP, 0 }, { 6 * STEP, 0 }, { 0, height(1) + SPACING } },
          { place("A"), place("B"), place("C"), place("D") })
        apart(2, "across")
        draw(canvas:RowWidth(4))
        assert.is_nil(canvas.grid, "two columns of two and a gap need five cells")
      end)

      it("fills top to bottom with the same gap", function()
        apart(2, "down")
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 }, { "D", 1 } })
        draw()
        local row = height(1) + SPACING
        assert.are.same({ { 0, 0 }, { 0, row }, { 5 * STEP, 0 }, { 5 * STEP, row } },
          { place("A"), place("B"), place("C"), place("D") })
      end)

      it("gives a wide section the cells between the columns it spans", function()
        apart(2, "across", true, 4)
        sections({ { "A", 16 }, { "B", 1 }, { "C", 1 } })
        draw()
        assert.are.equal(style.GRID_WIDTH, widthOf("A"), "the whole row, the gap's cell too")
        assert.are.same({ 0, height(2) + SPACING }, place("B"))
        assert.are.same({ 5 * STEP, height(2) + SPACING }, place("C"))
        apart(3, "across", true, 4)
        canvas:ReleaseWidths()
        sections({ { "A", 9 }, { "B", 1 } })
        draw()
        assert.are.equal(5 * STEP - style.GAP, widthOf("A"), "two columns of two and the cell between them")
        assert.are.same({ 6 * STEP, 0 }, place("B"))
        assert.are.equal(2 * STEP - style.GAP, widthOf("B"))
      end)

      it("lays out again with or without it, nothing read", function()
        local on = false
        canvas:SetColumnSource(function() return 2, "across", false, 2, false, on end)
        sections({ { "A", 1 }, { "B", 1 } })
        draw()
        assert.are.same({ 4 * STEP, 0 }, place("B"))
        on = true
        draw()
        assert.are.same({ 5 * STEP, 0 }, place("B"))
        on = false
        draw()
        assert.are.same({ 4 * STEP, 0 }, place("B"))
      end)

      it("needs its columns' cells and the ones between them", function()
        apart(2, "across")
        sections({ { "A", 3 }, { "B", 1 } })
        draw()
        assert.are.equal(7, canvas:Widest(canvas:RowWidth(12)))
        sections({ { "A", 1 }, { "B", 1 } })
        draw()
        assert.are.equal(5, canvas:Widest(canvas:RowWidth(12)), "never so few its columns would go")
      end)

      it("needs no more than a section spanning columns takes with the cell between them", function()
        apart(3, "across", true, 2)
        sections({ { "A", 7 }, { "B", 1 } })
        draw(canvas:RowWidth(12))
        assert.are.equal((4 + 1 + 3) * STEP - style.GAP, widthOf("A"), "two columns and the cell between them")
        local needs = canvas:Widest(canvas:RowWidth(12))
        assert.are.equal(11, needs, "columns of three: seven in three, the cell between and three")
        canvas:ReleaseWidths()
        draw(canvas:RowWidth(needs))
        assert.are.equal(7 * STEP - style.GAP, widthOf("A"))
        assert.are.same({ 8 * STEP, 0 }, place("B"), "still beside it")
      end)

      -- Its drag works out where each place stands for the gap it lays out with.
      it("works its drag's places out again when the gap changes", function()
        local on = false
        canvas:SetColumnSource(function() return 2, "across", false, 2, false, on end)
        sections({ { "A", 1 }, { "B", 1 }, { "C", 1 } })
        draw()
        canvas:BeginDrag(canvas.byName.C)
        draw()
        assert.are.equal(4 * STEP, canvas:dragSlots()[2].x)
        on = true
        draw()
        assert.are.equal(5 * STEP, canvas:dragSlots()[2].x)
        canvas:EndDrag(false)
      end)

      -- Whatever the bag holds: every icon on one grid, one empty cell at least between sections side by side, rows on one line.
      it("keeps a cell between sections side by side, across random bags", function()
        for seed = 1, 60 do
          math.randomseed(seed)
          local count, fill = math.random(2, 4), seed % 2 == 0 and "across" or "down"
          local wide, cells = seed % 3 ~= 0, math.random(4, 16)
          apart(count, fill, wide, math.random(2, 3))
          local list = {}
          for i = 1, math.random(1, 14) do
            list[i] = { "S" .. string.format("%02d", i), math.random() < 0.3 and math.random(9, 40) or math.random(1, 8) }
          end
          canvas:Settle()
          sections(list)
          draw(canvas:RowWidth(cells))
          local lines = {}
          for _, s in ipairs(canvas.order) do
            assert.are.equal(0, s.x % STEP, "on the grid, seed " .. seed)
            lines[s.y] = lines[s.y] or {}
            table.insert(lines[s.y], s)
          end
          for _, line in pairs(lines) do
            table.sort(line, function(a, b) return a.x < b.x end)
            for i, s in ipairs(line) do
              local right = s.x + s.frame:GetWidth()
              assert.is_true(right <= canvas:RowWidth(cells) + 0.5, "inside the width, seed " .. seed)
              local nextOne = line[i + 1]
              if nextOne ~= nil and canvas.grid ~= nil then
                assert.is_true(nextOne.x - right >= STEP + style.GAP - 0.5, "a cell between, seed " .. seed)
              end
            end
          end
        end
      end)

      describe("compact", function()
        local function compact(opts)
          opts = opts or {}
          canvas:SetColumnSource(function()
            return opts.columns or 2, "across", opts.span ~= false, opts.rows or 2, true, opts.gap ~= false
          end)
        end

        it("stands sections side by side a cell apart, each as far left as that leaves it", function()
          compact()
          sections({ { "A", 4 }, { "B", 1 }, { "C", 1 } })
          draw()
          assert.are.same({ 0, 0 }, place("A"))
          assert.are.same({ 5 * STEP, 0 }, place("B"))
          assert.are.same({ 7 * STEP, 0 }, place("C"))
        end)

        it("takes a narrower shape beside a taller section, a cell apart", function()
          compact({ span = false })
          sections({ { "A", 16 }, { "B", 4 } })
          draw()
          assert.are.equal(4 * STEP - style.GAP, widthOf("A"))
          assert.are.same({ 5 * STEP, 0 }, place("B"), "past the cell beside A")
          assert.are.equal(2 * STEP - style.GAP, widthOf("B"), "two rows of two end higher than four under A")
        end)

        it("stands a section that does not fit beside another under it", function()
          compact({ span = false })
          local long = string.rep("x", 25)
          sections({ { "A", 4 }, { long, 4 } })
          draw()
          assert.are.same({ 0, height(1) + SPACING }, place(long), "its name needs four cells, and three are past the gap")
        end)

        -- Found by the bug review: drawn again while it shows, each section keeps its cells and only finds its row
        -- (compactLayout's held places), which must keep the cell beside it clear too.
        it("keeps a cell between sections drawn again while it shows, across random bags", function()
          parent:Show()
          canvas.frame:Show()
          local function blockOf(s)
            local where = place(s.name)
            return { name = s.name, start = where[1] / STEP, cells = (s.frame:GetWidth() + style.GAP) / STEP,
              top = where[2], height = s.height }
          end
          for seed = 1, 300 do
            math.randomseed(seed)
            local count, wide, rows = math.random(2, 4), math.random() < 0.5, math.random(2, 3)
            canvas:SetColumnSource(function() return count, "across", wide, rows, true, true end)
            local list = {}
            for i = 1, math.random(2, 9) do
              list[i] = { "S" .. i .. string.rep("n", math.random(0, 20)), math.random(1, 18) }
            end
            canvas:Settle()
            canvas:ReleaseWidths()
            sections(list)
            local cells = math.random(4, 16)
            draw(canvas:RowWidth(cells))
            draw(canvas:RowWidth(cells))
            local blocks = {}
            for _, s in ipairs(canvas.order) do table.insert(blocks, blockOf(s)) end
            for i, a in ipairs(blocks) do
              for j = i + 1, #blocks do
                local b = blocks[j]
                local beside = a.top < b.top + b.height + SPACING and b.top < a.top + a.height + SPACING
                assert.is_false(beside and a.start < b.start + b.cells + 1 and b.start < a.start + a.cells + 1,
                  a.name .. " and " .. b.name .. " closer than a cell, seed " .. seed)
              end
            end
          end
        end)

        it("packs afresh when the gap changes while it shows", function()
          parent:Show()
          canvas.frame:Show()
          compact({ gap = false })
          sections({ { "A", 4 }, { "B", 1 }, { "C", 1 } })
          draw()
          assert.are.same({ 4 * STEP, 0 }, place("B"))
          compact()
          draw()
          assert.are.same({ 5 * STEP, 0 }, place("B"))
          assert.are.same({ 7 * STEP, 0 }, place("C"))
        end)
      end)
    end)

    -- A small panel sits at the first grid step from the width the player chose where no name is cut (next.md §14g).
    -- Asked: "always have the bag width sit at the minimum step ... such that no text is truncated in bag title or
    -- section title". A name with its count takes the title's place, its text, the gap and the count: here
    -- 2 + 6 a letter + 8 + 6 a digit. A column of k cells has k * 50 - 6 for it.
    describe("the cells every name needs", function()
      local LONG17 = string.rep("n", 17)

      local function spanning(count, fill, wide)
        canvas:SetColumnSource(function() return count, fill, wide, 2 end)
      end

      local function compactSource()
        canvas:SetColumnSource(function() return 2, "across", true, 2, true end)
      end

      -- measured gives a section's title a width of its own, as the client measures its font.
      local function measured(name, width)
        canvas.byName[name].title.GetStringWidth = function() return width end
      end

      local function cutAt(cells)
        draw(canvas:RowWidth(cells))
        local cut = {}
        for _, section in ipairs(canvas.order) do
          if section.titleCut then table.insert(cut, section.name) end
        end
        return cut
      end

      it("gives every section the whole row at one column", function()
        sections({ { "Item Enhancement", 2 } })
        draw()
        -- 2 + 96 + 8 + 6: more than two cells' 94, within three cells' 144.
        assert.are.equal(3, canvas:NameCells(canvas:RowWidth(1), 20))
        assert.are.equal(4, canvas:NameCells(canvas:RowWidth(4), 20), "from the cells it starts at")
        assert.are.equal(2, canvas:NameCells(canvas:RowWidth(2) + 30, 20), "the width it starts at holds it")
      end)

      it("finds the reported bag's: three cells in one column, six in two from four or five", function()
        columns(2, "across")
        sections({ { "Consumable", 1 }, { "Miscellaneous", 2 }, { "Trade Goods", 2 }, { "Quest", 1 } },
          { free = { showAll = false, buttons = { { slotkey = "5_1", count = 30 } } } })
        draw()
        measured("Miscellaneous", 100)
        assert.are.equal(3, canvas:NameCells(canvas:RowWidth(2), 20))
        assert.are.equal(3, canvas:NameCells(canvas:RowWidth(3), 20))
        assert.are.equal(6, canvas:NameCells(canvas:RowWidth(4), 20), "not two columns of two")
        assert.are.equal(6, canvas:NameCells(canvas:RowWidth(5), 20), "nor three and two")
        assert.are.same({ "Miscellaneous" }, cutAt(4))
        assert.are.same({ "Miscellaneous" }, cutAt(5))
        assert.are.same({}, cutAt(6))
        assert.are.same({}, cutAt(3))
      end)

      it("gives a section spanning its columns the cells it spans", function()
        local A = string.rep("a", 30)
        spanning(2, "across", true)
        sections({ { A, 6 }, { "B", 1 } })
        draw()
        -- 2 + 180 + 8 + 6 = 196: more than a column of four.
        assert.are.equal(8, canvas:NameCells(canvas:RowWidth(8), 20), "spanning both columns of four")
        spanning(2, "across", false)
        assert.are.equal(9, canvas:NameCells(canvas:RowWidth(8), 20), "with wide sections off, a column of five")
      end)

      it("gives each section the column it lands in, filling down", function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 }, { LONG17, 1 } })
        draw()
        assert.are.equal(5, canvas:NameCells(canvas:RowWidth(5), 20), "across: under A, in the column of three")
        columns(2, "down")
        assert.are.equal(6, canvas:NameCells(canvas:RowWidth(5), 20), "down: beside A and B, in the column of two")
        assert.are.same({ LONG17 }, cutAt(5))
        assert.are.same({}, cutAt(6))
      end)

      it("gives a compact section the cells its name needs within the row, with what its theme keeps after it", function()
        compactSource()
        sections({ { LONG17, 1 }, { "B", 1 } })
        draw()
        -- 118 and the gap: three steps of 50.
        assert.are.equal(3, canvas:NameCells(canvas:RowWidth(2), 20))
        measured(LONG17, 124)
        assert.are.equal(3, canvas:NameCells(canvas:RowWidth(2), 20), "140 and the gap")
        assert.are.same({ LONG17 }, cutAt(2))
        assert.are.same({}, cutAt(3))
        -- What the theme keeps after a name (an end cap) is kept clear of it too, as compactTextCells keeps it.
        override(style.Theme.Sections, "Compact", { TextEnd = 10 })
        assert.are.equal(4, canvas:NameCells(canvas:RowWidth(2), 20), "and ten more")
      end)

      it("gives Recent Items and Free Space the whole row in columns", function()
        columns(2, "across")
        sections({ { "A", 1 }, { "B", 1 } }, { recent = { item("0_91", "Recent Items") } })
        draw()
        measured("Recent Items", 150)
        assert.are.equal(4, canvas:NameCells(canvas:RowWidth(3), 20), "the whole row of four")
        measured("Recent Items", 6)
        measured("A", 150)
        assert.are.equal(7, canvas:NameCells(canvas:RowWidth(3), 20), "a category: a column of four")
      end)

      -- A font string keeps the width it was cut to, and measures that (next-themes-art.md §14).
      it("measures a name cut short by the whole width it had", function()
        local LONG = string.rep("x", 40)
        columns(2, "across")
        sections({ { LONG, 1 }, { "B", 1 } })
        local s = canvas.byName[LONG]
        s.title.GetStringWidth = function(self)
          local cut = self._width
          if cut ~= nil and cut > 0 and cut < 240 then return cut end
          return 240
        end
        draw(canvas:RowWidth(8))
        assert.is_true(s.titleCut)
        assert.is_true(s.title:GetStringWidth() < 240, "it measures its cut")
        -- 2 + 240 + 8 + 6 = 256: a first column of six.
        assert.are.equal(11, canvas:NameCells(canvas:RowWidth(8), 20))
        assert.is_true(s.titleCut, "and stays cut")
      end)

      it("leaves out a section waiting in a dock or leaving, not one flying back", function()
        columns(2, "across")
        sections({ { LONG17, 1 }, { "B", 1 } })
        draw()
        local s = canvas.byName[LONG17]
        assert.are.equal(5, canvas:NameCells(canvas:RowWidth(4), 20))
        canvas:HoldOut(s)
        assert.are.equal(4, canvas:NameCells(canvas:RowWidth(4), 20), "in a dock")
        canvas:Returning(s)
        assert.are.equal(5, canvas:NameCells(canvas:RowWidth(4), 20), "flying back")
        canvas:Return(s)
        canvas:MarkLeaving(LONG17)
        assert.are.equal(4, canvas:NameCells(canvas:RowWidth(4), 20), "leaving")
      end)

      it("says none when no row up to the most it may take holds a name", function()
        sections({ { "A", 1 } })
        draw()
        measured("A", 2000)
        assert.is_nil(canvas:NameCells(canvas:RowWidth(2), 10))
      end)

      -- A panel's frame stands on whole pixels, and can draw a whole row short of the row's own width (RowWidth).
      it("takes what a whole row may be drawn short of, not a column, which is whole cells", function()
        sections({ { "A", 1 } })
        draw()
        measured("A", 128)
        assert.are.equal(3, canvas:NameCells(canvas:RowWidth(2), 20), "exactly three cells' 144")
        assert.are.equal(4, canvas:NameCells(canvas:RowWidth(2), 20, 1.5), "a pixel and a half short of it")
        columns(2, "across")
        assert.are.equal(5, canvas:NameCells(canvas:RowWidth(2), 20, 1.5), "a first column of three, whole")
      end)

      it("measures each name and count once, however many rows it tries", function()
        sections({ { "A", 1 }, { "B", 1 } })
        draw()
        local calls = 0
        for _, name in ipairs({ "A", "B" }) do
          local s = canvas.byName[name]
          for _, text in ipairs({ s.title, s.count }) do
            local measure = text.GetStringWidth
            text.GetStringWidth = function(self)
              calls = calls + 1
              return name == "A" and text == s.title and 2000 or measure(self)
            end
          end
        end
        assert.is_nil(canvas:NameCells(canvas:RowWidth(1), 12))
        assert.are.equal(4, calls)
      end)

      it("changes nothing it lays out with", function()
        compactSource()
        sections({ { LONG17, 3 }, { "B", 1 }, { "C", 5 } }, { recent = { item("0_91", "Recent Items") } })
        draw(canvas:RowWidth(8))
        local function state()
          local out = { grid = canvas.grid, places = canvas.columnPlaces, heldFor = canvas.heldPlacesFor, held = {} }
          for name, kept in pairs(canvas.heldPlaces) do out.held[name] = { kept.start, kept.cells } end
          for _, s in ipairs(canvas.order) do
            out[s.name] = { s.width, s.givenWidth, s.layoutWidth, s.gridCells, s.titleCut, s.titleWhole, s.x, s.y,
              s.height, s.title:GetWidth(), s.title:GetText() }
          end
          return out
        end
        local before = state()
        for _, name in ipairs({ "LayoutSection", "renderColumns", "compactLayout", "placeTitleRow", "compactPlaces" }) do
          spy.on(canvas, name)
        end
        for _, source in ipairs({ compactSource, function() columns(2, "down") end }) do
          source()
          for cells = 1, 12 do canvas:NameCells(canvas:RowWidth(cells), 20) end
        end
        compactSource()
        assert.are.same(before, state())
        for _, name in ipairs({ "LayoutSection", "renderColumns", "compactLayout", "placeTitleRow", "compactPlaces" }) do
          assert.spy(canvas[name]).was_not.called()
        end
        assert.is_nil(canvas.drag)
      end)

      -- What it says is what a layout at that width cuts: the first width with no name cut.
      it("agrees with what the layout cuts, across random bags", function()
        for seed = 1, 150 do
          math.randomseed(seed)
          local list = {}
          for i = 1, math.random(1, 6) do
            list[i] = { "S" .. i .. string.rep("w", math.random(0, 30)), math.random(1, 12) }
          end
          local count, fill = math.random(1, 4), math.random() < 0.5 and "across" or "down"
          local wide, compact, rows = math.random() < 0.5, math.random() < 0.3, math.random(2, 3)
          -- From the seed, so every bag stays the one it was without the gap.
          local apart = seed % 3 == 0
          canvas:SetColumnSource(function() return count, fill, wide, rows, compact, apart end)
          canvas:Settle()
          sections(list, { recent = math.random() < 0.3 and { item("0_99", "Recent Items") } or nil })
          local from = math.random(1, 6)
          local said = canvas:NameCells(canvas:RowWidth(from), 16)
          local first
          for cells = from, 16 do
            if #cutAt(cells) == 0 then
              first = cells
              break
            end
          end
          assert.are.equal(first, said, "seed " .. seed)
        end
      end)

      -- The sum both titleFits and compactTextCells take: the title's place, its whole name, the gap, the count, in whole
      -- pixels on the canvas's grid.
      it("works a name's room out on the grid it is drawn on, as it always did", function()
        local layout = dofile("spec/helpers/layout.lua")
        local undo = layout.UseScreen(3396, 1362, 0.65)
        parent:SetParent(UIParent)
        finally(function()
          parent:SetParent(nil)
          undo()
        end)
        local pixel, S = addon:GetModule("NextPixel"), style.Theme.Sections
        compactSource()
        sections({ { "A", 1 }, { "B", 1 } })
        draw(canvas:RowWidth(8))
        local frame, s = canvas.frame, canvas.byName.A
        local grid = canvas:ColumnSplit(canvas:RowWidth(8))
        local cellWidth, cellGap = canvas:gridLengths(frame, grid.cells)
        local step = cellWidth + cellGap
        for _, textEnd in ipairs({ 0, 4, 16 }) do
          override(S, "Compact", { TextEnd = textEnd })
          for _, width in ipairs({ 0, 1, 37.4, 88, 94, 100.5, 300 }) do
            for _, n in ipairs({ "1", "12", "123" }) do
              s.title.GetStringWidth = function() return width end
              s.count:SetText(n)
              local text = pixel:Snap(frame, S.Title.X) + pixel:Ceil(frame, width) + pixel:Snap(frame, S.CountGap)
                + pixel:Ceil(frame, s.count:GetStringWidth())
              assert.are.equal(math.min(grid.cells, math.ceil((text + pixel:Snap(frame, textEnd) + cellGap) / step - 1e-6)),
                canvas:compactTextCells(grid, s, step, cellGap))
              for _, given in ipairs({ 90.3, 140, 200.9 }) do
                s.givenWidth = given
                assert.are.equal(text <= pixel:Floor(frame, given) + 1e-6, canvas:titleFits(s))
              end
            end
          end
        end
      end)
    end)
  end)

  describe("leading frames", function()
    it("lays them out first, centered, as tall as they say, the sections below them", function()
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
      local one, two = CreateFrame("Frame", nil, canvas.frame), CreateFrame("Frame", nil, canvas.frame)
      one:SetSize(100, 50)
      two:SetSize(style.GRID_WIDTH, 30)
      local widths = {}
      canvas:SetLead(function(width)
        table.insert(widths, width)
        return { { frame = one, height = 50 }, { frame = two, height = 30 } }
      end)
      local result = draw()
      assert.are.same({ style.GRID_WIDTH }, widths)
      assert.are.same({ canvas.frame, (style.GRID_WIDTH - 100) / 2, 0 }, { at(one) })
      assert.are.same({ canvas.frame, 0, -(50 + style.SECTION_SPACING) }, { at(two) })
      local _, _, sy = at(canvas.byName.A.frame)
      assert.are.equal(-(50 + 30 + 2 * style.SECTION_SPACING), sy)
      assert.are.equal(50 + 30 + 2 * style.SECTION_SPACING + canvas.byName.A.height, result.Height)
    end)

    it("slides what is below one that goes", function()
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
      local one, two = CreateFrame("Frame", nil, canvas.frame), CreateFrame("Frame", nil, canvas.frame)
      one:SetSize(style.GRID_WIDTH, 50)
      two:SetSize(style.GRID_WIDTH, 30)
      local leads = { { frame = one, height = 50 }, { frame = two, height = 30 } }
      canvas:SetLead(function() return leads end)
      parent:Show()
      canvas.frame:Show()
      draw()
      draw()
      table.remove(leads, 1)
      draw()
      local _, y0, _, y1 = motion:GetMove(two)
      assert.are.same({ -(50 + style.SECTION_SPACING), 0 }, { y0, y1 })
      assert.is_not_nil(motion:GetMove(canvas.byName.A.frame))
    end)
  end)

  describe("section headers", function()
    it("gives each section a header across its title row that passes drags and clicks to its handler", function()
      local seen = {}
      canvas:SetHeaderHandler({
        OnHeaderDragStart = function(_, section) table.insert(seen, { "start", section.name }) end,
        OnHeaderDragStop = function(_, section) table.insert(seen, { "stop", section.name }) end,
        OnHeaderClick = function(_, ctx, section, button)
          assert.is_not_nil(ctx)
          table.insert(seen, { "click", section.name, button })
        end,
        OnHeaderReceiveDrag = function(_, ctx, section)
          assert.is_not_nil(ctx)
          table.insert(seen, { "drop", section.name })
        end,
      })
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
      draw()
      local header = canvas.order[1].header
      assert.are.same({ "TOPLEFT", canvas.order[1].inner, "TOPLEFT", 0, 0 }, { header:GetPoint(1) })
      assert.are.equal(style.SECTION_HEADER, header:GetHeight())
      assert.are.same({ "LeftButton" }, header._registeredDrags)
      header:GetScript("OnDragStart")(header)
      header:GetScript("OnDragStop")(header)
      header:GetScript("OnClick")(header, "RightButton")
      header:GetScript("OnReceiveDrag")(header)
      assert.are.same({ { "start", "A" }, { "stop", "A" }, { "click", "A", "RightButton" }, { "drop", "A" } }, seen)
    end)
  end)

  -- A Next theme (next-themes.md): everything the canvas draws comes from it, and a theme applied
  -- while sections are out restyles them.
  describe("a section's header art", function()
    it("keeps its end cap's shape in a narrower section: the fill's pieces", function()
      override(style.Theme.Sections, "Header", { Pieces = "Horizontal", Texture = "Glow", Color = "Gold", Height = 20,
        Begin = { TexCoords = { 0, 0.0625, 0, 1 }, Size = 20 }, Middle = { TexCoords = { 0.0625, 1, 0, 1 } } })
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
      draw()
      canvas:ApplyStyle(context:New("spec"))
      local fill = canvas.byName.A.rowFill
      assert.are.equal(20, fill.Begin:GetWidth())
      assert.is_true(fill.Begin:IsShown())
      assert.is_true(canvas.byName.A.row:IsShown())
      local _, relative = canvas.byName.A.row:GetPoint(1)
      assert.are.equal(fill.Begin, relative)
    end)

    it("draws no art for a theme without any, and hides its cap too", function()
      override(style.Theme.Sections, "Header", { Pieces = "Horizontal", Texture = "Glow", Color = "Gold", Height = 20,
        Begin = { Size = 20 } })
      bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A") } }))
      draw()
      canvas:ApplyStyle(context:New("spec"))
      override(style.Theme.Sections, "Header", false)
      canvas:ApplyStyle(context:New("spec"))
      assert.is_false(canvas.byName.A.row:IsShown())
      assert.is_false(canvas.byName.A.rowFill.Begin:IsShown())
    end)
  end)

  describe("a theme", function()
    after_each(function()
      UseNextTheme(nil)
    end)

    local function sections()
      bind(data({ recent = { item("0_9", "Recent Items") }, categories = { { name = "A" } },
        items = { item("0_1", "A"), item("0_2", "A") }, free = { buttons = {} } }))
      draw()
    end

    it("lays rows out with its icons, gaps, headers and spacing, read as it draws", function()
      sections()
      UseNextTheme({ Layout = { Icon = 30, Gap = 2, SectionHeader = 18, SectionSpacing = 5 } })
      canvas:ApplyStyle(context:New("spec"))
      -- Hidden, it places at once (shown, Motion carries each button to its new place).
      parent:Hide()
      bind(data({ categories = { { name = "A" }, { name = "B" } },
        items = { item("0_1", "A"), item("0_2", "A"), item("0_3", "B") } }))
      draw(100)
      local perRow = math.floor((100 + 2) / 32)
      assert.are.equal(3, perRow)
      assert.are.same({ canvas.order[1].cells, 32, 0 }, { at(buttons["0_2"].frame) })
      assert.are.equal(30, buttons["0_1"].frame:GetWidth(), "its buttons at its icon size")
      assert.are.equal(18 + 30, canvas.order[1].height)
      assert.are.same({ canvas.frame, 0, -(18 + 30 + 5) }, { at(canvas.order[2].frame) })
      assert.are.same({ "TOPLEFT", canvas.order[1].inner, "TOPLEFT", 0, -18 }, { canvas.order[1].cells:GetPoint(1) })
      assert.are.equal(18, canvas.order[1].header:GetHeight())
    end)

    it("draws section titles and counts in its roles, by kind, moving them to new fonts", function()
      sections()
      local recent, category = canvas.byName["Recent Items"], canvas.byName.A
      UseNextTheme({
        Fonts = { Loud = { Size = 20, Color = "Gold" }, Small = { Size = 9, Color = "Muted" } },
        Sections = { TitleFont = "Loud", RecentFont = "Small", CountFont = "Small" },
      })
      canvas:ApplyStyle(context:New("spec"))
      assert.are.equal(style:Font("Loud"), category.title:GetFontObject())
      assert.are.equal(style:Font("Small"), recent.title:GetFontObject())
      assert.are.equal(style:Font("Small"), category.count:GetFontObject())
      bind(data({ recent = { item("0_9", "Recent Items") }, categories = { { name = "A" } },
        items = { item("0_1", "A") } }))
      assert.are.equal(style:Font("Small"), canvas.byName["Recent Items"].title:GetFontObject())
    end)

    it("draws the line after a title and the header's highlight in its colors, or none", function()
      sections()
      UseNextTheme({ Palette = { Rose = { 1, 0.4, 0.6, 1 } },
        Sections = { Line = { Color = "Rose", From = 0.8, To = 0.2, Size = 2 }, Highlight = false } })
      canvas:ApplyStyle(context:New("spec"))
      local section = canvas.byName.A
      local g = section.line._gradient
      assert.are.same({ 1, 0.4, 0.6, 0.8 }, { g.min.r, g.min.g, g.min.b, g.min.a })
      assert.are.equal(0.2, g.max.a)
      assert.are.equal(2, section.line:GetHeight())
      assert.is_true(section.line:IsShown())
      assert.is_false(section.highlight:IsShown())
      UseNextTheme({ Sections = { Line = false } })
      canvas:ApplyStyle(context:New("spec"))
      assert.is_false(section.line:IsShown())
      assert.is_true(section.highlight:IsShown())
      assert.are.equal(0.12, section.highlight._gradient.min.a)
    end)

    -- GW2_UI's bag section headers (GwBagHeaderTemplate, Inventory/SharedTemplates.xml): a 32-high row of
    -- bag\bag-sep.png behind the name, across the section (docs/next-gw2-theme.md, round two).
    it("draws a row of art behind the title row, across the section, and none after", function()
      sections()
      UseNextTheme({ Layout = { SectionHeader = 32 },
        Sections = { Header = { Texture = "Interface\\Spec\\sep.png", Color = "White", Alpha = 0.9 } } })
      canvas:ApplyStyle(context:New("spec"))
      draw()
      local s = canvas.byName.A
      assert.are.equal("Interface\\Spec\\sep.png", s.row:GetTexture())
      assert.are.equal(0.9, s.row:GetAlpha())
      assert.are.same({ "TOPLEFT", s.rowArea, "TOPLEFT", 0, 0 }, { s.row:GetPoint(1) })
      assert.are.same({ "BOTTOMRIGHT", s.rowArea, "BOTTOMRIGHT", 0, 0 }, { s.row:GetPoint(2) })
      assert.are.same({ "TOPLEFT", s.inner, "TOPLEFT", 0, 0 }, { s.rowArea:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", s.inner, "TOPRIGHT", 0, 0 }, { s.rowArea:GetPoint(2) })
      assert.are.equal(32, s.row:GetHeight())
      assert.are.equal("BACKGROUND", s.row:GetDrawLayer(), "behind the title, the count and the line")
      assert.is_true(s.row:IsShown())
      UseNextTheme(nil)
      canvas:ApplyStyle(context:New("spec"))
      assert.is_false(s.row:IsShown())
    end)

    -- Reported with the Make It So theme: a bar as tall as its row sat right on the first row of icons. Its art may be
    -- shorter than the row (Height), from its top, the cells still under the whole row.
    it("draws its row's art Height tall from the row's top, its cells still under the whole row", function()
      sections()
      UseNextTheme({ Layout = { SectionHeader = 28 },
        Sections = { Header = { Texture = "Interface\\Spec\\sep.png", Color = "White", Height = 20 } } })
      canvas:ApplyStyle(context:New("spec"))
      draw()
      local s = canvas.byName.A
      assert.are.equal(20, s.row:GetHeight())
      assert.are.equal(20, s.rowArea:GetHeight())
      assert.are.same({ "TOPLEFT", s.inner, "TOPLEFT", 0, 0 }, { s.rowArea:GetPoint(1) })
      assert.are.same({ "TOPLEFT", s.inner, "TOPLEFT", 0, -28 }, { s.cells:GetPoint(1) })
      assert.are.equal(28, s.header:GetHeight())
      UseNextTheme(nil)
      canvas:ApplyStyle(context:New("spec"))
    end)

    it("draws the line and the highlight in art when they name some, and colors after", function()
      sections()
      UseNextTheme({ Sections = {
        Line = { Texture = "Interface\\Spec\\line.png", Color = "White", Size = 4 },
        Highlight = { Texture = "Interface\\Spec\\glow.png", Color = "White", Alpha = 0.5 } } })
      canvas:ApplyStyle(context:New("spec"))
      local s = canvas.byName.A
      assert.are.equal("Interface\\Spec\\line.png", s.line:GetTexture())
      assert.is_nil(s.line._gradient)
      assert.are.equal(4, s.line:GetHeight())
      assert.are.equal("Interface\\Spec\\glow.png", s.highlight:GetTexture())
      assert.is_nil(s.highlight._gradient)
      assert.are.equal(0.5, s.highlight:GetAlpha())
      UseNextTheme(nil)
      canvas:ApplyStyle(context:New("spec"))
      assert.is_nil(s.line:GetTexture())
      assert.is_not_nil(s.line._gradient)
      assert.is_nil(s.highlight:GetTexture())
      assert.is_not_nil(s.highlight._gradient)
    end)

    -- Each by its top left, after the text before it (its width rounded up to a whole pixel), centered on
    -- the title by the fonts' heights (docs/next-pixel-perfect.md): never by a text's middle or right edge.
    it("places a section's title, count and line where it says", function()
      sections()
      UseNextTheme({ Sections = { Title = { X = 9, Y = -2 }, CountGap = 3, LineGap = 7 } })
      canvas:ApplyStyle(context:New("spec"))
      draw()
      local s = canvas.byName.A
      local _, titleHeight = s.title:GetFont()
      local _, countHeight = s.count:GetFont()
      local countX = 9 + math.ceil(s.title:GetStringWidth()) + 3
      assert.are.same({ "TOPLEFT", s.inner, "TOPLEFT", 9 + TEXT, -2 + TEXT }, { s.title:GetPoint(1) })
      assert.are.same({ "TOPLEFT", s.inner, "TOPLEFT", countX + TEXT, -2 - math.floor((titleHeight - countHeight) / 2) + TEXT },
        { s.count:GetPoint(1) })
      local lineX = countX + math.ceil(s.count:GetStringWidth()) + 7
      local lineY = -2 - math.floor((titleHeight - s.line:GetHeight()) / 2)
      assert.are.same({ "TOPLEFT", s.inner, "TOPLEFT", lineX, lineY }, { s.line:GetPoint(1) })
      assert.are.same({ "TOPRIGHT", s.inner, "TOPRIGHT", 0, lineY }, { s.line:GetPoint(2) })
    end)

    it("restyles the sections it keeps for later too", function()
      sections()
      bind(data({ categories = {}, items = {} }))
      draw()
      local pooled = canvas.pool[1]
      assert.is_not_nil(pooled)
      UseNextTheme({ Sections = { Line = false } })
      canvas:ApplyStyle(context:New("spec"))
      assert.is_false(pooled.line:IsShown())
    end)

    it("cascades with its ease, time and rise", function()
      UseNextTheme({ Motion = { Time = { Cascade = 1, Stagger = 0 }, Ease = { Cascade = "linear" }, Rise = 40 } })
      sections()
      canvas:Cascade(true)
      local update = tween.driver:GetScript("OnUpdate")
      update(tween.driver, 0.5)
      local s = canvas.order[1]
      assert.is_true(math.abs(s.frame:GetAlpha() - 0.5) < 1e-6, "linear")
      assert.is_true(math.abs(s.rise - 20) < 1e-6)
    end)
  end)

  it("ends its moves and cascades when it hides", function()
    bind(data({ categories = { { name = "A" } }, items = { item("0_1", "A"), item("0_2", "A") } }))
    draw()
    canvas:Cascade(true)
    bind(data({ categories = { { name = "A" } }, items = { item("0_2", "A") } }))
    draw()
    canvas.frame:GetScript("OnHide")(canvas.frame)
    assert.is_nil(motion:GetMove(buttons["0_2"].frame))
    assert.are.equal(1, canvas.order[1].frame:GetAlpha())
    assert.is_false(tween:IsPlaying(canvas.order[1]))
  end)
end)
