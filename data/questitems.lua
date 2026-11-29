local addonName = ... ---@type string

---@class BetterBags: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Database: AceModule
local database = addon:GetModule('Database')

---@class Events: AceModule
local events = addon:GetModule('Events')

-- QuestItems reads the item objectives of the quests in the quest log (.claude/rules/quest-items.md). No API names the
-- item an objective asks for, so its name is read from the objective's text: the text without the objective's count
-- (numFulfilled/numRequired) and the colon beside it. With Quest Items in Quest Section on, an item of that name is
-- filed in the Quest section and outlined (Items:BlizzardCategory, Items:QuestOutlineOf). A collapsed header's quests
-- are not among the quest log's shown entries, so every quest read is kept by its ID and asked about again by ID
-- (C_QuestLog.IsOnQuest, C_QuestLog.GetQuestObjectives) until it leaves the log.
---@class QuestItems: AceModule
---@field quests table<number, string[]> Each quest in the log read so far, by ID: the names its item objectives ask for.
---@field needed table<string, boolean> Every name an item objective of a quest in the log asks for.
---@field generation number Starts again (+1) each time needed changes: part of every item's category stamp.
---@field className? string Blizzard's name for the Quest item class, read once.
local questItems = addon:NewModule('QuestItems')

-- U+FF1A, the colon Chinese and Japanese objective text puts before the count.
local FULLWIDTH_COLON = "\239\188\154"

function questItems:OnInitialize()
  self.quests = {}
  self.needed = {}
  self.generation = 0
end

