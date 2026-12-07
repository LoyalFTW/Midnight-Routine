local _, ns = ...
if ns.Inactive then return end
local MR = ns.MR

local Config = assert(ns.ConfigInternal, "UI/Config/Frame.lua must load first")
local L = Config.L
local MakeBackdrop = ns.MakeBackdrop
local OptionsColorSwatch = ns.OptionsColorSwatch
local hex = ns.Hex
local GetFontFlags = Config.GetFontFlags

local function RequestConfigRefresh(frame, repopulate)
    if repopulate and MR.RequestConfigRepopulate then
        MR:RequestConfigRepopulate(frame, 0.04)
    elseif MR.RequestConfigRefresh then
        MR:RequestConfigRefresh()
    else
        MR:RefreshUI()
    end
end

local function ApplyVisibilityState(button, label, active)
    button:SetBackdropColor(0.05, 0.10, 0.18, 1)
    label:SetText(active and "o" or "-")
    if active then
        local r, g, b = ns.ResolveThemeColor(0.25, 0.85, 0.70)
        button:SetBackdropBorderColor(r, g, b, 0.88)
        label:SetTextColor(r, g, b)
    else
        button:SetBackdropBorderColor(0.35, 0.12, 0.12, 1)
        label:SetTextColor(0.55, 0.25, 0.25)
    end
end

