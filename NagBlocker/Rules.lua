-- The rules: one per target addon. Each was written after reading the target's own code.
-- tested = true: tested in game, on by default. Others work the same way but ship switched off
-- until someone reports them working; players turn them on in the settings page.
--
-- Kinds:
--   flag    set a field the target checks before printing ("already warned"), in memory only
--   method  replace a function whose only job is the nag (and copies of it kept in tables)
--   printer wrap the target's own print function; drop only calls whose whole text is the nag
--   chat    last resort: the chat-window filter (Chat.lua) drops whole lines that are the nag
-- Text rules read the nag text from the target's own translations at run time, or, when those are
-- private, from Texts.lua (built from the target's translation files by dev/gen_texts.py).
-- "Stopped working" messages are never matched: they are listed under exclusions where a target
-- has them, and patterns always match whole messages.
local _, NB = ...

-- Texts for targets with private translations: every language's version of the nag, so it is
-- matched whatever language the game or the target uses.
local function texts(id)
    return function()
        return NB.Texts and NB.Texts[id] or {}
    end
end

local function literal(...)
    local list = { ... }
    return function() return list end
end

local function aceLocale(name, ...)
    local keys = { ... }
    return function()
        local AL = LibStub and LibStub("AceLocale-3.0", true)
        local L = AL and AL:GetLocale(name, true)
        local out = {}
        if L then
            for _, k in ipairs(keys) do out[#out + 1] = rawget(L, k) end
        end
        return out
    end
end

local function splitLines(s, out)
    if type(s) ~= "string" then return end
    out[#out + 1] = s                      -- printed as one message
    for line in (s .. "\n"):gmatch("(.-)\n") do
        if line ~= "" then out[#out + 1] = line end   -- or one message per line
    end
end

---------------------------------------------------------------------------
-- Tested (installed on the author's machine)
---------------------------------------------------------------------------

NB:Rule {
    id = "gearquest", name = "GearQuest Forever", addon = "GearQuestForever", tested = true,
    kind = "method",
    -- Called only when a newer version is seen; it only prints the notice. GearQuest's table is
    -- public as GearQuest.
    methods = { { path = { "GearQuest", "NoteNewerVersion" }, counts = true } },
}

NB:Rule {
    id = "gatherlite", name = "GatherLite", addon = "GatherLite", tested = true,
    kind = "printer", printer = { "GatherLite", "print" }, isMethod = true,
    -- Its version check runs unchanged; only the notice it prints through GatherLite:print is
    -- dropped. The text is fixed English in GatherLite's code, in every language.
    texts = literal("A new version of %s has been detected. Please visit curseforge.com to download the latest version."),
}

NB:Rule {
    id = "questie", name = "Questie", addon = "Questie", tested = true,
    kind = "printer", printer = { "Questie", "Print" }, isMethod = true,
    -- The check is private; Questie prints these four lines through Questie:Print. Questie picks
    -- its language after loading, so the texts are read at login. Its incompatible-version error
    -- ("stopped working") also prints through Questie:Print and is never matched.
    texts = function()
        local l10n = QuestieLoader and QuestieLoader:ImportModule("l10n")
        if not l10n then return {} end
        return {
            l10n("You have an outdated version of Questie!"),
            l10n("Please consider updating!"),
            l10n("A Major patch for Questie exists!"),
            l10n("Please update as soon as possible!"),
        }
    end,
}

NB:Rule {
    id = "foreverdungeonjournal", name = "Forever Dungeon Journal", addon = "ForeverDungeonJournal", tested = true,
    kind = "printer", printer = { "ForeverDungeonJournal_NS", "ChatLine" }, prefix = ".-",
    texts = function()
        local ns = _G.ForeverDungeonJournal_NS
        if not (ns and type(ns.L) == "function") then return {} end
        return { ns.L("UPDATE_AVAILABLE", NB.SENTINELS[2], NB.SENTINELS[3]) }
    end,
}

NB:Rule {
    id = "dbm", name = "Deadly Boss Mods", addon = "DBM-Core", tested = true,
    kind = "chat", prefix = "<[^>]*> ",
    -- DBM's check is private and prints through a private copy of its message function.
    texts = function()
        local L = _G.DBM_CORE_L
        if type(L) ~= "table" then return {} end
        local out = {}
        splitLines(rawget(L, "UPDATEREMINDER_HEADER"), out)
        splitLines(rawget(L, "UPDATEREMINDER_HEADER_SUBMODULE"), out)
        local excludes = {}
        for _, k in ipairs({ "UPDATEREMINDER_DISABLE", "UPDATEREMINDER_DISABLETEST", "UPDATEREMINDER_MAJORPATCH",
            "UPDATEREMINDER_HOTFIX", "UPDATEREMINDER_HOTFIX_ALPHA", "OUT_OF_DATE_NAG" }) do
            local v = rawget(L, k)
            if type(v) == "string" then excludes[#excludes + 1] = v end
        end
        return out, excludes
    end,
}

---------------------------------------------------------------------------
-- Untested: functions and flags (do not depend on language)
---------------------------------------------------------------------------

NB:Rule {
    id = "details", name = "Details!", addon = "Details", kind = "method",
    -- Details copies the handler into its dispatch table when it loads, so both are replaced.
    methods = { { path = { "Details", "network", "Update_VersionReceived" },
                  alsoIn = { { "Details", "network", "functions" } },
                  counts = function(_, _, _, build)
                      local b = tonumber(build)
                      return b and Details.build_counter and b > Details.build_counter
                  end } },
}

NB:Rule {
    id = "gargul", name = "Gargul", addon = "Gargul", kind = "method",
    -- Prints the notice and fires the optional pop-up. The "too outdated to work with others"
    -- notice is a different function and is left alone.
    methods = { { path = { "Gargul", "Version", "notifyOfLatestVersion" }, counts = true } },
}

NB:Rule {
    id = "novainstancetracker", name = "Nova Instance Tracker", addon = "NovaInstanceTracker", kind = "method",
    methods = { { path = { "NIT", "versionCheck" } } },
}

NB:Rule {
    id = "spy", name = "Spy", addon = "Spy", kind = "flag",
    flags = { { path = { "Spy", "UpgradeMessageSent" }, value = true } },
}

NB:Rule {
    id = "apr", name = "Azeroth Pilot Reloaded", addon = "APR", kind = "method",
    -- Only shows the "newer version" pop-up. The pop-up about a new game interface version
    -- (CheckInterfaceVersion) is left alone.
    methods = { { path = { "APR", "versionCheck", "CheckKnownVersion" } } },
}

NB:Rule {
    id = "dandersframes", name = "DandersFrames", addon = "DandersFrames", kind = "flag",
    flags = { { path = { "DandersFrames", "VersionCheck", "hasNagged" }, value = true } },
}

NB:Rule {
    id = "versioncheck-lib", name = "VersionCheck-1.0", kind = "method",
    present = function() return LibStub and LibStub("VersionCheck-1.0", true) ~= nil end,
    -- A shared library: shows an update pop-up for whichever addon bundles it.
    methods = { { path = { "lib:VersionCheck-1.0", "ShowUpdatePopup" }, counts = true } },
}

NB:Rule {
    id = "guildrostermanager", name = "Guild Roster Manager", addon = "Guild_Roster_Manager", kind = "flag",
    -- GRM still sends its own version to the guild; only the "already warned" flag is set.
    flags = { { path = { "GRM_G", "VersionChecked" }, value = true } },
}

NB:Rule {
    id = "huntersfieldguide", name = "Hunter's Field Guide", addon = "HuntersFieldGuide", kind = "flag",
    flags = { { path = { "HuntersFieldGuide", "updateNoticed" }, value = true } },
}

NB:Rule {
    id = "rxpguides", name = "RestedXP Guides", addon = "RXPGuides", kind = "flag",
    -- Both "new addon version" and "new guide version" notices.
    flags = {
        { path = { "ace:RXPGuides", "comms", "state", "updateFound", "addon" }, value = true },
        { path = { "ace:RXPGuides", "comms", "state", "updateFound", "guide" }, value = true },
    },
}

NB:Rule {
    id = "atlasloot-label", name = "AtlasLoot", addon = { "AtlasLootClassic", "AtlasLootContinued" },
    kind = "method",
    -- The "New version available!" label in AtlasLoot's own window. The name differs between
    -- AtlasLoot Classic (sic) and AtlasLoot Continued.
    methods = {
        { path = { "AtlasLoot", "IsAddonUpdateAviable" }, returns = false, optional = true },
        { path = { "AtlasLoot", "IsAddonUpdateAvailable" }, returns = false, optional = true },
    },
}

---------------------------------------------------------------------------
-- Untested: text rules
---------------------------------------------------------------------------

NB:Rule {
    id = "atlasloot-chat", name = "AtlasLoot", addon = "AtlasLootContinued",
    sharesSwitch = "atlasloot-label",   -- one AtlasLoot checkbox covers its label and its chat line
    kind = "printer", printer = { "AtlasLoot", "Print" }, isMethod = true,
    texts = function()
        local L = AtlasLoot and AtlasLoot.Locales
        local key = "An update is available! Please update to the latest version!"
        return { type(L) == "table" and (rawget(L, key) or key) or key }
    end,
}

NB:Rule {
    id = "bigwigs", name = "BigWigs", addon = "BigWigs", kind = "chat", prefix = "BigWigs: ",
    -- Only the chat lines. At three or more releases behind BigWigs also shows a pop-up and a raid
    -- warning; those cannot be reached.
    texts = function()
        local L = BigWigsAPI and BigWigsAPI.GetLocale and BigWigsAPI:GetLocale("BigWigs")
        if type(L) ~= "table" then return {} end
        return { rawget(L, "getNewRelease"), rawget(L, "warnTwoReleases"), rawget(L, "warnSeveralReleases") }
    end,
}

NB:Rule {
    id = "novaworldbuffs", name = "Nova World Buffs", addon = "NovaWorldBuffs", kind = "chat", prefix = ".-",
    texts = aceLocale("NovaWorldBuffs", "versionOutOfDate"),
}

NB:Rule {
    id = "deathnotificationlib", name = "DeathNotificationLib", kind = "chat", prefix = ".-",
    present = function() return _G.DeathNotificationLib ~= nil end,
    texts = literal("[%s] A newer version (v%s) is available — you are running v%s. Please update!"),
}

NB:Rule {
    id = "achievements", name = "Achievements", addon = "Achievements", kind = "chat", prefix = ".-",
    texts = literal("Achievements: A newer version (v%s) is available; you are running v%s with data %s."),
}

NB:Rule {
    id = "mountrouteplanner", name = "Mount Route Planner", addon = "MountRoutePlanner", kind = "chat", prefix = ".-",
    -- Only the automatic notice; the reply to "/mrp update" is something the player asked for.
    texts = literal("[MRP] A newer version (%s) is available; you are running %s. Type /mrp update for official CurseForge, GitHub, Wago and WoWInterface downloads."),
}

NB:Rule {
    id = "forevercompanion", name = "ForeverCompanion", addon = "ForeverCompanion", kind = "chat", prefix = ".-",
    texts = literal("%s: A new version is available (v%s). Update via CurseForge!"),
}

NB:Rule {
    id = "rarestreasuresforever", name = "HandyNotes: Rares & Treasures Forever", addon = "HandyNotes_RaresTreasuresForever",
    kind = "chat", prefix = ".-",
    texts = literal("Rares & Treasures Forever: a new version %s is out (you have %s). Update through CurseForge, Wago or your addon manager to get the newest pins."),
}

NB:Rule {
    id = "mastercraft", name = "Mastercraft", addon = "Mastercraft", kind = "chat", prefix = ".-",
    texts = literal("A newer version is out (%s) - please update!", "A newer Mastercraft is out (%s) - please update it."),
}

local private = {
    { "classicuiforever", "ClassicUI Forever", "ClassicUIForever" },
    { "booksonmap", "Books on Map Forever", "Books_on_map_Forever" },
    { "gearscoreforever", "Gearscore Forever", "Gearscore_Forever" },
    { "dungeonmaster", "Dungeon Master", "DungeonMaster" },
    { "oneforall", "OneForAll", "OneForAll" },
    { "posty", "Posty Forever", "Posty_Forever" },
    { "bettermaps", "BetterMaps", "BetterMaps" },
    { "profplanner", "ProfPlanner", "ProfPlanner" },
    { "flowup", "FlowUp", "FlowUp" },
    { "professionshoppinglist", "Profession Shopping List", "ProfessionShoppingList", ".-" },
    { "isealtwist", "iSealTwist", "iSealTwist" },
    { "nkthreat", "NKThreat", "NKThreat" },
    { "threatclassic2", "ThreatClassic2", "ThreatClassic2" },
    { "daylightui", "DaylightUI", "DaylightUI" },
    { "gse", "GSE", "GSE" },
    { "overlord", "Overlord", "Overlord" },
}
for _, rule in ipairs(NB.rules) do
    if rule.kind == "flag" then rule.uncounted = true end
    if rule.kind == "method" then
        local any = false
        for _, m in ipairs(rule.methods) do if m.counts then any = true end end
        rule.uncounted = not any
    end
end

for _, p in ipairs(private) do
    NB:Rule { id = p[1], name = p[2], addon = p[3], kind = "chat", prefix = ".-", suffix = p[4], texts = texts(p[1]) }
end
