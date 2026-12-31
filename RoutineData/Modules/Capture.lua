local _, ns = ...
local RoutineData = ns.RoutineData
if not RoutineData then return end
local Inventory = ns.Inventory
local Now = Inventory.Now
local CountTab = Inventory.CountTab

local CAPTURE_DEBOUNCE = 0.5
local INVENTORY_CAPTURE_INTERVAL = 0.12
local CRAFT_BANK_WINDOW = 2

local function IsEventValid(event)
    return not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(event)
end

local function Label(key, default)
    return RoutineData:GetLabel(key, default)
end

local function SnapshotContainer(bagID, name, icon, requireComplete, probeEmptySlots)
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return nil, true end
    local bagIndex = Enum and Enum.BagIndex or {}
    local getSlots = GetKeyRingSize and bagID == (bagIndex.Keyring or -2) and GetKeyRingSize or C_Container.GetContainerNumSlots
    local ok, slots = pcall(getSlots, bagID)
    if not ok or type(slots) ~= "number" or slots < 0 then return nil, true end
    if slots == 0 then return nil end
    local tab = { name = name, icon = icon, slots = slots, items = {} }
    local getItemID = probeEmptySlots and getSlots ~= GetKeyRingSize and C_Container.GetContainerItemID
    for slot = 1, slots do
        local checked, itemID
        if getItemID then checked, itemID = pcall(getItemID, bagID, slot) end
        if not checked or itemID ~= nil then
            local success, info = pcall(C_Container.GetContainerItemInfo, bagID, slot)
            if requireComplete and (not success or (info and not info.itemID) or (itemID and (not info or info.itemID ~= itemID))) then
                return nil, true
            end
            if success and info and info.itemID then
                local link = info.hyperlink
                local item = {
                    id = info.itemID,
                    link = link,
                    name = (link and link:match("%[(.-)%]")) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(info.itemID)),
                    icon = info.iconFileID,
                    count = tonumber(info.stackCount) or 1,
                    quality = info.quality,
                }
                tab.items[slot] = Inventory.CaptureBattlePet(item, C_TooltipInfo and C_TooltipInfo.GetBagItem, bagID, slot)
            end
        end
    end
    return tab
end

local function BankMetadata(bankType)
    if not (C_Bank and C_Bank.FetchPurchasedBankTabData and Enum and Enum.BankType) then return nil end
    local ok, data = pcall(C_Bank.FetchPurchasedBankTabData, bankType)
    return ok and type(data) == "table" and data or nil
end

local function SnapshotBankTab(info, index, probeEmptySlots)
    local name = info.name or string.format(Label("AltBoard_BankTab", "Tab %d"), index)
    local tab = SnapshotContainer(info.ID, name, info.icon, true, probeEmptySlots)
    if tab then tab.bagID = info.ID end
    return tab
end

