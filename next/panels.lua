local addonName = ... ---@type string

---@class BetterBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Localization: AceModule
local L = addon:GetModule('Localization')

---@class Database: AceModule
local database = addon:GetModule('Database')

---@class Events: AceModule
local events = addon:GetModule('Events')

---@class NextStyle: AceModule
local style = addon:GetModule('NextStyle')

---@class NextTween: AceModule
local tween = addon:GetModule('NextTween')

-- uiPanels is NextUIPanels (next/uipanels.lua, which loads after this file and reads the open companion).
---@return NextUIPanels
local function uiPanels()
  return addon:GetModule('NextUIPanels')
end

-- NextPanels lists BetterBags Next's panels, the backpack and its companions (the bank, the vendor and the guild bank).
-- At full size they sit apart on opposite edges of the screen (the backpack on the right, its companions on the left),
-- or chained together on one (next-panels.md §12h): each bag keeps its orientation, the backpack facing left, its
-- companion right. Chained "left", the companion is the anchor at the left edge and the backpack sits beside it, facing
-- it; chained "right", the backpack is the anchor at the right edge and the companion sits beside it. Clicking a full
-- bag's name chains it to its partner (the partner is the anchor), puts a chained bag back, or moves a chained pair to the
-- other side (the other bag is then the one at the edge). Alone, a bag sits at its own edge, and joins its partner when it
-- opens. Small bags never chain: each is where the player put it. NextPanels places every open panel again as the screen,
-- a bag's scales, Fit Names While Open, Autosize Bags and Clamp Bags to Screen change, and tells Blizzard's panel manager
-- where the open companion is (NextUIPanels).
---@class NextPanels: AceModule
---@field backpack? NextPanelFrame
---@field companions NextPanelFrame[]
---@field watching boolean
local panels = addon:NewModule('NextPanels')

-- Which of the pair is the anchor, at its edge, in a chained layout.
local ANCHOR_ROLE = { left = "companion", right = "backpack" }

-- Two places closer than this are the same place (Update).
local PLACED = 0.5

function panels:Init()
  self.backpack = nil
  self.companions = {}
  self.watching = false
end

-- Register makes panel the backpack or one of its companions. The screen events are registered with the first panel, in
-- BetterBags Next's event scope (BagSystem), so switching to the classic bags unhooks them.
---@param panel NextPanelFrame
---@param role "backpack"|"companion"
function panels:Register(panel, role)
  panel.role = role
  if role == "backpack" then
    self.backpack = panel
  else
    table.insert(self.companions, panel)
  end
  if not self.watching then
    self.watching = true
    events:RegisterEvent("UI_SCALE_CHANGED", function(ctx) self:Update(ctx, true) end)
    events:RegisterEvent("DISPLAY_SIZE_CHANGED", function(ctx) self:Update(ctx, true) end)
    events:RegisterMessage("next/ScalesChanged", function(ctx, kind) self:ScalesChanged(ctx, kind) end)
    events:RegisterMessage("next/FitNamesChanged", function(ctx) self:FitNamesChanged(ctx) end)
    events:RegisterMessage("next/AutosizeChanged", function(ctx) self:AutosizeChanged(ctx) end)
    events:RegisterMessage("next/SortButtonChanged", function(ctx, kind) self:SortButtonChanged(ctx, kind) end)
    events:RegisterMessage("bags/ClampChanged", function(ctx) self:ClampChanged(ctx) end)
  end
end

-- ScalesChanged applies a bag's Size tab's scales (docs/next-appearance-size.md, next/ScalesChanged from its sliders,
-- with its kind; none for every bag): that bag's panel draws its buttons at its Icon Scale (ApplyScales), then every
-- open small panel is refitted to the screen at its Bag Scale (Update, snapping).
---@param ctx Context
---@param kind? BagKind
function panels:ScalesChanged(ctx, kind)
  for _, panel in ipairs(self:Panels()) do
    if kind == nil or panel.kind == kind then
      panel:ApplyScales(ctx)
    end
  end
  self:Update(ctx, true)
end

-- FitNamesChanged follows a bag's Fit Names While Open (next/FitNamesChanged from its switch, next.md §14g): every open
-- small panel is fitted again to what it shows now (Update, snapping: FitSmall), by its own bag's choice; a closed one is
-- fitted as it opens.
---@param ctx Context
function panels:FitNamesChanged(ctx)
  self:Update(ctx, true)
