-- Offline test of NagBlocker's matching, in every language the targets ship.
-- Usage: lua5.1 tests/run.lua FIXTURES.lua      (FIXTURES.lua from dev/export_fixtures.py)
-- Loads NagBlocker's own files with stand-ins for the game's functions, then for each text rule
-- and each language: every nag must be hidden, and none of the target's other messages may be.

local fixturesPath = assert(arg[1], "usage: lua5.1 tests/run.lua FIXTURES.lua")
local root = (arg[0]:match("^(.*)/tests/run%.lua$") or ".") .. "/NagBlocker/"

---------------------------------------------------------------------------
-- Stand-ins for the game
---------------------------------------------------------------------------
local loggedIn, clientLocale = false, "enUS"
local loaded = {}
local frameProto = {}
frameProto.__index = frameProto
function frameProto:RegisterEvent() end
function frameProto:SetScript() end
function CreateFrame() return setmetatable({}, frameProto) end
function IsLoggedIn() return loggedIn end
function GetLocale() return clientLocale end
function date() return "00:00:00" end
function hooksecurefunc() end
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] == true end, GetAddOnMetadata = function() return "test" end }
SlashCmdList = {}
NUM_CHAT_WINDOWS = 0
local printed = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end }
LibStub = setmetatable({ libs = {} }, { __call = function(self, name) return self.libs[name] end })
NagBlockerDB = { rules = {} }

local NB = {}
for _, file in ipairs({ "Core.lua", "Texts.lua", "Rules.lua", "Chat.lua" }) do
    local chunk = assert(loadfile(root .. file))
    chunk("NagBlocker", NB)
end
for _, rule in ipairs(NB.rules) do NagBlockerDB.rules[rule.id] = true end

local failures, checks = 0, 0
local positives = {}
local function fail(fmt, ...)
    failures = failures + 1
    if failures <= 60 then print("FAIL " .. fmt:format(...)) end
end
local function expect(cond, fmt, ...)
    checks = checks + 1
    if not cond then fail(fmt, ...) end
end

---------------------------------------------------------------------------
-- Unit checks
---------------------------------------------------------------------------
expect(NB.Normalize("|cffff0000Hi|r  there |TInterface\\x:0|t now") == "Hi there now", "Normalize strips codes")
do
    local pat = NB.BuildPattern("Version %s (%1$s) is %d%% done.", "<[^>]*> ")
    expect(("<DBM> Version 1.2 (x) is 50% done."):find(pat) ~= nil, "BuildPattern: placeholders and %%")
    expect(("<DBM> Version 1.2 (x) is 50% done. More"):find(pat) == nil, "BuildPattern: whole message only")
    local pat2 = NB.BuildPattern("A \2 then \3.")
    expect(("A x then y."):find(pat2) ~= nil, "BuildPattern: sentinels")
end

