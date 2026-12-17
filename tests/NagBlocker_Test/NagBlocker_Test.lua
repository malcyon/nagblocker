-- NagBlocker_Test: in-game checks for the tested rules. Never shipped or uploaded.
-- /nbtest calls each installed target's own nag code with a made-up newer version, locally, and
-- reports whether the nag reached a chat window. It never sends addon messages to anyone.
-- Run once with NagBlocker on (expect hidden) and once with a rule off (expect shown).

local function chatLines()
    local n = 0
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local f = _G["ChatFrame" .. i]
        if f and f.GetNumMessages then n = n + f:GetNumMessages() end
    end
    return n
end

local function out(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00NagBlocker test|r " .. msg) end

local cases = {
    { rule = "gearquest", what = "GearQuest newer-version notice", expect = "hidden",
      run = function() GearQuest:OnVersionMessage("99.0.0", "Tester-Nowhere") end,
      present = function() return GearQuest and GearQuest.OnVersionMessage end },
    { rule = "gatherlite", what = "GatherLite newer-version notice", expect = "hidden",
      run = function() GatherLite:VersionCheck("GatherLite", GatherLite:Serialize("99.0.0"), "GUILD", "Tester") end,
      present = function() return GatherLite and GatherLite.Serialize end },
    { rule = "questie", what = "Questie outdated-version lines", expect = "hidden",
      run = function()
          local l10n = QuestieLoader:ImportModule("l10n")
          Questie:Print("|cffff0000", l10n("You have an outdated version of Questie!"), "|r")
          Questie:Print("|cffff0000", l10n("Please consider updating!"), "|r")
      end,
      present = function() return Questie and QuestieLoader end },
    { rule = "questie", what = "Questie incompatible-version error (stopped working)", expect = "shown",
      run = function()
          local l10n = QuestieLoader:ImportModule("l10n")
          Questie.Error(l10n("You have an incompatible QuestieComms message! Please update!"), l10n("  Yours: v"), "1", "Tester: v", "2")
      end,
      present = function() return Questie and QuestieLoader end },
    { rule = "foreverdungeonjournal", what = "Forever Dungeon Journal update line", expect = "hidden",
      run = function()
          local ns = ForeverDungeonJournal_NS
          ns.ChatLine("|cffd8a83cDungeonJournal|r " .. ns.L("UPDATE_AVAILABLE", "99.0.0", "1.0.0"))
      end,
      present = function() return ForeverDungeonJournal_NS and ForeverDungeonJournal_NS.ChatLine end },
    { rule = "dbm", what = "DBM out-of-date header, two lines", expect = "hidden",
      run = function()
          local L = DBM_CORE_L
          DBM:AddMsg(L.UPDATEREMINDER_HEADER:match("([^\n]*)"))
          DBM:AddMsg(L.UPDATEREMINDER_HEADER:match("\n(.*)"):format("99.0.0", "2099-01-01"))
      end,
      present = function() return DBM and DBM_CORE_L end },
    { rule = "dbm", what = "DBM out-of-date header, one message", expect = "hidden",
      run = function() DBM:AddMsg(DBM_CORE_L.UPDATEREMINDER_HEADER:format("99.0.0", "2099-01-01")) end,
      present = function() return DBM and DBM_CORE_L end },
    { rule = "dbm", what = "DBM known-bug warning after a wipe", expect = "shown",
      run = function() DBM:AddMsg(DBM_CORE_L.OUT_OF_DATE_NAG) end,
      present = function() return DBM and DBM_CORE_L end },
    { rule = "dbm", what = "a player's chat line quoting DBM's message", expect = "shown",
      run = function()
          DEFAULT_CHAT_FRAME:AddMessage("|Hplayer:Tester|h[Tester]|h: <DBM> " .. DBM_CORE_L.UPDATEREMINDER_HEADER:match("([^\n]*)"))
      end,
      present = function() return DBM_CORE_L end },
}

SLASH_NAGBLOCKERTEST1 = "/nbtest"
SlashCmdList.NAGBLOCKERTEST = function()
    if not NagBlocker then out("NagBlocker is not loaded.") return end
    local pass, failed, skipped = 0, 0, 0
    for _, c in ipairs(cases) do
        local ok, present = pcall(c.present)
        local on = NagBlocker:IsOn(NagBlocker.byId[c.rule])
        if not (ok and present) then
            skipped = skipped + 1
            out(("skipped (addon not loaded): %s"):format(c.what))
        else
            local before = chatLines()
            local ran, err = pcall(c.run)
            local shown = chatLines() > before
            local expect = c.expect
            if expect == "hidden" and not on then expect = "shown" end  -- rule switched off
            local good = ran and ((expect == "hidden") == not shown)
            if good then pass = pass + 1 else failed = failed + 1 end
            out(("%s: %s (expected %s%s)%s"):format(good and "|cff44ff44PASS|r" or "|cffff4444FAIL|r", c.what,
                expect, on and "" or ", rule off", ran and "" or (" error: " .. tostring(err))))
        end
    end
    out(("%d passed, %d failed, %d skipped. /nagblocker log lists what was hidden."):format(pass, failed, skipped))
end
