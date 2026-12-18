local _, ns = ...
if ns.Inactive then return end
if ns.MR.isForever and ns.Forever.hideRares then return end
local MR = ns.MR

local FONT_HEADERS = ns.FONT_HEADERS
local FONT_ROWS = ns.FONT_ROWS
local StyledFrame = ns.StyledFrame
local RestoreManagedFramePos = ns.RestoreManagedFramePos
local SaveManagedFramePos = ns.SaveManagedFramePos
local SyncManagedFramePos = ns.SyncManagedFramePos
local AnimateManagedFrameHeight = ns.AnimateManagedFrameHeight
local IsManagedHeaderBottom = ns.IsManagedHeaderBottom
local TopAccent = ns.TopAccent
local TitleBar = ns.TitleBar
local CloseButton = ns.CloseButton
local HeaderIconButton = ns.HeaderIconButton
local HeaderToggleButton = ns.HeaderToggleButton
local MakeBackdrop = ns.MakeBackdrop
local OptionsGap = ns.OptionsGap
local OptionsDivider = ns.OptionsDivider
local OptionsSectionLabel = ns.OptionsSectionLabel
local OptionsCheckbox = ns.OptionsCheckbox
local OptionsSlider = ns.OptionsSlider
local OptionsBtn = ns.OptionsBtn
local OptionsColorSwatch = ns.OptionsColorSwatch
local L = LibStub("AceLocale-3.0"):GetLocale("MidnightRoutine", true)

local function RefreshFonts()
    if ns.EnsureFonts then
        FONT_HEADERS, FONT_ROWS = ns.EnsureFonts()
        return
    end

    FONT_HEADERS = ns.FONT_HEADERS or FONT_HEADERS
    FONT_ROWS = ns.FONT_ROWS or FONT_ROWS
end

local GetFontFlags = ns.GetFontFlags

local ZONES = MR.tracker:CreateRareCatalog(MR, L)
for _, zone in ipairs(ZONES) do
    for index, rare in ipairs(zone.rares) do
        local resolvesQuest = not rare[2] and zone.resolveQuestIDs ~= false and rare.resolveQuestID ~= false
        if rare.catalogEntry and (resolvesQuest or (zone.achievId and not rare[6])) then
            local copy = {}
            for key, value in pairs(rare) do copy[key] = value end
            zone.rares[index] = copy
        end
    end
end

local ZONE_BY_KEY = {}
for _, z in ipairs(ZONES) do ZONE_BY_KEY[z.key] = z end

local rareTracker = MR.tracker:CreateRareTracker(MR, ZONES, {
    getCurrentForeverZone = function() return ns.Forever.GetCurrentRareZoneKey() end,
    getForeverZones = function() return ns.Forever.GetRareZones() end,
    refreshZones = function() MR:RefreshRareTrackingZones() end,
    isSurfaceVisible = function() return MR:IsRareTrackingSurfaceVisible() end,
})
local GetCurrentZoneKey = rareTracker.GetCurrentZoneKey
local GetCurrentDayKey = rareTracker.GetCurrentDayKey
local SyncRareKillRecord = rareTracker.SyncRareKillRecord
local GetRareTrackedKillStatus = rareTracker.GetRareTrackedKillStatus
local IsRareQuestCompleted = rareTracker.IsRareQuestCompleted
local GetStoredRareKillStatus = rareTracker.GetStoredRareKillStatus
local BetterKillStatus = rareTracker.BetterKillStatus
local IsAchievementCriteriaCompleted = rareTracker.IsAchievementCriteriaCompleted
local GetZoneStatus = rareTracker.GetZoneStatus

local function GetCharacterTooltipName(charKey, charData, currentKey)
    local name = type(charKey) == "string" and charKey:match("^(.-)%s%-%s.+$") or nil
    name = name or tostring(charKey or L["Unknown"] or "Unknown")

    if charKey == currentKey then
        name = string.format("%s (%s)", name, L["AltBoard_Current"] or "Current")
    end

    local classColor = charData and charData.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[charData.classFile]
    if classColor and classColor.colorStr then
        return string.format("|c%s%s|r", classColor.colorStr, name)
    end

    return name
end

local function GetWarbandRareStatuses(rare, expanded)
    local svChars = MR:GetCharacters()
    local questKey = rare and rare[2] and tostring(rare[2]) or nil
    local npcKey = rare and rare[6] and ("npc:" .. tostring(rare[6])) or nil
    if type(svChars) ~= "table" or not (questKey or npcKey) then
        return nil, 0, 0
    end

    local weekKey = MR:GetCurrentWeekKey()
    if not weekKey or weekKey == 0 then
        return nil, 0, 0
    end

    local dayKey = GetCurrentDayKey()
    local currentKey = MR.GetCurrentCharacterKey and MR:GetCurrentCharacterKey() or nil
    local hiddenChars = (MR.db and MR.db.profile and MR.db.profile.altBoardHiddenCharacters) or {}
    local showHidden = MR.db and MR.db.profile and MR.db.profile.altBoardShowHidden == true
    local weeklyReset = MR.GetLastResetTimestamp and MR:GetLastResetTimestamp() or 0
    local rows, killed = {}, 0
    local data = _G.RoutineData

    for charKey, charData in pairs(svChars) do
        if type(charData) == "table" and (showHidden or not hiddenChars[charKey])
            and not (data and data.IsCharacterHidden and data:IsCharacterHidden(charKey)) then
            local status = BetterKillStatus(
                GetStoredRareKillStatus(charData, questKey, weekKey, dayKey),
                GetStoredRareKillStatus(charData, npcKey, weekKey, dayKey)
            )
            local lastSyncAt = tonumber(charData.lastSyncAt) or 0
            local stale = weeklyReset > 0 and lastSyncAt > 0 and lastSyncAt < weeklyReset
            if status then
                killed = killed + 1
            end

            rows[#rows + 1] = {
                key = charKey,
                name = GetCharacterTooltipName(charKey, charData, currentKey),
                status = status,
                stale = stale,
                current = charKey == currentKey,
            }
        end
    end

    local orderIndex = MR:GetAltBoardCharacterOrderIndex()
    table.sort(rows, function(a, b)
        if a.current ~= b.current then return a.current end
        if orderIndex then
            local aOrder = orderIndex[a.key] or math.huge
            local bOrder = orderIndex[b.key] or math.huge
            if aOrder ~= bOrder then return aOrder < bOrder end
        end
        if (a.status ~= nil) ~= (b.status ~= nil) then return a.status ~= nil end
        if a.status ~= b.status then
            if a.status == "today" then return true end
            if b.status == "today" then return false end
            if a.status == "week" then return true end
            if b.status == "week" then return false end
        end
        if a.stale ~= b.stale then return not a.stale end
        return (a.key or "") < (b.key or "")
    end)

    return rows, killed, #rows
end


local function AddWarbandRareTooltipLines(tip, rare)
    local expanded = IsShiftKeyDown()
    local rows, killed, total = GetWarbandRareStatuses(rare, expanded)
    if not rows or total <= 0 then
        return
    end

    local headerText = L["Rares_Tooltip_WarbandHeader"] or "Warband: %d of %d characters killed this week"
    tip:AddLine(" ")
    tip:AddLine(string.format(headerText, killed, total), 0.65, 0.90, 1)

    local shown = MR:GetTooltipCharacterLimit(total)
    for i = 1, shown do
        local row = rows[i]
        if row.status == "today" then
            tip:AddDoubleLine(row.name, L["Rares_Tooltip_WarbandToday"] or "Killed today", 0.90, 0.90, 0.90, 0.20, 0.85, 0.45)
        elseif row.status == "week" then
            tip:AddDoubleLine(row.name, L["Rares_Tooltip_WarbandWeek"] or "Killed this week", 0.90, 0.90, 0.90, 0.85, 0.65, 0.10)
        elseif row.stale then
            tip:AddDoubleLine(row.name, L["Rares_Tooltip_WarbandStale"] or "Needs login", 0.65, 0.65, 0.65, 0.70, 0.70, 0.70)
        else
            tip:AddDoubleLine(row.name, L["Rares_Tooltip_WarbandNotKilled"] or "Not killed", 0.90, 0.90, 0.90, 0.50, 0.50, 0.50)
        end
    end

    if not expanded and total > shown then
        tip:AddLine(L["Rares_Tooltip_HoldShiftFullList"] or "Hold Shift for full list", 0.55, 0.55, 0.60)
    end
end

local zoneByNpcID, indexedZones, indexedZoneCount

local function GetRareByNpcID(npcID)
    local zones = MR.isForever and ns.Forever.GetRareZones() or ZONES
    if not zoneByNpcID or indexedZones ~= zones or indexedZoneCount ~= #zones then
        zoneByNpcID, indexedZones, indexedZoneCount = {}, zones, #zones
        for _, zone in ipairs(zones) do
            for _, rare in ipairs(zone.rares) do
                if rare[6] then
                    zoneByNpcID[rare[6]] = zone
                end
            end
        end
    end
    local zone = zoneByNpcID[npcID]
    if not zone then return end
    for index = #zone.rares, 1, -1 do
        local rare = zone.rares[index]
        if rare[6] == npcID then return rare, zone, index end
    end
end

local function AddUnitRareTooltipLines(tooltip, rare, zone, zoneIndex)
    local flagged = IsRareQuestCompleted(rare)
    if flagged then SyncRareKillRecord(rare[2]) end
    local killStat = GetRareTrackedKillStatus(rare) or (flagged and "today") or nil

    tooltip:AddLine(" ")
    if killStat == "today" then
        tooltip:AddLine(L["Rares_Tooltip_KilledToday"], 0.20, 0.85, 0.45)
    elseif killStat == "week" then
        tooltip:AddLine(L["Rares_Tooltip_KilledWeek"], 0.85, 0.65, 0.10)
    elseif IsAchievementCriteriaCompleted(zone.achievId, zoneIndex, rare) then
        tooltip:AddLine(L["Rares_Tooltip_EverKilled"], 0.88, 0.70, 0.12)
    else
        tooltip:AddLine(L["Rares_Tooltip_NotKilled"], 0.50, 0.50, 0.50)
    end
    AddWarbandRareTooltipLines(tooltip, rare)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
        if tooltip ~= GameTooltip or not (MR.db and MR.db.profile.raresUnitTooltip ~= false) then return end
        if issecretvalue and issecretvalue(data) then return end
        local guid = data and data.guid
        if issecretvalue and issecretvalue(guid) then return end
        pcall(function()
            local npcID = guid and MR:GetRareNPCIDFromGUID(guid)
            if not npcID then return end
            local rare, zone, index = GetRareByNpcID(npcID)
            if rare then AddUnitRareTooltipLines(tooltip, rare, zone, index) end
        end)
    end)
end

local function GetZoneDisplayName(zone, inCatalog)
    if zone.key == "rare_map_2585" then
        return L["Rares_ZoneBrokenThrone"]
    elseif zone.key == "rare_map_2594" then
        return L["Rares_ZoneDaggerspinePoint"]
    end
    if inCatalog and zone.key:match("^rare_map_%d+$") then
        return zone.mapLabel or zone.label:match("^.- %- (.+)$") or zone.label
    end
    return (zone.label:gsub("^Midnight %- ", ""))
end

local function GetZoneColor(zone)
    local db = MR.db and MR.db.profile or {}
    if db.raresColors and db.raresColors[zone.key] then
        local c = db.raresColors[zone.key]
        return c[1], c[2], c[3]
    end
    return zone.color[1], zone.color[2], zone.color[3]
end

local function SetZoneColor(zone, r, g, b)
    local db = MR.db.profile
    if not db.raresColors then db.raresColors = {} end
    db.raresColors[zone.key] = { r, g, b }
end

local function ResetZoneColor(zone)
    local db = MR.db.profile
    if db.raresColors then db.raresColors[zone.key] = nil end
end

