---@diagnostic disable: duplicate-set-field,duplicate-doc-field,deprecated
local addonName = ... ---@type string

---@class BetterBags: AceAddon
---@field _buttons CheckButton[]|MainMenuBagButton[]
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)
---@cast addon +AceHook-3.0

---@class Database: AceModule
local database = addon:GetModule('Database')

---@class BagSystem: AceModule
local bagSystem = addon:GetModule('BagSystem')

---@class Constants: AceModule
local const = addon:GetModule('Constants')

---@class Items: AceModule
local items = addon:GetModule('Items')

---@class ItemFrame: AceModule
local itemFrame = addon:GetModule('ItemFrame')

---@class Events: AceModule
local events = addon:GetModule('Events')

---@class MasqueTheme: AceModule
local masque = addon:GetModule('Masque')

---@class SectionFrame: AceModule
local sectionFrame = addon:GetModule('SectionFrame')

---@class Categories: AceModule
local categories = addon:GetModule('Categories')

---@class ContextMenu: AceModule
local contextMenu = addon:GetModule('ContextMenu')

---@class Config: AceModule
local config = addon:GetModule('Config')

---@class Config: AceModule
local currency = addon:GetModule('Currency')

---@class Search: AceModule
local search = addon:GetModule('Search')

---@class ConsolePort: AceModule
local consoleport = addon:GetModule('ConsolePort')

---@class Gamepad: AceModule
local gamepad = addon:GetModule('Gamepad')

---@class Pawn: AceModule
local pawn = addon:GetModule('Pawn')

---@class Question: AceModule
local question = addon:GetModule('Question')

---@class SimpleItemLevel: AceModule
local simpleItemLevel = addon:GetModule('SimpleItemLevel')

---@class QuickFindIntegration: AceModule
local quickfind = addon:GetModule('QuickFind')

---@class GW2UI: AceModule
local gw2ui = addon:GetModule('GW2UI')

---@class Refresh: AceModule
local refresh = addon:GetModule('Refresh')

---@class ItemLoader: AceModule
local itemLoader = addon:GetModule('ItemLoader')


---@class Views: AceModule
local views = addon:GetModule('Views')

---@class Async: AceModule
local async = addon:GetModule('Async')

---@class Context: AceModule
local context = addon:GetModule('Context')

---@class Debug: AceModule
local debug = addon:GetModule('Debug')

---@class Form: AceModule
local form = addon:GetModule('Form')

---@class Perf: AceModule
local perf = addon:GetModule('Perf')

---@class PerfSessions: AceModule
local perfSessions = addon:GetModule('PerfSessions')

---@class BagFrames
---@field Backpack Bag
---@field Bank Bag
addon.Bags = {}

---@type NextVendorPanel? BetterBags Next's vendor (next.md §10), made only while BetterBags Next is on.
addon.Vendor = nil

addon.atBank = false
addon.atWarbank = false
addon.atAuctionHouse = false

-- BetterBags_ToggleBags is a wrapper function for the ToggleAllBags function.
function BetterBags_ToggleBags()
  local ctx = context:New('BetterBags_ToggleBags')
  addon:ToggleAllBags(ctx)
end

local function CheckKeyBindings()
  if InCombatLockdown() then
    addon._bindingFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  addon._bindingFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
  ClearOverrideBindings(addon._bindingFrame)
  local bindings = {
    "TOGGLEBACKPACK",
    "TOGGLEREAGENTBAG",
    "TOGGLEBAG1",
    "TOGGLEBAG2",
    "TOGGLEBAG3",
    "TOGGLEBAG4",
    "OPENALLBAGS"
  }
  for _, binding in pairs(bindings) do
    local key, otherkey = GetBindingKey(binding)
    if key ~= nil then
      SetOverrideBinding(addon._bindingFrame, true, key, "BETTERBAGS_TOGGLEBAGS")
    end
    if otherkey ~= nil then
      SetOverrideBinding(addon._bindingFrame, true, otherkey, "BETTERBAGS_TOGGLEBAGS")
    end
  end
end

