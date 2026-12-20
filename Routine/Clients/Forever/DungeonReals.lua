local _, ns = ...
if ns.Inactive or not ns.MR.isForever then return end

function ns.Forever.RegisterDungeonReals(L)
    local MR = ns.MR
    local dungeons = ns.Tracking.Forever.dungeonReals
    if not dungeons then return end

    local moduleKey = "forever_daily_reals"
    local rows = {}
    for _, dungeon in ipairs(dungeons) do
        local label = L["Forever_InDemand_" .. dungeon.key]
        local bosses = dungeon.bosses
        local quests, weights = {}, {}
        local total = 0
        for _, boss in ipairs(bosses) do
            local questID, _, name, reward = unpack(boss)
            quests[#quests + 1] = questID
            weights[questID] = reward
            total = total + reward
            rows[#rows + 1] = {
                key = "boss_" .. questID,
                label = name,
                max = 1,
                questIds = { questID },
                autoTracked = true,
                autoUpdateInstances = true,
                control = true,
                hideInMain = true,
                hideInWarband = true,
            }
        end

        rows[#rows + 1] = {
            key = dungeon.key,
            label = label,
            note = L["Forever_DailyReals_Note"],
            max = total,
            mode = "count",
            icon = "Interface\\Icons\\INV_Misc_Coin_16",
            questIds = quests,
            questWeights = weights,
            autoTracked = true,
            autoUpdateInstances = true,
            tooltipFunc = function(tip)
                for _, boss in ipairs(bosses) do
                    local questID, npcID, name, reward = unpack(boss)
                    local collected = MR:GetProgress(moduleKey, "boss_" .. questID) >= 1 and reward or 0
                    tip:AddDoubleLine(MR:GetLocalizedRareName(npcID, name), string.format("%d / %d", collected, reward),
                        0.9, 0.9, 0.9, ns.CountColor(collected, reward))
                end
            end,
        }
    end

    MR:RegisterModule({
        key = moduleKey,
        expansionKey = "forever",
        label = L["Forever_DailyReals"],
        labelColor = "#e5ba62",
        defaultOpen = true,
        resetType = "daily",
        minLevel = 52,
        rows = rows,
    })
end