local OUTER_PAD  = 8
local SCROLL_INSET = 19
local DEFAULT_W  = 420
local DEFAULT_H  = 232
local DEFAULT_FONT_SIZE = 11
local MIN_W      = 160
local MAX_W      = 600
local MIN_H      = 150
local MAX_H      = 800
local TITLE_H    = 24
local ZONE_PICKER_H = 20
local PROGRESS_H = 18
local CONTROL_H  = 20
local CONTROL_GAP = 4
local COMPACT_W  = 230
local ZONE_HDR_H = 26
local BAR_H      = 4
local DOT_SIZE   = 8
local COLS       = 2
local COLUMN_GAP = 4
local TEXT_COLOR = { 0.92, 0.94, 0.96 }
local MUTED = { 0.70, 0.74, 0.80 }
local FILTERS = {
    { key = "all", label = L["Config_TooltipAllCharacters"] },
    { key = "remaining", label = L["Rares_FilterRemaining"] },
    { key = "completed", label = L["Rares_FilterCompleted"] },
}

local function GetColumnCount(width, fontSize)
    return width >= math.max(300, COLS * (fontSize * 11 + 21)) and COLS or 1
end

local function GetRaresAccent()
    return ns.ResolveThemeColor(0.25, 0.78, 0.68)
end

local function SetRareRowVisual(row, status, ever, alpha, hover)
    local dot = row._dot
    local theme = ns.GetInterfaceTheme()
    local completedToday = status == "today"
    local completedWeek = status == "week"
    if completedToday then
        row:SetBackdropColor(0.075, 0.19, 0.135, (hover and 0.98 or 0.82) * alpha)
        dot:SetBackdropColor(0.10, 0.55, 0.28, 1)
        dot:SetBackdropBorderColor(0.22, 0.95, 0.55, 1)
    elseif completedWeek then
        row:SetBackdropColor(0.17, 0.12, 0.065, (hover and 0.92 or 0.60) * alpha)
        dot:SetBackdropColor(0.62, 0.38, 0.08, 1)
        dot:SetBackdropBorderColor(0.95, 0.70, 0.18, 1)
    else
        local tint = theme and (hover and theme.headerColor or theme.contentTint)
        local r, g, b = 0.12, 0.18, 0.24
        if tint then r, g, b = unpack(tint) end
        row:SetBackdropColor(r, g, b, (hover and 0.81 or row._stripe and 0.33 or 0.09) * alpha)
        if ever then
            dot:SetBackdropColor(0.43, 0.34, 0.08, 1)
            dot:SetBackdropBorderColor(0.82, 0.64, 0.18, 1)
        else
            dot:SetBackdropColor(0.12, 0.13, 0.15, 1)
            dot:SetBackdropBorderColor(0.32, 0.35, 0.40, 1)
        end
    end
    local r, g, b = GetRaresAccent()
    row:SetBackdropBorderColor(r, g, b, hover and 0.50 * alpha or 0)
    row._lbl:SetTextColor(unpack(TEXT_COLOR))
end

local raresFrame
local raresCfgFrame
local raresFrameCache = {}
local collapsed   = {}
for _, zone in ipairs(ZONES) do collapsed[zone.key] = true end
local lastZoneKey = nil
local lastVisibleZoneMode = nil
local hoveredWarbandHit
local lastWarbandShiftState = false
local selectedZoneKey
local activeFilter = "all"
local searchText = ""
local searchQuery = ""

local BuildRaresFrame
local RefreshRaresFrame
local LayoutRaresFrame
local RenderRaresViewport
local PopulateRaresConfig

local RARES_UPDATE_INTERVAL = 0.05
local RARES_POLL_INTERVAL = 0.1

local function ApplyRaresFrameUpdater(frame)
    if not frame then return end

    frame.raresPollElapsed = 0
    frame.raresUpdateElapsed = 0
    frame:SetScript("OnUpdate", function(self, dt)
        dt = dt or 0

        self.raresUpdateElapsed = (self.raresUpdateElapsed or 0) + dt
        if self.raresUpdateElapsed < RARES_UPDATE_INTERVAL then return end
        dt = self.raresUpdateElapsed
        self.raresUpdateElapsed = 0

        if MR.db and MR.db.profile and MR.db.profile.raresShimmer then
            self.shimmerElapsed = (self.shimmerElapsed or 0) + dt
            local pulse = 0.06 + 0.04 * math.sin(self.shimmerElapsed * 2)
            for _, tex in ipairs(self.shimmerTextures or {}) do
                tex:SetAlpha(pulse)
            end
        end

        self.raresPollElapsed = (self.raresPollElapsed or 0) + dt
        if self.raresPollElapsed < RARES_POLL_INTERVAL then return end
        self.raresPollElapsed = 0

        if self.UpdatePanelHeaderVisibility then
            self:UpdatePanelHeaderVisibility(MR:IsCursorWithinBounds(self))
        end

        if hoveredWarbandHit then
            local shiftDown = IsShiftKeyDown()
            if shiftDown ~= lastWarbandShiftState then
                lastWarbandShiftState = shiftDown
                local onEnter = hoveredWarbandHit:GetScript("OnEnter")
                if onEnter then onEnter(hoveredWarbandHit) end
            end
        end
    end)
end

local function RefreshForeverRareZones()
    if not MR.isForever then return end
    local zones = ns.Forever.GetRareZones()
    if ZONES == zones then return end
    ZONES = zones
    wipe(ZONE_BY_KEY)
    rareTracker.SetZones(ZONES)
    for _, zone in ipairs(ZONES) do
        if collapsed[zone.key] == nil then collapsed[zone.key] = true end
        ZONE_BY_KEY[zone.key] = zone
    end
end

local function IsZoneEnabled(db, zone)
    return zone and not (db.raresHiddenZones and db.raresHiddenZones[zone.key])
end