local function applyCompat()
  C_Timer.After(5, function()
    if C_AddOns.IsAddOnLoaded("BetterBagsElvUISkin") then
      question:Alert("Disable ElvUI Plugin", "The ElvUI BetterBags plugin you have installed is not compatible with BetterBags. It has been disabled -- please reload your UI to apply the changes.")
      C_AddOns.DisableAddOn("BetterBagsElvUISkin")
    end
  end)

  -- PatchWerk breaks every WoW addon by patching functions globally, even addons
  -- it is not configured to patch. Detect it early and force the user to disable it.
  C_Timer.After(2, function()
    if C_AddOns.IsAddOnLoaded("PatchWerk") then
      StaticPopupDialogs["BETTERBAGS_PATCHWERK_CONFLICT"] = {
        text = "BetterBags has detected that the addon |cFFFF4400PatchWerk|r is loaded.\n\nPatchWerk breaks every WoW addon, even addons it is not configured to patch. You must disable PatchWerk entirely for BetterBags and other addons to work correctly.\n\nClick 'Disable & Reload' to disable PatchWerk and reload your UI.",
        button1 = "Disable & Reload",
        timeout = 0,
        whileDead = true,
        hideOnEscape = false,
        preferredIndex = 3,
        OnAccept = function()
          C_AddOns.DisableAddOn("PatchWerk")
          ReloadUI()
        end,
      }
      StaticPopup_Show("BETTERBAGS_PATCHWERK_CONFLICT")
    end
  end)
end

