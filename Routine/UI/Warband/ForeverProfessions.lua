local _, ns = ...
if ns.Inactive or not ns.MR.isForever then return end

local MR = ns.MR
local Warband = ns.WarbandBoardInternal
local L = Warband.L
local Inventory = _G.RoutineData.API
local SetOneAnchor, SetTwoAnchors = ns.SetOneAnchor, ns.SetTwoAnchors

local function CreateText(parent, offset, header)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFont(header and ns.FONT_HEADERS or ns.FONT_ROWS, math.max(8, Warband.GetFontSize() + offset), Warband.GetFontFlags())
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

local function SizeButton(button, minimum)
    button:SetWidth(math.max(minimum, math.ceil(button._lbl:GetStringWidth()) + 16))
end

local function CreateButton(parent, text, onClick)
    local button = ns.HeaderButton(parent, {
        height = 24,
        font = ns.FONT_ROWS,
        fontSize = math.max(8, Warband.GetFontSize() - 1),
        text = text,
        onClick = onClick,
    })
    SizeButton(button, 52)
    return button
end

local function ItemName(itemID)
    return C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID) or tostring(itemID)
end

local function BagCount(itemID, owner, stock, characterInfo, demo)
    if owner.isCurrent and not demo then
        local count = ns.Forever.ProfessionBagCount(itemID)
        if count ~= nil then return count end
    end
    local bags = stock and stock.bags or 0
    if bags > 0 or demo or (characterInfo and characterInfo.updatedAt and (characterInfo.updatedAt.bags or 0) > 0) then
        return bags
    end
end