local function GetVisibleZones()
    RefreshForeverRareZones()
    local db = MR.db and MR.db.profile or {}
    if selectedZoneKey then
        local zone = ZONE_BY_KEY[selectedZoneKey]
        if IsZoneEnabled(db, zone) then return { zone } end
        selectedZoneKey = nil
    end
    if not db.raresShowAllZones then
        local zone = ZONE_BY_KEY[GetCurrentZoneKey()]
        return IsZoneEnabled(db, zone) and { zone } or {}
    end
    local result = {}
    for _, zone in ipairs(ZONES) do
        if IsZoneEnabled(db, zone) then result[#result + 1] = zone end
    end
    return result
end

local function GetRareDisplayName(rare)
    return MR:GetLocalizedRareName(rare[6], rare[1])
end

function MR:OnLocalizedRareNamesChanged()
    if self.isForever then RefreshForeverRareZones() end
    if raresFrame and raresFrame:IsShown() then
        if self.isForever then
            self:RebuildRaresFrame()
        else
            LayoutRaresFrame(raresFrame)
        end
    end
end

local function GetRaresShellKey()
    return IsManagedHeaderBottom() and "bottom" or "top"
end

local function GetVisibleZonesKey(visible)
    local parts = {}
    for _, zone in ipairs(visible or GetVisibleZones()) do
        parts[#parts + 1] = zone.key
    end
    return table.concat(parts, ",")
end

local function GetRaresAlpha()
    local db = MR.db and MR.db.profile or {}
    return math.max(0, math.min(db.raresAlpha or 1.0, 1.0))
end

local function GetRareKillState(rare)
    local flagged = IsRareQuestCompleted(rare)
    if flagged then SyncRareKillRecord(rare[2]) end
    return GetRareTrackedKillStatus(rare) or (flagged and "today") or nil
end

local function UpdateRareRowVisual(hit, hover)
    local rare, zone = hit._rare, hit._zone
    if not (rare and zone) then return end
    local killStat = GetRareKillState(rare)
    local achieved = IsAchievementCriteriaCompleted(zone.achievId, hit._zoneIdx, rare)
    SetRareRowVisual(hit, killStat, achieved, GetRaresAlpha(), hover)
    return killStat, achieved
end

local function StyleZoneSection(data)
    local zone = data.zone
    local alpha = GetRaresAlpha()
    local cr, cg, cb = GetZoneColor(zone)
    data.header:SetBackdropColor(0.020 + cr * 0.040, 0.025 + cg * 0.040, 0.032 + cb * 0.040, 0.94 * alpha)
    data.header:SetBackdropBorderColor(cr * 0.34, cg * 0.34, cb * 0.34, 0.76 * alpha)
    data.count:SetTextColor(cr, cg, cb)
    data.barBg:SetBackdropColor(0.010, 0.012, 0.016, 0.82 * alpha)
    data.barFill:SetColorTexture(cr, cg, cb, 0.80)
    data.body:SetBackdropColor(0.012 + cr * 0.020, 0.016 + cg * 0.020, 0.022 + cb * 0.020, 0.66 * alpha)
    data.body:SetBackdropBorderColor(cr * 0.18, cg * 0.18, cb * 0.18, 0.42 * alpha)
end

local function CreateRareRow(body)
    local db = MR.db and MR.db.profile or {}
    local hit = CreateFrame("Button", nil, body, "BackdropTemplate")
    hit:SetBackdrop(MakeBackdrop())
    hit:EnableMouse(true)

    local dot = CreateFrame("Frame", nil, hit, "BackdropTemplate")
    dot:SetSize(DOT_SIZE, DOT_SIZE)
    dot:SetPoint("LEFT", hit, "LEFT", 5, 0)
    dot:SetBackdrop(MakeBackdrop())

    local lbl = hit:CreateFontString(nil, "OVERLAY")
    lbl:SetFont(ns.FONT_ROWS, db.raresFontSize or DEFAULT_FONT_SIZE, GetFontFlags())
    lbl:SetPoint("LEFT", dot, "RIGHT", 4, 0)
    lbl:SetPoint("RIGHT", hit, "RIGHT", -3, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetJustifyV("MIDDLE")
    lbl:SetWordWrap(false)

    hit._dot = dot
    hit._lbl = lbl

    hit:SetScript("OnEnter", function()
        local rare = hit._rare
        if not rare then return end
        hit._mrHover = true
        hoveredWarbandHit = hit
        lastWarbandShiftState = IsShiftKeyDown()
        local killStat, achieved = UpdateRareRowVisual(hit, true)
        ns.ShowTooltip(hit, {
            build = function(tooltip)
                tooltip:AddLine(GetRareDisplayName(rare), 1, 1, 1)
                if killStat == "today" then
                    tooltip:AddLine(L["Rares_Tooltip_KilledToday"], 0.20, 0.85, 0.45)
                elseif killStat == "week" then
                    tooltip:AddLine(L["Rares_Tooltip_KilledWeek"], 0.85, 0.65, 0.10)
                elseif achieved then
                    tooltip:AddLine(L["Rares_Tooltip_EverKilled"], 0.88, 0.70, 0.12)
                else
                    tooltip:AddLine(L["Rares_Tooltip_NotKilled"], 0.50, 0.50, 0.50)
                end
                if rare.spawnNote then
                    tooltip:AddLine(" ")
                    tooltip:AddLine(L[rare.spawnNote], 0.95, 0.82, 0.55, true)
                end
                AddWarbandRareTooltipLines(tooltip, rare)
                if MR.isForever then ns.Forever.AddRareLocationTooltip(tooltip, rare) end
                if rare[3] and rare[4] and rare[5] then
                    tooltip:AddLine(" ")
                    tooltip:AddLine(L["Gathering_ClickWaypoint"], 0.45, 0.85, 1)
                end
            end,
        })
    end)
    hit:SetScript("OnLeave", function()
        hit._mrHover = nil
        if hoveredWarbandHit == hit then hoveredWarbandHit = nil end
        UpdateRareRowVisual(hit, false)
        ns.HideOwnedTooltip(hit)
    end)
    hit:SetScript("OnMouseUp", function(_, button)
        local rare = hit._rare
        if button ~= "LeftButton" or not (rare and rare[3] and rare[4] and rare[5]) then return end

        local name = GetRareDisplayName(rare)
        local target = MR.isForever and ns.Forever.GetRareWaypoint(rare) or {
            label = name,
            waypointTitle = name,
            zone = rare[3],
            x = rare[4],
            y = rare[5],
        }
        if not target then return end
        local ok, source = MR:SetWaypoint(target)
        if ok then
            print(string.format(L["Waypoint_Set"], source, name, target.x, target.y))
            if MR.isForever then ns.Forever.AdvanceRareWaypoint(rare) end
        else
            print(L["Waypoint_Unavailable"])
        end
    end)

    return hit
end

local function GetRareVisibilityKey(zone, rare, index)
    local id = rare[6] and ("npc:" .. rare[6]) or (rare[2] and ("quest:" .. rare[2]) or ("row:" .. index))
    return zone.key .. ":" .. id
end

local function GetRareFilters(db)
    return db.raresShowFilters ~= false and activeFilter or "all",
        db.raresShowSearch ~= false and searchQuery or ""
end

local function MatchesRareFilters(rare, status, filter, query, hideKilled)
    if filter == "completed" and not status.weekly then return false end
    if filter == "remaining" and status.weekly then return false end
    if filter == "all" and hideKilled and status.killStatus == "today" then return false end
    if query == "" then return true end
    return string.find(GetRareDisplayName(rare):lower(), query, 1, true) ~= nil
end

local function ResetRareRow(hit)
    if hoveredWarbandHit == hit then
        hoveredWarbandHit = nil
        ns.HideOwnedTooltip(hit)
    end
    hit._rare = nil
    hit._zone = nil
    hit._zoneIdx = nil
    hit._mrHover = nil
    hit:Hide()
end

local function PopulateZoneRows(data, result)
    local body = data.body
    for i, zoneIndex in ipairs(result.indices) do
        local rare = data.zone.rares[zoneIndex]
        local hit = body.rowBtns[i]
        if not hit then
            hit = CreateRareRow(body)
            body.rowBtns[i] = hit
        elseif hit._mrHover and (hit._rare ~= rare or hit._zone ~= data.zone) then
            ResetRareRow(hit)
        end
        hit._rare = rare
        hit._zone = data.zone
        hit._zoneIdx = zoneIndex
        hit._lbl:SetText(GetRareDisplayName(rare))
        hit:Show()
    end

    for i = #result.indices + 1, #body.rowBtns do
        ResetRareRow(body.rowBtns[i])
    end
end

local ToggleZoneCollapsed

local function CreateZoneSection(f)
    local content = f._content
    local data = {}

    local zHdr = CreateFrame("Button", nil, content, "BackdropTemplate")
    zHdr:SetHeight(ZONE_HDR_H)
    zHdr:SetBackdrop(MakeBackdrop())
    ns.HookBackdropFrame(zHdr, "settingsSection")

    local arrow = zHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    arrow:SetPoint("LEFT", zHdr, "LEFT", 9, 1)

    local zName = zHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zName:SetPoint("LEFT", arrow, "RIGHT", 5, 0)
    zName:SetPoint("RIGHT", zHdr, "RIGHT", -50, 0)
    zName:SetTextColor(0.90, 0.92, 0.90)
    zName:SetJustifyH("LEFT")
    zName:SetWordWrap(false)

    local zCount = zHdr:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zCount:SetPoint("RIGHT", zHdr, "RIGHT", -9, 0)
    zCount:SetJustifyH("RIGHT")

    zHdr:SetScript("OnClick", function()
        if data.zone then ToggleZoneCollapsed(f, data.zone.key) end
    end)
    zHdr:SetScript("OnEnter", function()
        if not data.zone then return end
        local cr, cg, cb = GetZoneColor(data.zone)
        zHdr:SetBackdropColor(0.030 + cr * 0.070, 0.035 + cg * 0.070, 0.045 + cb * 0.070, 0.98)
        zHdr:SetBackdropBorderColor(cr * 0.68, cg * 0.68, cb * 0.68, 0.95)
    end)
    zHdr:SetScript("OnLeave", function()
        if not data.zone then return end
        local cr, cg, cb = GetZoneColor(data.zone)
        local alpha = GetRaresAlpha()
        zHdr:SetBackdropColor(0.020 + cr * 0.040, 0.025 + cg * 0.040, 0.032 + cb * 0.040, 0.94 * alpha)
        zHdr:SetBackdropBorderColor(cr * 0.34, cg * 0.34, cb * 0.34, 0.76 * alpha)
    end)

    local barBg = CreateFrame("Frame", nil, content, "BackdropTemplate")
    barBg:SetHeight(BAR_H)
    barBg:SetBackdrop(MakeBackdrop(false))

    local barFill = barBg:CreateTexture(nil, "ARTWORK")
    barFill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 0, 0)
    barFill:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 0, 0)
    barFill:SetWidth(1)

    local body = CreateFrame("Frame", nil, content, "BackdropTemplate")
    body:SetHeight(1)
    body:SetBackdrop(MakeBackdrop())
    ns.HookBackdropFrame(body, "content")
    body:Hide()
    body.rowBtns = {}

    data.header = zHdr
    data.arrow = arrow
    data.name = zName
    data.count = zCount
    data.barFill = barFill
    data.barBg = barBg
    data.body = body

    return data
end

local function ResetZoneRows(data)
    local body = data.body
    for _, hit in ipairs(body.rowBtns) do ResetRareRow(hit) end
end

local function ReleaseZoneSection(frame, key, data)
    ResetZoneRows(data)
    data.zone = nil
    data.header:Hide()
    data.barBg:Hide()
    data.body:Hide()
    frame.zoneData[key] = nil
    frame.zonePool[#frame.zonePool + 1] = data
end

local function GetSelectedZoneOption()
    local db = MR.db and MR.db.profile or {}
    return selectedZoneKey or (db.raresShowAllZones and "all" or "current")
end

local function GetZoneOptions()
    local db = MR.db and MR.db.profile or {}
    local current = ZONE_BY_KEY[GetCurrentZoneKey()]
    local options = {
        { key = "current", label = L["Rares_CurrentZone"],
            selectedLabel = IsZoneEnabled(db, current) and GetZoneDisplayName(current) or nil },
        { key = "all", label = L["Config_RaresShowAllZones"] },
    }
    for _, zone in ipairs(ZONES) do
        if IsZoneEnabled(db, zone) then
            options[#options + 1] = { key = zone.key, label = GetZoneDisplayName(zone, true) }
        end
    end
    return options
end

local function ApplyRaresZones(f)
    local visible = GetVisibleZones()
    local zonesKey = GetVisibleZonesKey(visible)
    if f.zonesKey ~= zonesKey then
        wipe(f.filterCollapsed)
        f._scroll:SetVerticalScroll(0)
    end
    f.visibleZones = visible
    f.zonesKey = zonesKey
    f.zoneDropdown:Update()
    LayoutRaresFrame(f)
end

local function IsFilteringRares(db)
    local filter, query = GetRareFilters(db)
    return query ~= "" or filter ~= "all"
end

ToggleZoneCollapsed = function(f, zoneKey)
    local db = MR.db and MR.db.profile or {}
    if IsFilteringRares(db) then
        f.filterCollapsed[zoneKey] = not f.filterCollapsed[zoneKey]
    else
        collapsed[zoneKey] = not collapsed[zoneKey]
        if MR.db then
            if not MR.db.profile.raresCollapsed then MR.db.profile.raresCollapsed = {} end
            MR.db.profile.raresCollapsed[zoneKey] = collapsed[zoneKey]
        end
    end
    LayoutRaresFrame(f, true)
end

local function ApplyRaresWindowColor(f)
    local alpha = GetRaresAlpha()
    f:SetBackdropColor(0.018, 0.024, 0.034, 0.97 * alpha)
    f:SetBackdropBorderColor(0.13, 0.28, 0.34, alpha)
    f.topAccent:SetAlpha(alpha * 0.85)
    local r, g, b = unpack(ns.COLORS.titlebar)
    f.titleBar:SetBackdropColor(r, g, b, 0.92 * alpha)
end

local function RefreshRaresFilterButton(button)
    local selected = activeFilter == button.filterKey
    local hovered = button:IsMouseOver()
    local alpha = GetRaresAlpha()
    local theme = ns.GetInterfaceTheme()
    local r, g, b = GetRaresAccent()
    if theme then
        local fill = (selected or hovered) and theme.headerColor or theme.contentTint
        local border = selected and theme.selectedCardBorder or theme.contentBorder
        button:SetBackdropColor(fill[1], fill[2], fill[3], 0.94 * alpha)
        button:SetBackdropBorderColor(border[1], border[2], border[3], alpha)
    elseif selected or hovered then
        button:SetBackdropColor(0.026 + r * 0.13, 0.040 + g * 0.13, 0.052 + b * 0.13, 0.95 * alpha)
        button:SetBackdropBorderColor(r, g, b, (selected and 0.86 or 0.54) * alpha)
    else
        button:SetBackdropColor(0.025, 0.042, 0.062, 0.90 * alpha)
        button:SetBackdropBorderColor(0.15, 0.29, 0.34, alpha)
    end
    button.label:SetTextColor(unpack(selected and TEXT_COLOR or MUTED))
end

local function ResetRareListLayout(frame)
    wipe(frame.filterCollapsed)
    frame._scroll:SetVerticalScroll(0)
    LayoutRaresFrame(frame)
end

local function CreateRaresControls(f, titleBar, headerBottom)
    local controls = CreateFrame("Frame", nil, f)
    if headerBottom then
        controls:SetPoint("TOPLEFT", f, "TOPLEFT", OUTER_PAD, -5)
        controls:SetPoint("TOPRIGHT", f, "TOPRIGHT", -OUTER_PAD, -5)
    else
        controls:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", OUTER_PAD, -5)
        controls:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT", -OUTER_PAD, -5)
    end
    f.controls = controls

    local progress = CreateFrame("Frame", nil, controls)
    progress:SetHeight(PROGRESS_H)
    f.progressRow = progress

    local progressText = progress:CreateFontString(nil, "OVERLAY")
    progressText:SetPoint("LEFT", progress, "LEFT", 0, 0)
    progressText:SetTextColor(unpack(TEXT_COLOR))
    f.progressText = progressText

    local progressBar = CreateFrame("StatusBar", nil, progress, "BackdropTemplate")
    progressBar:SetPoint("RIGHT", progress, "RIGHT", 0, 0)
    progressBar:SetPoint("LEFT", progressText, "RIGHT", 9, 0)
    progressBar:SetHeight(6)
    progressBar:SetBackdrop(MakeBackdrop())
    progressBar:SetStatusBarTexture(ns.GetDefaultBackgroundTexture())
    progressBar:SetMinMaxValues(0, 1)
    progressBar:SetValue(0)
    f.progressBar = progressBar

    local shimmer = progressBar:CreateTexture(nil, "OVERLAY")
    shimmer:SetAllPoints(progressBar:GetStatusBarTexture())
    shimmer:SetColorTexture(1, 1, 1, 1)
    shimmer:SetAlpha(0)
    f.shimmerTextures = { shimmer }

    local searchBox = CreateFrame("Frame", nil, controls, "BackdropTemplate")
    searchBox:SetHeight(CONTROL_H)
    searchBox:SetBackdrop(MakeBackdrop())
    f.searchBox = searchBox

    local searchIcon = searchBox:CreateTexture(nil, "ARTWORK")
    searchIcon:SetSize(11, 11)
    searchIcon:SetPoint("LEFT", searchBox, "LEFT", 5, 0)
    searchIcon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    ns.RegisterThemedVertexTexture(searchIcon, 0.25, 0.78, 0.68)

    local input = CreateFrame("EditBox", nil, searchBox)
    input:SetPoint("LEFT", searchIcon, "RIGHT", 4, 0)
    input:SetPoint("RIGHT", searchBox, "RIGHT", -19, 0)
    input:SetHeight(CONTROL_H - 4)
    input:SetAutoFocus(false)
    input:SetMaxLetters(80)
    input:SetTextColor(unpack(TEXT_COLOR))
    f.searchInput = input

    local placeholder = searchBox:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    placeholder:SetPoint("LEFT", input, "LEFT", 0, 0)
    placeholder:SetPoint("RIGHT", searchBox, "RIGHT", -4, 0)
    placeholder:SetJustifyH("LEFT")
    placeholder:SetWordWrap(false)
    placeholder:SetText(L["Rares_Search"])
    placeholder:SetTextColor(unpack(MUTED))
    f.searchPlaceholder = placeholder

    local clear = ns.HeaderButton(searchBox, {
        size = 14,
        text = "x",
        color = MUTED,
        onClick = function()
            input:SetText("")
            input:ClearFocus()
        end,
    })
    clear:SetPoint("RIGHT", searchBox, "RIGHT", -3, 0)
    f.clearSearch = clear

    local function RefreshSearchFocus()
        local alpha = GetRaresAlpha()
        local theme = ns.GetInterfaceTheme()
        local r, g, b = 0.026, 0.040, 0.054
        if theme then r, g, b = unpack(theme.contentTint) end
        searchBox:SetBackdropColor(r, g, b, 0.98 * alpha)
        if input:HasFocus() then
            r, g, b = GetRaresAccent()
        elseif theme then
            r, g, b = unpack(theme.contentBorder)
        else
            r, g, b = 0.15, 0.29, 0.34
        end
        searchBox:SetBackdropBorderColor(r, g, b, alpha)
    end

    searchBox:EnableMouse(true)
    searchBox:SetScript("OnMouseDown", function() input:SetFocus() end)
    input:SetScript("OnEditFocusGained", RefreshSearchFocus)
    input:SetScript("OnEditFocusLost", RefreshSearchFocus)
    input:SetScript("OnHide", function(self) self:ClearFocus() end)
    input:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    input:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    input:SetScript("OnTextChanged", function(self)
        searchText = self:GetText()
        placeholder:SetShown(searchText == "")
        clear:SetShown(searchText ~= "")
        local query = searchText:match("^%s*(.-)%s*$"):lower()
        if searchQuery == query then return end
        searchQuery = query
        ResetRareListLayout(f)
    end)
    f.RefreshSearchFocus = RefreshSearchFocus
    ns.HookBackdropFrame(searchBox, "inset")
    ns.RegisterThemedState(searchBox, RefreshSearchFocus)

    local function SelectFilter(key)
        input:ClearFocus()
        if activeFilter == key then return end
        activeFilter = key
        ResetRareListLayout(f)
    end

    f.filterDropdown = ns.CreateDropdown(controls, {
        height = CONTROL_H,
        maxHeight = CONTROL_H,
        labelInset = 5,
        labelRightInset = -15,
        caretInset = -5,
        textYOffset = 0,
        showClippedLabel = true,
        alpha = GetRaresAlpha,
        fontSize = function() return f.controlFontSize or DEFAULT_FONT_SIZE end,
        getSelected = function() return activeFilter end,
        getOptions = function() return FILTERS end,
        onSelect = SelectFilter,
    })
    f.filterDropdown:Hide()

    local filters = CreateFrame("Frame", nil, controls)
    filters:SetHeight(CONTROL_H)
    f.filters = filters
    f.filterButtons = {}
    f.filterButtonWidths = {}
    for index, filter in ipairs(FILTERS) do
        local button = CreateFrame("Button", nil, filters, "BackdropTemplate")
        button:SetHeight(CONTROL_H)
        button:SetBackdrop(MakeBackdrop())
        button.filterKey = filter.key
        local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("LEFT", button, "LEFT", 2, 0)
        label:SetPoint("RIGHT", button, "RIGHT", -2, 0)
        label:SetWordWrap(false)
        label:SetText(filter.label)
        button.label = label
        button:SetScript("OnEnter", RefreshRaresFilterButton)
        button:SetScript("OnLeave", RefreshRaresFilterButton)
        button:SetScript("OnClick", function() SelectFilter(button.filterKey) end)
        ns.RegisterThemedState(button, RefreshRaresFilterButton)
        f.filterButtons[index] = button
    end
end

local function RebuildRaresFrame()
    MR._raresWindowRebuildCount = (MR._raresWindowRebuildCount or 0) + 1
    if MR.NoteRefreshSource then MR:NoteRefreshSource("Rares:Rebuild", true) end
    RefreshFonts()
    local wasShown = raresFrame and raresFrame:IsShown()
    if MR.db and MR.db.profile.raresCollapsed then
        for k, v in pairs(MR.db.profile.raresCollapsed) do collapsed[k] = v end
    end

    local shellKey = GetRaresShellKey()
    if raresFrame and raresFrame.layoutKey ~= shellKey then
        raresFrameCache[raresFrame.layoutKey] = raresFrame
        raresFrame:Hide()
        raresFrame = nil
    end
    if not raresFrame then
        raresFrame = raresFrameCache[shellKey]
        if not raresFrame then
            raresFrame = BuildRaresFrame()
            raresFrameCache[shellKey] = raresFrame
        end
    end

    ApplyRaresWindowColor(raresFrame)

    RestoreManagedFramePos(raresFrame, "raresPos", 580, 0)
    MR.raresFrame = raresFrame
    if wasShown then
        raresFrame:Show()
    end
    raresFrame:SetScale((MR.db and MR.db.profile.raresScale) or 1.0)
    ApplyRaresZones(raresFrame)
    RefreshRaresFrame()
end

BuildRaresFrame = function()
    MR._raresWindowBuildCount = (MR._raresWindowBuildCount or 0) + 1
    if MR.NoteRefreshSource then MR:NoteRefreshSource("Rares:Build", true) end
    RefreshFonts()
    local db         = MR.db and MR.db.profile or {}
    local W          = math.max(MIN_W, db.raresWidth or DEFAULT_W)
    local H          = db.raresHeight or DEFAULT_H
    local minimized  = db.raresMinimized or false
    local headerBottom = IsManagedHeaderBottom()

    local function ApplyFrameHeight(frame, targetHeight)
        AnimateManagedFrameHeight(frame, targetHeight, function(self)
            ApplyRaresFrameUpdater(self)
        end)
    end

    local f = StyledFrame(UIParent, nil, "MEDIUM", 10)
    MR:RegisterPriorityFrame(f)
    f.layoutKey = GetRaresShellKey()
    f:SetSize(W, minimized and TITLE_H or H)
    RestoreManagedFramePos(f, "raresPos", 580, 0)
    f.topAccent = TopAccent(f, 0.25, 0.78, 0.68)

    local titleBar = TitleBar(f, TITLE_H)
    ns.HookBackdropFrame(titleBar, "trackerTitle")
    f.titleBar = titleBar
    ns.RegisterThemedState(f, ApplyRaresWindowColor)
    titleBar:SetClipsChildren(true)
    titleBar:ClearAllPoints()
    if headerBottom then
        titleBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
        titleBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    else
        titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    end
    titleBar:SetScript("OnDragStart", function() if not db.raresLocked then f:StartMoving() end end)
    titleBar:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        SaveManagedFramePos(f, "raresPos", headerBottom and "bottom" or "top")
    end)
    if MR.ApplyPanelHeaderAutoHide then MR:ApplyPanelHeaderAutoHide(f, titleBar) end

    local closeBtn = CloseButton(titleBar, function()
        f:Hide()
        if raresCfgFrame then raresCfgFrame:Hide() end
        if MR.SetManagedWindowOpen then MR:SetManagedWindowOpen("raresOpen", false) end
    end)

    local gearBtn = HeaderIconButton(
        titleBar,
        "Interface\\Buttons\\UI-OptionsButton",
        {0.85, 0.65, 0.20},
        {1, 1, 1},
        L["Rares_OptionsTitle"],
        function() MR:ToggleRaresConfig() end
    )

    local ApplyMinimized

    local function UpdateMinBtn()
        return (MR.db and MR.db.profile.raresMinimized) and "+" or "-"
    end
    local minBtn = HeaderToggleButton(titleBar, UpdateMinBtn, L["UI_Collapse"], function()
        local isMin = not (MR.db and MR.db.profile.raresMinimized)
        ApplyMinimized(isMin)
    end)
    minBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)
    gearBtn:SetPoint("RIGHT", minBtn, "LEFT", -3, 0)
    UpdateMinBtn()

    local titleTxt = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.titleText = titleTxt
    titleTxt:SetJustifyH("LEFT")
    titleTxt:SetWordWrap(false)
    titleTxt:SetText(L["Forever_Rares"])
    ns.RegisterThemedFontString(titleTxt, 0.85, 0.90, 0.89)

    local zoneDropdown = ns.CreateDropdown(titleBar, {
        height = 18,
        heightPadding = 6,
        maxHeight = ZONE_PICKER_H,
        labelInset = 6,
        labelRightInset = -16,
        caretInset = -5,
        textYOffset = 0,
        showClippedLabel = true,
        alpha = GetRaresAlpha,
        fontSize = function() return math.max(9, math.min(13, db.raresFontSize or DEFAULT_FONT_SIZE)) end,
        getSelected = GetSelectedZoneOption,
        getOptions = GetZoneOptions,
        onSelect = function(key)
            f.searchInput:ClearFocus()
            if key == GetSelectedZoneOption() then return end
            selectedZoneKey = key ~= "current" and key ~= "all" and key or nil
            if not selectedZoneKey then
                db.raresShowAllZones = key == "all"
                lastVisibleZoneMode = db.raresShowAllZones and "all" or GetCurrentZoneKey()
            end
            ApplyRaresZones(f)
            if raresCfgFrame and raresCfgFrame:IsShown() then PopulateRaresConfig(raresCfgFrame) end
        end,
    })
    f.zoneDropdown = zoneDropdown
    CreateRaresControls(f, titleBar, headerBottom)

    ApplyMinimized = function(isMin)
        if MR.db then MR.db.profile.raresMinimized = isMin end
        if minBtn.RefreshLabel then minBtn:RefreshLabel() end
        f.controls:SetShown(not isMin)
        if isMin then
            if f._scroll      then f._scroll:Hide()   end
            if f._track       then f._track:Hide()    end
            if f._thumb       then f._thumb:Hide()    end
            if f._dragger     then f._dragger:Hide()   end
            SyncManagedFramePos(f, "raresPos", headerBottom and "bottom" or "top")
            ApplyFrameHeight(f, TITLE_H)
        else
            SyncManagedFramePos(f, "raresPos", headerBottom and "bottom" or "top")
            if f._scroll  then f._scroll:Show()  end
            if f._track   then f._track:Show()   end
            if f._dragger then f._dragger:Show()  end
            ApplyFrameHeight(f, f.expandedHeight or DEFAULT_H)
            if f.UpdateScrollBar then f.UpdateScrollBar() end
        end
    end
    f.ApplyMinimized = ApplyMinimized

    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", f.controls, "BOTTOMLEFT", 0, -6)
    if headerBottom then
        scroll:SetPoint("BOTTOMRIGHT", titleBar, "TOPRIGHT", -11, 5)
    else
        scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -11, 8)
    end
    f._scroll = scroll

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(W - SCROLL_INSET, 1)
    f._content = content

    local track = CreateFrame("Frame", nil, f)
    track:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 1, 0)
    track:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 1, 0)
    track:SetWidth(5)
    f._track = track

    local UpdateScrollBar, thumb = ns.AttachScrollList(scroll, content, track, {
        hideTrack = true,
        trackColor = { 0.08, 0.15, 0.19, 0.56 },
        thumbColor = { 0.25, 0.78, 0.68, 0.78 },
    })
    f._thumb = thumb
    f.UpdateScrollBar = UpdateScrollBar

    f.shimmerElapsed = 0
    ApplyRaresFrameUpdater(f)

    f.zoneData = {}
    f.zonePool = {}
    f.zoneLayouts = {}
    f.zoneLayoutsByKey = {}
    f.zoneResults = {}
    f.filterCollapsed = {}
    f.visibleZones = {}

    local emptyText = content:CreateFontString(nil, "OVERLAY")
    emptyText:SetPoint("TOPLEFT", content, "TOPLEFT", 3, -11)
    emptyText:SetPoint("TOPRIGHT", content, "TOPRIGHT", -3, -11)
    emptyText:SetTextColor(unpack(MUTED))
    emptyText:SetWordWrap(true)
    emptyText:Hide()
    f.emptyText = emptyText
    scroll:HookScript("OnVerticalScroll", function() RenderRaresViewport(f) end)
    scroll:HookScript("OnSizeChanged", function() RenderRaresViewport(f) end)
    scroll:HookScript("OnShow", function() RenderRaresViewport(f) end)
    content:SetHeight(1)

    local dragger = CreateFrame("Frame", nil, f)
    dragger:SetSize(12, 12)
    dragger:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    dragger:SetFrameLevel(f:GetFrameLevel() + 10)
    dragger:EnableMouse(true)
    f._dragger = dragger

    local dTex = dragger:CreateTexture(nil, "OVERLAY")
    dTex:SetAllPoints()
    dTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    dragger:SetScript("OnEnter", function()
        if not db.raresLocked then
            dTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
        end
    end)
    dragger:SetScript("OnLeave", function()
        dTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    end)

    local dragStartW, dragStartH, dragStartX, dragStartY
    local function UpdateRaresResize()
        if not dragger._dragging then
            dragger:SetScript("OnUpdate", nil)
            return
        end
        local cx, cy = GetCursorPosition()
        local scale  = f:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale
        local width = math.max(MIN_W, math.min(MAX_W, math.floor(dragStartW + cx - dragStartX)))
        local height = math.max(MIN_H, math.min(MAX_H, math.floor(dragStartH + dragStartY - cy)))
        if dragger._lastWidth == width and dragger._lastHeight == height then return end
        dragger._lastWidth, dragger._lastHeight = width, height
        LayoutRaresFrame(f, true, width, height)
    end
    dragger:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and not db.raresLocked then
            dragStartW  = f:GetWidth()
            dragStartH  = f:GetHeight()
            local scale = f:GetEffectiveScale()
            dragStartX, dragStartY = GetCursorPosition()
            dragStartX = dragStartX / scale
            dragStartY = dragStartY / scale
            dragger._lastWidth, dragger._lastHeight = dragStartW, dragStartH
            dragger._dragging = true
            dragger:SetScript("OnUpdate", UpdateRaresResize)
        end
    end)
    dragger:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and dragger._dragging then
            dragger._dragging = false
            dragger:SetScript("OnUpdate", nil)
            local newW = math.max(MIN_W, math.min(MAX_W, math.floor(f:GetWidth())))
            local newH = math.max(MIN_H, math.min(MAX_H, math.floor(f:GetHeight())))
            if MR.db then
                MR.db.profile.raresWidth  = newW
                MR.db.profile.raresHeight = newH
            end
            LayoutRaresFrame(f)
        end
    end)
    dragger:SetScript("OnHide", function()
        dragger._dragging = false
        dragger:SetScript("OnUpdate", nil)
    end)

    if minimized then
        f.controls:Hide()
        scroll:Hide()
        track:Hide()
        thumb:Hide()
        dragger:Hide()
        f:SetHeight(TITLE_H)
    end

    f:SetMovable(not db.raresLocked)
    f:Hide()
    return f