end

-- AutosizeChanged follows a bag's Autosize (next/AutosizeChanged from its switch, next-small-autosize.md): every open small
-- panel takes the height it has now at once, what it shows or the height the player gave it, each by its own bag's choice
-- (Update, snapping: FitSmall); a closed one takes it as it opens.
---@param ctx Context
function panels:AutosizeChanged(ctx)
  self:Update(ctx, true)
end

-- SortButtonChanged follows a bag's Sort Button (next/SortButtonChanged from its switch, #1342): that bag's panel shows or
-- hides its sort button (UpdateSortButton), then every open small panel is fitted again (Update, snapping: FitSmall), as
-- its header buttons and its whole title set how narrow it goes (MinWidth).
---@param ctx Context
---@param kind BagKind
function panels:SortButtonChanged(ctx, kind)
  for _, panel in ipairs(self:Panels()) do
    if panel.kind == kind then
      panel:UpdateSortButton()
    end
  end
  self:Update(ctx, true)
end

---@param panel? NextPanelFrame
---@return boolean
local function isOpen(panel)
  return panel ~= nil and panel.frame:IsShown() and not panel.closing
end

-- isSmall says panel is small (docs/next-small-mode.md): the player places it, and the layouts of the screen's edges do not
-- apply to it.
---@param panel? NextPanelFrame
---@return boolean
local function isSmall(panel)
  return panel ~= nil and panel:IsSmall()
end

-- ClampChanged follows Clamp Bags to Screen (bags/ClampChanged, window.md §3a): every panel takes the clamp; turned on, each
-- open small panel is put back on the screen (FitSmall) and its place saved there, so turning it off again moves nothing,
-- now or when it opens next. A closed one is put back as it opens.
---@param ctx Context
function panels:ClampChanged(ctx)
  local _ = ctx
  local on = database:GetClampBagsToScreen()
  for _, panel in ipairs(self:Panels()) do
    panel:ApplyClamp()
    if on and isOpen(panel) and panel:IsSmall() then
      panel:FitSmall()
      local _, _, side, edge = panel:HeldCorner()
      panel:SetCorner(panel:CornerOf(panel.placeX, panel.placeY, side, edge))
    end
  end
end

---@return NextChainLayout
function panels:Layout()
  return database:GetNextChain()
end

-- Companion returns the companion that is open, if any.
---@return NextPanelFrame?
function panels:Companion()
  for _, panel in ipairs(self.companions) do
    if isOpen(panel) then
      return panel
    end
  end
  return nil
end

-- Partner returns panel's partner when it is open: the open companion for the backpack, the backpack for a companion.
---@param panel NextPanelFrame
---@return NextPanelFrame?
function panels:Partner(panel)
  if panel.role == "backpack" then
    return self:Companion()
  end
  if isOpen(self.backpack) then
    return self.backpack
  end
  return nil
end

-- Gap is the room between the bodies of two bags side by side: both tab rails hang into it from their bodies (past a side
-- rail standing outside each, Header.Buttons.Rail.Outside), each its widest tab plus the hover slide, with a margin between
-- them; never less than the two feathers.
---@param a NextPanelFrame
---@param b NextPanelFrame
---@return number
function panels:Gap(a, b)
  local tabs = a.tabs:Width() + b.tabs:Width() + 2 * (style.TAB_HOVER + style.RAIL_OUT) + style.Chain.TabMargin
  return math.max(2 * style.FEATHER, tabs)
end

-- Distance is how far from its own edge a chained bag sits beside its anchor: the screen less both bodies and the gap.
-- Below 0 the screen is too narrow for the two side by side.
---@param anchor NextPanelFrame
---@param chained NextPanelFrame
---@return number
function panels:Distance(anchor, chained)
  return UIParent:GetWidth() - 2 * (style.WIDTH - style.FEATHER) - self:Gap(anchor, chained)
end

-- Pair returns the anchor and the chained bag when the layout chains them, both are open at full size and they fit on the
-- screen side by side.
---@param layout? NextChainLayout
---@return NextPanelFrame? anchor, NextPanelFrame? chained
function panels:Pair(layout)
  local role = ANCHOR_ROLE[layout or self:Layout()]
  if role == nil or not isOpen(self.backpack) then
    return nil, nil
  end
  local companion = self:Companion()
  if companion == nil or isSmall(self.backpack) or isSmall(companion) then
    return nil, nil
  end
  local anchor, chained = companion, self.backpack
  if role == "backpack" then
    anchor, chained = self.backpack, companion
  end
  if self:Distance(anchor, chained) < 0 then
    return nil, nil
  end
  return anchor, chained
