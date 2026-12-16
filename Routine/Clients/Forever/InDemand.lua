local _, ns = ...
if ns.Inactive or not ns.MR.isForever then return end

local dungeonsByQuest = {
    [96076] = {
        { itemID = 272020, label = "DireMaulEast" },
        { itemID = 272022, label = "DireMaulNorth" },
        { itemID = 272021, label = "DireMaulWest" },
    },
    [96075] = {
        { itemID = 272017, label = "UpperBlackrockSpire" },
        { itemID = 272018, label = "LowerBlackrockSpire" },
        { itemID = 272019, label = "BlackrockDepths" },
    },
    [96087] = {
        { itemID = 272023, label = "Scholomance" },
        { itemID = 272024, label = "StratholmeUndead" },
        { itemID = 272025, label = "StratholmeScarlet" },
    },
    [96088] = {
        { itemID = 272026, label = "SunkenTemple" },
        { itemID = 272027, label = "BlackmawHold" },
        { itemID = 272028, label = "ShapersTerrace" },
    },
}

function ns.Forever.RegisterInDemand(L)
    local MR = ns.MR
    local moduleKey = "forever_weekly"
    local questIDs = { 96076, 96075, 96087, 96088 }
    local shownQuestID, wasActive, turnedIn
    local dungeonRows = {}
    local header = {
        key = "in_demand",
        label = L["Forever_InDemand_Label"],
        note = L["Forever_InDemand_Note"],
        max = 1,
        questIds = questIDs,
        autoTracked = true,
        sectionHeader = true,
        countText = L["Forever_InDemand_Pickup"],
        getAltCountText = function(done)
            return done >= 1 and L["Forever_AttunementDone"] or "0/1"
        end,
        completeFunc = function(done)
            if MR:IsMainAltViewActive() then return done >= 1 end
            return turnedIn == true
        end,
    }

    local function ToggleChecklist()
        if not shownQuestID then return end
        header.headerActionOpen = not header.headerActionOpen
        MR._moduleStatsCache = nil
        MR:RequestUIRefresh()
    end

    header.onLeftClick = ToggleChecklist
    header.onHeaderActionClick = ToggleChecklist

    local function IsDungeonComplete(_, row)
        return row.objectiveDone == true
    end

    local rows = { header }
    for _, questID in ipairs(questIDs) do
        local questRows = {}
        dungeonRows[questID] = questRows
        for index, dungeon in ipairs(dungeonsByQuest[questID]) do
            local row = {
                key = "in_demand_" .. dungeon.itemID,
                label = L["Forever_InDemand_" .. dungeon.label],
                itemId = dungeon.itemID,
                noItemProgress = true,
                noMax = true,
                control = true,
                hideInWarband = true,
                indent = 8,
                countText = "",
                completeFunc = IsDungeonComplete,
                isMainVisible = function()
                    return shownQuestID == questID and header.headerActionOpen
                        and not MR:IsMainAltViewActive() and MR:IsRowEnabled(moduleKey, header.key)
                        and not (turnedIn and MR:IsModuleHideComplete(moduleKey))
                end,
            }
            rows[#rows + 1] = row
            questRows[index] = row
        end
    end

    local function RefreshChecklist()
        local confirmations = MR.db.char.questTurnInCompletions
        local confirmed = confirmations and confirmations[moduleKey]
        local activeQuest, completedQuest
        for _, questID in ipairs(questIDs) do
            if C_QuestLog.IsOnQuest(questID) then
                activeQuest = questID
                break
            elseif (confirmed and confirmed[questID]) or C_QuestLog.IsQuestFlaggedCompleted(questID) then
                completedQuest = completedQuest or questID
            end
        end

        local questID = activeQuest or completedQuest
        local isActive = activeQuest ~= nil
        local isTurnedIn = questID ~= nil and not isActive
        local changed = questID ~= shownQuestID or isTurnedIn ~= turnedIn
        if questID ~= shownQuestID or (isActive and not wasActive) then
            header.headerActionOpen = isActive
        end
        shownQuestID, wasActive, turnedIn = questID, isActive, isTurnedIn
        header.headerActionStyle = questID and "collapse" or nil

        local nextText = L["Forever_InDemand_Pickup"]
        if questID then
            local objectives = isActive and C_QuestLog.GetQuestObjectives(questID)
            local ready = isActive and C_QuestLog.ReadyForTurnIn(questID)
            local done = 0
            for index, row in ipairs(dungeonRows[questID]) do
                local objective = objectives and objectives[index]
                local complete = isTurnedIn or ready or (objective and objective.finished) or false
                if row.objectiveDone ~= complete then
                    row.objectiveDone = complete
                    changed = true
                end
                if complete then done = done + 1 end
            end
            local total = #dungeonRows[questID]
            nextText = isTurnedIn and L["Forever_AttunementDone"]
                or done == total and L["Forever_InDemand_TurnIn"]
                or string.format("%d/%d", done, total)
        end
        if header.countText ~= nextText then
            header.countText = nextText
            changed = true
        end
        return changed
    end

    MR:RegisterModule({
        key = moduleKey,
        expansionKey = "forever",
        label = L["Weekly_SeasonTitle"],
        labelColor = "#2ae7c6",
        defaultOpen = true,
        hideSectionCount = true,
        resetType = "weekly",
        minLevel = 60,
        rows = rows,
        onScan = RefreshChecklist,
        scanReturnsChanged = true,
    })
end
