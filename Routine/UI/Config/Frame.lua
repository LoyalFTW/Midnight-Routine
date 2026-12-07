local _, ns = ...
if ns.Inactive then return end
local MR = ns.MR

local cfgFrame
local keybindCaptureFrame
local L = LibStub("AceLocale-3.0"):GetLocale("MidnightRoutine")
local TOGGLE_WINDOWS_BINDING = ns.TOGGLE_WINDOWS_BINDING
local MODIFIER_KEYS = {
    LALT = true,
    RALT = true,
    ALT = true,
    LCTRL = true,
    RCTRL = true,
    CTRL = true,
    LSHIFT = true,
    RSHIFT = true,
    SHIFT = true,
    LMETA = true,
    RMETA = true,
    META = true,
}
local MOUSE_BUTTON_KEYS = {
    LeftButton = "BUTTON1",
    RightButton = "BUTTON2",
    MiddleButton = "BUTTON3",
}

local PANEL_MIN_WIDTH  = 200
local PANEL_MAX_WIDTH  = 500
local PANEL_MIN_HEIGHT = 100
local PANEL_MAX_HEIGHT = 800
local FONT_SIZE_MIN = 7
local FONT_SIZE_MAX = 20
local CONFIG_WIDTH = 428
local SIDEBAR_WIDTH = 114
local CONTENT_LEFT = SIDEBAR_WIDTH + 12
local CONTENT_RIGHT = 15
local CONTENT_TOP = 103

local FONT_ROWS = ns.FONT_ROWS
local FONT_HEADERS = ns.FONT_HEADERS
local MakeBackdrop = ns.MakeBackdrop
local TitleBar = ns.TitleBar
local CloseButton = ns.CloseButton
local RestoreFramePos           = ns.RestoreManagedFramePos or ns.RestoreFramePos

local GetFontSize = ns.UIInternal.GetFontSize
local GetFontFlags = ns.UIInternal.GetFontFlags
local GetLocaleFont = ns.UIInternal.GetLocaleFont

local CONFIG_PAGES = {
    { key = "windows", label = "Config_TabWindows" },
    { key = "layout", label = "Config_TabLayout" },
    { key = "appearance", label = "Config_TabAppearance" },
    { key = "modules", label = "Config_TabModules" },
    { key = "tracking", label = "Config_TabTracking" },
    { key = "tooltips", label = "Config_TabTooltips" },
    { key = "controls", label = "Config_TabControls" },
    { key = "support", label = "Config_TabSupport" },
    { key = "reset", label = "Config_TabReset" },
}

local function RefreshFonts()
    if ns.EnsureFonts then
        FONT_HEADERS, FONT_ROWS = ns.EnsureFonts()
    end
    local loc = GetLocaleFont()
    if not FONT_ROWS    or FONT_ROWS    == "" then FONT_ROWS    = loc end
    if not FONT_HEADERS or FONT_HEADERS == "" then FONT_HEADERS = loc end
end

local function SetWindowLayoutValue(key, value)
    if MR and MR.SetWindowLayoutValue then
        MR:SetWindowLayoutValue(key, value)
    end
end

local function RefreshVisualSettings()
    if MR and MR.RefreshMainPanelSectionsOnly and MR:RefreshMainPanelSectionsOnly() then
        if MR.RefreshVisibleDetachedFrames then
            MR:RefreshVisibleDetachedFrames()
        end
    elseif MR and MR.RefreshUI then
        MR:RefreshUI()
    end
end

function MR:GetConfigFrame()
    return cfgFrame
end

function MR:PositionConfigFrame(frame)
    frame = frame or cfgFrame
    local mainFrame = self.frame
    if not frame or not mainFrame or not UIParent then return end

    local mainLeft = mainFrame:GetLeft()
    local mainRight = mainFrame:GetRight()
    local screenLeft = UIParent:GetLeft()
    local screenRight = UIParent:GetRight()
    if not mainLeft or not mainRight or not screenLeft or not screenRight then return end

    local uiScale = UIParent:GetEffectiveScale()
    local mainScale = mainFrame:GetEffectiveScale()
    local frameScale = frame:GetEffectiveScale()
    local leftSpace = (mainLeft * mainScale / uiScale) - screenLeft
    local rightSpace = screenRight - (mainRight * mainScale / uiScale)
    local requiredSpace = (frame:GetWidth() * frameScale / uiScale) + 4
    local placeRight = rightSpace >= requiredSpace or rightSpace >= leftSpace

    frame:ClearAllPoints()
    if placeRight then
        frame:SetPoint("TOPLEFT", mainFrame, "TOPRIGHT", 4, 0)
    else
        frame:SetPoint("TOPRIGHT", mainFrame, "TOPLEFT", -4, 0)
    end
