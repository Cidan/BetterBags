-- guildbank_spec.lua (next) -- NextGuildBank (next/guildbank.lua): BetterBags Next's guild bank
-- (guild-bank.md §5). A panel on the left, as the bank's, that stands in for Blizzard's guild bank
-- frame while BetterBags Next is on: every tab's items in categories (All Tabs) or a tab by itself,
-- its own buttons for guild bank slots, gold in and out, buying and renaming tabs, and every way of
-- closing it ending the visit.
local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

LoadBetterBagsModule("core/context.lua")

local createdStubs = {}
local function trackStub(name)
  local mod, created = StubBetterBagsModule(name)
  if created then table.insert(createdStubs, name) end
  return mod
end

local const = trackStub("Constants")
const.BAG_KIND = const.BAG_KIND or { BACKPACK = 0, BANK = 1 }
const.BAG_VIEW = const.BAG_VIEW or { UNDEFINED = 0, SECTION_GRID = 2, SECTION_ALL_BAGS = 4 }

local stubs = {
  L = trackStub("Localization"),
  items = trackStub("Items"),
  database = trackStub("Database"),
  events = trackStub("Events"),
  searchBox = trackStub("SearchBox"),
  sonata = trackStub("Sonata"),
  elements = trackStub("SonataElements"),
  cursorPlacement = trackStub("CursorPlacement"),
  sectionFrame = trackStub("SectionFrame"),
  categories = trackStub("Categories"),
  groups = trackStub("Groups"),
  itemFrame = trackStub("ItemFrame"),
  question = trackStub("Question"),
  guildBank = trackStub("GuildBank"),
  color = trackStub("Color"),
  merchant = trackStub("NextMerchant"),
  dialog = trackStub("NextDialog"),
  search = trackStub("Search"),
}

local replaced = {}
local function override(tbl, key, value)
  table.insert(replaced, { tbl, key, rawget(tbl, key) })
  tbl[key] = value
end
local function restore()
  for i = #replaced, 1, -1 do
    replaced[i][1][replaced[i][2]] = replaced[i][3]
  end
  replaced = {}
end

LoadBetterBagsModule("render/render.lua")
LoadBetterBagsModule("render/drawable.lua")
LoadBetterBagsModule("render/scrollbox.lua")
local modules = { { "NextStyle", "next/style.lua" }, { "NextTween", "next/tween.lua" },
  { "NextFrameArt", "next/frameart.lua" }, { "NextFill", "next/fill.lua" }, { "NextControls", "next/controls/base.lua" }, { "NextScrollBar", "next/controls/scrollbar.lua" },
  { "NextButton", "next/controls/button.lua" }, { "NextInput", "next/controls/input.lua" },
  { "NextSparkles", "next/sparkles.lua" }, { "NextLift", "next/lift.lua" }, { "NextTabs", "next/tabs.lua" }, { "NextContent", "next/content.lua" },
  { "NextDockCard", "next/dockcard.lua" }, { "NextDock", "next/dock.lua" }, { "NextDrag", "next/drag.lua" }, { "NextPanels", "next/panels.lua" }, { "NextUIPanels", "next/uipanels.lua" }, { "NextOrnaments", "next/ornaments.lua" }, { "NextMenuButton", "next/menubutton.lua" }, { "NextGlitch", "next/glitch.lua" }, { "NextRain", "next/rain.lua" }, { "NextShatter", "next/shatter.lua" }, { "NextSnow", "next/snow.lua" }, { "NextThreads", "next/threads.lua" }, { "NextSmoke", "next/smoke.lua" }, { "NextBats", "next/bats.lua" }, { "NextBeam", "next/beam.lua" }, { "NextStopMotion", "next/stopmotion.lua" }, { "NextPaper", "next/paper.lua" }, { "NextGlass", "next/glass.lua" }, { "NextSheen", "next/sheen.lua" }, { "NextPanel", "next/panel.lua" },
  { "NextVendorButton", "next/vendorbutton.lua" }, { "NextGuildButton", "next/guildbutton.lua" }, { "NextGuildBank", "next/guildbank.lua" } }
for _, m in ipairs(modules) do
  ResetModuleStub(m[1], m[2])
  LoadBetterBagsModule(m[2])
end

local nextGuildBank = addon:GetModule("NextGuildBank")
local nextDrag = addon:GetModule("NextDrag")
local guildButton = addon:GetModule("NextGuildButton")
local style = addon:GetModule("NextStyle")
local tween = addon:GetModule("NextTween")
local render = addon:GetModule("Render")
local motion = addon:GetModule("Motion")
local context = addon:GetModule("Context")

local GUILD = 2
local ALL = 1
local SECTION_GRID, SECTION_ALL_BAGS = 2, 4
-- What QueryGuildBankLog takes for the money log (GuildBank:MoneyLogID).
local MONEY = 9
-- The guild bank's views at its rail's foot: Log, Money Log, Info.
local VIEWS = { -2, -3, -4 }