local function CreateGrip(parent, height, enabled, onStart, onCommit)
    local grip = ns.AcquireFrame(parent, "controlFrame1", "Button")
    grip:SetSize(18, math.max(height - 4, 16))
    grip:SetPoint("LEFT", parent, "LEFT", 3, 0)
    grip:RegisterForClicks("LeftButtonUp")
    grip:SetEnabled(enabled)
    grip:SetAlpha(enabled and 1 or 0.35)

    local dots = {}
    for row = 0, 2 do
        for column = 0, 1 do
            local dot = ns.AcquireTexture(grip, "controlTexture14", "ARTWORK")
            dot:SetSize(3, 3)
            dot:SetPoint("CENTER", grip, "CENTER", (column * 6) - 3, (row * 6) - 6)
            ns.RegisterThemedTexture(dot, 0.38, 0.62, 0.60, 0.85)
            dots[#dots + 1] = dot
        end
    end

    local function SetDotColor(r, g, b, a)
        for _, dot in ipairs(dots) do
            dot:SetColorTexture(r, g, b, a)
        end
    end

    grip:SetScript("OnEnter", function()
        if enabled then
            local r, g, b = ns.ResolveThemeColor(0.30, 1.00, 0.80)
            SetDotColor(r, g, b, 1)
        end
    end)
    grip:SetScript("OnLeave", function()
        local r, g, b = ns.ResolveThemeColor(0.38, 0.62, 0.60)
        SetDotColor(r, g, b, 0.85)
    end)
    grip:SetScript("OnMouseDown", function(selfGrip, button)
        if button == "LeftButton" and enabled and onStart then
            onStart(selfGrip)
        end
    end)
    grip:SetScript("OnClick", function()
        if enabled and onCommit then
            onCommit()
        end
    end)
    return grip
end

Config.CreateGrip = CreateGrip

function Config.CreateProfessionGroupControl(spec)
    local frame = ns.AcquireFrame(spec.parent, "controlFrame9", "Frame", "BackdropTemplate")
    frame:SetPoint("TOPLEFT", spec.parent, "TOPLEFT", spec.x or 4, spec.y)
    frame:SetSize(spec.width, spec.height)
    frame:SetBackdrop(MakeBackdrop())
    ns.HookBackdropFrame(frame, "section")
    frame:SetBackdropColor(0.020, 0.085, 0.100, 0.98)
    ns.RegisterThemedBackdropBorder(frame, 0.24, 0.76, 0.70, 1)

    local groupToggle = ns.AcquireFrame(frame, "controlFrame10", "CheckButton", "UICheckButtonTemplate")
    ns.ThemeCheckButton(groupToggle)
    groupToggle:SetSize(18, 18)
    groupToggle:SetPoint("LEFT", frame, "LEFT", 1, 0)
    groupToggle:SetChecked(spec.allEnabled == true)
    groupToggle:SetEnabled((spec.moduleCount or 0) > 0)
    groupToggle:SetAlpha((spec.moduleCount or 0) > 0 and 1 or 0.45)
    groupToggle:SetScript("OnClick", function(control)
        if spec.onSetEnabled then
            spec.onSetEnabled(control:GetChecked() and true or false)
        end
    end)

    local badge = ns.AcquireFrame(frame, "controlFrame11", "Frame", "BackdropTemplate")
    badge:SetSize(28, 24)
    badge:SetPoint("LEFT", groupToggle, "RIGHT", 2, 0)
    badge:SetBackdrop(MakeBackdrop())
    badge:SetBackdropColor(0.06, 0.17, 0.18, 0.95)
    ns.RegisterThemedBackdropBorder(badge, 0.28, 0.82, 0.74, 0.95)

    local badgeText = ns.AcquireFontString(badge, "controlText17", "OVERLAY")
    badgeText:SetFont(ns.FONT_HEADERS, spec.headerFontSize, GetFontFlags())
    badgeText:SetPoint("CENTER")
    badgeText:SetText("PK")
    ns.RegisterThemedFontString(badgeText, 0.60, 1.00, 0.90)

    local arrowBtn = ns.AcquireFrame(frame, "controlFrame12", "Button")
    arrowBtn:SetSize(24, 24)
    arrowBtn:SetPoint("RIGHT", frame, "RIGHT", -4, 0)

    local arrowLbl = ns.AcquireFontString(arrowBtn, "controlText18", "OVERLAY")
    arrowLbl:SetFont(ns.FONT_HEADERS, 14, GetFontFlags())
    arrowLbl:SetPoint("CENTER", arrowBtn, "CENTER", 0, 1)
    arrowLbl:SetText(spec.expanded and "v" or ">")
    ns.RegisterThemedFontString(arrowLbl, 0.45, 0.75, 0.70)

    local label = ns.AcquireFontString(frame, "controlText19", "OVERLAY")
    label:SetFont(ns.FONT_HEADERS, spec.headerFontSize, GetFontFlags())
    label:SetPoint("TOPLEFT", badge, "TOPRIGHT", 8, -1)
    label:SetPoint("RIGHT", arrowBtn, "LEFT", -6, 0)
    label:SetJustifyH("LEFT")
    label:SetText(spec.title)
    label:SetTextColor(0.94, 0.96, 0.98)

    local sub = ns.AcquireFontString(frame, "controlText20", "OVERLAY")
    sub:SetFont(ns.FONT_ROWS, spec.subFontSize, GetFontFlags())
    sub:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -1)
    sub:SetPoint("RIGHT", arrowBtn, "LEFT", -6, 0)
    sub:SetJustifyH("LEFT")
    sub:SetText(spec.subtitle)
    sub:SetTextColor(0.58, 0.80, 0.78, 0.95)

    local function ToggleExpanded()
        if spec.onToggleExpanded then
            spec.onToggleExpanded()
        end
    end

    frame:EnableMouse(true)
    frame:SetScript("OnMouseUp", ToggleExpanded)
    arrowBtn:SetScript("OnClick", ToggleExpanded)
    arrowBtn:SetScript("OnEnter", function()
        arrowLbl:SetTextColor(1, 1, 1)
    end)
    arrowBtn:SetScript("OnLeave", function()
        local r, g, b = ns.ResolveThemeColor(0.45, 0.75, 0.70)
        arrowLbl:SetTextColor(r, g, b)
    end)
    return frame
end

local function CreateExpandButton(parent, expanded, onToggle, anchor)
    local isExpanded = expanded == true
    local button = ns.AcquireFrame(parent, "controlFrame2", "Button")
    button:SetSize(18, 18)
    if anchor then
        button:SetPoint("RIGHT", anchor, "LEFT", -3, 0)
    else
        button:SetPoint("RIGHT", parent, "RIGHT", -3, 0)
    end

    local label = ns.AcquireFontString(button, "controlText9", "OVERLAY")
    label:SetFont(ns.FONT_HEADERS, 10, GetFontFlags())
    label:SetPoint("CENTER", button, "CENTER", 0, 1)
    label:SetText(isExpanded and "v" or ">")

    local function ApplyState(hovered)
        if hovered then
            label:SetTextColor(1, 1, 1)
        else
            local r, g, b = ns.ResolveThemeColor(0.46, 0.82, 0.76)
            label:SetTextColor(r, g, b)
        end
    end

    ApplyState(false)
    button:SetScript("OnClick", function(...)
        isExpanded = not isExpanded
        label:SetText(isExpanded and "v" or ">")
        if onToggle then onToggle(...) end
    end)
    button:SetScript("OnEnter", function()
        ApplyState(true)
        ns.ShowTooltip(button, { text = L["Config_ExpandCollapseRows"] })
    end)
    button:SetScript("OnLeave", function()
        ApplyState(false)
        ns.HideOwnedTooltip(button)
    end)
    return button
