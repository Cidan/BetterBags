local addonName = ... ---@type string

---@class BetterBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Constants: AceModule
local const = addon:GetModule('Constants')

---@class Localization: AceModule
local L = addon:GetModule('Localization')

---@class Events: AceModule
local events = addon:GetModule('Events')

---@class Question: AceModule
local question = addon:GetModule('Question')

---@class Render: AceModule
local render = addon:GetModule('Render')

---@class Texels: AceModule
local texels = addon:GetModule('Texels')

---@class NextPanel: AceModule
local nextPanel = addon:GetModule('NextPanel')

---@class NextMenuButtonModule: AceModule
local nextMenuButton = addon:GetModule('NextMenuButton')

---@class NextMerchant: AceModule
local merchant = addon:GetModule('NextMerchant')

---@class NextVendorButton: AceModule
local vendorButton = addon:GetModule('NextVendorButton')

---@class NextDrag: AceModule
local nextDrag = addon:GetModule('NextDrag')

---@class NextDock: AceModule
local nextDock = addon:GetModule('NextDock')

---@class SectionFrame: AceModule
local sectionFrame = addon:GetModule('SectionFrame')

---@class Items: AceModule
local items = addon:GetModule('Items')

---@class NextStyle: AceModule
local style = addon:GetModule('NextStyle')

---@class Automation: AceModule
local automation = addon:GetModule('Automation')

---@class Seller: AceModule
local seller = addon:GetModule('Seller')

---@class Context: AceModule
local context = addon:GetModule('Context')

---@class Database: AceModule
local database = addon:GetModule('Database')

-- NextVendor is BetterBags Next's vendor (next.md §10): a panel on the left, as the bank's, that
-- stands in for Blizzard's merchant frame while BetterBags Next is on. It shows what the vendor
-- sells in the backpack's categories (Buy), what was sold to it (Buyback) and, at a vendor that
-- repairs, what needs repair (Repair); its header sells junk, repairs everything (from the guild
-- bank too) and filters by spec. An item dropped on it is sold, and so is a backpack section dragged
-- onto it (a NextDrag seller). Blizzard's merchant frame stays
-- shown but is never seen (TakeOver): Blizzard's bag code sells on a right click while
-- MerchantFrame:IsShown(), and its OnHide would end the visit.
---@class NextVendor: AceModule
---@field panel? NextVendorPanel
---@field hooked? Frame The merchant frame whose Hide is hooked (once: a hook cannot be taken off).
local nextVendor = addon:NewModule('NextVendor')

