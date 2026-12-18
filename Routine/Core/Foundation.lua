local addonName, ns = ...
if ns.Inactive then return end

local Foundry = _G.Foundry_1_0
if not Foundry then
    error(addonName .. " requires Foundry-1.0 to be loaded before Core/Foundation.lua", 0)
end

local L = LibStub("AceLocale-3.0"):GetLocale(addonName)

local MR = {
    name = addonName,
}
ns.MR = MR
MR.ns = ns
local function NormalizeCharacterLimit(value)
    value = tonumber(value)
    if not value or value ~= value or value < 0 or value == math.huge then return 5 end
    return value == 0 and 0 or math.min(70, math.max(1, math.floor(value)))
end

function MR:GetTooltipCharacterCount()
    local data = _G.RoutineData
    local settings = data and data.db and data.db.settings
    return NormalizeCharacterLimit(settings and settings.tooltipCharacterLimit
        or (self.db and self.db.profile and self.db.profile.tooltipCharacterLimit))
end

function MR:SetTooltipCharacterCount(value)
    value = NormalizeCharacterLimit(value)
    self.db.profile.tooltipCharacterLimit = value
    local data = _G.RoutineData
    if data and data.db and data.db.settings then
        local setting = Settings and Settings.GetSetting and Settings.GetSetting("RoutineData_tooltipCharacterLimit")
        if setting and setting.SetValue then
            setting:SetValue(value)
        end
        data.db.settings.tooltipCharacterLimit = value
    end
end

function MR:GetTooltipCharacterLimit(total)
    local limit = self:GetTooltipCharacterCount()
    if IsShiftKeyDown() or limit == 0 then return total end
    return math.min(total, limit)
end


local interfaceVersion = GetBuildInfo and tonumber((select(4, GetBuildInfo()))) or 0
MR.isForever = interfaceVersion >= 16000 and interfaceVersion < 17000

function MR:GetRealmTag(realm)
    if type(realm) ~= "string" or realm == "" then return "" end
    local lower = realm:lower()
    local isRP = lower:find("%f[%a]rp%f[%A]") ~= nil
    local isPvP = lower:find("pvp", 1, true) ~= nil
    local isPvE = lower:find("pve", 1, true) ~= nil
    if isRP and isPvP then return "RP-PvP" end
    if isRP then return "RP" end
    if isPvP then return "PvP" end
    if isPvE then return "PvE" end
    return ""
end

function MR:GetRealmDisplay(realm)
    if self.isForever then return self:GetRealmTag(realm) end
    return realm or ""
end

function MR:GetPlayerDisplayName()
    local base = UnitName and UnitName("player") or nil
    if not base or base == "" then return nil end
    local best = base
    local function consider(candidate)
        if type(candidate) ~= "string" or candidate == "" then return end
        if #candidate > #best and candidate:sub(1, #base):lower() == base:lower() then
            best = candidate
        end
    end
    if self.GetCurrentCharacterKey and self.ParseCharacterKey then
        local key = self:GetCurrentCharacterKey()
        if key then consider((self:ParseCharacterKey(key))) end
    end
    if UnitFullName then consider((UnitFullName("player"))) end
    if GetUnitName then consider(GetUnitName("player", false)) end
    return best
end

MR._eventController = Foundry:RequireModule("Events", 2):New(addonName)
MR._timers = {}
MR._buckets = {}

local MODULES_WITH_OPTIONAL_CURRENCY_COMPLETION = {
    currencies = true,
    pvp_currencies = true,
}

