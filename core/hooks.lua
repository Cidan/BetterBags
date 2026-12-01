local addonName = ... ---@type string

---@class BetterBags: AceAddon
---@field backpackShouldOpen boolean
---@field backpackShouldClose boolean
---@field atInteracting boolean
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)
---@cast addon +AceHook-3.0

---@class Debug: AceModule
local debug = addon:GetModule('Debug')

---@class Events: AceModule
local events = addon:GetModule('Events')

---@class Context: AceModule
local context = addon:GetModule('Context')

---@class Constants: AceModule
local const = addon:GetModule('Constants')

---@class Database: AceModule
local database = addon:GetModule('Database')

addon.backpackShouldOpen = false
addon.backpackShouldClose = false

-- The interactions that open and close the backpack, each by its name in Enum.PlayerInteractionType: what the
-- backpack does at each is the player's choice (DB:GetInteractionBags, interaction-bags.md). A banker that opens the
-- bank with no gossip first sends CharacterBanker, which follows the Bank choice ("Banker").
local interactionEvents = {
  [Enum.PlayerInteractionType.TradePartner] = "TradePartner",
  [Enum.PlayerInteractionType.Banker] = "Banker",
  [Enum.PlayerInteractionType.CharacterBanker] = "Banker",
  [Enum.PlayerInteractionType.Merchant] = "Merchant",
  [Enum.PlayerInteractionType.MailInfo] = "MailInfo",
  [Enum.PlayerInteractionType.Auctioneer] = "Auctioneer",
  [Enum.PlayerInteractionType.GuildBanker] = "GuildBanker",
  [Enum.PlayerInteractionType.VoidStorageBanker] = "VoidStorageBanker",
  [Enum.PlayerInteractionType.ScrappingMachine] = "ScrappingMachine",
  [Enum.PlayerInteractionType.ItemUpgrade] = "ItemUpgrade",
}

-- The Account (warband) banker only exists on clients with a warbank. WoW:
-- Forever (Camelot) has none, so don't register its interaction (Enum.
-- PlayerInteractionType.AccountBanker may not even exist there).
if addon.hasWarbank then
  interactionEvents[Enum.PlayerInteractionType.AccountBanker] = "AccountBanker"
end

-- The interaction whose window is open, by its name in interactionEvents, or nil. A window's hide clears only its own
-- name: walking from a mailbox to a vendor, the vendor's show can come before the mailbox's hide.
local openInteraction = nil

-- Whether the Character panel is open on any of its tabs (Blizzard's CharacterFrame, or the window another addon shows in
-- its place, §6b), whether the last hide of Blizzard's was its parent's (a movie hides UIParent; Alt+Z closes every window
-- first), whose next show is the parent's too, and whether another addon's window stands in for Blizzard's
-- (interaction-bags.md §6).
local characterPanelOpen = false
local characterPanelHiddenByParent = false
local characterPanelReplaced = false

-- SetBlizzardBankType sets the bank type of Blizzard's hidden BankPanel, which decides where
-- right-click deposits go. Its own function so the profiler measures it: inline Blizzard calls
-- are not measured (perf-profiler.md §2). Do not inline it.
---@param bankType Enum.BankType
function addon.SetBlizzardBankType(bankType)
  if BankPanel and BankPanel.SetBankType then
    BankPanel:SetBankType(bankType)
  end
end

-- TriggerItemContextChanged makes every shown item button re-check whether it matches the open
-- window. Its own function so the profiler measures it, like SetBlizzardBankType.
function addon.TriggerItemContextChanged()
  ItemButtonUtil.TriggerEvent(ItemButtonUtil.Event.ItemContextChanged)
end

-- interactionRecalculation is what an interaction window opening or closing recalculates:
-- always the backpack (its grey-out depends on the open window), and the bank only when its
-- committed stacks were built under the other interaction state, its only input that depends
-- on it (items:NeedsInteractionRecalculation).
---@return table options for bags/Rederive
local function interactionRecalculation()
  local items = addon:GetModule('Items')
  return {
    resetLayout = true,
    backpack = true,
    bank = items:NeedsInteractionRecalculation(const.BAG_KIND.BANK),
    categoriesUnchanged = true,
  }
end

function addon.ForceHideBlizzardBags()
  for i = 1, NUM_TOTAL_BAG_FRAMES, 1 do
    CloseBag(i)
  end
end

function addon.ForceShowBlizzardBags()
  for i = 1, NUM_TOTAL_BAG_FRAMES, 1 do
    OpenBag(i)
  end
end

---@param ctx Context
function addon.OnUpdate(ctx)
  if addon.backpackShouldOpen then
    debug:Log('Hooks', 'OnUpdate', addon.backpackShouldOpen, addon.backpackShouldClose)
    addon.backpackShouldOpen = false
    addon.backpackShouldClose = false
    addon.Bags.Backpack:Show(ctx)
    addon:UpdateButtonHighlight()
    if addon.atInteracting then
      events:SendMessage(ctx, 'bags/Rederive', interactionRecalculation())
    end
  elseif addon.backpackShouldClose then
    debug:Log('Hooks', 'OnUpdate', addon.backpackShouldOpen, addon.backpackShouldClose)
    addon.backpackShouldClose = false
    addon.Bags.Backpack:Hide(ctx)
    addon:UpdateButtonHighlight()
  end
