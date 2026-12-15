local _, ns = ...
if ns.Inactive then return end
local MR = ns.MR
local Warband = assert(ns.WarbandBoardInternal, "UI/Warband/Shared.lua must load first")
local WBState = Warband.state
local L = Warband.L
local StyledFrame = ns.StyledFrame
local OptionsGap = ns.OptionsGap
local OptionsDivider = ns.OptionsDivider
local OptionsSectionLabel = ns.OptionsSectionLabel
local OptionsCheckbox = ns.OptionsCheckbox
local OptionsSlider = ns.OptionsSlider
local GetFontSize = Warband.GetFontSize
local GetFontFlags = Warband.GetFontFlags
local RefreshFonts = Warband.RefreshFonts
local GetWindowLayoutValue = Warband.GetWindowLayoutValue
local SetWindowLayoutValue = Warband.SetWindowLayoutValue
local WBGetConcentrationTrackerAlpha = Warband.WBGetConcentrationTrackerAlpha
local WBSetConcentrationTrackerAlpha = Warband.WBSetConcentrationTrackerAlpha
local WBIsConcentrationTrackerCompact = Warband.WBIsConcentrationTrackerCompact
local WBSetConcentrationTrackerCompact = Warband.WBSetConcentrationTrackerCompact
local WBIsConcentrationTrackerCharacterHidden = Warband.WBIsConcentrationTrackerCharacterHidden
local WBSetConcentrationTrackerCharacterHidden = Warband.WBSetConcentrationTrackerCharacterHidden
local WBCreateScrollArea = Warband.WBCreateScrollArea
local WBPopulateConcentrationTracker = Warband.WBPopulateConcentrationTracker
local ResetCachedWidget = ns.ResetCachedWidget

local function GetConcentrationSnapshots(data)
    local summaries
    for index, snapshot in ipairs(data) do
        if snapshot.modules then
            if not summaries then
                summaries = {}
                for position, entry in ipairs(data) do summaries[position] = entry end
            end
            local summary = {}
            for key, value in pairs(snapshot) do
                if key ~= "modules" then summary[key] = value end
            end
            summary._detailsLoaded = false
            summaries[index] = summary
        end
    end
    return summaries or data
end

function MR:RefreshConcentrationTracker(data)
    local popout = self.concentrationTrackerFrame
    local main = self.mainConcentrationPane
    local showPopout = popout and popout:IsShown()
    local showMain = main and main:IsVisible()
    if not showPopout and not showMain then return end
    data = data or self:GetWarbandWeeklyData(nil, false)
    if showPopout then WBPopulateConcentrationTracker(popout, data) end
    if showMain then
        main.data = self.db.profile.altBoardShowHidden and self:GetWarbandWeeklyData(false, false)
            or GetConcentrationSnapshots(data)
        main:RenderConcentration()
    end
end

