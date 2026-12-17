"""Read addon translation files as text (never runs them): every string each language assigns to a key.

Handles the layouts seen in the targets:
  L["key"] = "text"          L.key = "text"          key = "text" (inside a table)
  ["English text"] = true    (the key is the English text)
  ["English"] = { ["enUS"] = true, ["deDE"] = "..." }   (Questie)
  values joined with '..', including L.OTHER_KEY references (DBM), and Msg("text") helpers
The language comes from the file name (deDE.lua, Locales_ptBR.lua, DBM's localization.de.lua),
or else from the nearest block header above the line (T.deDE = {, == "deDE", NewLocale(.., "deDE").
"""
import re
from pathlib import Path

LOCALES = ["enUS", "enGB", "deDE", "frFR", "esES", "esMX", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW"]
CODES = "|".join(LOCALES)
LOC_RE = re.compile(r"(?<![A-Za-z])(" + CODES + r")(?![A-Za-z])")
DBM_SHORT = {"en": "enUS", "de": "deDE", "fr": "frFR", "es": "esES", "mx": "esMX", "it": "itIT", "br": "ptBR",
             "ru": "ruRU", "kr": "koKR", "cn": "zhCN", "tw": "zhTW"}
HEAD_RE = re.compile(r'(?:\.|\[["\'])(' + CODES + r')["\']?\]?\s*=\s*\{|==\s*["\'](' + CODES + r')["\']|NewLocale\([^)]*["\'](' + CODES + r')["\']')
STR = re.compile(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'|\[(=*)\[(.*?)\]\3\]', re.S)
REF = re.compile(r'L(?:\.(\w+)|\[\s*"([^"]+)"\s*\])')
ASSIGN = re.compile(r'(?:\bL\.(\w+)|\bL\[\s*"((?:[^"\\]|\\.)*)"\s*\]|\[\s*"((?:[^"\\]|\\.)*)"\s*\]|^[ \t]*(\w+))\s*=\s*(?!=)', re.M)


def unescape(s):
    """Lua escapes to text. Decimal escapes are bytes (UTF-8 is often written as \\195\\188)."""
    out, i = bytearray(), 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            if n.isdigit():
                m = re.match(r"\d{1,3}", s[i + 1:])
                out.append(int(m.group()))
                i += 1 + len(m.group())
                continue
            out += {"n": "\n", "t": "\t", "\\": "\\", '"': '"', "'": "'", "r": "\r"}.get(n, n).encode()
            i += 2
            continue
        out += c.encode()
        i += 1
    return out.decode("utf-8", errors="replace")


def parse_value(text, resolve=None):
    """The value of a Lua expression made of string literals (and L.KEY references when resolve is
    given) joined by '..'; True for `true`; '{' for a table opener; else None."""
    text = text.lstrip()
    if text.startswith("true"):
        return True
    if text.startswith("{"):
        return "{"
    wrapped = re.match(r"[A-Za-z_][\w.:]*\(\s*", text)
    if wrapped and not REF.match(text):
        text = text[wrapped.end():]
    parts, pos = [], 0
    while True:
        m = STR.match(text, pos)
        if m:
            parts.append(unescape(m.group(1) if m.group(1) is not None else m.group(2) if m.group(2) is not None else m.group(4)))
            pos = m.end()
        else:
            r = REF.match(text, pos)
            if not (r and resolve):
                return None
            v = resolve(r.group(1) or r.group(2))
            if not isinstance(v, str):
                return None
            parts.append(v)
            pos = r.end()
        rest = text[pos:].lstrip()
        if rest.startswith(".."):
            pos = len(text) - len(rest) + 2
            while pos < len(text) and text[pos].isspace():
                pos += 1
            continue
        same_line = text[pos:].split("\n", 1)[0].strip()
        if wrapped and same_line.startswith(")"):
            same_line = same_line[1:].strip()
        return "".join(parts) if not same_line or same_line[0] in ",;-)}" else None


def file_locale(path):
    name = path.name.replace("\\", "/").split("/")[-1]
    m = LOC_RE.search(name) or LOC_RE.search(path.parent.name)
    if m:
        return m.group(1)
    d = re.match(r"localization\.(\w\w)\.lua$", name)
    return DBM_SHORT.get(d.group(1)) if d else None


def read_file(path, table):
    """Add every key/value the file assigns to table[locale][key]."""
    raw = path.read_text(errors="replace")
    fixed = file_locale(path)
    heads = [(m.start(), next(x for x in m.groups() if x)) for m in HEAD_RE.finditer(raw)]
    opener = None  # Questie-style: ["English"] = {
    for m in ASSIGN.finditer(raw):
        line_start = raw.rfind("\n", 0, m.start()) + 1
        if raw[line_start:m.start()].lstrip().startswith("--"):
            continue
        key = m.group(1) or (unescape(m.group(2)) if m.group(2) is not None else None) \
            or (unescape(m.group(3)) if m.group(3) is not None else None) or m.group(4)
        if not key or key in ("local", "return", "if", "then", "else", "end", "for", "function"):
            continue
        if key in LOCALES and m.group(4) is None and opener:
            loc, realkey = key, opener
        else:
            loc = fixed
            if not loc:
                before = [h for p, h in heads if p < m.start()]
                loc = before[-1] if before else "enUS"
            realkey = key

        def resolve(k, loc=loc):
            return table.get(loc, {}).get(k, table.get("enUS", {}).get(k))
        val = parse_value(raw[m.end():m.end() + 4000], resolve)
        if val == "{":
            opener = key
            continue
        if val is None:
            continue
        if val is True:
            val = realkey
        table.setdefault(loc, {}).setdefault(realkey, val)
        every = table.setdefault("*", {}).setdefault(realkey, [])
        if val not in every:
            every.append(val)


def lua_files(folder):
    """Lua files of an addon folder, or of 'folder\\...' files from zips made on Windows."""
    folder = Path(folder)
    if folder.is_dir():
        return [f for f in sorted(folder.rglob("*.lua")) if not re.search(r"/libs?/", f.as_posix().lower())]
    flat = sorted(f for f in folder.parent.glob(folder.name + "\\*.lua") if "\\libs" not in f.name.lower())
    return flat


def read_addon(files):
    table = {}
    # English first, so other languages can resolve references to English keys.
    for f in sorted(files, key=lambda f: 0 if file_locale(f) in (None, "enUS") else 1):
        read_file(f, table)
    return table


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r") + '"'