end

-- OpenInteractionWindow runs as an interaction window shows (PLAYER_INTERACTION_MANAGER_FRAME_SHOW). It returns what it
-- did, and then the name whose choice it read: "opened", "unchanged" (Leave Alone), "game menu" (the game menu is open,
-- nothing done), or "not followed" alone (an interaction type not in interactionEvents).
---@param ctx Context
---@param interactionType Enum.PlayerInteractionType
---@return string, string?
function addon.OpenInteractionWindow(ctx, _, interactionType)
  local name = interactionEvents[interactionType]
  if name == nil then return "not followed" end
  if GameMenuFrame:IsShown() then
    return "game menu", name
  end
  debug:Log("Interaction", "OpenInteractionWindow", interactionType)
  if interactionType == Enum.PlayerInteractionType.AccountBanker then
    addon.atWarbank = true
  elseif interactionType == Enum.PlayerInteractionType.Auctioneer then
    addon.atAuctionHouse = true
  end
  addon.atInteracting = true
  openInteraction = name
  -- Left alone, the backpack is recalculated for the window here, as opening it would have (OnUpdate).
  if database:GetInteractionBags(name) == "none" then
    events:SendMessage(ctx, 'bags/Rederive', interactionRecalculation())
    return "unchanged", name
  end
  addon.backpackShouldOpen = true
  events:SendMessageLater(ctx, 'bags/OpenClose')
  return "opened", name
end

-- CloseInteractionWindow runs as an interaction window hides (PLAYER_INTERACTION_MANAGER_FRAME_HIDE). It returns what
-- it did, and then the name whose choice it read: "closed", "unchanged" (Open Only or Leave Alone), "character panel"
-- (left open for the Character panel), or "not followed" alone.
---@param ctx Context
---@param interactionType Enum.PlayerInteractionType
---@return string, string?
function addon.CloseInteractionWindow(ctx, _, interactionType)
  local name = interactionEvents[interactionType]
  if name == nil then return "not followed" end
  debug:Log("Interaction", "CloseInteractionWindow", interactionType)
  addon.atInteracting = false
  addon.atWarbank = false
  addon.atAuctionHouse = false
  if openInteraction == name then
    openInteraction = nil
  end
  events:SendMessage(ctx, 'bags/Rederive', interactionRecalculation())
  if database:GetInteractionBags(name) ~= "openClose" then
    return "unchanged", name
  end
  -- The Character panel is still open and opens the backpack: it closes with the panel.
  if characterPanelOpen and database:GetInteractionBags("CharacterFrame") ~= "none" then
    return "character panel", name
  end
  addon.backpackShouldClose = true
  events:SendMessageLater(ctx, 'bags/OpenClose')
  return "closed", name
end