describe("NextGuildBank", function()
  local messages, handlers, timers, calls, data, asked

  local function ctx() return context:New("spec") end

  local function finishTweens()
    for _ = 1, 400 do
      local update = tween.driver and tween.driver:GetScript("OnUpdate")
      if update == nil then return end
      update(tween.driver, 0.05)
    end
  end

  local function runTimers()
    local pending = timers
    timers = {}
    for _, fn in ipairs(pending) do fn() end
  end

  -- tabIDs lists the guild's tabs down the rail, its views at its foot left out (footIDs).
  local function tabIDs(g)
    local ids = {}
    for _, t in ipairs(g.tabs.tabs) do
      if not t.foot then table.insert(ids, t.id) end
    end
    return ids
  end

  local function footIDs(g)
    local ids = {}
    for _, t in ipairs(g.tabs.tabs) do
      if t.foot then table.insert(ids, t.id) end
    end
    return ids
  end

  local function tabNamed(g, name)
    for _, t in ipairs(g.tabs.tabs) do
      if t.text:GetText() == name then return t end
    end
  end

  local function click(button, mouse)
    button:GetScript("OnClick")(button, mouse or "LeftButton")
  end

  local function sent(name)
    local out = {}
    for _, m in ipairs(messages) do
      if m.name == name then table.insert(out, m.args) end
    end
    return out
  end

  local function tab(n, name, opts)
    opts = opts or {}
    return { tab = n, container = 1000 + n, name = name, icon = 100 + n, viewable = opts.viewable ~= false,
      canDeposit = opts.canDeposit ~= false, numWithdrawals = opts.numWithdrawals or 5,
      remainingWithdrawals = opts.remainingWithdrawals or 3 }
  end

  -- open makes the guild bank and opens it the way the refresh does (refresh-scheduler.md §11): the
  -- visit starts (guildbank/Opened), the panel shows, and its tabs load once it has shown.
  local function open(g)
    g = g or nextGuildBank:Create(ctx())
    addon.atGuildBank = true
    local shown = 0
    g:Show(ctx(), nil, function() shown = shown + 1 end)
    finishTweens()
    return g, shown
  end

  before_each(function()
    render:Init()
    tween:Init()
    motion:Init()
    nextDrag:Init()
    guildButton:Init()
    ResetMockGuildBank()
    messages, handlers, timers = {}, {}, {}
    calls = { load = {}, close = 0, buy = 0, deposit = 0, withdraw = 0, place = {}, cleared = 0, created = {},
      deposited = {}, withdrawn = {} }
    asked = nil
    data = {
      tabs = { tab(1, "Gear"), tab(2, "Mats", { remainingWithdrawals = -1 }), tab(3, "Officers", { viewable = false }),
        tab(4, "Donations", { numWithdrawals = 0 }) },
      current = 2, canBuy = false, canWithdraw = true, money = 1234567, withdrawMoney = 50000,
      showTabs = false, views = { [GUILD] = SECTION_GRID }, slotInfo = {}, guildName = "Moonguard Traders",
      canEdit = false, itemLogs = {}, moneyLog = {}, logLoaded = {}, texts = {}, textLoaded = {}, canEditText = {},
    }
    calls.logs, calls.texts, calls.saved = {}, {}, {}
    override(addon, "isRetail", true)
    override(addon, "TriggerItemContextChanged", function() end)
    override(addon, "ForceHideBlizzardBags", function() end)
    override(addon, "atGuildBank", nil)
    override(const, "BAG_KIND", { BACKPACK = 0, BANK = 1, GUILD = GUILD, UNDEFINED = -1 })
    override(const, "BAG_VIEW", { UNDEFINED = 0, SECTION_GRID = SECTION_GRID, SECTION_ALL_BAGS = SECTION_ALL_BAGS })
    override(const, "GUILD_BANK_ALL_TAB", ALL)
    override(const, "GUILD_BANK_BAGS", { [1001] = 1, [1002] = 2, [1003] = 3, [1004] = 4 })
    override(const, "ITEM_QUALITY_COLOR", { [1] = { 1, 1, 1, 1 } })
    override(const, "ITEM_QUALITY", { Poor = 0, Common = 1, Uncommon = 2 })
    override(stubs.L, "G", function(_, key) return key end)
    override(stubs.items, "ExpireRecentItems", function() return false end)
    override(stubs.items, "GetAllSlotInfo", function() return { [GUILD] = data.slotInfo } end)
    override(stubs.database, "GetNextChain", function() return "apart" end)
    override(stubs.database, "GetNextSize", function() return "full" end)
    -- Each bag's Icon Scale (its page's Size tab), at 100%.
    override(stubs.database, "GetNextIconScale", function() return 100 end)
    -- What a small panel reads, whichever test runs first (patterns-specs.md: shuffled, a test had found them missing).
    override(stubs.database, "GetNextSmallPlace", function() return nil end)
    override(stubs.database, "GetNextSmallCorner", function() return nil end)
    override(stubs.database, "SetNextSmallCorner", function() end)
    override(stubs.database, "GetNextAnchorState", function() return "free" end)
    override(stubs.database, "GetNextSmallSize", function() return nil end)
    override(stubs.database, "GetNextFitNamesWhileOpen", function() return false end)
    override(stubs.database, "GetNextAutosize", function() return false end)
    override(stubs.database, "GetNextSectionColumns", function() return 1 end)
    override(stubs.database, "GetNextSectionFill", function() return "across" end)
    override(stubs.database, "GetNextSectionSpan", function() return false end)
    override(stubs.database, "GetNextSectionCompact", function() return false end)
    override(stubs.database, "GetNextSectionGap", function() return false end)
    override(stubs.database, "GetNextSectionWideRows", function() return 2 end)
    override(stubs.database, "GetInBagSearch", function() return true end)
    data.tabOrder = {}
    override(stubs.database, "GetNextTabOrder", function(_, key) return data.tabOrder[key] or {} end)
    override(stubs.database, "SetNextTabOrder", function(_, key, ids) data.tabOrder[key] = ids end)
    override(stubs.database, "GetGroupsEnabled", function() return false end)
    override(stubs.database, "GetShowGuildBankTabs", function() return data.showTabs end)
    override(stubs.database, "SetShowGuildBankTabs", function(_, shown) data.showTabs = shown end)
    override(stubs.database, "GetBagView", function(_, kind) return data.views[kind] end)
    override(stubs.database, "SetBagView", function(_, kind, view) data.views[kind] = view end)
    override(stubs.database, "GetItemLevelOptions", function() return { enabled = false } end)
    override(stubs.events, "SendMessage", function(_, _, name, ...)
      table.insert(messages, { name = name, args = { ... } })
    end)
    override(stubs.events, "RegisterMessage", function(_, name, fn) handlers[name] = fn end)
    override(stubs.events, "RegisterEvent", function(_, name, fn) handlers[name] = fn end)
    override(stubs.events, "BucketEvent", function() end)
    override(stubs.searchBox, "CreateBox", function(_, kind, parent)
      table.insert(calls.created, kind)
      local frame = CreateFrame("Frame", nil, parent)
      -- As searchBox:CreateBox makes it (frames/search.lua): a BagSearchBoxTemplate edit box.
      local textBox = CreateFrame("EditBox", nil, frame, "BagSearchBoxTemplate")
      local box = { frame = frame, textBox = textBox, helpText = textBox.Instructions, kind = kind, enterLabelUpdates = 0 }
      function box:UpdateEnterLabel() self.enterLabelUpdates = self.enterLabelUpdates + 1 end
      return box
    end)
    override(stubs.searchBox, "GetSearchText", function() return "" end)
    override(stubs.search, "Search", function() return {} end)
    override(stubs.sonata, "UnregisterElement", function() end)
    override(stubs.sonata, "RegisterElement", function() end)
    -- What NextItemFit asks of it (docs/next-pixel-perfect.md): no theme applied here.
    override(stubs.sonata, "GetGeneration", function() return 0 end)
    override(stubs.sonata, "RestyleElement", function() return false end)
    override(stubs.elements, "DrawItemQuality", function() return false end)
    override(stubs.elements, "DrawItemIcon", function() end)
    override(stubs.elements, "DrawItemQuest", function() end)
    override(stubs.itemFrame, "DrawQualityGlowFor", function() end)
    override(stubs.guildBank, "Tabs", function() return data.tabs end)
    override(stubs.guildBank, "TabInfo", function(_, n) return data.tabs[n] end)
    override(stubs.guildBank, "TabOf", function(_, container) return const.GUILD_BANK_BAGS[container] end)
    override(stubs.guildBank, "ContainerOf", function(_, n) return 1000 + n end)
    override(stubs.guildBank, "CurrentTab", function() return data.current end)
    override(stubs.guildBank, "LoadTab", function(_, n)
      table.insert(calls.load, n)
      data.current = n
      return true
    end)
    override(stubs.guildBank, "MoneyLogID", function() return MONEY end)
    override(stubs.guildBank, "LoadLogs", function(_, ids) table.insert(calls.logs, ids) return true end)
    override(stubs.guildBank, "LoadTexts", function(_, tabs) table.insert(calls.texts, tabs) return true end)
    override(stubs.guildBank, "IsLogLoaded", function(_, id) return data.logLoaded[id] == true end)
    override(stubs.guildBank, "IsTextLoaded", function(_, n) return data.textLoaded[n] == true end)
    override(stubs.guildBank, "ItemLog", function(_, n) return data.itemLogs[n] or {} end)
    override(stubs.guildBank, "MoneyLog", function() return data.moneyLog end)
    override(stubs.guildBank, "Text", function(_, n) return data.texts[n] or "" end)
    override(stubs.guildBank, "CanEditText", function(_, n) return data.canEditText[n] == true end)
    override(stubs.guildBank, "SaveText", function(_, n, text)
      table.insert(calls.saved, { tab = n, text = text })
      return true
    end)
    override(stubs.guildBank, "CanBuyTab", function() return data.canBuy end)
    override(stubs.guildBank, "BuyTab", function() calls.buy = calls.buy + 1 end)
    override(stubs.guildBank, "DepositMoney", function() calls.deposit = calls.deposit + 1 end)
    override(stubs.guildBank, "WithdrawMoney", function() calls.withdraw = calls.withdraw + 1 end)
    override(stubs.guildBank, "Close", function() calls.close = calls.close + 1 end)
    override(stubs.guildBank, "PlaceCursorItem", function(_, n)
      table.insert(calls.place, n or "current")
      return "placed"
    end)
    override(stubs.question, "AskForInput", function(_, title, text, onInput)
      asked = { title = title, text = text, onInput = onInput }
    end)
    override(stubs.question, "YesNo", function(_, title, text, yes, no)
      asked = { title = title, text = text, yes = yes, no = no }
    end)
    override(stubs.guildBank, "DepositSlots", function(_, slots, n)
      table.insert(calls.deposited, { slots = slots, tab = n })
      return #slots
    end)
    override(stubs.guildBank, "WithdrawItems", function(_, list)
      table.insert(calls.withdrawn, list)
      return #list
    end)
    -- Every pile a section's virtual stacks hide comes with it (SectionFrame:WithStacks).
    override(stubs.sectionFrame, "WithStacks", function(_, list)
      local all = {}
      for _, d in ipairs(list) do
        table.insert(all, d)
        for _, pile in ipairs(d.piles or {}) do table.insert(all, pile) end
      end
      return all
    end)
    override(const, "BACKPACK_BAGS", { [0] = 0, [1] = 1 })
    override(C_Timer, "After", function(_, fn) table.insert(timers, fn) end)
    override(_G, "PlaySound", function() end)
    override(_G, "GetGuildInfo", function() return data.guildName, "Member", 3 end)
    override(_G, "GetGuildBankMoney", function() return data.money end)
    override(_G, "GetGuildBankWithdrawMoney", function() return data.withdrawMoney end)
    override(_G, "CanWithdrawGuildBankMoney", function() return data.canWithdraw end)
    override(_G, "CanEditGuildBankTabInfo", function() return data.canEdit end)
    -- Blizzard's item button helpers (Blizzard_ItemButton ItemButtonTemplate.lua), for guild buttons.
    override(_G, "SetItemButtonTexture", function(button, texture) button.icon:SetTexture(texture) end)
    override(_G, "SetItemButtonCount", function(button, count)
      if count and count > 1 then
        button.Count:SetText(count)
        button.Count:Show()
      else
        button.Count:Hide()
      end
    end)
    override(_G, "SetItemButtonDesaturated", function(button, desaturated) button.icon:SetDesaturated(desaturated) end)
    override(_G, "SetItemButtonQuality", function() end)
    _G._cursorHasItem = false
    _G._hiddenPopups = {}
  end)

  after_each(function()
    restore()
    ResetMockGuildBank()
    _G._cursorHasItem = false
  end)

  teardown(function()
    UseNextTheme(nil)
    for i = #modules, 1, -1 do ResetModuleStub(modules[i][1]) end
    for i = #createdStubs, 1, -1 do ResetModuleStub(createdStubs[i]) end
  end)

  describe("the panel", function()
    it("is a hidden, named panel on the left, the backpack's companion", function()
      local g = nextGuildBank:Create(ctx())
      assert.are.equal("BetterBagsNextGuildBank", g:GetName())
      assert.are.equal("LEFT", g.side)
      assert.are.equal(GUILD, g.kind)
      assert.are.equal("companion", g.role)
      -- Whether the backpack opens with it is the guild banker interaction's (interaction-bags.md).
      assert.are.same({ "GuildBanker" }, g.interactions)
      assert.is_false(g:IsShown())
      assert.are.equal("HIGH", g.frame:GetFrameStrata())
    end)

    -- Blizzard's guild bank frame, shown to Blizzard's panel manager and never seen, takes no room in its layout while
    -- the guild bank is open at full size (next-uipanels.md).
    it("stands in for Blizzard's guild bank frame", function()
      assert.are.equal("GuildBankFrame", nextGuildBank:Create(ctx()).standIn)
    end)

    it("draws the guild bank's own buttons, not the bags' item buttons", function()
      local g = nextGuildBank:Create(ctx())
      assert.are.equal(guildButton, g.content.buttonSource)
    end)

    it("is a panel its sections are dragged in", function()
      local g = nextGuildBank:Create(ctx())
      local registered = false
      for _, panel in ipairs(nextDrag.panels) do
        if panel == g then registered = true end
      end
      assert.is_true(registered)
    end)

    it("takes the guild bank's in-bag search box", function()
      local g = nextGuildBank:Create(ctx())
      assert.are.same({ GUILD }, calls.created)
      assert.are.equal(GUILD, g.searchBox.kind)
    end)

    it("is washed in the guild's green", function()
      local g = nextGuildBank:Create(ctx())
      assert.are.same(style.Color.GuildWash, g.washColor)
    end)

    it("shows the guild's gold at its screen edge", function()
      local g = open()
      assert.are.equal(C_CurrencyInfo.GetCoinTextureString(1234567), g.moneyFrame.text:GetText())
      assert.are.equal(style:Font("Footer"), g.moneyFrame.text:GetFontObject())
    end)

    -- A Next theme (next-themes.md): its wash and its gold's role follow the theme.
    it("washes in a theme's guild color and writes its gold in the theme's role", function()
      local g = open()
      UseNextTheme({ Palette = { Moss = { 0.2, 0.5, 0.2, 0.3 } }, Fonts = { Coins = { Size = 14 } },
        Panel = { Washes = { Guild = "Moss" } }, Footer = { MoneyFont = "Coins" } })
      g:ApplyStyle(ctx())
      assert.are.same({ 0.2, 0.5, 0.2, 0.3 }, g.washColor)
      assert.are.equal(style:Font("Coins"), g.moneyFrame.text:GetFontObject())
      UseNextTheme(nil)
      g:ApplyStyle(ctx())
    end)

    -- GW2_UI's guild bank shows its bag's emblem (Inventory/guildBank.lua); the buttons go down its side panel, which
    -- stands outside its right edge, and the close button is at its top outer corner (its left).
    it("shows GW2_UI's bag emblem in the Guild Wars 2 theme, its buttons down its right, its X at its top outer corner", function()
      local g = open()
      style:Use(addon:GetModule("SonataNext"):Resolve("GW2"))
      g:ApplyStyle(ctx())
      local shown = {}
      for i = 1, g.ornaments.count do
        local piece = g.ornaments.pieces[i]
        shown[piece.spec.Texture] = piece.texture:IsShown()
      end
      local close = { g.closeButton:GetPoint(1) }
      local settingsPoint, settingsTo = g.settingsButton:GetPoint(1)
      local railPoint = g.rail:GetPoint(1)
      local railShown = g.rail:IsShown()
      UseNextTheme(nil)
      g:ApplyStyle(ctx())
      assert.is_true(shown.BagEmblem)
      assert.is_false(shown.VendorEmblem)
      local pin = addon:GetModule("SonataNext"):Resolve("GW2").Header.Buttons.Pinned.closeButton
      assert.are.same({ "TOPLEFT", g.body, "TOPLEFT", -pin.X, pin.Y }, close, "mirrored: its left")
      assert.are.same({ "TOPRIGHT", g.body }, { settingsPoint, settingsTo })
      assert.are.equal("TOPLEFT", railPoint, "outside its right edge")
      assert.is_true(railShown)
    end)

    it("has close, settings, deposit gold and withdraw gold in its header", function()
      local g = open()
      assert.are.same({ g.closeButton, g.settingsButton, g.depositGoldButton, g.withdrawGoldButton }, g.headerButtons)
      local names = {}
      for _, b in ipairs(g.headerButtons) do table.insert(names, NextIconName(b)) end
      assert.are.same({ "close", "settings", "depositgold", "withdrawgold" }, names)
      click(g.depositGoldButton)
      click(g.withdrawGoldButton)
      assert.are.equal(1, calls.deposit)
      assert.are.equal(1, calls.withdraw)
      click(g.settingsButton)
      assert.are.equal(1, #sent("config/Open"))
    end)

    it("enables withdrawing gold only for a member who may", function()
      data.canWithdraw = false
      local g = open()
      assert.is_false(g.withdrawGoldButton:IsEnabled())
      assert.are.equal(style.Theme.Header.Buttons.DisabledAlpha, g.withdrawGoldButton.icon:GetAlpha())
      data.canWithdraw = true
      handlers["guildbank/MoneyChanged"](ctx())
      assert.is_true(g.withdrawGoldButton:IsEnabled())
      assert.are.equal(1, g.withdrawGoldButton.icon:GetAlpha())
    end)

    -- The Plain theme (docs/next-plain-theme.md, round three): its gold in its bag button's menu, saying what the player
    -- may withdraw, disabled for a member who may not.
    it("lists its gold in its bag button's menu for a theme that puts it there, saying what may be withdrawn", function()
      local list
      override(StubBetterBagsModule("ContextMenu"), "Show", function(_, _, entries) list = entries end)
      local g = open()
      UseNextTheme({ Header = { Buttons = { Menu = { Point = "TOPINNER", Width = 40, Height = 40, Layers = {} },
        Pinned = { closeButton = { Point = "TOPOUTER" } } } } })
      g:ApplyStyle(ctx())
      g.menuButton:Open(ctx())
      -- The switch to small bags too: the backpack's size button's, every bag's (asked: "add the missing button interactions to
      -- the plain drop down menu").
      assert.are.same({ "Deposit Gold", "Withdraw Gold", "Small Bags", "Open Options Screen" },
        { list[2].text, list[3].text, list[4].text, list[5].text })
      assert.is_truthy(list[3].tooltipText:find("You may withdraw up to ", 1, true))
      data.withdrawMoney = 12340000
      data.money = 56780000
      handlers["guildbank/MoneyChanged"](ctx())
      g.menuButton:Open(ctx())
      assert.is_truthy(list[3].tooltipText:find("You may withdraw up to 1,234g", 1, true))
      data.canWithdraw = false
      handlers["guildbank/MoneyChanged"](ctx())
      g.menuButton:Open(ctx())
      assert.is_true(list[3].disabled)
      assert.is_truthy(list[3].tooltipText:find("You may not withdraw gold", 1, true))
      UseNextTheme(nil)
      g:ApplyStyle(ctx())
    end)

    it("separates the thousands of the guild's gold", function()
      local g = open()
      data.money = 123456780000
      handlers["guildbank/MoneyChanged"](ctx())
      assert.are.equal("12,345,678g", g.moneyFrame.text:GetText())
    end)

    it("updates the gold when the guild bank's money changes", function()
      local g = open()
      data.money = 99
      handlers["guildbank/MoneyChanged"](ctx())
      assert.are.equal(C_CurrencyInfo.GetCoinTextureString(99), g.moneyFrame.text:GetText())
    end)
  end)

  describe("opening", function()
    it("shows every tab's items in categories, titled with the guild's name", function()
      local g = open()
      assert.are.equal("Moonguard Traders", g.title:GetText())
      assert.are.equal(ALL, g:GetCurrentTabID())
      assert.are.equal(SECTION_GRID, data.views[GUILD])
      assert.are.equal(ALL, g.tabs.selected)
    end)

    it("says Guild Bank when the guild has no name for the player", function()
      data.guildName = nil
      local g = open()
      assert.are.equal("Guild Bank", g.title:GetText())
    end)

    it("lists All Tabs, then every tab the player can view, and buying one only for the guild leader", function()
      local g = open()
      assert.are.same({ ALL, 1001, 1002, 1004 }, tabIDs(g))
      assert.are.equal(101, tabNamed(g, "Gear").icon:GetTexture())
      data.canBuy = true
      g:RefreshTabs()
      assert.are.same({ ALL, 1001, 1002, 1004, 0 }, tabIDs(g))
    end)

    -- Asked: tabs reorderable, "make sure it saves" (docs/next-batch-2.md §5): the guild's tabs among
    -- themselves, All Tabs first and buying one last.
    it("lists the guild's tabs in the order saved, and saves the order they are moved to", function()
      data.tabOrder.guild = { 1004, 1001 }
      data.canBuy = true
      local g = open()
      assert.are.same({ ALL, 1004, 1001, 1002, 0 }, tabIDs(g))
      assert.are.equal(style.TAB_HEIGHT + style.TAB_SPACING + style.TAB_GROUP_GAP, g.tabs:Tab(1004).y)
      assert.is_false(g.tabs:Tab(0).movable)
      g.tabs.onReorder(ctx(), { ALL, 1001, 1002, 1004, 0 })
      assert.are.same({ ALL, 1001, 1002, 1004, 0 }, data.tabOrder.guild)
      assert.are.same({ ALL, 1001, 1002, 1004, 0 }, tabIDs(g))
    end)

    it("says Loading... until the guild bank has been read", function()
      local g = open()
      assert.is_true(g.emptyText:IsShown())
      assert.are.equal("Loading...", g.emptyText:GetText())
    end)

    it("tells the refresh it has finished showing once it has slid in", function()
      local _, shown = open()
      assert.are.equal(1, shown)
    end)

    it("shows the tab last shown by itself, the guild bank's current one", function()
      data.showTabs = true
      local g = open()
      assert.are.equal(1002, g:GetCurrentTabID())
      assert.are.equal("Mats", g.title:GetText())
      assert.are.equal(SECTION_ALL_BAGS, data.views[GUILD])
      assert.are.equal(1002, g.tabs.selected)
    end)

    it("shows the first tab it can view when the current one is closed to the player", function()
      data.showTabs = true
      data.current = 3
      local g = open()
      assert.are.equal(1001, g:GetCurrentTabID())
    end)
  end)

  describe("tabs", function()
    it("shows a tab by itself, made current (deposits go to it) and queried, as Blizzard's tab click does", function()
      local g = open()
      messages = {}
      click(tabNamed(g, "Gear").button)
      assert.are.same({ 1 }, calls.load)
      assert.is_true(data.showTabs)
      assert.are.equal(SECTION_ALL_BAGS, data.views[GUILD])
      assert.are.equal(1001, g:GetCurrentTabID())
      assert.are.equal("Gear", g.title:GetText())
      assert.are.equal(1001, g.tabs.selected)
      assert.are.same({ { { guild = true, resetLayout = true } } }, sent("bags/Rederive"))
    end)

    it("goes back to every tab's items with All Tabs", function()
      data.showTabs = true
      local g = open()
      messages = {}
      click(tabNamed(g, "All Tabs").button)
      assert.is_false(data.showTabs)
      assert.are.equal(SECTION_GRID, data.views[GUILD])
      assert.are.equal(ALL, g:GetCurrentTabID())
      assert.are.equal("Moonguard Traders", g.title:GetText())
      assert.are.same({ { { guild = true, resetLayout = true } } }, sent("bags/Rederive"))
      assert.are.same({}, calls.load)
    end)

    it("does nothing for a click on the tab already shown", function()
      local g = open()
      messages = {}
      click(tabNamed(g, "All Tabs").button)
      assert.are.same({}, sent("bags/Rederive"))
    end)

    it("buys the next tab with Blizzard's own dialog", function()
      data.canBuy = true
      local g = open()
      click(g.tabs:Tab(0).button)
      assert.are.equal(1, calls.buy)
      assert.are.equal(ALL, g:GetCurrentTabID())
    end)

    it("renames a tab, keeping its icon, for a member who may edit tabs", function()
      data.canEdit = true
      local g = open()
      click(tabNamed(g, "Mats").button, "RightButton")
      assert.is_not_nil(asked)
      asked.onInput("Reagents")
      assert.are.same({ { tab = 2, name = "Reagents", icon = 102 } }, _G._guildBankCalls.tabInfo)
      asked.onInput("")
      assert.are.equal(1, #_G._guildBankCalls.tabInfo, "no empty name")
    end)

    it("renames nothing for a member who may not, nor All Tabs", function()
      local g = open()
      click(tabNamed(g, "Mats").button, "RightButton")
      assert.is_nil(asked)
      data.canEdit = true
      click(tabNamed(g, "All Tabs").button, "RightButton")
      assert.is_nil(asked)
    end)

    it("says what the player may do in a tab, and how many stacks are left to take today", function()
      local g = open()
      local lines = {}
      local saved = { GameTooltip.SetText, GameTooltip.AddLine }
      GameTooltip.SetText = function(_, text) table.insert(lines, text) end
      GameTooltip.AddLine = function(_, text) table.insert(lines, text) end
      local t = tabNamed(g, "Gear")
      t.tooltip(t.button)
      local donations = tabNamed(g, "Donations")
      donations.tooltip(donations.button)
      local mats = tabNamed(g, "Mats")
      mats.tooltip(mats.button)
      GameTooltip.SetText, GameTooltip.AddLine = saved[1], saved[2]
      assert.are.same({
        "Gear", GUILDBANK_TAB_FULL_ACCESS, "Withdrawals left today: 3 stacks", "Left-click to view this tab",
        "Donations", GUILDBANK_TAB_DEPOSIT_ONLY, "Left-click to view this tab",
        "Mats", GUILDBANK_TAB_FULL_ACCESS, "Withdrawals left today: Unlimited", "Left-click to view this tab",
      }, lines)
    end)

    it("lists its tabs again when the guild bank's tabs change, back to All Tabs when the one shown is gone", function()
      data.showTabs = true
      data.current = 4
      local g = open()
      table.remove(data.tabs, 4)
      handlers["guildbank/TabsChanged"](ctx())
      assert.are.same({ ALL, 1001, 1002 }, tabIDs(g))
      assert.are.equal(ALL, g:GetCurrentTabID())
      assert.is_false(data.showTabs)
    end)
  end)

  describe("drawing", function()
    it("draws the tab shown with guild buttons, and counts the free slots", function()
      local g = open()
      g:Draw(ctx(), {
        sortedItems = {},
        tabs = { [ALL] = { categories = { { name = "Ore" } }, items = {
          { slotkey = "1002_4", bagid = 1002, slotid = 4, guildTab = 2, itemInfo = { category = "Ore", itemIcon = 5,
            currentItemCount = 20, itemQuality = 1, classID = 7 } },
        }, freeSpace = { showAll = false, buttons = { { slotkey = "1001_2", bagid = 1001, slotid = 2, count = 96,
          key = "Gear", itemInfo = { emptySlotName = "Gear" } } } } } },
      })
      local ore = g.content.buttons["1002_4"]
      assert.are.equal(guildButton:GetButton(ctx(), "1002_4"), ore)
      assert.are.equal(2, ore.tab)
      assert.are.equal("96 free slots", g.freeText:GetText())
      assert.is_false(g.emptyText:IsShown())
    end)

    -- texture-sharpening.md: guild bank buttons draw again with every draw of the panel, whose walk takes them in.
    it("draws its buttons' textures without the client's sharpening", function()
      local g = open()
      local ore = guildButton:GetButton(ctx(), "1002_4")
      local art = ore.button:CreateTexture()
      art:SetSnapToPixelGrid(true)
      art:SetTexelSnappingBias(1)
      g:Draw(ctx(), {
        sortedItems = {},
        tabs = { [ALL] = { categories = { { name = "Ore" } }, items = {
          { slotkey = "1002_4", bagid = 1002, slotid = 4, guildTab = 2, itemInfo = { category = "Ore", itemIcon = 5,
            currentItemCount = 20, itemQuality = 1, classID = 7 } },
        } } },
      })
      assert.are.equal(ore, g.content.buttons["1002_4"])
      assert.is_false(art:IsSnappingToPixelGrid())
      assert.are.equal(0, art:GetTexelSnappingBias())
    end)
  end)

  -- Blizzard's guild bank frame has Log, Money Log and Info tabs (GuildBankFrameTabMixin:OnClick); BetterBags Next's has
  -- them at its rail's foot (asked: "maybe tabs for this on the bottom of the rail instead of the top?"; issue #1302: "I
  -- can't see the guild bank money log"), each chosen as any tab is (asked: "the new tabs should be just like all the
  -- other tabs ... going from all tabs, to a specific item tab, to money log, then back to an item tab should 'just work'").
  describe("its views", function()
    local ORE = "|Hitem:200|h[Ore]|h"

    local function view(g, id)
      click(g.tabs:Tab(id).button)
    end

    local function ago(years, months, days, hours)
      return format("%s ago", TimeUtil.GetRecentTimeDate(years, months, days, hours))
    end

    local function sectionNames(g)
      local out = {}
      for _, s in ipairs(g.content.order) do table.insert(out, s.name) end
      return out
    end

    -- cards lists the cards drawn, section by section, each { title, line }.
    local function cards(g)
      local out = {}
      for _, s in ipairs(g.content.order) do
        for _, e in ipairs(s.entries) do table.insert(out, { e.item.name:GetText(), e.item.price:GetText() }) end
      end
      return out
    end

    local function firstCard(g)
      return g.content.order[1].entries[1].item
    end

    -- action is a card's bottom line: its action's glyph, then who (asked: "withdraw and deposit need an icon, not text,
    -- with the person who did it next to it ... color coded").
    local function action(key, who)
      return addon:GetModule("NextVendorButton"):LogIcon(key) .. " " .. who
    end

    local function price(amount)
      return addon:GetModule("NextVendorButton"):PriceText(amount, {})
    end

    local function oreRead()
      return { sortedItems = {}, tabs = { [ALL] = { categories = { { name = "Ore" } }, items = {
        { slotkey = "1002_4", bagid = 1002, slotid = 4, guildTab = 2, itemInfo = { category = "Ore", itemIcon = 5,
          currentItemCount = 20, itemQuality = 1, classID = 7 } } } } } }
    end

    local function entry(fields)
      local e = { years = 0, months = 0, days = 0, hours = 0 }
      for k, v in pairs(fields) do e[k] = v end
      e.age = ((e.years * 12 + e.months) * 30 + e.days) * 24 + e.hours
      return e
    end

    before_each(function()
      override(C_Item, "GetItemInfoInstant", function(link) return 200, "Trade Goods", "Metal", "", link == ORE and 777 or 555 end)
      override(C_Item, "GetItemInfo", function() return "Ore", ORE, 3 end)
      data.moneyLog = {
        entry({ kind = "withdraw", name = "Thrall", amount = 500, hours = 1, index = 3 }),
        entry({ kind = "deposit", name = "Arthas", amount = 1000000, hours = 5, index = 2 }),
        entry({ kind = "deposit", name = "Jaina", amount = 20000, days = 2, index = 1 }),
      }
      data.itemLogs[1] = {
        entry({ kind = "deposit", name = "Arthas", link = "|Hitem:100|h[Sword]|h", count = 1, tab = 1, hours = 3, index = 2 }),
        entry({ kind = "move", name = "Jaina", link = ORE, count = 4, tab = 1, from = 1, to = 2, days = 1, index = 1 }),
      }
      data.itemLogs[2] = { entry({ kind = "withdraw", link = ORE, count = 20, tab = 2, hours = 1, index = 1 }) }
    end)

    it("lists Log, Money Log and Info at its rail's foot, All Tabs chosen as it opens", function()
      local g = open()
      assert.are.same(VIEWS, footIDs(g))
      local names = {}
      for _, id in ipairs(VIEWS) do table.insert(names, g.tabs:Tab(id).text:GetText()) end
      assert.are.same({ GUILD_BANK_LOG, GUILD_BANK_MONEY_LOG, GUILD_BANK_TAB_INFO }, names)
      assert.are.equal(ALL, g.tabs.selected)
      data.canBuy = true
      g:RefreshTabs()
      assert.are.same({ ALL, 1001, 1002, 1004, 0 }, tabIDs(g), "the guild's tabs above them")
      assert.are.same(VIEWS, footIDs(g))
    end)

    it("shows the money log, asked of the server, newest first in sections by how long ago: each card its gold, and who by a glyph for which way it went", function()
      data.logLoaded[MONEY] = true
      local g = open()
      view(g, -3)
      assert.are.same({ { MONEY } }, calls.logs)
      assert.are.equal(-3, g.tabs.selected)
      assert.are.same({ ago(0, 0, 0, 1), ago(0, 0, 0, 5), ago(0, 0, 2, 0) }, sectionNames(g))
      assert.are.same({ { price(500), action("WithdrawGold", "Thrall") }, { price(1000000), action("DepositGold", "Arthas") },
        { price(20000), action("DepositGold", "Jaina") } }, cards(g))
      assert.are.same({ "Thrall withdrew " .. GetMoneyString(500, true), ago(0, 0, 0, 1) }, firstCard(g).log.lines,
        "its tooltip says it in words")
      assert.are.equal("3 entries", g.freeText:GetText())
      assert.is_true(g.content.cards)
      assert.is_false(g.emptyText:IsShown())
    end)

    it("says Loading... until the money log arrives, and draws it as it does", function()
      local g = open()
      view(g, -3)
      assert.is_true(g.emptyText:IsShown())
      assert.are.equal("Loading...", g.emptyText:GetText())
      data.logLoaded[MONEY] = true
      handlers["guildbank/LogLoaded"](ctx(), MONEY)
      assert.is_false(g.emptyText:IsShown())
      assert.are.equal(3, #cards(g))
    end)

    it("says who did what for each kind of gold, as Blizzard's money log does", function()
      data.logLoaded[MONEY] = true
      data.moneyLog = {
        entry({ kind = "repair", name = "Thrall", amount = 300, index = 8 }),
        entry({ kind = "withdrawForTab", name = "Thrall", amount = 1000, index = 7 }),
        entry({ kind = "buyTab", name = "Thrall", amount = 1000000, index = 6 }),
        entry({ kind = "buyTab", name = "Thrall", amount = 0, index = 5 }),
        entry({ kind = "depositSummary", amount = 5000, index = 4 }),
        entry({ kind = "buyRename", name = "Thrall", amount = 100, index = 3 }),
        entry({ kind = "refundRename", name = "Thrall", amount = 100, index = 2 }),
        entry({ kind = "deposit", amount = 7, index = 1 }),
      }
      local g = open()
      view(g, -3)
      assert.are.same({ { price(300), action("Repair", "Thrall") }, { price(1000), action("BuyTab", "Thrall") },
        { price(1000000), action("BuyTab", "Thrall") }, { "Tab unlocked", action("BuyTab", "Thrall") },
        { price(5000), action("DepositGold", "Guild perks") }, { price(100), action("WithdrawGold", "Thrall") },
        { price(100), action("DepositGold", "Thrall") }, { price(7), action("DepositGold", UNKNOWN) } }, cards(g))
      local words = {}
      for _, s in ipairs(g.content.order) do
        for _, e in ipairs(s.entries) do table.insert(words, e.item.log.lines[1]) end
      end
      assert.are.same({ "Thrall repaired " .. GetMoneyString(300, true), "Thrall withdrew for a tab " .. GetMoneyString(1000, true),
        "Thrall bought a tab " .. GetMoneyString(1000000, true), "Thrall unlocked a tab", "Guild perks deposited " .. GetMoneyString(5000, true),
        "Thrall renamed the guild " .. GetMoneyString(100, true), "Thrall was refunded a guild rename " .. GetMoneyString(100, true),
        UNKNOWN .. " deposited " .. GetMoneyString(7, true) }, words, "its tooltip says it in Blizzard's money log's words")
    end)

    it("shows every tab's item log on All Tabs, asked one log at a time, newest first across them", function()
      data.logLoaded[1], data.logLoaded[2], data.logLoaded[4] = true, true, true
      local g = open()
      view(g, -2)
      assert.are.same({ { 1, 2, 4 } }, calls.logs, "every tab the player can view")
      assert.are.same({ ago(0, 0, 0, 1), ago(0, 0, 0, 3), ago(0, 0, 1, 0) }, sectionNames(g))
      assert.are.same({ { "Ore", action("Withdraw", UNKNOWN) }, { "Sword", action("Deposit", "Arthas") },
        { "Ore", action("Move", "Jaina") } }, cards(g))
      local withdrawn = firstCard(g)
      assert.are.equal(777, withdrawn.icon:GetTexture())
      assert.are.equal("20", withdrawn.count:GetText())
      assert.are.same({ "Withdrawn by " .. UNKNOWN, "Count: 20", "Out of Mats", ago(0, 0, 0, 1) }, withdrawn.log.lines)
      local moved = g.content.order[3].entries[1].item
      assert.are.same({ "Moved by Jaina", "Count: 4", "From Gear to Mats", ago(0, 0, 1, 0) }, moved.log.lines)
      assert.are.equal("3 entries", g.freeText:GetText())
    end)

    -- Asked: "going from all tabs, to a specific item tab, to money log, then back to an item tab should 'just work'".
    it("goes from All Tabs to a tab, to the money log and back to a tab's items, one tab chosen at a time", function()
      data.logLoaded[MONEY] = true
      local g = open()
      click(tabNamed(g, "Gear").button)
      assert.are.equal(1001, g.tabs.selected)
      view(g, -3)
      assert.are.equal(-3, g.tabs.selected)
      assert.are.equal("Moonguard Traders", g.title:GetText(), "the guild's money, not Gear's")
      assert.are.equal(3, #cards(g))
      messages = {}
      click(tabNamed(g, "Mats").button)
      assert.are.equal(1002, g.tabs.selected)
      assert.are.equal(1002, g:GetCurrentTabID())
      assert.are.equal("Mats", g.title:GetText())
      assert.is_false(g.content.cards)
      assert.are.same({}, cards(g), "the log's cards are gone")
      assert.are.equal("", g.freeText:GetText(), "nor its count, until Mats' items arrive (found by the bug review)")
      assert.are.same({ { { guild = true, resetLayout = true } } }, sent("bags/Rederive"))
      assert.are.same({ 1, 2 }, calls.load, "each tab asked of the server as it is chosen")
      view(g, -2)
      assert.are.equal(-2, g.tabs.selected)
      click(tabNamed(g, "All Tabs").button)
      assert.are.equal(ALL, g.tabs.selected)
      assert.is_false(data.showTabs)
      assert.are.equal(SECTION_GRID, data.views[GUILD])
    end)

    it("shows every tab's log whichever tab showed before it", function()
      data.showTabs = true
      data.logLoaded[1], data.logLoaded[2], data.logLoaded[4] = true, true, true
      local g = open()
      assert.are.equal(1002, g:GetCurrentTabID())
      view(g, -2)
      assert.are.same({ { 1, 2, 4 } }, calls.logs)
      assert.are.equal(3, #cards(g))
      assert.are.equal(2, g:DepositTab(), "deposits still go to the tab shown last")
    end)

    it("says the log is still loading while a tab's has not arrived, and nothing was logged once all have", function()
      local g = open()
      view(g, -2)
      assert.are.equal("Loading...", g.emptyText:GetText())
      data.itemLogs = {}
      for _, n in ipairs({ 1, 2, 4 }) do data.logLoaded[n] = true end
      handlers["guildbank/LogLoaded"](ctx(), 4)
      assert.is_true(g.emptyText:IsShown())
      assert.are.equal("Nothing logged yet", g.emptyText:GetText())
    end)

    it("draws a log again when one arrives unasked", function()
      data.logLoaded[1], data.logLoaded[2], data.logLoaded[4] = true, true, true
      local g = open()
      view(g, -2)
      table.insert(data.itemLogs[2], 1, entry({ kind = "deposit", name = "Sylvanas", link = ORE, count = 2, tab = 2, index = 2 }))
      handlers["guildbank/LogChanged"](ctx())
      assert.are.same({ "Ore", action("Deposit", "Sylvanas") }, cards(g)[1])
    end)

    it("asks for the money log again when the guild's gold changes while it shows", function()
      data.logLoaded[MONEY] = true
      local g = open()
      view(g, -3)
      handlers["guildbank/MoneyChanged"](ctx())
      assert.are.same({ { MONEY } }, calls.logs, "the withdrawal limit changed, not the gold (GUILDBANK_UPDATE_WITHDRAWMONEY)")
      data.money = data.money + 100
      handlers["guildbank/MoneyChanged"](ctx())
      assert.are.same({ { MONEY }, { MONEY } }, calls.logs)
      click(tabNamed(g, "All Tabs").button)
      data.money = data.money + 100
      handlers["guildbank/MoneyChanged"](ctx())
      assert.are.equal(2, #calls.logs, "only while it shows")
    end)

    -- Found by the bug review: a tab bought, or opened to the player's rank, while a log or Info showed was never asked
    -- for, its header saying Loading... for good.
    it("asks for a tab that comes into view while a log or Info shows, and only for what it has not received", function()
      data.logLoaded[1], data.logLoaded[2], data.logLoaded[4] = true, true, true
      local g = open()
      view(g, -2)
      handlers["guildbank/TabsChanged"](ctx())
      assert.are.equal(1, #calls.logs, "every tab shown has its log")
      data.tabs[3].viewable = true
      handlers["guildbank/TabsChanged"](ctx())
      assert.are.same({ 3 }, calls.logs[2])
      data.textLoaded[1], data.textLoaded[2], data.textLoaded[4] = true, true, true
      view(g, -4)
      data.tabs[3].viewable = false
      handlers["guildbank/TabsChanged"](ctx())
      assert.are.equal(1, #calls.texts)
      data.tabs[3].viewable = true
      handlers["guildbank/TabsChanged"](ctx())
      assert.are.same({ 3 }, calls.texts[2])
    end)

    -- Found by the bug review: a guild button takes its dimming from the read it was drawn from, so items drawn again
    -- from the last read showed every item while the search box still held a search.
    it("applies the search box's text to its items again back on a tab's items", function()
      override(stubs.search, "Search", function(_, text) return { ["1002_4"] = text == "ore" } end)
      local g = open()
      override(stubs.searchBox, "GetSearchText", function() return g.searchBox.textBox:GetText() end)
      g:Draw(ctx(), oreRead())
      view(g, -2)
      g.searchBox.textBox:SetText("zzz")
      click(tabNamed(g, "All Tabs").button)
      assert.is_false(g.content.buttons["1002_4"].button:GetMatchesSearch())
      view(g, -2)
      g.searchBox.textBox:SetText("")
      click(tabNamed(g, "All Tabs").button)
      assert.is_true(g.content.buttons["1002_4"].button:GetMatchesSearch())
    end)

    it("lists a log's and Info's tabs in the order the player put them on the rail", function()
      data.tabOrder.guild = { 1004, 1001 }
      data.textLoaded[1], data.textLoaded[2], data.textLoaded[4] = true, true, true
      local g = open()
      view(g, -4)
      assert.are.same({ { 4, 1, 2 } }, calls.texts)
      assert.are.same({ "Donations", "Gear", "Mats" }, sectionNames(g))
    end)

    it("lets go of the guild bank's buttons in a log, and draws them at once from the last read back on the tab shown", function()
      data.logLoaded[MONEY] = true
      local g = open()
      g:Draw(ctx(), oreRead())
      local ore = g.content.buttons["1002_4"]
      assert.is_true(ore.frame:IsShown())
      view(g, -3)
      assert.is_false(ore.frame:IsShown())
      assert.is_nil(g.content.buttons["1002_4"])
      local later = oreRead()
      later.tabs[ALL].categories[1].name = "Metals"
      later.tabs[ALL].items[1].itemInfo.category = "Metals"
      g:Draw(ctx(), later)
      assert.are.equal(ago(0, 0, 0, 1), g.content.order[1].name, "a read waits while a log shows")
      click(tabNamed(g, "All Tabs").button)
      assert.is_false(g.content.cards)
      assert.are.same({ "Metals" }, sectionNames(g))
      assert.is_true(g.content.buttons["1002_4"].frame:IsShown())
      assert.are.equal(ALL, g.tabs.selected)
    end)

    it("lays a log out in one column of cards, whatever the guild bank's section columns", function()
      override(stubs.database, "GetNextSectionColumns", function() return 3 end)
      local g = open()
      assert.are.equal(3, (g:SectionColumns()))
      view(g, -2)
      assert.are.equal(1, (g:SectionColumns()))
    end)

    it("dims the cards a search leaves out, by what they say", function()
      data.logLoaded[MONEY] = true
      local g = open()
      view(g, -3)
      g.searchBox.textBox:SetText("thrall")
      g:Search(ctx(), {})
      local dim = style.Theme.Vendor.SearchDim
      local alphas = {}
      for _, s in ipairs(g.content.order) do table.insert(alphas, s.entries[1].item.frame:GetAlpha()) end
      assert.are.same({ 1, dim, dim }, alphas)
      g.searchBox.textBox:SetText("")
      g:ResetSearch(ctx())
      assert.are.equal(1, g.content.order[2].entries[1].item.frame:GetAlpha())
    end)

    it("drags, withdraws and files nothing from a log's sections", function()
      data.logLoaded[MONEY] = true
      local g = open()
      view(g, -3)
      local section = g.content.order[1]
      g:OnHeaderDragStart(section)
      assert.is_false(nextDrag:IsActive())
      g:OnHeaderClick(ctx(), section, "RightButton")
      assert.are.same({}, calls.withdrawn)
    end)

    it("passes an item dropped on a log's card to the guild bank, as a drop on the panel does", function()
      data.logLoaded[MONEY] = true
      local g = open()
      view(g, -3)
      local card = firstCard(g)
      card.card:GetScript("OnReceiveDrag")(card.card)
      assert.are.same({ "current" }, calls.place)
    end)

    it("opens on its items again, its cards let go", function()
      data.logLoaded[MONEY] = true
      local g = open()
      view(g, -3)
      local card = firstCard(g)
      addon.atGuildBank = false
      handlers["guildbank/Closed"](ctx())
      finishTweens()
      g.frame:GetScript("OnHide")(g.frame)
      assert.is_false(card.frame:IsShown())
      open(g)
      assert.are.equal(ALL, g.tabs.selected)
      assert.is_false(g.content.cards)
    end)

    describe("Info", function()
      local function block(g, n)
        return g.infoBlocks[n]
      end

      before_each(function()
        data.texts[1], data.texts[2] = "Raid gear only", "Mats for crafters"
        data.canEditText[1] = true
        data.textLoaded[1], data.textLoaded[2], data.textLoaded[4] = true, true, true
      end)

      it("shows each tab's info text, asked of the server, a section a tab, for every tab on All Tabs", function()
        local g = open()
        view(g, -4)
        assert.are.same({ { 1, 2, 4 } }, calls.texts)
        assert.are.same({ "Gear", "Mats", "Donations" }, sectionNames(g))
        assert.are.equal("Raid gear only", block(g, 1).area:GetText())
        assert.are.equal(block(g, 1), g.content.order[1].block)
        assert.is_false(g.content.cards)
        assert.are.equal("", g.content.order[1].count:GetText())
      end)

      it("lets a member who may edit a tab's text change it and save it, and shows the others read only", function()
        local g = open()
        view(g, -4)
        local gear, mats = block(g, 1), block(g, 2)
        assert.is_true(gear.save.frame:IsShown())
        assert.is_true(gear.area.editBox:IsEnabled())
        assert.is_false(mats.save.frame:IsShown())
        assert.is_false(mats.area.editBox:IsEnabled())
        assert.are.equal(500, gear.area.editBox:GetMaxLetters(), "as long as Blizzard's Info tab lets it be")
        gear.area.editBox:SetText("Raid gear and gems")
        click(gear.save.frame)
        assert.are.same({ { tab = 1, text = "Raid gear and gems" } }, calls.saved)
        click(gear.save.frame)
        assert.are.equal(1, #calls.saved, "nothing changed since")
      end)

      it("makes room for the save button only where it shows", function()
        local g = open()
        view(g, -4)
        local gear, mats = block(g, 1), block(g, 2)
        assert.is_true(gear:Height(300) > mats:Height(300))
        assert.are.equal(mats:Height(300), mats.area.frame:GetHeight())
      end)

      it("takes a text that arrives, and keeps what the player typed and did not save", function()
        local g = open()
        view(g, -4)
        local gear, mats = block(g, 1), block(g, 2)
        gear.area.editBox:SetText("half typed")
        data.texts[1], data.texts[2] = "Changed by an officer", "Mats, sorted"
        handlers["guildbank/TextLoaded"](ctx(), 1)
        handlers["guildbank/TextLoaded"](ctx(), 2)
        assert.are.equal("half typed", gear.area:GetText())
        assert.are.equal("Mats, sorted", mats.area:GetText())
      end)

      -- Found by the bug review: the canvas keeps sections by name, so the second of two tabs named alike took the
      -- first's section, and the first's text was never drawn.
      it("tells two tabs of the same name apart, each its own section", function()
        data.tabs[2].name = "Gear"
        local g = open()
        view(g, -4)
        assert.are.same({ "Gear (tab 1)", "Gear (tab 2)", "Donations" }, sectionNames(g))
        assert.are.equal(block(g, 1), g.content.order[1].block)
        assert.are.equal(block(g, 2), g.content.order[2].block)
      end)

      -- Found by the bug review: a member whose rank lost the right to edit while typing kept their unsaved text, read
      -- only, with no Save to keep it nor the tab's own text to see.
      it("puts the tab's own text back when the member may no longer edit it", function()
        local g = open()
        view(g, -4)
        local gear = block(g, 1)
        gear.area.editBox:SetText("half typed")
        data.canEditText[1] = false
        handlers["guildbank/TextLoaded"](ctx(), 1)
        assert.are.equal("Raid gear only", gear.area:GetText())
        assert.is_false(gear.save.frame:IsShown())
      end)

      -- Found by the bug review: the guild bank opened again while its panel still slid out (Wipe waits for it to hide)
      -- kept what was typed and not saved.
      it("forgets unsaved text as the visit ends, though the guild bank opens again before the panel is out", function()
        local g = open()
        view(g, -4)
        local gear = block(g, 1)
        gear.area.editBox:SetText("unsaved")
        addon.atGuildBank = false
        handlers["guildbank/Closed"](ctx())
        open(g)
        view(g, -4)
        assert.are.equal("Raid gear only", gear.area:GetText())
      end)

      -- Found by the second review: forgotten as the visit ended, every box read "Nothing written" through the slide out.
      it("keeps each tab's text on screen as the panel slides out", function()
        local g = open()
        view(g, -4)
        addon.atGuildBank = false
        handlers["guildbank/Closed"](ctx())
        assert.are.equal("Raid gear only", block(g, 1).area:GetText())
      end)

      -- Found by the second review: Info follows the rail's order, and a tab moved there left it as it was.
      it("follows a tab moved on the rail", function()
        local g = open()
        view(g, -4)
        g.tabs.onReorder(ctx(), { ALL, 1004, 1002, 1001 })
        assert.are.same({ "Donations", "Mats", "Gear" }, sectionNames(g))
      end)

      it("tells apart a tab named as another is told apart", function()
        data.tabs[2].name = "Gear"
        data.tabs[4].name = "Gear (tab 1)"
        local g = open()
        view(g, -4)
        local names = sectionNames(g)
        assert.are.equal(3, #names)
        local seen = {}
        for _, n in ipairs(names) do
          assert.is_nil(seen[n], n)
          seen[n] = true
        end
        for i = 1, 3 do
          assert.are.equal(block(g, ({ 1, 2, 4 })[i]), g.content.order[i].block)
        end
      end)

      -- Hidden and shown again, a text box could lose the player's typing focus (not seen in game): one tab's text
      -- arriving must not hide another's box.
      it("never hides the box being typed in when another tab's text arrives", function()
        data.textLoaded[2] = nil
        local g = open()
        view(g, -4)
        local gear = block(g, 1)
        gear.area.editBox:SetFocus()
        local hidden = 0
        local hide = gear.frame.Hide
        gear.frame.Hide = function(f) hidden = hidden + 1 hide(f) end
        data.textLoaded[2] = true
        handlers["guildbank/TextLoaded"](ctx(), 2)
        gear.frame.Hide = hide
        assert.are.equal(0, hidden)
        assert.is_true(gear.area.editBox:HasFocus())
      end)

      it("says Loading... in a tab's header until its text arrives", function()
        data.textLoaded[2] = nil
        local g = open()
        view(g, -4)
        assert.are.equal("Loading...", g.content.order[2].count:GetText())
        data.textLoaded[2] = true
        handlers["guildbank/TextLoaded"](ctx(), 2)
        assert.are.equal("", g.content.order[2].count:GetText())
      end)

      it("shows every tab's text whichever tab showed before it, and lets go of them for a tab's items", function()
        data.showTabs = true
        local g = open()
        view(g, -4)
        assert.are.same({ { 1, 2, 4 } }, calls.texts)
        assert.are.same({ "Gear", "Mats", "Donations" }, sectionNames(g))
        click(tabNamed(g, "Mats").button)
        assert.is_false(block(g, 1).frame:IsShown())
        assert.is_false(block(g, 2).frame:IsShown())
      end)

      it("lets go of the text box's focus as the view changes, and forgets unsaved text when the visit ends", function()
        local g = open()
        view(g, -4)
        local gear = block(g, 1)
        gear.area.editBox:SetFocus()
        gear.area.editBox:SetText("unsaved")
        view(g, -2)
        assert.is_false(gear.area.editBox:HasFocus())
        addon.atGuildBank = false
        handlers["guildbank/Closed"](ctx())
        finishTweens()
        g.frame:GetScript("OnHide")(g.frame)
        open(g)
        view(g, -4)
        assert.are.equal("Raid gear only", gear.area:GetText())
      end)
    end)
  end)

  describe("closing", function()
    it("slides out and ends the visit once when its close button is clicked", function()
      local g = open()
      click(g.closeButton)
      g:Hide(ctx())
      assert.are.equal(1, calls.close)
      finishTweens()
      assert.is_false(g:IsShown())
    end)

    it("ends the visit a frame later when Escape hides it", function()
      local g = open()
      g.frame:Hide()
      g.frame:GetScript("OnHide")(g.frame)
      assert.are.equal(0, calls.close)
      runTimers()
      assert.are.equal(1, calls.close)
    end)

    it("ends nothing when the visit ended before the frame passed", function()
      local g = open()
      g.frame:Hide()
      g.frame:GetScript("OnHide")(g.frame)
      addon.atGuildBank = false
      handlers["guildbank/Closed"](ctx())
      runTimers()
      assert.are.equal(0, calls.close)
    end)

    it("slides out when the visit ends, closing Blizzard's guild bank dialogs, and lets go of its buttons once out", function()
      local g = open()
      g:Draw(ctx(), { sortedItems = {}, tabs = { [ALL] = { categories = { { name = "Ore" } }, items = {
        { slotkey = "1002_4", bagid = 1002, slotid = 4, guildTab = 2, itemInfo = { category = "Ore", itemIcon = 5,
          currentItemCount = 1, itemQuality = 1, classID = 7 } } } } } })
      local ore = g.content.buttons["1002_4"]
      addon.atGuildBank = false
      handlers["guildbank/Closed"](ctx())
      assert.are.same({ "GUILDBANK_DEPOSIT", "GUILDBANK_WITHDRAW", "CONFIRM_BUY_GUILDBANK_TAB" }, _G._hiddenPopups)
      assert.is_true(ore.frame:IsShown(), "it slides out full")
      finishTweens()
      g.frame:GetScript("OnHide")(g.frame)
      assert.is_false(g:IsShown())
      assert.is_false(ore.frame:IsShown())
      assert.are.equal(0, calls.close, "the visit had ended")
    end)
  end)

  -- Enable Guild Bank Window off (#1262, next-bagsystem.md §11g): the bag system switches the guild bank off (Deactivate) and
  -- gives Blizzard's guild bank frame back, which shows the guild bank, its tabs and its dialogs.
  describe("switched off", function()
    -- switchedOff opens a tab by itself, ends the visit, and switches the panel off.
    local function switchedOff()
      data.showTabs = true
      local g = open()
      assert.are.equal(1002, g.shownTab)
      addon.atGuildBank = false
      handlers["guildbank/Closed"](ctx())
      finishTweens()
      g.frame:GetScript("OnHide")(g.frame)
      g:Deactivate(ctx())
      messages, _G._hiddenPopups = {}, {}
      return g
    end

    it("switches no tab when the guild's tabs change while Blizzard's frame shows the guild bank", function()
      local g = switchedOff()
      addon.atGuildBank = true
      data.tabs[2].viewable = false
      handlers["guildbank/TabsChanged"](ctx())
      assert.is_true(data.showTabs, "the tab shown by itself stays the player's choice")
      assert.are.same({}, sent("bags/Rederive"))
      assert.is_false(g:IsShown())
    end)

    it("closes none of Blizzard's guild bank dialogs as the visit ends: Blizzard's frame closes its own", function()
      switchedOff()
      handlers["guildbank/Closed"](ctx())
      assert.are.same({}, _G._hiddenPopups)
    end)

    it("follows visits again once switched back on", function()
      local g = switchedOff()
      g:Activate(ctx())
      open(g)
      data.tabs[2].viewable = false
      handlers["guildbank/TabsChanged"](ctx())
      assert.is_false(data.showTabs, "every tab shows once the one shown by itself is closed to the player")
      addon.atGuildBank = false
      handlers["guildbank/Closed"](ctx())
      assert.are.same({ "GUILDBANK_DEPOSIT", "GUILDBANK_WITHDRAW", "CONFIRM_BUY_GUILDBANK_TAB" }, _G._hiddenPopups)
    end)

    -- Its search box keeps its text while BetterBags Next is off, when Enable Enter to Make Category may change.
    it("catches its search box's Enter hint up once switched back on", function()
      local g = switchedOff()
      g:Activate(ctx())
      assert.are.equal(1, g.searchBox.enterLabelUpdates)
    end)
  end)

  describe("drops", function()
    it("puts the item held into the guild bank's current tab while every tab shows", function()
      local g = open()
      assert.are.equal("placed", g:PlaceCursorItem())
      assert.are.same({ "current" }, calls.place)
    end)

    it("puts the item held into the tab shown by itself", function()
      data.showTabs = true
      local g = open()
      g:PlaceCursorItem()
      assert.are.same({ 2 }, calls.place)
    end)
  end)

  -- Sections dragged in and out (next.md §7, guild-bank.md §5): the guild bank says what it takes and
  -- moves it, as the vendor sells what is dragged onto it.
  it("reads its own bag's Compact Sections", function()
    override(stubs.database, "GetNextSectionCompact", function(_, kind) return kind == const.BAG_KIND.GUILD end)
    assert.is_true(select(5, open():SectionColumns()))
  end)

  describe("sections moved in and out", function()
    local function bagItem(bag, slot, opts)
      opts = opts or {}
      return { bagid = bag, slotid = slot, slotkey = bag .. "_" .. slot, piles = opts.piles,
        itemInfo = { isBound = opts.bound or false } }
    end

    it("deposits into the tab shown by itself, else the guild bank's current tab, only where the player may", function()
      local g = open()
      assert.are.equal(2, g:DepositTab())
      data.tabs[2].canDeposit = false
      assert.is_nil(g:DepositTab())
      data.showTabs = true
      data.current = 1
      g = open(g)
      assert.are.equal(1, g:DepositTab())
    end)

    it("deposits a backpack section's items and their piles, leaving out bound items and other bags'", function()
      local g = open()
      local result = g:Deposit(ctx(), {
        bagItem(0, 1, { piles = { bagItem(1, 4) } }),
        bagItem(0, 2, { bound = true }),
        bagItem(6, 3),
      })
      assert.are.equal("deposited", result)
      assert.are.same({ { slots = { { bag = 0, slot = 1 }, { bag = 1, slot = 4 } }, tab = 2 } }, calls.deposited)
    end)

    it("deposits into the tab it was dropped on", function()
      local g = open()
      g:Deposit(ctx(), { bagItem(0, 1) }, 1001)
      assert.are.equal(1, calls.deposited[1].tab)
    end)

    -- Confirmed in the guild bank itself, as a big sale is in the vendor (NextDrag docks the section).
    it("deposits into a tab the player cannot take items back out of only once confirmed, with no dialog", function()
      local g = open()
      local items = { bagItem(0, 1), bagItem(0, 2) }
      local result, confirmation = g:Deposit(ctx(), items, 1004)
      assert.are.equal("confirm", result)
      assert.are.same({ title = "Deposit 2 items?", warning = "You cannot take them back out of Donations.",
        hint = "Double-click to deposit · Right-click to cancel" }, confirmation)
      assert.are.same({}, calls.deposited)
      assert.is_nil(asked)
      assert.are.equal("deposited", g:Deposit(ctx(), items, 1004, true))
      assert.are.equal(4, calls.deposited[1].tab)
    end)

    it("deposits nothing when nothing in the section can go in, or no tab takes deposits", function()
      local g = open()
      assert.are.equal("nothing", g:Deposit(ctx(), { bagItem(0, 2, { bound = true }) }))
      data.tabs[2].canDeposit = false
      assert.are.equal("nothing", g:Deposit(ctx(), { bagItem(0, 1) }))
      assert.are.same({}, calls.deposited)
      assert.is_nil(asked)
    end)

    it("withdraws a section on a right click on its header, and says so", function()
      local g = open()
      g:Draw(ctx(), { sortedItems = {}, tabs = { [ALL] = { categories = { { name = "Ore" } }, items = {
        { slotkey = "1002_4", bagid = 1002, slotid = 4, guildTab = 2, itemInfo = { category = "Ore", itemIcon = 5,
          currentItemCount = 20, itemQuality = 1, classID = 7 } } } } } })
      local section = g.content.byName.Ore
      g:OnHeaderClick(ctx(), section, "RightButton")
      assert.are.equal(1, #calls.withdrawn)
      assert.are.equal("1002_4", calls.withdrawn[1][1].slotkey)
      local lines = {}
      local saved = { GameTooltip.SetText, GameTooltip.AddLine }
      GameTooltip.SetText = function(_, text) table.insert(lines, text) end
      GameTooltip.AddLine = function(_, text) table.insert(lines, text) end
      g:OnHeaderEnter(section)
      GameTooltip.SetText, GameTooltip.AddLine = saved[1], saved[2]
      assert.are.same({ "Ore", "Drag to reorder, or onto the backpack to take it out.", "Right-click to take it out to your bags." }, lines)
    end)

    it("withdraws a guild section's items and their piles", function()
      local g = open()
      local a = { bagid = 1002, slotid = 4, guildTab = 2 }
      local pile = { bagid = 1001, slotid = 9, guildTab = 1 }
      a.piles = { pile }
      g:Withdraw({ a })
      assert.are.same({ { a, pile } }, calls.withdrawn)
    end)
  end)

  describe("switching designs", function()
    it("hides at once and lets go of its buttons when BetterBags Next is switched off", function()
      local g = open()
      g:Deactivate(ctx())
      assert.is_false(g:IsShown())
    end)
  end)

  -- Blizzard's ShowGuildBankFrame shows its frame (ShowUIPanel), then ends the visit at once when the
  -- frame is not visible (Blizzard_GuildBankUI_Bootstrap.lua; the TBC, Wrath, Cata and Mists UIParent
  -- do the same), and the frame's OnHide ends it too (GuildBankFrameMixin:OnHide). So the frame is put
  -- under a tiny shown frame first (visible to Blizzard's check, never seen), its OnHide taken off,
  -- and a frame later under the hidden frame (Bagnon's takeover, core/features/uiOverrides.lua).
  describe("Blizzard's guild bank frame", function()
    local sneaky, savedFrame, savedShowUIPanel

    -- showGuildBankFrame is Blizzard's ShowGuildBankFrame.
    local function showGuildBankFrame()
      ShowUIPanel(GuildBankFrame)
      if not GuildBankFrame:IsVisible() then
        CloseGuildBankFrame()
      end
    end

    before_each(function()
      savedFrame, savedShowUIPanel = _G.GuildBankFrame, _G.ShowUIPanel
      -- As the module starts: nothing hooked or taken (each test puts the global back).
      nextGuildBank.hookedShow, nextGuildBank.hookedFrame, nextGuildBank.taken = false, nil, nil
      sneaky = CreateFrame("Frame")
      sneaky:Hide()
      _G.GuildBankFrame = CreateFrame("Frame", "GuildBankFrame", UIParent)
      _G.GuildBankFrame:Hide()
      _G.GuildBankFrame:SetScript("OnHide", function() CloseGuildBankFrame() end)
    end)

    after_each(function()
      nextGuildBank:GiveBack()
      _G.GuildBankFrame, _G.ShowUIPanel = savedFrame, savedShowUIPanel
    end)

    it("stays shown and visible to Blizzard's check, never seen, and is hidden a frame later", function()
      local g = nextGuildBank:Create(ctx())
      nextGuildBank:TakeOver(sneaky)
      addon.atGuildBank = true
      showGuildBankFrame()
      assert.are.equal(0, _G._guildBankCalls.closed, "Blizzard's visibility check passed")
      assert.is_true(GuildBankFrame:IsShown())
      assert.is_nil(GuildBankFrame:GetScript("OnHide"), "its OnHide no longer ends the visit")
      local tiny = GuildBankFrame:GetParent()
      assert.are_not.equal(UIParent, tiny)
      assert.is_true(tiny:GetScale() < 0.01)
      runTimers()
      assert.are.equal(sneaky, GuildBankFrame:GetParent())
      assert.is_true(GuildBankFrame:IsShown())
      assert.is_false(GuildBankFrame:IsVisible())
      assert.are.equal(0, _G._guildBankCalls.closed)
      local _ = g
    end)

    it("ends the visit a frame later when something hides the frame during a visit (another panel)", function()
      nextGuildBank:Create(ctx())
      nextGuildBank:TakeOver(sneaky)
      addon.atGuildBank = true
      showGuildBankFrame()
      runTimers()
      GuildBankFrame:Hide()
      assert.are.equal(0, calls.close)
      runTimers()
      assert.are.equal(1, calls.close)
    end)

    it("hooks the frame's Hide once, and ShowUIPanel once, however often it is taken", function()
      nextGuildBank:Create(ctx())
      nextGuildBank:TakeOver(sneaky)
      local hooked = ShowUIPanel
      nextGuildBank:GiveBack()
      nextGuildBank:TakeOver(sneaky)
      assert.are.equal(hooked, ShowUIPanel)
      addon.atGuildBank = true
      showGuildBankFrame()
      runTimers()
      showGuildBankFrame()
      runTimers()
      GuildBankFrame:Hide()
      runTimers()
      assert.are.equal(1, calls.close)
    end)

    it("is given back to UIParent with its OnHide when BetterBags Next is switched off", function()
      nextGuildBank:Create(ctx())
      nextGuildBank:TakeOver(sneaky)
      addon.atGuildBank = true
      showGuildBankFrame()
      runTimers()
      addon.atGuildBank = false
      GuildBankFrame:Hide()
      nextGuildBank:GiveBack()
      assert.are.equal(UIParent, GuildBankFrame:GetParent())
      assert.is_function(GuildBankFrame:GetScript("OnHide"))
      showGuildBankFrame()
      assert.are.equal(UIParent, GuildBankFrame:GetParent(), "not taken while given back")
    end)

    it("leaves any other panel alone", function()
      nextGuildBank:Create(ctx())
      nextGuildBank:TakeOver(sneaky)
      local other = CreateFrame("Frame", nil, UIParent)
      other:Hide()
      ShowUIPanel(other)
      assert.are.equal(UIParent, other:GetParent())
    end)
  end)

  -- BetterBags Next, pixel perfect (docs/next-pixel-perfect.md): the guild bank at rest, its buttons' parts
  -- included, on whole screen pixels, full and small, on the reporter's window at 65% and a common screen.
  describe("on the screen's pixels", function()
    local layout = dofile("spec/helpers/layout.lua")
    local undo

    after_each(function()
      if undo then undo() undo = nil end
    end)

    local function offGrid(g)
      for _ = 1, 3 do
        finishTweens()
        render:Flush()
        motion:Step(10)
      end
      local skip = {}
      for _, key in ipairs({ "edgeSparkles", "cloudSparkles" }) do
        if g[key] ~= nil then skip[g[key].frame] = true end
      end
      for _, puff in ipairs(g.cloud.puffs) do skip[puff.texture] = true end
      -- Sonata's item button styler rounds the icon and the count itself (spec/sonata/elements_spec.lua);
      -- here Sonata is a stand-in.
      for _, b in pairs(g.content.buttons) do
        skip[b.button.icon] = true
        skip[b.button.Count] = true
      end
      return layout.PixelCheck(g.frame, { owners = { guild = g }, skip = skip })
    end

    for _, size in ipairs({ "full", "small" }) do
      for _, screen in ipairs({ { 3396, 1362, 0.65 }, { 1920, 1080, 1 } }) do
        local name = string.format("%s, on %dx%d at %d%%", size, screen[1], screen[2], screen[3] * 100)
        it("draws its tab, its buttons' counts, item levels, upgrade arrows and borders on whole pixels, " .. name, function()
          override(stubs.database, "GetNextSize", function() return size end)
          override(stubs.database, "GetNextSectionColumns", function() return 1 end)
          override(stubs.database, "GetNextSectionFill", function() return "across" end)
          override(stubs.database, "GetNextSectionSpan", function() return false end)
          override(stubs.database, "GetNextSectionWideRows", function() return 2 end)
          override(stubs.database, "GetNextBagScale", function() return 100 end)
          override(stubs.database, "GetNextSmallPlace", function() return nil end)
          override(stubs.database, "GetNextSmallSize", function() return nil end)
          override(stubs.database, "GetClampBagsToScreen", function() return true end)
          override(stubs.database, "GetItemLevelOptions", function() return { enabled = true, color = false } end)
          undo = layout.UseScreen(screen[1], screen[2], screen[3])
          local g = open()
          g:Draw(ctx(), {
            sortedItems = {},
            tabs = { [ALL] = { categories = { { name = "Ore" }, { name = "Armor" } }, items = {
              { slotkey = "1002_4", bagid = 1002, slotid = 4, guildTab = 2, itemInfo = { category = "Ore", itemIcon = 5,
                currentItemCount = 20, itemQuality = 1, classID = 7 } },
              { slotkey = "1002_5", bagid = 1002, slotid = 5, guildTab = 2, isUpgrade = true, itemInfo = { category = "Armor",
                itemIcon = 6, currentItemCount = 1, itemQuality = 3, classID = Enum.ItemClass.Armor, currentItemLevel = 600 } },
            }, freeSpace = { showAll = false, buttons = { { slotkey = "1001_2", bagid = 1001, slotid = 2, count = 96,
              key = "Gear", itemInfo = { emptySlotName = "Gear" } } } } } },
          })
          local armor = g.content.buttons["1002_5"]
          armor.button.Count:Show()
          armor.button.IconBorder:Show()
          assert.is_true(armor.itemLevel:IsShown() and armor.upgrade:IsShown())
          assert.are.same({}, offGrid(g))
        end)
      end
    end
  end)
end)