-- OnInitialize is called when the addon is loaded.
function addon:OnInitialize()
  -- 1. Core and Utilities
  events:Init()
  -- The profiler comes up before everything else it can measure: a capture armed for this
  -- reload installs its wrappers here, so every Init below is part of the session.
  perf:Init()
  perfSessions:Init()
  perfSessions:StartIfArmed()
  addon:GetModule('RenderRecorder'):Init()
  addon:GetModule('PixelAudit'):Init()
  addon:GetModule('Simulator'):Init()
  debug:Init()
  async:Init()
  addon:GetModule('Bucket'):Init()

  -- 2. Database (DB must be initialized before other data/UI modules read config)
  database:Init()

  -- 3. Data Models and Scanners
  addon:GetModule('TooltipScanner'):Init()
  itemLoader:Init()
  addon:GetModule('GuildBank'):Init()
  categories:Init()
  addon:GetModule('Groups'):Init()
  addon:GetModule('EquipmentSets'):Init()
  search:Init()
  items:Init()
  refresh:Init()
  addon:GetModule('Seller'):Init()
  addon:GetModule('Automation'):Init()
  addon:GetModule('Currencies'):Init()
  addon:GetModule('FoodDrink'):Init()

  -- 4. Themes and Presentation Frames
  addon:GetModule('Render'):Init()
  addon:GetModule('Motion'):Init()
  addon:GetModule('Window'):Init()
  addon:GetModule('Sonata'):Init()
  -- BetterBags Next's look, from its saved theme, before any of its panels is made.
  addon:GetModule('SonataNext'):Init()
  -- Its pixel grid (docs/next-pixel-perfect.md): the theme is applied again when the grid changes.
  addon:GetModule('NextPixel'):Init()
  -- The shatter layer's pools and the shards flying on it (next-themes.md §22).
  addon:GetModule('NextShatter'):Init()
  -- The smoke and bats layers' pools and the puffs and bats living out on them (next-themes.md §23).
  addon:GetModule('NextSmoke'):Init()
  addon:GetModule('NextBats'):Init()
  -- The beam layer's pool and the beams going out on it (next-themes.md §24).
  addon:GetModule('NextBeam'):Init()
  -- The paper layer's pool and the sheets going on it (next-themes.md §25).
  addon:GetModule('NextPaper'):Init()
  -- The sheen layer's pool and the bands of light crossing on it (next-themes-glass.md §26).
  addon:GetModule('NextSheen'):Init()
  -- The client's fonts its roles copy, rewritten by UI addons once the game has loaded (docs/next-gw2-theme.md).
  addon:GetModule('SonataNext'):WatchClientFonts()
  -- The player's Animation switches, laid over the theme in use as they change (next-themes.md §20).
  addon:GetModule('SonataNext'):WatchAnimation()
  -- BetterBags Next's settings window (next-settings.md §3): built the first time it opens.
  addon:GetModule('NextSettings'):Init()
  -- Its Help page starts each session on its home (help.md §4).
  addon:GetModule('NextSettingsHelp'):Init()
  addon:GetModule('NextSettingsContent'):Init()
  addon:GetModule('Tabs'):Init()
  itemFrame:Init()
  sectionFrame:Init()
  contextMenu:Init()
  addon:GetModule('BagButton'):Init()
  addon:GetModule('ItemRowFrame'):Init()
  bagSystem:Init()

  -- 5. Integrations
  consoleport:Init()
  -- WoW: Forever's gamepad interface: before the bags are made, which are handed to it as they are.
  gamepad:Init()

  applyCompat()
  self:HideBlizzardBags()
  local rootctx = context:New('addon_initialize')
  -- The bags of the design the setting names, the classic bags or BetterBags Next (next.md §11),
  -- each made in an event scope of its own so it can be switched without a reload.
  local design = bagSystem:SavedDesign()
  addon.Bags.Backpack = bagSystem:CreateBackpack(rootctx, design)

  -- Establish the bag-button bindings and the highlight-button list before any
  -- of the fallible frame/theme/bank creation below. AceAddon runs
  -- OnInitialize inside a safecall (xpcall): if a later step throws, the addon
  -- still proceeds to OnEnable and hooks ToggleAllBags, so UpdateButtonHighlight
  -- would iterate a nil addon._buttons on every bag toggle (issue #1076). Keep
  -- this immediately after the Backpack frame exists (UpdateButtonHighlight
  -- reads addon.Bags.Backpack) and before everything that can fail.
  addon._bindingFrame = addon._bindingFrame or CreateFrame("Frame")
  addon._bindingFrame:RegisterEvent("PLAYER_LOGIN")
  addon._bindingFrame:RegisterEvent("UPDATE_BINDINGS")
  addon._bindingFrame:SetScript("OnEvent", CheckKeyBindings)
  addon._buttons = {
    MainMenuBarBackpackButton --[[@as MainMenuBagButton]],
    _G["CharacterBag0Slot"],
    _G["CharacterBag1Slot"],
    _G["CharacterBag2Slot"],
    _G["CharacterBag3Slot"],
    KeyRingButton,
  }

  if CharacterReagentBag0Slot then
    table.insert(addon._buttons, CharacterReagentBag0Slot)
  end

  -- Hook OnClick on the Blizzard bag-bar buttons so clicking them toggles
  -- BetterBags. Use the native frame HookScript (a post-hook): the AceHook
  -- dot-call form -- addon.HookScript(button, ...) -- passes the frame as
  -- `self` and the script name as the object, so AceHook throws and, because
  -- this loop runs mid-OnInitialize, aborts the rest of init (bank, themes,
  -- SetTitle, UISpecialFrames). Skip the main backpack button: HideBlizzardBags
  -- replaces its OnClick outright with a ToggleAllBags override, so hooking it
  -- here too would toggle twice (open then close) on a single click.
  for _, button in pairs(addon._buttons) do
    if button ~= MainMenuBarBackpackButton then
      button:HookScript("OnClick", function()
        local ctx = context:New('BagButton_OnClick')
        addon:ToggleAllBags(ctx)
      end)
    end
  end

  addon:WatchBackpackFrame(addon.Bags.Backpack.frame)

  -- The rest of the design: the bank with Enable Bank Bags, and BetterBags Next's vendor (next.md
  -- §10), which takes Blizzard's merchant frame under the hidden frame Blizzard's bags are under
  -- (kept apart from addon.Bags: it is no bag).
  bagSystem:CreateRest(rootctx:Copy(), design)
  bagSystem:Use(design)

  -- Sonata decorates every window registered so far with the saved theme (Default when it is
  -- missing or unavailable this session); windows made later are decorated as they register.
  addon:GetModule('Sonata'):Enable()

  -- The backpack's title, and Escape closes every window of the design.
  bagSystem:Finish(design)

  -- Disable the bag tutorial screens, as Better Bags does not match
  -- the base UI/UX these screens refer to.
  if addon.isRetail then
		C_CVar.SetCVar("professionToolSlotsExampleShown", 1)
		C_CVar.SetCVar("professionAccessorySlotsExampleShown", 1)
	end
end


-- WatchBackpackFrame keeps the Blizzard bag-bar highlight in sync with a backpack's frame on EVERY
-- show/hide path, not just addon:ToggleAllBags. The "X" close button (frame.Owner:Hide) and ESC
-- (UISpecialFrames hides the frame widget directly) both bypass addon.OnUpdate, the only caller of
-- UpdateButtonHighlight, so without these hooks the bag-bar buttons stay lit after closing the bag
-- by those paths. Hooking our own insecure frame's OnShow/OnHide is taint-free and idempotent with
-- OnUpdate. Each design's backpack is watched once it is made (core/bagsystem.lua).
---@param frame Frame
function addon:WatchBackpackFrame(frame)
  frame:HookScript("OnShow", function()
    addon:UpdateButtonHighlight()
  end)
  frame:HookScript("OnHide", function()
    addon:UpdateButtonHighlight()
  end)
