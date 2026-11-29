-- questitems_spec.lua -- The quest log's item objectives (data/questitems.lua, .claude/rules/quest-items.md): the names
-- of the items the quests in the log ask for, read from each objective's text, which the data phase files in the Quest
-- section and outlines (Items:BlizzardCategory, Items:QuestOutlineOf).

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")

local createdStubs = {}
local function stubModule(name)
  local mod, created = StubBetterBagsModule(name)
  if created then
    table.insert(createdStubs, name)
  end
  return mod
end

local context = LoadFreshBetterBagsModule("Context", "core/context.lua")
local events = LoadFreshBetterBagsModule("Events", "core/events.lua")
local database = stubModule("Database")

-- Loaded fresh: the module captures Database and Events when it loads.
local questItems = LoadFreshBetterBagsModule("QuestItems", "data/questitems.lua")

-- objective builds a QuestObjectiveInfo (QuestLogDocumentation.lua).
local function objective(text, kind, numFulfilled, numRequired, finished)
  return { text = text, type = kind or "item", numFulfilled = numFulfilled or 0, numRequired = numRequired or 1,
    finished = finished == true }
end

describe("QuestItems", function()
  local saved, sent, enabled, registered, buckets

  local function override(tbl, key, value)
    table.insert(saved, { tbl, key, rawget(tbl, key) })
    tbl[key] = value
  end

  local function needed()
    local names = {}
    for name in pairs(questItems.needed) do
      table.insert(names, name)
    end
    table.sort(names)
    return names
  end

  before_each(function()
    saved, sent, registered, buckets = {}, {}, {}, {}
    enabled = true
    _G._questLog = {}
    override(database, "GetQuestItemsInQuestSection", function() return enabled end)
    override(events, "SendMessage", function(_, ctx, message, ...)
      table.insert(sent, { ctx = ctx, message = message, args = { ... } })
    end)
    override(events, "RegisterEvent", function(_, event, fn) registered[event] = fn end)
    override(events, "BucketEvent", function(_, event, fn) buckets[event] = fn end)
    override(addon, "atBank", false)
    override(addon, "atGuildBank", false)
    questItems:OnInitialize()
  end)

  after_each(function()
    for i = #saved, 1, -1 do
      saved[i][1][saved[i][2]] = saved[i][3]
    end
    _G._questLog = {}
  end)

  describe("the item an objective asks for", function()
    -- Retail writes the count first ("3/10 Wolf Pelt"), the Classic clients last ("Wolf Pelt: 3/10"); French puts a
    -- space before the colon, Chinese and Japanese use the full-width one (U+FF1A). The count is the objective's own
    -- numFulfilled/numRequired, so a name with numbers in it is left whole.
    it("is the objective's text without its count and the colon beside it", function()
      local cases = {
        { objective("3/10 Wolf Pelt", "item", 3, 10), "Wolf Pelt" },
        { objective("Wolf Pelt: 3/10", "item", 3, 10), "Wolf Pelt" },
        { objective("Peau de loup : 3/10", "item", 3, 10), "Peau de loup" },
        { objective("狼皮：3/10", "item", 3, 10), "狼皮" },
        { objective("10/10 Wolf Pelt", "item", 10, 10, true), "Wolf Pelt" },
        { objective("0/1 Box of 12 Nails", "item", 0, 1), "Box of 12 Nails" },
        { objective("Box of 12 Nails", "item", 0, 1), "Box of 12 Nails" },
      }
      for _, case in ipairs(cases) do
        assert.are.equal(case[2], questItems:ObjectiveItemName(case[1]), case[1].text)
      end
    end)

    it("is nothing for an objective of another type, or one whose text the client has not loaded", function()
      assert.is_nil(questItems:ObjectiveItemName(objective("3/10 Wolves slain", "monster", 3, 10)))
      assert.is_nil(questItems:ObjectiveItemName(objective("Wolf Pelt: 3/10", "object", 3, 10)))
      assert.is_nil(questItems:ObjectiveItemName(objective("", "item", 0, 10)))
      assert.is_nil(questItems:ObjectiveItemName(objective("0/10 ", "item", 0, 10)))
    end)
  end)

  describe("reading the quest log", function()
    it("records every item an objective of a quest in the log asks for, the finished ones too", function()
      _G._questLog = {
        { title = "Elwynn Forest", isHeader = true },
        { questID = 1, title = "Pelts", objectives = {
          objective("3/10 Wolf Pelt", "item", 3, 10),
          objective("2/5 Wolves slain", "monster", 2, 5),
        } },
        { questID = 2, title = "Candles", objectives = { objective("5/5 Kobold Candle", "item", 5, 5, true) } },
      }
      assert.is_true(questItems:Read())
      assert.are.same({ "Kobold Candle", "Wolf Pelt" }, needed())
      assert.is_true(questItems.needed["Wolf Pelt"])
    end)

    it("reads the Classic clients' quest log through GetQuestLogTitle", function()
      override(_G.C_QuestLog, "GetInfo", nil)
      _G._questLog = {
        { title = "Durotar", isHeader = true },
        { questID = 7, title = "Hides", objectives = { objective("Scorpid Stinger: 1/4", "item", 1, 4) } },
      }
      assert.is_true(questItems:Read())
      assert.are.same({ "Scorpid Stinger" }, needed())
    end)

    it("says whether the items asked for changed, and starts a new generation only when they did", function()
      _G._questLog = { { questID = 1, objectives = { objective("0/2 Linen Cloth", "item", 0, 2) } } }
      assert.is_true(questItems:Read())
      local generation = questItems.generation
      _G._questLog[1].objectives[1] = objective("1/2 Linen Cloth", "item", 1, 2)
      assert.is_false(questItems:Read(), "the count changed, not the item")
      assert.are.equal(generation, questItems.generation)
      _G._questLog = {}
      assert.is_true(questItems:Read(), "the quest left the log")
      assert.are.equal(generation + 1, questItems.generation)
      assert.are.same({}, needed())
    end)

    -- A collapsed header's quests are not among the shown entries (Blizzard's quest search expands every collapsed
    -- header to read them, QuestMapFrame.lua): a quest read before keeps its items while it is in the log.
    it("keeps the items of a quest under a header collapsed since it was read, until the quest leaves the log", function()
      _G._questLog = {
        { title = "Westfall", isHeader = true },
        { questID = 3, objectives = { objective("0/8 Okra", "item", 0, 8) } },
      }
      questItems:Read()
      _G._questLog[1].isCollapsed = true
      assert.is_false(questItems:Read())
      assert.are.same({ "Okra" }, needed())
      table.remove(_G._questLog, 2)
      assert.is_true(questItems:Read())
      assert.are.same({}, needed())
    end)

    -- QUEST_ACCEPTED: (questId) on retail since patch 9.0.1, (questLogIndex, questId) on the Classic clients.
    it("reads a quest accepted under a collapsed header", function()
      _G._questLog = {
        { title = "Westfall", isHeader = true, isCollapsed = true },
        { questID = 4, objectives = { objective("Murloc Eye: 0/6", "item", 0, 6) } },
        { questID = 5, objectives = { objective("0/3 Goretusk Snout", "item", 0, 3) } },
      }
      questItems:Read()
      assert.are.same({}, needed())
      questItems:Accepted(4)
      questItems:Accepted(2, 5)
      assert.is_true(questItems:Read())
      assert.are.same({ "Goretusk Snout", "Murloc Eye" }, needed())
    end)

    -- Questie (Modules/Quest/QuestLogCache.lua): between leaving and entering the world the client answers no
    -- objectives for every logged quest, and an objective whose data has not loaded has no text.
    it("keeps a quest's items while the client answers its objectives with nothing or with text not loaded", function()
      _G._questLog = { { questID = 6, objectives = { objective("0/4 Gold Dust", "item", 0, 4) } } }
      questItems:Read()
      _G._questLog[1].objectives = {}
      assert.is_false(questItems:Read())
      assert.are.same({ "Gold Dust" }, needed())
      _G._questLog[1].objectives = { objective("", "item", 0, 4) }
      assert.is_false(questItems:Read())
      assert.are.same({ "Gold Dust" }, needed())
      _G._questLog[1].objectives = { objective("1/4 Gold Dust", "item", 1, 4), objective("0/1 Large Candle", "item", 0, 1) }
      assert.is_true(questItems:Read())
      assert.are.same({ "Gold Dust", "Large Candle" }, needed())
    end)
  end)

  describe("what the bags read", function()
    before_each(function()
      _G._questLog = { { questID = 1, objectives = { objective("0/10 Wolf Pelt", "item", 0, 10) } } }
      questItems:Read()
    end)

    it("needs an item by its name only while the setting is on", function()
      assert.is_true(questItems:Enabled())
      assert.is_true(questItems:Needs("Wolf Pelt"))
      assert.is_false(questItems:Needs("Linen Cloth"))
      assert.is_false(questItems:Needs(nil))
      enabled = false
      assert.is_false(questItems:Enabled())
      assert.is_false(questItems:Needs("Wolf Pelt"))
    end)

    -- Items:categoryStamp includes it: a kept item's category is worked out again when it changes.
    it("stamps the categories with the generation, or off", function()
      local on = questItems:Stamp()
      assert.are.equal(tostring(questItems.generation), on)
      enabled = false
      assert.are.equal("off", questItems:Stamp())
    end)

    it("names the Quest section by Blizzard's name for the Quest item class", function()
      assert.are.equal("Quest", questItems:ClassName())
    end)
  end)

  describe("a change to the quest log", function()
    it("listens to the quest log's updates, bucketed, and to quests accepted", function()
      questItems:OnEnable()
      assert.is_function(buckets["QUEST_LOG_UPDATE"])
      assert.is_function(registered["QUEST_ACCEPTED"])
      _G._questLog = { { title = "Westfall", isHeader = true, isCollapsed = true },
        { questID = 9, objectives = { objective("0/2 Okra", "item", 0, 2) } } }
      registered["QUEST_ACCEPTED"](context:New("spec"), "QUEST_ACCEPTED", 9)
      buckets["QUEST_LOG_UPDATE"](context:New("spec"), {})
      assert.is_true(questItems:Needs("Okra"))
    end)

    it("recalculates the backpack's categories when the items asked for changed, and nothing else", function()
      _G._questLog = { { questID = 1, objectives = { objective("0/10 Wolf Pelt", "item", 0, 10) } } }
      local ctx = context:New("spec")
      assert.are.equal("changed", questItems:Update(ctx))
      assert.are.equal(1, #sent)
      assert.are.equal("bags/Rederive", sent[1].message)
      assert.are.equal(ctx, sent[1].ctx)
      assert.are.same({ backpack = true, bank = false, guild = false, resetLayout = true }, sent[1].args[1])
      assert.are.equal("unchanged", questItems:Update(ctx))
      assert.are.equal(1, #sent)
    end)

    it("recalculates the bank and the guild bank too while they are open", function()
      addon.atBank, addon.atGuildBank = true, true
      _G._questLog = { { questID = 1, objectives = { objective("0/10 Wolf Pelt", "item", 0, 10) } } }
      questItems:Update(context:New("spec"))
      assert.are.same({ backpack = true, bank = true, guild = true, resetLayout = true }, sent[1].args[1])
    end)

    it("reads nothing while the setting is off", function()
      enabled = false
      override(_G.C_QuestLog, "GetQuestObjectives", function() error("read with the setting off") end)
      assert.are.equal("off", questItems:Update(context:New("spec")))
      assert.are.same({}, sent)
    end)
  end)

  -- The /bbdb dump (debugDumpExtras.questItems, data-driven.md): every objective as the client answered it, so a dump
  -- from a client shows how its objective text reads.
  it("dumps every quest's objectives as the client answered them, and the items they ask for", function()
    _G._questLog = {
      { title = "Elwynn Forest", isHeader = true },
      { questID = 1, title = "Pelts", objectives = { objective("3/10 Wolf Pelt", "item", 3, 10) } },
    }
    questItems:Read()
    local dump = questItems:Dump()
    assert.is_true(dump.enabled)
    assert.are.equal(questItems.generation, dump.generation)
    assert.are.equal("Quest", dump.className)
    assert.are.equal("C_QuestLog.GetInfo", dump.log)
    assert.are.same({ { index = 1, title = "Elwynn Forest", isHeader = true },
      { index = 2, title = "Pelts", isHeader = false, questID = 1 } }, dump.entries)
    assert.are.same({ onQuest = true, names = { "Wolf Pelt" },
      objectives = { objective("3/10 Wolf Pelt", "item", 3, 10) } }, dump.quests[1])
    assert.are.same({ "Wolf Pelt" }, dump.needed)
  end)
end)

teardown(function()
  ResetModuleStub("QuestItems", "data/questitems.lua")
  for i = #createdStubs, 1, -1 do
    ResetModuleStub(createdStubs[i])
  end
end)
