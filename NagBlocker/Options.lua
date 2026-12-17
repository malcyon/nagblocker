-- Settings page: Options -> AddOns -> NagBlocker. Changes take effect after /reload, because a
-- replaced function cannot always be put back safely while its addon is running.
local _, NB = ...

local panel = CreateFrame("Frame")
panel.name = "NagBlocker"

local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 0, -8)
scroll:SetPoint("BOTTOMRIGHT", -28, 8)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(560, 10)
scroll:SetScrollChild(content)

local y = -8
local function text(str, font)
    local fs = content:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetWidth(540)
    fs:SetJustifyH("LEFT")
    fs:SetText(str)
    y = y - fs:GetStringHeight() - 8
    return fs
end

local checks = {}
local function check(label, get, set)
    local cb = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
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
local function build()
    if built then return end
    built = true
    text("NagBlocker", "GameFontNormalLarge")
    text("Hides addons' update notices. Changes take effect after /reload.")
    check("Enabled", function() return NagBlockerDB.enabled end, function(v) NagBlockerDB.enabled = v end)
    y = y - 6
    local sorted = {}
    for _, rule in ipairs(NB.rules) do sorted[#sorted + 1] = rule end
    table.sort(sorted, function(a, b) return a.name:lower() < b.name:lower() end)
    for _, rule in ipairs(sorted) do
        check(rule.name, function() return NB:IsOn(rule) end, function(v) NagBlockerDB.rules[rule.id] = v end)
    end
    content:SetHeight(-y + 20)
end

panel:SetScript("OnShow", function()
    build()
    for _, cb in ipairs(checks) do cb.refresh() end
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