local TAB_BUY, TAB_BUYBACK, TAB_REPAIR = 1, 2, 3
-- How many items sold buyback keeps (Blizzard's BUYBACK_ITEMS_PER_PAGE); a section sale of more
-- asks first.
local BUYBACK_KEEPS = 12
-- Blizzard's merchant purchase prompts, closed when the vendor closes (MerchantFrame_OnHide).
local PROMPTS = { "CONFIRM_PURCHASE_TOKEN_ITEM", "CONFIRM_PURCHASE_ITEM_DELAYED", "CONFIRM_REFUND_TOKEN_ITEM",
  "CONFIRM_REFUND_MAX_HONOR", "CONFIRM_REFUND_MAX_ARENA_POINTS" }

---@class NextVendorPanel: NextPanelFrame
---@field closeButton Button
---@field settingsButton Button
---@field filterButton? Button Retail.
---@field knownButton Button Hide Known Items, its icon by the setting's state (next-vendor.md §10b).
---@field sellJunkButton Button
---@field repairAllButton Button
---@field guildRepairButton Button
---@field tab number
---@field atMerchant boolean A vendor is open (MERCHANT_SHOW to MERCHANT_CLOSED).
---@field closeRequested boolean It asked the vendor to close.
---@field buttons table<string, NextVendorButtonFrame> This draw's buttons, by key.
---@field offered table<string, boolean> The backpack categories docked in it this visit (OfferAutomation).
---@field toBuy NextVendorPurchase[] What the shopping list buys here, as last drawn (profession-shopping-list.md).
---@field listOffered boolean Its Shopping List was docked in it this visit (OfferShoppingList).
---@field off? boolean Switched off (Deactivate): it answers no merchant, Blizzard's merchant frame shows the vendor.
---@field buybackKeys? string[] What buyback held when it last looked (NoteBuyback), newest first.
---@field tsmButton Button Opens TradeSkillMaster's vendor window in its place (SwitchToTSM), shown with TSM loaded.
---@field aside? boolean During a visit: TradeSkillMaster's vendor window shows it in the vendor's place (StepAside).
local vendorProto = nextPanel:Extend({}, 'NextVendorPanel')
-- A vendor's name can be any length: it is cut short to the room its header buttons leave at either
-- size (FitTitle).
vendorProto.fitsTitle = true

-- shoppingList is the Profession Shopping List integration (integrations/professionshoppinglist.lua,
-- which loads after this file).
---@return ProfessionShoppingListIntegration
local function shoppingList()
  return addon:GetModule('ProfessionShoppingList')
end

-- tradeSkillMaster is the TradeSkillMaster integration (integrations/tradeskillmaster.lua, which loads after this file).
---@return TradeSkillMasterIntegration
local function tradeSkillMaster()
  return addon:GetModule('TradeSkillMaster')
end

-- shoppingListName names the section of what a shopping list buys here.
---@return string
local function shoppingListName()
  return L:G("Shopping List")
end

-- mainline is whether the client runs Blizzard's retail merchant frame (retail and WoW: Forever).
---@return boolean
local function mainline()
  return C_MerchantFrame ~= nil and C_MerchantFrame.GetItemInfo ~= nil
end

---@param ctx Context
---@return NextVendorPanel
function nextVendor:Create(ctx)
  local _ = ctx
  ---@type NextVendorPanel
  local v = nextPanel:Create(vendorProto, {
    kind = const.BAG_KIND.UNDEFINED,
    side = "LEFT",
    name = "BetterBagsNextVendor",
    scrollName = "BetterBagsNextVendorScroll",
    title = L:G("Vendor"),
    openSound = SOUNDKIT.IG_CHARACTER_INFO_OPEN,
    closeSound = SOUNDKIT.IG_CHARACTER_INFO_CLOSE,
    noDrag = true,
    chainRole = "companion",
    standIn = "MerchantFrame",
    interactions = { "Merchant" },
  })
  v.tab = TAB_BUY
  v.atMerchant = false
  v.closeRequested = false
  v.buttons = {}
  v.offered = {}
  v.toBuy = {}
  v.listOffered = false
  v.content:SetCards(true)
  nextDrag:RegisterSeller(v)
  self.panel = v
  return v
end

-- TakeOver puts Blizzard's merchant frame under hidden: still shown to Blizzard's code, never seen,
-- its OnShow and OnHide never running. Whatever hides it while a vendor is open (the panel manager
-- opening another panel on the left, Escape) ends the visit a frame later, as its OnHide would.
---@param hidden Frame
function nextVendor:TakeOver(hidden)
  if MerchantFrame == nil then
    return
  end
  MerchantFrame:SetParent(hidden)
  if self.hooked == MerchantFrame then
    return
  end
  self.hooked = MerchantFrame
  hooksecurefunc(MerchantFrame, "Hide", function()
    if self.panel then
      self.panel:EndVisitLater()
    end
  end)
end

-- GiveBack returns Blizzard's merchant frame to UIParent when BetterBags Next is switched off
-- (next.md §11), only away from a vendor: a shown frame reparented to a visible parent would run
-- Blizzard's OnShow from our code. The hook stays and does nothing: the panel never sees a vendor
-- open while Next is off.
function nextVendor:GiveBack()
  if MerchantFrame == nil then
    return
  end
  MerchantFrame:SetParent(UIParent)
end

---@return NextHeaderButton[]
function vendorProto:GetHeaderButtons()
  local buttons = {
    { key = "closeButton", tooltip = L:G("Close"), onClick = function(ctx) self:Hide(ctx) end },
    { key = "settingsButton", tooltip = L:G("Open Options Screen"), menuLast = true,
      onClick = function(ctx) events:SendMessage(ctx, "config/Open") end },
  }
  if mainline() and SetMerchantFilter ~= nil and MenuUtil ~= nil then
    table.insert(buttons, { key = "filterButton", tooltip = L:G("Filter what the vendor shows"), label = L:G("Filter"),
      onClick = function() self:OpenFilter() end })
  end
  table.insert(buttons, { key = "knownButton", iconKey = self:KnownIconKey(), tooltipFunc = function() self:KnownTooltip() end,
    label = L:G("Hide Known Items"), checked = function() return database:GetNextVendorHideKnown() end,
    menuTooltip = function()
      return L:G("When enabled, the Buy tab omits every item whose tooltip displays Already known and every heirloom you have collected, except items in the Shopping List section.")
    end,
    onClick = function(ctx) self:ToggleHideKnown(ctx) end })
  table.insert(buttons, { key = "sellJunkButton", tooltip = L:G("Sell all junk"), label = L:G("Sell Junk"),
    onClick = function() self:SellJunk() end })
  table.insert(buttons, { key = "repairAllButton", tooltipFunc = function() self:RepairTooltip(false) end,
    label = L:G("Repair All"), menuTooltip = function() return self:RepairText(false) end,
    onClick = function() self:RepairAll(false) end })
  table.insert(buttons, { key = "guildRepairButton", tooltipFunc = function() self:RepairTooltip(true) end,
    label = L:G("Repair With Guild Funds"), menuTooltip = function() return self:RepairText(true) end,
    onClick = function() self:RepairAll(true) end })
  table.insert(buttons, { key = "tsmButton", tooltip = L:G("Switch to TradeSkillMaster's vendor window"),
    label = L:G("TradeSkillMaster"), onClick = function(ctx) self:SwitchToTSM(ctx) end })
  return buttons
end

-- CreateSearchBox makes the vendor's own search box: it searches the vendor's items
-- (NextMerchant:Search), not the bags, and makes no search category from what is typed.
---@return table
function vendorProto:CreateSearchBox()
  local frame = CreateFrame("Frame", nil, self.frame)
  local textBox = CreateFrame("EditBox", nil, frame, "BagSearchBoxTemplate")
  textBox:SetAllPoints()
  textBox:SetAutoFocus(false)
  if textBox.Instructions then
    textBox.Instructions:SetText(L:G("Search Vendor"))
  end
  textBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
  textBox:SetScript("OnTextChanged", function()
    self:ApplySearch()
  end)
  return { frame = frame, textBox = textBox }
end

-- UpdateSearchShown keeps the vendor's search box shown: the in-bag search setting is the bags'.
function vendorProto:UpdateSearchShown()
  self.searchBox.frame:Show()
end

-- ApplySearch dims what the search box leaves out: by the vendor's index on Buy, by name elsewhere.
function vendorProto:ApplySearch()
  local text = self.searchBox.textBox:GetText() or ""
  local results = self.tab == TAB_BUY and merchant:Search(text) or nil
  local needle = text:lower()
  for key, button in pairs(self.buttons) do
    local match = true
    if text ~= "" then
      if button.mode == "buy" then
        match = results ~= nil and results[key] == true
      else
        local entry = button.buyback or button.repair
        local name = entry and (entry.name or (entry.link and entry.link:match("%[(.-)%]"))) or ""
        match = name:lower():find(needle, 1, true) ~= nil
      end
    end
    button:SetSearchMatch(match)
  end
end

-- UpdateHeader shows what the vendor offers and enables what can be done: the filter (retail,
-- unless a game rule turns it off), the repair buttons at a vendor that repairs (the guild's when
-- the guild pays), Sell Junk with junk in the bags, TradeSkillMaster with TSM loaded once its switch is there.
function vendorProto:UpdateHeader()
  self.tsmButton:SetShown(tradeSkillMaster():Available())
  self:SetHeaderButtonEnabled(self.tsmButton, tradeSkillMaster():CanSwitch())
  if self.filterButton then
    local disabled = C_GameRules and C_GameRules.IsGameRuleActive and Enum.GameRule
      and Enum.GameRule.MerchantFilterDisabled and C_GameRules.IsGameRuleActive(Enum.GameRule.MerchantFilterDisabled)
    self.filterButton:SetShown(not disabled)
  end
  local canRepair = CanMerchantRepair()
  local _, anything = GetRepairAllCost()
  self.repairAllButton:SetShown(canRepair)
  self.guildRepairButton:SetShown(canRepair and CanGuildBankRepair())
  self:SetHeaderButtonEnabled(self.repairAllButton, anything)
  self:SetHeaderButtonEnabled(self.guildRepairButton, anything)
  self:SetHeaderButtonEnabled(self.sellJunkButton, merchant:NumJunk() > 0)
  -- The vendor's name (any length) stays on one line in the room right of the shown header buttons,
  -- cut short rather than over them (FitTitle, which laying the header out runs).
  self:LayoutHeader()
end

-- RefreshTabs lists Buy and Buyback, and Repair at a vendor that repairs.
function vendorProto:RefreshTabs()
  local entries = { { id = TAB_BUY, name = L:G("Buy") }, { id = TAB_BUYBACK, name = L:G("Buyback") } }
  if CanMerchantRepair() then
    table.insert(entries, { id = TAB_REPAIR, name = L:G("Repair") })
  end
  self.tabs:SetTabs(self:OrderedTabs(entries))
  self.tabs:Select(self.tab)
  self.tabs.frame:Show()
end

---@param ctx Context
---@param id number
---@param button string
function vendorProto:OnTabClicked(ctx, id, button)
  if button == "RightButton" or id == self.tab then
    return
  end
  self.tab = id
  self.tabs:Select(id, true)
  self.tabChanged = true
  self:Draw(ctx)
end

-- buybackKeys lists what buyback holds, newest first, each by what is read as soon as it is sold (its name and link can
-- arrive later).
---@return string[]
local function buybackKeys()
  local keys = {}
  for _, entry in ipairs(merchant:ReadBuyback()) do
    table.insert(keys, tostring(entry.texture) .. ":" .. entry.quantity .. ":" .. entry.price)
  end
  return keys
end

-- NoteBuyback flashes the Buyback tab when something was sold since it last looked: buyback holds more, or as many
-- but not the same (it keeps the last 12, the oldest dropped, and only a sale adds to it). Buying back takes one out.
-- It returns what it saw: "sold", "bought back", "unchanged", or "hidden".
---@return string
function vendorProto:NoteBuyback()
  if not self.frame:IsShown() then
    return "hidden"
  end
  local was, now = self.buybackKeys or {}, buybackKeys()
  self.buybackKeys = now
  if #now < #was then
    return "bought back"
  end
  for i = 1, #now do
    if now[i] ~= was[i] then
      self.tabs:Pulse(TAB_BUYBACK)
      return "sold"
    end
  end
  return "unchanged"
end

-- TabOrderKey saves the order of the vendor's tabs.
---@return string
function vendorProto:TabOrderKey()
  return "vendor"
end

---@return number
function vendorProto:GetCurrentTabID()
  return self.tab
end

-- OnShowing sets the vendor up as it opens: its name, the Buy tab, its tabs and header, what buyback
-- holds (NoteBuyback), and a draw once it shows.
---@param ctx Context
function vendorProto:OnShowing(ctx)
  local _ = ctx
  self:SetTitle(UnitName("npc") or L:G("Vendor"))
  self.tab = TAB_BUY
  self.buybackKeys = buybackKeys()
  self:RefreshTabs()
  self:UpdateHeader()
  self.lastSlotInfo = self.lastSlotInfo or {}
  self.drawPendingOnShow = true
end

-- OnMerchantShow opens the vendor (MERCHANT_SHOW), resetting the filter as Blizzard's merchant
-- frame does on every open. Switched off, it opens nothing: Blizzard's merchant frame shows the vendor.
-- While TradeSkillMaster's own vendor window is TSM's saved choice, TSM shows this vendor a frame later and the vendor
-- stays out of its way (aside); either way it follows TSM's window until the vendor closes (FollowTSM).
---@param ctx Context
function vendorProto:OnMerchantShow(ctx)
  if self.off then
    return
  end
  self.atMerchant = true
  self.closeRequested = false
  self.offered = {}
  self.listOffered = false
  if ResetSetMerchantFilter then
    ResetSetMerchantFilter()
  end
  self.aside = tradeSkillMaster():ChoosesWindow()
  tradeSkillMaster():Follow(function(c) self:FollowTSM(c) end)
  if not self.aside then
    self:Show(ctx)
  end
end

-- OnMerchantClosed hides the vendor (MERCHANT_CLOSED), puts the cursor back and closes Blizzard's
-- purchase prompts, as Blizzard's merchant frame does when it hides. Switched off, it leaves them to
-- Blizzard's frame, whose own OnHide does it.
---@param ctx Context
function vendorProto:OnMerchantClosed(ctx)
  if self.off then
    return
  end
  self.atMerchant = false
  self.closeRequested = false
  tradeSkillMaster():Stop()
  nextDock:SendBackBorrowed(self)
  ResetCursor()
  for _, which in ipairs(PROMPTS) do
    StaticPopup_Hide(which)
  end
  self:Hide(ctx)
end

-- Hide slides the panel out, ending the vendor visit at once when the panel is what closes; stepping aside for
-- TradeSkillMaster's window ends nothing.
---@param ctx Context
function vendorProto:Hide(ctx)
  nextPanel.proto.Hide(self, ctx)
  if self.atMerchant and not self.closeRequested and not self.aside then
    self.closeRequested = true
    CloseMerchant()
  end
end

-- StepAside slides the vendor out for TradeSkillMaster's window, the visit going on: Blizzard's merchant frame stays
-- shown to Blizzard's code, so a right click on a bag item still sells. What waits in its dock from the backpack goes
-- back at once, as when the merchant closes; its own Shopping List leaves with it (OnHidden).
---@param ctx Context
function vendorProto:StepAside(ctx)
  self.aside = true
  nextDock:SendBackBorrowed(self)
  self:Hide(ctx)
end

-- StepBack brings the vendor back from TradeSkillMaster's window as it opens: on Buy, drawn again, and what waits for the
-- player docked in it again.
---@param ctx Context
function vendorProto:StepBack(ctx)
  self.aside = false
  self.offered = {}
  self.listOffered = false
  self:Show(ctx)
end

-- FollowTSM follows TradeSkillMaster's vendor window while a vendor is open (TradeSkillMaster:Follow): the vendor steps
-- aside as TSM's window shows, and comes back as it hides by its WoW UI button (TSM's saved choice then Blizzard's
-- frame); closed by its own close button or Escape, the visit ends and the vendor stays away. Its TradeSkillMaster button
-- is enabled once TSM's switch button is there. It returns what it did, for profiler traces: "aside", "back" or "same".
---@param ctx Context
---@return string
function vendorProto:FollowTSM(ctx)
  if not self.atMerchant or self.closeRequested then
    return "same"
  end
  local tsm, did = tradeSkillMaster(), "same"
  if tsm:WindowShown() then
    if not self.aside then
      self:StepAside(ctx)
      did = "aside"
    end
  elseif self.aside and not tsm:ChoosesWindow() then
    self:StepBack(ctx)
    did = "back"
  end
  if self:IsShown() and not self.closing then
    self:UpdateHeader()
  end
  return did
