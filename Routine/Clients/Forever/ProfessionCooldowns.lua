local _, ns = ...
if ns.Inactive or not ns.MR.isForever then return end

local MR = ns.MR
local SALT_SHAKER = 15846
local SALT_SHAKER_SPELL = 19566
local SALT_SHAKER_SKILL = 250
local PHILOSOPHERS_STONE = 9149
local IRON_TO_GOLD = 11479
local MITHRIL_TO_TRUESILVER = 11480
local LESSER_TRANSMUTE = "lesser_transmute"
local COOLDOWN_CLOCK_WRAP = 4294967.296
local COOLDOWN_CAST_WINDOW = 5
local SkillLines = { Alchemy = 171, Leatherworking = 165, Tailoring = 197 }
local Definitions = {
    { id = 1225469, profession = "Forever_Professions", label = "Forever_Cooldown_Study" },
    { id = IRON_TO_GOLD, profession = "Alchemy", label = "Forever_Cooldown_IronToGold", group = LESSER_TRANSMUTE, output = 3577, reagents = { [3575] = 1 } },
    { id = MITHRIL_TO_TRUESILVER, profession = "Alchemy", label = "Forever_Cooldown_MithrilToTruesilver", group = LESSER_TRANSMUTE, output = 6037, reagents = { [3860] = 1 } },
    { id = 17187, profession = "Alchemy", label = "Forever_Cooldown_Arcanite", group = "transmute", output = 12360, reagents = { [12359] = 1, [12363] = 1 } },
    { id = 1317279, profession = "Alchemy", label = "Forever_Cooldown_Legionite", group = "transmute", output = 251290, reagents = { [251291] = 1, [248819] = 1 } },
    { id = 25146, profession = "Alchemy", label = "Forever_Cooldown_ElementalFire", group = "transmute", output = 7068, quantity = 3, reagents = { [7077] = 1 } },
    { id = 17559, profession = "Alchemy", label = "Forever_Cooldown_AirToFire", group = "transmute", output = 7078, reagents = { [7082] = 1 } },
    { id = 17560, profession = "Alchemy", label = "Forever_Cooldown_FireToEarth", group = "transmute", output = 7076, reagents = { [7078] = 1 } },
    { id = 17561, profession = "Alchemy", label = "Forever_Cooldown_EarthToWater", group = "transmute", output = 7080, reagents = { [7076] = 1 } },
    { id = 17562, profession = "Alchemy", label = "Forever_Cooldown_WaterToAir", group = "transmute", output = 7082, reagents = { [7080] = 1 } },
    { id = 17563, profession = "Alchemy", label = "Forever_Cooldown_UndeathToWater", group = "transmute", output = 7080, reagents = { [12808] = 1 } },
    { id = 17564, profession = "Alchemy", label = "Forever_Cooldown_WaterToUndeath", group = "transmute", output = 12808, reagents = { [7080] = 1 } },
    { id = 17565, profession = "Alchemy", label = "Forever_Cooldown_LifeToEarth", group = "transmute", output = 7076, reagents = { [12803] = 1 } },
    { id = 17566, profession = "Alchemy", label = "Forever_Cooldown_EarthToLife", group = "transmute", output = 12803, reagents = { [7076] = 1 } },
    { id = 18560, profession = "Tailoring", label = "Forever_Cooldown_Mooncloth", output = 14342, reagents = { [14256] = 2 }, hint = "Forever_Cooldown_Moonwell" },
    { id = SALT_SHAKER, profession = "Leatherworking", label = "Forever_Cooldown_SaltShaker", item = true, output = 15409, reagents = { [8150] = 1 } },
}
local ByID = {}
for index, definition in ipairs(Definitions) do
    definition.order = index
    definition.cooldownKey = definition.group or definition.id
    if definition.group == LESSER_TRANSMUTE then
        definition.sharedLabel = "Forever_Cooldown_SharedLesser"
    elseif definition.group then
        definition.sharedLabel = "Forever_Cooldown_Shared"
    end
    if definition.profession == "Alchemy" then
        definition.tool = PHILOSOPHERS_STONE
    elseif definition.item then
        definition.tool = definition.id
    end
    ByID[definition.id] = definition
end

local function Readable(value)
    return not issecretvalue or not issecretvalue(value)
end

local function OwnRecipes()
    local trade = C_TradeSkillUI
    if trade and not (trade.IsTradeSkillLinked and trade.IsTradeSkillLinked())
        and not (trade.IsTradeSkillGuild and trade.IsTradeSkillGuild()) then
        return trade
    end