end

function MR:ToggleConfig()
    if cfgFrame and cfgFrame:IsShown() then cfgFrame:Hide() return end
    if not cfgFrame then cfgFrame = self:BuildConfigFrame() end
    if self.RefreshStoryCampaignRegistration then
        self:RefreshStoryCampaignRegistration()
    end
    self:PopulateConfigFrame(cfgFrame)
    self:PositionConfigFrame(cfgFrame)
    cfgFrame:Show()
end


function MR:EnsureConfigShown()
    if not cfgFrame then
        cfgFrame = self:BuildConfigFrame()
    end
    self:PopulateConfigFrame(cfgFrame)
    self:PositionConfigFrame(cfgFrame)
    cfgFrame:Show()
end

function MR:HideConfig()
    if cfgFrame then cfgFrame:Hide() end
end

local function GetCapturedBindingText(key)
    if GetBindingText then
        local text = GetBindingText(key, "KEY_")
        if text and text ~= "" then return text end
    end
    return key
end

local function BuildCapturedBinding(key)
    local prefix = ""
    if IsAltKeyDown and IsAltKeyDown() then prefix = prefix .. "ALT-" end
    if IsControlKeyDown and IsControlKeyDown() then prefix = prefix .. "CTRL-" end
    if IsShiftKeyDown and IsShiftKeyDown() then prefix = prefix .. "SHIFT-" end
    if IsMetaKeyDown and IsMetaKeyDown() then prefix = prefix .. "META-" end
    return prefix .. key
end

local function RefreshKeyBindingPage()
    if cfgFrame and cfgFrame:IsShown() then
        MR:PopulateConfigFrame(cfgFrame)
    end
end

local function ClearToggleWindowsBinding()
    local first, second = GetBindingKey(TOGGLE_WINDOWS_BINDING)
    if first then SetBinding(first) end
    if second then SetBinding(second) end
    SaveBindings(GetCurrentBindingSet())
    RefreshKeyBindingPage()
end