end

-- SwitchToTSM opens TradeSkillMaster's vendor window from the vendor's TradeSkillMaster button, as TSM's own switch on
-- Blizzard's merchant frame does, and the vendor steps aside once it shows: at once when it showed in the click, through
-- what follows TSM's window (TradeSkillMaster:Look, which tells FollowTSM), else a frame later. Only during a visit: the
-- button shows through the close's slide, and TSM's switch would open its window with no merchant. It returns what TSM
-- did (TradeSkillMaster:OpenWindow), or "closed".
---@param ctx Context
---@return string
function vendorProto:SwitchToTSM(ctx)
  local _ = ctx
  if not self.atMerchant or self.closeRequested or self.closing then
    return "closed"
  end
  local did = tradeSkillMaster():OpenWindow()
  tradeSkillMaster():Look()
  return did
end

-- EndVisitLater ends the vendor visit a frame later, when it is still open then: for a hide from
-- Blizzard's own code (Escape, the panel manager), which must not run ours.
function vendorProto:EndVisitLater()
  if not self.atMerchant or self.closeRequested then
    return
  end
  C_Timer.After(0, function()
    if self.atMerchant and not self.closeRequested then
      self.closeRequested = true
      CloseMerchant()
    end
  end)
end

-- OnHidden ends the vendor visit a frame later when the panel hid some other way than closing
-- (Escape hides it directly), never once it stepped aside for TradeSkillMaster's window.
---@param ctx Context
function vendorProto:OnHidden(ctx)
  nextPanel.proto.OnHidden(self, ctx)
  if not self.aside then
    self:EndVisitLater()
  end