end

-- RestOffset is where panel rests (as an offset from its own edge, setOffset): beside its anchor when it is the chained
-- bag of the layout and its anchor is open, else at its own edge.
---@param panel NextPanelFrame
---@return number
function panels:RestOffset(panel)
  local anchor, chained = self:Pair()
  if anchor ~= nil and chained == panel then
    return panel:Outward() * self:Distance(anchor, chained)
  end
  return 0
end

-- EntranceOffset is where a chained bag comes in from: out of sight beyond its anchor's edge, so it slides out from
-- beneath the anchor (asked: "appearing from the border they are chained to").
---@param panel NextPanelFrame
---@return number
function panels:EntranceOffset(panel)
  return panel:Outward() * (UIParent:GetWidth() + style.FEATHER)
end

-- EntranceDelay is how long a chained bag waits before coming in: Stagger while its anchor is still coming in itself
-- (asked: "the window closest to the border first, then the chained one a few ms after"), none when the anchor is in
-- place.
---@param panel NextPanelFrame
---@return number
function panels:EntranceDelay(panel)
  local anchor = self:AnchorOf(panel)
  if anchor ~= nil and tween:IsPlaying(anchor) then
    return style.Chain.Stagger
  end
  return 0
end

-- ShownAnchorOf returns the bag panel is chained to in the layout while that bag still shows, open or sliding out: the
-- backpack for a companion chained right, the shown companion for the backpack chained left.
---@param panel NextPanelFrame
---@return NextPanelFrame?
function panels:ShownAnchorOf(panel)
  local role = ANCHOR_ROLE[self:Layout()]
  if role == nil or panel.role == role or isSmall(panel) then
    return nil
  end
  if role == "backpack" then
    local backpack = self.backpack
    if backpack ~= nil and backpack.frame:IsShown() then
      return backpack
    end
    return nil
  end
  for _, companion in ipairs(self.companions) do
    if companion.frame:IsShown() then
      return companion
    end
  end
  return nil
end

-- Holds says panel stays where it is: it is away from its own edge (beside its anchor) and its anchor is sliding out.
-- Leaving a bank or a vendor, the companion closes a frame before the backpack (addon.CloseInteractionWindow sends
-- bags/OpenClose later): held, a backpack chained left then leaves after its anchor through the anchor's edge, instead of
-- first flying home across the screen. One that stays open goes home once the anchor has gone (its OnHidden updates the
-- panels).
---@param panel NextPanelFrame
---@return boolean
function panels:Holds(panel)
  local anchor = self:ShownAnchorOf(panel)
  return anchor ~= nil and anchor.closing and not panel.docked
end

-- ExitOffset is where panel goes as it closes: out beyond its anchor's edge while it is beside an anchor that still shows
-- (asked: "if the bag is chained, it should also exit in the direction of the anchor"), else off its own edge.
---@param panel NextPanelFrame
---@return number
function panels:ExitOffset(panel)
  if not panel.docked and self:ShownAnchorOf(panel) ~= nil then
    return self:EntranceOffset(panel)
  end
  return panel:HiddenOffset()
end

-- opensBackpack says whether one of the interactions a companion opens at opens the backpack too (interaction-bags.md):
-- one that leaves it alone does not.
---@param panel NextPanelFrame
---@return boolean
local function opensBackpack(panel)
  for _, name in ipairs(panel.interactions) do
    if database:GetInteractionBags(name) ~= "none" then
      return true
    end
  end
  return false
end

-- WaitsForAnchor says whether panel, opening, waits for its anchor out of sight: a companion chained to the backpack
-- (layout "right") while the backpack is closed. A companion opens only at a bank or a vendor, whose interaction opens the
-- backpack a frame later (addon.OpenInteractionWindow sends bags/OpenClose later), so it would otherwise open alone at its
-- own edge and then fly across the screen. The backpack opens after its companion, so it never waits; nor does a companion
-- whose interactions leave the backpack alone.
---@param panel NextPanelFrame
---@return boolean
function panels:WaitsForAnchor(panel)
  local backpack = self.backpack
  return panel.role == "companion" and ANCHOR_ROLE[self:Layout()] == "backpack" and backpack ~= nil
    and not isOpen(backpack) and self:Distance(backpack, panel) >= 0 and opensBackpack(panel)