local DEFAULTS = {
    profile = {
        locked          = false,
        scale           = 1.0,
        minimized       = false,
        frameAlpha      = 1.0,
        frameStrata     = "HIGH",
        hideFramesInInstances = false,
        hideAdventureGuideBossIDs = false,
        disabledInCombat = true,
        autoHideOnLogin = false,
        rememberManagedWindowsVisibility = true,
        managedWindowsBundleHidden       = false,
        transparentMode = false,
        keepIconsVisibleInTextMode = true,
        hideStatusBoxes = false,
        showCurrencyCaps = true,
        hideActivitiesWhenWeeklyCompleted = false,
        hideWeekliesAfterFirstReward = false,
        keepHeadersVisibleInTextMode = true,
        autoHidePanelHeaders = false,
        width           = 260,
        height          = 400,
        fontSize        = 11,
        fontMedia       = nil,
        fontFlags       = "OUTLINE",
        backgroundMedia = nil,
        minimap         = { hide = false, showInCompartment = true },
        minimapShowGold = true,
        resetReminder   = false,
        resetReminderHours = 24,
        managedWindowRestoreState = nil,
        firstSeen       = false,
        welcomeSuppressed = false,
        position        = { point = "CENTER", x = 0, y = 0 },
        collapsedPosition = nil,
        panelOpen          = true,
        renownOpen          = false,
        skillsOpen          = false,
        raresOpen           = false,
        concentrationTrackerOpen = false,
        foreverProfessionTrackerOpen = false,
        showAltTrackerInMain = false,
        raresPos            = nil,
        raresLocked         = false,
        raresWidth          = 420,
        raresHeight         = 232,
        currencyBrowserWidth = 360,
        currencyBrowserHeight = 460,
        raresFontSize       = 11,
        raresShimmer        = true,
        raresHiddenZones    = {},
        raresHiddenEntries  = {},
        raresCompact        = false,
        raresMinimized      = false,
        raresScale          = 1.0,
        raresAlpha          = 1.0,
        raresHideKilled     = false,
        raresShowAllZones   = false,
        raresShowSearch     = true,
        raresShowFilters    = true,
        raresShowProgress   = true,
        raresColors         = {},
        renownPos           = nil,
        renownLocked        = false,
        renownWidth         = 280,
        renownBarH          = 18,
        renownAlpha         = 1.0,
        renownShowRep       = true,
        renownShowIcons     = true,
        renownShimmer       = true,
        renownHideMaxed     = false,
        renownHiddenFactions = {},
        renownColors         = {},
        renownOrder          = {},
        renownCompact        = false,
        renownEmblemMode     = false,
        renownAutoHideHeader = false,
        renownMinimized      = false,
        renownScale          = 1.0,
        renownShowLevel      = true,
        renownFontSize       = 9,
        gatheringLocOpen     = false,
        gatheringLocPos      = nil,
        gatheringLocked      = false,
        gatheringWidth       = 350,
        gatheringHeight      = 450,
        gatheringMinimized   = false,
        gatheringAlpha       = 1.0,
        gatheringFontSize    = 9,
        gatheringScale       = 1.0,
        gatheringProfColors  = {},
        gatheringCollapsedProfessions = {},
        gatheringHideCompleted = false,
        professionKnowledgeShowTasks = true,
        professionKnowledgeHideMainTasks = false,
        collapsedProfessionExpansions = {},
        professionKnowledgeTaskCategories = {
            quests = true,
            drops = true,
            treatises = true,
            darkmoon = true,
            catchup = true,
            other = true,
        },
        headerColors    = {},
        headerBackgroundColors = {},
        themeColor      = nil,
        interfaceTheme  = "routine",
        themeColorMode  = "default",
        rowColors       = {},
        customTaskCategoryModules = {},
        customTaskCategoryModuleNextId = 1,
        syncWindowScale     = false,
        syncWindowFontSize  = false,
        peekOnHover         = false,
        animatedMinimize    = false,
        mainHeaderPosition  = "top",
        tooltipPosition     = "default",
        showMainCharacterBar = true,
        characterWindowLayout = false,
        autoEnableNewModules = true,
        knownModules = {},
        altBoardSelectedExpansion = "midnight",
        altBoardHiddenCharacters = {},
        altBoardCharacterNotes = {},
        altBoardShowHidden = false,
        altBoardView = "character",
        altBoardCollapsedModules = {},
        altBoardCharacterOrder = {},
        altBoardCharacterSort = "custom",
        altBoardConcentrationOrder = {},
        concentrationTrackerAlpha = 1.0,
        concentrationTrackerCompact = false,
        concentrationTrackerHiddenCharacters = {},
        foreverProfessionTrackerAlpha = 1.0,
        foreverProfessionTrackerCompact = false,
        expansionModuleStates = {},
        expansionModuleOrder = {},
        storyCampaignExpansionEnabled = {},
        patchStates = {},
    },
    char = {
        skillsPinned = {},
        skillsHidden = {},
        skillsColors = {},
        skillsOrder = {},
        progress = {},
        professions = {},
        professionsScanned = false,
        professionConcentration = {},
        professionModuleStates = {},
        rowVisibility = {},
        customTasks = {},
        customTaskNextId = 1,
        customTaskDiffProgress = {},
        customTaskCategoryCollapsed = {},
        currencyBrowserHiddenDefaults = {},
        currencyBrowserCustom = {},
        currencyBrowserCustomOrder = {},
        currencyBrowserCollapsedHeaders = {},
        lastWeek = 0,
        lastSyncAt = 0,
        manualOverrides = {},
        welcomeSeen = false,
        raresKills = {},
        lastDailyAt = 0,
        lastResetAt = 0,
        hideComplete = true,
        modules      = {},
        moduleOrder  = {},
        settingsMigrated = false,
        windowLayout = {},
        mediaSettings = {},
        expansionModuleStates = {},
        expansionModuleOrder = {},
        storyCampaignExpansionEnabled = {},
    },
    global = {
        weeklyRewardClaims = {},
        customTasks = {},
        customTaskNextId = 1,
        customTaskProgress = {},
        customTaskManualOverrides = {},
        customTaskDiffProgress = {},
    },
}

MR.modules     = {}
MR.moduleByKey = {}
MR.pinnedModuleOrder = {
    midnight_activities = 1,
    s1_weekly = 2,
}
if MR.isForever then
    MR.pinnedModuleOrder = {
        forever_attunements = 1,
        custom_tasks = 2,
        currencies = 3,
        forever_professions = 4,
        forever_rares = 5,
        forever_reputations = 6,
    }