local function GetCraftMaterials(row, demo)
    local requirements = {}
    for itemID, required in pairs(row.recipe.reagents or {}) do
        requirements[itemID] = required
    end
    if row.definition.tool then
        requirements[row.definition.tool] = math.max(1, requirements[row.definition.tool] or 0)
    end
    local materials = {}
    if not next(requirements) then return materials end
    local owner = row.character
    local characterInfo = not demo and Inventory.GetCharacterInfo and Inventory.GetCharacterInfo(owner.key)
    for itemID, needed in pairs(requirements) do
        local counts = not demo and Inventory.GetItemCounts(itemID)
        local entries = demo and demo.stock[itemID] or counts and counts.characters or {}
        local ownerStock
        for _, entry in ipairs(entries) do
            if entry.key == owner.key then ownerStock = entry break end
        end
        local bags = BagCount(itemID, owner, ownerStock, characterInfo, demo)
        materials[#materials + 1] = { id = itemID, needed = needed, bags = bags, stock = entries }
    end
    table.sort(materials, function(left, right) return left.id < right.id end)
    return materials
end

local function CharacterLabel(name, realm)
    return realm and realm ~= "" and (name .. " · " .. realm) or name
end

local function ShowProfessionTooltip(widget)
    local row = widget._entry
    if not row then return end
    ns.ShowTooltip(widget, { build = function(tooltip)
        tooltip:SetText(widget.name:GetText())
        local character = row.character
        tooltip:AddLine(CharacterLabel(character.name, character.realm))
        tooltip:AddLine(widget.cooldown:GetText(), 0.87, 0.91, 0.96)
        if row.remaining and row.remaining > 0 and not row.duration then
            tooltip:AddLine(L["Forever_Cooldown_DurationUnavailable"], 0.58, 0.68, 0.75)
        end
        if row.checkedAt then
            tooltip:AddLine(string.format(L["Forever_Cooldown_Checked"], Warband.WBFormatTimestamp(row.checkedAt)), 0.58, 0.68, 0.75)
        end
        if row.definition.sharedLabel then
            tooltip:AddLine(L[row.definition.sharedLabel], 0.67, 0.84, 0.92, true)
        end
        if row.definition.hint then
            tooltip:AddLine(L[row.definition.hint], 0.67, 0.84, 0.92, true)
        end
        local materials = GetCraftMaterials(row, MR._foreverProfessionDemo)
        if #materials == 0 then return end
        tooltip:AddLine(" ")
        tooltip:AddLine(L["Forever_Cooldown_OneCraft"], 0.67, 0.84, 0.92)
        for _, material in ipairs(materials) do
            local enough = material.bags and material.bags >= material.needed
            local r, g, b = 0.65, 0.73, 0.79
            if enough then
                r, g, b = 0.43, 0.89, 0.57
            elseif material.bags then
                r, g, b = 1, 0.76, 0.28
            end
            tooltip:AddDoubleLine(ItemName(material.id), string.format(L["Forever_Cooldown_BagCount"], material.bags or "?", material.needed),
                0.94, 0.96, 0.98, r, g, b)
            if not enough then
                for _, stock in ipairs(material.stock) do
                    local name, realm = MR:ParseCharacterKey(stock.key)
                    local label = CharacterLabel(name, MR:GetRealmDisplay(realm))
                    if stock.key ~= character.key and stock.bags > 0 then
                        tooltip:AddDoubleLine(label .. " · " .. L["AltBoard_BankBags"], tostring(stock.bags), 0.64, 0.75, 0.82, 0.86, 0.90, 0.95)
                    end
                    if stock.bank > 0 then
                        tooltip:AddDoubleLine(label .. " · " .. L["AltBoard_BankCharacter"], tostring(stock.bank), 0.64, 0.75, 0.82, 0.86, 0.90, 0.95)
                    end
                end
            end
        end
    end })
end

local function CreateRow(parent)
    local widget = CreateFrame("Frame", nil, parent)
    widget:EnableMouse(true)
    widget.name = CreateText(widget, 0)
    widget.cooldown = CreateText(widget, 0, true)
    widget.cooldown:SetJustifyH("RIGHT")
    widget.cooldownBar, widget.cooldownFill = Warband.WBCreateTrackerBar(widget)
    widget:SetScript("OnEnter", ShowProfessionTooltip)
    widget:SetScript("OnLeave", ns.HideOwnedTooltip)
    widget:SetScript("OnHide", ns.HideOwnedTooltip)
    return widget
end

local function LayoutRow(widget, compact, overview)
    widget:SetHeight(compact and 24 or 32)
    widget.name:SetFont(ns.FONT_ROWS, math.max(8, Warband.GetFontSize() - (compact and 1 or 0)), Warband.GetFontFlags())
    widget.cooldown:SetFont(ns.FONT_HEADERS, math.max(8, Warband.GetFontSize() - (compact and 1 or 0)), Warband.GetFontFlags())
    SetTwoAnchors(widget.name, "TOPLEFT", widget, "TOPLEFT", 0, 0,
        "RIGHT", widget.cooldown, "LEFT", -8, 0)
    SetOneAnchor(widget.cooldown, "TOPRIGHT", widget, "TOPRIGHT", 0, 0)
    Warband.WBLayoutTrackerBar(widget, widget.cooldownBar, compact, overview)
end

local function RenderCooldown(widget, remaining, duration)
    local status = L["Forever_Cooldown_Unknown"]
    local fraction = 0
    local r, g, b = 0.65, 0.73, 0.79
    if remaining == 0 then
        status = L["Forever_Cooldown_Ready"]
        r, g, b = 0.20, 0.95, 0.60
        fraction = 1
    elseif remaining then
        status = remaining < 60 and string.format(L["Forever_Cooldown_Seconds"], math.ceil(remaining))
            or Warband.WBFormatDurationShort(remaining)
        r, g, b = 1.00, 0.76, 0.28
        if type(duration) == "number" and duration > 0 then
            fraction = math.max(0, 1 - remaining / duration)
        end
    end
    widget.cooldown:SetText(status)
    widget.cooldown:SetTextColor(r, g, b)
    widget.cooldownFill:SetColorTexture(r, g, b, 0.88)
    widget.cooldownFill:SetWidth(math.max(1, widget.cooldownBarWidth * fraction))
    widget.cooldownFill:SetShown(fraction > 0)
end

local function RenderRow(widget, row, compact, overview, barWidth)
    LayoutRow(widget, compact, overview)
    local previous = widget._entry
    if previous and (previous.character.key ~= row.character.key or previous.definition.id ~= row.definition.id) then
        ns.HideOwnedTooltip(widget)
    end
    widget._entry = row
    widget.cooldownBarWidth = barWidth
    widget.name:SetText(ns.Forever.ProfessionCooldownName(row.definition))
    RenderCooldown(widget, row.remaining, row.duration)
end

local function UpdateProfessionCooldowns(frame)
    local pane = frame.professionPane
    local now = GetServerTime()
    for index = 1, pane.rowCount do
        local widget = pane.rows[index]
        local row = widget._entry
        if row.readyAt then
            local remaining = math.max(0, row.readyAt - now)
            if (remaining == 0) ~= (row.remaining == 0) then
                MR:RefreshForeverProfessionPane(frame)
                return
            end
            if remaining ~= row.remaining then
                row.remaining = remaining
                RenderCooldown(widget, remaining, row.duration)
            end
        end
    end
end

local function PositionProfessionBody(pane)
    local top = (pane.mode == "board" or (pane.exitDemo and pane.exitDemo:IsShown())) and -33 or -3
    SetTwoAnchors(pane.scroll, "TOPLEFT", pane, "TOPLEFT", 2, top,
        "BOTTOMRIGHT", pane, "BOTTOMRIGHT", -2, 6)
end

function MR:CreateForeverProfessionPane(frame, page, mode)
    local pane = CreateFrame("Frame", nil, page)
    pane:SetAllPoints()
    frame.professionPane = pane
    pane.mode = mode or "board"
    if mode == "main" then self.mainProfessionPane = frame end
    if not mode then
        local scope = CreateButton(pane, L["AltPicker_Title"], function()
            pane.selectedOnly = false
            pane.scroll:SetVerticalScroll(0)
            self:RefreshForeverProfessionPane(frame)
        end)
        scope:SetPoint("TOPLEFT", 0, 0)
        scope:Hide()
        pane.scope = scope
        self:CreateAltTrackerActions(pane, L["Forever_ProfessionPopout"], function()
            self:ToggleForeverProfessionTracker()
        end, function()
            if pane.selectedOnly then return frame.selectedCharKey end
        end)
    end
    if mode ~= "main" then
        pane.exitDemo = CreateButton(pane, L["Forever_Cooldown_ExitDemo"], function()
            self:ToggleForeverProfessionDemo(frame)
        end)
        pane.exitDemo:SetPoint("TOPLEFT", 0, 0)
        pane.exitDemo:Hide()
    end

    local scroll, content, update = Warband.WBCreateScrollArea(pane, { "TOPLEFT", pane, "TOPLEFT", 2, -36 },
        { "BOTTOMRIGHT", pane, "BOTTOMRIGHT", -2, 6 })
    pane.scroll, pane.content, pane.update = scroll, content, update
    scroll:HookScript("OnSizeChanged", function(_, width)
        local contentWidth = math.max(1, width - 8)
        if content:GetWidth() == contentWidth then return end
        content:SetWidth(contentWidth)
        if pane:IsVisible() then
            self:RefreshForeverProfessionPane(frame)
        end
    end)
    content:SetWidth(math.max(1, scroll:GetWidth() - 8))
    pane.empty = CreateText(content, 0)
    pane.empty:SetPoint("TOPLEFT", content, "TOPLEFT", 7, -8)
    pane.empty:SetPoint("RIGHT", content, "RIGHT", -7, 0)
    pane.empty:SetWordWrap(true)

    pane:SetScript("OnShow", function()
        self:RefreshForeverProfessionPane(frame)
        pane.ticker = C_Timer.NewTicker(5, function() UpdateProfessionCooldowns(frame) end)
    end)
    pane:SetScript("OnHide", function()
        if pane.ticker then pane.ticker:Cancel() end
        pane.ticker = nil
        pane.characters = nil
    end)
    if mode == "main" then
        function frame:RefreshCharacterScope()
            scroll:SetVerticalScroll(0)
            MR:RefreshForeverProfessionPane(self)
        end
    end
    if pane:IsVisible() then self:RefreshForeverProfessionPane(frame) end
end

local function GetTrackerAlpha()
    return math.max(0, math.min(1, tonumber(MR:GetWindowLayoutValue("foreverProfessionTrackerAlpha")) or 1))
end

local function IsTrackerCompact()
    return MR:GetWindowLayoutValue("foreverProfessionTrackerCompact") == true
end

local function IsTrackerCharacterHidden(key)
    local hidden = MR:GetWindowLayoutValue("foreverProfessionTrackerHiddenCharacters")
    return type(hidden) == "table" and hidden[key] == true
end

function MR:RefreshForeverProfessionPane(frame)
    local pane = frame.professionPane
    if not pane.scope and not pane.characters then pane.characters = self:GetWarbandWeeklyData(false, false) end
    local characters = frame._filteredBoardCharacters or pane.characters or {}
    local demo = self._foreverProfessionDemo
    if demo and demo.character then characters = { demo.character } end
    local selectedKey = pane.selectedOnly and frame.selectedCharKey
    if pane.mode == "main" then
        local selected = self:UpdateMainAltTrackerCharacterScope(characters)
        selectedKey = selected and selected.key
    end
    local overview = pane.mode == "board"
    local compact = pane.mode == "main" or (pane.mode == "popout" and IsTrackerCompact())
    local groups = self:GetForeverProfessionRows(characters, selectedKey, demo and demo.records, true)
    if pane.scope then pane.scope:SetShown(not not selectedKey) end
    if pane.exitDemo then
        pane.exitDemo:SetShown(demo ~= nil)
        if pane.scope and pane.scope:IsShown() then
            SetOneAnchor(pane.exitDemo, "LEFT", pane.scope, "RIGHT", 6, 0)
        else
            SetOneAnchor(pane.exitDemo, "TOPLEFT", pane, "TOPLEFT", 0, 0)
        end
    end
    PositionProfessionBody(pane)

    local y, headerCount, rowCount, hiddenCount = 0, 0, 0, 0
    local rows = ns.GetWidgetCache(pane, "rows")
    local function DrawRows(group, parent, rowY)
        local barWidth = math.max(1, parent:GetWidth() - 24)
        for _, row in ipairs(group) do
            rowCount = rowCount + 1
            local widget = rows[rowCount] or CreateRow(parent)
            rows[rowCount] = widget
            if widget:GetParent() ~= parent then widget:SetParent(parent) end
            SetTwoAnchors(widget, "TOPLEFT", parent, "TOPLEFT", 12, -rowY,
                "TOPRIGHT", parent, "TOPRIGHT", -12, -rowY)
            RenderRow(widget, row, compact, overview, barWidth)
            widget:Show()
            rowY = rowY + widget:GetHeight() + 4
        end
        return rowY
    end
    local opts = {
        content = pane.content,
        contentWidth = math.max(1, pane.content:GetWidth()),
        mode = overview and "overview" or "tracker",
        compact = compact,
        alpha = pane.mode == "popout" and 0.96 * GetTrackerAlpha() or 0.96,
    }
    local cards = ns.GetWidgetCache(pane, "cards")
    for _, character in ipairs(characters) do
        local group = groups[character.key]
        if group and not overview and IsTrackerCharacterHidden(character.key) then
            hiddenCount = hiddenCount + 1
        elseif group then
            headerCount = headerCount + 1
            local card = Warband.WBEnsureTrackerCard(pane, "cards", headerCount, pane.content)
            local top = Warband.WBLayoutTrackerCard(card, character, y, opts)
            local height = DrawRows(group, card, top) + (compact and 2 or 4)
            card:SetHeight(height)
            card:Show()
            y = y + height + (overview and 14 or compact and 6 or 10)
        end
    end
    ns.HideUnusedWidgets(cards, headerCount)
    ns.HideUnusedWidgets(rows, rowCount, ns.ResetCachedWidget)
    pane.rowCount = rowCount
    local hiddenLabel = hiddenCount > 0 and string.format(L["AltBoard_ConcentrationHiddenCount"], hiddenCount)
    local empty = hiddenLabel or L[demo and "Forever_Cooldown_DemoEmpty" or "Forever_Cooldown_Empty"]
    pane.empty:SetText(empty)
    pane.empty:SetShown(rowCount == 0)
    pane.content:SetHeight(rowCount == 0 and math.max(50, pane.empty:GetStringHeight() + 16) or y)
    if frame.summary then
        local summary = rowCount > 0 and string.format(L["Forever_ProfessionTrackerSummary"], rowCount, headerCount) or empty
        if rowCount > 0 and hiddenLabel then summary = summary .. "  |  " .. hiddenLabel end
        frame.summary:SetText(summary)
        local size = self:GetWindowLayoutValue("foreverProfessionTrackerSize")
        if not size and not (frame.dragger and frame.dragger.resizing) then
            local height = frame.titleBar:GetHeight() + (compact and 20 or 44) + pane.content:GetHeight()
            if demo then height = height + 33 end
            frame:SetHeight(math.min(800, math.max(150, height)))
        end
    end
    pane.update()
end

function MR:ToggleForeverProfessionDemo(source)
    local frame = source or self.altBoardFrame
    if not source and (not frame or not frame:IsShown()) then
        self:ToggleWarbandBoard()
        frame = self.altBoardFrame
    end
    local pane = frame.professionPane
    if not pane then return end

    if self._foreverProfessionDemo then
        self._foreverProfessionDemo = nil
    else
        local characters = frame._data or self:GetWarbandWeeklyData(nil, false)
        local fallback
        if not characters[1] then
            local key = self:GetCurrentCharacterKey()
            local name, realm = self:ParseCharacterKey(key)
            fallback = { key = key, name = name, realm = realm }
        end
        local first = (characters[1] or fallback).key
        local second = characters[2] and characters[2].key or first
        local third = characters[3] and characters[3].key or second
        self._foreverProfessionDemo = {
            character = fallback,
            records = self:CreateForeverProfessionDemoRecords(first, second, third, GetServerTime()),
            stock = {
                [3575] = { { key = first, bags = 3, bank = 0 } },
                [9149] = { { key = first, bags = 1, bank = 0 } },
                [12359] = { { key = first, bags = 4, bank = 2 } },
                [12363] = { { key = second, bags = 2, bank = 3 } },
                [14256] = { { key = second, bags = 2, bank = 0 } },
                [15846] = { { key = third, bags = 1, bank = 0 } },
            },
        }
        frame.characterSearchText = ""
    end
    for _, host in pairs({ self.altBoardFrame, self.foreverProfessionTrackerFrame, self.mainProfessionPane }) do
        local view = host.professionPane
        if view then
            view.selectedOnly = false
            view.scroll:SetVerticalScroll(0)
        end
        if host.options then host.options:Hide() end
    end
    if not source then
        self.db.profile.altBoardView = "forever_professions"
        self:RefreshWarbandBoardSelection()
    end
    self:InvalidateForeverProfessionPane()
    self:RefreshMainAltTrackerTabLabel()
end

function MR:InvalidateForeverProfessionPane(refreshRoster)
    for _, frame in pairs({ self.altBoardFrame, self.foreverProfessionTrackerFrame, self.mainProfessionPane }) do
        local pane = frame.professionPane
        if pane and pane:IsVisible() then
            if refreshRoster then pane.characters = nil end
            self:RefreshForeverProfessionPane(frame)
        end
    end
end

local function ApplyProfessionTrackerLayout(frame)
    local minimized = MR:GetWindowLayoutValue("foreverProfessionTrackerMinimized") == true
    local compact = IsTrackerCompact()
    local headerHeight = math.max(24, Warband.GetFontSize() + 11)
    Warband.WBApplyTrackerTheme(frame, GetTrackerAlpha())
    MR:SetPanelHeaderHeight(frame.titleBar, headerHeight)
    frame.minBtn._iconObj:SetText(minimized and "+" or "-")
    frame.summary:SetShown(not minimized and not compact)
    frame.dragger:SetResizeAvailable(not minimized)
    if minimized then
        frame.body:Hide()
        frame:SetHeight(headerHeight)
        if frame.options then frame.options:Hide() end
    else
        local size = MR:GetWindowLayoutValue("foreverProfessionTrackerSize")
        frame:SetSize(size and size.width or 440, size and size.height or 520)
        SetTwoAnchors(frame.body, "TOPLEFT", frame.titleBar, "BOTTOMLEFT", 12, compact and -6 or -24,
            "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 8)
        frame.body:Show()
        if frame:IsVisible() then MR:RefreshForeverProfessionPane(frame) end
    end
end

local function PopulateProfessionTrackerOptions(self, frame)
    local options = frame.options
    local body = options.body
    if not body then
        body = CreateFrame("Frame", nil, options)
        body:SetPoint("TOPLEFT")
        body:SetPoint("TOPRIGHT")
        options.body = body
    end
    local pool = ns.StartWidgetPool(body)
    local pad, fontSize = 8, Warband.GetFontSize()
    local y = ns.OptionsSectionLabel(body, -28, L["Config_Display"], pad, fontSize)
    y = ns.OptionsSlider(body, y, L["BACKGROUND"], 0, 1, 0.05, GetTrackerAlpha, function(value)
        self:SetWindowLayoutValue("foreverProfessionTrackerAlpha", value)
        ApplyProfessionTrackerLayout(frame)
    end, 0.40, 0.75, 0.82, pad, false, fontSize)
    y = ns.OptionsCheckbox(body, ns.OptionsGap(body, y, 2), L["AltBoard_ConcentrationCompactMode"], IsTrackerCompact, function(value)
        self:SetWindowLayoutValue("foreverProfessionTrackerCompact", value and true or false)
        ApplyProfessionTrackerLayout(frame)
    end, 0.38, 0.90, 0.72, pad, nil, fontSize)
    y = ns.OptionsDivider(body, ns.OptionsGap(body, y, 4), pad)
    y = ns.OptionsSectionLabel(body, y, L["AltBoard_ConcentrationCharacterVisibility"], pad, fontSize)

    local demo = self._foreverProfessionDemo
    local characters = demo and demo.character and { demo.character } or self:GetWarbandWeeklyData(false, false)
    local groups = self:GetForeverProfessionRows(characters, nil, demo and demo.records, true)
    for _, character in ipairs(characters) do
        local key = character.key
        if groups[key] then
            local label = character.name
            if character.realm and character.realm ~= "" then
                label = string.format(L["AltBoard_ConcentrationShowCharacter"], character.name, character.realm)
            end
            y = ns.OptionsCheckbox(body, y, label, function() return not IsTrackerCharacterHidden(key) end, function(value)
                local previous = self:GetWindowLayoutValue("foreverProfessionTrackerHiddenCharacters")
                local hidden = {}
                if type(previous) == "table" then
                    for charKey, isHidden in pairs(previous) do hidden[charKey] = isHidden end
                end
                hidden[key] = not value or nil
                self:SetWindowLayoutValue("foreverProfessionTrackerHiddenCharacters", hidden)
                self:InvalidateForeverProfessionPane()
            end, 0.78, 0.86, 0.95, pad, nil, fontSize)
        end
    end
    if not next(groups) then
        local empty = ns.AcquireFontString(body, "empty", "OVERLAY")
        empty:SetFont(ns.FONT_ROWS, math.max(8, fontSize - 1), Warband.GetFontFlags())
        empty:SetPoint("TOPLEFT", body, "TOPLEFT", pad, y)
        empty:SetPoint("TOPRIGHT", body, "TOPRIGHT", -pad, y)
        empty:SetJustifyH("LEFT")
        empty:SetWordWrap(true)
        empty:SetText(L["Forever_Cooldown_Empty"])
        ns.RegisterThemedFontString(empty, 0.68, 0.74, 0.84)
        y = y - math.max(28, empty:GetStringHeight() + 8)
    end
    ns.FinishWidgetPool(pool)
    body:SetHeight(-y)
    options:SetHeight(math.max(150, -y + 10))
end

local function ToggleProfessionTrackerOptions(self, frame)
    if frame.options and frame.options:IsShown() then
        frame.options:Hide()
        return
    end
    frame.options = frame.options or Warband.WBCreateTrackerOptionsFrame()
    PopulateProfessionTrackerOptions(self, frame)
    Warband.WBShowTrackerOptionsFrame(frame.options, frame)
end

local function BuildProfessionTracker(self)
    local frame = ns.StyledFrame(UIParent, nil, "DIALOG", 35)
    frame:Hide()
    self:RegisterPriorityFrame(frame)
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(320, 260, 700, 800) end
    local function IsLocked() return self.db.profile.locked end
    local function SavePosition()
        ns.SaveManagedFramePos(frame, "foreverProfessionTrackerPosition", "top")
    end
    Warband.WBCreateTrackerHeader(frame, {
        title = L["Forever_ProfessionTrackerTitle"],
        positionKey = "foreverProfessionTrackerPosition",
        onClose = function() self:HideForeverProfessionTracker() end,
        onMinimize = function()
            self:SetWindowLayoutValue("foreverProfessionTrackerMinimized",
                self:GetWindowLayoutValue("foreverProfessionTrackerMinimized") ~= true)
            ApplyProfessionTrackerLayout(frame)
        end,
        onOptions = function() ToggleProfessionTrackerOptions(self, frame) end,
        onRefresh = function()
            if self.RequestForeverProfessionRefresh then self:RequestForeverProfessionRefresh() end
            self:InvalidateForeverProfessionPane(true)
        end,
    })
    frame.summary = Warband.WBCreateTrackerSummary(frame)

    local body = CreateFrame("Frame", nil, frame)
    frame.body = body
    self:CreateForeverProfessionPane(frame, body, "popout")

    local grip = ns.CreateManagedResizeGrip(frame, false, IsLocked)
    frame.dragger = grip
    local function FinishResize()
        if not grip.resizing then return end
        grip.resizing = nil
        frame:StopMovingOrSizing()
        SavePosition()
        self:SetWindowLayoutValue("foreverProfessionTrackerSize", {
            width = math.floor(frame:GetWidth()),
            height = math.floor(frame:GetHeight()),
        })
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and not IsLocked() then
            grip.resizing = true
            frame:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", FinishResize)
    grip:SetScript("OnHide", FinishResize)
    frame:HookScript("OnHide", function() if frame.options then frame.options:Hide() end end)
    return frame
end

function MR:HideForeverProfessionTracker(persistState)
    local frame = self.foreverProfessionTrackerFrame
    if frame then frame:Hide() end
    if persistState ~= false then self:SetManagedWindowOpen("foreverProfessionTrackerOpen", false) end
end

function MR:EnsureForeverProfessionTrackerShown()
    self:SetManagedWindowOpen("foreverProfessionTrackerOpen", true)
    if self._instanceFramesHidden then return end
    local frame = self.foreverProfessionTrackerFrame
    if not frame then
        frame = BuildProfessionTracker(self)
        self.foreverProfessionTrackerFrame = frame
    elseif frame:IsShown() then
        return
    end
    frame:SetScale(self.db.profile.scale or 1)
    ns.RestoreManagedFramePos(frame, "foreverProfessionTrackerPosition", 260, 10)
    ApplyProfessionTrackerLayout(frame)
    frame:Show()
end

function MR:ToggleForeverProfessionTracker()
    local frame = self.foreverProfessionTrackerFrame
    if frame and frame:IsShown() then
        self:HideForeverProfessionTracker()
    else
        self:ClearManagedWindowsBundleHidden()
        self:EnsureForeverProfessionTrackerShown()
    end
end

if Inventory.RegisterCallback then
    local tooltipOwner = {}
    local function RefreshMaterialTooltip()
        if not GameTooltip or not GameTooltip:IsShown() then return end
        local row = GameTooltip:GetOwner()
        if row and row.GetScript and row:GetScript("OnEnter") == ShowProfessionTooltip then
            ShowProfessionTooltip(row)
        end
    end
    Inventory.RegisterCallback(tooltipOwner, "DataReady", RefreshMaterialTooltip)
    Inventory.RegisterCallback(tooltipOwner, "ItemsUpdated", RefreshMaterialTooltip)
end