end

-- AnchorOf returns the open anchor of panel when panel is the chained bag of the layout.
---@param panel NextPanelFrame
---@return NextPanelFrame?
function panels:AnchorOf(panel)
  local anchor, chained = self:Pair()
  if chained == panel then
    return anchor
  end
  return nil
end

-- Click runs a left click on panel's name. It returns what it did, for profiler traces: "chained" (it flies to its
-- partner, the anchor), "unchained" (a chained bag goes back to its edge), "moved" (the anchor's name: both bags go to the
-- other side), "alone" (no partner is open: nothing), "no room" (the screen is too narrow for the two side by side),
-- "small" (a small panel's name moves it when dragged, and a click does nothing) or "closed" (it is sliding out: a layout
-- saved then would show only at the next open).
---@param ctx Context
---@param panel NextPanelFrame
---@return string
function panels:Click(ctx, panel)
  if isSmall(panel) then
    return "small"
  end
  if not isOpen(panel) then
    return "closed"
  end
  local partner = self:Partner(panel)
  if partner == nil then
    return "alone"
  end
  local layout = self:Layout()
  local anchor, chained = self:Pair(layout)
  if chained == panel then
    database:SetNextChain("apart")
    self:Update(ctx)
    return "unchained"
  end
  if anchor == panel then
    database:SetNextChain(layout == "left" and "right" or "left")
    self:Update(ctx)
    return "moved"
  end
  if self:Distance(partner, panel) < 0 then
    UIErrorsFrame:AddMessage(L:G("The screen is too narrow to chain the bags."), 1.0, 0.1, 0.1, 1.0)
    return "no room"
  end
  database:SetNextChain(panel.role == "backpack" and "left" or "right")
  self:Update(ctx)
  return "chained"
end

-- Tooltip says what a left click on a full panel's name does.
---@param panel NextPanelFrame
---@return string
function panels:Tooltip(panel)
  local partner = self:Partner(panel)
  if partner == nil then
    if panel.role == "backpack" then
      return L:G("To chain Backpack beside Bank, Vendor, or Guild Bank, open one of those panels.")
    end
    return L:G("To chain this panel to Backpack, open Backpack.")
  end
  local anchor, chained = self:Pair()
  if chained == panel then
    return L:G("Left-click to slide this panel back to its screen edge.")
  end
  if anchor == panel then
    return L:G("Left-click to slide both panels to the opposite side of the screen.")
  end
  return format(L:G("Left-click to chain this panel beside %s."), partner.label)
end

-- Panels returns every registered panel: the backpack, then its companions.
---@return NextPanelFrame[]
function panels:Panels()
  local list = { self.backpack }
  for _, companion in ipairs(self.companions) do
    table.insert(list, companion)
  end
  return list
end

-- Update sends every open panel to where it rests now, and tells Blizzard's panel manager where the open companion is
-- (NextUIPanels). A full one: a chained bag waiting for its anchor comes in once the anchor has opened, one whose anchor
-- slides out is held where it is (Holds), and every other one flies to where it rests (FlyTo), or is placed there at once
-- where the screen changed (snap, PlaceAt). A small one is refitted to the screen where the screen changed (FitSmall; one a
-- grip sizes is left to the grip, which places it as it is let go). The panels call it as they open, close (and again at
-- the slide's end and in OnHidden), restyle (ApplyStyle) and change their tabs (the rail's resize handler, as the gap
-- between two chained bags follows their tabs), and a click on a title as it changes the layout.
---@param ctx Context
---@param snap? boolean
function panels:Update(ctx, snap)
  local _ = ctx
  for _, panel in ipairs(self:Panels()) do
    if isOpen(panel) then
      if panel:IsSmall() then
        if snap and panel.sizing == nil then
          panel:FitSmall()
        end
      else
        local to = self:RestOffset(panel)
        if panel.waiting then
          -- Its anchor has opened: it comes in after it.
          if self:AnchorOf(panel) ~= nil then
            panel:Enter(to, self:EntranceDelay(panel))
          end
        elseif self:Holds(panel) then
          panel:Hold()
        elseif snap then
          panel:PlaceAt(to)
        elseif math.abs((panel.target or 0) - to) >= PLACED then
          panel:FlyTo(to)
        end
      end
    end
  end
  uiPanels():Update()
end

panels:Init()