end

local function GetBagCount(itemID)
    if not (C_Item and C_Item.GetItemCount) then return end
    local count = C_Item.GetItemCount(itemID)
    if Readable(count) and type(count) == "number" then
        return count
    end
end

local function IsKnown(definition, trade, ranks, professionsReady)
    local id = definition.id
    local skill = SkillLines[definition.profession]
    local rank = ranks[skill]
    if definition.item then
        if rank then return rank >= SALT_SHAKER_SKILL end
        if professionsReady then return false end
        if (GetBagCount(id) or 0) > 0 then return true end
        return nil
    end
    local check = C_SpellBook and (C_SpellBook.IsSpellKnownOrInSpellBook or C_SpellBook.IsSpellKnown)
        or IsPlayerSpell or IsSpellKnown
    local known = check and check(id)
    if Readable(known) and known then return true end
    local info = trade and trade.GetRecipeInfo and trade.GetRecipeInfo(id)
    if info and Readable(info.learned) and info.learned then return true end
    if skill and not rank and professionsReady then return false end
    return nil
end

local function ReadRecipe(trade, id)
    local schematic = trade and trade.GetRecipeSchematic and trade.GetRecipeSchematic(id, false)
    if not schematic or not schematic.outputItemID or not schematic.reagentSlotSchematics then return end
    local materials = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        if slot.required and slot.quantityRequired > 0 then
            if not slot.reagents or #slot.reagents ~= 1 then return end
            local itemID = slot.reagents[1].itemID
            if not itemID then return end
            materials[itemID] = (materials[itemID] or 0) + slot.quantityRequired
        end
    end
    if next(materials) then
        return {
            output = schematic.outputItemID,
            quantity = math.max(1, schematic.quantityMin or 1),
            reagents = materials,
        }
    end
end

local function Remaining(startTime, duration, enabled)
    if not (Readable(startTime) and Readable(duration) and Readable(enabled))
        or type(startTime) ~= "number" or type(duration) ~= "number"
        or enabled == false or enabled == 0 then return end
    if startTime == 0 or duration == 0 then return 0 end
    if duration <= 2 then return end
    local elapsed = GetTime() - startTime
    if elapsed < -1 then
        elapsed = elapsed + COOLDOWN_CLOCK_WRAP
    elseif elapsed >= COOLDOWN_CLOCK_WRAP - 1 then
        elapsed = elapsed - COOLDOWN_CLOCK_WRAP
    end
    if elapsed < -1 or elapsed >= COOLDOWN_CLOCK_WRAP then return end
    return math.max(0, duration - math.max(0, elapsed)), duration
end

local function ReadCooldown(definition, trade)
    local id = definition.id
    if definition.item then
        if (GetBagCount(id) or 0) == 0 then return end
        local remaining, duration
        if C_Item and C_Item.GetItemCooldown then
            remaining, duration = Remaining(C_Item.GetItemCooldown(id))
        end
        if remaining == nil and C_Container and C_Container.GetItemCooldown then
            remaining, duration = Remaining(C_Container.GetItemCooldown(id))
        end
        return remaining, duration
    end
    local recipeSeconds = trade and trade.GetRecipeCooldown and trade.GetRecipeCooldown(id)
    if not (Readable(recipeSeconds) and type(recipeSeconds) == "number" and recipeSeconds > 0) then
        recipeSeconds = nil
    end
    if C_Secrets and C_Secrets.ShouldSpellCooldownBeSecret and C_Secrets.ShouldSpellCooldownBeSecret(id) then return recipeSeconds end
    local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
    if Readable(info) and info then
        local remaining, duration = Remaining(info.startTime, info.duration, info.isEnabled)
        if remaining and remaining > 0 and (not recipeSeconds or math.abs(remaining - recipeSeconds) <= 2) then
            return recipeSeconds or remaining, duration
        end
        if not recipeSeconds and remaining == 0 and Readable(info.isOnGCD) and not info.isOnGCD then
            return 0
        end
    end
    return recipeSeconds
end

local function RecipeEquals(left, right)
    if not left or left.output ~= right.output or left.quantity ~= right.quantity then return false end
    for id, count in pairs(left.reagents) do
        if right.reagents[id] ~= count then return false end
    end
    for id in pairs(right.reagents) do
        if not left.reagents[id] then return false end
    end
    return true
end

local function GetRecord(char)
    local record = char and char.foreverProfessionCooldowns
    if type(record) == "table" and type(record.entries) == "table" and type(record.timers) == "table" then
        return record
    end
end

