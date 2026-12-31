local _, ns = ...
local RoutineData = ns.RoutineData
local Inventory = ns.Inventory

local TAB_SLOTS = 98
local MAX_QUERIES = 2
local QUERY_TIMEOUT = 1
local UPDATE_DELAY = 0.12
local session

local function GuildUpdated(charKey)
    Inventory.InvalidateGuildInventory()
    RoutineData:Fire("ItemsUpdated", charKey, "guild")
end

local function ForeverGuildScope()
    local rules = Enum and Enum.GameRule
    local isActive = C_GameRules and C_GameRules.IsGameRuleActive
    local region = GetCurrentRegion and GetCurrentRegion()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if not (rules and isActive and region and region > 0 and faction and faction ~= "") then return nil end

    local hardcore = rules.HardcoreRuleset and isActive(rules.HardcoreRuleset)
    local pvp = rules.PvPRuleset and isActive(rules.PvPRuleset)
    local rp = rules.RPRuleset and isActive(rules.RPRuleset)
    local ruleset = "Normal"
    if hardcore then
        ruleset = "Hardcore"
    elseif rp then
        ruleset = pvp and "RPPvP" or "RP"
    elseif pvp then
        ruleset = "PvP"
    end
    return table.concat({ "forever", region, ruleset, faction }, ":")
end

local function CurrentGuildIdentity()
    if IsInGuild() == false then return false end
    local name, _, _, realm = GetGuildInfo("player")
    if type(name) ~= "string" or name == "" then return nil end
    if RoutineData.isForever then
        local scope = ForeverGuildScope()
        if scope then return scope .. ":" .. name, name end
        return nil
    end
    realm = realm or GetNormalizedRealmName() or GetRealmName()
    if not realm then return nil end
    realm = realm:gsub("%s+", "")
    return realm .. ":" .. name, name, realm
end

local function IsLegacyGuildKey(key, name)
    return type(key) == "string" and not key:match("^forever:") and key:match("^[^:]*:(.+)$") == name
end

function RoutineData:RefreshCharacterGuild()
    local charKey = self:GetCurrentCharacterKey()
    if not charKey then return nil end
    local guildKey, name, realm = CurrentGuildIdentity()
    if guildKey == nil then return nil end

    local db = self.db
    local oldKey = db.characterGuilds[charKey]
    local snapshot = db.snapshots.guildBanks[charKey]
    local migrate = guildKey and self.isForever and snapshot and IsLegacyGuildKey(snapshot.guildKey, name)
        and (oldKey == snapshot.guildKey or oldKey == guildKey)
    if migrate then
        snapshot.guildKey = guildKey
        snapshot.realm = nil
    end
    if session and session.guildKey and (session.characterKey ~= charKey or session.guildKey ~= guildKey) then
        session = nil
    end
    if oldKey ~= guildKey or migrate then
        db.characterGuilds[charKey] = guildKey
        GuildUpdated(charKey)
    end
    return charKey, guildKey, name, realm
end

local function SyncMetadata(current)
    local charKey, guildKey, name, realm = RoutineData:RefreshCharacterGuild()
    if session ~= current or not guildKey then return nil end
    current.characterKey, current.guildKey = charKey, guildKey

    local numTabs = GetNumGuildBankTabs()
    if type(numTabs) ~= "number" or numTabs < 0 or (numTabs == 0 and not current.hasTabInfo) then return nil end
    local bank = RoutineData.db.snapshots.guildBanks
    local snapshot = bank[charKey]
    local changed = not snapshot or snapshot.guildKey ~= guildKey
    if changed then
        snapshot = { tabs = {}, guildKey = guildKey, name = name, realm = realm }
        bank[charKey] = snapshot
    end

    local money = GetGuildBankMoney()
    if snapshot.numTabs ~= numTabs or (money ~= nil and money ~= snapshot.money) then
        snapshot.numTabs = numTabs
        snapshot.money = money or snapshot.money
        changed = true
    end
    current.viewable = {}
    for index = 1, numTabs do
        local tabName, icon, canView = GetGuildBankTabInfo(index)
        local tab = snapshot.tabs[index]
        if canView then
            current.viewable[index] = true
            if not tab then
                tabName = tabName or string.format(RoutineData:GetLabel("AltBoard_BankTab", "Tab %d"), index)
                snapshot.tabs[index] = { name = tabName, icon = icon, slots = TAB_SLOTS, items = {}, uncaptured = true }
                changed = true
            elseif (tabName and tab.name ~= tabName) or (icon and tab.icon ~= icon) then
                tab.name = tabName or tab.name
                tab.icon = icon or tab.icon
                changed = true
            end
        elseif canView == false and tab then
            snapshot.tabs[index] = nil
            changed = true
        end
    end
    for index in pairs(snapshot.tabs) do
        if index > numTabs then
            snapshot.tabs[index] = nil
            changed = true
        end
    end
    for index in pairs(current.attempts) do
        if not snapshot.tabs[index] then
            current.attempts[index] = nil
            current.loaded[index] = nil
        end
    end
    if current.pending and not current.viewable[current.pending.index] then current.pending = nil end
    if changed then GuildUpdated(charKey) end
    return snapshot
end

local function ReadTab(index, previous, now, refreshTime)
    local items = {}
    local changed = previous.uncaptured or refreshTime
    for slot = 1, TAB_SLOTS do
        local texture, count, _, _, quality = GetGuildBankItemInfo(index, slot)
        local old = previous.items and previous.items[slot]
        if texture or (count and count > 0) then
            local link = GetGuildBankItemLink(index, slot)
            if not link then return nil end
            local item = Inventory.CaptureBattlePet({
                id = tonumber(link:match("item:(%d+)")),
                link = link,
                name = link:match("%[(.-)%]"),
                icon = texture,
                count = tonumber(count) or 1,
                quality = quality,
            }, C_TooltipInfo and C_TooltipInfo.GetGuildBankItem, index, slot)
            if old and old.link == item.link and old.count == item.count and old.icon == item.icon
                and old.quality == item.quality and old.petSpeciesID == item.petSpeciesID then
                items[slot] = old
            else
                items[slot] = item
                changed = true
            end
        elseif old then
            changed = true
        end
    end
    if not changed then return previous end
    return { name = previous.name, icon = previous.icon, slots = TAB_SLOTS, items = items, updatedAt = now }