local function EnsureKeybindCaptureFrame()
    if keybindCaptureFrame then return keybindCaptureFrame end

    local capture = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    capture:SetAllPoints(UIParent)
    capture:SetFrameStrata("FULLSCREEN_DIALOG")
    capture:SetFrameLevel(500)
    capture:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    capture:SetBackdropColor(0, 0, 0, 0)
    capture:EnableMouse(true)
    capture:EnableMouseWheel(true)
    capture:EnableKeyboard(true)
    capture:SetPropagateKeyboardInput(false)
    capture:Hide()

    local panel = CreateFrame("Frame", nil, capture, "BackdropTemplate")
    panel:SetSize(320, 172)
    panel:SetPoint("CENTER")
    panel:SetBackdrop(MakeBackdrop())
    panel:SetBackdropColor(0.03, 0.07, 0.13, 1)
    ns.RegisterThemedBackdropBorder(panel, 0.16, 0.78, 0.75, 1)
    panel:EnableMouse(false)

    local title = panel:CreateFontString(nil, "OVERLAY")
    title:SetFont(FONT_HEADERS, 14, GetFontFlags())
    title:SetPoint("TOP", panel, "TOP", 0, -22)
    title:SetText(L["Config_SetKeyBinding"] or "Set Show / Hide Key")
    ns.RegisterThemedFontString(title, 0.16, 0.91, 0.78)

    local prompt = panel:CreateFontString(nil, "OVERLAY")
    prompt:SetFont(FONT_ROWS, 11, GetFontFlags())
    prompt:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -56)
    prompt:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -24, -56)
    prompt:SetJustifyH("CENTER")
    prompt:SetWordWrap(true)
    prompt:SetText(L["Config_KeyBindingPrompt"] or "Press any key, mouse button, or scroll the mouse wheel. Modifiers may be held.")
    prompt:SetTextColor(0.92, 0.95, 1)

    local status = panel:CreateFontString(nil, "OVERLAY")
    status:SetFont(FONT_ROWS, 10, GetFontFlags())
    status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 24, 22)
    status:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 22)
    status:SetJustifyH("CENTER")
    status:SetWordWrap(true)
    status:SetText(L["Config_KeyBindingCancel"] or "Escape cancels. Backspace clears the binding.")
    status:SetTextColor(0.62, 0.68, 0.76)

    capture.status = status
    capture.pendingKey = nil

    local function FinishCapture()
        capture.pendingKey = nil
        capture:Hide()
        RefreshKeyBindingPage()
    end

    local function SaveCapturedBinding(key)
        if InCombatLockdown and InCombatLockdown() then
            print((L["Binding_Header"] or "Routine") .. ": " .. (L["Config_KeyBindingsCombat"] or "Key bindings cannot be changed during combat."))
            FinishCapture()
            return
        end

        local action = GetBindingAction(key)
        if action and action ~= "" and action ~= TOGGLE_WINDOWS_BINDING then
            if capture.pendingKey ~= key then
                capture.pendingKey = key
                local actionName = GetBindingName and GetBindingName(action) or action
                capture.status:SetText((L["Config_KeyBindingConflict"] or "%s is already assigned to %s. Press it again to replace that binding."):format(GetCapturedBindingText(key), actionName))
                capture.status:SetTextColor(1, 0.62, 0.20)
                return
            end
        end

        local first, second = GetBindingKey(TOGGLE_WINDOWS_BINDING)
        if first and first ~= key then SetBinding(first) end
        if second and second ~= key then SetBinding(second) end
        if not SetBinding(key, TOGGLE_WINDOWS_BINDING) then
            capture.pendingKey = nil
            capture.status:SetText(L["Config_KeyBindingFailed"] or "That binding could not be saved. Try another key.")
            capture.status:SetTextColor(1, 0.32, 0.28)
            return
        end
        SaveBindings(GetCurrentBindingSet())
        FinishCapture()
    end

    local function CaptureKey(key)
        if key == "ESCAPE" then
            FinishCapture()
            return
        end
        if key == "BACKSPACE" then
            ClearToggleWindowsBinding()
            FinishCapture()
            return
        end
        if MODIFIER_KEYS[key] or key == "UNKNOWN" then return end
        SaveCapturedBinding(BuildCapturedBinding(key))
    end

    capture:SetScript("OnKeyDown", function(_, key)
        CaptureKey(key)
    end)
    capture:SetScript("OnMouseDown", function(_, button)
        local number = button and button:match("^Button(%d+)$")
        CaptureKey(MOUSE_BUTTON_KEYS[button] or (number and ("BUTTON" .. number)) or string.upper(button or "UNKNOWN"))
    end)
    capture:SetScript("OnMouseWheel", function(_, delta)
        CaptureKey(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end)
    capture:SetScript("OnShow", function()
        capture.pendingKey = nil
        capture.status:SetText(L["Config_KeyBindingCancel"] or "Escape cancels. Backspace clears the binding.")
        capture.status:SetTextColor(0.62, 0.68, 0.76)
        capture:EnableKeyboard(true)
        capture:EnableMouseWheel(true)
        capture:SetPropagateKeyboardInput(false)
    end)
    capture:SetScript("OnHide", function()
        capture:EnableKeyboard(false)
        capture:EnableMouseWheel(false)
    end)

    keybindCaptureFrame = capture
    return capture
end

function MR:ShowToggleWindowsKeybindDialog()
    if InCombatLockdown and InCombatLockdown() then
        print((L["Binding_Header"] or "Routine") .. ": " .. (L["Config_KeyBindingsCombat"] or "Key bindings cannot be changed during combat."))
        return
    end
    EnsureKeybindCaptureFrame():Show()
end

local function BuildConfigNavigation(frame)
    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -32)
    sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, 2)
    sidebar:SetWidth(SIDEBAR_WIDTH - 2)

    local fill = sidebar:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(sidebar)
    fill:SetColorTexture(0, 0, 0, 0.20)

    local edge = sidebar:CreateTexture(nil, "ARTWORK")
    edge:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, 0)
    edge:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)
    edge:SetWidth(1)
    ns.RegisterThemedTexture(edge, 0.18, 0.78, 0.72, 0.20)

    local buttons = {}
    local offset = 9
    frame._foreverControllerTabs = MR.isForever and {} or nil
    for i, page in ipairs(CONFIG_PAGES) do
        if page.key == "support" then
            local divider = sidebar:CreateTexture(nil, "ARTWORK")
            divider:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 7, -offset - 7)
            divider:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -7, -offset - 7)
            divider:SetHeight(1)
            ns.RegisterThemedTexture(divider, 0.46, 0.72, 0.74, 0.66)
            offset = offset + 16
        end
        local button = CreateFrame("Button", nil, sidebar)
        button:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6, -offset)
        button:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -6, -offset)
        button:SetHeight(24)
        offset = offset + 26

        local rowTexture = "Interface\\Buttons\\UI-Listbox-Highlight2"
        local selected = button:CreateTexture(nil, "ARTWORK")
        selected:SetAllPoints(button)
        selected:SetTexture(rowTexture)
        ns.RegisterThemedVertexTexture(selected, 0.46, 0.82, 0.82, 0.30)

        button:SetHighlightTexture(rowTexture, "ADD")
        ns.RegisterThemedVertexTexture(button:GetHighlightTexture(), 0.46, 0.82, 0.82, 0.18)

        local label = button:CreateFontString(nil, "OVERLAY")
        label:SetPoint("LEFT", button, "LEFT", 8, 0)
        label:SetPoint("RIGHT", button, "RIGHT", -3, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)

        local function Refresh()
            local active = (MR._cfgPage or "windows") == page.key
            selected:SetShown(active)
            label:SetFont(ns.FONT_ROWS or GetLocaleFont(), math.min(12, math.max(10, GetFontSize())), GetFontFlags())
            if active then
                label:SetTextColor(ns.ResolveThemeColor(0.46, 0.92, 0.84))
            else
                label:SetTextColor(0.88, 0.90, 0.92)
            end
        end
        ns.RegisterThemedState(button, Refresh)
        label:SetText(L[page.label])
        button:SetScript("OnClick", function()
            frame.ClearConfigSearch()
            MR._cfgPage = page.key
            MR:PopulateConfigFrame(frame)
        end)
        buttons[page.key] = { label = page.label, refresh = Refresh }
        if frame._foreverControllerTabs then
            frame._foreverControllerTabs[i] = { key = page.key, frame = button }
        end
    end

    frame.RefreshConfigNavigation = function()
        local page = MR._cfgPage or "windows"
        if not buttons[page] then
            page = "windows"
            MR._cfgPage = page
        end
        frame.pageHeading:SetFont(ns.FONT_HEADERS or GetLocaleFont(), 20, GetFontFlags())
        frame.pageHeading:SetText(L[buttons[page].label])
        for _, button in pairs(buttons) do button.refresh() end
        return page
    end