local function GetTimer(record, key)
    local timers = record.timers
    if timers[key] or key ~= LESSER_TRANSMUTE then return timers[key] end
    local iron = timers[IRON_TO_GOLD]
    local mithril = timers[MITHRIL_TO_TRUESILVER]
    if iron and mithril then
        if iron.readyAt ~= mithril.readyAt then
            return iron.readyAt > mithril.readyAt and iron or mithril
        end
        return (iron.checkedAt or 0) > (mithril.checkedAt or 0) and iron or mithril
    end
    return iron or mithril
end

local function RefreshPlayer(self, refreshRecipes, skillChange, observedRecipes, recentCasts)
    local char = self.db and self.db.char
    if not char or (InCombatLockdown and InCombatLockdown()) then return end
    local record = GetRecord(char)
    if not record then
        record = { entries = {}, timers = {}, goals = {} }
        char.foreverProfessionCooldowns = record
        refreshRecipes = true
    end
    if refreshRecipes then
        ns.Forever.RefreshProfessions()
    end
    local trade = OwnRecipes()
    local now = GetServerTime()
    local ranks = {}
    for _, profession in ipairs(ns.Forever.professions) do
        ranks[profession.skillLine] = profession.rank
    end
    local professionsReady = next(ranks) ~= nil or (skillChange and GetProfessions and GetProfessionInfo)
    local observations = {}
    for _, definition in ipairs(Definitions) do
        local id = definition.id
        local saved = record.entries[id]
        local known = observedRecipes[id] or IsKnown(definition, trade, ranks, professionsReady)
        if known or (saved and known == nil) then
            if not saved then
                saved = {}
                record.entries[id] = saved
            end
            if known and definition.output and not definition.item and (refreshRecipes or not saved.recipe) then
                local recipe = ReadRecipe(trade, id)
                if recipe and not RecipeEquals(saved.recipe, recipe) then
                    saved.recipe = recipe
                end
            end
            local remaining, duration = ReadCooldown(definition, trade)
            if remaining and (known or remaining > 0) then
                local key = definition.cooldownKey
                local observation = observations[key] or { remaining = 0, count = 0 }
                observation.remaining = math.max(observation.remaining, remaining)
                if duration and remaining > (observation.durationRemaining or 0) then
                    observation.duration, observation.durationRemaining = duration, remaining
                end
                observation.count = observation.count + 1
                observations[key] = observation
            end
        elseif saved then
            record.entries[id] = nil
        end
    end

    local groupSize = {}
    for id in pairs(record.entries) do
        local definition = ByID[id]
        if definition then
            local key = definition.cooldownKey
            groupSize[key] = (groupSize[key] or 0) + 1
        end
    end
    if groupSize[LESSER_TRANSMUTE] and not record.timers[LESSER_TRANSMUTE] then
        record.timers[LESSER_TRANSMUTE] = GetTimer(record, LESSER_TRANSMUTE)
    end
    for key, observation in pairs(observations) do
        local old = record.timers[key]
        if observation.remaining > 0 or not old or old.readyAt <= now or observation.count == groupSize[key] then
            local readyAt = observation.remaining > 0 and math.ceil(now + observation.remaining) or 0
            local duration = observation.durationRemaining and observation.remaining - observation.durationRemaining <= 2
                and observation.duration or nil
            local castAt = recentCasts[key]
            if castAt and readyAt > now and (not old or readyAt > old.readyAt + 1) then
                if now - castAt <= COOLDOWN_CAST_WINDOW then duration = duration or (readyAt - castAt) end
                recentCasts[key] = nil
            end
            if not old or math.abs(old.readyAt - readyAt) > 1 or (old.readyAt == 0) ~= (readyAt == 0) then
                record.timers[key] = { readyAt = readyAt, checkedAt = now, duration = duration }
            else
                old.checkedAt = now
                old.duration = duration or old.duration
            end
        end
    end
    for key in pairs(record.timers) do
        if not groupSize[key] then
            record.timers[key] = nil
        end
    end
    for key, castAt in pairs(recentCasts) do
        if now - castAt > COOLDOWN_CAST_WINDOW then recentCasts[key] = nil end
    end
    wipe(observedRecipes)
end

local function DefinitionName(definition, labels)
    if definition.item then
        return C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(definition.id) or labels[definition.label]
    end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(definition.id) or labels[definition.label]
    if definition.profession == "Alchemy" and name then
        local action, separator, recipe = name:match("^(%S.-)(%s*:%s*)(%S.*)$")
        if not action then action, separator, recipe = name:match("^(%S.-)(%s*：%s*)(%S.*)$") end
        if action then return recipe .. separator .. action end
    end
    return name
