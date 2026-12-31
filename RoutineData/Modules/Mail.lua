local _, ns = ...
local RoutineData = ns.RoutineData
local Inventory = ns.Inventory

local DAY = 86400
local MAIL_LIFETIME = 30 * DAY
local COD_LIFETIME = 3 * DAY
local pendingTransfer, mailbox

local function NewAttachment(name, itemID, icon, count, quality, link, expiresAt)
    if not itemID and link then
        itemID = tonumber(link:match("item:(%d+)"))
            or (Inventory.GetPetSpeciesFromLink(link) and Inventory.PetCageItemID)
    end
    if type(itemID) ~= "number" or itemID <= 0 or type(count) ~= "number" or count <= 0 then return nil end
    return {
        id = itemID,
        link = link,
        name = name or (link and link:match("%[(.-)%]")),
        icon = icon,
        count = count,
        quality = quality,
        expiresAt = expiresAt,
    }
end

local function ReadInboxAttachments(index, expectedCount, expiresAt)
    local items = {}
    if expectedCount == 0 then return items end
    for slot = 1, ATTACHMENTS_MAX_RECEIVE or ATTACHMENTS_MAX or 16 do
        local name, itemID, icon, count, quality = GetInboxItem(index, slot)
        if name or itemID or icon then
            local link = GetInboxItemLink and GetInboxItemLink(index, slot)
            local item = NewAttachment(name, itemID, icon, count, quality, link, expiresAt)
            if not item then return nil end
            items[#items + 1] = Inventory.CaptureBattlePet(item, C_TooltipInfo and C_TooltipInfo.GetInboxItem, index, slot)
        end
    end
    if #items ~= expectedCount then return nil end
    return items
end

local function ReadInbox(now)
    local numItems, totalItems = GetInboxNumItems()
    if type(numItems) ~= "number" or numItems < 0 or (totalItems and numItems < totalItems) then return nil end
    local tab = { name = INBOX or "Inbox", items = {} }
    for index = 1, numItems do
        local _, _, sender, subject, _, _, daysLeft, itemCount = GetInboxHeaderInfo(index)
        if sender == nil and subject == nil then return nil end
        local expiresAt = type(daysLeft) == "number" and now + daysLeft * DAY or nil
        local attachments = ReadInboxAttachments(index, tonumber(itemCount) or 0, expiresAt)
        if not attachments then return nil end
        for _, item in ipairs(attachments) do
            tab.items[#tab.items + 1] = item
        end
    end
    tab.slots = #tab.items
    return tab
end

function RoutineData:CaptureMail()
    local charKey = self:GetCurrentCharacterKey()
    if not charKey then return false end
    local now = Inventory.Now()
    local tab = ReadInbox(now)
    if not tab then return false end
    Inventory.StoreCharacterSnapshot(charKey, "mail", {
        tabs = { tab }, updatedAt = now, capturedAt = now, complete = true,
    })
    return true
end

function RoutineData:AppendMailItems(charKey, items, lifetime)
    local record = self:GetCharacterRecord(charKey)
    if not record or #items == 0 then return end
    local now = Inventory.Now()
    local previous = self.db.snapshots.mail[charKey]
    local tab = { name = INBOX or "Inbox", items = {} }
    for _, oldTab in pairs(previous and previous.tabs or {}) do
        for _, item in pairs(oldTab.items or {}) do
            if not self:IsItemExpired(item, now) then
                tab.items[#tab.items + 1] = item
            end
        end
    end
    if not previous then
        for itemID, count in pairs(record.mail or {}) do
            if count > 0 then tab.items[#tab.items + 1] = { id = itemID, count = count } end
        end
    end
    for _, item in ipairs(items) do
        local attachment = CopyTable(item)
        attachment.expiresAt = attachment.expiresAt or now + (lifetime or MAIL_LIFETIME)
        tab.items[#tab.items + 1] = attachment
    end
    tab.slots = #tab.items
    Inventory.StoreCharacterSnapshot(charKey, "mail", {
        tabs = { tab }, updatedAt = now, complete = previous ~= nil and previous.complete == true,
        capturedAt = previous and previous.capturedAt,
    })
end

local function ReadOutgoingAttachments()
    local items = {}
    for slot = 1, ATTACHMENTS_MAX_SEND or 12 do
        local name, itemID, icon, count, quality = GetSendMailItem(slot)
        local link = GetSendMailItemLink(slot)
        if name or itemID or icon or link or (HasSendMailItem and HasSendMailItem(slot)) then
            local item = NewAttachment(name, itemID, icon, count, quality, link)
            if not item then return nil end
            items[#items + 1] = Inventory.CaptureBattlePet(item, C_TooltipInfo and C_TooltipInfo.GetSendMailItem, slot)
        end
    end
    return items
end

local function BeginSend(recipient)
    if pendingTransfer or not mailbox then return end
    local charKey = Inventory.FindCharacterByName(recipient)
    pendingTransfer = { event = "MAIL_SEND_SUCCESS" }
    if not charKey or charKey == RoutineData:GetCurrentCharacterKey() then return end
    pendingTransfer.key = charKey
    pendingTransfer.items = ReadOutgoingAttachments()
    local cod = GetSendMailCOD and tonumber(GetSendMailCOD()) or 0
    pendingTransfer.lifetime = cod > 0 and COD_LIFETIME or MAIL_LIFETIME
end

local function BeginReturn(index)
    if pendingTransfer or not mailbox then return end
    if type(index) ~= "number" or index < 1 or index > (GetInboxNumItems() or 0) then return end
    pendingTransfer = { event = "MAIL_SUCCESS" }
    local _, _, sender, _, _, _, _, itemCount = GetInboxHeaderInfo(index)
    local charKey = Inventory.FindCharacterByName(sender)
    if not charKey or charKey == RoutineData:GetCurrentCharacterKey() then return end
    pendingTransfer.key = charKey
    pendingTransfer.items = ReadInboxAttachments(index, tonumber(itemCount) or 0)
end

local function QueueInboxScan(session, retries)
    if session.queued then return end
    session.queued = true
    C_Timer.After(retries and 0.25 or 0, function()
        session.queued = nil
        if mailbox ~= session then return end
        if not RoutineData:CaptureMail() and (retries or 2) > 0 then
            QueueInboxScan(session, (retries or 2) - 1)
        end
    end)
end

local function FinishTransfer(event)
    local transfer = pendingTransfer
    if not transfer or transfer.event ~= event then return end
    pendingTransfer = nil
    if transfer.key and transfer.items then
        RoutineData:AppendMailItems(transfer.key, transfer.items, transfer.lifetime)
    end
    if event == "MAIL_SEND_SUCCESS" then
        RoutineData:CaptureBags()
    elseif mailbox then
        QueueInboxScan(mailbox)
    else
        RoutineData:CaptureMail()
    end
end

RoutineData:OnLogin(function()
    if not (GetInboxNumItems and GetInboxHeaderInfo and GetInboxItem) then return end
    local frame = CreateFrame("Frame")
    for _, event in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_SUCCESS", "MAIL_FAILED" }) do
        if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then
            frame:RegisterEvent(event)
        end
    end
    if SendMail and GetSendMailItem and GetSendMailItemLink then
        hooksecurefunc("SendMail", BeginSend)
    end
    if ReturnInboxItem then
        hooksecurefunc("ReturnInboxItem", BeginReturn)
    end
    frame:SetScript("OnEvent", function(_, event)
        if event == "MAIL_SHOW" then
            mailbox = mailbox or {}
        elseif event == "MAIL_CLOSED" then
            if mailbox and mailbox.queued then RoutineData:CaptureMail() end
            mailbox = nil
        elseif event == "MAIL_INBOX_UPDATE" then
            if mailbox then QueueInboxScan(mailbox) end
        elseif event == "MAIL_FAILED" then
            pendingTransfer = nil
        else
            FinishTransfer(event)
        end
    end)
end)