end

local function RefreshZoneSection(data, layout)
    local result = layout.result
    local done, total = result.done, result.total
    data.count:SetText(string.format("%d/%d", done, total))
    local barW = data.barBg:GetWidth()
    data.barFill:SetShown(done > 0)
    if done > 0 and barW > 0 then
        data.barFill:SetWidth(math.max(1, barW * done / total))
    end
    if not layout.open then return end

    local alpha = GetRaresAlpha()
    for index, zoneIndex in ipairs(result.indices) do
        local hit = data.body.rowBtns[index]
        local status = result.status[zoneIndex]
        SetRareRowVisual(hit, status.killStatus, status.ever, alpha, hit._mrHover)
    end
end

local function RefreshRaresProgress(frame)
    if not frame.progressRow:IsShown() then return end
    local done, total = frame.raresDone, frame.raresTotal
    local progress = frame.progressBar
    frame.progressText:SetText(string.format(L["Rares_WeeklyProgress"], done, total))
    if frame.compact or frame.progressText:GetStringWidth() > frame.controls:GetWidth() - 55 then
        frame.progressText:SetText(string.format("%d/%d", done, total))
    end
    progress:SetMinMaxValues(0, math.max(1, total))
    progress:SetValue(done)
    frame.shimmerTextures[1]:SetShown(done > 0)
