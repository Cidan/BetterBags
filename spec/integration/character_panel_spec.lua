-- character_panel_spec.lua -- The backpack with Blizzard's Character panel on the whole addon
-- (spec/helpers/whole_addon.lua), in both designs (interaction-bags.md §6, #1378): left as it is by default, opened
-- and closed with the panel set to Open and Close through the OnShow and OnHide hooks made at startup, and left open
-- while only the panel's parent hides it (a movie).

local WholeAddon = dofile("spec/helpers/whole_addon.lua")

describe("the backpack with the Character panel on the whole addon", function()
  local handle, timers

  after_each(function()
    if handle then
      handle:Restore()
    end
    handle = nil
    timers = nil
  end)

  -- A frame clock: every timer waits until the test runs it.
  local function clock()
    timers = {}
    return {
      After = function(delay, fn)
        table.insert(timers, { delay = delay, fn = fn })
      end,
      NewTimer = function(delay, fn)
        local t = { delay = delay, fn = fn }
        function t:Cancel() self.cancelled = true end
        table.insert(timers, t)
        return t
      end,
    }
  end

  -- frames runs the timers due on the next frame (delay 0), and those they schedule, n frames.
  local function frames(n)
    for _ = 1, n or 40 do
      local due = {}
      for i = #timers, 1, -1 do
        if timers[i].delay == 0 then
          table.insert(due, 1, table.remove(timers, i))
        end
      end
      if #due == 0 then
        return
      end
      for _, t in ipairs(due) do
        if not t.cancelled then t.fn() end
      end
    end
  end

  -- Every bag empty: the frame mock has no ContainerFrameItemButtonTemplate (test-harness.md §5).
  local function emptyBags()
    return setmetatable({ GetContainerNumSlots = function() return 0 end }, { __index = _G.C_Container })
  end

  ---@param design "classic"|"next"
  local function start(design)
    local gameMenu = CreateFrame("Frame")
    gameMenu:Hide()
    handle = WholeAddon.Load({
      next = design == "next",
      globals = { C_Timer = clock(), GameMenuFrame = gameMenu, C_Container = emptyBags() },
    })
    handle:Start()
    assert.are.same({}, handle.errors, "starting")
    local addon = handle.addon
    local refresh = addon:GetModule("Refresh")
    refresh._worldFrame:GetScript("OnEvent")(refresh._worldFrame, "LOADING_SCREEN_DISABLED")
    refresh._worldFrame:GetScript("OnUpdate")(refresh._worldFrame, 0.016)
    frames()
    return addon
  end

  -- The client showing and hiding the panel: its own shown flag, then its scripts (the frame mock runs none itself).
  local function showPanel()
    CharacterFrame:Show()
    CharacterFrame:GetScript("OnShow")(CharacterFrame)
    frames()
  end

  local function hidePanel()
    CharacterFrame:Hide()
    CharacterFrame:GetScript("OnHide")(CharacterFrame)
    frames()
  end

  local function isOpen(backpack)
    return backpack:IsShown() and not backpack:IsClosing()
  end

  for _, design in ipairs({ "classic", "next" }) do
    describe("with the " .. design .. " bags", function()
      it("leaves the backpack as it is with the Character panel by default", function()
        local addon = start(design)
        local backpack = addon.Bags.Backpack
        showPanel()
        assert.is_false(isOpen(backpack), "not opened")
        backpack:Show(addon:GetModule("Context"):New("spec"))
        hidePanel()
        assert.is_true(isOpen(backpack), "not closed")
        assert.are.same({}, handle.errors)
      end)

      it("opens the backpack with the Character panel and closes it with it, set to Open and Close", function()
        local addon = start(design)
        local backpack = addon.Bags.Backpack
        addon:GetModule("Database"):SetInteractionBags("CharacterFrame", "openClose")
        showPanel()
        assert.is_true(isOpen(backpack), "opened with the panel")
        -- A movie hides UIParent (MovieFrameMixin:OnShow), and the panel with it, whose own shown flag stays set. Alt+Z
        -- closes every window first (CloseAllWindows in the TOGGLEUI binding), so the panel's own hide comes then.
        CharacterFrame:GetScript("OnHide")(CharacterFrame)
        frames()
        assert.is_true(isOpen(backpack), "left open while only the panel's parent hides it")
        CharacterFrame:GetScript("OnShow")(CharacterFrame)
        frames()
        hidePanel()
        assert.is_false(isOpen(backpack), "closed with the panel")
        assert.are.same({}, handle.errors)
      end)

      -- BetterBags Next's backpack slides out for a moment after it closes, shown but closing; the classic one hides at
      -- once (no fade by default).
      it("opens a backpack the player just closed as the Character panel opens, set to Open Only", function()
        local addon = start(design)
        local backpack = addon.Bags.Backpack
        addon:GetModule("Database"):SetInteractionBags("CharacterFrame", "open")
        local ctx = addon:GetModule("Context"):New("spec")
        backpack:Show(ctx)
        backpack:Hide(ctx)
        assert.is_false(isOpen(backpack), "closing")
        showPanel()
        assert.is_true(isOpen(backpack), "opened again with the panel")
        assert.are.same({}, handle.errors)
      end)
    end)
  end
end)