-- QUEST_LOG_UPDATE comes in bursts (each objective's progress, every zone change): it is read once per burst.
-- QUEST_ACCEPTED names a quest that may be accepted under a collapsed header, which the log's shown entries leave out.
function questItems:OnEnable()
  events:BucketEvent('QUEST_LOG_UPDATE', function(ctx) self:Update(ctx) end)
  events:RegisterEvent('QUEST_ACCEPTED', function(_, _, ...) self:Accepted(...) end)
  self:Read()
end

---@return boolean
function questItems:Enabled()
  return database:GetQuestItemsInQuestSection() == true
end

-- Needs says whether a quest in the log asks for an item of this name, while the setting is on.
---@param name? string
---@return boolean
function questItems:Needs(name)
  return name ~= nil and self:Enabled() and self.needed[name] == true
end

-- Stamp is what an item's category reads of the quest log (Items:categoryStamp): "off" while the setting is off, else
-- the generation of the names asked for.
---@return string
function questItems:Stamp()
  if not self:Enabled() then
    return "off"
  end
  return tostring(self.generation)
end

-- ClassName is Blizzard's name for the Quest item class: the type Blizzard's Quest items have, and the section they
-- are filed in by type.
---@return string
function questItems:ClassName()
  if self.className == nil then
    local getItemClassInfo = C_Item and C_Item.GetItemClassInfo or _G.GetItemClassInfo
    self.className = getItemClassInfo(Enum.ItemClass.Questitem)
  end
  return self.className
end

---@param text string
---@return string
local function trim(text)
  local before
  repeat
    before = text
    text = text:gsub("^[%s:]+", ""):gsub("[%s:]+$", "")
    if text:sub(1, #FULLWIDTH_COLON) == FULLWIDTH_COLON then
      text = text:sub(#FULLWIDTH_COLON + 1)
    end
    if #text >= #FULLWIDTH_COLON and text:sub(-#FULLWIDTH_COLON) == FULLWIDTH_COLON then
      text = text:sub(1, -#FULLWIDTH_COLON - 1)
    end
  until text == before
  return text
end

-- ObjectiveItemName returns the name of the item an objective asks for: an "item" objective's text without its count,
-- which retail writes first ("3/10 Wolf Pelt") and the Classic clients last ("Wolf Pelt: 3/10"), and without the colon
-- and spaces beside it. Nil for another type of objective, or for text the client has not loaded.
---@param objective QuestObjectiveInfo
---@return string?
function questItems:ObjectiveItemName(objective)
  if objective.type ~= "item" or type(objective.text) ~= "string" then
    return nil
  end
  local text = objective.text
  local count = tostring(objective.numFulfilled) .. "/" .. tostring(objective.numRequired)
  if text:sub(1, #count) == count then
    text = text:sub(#count + 1)
  elseif #text >= #count and text:sub(-#count) == count then
    text = text:sub(1, -#count - 1)
  end
  text = trim(text)
  if text == "" then
    return nil
  end
  return text
end

-- namesOf returns the names a quest's item objectives ask for, or nil when the client's answer is not whole: no
-- objectives at all (between leaving and entering the world it answers none for every quest, Questie's
-- QuestLogCache.lua), or an item objective whose text has not loaded.
---@param questID number
---@return string[]?
function questItems:namesOf(questID)
  local objectives = C_QuestLog.GetQuestObjectives(questID)
  if objectives == nil or #objectives == 0 then
    return nil
  end
  local names = {}
  for _, objective in ipairs(objectives) do
    if objective.type == "item" then
      local name = self:ObjectiveItemName(objective)
      if name == nil then
        return nil
      end
      table.insert(names, name)
    end
  end
  return names
end

-- shownEntries lists the quest log's shown entries, in order: { index, title, isHeader, questID? }. Retail and WoW:
-- Forever list them through C_QuestLog.GetInfo, the Classic clients through GetQuestLogTitle.
---@return table[]
local function shownEntries()
  local entries = {}
  if C_QuestLog.GetInfo ~= nil then
    for index = 1, (C_QuestLog.GetNumQuestLogEntries()) do
      local info = C_QuestLog.GetInfo(index)
      if info ~= nil then
        table.insert(entries, { index = index, title = info.title, isHeader = info.isHeader,
          questID = not info.isHeader and info.questID or nil })
      end
    end
    return entries
  end
  for index = 1, (GetNumQuestLogEntries()) do
    local title, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(index)
    if title ~= nil then
      table.insert(entries, { index = index, title = title, isHeader = isHeader == true,
        questID = not isHeader and questID or nil })
    end
  end
  return entries
end

-- Accepted records a quest the client accepted, by its ID, so the next read asks about it under a collapsed header too.
-- QUEST_ACCEPTED's payload is (questId) on retail since patch 9.0.1, (questLogIndex, questId) on the Classic clients.
---@param ... number
function questItems:Accepted(...)
  local questID = select(select('#', ...), ...)
  if type(questID) == "number" and self.quests[questID] == nil then
    self.quests[questID] = {}
  end
end

-- Read reads every quest in the log, the shown ones and every one read before that is still in it, and returns
-- whether the names asked for changed; a change starts a new generation. A quest whose answer is not whole keeps the
-- names read before.
---@return boolean
function questItems:Read()
  local ids = {}
  for _, entry in ipairs(shownEntries()) do
    if entry.questID ~= nil then
      ids[entry.questID] = true
    end
  end
  for questID in pairs(self.quests) do
    ids[questID] = true
  end
  local quests, needed = {}, {}
  for questID in pairs(ids) do
    if C_QuestLog.IsOnQuest(questID) then
      local names = self:namesOf(questID) or self.quests[questID] or {}
      quests[questID] = names
      for _, name in ipairs(names) do
        needed[name] = true
      end
    end
  end
  self.quests = quests
  local changed = false
  for name in pairs(needed) do
    if not self.needed[name] then
      changed = true
    end
  end
  for name in pairs(self.needed) do
    if not needed[name] then
      changed = true
    end
  end
  self.needed = needed
  if changed then
    self.generation = self.generation + 1
  end
  return changed
end

-- Update reads the quest log after it changed and, when the names asked for changed, recalculates the backpack, and
-- the bank and the guild bank while open (refresh-scheduler.md §10); opening either reads it. It returns what it did,
-- for the profiler's call trace: "off" (the setting is off: nothing is read), "unchanged" or "changed".
---@param ctx Context
---@return string
function questItems:Update(ctx)
  if not self:Enabled() then
    return "off"
  end
  if not self:Read() then
    return "unchanged"
  end
  events:SendMessage(ctx, 'bags/Rederive', {
    backpack = true,
    bank = addon.atBank == true,
    guild = addon.atGuildBank == true,
    resetLayout = true,
  })
  return "changed"
end

-- Dump is what the quest log answered, for /bbdb's dump (debugDumpExtras.questItems, data-driven.md): the setting,
-- the generation, the Quest class's name, which API listed the log, its shown entries, every quest read with its
-- objectives as the client returned them and the names read from them, and every name asked for.
---@return table
function questItems:Dump()
  local entries = shownEntries()
  local ids = {}
  for _, entry in ipairs(entries) do
    if entry.questID ~= nil then
      ids[entry.questID] = true
    end
  end
  for questID in pairs(self.quests) do
    ids[questID] = true
  end
  local quests = {}
  for questID in pairs(ids) do
    quests[questID] = {
      onQuest = C_QuestLog.IsOnQuest(questID),
      objectives = C_QuestLog.GetQuestObjectives(questID),
      names = self.quests[questID],
    }
  end
  local needed = {}
  for name in pairs(self.needed) do
    table.insert(needed, name)
  end
  table.sort(needed)
  return {
    enabled = self:Enabled(),
    generation = self.generation,
    className = self:ClassName(),
    log = C_QuestLog.GetInfo ~= nil and "C_QuestLog.GetInfo" or "GetQuestLogTitle",
    entries = entries,
    quests = quests,
    needed = needed,
  }
end
