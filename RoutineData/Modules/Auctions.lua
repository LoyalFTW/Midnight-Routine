local _, ns = ...
local RoutineData = ns.RoutineData
local Inventory = ns.Inventory

local RETURN_EVENT_WINDOW = 60
local completed, removedListings, pendingBids = {}, {}, {}
local session, commodityRequest

local function NewItem(itemID, quantity, link, speciesID)
    if type(itemID) ~= "number" or itemID <= 0 or type(quantity) ~= "number" or quantity <= 0 then return nil end
    return Inventory.CaptureBattlePet({
        id = itemID,
        count = quantity,
        link = link,
        name = (link and link:match("%[(.-)%]")) or (C_Item and C_Item.GetItemNameByID(itemID)),
        icon = C_Item and C_Item.GetItemIconByID(itemID),
        petSpeciesID = speciesID and speciesID > 0 and speciesID or nil,
    })
end

local function ReadListing(info, now)
    local key = info.itemKey
    local item = key and NewItem(key.itemID, info.quantity, info.itemLink, key.battlePetSpeciesID)
    if not item then return nil end
    local seconds = info.timeLeftSeconds
    if not seconds and info.timeLeft then
        local _, maximum = C_AuctionHouse.GetTimeLeftBandInfo(info.timeLeft)
        seconds = maximum
    end
    item.auctionID = info.auctionID
    item.expiresAt = seconds and now + seconds
    return item
end

local function RememberRemovedListings(previous, active, sold, now)
    for auctionID, entry in pairs(removedListings) do
        if active[auctionID] or sold[auctionID] or entry.untilTime <= now then
            removedListings[auctionID] = nil
        end
    end
    for _, tab in pairs(previous and previous.tabs or {}) do
        for _, item in pairs(tab.items or {}) do
            local auctionID = item.auctionID
            if auctionID and not (active[auctionID] or sold[auctionID] or completed[auctionID]) then
                removedListings[auctionID] = { item = item, untilTime = now + RETURN_EVENT_WINDOW }
            end
        end
    end
end

function RoutineData:CaptureAuctions()
    local charKey = self:GetCurrentCharacterKey()
    if not charKey or not C_AuctionHouse.HasFullOwnedAuctionResults() then return end
    local now = Inventory.Now()
    local tab = { name = AUCTIONS or "Auctions", items = {} }
    local active, sold = {}, {}
    for index = 1, C_AuctionHouse.GetNumOwnedAuctions() do
        local info = C_AuctionHouse.GetOwnedAuctionInfo(index)
        if not info or not info.auctionID or info.status == nil then return end
        local auctionID = info.auctionID
        if info.status == Enum.AuctionStatus.Active and not completed[auctionID] then
            local item = ReadListing(info, now)
            if not item then return end
            tab.items[index] = item
            active[auctionID] = true
        elseif info.status == Enum.AuctionStatus.Sold then
            sold[auctionID] = true
        end
    end
    local previous = self.db.snapshots.auctions[charKey]
    RememberRemovedListings(previous, active, sold, now)
    Inventory.StoreCharacterSnapshot(charKey, "auctions", { tabs = { tab }, updatedAt = now })
end

local function FindOwnedListing(auctionID)
    for index = 1, C_AuctionHouse.GetNumOwnedAuctions() do
        local info = C_AuctionHouse.GetOwnedAuctionInfo(index)
        if info and info.auctionID == auctionID then return info end
    end
end

local function FindSavedListing(snapshot, auctionID)
    for tabIndex, tab in pairs(snapshot and snapshot.tabs or {}) do
        for slot, item in pairs(tab.items or {}) do
            if item.auctionID == auctionID then return item, tabIndex, slot end
        end
    end
end

local function AddToMail(charKey, item)
    RoutineData:GetCharacterRecord(charKey, true)
    RoutineData:AppendMailItems(charKey, { item })
end

local function ReturnListing(auctionID)
    if type(auctionID) ~= "number" or auctionID <= 0 or completed[auctionID] then return end
    local charKey = RoutineData:GetCurrentCharacterKey()
    if not charKey then return end

    local now = Inventory.Now()
    local owned = FindOwnedListing(auctionID)
    if owned and owned.status == Enum.AuctionStatus.Sold then return end
    local snapshot = RoutineData.db.snapshots.auctions[charKey]
    local saved, tabIndex, slot = FindSavedListing(snapshot, auctionID)
    local removed = removedListings[auctionID]
    local item = (owned and ReadListing(owned, now)) or saved
        or (removed and removed.untilTime > now and removed.item)
    if not item then return end

    local attachment = CopyTable(item)
    attachment.auctionID = nil
    attachment.expiresAt = nil
    completed[auctionID] = true
    removedListings[auctionID] = nil
    if saved then
        local updated = CopyTable(snapshot)
        updated.tabs[tabIndex].items[slot] = nil
        updated.updatedAt = now
        Inventory.StoreCharacterSnapshot(charKey, "auctions", updated, nil, true)
    end
    AddToMail(charKey, attachment)
    if saved then RoutineData:Fire("ItemsUpdated", charKey, "auctions") end
