local _, ns = ...
if ns.Inactive then return end
local MR = ns.MR
local L = LibStub("AceLocale-3.0"):GetLocale("MidnightRoutine")

local WIDTH = 474
local INSET = 16
local BODY_WIDTH = WIDTH - INSET * 2
local HALF_WIDTH = (BODY_WIDTH - 8) / 2

local function GetWelcomeWindows()
    local windows = {
        { key = "renownOpen", label = L[MR.isForever and "Forever_WelcomeReputations" or "Welcome_Renown"],
          show = MR.EnsureRenownShown, hide = MR.HideRenown },
    }
    if MR.isForever then
        windows[#windows + 1] = {
            key = "skillsOpen", label = L["Forever_OpenSkills"], show = MR.EnsureSkillsShown, hide = MR.HideSkills,
        }
    end
    if not MR.isForever or not ns.Forever.hideRares then
        windows[#windows + 1] = {
            key = "raresOpen", label = L["Welcome_Rares"], show = MR.EnsureRaresShown, hide = MR.HideRares,
        }
    end
    if not MR.isForever or not ns.Forever.hideProfessions then
        windows[#windows + 1] = {
            key = "gatheringLocOpen", label = L["Welcome_ProfKnowledge"],
            show = MR.EnsureGatheringLocationsShown, hide = MR.HideGatheringLocations,
        }
    end
    return windows
end