-- CharacterPanelShown runs as Blizzard's Character panel (CharacterFrame) shows, on any of its tabs (hooked in
-- addon:OnEnable). It returns what it did: what CharacterPanelOpened returned, "parent" (the show of a parent that hid
-- the panel, which opens nothing) or "replaced" (another addon's window stands in for the panel, ReplaceCharacterPanel).
---@param ctx Context
---@return string
function addon.CharacterPanelShown(ctx)
  if characterPanelReplaced then
    return "replaced"
  end
  if characterPanelHiddenByParent then
    characterPanelHiddenByParent = false
    return "parent"
  end
  return addon.CharacterPanelOpened(ctx)
end

-- CharacterPanelHidden runs as Blizzard's Character panel hides. It returns what it did: what CharacterPanelClosed
-- returned, "parent" (its own shown flag still set: a parent hid it, which closes nothing) or "replaced".
---@param ctx Context
---@param frame Frame CharacterFrame
---@return string
function addon.CharacterPanelHidden(ctx, frame)
  if characterPanelReplaced then
    return "replaced"
  end
  if frame:IsShown() then
    characterPanelHiddenByParent = true
    return "parent"
  end
  characterPanelHiddenByParent = false
  return addon.CharacterPanelClosed(ctx)
end

-- CharacterPanelOpened runs as the Character panel opens (CharacterPanelShown, or the integration of the addon whose
-- window stands in for it): the backpack opens unless the panel is set to Leave Alone, saved as "CharacterFrame" beside
-- the interactions (interaction-bags.md §6). The panel dims nothing in the bags, so it sends no recalculation and leaves
-- atInteracting as it is. A backpack already open is asked nothing: at an interaction, opening it again sends the
-- interaction's recalculation (OnUpdate), whose resetLayout sorts the backpack afresh. A close asked for in the same
-- frame (an interaction's hide) is still overridden by the open. It returns what it did: "opened", "unchanged" (Leave
-- Alone) or "already open".
---@param ctx Context
---@return string
function addon.CharacterPanelOpened(ctx)
  characterPanelOpen = true
  if database:GetInteractionBags("CharacterFrame") == "none" then
    return "unchanged"
  end
  local backpack = addon.Bags.Backpack
  if backpack:IsShown() and not backpack:IsClosing() and not addon.backpackShouldClose then
    return "already open"
  end
  debug:Log("Interaction", "CharacterPanelOpened")
  addon.backpackShouldOpen = true
  events:SendMessageLater(ctx, 'bags/OpenClose')
  return "opened"
end

-- CharacterPanelClosed runs as the Character panel closes: set to Open and Close, the backpack closes, unless an
-- interaction window that opens the backpack is still open, which closes it as that window closes. It returns what it
-- did: "closed", "unchanged" (Open Only or Leave Alone) or "interaction" (left open for that window).
---@param ctx Context
---@return string
function addon.CharacterPanelClosed(ctx)
  characterPanelOpen = false
  if database:GetInteractionBags("CharacterFrame") ~= "openClose" then
    return "unchanged"
  end
  if openInteraction ~= nil and database:GetInteractionBags(openInteraction) ~= "none" then
    return "interaction"
  end
  debug:Log("Interaction", "CharacterPanelClosed")
  addon.backpackShouldClose = true
  events:SendMessageLater(ctx, 'bags/OpenClose')
  return "closed"
end

-- ReplaceCharacterPanel is called by the integration of an addon whose window stands in for Blizzard's Character panel
-- (GW2_UI, integrations/gw2ui.lua, interaction-bags.md §6b): Blizzard's show and hide count no more, and the panel counts
-- as closed until that window opens (CharacterPanelOpened).
function addon.ReplaceCharacterPanel()
  characterPanelReplaced = true
  characterPanelHiddenByParent = false
  characterPanelOpen = false
end

---@param ctx Context
---@param interactingFrame? Frame
function addon:ToggleAllBags(ctx, interactingFrame)
  if interactingFrame ~= nil then return end
  ctx = ctx or context:New('ToggleAllBags')
  debug:Log('Hooks', 'ToggleAllBags')
  if addon.Bags.Backpack:IsShown() then
    addon.backpackShouldClose = true
  else
    addon.backpackShouldOpen = true
  end
  events:SendMessage(ctx, 'bags/OpenClose')
end

---@param interactingFrame Frame
function addon:CloseSpecialWindows(interactingFrame)
  if interactingFrame ~= nil then return end

  local ctx = context:New('CloseSpecialWindows')
  ---@class Async: AceModule
  local async = addon:GetModule('Async')

  debug:Log('Hooks', 'CloseSpecialWindows')
  addon.backpackShouldClose = true
  if not addon.isRetail and addon.Bags.Bank then
    async:AfterCombat(ctx, function(ectx)
      addon.Bags.Bank:Hide(ectx)
      addon.Bags.Bank:SwitchToBankAndWipe(ectx)
    end)
  end
  events:SendMessage(ctx, 'addon/CloseSpecialWindows')

  -- Call CloseBankFrame() to exit banking mode and trigger BANKFRAME_CLOSED event.
  -- This is safe here (SecureHook runs after Blizzard's function completes).
  -- CRITICAL: Do NOT call this from OnHide - that runs in protected context and causes taint.
  if C_Bank then
    C_Bank.CloseBankFrame()
  else
    CloseBankFrame()
  end

  events:SendMessageLater(ctx, 'bags/OpenClose')
end

---@param ctx Context
---@param interactingFrame Frame
function addon.CloseBank(ctx, _, interactingFrame)
  debug:Log('Hooks', 'CloseBank')
  if interactingFrame ~= nil then return end
  if addon.Bags.Bank then
    addon.Bags.Bank:Hide(ctx)
    addon.Bags.Bank:SwitchToBankAndWipe(ctx)
  end

  -- Hide BankPanel in event handler context (safe from taint)
  -- This must happen AFTER the bank frame is hidden to prevent taint
  if BankPanel then
    BankPanel:Hide()
    -- Camelot: BankPanel.MoneyDisplay (BankBagCostMoneyDisplayMixin -- the "cost of the next
    -- bank tab" money frame) registers PLAYER_MONEY at login and stays registered, because
    -- BetterBags reparents BankFrame under a permanently-hidden frame (HideBlizzardBags), so
    -- MoneyDisplay is never effectively visible and its OnHide never fires. Event registration
    -- is independent of shown state, so Hide() does NOT unregister it (verified live:
    -- registered=true, shown=false). Left live, a gold change while away from the bank (e.g.
    -- looting) runs Blizzard's OnShowOrHideBagCost with a nil BankFrame:GetActiveBankType()
    -- (gated on BankPanel:IsShown(), which we just set false) and crashes on
    -- C_Bank.FetchNumPurchasedBankTabs(nil). We therefore UnregisterEvent it directly, in this
    -- taint-safe event context. Nil-guarded, so live retail (no MoneyDisplay) is unaffected.
    -- See camelot-forever.md.
    if BankPanel.MoneyDisplay then
      BankPanel.MoneyDisplay:UnregisterEvent("PLAYER_MONEY")
    end
  end

  events:SendMessage(ctx, 'bags/BankClosed')
end