end

local function FindPurchase(auctionID)
    local info = C_AuctionHouse.GetAuctionInfoByID(auctionID)
    local key = info and info.itemKey
    if not key then return nil end
    for index = 1, C_AuctionHouse.GetNumItemSearchResults(key) do
        local result = C_AuctionHouse.GetItemSearchResultInfo(key, index)
        if result and result.auctionID == auctionID then
            return NewItem(key.itemID, result.quantity, result.itemLink or info.itemLink, key.battlePetSpeciesID)
        end
    end
end

local function RememberBid(auctionID)
    if type(auctionID) ~= "number" or auctionID <= 0 or completed[auctionID] then return end
    pendingBids[auctionID] = FindPurchase(auctionID) or pendingBids[auctionID]
end

local function CompleteItemPurchase(auctionID)
    if type(auctionID) ~= "number" or auctionID <= 0 or completed[auctionID] then return end
    local charKey = RoutineData:GetCurrentCharacterKey()
    local item = pendingBids[auctionID] or FindPurchase(auctionID)
    if not charKey or not item then return end
    pendingBids[auctionID] = nil
    completed[auctionID] = true
    AddToMail(charKey, item)
end

local function RememberCommodityPurchase(itemID, quantity)
    local item = NewItem(itemID, quantity)
    commodityRequest = item and { item = item } or nil
end

local function CompleteCommodityPurchase(itemID, quantity)
    local request = commodityRequest
    if request and request.item.id ~= itemID then request = nil end
    if request and request.recorded then return end
    local charKey = RoutineData:GetCurrentCharacterKey()
    local item = NewItem(itemID, quantity)
    if not charKey or not item then return end
    if request then request.recorded = true end
    AddToMail(charKey, item)
end

local function CommodityPurchaseSucceeded()
    local request = commodityRequest
    if not request or request.recorded then return end
    C_Timer.After(0, function()
        if request == commodityRequest and not request.recorded then
            CompleteCommodityPurchase(request.item.id, request.item.count)
        end
    end)
end

local function QueryOwnedAuctions()
    if not (session and session.needsQuery and C_AuctionHouse.IsThrottledMessageSystemReady()) then return end
    session.needsQuery = nil
    C_AuctionHouse.QueryOwnedAuctions({})
end

local function QueueOwnedQuery()
    local current = session
    if not current or current.queryQueued then return end
    current.queryQueued = true
    C_Timer.After(0.5, function()
        if session ~= current then return end
        current.queryQueued = nil
        current.needsQuery = true
        QueryOwnedAuctions()
    end)
end

local function OpenAuctionHouse()
    if session then return end
    session = {}
    QueueOwnedQuery()
end

local function CloseAuctionHouse()
    session = nil
end

local function HandleAuctionNotification(notification, _, auctionID)
    local types = Enum.AuctionHouseNotification
    if notification == types.AuctionWon then
        CompleteItemPurchase(auctionID)
    elseif notification == types.AuctionExpired then
        ReturnListing(auctionID)
    elseif notification == types.AuctionSold then
        QueueOwnedQuery()
    end
end

local handlers = {
    AUCTION_HOUSE_SHOW = OpenAuctionHouse,
    AUCTION_HOUSE_CLOSED = CloseAuctionHouse,
    AUCTION_HOUSE_THROTTLED_SYSTEM_READY = QueryOwnedAuctions,
    AUCTION_HOUSE_AUCTION_CREATED = QueueOwnedQuery,
    AUCTION_CANCELED = ReturnListing,
    AUCTION_HOUSE_AUCTIONS_EXPIRED = ReturnListing,
    AUCTION_HOUSE_PURCHASE_COMPLETED = CompleteItemPurchase,
    AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION = HandleAuctionNotification,
    COMMODITY_PURCHASED = CompleteCommodityPurchase,
    COMMODITY_PURCHASE_SUCCEEDED = CommodityPurchaseSucceeded,
    COMMODITY_PURCHASE_FAILED = function()
        commodityRequest = nil
    end,
    OWNED_AUCTIONS_UPDATED = function()
        if session then RoutineData:CaptureAuctions() end
    end,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function(interactionType)
        if interactionType == Enum.PlayerInteractionType.Auctioneer then OpenAuctionHouse() end
    end,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(interactionType)
        if interactionType == Enum.PlayerInteractionType.Auctioneer then CloseAuctionHouse() end
    end,
}

RoutineData:OnLogin(function()
    if not (C_AuctionHouse and C_AuctionHouse.GetOwnedAuctionInfo and Enum and Enum.AuctionStatus) then return end
    hooksecurefunc(C_AuctionHouse, "PlaceBid", RememberBid)
    hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", RememberCommodityPurchase)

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