end

-- Deactivate switches the vendor off, with BetterBags Next or by itself (Enable Vendor Window, next-bagsystem.md §11g): it hides
-- at once and lets go of its buttons, and answers no merchant until Activate.
---@param ctx Context
function vendorProto:Deactivate(ctx)
  self.off = true
  nextPanel.proto.Deactivate(self, ctx)
end

-- Activate switches the vendor on again. It has nothing to catch up on: it is switched only away from a vendor, and
-- the next vendor that opens draws everything (OnShowing).
---@param ctx Context
function vendorProto:Activate(ctx)
  local _ = ctx
  self.off = false
end

-- OnClosed does nothing: the vendor has no Recent Items.
---@param ctx Context
function vendorProto:OnClosed(ctx)
  local _ = ctx
end

-- Refresh draws again while shown.
---@param ctx Context
function vendorProto:Refresh(ctx)
  if self.frame:IsShown() then
    self:Draw(ctx)
  end
end

-- button returns this draw's button for a key: the last draw's when it had one, else a new one.
---@private
---@param key string
---@param previous table<string, NextVendorButtonFrame>
---@return NextVendorButtonFrame
function vendorProto:button(key, previous)
  local b = previous[key]
  if b ~= nil then
    previous[key] = nil
  else
    b = vendorButton:Acquire()
  end
  self.buttons[key] = b
  return b
end

-- shoppingListOf builds the Shopping List (profession-shopping-list.md): what Profession Shopping List's
-- list buys here (NextMerchant:ToBuy), each item showing how many and what they cost; nil without
-- Profession Shopping List or with nothing on the list here. It also says which of the merchant's items
-- it holds: they are in it, not in their categories.
---@private
---@param list NextVendorItem[]
---@param previous table<string, NextVendorButtonFrame>
---@return NextCanvasSection? section, table<number, boolean> listed
function vendorProto:shoppingListOf(list, previous)
  self.toBuy = merchant:ToBuy(list, shoppingList():Needs())
  local listed = {}
  if #self.toBuy == 0 then
    return nil, listed
  end
  local buttons = {}
  for _, purchase in ipairs(self.toBuy) do
    listed[purchase.item.index] = true
    local b = self:button("vendor:" .. purchase.item.index, previous)
    b:SetBuy(purchase.item, purchase.quantity)
    table.insert(buttons, b)
  end
  return { name = shoppingListName(), buttons = buttons }, listed
end

-- buildBuy builds the Buy tab: the Shopping List first, then the rest of the vendor's items in the
-- backpack's categories, less what is already known with Hide Known Items on (the Shopping List keeps
-- what it buys), and the player's gold and the vendor's currencies for the footer.
---@private
---@param ctx Context
---@param previous table<string, NextVendorButtonFrame>
---@return NextCanvasSection[] sections, string footer, string empty
function vendorProto:buildBuy(ctx, previous)
  local sections = {}
  local list = merchant:ReadItems(ctx)
  local shopping, listed = self:shoppingListOf(list, previous)
  if shopping then
    table.insert(sections, shopping)
  end
  local hideKnown = database:GetNextVendorHideKnown()
  local rest = {}
  local hidden = 0
  for _, item in ipairs(list) do
    if not listed[item.index] then
      if hideKnown and item.isKnown then
        hidden = hidden + 1
      else
        table.insert(rest, item)
      end
    end
  end
  for _, s in ipairs(merchant:BuildSections(rest)) do
    local buttons = {}
    for _, item in ipairs(s.items) do
      local b = self:button("vendor:" .. item.index, previous)
      b:SetBuy(item)
      table.insert(buttons, b)
    end
    table.insert(sections, { name = s.name, buttons = buttons })
  end
  local footer = GetMoneyString(GetMoney(), true)
  if C_MerchantFrame and C_MerchantFrame.GetMerchantCurrencies then
    local parts = {}
    for _, id in ipairs(C_MerchantFrame.GetMerchantCurrencies() or {}) do
      local info = C_CurrencyInfo.GetCurrencyInfo(id)
      if info then
        table.insert(parts, "|T" .. info.iconFileID .. ":0|t " .. BreakUpLargeNumbers(info.quantity))
      end
    end
    if #parts > 0 then
      footer = footer .. "   " .. table.concat(parts, "  ")
    end
  end
  if hidden > 0 and hidden == #list then
    return sections, footer, L:G("This vendor sells only items already known")
  end
  return sections, footer, L:G("This vendor sells nothing")