end

local function CreateManageButton(parent, onManage)
    if not onManage then return nil end
    local button = ns.AcquireFrame(parent, "controlFrame6", "Button", "BackdropTemplate")
    button:SetSize(18, 16)
    button:SetPoint("RIGHT", parent, "RIGHT", -3, 0)
    button:SetBackdrop(MakeBackdrop())
    button:SetBackdropColor(0.03, 0.06, 0.08, 0.92)
    ns.RegisterThemedBackdropBorder(button, 0.18, 0.36, 0.40, 0.85)

    local label = ns.AcquireFontString(button, "controlText12", "OVERLAY")
    label:SetFont(ns.FONT_HEADERS, 9, GetFontFlags())
    label:SetPoint("CENTER", button, "CENTER", 0, 2)
    label:SetText("...")
    ns.RegisterThemedFontString(label, 0.70, 0.88, 0.84)

    button:SetScript("OnClick", onManage)
    button:SetScript("OnEnter", function()
        local r, g, b = ns.ResolveThemeColor(0.30, 0.82, 0.72)
        button:SetBackdropBorderColor(r, g, b, 1)
        label:SetTextColor(1, 1, 1)
        ns.ShowTooltip(button, { text = L["CustomTasks_ManageCategoryShort"] or "Rename or remove category" })
    end)
    button:SetScript("OnLeave", function()
        local r, g, b = ns.ResolveThemeColor(0.18, 0.36, 0.40)
        button:SetBackdropBorderColor(r, g, b, 0.85)
        r, g, b = ns.ResolveThemeColor(0.70, 0.88, 0.84)
        label:SetTextColor(r, g, b)
        ns.HideOwnedTooltip(button)
    end)
    return button
end

local function CreateHideCompleteButton(parent, moduleKey, anchor)
    local isCurrencyModule = moduleKey == "currencies" or moduleKey == "pvp_currencies"
    local button = ns.AcquireFrame(parent, "controlFrame3", "Button", "BackdropTemplate")
    button:SetSize(18, 18)
    button:SetPoint("RIGHT", anchor, "LEFT", -3, 0)
    button:SetBackdrop(MakeBackdrop())

    local label = ns.AcquireFontString(button, "controlText10", "OVERLAY")
    label:SetFont(ns.FONT_ROWS, 8, GetFontFlags())
    label:SetPoint("CENTER")

    local function ApplyState(hovered)
        local active = MR:IsModuleHideComplete(moduleKey)
        button:SetBackdropColor(hovered and 0.08 or 0.05, hovered and 0.22 or 0.10, hovered and 0.32 or 0.18, 1)
        label:SetText(active and "H" or "S")
        if hovered then
            local r, g, b = ns.ResolveThemeColor(0.25, 0.85, 0.72)
            button:SetBackdropBorderColor(r, g, b, 1)
            label:SetTextColor(1, 1, 1)
        elseif active then
            local r, g, b = ns.ResolveThemeColor(0.15, 0.32, 0.38)
            button:SetBackdropBorderColor(r, g, b, 1)
            label:SetTextColor(ns.ResolveThemeColor(0.45, 0.75, 0.70))
        else
            button:SetBackdropBorderColor(0.35, 0.12, 0.12, 1)
            label:SetTextColor(0.55, 0.25, 0.25)
        end
    end

    ApplyState(false)
    button:SetScript("OnClick", function()
        MR:SetModuleHideComplete(moduleKey, not MR:IsModuleHideComplete(moduleKey), true)
        ApplyState(false)
        RequestConfigRefresh(nil, false)
    end)
    button:SetScript("OnEnter", function()
        ApplyState(true)
        local text
        if isCurrencyModule then
            text = MR:IsModuleHideComplete(moduleKey)
                    and "Hide Currencies When Completed enabled - capped currencies will be hidden"
                    or "Hide Currencies When Completed disabled - currencies stay visible at cap"
        else
            text = MR:IsModuleHideComplete(moduleKey) and L["Config_RowsCollapsed"] or L["Config_RowsShown"]
        end
        ns.ShowTooltip(button, { text = text })
    end)
    button:SetScript("OnLeave", function()
        ApplyState(false)
        ns.HideOwnedTooltip(button)
    end)
    return button
