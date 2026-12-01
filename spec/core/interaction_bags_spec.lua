-- interaction_bags_spec.lua -- What the backpack does at each interaction (core/hooks.lua,
-- .claude/rules/interaction-bags.md). The player picks, for each interaction BetterBags follows, whether its
-- window opens the backpack and closes it again (Open and Close, the default: what it always did), only opens
-- it (Open Only), or leaves it as it is (Leave Alone). Asked: #471 ("a toggle added to turn off bags closing
-- when leaving an NPC") and #755 (no auto open and no auto close on some interactions, trade among them).
-- Blizzard's Character panel has the same three choices (#1378), Leave Alone by default.

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

describe("what the backpack does at an interaction", function()
  local aceAddon = LibStub("AceAddon-3.0")
  local moduleNames = { "Debug", "Events", "Context", "Items", "Constants", "Database" }
  local oldModules, oldAddons = {}, {}
  local savedBags, savedGameMenu, savedState
  local sent, later, choices, shown, bankNeedsRecalculation

  -- Every interaction BetterBags follows, by its name in Enum.PlayerInteractionType.
  local NAMES = { "TradePartner", "Banker", "AccountBanker", "Merchant", "MailInfo", "Auctioneer", "GuildBanker",
    "VoidStorageBanker", "ScrappingMachine", "ItemUpgrade" }

  before_each(function()
    for _, name in ipairs(moduleNames) do
      oldModules[name] = addon.modules[name]
      oldAddons[name] = aceAddon.addons["BetterBags_" .. name]
      addon.modules[name] = nil
      aceAddon.addons["BetterBags_" .. name] = nil
    end
    StubBetterBagsModule("Debug").Log = function() end
    sent, later = {}, {}
    local events = StubBetterBagsModule("Events")
    events.SendMessage = function(_, _, message, options)
      table.insert(sent, { message = message, options = options })
    end
    events.SendMessageLater = function(_, _, message)
      table.insert(later, message)
    end
    StubBetterBagsModule("Context")
    StubBetterBagsModule("Constants").BAG_KIND = { BACKPACK = 0, BANK = 1 }
    bankNeedsRecalculation = false
    StubBetterBagsModule("Items").NeedsInteractionRecalculation = function() return bankNeedsRecalculation end
    choices = {}
    for _, name in ipairs(NAMES) do
      choices[name] = "openClose"
    end
    choices.CharacterFrame = "none"
    StubBetterBagsModule("Database").GetInteractionBags = function(_, name)
      assert.is_not_nil(choices[name], "asked about " .. tostring(name))
      return choices[name]
    end

    savedGameMenu = _G.GameMenuFrame
    _G.GameMenuFrame = { IsShown = function() return false end }
    savedState = {
      atInteracting = addon.atInteracting,
      atWarbank = addon.atWarbank,
      atAuctionHouse = addon.atAuctionHouse,
      backpackShouldOpen = addon.backpackShouldOpen,
      backpackShouldClose = addon.backpackShouldClose,
      UpdateButtonHighlight = addon.UpdateButtonHighlight,
      hasWarbank = addon.hasWarbank,
    }
    addon.UpdateButtonHighlight = function() end
    addon.hasWarbank = true
    shown = false
    savedBags = addon.Bags
    addon.Bags = { Backpack = {
      Show = function() shown = true end,
      Hide = function() shown = false end,
      IsShown = function() return shown end,
      IsClosing = function() return false end,
    } }

    loadfile("core/hooks.lua")("BetterBags")
  end)

  after_each(function()
    addon.Bags = savedBags
    _G.GameMenuFrame = savedGameMenu
    for key, value in pairs(savedState) do
      addon[key] = value
    end
    for _, name in ipairs(moduleNames) do
      addon.modules[name] = oldModules[name]
      aceAddon.addons["BetterBags_" .. name] = oldAddons[name]
    end
  end)

  -- run sends the bags/OpenClose messages sent for later, as Events does a frame later.
  local function run()
    local pending = later
    later = {}
    for _, message in ipairs(pending) do
      assert.are.equal("bags/OpenClose", message)
      addon.OnUpdate(nil)
    end
  end

  local function open(name)
    addon.OpenInteractionWindow(nil, nil, Enum.PlayerInteractionType[name])
    run()
  end

  local function close(name)
    addon.CloseInteractionWindow(nil, nil, Enum.PlayerInteractionType[name])
    run()
  end

  local function rederives()
    local out = {}
    for _, s in ipairs(sent) do
      if s.message == "bags/Rederive" then
        out[#out + 1] = s.options
      end
    end
    return out
  end

  local RECALCULATION = { resetLayout = true, backpack = true, bank = false, categoriesUnchanged = true }

  it("opens the backpack with every interaction's window and closes it with it, until told otherwise", function()
    for _, name in ipairs(NAMES) do
      open(name)
      assert.is_true(shown, name .. " opens it")
      close(name)
      assert.is_false(shown, name .. " closes it")
    end
  end)

  it("closes the backpack after an interaction set to Open and Close, even one the player opened first", function()
    shown = true
    open("Merchant")
    close("Merchant")
    assert.is_false(shown)
  end)

  describe("Open Only", function()
    before_each(function()
      choices.Merchant = "open"
    end)

    it("opens the backpack, and leaves it open after", function()
      open("Merchant")
      assert.is_true(shown)
      close("Merchant")
      assert.is_true(shown, "still open")
      assert.is_false(addon.backpackShouldClose)
    end)

    it("recalculates the backpack as the window closes, so what dimmed for it does not stay dimmed", function()
      open("Merchant")
      sent = {}
      close("Merchant")
      assert.are.same({ RECALCULATION }, rederives())
      assert.is_false(addon.atInteracting)
    end)
  end)

  describe("Leave Alone", function()
    before_each(function()
      choices.Merchant = "none"
    end)

    it("neither opens a closed backpack nor closes an open one", function()
      open("Merchant")
      assert.is_false(shown, "not opened")
      assert.is_false(addon.backpackShouldOpen)
      close("Merchant")
      assert.is_false(shown)
      shown = true
      open("Merchant")
      close("Merchant")
      assert.is_true(shown, "not closed")
      assert.is_false(addon.backpackShouldClose)
    end)

    -- What opening the backpack did (addon.OnUpdate): the backpack dims what the window cannot take, and the bank
    -- unmerges at a shop, whether the backpack shows now or is opened later.
    it("recalculates the bags for the window as it opens and as it closes, once each", function()
      bankNeedsRecalculation = true
      open("Merchant")
      assert.is_true(addon.atInteracting)
      assert.are.same({ { resetLayout = true, backpack = true, bank = true, categoriesUnchanged = true } }, rederives())
      sent = {}
      close("Merchant")
      assert.is_false(addon.atInteracting)
      assert.are.same({ { resetLayout = true, backpack = true, bank = true, categoriesUnchanged = true } }, rederives())
    end)

    it("still knows the Auction House is open", function()
      choices.Auctioneer = "none"
      open("Auctioneer")
      assert.is_true(addon.atAuctionHouse)
      close("Auctioneer")
      assert.is_false(addon.atAuctionHouse)
    end)

    it("opens the backpack the player opens during the visit, recalculated for the window", function()
      open("Merchant")
      sent = {}
      addon:ToggleAllBags({})
      addon.OnUpdate(nil)
      assert.is_true(shown)
      assert.are.same({ RECALCULATION }, rederives())
      close("Merchant")
      assert.is_true(shown, "left open as it leaves")
    end)
  end)

  it("reads each interaction's own choice", function()
    for _, left in ipairs(NAMES) do
      for _, name in ipairs(NAMES) do
        choices[name] = name == left and "none" or "openClose"
      end
      for _, name in ipairs(NAMES) do
        shown = false
        open(name)
        assert.are.equal(name ~= left, shown, name .. " with " .. left .. " left alone")
        close(name)
        assert.is_false(shown, name .. " with " .. left .. " left alone")
      end
    end
  end)

  it("reads the choice as the window opens and again as it closes", function()
    open("Banker")
    assert.is_true(shown)
    choices.Banker = "open"
    close("Banker")
    assert.is_true(shown, "changed to Open Only during the visit")
  end)

  -- A banker that opens the bank with no gossip first sends CharacterBanker, not Banker (WoW: Forever's Ironforge,
  -- Darnassus, Ratchet and Thunder Bluff bankers, #1375); Blizzard's bank frame opens for both on every client
  -- (BankFrame.lua, BankFrameTemplates.lua, PlayerInteractionFrameManager.lua). It follows the Bank choice, saved as
  -- "Banker", and is the character's bank, not the Warband bank.
  it("follows a banker that opens the bank at once with the Bank choice", function()
    for _, choice in ipairs({ "openClose", "open", "none" }) do
      choices.Banker = choice
      shown = false
      open("CharacterBanker")
      assert.are.equal(choice ~= "none", shown, "opened with " .. choice)
      assert.is_true(addon.atInteracting, "at the bank with " .. choice)
      assert.is_falsy(addon.atWarbank, "not at the Warband bank with " .. choice)
      close("CharacterBanker")
      assert.are.equal(choice == "open", shown, "closed with " .. choice)
      assert.is_false(addon.atInteracting, "left the bank with " .. choice)
    end
  end)

  -- One window closing as the next opens, in the same frame (walking from a mailbox to a vendor): the closing
  -- window's choice closes the backpack, and only a next window that opens it keeps it open, whatever order the two
  -- events come in. Before the setting the next window always opened it, so it always stayed open.
  describe("one window handing over to the next in the same frame", function()
    local function handOver(from, to, closeFirst)
      shown = false
      open(from)
      assert.is_true(shown)
      if closeFirst then
        addon.CloseInteractionWindow(nil, nil, Enum.PlayerInteractionType[from])
        addon.OpenInteractionWindow(nil, nil, Enum.PlayerInteractionType[to])
      else
        addon.OpenInteractionWindow(nil, nil, Enum.PlayerInteractionType[to])
        addon.CloseInteractionWindow(nil, nil, Enum.PlayerInteractionType[from])
      end
      run()
      return shown
    end

    for _, closeFirst in ipairs({ true, false }) do
      local order = closeFirst and " (the hide first)" or " (the show first)"
      it("keeps the backpack open for a next window that opens it" .. order, function()
        assert.is_true(handOver("MailInfo", "Merchant", closeFirst))
        choices.Merchant = "open"
        assert.is_true(handOver("MailInfo", "Merchant", closeFirst))
      end)

      it("closes it as an Open and Close window hands over to one that leaves it alone" .. order, function()
        choices.Merchant = "none"
        assert.is_false(handOver("MailInfo", "Merchant", closeFirst))
      end)

      it("leaves it open as an Open Only window hands over to one that leaves it alone" .. order, function()
        choices.MailInfo, choices.Merchant = "open", "none"
        assert.is_true(handOver("MailInfo", "Merchant", closeFirst))
      end)
    end
  end)

  -- Blizzard's Character panel (CharacterFrame, on any of its tabs), saved as "CharacterFrame" beside the interactions
  -- (#1378). Its window dims nothing in the bags, so it sends no recalculation and leaves atInteracting as it is. While
  -- the panel and an interaction window are both open, the backpack closes only once neither of them that opens it is
  -- open.
  describe("the Character panel", function()
    -- Stands in for CharacterFrame: its own shown flag stays set when only its parent hid it (a movie hides UIParent,
    -- MovieFrameMixin:OnShow; Alt+Z closes every window first, CloseAllWindows in the TOGGLEUI binding).
    local panel

    before_each(function()
      panel = { shown = false }
      function panel:IsShown() return self.shown end
    end)

    local function showPanel()
      panel.shown = true
      local did = addon.CharacterPanelShown(nil, panel)
      run()
      return did
    end

    local function hidePanel()
      panel.shown = false
      local did = addon.CharacterPanelHidden(nil, panel)
      run()
      return did
    end

    -- The panel's OnHide and then its OnShow as its parent hides it and shows it again, its own flag set all along.
    local function parentHidesAndShows()
      local hid = addon.CharacterPanelHidden(nil, panel)
      run()
      local showed = addon.CharacterPanelShown(nil, panel)
      run()
      return hid, showed
    end

    it("leaves the backpack as it is until the player picks otherwise", function()
      assert.are.equal("unchanged", showPanel())
      assert.are.same({}, later, "nothing sent as it shows")
      assert.is_false(shown, "not opened")
      shown = true
      assert.are.equal("unchanged", hidePanel())
      assert.are.same({}, later, "nothing sent as it hides")
      assert.is_true(shown, "not closed")
      assert.is_false(addon.backpackShouldOpen)
      assert.is_false(addon.backpackShouldClose)
    end)

    it("opens the backpack with the panel and closes it with it, set to Open and Close", function()
      choices.CharacterFrame = "openClose"
      assert.are.equal("opened", showPanel())
      assert.is_true(shown)
      assert.are.equal("closed", hidePanel())
      assert.is_false(shown)
    end)

    it("closes a backpack the player opened first, set to Open and Close, as every interaction does", function()
      choices.CharacterFrame = "openClose"
      shown = true
      showPanel()
      hidePanel()
      assert.is_false(shown)
    end)

    it("opens the backpack, and leaves it open after, set to Open Only", function()
      choices.CharacterFrame = "open"
      showPanel()
      assert.is_true(shown)
      assert.are.equal("unchanged", hidePanel())
      assert.is_true(shown, "still open")
      assert.is_false(addon.backpackShouldClose)
    end)

    it("reads the choice as the panel shows and again as it hides", function()
      choices.CharacterFrame = "openClose"
      showPanel()
      choices.CharacterFrame = "open"
      hidePanel()
      assert.is_true(shown, "changed to Open Only while it showed")
    end)

    it("sends no recalculation and leaves the interaction state as it is", function()
      choices.CharacterFrame = "openClose"
      showPanel()
      hidePanel()
      assert.are.same({}, rederives())
      assert.is_false(addon.atInteracting)
    end)

    it("opens the backpack recalculated for a vendor the player is at", function()
      choices.CharacterFrame, choices.Merchant = "openClose", "none"
      open("Merchant")
      sent = {}
      showPanel()
      assert.is_true(shown)
      assert.are.same({ RECALCULATION }, rederives())
      assert.is_true(addon.atInteracting, "still at the vendor")
    end)

    -- Found by the bug review: opening it again at a vendor sent the vendor's recalculation (OnUpdate), whose
    -- resetLayout dropped the backpack's kept item gaps and sorted it afresh.
    for _, choice in ipairs({ "openClose", "open" }) do
      it("asks nothing of a backpack already open at a vendor, so its layout stays, set to " .. choice, function()
        choices.CharacterFrame = choice
        open("Merchant")
        assert.is_true(shown)
        sent = {}
        assert.are.equal("already open", showPanel())
        assert.are.same({}, later)
        assert.are.same({}, rederives())
        assert.is_true(shown)
      end)
    end

    -- Found by the second review: no spec held a backpack sliding out (BetterBags Next's Hide, 0.24 s) as closed.
    it("opens a backpack that is sliding out", function()
      choices.CharacterFrame = "open"
      shown = true
      addon.Bags.Backpack.IsClosing = function() return true end
      assert.are.equal("opened", showPanel())
    end)

    it("opens the backpack an interaction's hide is closing in the same frame", function()
      choices.CharacterFrame = "openClose"
      open("Merchant")
      addon.CloseInteractionWindow(nil, nil, Enum.PlayerInteractionType.Merchant)
      panel.shown = true
      assert.are.equal("opened", addon.CharacterPanelShown(nil, panel))
      run()
      assert.is_true(shown)
    end)

    -- Its own show counts it as open whatever its choice, so a choice changed while it is open applies.
    it("counts the panel as open under Leave Alone, so Open and Close chosen while it is open keeps a vendor's close",
      function()
        showPanel()
        choices.CharacterFrame = "openClose"
        open("Merchant")
        close("Merchant")
        assert.is_true(shown, "the panel is open and now set to Open and Close")
      end)

    it("counts no interaction that opened behind the game menu, which BetterBags does not follow", function()
      choices.CharacterFrame = "openClose"
      _G.GameMenuFrame = { IsShown = function() return true end }
      addon.OpenInteractionWindow(nil, nil, Enum.PlayerInteractionType.Merchant)
      _G.GameMenuFrame = { IsShown = function() return false end }
      showPanel()
      assert.are.equal("closed", hidePanel())
      assert.is_false(shown)
    end)

    -- What a BetterBags Next panel does when only a parent hid it (panelProto:OnHidden, hiddenByParent).
    it("neither closes nor opens the backpack when only the panel's parent hides it and shows it again", function()
      choices.CharacterFrame = "openClose"
      showPanel()
      local hid, showed = parentHidesAndShows()
      assert.are.same({ "parent", "parent" }, { hid, showed })
      assert.is_true(shown, "not closed by the parent's hide")
      shown = false
      parentHidesAndShows()
      assert.is_false(shown, "a backpack the player closed is not opened again")
    end)

    it("closes the backpack at the panel's own close after its parent showed it again, and opens it at the next", function()
      choices.CharacterFrame = "openClose"
      showPanel()
      parentHidesAndShows()
      assert.are.equal("closed", hidePanel())
      assert.is_false(shown)
      assert.are.equal("opened", showPanel())
      assert.is_true(shown)
    end)

    -- Another addon's window stands in for the panel (GW2_UI's, integrations/gw2ui.lua, §6b): Blizzard's show and hide
    -- count no more, and that window's own open and close go through CharacterPanelOpened and CharacterPanelClosed.
    describe("replaced by another addon's window", function()
      before_each(function()
        choices.CharacterFrame = "openClose"
      end)

      it("ignores Blizzard's Character panel", function()
        addon.ReplaceCharacterPanel()
        assert.are.equal("replaced", showPanel())
        assert.are.same({}, later)
        assert.is_false(shown)
        shown = true
        assert.are.equal("replaced", hidePanel())
        assert.is_true(shown)
      end)

      it("opens and closes the backpack with that window, and holds it open at an interaction", function()
        addon.ReplaceCharacterPanel()
        assert.are.equal("opened", addon.CharacterPanelOpened(nil))
        run()
        assert.is_true(shown)
        open("Merchant")
        close("Merchant")
        assert.is_true(shown, "that window is still open")
        assert.are.equal("closed", addon.CharacterPanelClosed(nil))
        run()
        assert.is_false(shown)
      end)

      it("counts a Blizzard panel open before as closed", function()
        showPanel()
        addon.ReplaceCharacterPanel()
        open("Merchant")
        close("Merchant")
        assert.is_false(shown)
      end)
    end)

    describe("with an interaction window open", function()
      before_each(function()
        choices.CharacterFrame = "openClose"
      end)

      for _, choice in ipairs({ "openClose", "open" }) do
        it("leaves the backpack open as the panel closes at a vendor set to " .. choice, function()
          choices.Merchant = choice
          open("Merchant")
          showPanel()
          assert.are.equal("interaction", hidePanel())
          assert.is_true(shown, "the vendor's window is still open")
          close("Merchant")
          assert.are.equal(choice == "openClose", not shown, "the vendor's own choice as it closes")
        end)

        it("leaves the backpack open as a vendor set to Open and Close closes with the panel set to " .. choice,
          function()
            choices.CharacterFrame = choice
            showPanel()
            open("Merchant")
            close("Merchant")
            assert.is_true(shown, "the panel is still open")
            hidePanel()
            assert.are.equal(choice == "openClose", not shown, "the panel's own choice as it closes")
          end)
      end

      it("closes the backpack with the panel at a vendor set to Leave Alone", function()
        choices.Merchant = "none"
        open("Merchant")
        showPanel()
        assert.are.equal("closed", hidePanel())
        assert.is_false(shown)
      end)

      it("closes the backpack with a vendor while the panel is set to Leave Alone", function()
        choices.CharacterFrame = "none"
        showPanel()
        open("Merchant")
        close("Merchant")
        assert.is_false(shown)
      end)

      it("leaves the backpack open while the panel's parent hid it and a vendor closes", function()
        showPanel()
        open("Merchant")
        addon.CharacterPanelHidden(nil, panel)
        close("Merchant")
        assert.is_true(shown, "the panel is still open, under its hidden parent")
      end)

      -- Walking from a mailbox to a vendor, the vendor's show first: the mailbox's hide ends the mailbox, not the vendor.
      it("counts the next window as open when it showed before the last one hid", function()
        open("MailInfo")
        addon.OpenInteractionWindow(nil, nil, Enum.PlayerInteractionType.Merchant)
        addon.CloseInteractionWindow(nil, nil, Enum.PlayerInteractionType.MailInfo)
        run()
        showPanel()
        assert.are.equal("interaction", hidePanel())
        assert.is_true(shown, "at the vendor")
      end)

      it("closes the backpack with the panel once the vendor has closed", function()
        open("Merchant")
        close("Merchant")
        showPanel()
        assert.are.equal("closed", hidePanel())
        assert.is_false(shown)
      end)
    end)
  end)

  it("asks nothing about an interaction it does not follow", function()
    addon.OpenInteractionWindow(nil, nil, Enum.PlayerInteractionType.Gossip)
    addon.CloseInteractionWindow(nil, nil, Enum.PlayerInteractionType.Gossip)
    assert.are.same({}, later)
    assert.are.same({}, sent)
  end)

  -- A window's show and hide return what they did and the name whose choice they read, so a capture's call trace
  -- shows how each interaction type the client sent was followed (data-driven.md, #1375).
  describe("what a window's show and hide return", function()
    local function show(name)
      local did = { addon.OpenInteractionWindow(nil, nil, Enum.PlayerInteractionType[name]) }
      run()
      return did
    end

    local function hide(name)
      local did = { addon.CloseInteractionWindow(nil, nil, Enum.PlayerInteractionType[name]) }
      run()
      return did
    end

    it("returns opened and closed with the name of the choice read", function()
      assert.are.same({ "opened", "Banker" }, show("CharacterBanker"))
      assert.are.same({ "closed", "Banker" }, hide("CharacterBanker"))
      assert.are.same({ "opened", "Merchant" }, show("Merchant"))
      assert.are.same({ "closed", "Merchant" }, hide("Merchant"))
    end)

    it("returns unchanged for Leave Alone, and for a hide whose choice is not Open and Close", function()
      choices.Merchant = "none"
      assert.are.same({ "unchanged", "Merchant" }, show("Merchant"))
      assert.are.same({ "unchanged", "Merchant" }, hide("Merchant"))
      choices.Merchant = "open"
      assert.are.same({ "opened", "Merchant" }, show("Merchant"))
      assert.are.same({ "unchanged", "Merchant" }, hide("Merchant"))
      assert.is_true(shown)
    end)

    it("returns character panel for a hide that leaves the backpack open for the Character panel", function()
      choices.CharacterFrame = "openClose"
      addon.CharacterPanelOpened(nil)
      run()
      show("Merchant")
      assert.are.same({ "character panel", "Merchant" }, hide("Merchant"))
      assert.is_true(shown)
    end)

    it("returns game menu for a show while the game menu is open", function()
      _G.GameMenuFrame = { IsShown = function() return true end }
      assert.are.same({ "game menu", "Merchant" }, show("Merchant"))
      assert.is_false(shown)
    end)

    it("returns not followed for an interaction it does not follow", function()
      assert.are.same({ "not followed" }, show("Gossip"))
      assert.are.same({ "not followed" }, hide("Gossip"))
    end)
  end)
end)
