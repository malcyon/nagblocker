"""Export every message each text-rule target can print, per language, for tests/run.lua.

Reads the targets' translation files as text (never runs them) and writes a Lua table:
  return { [rule id] = { [locale] = { [key] = text, ... }, ... }, ... }
tests/run.lua checks, for every language, that NagBlocker hides each nag and none of the target's
other messages.

Usage: python3 -I dev/export_fixtures.py OUT.lua ADDONS_ROOT...
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_texts import SPECS, find_addon  # noqa: E402
from lualocale import lua_str, read_addon  # noqa: E402

# Text rules that read translations at run time: rule id -> (folder, subfolder with the translations)
RUNTIME = {
    "dbm": ("DBM-Core", None),
    "bigwigs": ("BigWigs", "Locales"),
    "questie": ("Questie", "Localization"),
    "foreverdungeonjournal": ("ForeverDungeonJournal", "Localization"),
    "novaworldbuffs": ("NovaWorldBuffs", None),
    "atlasloot-chat": ("AtlasLootContinued", None),
}


def main():
    out_path, roots = Path(sys.argv[1]), [Path(a) for a in sys.argv[2:]]
    targets = {rid: (folder, None) for rid, (folder, _) in SPECS.items()}
    targets.update(RUNTIME)
    lines = ["return {"]
    for rid, (folder, sub) in targets.items():
        files = find_addon(roots, folder)
        if not files:
            print(f"{rid}: {folder} not found", file=sys.stderr)
            continue
        if sub:
            files = [f for f in files if f"/{sub}/" in f.as_posix()]
        table = read_addon(files)
        table.pop("*", None)
        lines.append(f'  [{lua_str(rid)}] = {{')
        for loc, kv in sorted(table.items()):
            lines.append(f"    {loc} = {{")
            for k, v in kv.items():
                lines.append(f"      [{lua_str(k)}] = {lua_str(v)},")
            lines.append("    },")
        lines.append("  },")
        print(f"{rid}: {len(table)} languages, {sum(len(v) for v in table.values())} strings", file=sys.stderr)
    lines.append("}")
    out_path.write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