end

function MR:BuildConfigFrame()
    local f = ns.StyledFrame(UIParent)
    f:SetWidth(CONFIG_WIDTH)
    self:RegisterPriorityFrame(f)
    f:Hide()
    if MR.frame then
        f:SetPoint("TOPLEFT", MR.frame, "TOPRIGHT", 4, 0)
    else
        f:SetPoint("CENTER")
    end

    local tbar = TitleBar(f, 32, { right = 0 })
    tbar:SetScript("OnDragStart", function() f:StartMoving() end)
    tbar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

    local ttitle = tbar:CreateFontString(nil, "OVERLAY")
    ttitle:SetFont(ns.FONT_HEADERS or GetLocaleFont(), 15, GetFontFlags())
    ttitle:SetText(L["Config_RoutineOptions"])
    ttitle:SetPoint("LEFT", tbar, "LEFT", 11, 0)
    ttitle:SetPoint("RIGHT", tbar, "RIGHT", -34, 0)
    ttitle:SetJustifyH("LEFT")
    ttitle:SetWordWrap(false)
    ns.RegisterThemedFontString(ttitle, 0.1647, 0.9059, 0.7765)
    f.titleText = ttitle
    f.titleBar = tbar

    local titleEdge = tbar:CreateTexture(nil, "ARTWORK")
    titleEdge:SetPoint("BOTTOMLEFT", tbar, "BOTTOMLEFT", 2, 0)
    titleEdge:SetPoint("BOTTOMRIGHT", tbar, "BOTTOMRIGHT", -2, 0)
    titleEdge:SetHeight(1)
    ns.RegisterThemedTexture(titleEdge, 0.18, 0.78, 0.72, 0.24)
    ns.RegisterThemedState(titleEdge, function(texture)
        texture:SetShown(not ns.GetInterfaceTheme())
    end)

    CloseButton(tbar, function() f:Hide() end, { margin = 7 })

    local pageHeading = f:CreateFontString(nil, "OVERLAY")
    pageHeading:SetPoint("TOPLEFT", f, "TOPLEFT", CONTENT_LEFT + 8, -73)
    pageHeading:SetPoint("TOPRIGHT", f, "TOPRIGHT", -CONTENT_RIGHT - 8, -73)
    pageHeading:SetJustifyH("LEFT")
    pageHeading:SetWordWrap(false)
    ns.RegisterThemedFontString(pageHeading, 0.46, 0.92, 0.84)
    f.pageHeading = pageHeading

    local pageRule = f:CreateTexture(nil, "ARTWORK")
    pageRule:SetPoint("TOPLEFT", pageHeading, "BOTTOMLEFT", 0, -4)
    pageRule:SetPoint("TOPRIGHT", pageHeading, "BOTTOMRIGHT", 0, -4)
    pageRule:SetHeight(1)
    ns.RegisterThemedTexture(pageRule, 0.18, 0.78, 0.72, 0.24)
    f.pageRule = pageRule

    BuildConfigNavigation(f)

    f.scroll, f.scrollContent, f.UpdateScrollBar = ns.CreateScrollArea(f,
        { "TOPLEFT", f, "TOPLEFT", CONTENT_LEFT, -CONTENT_TOP },
        { "BOTTOMRIGHT", f, "BOTTOMRIGHT", -CONTENT_RIGHT, 9 },
        { contentWidth = CONFIG_WIDTH - CONTENT_LEFT - CONTENT_RIGHT, trackWidth = 5, hideTrack = true })

    f.scrollContent:SetPoint("TOPLEFT", f.scroll, "TOPLEFT", 0, 0)

    ns.ConfigInternal.BuildSearch(f)
    return f