end

-- buildBuyback builds the Buyback tab: what was sold, newest first.
---@private
---@param previous table<string, NextVendorButtonFrame>
---@return NextCanvasSection[] sections, string footer, string empty
function vendorProto:buildBuyback(previous)
  local buttons = {}
  for _, entry in ipairs(merchant:ReadBuyback()) do
    local b = self:button("buyback:" .. entry.index, previous)
    b:SetBuyback(entry)
    table.insert(buttons, b)
  end
  local sections = {}
  if #buttons > 0 then
    sections[1] = { name = L:G("Sold"), buttons = buttons }
  end
  return sections, "", L:G("Nothing sold yet")
end

-- buildRepair builds the Repair tab: what is worn, then what is in the bags, that needs repair,
-- and what repairing it all costs for the footer.
---@private
---@param previous table<string, NextVendorButtonFrame>
---@return NextCanvasSection[] sections, string footer, string empty
function vendorProto:buildRepair(previous)
  local repair = merchant:ReadRepair()
  local sections, total = {}, 0
  for _, part in ipairs({ { L:G("Equipped"), repair.equipped }, { L:G("In your bags"), repair.bags } }) do
    local buttons = {}
    for _, entry in ipairs(part[2]) do
      local key = entry.bag and ("repair:" .. entry.bag .. ":" .. entry.slot) or ("repair:" .. entry.slot)
      local b = self:button(key, previous)
      b:SetRepair(entry)
      table.insert(buttons, b)
      total = total + (entry.cost or 0)
    end
    if #buttons > 0 then
      table.insert(sections, { name = part[1], buttons = buttons })
    end
  end
  local footer = total > 0 and (L:G("Repair all: ") .. GetMoneyString(total, true)) or ""
  return sections, footer, L:G("Nothing requires repair")
end

-- Draw draws the tab shown, keeping each button that is drawn again; a draw while hidden waits
-- for Show.
---@param ctx Context
---@param _? table
---@param callback? fun()
function vendorProto:Draw(ctx, _, callback)
  if not self.frame:IsShown() then
    self.lastSlotInfo = self.lastSlotInfo or {}
    self.drawPendingOnShow = true
    if callback then
      callback()
    end
    return
  end
  local previous = self.buttons
  self.buttons = {}
  local sections, footer, empty
  if self.tab == TAB_BUYBACK then
    sections, footer, empty = self:buildBuyback(previous)
  elseif self.tab == TAB_REPAIR then
    sections, footer, empty = self:buildRepair(previous)
  else
    sections, footer, empty = self:buildBuy(ctx, previous)
  end
  local shown = #sections
  -- The Shopping List waiting in the dock stays bound on the other tabs, held out of their columns, so
  -- its card waits whichever tab shows, as a backpack section's does.
  if self.tab ~= TAB_BUY and nextDock:EntryOf(self, shoppingListName()) ~= nil then
    local shopping = self:shoppingListOf(merchant:ReadItems(ctx), previous)
    if shopping then
      table.insert(sections, 1, shopping)
    end
  end
  self.content:BindSections(sections)
  -- Docked before the layout places it, the Shopping List is seated in its card at once, never shown in
  -- the column first (asked: it showed in the list "for a split second then slides to the buy frame").
  self:OfferShoppingList(ctx)
  for _, b in pairs(previous) do
    b:Release()
  end
  -- Before it is laid out: how narrow a small vendor goes keeps room for its footer (MinWidth), and it follows what it
  -- shows first (FollowNames).
  self.freeText:SetText(footer)
  self:FollowNames()
  render:RenderNow(self.root, { ctx = ctx })
  -- Its cards too, styled and skinned as they are laid out (texture-sharpening.md).
  texels:Unsharpen(self.frame)
  self.emptyText:SetText(empty)
  self.emptyText:SetShown(shown == 0)
  if not self.opening then
    self.content:Cascade(self.tabChanged)
  end
  self.tabChanged = false
  self:ApplySearch()
  if callback then
    callback()
  end
end

-- Wipe lets go of every button and section, and sends back what waits in its dock.
---@param ctx Context
function vendorProto:Wipe(ctx)
  local _ = ctx
  nextDock:PanelHidden(self)
  self.content:Release()
  for _, b in pairs(self.buttons) do
    b:Release()
  end
  self.buttons = {}
end

-- OfferAutomation docks in the vendor (NextDock), while both the vendor (shown only at a merchant) and
-- the backpack show, each backpack category that waits for the player (automation.md §4): one whose sale
-- Auto Sell confirms (Confirm Auto Sell on) and that holds items to sell, or one holding items to
-- destroy. Its section flies over and waits there as a section dragged onto the vendor does (the same
-- dock, CLAUDE.md "UI Consistency" 5), in the backpack's order, each once a visit (one sent back stays
-- back). A category with no section in the backpack's view (on another tab, or only in Recent Items) is
-- not offered, and no sale is where the merchant buys nothing (Automation:MerchantBuys). It returns how
-- many it docked.
---@param ctx Context
---@return number
function vendorProto:OfferAutomation(ctx)
  local backpack = addon.Bags and addon.Bags.Backpack
  if not self:IsShown() or self.closing or backpack == nil or backpack.content == nil
    or not backpack:IsShown() or backpack.closing then
    return 0
  end
  local canvas, docked = backpack.content, 0
  local buys = automation:MerchantBuys()
  for _, section in ipairs(canvas.order) do
    if section.kind == "category" and not self.offered[section.name] and not canvas:IsAway(section)
      and not canvas:IsLeaving(section) then
      local list = nextDrag:SectionItems(section)
      local phase
      if buys and #automation:SaleOffer(ctx, list) > 0 then
        phase = "confirm"
      elseif #automation:DestroyLeft(ctx, list) > 0 then
        phase = "destroy"
      end
      if phase then
        self.offered[section.name] = true
        nextDock:Add(self, { section = section, source = backpack,
          offer = self:SectionOffer(section, { automation = true, phase = phase }) })
        docked = docked + 1
      end
    end
  end
  return docked
end

