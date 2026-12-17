# NagBlocker design

Status: version 0.1.0 built (2026-12-16), not yet tested in game. The addon is named **NagBlocker**. "As built" at the end lists where the build differs from this design.

## Goal

A small WoW Forever addon that stops other addons from printing "you have an outdated version, please update" messages, without editing those addons' files, so it works on anyone's computer and survives every update of the addons it quiets.

Today the author's own setup quiets three addons with one-line edits to their files, re-applied by an update script after every download: GearQuest Forever, GatherLite and Questie. Those edits help only this machine, and each new version of a target can break them. The addon replaces them.

**Scope:** WoW Forever only (interface number 16001, the game version an addon declares it was made for; client build 1.60.1). Classic Era (interface 11509) is a possible later extension; most target addons already ship for both, so the rules would mostly carry over.

Words used below:

| Term | Meaning |
|---|---|
| Nag | A message an addon shows because another player's copy of the same addon is newer than yours |
| Target | An addon whose nag this addon quiets |
| Rule | One entry in this addon's data that says how to quiet one target's nag |
| Addon message | Hidden data addons send each other over party, raid or guild channels; most version checks travel this way |
| Chat window | The game's chat frames (`ChatFrame1` and up). `print()` and most addon messages to the player end in a chat window's `AddMessage` function |
| Saved variables | The file under `WTF/` where an addon keeps its settings between sessions |
| Taint | The game's record that non-Blizzard code touched something. If tainted code then reaches a protected action (casting, targeting, some frames in combat), the game blocks it with "Interface action failed because of an AddOn" |
| Load on demand | An addon the game loads only when something asks for it, for example a boss module when you enter a raid |

## What it hides, and what it never hides

Each nag a target can show falls into one of three groups. The addon decides per group, not per message.

| Group | Examples | Default | Can the player change it? |
|---|---|---|---|
| **Update available**: a newer version exists, nothing is broken | GearQuest "A newer version of GearQuest is available"; Questie "You have an outdated version of Questie!"; DBM "Your version of Deadly Boss Mods is out-of-date"; BigWigs "Your BigWigs is old" and "2 releases out of date"; Nova "… is out of date, please update"; Details "Update Available!" | Hidden for **tested** targets; untested targets' rules are off until the player turns them on (see "Tested and untested rules") | Yes, per target |
| **Known bug in your version**: the target says this specific fight or feature has a bug fixed in a newer version | DBM `UPDATEREMINDER_HOTFIX`, `UPDATEREMINDER_HOTFIX_ALPHA` and `OUT_OF_DATE_NAG` ("this specific fight mod has newer features or bug fixes", shown after a wipe) | Shown | **No** in version 1: always shown, and its strings are on every text rule's exclusion list |
| **Stopped working**: the target turned itself off or cannot talk to other players | DBM force-disable (`UPDATEREMINDER_DISABLE`, `UPDATEREMINDER_DISABLETEST`, `UPDATEREMINDER_MAJORPATCH`); Questie "You have an incompatible QuestieComms message!" and "has an incompatible Questie version, QuestieComms won't work!"; Gargul "Your Gargul is too outdated to work with others" and "The loot master (%s) is outdated, this can cause bids to fail!"; BigWigs `outOfDateContentPopup` (a boss pack needs a newer BigWigs) | Shown | **No.** No rule may match these |

Why: the first group is pure noise for a player who updates on their own schedule. The second tells a raider that a timer may be wrong in the fight they just wiped on, which is worth one line. The third explains why something stopped working; hiding it would leave the player debugging a silent failure.

Note: the current local Questie edit sets `warnedUpdate = true`, which also hides Questie's incompatible-version lines. The addon deliberately does not.

### Non-goals

* Never change a target's version logic. DBM turns itself off when at least three players send a newer "force disable" number; the addon must not interfere with that, and no rule may touch `DBM:Disable`, `DBM:ForceDisableSpam` or the code around them.
* Never stop a target from **sending** its own version, so other players still learn they are behind. (This rules out GatherLite's `NewVersionExists` flag; see the target table.)
* Never block or change addon messages (the `CHAT_MSG_ADDON` event, comm prefixes). Questie quest sharing and DBM timers depend on them.
* Never write to another addon's saved variables (for example Details' `streamer_config.no_alerts` or `lastUpdateWarning`, Cell's `CellDB.lastVersionCheck`, Nova's `db.global.lastVersionMsg`). Such changes persist after this addon is removed, and some silence more than the nag.
* Not in version 1: "what's new" windows shown after an update (Details "A new version has been installed", TradeSkillMaster's What's New), WeakAuras' "created with a newer version" warning on imported auras (that one is a real compatibility warning), and Blizzard's own "out of date addons" notice in the addon list.

## How it works for the player

