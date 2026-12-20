local _, ns = ...
if ns.Inactive or not ns.MR.isForever then return end

local MR = ns.MR
ns.Forever = ns.Forever or {}

local presets = {
    {
        key = "onyxia",
        label = "Forever_AttunementOnyxia",
        Alliance = { 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241, 4242, 4264, 4282, 4322, 6402, 6403, 6501, 6502 },
        Horde = { 4903, 4941, 4974, 6566, 6567, 6568, 6569, 6570, 6584, 6582, 6583, 6585, 6601, 6602 },
    },
    {
        key = "seal_of_ascension",
        label = "Forever_AttunementSeal",
        quests = { 4742, 4743 },
    },
    {
        key = "scholomance",
        label = "Forever_AttunementScholomance",
        Alliance = { 5092, 5097, 5533, 5537, 5538, 5801, 5803, 5505 },
        Horde = { 5096, 5098, 838, 964, 5514, 5802, 5804, 5511 },
    },
    {
        key = "dalaran",
        label = "Forever_AttunementDalaran",
        Alliance = { 92432, 92458 },
        Horde = { 93680, 544, 545, 92434, 96984 },
    },
    {
        key = "shadowforge",
        label = "Forever_AttunementShadowforge",
        quests = { 3801, 3802 },
    },
    {
        key = "celebras",
        label = "Forever_AttunementCelebras",
        quests = { 7044, 7046 },
    },
    {
        key = "stratholme",
        label = "Forever_AttunementStratholme",
        item = 12382,
        suggestedLevel = 58,
    },
    {
        key = "crescent",
        label = "Forever_AttunementCrescent",
        item = 18249,
        suggestedLevel = 54,
    },
    {
        key = "scarlet",
        label = "Forever_AttunementScarlet",
        item = 7146,
        suggestedLevel = 33,
    },
}
ns.Forever.attunements = presets

local locations = {
    Helendis = { 1428, 85.6, 69.0 },
    Solomon = { 1433, 24.8, 44.2 },
    Bolvar = { 1453, 80.0, 38.6 },
    Maxwell = { 1428, 84.6, 68.8 },
    Stormwind = { 1453, 71.2, 89.0 },
    Haleh = { 1452, 52.8, 55.8 },
    Goretooth = { 1418, 5.8, 47.6 },
    Thrall = { 1454, 32.0, 37.8 },
    Myranda = { 1422, 50.8, 77.8 },
    Emberstrife = { 1445, 56.8, 87.4 },
    Ashlam = { 1422, 42.8, 83.9 },
    Derrington = { 1420, 83.1, 68.9 },
    Jacques = { 1424, 48.3, 60.1 },
    Modera = { 1421, 68.5, 45.1 },
    Cavindra = { 1443, 29.1, 62.9 },
    Pusillin = { 1444, 58.8, 44.2 },
    Doan = { 1420, 85.1, 31.4 },
}

local steps = {
    [4182] = { "Helendis", 48 }, [4183] = { "Helendis" }, [4184] = { "Solomon", 48 },
    [4185] = { "Bolvar", 48 }, [4186] = { "Bolvar", 48 }, [4223] = { "Solomon" }, [4224] = { "Maxwell" },
    [4241] = { "Maxwell", 48 }, [4242] = { "Windsor", 48 }, [4264] = { "Note", 50 }, [4282] = { "Windsor", 50 },
    [4322] = { "Windsor", 50 }, [6402] = { "Maxwell", 50 }, [6403] = { "Stormwind", 50 }, [6501] = { "Bolvar", 50 },
    [6502] = { "Haleh", 50 },
    [4903] = { "Goretooth", 55 }, [4941] = { "Goretooth", 55 }, [4974] = { "Thrall", 55 }, [6566] = { "Thrall", 55 },
    [6567] = { "Thrall", 55 }, [6568] = { "Rexxar" }, [6569] = { "Myranda", 55 }, [6570] = { "Myranda", 55 },
    [6584] = { "Emberstrife", 55 }, [6582] = { "Emberstrife", 55 }, [6583] = { "Emberstrife", 55 },
    [6585] = { "Emberstrife", 55 }, [6601] = { "Emberstrife", 55 }, [6602] = { "Rexxar", 55 },
    [4742] = { "Vaelan", 57 }, [4743] = { "Forge" },
    [5092] = { "Ashlam", 50 }, [5097] = { "Ashlam", 50 }, [5533] = { "Ashlam", 55 },
    [5537] = { "Arbington", 55 }, [5538] = { "Arbington", 55 }, [5801] = { "Goodsteel", 55 },
    [5803] = { "Arbington", 55 }, [5505] = { "Arbington", 55 },
    [5096] = { "Derrington", 50 }, [5098] = { "Derrington", 50 }, [838] = { "Derrington", 55 },
    [964] = { "Dithers", 55 }, [5514] = { "Dithers", 55 }, [5802] = { "Goodsteel", 55 },
    [5804] = { "Dithers", 55 }, [5511] = { "Derrington", 55 },
    [92432] = { "Jacques", 30 }, [92458] = { "Modera", 30 },
    [93680] = { "Wordeen", 30 }, [544] = { "Wordeen", 30 }, [545] = { "Wordeen", 30 },
    [92434] = { "Wordeen", 30 }, [96984] = { "Modera", 30 },
    [3801] = { "Franclorn", 48 }, [3802] = { "Ironfel", 48 },
    [7044] = { "Cavindra", 41 }, [7046] = { "Celebras", 41 },
    [12382] = { "Barthilas" }, [18249] = { "Pusillin" }, [7146] = { "Doan", 20 },
}

