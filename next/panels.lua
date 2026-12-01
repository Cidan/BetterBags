local addonName = ... ---@type string

---@class BetterBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Database: AceModule
local database = addon:GetModule('Database')

---@class Events: AceModule
local events = addon:GetModule('Events')

-- uiPanels is NextUIPanels (next/uipanels.lua, which loads after this file and reads the open companion).
---@return NextUIPanels
local function uiPanels()
  return addon:GetModule('NextUIPanels')
end

-- NextPanels lists BetterBags Next's panels, the backpack and its companions (the bank, the vendor and the guild bank),
-- each at its own edge of the screen: the backpack on the right, its companions on the left. It places every open panel
-- again as the screen, a bag's scales, Fit Names While Open, Autosize Bags and Clamp Bags to Screen change, and tells
-- Blizzard's panel manager where the open companion is (NextUIPanels).
---@class NextPanels: AceModule
---@field backpack? NextPanelFrame
---@field companions NextPanelFrame[]
---@field watching boolean
local panels = addon:NewModule('NextPanels')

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

-- Panels returns every registered panel: the backpack, then its companions.
---@return NextPanelFrame[]
function panels:Panels()
  local list = { self.backpack }
  for _, companion in ipairs(self.companions) do
    table.insert(list, companion)
  end
  return list
end

-- Update places every open panel again where the screen changed (snap): a small one refitted to the screen, at its place
-- and its scale (FitSmall; one a grip sizes is left to the grip, which places it as it is let go), a full one at its edge
-- at once (PlaceAtEdge). Then it tells Blizzard's panel manager where the open companion is (NextUIPanels): the panels
-- update it as they open, close, switch size, restyle and change their tabs, and the screen as it changes.
---@param ctx Context
---@param snap? boolean
function panels:Update(ctx, snap)
  local _ = ctx
  if snap then
    for _, panel in ipairs(self:Panels()) do
      if isOpen(panel) then
        if not panel:IsSmall() then
          panel:PlaceAtEdge()
        elseif panel.sizing == nil then
          panel:FitSmall()
        end
      end
    end
  end
  uiPanels():Update()
end

panels:Init()
