local addonName, ns = ...
if ns.Inactive then return end
local MR = ns.MR
local L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local tracking = ns.Tracking
local MoveArrayItem = ns.CoreInternals.MoveArrayItem
local EMPTY_PROGRESS = {}

local function ParseCharacterKey(charKey)
    return MR:ParseCharacterKey(charKey)
end

function ns.FormatCharacterLevel(level)
    if type(level) == "number" and level > 0 then
        return string.format(TOOLTIP_UNIT_LEVEL or "Level %s", level)
    end
end

local function GetRowWarbandCharacterName(charKey, charData, currentKey)
    local name = ParseCharacterKey(charKey)
    if charKey == currentKey then
        name = string.format("%s (%s)", name, L["AltBoard_Current"] or "Current")
    end

    local classColor = charData and charData.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[charData.classFile]
    if classColor and classColor.colorStr then
        name = string.format("|c%s%s|r", classColor.colorStr, name)
    end

    local levelText = ns.FormatCharacterLevel(charData.level)
    if levelText then
        name = string.format("%s (%s)", name, levelText)
    end
    return name
end

local function CustomTaskIdentity(task)
    if type(task) ~= "table" then
        return nil
    end

    local ids = {}
    local sourceIds = task.questIds or task.questId
    if type(sourceIds) == "table" then
        for _, id in ipairs(sourceIds) do
            ids[#ids + 1] = tonumber(id) or 0
        end
    elseif tonumber(sourceIds) then
        ids[1] = tonumber(sourceIds)
    end
    if task.orderedQuestSequence ~= true then
        table.sort(ids)
    end

    local encounters = {}
    for _, id in ipairs(type(task.encounterIds) == "table" and task.encounterIds or {}) do
        encounters[#encounters + 1] = tonumber(id) or 0
    end
    table.sort(encounters)

    local difficulties = {}
    for id, enabled in pairs(type(task.encounterDifficulties) == "table" and task.encounterDifficulties or {}) do
        if enabled == true then
            difficulties[#difficulties + 1] = tonumber(id) or 0
        end
    end
    table.sort(difficulties)

    return table.concat({
        tostring(task.label or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower(),
        tostring(tonumber(task.max) or 1),
        tostring(task.resetType or "weekly"),
        task.orderedQuestSequence == true and "ordered" or "unordered",
        table.concat(ids, ","),
        table.concat(encounters, ","),
        table.concat(difficulties, ","),
    }, "\031")
end

local function FindMatchingCharacterTaskKey(charData, identity)
    local match
    for _, task in ipairs(charData.customTasks or {}) do
        if CustomTaskIdentity(task) == identity then
            if match then
                return nil
            end
            match = tonumber(task.id)
        end
    end
    return match and ("task_" .. tostring(match)) or nil
end

function MR:GetRowWarbandStatuses(modKey, rowKey, rowMax, expanded, row)
    if not (self:GetCharacters() and modKey and rowKey) then
        return nil, 0
    end

    rowMax = tonumber(rowMax) or 0
    local currentKey = self:GetCurrentCharacterKey()
    local hiddenChars = (self.db.profile and self.db.profile.altBoardHiddenCharacters) or {}
    local showHidden = self.db.profile and self.db.profile.altBoardShowHidden == true
    local resetAt = self.GetLastResetTimestamp and self:GetLastResetTimestamp() or 0
    local isCustomTask = modKey == "custom_tasks" or (row and row.progressModuleKey == "custom_tasks")
    local progressKey = isCustomTask and "custom_tasks" or (row and row.progressModuleKey) or modKey
    local isSharedTask = isCustomTask and type(rowKey) == "string" and rowKey:match("^shared_task_%d+$") ~= nil
    local warbandProgress = row and row.weeklyReward and self:GetWarbandWeeklyProgress(row)
    local isAccountComplete = warbandProgress or (isSharedTask and row and row.accountWideComplete == true)
    local accountValue = warbandProgress
        or (isAccountComplete and self.GetProgress and tonumber(self:GetProgress("custom_tasks", rowKey)))
    if row and row.resetType == "none" then
        resetAt = 0
    elseif isCustomTask and row then
        if row.preserveCompletion then
            resetAt = 0
        elseif row.resetType == "daily" then
            resetAt = self.GetLastDailyTimestamp and self:GetLastDailyTimestamp() or 0
        end
    end
    local localTask = isCustomTask and not isSharedTask and row and row.taskId
        and self.GetCustomTaskById and self:GetCustomTaskById(row.taskId, "character") or nil
    local localIdentity = CustomTaskIdentity(localTask)
    local rows = {}
    local data = _G.RoutineData

    for charKey, charData in pairs(self:GetCharacters()) do
        if type(charData) == "table" and type(charData.progress) == "table"
            and (charKey == currentKey or showHidden or not hiddenChars[charKey])
            and not (data and data.IsCharacterHidden and data:IsCharacterHidden(charKey)) then
            local characterRowKey = rowKey
            if localIdentity and charKey ~= currentKey then
                characterRowKey = FindMatchingCharacterTaskKey(charData, localIdentity)
            end
            if not isCustomTask or isSharedTask or (characterRowKey and (charKey == currentKey or localIdentity)) then
                local modProgress = charData.progress[progressKey]
                local value = isAccountComplete and (accountValue or 0)
                    or (modProgress and tonumber(modProgress[characterRowKey])) or 0
                local lastSyncAt = tonumber(charData.lastSyncAt) or 0
                local stale = not isAccountComplete and resetAt > 0 and lastSyncAt > 0 and lastSyncAt < resetAt
                local complete = not (row and row.noMax) and rowMax > 0 and value >= rowMax
                local active = row and row.noMax and value > 0

                rows[#rows + 1] = {
                    key = charKey,
                    name = GetRowWarbandCharacterName(charKey, charData, currentKey),
                    value = value,
                    max = rowMax,
                    complete = complete,
                    active = active,
                    stale = stale,
                    current = charKey == currentKey,
                }
            end
        end
    end

    local orderIndex = self:GetAltBoardCharacterOrderIndex()
    table.sort(rows, function(a, b)
        if a.current ~= b.current then return a.current end
        if orderIndex then
            local aOrder = orderIndex[a.key] or math.huge
            local bOrder = orderIndex[b.key] or math.huge
            if aOrder ~= bOrder then return aOrder < bOrder end
        end
        if a.stale ~= b.stale then return not a.stale end
        if a.complete ~= b.complete then return a.complete end
        if a.active ~= b.active then return a.active end
        return (a.key or "") < (b.key or "")
    end)

    return rows, #rows
end

local function CleanAccountLabel(text)
    if type(text) ~= "string" then
        return tostring(text or "")
    end

    return text:gsub("|c%x%x%x%x%x%x%x%x(.-)%|r", "%1"):gsub("|[cCrR]%x*", "")
end

local professionLabelCache = {}

local function GetProfessionLabelBySkillLine(skillLineID)
    local cached = professionLabelCache[skillLineID]
    if cached then
        return cached
    end

    for _, expansion in ipairs(ns.AllExpansions or {}) do
        for _, profession in ipairs(expansion.professions or {}) do
            if profession.skillLine == skillLineID and profession.label then
                local label = CleanAccountLabel(profession.label)
                professionLabelCache[skillLineID] = label
                return label
            end
        end
    end

    if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
        local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(skillLineID)
        local label = info and (info.parentProfessionName or info.professionName)
        if type(label) == "string" and label ~= "" then
            label = CleanAccountLabel(label)
            professionLabelCache[skillLineID] = label
            return label
        end
    end

    if MR and MR.modules then
        for _, mod in ipairs(MR.modules) do
            if mod.profSkillLine == skillLineID and mod.label then
                local label = CleanAccountLabel(mod.label)
                professionLabelCache[skillLineID] = label
                return label
            end
        end
    end

    return nil
end

local function EstimateCurrencyQuantity(currencyInfo)
    if type(currencyInfo) ~= "table" then
        return 0, 0
    end

    local quantity = tonumber(currencyInfo.quantity) or 0
    local maxQuantity = tonumber(currencyInfo.maxQuantity) or 0
    local lastUpdated = tonumber(currencyInfo.lastUpdated) or 0
    local cycleMS = tonumber(currencyInfo.rechargingCycleDurationMS) or 0
    local amountPerCycle = tonumber(currencyInfo.rechargingAmountPerCycle) or 1
    if amountPerCycle <= 0 then
        amountPerCycle = 1
    end

    if maxQuantity <= 0 then
        return quantity, maxQuantity
    end

    if lastUpdated <= 0 or cycleMS <= 0 or amountPerCycle <= 0 then
        return math.min(quantity, maxQuantity), maxQuantity
    end

    local now = (GetServerTime and GetServerTime()) or time()
    local elapsed = math.max(0, now - lastUpdated)
    local estimated = quantity + (((elapsed * 1000) / cycleMS) * amountPerCycle)

    return math.min(estimated, maxQuantity), maxQuantity
end

local function IsAltBoardModule(mod)
    if not mod or not mod.key then
        return false
    end

    if mod.resetType == "weekly" then
        return true
    end

    if mod.key == "custom_tasks" then
        return true
    end

    return mod.key:match("^story_campaign_") ~= nil
end

function MR:IsWarbandTrackedRow(mod, row)
    if not (mod and row and row.key) then
        return false
    end

    if row.warbandTracked == false then
        return false
    end

    if row.warbandTracked == true then
        return true
    end

    if not IsAltBoardModule(mod) and not mod.customTaskCategoryModule then
        return false
    end

    local rowMax = tonumber(row.max)
    return rowMax ~= nil and rowMax > 0
end

local function GetAltBoardCustomTaskRows(charData, globalData)
    local rows = {}
    local tasks = {}

    local function appendTasks(source, scope)
        for _, task in ipairs(source or {}) do
            if type(task) == "table" then
                tasks[#tasks + 1] = {
                    task = task,
                    scope = scope,
                }
            end
        end
    end

    appendTasks(charData.customTasks, "character")
    appendTasks(globalData and globalData.customTasks, "shared")
    table.sort(tasks, function(a, b)
        local aOrder = tonumber(a.task.order) or math.huge
        local bOrder = tonumber(b.task.order) or math.huge
        if aOrder ~= bOrder then
            return aOrder < bOrder
        end
        if a.scope ~= b.scope then
            return a.scope < b.scope
        end
        return (tonumber(a.task.id) or 0) < (tonumber(b.task.id) or 0)
    end)

    for _, entry in ipairs(tasks) do
        local task = entry.task
        local taskId = tonumber(task.id)
        if taskId then
            local maxValue = math.max(1, math.min(999, math.floor(tonumber(task.max) or 1)))
            local difficultyCount = 0
            if type(task.encounterDifficulties) == "table" then
                for _, enabled in pairs(task.encounterDifficulties) do
                    if enabled == true then
                        difficultyCount = difficultyCount + 1
                    end
                end
            end
            if difficultyCount >= 2 then
                maxValue = difficultyCount
            end
            rows[#rows + 1] = {
                key = (entry.scope == "shared" and "shared_task_" or "task_") .. tostring(taskId),
                label = tostring(task.label or ""),
                max = maxValue,
                accountWideComplete = task.accountWideComplete == true,
                resetType = task.resetType,
            }
        end
    end

    return rows
end

local HasAnyProfessionRecord = tracking.Helpers.HasAnyProfessionRecord

local function GetConcentrationOrderIndex(order)
    local index = {}
    if type(order) == "table" then
        for pos, skillLineID in ipairs(order) do
            index[tonumber(skillLineID) or skillLineID] = pos
        end
    end
    return index
end

local function GetCharacterOrderIndex(order)
    local index = {}
    if type(order) == "table" then
        for pos, charKey in ipairs(order) do
            if type(charKey) == "string" and charKey ~= "" then
                index[charKey] = pos
            end
        end
    end
    return index
end

function MR:GetAltBoardCharacterOrder()
    if not (self and self.db and self.db.profile) then
        return {}
    end

    self.db.profile.altBoardCharacterOrder = self.db.profile.altBoardCharacterOrder or {}
    return self.db.profile.altBoardCharacterOrder
end

function MR:GetAltBoardCharacterOrderIndex()
    return GetCharacterOrderIndex(self:GetAltBoardCharacterOrder())
end

function MR:SetAltBoardCharacterOrder(order)
    if not (self and self.db and self.db.profile) then
        return
    end

    local cleaned, seen = {}, {}
    if type(order) == "table" then
        for _, charKey in ipairs(order) do
            if type(charKey) == "string" and charKey ~= "" and not seen[charKey] then
                cleaned[#cleaned + 1] = charKey
                seen[charKey] = true
            end
        end
    end

    self.db.profile.altBoardCharacterOrder = cleaned
end

function MR:MoveAltBoardCharacter(charKey, direction)
    direction = tonumber(direction) or 0
    if type(charKey) ~= "string" or charKey == "" or direction == 0 then
        return false
    end

    local order = {}
    local seen = {}
    for _, existingKey in ipairs(self:GetAltBoardCharacterOrder()) do
        if type(existingKey) == "string" and existingKey ~= "" and not seen[existingKey] then
            order[#order + 1] = existingKey
            seen[existingKey] = true
        end
    end

    if type(self:GetCharacters()) == "table" then
        local currentKey = self:GetCurrentCharacterKey()
        local hiddenChars = (self.db and self.db.profile and self.db.profile.altBoardHiddenCharacters) or {}
        local discovered = {}
        for existingKey in pairs(self:GetCharacters()) do
            if type(existingKey) == "string" and existingKey ~= "" and not seen[existingKey] then
                local name, realm = ParseCharacterKey(existingKey)
                discovered[#discovered + 1] = {
                    key = existingKey,
                    name = name,
                    realm = MR:GetRealmDisplay(realm),
                    isCurrent = existingKey == currentKey,
                    hidden = hiddenChars[existingKey] == true,
                }
                seen[existingKey] = true
            end
        end
        table.sort(discovered, function(a, b)
            if a.hidden ~= b.hidden then
                return not a.hidden
            end
            if a.isCurrent ~= b.isCurrent then
                return a.isCurrent
            end
            if a.realm ~= b.realm then
                return a.realm < b.realm
            end
            return a.name < b.name
        end)
        for _, entry in ipairs(discovered) do
            order[#order + 1] = entry.key
        end
    end

    if not seen[charKey] then
        order[#order + 1] = charKey
        seen[charKey] = true
    end

    local pos
    for index, existingKey in ipairs(order) do
        if existingKey == charKey then
            pos = index
            break
        end
    end

    if not pos then
        return false
    end

    local target = math.max(1, math.min(#order, pos + direction))
    if target == pos then
        return false
    end

    local moved = table.remove(order, pos)
    table.insert(order, target, moved)
    self:SetAltBoardCharacterOrder(order)

    tracking:Fire("WarbandCharacterSurfacesChanged")
    return true
end

function MR:SetAltBoardCharacterPosition(charKey, targetCharKey, afterTarget)
    if type(charKey) ~= "string" or charKey == "" or type(targetCharKey) ~= "string" or targetCharKey == "" or charKey == targetCharKey then
        return false
    end

    local currentKey = self:GetCurrentCharacterKey()
    if charKey == currentKey or targetCharKey == currentKey then
        return false
    end

    local order = {}
    local seen = {}
    for _, existingKey in ipairs(self:GetAltBoardCharacterOrder()) do
        if type(existingKey) == "string" and existingKey ~= "" and not seen[existingKey] then
            order[#order + 1] = existingKey
            seen[existingKey] = true
        end
    end

    if type(self:GetCharacters()) == "table" then
        local currentKey = self:GetCurrentCharacterKey()
        local hiddenChars = (self.db and self.db.profile and self.db.profile.altBoardHiddenCharacters) or {}
        local discovered = {}
        for existingKey in pairs(self:GetCharacters()) do
            if type(existingKey) == "string" and existingKey ~= "" and not seen[existingKey] then
                local name, realm = ParseCharacterKey(existingKey)
                discovered[#discovered + 1] = {
                    key = existingKey,
                    name = name,
                    realm = MR:GetRealmDisplay(realm),
                    isCurrent = existingKey == currentKey,
                    hidden = hiddenChars[existingKey] == true,
                }
                seen[existingKey] = true
            end
        end
        table.sort(discovered, function(a, b)
            if a.hidden ~= b.hidden then
                return not a.hidden
            end
            if a.isCurrent ~= b.isCurrent then
                return a.isCurrent
            end
            if a.realm ~= b.realm then
                return a.realm < b.realm
            end
            return a.name < b.name
        end)
        for _, entry in ipairs(discovered) do
            order[#order + 1] = entry.key
        end
    end

    if not seen[charKey] then
        order[#order + 1] = charKey
        seen[charKey] = true
    end
    if not seen[targetCharKey] then
        order[#order + 1] = targetCharKey
        seen[targetCharKey] = true
    end

    if not MoveArrayItem(order, charKey, targetCharKey, afterTarget) then
        return false
    end
    self:SetAltBoardCharacterOrder(order)

    tracking:Fire("WarbandCharacterSurfacesChanged")
    return true
end

function MR:GetAltBoardConcentrationOrder()
    if not (self and self.db and self.db.profile) then
        return {}
    end

    self.db.profile.altBoardConcentrationOrder = self.db.profile.altBoardConcentrationOrder or {}
    return self.db.profile.altBoardConcentrationOrder
end

function MR:SetAltBoardConcentrationOrder(order)
    if not (self and self.db and self.db.profile) then
        return
    end

    local cleaned, seen = {}, {}
    if type(order) == "table" then
        for _, skillLineID in ipairs(order) do
            skillLineID = tonumber(skillLineID)
            if skillLineID and not seen[skillLineID] then
                cleaned[#cleaned + 1] = skillLineID
                seen[skillLineID] = true
            end
        end
    end

    self.db.profile.altBoardConcentrationOrder = cleaned
end


function MR:SetAltBoardConcentrationProfessionPosition(skillLineID, targetSkillLineID, afterTarget)
    skillLineID = tonumber(skillLineID)
    targetSkillLineID = tonumber(targetSkillLineID)
    if not skillLineID or not targetSkillLineID or skillLineID == targetSkillLineID then
        return false
    end

    local order = {}
    local seen = {}
    for _, existingID in ipairs(self:GetAltBoardConcentrationOrder()) do
        existingID = tonumber(existingID)
        if existingID and not seen[existingID] then
            order[#order + 1] = existingID
            seen[existingID] = true
        end
    end

    local discovered = {}
    if type(self:GetCharacters()) == "table" then
        for _, charData in pairs(self:GetCharacters()) do
            local concentration = type(charData) == "table" and charData.professionConcentration or nil
            if type(concentration) == "table" then
                for existingID in pairs(concentration) do
                    existingID = tonumber(existingID)
                    if existingID and not seen[existingID] then
                        discovered[#discovered + 1] = existingID
                        seen[existingID] = true
                    end
                end
            end
        end
    end
    table.sort(discovered)
    for _, existingID in ipairs(discovered) do
        order[#order + 1] = existingID
    end

    if not seen[skillLineID] then
        order[#order + 1] = skillLineID
        seen[skillLineID] = true
    end
    if not seen[targetSkillLineID] then
        order[#order + 1] = targetSkillLineID
        seen[targetSkillLineID] = true
    end

    if not MoveArrayItem(order, skillLineID, targetSkillLineID, afterTarget) then
        return false
    end

    self:SetAltBoardConcentrationOrder(order)

    tracking:Fire("WarbandDataSurfacesChanged")
    return true
end


function MR:GetMainFrameProgressSource()
    local charKey = self.mainAltViewCharKey
    if not (charKey and self:GetCharacters()) then
        return self.db and self.db.char or nil
    end

    return self:GetCharacter(charKey) or self.db.char
end

function MR:IsMainAltViewActive()
    return self.mainAltViewCharKey ~= nil
end

function MR:GetMainAltViewCharacterKey()
    return self.mainAltViewCharKey
end

function MR:SetMainAltViewCharacter(charKey)
    local currentKey = self:GetCurrentCharacterKey()
    local nextKey
    if not charKey or charKey == currentKey then
        nextKey = nil
    elseif self:GetCharacter(charKey) then
        nextKey = charKey
    else
        return false
    end

    if self.mainAltViewCharKey == nextKey then
        return false
    end

    self.mainAltViewCharKey = nextKey
    tracking:Fire("StatsInvalidated")
    tracking:Fire("UIRefreshNeeded")
    tracking:Fire("ConfigRepopulateRequested")
    if self.RebuildGatheringLocationsFrame then
        self:RebuildGatheringLocationsFrame()
    end
    if self.RepopulateGatheringConfig then
        self:RepopulateGatheringConfig()
    end
    return true
end

function MR:GetMainAltViewCharacterInfo()
    local charKey = self.mainAltViewCharKey
    if not (charKey and self:GetCharacter(charKey)) then
        return nil
    end

    local name, realm = ParseCharacterKey(charKey)
    return {
        key = charKey,
        name = name,
        realm = MR:GetRealmDisplay(realm),
        data = self:GetCharacter(charKey),
    }
end

local function GetCharacterModuleSettings(self, charData, mod)
    if mod.profSkillLine then
        local storage = type(charData.professionModuleStates) == "table" and charData.professionModuleStates or nil
        return storage and storage[mod.key] or nil
    end

    local expansionKey = self:GetModuleExpansionKey(mod)
    if self:IsCharacterWindowLayoutEnabled() then
        local buckets = type(charData.expansionModuleStates) == "table" and charData.expansionModuleStates or nil
        local storage = buckets and buckets[expansionKey]
            or (expansionKey == "midnight" and type(charData.modules) == "table" and charData.modules)
        return storage and storage[mod.key] or nil
    end

    local buckets = type(self.db.profile.expansionModuleStates) == "table" and self.db.profile.expansionModuleStates or nil
    local storage = buckets and buckets[expansionKey]
        or (expansionKey == "midnight" and type(self.db.profile.modules) == "table" and self.db.profile.modules)
    return storage and storage[mod.key] or nil
end

local function GetCharacterRowSettings(self, charData, mod, row)
    local settingKey = row.visibilityModuleKey or mod.key
    local settingMod = (self.moduleByKey and self.moduleByKey[settingKey]) or mod
    return GetCharacterModuleSettings(self, charData, settingMod)
end

local function IsAltRowEnabled(self, charData, mod, row)
    if not self:IsPatchEnabled(self:GetRowPatchKey(mod, row), mod.key) then
        return false
    end
    local settings = GetCharacterRowSettings(self, charData, mod, row)
    return not (settings and settings.hiddenRows and settings.hiddenRows[row.key] == false)
end

function MR:GetWarbandWeeklyData(showHiddenOverride, detailCharKey, onlyCharKey, includeDetails)
    local characters = self and self:GetCharacters()
    if not characters then
        return {}
    end
    local auditStarted = self._memoryAuditTrace and debugprofilestop and debugprofilestop() or nil
    if auditStarted and self.NoteIdleWork then
        self:NoteIdleWork(onlyCharKey and "phase:WarbandDetailBuild" or "phase:WarbandDataBuild")
    end
    if auditStarted and self.NoteRefreshSource then
        self:NoteRefreshSource(onlyCharKey and "WarbandDetailBuild" or "WarbandDataBuild", false, 4)
    end

    local results = {}
    local currentKey = self:GetCurrentCharacterKey()
    local resetAt = self.GetLastResetTimestamp and self:GetLastResetTimestamp() or 0
    local hiddenChars = (self.db and self.db.profile and self.db.profile.altBoardHiddenCharacters) or {}
    local orderedModules, concentrationOrderIndex
    local orderedRowsByModule = detailCharKey ~= false and {} or nil
    local showHidden = showHiddenOverride
    if showHidden == nil then
        showHidden = self.db and self.db.profile and self.db.profile.altBoardShowHidden
    end
    showHidden = showHidden == true
    for charKey, charData in pairs(characters) do
        local hidden = hiddenChars[charKey] == true
        local isCurrent = charKey == currentKey
        if (onlyCharKey == nil or charKey == onlyCharKey) and (isCurrent or hidden == showHidden)
            and type(charData) == "table" and type(charData.progress) == "table" then
            local name, realm = ParseCharacterKey(charKey)
            local lastSyncAt = charData.lastSyncAt or 0
            local stale = resetAt > 0 and lastSyncAt > 0 and lastSyncAt < resetAt
            local note = self:GetAltBoardCharacterNote(charKey)
            local savedProfessions = type(charData.professions) == "table" and charData.professions or nil
            local savedConcentration = type(charData.professionConcentration) == "table" and charData.professionConcentration or nil
            local professionLabels = {}
            if savedProfessions then
                local seenProfessionLabels = {}
                for skillLineID, learned in pairs(savedProfessions) do
                    if learned then
                        local label = GetProfessionLabelBySkillLine(skillLineID)
                        if label and not seenProfessionLabels[label] then
                            professionLabels[#professionLabels + 1] = label
                            seenProfessionLabels[label] = true
                        end
                    end
                end
                table.sort(professionLabels)
            end
            local includeModuleDetails = includeDetails ~= false and (detailCharKey == nil or detailCharKey == charKey)
            local snapshot = {
                key = charKey,
                name = name,
                realm = MR:GetRealmDisplay(realm),
                classFile = charData.classFile,
                level = charData.level,
                mythicPlusScore = tonumber(charData.mythicPlusScore),
                gold = tonumber(charData.gold),
                note = note,
                professionLabels = professionLabels,
                isCurrent = isCurrent,
                stale = stale,
                hidden = hidden,
                lastSyncAt = lastSyncAt,
                lastResetAt = charData.lastResetAt or 0,
                modules = includeModuleDetails and {} or nil,
                totalRows = 0,
                doneRows = 0,
                activeRows = 0,
            }
            snapshot._detailsLoaded = includeModuleDetails

            if detailCharKey ~= false then
            orderedModules = orderedModules or self:GetOrderedMainModules()
            for _, mod in ipairs(orderedModules) do
                if IsAltBoardModule(mod) then
                    local moduleEnabled = self:GetWarbandCharacterModuleState(charKey, mod, charData, isCurrent)
                    local isSavedAltStory = not snapshot.isCurrent and type(mod.key) == "string" and mod.key:match("^story_campaign_") ~= nil
                    local moduleVisible = moduleEnabled and (not mod.isVisible or isSavedAltStory or mod:isVisible())
                    local knowsProfession = (not mod.profSkillLine)
                        or (snapshot.isCurrent and self.HasProfessionForModule and self:HasProfessionForModule(mod.profSkillLine))
                        or (savedProfessions and savedProfessions[mod.profSkillLine])
                        or ((not charData.professionsScanned) and (not HasAnyProfessionRecord(savedProfessions)) and savedConcentration and savedConcentration[mod.profSkillLine] ~= nil)

                    if moduleVisible and knowsProfession then
                        local modProgress = charData.progress[mod.key] or EMPTY_PROGRESS
                        if includeModuleDetails and self.PrimeProfessionKnowledgeModuleLabels then
                            self:PrimeProfessionKnowledgeModuleLabels(mod)
                        end
                        local moduleEntry = includeModuleDetails and {
                            key = mod.key,
                            label = CleanAccountLabel(mod.key == "custom_tasks" and charData.customTasksTitle or mod.label),
                            color = (self.GetHeaderColor and self:GetHeaderColor(mod.key)) or mod.labelColor or "#ffffff",
                            rows = {},
                            totalRows = 0,
                            doneRows = 0,
                        } or nil
                        local moduleTotalRows = 0
                        local moduleDoneRows = 0

                        local orderedRows
                        if mod.key == "custom_tasks" then
                            orderedRows = GetAltBoardCustomTaskRows(charData, self.db.global)
                        else
                            orderedRows = orderedRowsByModule[mod]
                            if not orderedRows then
                                orderedRows = self.GetOrderedRows and self:GetOrderedRows(mod) or mod.rows
                                orderedRowsByModule[mod] = orderedRows
                            end
                        end
                        for _, row in ipairs(orderedRows) do
                            local rowVisible
                            if self.IsRowVisibleForCharacter then
                                rowVisible = self:IsRowVisibleForCharacter(mod, row, charData)
                            else
                                rowVisible = not row.isVisible or row.isVisible()
                            end
                            local rowEnabled = not row.hideInWarband and rowVisible and IsAltRowEnabled(self, charData, mod, row)

                            if rowVisible and rowEnabled and mod.key == "currencies" and row.key == "currency_browser_button" then
                                if moduleEntry then
                                    table.insert(moduleEntry.rows, 1, {
                                        key = row.key,
                                        currencyBrowserButton = true,
                                    })
                                end
                            elseif rowVisible and rowEnabled then
                                local accountProgress = row.accountWideComplete
                                    and MR.db
                                    and MR.db.global
                                    and MR.db.global.customTaskProgress
                                    and MR.db.global.customTaskProgress[mod.key]
                                    or nil
                                local progressSource = accountProgress
                                    or (row.progressModuleKey and (charData.progress[row.progressModuleKey] or EMPTY_PROGRESS))
                                    or modProgress
                                local rowResetAt = resetAt
                                if row.resetType == "none" then
                                    rowResetAt = 0
                                elseif mod.key == "custom_tasks" and row.resetType == "daily" then
                                    rowResetAt = self.GetLastDailyTimestamp and self:GetLastDailyTimestamp() or 0
                                end
                                local rowStale = rowResetAt > 0 and lastSyncAt > 0 and lastSyncAt < rowResetAt
                                local warbandProgress = row.weeklyReward and self:GetWarbandWeeklyProgress(row)
                                local value = warbandProgress
                                    or (row.accountWideComplete and (tonumber(accountProgress and accountProgress[row.key]) or 0))
                                    or (rowStale and 0 or tonumber(progressSource[row.key]) or 0)
                                local maxValue = tonumber(row.max) or 0
                                if row.trackWeeklyEarned then
                                    value = stale and not accountProgress and 0 or tonumber(progressSource[row.key .. "_collected"]) or value
                                    maxValue = tonumber(row.weeklyCap or row.max) or maxValue
                                end
                                local complete = (row.trackWeeklyEarned or not row.noMax) and maxValue > 0 and value >= maxValue
                                if moduleEntry then
                                    local displayValue
                                    if warbandProgress then
                                        displayValue = L["Weekly_CompletedByWarband"]
                                    elseif row.countText and not stale and snapshot.isCurrent then
                                        displayValue = row.countText
                                    elseif complete and row.completedNameKey and not stale and modProgress[row.completedNameKey] then
                                        displayValue = modProgress[row.completedNameKey]
                                    elseif (not complete)
                                        and row.activeNameKey
                                        and not stale
                                        and modProgress[row.activeNameKey]
                                        and (not row.activeNameRequiredKey or modProgress[row.activeNameRequiredKey]) then
                                        displayValue = modProgress[row.activeNameKey]
                                    elseif row.trackWeeklyEarned then
                                        displayValue = string.format("%d / %d", value, maxValue)
                                    elseif row.noMax then
                                        displayValue = tostring(value)
                                    else
                                        displayValue = string.format("%d / %d", value, maxValue)
                                    end
                                    table.insert(moduleEntry.rows, {
                                        key = row.key,
                                        label = CleanAccountLabel(row.label),
                                        value = value,
                                        max = maxValue,
                                        noMax = row.trackWeeklyEarned and false or (row.noMax and true or false),
                                        currencyId = row.currencyId,
                                        noBlizzardTooltip = row.noBlizzardTooltip and true or false,
                                        trackWeeklyEarned = row.trackWeeklyEarned and true or false,
                                        wallet = tonumber(modProgress[row.key .. "_wallet"]) or 0,
                                        complete = complete,
                                        displayValue = displayValue,
                                        accentLabel = (not stale) and modProgress[row.liveTierLabelKey or ""] or nil,
                                        accentColor = (not stale) and modProgress[row.liveTierColorKey or ""] or nil,
                                    })
                                end

                                moduleTotalRows = moduleTotalRows + 1
                                snapshot.totalRows = snapshot.totalRows + 1

                                if complete then
                                    moduleDoneRows = moduleDoneRows + 1
                                    snapshot.doneRows = snapshot.doneRows + 1
                                elseif value > 0 then
                                    snapshot.activeRows = snapshot.activeRows + 1
                                end
                            end
                        end

                        if moduleEntry then
                            moduleEntry.totalRows = moduleTotalRows
                            moduleEntry.doneRows = moduleDoneRows
                        end
                        if moduleEntry and #moduleEntry.rows > 0 and (mod.resetType == "weekly" or mod.key == "custom_tasks" or moduleDoneRows < moduleTotalRows) then
                            table.insert(snapshot.modules, moduleEntry)
                        end
                    end
                end
            end
            end

            if savedConcentration then
                snapshot.concentration = {}
                for skillLineID, currencyInfo in pairs(savedConcentration) do
                    if currencyInfo and (savedProfessions == nil or savedProfessions[skillLineID]) then
                        local estimated, maxQuantity = EstimateCurrencyQuantity(currencyInfo)
                        local amountPerCycle = tonumber(currencyInfo.rechargingAmountPerCycle) or 1
                        if amountPerCycle <= 0 then
                            amountPerCycle = 1
                        end
                        table.insert(snapshot.concentration, {
                            skillLineID = skillLineID,
                            label = GetProfessionLabelBySkillLine(skillLineID),
                            currencyID = currencyInfo.currencyID,
                            quantity = tonumber(currencyInfo.quantity) or 0,
                            estimatedQuantity = estimated,
                            maxQuantity = maxQuantity,
                            rechargingCycleDurationMS = tonumber(currencyInfo.rechargingCycleDurationMS) or 0,
                            rechargingAmountPerCycle = amountPerCycle,
                            lastUpdated = tonumber(currencyInfo.lastUpdated) or 0,
                        })
                    end
                end

                concentrationOrderIndex = concentrationOrderIndex or GetConcentrationOrderIndex(self:GetAltBoardConcentrationOrder())
                table.sort(snapshot.concentration, function(a, b)
                    local aOrder = concentrationOrderIndex[a.skillLineID] or math.huge
                    local bOrder = concentrationOrderIndex[b.skillLineID] or math.huge
                    if aOrder ~= bOrder then
                        return aOrder < bOrder
                    end
                    if a.skillLineID ~= b.skillLineID then
                        return a.skillLineID < b.skillLineID
                    end
                    return (a.label or "") < (b.label or "")
                end)
            end

            table.insert(results, snapshot)
        end
    end

    if #results > 1 then
        local characterOrderIndex = GetCharacterOrderIndex(self:GetAltBoardCharacterOrder())
        table.sort(results, function(a, b)
            if a.isCurrent ~= b.isCurrent then
                return a.isCurrent
            end
            local aOrder = characterOrderIndex[a.key] or math.huge
            local bOrder = characterOrderIndex[b.key] or math.huge
            if aOrder ~= bOrder then
                return aOrder < bOrder
            end
            if a.stale ~= b.stale then
                return not a.stale
            end
            if a.doneRows ~= b.doneRows then
                return a.doneRows > b.doneRows
            end
            if a.realm ~= b.realm then
                return a.realm < b.realm
            end
            return a.name < b.name
        end)
    end

    if auditStarted and self.NoteIdleWorkTime then
        self:NoteIdleWorkTime(onlyCharKey and "phase:WarbandDetailBuild" or "phase:WarbandDataBuild", math.max(0, debugprofilestop() - auditStarted))
    end
    return results
end

function MR:GetWarbandCharacterModuleState(charKey, mod, charData, isCurrent)
    charData = charData or self:GetCharacter(charKey)
    if type(charData) ~= "table" or type(mod) ~= "table" then
        return false, false, false, false
    end

    local available = self:IsModuleAvailable(mod) and self:MeetsModuleLevelRequirement(mod, charData)
    local learned = true
    if mod.profSkillLine then
        if isCurrent == nil then isCurrent = charKey == self:GetCurrentCharacterKey() end
        local professions = type(charData.professions) == "table" and charData.professions or nil
        local concentration = type(charData.professionConcentration) == "table" and charData.professionConcentration or nil
        learned = (isCurrent and self.HasProfessionForModule and self:HasProfessionForModule(mod.profSkillLine))
            or (professions and professions[mod.profSkillLine] == true)
            or ((not charData.professionsScanned) and concentration and concentration[mod.profSkillLine] ~= nil)
            or false
    end

    local shared = not self:IsCharacterWindowLayoutEnabled() and not mod.profSkillLine
    local settings = GetCharacterModuleSettings(self, charData, mod)
    local enabled = available and learned
    if enabled and not self:IsPatchEnabled(mod.patchKey, mod.key) then
        enabled = false
        for _, row in ipairs(mod.rows or {}) do
            if self:GetRowPatchKey(mod, row) ~= mod.patchKey and self:IsPatchEnabled(self:GetRowPatchKey(mod, row), mod.key) then
                enabled = true
                break
            end
        end
    end
    if enabled and settings == nil and not self:ShouldAutoEnableNewModules() and not self:IsModuleKnown(mod.key) then
        enabled = false
    elseif enabled and settings == nil and mod.defaultEnabled == false then
        enabled = false
    elseif enabled and mod.profSkillLine then
        enabled = not (settings and settings.enabled == false and settings.professionDisabled == true)
    elseif enabled then
        enabled = not (settings and settings.enabled == false)
    end

    return enabled, available, learned, shared
end

function MR:SetWarbandCharacterModuleEnabled(charKey, modKey, enabled, skipRefresh)
    local charData = self:GetCharacter(charKey)
    local mod = self.moduleByKey and self.moduleByKey[modKey]
    if type(charData) ~= "table" or type(mod) ~= "table" or not self:IsModuleAvailable(mod) then
        return false
    end

    local storage
    local expansionKey = self:GetModuleExpansionKey(mod)
    if mod.profSkillLine then
        charData.professionModuleStates = charData.professionModuleStates or {}
        storage = charData.professionModuleStates
    elseif self:IsCharacterWindowLayoutEnabled() then
        charData.expansionModuleStates = charData.expansionModuleStates or {}
        if expansionKey == "midnight" then
            charData.modules = charData.modules or {}
            charData.expansionModuleStates[expansionKey] = charData.modules
        else
            charData.expansionModuleStates[expansionKey] = charData.expansionModuleStates[expansionKey] or {}
        end
        storage = charData.expansionModuleStates[expansionKey]
    else
        self.db.profile.expansionModuleStates = self.db.profile.expansionModuleStates or {}
        if expansionKey == "midnight" then
            self.db.profile.modules = self.db.profile.modules or {}
            self.db.profile.expansionModuleStates[expansionKey] = self.db.profile.modules
        else
            self.db.profile.expansionModuleStates[expansionKey] = self.db.profile.expansionModuleStates[expansionKey] or {}
        end
        storage = self.db.profile.expansionModuleStates[expansionKey]
    end

    storage[modKey] = storage[modKey] or {}
    storage[modKey].enabled = enabled and true or false
    if mod.profSkillLine then
        storage[modKey].professionManual = enabled and true or nil
        storage[modKey].professionDisabled = enabled and nil or true
    end
    if enabled and charKey == self:GetCurrentCharacterKey() and self.PrimeModuleData then
        self:PrimeModuleData(mod)
    end
    tracking:Fire("StatsInvalidated")
    if not skipRefresh then
        tracking:Fire("UIRefreshRequested")
        tracking:Fire("WarbandBoardRefreshRequested")
    end
    return true
end


function MR:SetAltBoardCharacterHidden(charKey, hidden)
    if not (self and self.db and self.db.profile and charKey) then
        return
    end

    if not self.db.profile.altBoardHiddenCharacters then
        self.db.profile.altBoardHiddenCharacters = {}
    end

    if hidden then
        self.db.profile.altBoardHiddenCharacters[charKey] = true
    else
        self.db.profile.altBoardHiddenCharacters[charKey] = nil
    end
end

function MR:GetAltBoardCharacterNote(charKey)
    if not (self and self.db and self.db.profile and charKey) then
        return ""
    end

    local notes = self.db.profile.altBoardCharacterNotes
    if type(notes) ~= "table" then
        return ""
    end

    local note = notes[charKey]
    return type(note) == "string" and note or ""
end

function MR:SetAltBoardCharacterNote(charKey, note)
    if not (self and self.db and self.db.profile and charKey) then
        return
    end

    if type(self.db.profile.altBoardCharacterNotes) ~= "table" then
        self.db.profile.altBoardCharacterNotes = {}
    end

    note = type(note) == "string" and note:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if #note > 80 then
        note = note:sub(1, 80)
    end

    if note == "" then
        self.db.profile.altBoardCharacterNotes[charKey] = nil
    else
        self.db.profile.altBoardCharacterNotes[charKey] = note
    end
end

local CURRENCY_MODULES = { currencies = true, pvp_currencies = true }

local function IsStoryModule(mod)
    return mod.configGroup == "story" or (type(mod.key) == "string" and mod.key:match("^story_campaign_") ~= nil)
end

local function NormalizeOverviewResetType(resetType)
    if resetType == "daily" or resetType == "none" then
        return resetType
    end
    return "weekly"
end

local function TrimCategory(value)
    if type(value) ~= "string" then return nil end
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then return nil end
    return value:sub(1, 80)
end

local function CountsTowardOverview(self, mod, row)
    if not row or row.control or row.noMax then
        return false
    end
    if CURRENCY_MODULES[mod.key] and not self:IsModuleHideComplete(mod.key) then
        return false
    end
    return (tonumber(row.max) or 0) > 0 or row.completeFunc ~= nil
end

local function IsAltModuleShown(self, charKey, charData, mod, isCurrent)
    if not isCurrent and mod.key == "forever_attunements" then
        return false
    end
    if self.isForever and not (mod.foreverAvailable or self:GetModuleExpansionKey(mod) == "forever") then
        return false
    end
    if self.ShouldHideProfessionModuleInMain and self:ShouldHideProfessionModuleInMain(mod) then
        return false
    end
    if isCurrent then
        if not self:IsModuleEnabled(mod.key) or not self:MeetsModuleLevelRequirement(mod, charData) then
            return false
        end
        return not mod.isVisible or mod:isVisible()
    end
    local enabled = self:GetWarbandCharacterModuleState(charKey, mod)
    if not enabled then
        return false
    end
    return IsStoryModule(mod) or not mod.isVisible or mod:isVisible()
end

local function GetResetBoundary(self, resetType)
    if resetType == "daily" then
        return self.GetLastDailyTimestamp and self:GetLastDailyTimestamp() or 0
    elseif resetType == "none" then
        return 0
    end
    return self.GetLastResetTimestamp and self:GetLastResetTimestamp() or 0
end

local function BuildAltCustomTaskGroups(self, charData)
    local globalData = self.db and self.db.global
    local tasks = {}
    for _, task in ipairs(type(charData.customTasks) == "table" and charData.customTasks or {}) do
        if type(task) == "table" then tasks[#tasks + 1] = { task = task, scope = "character" } end
    end
    for _, task in ipairs(globalData and type(globalData.customTasks) == "table" and globalData.customTasks or {}) do
        if type(task) == "table" then tasks[#tasks + 1] = { task = task, scope = "shared" } end
    end
    table.sort(tasks, function(a, b)
        local aOrder = tonumber(a.task.order) or math.huge
        local bOrder = tonumber(b.task.order) or math.huge
        if aOrder ~= bOrder then return aOrder < bOrder end
        if a.scope ~= b.scope then return a.scope < b.scope end
        return (tonumber(a.task.id) or 0) < (tonumber(b.task.id) or 0)
    end)

    local groups, order = {}, {}
    for _, entry in ipairs(tasks) do
        local task = entry.task
        local taskId = tonumber(task.id)
        if taskId then
            local resetType = NormalizeOverviewResetType(task.resetType)
            local category = TrimCategory(task.category)
            local moduleKey = "custom_tasks"
            if category and self.GetCustomTaskCategoryModuleEntry then
                local categoryEntry = self:GetCustomTaskCategoryModuleEntry(resetType, category, false)
                if categoryEntry and categoryEntry.enabled == true and categoryEntry.id then
                    moduleKey = "custom_task_category_module_" .. tostring(categoryEntry.id)
                end
            end
            local maxValue = math.max(1, math.min(999, math.floor(tonumber(task.max) or 1)))
            local difficultyCount = 0
            if type(task.encounterDifficulties) == "table" then
                for _, enabled in pairs(task.encounterDifficulties) do
                    if enabled == true then difficultyCount = difficultyCount + 1 end
                end
            end
            if difficultyCount >= 2 then maxValue = difficultyCount end
            local group = groups[moduleKey]
            if not group then
                group = { moduleKey = moduleKey, category = moduleKey ~= "custom_tasks" and category or nil, rows = {} }
                groups[moduleKey] = group
                order[#order + 1] = moduleKey
            end
            group.rows[#group.rows + 1] = {
                key = (entry.scope == "shared" and "shared_task_" or "task_") .. tostring(taskId),
                label = tostring(task.label or ""),
                max = maxValue,
                accountWideComplete = task.accountWideComplete == true,
                resetType = resetType,
            }
        end
    end
    return groups, order
end

local function AppendOverviewRow(group, row, value, maxValue)
    group.rows[#group.rows + 1] = {
        key = row.key,
        label = CleanAccountLabel(row.label),
        value = value,
        max = maxValue,
        displayValue = maxValue > 0 and string.format("%d / %d", math.min(value, maxValue), maxValue) or nil,
        resetType = row.resetType,
    }
end

function MR:GetCharacterMainOverview(charKey)
    local charData = self:GetCharacter(charKey)
    if type(charData) ~= "table" then
        return nil
    end
    local currentKey = self:GetCurrentCharacterKey()
    local isCurrent = charKey == currentKey
    local lastSyncAt = tonumber(charData.lastSyncAt) or 0
    local weeklyReset = GetResetBoundary(self, "weekly")
    local name, realm = ParseCharacterKey(charKey)
    local overview = {
        key = charKey,
        name = name,
        realm = MR:GetRealmDisplay(realm),
        classFile = charData.classFile,
        isCurrent = isCurrent,
        stale = (not isCurrent) and weeklyReset > 0 and lastSyncAt > 0 and lastSyncAt < weeklyReset,
        remaining = 0,
        done = 0,
        total = 0,
        groups = {},
    }

    local function IsStale(resetType)
        if isCurrent or (resetType ~= "weekly" and resetType ~= "daily") then return false end
        local boundary = GetResetBoundary(self, resetType)
        return boundary > 0 and lastSyncAt > 0 and lastSyncAt < boundary
    end

    local function NewGroup(mod, label)
        return {
            key = mod and mod.key or "custom_tasks",
            label = CleanAccountLabel(label or (mod and mod.label) or ""),
            color = mod and ((self.GetHeaderColor and self:GetHeaderColor(mod.key)) or mod.labelColor) or "#b07cff",
            resetType = mod and mod.resetType,
            rows = {},
        }
    end

    local function Count(group, complete, row, value, maxValue)
        overview.total = overview.total + 1
        if complete then
            overview.done = overview.done + 1
        else
            overview.remaining = overview.remaining + 1
            AppendOverviewRow(group, row, value, maxValue)
        end
    end

    local function Finish(group)
        if #group.rows > 0 then
            overview.groups[#overview.groups + 1] = group
        end
    end

    local altCustomGroups, altCustomOrder
    local altCustomUsed = {}

    local function HandleAltCustomGroup(moduleKey, mod)
        local source = altCustomGroups and altCustomGroups[moduleKey]
        if not source then return end
        altCustomUsed[moduleKey] = true
        local label = moduleKey == "custom_tasks" and (charData.customTasksTitle or (mod and mod.label)) or source.category
        local group = NewGroup(mod, label)
        if not mod then group.key = moduleKey end
        local accountProgress = self.db.global and self.db.global.customTaskProgress and self.db.global.customTaskProgress.custom_tasks
        local charProgress = type(charData.progress) == "table" and charData.progress.custom_tasks or nil
        for _, row in ipairs(source.rows) do
            local value
            if row.accountWideComplete then
                value = tonumber(accountProgress and accountProgress[row.key]) or 0
            elseif IsStale(row.resetType) then
                value = 0
            else
                value = tonumber(charProgress and charProgress[row.key]) or 0
            end
            Count(group, value >= row.max, row, value, row.max)
        end
        Finish(group)
    end

    if not isCurrent then
        altCustomGroups, altCustomOrder = BuildAltCustomTaskGroups(self, charData)
    end

    for _, mod in ipairs(self:GetOrderedMainModules()) do
        local isCustom = mod.key == "custom_tasks" or mod.customTaskCategoryModule
        if IsAltModuleShown(self, charKey, charData, mod, isCurrent) then
            if isCustom and not isCurrent then
                HandleAltCustomGroup(mod.key, mod)
            else
                local group = NewGroup(mod, mod.key == "custom_tasks" and charData.customTasksTitle or mod.label)
                local rows = self.GetOrderedRows and self:GetOrderedRows(mod) or mod.rows
                local moduleStale = IsStale(mod.resetType)
                for _, row in ipairs(rows or {}) do
                    if not row.hideInMain and CountsTowardOverview(self, mod, row)
                        and not (row.weeklyReward and self:ShouldHideClaimedWeeklyReward(mod, row, charKey, charData)) then
                        local visible, enabled
                        if isCurrent then
                            visible = self:IsRowVisibleForCharacter(mod, row, self.db.char)
                            enabled = visible and self:IsRowEnabled(mod.key, row.key)
                        else
                            visible = self:IsRowVisibleForCharacter(mod, row, charData)
                            enabled = visible and IsAltRowEnabled(self, charData, mod, row)
                        end
                        if visible and enabled then
                            local progressKey = row.progressModuleKey or mod.key
                            local value = tonumber(self:GetProgress(progressKey, row.key, charKey)) or 0
                            if row.resetType ~= "none" and (moduleStale or (row.resetType and IsStale(row.resetType))) then
                                value = 0
                            end
                            if row.weeklyReward then
                                value = self:GetWarbandWeeklyProgress(row) or value
                            end
                            local maxValue = tonumber(row.max) or 0
                            local complete
                            if isCurrent then
                                complete = self:IsRowComplete(mod, row, value) and true or false
                            elseif row.completeFunc then
                                complete = row.completeFunc(value, row, mod) == true
                            else
                                complete = maxValue > 0 and value >= maxValue
                            end
                            Count(group, complete, row, value, maxValue)
                        end
                    end
                end
                Finish(group)
            end
        end
    end

    if altCustomOrder then
        local customMod = self.moduleByKey and self.moduleByKey.custom_tasks
        for _, moduleKey in ipairs(altCustomOrder) do
            if not altCustomUsed[moduleKey] then
                local registered = self.moduleByKey and self.moduleByKey[moduleKey]
                local parentShown = customMod and IsAltModuleShown(self, charKey, charData, customMod, false)
                local shown = registered and IsAltModuleShown(self, charKey, charData, registered, false)
                    or (not registered and parentShown)
                if shown then
                    HandleAltCustomGroup(moduleKey, registered or (moduleKey == "custom_tasks" and customMod) or nil)
                end
            end
        end
    end

    return overview
end

function MR:GetWarbandMainOverview()
    local characters = self:GetCharacters()
    if type(characters) ~= "table" then
        return {}
    end
    local profile = self.db and self.db.profile or {}
    local hiddenChars = profile.altBoardHiddenCharacters or {}
    local showHidden = profile.altBoardShowHidden == true
    local currentKey = self:GetCurrentCharacterKey()
    local results = {}
    for charKey, charData in pairs(characters) do
        if type(charData) == "table" and type(charData.progress) == "table" then
            local hidden = hiddenChars[charKey] == true
            if charKey == currentKey or (showHidden and hidden) or ((not showHidden) and (not hidden)) then
                local overview = self:GetCharacterMainOverview(charKey)
                if overview then
                    results[#results + 1] = overview
                end
            end
        end
    end
    table.sort(results, function(a, b)
        if a.remaining ~= b.remaining then return a.remaining > b.remaining end
        if a.isCurrent ~= b.isCurrent then return a.isCurrent end
        if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
        return (a.realm or "") < (b.realm or "")
    end)
    return results
end