end

local function CreateModuleColorControls(parent, spec, anchor)
    local moduleKey = spec.module.key
    local background = MR.GetHeaderBackgroundColor and MR:GetHeaderBackgroundColor(moduleKey) or nil
    local br, bg, bb = 0.08, 0.09, 0.12
    if background then
        br, bg, bb = hex(background)
    end

    local originalBackground
    local backgroundSwatch = OptionsColorSwatch(parent, br, bg, bb, function(r, g, b)
        MR:SetHeaderBackgroundColor(moduleKey, string.format("#%02x%02x%02x", r * 255, g * 255, b * 255))
    end, function()
        MR:ResetHeaderBackgroundColor(moduleKey)
        RequestConfigRefresh(spec.configFrame, true)
        return 0.08, 0.09, 0.12
    end, L["Config_HeaderBackgroundColor"] or "Header Background", function()
        originalBackground = MR:GetHeaderBackgroundColor(moduleKey)
    end, function()
        MR:SetHeaderBackgroundColor(moduleKey, originalBackground)
    end)
    backgroundSwatch:SetSize(18, 18)
    backgroundSwatch:SetPoint("RIGHT", anchor, "LEFT", -3, 0)

    local current = MR:GetHeaderColor(moduleKey)
    local r, g, b = hex(current or spec.module.labelColor or "#ffffff")
    local originalHeaderColor
    local colorSwatch = OptionsColorSwatch(parent, r, g, b, function(nr, ng, nb)
        MR:SetHeaderColor(moduleKey, string.format("#%02x%02x%02x", nr * 255, ng * 255, nb * 255))
    end, function()
        MR:ResetHeaderColor(moduleKey)
        RequestConfigRefresh(spec.configFrame, true)
        return hex(MR:GetHeaderColor(moduleKey))
    end, L["Config_HeaderColor"], function()
        originalHeaderColor = MR.db.profile.headerColors and MR.db.profile.headerColors[moduleKey]
    end, function()
        MR:SetHeaderColor(moduleKey, originalHeaderColor)
    end)
    colorSwatch:SetSize(18, 18)
    colorSwatch:SetPoint("RIGHT", backgroundSwatch, "LEFT", -3, 0)
    return colorSwatch
end