function MR:CreateMainConcentrationPane(frame)
    frame.embeddedConcentration = true
    local scroll, content, update = WBCreateScrollArea(frame,
        { "TOPLEFT", frame, "TOPLEFT", 4, -2 },
        { "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2 })
    frame.scroll, frame.content, frame.scrollUpdate = scroll, content, update
    local empty = content:CreateFontString(nil, "OVERLAY")
    empty:SetFont(ns.FONT_ROWS, GetFontSize(), GetFontFlags())
    empty:SetJustifyH("LEFT")
    empty:SetWordWrap(true)
    ns.RegisterThemedFontString(empty, 0.68, 0.74, 0.84)
    frame.emptyLabel = empty
    function frame:RenderConcentration()
        if not self.data then return end
        local selected = MR:UpdateMainAltTrackerCharacterScope(self.data)
        WBPopulateConcentrationTracker(self, selected and { selected } or self.data)
    end
    local function Refresh()
        frame.data = self:GetWarbandWeeklyData(false, false)
        frame:RenderConcentration()
    end
    function frame:RefreshCharacterScope()
        scroll:SetVerticalScroll(0)
        self:RenderConcentration()
    end
    scroll:HookScript("OnSizeChanged", function() frame:RenderConcentration() end)
    frame:SetScript("OnShow", function()
        Refresh()
        frame.ticker = C_Timer.NewTicker(30, Refresh)
    end)
    frame:SetScript("OnHide", function()
        if frame.ticker then frame.ticker:Cancel() end
        frame.ticker, frame.data = nil, nil
    end)
    self.mainConcentrationPane = frame
end
local WBHideConcentrationTrackerOptions

local function WBApplyConcentrationTrackerLayout(frame)
    if not frame then
        return
    end

    local minimized = GetWindowLayoutValue("concentrationTrackerMinimized") == true
    local headerHeight = math.max(24, GetFontSize() + 11)
    Warband.WBApplyTrackerTheme(frame, WBGetConcentrationTrackerAlpha())
    if frame.titleBar then
        MR:SetPanelHeaderHeight(frame.titleBar, headerHeight)
    end
    if frame.body then frame.body:SetShown(not minimized) end
    if frame.summary then frame.summary:SetShown(not minimized and not WBIsConcentrationTrackerCompact()) end
    if frame.scroll then frame.scroll:SetShown(not minimized) end
    if frame.scrollTrack then frame.scrollTrack:SetShown(not minimized) end
    if frame.dragger then frame.dragger:SetShown(not minimized) end
    if minimized then
        WBHideConcentrationTrackerOptions(frame)
    end
    if frame.minBtn and frame.minBtn._iconObj then
        frame.minBtn._iconObj:SetText(minimized and "+" or "-")
    end

    if minimized then
        frame:SetHeight(headerHeight)
    else
        local size = GetWindowLayoutValue("concentrationTrackerSize")
        frame:SetSize((size and size.width) or 440, (size and size.height) or 520)
    end

    if frame.content then
        local fw = frame:GetWidth()
        if not fw or fw <= 0 then fw = 440 end
        frame.content:SetWidth(math.max(fw - 40, 300))
    end
    if frame.scrollUpdate then
        frame.scrollUpdate()
    end
end

WBHideConcentrationTrackerOptions = function(frame)
    if WBState.concentrationTrackerConfigFrame then
        WBState.concentrationTrackerConfigFrame:Hide()
    end
end

function MR:ToggleConcentrationTracker()
    if self.concentrationTrackerFrame and self.concentrationTrackerFrame:IsShown() then
        self:HideConcentrationTracker()
        return
    end

    if self.ClearManagedWindowsBundleHidden then
        self:ClearManagedWindowsBundleHidden()
    end
    if self._instanceFramesHidden then
        if self.SetManagedWindowOpen then
            self:SetManagedWindowOpen("concentrationTrackerOpen", true)
        end
        return
    end

    if not self.concentrationTrackerFrame then
        local frame = StyledFrame(UIParent, nil, "DIALOG", 35)
        self:RegisterPriorityFrame(frame)
        local savedSize = GetWindowLayoutValue("concentrationTrackerSize")
        frame:SetSize((savedSize and savedSize.width) or 440, (savedSize and savedSize.height) or 520)
        frame:SetScale(self.db.profile.scale or 1)
        ns.RestoreManagedFramePos(frame, "concentrationTrackerPosition", 260, 10)
        local titleBar = Warband.WBCreateTrackerHeader(frame, {
            title = L["AltBoard_ConcentrationTrackerTitle"] or "Alt Concentration",
            positionKey = "concentrationTrackerPosition",
            onClose = function() MR:HideConcentrationTracker() end,
            onMinimize = function()
                SetWindowLayoutValue("concentrationTrackerMinimized", GetWindowLayoutValue("concentrationTrackerMinimized") ~= true)
                WBApplyConcentrationTrackerLayout(frame)
            end,
            onOptions = function() MR:ToggleConcentrationTrackerConfig() end,
            onRefresh = function()
                if MR.RefreshPlayerProfessions then MR:RefreshPlayerProfessions() end
                if MR.RefreshProfessionConcentration then MR:RefreshProfessionConcentration() end
                WBPopulateConcentrationTracker(frame)
            end,
        })
        frame.summary = Warband.WBCreateTrackerSummary(frame)


        local scroll, content, scrollUpdate, scrollTrack = WBCreateScrollArea(
            frame,
            { "TOPLEFT", titleBar, "BOTTOMLEFT", 14, -30 },
            { "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 14 }
        )
        content:SetSize(400, 1)

        local emptyLabel = content:CreateFontString(nil, "OVERLAY")
        emptyLabel:SetFont(ns.FONT_ROWS, math.max(9, GetFontSize()), GetFontFlags())
        emptyLabel:SetJustifyH("LEFT")
        emptyLabel:SetTextColor(0.68, 0.74, 0.84)
        emptyLabel:Hide()

        local dragger = CreateFrame("Frame", nil, frame)
        dragger:SetSize(12, 12)
        dragger:SetFrameLevel(frame:GetFrameLevel() + 10)
        dragger:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        dragger:EnableMouse(true)
        local dTex = dragger:CreateTexture(nil, "OVERLAY")
        dTex:SetAllPoints()
        dTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")

        dragger:SetScript("OnEnter", function()
            if not (MR.db and MR.db.profile and MR.db.profile.locked) then
                dTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
            end
        end)
        dragger:SetScript("OnLeave", function()
            dTex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        end)

        local dragStartW, dragStartH, dragStartX, dragStartY
        local function UpdateTrackerResize()
            if not dragger._dragging then
                dragger:SetScript("OnUpdate", nil)
                return
            end
            local cx, cy = GetCursorPosition()
            local scale = frame:GetEffectiveScale()
            cx = cx / scale
            cy = cy / scale
            local dx = cx - dragStartX
            local dy = dragStartY - cy
            local newFrameWidth = math.max(320, math.min(700, dragStartW + dx))
            frame:SetSize(
                newFrameWidth,
                math.max(260, math.min(800, dragStartH + dy))
            )
            if frame.content then
                frame.content:SetWidth(math.max(newFrameWidth - 40, 300))
            end
            if frame.scrollUpdate then
                frame.scrollUpdate()
            end
        end
        dragger:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" and not (MR.db and MR.db.profile and MR.db.profile.locked) then
                dragStartW = frame:GetWidth()
                dragStartH = frame:GetHeight()
                dragStartX, dragStartY = GetCursorPosition()
                local scale = frame:GetEffectiveScale()
                dragStartX = dragStartX / scale
                dragStartY = dragStartY / scale
                dragger._dragging = true
                dragger:SetScript("OnUpdate", UpdateTrackerResize)
            end
        end)
        dragger:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" and dragger._dragging then
                dragger._dragging = false
                dragger:SetScript("OnUpdate", nil)
                local newW = math.max(320, math.min(700, math.floor(frame:GetWidth())))
                local newH = math.max(260, math.min(800, math.floor(frame:GetHeight())))
                frame:SetSize(newW, newH)
                SetWindowLayoutValue("concentrationTrackerSize", { width = newW, height = newH })
                WBPopulateConcentrationTracker(frame)
            end
        end)
        dragger:SetScript("OnHide", function()
            dragger._dragging = false
            dragger:SetScript("OnUpdate", nil)
        end)

        frame.scroll = scroll
        frame.content = content
        frame.scrollUpdate = scrollUpdate
        frame.scrollTrack = scrollTrack
        frame.emptyLabel = emptyLabel
        frame.dragger = dragger
        frame.widgets = {}
        frame:SetScript("OnHide", function()
            for _, card in ipairs(frame._concentrationTrackerCards or {}) do
                for _, row in ipairs(card._rows or {}) do
                    ResetCachedWidget(row)
                end
            end
        end)

        self.concentrationTrackerFrame = frame
    end

    self.concentrationTrackerFrame:SetScale(self.db.profile.scale or 1)
    self.concentrationTrackerFrame:Show()
    if self.SetManagedWindowOpen then
        self:SetManagedWindowOpen("concentrationTrackerOpen", true)
    end
    WBApplyConcentrationTrackerLayout(self.concentrationTrackerFrame)
    WBPopulateConcentrationTracker(self.concentrationTrackerFrame)
end

function MR:HideConcentrationTracker(persistState)
    if self.concentrationTrackerFrame then
        self.concentrationTrackerFrame:Hide()
    end
    WBHideConcentrationTrackerOptions(self.concentrationTrackerFrame)
    if persistState ~= false and self.db and self.SetManagedWindowOpen then
        self:SetManagedWindowOpen("concentrationTrackerOpen", false)
    end
end

function MR:EnsureConcentrationTrackerShown()
    if self._instanceFramesHidden then
        if self.SetManagedWindowOpen then
            self:SetManagedWindowOpen("concentrationTrackerOpen", true)
        end
        return
    end
    if not (self.concentrationTrackerFrame and self.concentrationTrackerFrame:IsShown()) then
        self:ToggleConcentrationTracker()
        return
    end

    if self.SetManagedWindowOpen then
        self:SetManagedWindowOpen("concentrationTrackerOpen", true)
    end
    WBApplyConcentrationTrackerLayout(self.concentrationTrackerFrame)
    WBPopulateConcentrationTracker(self.concentrationTrackerFrame)
end

function MR:BuildConcentrationTrackerConfigFrame()
    return Warband.WBCreateTrackerOptionsFrame()
end


function MR:PopulateConcentrationTrackerConfigFrame(f)
    if not f then
        return
    end

    if f.body then
        return
    end

    RefreshFonts()
    local keepLeft, keepTop
    if f.IsShown and f:IsShown() and self.CaptureFrameScreenPosition then
        keepLeft, keepTop = self:CaptureFrameScreenPosition(f)
    end

    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    f.body = body

    local yOff = -28
    local pad = 8
    local cfgFs = (ns.GetFontSize and ns.GetFontSize()) or (MR.db and MR.db.profile and MR.db.profile.fontSize) or 9
    body:SetSize(f:GetWidth() or 300, 1)

    local function Gap(h) yOff = OptionsGap(body, yOff, h) end
    local function Divider() yOff = OptionsDivider(body, yOff, pad) end
    local function SectionLabel(text) yOff = OptionsSectionLabel(body, yOff, text, pad, cfgFs) end
    local function Check(label, getValue, setValue, r, g, b)
        yOff = OptionsCheckbox(body, yOff, label, getValue, setValue, r or 0.78, g or 0.78, b or 0.88, pad,
            function() MR:PopulateConcentrationTrackerConfigFrame(f) end, cfgFs)
    end
    local function Slider(label, minValue, maxValue, step, getValue, setValue, r, g, b)
        yOff = OptionsSlider(body, yOff, label, minValue, maxValue, step, getValue, setValue, r, g, b, pad, false, cfgFs)
    end

    SectionLabel(L["Config_Display"] or "Display")
    Slider(L["BACKGROUND"] or "BACKGROUND", 0, 1, 0.05,
        function() return WBGetConcentrationTrackerAlpha() end,
        function(value)
            WBSetConcentrationTrackerAlpha(value)
            if MR.concentrationTrackerFrame then
                WBApplyConcentrationTrackerLayout(MR.concentrationTrackerFrame)
                WBPopulateConcentrationTracker(MR.concentrationTrackerFrame)
            end
        end,
        0.40, 0.75, 0.82)

    Gap(2)
    Check(L["AltBoard_ConcentrationCompactMode"] or "Compact Mode",
        function() return WBIsConcentrationTrackerCompact() end,
        function(value)
            WBSetConcentrationTrackerCompact(value)
            if MR.concentrationTrackerFrame then
                WBPopulateConcentrationTracker(MR.concentrationTrackerFrame)
            end
        end,
        0.38, 0.90, 0.72)

    Gap(4)
    Divider()
    SectionLabel(L["AltBoard_ConcentrationCharacterVisibility"] or "Show / Hide Characters")

    local data = MR:GetWarbandWeeklyData(nil, false)
    local anyCharacters = false
    for _, charEntry in ipairs(data or {}) do
        local concentrationEntries = type(charEntry.concentration) == "table" and charEntry.concentration or nil
        if concentrationEntries and #concentrationEntries > 0 then
            anyCharacters = true
            local realmLabel = charEntry.realm ~= "" and charEntry.realm or (MR.isForever and "" or (L["AltBoard_UnknownRealm"] or "Unknown Realm"))
            local label = realmLabel ~= "" and string.format(
                (L["AltBoard_ConcentrationShowCharacter"] or "Show %s - %s"),
                charEntry.name or "?",
                realmLabel
            ) or (charEntry.name or "?")
            Check(label,
                function() return not WBIsConcentrationTrackerCharacterHidden(charEntry.key) end,
                function(value)
                    WBSetConcentrationTrackerCharacterHidden(charEntry.key, not value)
                    MR:RefreshConcentrationTracker()
                end,
                0.78, 0.86, 0.95)
        end
    end

    if not anyCharacters then
        local empty = body:CreateFontString(nil, "OVERLAY")
        empty:SetFont(ns.FONT_ROWS, math.max(8, cfgFs - 1), GetFontFlags())
        empty:SetPoint("TOPLEFT", body, "TOPLEFT", pad, yOff)
        empty:SetPoint("TOPRIGHT", body, "TOPRIGHT", -pad, yOff)
        empty:SetJustifyH("LEFT")
        empty:SetText(L["AltBoard_ConcentrationNone"] or "No concentration data on tracked characters yet.")
        empty:SetTextColor(0.68, 0.74, 0.84)
        yOff = yOff - 28
    end

    body:SetHeight(math.max(1, -yOff))
    f:SetHeight(math.max(150, -yOff + 10))
    if keepLeft and keepTop and self.RestoreFrameScreenPosition then
        self:RestoreFrameScreenPosition(f, keepLeft, keepTop)
    end
end

function MR:ToggleConcentrationTrackerConfig()
    if WBState.concentrationTrackerConfigFrame and WBState.concentrationTrackerConfigFrame:IsShown() then
        WBState.concentrationTrackerConfigFrame:Hide()
        return
    end

    if not WBState.concentrationTrackerConfigFrame then
        WBState.concentrationTrackerConfigFrame = self:BuildConcentrationTrackerConfigFrame()
    end

    self:PopulateConcentrationTrackerConfigFrame(WBState.concentrationTrackerConfigFrame)
    Warband.WBShowTrackerOptionsFrame(WBState.concentrationTrackerConfigFrame, self.concentrationTrackerFrame)
end