end

local function CharacterRecord(self, key, demoRecords)
    if demoRecords then return demoRecords[key] end
    return GetRecord(self:GetCharacter(key))
end

function MR:CreateForeverProfessionDemoRecords(firstKey, secondKey, thirdKey, now)
    local records = {}
    local function Add(key, id, seconds, duration)
        local record = records[key]
        if not record then
            record = { entries = {}, timers = {} }
            records[key] = record
        end
        record.entries[id] = {}
        if seconds then
            record.timers[ByID[id].cooldownKey] = { readyAt = now + seconds, checkedAt = now, duration = duration }
        end
    end
    Add(firstKey, IRON_TO_GOLD, 30, 60)
    Add(firstKey, MITHRIL_TO_TRUESILVER, 30, 60)
    Add(firstKey, 17187, 10800, 21600)
    Add(firstKey, 1317279, nil)
    Add(secondKey, 18560, 0)
    Add(secondKey, 1225469, nil)
    Add(thirdKey, SALT_SHAKER, 86400, 172800)
    return records
end

function MR:GetForeverProfessionRows(characters, selectedKey, demoRecords, groupByCharacter)
    local groups = {}
    local now = GetServerTime()
    for _, character in ipairs(characters) do
        if not selectedKey or selectedKey == character.key then
            local record = CharacterRecord(self, character.key, demoRecords)
            for id, entry in pairs(record and record.entries or {}) do
                local definition = ByID[id]
                if definition then
                    local key = groupByCharacter and character.key or definition.profession
                    local group = groups[key] or {}
                    local timer = GetTimer(record, definition.cooldownKey)
                    group[#group + 1] = {
                        character = character,
                        definition = definition,
                        recipe = entry.recipe or definition,
                        readyAt = timer and timer.readyAt,
                        remaining = timer and math.max(0, timer.readyAt - now),
                        duration = timer and timer.duration,
                        checkedAt = timer and timer.checkedAt,
                    }
                    groups[key] = group
                end
            end
        end
    end
    for _, group in pairs(groups) do
        table.sort(group, function(left, right)
            local leftTime, rightTime = left.remaining or math.huge, right.remaining or math.huge
            if leftTime ~= rightTime then return leftTime < rightTime end
            if left.character.name ~= right.character.name then return left.character.name < right.character.name end
            if left.character.key ~= right.character.key then return left.character.key < right.character.key end
            return left.definition.order < right.definition.order
        end)
    end
    return groups
end

ns.Tracking.installers["ForeverProfessionCooldowns"] = function()
    local labels = LibStub("AceLocale-3.0"):GetLocale("MidnightRoutine")
    ns.Forever.ProfessionCooldownName = function(definition) return DefinitionName(definition, labels) end
    ns.Forever.ProfessionBagCount = GetBagCount
    local needsRecipes, skillChanged
    local observedRecipes = {}
    local recentCasts = {}
    local refresh = MR:CreateDebouncer(function()
        local recipes, skills = needsRecipes, skillChanged
        needsRecipes, skillChanged = false, false
        RefreshPlayer(MR, recipes, skills, observedRecipes, recentCasts)
        if MR.InvalidateForeverProfessionPane then MR:InvalidateForeverProfessionPane() end
    end, 0.4)
    function MR:RequestForeverProfessionRefresh()
        needsRecipes = true
        refresh()
    end
    local frame = CreateFrame("Frame")
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "SKILL_LINES_CHANGED",
        "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_SKILL_LINE", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED",
    }) do
        if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(event) then
            frame:RegisterEvent(event)
        end
    end
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    frame:SetScript("OnEvent", function(_, event, ...)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            local spellID = select(3, ...)
            if not Readable(spellID) then return end
            local id = spellID == SALT_SHAKER_SPELL and SALT_SHAKER or spellID
            local definition = ByID[id]
            if definition then
                observedRecipes[id] = true
                recentCasts[definition.cooldownKey] = GetServerTime()
                refresh()
                C_Timer.After(1.5, refresh)
            end
            return
        end
        if event == "NEW_RECIPE_LEARNED" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
            local id = ...
            if Readable(id) and ByID[id] then observedRecipes[id] = true end
        end
        needsRecipes = needsRecipes or event ~= "BAG_UPDATE_DELAYED"
        skillChanged = skillChanged or event == "SKILL_LINES_CHANGED"
        refresh()
    end)
    MR:RequestForeverProfessionRefresh()
end
