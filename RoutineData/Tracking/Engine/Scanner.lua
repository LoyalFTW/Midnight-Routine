local _, addonNS = ...
local tracking = addonNS.Tracking
local env = tracking.env

tracking.installers.Scanner = function(MR, context)
    local CoreData = assert(context.progressData, "Routine tracking engine requires progress helpers")
    local DeepCopy = CoreData.DeepCopy
    local SetProgressValue = CoreData.SetProgressValue
    local PruneProgressStore = CoreData.PruneProgressStore

    local reportedScanFailures = {}

    local function ReportScanFailure(source, err)
        if reportedScanFailures[source] then
            return
        end
        reportedScanFailures[source] = true
        tracking:Fire("TrackingFailure", source, err)
    end

    local function WriteProgress(progress, modKey, rowKey, val, overrides)
        if overrides and overrides[modKey] then
            local mo = tonumber(overrides[modKey][rowKey])
            if mo and mo > val then val = mo end
        end
        return SetProgressValue(progress, modKey, rowKey, val)
    end

    function MR:WriteScanProgress(moduleKey, rowKey, value)
        local progress = self:GetProgressBucket(moduleKey, rowKey)
        local overrides = self:GetManualOverrideBucket(moduleKey, rowKey)
        return WriteProgress(progress, moduleKey, rowKey, value, overrides)
    end

    local function SafeModuleScan(mod)
        local ok, changed = pcall(mod.onScan, mod)
        if not ok then
            ReportScanFailure(mod.key or "?", changed)
        end

        local restored = false
        for _, row in ipairs(mod.rows or {}) do
            local moduleKey = row.progressModuleKey or mod.key
            local overrides = MR:GetManualOverrideBucket(moduleKey, row.key)
            if overrides[moduleKey] and tonumber(overrides[moduleKey][row.key]) then
                local progress = MR:GetProgressBucket(moduleKey, row.key)
                local current = progress[moduleKey] and tonumber(progress[moduleKey][row.key]) or 0
                if MR:WriteScanProgress(moduleKey, row.key, current or 0) then
                    restored = true
                end
            end
        end

        if not ok then
            return restored
        end
        return changed == true or restored
    end

    local function ValuesEqual(a, b)
        if a == b then
            return true
        end

        if type(a) ~= type(b) then
            return false
        end

        if type(a) ~= "table" then
            return false
        end

        for key, value in pairs(a) do
            if not ValuesEqual(value, b[key]) then
                return false
            end
        end

        for key in pairs(b) do
            if a[key] == nil then
                return false
            end
        end

        return true
    end

    local function RowScanSignature(row)
        if not row then
            return ""
        end

        local color = row.countColor
        local colorSig
        if type(color) == "table" then
            colorSig = tostring(color[1]) .. "," .. tostring(color[2]) .. "," .. tostring(color[3]) .. "," .. tostring(color[4])
        else
            colorSig = tostring(color)
        end

        local visible = row.isVisible and row.isVisible() or nil
        return colorSig
            .. "\031" .. tostring(row.countText)
            .. "\031" .. tostring(visible)
            .. "\031" .. tostring(row.max)
            .. "\031" .. tostring(row.note)
    end

    local function SyncLiveRows(self, progress, mod)
        local mdb = progress[mod.key]
        if not mdb then
            return false
        end

        local dirty = false
        for _, row in ipairs(mod.rows or {}) do
            if row.liveKey and row.liveKey ~= row.key and mdb[row.liveKey] ~= nil then
                local rowMax = row.max or mdb[row.liveKey]
                local capped = row.noMax and mdb[row.liveKey] or math.min(mdb[row.liveKey], rowMax)
                if WriteProgress(progress, mod.key, row.key, capped, self.db.char.manualOverrides) then
                    dirty = true
                end
            end
        end
        return dirty
    end

    local function UpdateCurrencyProgressForRow(self, progress, mod, row)
        local info = C_CurrencyInfo.GetCurrencyInfo(row.currencyId)
        if not info then
            return false
        end

        local dirty = false
        local wallet  = info.quantity or 0
        local weekly  = info.quantityEarnedThisWeek or 0
        local weeklyCap = (info.maxWeeklyQuantity and info.maxWeeklyQuantity > 0)
                          and info.maxWeeklyQuantity or nil
        local capProgress, dynamicCap = tracking.API:GetCurrencyCapProgress(info)
        local raw = wallet

        if row.noMax then
            if mod.key == "currencies" then
                if SetProgressValue(progress, mod.key, row.key .. "_displayCap", dynamicCap or 0) then
                    dirty = true
                end
                if SetProgressValue(progress, mod.key, row.key .. "_capProgress", capProgress or 0) then
                    dirty = true
                end
            end
        elseif dynamicCap then
            raw = capProgress
            if row.max ~= dynamicCap then
                row.max = dynamicCap
                dirty = true
            end
        end

        local walletKey = row.key .. "_wallet"
        local previousWallet = progress[mod.key] and progress[mod.key][walletKey]

        if SetProgressValue(progress, mod.key, walletKey, wallet) then
            dirty = true
        end

        if row.trackWeeklyEarned then
            local collectedKey = row.key .. "_collected"
            local trackingCap = row.weeklyCap or weeklyCap or row.max
            local collected = progress[mod.key] and tonumber(progress[mod.key][collectedKey]) or 0

            if previousWallet ~= nil and wallet > previousWallet then
                collected = collected + (wallet - previousWallet)
            end

            collected = math.max(collected, weekly)
            if trackingCap and trackingCap > 0 then
                collected = math.min(collected, trackingCap)
            end

            if SetProgressValue(progress, mod.key, collectedKey, collected) then
                dirty = true
            end
        end

        local val = row.noMax and raw or math.min(raw, row.max or raw)
        if WriteProgress(progress, mod.key, row.key, val, self.db.char.manualOverrides) then
            dirty = true
        end

        return dirty
    end

    local function UpdateQuestProgressForRow(self, progress, mod, row)
        local progressModuleKey = row.progressModuleKey or mod.key
        local completions = self.db.char.questTurnInCompletions
        local confirmed = completions and completions[mod.key]
        local function IsCompleted(questId)
            return (confirmed and confirmed[questId] == true) or C_QuestLog.IsQuestFlaggedCompleted(questId)
        end
        local done = 0
        if row.questIds then
            if row.orderedQuestSequence then
                for _, qid in ipairs(row.questIds) do
                    if not IsCompleted(qid) then
                        break
                    end
                    done = done + (row.questWeights and row.questWeights[qid] or 1)
                end
            else
                for _, qid in ipairs(row.questIds) do
                    if IsCompleted(qid) then
                        done = done + (row.questWeights and row.questWeights[qid] or 1)
                    end
                end
            end
        end

        local value = math.min(done, row.max or done)
        local progressBucket = (self.GetProgressBucket and self:GetProgressBucket(progressModuleKey, row.key)) or progress
        local overridesBucket = (self.GetManualOverrideBucket and self:GetManualOverrideBucket(progressModuleKey, row.key)) or self.db.char.manualOverrides

        if (row.accountWideComplete or row.preserveCompletion) and value == 0 then
            local existing = progressBucket[progressModuleKey] and progressBucket[progressModuleKey][row.key] or 0
            if existing > 0 then
                return false
            end
        end

        return WriteProgress(progressBucket, progressModuleKey, row.key, value, overridesBucket)
    end

    local function UpdateItemProgressForRow(self, progress, mod, row)
        local count = 0
        if C_Item and C_Item.GetItemCount then
            count = C_Item.GetItemCount(row.itemId, false, false, true) or 0
        elseif GetItemCount then
            count = GetItemCount(row.itemId, false, false, true) or 0
        end

        local value = row.noMax and count or math.min(count, row.max or count)
        return WriteProgress(progress, mod.key, row.key, value, self.db.char.manualOverrides)
    end

    local function AddIndexedRow(index, id, mod, row)
        if not id then return end
        local entries = index[id]
        if not entries then
            entries = {}
            index[id] = entries
        end
        entries[#entries + 1] = { mod = mod, row = row }
    end

    local function RebuildTrackingRowIndexes(self)
        local indexes = {
            quests = {},
            currencies = {},
            items = {},
        }
        for _, mod in ipairs(self.modules) do
            if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                env.primeProfessionKnowledgeLabels(mod)
                for _, row in ipairs(mod.rows or {}) do
                    for _, questId in ipairs(row.questIds or {}) do
                        AddIndexedRow(indexes.quests, questId, mod, row)
                    end
                    AddIndexedRow(indexes.currencies, row.currencyId, mod, row)
                    if not row.noItemProgress then
                        AddIndexedRow(indexes.items, row.itemId, mod, row)
                    end
                end
            end
        end
        self._trackingRowIndexes = indexes
        self._trackingRowIndexesDirty = nil
        return indexes
    end

    local function GetIndexedRows(self, kind, id)
        if id == nil then return nil end
        local indexes = self._trackingRowIndexes
        if not indexes or self._trackingRowIndexesDirty then
            indexes = RebuildTrackingRowIndexes(self)
        end
        return indexes[kind][id] or {}
    end

    function MR:PrimeModuleData(mod)
        if not (mod and self.db and self.db.char and self.db.char.progress) then
            return false
        end
        env.primeProfessionKnowledgeLabels(mod)

        local progress = self.db.char.progress
        local dirty = false
        for _, row in ipairs(mod.rows or {}) do
            if row.questIds and not row.turnInTracked then
                dirty = UpdateQuestProgressForRow(self, progress, mod, row) or dirty
            elseif row.questIds and row.turnInTracked and row.allowQuestFlagBackfill then
                local progressModuleKey = row.progressModuleKey or mod.key
                local progressBucket = (self.GetProgressBucket and self:GetProgressBucket(progressModuleKey, row.key)) or progress
                local currentValue = progressBucket[progressModuleKey] and progressBucket[progressModuleKey][row.key] or 0
                if currentValue <= 0 then
                    dirty = UpdateQuestProgressForRow(self, progress, mod, row) or dirty
                end
            end
            if row.currencyId then
                dirty = UpdateCurrencyProgressForRow(self, progress, mod, row) or dirty
            end
            if row.itemId and not row.noItemProgress then
                dirty = UpdateItemProgressForRow(self, progress, mod, row) or dirty
            end
        end

        if mod.onScan then
            dirty = (SafeModuleScan(mod) == true) or dirty
        end

        tracking:Fire("StatsInvalidated")
        return dirty
    end

    function MR:RequestScan(delay)
        delay = tonumber(delay) or 0

        if self._scanSuppressedUntil then
            local remaining = self._scanSuppressedUntil - GetTime()
            if remaining > delay then
                delay = remaining + 0.1
            end
        end

        if delay > 0 then
            local targetAt = GetTime() + delay

            if self._requestedScanTimer and self._requestedScanAt and self._requestedScanAt <= targetAt then
                return
            end

            if self._requestedScanTimer then
                self:CancelTimer(self._requestedScanTimer)
            end
            self._requestedScanAt = targetAt
            self._requestedScanTimer = self:ScheduleTimer(function()
                self._requestedScanTimer = nil
                self._requestedScanAt = nil
                self:Scan()
            end, delay)
            return
        end

        self:Scan()
    end





    local function ListContains(list, value)
        for i = 1, #list do
            if list[i] == value then
                return true
            end
        end
        return false
    end

    function MR:GetCurrentEncounterDifficulty()
        if type(GetInstanceInfo) ~= "function" then return nil end
        local _, instanceType, difficultyId = GetInstanceInfo()
        if instanceType ~= "raid" and instanceType ~= "party" then return nil end
        difficultyId = tonumber(difficultyId)
        if not difficultyId or difficultyId == 0 then return nil end
        return difficultyId
    end

    function MR:NoteEncounterKill(encounterId)
        encounterId = tonumber(encounterId)
        if not (encounterId and self.db and self.db.char) then return end
        local now = (GetServerTime and GetServerTime()) or time()
        local kills = self.db.char.encounterKillsAt or {}
        self.db.char.encounterKillsAt = kills
        local resetAt = self.GetLastResetTimestamp and self:GetLastResetTimestamp()
        if resetAt then
            for id, killedAt in pairs(kills) do
                if (tonumber(killedAt) or 0) < resetAt then kills[id] = nil end
            end
        end
        kills[encounterId] = now
        if type(GetInstanceInfo) == "function" and self.db.global then
            local instanceMapId = select(8, GetInstanceInfo())
            instanceMapId = tonumber(instanceMapId)
            if instanceMapId and instanceMapId > 0 then
                self.db.global.encounterInstanceMaps = self.db.global.encounterInstanceMaps or {}
                self.db.global.encounterInstanceMaps[encounterId] = instanceMapId
            end
        end
    end

    function MR:WasEncounterKilledThisWeek(encounterId)
        encounterId = tonumber(encounterId)
        local kills = encounterId and self.db and self.db.char and self.db.char.encounterKillsAt
        local killedAt = kills and tonumber(kills[encounterId])
        if not killedAt then return false end
        local resetAt = self.GetLastResetTimestamp and self:GetLastResetTimestamp()
        return resetAt ~= nil and killedAt >= resetAt
    end

    function MR:ScanAutoUpdateInstanceRows(changedQuestId, changedEncounterId, difficultyId)
        if not (self and self.db and self.db.char and self.db.char.progress) then
            return
        end

        if changedEncounterId and not difficultyId then
            difficultyId = self:GetCurrentEncounterDifficulty()
        end
        if difficultyId and MR.CANONICAL_DIFFICULTY then
            difficultyId = MR.CANONICAL_DIFFICULTY[difficultyId] or difficultyId
        end
        if changedEncounterId then
            self:NoteEncounterKill(changedEncounterId)
        end
        local progress = self.db.char.progress
        for _, mod in ipairs(self.modules) do
            if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                for _, row in ipairs(mod.rows) do

                    if row.autoUpdateInstances and row.questIds
                        and (changedQuestId == nil or ListContains(row.questIds, changedQuestId)) then
                        if not row.turnInTracked then
                            UpdateQuestProgressForRow(self, progress, mod, row)
                        elseif row.allowQuestFlagBackfill then
                            local progressModuleKey = row.progressModuleKey or mod.key
                            local progressBucket = (self.GetProgressBucket and self:GetProgressBucket(progressModuleKey, row.key)) or progress
                            local cur = progressBucket[progressModuleKey] and progressBucket[progressModuleKey][row.key] or 0
                            if cur <= 0 then
                                UpdateQuestProgressForRow(self, progress, mod, row)
                            end
                        end
                    end

                    if row.encounterIds and changedEncounterId
                        and ListContains(row.encounterIds, changedEncounterId) then

                        local diffOk = (not row.encounterDifficulties) or (difficultyId ~= nil and row.encounterDifficulties[difficultyId] == true)
                        if diffOk then
                            local progressModuleKey = row.progressModuleKey or mod.key
                            local progressBucket = (self.GetProgressBucket and self:GetProgressBucket(progressModuleKey, row.key)) or progress
                            if not progressBucket[progressModuleKey] then progressBucket[progressModuleKey] = {} end
                            local cur = progressBucket[progressModuleKey][row.key] or 0
                            local maxVal = row.max or 1

                            if difficultyId and row.taskId then
                                if self.db then
                                    local diffProgress
                                    if row.accountWideComplete then
                                        self.db.global.customTaskDiffProgress = self.db.global.customTaskDiffProgress or {}
                                        diffProgress = self.db.global.customTaskDiffProgress
                                    elseif self.db.char then
                                        self.db.char.customTaskDiffProgress = self.db.char.customTaskDiffProgress or {}
                                        diffProgress = self.db.char.customTaskDiffProgress
                                    end
                                    local key = row.key or tostring(row.taskId)
                                    if diffProgress then
                                        diffProgress[key] = diffProgress[key] or {}
                                        local diffState = diffProgress[key]
                                        if not diffState[difficultyId] then
                                            diffState[difficultyId] = true
                                            if cur < maxVal then
                                                progressBucket[progressModuleKey][row.key] = cur + 1
                                                tracking:Fire("StatsInvalidated")
                                            end
                                        end
                                    end
                                end
                            elseif not row.taskId then
                                if cur < maxVal then
                                    progressBucket[progressModuleKey][row.key] = maxVal
                                    tracking:Fire("StatsInvalidated")
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    function MR:RefreshCurrencyProgress(currencyId, refreshUI)
        if not (self and self.db and self.db.char and self.db.char.progress) then
            return false
        end

        local progress = self.db.char.progress
        local dirty = false
        local indexedRows = GetIndexedRows(self, "currencies", currencyId)

        if indexedRows then
            for _, entry in ipairs(indexedRows) do
                local mod, row = entry.mod, entry.row
                if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                    if UpdateCurrencyProgressForRow(self, progress, mod, row) then
                        dirty = true
                    end
                end
            end
        else
            for _, mod in ipairs(self.modules) do
                if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                    for _, row in ipairs(mod.rows) do
                        if row.currencyId and UpdateCurrencyProgressForRow(self, progress, mod, row) then
                            dirty = true
                        end
                    end
                end
            end
        end

        if dirty then
            tracking:Fire("StatsInvalidated")
            if refreshUI ~= false then
                tracking:Fire("UIRefreshNeeded")
            end
        end

        return dirty
    end

    function MR:RecordQuestTurnInProgress(questId)
        if not (questId and self.db and self.db.char and self.db.char.progress) then return false end
        local dirty = false
        for _, entry in ipairs(GetIndexedRows(self, "quests", questId) or {}) do
            local mod, row = entry.mod, entry.row
            if not row.turnInTracked and (env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule) then
                local completions = self.db.char.questTurnInCompletions
                if not completions then
                    completions = {}
                    self.db.char.questTurnInCompletions = completions
                end
                completions[mod.key] = completions[mod.key] or {}
                completions[mod.key][questId] = true
                if UpdateQuestProgressForRow(self, self.db.char.progress, mod, row) then dirty = true end
            end
        end
        if dirty then tracking:Fire("StatsInvalidated") end
        return dirty
    end

    function MR:RefreshQuestProgress(questId, refreshUI)
        if not (self and self.db and self.db.char and self.db.char.progress) then
            return false
        end

        local progress = self.db.char.progress
        local dirty = false
        local indexedRows = GetIndexedRows(self, "quests", questId)

        local function UpdateRow(mod, row)
            if row.turnInTracked and row.allowQuestFlagBackfill then
                local progressModuleKey = row.progressModuleKey or mod.key
                local progressBucket = (self.GetProgressBucket and self:GetProgressBucket(progressModuleKey, row.key)) or progress
                local currentValue = progressBucket[progressModuleKey] and progressBucket[progressModuleKey][row.key] or 0
                if currentValue <= 0 and UpdateQuestProgressForRow(self, progress, mod, row) then
                    dirty = true
                end
            elseif not row.turnInTracked then
                if UpdateQuestProgressForRow(self, progress, mod, row) then
                    dirty = true
                end
            end
        end

        if indexedRows then
            for _, entry in ipairs(indexedRows) do
                local mod, row = entry.mod, entry.row
                if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                    UpdateRow(mod, row)
                end
            end
        else
            for _, mod in ipairs(self.modules) do
                if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                    for _, row in ipairs(mod.rows) do
                        if row.questIds then
                            UpdateRow(mod, row)
                        end
                    end
                end
            end
        end

        if dirty then
            tracking:Fire("StatsInvalidated")
            if refreshUI ~= false then
                tracking:Fire("UIRefreshNeeded")
            end
        end

        return dirty
    end

    function MR:RefreshItemProgress(itemId, refreshUI)
        if not (self and self.db and self.db.char and self.db.char.progress) then
            return false
        end

        local progress = self.db.char.progress
        local dirty = false
        local indexedRows = GetIndexedRows(self, "items", itemId)

        if indexedRows then
            for _, entry in ipairs(indexedRows) do
                local mod, row = entry.mod, entry.row
                if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                    if UpdateItemProgressForRow(self, progress, mod, row) then
                        dirty = true
                    end
                end
            end
        else
            for _, mod in ipairs(self.modules) do
                if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                    for _, row in ipairs(mod.rows) do
                        if row.itemId and not row.noItemProgress and UpdateItemProgressForRow(self, progress, mod, row) then
                            dirty = true
                        end
                    end
                end
            end
        end

        if dirty then
            tracking:Fire("StatsInvalidated")
            if refreshUI ~= false then
                tracking:Fire("UIRefreshNeeded")
            end
        end

        return dirty
    end

    function MR:RefreshModuleScans(moduleKeys, refreshUI)
        if not (self and self.db and self.db.char and self.db.char.progress and moduleKeys) then
            return false
        end

        self._moduleScanPassCount = (self._moduleScanPassCount or 0) + 1
        local dirty = false
        for _, moduleKey in ipairs(moduleKeys) do
            local mod = self.moduleByKey and self.moduleByKey[moduleKey]
            if mod and mod.onScan and env.isModuleEnabled(moduleKey) then
                self._moduleScanModuleCount = (self._moduleScanModuleCount or 0) + 1
                if not self.db.char.progress[moduleKey] then
                    self.db.char.progress[moduleKey] = {}
                end
                local beforeProgress
                local beforeRows
                if not mod.scanReturnsChanged then
                    beforeProgress = DeepCopy(self.db.char.progress[moduleKey])
                    beforeRows = {}
                    for _, row in ipairs(mod.rows or {}) do
                        beforeRows[row.key] = RowScanSignature(row)
                    end
                end

                local moduleChanged = SafeModuleScan(mod) == true
                if SyncLiveRows(self, self.db.char.progress, mod) then
                    moduleChanged = true
                end

                self.db.char.rowVisibility = self.db.char.rowVisibility or {}
                self.db.char.rowVisibility[moduleKey] = self.db.char.rowVisibility[moduleKey] or {}
                local visibilityBucket = self.db.char.rowVisibility[moduleKey]
                for _, row in ipairs(mod.rows or {}) do
                    local currentVisible
                    if row.isVisible then
                        currentVisible = row.isVisible() == true
                    end
                    if visibilityBucket[row.key] ~= currentVisible then
                        moduleChanged = true
                    end
                    visibilityBucket[row.key] = currentVisible
                end

                if not mod.scanReturnsChanged then
                    local afterProgress = self.db.char.progress[moduleKey]
                    if not ValuesEqual(beforeProgress, afterProgress) then
                        moduleChanged = true
                    end
                    if not moduleChanged then
                        for _, row in ipairs(mod.rows or {}) do
                            if beforeRows[row.key] ~= RowScanSignature(row) then
                                moduleChanged = true
                                break
                            end
                        end
                    end
                end

                if moduleChanged then
                    env.noteRefreshSource("ModuleScanChanged:" .. moduleKey)
                end
                dirty = dirty or moduleChanged
            end
        end

        PruneProgressStore(self.db.char.progress)
        if self.db.global then
            PruneProgressStore(self.db.global.customTaskProgress)
        end

        if dirty then
            tracking:Fire("StatsInvalidated")
            if refreshUI then
                tracking:Fire("DataRefreshRequested")
            end
        end

        return dirty
    end

    local function RunScanPass(self)
        self.db.char.lastSyncAt = GetServerTime()
        if not self.isForever and self.RefreshCurrentMythicPlusScore then
            self:RefreshCurrentMythicPlusScore()
        end
        if self.RefreshCurrentGold then
            self:RefreshCurrentGold()
        end
        local beforeProgress = DeepCopy(self.db.char.progress)
        local beforeRows = {}
        for _, mod in ipairs(self.modules) do
            if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                local rows = {}
                beforeRows[mod.key] = rows
                for _, row in ipairs(mod.rows or {}) do
                    rows[row.key] = RowScanSignature(row)
                end
            end
        end
        local now = GetTime and GetTime() or 0
        local concentrationChanged = false
        if not self.isForever and (not self._lastProfessionConcentrationRefreshAt
            or (now - self._lastProfessionConcentrationRefreshAt) > 1) then
            concentrationChanged = self:RefreshProfessionConcentration()
        end

        local progress = self.db.char.progress

        for _, mod in ipairs(self.modules) do
            if env.isModuleEnabled(mod.key) or mod.customTaskCategoryModule then
                for _, row in ipairs(mod.rows) do
                if row.questIds and not row.turnInTracked then
                    UpdateQuestProgressForRow(self, progress, mod, row)
                elseif row.questIds and row.turnInTracked and row.allowQuestFlagBackfill then
                    local progressModuleKey = row.progressModuleKey or mod.key
                    local currentValue = progress[progressModuleKey] and progress[progressModuleKey][row.key] or 0
                    if currentValue <= 0 then
                        UpdateQuestProgressForRow(self, progress, mod, row)
                    end
                end
                if row.currencyId then
                    UpdateCurrencyProgressForRow(self, progress, mod, row)
                end
                if row.itemId and not row.noItemProgress then
                    UpdateItemProgressForRow(self, progress, mod, row)
                end
                end

                if mod.onScan then
                    SafeModuleScan(mod)
                end

                SyncLiveRows(self, progress, mod)
            end
        end

        PruneProgressStore(progress)
        if self.db.global then
            PruneProgressStore(self.db.global.customTaskProgress)
        end

        local dirty = concentrationChanged == true or not ValuesEqual(beforeProgress, progress)
        if not dirty then
            for _, mod in ipairs(self.modules) do
                local moduleRows = beforeRows[mod.key]
                if moduleRows then
                    for _, row in ipairs(mod.rows or {}) do
                        if moduleRows[row.key] ~= RowScanSignature(row) then
                            dirty = true
                            break
                        end
                    end
                end
                if dirty then break end
            end
        end

        if dirty then tracking:Fire("DataRefreshRequested") end
        if not self.isForever then tracking:Fire("RaresChanged") end
        if not self.isForever then tracking:Fire("RenownChanged") end
    end

    function MR:Scan()
        if not (self.db and self.db.char) then
            return
        end

        if env.shouldDefer("scan") then
            return
        end

        if env.shouldSuspend() then
            self:ScanAutoUpdateInstanceRows(nil, nil)
            return
        end

        local now = GetTime and GetTime() or 0
        local minScanInterval = 0.25

        if self._requestedScanTimer then
            self:CancelTimer(self._requestedScanTimer)
            self._requestedScanTimer = nil
        end

        if self._scanInProgress then
            self._scanPending = true
            return
        end

        if self._lastScanAt and (now - self._lastScanAt) < minScanInterval then
            self._scanPending = true
            if not self._scanThrottleTimer then
                local delay = math.max(minScanInterval - (now - self._lastScanAt), 0.01)
                self._scanThrottleTimer = self:ScheduleTimer(function()
                    self._scanThrottleTimer = nil
                    if self._scanPending then
                        self._scanPending = nil
                        self:Scan()
                    end
                end, delay)
            end
            return
        end

        if self._scanSuppressedUntil then
            local remaining = self._scanSuppressedUntil - GetTime()
            if remaining > 0 then
                self:RequestScan(remaining + 0.1)
                return
            end
            self._scanSuppressedUntil = nil
        end

        self._scanCount = (self._scanCount or 0) + 1
        self._scanInProgress = true

        local ok, err = pcall(RunScanPass, self)

        self._lastScanAt = GetTime and GetTime() or now
        self._scanInProgress = nil

        if not ok then
            ReportScanFailure("Scan", err)
        end

        if self._scanPending and not self._scanThrottleTimer then
            self._scanPending = nil
            self._scanThrottleTimer = self:ScheduleTimer(function()
                self._scanThrottleTimer = nil
                self:Scan()
            end, minScanInterval)
        end
    end
end