end

local function UpdateRareResults(frame)
    local db = MR.db and MR.db.profile or {}
    local filter, query = GetRareFilters(db)
    local hidden = db.raresHiddenEntries
    if hidden and not next(hidden) then hidden = nil end
    local results = frame.zoneResults
    local done, total, matches = 0, 0, 0
    local changed = #results ~= #frame.visibleZones
    for zoneIndex, zone in ipairs(frame.visibleZones) do
        local result = results[zoneIndex] or { indices = {} }
        if result.zone ~= zone then changed = true end
        result.zone = zone
        result.done, result.total, result.status = GetZoneStatus(zone)
        local indices, count = result.indices, 0
        for index, rare in ipairs(zone.rares) do
            if not (hidden and hidden[GetRareVisibilityKey(zone, rare, index)])
                and MatchesRareFilters(rare, result.status[index], filter, query, db.raresHideKilled) then
                count = count + 1
                if indices[count] ~= index then changed = true end
                indices[count] = index
            end
        end
        if #indices ~= count then changed = true end
        for index = #indices, count + 1, -1 do indices[index] = nil end
        results[zoneIndex] = result
        done = done + result.done
        total = total + result.total
        matches = matches + count
    end
    for index = #results, #frame.visibleZones + 1, -1 do results[index] = nil end
    frame.raresDone, frame.raresTotal, frame.matchCount = done, total, matches
    return changed
end

RefreshRaresFrame = function()
    if not raresFrame or not raresFrame:IsShown() then return end
    MR._raresWindowRefreshCount = (MR._raresWindowRefreshCount or 0) + 1
    if MR.NoteRefreshSource then MR:NoteRefreshSource("Rares:Refresh", true) end

    if UpdateRareResults(raresFrame) then
        LayoutRaresFrame(raresFrame, true)
        return
    end
    RefreshRaresProgress(raresFrame)
    if not raresFrame._scroll:IsShown() then return end
    for key, data in pairs(raresFrame.zoneData) do
        RefreshZoneSection(data, raresFrame.zoneLayoutsByKey[key])
    end
end


local function BuildRaresConfigFrame()
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    f:SetWidth(268)
    MR:RegisterPriorityFrame(f)
    f:SetFrameLevel(20)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:SetBackdrop(MakeBackdrop())
    if ns.HookBackdropFrame then ns.HookBackdropFrame(f) end
    f:SetBackdropColor(0.018, 0.024, 0.034, 0.98)
    f:SetBackdropBorderColor(0.13, 0.28, 0.34, 1)
    f:Hide()

    if ns.RegisterThemedTexture then
        ns.RegisterThemedTexture(TopAccent(f, ns.ResolveThemeColor(0.25, 0.78, 0.68)), 0.25, 0.78, 0.68)
    else
        TopAccent(f, ns.ResolveThemeColor(0.25, 0.78, 0.68))
    end

    local tbar = TitleBar(f, 22)
    tbar:SetBackdropColor(0.026, 0.040, 0.052, 1)
    tbar:SetScript("OnDragStart", function() f:StartMoving() end)
    tbar:SetScript("OnDragStop",  function() f:StopMovingOrSizing() end)

    local ttitle = tbar:CreateFontString(nil, "OVERLAY")
    ttitle:SetFont(ns.FONT_HEADERS, 10, GetFontFlags())
    ttitle:SetText(L["Rares_OptionsTitle"])
    ttitle:SetPoint("LEFT", tbar, "LEFT", 8, 0)
    ns.RegisterThemedFontString(ttitle, 0.85, 0.90, 0.89)

    CloseButton(tbar, function() f:Hide() end)
    f.body = nil
    return f
end