end


ns.ConfigInternal = {
    L = L,
    CONTENT_LEFT = CONTENT_LEFT,
    CONTENT_RIGHT = CONTENT_RIGHT,
    PANEL_MIN_WIDTH = PANEL_MIN_WIDTH,
    PANEL_MAX_WIDTH = PANEL_MAX_WIDTH,
    PANEL_MIN_HEIGHT = PANEL_MIN_HEIGHT,
    PANEL_MAX_HEIGHT = PANEL_MAX_HEIGHT,
    FONT_SIZE_MIN = FONT_SIZE_MIN,
    FONT_SIZE_MAX = FONT_SIZE_MAX,
    GetFontSize = GetFontSize,
    GetFontFlags = GetFontFlags,
    RefreshFonts = RefreshFonts,
    SetWindowLayoutValue = SetWindowLayoutValue,
    RefreshVisualSettings = RefreshVisualSettings,
    RestoreFramePos = RestoreFramePos,
}

function MR:RequestConfigRepopulate(frame, delay)
    if type(frame) ~= "table" or type(frame.IsShown) ~= "function" then
        frame = cfgFrame
    end
    if not frame or not frame:IsShown() then
        return
    end

    if not self.ScheduleTimer then
        self:PopulateConfigFrame(frame)
        return
    end

    delay = tonumber(delay) or 0.04
    self._configRepopulatePendingFrame = frame
    if self._configRepopulateTimer and self.CancelTimer then
        self:CancelTimer(self._configRepopulateTimer)
        self._configRepopulateTimer = nil
    end

    self._configRepopulateTimer = self:ScheduleTimer(function()
        local target = self._configRepopulatePendingFrame
        self._configRepopulateTimer = nil
        self._configRepopulatePendingFrame = nil
        if target and type(target.IsShown) == "function" and target:IsShown() then
            self:PopulateConfigFrame(target)
        end
    end, delay)
end

function MR:RepopulateConfigFrame()
    if cfgFrame and cfgFrame:IsShown() then
        self:PopulateConfigFrame(cfgFrame)
    end
end
