-- Settings page: Options -> AddOns -> NagBlocker, with two tabs: Addons (the switches) and Status
-- (the /nagblocker status report and the log). Switches take effect after /reload, because a
-- replaced function cannot always be put back safely while its addon is running.
local _, NB = ...

local panel = CreateFrame("Frame")
panel.name = "NagBlocker"

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -12)
title:SetText("NagBlocker")

-- A page is a scrolling area under the tabs.
local function page()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -72)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(560, 10)
    scroll:SetScrollChild(content)
    scroll:Hide()
    return scroll, content
end

local addonsPage, addons = page()
local statusPage, status = page()

---------------------------------------------------------------------------
-- Addons tab
---------------------------------------------------------------------------
local y = -4
local function text(parent, str)
    local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetWidth(540)
    fs:SetJustifyH("LEFT")
    fs:SetText(str)
    y = y - fs:GetStringHeight() - 8
    return fs
end

local checks = {}
local function check(label, get, set)
    local cb = CreateFrame("CheckButton", nil, addons, "UICheckButtonTemplate")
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
local function buildAddons()
    if built then return end
    built = true
    text(addons, "Hides addons' update notices. Changes take effect after /reload.")
    check("Enabled", function() return NagBlockerDB.enabled end, function(v) NagBlockerDB.enabled = v end)
    y = y - 6
    local sorted = {}
    for _, rule in ipairs(NB.rules) do sorted[#sorted + 1] = rule end
    table.sort(sorted, function(a, b) return a.name:lower() < b.name:lower() end)
    for _, rule in ipairs(sorted) do
        check(rule.name, function() return NB:IsOn(rule) end, function(v) NagBlockerDB.rules[rule.id] = v end)
    end
    addons:SetHeight(-y + 20)
end

---------------------------------------------------------------------------
-- Status tab
---------------------------------------------------------------------------
local statusText = status:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
statusText:SetPoint("TOPLEFT", 16, -4)
statusText:SetWidth(540)
statusText:SetJustifyH("LEFT")
statusText:SetJustifyV("TOP")

local function refreshStatus()
    local parts = { "|cffffd100Loaded addons|r" }
    local lines = NB:StatusLines()
    if #lines == 0 then lines = { "None of the addons it knows are loaded." } end
    for _, l in ipairs(lines) do parts[#parts + 1] = l end
    parts[#parts + 1] = " "
    parts[#parts + 1] = "|cffffd100Hidden this session|r"
    local log = NB:LogLines()
    if #log == 0 then log = { "Nothing yet." } end
    for _, l in ipairs(log) do parts[#parts + 1] = l end
    statusText:SetText(table.concat(parts, "\n"))
    status:SetHeight(statusText:GetStringHeight() + 20)
end

NB.OnRecord = function()
    if statusPage:IsVisible() then refreshStatus() end
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local tabs = {}
local function selectTab(which)
    for name, t in pairs(tabs) do
        if name == which then t.button:Disable() t.page:Show() else t.button:Enable() t.page:Hide() end
    end
    if which == "Addons" then
        buildAddons()
        for _, cb in ipairs(checks) do cb.refresh() end
    else
        refreshStatus()
    end
end

local x = 12
for _, def in ipairs({ { "Addons", addonsPage }, { "Status", statusPage } }) do
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(100, 24)
    b:SetPoint("TOPLEFT", x, -40)
    b:SetText(def[1])
    b:SetScript("OnClick", function() selectTab(def[1]) end)
    tabs[def[1]] = { button = b, page = def[2] }
    x = x + 104
end

panel:SetScript("OnShow", function()
    if not (addonsPage:IsShown() or statusPage:IsShown()) then selectTab("Addons")
    elseif statusPage:IsShown() then refreshStatus() end
end)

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