-- OfferShoppingList docks the Shopping List in the vendor (NextDock, profession-shopping-list.md), once a
-- visit, from the draw that first binds it (on Buy), before it is laid out, so it is in its card from
-- the start, the vendor opening or not; never as the vendor closes. It is bought with a double click. It
-- returns whether it docked it.
---@param ctx Context
---@return boolean
function vendorProto:OfferShoppingList(ctx)
  local _ = ctx
  if self.listOffered or self.closing then
    return false
  end
  local section = self.content.byName[shoppingListName()]
  if section == nil then
    return false
  end
  self.listOffered = true
  -- Seated at once: a section reused from the last visit is still anchored where its column left it, and
  -- would fly from there (reported: "the items slide in from the background into the card").
  nextDock:Add(self, { section = section, source = self, offer = self:ShoppingListOffer(), atOnce = true })
  return true
end

-- ShoppingListOffer is what the Shopping List waits in the vendor's dock for (NextDockOffer): its card
-- says how many items it buys and what they cost in all (NextMerchant:TotalOf), read from what was last
-- drawn, and glows in the theme's buy color (Dock.BuyColor). A double click buys them through
-- Profession Shopping List (BuyFromMerchant buys what the section shows, ToBuy), and the section flies
-- into the backpack, where the items go (nowhere while the backpack is closed); once the vendor is
-- closing it goes back. A right click sends it back to the top of Buy.
---@return NextDockOffer
function vendorProto:ShoppingListOffer()
  local offer = {}
  offer.text = function()
    local n = #self.toBuy
    local price, costs = merchant:TotalOf(self.toBuy)
    return format(n == 1 and L:G("Buy %d item?") or L:G("Buy %d items?"), n),
      format(L:G("Total: %s"), vendorButton:PriceText(price, costs)),
      L:G("Double-click to buy · Right-click to cancel")
  end
  offer.color = function()
    return style.Theme.Dock.BuyColor
  end
  offer.confirm = function()
    if self.closing or not self.atMerchant then
      return "back"
    end
    shoppingList():Buy()
    return "moved"
  end
  offer.destination = function()
    local backpack = addon.Bags.Backpack
    if not backpack:IsShown() then
      return nil
    end
    return backpack.scroll.frame
  end
  return offer
end

-- SaleOffer is what a backpack section dragged onto the vendor waits in its dock for (NextDrag docks it,
-- NextSeller): its sale (SectionOffer).
---@param section NextSection
---@return NextDockOffer
function vendorProto:SaleOffer(section)
  return self:SectionOffer(section, {})
end

-- SectionOffer is what a backpack section waiting in the vendor's dock is for (NextDockOffer), read from
-- its section's items as they are each time. A sale: of a dragged section, what of it the vendor buys
-- (SaleOf), sold as it docks when buyback keeps all of it, else once double-clicked; of a category Auto
-- Sell offers (automation), what it sells (Automation:SaleOffer), once double-clicked. The seller sells
-- it one item at a time while the card says how far it is; once it ends the section flies into the
-- vendor, or goes back to the backpack with what the sale left in the bags: what the merchant did not
-- take (refused items stay in the bags until a merchant buys them; asked), and what it left out (no
-- merchant buys it, an equipment set, a refundable purchase). Then, for a category, what is left to
-- destroy, glowing in the theme's destroy color, one item per click (Automation:DestroyNext; a double
-- click is two clicks, OnDoubleClick blocking the second OnClick, warcraft.wiki.gg). A right click stops
-- what is left of a sale (cancel).
---@param section NextSection
---@param opts {automation?: boolean, phase?: "confirm"|"destroy"}
---@return NextDockOffer
function vendorProto:SectionOffer(section, opts)
  local function sectionItems()
    return nextDrag:SectionItems(section)
  end
  local function ctxOf()
    return context:New('NextVendor_Offer')
  end
  local function saleOf(ctx)
    if not opts.automation then
      return self:SaleOf(sectionItems())
    end
    local sale = {}
    for _, entry in ipairs(automation:SaleOffer(ctx, sectionItems())) do
      table.insert(sale, entry.data)
    end
    return sale
  end
  local phase = opts.phase
  if phase == nil then
    phase = #saleOf(ctxOf()) > BUYBACK_KEEPS and "confirm" or "selling"
  end
  local offer, job, total, entry = {}, nil, 0, nil
  local function destroyLeft(ctx)
    return opts.automation and #automation:DestroyLeft(ctx, sectionItems()) > 0
  end
  -- leftBehind says whether a sale left any of the section's items in the bags: one of them, or a pile
  -- its virtual stack hides, that it did not sell (refused, never sent, or left out of it: no merchant
  -- buys it, an equipment set, a refundable purchase) and whose slot still holds an item. WithStacks
  -- names every pile of the same item: one on a button of its own (at a merchant each one, unmergeAtShop)
  -- can be another section's, and one hidden is the section's only under a root that is.
  local function leftBehind(sold)
    local list, own, soldSlots = sectionItems(), {}, {}
    for _, data in ipairs(list) do
      own[data.bagid .. "_" .. data.slotid] = true
    end
    for _, item in ipairs(sold.sold) do
      soldSlots[item.bag .. "_" .. item.slot] = true
    end
    local slotInfo = items:GetAllSlotInfo()[const.BAG_KIND.BACKPACK]
    local visible = slotInfo:GetVisibleItems()
    for _, data in ipairs(sectionFrame:WithStacks(list)) do
      local key = data.bagid .. "_" .. data.slotid
      local ours = own[key] or (visible[key] == nil and own[slotInfo.stacks:GetStackInfo(data.itemHash).rootItem])
      if ours and not soldSlots[key] and C_Container.GetContainerItemInfo(data.bagid, data.slotid) ~= nil then
        return true
      end
    end
    return false
  end
  -- after says what follows a sale: what is left to destroy, else the section goes back to the backpack
  -- with what the sale left in the bags, else it flies into the vendor.
  local function after(sold)
    if destroyLeft(ctxOf()) then
      phase = "destroy"
      return "stay"
    end
    if sold == nil or leftBehind(sold) then
      return "back"
    end
    return "moved"
  end
  local function start(ctx)
    local sale = saleOf(ctx)
    if #sale == 0 or self.closing or not self.atMerchant then
      return false
    end
    phase, total = "selling", #sale
    job = seller:Sell(sale, {
      stillOpen = function() return self.atMerchant end,
      onProgress = function()
        if entry then
          nextDock:Refresh(entry)
        end
      end,
      onDone = function(done)
        if entry then
          nextDock:Answer(entry, after(done))
        end
      end,
    })
    return true
  end
  local function destroyOne(ctx)
    automation:DestroyNext(ctx, sectionItems())
    if #automation:DestroyLeft(ctx, sectionItems()) > 0 then
      return "stay"
    end
    return "moved"
  end
  offer.docked = function(e)
    entry = e
    if phase == "selling" and not start(ctxOf()) then
      nextDock:Answer(e, "back")
    end
  end
  offer.text = function()
    local ctx = ctxOf()
    if phase == "selling" then
      local left = job and seller:Left(job) or 0
      return format(L:G("Selling %d of %d..."), total - left, total), L:G("One item at a time, as the merchant accepts them."),
        L:G("Right-click to stop")
    end
    if phase == "confirm" then
      local n = #saleOf(ctx)
      return format(n == 1 and L:G("Sell %d item?") or L:G("Sell %d items?"), n),
        n > BUYBACK_KEEPS and format(L:G("Only the last %d items sold can be bought back."), BUYBACK_KEEPS)
          or L:G("You can buy them back."),
        L:G("Double-click to sell · Right-click to cancel")
    end
    local n = #automation:DestroyLeft(ctx, sectionItems())
    return format(n == 1 and L:G("Destroy %d item") or L:G("Destroy %d items"), n), L:G("No merchant buys these."),
      L:G("Click to destroy next · Right-click to cancel")
  end
  offer.color = function()
    return phase == "destroy" and style.Theme.Dock.DestroyColor or nil
  end
  offer.confirm = function(ctx)
    if phase == "destroy" then
      return destroyOne(ctx)
    end
    if phase ~= "confirm" then
      return nil
    end
    if start(ctx) then
      return "stay"
    end
    return after(nil)
  end
  offer.click = function(ctx)
    if phase == "destroy" then
      return destroyOne(ctx)
    end
    return nil
  end
  -- A sale already ended is no longer selling: cancelling it does nothing (Seller:Cancel).
  offer.cancel = function()
    local running = job
    job = nil
    if running then
      seller:Cancel(running)
    end
  end
  offer.tooltip = function(owner)
    if phase ~= "destroy" then
      return
    end
    local next = automation:DestroyLeft(ctxOf(), sectionItems())[1]
    if next == nil then
      return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetBagItem(next.data.bagid, next.data.slotid)
    GameTooltip:AddLine(L:G("Click to destroy it."), style:RGBA(style.Theme.Dock.DestroyColor))
    GameTooltip:Show()
  end
  return offer