end

---@param bagid number
---@return Bag|nil
function addon:GetBagFromBagID(bagid)
  if const.BACKPACK_BAGS[bagid] then
    return addon.Bags.Backpack
  elseif const.BANK_BAGS[bagid] then
    return addon.Bags.Bank
  elseif const.GUILD_BANK_BAGS[bagid] then
    return addon.Bags.GuildBank
  elseif const.ACCOUNT_BANK_BAGS and const.ACCOUNT_BANK_BAGS[bagid] then
    -- Classic has no Warbank (no ACCOUNT_BANK_BAGS).
    return addon.Bags.Bank
  else
    return nil
  end
end

---@param kind BagKind
---@return Bag|nil
function addon:GetBagFromKind(kind)
  if kind == const.BAG_KIND.BACKPACK then
    return addon.Bags.Backpack
  elseif kind == const.BAG_KIND.BANK then
    return addon.Bags.Bank
  elseif kind == const.BAG_KIND.GUILD then
    return addon.Bags.GuildBank
  else
    return nil
  end
end

-- HideBlizzardBags will hide the default Blizzard bag frames.
function addon:HideBlizzardBags()
  local sneakyFrame = CreateFrame("Frame", "BetterBagsSneakyFrame")
  sneakyFrame:Hide()
  ContainerFrameCombinedBags:SetParent(sneakyFrame)
  local maxBags = addon.isRetail and 6 or 13
  for i = 1, maxBags do
    _G["ContainerFrame"..i]:SetParent(sneakyFrame)
  end

  MainMenuBarBackpackButton:SetScript("OnClick", function()
    local ctx = context:New('MainMenuBarBackpackButton_OnClick')
    self:ToggleAllBags(ctx)
  end)

  -- Disable for now because bartender has issues with this.
  --BagBarExpandToggle:SetParent(sneakyFrame)
  --for i = 0, 3 do
  --  local bagButton = _G["CharacterBag"..i.."Slot"] --[[@as Button]]
  --  bagButton:SetParent(sneakyFrame)
  --end
  --for i = 0, 0 do
  --  local bagButton = _G["CharacterReagentBag"..i.."Slot"] --[[@as Button]]
  --  bagButton:SetParent(sneakyFrame)
  --end

  if not database:GetShowBagButton() then
    BagsBar:SetParent(sneakyFrame)
  end

  -- Only hide the bank frame if bank bags are enabled
  if database:GetEnableBankBag() then
    BankFrame:SetParent(sneakyFrame)
    BankFrame:SetScript("OnHide", nil)
    BankFrame:SetScript("OnShow", nil)
    BankFrame:SetScript("OnEvent", nil)

    -- CRITICAL: Do NOT touch BankPanel during initialization!
    -- Any interaction with BankPanel (SetAlpha, Show, Hide, etc.) taints it permanently.
    -- Once tainted, all UseContainerItem() calls (including backpack) will fail because
    -- Blizzard's protected code calls BankFrame:GetActiveBankType() which reads from
    -- the tainted BankPanel.
    --
    -- BankPanel will be configured and shown only when the bank is actually opened.
  end
end

function addon:UpdateButtonHighlight()
  for _, button in pairs(addon._buttons) do
    button.SlotHighlightTexture:SetShown(addon.Bags.Backpack:IsShown())
  end
end

