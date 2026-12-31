local _, addonNS = ...
if addonNS.Inactive then return end
local tracking = addonNS.Tracking

tracking.installers["Timewalking"] = function(owner, context)
    local ns = context.namespace
    if ns.MR.isForever then return end
    local MR = ns.MR

    local L = context.labels

    local TIMEWALKING_EVENT_IDS = {
        [1508] = "classic", [1583] = "classic", [1584] = "classic", [1585] = "classic",
        [559] = "burning", [622] = "burning", [623] = "burning", [624] = "burning",
        [562] = "wrath", [616] = "wrath", [617] = "wrath", [618] = "wrath",
        [587] = "cataclysm", [628] = "cataclysm", [629] = "cataclysm", [630] = "cataclysm",
        [643] = "mists", [652] = "mists", [654] = "mists", [656] = "mists",
        [1056] = "draenor", [1063] = "draenor", [1065] = "draenor", [1068] = "draenor",
        [1263] = "legion", [1265] = "legion", [1267] = "legion", [1269] = "legion",
        [1271] = "legion", [1273] = "legion", [1275] = "legion", [1277] = "legion",
        [1666] = "bfa", [1667] = "bfa", [1668] = "bfa", [1669] = "bfa",
        [1703] = "shadowlands", [1704] = "shadowlands", [1705] = "shadowlands", [1706] = "shadowlands",
        [1707] = "shadowlands", [1708] = "shadowlands", [1709] = "shadowlands", [1710] = "shadowlands",
        [1719] = "dragonflight", [1720] = "dragonflight", [1721] = "dragonflight", [1722] = "dragonflight",
    }
    local scheduledEvents = {}
    local timewalkingScanKeys = { "timewalking" }

    local TIMEWALKING_DUNGEON_QUESTS = {
        classic = {
            questIds = { 93607, 85947 },
            fallbackName = "An Original Path Through Time",
        },
        burning = {
            questIds = { 93608, 85948 },
            fallbackName = "A Burning Path Through Time",
        },
        wrath = {
            questIds = { 93610, 85949 },
            fallbackName = "A Frozen Path Through Time",
        },
        cataclysm = {
            questIds = { 93611, 86556 },
            fallbackName = "A Shattered Path Through Time",
        },
        mists = {
            questIds = { 93612, 86560 },
            fallbackName = "A Shrouded Path Through Time",
        },
        draenor = {
            questIds = { 93613, 86563 },
            fallbackName = "A Savage Path Through Time",
        },
        legion = {
            questIds = { 93614, 86564 },
            fallbackName = "A Fel Path Through Time",
        },
        bfa = {
            questIds = { 93627, 88808 },
            fallbackName = "A Scarred Path Through Time",
        },
        shadowlands = {
            questIds = { 93628, 92647 },
            fallbackName = "A Shadowed Path Through Time",
        },
        dragonflight = {
            questIds = { 93497, 93495 },
            fallbackName = "A Soaring Path Through Time",
        },
    }

    local noQuestIds = {}

    local TIMEWALKING_DUNGEON_PICKUP_LOCATION = {
        zone = 2393,
        x = 48.4,
        y = 64.5,
    }

    local TIMEWALKING_RAID_PICKUP_LOCATIONS = {
        [82817] = {
            alliance = { zone = 84, x = 56.0, y = 19.0 },
            horde = { zone = 85, x = 52.8, y = 83.0 },
        },
        [47523] = { zone = 111, x = 54.6, y = 39.6 },
        [50316] = { zone = 125, x = 51.0, y = 47.6 },
        [57637] = {
            alliance = { zone = 84, x = 76.6, y = 16.6 },
            horde = { zone = 85, x = 52.0, y = 41.6 },
        },
    }

    local TIMEWALKING_EVENT_HINTS = {
        {
            key = "classic",
            holidayMatches = { "classic", "original", "past" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.classic.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.classic.fallbackName,
            raidQuestIds = { 82817 },
            raidFallbackName = "Disturbance Detected: Blackrock Depths",
            hasRaid = true,
        },
        {
            key = "burning",
            holidayMatches = { "burning", "outland", "twistingnether" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.burning.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.burning.fallbackName,
            raidQuestIds = { 47523 },
            raidFallbackName = "Disturbance Detected: Black Temple",
            hasRaid = true,
        },
        {
            key = "wrath",
            holidayMatches = { "frozen", "northrend", "scourge", "lichking" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.wrath.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.wrath.fallbackName,
            raidQuestIds = { 50316 },
            raidFallbackName = "Disturbance Detected: Ulduar",
            hasRaid = true,
        },
        {
            key = "cataclysm",
            holidayMatches = { "shattered", "cataclysm", "destroyer" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.cataclysm.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.cataclysm.fallbackName,
            raidQuestIds = { 57637 },
            raidFallbackName = "Disturbance Detected: Firelands",
            hasRaid = true,
        },
        {
            key = "mists",
            holidayMatches = { "mist", "pandaria", "shrouded" },
            auraSpellId = 335151,
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.mists.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.mists.fallbackName,
            hasRaid = false,
        },
        {
            key = "draenor",
            holidayMatches = { "savage", "draenor", "iron" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.draenor.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.draenor.fallbackName,
            hasRaid = false,
        },
        {
            key = "legion",
            holidayMatches = { "fel", "legion" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.legion.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.legion.fallbackName,
            hasRaid = false,
        },
        {
            key = "bfa",
            holidayMatches = { "scarred", "azeroth" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.bfa.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.bfa.fallbackName,
            hasRaid = false,
        },
        {
            key = "shadowlands",
            holidayMatches = { "shadowed", "shadowlands" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.shadowlands.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.shadowlands.fallbackName,
            hasRaid = false,
        },
        {
            key = "dragonflight",
            holidayMatches = { "soaring", "dragonflight", "dragonflights", "dragonisles" },
            dungeonQuestIds = TIMEWALKING_DUNGEON_QUESTS.dragonflight.questIds,
            dungeonFallbackName = TIMEWALKING_DUNGEON_QUESTS.dragonflight.fallbackName,
            hasRaid = false,
        },
    }

    local TURBULENT_TIMEWAYS_EVENT_WINDOWS = {
        { startDate = 20260630, endDate = 20260707, key = "dragonflight" },
        { startDate = 20260707, endDate = 20260714, key = "bfa" },
        { startDate = 20260714, endDate = 20260721, key = "shadowlands" },
        { startDate = 20260721, endDate = 20260728, key = "classic" },
        { startDate = 20260728, endDate = 20260804, key = "burning" },
        { startDate = 20260804, endDate = 20260811, key = "dragonflight" },
    }

    local function ColorsEqual(a, b)
        if a == b then
            return true
        end
        if type(a) ~= "table" or type(b) ~= "table" then
            return false
        end

        return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
    end

    local function NormalizeText(text)
        if type(text) ~= "string" then
            return ""
        end

        return text:lower():gsub("[^%a%d]", "")
    end

    local function CalendarTimeToEpoch(value)
        if type(value) == "number" then
            return value
        end
        if type(value) ~= "table" or not time then
            return nil
        end
        return time({
            year = value.year,
            month = value.month,
            day = value.monthDay or value.day,
            hour = value.hour or 0,
            min = value.minute or 0,
            sec = 0,
        })
    end

    local function GetActiveScheduledTimewalkingKey()
        local now = GetServerTime()
        local activeKey, latestStart
        for _, event in ipairs(scheduledEvents) do
            local key = TIMEWALKING_EVENT_IDS[event.areaPoiID]
            if key and event.startTime <= now and now < event.endTime
                and (not latestStart or event.startTime > latestStart) then
                activeKey = key
                latestStart = event.startTime
            end
        end
        return activeKey
    end

    local function GetCurrentCalendarDate()
        if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
            return C_DateAndTime.GetCurrentCalendarTime()
        end

        if C_Calendar and C_Calendar.GetDate then
            local dateOrWeekday, month, monthDay, year = C_Calendar.GetDate()
            if type(dateOrWeekday) == "table" then
                return dateOrWeekday
            end

            return {
                weekday = dateOrWeekday,
                month = month,
                monthDay = monthDay,
                year = year,
            }
        end

        return nil
    end

    local function GetTodayTimewalkingHolidayInfo()
        if not (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent and C_Calendar.GetHolidayInfo) then
            return nil
        end

        local today = GetCurrentCalendarDate()
        if not today or not today.monthDay then
            return nil
        end

        local now = CalendarTimeToEpoch(today)
        local fallbackInfo, turbulentEvent
        for index = 1, C_Calendar.GetNumDayEvents(0, today.monthDay) do
            local event = C_Calendar.GetDayEvent(0, today.monthDay, index)
            if event and event.calendarType == "HOLIDAY" then
                local info = C_Calendar.GetHolidayInfo(0, today.monthDay, index)
                local startTime = CalendarTimeToEpoch(info and info.startTime or event.startTime)
                local endTime = CalendarTimeToEpoch(info and info.endTime or event.endTime)
                if event.sequenceType == "ONGOING" or not now
                    or ((not startTime or now >= startTime) and (not endTime or now < endTime)) then
                    local key = TIMEWALKING_EVENT_IDS[event.eventID]
                    if key then
                        return info, key
                    end
                    local title = NormalizeText(event.title)
                    local text = title .. NormalizeText(info and info.description)
                    if title:find("turbulenttimeways", 1, true) then
                        turbulentEvent = event
                    elseif not fallbackInfo and text:find("timewalking", 1, true) then
                        fallbackInfo = info or event
                    end
                end
            end
        end

        return fallbackInfo or turbulentEvent
    end

    local function GetDateStamp(dateInfo)
        if type(dateInfo) ~= "table" or not dateInfo.year or not dateInfo.month or not dateInfo.monthDay then
            return nil
        end

        return (dateInfo.year * 10000) + (dateInfo.month * 100) + dateInfo.monthDay
    end

    local function GetScheduledTurbulentTimewaysKey()
        local todayStamp = GetDateStamp(GetCurrentCalendarDate())
        if not todayStamp then
            return nil
        end

        for _, window in ipairs(TURBULENT_TIMEWAYS_EVENT_WINDOWS) do
            if todayStamp >= window.startDate and todayStamp < window.endDate then
                return window.key
            end
        end

        return nil
    end

    local function IsQuestCurrentlyActive(questId)
        if not questId then
            return false
        end

        if C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(questId) then
            return true
        end

        if C_QuestLog.IsWorldQuest and C_QuestLog.IsWorldQuest(questId) then
            if C_TaskQuest and C_TaskQuest.GetQuestTimeLeftSeconds then
                local timeLeft = C_TaskQuest.GetQuestTimeLeftSeconds(questId)
                if timeLeft and timeLeft > 0 then
                    return true
                end
            end
        end

        if MR.IsQuestOfferVisible and MR:IsQuestOfferVisible(questId) then
            return true
        end

        if GetQuestID and GetQuestID() == questId then
            return true
        end

        return false
    end

    local function PlayerHasAuraSpell(spellId)
        if not spellId then
            return false
        end

        if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            return C_UnitAuras.GetPlayerAuraBySpellID(spellId) ~= nil
        end

        return false
    end

    local function GetActiveTimewalkingEventHint()
        local holidayInfo, holidayKey = GetTodayTimewalkingHolidayInfo()
        local eventKey = holidayKey or GetActiveScheduledTimewalkingKey()
        if eventKey then
            for _, hint in ipairs(TIMEWALKING_EVENT_HINTS) do
                if hint.key == eventKey then
                    return hint
                end
            end
        end

        local holidayName = NormalizeText(holidayInfo and (holidayInfo.name or holidayInfo.title))
        local holidayDescription = NormalizeText(holidayInfo and holidayInfo.description)
        local holidayText = holidayName .. holidayDescription

        if holidayText ~= "" then
            for _, hint in ipairs(TIMEWALKING_EVENT_HINTS) do
                for _, match in ipairs(hint.holidayMatches or {}) do
                    if holidayText:find(NormalizeText(match), 1, true) then
                        return hint
                    end
                end
            end
        end

        local turbulentFallbackKey = GetScheduledTurbulentTimewaysKey()
        if turbulentFallbackKey then
            for _, hint in ipairs(TIMEWALKING_EVENT_HINTS) do
                if hint.key == turbulentFallbackKey then
                    return hint
                end
            end
        end

        for _, hint in ipairs(TIMEWALKING_EVENT_HINTS) do
            if PlayerHasAuraSpell(hint.auraSpellId) then
                return hint
            end
        end

        for _, hint in ipairs(TIMEWALKING_EVENT_HINTS) do
            for _, questId in ipairs(hint.raidQuestIds or {}) do
                if IsQuestCurrentlyActive(questId) then
                    return hint
                end
            end
        end

        for _, hint in ipairs(TIMEWALKING_EVENT_HINTS) do
            for _, questId in ipairs(hint.dungeonQuestIds) do
                if IsQuestCurrentlyActive(questId) then
                    return hint
                end
            end
        end

        return nil, holidayInfo ~= nil
    end

    local function IsTimewalkingActive()
        local hint, hasHoliday = GetActiveTimewalkingEventHint()
        return hint ~= nil or hasHoliday == true
    end

    local function ClearWaypoint(row)
        if type(row) ~= "table" then
            return
        end

        row.zone = nil
        row.x = nil
        row.y = nil
        row.waypointTitle = nil
    end

    local function ApplyWaypoint(row, location)
        if type(row) ~= "table" then
            return
        end

        if type(location) ~= "table" or not location.zone or not location.x or not location.y then
            ClearWaypoint(row)
            return
        end

        row.zone = location.zone
        row.x = location.x
        row.y = location.y
        row.waypointTitle = location.title or row.label
    end

    local function GetRaidPickupLocation(questId)
        local location = TIMEWALKING_RAID_PICKUP_LOCATIONS[questId]
        if type(location) ~= "table" then
            return nil
        end

        if location.zone then
            return location
        end

        local faction = UnitFactionGroup and UnitFactionGroup("player")
        if faction == "Alliance" then
            return location.alliance
        end

        return location.horde
    end

    local function GetLocalizedDungeonPickupNote()
        local npcName = L["TW_NPC_Aethas"] or "Archmage Aethas Sunreaver"
        local pattern = L["TW_DungeonPickup_Aethas"] or "Pick up the weekly from %s in Silvermoon City, or use the Adventure Journal."
        return string.format(pattern, npcName)
    end

    local function GetLocalizedRaidPickupNote(questId)
        local npcName = L["TW_NPC_Vormu"] or "Vormu"
        if questId == 82817 then
            local classicNpcName = L["TW_NPC_Grannadormu"] or "Grannadormu"
            local pattern = L["TW_RaidPickup_BlackrockDepths"] or "Pick up the raid quest from %s at the Timewalking hub in Stormwind or Orgrimmar."
            return string.format(pattern, classicNpcName)
        end
        if questId == 47523 then
            local pattern = L["TW_RaidPickup_BlackTemple"] or "Pick up the raid quest from %s in Shattrath City."
            return string.format(pattern, npcName)
        end
        if questId == 50316 then
            local pattern = L["TW_RaidPickup_Ulduar"] or "Pick up the raid quest from %s in Dalaran."
            return string.format(pattern, npcName)
        end
        if questId == 57637 then
            local pattern = L["TW_RaidPickup_Firelands"] or "Pick up the raid quest from %s in Orgrimmar or Stormwind."
            return string.format(pattern, npcName)
        end
        return L["TW_Raid_Note"] or "Complete the Timewalking raid quest available this week."
    end

    local function UpdateTimewalkingQuestRow(progressBucket, row, questIds, storagePrefix, defaultNote, emptyText, eventHint)
        if type(progressBucket) ~= "table" or type(row) ~= "table" or type(questIds) ~= "table" then
            return false
        end

        local activeQuestId, activeQuestName
        local completedQuestId, completedQuestName
        local rowNote = defaultNote
        local fallbackQuestName = eventHint and (storagePrefix == "tw_dungeon"
            and eventHint.dungeonFallbackName or eventHint.raidFallbackName)
        local prevValue = tonumber(progressBucket[row.key]) or 0
        local prevCompletedQuestId = progressBucket[storagePrefix .. "_completed_quest"]
        local prevCompletedQuestName = progressBucket[storagePrefix .. "_completed_name"]
        local prevVisible = tonumber(progressBucket[storagePrefix .. "_visible"]) or 0
        local prevCountText = row.countText
        local prevCountColor = row.countColor and { row.countColor[1], row.countColor[2], row.countColor[3] } or nil
        local prevNote = row.note
        local prevZone = row.zone
        local prevX = row.x
        local prevY = row.y
        local prevWaypointTitle = row.waypointTitle

        for _, questId in ipairs(questIds) do
            if not activeQuestId and IsQuestCurrentlyActive(questId) then
                activeQuestId = questId
            end
            if not completedQuestId and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(questId) then
                completedQuestId = questId
            end
        end

        activeQuestId = activeQuestId or questIds[1]
        if activeQuestId then
            activeQuestName = MR:GetQuestName(activeQuestId, fallbackQuestName)
        end
        if completedQuestId then
            completedQuestName = MR:GetQuestName(completedQuestId, fallbackQuestName)
        end

        if storagePrefix == "tw_dungeon" and eventHint then
            rowNote = GetLocalizedDungeonPickupNote()
        elseif storagePrefix == "tw_raid" and eventHint then
            if eventHint.hasRaid == false then
                rowNote = L["TW_Raid_NotAvailable_Event"] or "There is no Timewalking raid quest during this Timewalking event."
            else
                rowNote = GetLocalizedRaidPickupNote(activeQuestId)
            end
        end

        local isDone = completedQuestId ~= nil
        progressBucket[row.key] = isDone and 1 or 0
        progressBucket[storagePrefix .. "_active_quest"] = activeQuestId
        progressBucket[storagePrefix .. "_active_name"] = activeQuestName
        progressBucket[storagePrefix .. "_completed_quest"] = completedQuestId
        progressBucket[storagePrefix .. "_completed_name"] = completedQuestName
        progressBucket[storagePrefix .. "_visible"] = activeQuestId and 1 or 0

        if isDone then
            row.countText = completedQuestName or (L["Done"] or "Done")
            row.countColor = { 0.4, 0.85, 0.4 }
            ClearWaypoint(row)
        elseif activeQuestId then
            row.countText = activeQuestName or (L["Weekly_SA_Count_ActiveSingle"] or "Active")
            row.countColor = { 1, 0.9, 0.3 }
            if storagePrefix == "tw_dungeon" then
                ApplyWaypoint(row, {
                    zone = TIMEWALKING_DUNGEON_PICKUP_LOCATION.zone,
                    x = TIMEWALKING_DUNGEON_PICKUP_LOCATION.x,
                    y = TIMEWALKING_DUNGEON_PICKUP_LOCATION.y,
                    title = L["TW_NPC_Aethas"] or "Archmage Aethas Sunreaver",
                })
            elseif storagePrefix == "tw_raid" then
                local raidLocation = GetRaidPickupLocation(activeQuestId)
                if raidLocation then
                    raidLocation = {
                        zone = raidLocation.zone,
                        x = raidLocation.x,
                        y = raidLocation.y,
                        title = activeQuestId == 82817 and (L["TW_NPC_Grannadormu"] or "Grannadormu") or (L["TW_NPC_Vormu"] or "Vormu"),
                    }
                end
                ApplyWaypoint(row, raidLocation)
            else
                ClearWaypoint(row)
            end
        elseif emptyText then
            row.countText = emptyText
            row.countColor = { 0.75, 0.78, 0.86 }
            ClearWaypoint(row)
        else
            row.countText = nil
            row.countColor = nil
            ClearWaypoint(row)
        end

        row.note = rowNote
        local changed = prevValue ~= (progressBucket[row.key] or 0)
            or prevCompletedQuestId ~= progressBucket[storagePrefix .. "_completed_quest"]
            or prevCompletedQuestName ~= progressBucket[storagePrefix .. "_completed_name"]
            or prevVisible ~= (progressBucket[storagePrefix .. "_visible"] or 0)
            or prevCountText ~= row.countText
            or not ColorsEqual(prevCountColor, row.countColor)
            or prevNote ~= row.note
            or prevZone ~= row.zone
            or prevX ~= row.x
            or prevY ~= row.y
            or prevWaypointTitle ~= row.waypointTitle

        return isDone or activeQuestId ~= nil, changed
    end

    MR:RegisterModule({
        key         = "timewalking",
        label       = L["Timewalking"] or "Timewalking",
        labelColor  = "#66ccff",
        icon        = "Interface\\Icons\\Achievement_Quests_Completed_08",
        resetType   = "weekly",
        defaultOpen = true,
        isVisible   = IsTimewalkingActive,
        scanReturnsChanged = true,

        onScan = function(mod)
            local db = MR.db.char.progress
            if not db[mod.key] then
                db[mod.key] = {}
            end

            local eventHint = GetActiveTimewalkingEventHint()
            local changed = false

            for _, row in ipairs(mod.rows) do
                if row.key == "tw_dungeon" then
                    local _, rowChanged = UpdateTimewalkingQuestRow(
                        db[mod.key],
                        row,
                        eventHint and eventHint.dungeonQuestIds or noQuestIds,
                        "tw_dungeon",
                        L["TW_Weekly_Note"] or "Complete the Timewalking dungeon weekly for the cache.",
                        nil,
                        eventHint
                    )
                    changed = changed or rowChanged
                elseif row.key == "tw_raid" then
                    local _, rowChanged = UpdateTimewalkingQuestRow(
                        db[mod.key],
                        row,
                        eventHint and eventHint.raidQuestIds or noQuestIds,
                        "tw_raid",
                        L["TW_Raid_Note"] or "Complete the Timewalking raid quest available this week.",
                        L["TW_Raid_NotActive"] or "Not up this week",
                        eventHint
                    )
                    changed = changed or rowChanged
                end
            end

            return changed
        end,

        rows = {
            {
                key         = "tw_dungeon",
                label       = L["TW_DungeonTitle"] or "Dungeon",
                max         = 1,
                note        = L["TW_Weekly_Note"],
                autoTracked = true,
                hideCoordText = true,
            },
            {
                key         = "tw_raid",
                label       = L["Raid"] or "Raid",
                max         = 1,
                note        = L["TW_Raid_Note"] or "Complete the Timewalking raid quest available this week.",
                autoTracked = true,
                hideCoordText = true,
            },
        },
    })

    local hasEventScheduler = C_EventScheduler and C_EventScheduler.GetScheduledEvents
    local hasCalendar = C_Calendar and C_Calendar.OpenCalendar
    if hasEventScheduler or hasCalendar then
        local eventWatcher = CreateFrame("Frame")
        local function RefreshTimewalkingSchedule()
            if hasEventScheduler then
                scheduledEvents = C_EventScheduler.GetScheduledEvents() or scheduledEvents
            end
            MR:RefreshModuleScans(timewalkingScanKeys, true)
        end

        eventWatcher:RegisterEvent("PLAYER_ENTERING_WORLD")
        if hasEventScheduler then
            eventWatcher:RegisterEvent("EVENT_SCHEDULER_UPDATE")
        end
        if hasCalendar then
            eventWatcher:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
        end
        eventWatcher:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_ENTERING_WORLD" then
                self:UnregisterEvent(event)
                MR:ScheduleTimer(function()
                    if hasCalendar then
                        C_Calendar.OpenCalendar()
                    end
                    RefreshTimewalkingSchedule()
                end, 1)
            elseif event == "EVENT_SCHEDULER_UPDATE" then
                RefreshTimewalkingSchedule()
            else
                MR:RefreshModuleScans(timewalkingScanKeys, true)
            end
        end)
    end
end
