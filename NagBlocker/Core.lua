-- NagBlocker: hides other addons' "a newer version is available" notices.
-- Rules live in Rules.lua; this file applies them. Nothing here writes to another addon's saved
-- variables, sends addon messages, or touches secure frames.
local ADDON, NB = ...
_G.NagBlocker = NB

NB.rules, NB.byId = {}, {}
NB.status = {}      -- id -> { state = "active" | "waiting" | "does not fit" | "failed" | "off", hidden = n, note = text }
NB.log = {}         -- newest last, at most LOG_MAX entries, this session only
local LOG_MAX = 50

local defaults = { rules = {} }

---------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------

function NB:Rule(rule)
    assert(rule.id and rule.kind and rule.name, "rule needs id, kind, name")
    self.rules[#self.rules + 1] = rule
    self.byId[rule.id] = rule
    self.status[rule.id] = { state = "waiting", hidden = 0 }
end

function NB:IsOn(rule)
    local db = NagBlockerDB
    if not db then return false end
    local owner = rule.sharesSwitch and self.byId[rule.sharesSwitch] or rule
    local choice = db.rules[owner.id]
    if choice == nil then return owner.tested == true end
    return choice
end

local function setStatus(rule, state, note)
    local st = NB.status[rule.id]
    st.state, st.note = state, note
end

-- A path is a list: first a global name, "ace:Name" (an AceAddon) or "lib:Name" (a LibStub library),
-- then field names. Returns the table holding the last field, the last field's name, and its value.
local function root(first)
    local kind, name = first:match("^(%a+):(.+)$")
    if kind == "ace" then
        local ace = LibStub and LibStub("AceAddon-3.0", true)
        return ace and ace:GetAddon(name, true)
    elseif kind == "lib" then
        return LibStub and LibStub(name, true)
    end
    return _G[first]
end

function NB.Resolve(path)
    local t = root(path[1])
    if #path == 1 then return nil, nil, t end
    for i = 2, #path - 1 do
        if type(t) ~= "table" then return nil end
        t = rawget(t, path[i]) or t[path[i]]
    end
    if type(t) ~= "table" then return nil end
    local key = path[#path]
    return t, key, t[key]
end

---------------------------------------------------------------------------
-- Text: normalising lines and building whole-message patterns
---------------------------------------------------------------------------

-- Strip colour codes, textures, atlas icons and hyperlink wrappers; collapse spaces.
function NB.Normalize(s)
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    s = s:gsub("|H.-|h(.-)|h", "%1")
    s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    return s
end

local MAGIC = "([%^%$%(%)%.%[%]%*%+%-%?%%])"
local function escape(s) return (s:gsub(MAGIC, "%%%1")) end

-- Placeholders used when a target's translation is a function (we call it with these as arguments).
NB.SENTINELS = { "\1", "\2", "\3", "\4", "\5" }

-- Split a template into literal pieces. A template is either a format string (%s, %d, %1$s ...)
-- or text produced with NB.SENTINELS in place of the variable parts.
local function pieces(template)
    local t = NB.Normalize(template)
    t = t:gsub("%%%%", "\6")                                        -- a literal percent sign
    t = t:gsub("%%%d*%$?[-+ #0]*%d*%.?%d*[sdiufgxXcq]", "\1")       -- %s, %d, %1$s, %.1f ...
    t = t:gsub("[\2-\5]", "\1")                                     -- placeholders from NB.SENTINELS
    local out = {}
    for chunk in (t .. "\1"):gmatch("(.-)\1") do out[#out + 1] = (chunk:gsub("\6", "%%")) end
    return out
end

-- Returns pattern, longest literal piece (for a cheap plain-text test first).
function NB.BuildPattern(template, prefix, suffix)
    local parts, longest = pieces(template), ""
    local esc = {}
    for i, p in ipairs(parts) do
        esc[i] = escape(p)
        if #p > #longest then longest = p end
    end
    local body = table.concat(esc, ".-")
    return "^" .. (prefix or "") .. body .. (suffix or "") .. "$", longest
end

-- A rule's texts and exclusions are built once per session, after login (some targets choose their
-- language late), and again if they were built before login.
local builtAfterLogin = {}
local function compiled(rule)
    local c = rule._compiled
    if c and (builtAfterLogin[rule.id] or not IsLoggedIn()) then return c end
    c = { nags = {}, excludes = {} }
    local ok, texts, excludes = pcall(rule.texts, rule)
    if ok and type(texts) == "table" then
        for _, tpl in ipairs(texts) do
            if type(tpl) == "string" and #NB.Normalize(tpl) >= 8 then
                local pat, lit = NB.BuildPattern(tpl, rule.prefix, rule.suffix)
                c.nags[#c.nags + 1] = { pat = pat, lit = lit }
            end
        end
        for _, tpl in ipairs(excludes or {}) do
            if type(tpl) == "string" and tpl ~= "" then
                c.excludes[#c.excludes + 1] = { pat = NB.BuildPattern(tpl, ".-", ".-") }
            end
        end
    end
    rule._compiled = c
    builtAfterLogin[rule.id] = IsLoggedIn() and true or nil
    if #c.nags == 0 then setStatus(rule, "does not fit", "its message text could not be read") end
    return c
end

-- True if the (already normalised) line is this rule's nag and not one of its exclusions.
function NB.Matches(rule, line)
    local c = compiled(rule)
    local hit = false
    for _, n in ipairs(c.nags) do
        if (n.lit == "" or line:find(n.lit, 1, true)) and line:find(n.pat) then hit = true break end
    end
    if not hit then return false end
    for _, e in ipairs(c.excludes) do
        if line:find(e.pat) then return false end
    end
    return true
end

function NB:Record(rule, line)
    local st = self.status[rule.id]
    st.hidden = st.hidden + 1
    self.log[#self.log + 1] = { time = date("%H:%M:%S"), id = rule.id, text = line }
    if #self.log > LOG_MAX then table.remove(self.log, 1) end
    if self.OnRecord then pcall(self.OnRecord) end
end

---------------------------------------------------------------------------
-- Applying rules
---------------------------------------------------------------------------

local appliers = {}
local originals = {}   -- rule id -> original function, for "is our replacement still in place" checks
local ours = {}        -- rule id -> our replacement

local function noop() end

appliers.flag = function(rule)
    for _, f in ipairs(rule.flags) do
        local t, k = NB.Resolve(f.path)
        if not t then return false, "the field it sets is missing" end
        if f.expect and type(t[k]) ~= f.expect then return false, "the field has changed type" end
        t[k] = f.value
    end
    return true
end

appliers.method = function(rule)
    local any = false
    for _, m in ipairs(rule.methods) do
        local t, k, fn = NB.Resolve(m.path)
        if t and type(fn) == "function" then
            local key = rule.id .. ":" .. table.concat(m.path, ".")
            if fn ~= ours[key] then
                originals[key] = fn
                local ret, counts = m.returns, m.counts
                local repl
                if counts then
                    -- Record a hidden notice when the target would have shown one.
                    repl = function(...)
                        local ok, yes = true, counts
                        if type(counts) == "function" then ok, yes = pcall(counts, ...) end
                        if ok and yes then
                            local version
                            for i = 1, select("#", ...) do
                                local v = select(i, ...)
                                if type(v) == "string" and v:find("%d") and #v < 40 then version = v break end
                            end
                            NB:Record(rule, "update notice" .. (version and (" (" .. version .. ")") or ""))
                        end
                        return ret
                    end
                else
                    repl = ret == nil and noop or function() return ret end
                end
                ours[key] = repl
                t[k] = repl
                -- Also replace copies of the original kept in dispatch tables.
                for _, tp in ipairs(m.alsoIn or {}) do
                    local _, _, tbl = NB.Resolve(tp)
                    if type(tbl) == "table" then
                        for ek, ev in pairs(tbl) do
                            if ev == fn then tbl[ek] = repl end
                        end
                    end
                end
            end
            any = true
        elseif not m.optional then
            return false, "the function it replaces is missing"
        end
    end
    return any, not any and "none of its functions are present" or nil
end

-- Wraps the target's own print function; drops only calls whose whole text is the nag.
appliers.printer = function(rule)
    local t, k, fn = NB.Resolve(rule.printer)
    if not t or type(fn) ~= "function" then return false, "its print function is missing" end
    if fn == ours[rule.id] then return true end
    originals[rule.id] = fn
    local skip = rule.isMethod and 1 or 0
    local wrapper = function(...)
        if NB.active[rule.id] then
            local ok, hide = pcall(function(...)
                local n, parts = select("#", ...), {}
                for i = 1 + skip, n do
                    local v = select(i, ...)
                    if type(v) == "string" or type(v) == "number" then parts[#parts + 1] = tostring(v) end
                end
                local line = NB.Normalize(table.concat(parts, " "))
                if NB.Matches(rule, line) then NB:Record(rule, line) return true end
            end, ...)
            if ok and hide then return end
        end
        return originals[rule.id](...)
    end
    ours[rule.id] = wrapper
    t[k] = wrapper
    return true
end

-- Chat-window rules only need their target present; Chat.lua does the filtering.
appliers.chat = function(rule)
    NB:EnableChatFilter()
    return true
end

NB.active = {}   -- id -> true when the rule is applied and on

local function targetPresent(rule)
    if rule.present then
        local ok, yes = pcall(rule.present)
        return ok and yes
    end
    if not rule.addon then return true end
    local list = type(rule.addon) == "table" and rule.addon or { rule.addon }
    for _, name in ipairs(list) do
        if C_AddOns.IsAddOnLoaded(name) then return true end
    end
    return false
end

function NB:Apply(rule)
    if not self:IsOn(rule) then setStatus(rule, "off") return end
    if not targetPresent(rule) then setStatus(rule, "waiting", "target not loaded") return end
    local ok, done, why = pcall(appliers[rule.kind], rule)
    if not ok then
        setStatus(rule, "failed", tostring(done))
        self.active[rule.id] = nil
    elseif done then
        setStatus(rule, "active")
        self.active[rule.id] = true
    else
        setStatus(rule, "does not fit", why)
        self.active[rule.id] = nil
    end
end

function NB:ApplyAll()
    for _, rule in ipairs(self.rules) do self:Apply(rule) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == ADDON then
        NagBlockerDB = NagBlockerDB or {}
        for k, v in pairs(defaults) do
            if NagBlockerDB[k] == nil then NagBlockerDB[k] = type(v) == "table" and {} or v end
        end
        NB:ApplyAll()
    elseif event == "ADDON_LOADED" then
        -- A target may have just loaded, or a newer copy of an Ace library may have re-embedded a
        -- print function over our wrapper: re-apply everything (cheap; each applier checks first).
        if NagBlockerDB then NB:ApplyAll() end
        NB:RewrapChat()
    elseif event == "PLAYER_LOGIN" then
        NB:ApplyAll()
        NB:RewrapChat()
    elseif event == "PLAYER_ENTERING_WORLD" then
        NB:RewrapChat()
    end
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

-- Report lines, shared by the slash command and the Status tab.
function NB:StatusLines()
    local out, named = {}, {}
    for _, rule in ipairs(self.rules) do
        local st = self.status[rule.id]
        if st.state ~= "waiting" and st.state ~= "off" and not named[rule.name] then   -- ticked and loaded
            named[rule.name] = true
            -- Rules that only set the target's "already warned" switch never see a notice, so
            -- they show no count rather than a misleading 0.
            local count = rule.uncounted and "" or (", %d hidden"):format(st.hidden)
            out[#out + 1] = ("%s: %s%s%s"):format(rule.name, st.state, count,
                st.note and (" (" .. st.note .. ")") or "")
        end
    end
    return out
end

function NB:LogLines()
    local out = {}
    for i = #self.log, 1, -1 do
        local e = self.log[i]
        out[#out + 1] = ("%s %s: %s"):format(e.time, self.byId[e.id].name, e.text)
    end
    return out
end

local function say(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff88ccffNagBlocker|r " .. msg) end
NB.Say = say

SLASH_NAGBLOCKER1 = "/nagblocker"
SlashCmdList.NAGBLOCKER = function(arg)
    arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if arg == "log" then
        local lines = NB:LogLines()
        if #lines == 0 then say("nothing hidden this session.") end
        for _, l in ipairs(lines) do say(l) end
    elseif arg == "test" then
        NB:SelfTest()
    elseif arg == "status" then
        local lines = NB:StatusLines()
        if #lines == 0 then say("none of the addons ticked in NagBlocker are loaded.") end
        for _, l in ipairs(lines) do say(l) end
    else
        NB:OpenOptions()
    end
end