-- OnEnable is called when the addon is enabled.
function addon:OnEnable()
  debug:Enable()
  masque:Enable()
  itemFrame:Enable()
  sectionFrame:Enable()
  simpleItemLevel:Enable()
  contextMenu:Enable()
  items:Enable()
  config:Enable()
  categories:Enable()
  currency:Enable()
  search:Enable()
  pawn:Enable()
  question:Enable()
  itemLoader:Enable()
  addon:GetModule('GuildBank'):Enable()
  addon:GetModule('QuestItems'):Enable()
  refresh:Enable()
  addon:GetModule('Seller'):Enable()
  addon:GetModule('Automation'):Enable()
  addon:GetModule('Currencies'):Enable()
  addon:GetModule('FoodDrink'):Enable()
  views:Enable()
  async:Enable()
  form:Enable()
  addon:GetModule('ChangelogWindow'):Enable()
  addon:GetModule('NextSettingsContent'):Enable()
  -- /bb help and the settings window's search open the Help page (help.md §4).
  addon:GetModule('NextSettingsHelp'):Enable()

  consoleport:Enable()
  gamepad:Enable()
  quickfind:Enable()
  addon:GetModule('ProfessionShoppingList'):Enable()

  self:SecureHook('ToggleAllBags')
  self:SecureHook('CloseSpecialWindows')

  -- Only register bank events if the bank bag is enabled
  if addon.Bags.Bank then
    events:RegisterEvent('BANKFRAME_CLOSED', self.CloseBank)
  end

  -- Each handler is looked up as it runs, so a capture's call trace records what it did (interaction-bags.md §2).
  events:RegisterEvent('PLAYER_INTERACTION_MANAGER_FRAME_SHOW', function(ctx, event, interactionType)
    addon.OpenInteractionWindow(ctx, event, interactionType)
  end)
  events:RegisterEvent('PLAYER_INTERACTION_MANAGER_FRAME_HIDE', function(ctx, event, interactionType)
    addon.CloseInteractionWindow(ctx, event, interactionType)
  end)
  -- What the backpack does with Blizzard's Character panel, made at startup on every client (interaction-bags.md §6).
  -- Each handler is looked up as it runs, so a capture's call trace records it (perf-profiler.md §2).
  addon.HookScript(CharacterFrame, "OnShow", function(ctx, frame) addon.CharacterPanelShown(ctx, frame) end)
  addon.HookScript(CharacterFrame, "OnHide", function(ctx, frame) addon.CharacterPanelHidden(ctx, frame) end)
  -- GW2_UI's character window, which stands in for Blizzard's when it is in use (integrations/gw2ui.lua, §6b).
  gw2ui:Enable()

  events:RegisterMessage('items/RefreshBackpack/Done', function(ctx, slotInfo)
    ---@cast slotInfo +SlotInfo
    debug:Log("init/OnInitialize/items", "Drawing bag")
    addon.Bags.Backpack:Draw(ctx, slotInfo, function()
      events:SendMessage(ctx, 'bags/Draw/Backpack/Done')
      if not addon.Bags.Backpack.loaded then
        addon.Bags.Backpack.loaded = true
        events:SendMessage(ctx, 'bags/Draw/Backpack/Loaded')
      end
    end)
   end)

  -- Only register bank refresh handler if the bank bag is enabled
  if addon.Bags.Bank then
    events:RegisterMessage('items/RefreshBank/Done', function(ctx, slotInfo)
      debug:Log("init/OnInitialize/items", "Drawing bank")
      local function drawn()
        events:SendMessage(ctx, 'bags/Draw/Bank/Done')
        if not addon.Bags.Bank.loaded then
          addon.Bags.Bank.loaded = true
          events:SendMessage(ctx, 'bags/Draw/Bank/Loaded')
        end
      end
      -- Show the bank frame if it's not already shown. Showing it draws it (the draw its
      -- behavior deferred while it was hidden), so it is not drawn a second time.
      if not addon.Bags.Bank:IsShown() and addon.atBank and addon.Bags.Bank:Show(ctx, slotInfo) then
        drawn()
        return
      end
      addon.Bags.Bank:Draw(ctx, slotInfo, drawn)
    end)
  end

  -- The guild bank's panel exists only with BetterBags Next, which a switch can make after this
  -- (next.md §11), so it is looked for at each read.
  events:RegisterMessage('items/RefreshGuildBank/Done', function(ctx, slotInfo)
    local guildBank = addon.Bags.GuildBank
    if guildBank then
      guildBank:Draw(ctx, slotInfo, function()
        events:SendMessage(ctx, 'bags/Draw/GuildBank/Done')
      end)
    end
  end)

  events:RegisterMessage('bags/OpenClose', addon.OnUpdate)

  --This tutorial bitfield change does not persist when set in OnInitialize()
  if addon.isRetail then
    -- Disable the mount equipment tutorial as it triggers a taint error from micromenu flashing.
    -- BetterBags blamed because of ContainerFrameItemButtonTemplate hooking by Tutorials
    -- https://github.com/Stanzilla/WoWUIBugs/issues/434
    C_CVar.SetCVarBitfield("closedInfoFrames", LE_FRAME_TUTORIAL_MOUNT_EQUIPMENT_SLOT_FRAME --[[@as number]], true)
    -- Disable the reagent bag tutorial, as Better Bags does not match
    -- the base UI/UX these screens refer to.
    C_CVar.SetCVarBitfield("closedInfoFrames", LE_FRAME_TUTORIAL_EQUIP_REAGENT_BAG --[[@as number]], true)
  end
end