function Config.CreateModuleControl(spec)
    local mod = spec.module
    local moduleKey = mod.key
    local frame = ns.AcquireFrame(spec.parent, "controlFrame4", "Frame", "BackdropTemplate")
    frame:SetPoint("TOPLEFT", spec.parent, "TOPLEFT", spec.x or 4, spec.y)
    frame:SetSize(spec.width, spec.height)
    frame:SetBackdrop(MakeBackdrop())
    ns.HookBackdropFrame(frame, "content")

    if spec.emphasized then
        local r, g, b = hex(MR:GetHeaderColor(moduleKey) or mod.labelColor or "#2ae7c6")
        frame:SetBackdropColor(0.018 + r * 0.035, 0.024 + g * 0.035, 0.030 + b * 0.035, 0.90)
        frame:SetBackdropBorderColor(r * 0.42, g * 0.42, b * 0.42, 0.82)
    else
        local shade = (spec.rowIndex or 1) % 2 == 0 and 0.026 or 0.008
        frame:SetBackdropColor(0.020 + shade, 0.045 + shade, 0.070 + shade, 0.94)
        if spec.story then
            frame:SetBackdropBorderColor(0.16, 0.17, 0.13, 0.52)
        else
            frame:SetBackdropBorderColor(0.07, 0.17, 0.21, 0.50)
        end
    end

    local grip
    if not spec.simple then
        grip = CreateGrip(frame, spec.height, spec.available, spec.onDragStart, spec.onDragCommit)
    end
    local checkbox = ns.AcquireFrame(frame, "controlFrame5", "CheckButton", "UICheckButtonTemplate")
    ns.ThemeCheckButton(checkbox)
    checkbox:SetSize(20, 20)
    if grip then
        checkbox:SetPoint("LEFT", grip, "RIGHT", 2, 0)
    else
        checkbox:SetPoint("LEFT", frame, "LEFT", 5, 0)
    end
    local moduleEnabled
    if spec.isEnabled then
        moduleEnabled = spec.isEnabled()
    end
    if moduleEnabled == nil then
        moduleEnabled = MR:IsModuleEnabled(moduleKey)
    end
    checkbox:SetChecked(moduleEnabled)
    checkbox:SetEnabled(spec.available)
    checkbox:SetAlpha(spec.available and 1 or 0.45)
    checkbox:SetScript("OnClick", function(control)
        if spec.setEnabled then
            spec.setEnabled(control:GetChecked())
        else
            MR:SetModuleEnabled(moduleKey, control:GetChecked(), true)
        end
        if spec.onEnabledChanged then
            spec.onEnabledChanged()
        else
            RequestConfigRefresh(spec.configFrame, false)
        end
    end)

    local color
    if not spec.simple then
        local manage = CreateManageButton(frame, spec.onManage)
        local expand = CreateExpandButton(frame, spec.expanded, spec.onToggleExpanded, manage)
        local hide = CreateHideCompleteButton(frame, moduleKey, expand)
        color = CreateModuleColorControls(frame, spec, hide)
    end

    local label = ns.AcquireFontString(frame, "controlText11", "OVERLAY")
    label:SetFont(ns.FONT_ROWS, spec.fontSize, GetFontFlags())
    label:SetPoint("LEFT", checkbox, "RIGHT", 2, 0)
    if color then
        label:SetPoint("RIGHT", color, "LEFT", -2, 0)
    else
        label:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
    end
    label:SetJustifyH("LEFT")
    label:SetText(spec.label)
    label:SetWordWrap(true)
    label:SetMaxLines(2)
    frame:SetHeight(math.max(spec.height, math.ceil(label:GetStringHeight()) + 8))
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function()
        ns.ShowTooltip(frame, { text = ns.StripColorCodes(spec.label) })
    end)
    frame:SetScript("OnLeave", ns.HideOwnedTooltip)

    local labelColor = MR:GetHeaderColor(moduleKey) or mod.labelColor
    if not spec.available then
        label:SetTextColor(0.58, 0.63, 0.67)
    elseif labelColor then
        label:SetTextColor(hex(labelColor))
    else
        label:SetTextColor(0.92, 0.94, 0.96)
    end
    return frame
end