end

-- SellCursorItem sells the item on the cursor (NextMerchant:SellCursorItem).
function vendorProto:SellCursorItem()
  merchant:SellCursorItem()
end

---@return string
function vendorProto:PlaceCursorItem()
  self:SellCursorItem()
  return "sold"
end

---@param section NextSection
function vendorProto:OnHeaderDragStart(section)
  local _ = section
end

---@param section NextSection
function vendorProto:OnHeaderDragStop(section)
  local _ = section
end

---@param ctx Context
---@param section NextSection
---@param button string
function vendorProto:OnHeaderClick(ctx, section, button)
  local _, _, _ = ctx, section, button
  self:SellCursorItem()
end

---@param ctx Context
---@param section NextSection
function vendorProto:OnHeaderReceiveDrag(ctx, section)
  local _, _ = ctx, section
  self:SellCursorItem()
end

---@param section NextSection
function vendorProto:OnHeaderEnter(section)
  GameTooltip:SetOwner(section.header, "ANCHOR_RIGHT")
  GameTooltip:SetText(section.name, 1, 1, 1, 1, true)
  GameTooltip:Show()
end

-- SaleOf returns what of a backpack section dropped on the vendor sells: every item and every pile
-- its virtual stack hides (sectionFrame:WithStacks, what Move Categories sells), in the backpack's
-- bags, once each, leaving out what the vendor does not buy (hasNoValue), refundable purchases,
-- which Blizzard asks about before refunding them (ContainerFrame_GetExtendedPriceString), and what
-- this merchant refused (Seller:Refuses: it stays in the bags until a merchant buys it).
---@param list ItemData[]
---@return ItemData[]
function vendorProto:SaleOf(list)
  local sale, seen = {}, {}
  for _, data in ipairs(sectionFrame:WithStacks(list)) do
    local bag, slot = data.bagid, data.slotid
    local key = bag .. "_" .. slot
    if not seen[key] and const.BACKPACK_BAGS[bag] ~= nil then
      seen[key] = true
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and not info.hasNoValue and not C_Item.CanBeRefunded(ItemLocation:CreateFromBagAndSlot(bag, slot))
        and not seller:Refuses(data) then
        table.insert(sale, data)
      end
    end
  end
  return sale
end

-- SellJunk sells the junk in the bags: through Blizzard's own Sell All Junk where the client has
-- it (its confirmation included), else after asking, through the seller, one item at a time while the
-- vendor is open.
function vendorProto:SellJunk()
  if merchant:HasSellAllJunk() then
    merchant:SellAllJunk()
    return
  end
  local n = merchant:NumJunk()
  if n == 0 then
    return
  end
  question:YesNo(L:G("Sell Junk"),
    format(L:G("Sell %d junk items? Only the last 12 items sold can be bought back."), n),
    function()
      seller:Sell(merchant:JunkSlots(), { stillOpen = function() return self.atMerchant end })
    end, function() end)
end

-- RepairAll repairs everything, from the guild bank with guild, as Blizzard's repair buttons do.
---@param guild boolean
function vendorProto:RepairAll(guild)
  if guild and not CanGuildBankRepair() then
    return
  end
  merchant:RepairAll(guild)
  PlaySound(SOUNDKIT.ITEM_REPAIR)
  GameTooltip:Hide()
end

-- RepairLines tells what repairing everything costs, and who pays: the player's money, or the guild's up to what the
-- player may withdraw (Blizzard's repair buttons' tooltips); each line { text, r, g, b }.
---@param guild boolean
---@return table[]
function vendorProto:RepairLines(guild)
  local cost, canRepair = GetRepairAllCost()
  if not canRepair or cost <= 0 then
    return { { L:G("Nothing requires repair"), 1, 1, 1 } }
  end
  local lines = { { L:G("Repair all: ") .. GetMoneyString(cost, true), 1, 1, 1 } }
  if guild then
    local amount = GetGuildBankWithdrawMoney()
    local funds = GetGuildBankMoney()
    if amount == -1 then
      amount = funds
    else
      amount = math.min(amount, funds)
    end
    table.insert(lines, { L:G("The guild pays up to ") .. GetMoneyString(amount, true), 0.8, 0.8, 0.8 })
  elseif cost > GetMoney() then
    table.insert(lines, { L:G("You do not have enough money"), 1, 0.25, 0.25 })
  end
  return lines