local function AddTab(tabs, tab)
    if tab then tabs[#tabs + 1] = tab end
end

local bagContainers, bagSnapshot, dirtyBags
local bagCountsByTab = setmetatable({}, { __mode = "k" })

local function CountBags(tabs)
    local combined = {}
    for _, tab in ipairs(tabs) do
        local counts = bagCountsByTab[tab]
        if not counts then
            counts = CountTab(tab)
            bagCountsByTab[tab] = counts
        end
        for id, count in pairs(counts) do
            combined[id] = (combined[id] or 0) + count
        end
    end
    return combined
end

local function CollectBags(previous, dirty)
    local bagIndex = Enum and Enum.BagIndex or {}
    local tabs, containers = {}, {}
    local complete = true
    local function ReadBag(bagID, name)
        local tab = previous and previous[bagID]
        if not previous or tab == nil or dirty[bagID] then
            local unavailable
            tab, unavailable = SnapshotContainer(bagID, name, nil, true, previous and previous[bagID] ~= nil)
            if unavailable then complete = false end
        end
        containers[bagID] = tab or false
        AddTab(tabs, tab)
    end
    ReadBag(bagIndex.Backpack or 0, Label("AltBoard_BankBackpack", "Backpack"))
    for index = 1, 5 do
        local bagID = bagIndex["Bag_" .. index] or index
        ReadBag(bagID, string.format(Label("AltBoard_BagSlot", "Bag %d"), index))
    end
    if GetKeyRingSize then
        ReadBag(bagIndex.Keyring or -2, KEYRING or "Keyring")
    end
    return #tabs > 0 and tabs or nil, complete and containers or nil
end

local function CollectPurchasedBank(bankType, probeEmptySlots)
    local metadata = BankMetadata(bankType)
    if not metadata or #metadata == 0 then return nil end
    local tabs = {}
    for index, info in ipairs(metadata) do
        local tab = SnapshotBankTab(info, index, probeEmptySlots)
        if not tab then return nil end
        tabs[index] = tab
    end
    return tabs
end

local function CollectCharacterBank(probeEmptySlots)
    local bagIndex = Enum and Enum.BagIndex or {}
    local tabs = {}
    if not bagIndex.CharacterBankTab_1 then
        local main = SnapshotContainer(bagIndex.Bank or -1, Label("AltBoard_BankMain", "Bank"), nil, true, probeEmptySlots)
        if not main then return nil end
        tabs[1] = main
        for index = 1, 7 do
            local bagID = NUM_BAG_SLOTS and (NUM_BAG_SLOTS + index)
            if bagID then
                local tab, unavailable = SnapshotContainer(bagID, string.format(Label("AltBoard_BankBag", "Bank bag %d"), index), nil, true, probeEmptySlots)
                if unavailable then return nil end
                AddTab(tabs, tab)
            end
        end
    else
        return CollectPurchasedBank(Enum.BankType and Enum.BankType.Character, probeEmptySlots)
    end
    return #tabs > 0 and tabs or nil
end

local function CanReadBank(bankType)
    if not (bankType and C_Bank) then return false end
    if bankType == Enum.BankType.Account and C_PlayerInfo and C_PlayerInfo.HasAccountInventoryLock
        and not C_PlayerInfo.HasAccountInventoryLock() then return false end
    if C_Bank.FetchBankLockedReason then
        local ok, reason = pcall(C_Bank.FetchBankLockedReason, bankType)
        if not ok or (reason ~= nil and reason ~= (Enum.BankLockedReason and Enum.BankLockedReason.None or 0)) then return false end
    end
    return true
end

local function LastEquippedSlot()
    return math.max(INVSLOT_LAST_EQUIPPED or 19, tonumber(CONTAINER_BAG_OFFSET) or 0)
end

local function CollectEquipped()
    if not GetInventoryItemID then return nil end
    local tab = { items = {} }
    local function Add(slot, stacked)
        local itemID = GetInventoryItemID("player", slot)
        if not itemID then return end
        local count = stacked and GetInventoryItemCount and GetInventoryItemCount("player", slot)
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        tab.items[slot] = {
            id = itemID,
            link = link,
            name = link and link:match("%[(.-)%]"),
            icon = GetInventoryItemTexture and GetInventoryItemTexture("player", slot),
            count = tonumber(count) or 1,
        }
    end
    for slot = INVSLOT_FIRST_EQUIPPED or 1, LastEquippedSlot() do
        Add(slot)
    end
    if INVSLOT_AMMO and INVSLOT_AMMO < (INVSLOT_FIRST_EQUIPPED or 1) then
        Add(INVSLOT_AMMO, true)
    end
    return tab
end

-- Capture ----------------------------------------------------------------------

function RoutineData:CaptureBags(useDirtyBags)
    local charKey = self:GetCurrentCharacterKey()
    if not charKey then return end
    local previous = self.db.snapshots.bags[charKey]
    local dirty = useDirtyBags and dirtyBags
    local cached = dirty and next(dirty) and previous == bagSnapshot and bagContainers
    dirtyBags = nil
    local tabs, containers = CollectBags(cached, dirty)
    if not containers then
        bagContainers = nil
        return
    end
    if not tabs then return end
    local now = Now()
    local record = self:GetCharacterRecord(charKey, true)
    record.classFile = select(2, UnitClass("player")) or record.classFile
    local snapshot = { tabs = tabs, updatedAt = now }
    bagContainers, bagSnapshot = containers, snapshot
    Inventory.StoreCharacterSnapshot(charKey, "bags", snapshot, CountBags(tabs))
end

function RoutineData:CaptureCharacterBank(probeEmptySlots)
    local charKey = self:GetCurrentCharacterKey()
    local tabs = CollectCharacterBank(probeEmptySlots)
    if not charKey or not tabs then return end
    Inventory.StoreCharacterSnapshot(charKey, "bank", { tabs = tabs, updatedAt = Now() })
end

local function StoreWarbandBank(self, tabs, now)
    local counts = {}
    for index, tab in ipairs(tabs) do
        counts[index] = CountTab(tab)
    end
    self.db.warband = { tabs = counts, updatedAt = now }
    self.db.snapshots.warband = { tabs = tabs, updatedAt = now }
    self:Fire("ItemsUpdated", nil, "warband")
end

function RoutineData:CaptureWarbandBank(probeEmptySlots)
    local bankType = Enum and Enum.BankType and Enum.BankType.Account
    if not CanReadBank(bankType) then return end
    local tabs = CollectPurchasedBank(bankType, probeEmptySlots)
    if tabs then StoreWarbandBank(self, tabs, Now()) end
end

local function BankItemCount(itemID, accountBank)
    if not (C_Item and C_Item.GetItemCount) then return nil end
    local okTotal, total = pcall(C_Item.GetItemCount, itemID, true, false, true, accountBank)
    local okOther, other = pcall(C_Item.GetItemCount, itemID, accountBank, false, accountBank, false)
    if not okTotal or not okOther or type(total) ~= "number" or type(other) ~= "number" then return nil end
    if issecretvalue and (issecretvalue(total) or issecretvalue(other)) then return nil end
    return total - other
end

local function FindChangedItems(before, after, changedItems)
    local changed = false
    for slot = 1, before.slots do
        local old, new = before.items and before.items[slot], after.items[slot]
        if (old or new) and (not old or not new or old.id ~= new.id or old.count ~= new.count
            or old.link ~= new.link or old.petSpeciesID ~= new.petSpeciesID) then
            if old and old.id then changedItems[old.id] = true end
            if new and new.id then changedItems[new.id] = true end
            changed = true
        end
    end
    return changed
end

local function CaptureCraftBank(bankType, dirty)
    local self = RoutineData
    local charKey = self:GetCurrentCharacterKey()
    if not charKey then return false end
    local accountBank = bankType == Enum.BankType.Account
    local previous = accountBank and self.db.snapshots.warband
        or not accountBank and self.db.snapshots.characters[charKey]
    if not previous or not previous.tabs then return true end
    if not CanReadBank(bankType) then return false end
    local metadata = BankMetadata(bankType)
    if not metadata or #metadata ~= #previous.tabs then return false end

    local changedItems, tabs = {}, {}
    local matchedTab = false
    for index, info in ipairs(metadata) do
        local old = previous.tabs[index]
        if not old or (old.bagID and old.bagID ~= info.ID) then return false end
        local tab = old
        if dirty[index] or dirty[info.ID] then
            matchedTab = true
            local observed = SnapshotBankTab(info, index, true)
            if not observed or observed.slots ~= old.slots then return false end
            if FindChangedItems(old, observed, changedItems) then tab = observed end
        end
        tabs[index] = tab
    end
    if not next(changedItems) then return not matchedTab end

    local counts = Inventory.CountTabs(tabs)
    for itemID in pairs(changedItems) do
        if (counts[itemID] or 0) ~= BankItemCount(itemID, accountBank) then return false end
    end
    local now = Now()
    for index, tab in ipairs(tabs) do
        if tab ~= previous.tabs[index] then
            tab.updatedAt = now
        elseif not tab.updatedAt then
            tab.updatedAt = previous.updatedAt
        end
    end
    if accountBank then
        StoreWarbandBank(self, tabs, now)
    else
        Inventory.StoreCharacterSnapshot(charKey, "bank", { tabs = tabs, updatedAt = now }, counts)
    end
    return true
end

function RoutineData:CaptureEquipped()
    local charKey = self:GetCurrentCharacterKey()
    local tab = CollectEquipped()
    if not charKey or not tab then return end
    Inventory.StoreCharacterSnapshot(charKey, "equipped", { tabs = { tab }, updatedAt = Now() })
end

-- Events -----------------------------------------------------------------------

local state = { craftBank = { changes = {} } }
local bankTypesByContainer = {}

local function QueueCraftBankUpdate(activity)
    if activity.queued or not activity.lastCraft or GetTime() - activity.lastCraft > CRAFT_BANK_WINDOW
        or not next(activity.changes) then return end
    activity.queued = true
    C_Timer.After(INVENTORY_CAPTURE_INTERVAL, function()
        activity.queued = nil
        if state.craftBank ~= activity or state.bankOpen or GetTime() - activity.lastCraft > CRAFT_BANK_WINDOW then return end
        local changes = activity.changes
        activity.changes = {}
        for bankType, slots in pairs(changes) do
            local dirty = {}
            for slot, change in pairs(slots) do
                if change.at >= activity.lastCraft - CRAFT_BANK_WINDOW then dirty[slot] = true end
            end
            if next(dirty) and not CaptureCraftBank(bankType, dirty) then
                local retry = {}
                for slot in pairs(dirty) do
                    if not slots[slot].retried then
                        slots[slot].retried = true
                        retry[slot] = slots[slot]
                    end
                end
                if next(retry) then activity.changes[bankType] = retry end
            end
        end
        QueueCraftBankUpdate(activity)
    end)
end

local function RecordCraftBankChange(bankType, slot)
    if state.bankOpen or not bankType or type(slot) ~= "number" or slot <= 0 then return end
    local activity = state.craftBank
    local slots = activity.changes[bankType]
    if not slots then
        slots = {}
        activity.changes[bankType] = slots
    end
    slots[slot] = { at = GetTime() }
    QueueCraftBankUpdate(activity)
end

local function RecordCraftBankContainer(bagID)
    if state.bankOpen or type(bagID) ~= "number" then return end
    RecordCraftBankChange(bankTypesByContainer[bagID], bagID)
end

local function Debounced(key, func, sessionKey, minimumInterval)
    local queue = sessionKey and state[sessionKey] or (not sessionKey and state)
    if not queue or queue[key] then return end
    local delay = CAPTURE_DEBOUNCE
    if minimumInterval then
        queue.lastCapture = queue.lastCapture or {}
        local last = queue.lastCapture[key]
        delay = last and math.max(0, last + minimumInterval - GetTime()) or 0
    end
    queue[key] = true
    C_Timer.After(delay, function()
        queue[key] = nil
        if sessionKey and state[sessionKey] ~= queue then return end
        if minimumInterval then queue.lastCapture[key] = GetTime() end
        func(RoutineData)
    end)
end

local function CaptureUpdatedBags(self)
    self:CaptureBags(true)
end

local function CaptureOpenBank()
    RoutineData:CaptureCharacterBank()
    RoutineData:CaptureWarbandBank()
end

local function CaptureUpdatedCharacterBank(self)
    self:CaptureCharacterBank(true)
end

local function CaptureUpdatedWarbandBank(self)
    self:CaptureWarbandBank(true)
end

local function QueueBankUpdate(bankType)
    local types = Enum and Enum.BankType
    if not types or bankType == nil or bankType == types.Character then
        Debounced("bank", CaptureUpdatedCharacterBank, "bankOpen", INVENTORY_CAPTURE_INTERVAL)
    end
    if not types or bankType == nil or bankType == types.Account then
        Debounced("warband", CaptureUpdatedWarbandBank, "bankOpen", INVENTORY_CAPTURE_INTERVAL)
    end
end

local raceAtlasNames = {
    earthendwarf = "earthen",
    harronir = "haranir",
    highmountaintauren = "highmountain",
    lightforgeddraenei = "lightforged",
    scourge = "undead",
    zandalaritroll = "zandalari",
}

local function CaptureRaceIcon()
    local charKey = RoutineData:GetCurrentCharacterKey()
    local _, race = UnitRace("player")
    local sex = UnitSex("player")
    if not (charKey and race and (sex == 2 or sex == 3) and C_Texture and C_Texture.GetAtlasInfo) then return end

    race = race:lower()
    local suffix = (raceAtlasNames[race] or race) .. (sex == 2 and "-male" or "-female")
    local atlas = "raceicon128-" .. suffix
    if not C_Texture.GetAtlasInfo(atlas) then atlas = "raceicon-" .. suffix end
    if C_Texture.GetAtlasInfo(atlas) then
        RoutineData:GetCharacterRecord(charKey, true).raceAtlas = atlas
    end
end

local handlers = {
    PLAYER_LEAVING_WORLD = function()
        state.craftBank = { changes = {} }
    end,
    PLAYER_ENTERING_WORLD = function(isInitialLogin, isReloadingUi)
        state.craftBank = { changes = {} }
        local captureEquipped = isInitialLogin or isReloadingUi or isInitialLogin == nil
        C_Timer.After(1, function()
            CaptureRaceIcon()
            RoutineData:CaptureBags()
            if captureEquipped then RoutineData:CaptureEquipped() end
        end)
    end,
    PLAYER_EQUIPMENT_CHANGED = function(slot)
        if (tonumber(slot) or 0) > LastEquippedSlot() then return end
        Debounced("equipped", function() RoutineData:CaptureEquipped() end)
    end,
    UNIT_INVENTORY_CHANGED = function(unit)
        if unit ~= "player" or state.inventoryReady then return end
        state.inventoryReady = true
        Debounced("equipped", function() RoutineData:CaptureEquipped() end)
    end,
    BANKFRAME_OPENED = function()
        if state.bankOpen then return end
        state.craftBank = { changes = {} }
        local session = {}
        state.bankOpen = session
        C_Timer.After(0.3, function()
            if state.bankOpen == session then CaptureOpenBank() end
        end)
    end,
    BANKFRAME_CLOSED = function()
        local session = state.bankOpen
        state.bankOpen = nil
        if not session then return end
        if session.bank then RoutineData:CaptureCharacterBank() end
        if session.warband then RoutineData:CaptureWarbandBank() end
    end,
    BAG_UPDATE = function(bagID)
        RecordCraftBankContainer(bagID)
        if not bagContainers or bagContainers[bagID] == nil then return end
        dirtyBags = dirtyBags or {}
        dirtyBags[bagID] = true
    end,
    BAG_CONTAINER_UPDATE = function()
        bagContainers = nil
        Debounced("bags", CaptureUpdatedBags, nil, INVENTORY_CAPTURE_INTERVAL)
    end,
    BAG_UPDATE_DELAYED = function()
        Debounced("bags", CaptureUpdatedBags, nil, INVENTORY_CAPTURE_INTERVAL)
        QueueBankUpdate()
    end,
    PLAYERBANKSLOTS_CHANGED = function(slot)
        if state.bankOpen then
            Debounced("bank", CaptureUpdatedCharacterBank, "bankOpen", INVENTORY_CAPTURE_INTERVAL)
        else
            RecordCraftBankChange(Enum.BankType.Character, slot)
        end
    end,
    PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED = function(slot)
        if state.bankOpen then
            Debounced("warband", CaptureUpdatedWarbandBank, "bankOpen", INVENTORY_CAPTURE_INTERVAL)
        else
            RecordCraftBankChange(Enum.BankType.Account, slot)
        end
    end,
    TRADE_SKILL_ITEM_CRAFTED_RESULT = function()
        if state.bankOpen then return end
        local activity = state.craftBank
        activity.lastCraft = GetTime()
        QueueCraftBankUpdate(activity)
    end,
    BANK_TABS_CHANGED = QueueBankUpdate,
    BANK_TAB_SETTINGS_UPDATED = QueueBankUpdate,
}

RoutineData:OnLogin(function()
    local bagIndex, bankType = Enum and Enum.BagIndex, Enum and Enum.BankType
    if bagIndex and bankType then
        for index = 1, 9 do
            local personal = bagIndex["CharacterBankTab_" .. index]
            local account = bagIndex["AccountBankTab_" .. index]
            if personal then bankTypesByContainer[personal] = bankType.Character end
            if account then bankTypesByContainer[account] = bankType.Account end
        end
    end
    local frame = CreateFrame("Frame")
    for event in pairs(handlers) do
        if IsEventValid(event) then frame:RegisterEvent(event) end
    end
    frame:SetScript("OnEvent", function(_, event, ...)
        handlers[event](...)
    end)
end)
