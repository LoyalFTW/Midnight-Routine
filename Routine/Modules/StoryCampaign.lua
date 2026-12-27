local _, addonNS = ...
if addonNS.Inactive then return end
local tracking = addonNS.Tracking

tracking.installers["StoryCampaign"] = function(owner, context)
    local ns = context.namespace
    if ns.MR.isForever then return end
    local MR = ns.MR
    local CoreData = assert(ns.CoreData, "Core/Progress.lua must load before Modules/StoryCampaign.lua")
    local SetProgressValue = CoreData.SetProgressValue

    local registeredCampaigns = {}
    local L = context.labels

    local function IsVenomstoneResearchComplete()
        return (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(98379))
            or (C_QuestLog and C_QuestLog.IsQuestFlaggedCompletedOnAccount and C_QuestLog.IsQuestFlaggedCompletedOnAccount(98379))
    end

    MR:RegisterModule({
        key = "venomstone_research",
        label = L["Venomstone_Research_Title"],
        labelColor = "#ffff99",
        configGroup = "story",
        patchKey = "12.1.5",
        resetType = "never",
        defaultOpen = true,
        defaultEnabled = MR:GetStoryCampaignsEnabledPreference("midnight") ~= false,
        scanReturnsChanged = true,
        onScan = function(mod)
            if IsVenomstoneResearchComplete() then
                return MR:WriteScanProgress(mod.key, "ancient_depths_ancient_venom", 1)
            end
            return false
        end,
        isVisible = function()
            return not IsVenomstoneResearchComplete()
                and (tonumber(MR:GetProgress("venomstone_research", "ancient_depths_ancient_venom")) or 0) < 1
        end,
        rows = {
            {
                key = "ancient_depths_ancient_venom",
                label = "|cffffff88" .. L["Venomstone_Research_Label"] .. "|r",
                note = L["Venomstone_Research_Note"],
                max = 1,
                questIds = { 98379 },
                preserveCompletion = true,
                zone = 2393,
                x = 40.0,
                y = 64.8,
                waypointTitle = L["Weekly_OrinVoidcore_Waypoint"],
            },
        },
    })
    local retryAttempts = 0
    local retryScheduled = false

    local TryRegisterCampaigns

    local function ScheduleCampaignRegister(delay)
        if retryScheduled or not C_Timer then
            return
        end
        retryScheduled = true
        C_Timer.After(delay or 1, function()
            retryScheduled = false
            if TryRegisterCampaigns then
                TryRegisterCampaigns()
            end
        end)
    end

    local function AddCampaignID(ids, seen, campaignId)
        campaignId = tonumber(campaignId)
        if campaignId and not seen[campaignId] then
            ids[#ids + 1] = campaignId
            seen[campaignId] = true
        end
    end

    local function CollectCampaignIDs()
        local ids, seen = {}, {}
        if not C_CampaignInfo then
            return ids
        end

        local function AddFromList(list)
            if type(list) ~= "table" then
                return
            end
            for _, value in ipairs(list) do
                if type(value) == "table" then
                    AddCampaignID(ids, seen, value.campaignID or value.campaignId or value.id)
                else
                    AddCampaignID(ids, seen, value)
                end
            end
        end

        if C_CampaignInfo.GetAvailableCampaigns then
            local ok, list = pcall(C_CampaignInfo.GetAvailableCampaigns)
            if ok then
                AddFromList(list)
            end
        end

        return ids
    end

    local function ScanCampaign(mod)
        if not C_CampaignInfo or not C_QuestLine or not C_QuestLine.IsComplete then return end
        local progress = MR.db.char.progress
        local dirty = false
        for _, chapterId in ipairs(mod._chapterIds) do
            local key = "ch_" .. chapterId
            local value = C_QuestLine.IsComplete(chapterId) and 1 or 0
            if SetProgressValue(progress, mod.key, key, value) then
                dirty = true
            end
        end
        return dirty
    end

    local function ResolveStoryExpansionKey(name, zoneName)
        local text = ((name or "") .. " " .. (zoneName or "")):lower()
        local dragonflightInfo = MR.GetExpansionInfo and MR:GetExpansionInfo("dragonflight") or nil
        local dragonflightLabel = dragonflightInfo and tostring(dragonflightInfo.label or ""):lower() or ""
        local twwInfo = MR.GetExpansionInfo and MR:GetExpansionInfo("tww") or nil
        local twwLabel = twwInfo and tostring(twwInfo.label or ""):lower() or ""
        if (dragonflightLabel ~= "" and text:find(dragonflightLabel, 1, true))
            or text:find("dragonflight", 1, true) or text:find("dragon isles", 1, true) or text:find("zskera", 1, true) then
            return "dragonflight"
        end
        if (twwLabel ~= "" and text:find(twwLabel, 1, true))
            or text:find("war within", 1, true) or text:find("khaz algar", 1, true) or text:find("dorn", 1, true)
            or text:find("hallowfall", 1, true) or text:find("azj", 1, true) or text:find("undermine", 1, true)
            or text:find("k'aresh", 1, true) then
            return "tww"
        end
        return "midnight"
    end

    local function AreStoryCampaignsEnabled(expansionKey)
        local charDB = MR.db and MR.db.char
        if not charDB then
            return true
        end
        local savedPreference = MR.GetStoryCampaignsEnabledPreference and MR:GetStoryCampaignsEnabledPreference(expansionKey)
        if savedPreference ~= nil then
            return savedPreference ~= false
        end

        local storage = MR.GetActiveModuleStorage and MR:GetActiveModuleStorage(expansionKey) or charDB.modules
        local sawDisabled = false
        for key, state in pairs(storage or {}) do
            if type(key) == "string" and key:match("^story_campaign_") and type(state) == "table" then
                if state.enabled == true then
                    if MR.SetStoryCampaignsEnabledPreference then
                        MR:SetStoryCampaignsEnabledPreference(true, expansionKey)
                    end
                    return true
                elseif state.enabled == false then
                    sawDisabled = true
                end
            end
        end

        if sawDisabled then
            if MR.SetStoryCampaignsEnabledPreference then
                MR:SetStoryCampaignsEnabledPreference(false, expansionKey)
            end
            return false
        end
        return true
    end

    TryRegisterCampaigns = function()
        if not C_CampaignInfo or not C_QuestLine or not C_QuestLine.IsComplete then return end
        local configFrame = MR.GetConfigFrame and MR:GetConfigFrame() or nil
        local configVisible = configFrame and configFrame.IsShown and configFrame:IsShown()
        local trackingVisible = MR.HasVisibleMainTrackingSurface and MR:HasVisibleMainTrackingSurface()
        if not trackingVisible and not configVisible then
            MR._storyCampaignRegistrationDirty = true
            if MR.MarkBackgroundDataDirty then MR:MarkBackgroundDataDirty() end
            return
        end
        if not (MR.db and MR.db.char and MR.db.char.progress) then
            ScheduleCampaignRegister(1)
            return
        end
        local ids = CollectCampaignIDs()
        if not ids or #ids == 0 then
            if retryAttempts < 6 then
                retryAttempts = retryAttempts + 1
                ScheduleCampaignRegister(math.min(12, 1 + (retryAttempts * 2)))
            end
            return
        end
        local didRegister = false
        local registeredAny = false
        for _, campaignId in ipairs(ids) do
            if registeredCampaigns[campaignId] then
                local mod = registeredCampaigns[campaignId]
                if MR:IsModuleEnabled(mod.key) and ScanCampaign(mod) then
                    didRegister = true
                end
            else
                local info = C_CampaignInfo.GetCampaignInfo and C_CampaignInfo.GetCampaignInfo(campaignId)
                local chapterIds = C_CampaignInfo.GetChapterIDs and C_CampaignInfo.GetChapterIDs(campaignId)
                    or (C_CampaignInfo.GetCampaignChapterIDs and C_CampaignInfo.GetCampaignChapterIDs(campaignId))
                if chapterIds and #chapterIds > 0 then
                    local name = (info and info.name and info.name ~= "") and info.name or (L["Story_CampaignPrefix"] .. campaignId)
                    local expansionKey = ResolveStoryExpansionKey(name)
                    local storyCampaignsEnabled = AreStoryCampaignsEnabled(expansionKey)
                    local label = L["Story_StoryPrefix"] .. name
                    local rows = {}
                    for _, chapterId in ipairs(chapterIds) do
                        local ch = C_CampaignInfo.GetCampaignChapterInfo and C_CampaignInfo.GetCampaignChapterInfo(chapterId)
                        local chapterName = (ch and ch.name and ch.name ~= "") and ch.name or (L["Story_ChapterPrefix"] .. chapterId)
                        table.insert(rows, {
                            key = "ch_" .. chapterId,
                            label = "|cffffff88" .. chapterName .. ":|r",
                            max = 1,
                        })
                    end
                    local mod = {
                        key = "story_campaign_" .. campaignId,
                        expansionKey = expansionKey,
                        label = label,
                        labelColor = "#ffff99",
                        configGroup = "story",
                        defaultEnabled = storyCampaignsEnabled,
                        resetType = "never",
                        defaultOpen = true,
                        skipRegisterScan = true,
                        scanReturnsChanged = true,
                        rows = rows,
                        _chapterIds = chapterIds,
                        onScan = function(self) return ScanCampaign(self) end,
                        isVisible = function(self)
                            for _, chapterId in ipairs(self._chapterIds) do
                                if not C_QuestLine.IsComplete(chapterId) then return true end
                            end
                            return false
                        end,
                    }
                    MR:RegisterModule(mod)
                    registeredCampaigns[campaignId] = mod
                    registeredAny = true
                    if MR:IsModuleEnabled(mod.key) and ScanCampaign(mod) then
                        didRegister = true
                    end
                end
            end
        end
        if didRegister then
            if MR.RequestUIRefresh then
                MR:RequestUIRefresh(0.05)
            elseif MR.RefreshUI then
                MR:RefreshUI()
            end
        end
        if registeredAny and MR.RequestConfigRepopulate then
            MR:RequestConfigRepopulate(nil, 0.05)
        end
    end

    function MR:RefreshStoryCampaignRegistration()
        MR._storyCampaignRegistrationDirty = nil
        TryRegisterCampaigns()
    end

    if CreateFrame then
        local eventFrame = CreateFrame("Frame")
        eventFrame:RegisterEvent("PLAYER_LOGIN")
        eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
        eventFrame:RegisterEvent("QUEST_LOG_UPDATE")
        eventFrame:SetScript("OnEvent", function(_, event)
            local configFrame = MR.GetConfigFrame and MR:GetConfigFrame() or nil
            local configVisible = configFrame and configFrame.IsShown and configFrame:IsShown()
            local trackingVisible = MR.HasVisibleMainTrackingSurface and MR:HasVisibleMainTrackingSurface()
            if not trackingVisible and not configVisible then
                MR._storyCampaignRegistrationDirty = true
                if MR.MarkBackgroundDataDirty then MR:MarkBackgroundDataDirty() end
                return
            end
            if event == "PLAYER_LOGIN" then
                retryAttempts = 0
                ScheduleCampaignRegister(1)
            elseif event == "PLAYER_ENTERING_WORLD" then
                ScheduleCampaignRegister(1)
            elseif event == "QUEST_LOG_UPDATE" then
                ScheduleCampaignRegister(0.5)
            end
        end)
    end
end
