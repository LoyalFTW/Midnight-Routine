local _, ns = ...
if ns.Inactive then return end
local tracking = ns.Tracking

tracking.installers.WeeklyRewards = function(MR)
    local rewardsByQuest = {}
    local flagQuests = {}

    for _, mod in ipairs(MR.modules) do
        for _, row in ipairs(mod.rows) do
            local reward = row.weeklyReward
            if reward and (not row.patchKey or MR:IsPatchAvailable(row.patchKey)) then
                for _, questID in ipairs(reward.questIds or row.questIds) do
                    local key = reward.perQuest and questID or reward.key or row.key
                    rewardsByQuest[questID] = key
                    if not reward.turnInOnly then
                        flagQuests[questID] = key
                    end
                end
                for _, questID in ipairs(reward.turnInQuestIds or {}) do
                    rewardsByQuest[questID] = reward.key or row.key
                end
            end
        end
    end

    local function IsSameWeek(first, second)
        return first and second and first > 0 and second > 0 and math.abs(first - second) <= 300
    end

    local function GetClaims(week, create)
        local global = MR.db and MR.db.global
        local saved = global and global.weeklyRewardClaims
        if saved and IsSameWeek(saved.week, week) then
            return saved.claims
        end
        if global and create and week > 0 then
            local claims = {}
            global.weeklyRewardClaims = { week = week, claims = claims }
            return claims
        end
    end

    local function SaveClaim(claims, key, character)
        if not claims[key] then
            claims[key] = character
            return true
        end
        return false
    end

    local function RefreshRewardSurfaces()
        tracking:Fire("StatsInvalidated")
        tracking:Fire("DataChanged")
        tracking:Fire("WarbandBoardRefreshRequested")
    end

    local backfilledWeek
    local scanTimer

    function MR:OnWeeklyRewardQuestDataChanged()
        local week = self:GetCurrentWeekKey()
        local claims = GetClaims(week, true)
        if not claims then return end

        local changed = false
        if not IsSameWeek(backfilledWeek, week) then
            backfilledWeek = week
            for charKey, character in pairs(self:GetCharacters() or {}) do
                if type(character) == "table" and IsSameWeek(tonumber(character.lastResetAt), week) then
                    for _, completions in pairs(character.questTurnInCompletions or {}) do
                        for questID, complete in pairs(completions) do
                            local key = rewardsByQuest[questID]
                            if complete == true and key and SaveClaim(claims, key, charKey) then
                                changed = true
                            end
                        end
                    end
                end
            end
        end

        local delay = (self._scanSuppressedUntil or 0) - GetTime()
        if delay > 0 then
            if not scanTimer then
                scanTimer = self:ScheduleTimer(function()
                    scanTimer = nil
                    self:OnWeeklyRewardQuestDataChanged()
                end, delay + 0.1)
            end
        elseif C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
            local charKey = self:GetCurrentCharacterKey()
            for questID, key in pairs(flagQuests) do
                if not claims[key] and C_QuestLog.IsQuestFlaggedCompleted(questID) then
                    changed = SaveClaim(claims, key, charKey) or changed
                end
            end
        end

        if changed then
            RefreshRewardSurfaces()
        end
    end

    function MR:OnWeeklyRewardQuestTurnedIn(_, questID)
        local key = rewardsByQuest[questID]
        if not key then return end

        local claims = GetClaims(self:GetCurrentWeekKey(), true)
        if claims and SaveClaim(claims, key, self:GetCurrentCharacterKey()) then
            RefreshRewardSurfaces()
        end
    end

    function MR:GetWarbandWeeklyProgress(row)
        local reward = row.weeklyReward
        if not (reward and reward.warbandComplete) then return nil end

        local claims = GetClaims(self:GetCurrentWeekKey(), false)
        if claims and claims[reward.key or row.key] then
            return row.max
        end
    end

    function MR:ShouldHideClaimedWeeklyReward(mod, row, charKey, character)
        local reward = row.weeklyReward
        if not reward or reward.warbandComplete or not self.db.profile.hideWeekliesAfterFirstReward then return false end

        local week = self:GetCurrentWeekKey()
        local claims = GetClaims(week, false)
        if not claims then return false end

        charKey = charKey or self:GetMainAltViewCharacterKey() or self:GetCurrentCharacterKey()
        local progress
        if reward.applies or reward.perQuest then
            character = character or self:GetMainFrameProgressSource()
            if character and IsSameWeek(tonumber(character.lastResetAt), week) then
                progress = character.progress and character.progress[mod.key]
            end
        end
        if reward.applies and not reward.applies(progress) then return false end

        if reward.perQuest then
            local active = progress and progress[reward.activeQuestIdsKey]
            if active then
                for questID in active:gmatch("%d+") do
                    local claimedBy = claims[tonumber(questID)]
                    if not claimedBy or claimedBy == charKey then return false end
                end
                return true
            end
            local claimedElsewhere = false
            for _, questID in ipairs(reward.questIds or row.questIds) do
                local claimedBy = claims[questID]
                if claimedBy == charKey then return false end
                claimedElsewhere = claimedElsewhere or claimedBy ~= nil
            end
            return claimedElsewhere
        end

        local claimedBy = claims[reward.key or row.key]
        return claimedBy ~= nil and claimedBy ~= charKey
    end

    tracking.RegisterCallback(MR, "ResetApplied", function(_, resetType)
        if resetType == "weekly" then
            MR:OnWeeklyRewardQuestDataChanged()
            tracking:Fire("WarbandBoardRefreshRequested")
        end
    end)
end
