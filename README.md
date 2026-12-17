# NagBlocker

<p align="center"><img src="media/logo.png" alt="NagBlocker logo" width="200"></p>

A World of Warcraft addon for **WoW Forever** that hides other addons' "a newer version is available, please update" messages.

It never hides messages saying an addon has **stopped working**, such as Deadly Boss Mods turning itself off or Questie's "incompatible version" error. It also leaves Deadly Boss Mods' "this fight has known bugs in your version" warning alone. Please still update your addons regularly.

## How it works

For each addon it knows, NagBlocker uses the gentlest way that reaches that addon's notice:

- sets the addon's own "already warned" switch, in memory only
- replaces the addon function whose only job is the notice
- filters the addon's own print function, so only that addon's lines are checked
- as a last resort, filters chat windows, matching whole messages only and never lines from players

It reads each notice's text from the addon's own translations, so it works in every language the addon supports. It never writes to other addons' settings and never sends anything to other players.

## Commands

- `/nagblocker` opens the settings (also under Options → AddOns → NagBlocker): a Config tab with a switch per addon (changes take effect after `/reload`) and a Log tab with the addons it is handling and what it hid this session.
- `/nagblocker status` lists the ticked addons you have loaded, and whether each rule is active.
- `/nagblocker log` shows what it hid this session.
- `/nagblocker test` checks the tested addons: it runs each one's own update-notice code with a made-up newer version, on your computer only, and reports whether the notice was hidden.

## Supported addons

**Tested, on by default:** Deadly Boss Mods, Forever Dungeon Journal, GatherLite, GearQuest Forever, Questie.

**Untested, off by default:** written from each addon's code but not yet tried in game. Turn them on in the settings, and please report whether they work:

Achievements, AtlasLoot (Classic and Continued), Azeroth Pilot Reloaded, BetterMaps, BigWigs, Books on Map Forever, ClassicUI Forever, DandersFrames, DaylightUI, DeathNotificationLib (in Deathlog and others), Details!, Dungeon Master, FlowUp, ForeverCompanion, Gargul, Gearscore Forever, GSE, Guild Roster Manager, HandyNotes: Rares & Treasures Forever, Hunter's Field Guide, iSealTwist, Mastercraft, Mount Route Planner, NKThreat, Nova Instance Tracker, Nova World Buffs, OneForAll, Overlord, Posty Forever, Profession Shopping List, ProfPlanner, RestedXP Guides, Spy, ThreatClassic2, VersionCheck-1.0 (in Guild Roster, Recount and others).

**Not included, and why:**

| Addon | Reason |
|---|---|
| Olympus | Its "new version" message says Olympus is off until you accept the update: a "stopped working" message |
| Decursive | Its warnings mix new-version notices with notices that a test version has expired and error reports are off; not yet separated |
| RCLootCouncil | An outdated version can break loot voting, so its warnings matter |
| Polestar | Says a party member's guides may differ from yours: useful in a group |
| ForeverForge | Its chat notice is off by default; the header dot is its own setting |
| All The Things | Builds its notice from several pieces; not yet reviewed |

## Chat addons

With Chattynator, NagBlocker uses Chattynator's own filter interface and leaves the chat windows alone. Other chat replacements are untested.

## For developers

- `dev/gen_texts.py` rebuilds `Texts.lua` (notice texts of addons whose translations are private) from the target addons' translation files, read as data.
- `dev/export_fixtures.py` exports every message the target addons can print, in every language; `tests/run.lua` (Lua 5.1) then checks that NagBlocker hides each notice and none of the other messages: `lua5.1 tests/run.lua fixtures.lua`.

- `docs/design.md` is the design.

## License

GPLv3. See `LICENSE`.