function Config.CreateTaskControl(spec)
    local mod = spec.module
    local row = spec.row
    local moduleKey = mod.key
    local rowKey = row.key
    local enabled = MR:IsRowEnabled(moduleKey, rowKey)

    local frame = ns.AcquireFrame(spec.parent, "controlFrame6", "Frame", "BackdropTemplate")
    frame:SetPoint("TOPLEFT", spec.parent, "TOPLEFT", spec.x or 18, spec.y)
    frame:SetSize(spec.width, spec.height)
    frame:SetBackdrop(row.configHeader and MakeBackdrop() or nil)
    frame:EnableMouse(true)
    frame:SetAlpha(spec.available and 1 or 0.55)
    frame:SetScript("OnMouseDown", function(selfFrame, button)
        if row.taskId and IsShiftKeyDown() then
            return
        end
        if not row.configHeader and spec.available and button == "LeftButton" and spec.onDragStart then
            spec.onDragStart(selfFrame)
        end
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if row.taskId and IsShiftKeyDown() then
            local onClick = button == "LeftButton" and row.onLeftClick
                or button == "RightButton" and row.onRightClick
            if onClick then
                ns.HideOwnedTooltip(frame)
                onClick(row)
                return
            end
        end
        if not row.configHeader and button == "LeftButton" and spec.onDragCommit then
            spec.onDragCommit()
        end
    end)
    frame:SetScript("OnEnter", function()
        if not row.configHeader then
            ns.ShowTooltip(frame, {
                build = function(tooltip)
                    if row.taskId and row.tooltipFunc then
                        tooltip:SetText(row.label, 1, 1, 1, 1, true)
                        row.tooltipFunc(tooltip)
                        tooltip:AddLine(" ")
                        tooltip:AddLine(L["Config_DragRowTooltip"], 0.7, 0.7, 0.7, true)
                    else
                        tooltip:SetText(ns.StripColorCodes(spec.label), 1, 1, 1, 1, true)
                        if spec.available then
                            tooltip:AddLine(L["Config_DragRowTooltip"], 0.7, 0.7, 0.7, true)
                        end
                    end
                end,
            })
        end
    end)
    frame:SetScript("OnLeave", function()
        ns.HideOwnedTooltip(frame)
    end)

    local dot = ns.AcquireTexture(frame, "controlTexture15", "ARTWORK")
    dot:SetSize(5, 5)
    dot:SetPoint("LEFT", frame, "LEFT", 0, 0)
    dot:SetShown(not row.configHeader)

    local checkbox
    if row.configHeader then
        checkbox = ns.AcquireFrame(frame, "controlFrame11", "CheckButton", "UICheckButtonTemplate")
        ns.ThemeCheckButton(checkbox)
        frame._mrConfigHeaderCheckbox = checkbox
        checkbox:SetSize(20, 20)
        checkbox:SetPoint("LEFT", frame, "LEFT", 1, 0)
        checkbox:SetEnabled(spec.available)
    elseif frame._mrConfigHeaderCheckbox then
        frame._mrConfigHeaderCheckbox:Hide()
    end

    local label = ns.AcquireFontString(frame, "controlText12", "OVERLAY")
    label:SetFont(row.configHeader and ns.FONT_HEADERS or ns.FONT_ROWS, spec.fontSize, GetFontFlags())
    label:SetPoint("LEFT", checkbox or frame, checkbox and "RIGHT" or "LEFT", checkbox and 2 or 10, 0)
    label:SetJustifyH("LEFT")
    label:SetText(spec.label)
    label:SetWordWrap(true)
    label:SetMaxLines(2)

    local visibility = ns.AcquireFrame(frame, "controlFrame7", "Button", "BackdropTemplate")
    visibility:SetSize(14, 14)
    visibility:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    visibility:SetBackdrop(MakeBackdrop())
    visibility:SetEnabled(spec.available)
    visibility:SetShown(not row.configHeader)
    local visibilityLabel = ns.AcquireFontString(visibility, "controlText13", "OVERLAY")
    visibilityLabel:SetFont(ns.FONT_ROWS, spec.fontSize, GetFontFlags())
    visibilityLabel:SetPoint("CENTER")

    local function GetConfiguredColor()
        if moduleKey == "currencies" and rowKey == "currency_browser_button" then
            return ns.UIInternal.GetCurrencyBrowserButtonColor()
        end
        return MR:GetRowColor(moduleKey, rowKey) or row.defaultColor
    end

    local function ApplyState(hovered)
        enabled = MR:IsRowEnabled(moduleKey, rowKey)
        local configuredColor = GetConfiguredColor()
        local effectiveColor = configuredColor or (MR.db.profile.headerColors and MR.db.profile.headerColors[moduleKey])
        local r, g, b = hex(configuredColor or MR:GetHeaderColor(moduleKey))
        dot:SetColorTexture(r, g, b)
        dot:SetAlpha(enabled and 0.8 or 0.25)
        if checkbox then
            checkbox:SetChecked(enabled)
        end
        if not enabled then
            label:SetTextColor(0.55, 0.59, 0.63)
        elseif effectiveColor then
            label:SetTextColor(hex(effectiveColor))
        else
            label:SetTextColor(0.92, 0.94, 0.96)
        end
        if row.configHeader then
            frame:SetBackdropColor(r * 0.07, g * 0.07, b * 0.07, enabled and 0.94 or 0.52)
            frame:SetBackdropBorderColor(r * 0.45, g * 0.45, b * 0.45, enabled and 0.90 or 0.48)
        else
            ApplyVisibilityState(visibility, visibilityLabel, enabled)
        end
        if hovered and not row.configHeader then
            visibility:SetBackdropColor(0.08, 0.22, 0.32, 1)
            local r, g, b = ns.ResolveThemeColor(0.25, 0.85, 0.72)
            visibility:SetBackdropBorderColor(r, g, b, 1)
            visibilityLabel:SetTextColor(1, 1, 1)
        end
    end

    visibility:SetScript("OnClick", function()
        MR:SetRowEnabled(moduleKey, rowKey, not MR:IsRowEnabled(moduleKey, rowKey), true)
        RequestConfigRefresh(spec.configFrame, false)
        ApplyState(false)
    end)
    visibility:SetScript("OnEnter", function()
        ApplyState(true)
        ns.ShowTooltip(visibility, { text = enabled and L["Config_HideRow"] or L["Config_ShowRow"] })
    end)
    visibility:SetScript("OnLeave", function()
        ApplyState(false)
        ns.HideOwnedTooltip(visibility)
    end)

    if checkbox then
        checkbox:SetScript("OnClick", function(control)
            MR:SetRowEnabled(moduleKey, rowKey, control:GetChecked() and true or false, true)
            RequestConfigRefresh(spec.configFrame, false)
            ApplyState(false)
        end)
        checkbox:SetScript("OnEnter", function()
            ns.ShowTooltip(checkbox, { text = enabled and L["Config_HideRow"] or L["Config_ShowRow"] })
        end)
        checkbox:SetScript("OnLeave", function()
            ns.HideOwnedTooltip(checkbox)
        end)
    end

    local r, g, b = hex(GetConfiguredColor() or MR:GetHeaderColor(moduleKey))
    local originalRowColor
    local swatch = OptionsColorSwatch(frame, r, g, b, function(nr, ng, nb)
        MR:SetRowColor(moduleKey, rowKey, string.format("#%02x%02x%02x", nr * 255, ng * 255, nb * 255))
        ApplyState(false)
    end, function()
        MR:ResetRowColor(moduleKey, rowKey)
        ApplyState(false)
        return hex(GetConfiguredColor() or MR:GetHeaderColor(moduleKey))
    end, L["Config_RowColor"], function()
        originalRowColor = MR:GetRowColor(moduleKey, rowKey)
    end, function()
        MR:SetRowColor(moduleKey, rowKey, originalRowColor)
        ApplyState(false)
    end)
    swatch:SetSize(14, 14)
    if row.configHeader then
        swatch:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
    else
        swatch:SetPoint("RIGHT", visibility, "LEFT", -2, 0)
    end

    local textEdge = swatch
    local canHaveCompletionSound = type(row.max) == "number" and row.max > 0 and not row.noMax and not row.currencyId
    if canHaveCompletionSound then
        local soundModuleKey = row.progressModuleKey or moduleKey
        local soundBtn = ns.AcquireFrame(frame, "controlFrame8", "Button")
        soundBtn:SetSize(14, 14)
        soundBtn:SetPoint("RIGHT", swatch, "LEFT", -4, 0)
        textEdge = soundBtn

        local icon = ns.AcquireTexture(soundBtn, "controlTexture16", "ARTWORK")
        icon:SetAllPoints()
        icon:SetAtlas("common-icon-sound", true)
        soundBtn:SetScript("OnClick", function()
            if ns.OpenCompletionSoundMenu then
                ns.OpenCompletionSoundMenu(soundModuleKey, rowKey, soundBtn)
            end
        end)
        soundBtn:SetScript("OnEnter", function()
            local hasSound = ns.GetCompletionSoundValue and ns.GetCompletionSoundValue(soundModuleKey, rowKey) ~= nil
            icon:SetVertexColor(1, 1, 1)
            ns.ShowTooltip(soundBtn, { text = hasSound
                and (L["Config_RowSoundHintSet"] or "Completion sound set. Click to change.")
                or (L["Config_RowSoundHint"] or "Click to set a completion sound.") })
        end)
        soundBtn:SetScript("OnLeave", function()
            local hasSound = ns.GetCompletionSoundValue and ns.GetCompletionSoundValue(soundModuleKey, rowKey) ~= nil
            if hasSound then
                icon:SetVertexColor(0.90, 0.75, 0.35)
            else
                icon:SetVertexColor(0.45, 0.47, 0.52)
            end
            ns.HideOwnedTooltip(soundBtn)
        end)
        local hasSoundNow = ns.GetCompletionSoundValue and ns.GetCompletionSoundValue(soundModuleKey, rowKey) ~= nil
        if hasSoundNow then
            icon:SetVertexColor(0.90, 0.75, 0.35)
        else
            icon:SetVertexColor(0.45, 0.47, 0.52)
        end
    end

    label:SetPoint("RIGHT", textEdge, "LEFT", -4, 0)
    frame:SetHeight(math.max(spec.height, math.ceil(label:GetStringHeight()) + 5))
    ApplyState(false)
    return frame
end
