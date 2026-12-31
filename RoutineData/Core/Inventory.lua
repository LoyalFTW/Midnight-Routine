local _, ns = ...
local RoutineData = ns.RoutineData
local Inventory = {}
ns.Inventory = Inventory

Inventory.PetCageItemID = 82800

local function ValidSpeciesID(value)
    return type(value) == "number" and not (issecretvalue and issecretvalue(value))
        and value > 0 and value % 1 == 0
end

function Inventory.GetPetSpeciesFromLink(link)
    if type(link) ~= "string" or (issecretvalue and issecretvalue(link))
        or not link:find("battlepet:", 1, true) then return nil end
    local payload = link:match("|[Hh](.-)|[Hh]") or link
    local id, suffix = payload:match("^battlepet:(%d+)(.*)$")
    if not id or (suffix ~= "" and suffix:sub(1, 1) ~= ":") then return nil end
    local speciesID = tonumber(id)
    if ValidSpeciesID(speciesID) then return speciesID end
end

function Inventory.GetPetSpeciesID(item)
    if ValidSpeciesID(item.petSpeciesID) then return item.petSpeciesID end
    return Inventory.GetPetSpeciesFromLink(item.link)
end

function Inventory.GetPetSpeciesInfo(speciesID)
    if C_PetJournal and C_PetJournal.GetPetInfoBySpeciesID then
        return C_PetJournal.GetPetInfoBySpeciesID(speciesID)
    end
end

function Inventory.CaptureBattlePet(item, getTooltip, ...)
    local linkSpecies = Inventory.GetPetSpeciesFromLink(item.link)
    local speciesID = ValidSpeciesID(item.petSpeciesID) and item.petSpeciesID or linkSpecies
    local data
    if not speciesID and item.id == Inventory.PetCageItemID and getTooltip then
        local ok, tooltip = pcall(getTooltip, ...)
        if ok and type(tooltip) == "table" and ValidSpeciesID(tooltip.battlePetSpeciesID) then
            data = tooltip
            speciesID = tooltip.battlePetSpeciesID
        end
    end
    if not speciesID then return item end

    local name, icon = Inventory.GetPetSpeciesInfo(speciesID)
    item.petSpeciesID = speciesID
    item.id = item.id or Inventory.PetCageItemID
    item.name = name or (data and data.battlePetName) or item.name
    item.icon = icon or item.icon
    if data and item.name then
        local level, quality = data.battlePetLevel, data.battlePetBreedQuality
        local health, power, speed = data.battlePetMaxHealth, data.battlePetPower, data.battlePetSpeed
        if level and quality and health and power and speed then
            local ok, link = pcall(string.format, "|Hbattlepet:%d:%d:%d:%d:%d:%d|h[%s]|h",
                speciesID, level, quality, health, power, speed, item.name)
            if ok then item.link = link end
        end
    end
    return item
end

function Inventory.Now()
    return (GetServerTime and GetServerTime()) or time()
end

function Inventory.CountTab(tab, counts)
    counts = counts or {}
    for _, item in pairs(tab and tab.items or {}) do
        if type(item) == "table" then
            local id = item.id or (Inventory.GetPetSpeciesID(item) and Inventory.PetCageItemID)
            if id then counts[id] = (counts[id] or 0) + (tonumber(item.count) or 1) end
        end
    end
    return counts
end

function Inventory.CountTabs(tabs)
    local counts = {}
    for _, tab in pairs(tabs or {}) do
        Inventory.CountTab(tab, counts)
    end
    return counts
end

local guildInventory

function Inventory.InvalidateGuildInventory()
    guildInventory = nil
end

function Inventory.GetGuildInventory()
    if guildInventory then return guildInventory end
    local db = RoutineData.db
    local guilds = {}
    for charKey, snapshot in pairs(db.snapshots.guildBanks) do
        local guildKey = snapshot.guildKey
        if guildKey and db.characterGuilds[charKey] == guildKey then
            local guild = guilds[guildKey]
            if not guild then
                guild = { name = snapshot.name, realm = snapshot.realm, tabs = {}, counts = {} }
                guilds[guildKey] = guild
            end
            for index, tab in pairs(snapshot.tabs or {}) do
                if not tab.uncaptured then
                    local updated = tab.updatedAt or snapshot.updatedAt
                    local previous = guild.tabs[index]
                    if not previous or (updated or 0) > (previous.updatedAt or 0)
                        or ((updated or 0) == (previous.updatedAt or 0) and charKey < previous.characterKey) then
                        guild.tabs[index] = { tab = tab, characterKey = charKey, updatedAt = updated }
                    end
                end
            end
        end
    end
    for _, guild in pairs(guilds) do
        for _, entry in pairs(guild.tabs) do
            Inventory.CountTab(entry.tab, guild.counts)
        end
    end
    guildInventory = guilds
    return guilds
end

function Inventory.StoreCharacterSnapshot(charKey, source, snapshot, counts, deferNotification)
    local record = RoutineData:GetCharacterRecord(charKey, true)
    if source ~= "auctions" then
        record[source] = counts or Inventory.CountTabs(snapshot.tabs)
    end
    record.updatedAt = record.updatedAt or {}
    record.updatedAt[source] = snapshot.updatedAt
    RoutineData.db.snapshots[source == "bank" and "characters" or source][charKey] = snapshot
    if not deferNotification then
        RoutineData:Fire("ItemsUpdated", charKey, source)
    end
end

local function NormalizeName(name)
    return name:match("^%s*(.-)%s*$"):gsub("%s+", " "):lower()
end

local function NormalizeRealm(realm)
    return realm:gsub("%s+", ""):lower()
end

function Inventory.FindCharacterByName(fullName)
    if type(fullName) ~= "string" or (issecretvalue and issecretvalue(fullName)) then return nil end
    local name, realm = fullName:match("^([^%-]+)%-(.+)$")
    name = NormalizeName(name or fullName)
    if name == "" then return nil end

    local currentRealm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName()
    local regional = type(_G.RegionalUniqueNamesEnabled) == "function" and _G.RegionalUniqueNamesEnabled() == true
    realm = NormalizeRealm(realm or currentRealm or "")
    currentRealm = NormalizeRealm(currentRealm or "")
    local matchedKey
    for charKey in pairs(RoutineData.db.characters) do
        local savedName, savedRealm = charKey:match("^(.-)%s%-%s(.+)$")
        local matches
        if savedRealm then
            matches = NormalizeName(savedName) == name and NormalizeRealm(savedRealm) == realm
        elseif regional and realm == currentRealm then
            matches = NormalizeName(charKey) == name
        end
        if matches then
            if matchedKey then return nil end
            matchedKey = charKey
        end
    end
    return matchedKey
end