end
MR.expansions  = {
    midnight = {
        key = "midnight",
        label = L["Expansion_Midnight"] or "Midnight",
        shortLabel = L["Expansion_Midnight"] or "Midnight",
        order = 100,
    },
}
MR.patches = {
    ["12.0.0"] = {
        key = "12.0.0",
        label = L["Patch_1200"] or "12.0.0 Launch",
        shortLabel = "12.0.0",
        order = 120000,
    },
    ["12.0.5"] = {
        key = "12.0.5",
        label = L["Patch_1205"] or "12.0.5",
        shortLabel = "12.0.5",
        order = 120005,
    },
    ["12.0.7"] = {
        key = "12.0.7",
        label = L["Patch_1207"] or "12.0.7 Revelations",
        shortLabel = "12.0.7",
        order = 120007,
    },
    ["12.1.0"] = {
        key = "12.1.0",
        label = L["Patch_1210"] or "12.1 Curse of Ula'tek",
        shortLabel = "12.1",
        order = 120100,
    },
    ["12.1.5"] = {
        key = "12.1.5",
        label = L["Patch_1215"],
        shortLabel = "12.1.5",
        order = 120105,
        minInterface = 120105,
    },
}

local function DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end

    local copy = {}
    for k, v in pairs(value) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

local function MergeMissing(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then
        return dst
    end

    for k, v in pairs(src) do
        if dst[k] == nil then
            dst[k] = DeepCopy(v)
        elseif type(dst[k]) == "table" and type(v) == "table" then
            MergeMissing(dst[k], v)
        end
    end

    return dst
end

local function RestoreDefaults(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then
        return dst
    end

    wipe(dst)
    for k, v in pairs(src) do
        dst[k] = DeepCopy(v)
    end

    return dst
end

local function MoveArrayItem(order, sourceKey, targetKey, afterTarget)
    local fromIndex, targetIndex
    for index, existingKey in ipairs(order) do
        if existingKey == sourceKey then
            fromIndex = index
        elseif existingKey == targetKey then
            targetIndex = index
        end
    end
    if not fromIndex or not targetIndex or fromIndex == targetIndex then
        return false
    end

    local insertIndex = targetIndex
    if fromIndex < targetIndex then
        insertIndex = insertIndex - 1
    end
    if afterTarget then
        insertIndex = insertIndex + 1
    end
    insertIndex = math.max(1, math.min(#order, insertIndex))
    if insertIndex == fromIndex then
        return false
    end

    local moved = table.remove(order, fromIndex)
    table.insert(order, insertIndex, moved)
    return true
end

local function IsTableEmpty(t)
    return type(t) ~= "table" or next(t) == nil
end

function MR:ReleaseFrameTree(frame)
    if not frame then
        return
    end

    if frame._mrExternalFrames then
        for _, external in ipairs(frame._mrExternalFrames) do
            self:ReleaseFrameTree(external)
        end
        frame._mrExternalFrames = nil
    end

    if frame.GetChildren then
        local children = { frame:GetChildren() }
        for _, child in ipairs(children) do
            self:ReleaseFrameTree(child)
        end
    end

    if frame.SetScript and frame.HasScript then
        for _, scriptName in ipairs({
            "OnUpdate",
            "OnEvent",
            "OnClick",
            "OnEnter",
            "OnLeave",
            "OnMouseDown",
            "OnMouseUp",
            "OnDragStart",
            "OnDragStop",
            "OnShow",
            "OnHide",
        }) do
            if frame:HasScript(scriptName) then
                frame:SetScript(scriptName, nil)
            end
        end
    end

    if frame.UnregisterAllEvents then
        frame:UnregisterAllEvents()
    end
    if frame.EnableMouse then
        frame:EnableMouse(false)
    end
    if frame.Hide then
        frame:Hide()
    end
    if frame.SetParent then
        frame:SetParent(nil)
    end
end

function MR:CaptureFrameScreenPosition(frame)
    if not frame or not frame.GetLeft or not frame.GetTop then
        return nil, nil
    end

    return frame:GetLeft(), frame:GetTop()
end

function MR:RestoreFrameScreenPosition(frame, left, top)
    if not frame or not left or not top or not UIParent then
        return
    end
    if not frame.ClearAllPoints or not frame.SetPoint then
        return
    end

    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

local function IsInRestrictedCombat()
    return InCombatLockdown and InCombatLockdown()
end


ns.CoreInternals = {
    defaults = DEFAULTS,
    DeepCopy = DeepCopy,
    MergeMissing = MergeMissing,
    RestoreDefaults = RestoreDefaults,
    IsTableEmpty = IsTableEmpty,
    MoveArrayItem = MoveArrayItem,
    IsInRestrictedCombat = IsInRestrictedCombat,
    optionalCurrencyModules = MODULES_WITH_OPTIONAL_CURRENCY_COMPLETION,
}