---------------------------------------------------------------------------
-- Engine checks with stand-in targets
---------------------------------------------------------------------------
loggedIn = true
do
    -- method: GearQuest
    local printedNag = false
    GearQuest = { NoteNewerVersion = function() printedNag = true end }
    loaded.GearQuestForever = true
    NB:Apply(NB.byId.gearquest)
    GearQuest:NoteNewerVersion("9.9.9")
    expect(NB.status.gearquest.state == "active" and not printedNag, "method rule replaces the function")
    expect(NB.status.gearquest.hidden == 1 and NB.log[#NB.log].text == "update notice (9.9.9)", "method rule counts the hidden notice")

    -- printer with fixed English text: GatherLite
    local gl = {}
    GatherLite = { print = function(self, ...) gl[#gl + 1] = table.concat({ ... }, " ") end }
    loaded.GatherLite = true
    NB:Apply(NB.byId.gatherlite)
    GatherLite:print("A new version of", "GatherLite", "has been detected. Please visit curseforge.com to download the latest version.")
    GatherLite:print("Node added")
    expect(#gl == 1 and NB.status.gatherlite.hidden == 1, "gatherlite: notice dropped and counted, other lines kept")
    expect(NB.byId.spy.uncounted and not NB.byId.gearquest.uncounted and not NB.byId.gatherlite.uncounted, "uncounted marks")

    -- method with a dispatch-table copy: Details
    local called = false
    local handler = function() called = true end
    Details = { network = { Update_VersionReceived = handler, functions = { CV = handler, other = print } } }
    loaded.Details = true
    NB:Apply(NB.byId.details)
    Details.network.functions.CV()
    Details.network.Update_VersionReceived()
    expect(not called and Details.network.functions.other == print, "tableEntry: copy replaced, other entries kept")

    -- flag: Spy
    Spy = { UpgradeMessageSent = false }
    loaded.Spy = true
    NB:Apply(NB.byId.spy)
    expect(Spy.UpgradeMessageSent == true, "flag rule sets the field")

    -- missing target field: no error, marked "does not fit"
    HuntersFieldGuide = nil
    loaded.HuntersFieldGuide = true
    NB:Apply(NB.byId.huntersfieldguide)
    expect(NB.status.huntersfieldguide.state == "does not fit", "missing field -> does not fit")

    -- printer: Questie (English)
    local out = {}
    Questie = { Print = function(self, ...) out[#out + 1] = table.concat({ ... }, " ") end }
    QuestieLoader = { ImportModule = function() return setmetatable({}, { __call = function(_, k) return k end }) end }
    loaded.Questie = true
    NB.byId.questie._compiled = nil
    NB:Apply(NB.byId.questie)
    Questie:Print("|cffff0000", "You have an outdated version of Questie!", "|r")
    Questie:Print("|cffff0000[ERROR]|r", "You have an incompatible QuestieComms message! Please update!")
    Questie:Print("Please update as soon as possible! Also something else")
    expect(#out == 2, "printer: nag dropped, error and other lines kept (%d lines)", #out)
    NB:Apply(NB.byId.questie)
    Questie:Print("Hello")
    expect(#out == 3, "printer: applying twice does not double-wrap")

    -- chat filter
    local lines = {}
    NUM_CHAT_WINDOWS = 1
    ChatFrame1 = { AddMessage = function(_, m) lines[#lines + 1] = tostring(m) end }
    DEFAULT_CHAT_FRAME = ChatFrame1
    DBM_CORE_L = { UPDATEREMINDER_HEADER = "Your version of Deadly Boss Mods is out-of-date.\nVersion %s (%s) is available.",
                   OUT_OF_DATE_NAG = "Your version of Deadly Boss Mods is out-of-date. This fight has fixes." }
    loaded["DBM-Core"] = true
    NB.byId.dbm._compiled = nil
    NB:Apply(NB.byId.dbm)
    local tag = "|cffff7d0a<|r|cffffd200DBM|r|cffff7d0a>|r "
    ChatFrame1:AddMessage(tag .. "Your version of Deadly Boss Mods is out-of-date.")
    ChatFrame1:AddMessage(tag .. "Version 9.9 (2099) is available.")
    ChatFrame1:AddMessage(tag .. DBM_CORE_L.OUT_OF_DATE_NAG)
    ChatFrame1:AddMessage("|Hplayer:Tester|h[Tester]|h: " .. tag .. "Your version of Deadly Boss Mods is out-of-date.")
    ChatFrame1:AddMessage(nil)
    ChatFrame1:AddMessage(42)
    expect(#lines == 4, "chat: nag lines dropped; known-bug, player chat and non-text kept (%d lines)", #lines)
    -- a chat addon replacing AddMessage after us: re-wrap puts ours outside
    local inner = ChatFrame1.AddMessage
    ChatFrame1.AddMessage = function(self, m, ...) return inner(self, m, ...) end
    NB:RewrapChat()
    ChatFrame1:AddMessage(tag .. "Your version of Deadly Boss Mods is out-of-date.")
    expect(#lines == 4, "chat: still filtered after another addon re-hooks AddMessage")
    -- an error while testing a line shows the line
    local realMatches = NB.Matches
    NB.Matches = function() error("boom") end
    ChatFrame1:AddMessage(tag .. "Your version of Deadly Boss Mods is out-of-date.")
    NB.Matches = realMatches
    expect(#lines == 5, "chat: an error inside the filter shows the line")
    -- with Chattynator: its filter API is used and the chat windows are left alone
    local filters = {}
    Chattynator = { API = { GetWindowsAndTabs = function() return { { "General", "Combat" } } end,
        AddFilter = function(f, w, t) filters[#filters + 1] = f end } }
    local before = ChatFrame1.AddMessage
    NB:RewrapChat()
    expect(#filters == 2 and ChatFrame1.AddMessage == before, "chattynator: filters added, windows untouched")
    expect(filters[1]({ text = tag .. "Your version of Deadly Boss Mods is out-of-date." }) == false, "chattynator: nag rejected")
    expect(filters[1]({ text = tag .. DBM_CORE_L.OUT_OF_DATE_NAG }) == true, "chattynator: known-bug kept")
    expect(filters[1]({ text = "x", typeInfo = { player = { name = "Tester" } } }) == true, "chattynator: player kept")
    Chattynator = nil
    -- a rule switched off is not applied
    NagBlockerDB.rules.spy = false
    NB:Apply(NB.byId.spy)
    expect(NB.status.spy.state == "off", "rule off -> not applied")
    NagBlockerDB.rules.spy = true
end
loggedIn = false
DBM_CORE_L, Questie, QuestieLoader = nil, nil, nil

---------------------------------------------------------------------------
-- Per-language checks
---------------------------------------------------------------------------
local fixtures = dofile(fixturesPath)

local function fmt(s)
    local ok, r = pcall(string.format, s, "1.2.3", "1.2.4", "1.2.5", "x")
    if ok then return r end
    ok, r = pcall(string.format, s, 3, 4, 5)
    return ok and r or s
end

-- How each target is set up for a language, and how it prints a line.
local env = {
    dbm = {
        setup = function(L) DBM_CORE_L = L end,
        print = function(s) return "|cffff7d0a<|r|cffffd200DBM|r|cffff7d0a>|r " .. s end,
        nags = { "UPDATEREMINDER_HEADER", "UPDATEREMINDER_HEADER_SUBMODULE" },
        multiline = true,
    },
    bigwigs = {
        setup = function(L) BigWigsAPI = { GetLocale = function() return L end } end,
        print = function(s) return "|TInterface\\AddOns\\BigWigs\\x:0:0|t|cFF33FF99BigWigs|r: " .. s end,
        nags = { "getNewRelease", "warnTwoReleases", "warnSeveralReleases" },
    },
    questie = {
        setup = function(L, en)
            QuestieLoader = { ImportModule = function() return setmetatable({}, { __call = function(_, k)
                return L[k] or k end }) end }
        end,
        print = function(s) return "|cffff0000 " .. s .. " |r" end,
        nags = { "You have an outdated version of Questie!", "Please consider updating!",
                 "A Major patch for Questie exists!", "Please update as soon as possible!" },
    },
    foreverdungeonjournal = {
        setup = function(L, en)
            ForeverDungeonJournal_NS = { L = function(k, ...) return string.format(L[k] or en[k] or k, ...) end }
        end,
        print = function(s) return "|cffd8a83cDungeonJournal|r " .. s end,
        nags = { "UPDATE_AVAILABLE" },
    },
    novaworldbuffs = {
        setup = function(L) LibStub.libs["AceLocale-3.0"] = { GetLocale = function() return L end } end,
        print = function(s) return "|TInterface\\Icons\\x:12:12:0:0|t |cFFFFFF00" .. s end,
        nags = { "versionOutOfDate" },
    },
    ["atlasloot-chat"] = {
        setup = function(L) AtlasLoot = { Locales = L } end,
        print = function(s) return s end,
        nags = { "An update is available! Please update to the latest version!" },
    },
}

local function check(rule, loc, strings, en, e)
    rule._compiled = nil
    local nagText = {}
    -- Nags must be hidden.
    if e then
        for _, key in ipairs(e.nags) do
            local s = strings[key] or (key:find(" ") and key) or nil
            if s then
                nagText[s] = true
                local variants = { s }
                if e.multiline and s:find("\n") then
                    for part in (s .. "\n"):gmatch("(.-)\n") do
                        if part ~= "" then variants[#variants + 1] = part; nagText[part] = true end
                    end
                end
                for _, v in ipairs(variants) do
                    local line = NB.Normalize(e.print(fmt(v)))
                    expect(NB.Matches(rule, line), "%s %s: nag not hidden: %s", rule.id, loc, line)
                    positives[rule.id] = (positives[rule.id] or 0) + 1
                end
            end
        end
    else
        for _, s in ipairs(NB.Texts[rule.id] or {}) do
            nagText[s] = true
            local line = NB.Normalize("|cffffd100[" .. rule.name .. "]|r " .. fmt(s))
            expect(NB.Matches(rule, line), "%s: nag not hidden: %s", rule.id, line)
            positives[rule.id] = (positives[rule.id] or 0) + 1
        end
    end
    -- No other message may be hidden.
    local print_ = e and e.print or function(s) return "[" .. rule.name .. "] " .. s end
    for key, s in pairs(strings) do
        if type(s) == "string" and not nagText[s] then
            local line = NB.Normalize(print_(fmt(s)))
            expect(not NB.Matches(rule, line), "%s %s: hides another message (%s): %s", rule.id, loc, key, line)
        end
    end
end

loggedIn = true
for _, rule in ipairs(NB.rules) do
    local fx = fixtures[rule.id]
    if fx then
        local en = fx.enUS or {}
        for loc, strings in pairs(fx) do
            clientLocale = loc
            local e = env[rule.id]
            if e then e.setup(strings, en) end
            check(rule, loc, strings, en, e)
        end
    elseif rule.kind == "chat" or rule.kind == "printer" then
        print(("note: no fixture for %s (its text is fixed English in its code)"):format(rule.id))
    end
end

for _, rule in ipairs(NB.rules) do
    if fixtures[rule.id] then
        local n = positives[rule.id] or 0
        expect(n > 0, "%s: no nag was tested", rule.id)
        print(("%-24s %4d nag checks"):format(rule.id, n))
    end
end
print(("%d checks, %d failures"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