end

local function CaptureTab(snapshot, index, now, refreshTime, preserveEmpty)
    local previous = snapshot.tabs[index]
    local tab = ReadTab(index, previous, now, refreshTime)
    if not tab then return false, false end
    if preserveEmpty and next(tab.items) == nil then return false, false end
    if tab == previous then return true, false end
    snapshot.tabs[index] = tab
    snapshot.updatedAt = now
    return true, true
end

-- Only the tab currently open can be read, so other tabs keep their last snapshot.
local function CaptureSelectedTab(current, snapshot, now)
    local index = GetCurrentGuildBankTab()
    if not (current.viewable[index] and not current.loaded[index]) then return false end
    local _, changed = CaptureTab(snapshot, index, now, false, true)
    return changed
end

local function QueueTabQuery(current, delay)
    if current.queryQueued or current.pending then return end
    current.queryQueued = true
    C_Timer.After(delay, function()
        current.queryQueued = nil
        if session ~= current or current.pending then return end
        local snapshot = SyncMetadata(current)
        if not snapshot then
            current.metadataRetries = current.metadataRetries + 1
            if current.metadataRetries < MAX_QUERIES then QueueTabQuery(current, QUERY_TIMEOUT) end
            return
        end
        for index = 1, snapshot.numTabs do
            local attempts = current.attempts[index] or 0
            if current.viewable[index] and not current.loaded[index] and attempts < MAX_QUERIES then
                local request = { index = index }
                current.pending = request
                current.attempts[index] = attempts + 1
                QueryGuildBankTab(index)
                C_Timer.After(QUERY_TIMEOUT, function()
                    if session == current and current.pending == request and not request.responded then
                        current.pending = nil
                        QueueTabQuery(current, UPDATE_DELAY)
                    end
                end)
                return
            end
        end
    end)
end

local function CaptureUpdatedTabs(current)
    local snapshot = SyncMetadata(current)
    local request = current.pending
    if request and request.responded then
        current.pending = nil
    else
        request = nil
    end
    if not snapshot then
        if session == current then QueueTabQuery(current, UPDATE_DELAY) end
        return
    end
    local now = Inventory.Now()
    local changed = false
    for index in pairs(current.loaded) do
        if current.viewable[index] then
            local _, updated = CaptureTab(snapshot, index, now)
            changed = updated or changed
        end
    end
    if request then
        local index = request.index
        local previous = snapshot.tabs[index]
        local verifyEmpty = current.attempts[index] == 1 and next(previous.items or {}) ~= nil
        local captured, updated = CaptureTab(snapshot, index, now, true, verifyEmpty)
        if captured then current.loaded[index] = true end
        changed = updated or changed
    else
        changed = CaptureSelectedTab(current, snapshot, now) or changed
    end
    if changed then GuildUpdated(current.characterKey) end
    QueueTabQuery(current, UPDATE_DELAY)
end

local function OnSlotUpdate()
    local current = session
    if not current then return end
    if current.pending then current.pending.responded = true end
    if current.updateQueued then return end
    current.updateQueued = true
    C_Timer.After(UPDATE_DELAY, function()
        current.updateQueued = nil
        if session == current then CaptureUpdatedTabs(current) end
    end)
end

local function OpenGuildBank()
    if session then return end
    session = { viewable = {}, loaded = {}, attempts = {}, metadataRetries = 0 }
    QueueTabQuery(session, 0.35)
end

local function CloseGuildBank()
    session = nil
end

local function OnGuildUpdate()
    RoutineData:RefreshCharacterGuild()
    if session then
        SyncMetadata(session)
        if session then QueueTabQuery(session, UPDATE_DELAY) end
    end
end

local function OnTabInfo()
    if not session then return end
    session.hasTabInfo = true
    SyncMetadata(session)
    if session then QueueTabQuery(session, UPDATE_DELAY) end
end

local handlers = {
    PLAYER_ENTERING_WORLD = function()
        C_Timer.After(1, OnGuildUpdate)
    end,
    PLAYER_GUILD_UPDATE = function(unit)
        if not unit or unit == "player" then OnGuildUpdate() end
    end,
    GUILD_ROSTER_UPDATE = OnGuildUpdate,
    GUILDBANKFRAME_OPENED = OpenGuildBank,
    GUILDBANKFRAME_CLOSED = CloseGuildBank,
    GUILDBANKBAGSLOTS_CHANGED = OnSlotUpdate,
    GUILDBANK_UPDATE_TABS = OnTabInfo,
    GUILDBANK_UPDATE_MONEY = function()
        if session then SyncMetadata(session) end
    end,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function(interactionType)
        if Enum.PlayerInteractionType and interactionType == Enum.PlayerInteractionType.GuildBanker then OpenGuildBank() end
    end,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(interactionType)
        if Enum.PlayerInteractionType and interactionType == Enum.PlayerInteractionType.GuildBanker then CloseGuildBank() end
    end,
}

RoutineData:OnLogin(function()
    local frame = CreateFrame("Frame")
    for event in pairs(handlers) do
        if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
            frame:RegisterEvent(event)
        end
    end
    frame:SetScript("OnEvent", function(_, event, ...)
        handlers[event](...)
    end)
end)