* Install it like any addon. It is on by default for every **tested** target in the "update available" group; rules for untested targets are built and work, but stay off until the player turns them on. It prints nothing in chat, ever, except replies to its own slash command.
* `/nagblocker` opens the settings page. `/nagblocker status` prints a short report in chat: each target installed, its version, whether its rule is active, and how many lines were hidden this session.
* `/nagblocker log` opens the "what was hidden" list: time, target and the hidden text, newest first.
* A settings page under Options → AddOns has the same report, one alphabetical list of addons with a switch each.

## Architecture

### Ways to quiet a nag

In order of preference. A rule uses the first kind that reaches the nag; the global chat filter is the last resort.

| Kind | What it does | When to use | Example targets |
|---|---|---|---|
| `flag` | Sets a field the target itself checks before printing, in memory only | The target already has a "warned this session" field that is not saved | Spy `Spy.UpgradeMessageSent = true` |
| `method` | Replaces a function on the target's table with one that does nothing (or returns a fixed value) | The function's whole job is the nag, and the target looks it up by name each time | GearQuest `GearQuest:NoteNewerVersion`, Gargul `Gargul.Version:notifyOfLatestVersion`, Nova Instance Tracker `NIT:versionCheck`, OmniBar `OmniBar:ReceiveVersion`, GatherLite `GatherLite:VersionCheck`, AtlasLoot `AtlasLoot.IsAddonUpdateAviable` (returns `false`) |
| `tableEntry` | Like `method`, and also replaces every entry of a named table whose value **is** the original function | The target copied the function into a dispatch table when it loaded, so replacing the named function alone does nothing | Details `Details.network.Update_VersionReceived`, copied into `Details.network.functions` |
| `printerWrap` | Wraps the target's own print function and drops only calls whose text matches the nag | The nag code is private, but the function it prints with is reachable and looked up each call | Questie `Questie:Print`, Cell `Cell.funcs.Print`, Forever Dungeon Journal `ForeverDungeonJournal_NS.ChatLine` |
| `chatPattern` | The global chat-window filter (below) drops matching lines | Nothing else reaches the nag | DBM, BigWigs, Nova World Buffs |
| `postHookHide` | After a target's own function shows a nag label in the target's own window, hides that label (with `hooksecurefunc`, which runs after the original and cannot stop it) | Only for labels in the target's own, non-secure frames | None needed yet; AtlasLoot is covered by `method` |

`printerWrap` matters: it keeps the filter inside one target, so a guildmate typing the same sentence is never hidden, and no Blizzard frame is touched.

### Rule format

Rules are data, in one Lua file, so adding a target means adding an entry, not code. The target list will keep growing as the survey covers more addons. Fields:

| Field | Meaning |
|---|---|
| `id` | Unique name, shown in the report and settings |
| `addon` | Folder name(s) of the target, for `ADDON_LOADED` and `C_AddOns.IsAddOnLoaded` |
| `group` | `update` or `knownBug` (there is no group for "stopped working") |
| `kind` | One of the kinds above |
| `path` | Where the thing lives, resolved from the global table: `{"Gargul", "Version", "notifyOfLatestVersion"}`. A first element `ace:Name` means `LibStub("AceAddon-3.0"):GetAddon("Name", true)` |
| `expect` | The type the path must hold (`function`, `boolean`, `table`); the rule is skipped if it does not |
| `value` / `returns` | For `flag`, the value to set; for `method`, what the replacement returns, if anything |
| `also` | For `tableEntry`: the table path(s) to search for the original function |
| `text` | For `printerWrap` and `chatPattern`: where the nag text comes from (below) and an optional `tag` the line must also contain, such as `BigWigs` or `<DBM>` |
| `applyAt` | `load` (default: when the target finishes loading) or `login` (when its objects are built later, at `PLAYER_LOGIN`) |
| `reviewed` | Target versions a person has read the code of, and what else the replaced function does |
| `tested` | `true` only if the rule has been tested in game (see "Tested and untested rules"). Decides the rule's default: on when `true`, off otherwise |

A sketch, for the developer:

```lua
{ id = "gargul", addon = "Gargul", group = "update", kind = "method",
  path = {"Gargul", "Version", "notifyOfLatestVersion"}, expect = "function",
  reviewed = "8.1.6: prints the notice, may fire an alert; nothing else" },
{ id = "dbm-header", addon = "DBM-Core", group = "update", kind = "chatPattern",
  text = { locale = {"DBM_CORE_L", "UPDATEREMINDER_HEADER"}, splitLines = true } },
```

### Where the text to match comes from

Match against the target's own translated strings, read at run time, so every language works without this addon carrying translations, and no text is copied from other addons.

