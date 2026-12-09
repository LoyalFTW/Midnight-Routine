local _, ns = ...
local RoutineData = _G.RoutineData
local API = RoutineData.API
local tracking = RoutineData.Tracking

local function Engine()
    local engine = tracking.engine
    return engine and engine.db and engine or nil
end

local function SavedRecord(charKey)
    local engine = Engine()
    return engine and type(charKey) == "string" and engine:GetCharacter(charKey) or nil
end

function API.IsReady()
    return Engine() ~= nil
end

local baseGetCharacters = API.GetCharacters

function API.GetCharacters()
    local seen, keys = {}, {}
    local function add(charKey)
        if not seen[charKey] then
            seen[charKey] = true
            keys[#keys + 1] = charKey
        end
    end
    for _, charKey in ipairs(baseGetCharacters and RoutineData.db and baseGetCharacters() or {}) do
        add(charKey)
    end
    local engine = Engine()
    for charKey, charData in pairs(engine and engine:GetCharacters() or {}) do
        if type(charData) == "table" then
            add(charKey)
        end
    end
    table.sort(keys)
    return keys
end

function API.GetGold(charKey)
    local own = RoutineData.db and RoutineData.db.characters[charKey]
    local gold = own and tonumber(own.gold)
    if gold then
        return gold
    end
    local record = SavedRecord(charKey)
    return record and tonumber(record.gold) or 0
end

function API.GetGoldRanking()
    local entries = {}
    for _, charKey in ipairs(API.GetCharacters()) do
        local record = SavedRecord(charKey)
        entries[#entries + 1] = {
            key = charKey,
            classFile = (API.GetCharacterClass and API.GetCharacterClass(charKey)) or (record and record.classFile),
            gold = API.GetGold(charKey),
        }
    end
    table.sort(entries, function(a, b)
        if a.gold ~= b.gold then return a.gold > b.gold end
        return a.key < b.key
    end)
    return entries
end

function API.GetCharacterInfo(charKey)
    local record = SavedRecord(charKey)
    local own = RoutineData.db and type(charKey) == "string" and RoutineData.db.characters[charKey] or nil
    if not (record or own) then
        return nil
    end
    local name, realm = charKey:match("^(.-)%s%-%s(.+)$")
    local lastSyncAt = record and tonumber(record.lastSyncAt)
        or own and tonumber(own.updatedAt and (own.updatedAt.gold or own.updatedAt.bags))
    return {
        key = charKey,
        name = name or charKey,
        realm = realm or "",
        classFile = record and record.classFile or own and own.classFile,
        gold = API.GetGold(charKey),
        mythicPlusScore = record and tonumber(record.mythicPlusScore),
        lastSyncAt = lastSyncAt or 0,
        updatedAt = own and own.updatedAt and CopyTable(own.updatedAt) or {},
    }
end

function API.GetProgress(charKey, moduleKey, rowKey)
    if not SavedRecord(charKey) then
        return 0
    end
    return Engine():GetProgress(moduleKey, rowKey, charKey)
end

function API.GetManualOverride(charKey, moduleKey, rowKey)
    if not SavedRecord(charKey) then
        return 0
    end
    return Engine():GetManualOverride(moduleKey, rowKey, charKey)
end

function API.GetProfessions(charKey)
    local record = SavedRecord(charKey)
    return record and record.professions and CopyTable(record.professions) or nil
end

function API.GetConcentration(charKey)
    local record = SavedRecord(charKey)
    return record and record.professionConcentration and CopyTable(record.professionConcentration) or nil
end

function API.GetRareCatalog()
    local entries = {}
    if RoutineData.isForever then
        local byNPC = {}
        for npcID, rare in pairs(tracking.Forever.rareCatalog or {}) do
            local entry = { npcID = npcID, name = rare.name, locations = {} }
            byNPC[npcID] = entry
            entries[#entries + 1] = entry
        end
        for mapID, rares in pairs(tracking.Forever.rareLocations or {}) do
            for npcID, points in pairs(rares) do
                local entry = byNPC[npcID]
                if entry then
                    for _, point in ipairs(points) do
                        entry.locations[#entry.locations + 1] = { mapID = mapID, x = point[1], y = point[2] }
                    end
                end
            end
        end
        table.sort(entries, function(a, b) return a.npcID < b.npcID end)
        return entries
    end

    for _, catalog in ipairs(tracking.rareCatalogs or {}) do
        for _, rare in ipairs(catalog.rares) do
            local locations = {}
            if rare[3] then
                locations[1] = { mapID = rare[3], x = rare[4], y = rare[5] }
            end
            entries[#entries + 1] = {
                npcID = rare[6],
                name = rare[1],
                locations = locations,
                catalog = catalog.label,
                questID = rare[2],
                questIDs = rare.questIDs and CopyTable(rare.questIDs),
                questAny = rare.questAny,
                achievementID = rare.achievementID,
                criteriaID = rare.criteriaID,
                faction = rare.faction,
                patch = rare.patch,
                eventName = rare.eventName,
                spawnNote = rare.spawnNote,
            }
        end
    end
    return entries
end

function API.GetRareKillSnapshot(charKey)
    local db = RoutineData.db
    local record = db and type(charKey) == "string" and db.characters[charKey]
    if type(record) ~= "table" then return nil end
    local updatedAt = type(record.updatedAt) == "table" and record.updatedAt.rares or nil
    if type(record.rares) ~= "table" and not updatedAt then return nil end
    return {
        kills = type(record.rares) == "table" and CopyTable(record.rares) or {},
        updatedAt = updatedAt,
    }
end

function API.GetRareKills(charKey)
    local record = SavedRecord(charKey)
    return record and record.raresKills and CopyTable(record.raresKills) or nil
end

function API.GetWarbandGold()
    local engine = Engine()
    local global = engine and engine.db.global
    return global and tonumber(global.warbandGold) or 0
end

function API.GetLastReset(resetType)
    local engine = Engine()
    if not engine then
        return nil
    end
    if resetType == "daily" then
        return engine:GetLastDailyTimestamp()
    end
    return engine:GetLastResetTimestamp()
end

function API.GetCurrentWeekKey()
    local engine = Engine()
    return engine and engine:GetCurrentWeekKey() or 0
end

function API.GetBankSnapshot(source, charKey)
    local view = RoutineData:GetBankSnapshotView()
    if not view then return nil end
    local guildKey = charKey and view.characterGuilds[charKey]
    local snapshot
    if source == "warband" then
        snapshot = view.warband
    elseif charKey then
        if source == "bags" then
            snapshot = view.bags[charKey]
        elseif source == "character" then
            snapshot = view.characters[charKey]
        elseif source == "guild" and type(guildKey) == "string" then
            snapshot = view.characterGuildBanks[charKey]
            if snapshot and snapshot.guildKey ~= guildKey then snapshot = nil end
        end
    end
    return snapshot and CopyTable(snapshot), guildKey
end

function API.GetBankSnapshots()
    local view = RoutineData:GetBankSnapshotView()
    if not view then return nil end
    local snapshots = CopyTable(view)
    local now = (GetServerTime and GetServerTime()) or time()
    for _, source in ipairs({ "mail", "auctions" }) do
        for _, snapshot in pairs(snapshots[source] or {}) do
            for _, tab in pairs(snapshot.tabs or {}) do
                for slot, item in pairs(tab.items or {}) do
                    if RoutineData:IsItemExpired(item, now) then
                        tab.items[slot] = nil
                    end
                end
            end
        end
    end
    return snapshots
end

local function InventoryLinkKey(link)
    if not link then return nil end
    local payload = (link:match("|[Hh](.-)|[Hh]") or link):lower()
    local kind, id = payload:match("^([%a]+):(%d+)")
    if not id then return nil end
    if kind == "battlepet" then
        local variant = payload:match("^(battlepet:%d+:%d+:%d+:%d+:%d+:%d+)") or payload
        return variant, nil, "battlepet:" .. id
    end
    if kind == "keystone" then return payload end
    if kind ~= "item" then return nil end

    local fields = {}
    for field in (payload:sub(6) .. ":"):gmatch("(.-):") do
        fields[#fields + 1] = field
    end
    for index = 2, math.min(#fields, 13) do
        if (index >= 8 and index <= 10) or fields[index] == "" then
            fields[index] = "0"
        end
    end
    while #fields > 1 and #fields <= 13 and fields[#fields] == "0" do
        fields[#fields] = nil
    end
    return "item:" .. table.concat(fields, ":"), tonumber(id)
end

function API.SearchInventory(query)
    local results = {}
    if type(query) ~= "string" and type(query) ~= "number" then return results end
    query = tostring(query):match("^%s*(.-)%s*$"):lower()
    local store = RoutineData:GetBankSnapshotView()
    if query == "" or not store then return results end
    local itemID = tonumber(query:match("^%d+$") or query:match("^item:(%d+)$"))
    local queryVariant, _, querySpecies = InventoryLinkKey(query)
    local searchByName = not (itemID or queryVariant or querySpecies)

    local now = (GetServerTime and GetServerTime()) or time()
    local function SearchTab(source, charKey, guildKey, guildName, tabIndex, tab, updatedAt)
        if tab.uncaptured then return end
        local matches = {}
        for slot, item in pairs(tab.items or {}) do
            local storedID = item.id
            if not itemID or not storedID or storedID == itemID then
                local name = item.name
                local nameMatches = searchByName and name and name:lower():find(query, 1, true)
                if not searchByName or not name or nameMatches then
                    local variant, linkedID, species = InventoryLinkKey(item.link)
                    local id = storedID or linkedID
                    if not species and item.petSpeciesID then
                        species = "battlepet:" .. item.petSpeciesID
                    end
                    name = name or (item.link and item.link:match("%[(.-)%]"))
                        or (id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
                    local matchesQuery
                    if itemID then
                        matchesQuery = id == itemID
                    elseif querySpecies then
                        matchesQuery = species == querySpecies
                    elseif queryVariant then
                        matchesQuery = variant == queryVariant
                    else
                        matchesQuery = nameMatches or (name and name:lower():find(query, 1, true))
                    end
                    if matchesQuery and not RoutineData:IsItemExpired(item, now) then
                        local key = source == "auctions" and slot or variant or species or id or item.link or name
                        local result = matches[key]
                        if not result then
                            result = {
                                itemID = id, name = name, link = item.link, icon = item.icon, quantity = 0,
                                source = source, characterKey = charKey, guildKey = guildKey, guildName = guildName,
                                tabIndex = tabIndex, tabName = tab.name, updatedAt = updatedAt, slot = slot, expiresAt = source == "auctions" and item.expiresAt or nil,
                            }
                            matches[key] = result
                            results[#results + 1] = result
                        end
                        result.quantity = result.quantity + (tonumber(item.count) or 1)
                        if slot < result.slot then
                            result.slot = slot
                            result.link = item.link
                            result.icon = item.icon
                            result.name = name
                        end
                    end
                end
            end
        end
    end

    local function SearchSnapshot(source, charKey, snapshot)
        for index, tab in pairs(snapshot and snapshot.tabs or {}) do
            SearchTab(source, charKey, nil, nil, index, tab, tab.updatedAt or snapshot.updatedAt)
        end
    end
    for charKey, snapshot in pairs(store.bags or {}) do SearchSnapshot("bags", charKey, snapshot) end
    for charKey, snapshot in pairs(store.characters or {}) do SearchSnapshot("character", charKey, snapshot) end
    for charKey, snapshot in pairs(store.mail or {}) do SearchSnapshot("mail", charKey, snapshot) end
    for charKey, snapshot in pairs(store.equipped or {}) do SearchSnapshot("equipped", charKey, snapshot) end
    for charKey, snapshot in pairs(store.auctions or {}) do SearchSnapshot("auctions", charKey, snapshot) end
    SearchSnapshot("warband", nil, store.warband)

    local guildTabs = {}
    for charKey, snapshot in pairs(store.characterGuildBanks or {}) do
        local guildKey = snapshot.guildKey
        if guildKey and store.characterGuilds[charKey] == guildKey then
            local tabs = guildTabs[guildKey] or {}
            guildTabs[guildKey] = tabs
            for index, tab in pairs(snapshot.tabs or {}) do
                if not tab.uncaptured then
                    local updated = tab.updatedAt or snapshot.updatedAt
                    local previous = tabs[index]
                    if not previous or (updated or 0) > (previous.updated or 0)
                        or ((updated or 0) == (previous.updated or 0) and charKey < previous.charKey) then
                        tabs[index] = { tab = tab, updated = updated, charKey = charKey, guildName = snapshot.name }
                    end
                end
            end
        end
    end
    for guildKey, tabs in pairs(guildTabs) do
        for index, entry in pairs(tabs) do
            SearchTab("guild", entry.charKey, guildKey, entry.guildName, index, entry.tab, entry.updated)
        end
    end
    table.sort(results, function(a, b)
        if a.name ~= b.name then return (a.name or "") < (b.name or "") end
        if a.source ~= b.source then return a.source < b.source end
        if a.characterKey ~= b.characterKey then return (a.characterKey or "") < (b.characterKey or "") end
        if a.tabIndex ~= b.tabIndex then return a.tabIndex < b.tabIndex end
        return a.slot < b.slot
    end)
    return results
end

local bridge = {}

tracking.RegisterCallback(bridge, "ResetApplied", function(_, resetType)
    RoutineData.callbacks:Fire(resetType == "weekly" and "WeeklyReset" or "DailyReset")
end)

for _, event in ipairs({ "DataRefreshRequested", "DataChanged" }) do
    tracking.RegisterCallback(bridge, event, function()
        RoutineData.callbacks:Fire("DataChanged")
    end)
end

tracking.RegisterCallback(bridge, "TrackingFailure", function(_, source, err)
    RoutineData.callbacks:Fire("TrackingFailure", source, err)
end)