local stepLabels = {
    [4742] = "Forever_AttunementCollectGems",
    [4743] = "Forever_AttunementForgeSeal",
    [92458] = "Forever_AttunementAcceptSewer",
    [96984] = "Forever_AttunementAcceptSewer",
    [12382] = "Forever_AttunementLootCityKey",
    [18249] = "Forever_AttunementLootCrescentKey",
    [7146] = "Forever_AttunementLootScarletKey",
}

local parallel = { [6584] = true, [6582] = true, [6583] = true, [93680] = true, [544] = true }
local sewerKey = { [92458] = true, [96984] = true }

local function HasKey(id)
    if C_Item.GetItemCount(id) > 0 then return true end
    local keyring = Enum and Enum.BagIndex and Enum.BagIndex.Keyring
    if not keyring then return false end
    local slots = GetKeyRingSize and GetKeyRingSize() or C_Container.GetContainerNumSlots(keyring)
    for slot = 1, slots or 0 do
        local item = C_Container.GetContainerItemInfo(keyring, slot)
        if item and item.itemID == id then return true end
    end
    return false
end

function ns.Forever.RegisterAttunements(L)
    local expanded = {}
    local filterKey = "unlock_filter"

    local function GetOrderedPresets(faction)
        local ordered = {}
        for index, preset in ipairs(presets) do
            local quests = preset.quests or preset[faction] or (preset.item and { preset.item })
            if quests then
                ordered[#ordered + 1] = {
                    preset = preset,
                    quests = quests,
                    index = index,
                    level = preset.suggestedLevel or steps[quests[1]][2] or math.huge,
                }
            end
        end
        table.sort(ordered, function(a, b)
            if a.level == b.level then return a.index < b.index end
            return a.level < b.level
        end)
        return ordered
    end

    local function BuildRows(mod)
        local rows, signature = {}, {}
        local faction = UnitFactionGroup("player")
        local level = UnitLevel("player") or 0
        local char = MR.db and MR.db.char
        if not char then return false end
        for _, entry in ipairs(GetOrderedPresets(faction)) do
            local preset, quests = entry.preset, entry.quests
            local startLevel = steps[quests[1]][2]
            local belowStart = startLevel and level < startLevel
            local completed, count = {}, 0
            for _, id in ipairs(quests) do
                if preset.item then
                    completed[id] = HasKey(id)
                else
                    completed[id] = C_QuestLog.IsQuestFlaggedCompleted(id)
                        or (sewerKey[id] and (C_QuestLog.IsOnQuest(id) or HasKey(277507)))
                end
                if completed[id] then count = count + 1 end
            end
            local suggestedLevel = preset.suggestedLevel
            local upcoming = belowStart or (suggestedLevel and level < suggestedLevel)
            local complete = count == #quests
            local function IsGuideRowVisible()
                return not (upcoming or complete) or not MR:IsRowEnabled(mod.key, filterKey)
            end
            local key = preset.key
            local isOpen = expanded[key] == true
            local function Toggle()
                expanded[key] = not isOpen
                BuildRows(mod)
                MR:RequestUIRefresh()
                return true
            end
            rows[#rows + 1] = {
                key = key,
                label = L[preset.label],
                configLabel = entry.level < math.huge and string.format("%s  %s",
                    string.format(L[suggestedLevel and "Forever_AttunementSuggestedShort" or "Forever_AttunementShortLevel"], entry.level),
                    L[preset.label]) or nil,
                control = true,
                sectionHeader = true,
                configurable = true,
                isMainVisible = IsGuideRowVisible,
                configHeader = true,
                hideStatus = true,
                noDefaultTooltipHint = true,
                countText = complete and L["Forever_AttunementDone"]
                    or belowStart and string.format(L["Forever_AttunementShortLevel"], startLevel)
                    or upcoming and string.format(L["Forever_AttunementSuggestedShort"], suggestedLevel)
                    or string.format("%d / %d", count, #quests),
                headerActionStyle = "collapse",
                headerActionOpen = isOpen,
                onHeaderActionClick = Toggle,
                onLeftClick = Toggle,
                tooltipFunc = function(tip)
                    tip:AddLine(L["Forever_AttunementQuestHint"], 0.7, 0.85, 1, true)
                    if startLevel then
                        tip:AddLine(string.format(L["Forever_AttunementLevel"], startLevel), 0.8, 0.8, 0.8, true)
                    end
                    if suggestedLevel then
                        tip:AddLine(string.format(L["Forever_AttunementSuggestedLevel"], suggestedLevel), 0.8, 0.8, 0.8, true)
                    end
                    tip:AddLine(L["Forever_AttunementStart" .. steps[quests[1]][1]], 1, 0.9, 0.7, true)
                end,
            }
            signature[#signature + 1] = key .. ":" .. count .. ":" .. tostring(isOpen) .. ":" .. tostring(belowStart) .. ":" .. tostring(upcoming)
            local blocked, pendingParallel, previewShown = false, false, false
            for index, id in ipairs(quests) do
                local step = steps[id]
                local location, required = step[1], step[2]
                local done = completed[id]
                local active = not preset.item and not done and C_QuestLog.IsOnQuest(id)
                local levelLocked = required and level < required
                local locked = blocked or (pendingParallel and not parallel[id])
                if id == 545 then locked = not completed[544] end
                local canNavigate = active or (not done and not locked)
                local status = done and "Done" or active and "Active" or levelLocked and "Level" or locked and "Locked" or "Ready"
                local statusText = status == "Level" and string.format(L["Forever_AttunementShortLevel"], required)
                    or L["Forever_Attunement" .. status]
                local title = preset.item and L[preset.label] or MR:GetQuestName(id, L["Forever_AttunementQuest_" .. id])
                local function GetWaypoint()
                    if not canNavigate then return end
                    if active then
                        local target = MR:GetRowWaypointTarget({ questIds = { id }, label = title }, false)
                        if target then target.showArrow = true end
                        return target
                    end
                    local map = locations[location]
                    if map then
                        return { zone = map[1], x = map[2], y = map[3], label = title, showArrow = true }
                    end
                end
                local isPreview = not previewShown and not done
                if isOpen or isPreview then
                    local stepLabel = stepLabels[id] and L[stepLabels[id]] or title
                    local rowLabel = isOpen and string.format("%d. %s", index, stepLabel)
                        or string.format(L["Forever_AttunementPreview"], stepLabel)
                    local hasWaypoint = GetWaypoint() ~= nil
                    local function Navigate()
                        return GetWaypoint() == nil
                    end
                    previewShown = previewShown or isPreview
                    rows[#rows + 1] = {
                        key = key .. "_" .. id,
                        label = rowLabel,
                        isMainVisible = IsGuideRowVisible,
                        isVisible = function() return MR:IsRowEnabled(mod.key, key) end,
                        control = true,
                        hideStatus = true,
                        noDefaultTooltipHint = true,
                        hideNavigationTooltipHint = true,
                        countText = statusText,
                        countColor = done and { 0.43, 0.74, 0.52 } or canNavigate and { 1, 0.82, 0.30 } or { 0.64, 0.66, 0.70 },
                        getWaypoint = canNavigate and GetWaypoint or nil,
                        navigateOnRightClick = true,
                        onLeftClick = function()
                            local target = GetWaypoint()
                            if target then MR:ShowMapWaypoint(target) end
                            return true
                        end,
                        onRightClick = Navigate,
                        tooltipFunc = function(tip)
                            if stepLabels[id] then tip:AddLine(title, 1, 1, 1, true) end
                            if required then
                                tip:AddLine(string.format(L["Forever_AttunementLevel"], required), 0.8, 0.8, 0.8, true)
                            end
                            tip:AddLine(L["Forever_AttunementStart" .. location], 1, 0.9, 0.7, true)
                            if active and C_QuestLog.GetQuestObjectives then
                                for _, objective in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
                                    if objective.text then
                                        tip:AddLine(objective.text, 0.82, 0.88, 0.95, true)
                                    end
                                end
                            end
                            if canNavigate then
                                if GetWaypoint() then
                                    tip:AddLine(L["Forever_AttunementShowMap"], 0.7, 0.85, 1, true)
                                    tip:AddLine(L["Forever_AttunementGo"], 0.7, 0.85, 1, true)
                                else
                                    tip:AddLine(L["Forever_AttunementNoRoute"], 0.7, 0.85, 1, true)
                                end
                            elseif not done then
                                tip:AddLine(L["Forever_AttunementPinLocked"], 0.8, 0.8, 0.8, true)
                            end
                        end,
                    }
                    signature[#signature + 1] = id .. ":" .. title .. ":" .. status .. ":" .. tostring(hasWaypoint)
                end
                if not done then
                    if parallel[id] then
                        pendingParallel = true
                    else
                        blocked = true
                    end
                end
            end
        end
        rows[#rows + 1] = {
            key = filterKey,
            label = L["Forever_AttunementAvailableOnly"],
            control = true,
            configurable = true,
            configHeader = true,
            hideInMain = true,
        }
        local stamp = tostring(char) .. ":" .. table.concat(signature, "|")
        if mod.attunementStamp == stamp then return false end
        mod.attunementStamp = stamp
        mod.rows = rows
        return true
    end

    MR:RegisterModule({
        key = "forever_attunements",
        expansionKey = "forever",
        label = L["Forever_Attunements"],
        labelColor = "#a987d9",
        defaultOpen = true,
        hideSectionCount = true,
        isVisible = function(mod) return #mod.rows > 0 end,
        rows = {},
        onScan = BuildRows,
        scanReturnsChanged = true,
    })
end

