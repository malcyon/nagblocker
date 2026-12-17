-- Settings page: Options -> AddOns -> NagBlocker, with two tabs. Config: the switches (they take
-- effect after /reload, because a replaced function cannot always be put back safely while its
-- addon is running). Log: the loaded addons NagBlocker is handling, and what it hid this session.
local _, NB = ...

local panel = CreateFrame("Frame")
panel.name = "NagBlocker"

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -12)
title:SetText("NagBlocker")

local TOP = -74   -- below the title and the tabs

---------------------------------------------------------------------------
-- A bordered, scrolling text box
---------------------------------------------------------------------------
local function textBox(parent, heading)
    local box = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if box.SetBackdrop then
        box:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        box:SetBackdropColor(0, 0, 0, 0.5)
        box:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    end
    local label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    label:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 4, 3)
    label:SetText(heading)
    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(10, 10)
    scroll:SetScrollChild(content)
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    box.SetLines = function(_, lines, empty)
        local w = scroll:GetWidth()
        if not w or w <= 0 then w = 520 end   -- before the first layout pass
        content:SetWidth(w)
        fs:SetWidth(w)
        fs:SetText(#lines > 0 and table.concat(lines, "\n") or ("|cff999999" .. empty .. "|r"))
        content:SetHeight(fs:GetStringHeight() + 4)
    end
    return box
end

---------------------------------------------------------------------------
-- Config tab
---------------------------------------------------------------------------
local configPage = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
configPage:SetPoint("TOPLEFT", 0, TOP)
configPage:SetPoint("BOTTOMRIGHT", -28, 8)
local config = CreateFrame("Frame", nil, configPage)
config:SetSize(560, 10)
configPage:SetScrollChild(config)

local y = -4
local checks = {}
local function check(label, get, set)
    local cb = CreateFrame("CheckButton", nil, config, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 12, y)
    local fs = cb.Text or cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    if not cb.Text then fs:SetPoint("LEFT", cb, "RIGHT", 2, 0) end
    fs:SetText(label)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    cb.refresh = function() cb:SetChecked(get()) end
    checks[#checks + 1] = cb
    y = y - 26
end

local built = false
local function buildConfig()
    if built then return end
    built = true
    local intro = config:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    intro:SetPoint("TOPLEFT", 16, y)
    intro:SetText("Hides addons' update notices. Changes take effect after /reload.")
    y = y - intro:GetStringHeight() - 10
    check("Enabled", function() return NagBlockerDB.enabled end, function(v) NagBlockerDB.enabled = v end)
    y = y - 6
    local sorted = {}
    for _, rule in ipairs(NB.rules) do sorted[#sorted + 1] = rule end
    table.sort(sorted, function(a, b) return a.name:lower() < b.name:lower() end)
    for _, rule in ipairs(sorted) do
        check(rule.name, function() return NB:IsOn(rule) end, function(v) NagBlockerDB.rules[rule.id] = v end)
    end
    config:SetHeight(-y + 20)
end

---------------------------------------------------------------------------
-- Log tab: two boxes
---------------------------------------------------------------------------
local logPage = CreateFrame("Frame", nil, panel)
logPage:SetPoint("TOPLEFT", 0, TOP)
logPage:SetPoint("BOTTOMRIGHT", 0, 8)

local loadedBox = textBox(logPage, "Loaded addons")
loadedBox:SetPoint("TOPLEFT", 12, -18)
loadedBox:SetPoint("RIGHT", -12, 0)
loadedBox:SetHeight(150)

local hiddenBox = textBox(logPage, "Hidden this session")
hiddenBox:SetPoint("TOPLEFT", loadedBox, "BOTTOMLEFT", 0, -26)
hiddenBox:SetPoint("BOTTOMRIGHT", -12, 4)

local function refreshLog()
    loadedBox:SetLines(NB:StatusLines(), "None of the addons ticked in NagBlocker are loaded.")
    hiddenBox:SetLines(NB:LogLines(), "Nothing yet.")
end

NB.OnRecord = function()
    if logPage:IsVisible() then refreshLog() end
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local tabs, pages = {}, { configPage, logPage }

local function selectTab(index)
    for i, tab in ipairs(tabs) do
        if i == index then PanelTemplates_SelectTab(tab) pages[i]:Show() else PanelTemplates_DeselectTab(tab) pages[i]:Hide() end
    end
    panel.selectedTab = index
    if index == 1 then
        buildConfig()
        for _, cb in ipairs(checks) do cb.refresh() end
    else
        refreshLog()
    end
end

for i, label in ipairs({ "Config", "Log" }) do
    -- Forever has the modern top tabs (as Baganator uses); fall back to the older template.
    local ok, tab = pcall(CreateFrame, "Button", nil, panel, "PanelTopTabButtonTemplate")
    if not ok then tab = CreateFrame("Button", nil, panel, "TabButtonTemplate") end
    tab:SetText(label)
    PanelTemplates_TabResize(tab, 15, nil, 70)
    if i == 1 then
        tab:SetPoint("TOPLEFT", 14, -40)
    else
        tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", 4, 0)
    end
    tab:SetScript("OnClick", function() selectTab(i) end)
    tabs[i] = tab
end

panel:SetScript("OnShow", function() selectTab(panel.selectedTab or 1) end)

local category
if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, "NagBlocker")
    Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
end

function NB:OpenOptions()
    if category and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end