local function BuildWelcomeScreen()
    local font = GameFontNormal and select(1, GameFontNormal:GetFont())
        or STANDARD_TEXT_FONT
        or "Fonts\\FRIZQT__.TTF"
    local f = ns.StyledFrame(UIParent, nil, "FULLSCREEN_DIALOG", 200)
    f:Hide()
    f:SetWidth(WIDTH)
    f:SetPoint("CENTER", UIParent, "CENTER")
    f:SetBackdropColor(0.025, 0.04, 0.065, 1)
    f:EnableMouse(true)

    local function Text(parent, label, width, size, site)
        local text = ns.AcquireFontString(parent, site or "welcomeText", "OVERLAY")
        text:SetFont(font, size or 12, "")
        text:SetWidth(width)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(true)
        text:SetText(ns.StripColorCodes(label))
        return text
    end

    local function Button(parent, label, width, onClick, accent)
        return ns.HeaderButton(parent, {
            text = ns.StripColorCodes(label), font = font, fontSize = 12, fontFlags = "",
            width = width, height = 24, onClick = onClick, themed = accent,
            color = accent and { 0.60, 0.91, 0.85, 1 } or { 0.92, 0.92, 0.92, 1 },
        })
    end

    local function Checkbox(parent, label, width, x, y, onClick)
        local check = ns.AcquireFrame(parent, "welcomeCheckbox", "CheckButton", "UICheckButtonTemplate")
        ns.ThemeCheckButton(check)
        check:SetSize(20, 20)
        check:SetHitRectInsets(0, 20 - width, 0, 0)
        local text = Text(check, label, width - 24)
        local height = math.max(23, math.ceil(text:GetStringHeight() + 4))
        check:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - (height - 20) / 2)
        text:SetPoint("LEFT", check, "RIGHT", 4, 0)
        check:SetScript("OnClick", onClick)
        return check, height
    end

    local titleBar = ns.TitleBar(f, 34)
    titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
    titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    local title = Text(titleBar, L["Welcome_Title"], WIDTH - 56, 13)
    title:SetPoint("LEFT", titleBar, "LEFT", 14, 0)
    ns.RegisterThemedFontString(title, 0.78, 0.96, 0.94)
    ns.CloseButton(titleBar, function() f:Hide() end, { font = font })

    local setup = CreateFrame("Frame", nil, f)
    setup:SetWidth(BODY_WIDTH)
    setup:SetPoint("TOPLEFT", f, "TOPLEFT", INSET, -48)
    local modulePage = CreateFrame("Frame", nil, f)
    modulePage:SetSize(BODY_WIDTH, 358)
    modulePage:SetPoint("TOPLEFT", setup, "TOPLEFT")
    modulePage:Hide()

    local pendingCharacterLayout
    local pendingAutoEnable
    local moduleChanges, windowChanges = {}, {}
    local modules, moduleChecks = {}, {}
    local windows = GetWelcomeWindows()

    local function IsModuleChecked(key)
        if moduleChanges[key] ~= nil then return moduleChanges[key] end
        return MR:IsModuleEnabled(key, pendingCharacterLayout, pendingAutoEnable or MR:ShouldAutoEnableNewModules())
    end

    local setupCount = Text(setup, "", BODY_WIDTH - 160)
    local pageCount = Text(modulePage, "", BODY_WIDTH - 160, 13)
    local function RefreshModules()
        local enabled = 0
        for _, entry in ipairs(modules) do
            local key = entry.mod.key
            local checked = IsModuleChecked(key)
            if checked then enabled = enabled + 1 end
            if moduleChecks[key] then moduleChecks[key]:SetChecked(checked) end
        end
        local status = L["Welcome_ModuleCount"]:format(enabled, #modules)
        setupCount:SetText(status)
        pageCount:SetText(status)
    end

    local function SetModuleChecked(key, checked)
        if checked == MR:IsModuleEnabled(key, pendingCharacterLayout, pendingAutoEnable or MR:ShouldAutoEnableNewModules()) then
            moduleChanges[key] = nil
        else
            moduleChanges[key] = checked
        end
    end

    local function RefreshWindows()
        for _, window in ipairs(windows) do
            local checked = windowChanges[window.key]
            if checked == nil then
                checked = MR:GetWindowLayoutValue(window.key, pendingCharacterLayout) == true
            end
            window.check:SetChecked(checked)
        end
    end

    local layoutLabel = Text(setup, L["Welcome_LayoutMode"], BODY_WIDTH, 13)
    layoutLabel:SetPoint("TOPLEFT")
    ns.RegisterThemedFontString(layoutLabel, 0.60, 0.88, 0.84)
    local layoutTop = -math.ceil(layoutLabel:GetStringHeight()) - 6
    local sharedDesc = Text(setup, L["Welcome_LayoutSharedDesc"], BODY_WIDTH - 2)
    local characterDesc = Text(setup, L["Welcome_LayoutCharacterDesc"], BODY_WIDTH - 2)
    for _, description in ipairs({ sharedDesc, characterDesc }) do
        description:SetPoint("TOPLEFT", setup, "TOPLEFT", 1, layoutTop - 30)
        description:SetTextColor(0.80, 0.82, 0.84)
    end
    local shared, character
    local function RefreshLayout()
        if pendingCharacterLayout then
            shared:UnlockHighlight()
            character:LockHighlight()
        else
            character:UnlockHighlight()
            shared:LockHighlight()
        end
        sharedDesc:SetShown(not pendingCharacterLayout)
        characterDesc:SetShown(pendingCharacterLayout)
        RefreshWindows()
        RefreshModules()
    end

    local function LayoutButton(label, characterLayout, x)
        local button = Button(setup, label, HALF_WIDTH, function()
            pendingCharacterLayout = characterLayout
            RefreshLayout()
        end)
        button:SetPoint("TOPLEFT", setup, "TOPLEFT", x, layoutTop)
        button:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
        ns.RegisterThemedVertexTexture(button:GetHighlightTexture(), 0.54, 0.80, 0.76, 0.52)
        return button
    end
    shared = LayoutButton(L["Config_LayoutShared"], false, 0)
    character = LayoutButton(L["Config_LayoutCharacter"], true, HALF_WIDTH + 8)

    local moduleTop = layoutTop - 42 - math.ceil(math.max(sharedDesc:GetStringHeight(), characterDesc:GetStringHeight()))
    setupCount:SetPoint("TOPLEFT", setup, "TOPLEFT", 1, moduleTop - 5)
    local showModules

    local choose = Button(setup, L["Welcome_ChooseModules"], 144, function() showModules(true) end)
    choose:SetPoint("TOPRIGHT", setup, "TOPRIGHT", 0, moduleTop)
    local autoCheck, autoHeight = Checkbox(setup, L["Welcome_AutoEnableNewModules"], BODY_WIDTH, 0, moduleTop - 30, function(self)
        pendingAutoEnable = self:GetChecked() == true
        RefreshModules()
    end)
    local windowsY = ns.OptionsDivider(setup, moduleTop - 34 - autoHeight, 0) - 4
    local windowLabel = Text(setup, L["Config_TrackerWindows"], BODY_WIDTH, 13)
    windowLabel:SetPoint("TOPLEFT", setup, "TOPLEFT", 0, windowsY)
    ns.RegisterThemedFontString(windowLabel, 0.60, 0.88, 0.84)
    windowsY = windowsY - math.ceil(windowLabel:GetStringHeight()) - 5
    for _, window in ipairs(windows) do
        local key = window.key
        local check, height = Checkbox(setup, window.label, BODY_WIDTH, 0, windowsY, function(self)
            local checked = self:GetChecked() == true
            if checked == (MR:GetWindowLayoutValue(key, pendingCharacterLayout) == true) then
                windowChanges[key] = nil
            else
                windowChanges[key] = checked
            end
        end)
        window.check = check
        windowsY = windowsY - height
    end
    setup:SetHeight(-windowsY)

    pageCount:SetPoint("TOPLEFT", modulePage, "TOPLEFT", 1, -5)
    local back = Button(modulePage, L["Welcome_BackToSetup"], 144, function() showModules(false) end)
    back:SetPoint("TOPRIGHT")

    local bulkTop = -32
    local function BulkButton(label, checked, x)
        local button = Button(modulePage, label, HALF_WIDTH, function()
            for _, entry in ipairs(modules) do
                SetModuleChecked(entry.mod.key, checked)
            end
            RefreshModules()
        end)
        button:SetPoint("TOPLEFT", modulePage, "TOPLEFT", x, bulkTop)
    end
    BulkButton(L["Welcome_Enable_All"], true, 0)
    BulkButton(L["Welcome_Disable_All"], false, HALF_WIDTH + 8)

    local scroll, content, updateScroll = ns.CreateScrollArea(modulePage,
        { "TOPLEFT", modulePage, "TOPLEFT", 0, bulkTop - 32 },
        { "BOTTOMRIGHT", modulePage, "BOTTOMRIGHT", -10, 0 },
        { contentWidth = BODY_WIDTH - 10, trackWidth = 5, wheelStep = 46 })
    content:SetPoint("TOPLEFT", scroll, "TOPLEFT")

    local function BuildModuleRows()
        local pool = ns.StartWidgetPool(content)
        wipe(moduleChecks)
        local y, group = 0, nil
        for _, entry in ipairs(modules) do
            if entry.group ~= group then
                group = entry.group
                y = ns.OptionsSectionLabel(content, y, group, 4, 11, 21) - 3
            end
            local key = entry.mod.key
            local check, height = Checkbox(content, entry.mod.label, BODY_WIDTH - 14, 2, y, function(self)
                SetModuleChecked(key, self:GetChecked() == true)
                RefreshModules()
            end)
            moduleChecks[key] = check
            y = y - height
        end
        ns.FinishWidgetPool(pool)
        content:SetHeight(math.max(1, -y))
        scroll:SetVerticalScroll(0)
        updateScroll()
    end

    local footer = CreateFrame("Frame", nil, f)
    footer:SetWidth(BODY_WIDTH)
    footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", INSET, 12)
    local suppress, suppressHeight = Checkbox(footer, L["Welcome_SuppressAll"], BODY_WIDTH - 154, 0, -1)
    local start = Button(footer, L["Welcome_Confirm"], 144, function()
        local previousWindows = {}
        for _, window in ipairs(windows) do
            previousWindows[window.key] = MR:GetManagedWindowOpen(window.key)
        end
        f:Hide()
        MR:SetCharacterWindowLayout(pendingCharacterLayout)
        for key, enabled in pairs(moduleChanges) do
            MR:SetModuleEnabled(key, enabled, true)
        end
        if pendingAutoEnable ~= MR:ShouldAutoEnableNewModules() then
            MR:SetAutoEnableNewModules(pendingAutoEnable)
        end
        MR:DismissFirstTimeGlow()
        MR.db.char.welcomeSeen = true
        MR.db.profile.welcomeSuppressed = suppress:GetChecked() == true
        MR:ShowMainPanel(true)
        for _, window in ipairs(windows) do
            local key = window.key
            local enabled = windowChanges[key]
            if enabled == nil then enabled = MR:GetManagedWindowOpen(key) end
            if windowChanges[key] ~= nil or enabled ~= previousWindows[key] then
                MR:SetManagedWindowOpen(key, enabled)
                if enabled and window.show then
                    window.show(MR)
                elseif not enabled and window.hide then
                    window.hide(MR)
                end
            end
        end
        MR:RequestUIRefresh()
    end, true)
    start:SetPoint("TOPRIGHT")
    local footerHeight = math.max(24, suppressHeight + 1)
    footer:SetHeight(footerHeight)
    local rule = footer:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, 8)
    rule:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 8)
    rule:SetHeight(1)
    ns.RegisterThemedTexture(rule, 0.28, 0.64, 0.63, 0.32)

    showModules = function(shown)
        setup:SetShown(not shown)
        modulePage:SetShown(shown)
        f:SetHeight(48 + (shown and modulePage:GetHeight() or setup:GetHeight()) + footerHeight + 30)
    end

    f:SetScript("OnShow", function()
        pendingCharacterLayout = MR:IsCharacterWindowLayoutEnabled()
        pendingAutoEnable = MR:ShouldAutoEnableNewModules()
        autoCheck:SetChecked(pendingAutoEnable)
        suppress:SetChecked(MR.db.profile.welcomeSuppressed == true)
        wipe(moduleChanges)
        wipe(windowChanges)
        wipe(modules)
        local professionSource = MR.GetMainFrameProgressSource and MR:GetMainFrameProgressSource()
        local seen, stories = {}, {}
        for _, expansion in ipairs(MR:GetSelectableExpansions()) do
            for _, mod in ipairs(MR:GetOrderedModules(expansion.key)) do
                if not seen[mod.key] and MR:IsModuleAvailable(mod) and MR:IsModulePatchEnabled(mod)
                    and (not mod.profSkillLine or not MR.HasProfessionForModule
                        or MR:HasProfessionForModule(mod.profSkillLine, professionSource)) then
                    seen[mod.key] = true
                    if mod.configGroup == "story" then
                        stories[#stories + 1] = { mod = mod, group = L["Config_StoryCampaignsSection"] }
                    else
                        modules[#modules + 1] = { mod = mod, group = expansion.label }
                    end
                end
            end
        end
        for _, entry in ipairs(stories) do
            modules[#modules + 1] = entry
        end
        BuildModuleRows()
        showModules(false)
        RefreshLayout()
    end)

    return f
end

local function ShouldShowWelcome(self)
    return self.db and self.db.profile and self.db.char
        and not self.db.profile.welcomeSuppressed and not self.db.char.welcomeSeen
end

function MR:ShowWelcomeScreen()
    if not self.welcomeFrame then
        self.welcomeFrame = BuildWelcomeScreen()
    end
    self.welcomeFrame:Show()
end

function MR:MaybeShowWelcomeScreen()
    if not ShouldShowWelcome(self) or self._welcomePending then return end
    if self.welcomeFrame and self.welcomeFrame:IsShown() then return end

    self._welcomePending = true
    local ticks = 0
    local checker = CreateFrame("Frame")
    checker:SetScript("OnUpdate", function(frame)
        ticks = ticks + 1
        if ticks >= 5 then
            frame:SetScript("OnUpdate", nil)
            frame:Hide()
            MR._welcomePending = nil
            if ShouldShowWelcome(MR) then
                MR:ShowWelcomeScreen()
                if MR.cfgShine and not MR.db.profile.firstSeen then
                    MR.cfgShine:Play()
                end
            end
        end
    end)
end