| Target | Where its strings are |
|---|---|
| DBM | Global table `DBM_CORE_L` (`UPDATEREMINDER_HEADER`, `UPDATEREMINDER_HEADER_SUBMODULE`) |
| BigWigs | `BigWigsAPI:GetLocale("BigWigs")` (`getNewRelease`, `warnTwoReleases`, `warnSeveralReleases`) |
| Questie | `QuestieLoader:ImportModule("l10n")`, called with the English key, returns the player's language, but only after Questie's `l10n.InitializeUILocale()`, which runs after `ADDON_LOADED` (`QuestieInit.lua` line 175); before that it returns English |
| Nova World Buffs, Nova Instance Tracker | AceLocale: `LibStub("AceLocale-3.0"):GetLocale("NovaWorldBuffs", true)` (or `"NovaInstanceTracker"`), key `versionOutOfDate` |
| Cell | `Cell.L` |
| Forever Dungeon Journal | Its namespace's locale function, key `UPDATE_AVAILABLE` |

Read AceLocale tables with `rawget`: a missing key otherwise makes AceLocale print its own "missing entry" warning. A rule may also list literal phrases as a fallback, written by us, short, English only.

Turning a format string into a match: strip colour codes (`|cAARRGGBB`, `|r`), textures (`|T…|t`) and hyperlinks from both sides; escape Lua's special characters; replace `%s` and `%d` (and numbered forms such as `%1$s`, which some translations use to reorder words) with "anything"; for strings with a line break (DBM's header), match each line separately, because DBM prints the two lines as two messages after a version check and as one message when you open its options or a boss module loads.

**Whole messages only.** A pattern is anchored at both ends (`^…$`) and matched against the whole line, after removing the target's own prefix (such as `<DBM>` or `Questie:`). Never match a fragment: translations reuse sentences across messages (see DBM's German strings above).

**Exclusion list first.** Each text rule also lists the target's "known bug" and "stopped working" strings, built the same way from the same tables. A line that matches an exclusion is always shown, even if it also matches a nag pattern.

**When patterns are built:** lazily, at `PLAYER_LOGIN` and again the first time a rule is tested after that, never at `ADDON_LOADED`, because some targets choose their language later (Questie). A pattern built from a string that is missing or not text is dropped, and the rule is marked "does not fit".

### Languages

Most rules do not depend on language at all:

| Rule kind | Works in every language? | Why |
|---|---|---|
| `flag`, `method`, `tableEntry` | Yes | They change the target's code, not text |
| `printerWrap`, `chatPattern` | Yes, if built as above | They match text, so they read it from the target's own translations at run time |

Where language can still break a text rule, and what prevents it:

| Risk | Example | Prevention |
|---|---|---|
| Reading the text before the target picks its language | Questie returns English until after `ADDON_LOADED` | Build patterns at `PLAYER_LOGIN` or later |
| Two messages sharing a sentence in one language | DBM in German: the "out of date" header is the start of the "known bug" warning | Whole-message matching and the exclusion list |
| Word order changed by a translation | Numbered placeholders such as `%2$s` | Treat every placeholder form as "anything" |
| Text the target never translates | GatherLite and GearQuest print some lines in English in every language | Nothing needed: the target prints the same text it holds, so the pattern still matches |
| A language the target has no translation for | AceLocale falls back to English | Nothing needed, for the same reason |

**Checking every language without a game client in that language:** for each text rule, read every translation file the target ships (as data, with a Lua table reader, never running the file), build the patterns and the exclusion list as the addon would, and check, for each language, that every nag string matches its pattern and that no exclusion string does. This finds collisions like DBM's German case before release. In game, the player tests in English only.

### Load timing

* At its own load, the addon checks every rule's target with `C_AddOns.IsAddOnLoaded` and applies rules for targets already loaded; it then applies the rest on each `ADDON_LOADED` event. That event fires for load-on-demand addons too, whenever they load, so the listener stays registered all session (it costs nothing).
* Rules with `applyAt = "login"` wait for `PLAYER_LOGIN`.
* **Re-check after every `ADDON_LOADED` and at `PLAYER_LOGIN`** that each applied replacement is still in place. Ace libraries copy their methods into every addon that uses them again whenever a newer copy of the library loads, which would silently undo a `printerWrap` on `Questie:Print`; re-apply if so.
* The chat-window filter is installed at the addon's own load, before most nags can fire (nearly all nags come from addon messages after login). Do not list targets under `OptionalDeps` to force load order; handle both orders instead.
* Every rule is applied inside `pcall` (a protected call that catches errors). A rule that fails is marked "failed" in the report and never shows a Lua error to the player.

### The chat-window filter

Used only for targets with no reachable code: today DBM, BigWigs and Nova World Buffs.

**Why not the built-in filter:** `ChatFrame_AddMessageEventFilter` sees only `CHAT_MSG_*` events (say, guild, whisper, system). Addon nags are written straight to a chat window with `print()` or `ChatFrame:AddMessage` and raise no event, so the built-in filter never sees them.