end

-- RepairTooltip is a repair button's tooltip: RepairLines.
---@param guild boolean
function vendorProto:RepairTooltip(guild)
  for _, line in ipairs(self:RepairLines(guild)) do
    GameTooltip:AddLine(line[1], line[2], line[3], line[4])
  end
end

-- RepairText is RepairLines as the bag button's menu entry's tooltip (Header.Buttons.Menu).
---@param guild boolean
---@return string
function vendorProto:RepairText(guild)
  return nextMenuButton:Text(self:RepairLines(guild))
end

-- OpenFilter opens Blizzard's merchant filters as a menu (MerchantFrame_OnLoad's): each spec, the
-- class, Bind on Equip, everything; from the filter button, or from the bag button when the theme puts the header's
-- row in its menu (the filter button is not seen then).
function vendorProto:OpenFilter()
  local function isSelected(filter)
    return GetMerchantFilter() == filter
  end
  local function setSelected(filter)
    SetMerchantFilter(filter)
  end
  local owner = self.filterButton:IsVisible() and self.filterButton or self.menuButton.frame
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:SetTag("MENU_MERCHANT_FRAME")
    for index = 1, GetNumSpecializations() do
      local _, name = C_SpecializationInfo.GetSpecializationInfo(index)
      root:CreateRadio(name, isSelected, setSelected, LE_LOOT_FILTER_SPEC1 + index - 1)
    end
    root:CreateRadio(L:G("All Specializations"), isSelected, setSelected, LE_LOOT_FILTER_CLASS)
    root:CreateDivider()
    root:CreateRadio(L:G("Bind on Equip"), isSelected, setSelected, LE_LOOT_FILTER_BOE)
    root:CreateRadio(L:G("All"), isSelected, setSelected, LE_LOOT_FILTER_ALL)
  end)
end

-- KnownIconKey is the Hide Known Items button's icon for the setting's state: an eye while known items show, the eye
-- struck through while they are hidden.
---@return string
function vendorProto:KnownIconKey()
  return database:GetNextVendorHideKnown() and "knownButtonHidden" or "knownButtonShown"
end

-- KnownTooltip says what a click on the Hide Known Items button does.
function vendorProto:KnownTooltip()
  if database:GetNextVendorHideKnown() then
    GameTooltip:SetText(L:G("Show Known Items"), 1, 1, 1, 1, true)
    GameTooltip:AddLine(L:G("Display items already known on the Buy tab again."), nil, nil, nil, true)
  else
    GameTooltip:SetText(L:G("Hide Known Items"), 1, 1, 1, 1, true)
    GameTooltip:AddLine(L:G("Omit from the Buy tab every item whose tooltip displays Already known and every heirloom you have collected, except items in the Shopping List section."), nil, nil, nil, true)
  end
end

-- ToggleHideKnown switches Hide Known Items, the settings window's own setting (config/catalog.lua), and sends what its
-- row sends, so the vendor, the button and an open settings window follow the change the same way from either.
---@param ctx Context
function vendorProto:ToggleHideKnown(ctx)
  database:SetNextVendorHideKnown(not database:GetNextVendorHideKnown())
  events:SendMessage(ctx, "vendor/HideKnownChanged")
end

-- OnHideKnownChanged draws the button for the setting's state (its tooltip too, while it shows it) and Buy again while
-- the vendor shows.
---@param ctx Context
function vendorProto:OnHideKnownChanged(ctx)
  local button = self.knownButton
  self:SetHeaderIcon(button, self:KnownIconKey())
  if GameTooltip:IsOwned(button) then
    button:GetScript("OnEnter")(button)
  end
  self:Refresh(ctx)
end

-- WatchKind follows the vendor: it opens and closes with it, draws again when what it sells or
-- what the player has changes, and when item data arrives.
function vendorProto:WatchKind()
  events:RegisterEvent("MERCHANT_SHOW", function(ctx) self:OnMerchantShow(ctx) end)
  events:RegisterEvent("MERCHANT_CLOSED", function(ctx) self:OnMerchantClosed(ctx) end)
  -- A sale changes buyback with MERCHANT_UPDATE: Blizzard's last sold item is drawn again on it (MerchantItemBuybackButton_OnLoad).
  events:RegisterEvent("MERCHANT_UPDATE", function(ctx)
    self:NoteBuyback()
    self:Refresh(ctx)
  end)
  events:RegisterEvent("MERCHANT_FILTER_ITEM_UPDATE", function(ctx) self:Refresh(ctx) end)
  for _, event in ipairs({ "UPDATE_INVENTORY_DURABILITY", "PLAYER_MONEY", "BAG_UPDATE_DELAYED" }) do
    events:RegisterEvent(event, function(ctx)
      if self.frame:IsShown() then
        self:UpdateHeader()
        self:Draw(ctx)
      end
    end)
  end
  if C_MerchantFrame and C_MerchantFrame.GetMerchantCurrencies then
    events:RegisterEvent("CURRENCY_DISPLAY_UPDATE", function(ctx) self:Refresh(ctx) end)
  end
  events:BucketEvent("GET_ITEM_INFO_RECEIVED", function(ctx) self:Refresh(ctx) end, function()
    return self.frame:IsShown()
  end)
  -- What waits for the player (OfferAutomation): once the backpack or the vendor has slid in, when the
  -- backpack draws again, and when a category's automation changes.
  for _, message in ipairs({ "next/PanelShown", "bags/Draw/Backpack/Done", "automation/Changed", "categories/Changed" }) do
    events:RegisterMessage(message, function(ctx) self:OfferAutomation(ctx) end)
  end
  -- The Shopping List follows the list (it is offered as a draw binds it, OfferShoppingList).
  events:RegisterMessage("shoppingList/Changed", function(ctx) self:Refresh(ctx) end)
  events:RegisterMessage("vendor/HideKnownChanged", function(ctx) self:OnHideKnownChanged(ctx) end)
end