PopulateRaresConfig = function(f)
    RefreshForeverRareZones()
    RefreshFonts()
    local keepLeft, keepTop
    if f.IsShown and f:IsShown() and MR.CaptureFrameScreenPosition then
        keepLeft, keepTop = MR:CaptureFrameScreenPosition(f)
    end

    if f.zoneScroll then
        f.zoneScrollOffset = f.zoneScroll:GetVerticalScroll()
        f.zoneScroll = nil
    end

    if f.body then
        if MR.ReleaseFrameTree then
            MR:ReleaseFrameTree(f.body)
        else
            f.body:EnableMouse(false)
            f.body:Hide()
            f.body:SetParent(nil)
        end
        f.body = nil
    end

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT",  f, "TOPLEFT",  0, 0)
    body:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    f.body = body

    local db   = MR.db.profile
    local yOff = -28
    local P    = 8
    local contentW = (f:GetWidth() or 224) - (P * 2)
    local activePage = MR._raresCfgPage or "display"

    local cfgFs = (ns.GetFontSize and ns.GetFontSize()) or (MR.db and MR.db.profile and MR.db.profile.fontSize) or 9

    if activePage ~= "display" and activePage ~= "zones" and activePage ~= "reset" then
        activePage = "display"
        MR._raresCfgPage = activePage
    end

    local function Gap(h)      yOff = OptionsGap(body, yOff, h) end
    local function Divider()   yOff = OptionsDivider(body, yOff, P) end
    local function SecLabel(t) yOff = OptionsSectionLabel(body, yOff, t, P, cfgFs) end
    local function Check(lbl, get, set, r, g, b)
        yOff = OptionsCheckbox(body, yOff, lbl, get, set,
            r or 0.78, g or 0.78, b or 0.88, P,
            function() PopulateRaresConfig(f) end, cfgFs)
    end
    local function Slider(lbl, mn, mx, st, get, set, r, g, b, disabled)
        yOff = OptionsSlider(body, yOff, lbl, mn, mx, st, get, set, r, g, b, P, disabled, cfgFs)
    end
    local function Btn(lbl, fn) yOff = OptionsBtn(body, yOff, lbl, fn, math.max(184, contentW), P, cfgFs) end

    do
        local tabs = {
            { key = "display", label = L["Config_TabLayout"] or "Layout" },
            { key = "zones", label = L["Rares_TabZones"] },
            { key = "reset", label = L["Config_TabReset"] or "Reset" },
        }
        local tabW = math.floor((contentW - 4) / #tabs)
        for i, tab in ipairs(tabs) do
            local btn = CreateFrame("Button", nil, body, "BackdropTemplate")
            btn:SetSize(tabW, 18)
            btn:SetPoint("TOPLEFT", body, "TOPLEFT", P + (i - 1) * (tabW + 2), yOff)
            btn:SetBackdrop(MakeBackdrop())
            local isActive = activePage == tab.key
            btn._mrControlActive = isActive
            ns.HookBackdropFrame(btn, "control")
            btn:SetBackdropColor(isActive and 0.11 or 0.05, isActive and 0.24 or 0.09, isActive and 0.23 or 0.15, 1)
            btn:SetBackdropBorderColor(isActive and 0.22 or 0.16, isActive and 0.82 or 0.28, isActive and 0.70 or 0.36, 1)

            local lbl = btn:CreateFontString(nil, "OVERLAY")
            lbl:SetFont(ns.FONT_ROWS, cfgFs, GetFontFlags())
            lbl:SetPoint("CENTER")
            lbl:SetText(tab.label)
            lbl:SetTextColor(isActive and 0.85 or 0.62, isActive and 1.0 or 0.75, isActive and 0.92 or 0.70)

            btn:SetScript("OnClick", function()
                MR._raresCfgPage = tab.key
                PopulateRaresConfig(f)
            end)
            btn:SetScript("OnEnter", function()
                if activePage ~= tab.key then
                    btn:SetBackdropColor(0.08, 0.18, 0.24, 1)
                    btn:SetBackdropBorderColor(0.24, 0.74, 0.68, 1)
                    lbl:SetTextColor(0.90, 0.98, 0.96)
                end
            end)
            btn:SetScript("OnLeave", function()
                local selected = (MR._raresCfgPage or "display") == tab.key
                btn:SetBackdropColor(selected and 0.11 or 0.05, selected and 0.24 or 0.09, selected and 0.23 or 0.15, 1)
                btn:SetBackdropBorderColor(selected and 0.22 or 0.16, selected and 0.82 or 0.28, selected and 0.70 or 0.36, 1)
                lbl:SetTextColor(selected and 0.85 or 0.62, selected and 1.0 or 0.75, selected and 0.92 or 0.70)
            end)
        end
        yOff = yOff - 26
    end

    if activePage == "display" then
        SecLabel(L["Config_Display"])
        Check(L["Config_LockPosition"],
            function() return db.raresLocked end,
            function(v)
                db.raresLocked = v
                if raresFrame then raresFrame:SetMovable(not v) end
            end)
        Check(L["Config_ShimmerAnim"],
            function() return db.raresShimmer ~= false end,
            function(v)
                db.raresShimmer = v
                if raresFrame then
                    if not v and raresFrame.shimmerTextures then
                        for _, tex in ipairs(raresFrame.shimmerTextures) do tex:SetAlpha(0) end
                    end
                    ApplyRaresFrameUpdater(raresFrame)
                end
            end)
        Check(L["Config_HideKilled"],
            function() return db.raresHideKilled end,
            function(v) db.raresHideKilled = v; RebuildRaresFrame() end)
        Check(L["Config_RaresUnitTooltip"],
            function() return db.raresUnitTooltip ~= false end,
            function(v) db.raresUnitTooltip = v and true or false end)
        Check(L["Config_RaresShowAllZones"],
            function() return db.raresShowAllZones end,
            function(v)
                selectedZoneKey = nil
                db.raresShowAllZones = v
                lastVisibleZoneMode = v and "all" or GetCurrentZoneKey()
                RebuildRaresFrame()
            end)

        local controls = {
            { "raresShowSearch", "Config_RaresShowSearch" },
            { "raresShowFilters", "Config_RaresShowFilters" },
            { "raresShowProgress", "Config_RaresShowProgress" },
        }
        for _, control in ipairs(controls) do
            local key = control[1]
            Check(L[control[2]],
                function() return db[key] ~= false end,
                function(v)
                    db[key] = v
                    LayoutRaresFrame(raresFrame)
                end)
        end

        Gap(4); Divider()
        Slider(L["WIDTH"], MIN_W, MAX_W, 10,
            function() return db.raresWidth or DEFAULT_W end,
            function(v)
                db.raresWidth = math.floor(v / 10) * 10
                LayoutRaresFrame(raresFrame)
            end,
            0.25, 0.78, 0.68)
        Slider(L["HEIGHT"], MIN_H, MAX_H, 10,
            function() return db.raresHeight or DEFAULT_H end,
            function(v)
                db.raresHeight = math.floor(v / 10) * 10
                LayoutRaresFrame(raresFrame)
            end,
            0.16, 0.75, 0.78)
        local syncFs = MR.db.profile.syncWindowFontSize
        Slider(L["Config_FontSize"], 7, 16, 1,
            function() return db.raresFontSize or DEFAULT_FONT_SIZE end,
            function(v) db.raresFontSize = math.floor(v); LayoutRaresFrame(raresFrame); RefreshRaresFrame() end,
            0.78, 0.55, 0.16, syncFs)

        do
            local presets = { {"S", 8}, {"M", DEFAULT_FONT_SIZE}, {"L", 13}, {"XL", 16} }
            local btnW = math.floor((contentW - 6) / #presets)
            for i, p in ipairs(presets) do
                local isActive = (not syncFs) and ((db.raresFontSize or DEFAULT_FONT_SIZE) == p[2])
                local pb = CreateFrame("Button", nil, body, "BackdropTemplate")
                pb:SetSize(btnW, 16)
                pb:SetPoint("TOPLEFT", body, "TOPLEFT", P + (i - 1) * (btnW + 2), yOff - 2)
                pb:SetBackdrop(MakeBackdrop())
                pb._mrControlActive = isActive
                ns.HookBackdropFrame(pb, "control")
                pb:SetBackdropColor(isActive and 0.12 or 0.05, isActive and 0.35 or 0.10, isActive and 0.32 or 0.18, syncFs and 0.4 or 1)
                pb:SetBackdropBorderColor(isActive and 0.25 or 0.18, isActive and 0.85 or 0.40, isActive and 0.70 or 0.45, syncFs and 0.4 or 1)
                local pfs = pb:CreateFontString(nil, "OVERLAY")
                pfs:SetFont(ns.FONT_ROWS, cfgFs, GetFontFlags())
                pfs:SetPoint("CENTER")
                pfs:SetText(p[1])
                pfs:SetTextColor(syncFs and 0.35 or (isActive and 0.2 or 0.6), syncFs and 0.35 or (isActive and 0.95 or 0.75), syncFs and 0.35 or (isActive and 0.75 or 0.65))
                if not syncFs then
                    pb:SetScript("OnClick", function()
                        db.raresFontSize = p[2]
                        LayoutRaresFrame(raresFrame)
                        RefreshRaresFrame()
                        PopulateRaresConfig(f)
                    end)
                    pb:SetScript("OnEnter", function() pb:SetBackdropColor(0.10, 0.28, 0.28, 1); pb:SetBackdropBorderColor(0.25, 0.90, 0.75, 1) end)
                    pb:SetScript("OnLeave", function()
                        pb:SetBackdropColor(isActive and 0.12 or 0.05, isActive and 0.35 or 0.10, isActive and 0.32 or 0.18, 1)
                        pb:SetBackdropBorderColor(isActive and 0.25 or 0.18, isActive and 0.85 or 0.40, isActive and 0.70 or 0.45, 1)
                    end)
                else
                    pb:EnableMouse(false)
                end
            end
            yOff = yOff - 22
        end

        Slider(L["BACKGROUND"], 0, 1, 0.05,
            function() return db.raresAlpha or 1.0 end,
            function(v)
                db.raresAlpha = v
                if raresFrame then
                    ApplyRaresWindowColor(raresFrame)
                    LayoutRaresFrame(raresFrame, true)
                end
            end,
            0.40, 0.40, 0.40)
        Slider(L["SCALE"], 0.5, 2.0, 0.05,
            function() return db.raresScale or 1.0 end,
            function(v)
                db.raresScale = v
                if raresFrame then raresFrame:SetScale(v) end
            end,
            0.45, 0.22, 0.82, MR.db.profile.syncWindowScale == true)
    elseif activePage == "zones" then
        SecLabel(L["Config_ZoneSettings"])

        local width = contentW - 16
        local rowHeight = math.max(24, cfgFs + 10)
        local toggleLeft, toggleRight, nameLeft = 25, 24, 18
        local screenHeight = UIParent:GetHeight() * UIParent:GetEffectiveScale() / f:GetEffectiveScale()
        local viewHeight = math.max(rowHeight, math.min(400, screenHeight + yOff - 24))
        local scroll, content, updateScrollBar = ns.CreateScrollArea(body,
            { "TOPLEFT", body, "TOPLEFT", P, yOff },
            { "TOPRIGHT", body, "TOPRIGHT", -P - 16, yOff },
            { contentWidth = width, trackWidth = 9, hideTrack = true, wheelStep = rowHeight * 3 })
        scroll:SetHeight(viewHeight)
        f.zoneScroll = scroll
        f.expandedZones = f.expandedZones or {}
        f.expandedCatalogs = f.expandedCatalogs or {}
        local expandedZones = f.expandedZones
        local expandedCatalogs = f.expandedCatalogs
        local catalogs, catalogsByLabel = {}, {}
        local LayoutZoneOptions

        local function LayoutZoneRow(row, offset)
            row.header:SetPoint("TOPLEFT", content, "TOPLEFT", row.indent, -offset)
            row.header:Show()
            offset = offset + row.height
            local isOpen = expandedZones[row.zone.key]
            row.arrow:SetText(isOpen and "-" or "+")
            if isOpen and not row.entries then
                row.entries = {}
                for index, rare in ipairs(row.zone.rares) do
                    local key = GetRareVisibilityKey(row.zone, rare, index)
                    local entry = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
                    ns.ThemeCheckButton(entry)
                    entry:SetSize(20, 20)
                    entry:SetHitRectInsets(0, row.indent + 44 - width, 0, 0)
                    entry:SetChecked(not (db.raresHiddenEntries and db.raresHiddenEntries[key]))
                    entry:SetScript("OnClick", function(self)
                        db.raresHiddenEntries = db.raresHiddenEntries or {}
                        db.raresHiddenEntries[key] = not self:GetChecked() or nil
                        RebuildRaresFrame()
                    end)
                    local label = entry:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    label:SetFont(ns.FONT_ROWS, cfgFs, GetFontFlags())
                    label:SetPoint("LEFT", entry, "RIGHT", 3, 0)
                    label:SetWidth(width - row.indent - 51)
                    label:SetJustifyH("LEFT")
                    label:SetWordWrap(false)
                    label:SetText(MR:GetLocalizedRareName(rare[6], rare[1]))
                    row.entries[index] = entry
                end
            end
            for _, entry in ipairs(row.entries or {}) do
                if isOpen then
                    entry:SetPoint("TOPLEFT", content, "TOPLEFT", row.indent + 24, -offset - (rowHeight - 20) / 2)
                    entry:Show()
                    offset = offset + rowHeight
                else
                    entry:Hide()
                end
            end
            return offset
        end

        local function CreateZoneRow(zone, indent)
            local zoneName = GetZoneDisplayName(zone, indent > 0)
            local cr, cg, cb = GetZoneColor(zone)
            local rowFr = CreateFrame("Frame", nil, content)
            rowFr:SetSize(width - indent, rowHeight)
            local background = rowFr:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            background:SetColorTexture(1, 1, 1, 0.045)

            local zoneEnabled = not (db.raresHiddenZones and db.raresHiddenZones[zone.key])
            local enableBtn = CreateFrame("CheckButton", nil, rowFr, "UICheckButtonTemplate")
            ns.ThemeCheckButton(enableBtn)
            enableBtn:SetSize(20, 20)
            enableBtn:SetPoint("LEFT", 2, 0)
            enableBtn:SetChecked(zoneEnabled)

            local toggle = CreateFrame("Button", nil, rowFr)
            toggle:SetPoint("TOPLEFT", rowFr, "TOPLEFT", toggleLeft, 0)
            toggle:SetPoint("BOTTOMRIGHT", rowFr, "BOTTOMRIGHT", -toggleRight, 0)
            local highlight = toggle:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(1, 1, 1, 0.08)

            local arrow = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            arrow:SetFont(ns.FONT_ROWS, cfgFs, GetFontFlags())
            arrow:SetPoint("LEFT", toggle, "LEFT", 2, 0)

            local nameLbl = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            nameLbl:SetFont(ns.FONT_ROWS, cfgFs, GetFontFlags())
            nameLbl:SetPoint("LEFT", toggle, "LEFT", nameLeft, 0)
            nameLbl:SetWidth(width - indent - toggleLeft - toggleRight - nameLeft - 2)
            nameLbl:SetText(zoneName)
            nameLbl:SetTextColor(cr, cg, cb)
            nameLbl:SetJustifyH("LEFT")
            nameLbl:SetWordWrap(true)
            nameLbl:SetAlpha(zoneEnabled and 1 or 0.5)
            local zoneHeight = math.max(rowHeight, math.ceil(nameLbl:GetStringHeight()) + 8)
            rowFr:SetHeight(zoneHeight)

            enableBtn:SetScript("OnClick", function(self)
                db.raresHiddenZones = db.raresHiddenZones or {}
                db.raresHiddenZones[zone.key] = not self:GetChecked() or nil
                nameLbl:SetAlpha(self:GetChecked() and 1 or 0.5)
                RebuildRaresFrame()
            end)

            local swatch = OptionsColorSwatch(rowFr, cr, cg, cb,
                function(r, g, b)
                    SetZoneColor(zone, r, g, b)
                    nameLbl:SetTextColor(r, g, b)
                    RebuildRaresFrame()
                end,
                function()
                    ResetZoneColor(zone)
                    local dr, dg, db2 = zone.color[1], zone.color[2], zone.color[3]
                    nameLbl:SetTextColor(dr, dg, db2)
                    RebuildRaresFrame()
                    return dr, dg, db2
                end,
                zoneName .. L["Color_Reset_Hint"])
            swatch:SetPoint("RIGHT", rowFr, "RIGHT", -2, 0)

            toggle:SetScript("OnClick", function()
                expandedZones[zone.key] = not expandedZones[zone.key] or nil
                LayoutZoneOptions()
            end)
            return { zone = zone, header = rowFr, arrow = arrow, height = zoneHeight, indent = indent }
        end

        LayoutZoneOptions = function()
            local offset = 0
            for _, catalog in ipairs(catalogs) do
                local isOpen = not catalog.header or expandedCatalogs[catalog.label]
                if catalog.header then
                    catalog.header:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -offset)
                    catalog.arrow:SetText(isOpen and "-" or "+")
                    offset = offset + catalog.height
                end
                if isOpen then
                    for i, zone in ipairs(catalog.zones) do
                        local row = catalog.rows[i]
                        if not row then
                            row = CreateZoneRow(zone, catalog.header and 10 or 0)
                            catalog.rows[i] = row
                        end
                        offset = LayoutZoneRow(row, offset)
                    end
                else
                    for _, row in ipairs(catalog.rows) do
                        row.header:Hide()
                        for _, entry in ipairs(row.entries or {}) do
                            entry:Hide()
                        end
                    end
                end
            end
            content:SetHeight(math.max(offset, 1))
            scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), math.max(0, offset - viewHeight)))
            updateScrollBar()
        end

        for _, zone in ipairs(ZONES) do
            local catalogLabel = false
            if not MR.isForever then
                local legacyLabel = zone.key:match("^rare_map_%d+$") and zone.label:match("^(.-) %- ")
                catalogLabel = zone.catalogLabel or legacyLabel or "Midnight"
            end
            local catalog = catalogsByLabel[catalogLabel]
            if not catalog then
                catalog = { label = catalogLabel, zones = {}, rows = {} }
                catalogsByLabel[catalogLabel] = catalog
                catalogs[#catalogs + 1] = catalog
                if catalogLabel then
                    if expandedCatalogs[catalogLabel] == nil then
                        expandedCatalogs[catalogLabel] = catalogLabel == "Midnight"
                    end
                    local header = CreateFrame("Button", nil, content, "BackdropTemplate")
                    header:SetSize(width, rowHeight)
                    header:SetBackdrop(MakeBackdrop())
                    ns.HookBackdropFrame(header, "settingsSection")
                    header:SetBackdropColor(0.04, 0.09, 0.12, 0.95)
                    header:SetBackdropBorderColor(0.17, 0.30, 0.34, 0.8)

                    local arrow = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    arrow:SetFont(ns.FONT_HEADERS, cfgFs, GetFontFlags())
                    arrow:SetPoint("LEFT", header, "LEFT", 6, 0)
                    local caption = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    caption:SetFont(ns.FONT_HEADERS, cfgFs, GetFontFlags())
                    caption:SetPoint("LEFT", header, "LEFT", 23, 0)
                    caption:SetWidth(width - 29)
                    caption:SetJustifyH("LEFT")
                    caption:SetWordWrap(true)
                    caption:SetText(catalogLabel == "Midnight" and L["Expansion_Midnight"] or catalogLabel)
                    catalog.height = math.max(rowHeight, math.ceil(caption:GetStringHeight()) + 8)
                    header:SetHeight(catalog.height)
                    catalog.header = header
                    catalog.arrow = arrow
                    header:SetScript("OnClick", function()
                        expandedCatalogs[catalogLabel] = not expandedCatalogs[catalogLabel]
                        LayoutZoneOptions()
                    end)
                end
            end
            catalog.zones[#catalog.zones + 1] = zone
        end

        LayoutZoneOptions()
        scroll:SetVerticalScroll(math.min(f.zoneScrollOffset or 0, math.max(0, content:GetHeight() - viewHeight)))
        yOff = yOff - viewHeight
    else
        SecLabel(L["RESETS"])
        Btn(L["Config_ResetColors"], function()
            db.raresColors = {}
            RebuildRaresFrame()
            PopulateRaresConfig(f)
        end)
    end

    local totalH = math.abs(yOff) + 10
    f:SetHeight(totalH)
    body:SetHeight(totalH)
    if keepLeft and keepTop and MR.RestoreFrameScreenPosition then
        MR:RestoreFrameScreenPosition(f, keepLeft, keepTop)
    end
end

local function LayoutZoneSection(frame, data, layout)
    local db = MR.db and MR.db.profile or {}
    local cols = frame.columns
    local rowHeight = frame.rowHeight
    local colW = (frame._content:GetWidth() - (cols - 1) * COLUMN_GAP) / cols
    local fontSize = db.raresFontSize or DEFAULT_FONT_SIZE
    local fontFlags = GetFontFlags()

    data.zone = layout.zone
    data.arrow:SetFont(FONT_ROWS, math.max(8, fontSize), fontFlags)
    data.name:SetFont(FONT_HEADERS, math.max(9, fontSize + 1), fontFlags)
    data.count:SetFont(FONT_ROWS, math.max(8, fontSize), fontFlags)
    data.name:SetText(GetZoneDisplayName(data.zone))
    StyleZoneSection(data)

    if layout.header then
        data.header:ClearAllPoints()
        data.header:SetPoint("TOPLEFT", frame._content, "TOPLEFT", 0, -layout.top)
        data.header:SetPoint("TOPRIGHT", frame._content, "TOPRIGHT", 0, -layout.top)
        data.arrow:SetText(layout.open and "-" or "+")
        data.barBg:ClearAllPoints()
        data.barBg:SetPoint("TOPLEFT", data.header, "BOTTOMLEFT", 0, 0)
        data.barBg:SetPoint("TOPRIGHT", data.header, "BOTTOMRIGHT", 0, 0)
    end
    data.header:SetShown(layout.header)
    data.barBg:SetShown(layout.header)

    if not layout.open then
        RefreshZoneSection(data, layout)
        ResetZoneRows(data)
        data.body:Hide()
        return
    end

    PopulateZoneRows(data, layout.result)
    local body = data.body
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", frame._content, "TOPLEFT", 0, -layout.bodyTop)
    body:SetPoint("TOPRIGHT", frame._content, "TOPRIGHT", 0, -layout.bodyTop)
    local rowsPerColumn = math.ceil(#layout.result.indices / cols)
    for index in ipairs(layout.result.indices) do
        local hit = body.rowBtns[index]
        local col = (index - 1) % cols
        local row = math.floor((index - 1) / cols)
        hit._stripe = row % 2 == 1
        hit:ClearAllPoints()
        hit:SetPoint("TOPLEFT", body, "TOPLEFT", col * (colW + COLUMN_GAP), -row * rowHeight)
        hit:SetWidth(colW)
        hit:SetHeight(rowHeight - 1)
        hit._lbl:SetFont(FONT_ROWS, fontSize, fontFlags)
        hit._lbl:SetHeight(rowHeight - 1)
    end
    body:SetHeight(math.max(layout.bodyHeight, 1))
    body:SetShown(rowsPerColumn > 0)
    RefreshZoneSection(data, layout)
end

RenderRaresViewport = function(frame)
    if frame._layoutInProgress or frame._renderInProgress or not frame._scroll:IsShown() then return end
    local scroll = frame._scroll
    local height = scroll:GetHeight()
    if height <= 0 then return end

    frame._renderInProgress = true
    local top = scroll:GetVerticalScroll()
    local bottom = top + height
    for key, data in pairs(frame.zoneData) do
        local layout = frame.zoneLayoutsByKey[key]
        if not layout or layout.zone ~= data.zone or layout.bottom <= top or layout.top >= bottom then
            ReleaseZoneSection(frame, key, data)
        end
    end
    for _, layout in ipairs(frame.zoneLayouts) do
        if layout.top >= bottom then break end
        if layout.bottom > top then
            local key = layout.zone.key
            local data = frame.zoneData[key]
            if not data then
                data = table.remove(frame.zonePool) or CreateZoneSection(frame)
                frame.zoneData[key] = data
                LayoutZoneSection(frame, data, layout)
            elseif data.layoutVersion ~= frame.zoneLayoutVersion then
                LayoutZoneSection(frame, data, layout)
            end
            data.layoutVersion = frame.zoneLayoutVersion
        end
    end
    frame._renderInProgress = nil
end

local function LayoutRaresControls(frame, width, fontSize, db)
    local fontFlags = GetFontFlags()
    local titleBar, title = frame.titleBar, frame.titleText
    local dropdown = frame.zoneDropdown
    local innerWidth = width - OUTER_PAD * 2
    local headerButtonsWidth = 58

    title:SetFont(FONT_HEADERS, math.max(9, fontSize + 1), fontFlags)
    local titleWidth = math.min(math.ceil(title:GetUnboundedStringWidth()) + 2, innerWidth - headerButtonsWidth)
    local zoneWidth = innerWidth - headerButtonsWidth - titleWidth - 14
    local separateZoneRow = zoneWidth < 130
    local zoneRowHeight = separateZoneRow and ZONE_PICKER_H + CONTROL_GAP or 0
    title:ClearAllPoints()
    title:SetPoint("LEFT", titleBar, "LEFT", OUTER_PAD, 0)
    title:SetWidth(titleWidth)
    dropdown:ClearAllPoints()
    local dropdownParent = separateZoneRow and frame.controls or titleBar
    if dropdown:GetParent() ~= dropdownParent then dropdown:SetParent(dropdownParent) end
    if separateZoneRow then
        dropdown:SetPoint("TOPLEFT", frame.controls, "TOPLEFT", 0, 0)
        dropdown:SetWidth(innerWidth)
    else
        dropdown:SetPoint("LEFT", title, "RIGHT", 7, 0)
        dropdown:SetWidth(zoneWidth)
    end
    dropdown:ApplyFonts()

    local showSearch = db.raresShowSearch ~= false
    local showFilters = db.raresShowFilters ~= false
    local showProgress = db.raresShowProgress ~= false
    local progress = frame.progressRow
    progress:SetShown(showProgress)
    progress:ClearAllPoints()
    progress:SetPoint("TOPLEFT", frame.controls, "TOPLEFT", 0, -zoneRowHeight)
    progress:SetPoint("TOPRIGHT", frame.controls, "TOPRIGHT", 0, -zoneRowHeight)

    local uiSize = math.max(9, math.min(frame.compact and 10 or 14, fontSize))
    frame.controlFontSize = uiSize
    frame.progressText:SetFont(FONT_ROWS, uiSize, fontFlags)
    local searchSize = frame.compact and 9 or uiSize
    frame.searchInput:SetFont(FONT_ROWS, searchSize, fontFlags)
    frame.searchPlaceholder:SetFont(FONT_ROWS, searchSize, fontFlags)
    frame.emptyText:SetFont(FONT_ROWS, uiSize, fontFlags)
    if frame.searchInput:GetText() ~= searchText then frame.searchInput:SetText(searchText) end
    frame.searchPlaceholder:SetShown(searchText == "")
    frame.clearSearch:SetShown(searchText ~= "")
    frame.RefreshSearchFocus()

    local buttonWidths = frame.filterButtonWidths
    local filterWidth, longestButton = 0, 0
    for index, button in ipairs(frame.filterButtons) do
        button.label:SetFont(FONT_ROWS, uiSize, fontFlags)
        local buttonWidth = math.ceil(button.label:GetUnboundedStringWidth()) + 14
        buttonWidths[index] = buttonWidth
        filterWidth = filterWidth + buttonWidth
        longestButton = math.max(longestButton, buttonWidth)
    end
    local useButtons = showFilters and innerWidth >= filterWidth + (showSearch and 126 or 0)
    local filters, filterDropdown, searchBox = frame.filters, frame.filterDropdown, frame.searchBox
    local toolbarOffset = zoneRowHeight + (showProgress and PROGRESS_H + CONTROL_GAP or 0)
    local filterAnchor = showSearch and "TOPRIGHT" or "TOPLEFT"
    local searchWidth = innerWidth

    filters:SetShown(useButtons)
    if useButtons then
        filters:ClearAllPoints()
        filters:SetPoint(filterAnchor, frame.controls, filterAnchor, 0, -toolbarOffset)
        filters:SetWidth(filterWidth)
        local offset = 0
        for index, button in ipairs(frame.filterButtons) do
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", filters, "TOPLEFT", offset, 0)
            button:SetWidth(buttonWidths[index])
            offset = offset + buttonWidths[index]
            RefreshRaresFilterButton(button)
        end
        searchWidth = innerWidth - filterWidth - CONTROL_GAP
    end

    if showFilters and not useButtons then
        local dropdownWidth = showSearch and math.min(math.max(64, longestButton + 6), math.floor(innerWidth * 0.44))
            or innerWidth
        filterDropdown:ClearAllPoints()
        filterDropdown:SetPoint(filterAnchor, frame.controls, filterAnchor, 0, -toolbarOffset)
        filterDropdown:SetWidth(dropdownWidth)
        filterDropdown:Update()
        searchWidth = innerWidth - dropdownWidth - CONTROL_GAP
    else
        filterDropdown:Hide()
    end

    searchBox:SetShown(showSearch)
    if showSearch then
        searchBox:ClearAllPoints()
        searchBox:SetPoint("TOPLEFT", frame.controls, "TOPLEFT", 0, -toolbarOffset)
        searchBox:SetWidth(searchWidth)
    end

    local hasToolbar = showSearch or showFilters
    local controlsHeight = toolbarOffset + (hasToolbar and CONTROL_H or -CONTROL_GAP)
    frame.controls:SetHeight(math.max(1, controlsHeight))

    local alpha = GetRaresAlpha()
    local theme = ns.GetInterfaceTheme()
    local r, g, b = 0.055, 0.10, 0.14
    if theme then r, g, b = unpack(theme.contentTint) end
    frame.progressBar:SetBackdropColor(r, g, b, 0.93 * alpha)
    if theme then
        r, g, b = unpack(theme.contentBorder)
    else
        r, g, b = 0.15, 0.29, 0.34
    end
    frame.progressBar:SetBackdropBorderColor(r, g, b, alpha)

    local zone = #frame.visibleZones == 1 and frame.visibleZones[1]
    local color = zone and db.raresColors and db.raresColors[zone.key]
    if color then
        r, g, b = unpack(color)
    else
        r, g, b = GetRaresAccent()
    end
    frame.progressBar:SetStatusBarColor(r, g, b, alpha)
end

LayoutRaresFrame = function(frame, resultsReady, resizeWidth, resizeHeight)
    if not frame or not frame._content then return end
    MR._raresWindowLayoutCount = (MR._raresWindowLayoutCount or 0) + 1
    if MR.NoteRefreshSource then MR:NoteRefreshSource("Rares:Layout", true) end

    frame._layoutInProgress = true
    frame.zoneLayoutVersion = (frame.zoneLayoutVersion or 0) + 1
    local db = MR.db and MR.db.profile or {}
    local width = resizeWidth or math.max(MIN_W, db.raresWidth or DEFAULT_W)
    local fontSize = db.raresFontSize or DEFAULT_FONT_SIZE
    local compact = width < COMPACT_W
    local cols = GetColumnCount(width, fontSize)
    local rowHeight = math.max(compact and 18 or 20, fontSize + (compact and 6 or 9))
    local yOff = 1
    local showHeaders = GetSelectedZoneOption() == "all" and #frame.visibleZones > 1
    local filtering = IsFilteringRares(db)
    local collapseState = filtering and frame.filterCollapsed or collapsed
    local layouts, byKey = frame.zoneLayouts, frame.zoneLayoutsByKey
    local layoutCount = 0
    wipe(byKey)

    frame:SetWidth(width)
    frame._content:SetWidth(width - SCROLL_INSET)
    frame.columns = cols
    frame.compact = compact
    frame.rowHeight = rowHeight
    LayoutRaresControls(frame, width, fontSize, db)
    if not resultsReady then UpdateRareResults(frame) end

    for _, result in ipairs(frame.zoneResults) do
        if not filtering or #result.indices > 0 then
            local zone = result.zone
            layoutCount = layoutCount + 1
            local layout = layouts[layoutCount] or {}
            layout.zone = zone
            layout.result = result
            layout.top = yOff
            layout.header = showHeaders
            layout.open = not (showHeaders and collapseState[zone.key])
            layout.bodyTop = yOff + (showHeaders and ZONE_HDR_H + BAR_H + 3 or 0)
            layout.bodyHeight = layout.open and math.ceil(#result.indices / cols) * rowHeight or 0
            yOff = layout.bodyTop + layout.bodyHeight + 4
            layout.bottom = yOff
            layouts[layoutCount], byKey[zone.key] = layout, layout
        end
    end
    for index = #layouts, layoutCount + 1, -1 do layouts[index] = nil end

    local empty = frame.matchCount == 0
    frame.emptyText:SetShown(empty)
    if empty then
        frame.emptyText:SetText(#frame.visibleZones == 0 and L["Rares_NoZone"] or L["Rares_NoMatches"])
        frame.emptyText:ClearAllPoints()
        frame.emptyText:SetPoint("TOPLEFT", frame._content, "TOPLEFT", 3, -yOff - 6)
        frame.emptyText:SetPoint("TOPRIGHT", frame._content, "TOPRIGHT", -3, -yOff - 6)
        yOff = yOff + math.max(40, frame.emptyText:GetStringHeight() + 16)
    end

    frame._content:SetHeight(yOff)
    local chromeHeight = TITLE_H + frame.controls:GetHeight() + 19
    local requestedHeight = math.max(chromeHeight + rowHeight, resizeHeight or db.raresHeight or DEFAULT_H)
    frame.expandedHeight = resizeHeight and requestedHeight or math.min(requestedHeight, chromeHeight + yOff)
    if not db.raresMinimized then
        frame:SetHeight(frame.expandedHeight)
    end
    RefreshRaresProgress(frame)
    if frame.UpdateScrollBar then frame.UpdateScrollBar() end
    frame._layoutInProgress = nil
    RenderRaresViewport(frame)
end

function MR:ToggleRaresConfig()
    if not raresCfgFrame then
        raresCfgFrame = BuildRaresConfigFrame()
    end
    if raresCfgFrame:IsShown() then
        raresCfgFrame:Hide()
        return
    end
    raresCfgFrame:ClearAllPoints()
    if raresFrame and raresFrame:IsShown() then
        raresCfgFrame:SetPoint("TOPLEFT", raresFrame, "TOPRIGHT", 4, 0)
        raresCfgFrame:SetScale(raresFrame:GetScale())
    elseif MR.frame then
        raresCfgFrame:SetPoint("TOPLEFT", MR.frame, "TOPRIGHT", 4, 0)
        raresCfgFrame:SetScale(MR.frame:GetScale())
    else
        raresCfgFrame:SetPoint("CENTER")
        raresCfgFrame:SetScale(1)
    end
    PopulateRaresConfig(raresCfgFrame)
    raresCfgFrame:Show()
    if MR.CaptureFrameScreenPosition and MR.RestoreFrameScreenPosition then
        local left, top = MR:CaptureFrameScreenPosition(raresCfgFrame)
        MR:RestoreFrameScreenPosition(raresCfgFrame, left, top)
    end
end

function MR:ToggleRares()
    if MR.db and MR.db.profile.raresCollapsed then
        for k, v in pairs(MR.db.profile.raresCollapsed) do collapsed[k] = v end
    end

    if raresFrame and raresFrame:IsShown() then
        self:HideRares()
    else
        if self.ClearManagedWindowsBundleHidden then self:ClearManagedWindowsBundleHidden() end
        if self._instanceFramesHidden then
            if self.SetManagedWindowOpen then self:SetManagedWindowOpen("raresOpen", true) end
            return
        end
        if not raresFrame or raresFrame.layoutKey ~= GetRaresShellKey() then
            RebuildRaresFrame()
        else
            ApplyRaresZones(raresFrame)
        end
        MR.raresFrame = raresFrame
        raresFrame:Show()
        if self.SetManagedWindowOpen then self:SetManagedWindowOpen("raresOpen", true) end
        raresFrame:SetScale((MR.db and MR.db.profile.raresScale) or 1.0)
        lastZoneKey = GetCurrentZoneKey()
        lastVisibleZoneMode = (MR.db and MR.db.profile and MR.db.profile.raresShowAllZones) and "all" or lastZoneKey
        self:SyncAllRareKills(true)
        RefreshRaresFrame()
    end
end

function MR:HideRares(persistState)
    if raresFrame then raresFrame:Hide() end
    if raresCfgFrame then raresCfgFrame:Hide() end
    if persistState ~= false and self.db then
        self:SetManagedWindowOpen("raresOpen", false)
    end
end

function MR:EnsureRaresShown()
    if self._instanceFramesHidden then
        if self.SetManagedWindowOpen then self:SetManagedWindowOpen("raresOpen", true) end
        return
    end
    if MR.db and MR.db.profile.raresCollapsed then
        for k, v in pairs(MR.db.profile.raresCollapsed) do collapsed[k] = v end
    end
    if not raresFrame or raresFrame.layoutKey ~= GetRaresShellKey() then
        RebuildRaresFrame()
    else
        ApplyRaresZones(raresFrame)
    end
    MR.raresFrame = raresFrame
    raresFrame:Show()
    raresFrame:SetScale((MR.db and MR.db.profile.raresScale) or 1.0)
    lastZoneKey = GetCurrentZoneKey()
    lastVisibleZoneMode = (MR.db and MR.db.profile and MR.db.profile.raresShowAllZones) and "all" or lastZoneKey
    self:SyncAllRareKills(true)
    RefreshRaresFrame()
    if self.SetManagedWindowOpen then self:SetManagedWindowOpen("raresOpen", true) end
end

function MR:OnRaresZoneChanged()
    if not raresFrame or not raresFrame:IsShown() then return end
    local newKey = GetCurrentZoneKey()
    local db = MR.db and MR.db.profile or {}
    if selectedZoneKey or (not db.raresShowAllZones and newKey == lastZoneKey) then return end
    if db.raresShowAllZones and lastVisibleZoneMode == "all" then
        lastZoneKey = newKey
        raresFrame.zoneDropdown:Update()
        return
    end
    lastZoneKey = newKey
    lastVisibleZoneMode = db.raresShowAllZones and "all" or newKey
    RebuildRaresFrame()
end

function MR:RefreshRareTrackingZones()
    RefreshForeverRareZones()
end

function MR:IsRareTrackingSurfaceVisible()
    return raresFrame and raresFrame:IsShown() or false
end

function MR:RefreshRares()
    if not raresFrame or not raresFrame:IsShown() then
        return
    end

    if self.ShouldSuspendBackgroundWorkInCurrentInstance and self:ShouldSuspendBackgroundWorkInCurrentInstance() then
        return
    end

    if self.ShouldDeferForCombat and self:ShouldDeferForCombat("rares") then
        return
    end

    if self.isForever and raresFrame and raresFrame:IsShown() and raresFrame.zonesKey ~= GetVisibleZonesKey() then
        ApplyRaresZones(raresFrame)
        self.raresFrame = raresFrame
    end
    RefreshRaresFrame()
end

function MR:RebuildRaresFrame()
    if raresFrame and raresFrame:IsShown() then
        RebuildRaresFrame()
    end
end

function MR:RepopulateRaresConfig()
    if raresCfgFrame and raresCfgFrame:IsShown() then
        PopulateRaresConfig(raresCfgFrame)
    end
end

function MR:GetRaresFrameCacheCount()
    local count = 0
    for _ in pairs(raresFrameCache) do count = count + 1 end
    return count
end