**Which windows:** DBM prints to whichever window the player picked in its options (`DBM.Options.ChatFrame`), not only the main one, so the filter wraps `AddMessage` on every chat window, `ChatFrame1` to `NUM_CHAT_WINDOWS`, which includes `DEFAULT_CHAT_FRAME`; plus temporary whisper windows, wrapped when `FCF_OpenTemporaryWindow` creates them (a `hooksecurefunc` post-hook). `print()` goes through `DEFAULT_CHAT_FRAME`, so it is covered, including addons such as BigWigs that saved their own copy of `print` before this addon loaded.

**What a wrapper does:** if no chat rule is active, call the original at once. Otherwise:

0. If the first argument is not a plain string, call the original at once. The whole test runs inside `pcall`; on any error, call the original with the same arguments. One bad line must never break chat for every addon.
1. Skip any line with a player link (`|Hplayer:` or `|HBNplayer:`), so real players' chat is never hidden.
2. Cheap test first: plain `string.find` for each active rule's tag (for example "DBM").
3. Only on a tag hit, strip colour codes and test the rule's patterns.
4. On a match, record the line in the log and return without calling the original. Otherwise call the original with exactly the same arguments.

Most lines fail at step 2, so the cost is small. It is not "a few lines a second": a window showing the combat log receives many, and every DBM line contains "DBM" and reaches step 3. Measure it with the combat log open in a raid before release.

**Chat replacement addons:** addons that redraw chat themselves (Chattynator, and others) may read lines through their own hook on `AddMessage`. If their hook is added after ours and runs regardless, the line still appears in their window. Plan: at `PLAYER_ENTERING_WORLD` (Chattynator retires the standard windows after entering the world, which is after `PLAYER_LOGIN`) and on each chat addon's `ADDON_LOADED`, if a window's `AddMessage` is no longer our wrapper, wrap again so ours is outermost; also wrap any message frame the chat addon prints into, if it is reachable. Whether that is enough for each chat addon must be checked against its source (read as data) and tested; see open questions.

**Only when needed:** the wrappers are installed only if at least one `chatPattern` rule is switched on and its target is installed. If the player uses no such target, no Blizzard frame is touched.

### Safety

The addon uses only normal addon functions, so it carries no risk to the game account: it changes Lua tables of other addons in memory and wraps chat output. It touches no game files, no game memory, nothing under `WTF/` except its own saved variables, and sends no keys or clicks.

| Concern | Rule |
|---|---|
| Taint from replacing functions in other addons | Other addons' code is already non-Blizzard code, so replacing their functions adds no taint to anything protected |
| Taint from the chat-window wrapper | Replacing `AddMessage` on Blizzard chat windows does taint every call through it; that is harmless because chat windows are not protected, and it is common practice for chat addons. Keep the wrapper minimal, never call protected functions from it, install it only when needed (above) |
| Secure frames | Never touch secure or protected frames: action buttons, unit frames, nameplates, the `SecureHandler` templates |
| Pop-ups | Never hook `StaticPopup_Show`, never hide `StaticPopup1`–`4` (Blizzard uses them for confirmations such as binding an item). If a future target shows its nag through its own `StaticPopupDialogs` entry, quiet the code that calls it (`method`), not the pop-up |
| Combat | Applying rules is plain table changes, allowed in combat, so no rule waits for combat to end; nothing calls a protected function |
| `hooksecurefunc` versus replacement | `hooksecurefunc` runs after the original and cannot stop it, so it cannot quiet a nag; use it only to notice new chat windows and for `postHookHide`. Quieting needs replacement, which is safe on other addons' tables and on chat windows as above |
| A replaced function that later gains other work | Each rule records what the function did when reviewed (`reviewed`); the maintenance step below catches changes |

### When targets change

* **Shape check:** before applying, the rule resolves its path and checks the type (`expect`). If the path is gone or holds the wrong type, the rule does nothing and is marked "does not fit". The nag may then show; nothing breaks.
* **Version check:** the addon reads the target's version (`C_AddOns.GetAddOnMetadata(name, "Version")`). A version newer than any in `reviewed` still gets the rule if the shape check passes, but is marked "not reviewed for this version" in the report.
* **Where problems show:** only in `/nagblocker status`, the settings page and the log, never as unprompted chat lines. The report lists, per target: version, rule kind, status (active, not reviewed for this version, does not fit, failed, switched off) and lines hidden this session.

### Settings

Saved in the addon's own saved variables, per account.

| Setting | Default |
|---|---|
| One switch per target | On for every tested "update available" rule; off for untested ones |
| Keep the log between sessions | Off; the log holds the last 50 lines in memory |

## Targets so far

From a survey of 63 popular Classic addons (Wowhead's Classic addon guides, latest CurseForge releases) and the 54 installed addons. Function names were checked against the downloaded sources and the installed copies. "Forever release" means the addon's newest file declares interface 16001; an addon without one loads in Forever only when the player ticks "Load out of date AddOns", so its rule waits.

| Target | Version read | Forever release | Kind | Reaches | Notes |
|---|---|---|---|---|---|
| GearQuest Forever | 1.4.8 (installed) | Yes | `method` | `GearQuest:NoteNewerVersion` (inside GearQuest's code the table is the private name `GQ`; other addons see it as the global `GearQuest`, `Core.lua` line 11) | Function only prints once per session. Alternative `flag`: `GearQuest.versionWarned = true` (not saved) |
| GatherLite | 8.5.4 (installed) | Yes | `method` | `GatherLite:VersionCheck` | Called by name through AceComm, so replacement works. Besides printing, the function decodes the message, writes a debug line and sets `GatherLite.NewVersionExists`; none of that is needed; do **not** use that flag instead, because `SendVersionCheck` stops sending your version once it is true |
| Questie | 12.20.0 (installed) | Yes | `printerWrap` | `Questie:Print`; text from Questie's `l10n` | The check is private (file-local `suggestUpdate` in `QuestieComms.lua`). It prints four lines (`QuestieComms.lua` lines 700–705): "A Major patch for Questie exists!" with "Please update as soon as possible!", or "You have an outdated version of Questie!" with "Please consider updating!". Match each as a whole sentence. `Questie.Error` also prints through `Questie:Print`, so a shared fragment such as "Please update" would hide the incompatible-version error (line 722); never match fragments. Build the patterns after Questie sets its language (see "Languages") |
| Forever Dungeon Journal | 3.0.9 (installed) | Yes | `printerWrap` | `ForeverDungeonJournal_NS.ChatLine`; text `UPDATE_AVAILABLE` | `Notify` is file-local, but the namespace is global and `ChatLine` is looked up each call. Also prints at login from its saved "newest seen" version |
| Deadly Boss Mods | 12.1.30 (installed) | Yes | `chatPattern` | `DBM_CORE_L.UPDATEREMINDER_HEADER` and `_SUBMODULE` | Private `HandleVersion` in `DBM-Core/modules/AddonComms.lua`, printing through a captured local `AddMsg`. Repeats the header whenever its options open or a boss module loads. Match whole lines after DBM's `<DBM>` prefix, and check the exclusion list first: in German, the header's first sentence is also the start of `OUT_OF_DATE_NAG` (the after-wipe "known bug" warning), so a partial match would hide it |
| Details! | 2026-12-10 build 15472 | Yes | `tableEntry` | `Details.network.Update_VersionReceived` and its copy in `Details.network.functions` (key `"CV"`; find by identity, not key) | Shows both a chat line and an "Update Available!" bar in the Details window; the rule removes both. Details' own "no alerts" option silences other alerts too and is a saved setting, so the addon does not use it |
| Gargul | 8.1.6 | Yes | `method` | `Gargul.Version:notifyOfLatestVersion` | `_G.Gargul` is public by design. Leave `notBackwardsCompatibleNotice` alone ("stopped working") |
| Nova Instance Tracker | 2.38 | Yes | `method` | `NIT:versionCheck` (global AceAddon `NIT`) | Also sets `NIT.latestRemoteVersion`, which nothing else reads |
| Nova World Buffs | 3.51 | Yes | `chatPattern` | AceLocale `NovaWorldBuffs`, key `versionOutOfDate` | Its table is private (`local addonName, NWB = ...`, not an AceAddon). The scan marked it reachable; it is not. Its layer window also shows "Out of date version"; left alone |
| BigWigs | v431.1 | Yes (has `Init_Camelot.lua`) | `chatPattern` | `BigWigsAPI:GetLocale("BigWigs")` | Private `printOutOfDate` in `Loader.lua`. At 3+ releases behind it also shows a pop-up and a raid warning; the addon removes only the chat line (the pop-up frame has no name to reach) |
| Spy | 1.3.8 | No (11509 only) | `flag` | `Spy.UpgradeMessageSent = true` | Not saved; reset to `false` when Spy loads, so set it after |
| OmniBar | v34 | No (11507) | `method` | `OmniBar:ReceiveVersion` | Registered by name, so looked up each call |
| Cell | r274 | No (11508) | `printerWrap` | `Cell.funcs.Print` | The check is an unnamed callback; the throttle `CellDB.lastVersionCheck` is a saved setting, not touched |
| AtlasLoot Classic | v3.2.0 | No (11404) | `method` | `AtlasLoot.IsAddonUpdateAviable` (sic) returns `false` | Shows a "New version available!" label in its own title bar; `GUI.RefreshVersionUpdate` then hides it |

### Forever survey: the 400 most popular Forever addons

On 2026-12-16 the 400 most popular addons on CurseForge's Forever listing (sorted by popularity, 8 pages of 50) were downloaded, newest Forever file each, and scanned with the scan script (`STRICT=1 COMM=1`: nag wording in files that send or receive addon messages). 52 packs over 40 MB were set aside: 30 voice-over or audio packs, 3 already installed and scanned above, and 3 more over 300 MB (Curator, Wayfarer Stories, CatQuest Books); the other 16 were downloaded with a 300 MB limit and scanned. The scan reads text and can miss a nag worded unusually; reachability below was checked by reading how each table is defined, not the whole function, so every new rule is **untested** and its function must be read before it is written.

Forever addons with an "update available" nag that a rule can reach (new targets; all off by default):

| Target | Reaches | Kind to try | Note |
|---|---|---|---|
| Azeroth Pilot Reloaded (APR) | `APR.versionCheck:CheckKnownVersion` | `method` | Global `APR`. `CheckInterfaceVersion` warns that the game's interface version changed; decide its group before hiding it |
| AtlasLoot Continued | `AtlasLoot.UpdateCheckFrameOnEvent` | `method` or `printerWrap` on `AtlasLoot:Print` | An event handler, so it may do more than print |
| DandersFrames | `DandersFrames.VersionCheck:ShowNag` | `method` | `_G.DandersFrames = DF`. Also has an "Update available" entry in its attention list |
| DeathNotificationLib (used by Deathlog and others) | `DeathNotificationLib.Internal.notifyNewerVersion` | `method` | A library: one rule covers every addon that bundles it |
| VersionCheck-1.0 library (bundled in Guild Roster, LibAceGUIWidgets, Recount) | `LibStub("VersionCheck-1.0"):ShowUpdatePopup` | `method` | A pop-up, not a chat line. One rule covers every addon that bundles it |
| Guild Roster Manager | `GRM.VersionCheck` | `method` | Also tracks other members' versions for its roster window; leave that |
| Hunter's Field Guide | `HuntersFieldGuide:UpdateNotice` | `method` | `_G.HuntersFieldGuide = PD` |
| NKThreat | `NKThreat:CHAT_MSG_ADDON` | `printerWrap` | `_G.NKThreat`. The nag is inside its addon-message handler, which must keep running, so filter the print, not the handler |
| RXP Guides | `RXPGuides.comms:HandleAnnounce` (AceAddon) | `printerWrap` on `PrettyPrint` | The handler does other work |
| Decursive | `DecursiveRootTable.Dcr` (`D:OnCommReceived`, `D:VersionWarnings`) | to check | `VersionWarnings` also covers expired test versions, which may be "stopped working" |
| Spy (Forever version) | `Spy.UpgradeMessageSent = true` | `flag` | Spy now has a Forever release |

Forever addons with a nag that no rule can reach (private tables), so only the chat filter (`chatPattern`) works: Achievements, Books on Map Forever, ClassicUI Forever, FlowUp, Follow The Arrow (a pop-up), ForeverCompanion, Gearscore Forever, iSealTwist, Mount Route Planner, Olympus, OneForAll, Overlord, Polestar, Posty Forever, Profession Shopping List, ProfPlanner, BetterMaps, DaylightUI, Dungeon Master, HandyNotes Map Notes, All The Things. Three already have their own switch to turn the notice off (Mastercraft, ForeverForge, HandyNotes Rares & Treasures Forever); the addon's description can point to those instead of adding a rule.

Still unclear (read before deciding): GSE (`performVersionCheck` may be about imported sequences, not the addon), ThreatClassic2 (`TC2:OnCommReceived`), RCLootCouncil (its `VersionCheck` module prints outdated warnings; RCLootCouncil is a loot-council tool where an outdated version can break voting, so some lines may be "stopped working").

Not nags (found by the scan, left alone): import warnings that a string came from a newer version (Plater, TellMeWhen, WeakAuras), Blackthorne's saved-data migration warning, EllesmereUI's notice that its own modules are mismatched (a "stopped working" case), and version lists in raid tools (Northern Sky, Gargul's version window).

### Tested and untested rules

Version 1 covers every target found in the surveys, not only the installed ones. A rule is written only after its target's function has been read in full; the survey tables are candidates until then, and a candidate whose function turns out to do other needed work, or whose nag is really "stopped working", gets no rule. The player can test only the addons installed on this machine, so only their rules are on by default. Every other rule is written and reviewed against the target's code, but ships switched off; a user who has that target turns it on in the settings page. The CurseForge description lists which rules are untested, and invites users to report back so a rule can be marked tested and switched on by default in a later release.

| Target | Tested (installed here) | Default |
|---|---|---|
| GearQuest Forever | Yes | On |
| GatherLite | Yes | On |
| Questie | Yes | On |
| Forever Dungeon Journal | Yes | On |
| Deadly Boss Mods | Yes | On |
| Every other target in the table above | No | Off |

A rule becomes tested when the player installs the target and the checks in "Testing" pass; then `tested = true` and the CurseForge list are updated together. The `/nagblocker` report and settings page mark untested rules, so a user knows which ones they are trying.

### Differences from the first survey notes

* **GearQuest:** the table other addons can reach is `GearQuest`, not `GQ` (a private name inside its own files); found in review.

* **Questie, Cell and Forever Dungeon Journal** were listed as needing the chat filter; each prints through a function that is reachable (`printerWrap`), which is safer.
* **DBM:** blanking its translated strings does not work. DBM runs `L.UPDATEREMINDER_HEADER:match("\n(.*)"):format(...)`; with a blank string `match` returns nothing and DBM's version handler stops with a Lua error. The addon reads translation tables only to build match patterns and never writes to them.
* **GatherLite:** its flag cannot be used (it stops your own version pings); replace the function.
* **Nova World Buffs:** not reachable, despite the scan's guess.
* **AtlasLoot:** reachable by `method`, no frame hiding needed.
* Spy, OmniBar, Cell and AtlasLoot have no Forever release at the versions read.

## Alternatives considered and rejected

| Alternative | Why not |
|---|---|
| Keep editing the targets' files (today's `patches`) | Works only on this machine, must be re-applied after every update, and an anchor line that moves breaks it |
| `ChatFrame_AddMessageEventFilter` alone | Covers only `CHAT_MSG_*` events; addon nags raise none |
| Depend on Global Ignore List and add filters to it | Its filtering (installed copy, `GlobalIgnoreList.lua` around lines 2150–2185) is only `ChatFrame_AddMessageEventFilter` on `CHAT_MSG_*` events (say, whisper, channel, system, guild and so on), so it never sees addon nags. A hard dependency would also make every user install an ignore-list addon |
| Replace the global `print` | Affects every addon, misses addons that saved their own copy of `print` before ours loaded (BigWigs does), and misses DBM and Spy, which call `AddMessage` directly |
| Change targets' saved settings (Details "no alerts", Cell, Nova timestamps) | Writes other addons' saves; persists after uninstall; some settings hide more than the nag |
| Block or unregister version-check addon messages | Breaks features that share those channels and stops others learning they are behind |

## Testing

After any change, the player tests in game before anything else is done with it.

Version checks need another player with a newer copy, which cannot be arranged on demand. So tests come in two parts, run with `/nagblocker test`, built into the addon:

1. **Trigger tests, for reachable targets:** call the target's own handler with a made-up higher version, once with the rule on (expect silence and one log entry) and once with it off (expect the nag, proving the test reaches it). Examples: `Gargul.Version:checkIfNewerRelease("99.0.0")`; `NIT:versionCheck(9999)`; `GearQuest:OnVersionMessage("99.0.0", "Someone")`; `Details.network.functions["CV"]("Someone", "Realm", nil, 999999)` (the rule replaces this entry too). With the rule off, some targets record "warned at" times in their own saves, exactly as a real nag would.
2. **Pattern tests, for `printerWrap` and `chatPattern`:** build the nag line from the target's own translated string, as the target would (for DBM, both the two-line and one-message forms), and send it to the target's print function or to `DEFAULT_CHAT_FRAME:AddMessage` and to a second chat window. Expect it hidden. Then send each "stopped working" and "known bug" string the same way and expect it shown, and a guild-style line with a player link containing the same words and expect it shown.
3. **Never** send fake version numbers over addon messages, on any channel: other players' addons would believe they are out of date.
4. **Status checks:** load with a target missing, with a target's function renamed (simulated in the test addon by removing it before our rule runs) and confirm "does not fit" in the report and no Lua error; `/reload` and confirm rules re-apply; open DBM's options and load a boss module to confirm repeated headers stay hidden.
5. **Real use:** play a few days in guild and groups with `/nagblocker log` open now and then; anything that should have been hidden and was not becomes a new rule.

## Distribution and licence

* The addon's files at the top of this repository (packaged as the `NagBlocker` folder), TOC `## Interface: 16001`, its own saved variables, no libraries required (plain Lua; the Ace and AceLocale lookups use `LibStub` only if present).
* Release on CurseForge under GPLv3, like Attack Table and Dvorak Forever. It copies no code from targets. Rules hold only names of functions and fields; nag text is read from the targets' own translation tables at run time, and the few fallback phrases are our own short wording. A target's licence would matter only if code were copied, which it is not.
* The CurseForge description says plainly what it hides and that it never hides "stopped working" messages, and suggests players still update regularly. It lists the tested targets (on by default) and the untested ones (off by default, turned on in the settings page), and asks users to report whether an untested rule works.
* Worth trying in parallel: ask target authors for an option to turn off their update notices; a rule can be retired once a target has one.
* Once it works, the author's own local edits to GearQuest Forever, GatherLite and Questie are removed in favour of the addon.

## Keeping the rules current

The survey used two temporary scripts kept outside this repository: one downloads each CurseForge project's newest Forever file and unpacks it, the other scans addon folders for nag wording, optionally only in files that send or receive addon messages. Both read files as data and never run addon code; each download gets its own fresh folder.

1. Download the latest Forever releases of the addons in the survey list (as data, in a fresh folder per download) and the installed set, and run the scan.
2. For each hit: decide the group (update, known bug, stopped working), find the nearest reachable kind, and add or update the rule with `reviewed`.
3. Improve the scan so it answers more of this by itself:
   * Recognise private tables (`local _, X = ...` that is never made global or an AceAddon); it marked Nova World Buffs reachable.
   * Report which function prints the nag and whether that function is reachable (to find `printerWrap` cases).
   * Hash the body of each function a rule replaces and compare with the hash stored at the last review, so a target that adds other work to a replaced function is flagged before release.
4. Run it when the player asks, and before each release of the addon.

## Open questions

| Question | How to settle it |
|---|---|
| Does `setprinthandler` (the game function behind `print()`) exist in the Forever client? It would catch every `print()` nag without wrapping chat windows | Test in game with `/dump setprinthandler`; it still would not catch DBM or other direct `AddMessage` calls |
| How do Chattynator and similar chat addons capture lines, and does wrapping again at login keep ours outermost? | Read their source as data; test with one installed |
| BigWigs' pop-up and raid warning at 3+ releases behind | Accept as is, or ask BigWigs for an option |

## As built (version 0.1.0)

Where the build differs from or adds to the design above:

* **Private translations: every language at once.** For targets whose translations other addons cannot read, `dev/gen_texts.py` collects every translation of the nag from the target's files, and the rule matches any of them, whatever language the game runs in. Matching another language's version of the same nag hides nothing else, and it avoids guessing which language block a line belongs to, which failed for some layouts (Overlord marks its blocks with its own helper functions).
* **Language test, offline.** `dev/export_fixtures.py` exports about 250,000 messages: every string each text-rule target defines, in every language it ships. `tests/run.lua` loads NagBlocker's own files under Lua 5.1 with stand-ins for the game, and checks for each rule and language that every nag is hidden and no other message is. It also checks the engine (function and table-entry replacement, flags, printer wrapping, the chat filter's player-link, non-text and error paths, re-wrapping). A deliberately loosened DBM rule fails it on the German, English, French and Russian collisions, so the test catches the problem the review found.
* **Flags preferred where they exist.** Several targets keep an in-memory "already warned" field: Spy, DandersFrames (`VersionCheck.hasNagged`), Guild Roster Manager (`GRM_G.VersionChecked`), Hunter's Field Guide (`updateNoticed`), RestedXP Guides (`comms.state.updateFound`). Setting it is language-independent and leaves the target's version sending alone.
* **Chattynator.** It learns which addon printed a line from the call stack of its post-hook on `DEFAULT_CHAT_FRAME:AddMessage`; a wrapper outside that hook would make every addon line look as if NagBlocker printed it. With Chattynator loaded, NagBlocker adds a filter to each of its windows and tabs through `Chattynator.API.AddFilter` and does not wrap chat windows.
* **Settings page:** Config and Log tabs. Config: one alphabetical list of addons, each ticked or not by default; no master switch (the game's AddOns list does that) and no chat-filter switch (the filter runs only while a rule that needs it is ticked).
* **Counting what was hidden:** text rules log each hidden line. Function rules log "update notice" when the function they replaced is one the target calls only for a newer version (GearQuest, Gargul, VersionCheck-1.0) or when the target's own comparison says it is newer (Details). Rules that only set an "already warned" switch never see a notice, so the Log shows them as active without a count. GatherLite became a printer rule (its version check runs unchanged; only its notice line is dropped) so its notices are counted.
* **Settings apply after `/reload`.** A replaced function cannot always be put back safely while its addon runs, so switches take effect on the next load.
* **Excluded after reading the code:** Olympus (its "new version" message says Olympus is off until you accept it, a "stopped working" message), Decursive (mixes new-version and expired-test-version notices), RCLootCouncil (an outdated version can break voting), Polestar (a party member's guides may differ), ForeverForge (its chat notice is off by default), All The Things (not yet reviewed), HandyNotes Map Notes (its version check is not loaded in Forever), and the Mount Route Planner reply to `/mrp update` (the player asked for it).
* **In-game test:** built into the addon as `/nagblocker test` (no separate test addon to publish), for the five tested targets, including "must stay visible" cases (Questie's incompatible-version error, DBM's known-bug warning, a player's line quoting a nag).
