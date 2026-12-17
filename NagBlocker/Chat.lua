-- The chat-window filter: the last resort, for targets whose nag code nothing can reach.
-- Addon nags are written straight into chat windows with print() or AddMessage and raise no chat
-- event, so ChatFrame_AddMessageEventFilter never sees them; this wraps AddMessage instead.
local _, NB = ...

local wrapped = {}     -- frame -> the AddMessage we wrapped
local isOurs = {}      -- our wrapper functions
local enabled = false

local function chatRules()
    local list = {}
    for _, rule in ipairs(NB.rules) do
        if rule.kind == "chat" and NB.active[rule.id] then list[#list + 1] = rule end
    end
    return list
end

-- Returns the rule whose nag this line is, or nil.
local function nagRule(msg)
    -- Never touch real players' chat: lines with a player link are other people talking.
    if msg:find("|Hplayer:", 1, true) or msg:find("|HBNplayer:", 1, true) then return nil end
    local line
    for _, rule in ipairs(chatRules()) do
        if not rule.tag or msg:find(rule.tag, 1, true) then
            line = line or NB.Normalize(msg)
            if NB.Matches(rule, line) then return rule, line end
        end
    end
end

local function wrap(frame)
    if not frame or type(frame.AddMessage) ~= "function" or isOurs[frame.AddMessage] then return end
    local original = frame.AddMessage
    local wrapper
    wrapper = function(self, msg, ...)
        if enabled and NagBlockerDB and NagBlockerDB.chatFilter and type(msg) == "string"
            and not (issecretvalue and issecretvalue(msg)) then
            local ok, rule, line = pcall(nagRule, msg)
            if ok and rule then
                NB:Record(rule, line)
                return
            end
        end
        return original(self, msg, ...)
    end
    isOurs[wrapper] = true
    wrapped[frame] = original
    frame.AddMessage = wrapper
end

-- Chattynator draws chat itself and learns which addon printed a line from the call stack of a
-- post-hook on DEFAULT_CHAT_FRAME:AddMessage. A wrapper outside that hook would make every addon
-- line look as if NagBlocker printed it, so with Chattynator we use its own filter API instead and
-- leave the chat windows alone.
local function chattynator()
    local api = _G.Chattynator and _G.Chattynator.API
    return api and api.AddFilter and api.GetWindowsAndTabs and api or nil
end

local seen = {}   -- Chattynator re-runs filters when it redraws; record each hidden line once
local function chattynatorFilter(data)
    if not (enabled and NagBlockerDB and NagBlockerDB.chatFilter) then return true end
    local text = data and data.text
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return true end
    if data.typeInfo and data.typeInfo.player then return true end   -- a player talking
    local ok, rule, line = pcall(nagRule, text)
    if ok and rule then
        if not seen[text] then
            seen[text] = true
            NB:Record(rule, line)
        end
        return false
    end
    return true
end

local function addChattynatorFilters(api)
    local ok, windows = pcall(api.GetWindowsAndTabs)
    if not ok or type(windows) ~= "table" then return end
    for w, tabs in ipairs(windows) do
        for t in ipairs(tabs) do pcall(api.AddFilter, chattynatorFilter, w, t) end
    end
end

local function wrapAll()
    if not enabled then return end
    local api = chattynator()
    if api then
        addChattynatorFilters(api)
        return
    end
    for i = 1, NUM_CHAT_WINDOWS or 10 do wrap(_G["ChatFrame" .. i]) end
    wrap(DEFAULT_CHAT_FRAME)
end

function NB:EnableChatFilter()
    if enabled or not (NagBlockerDB and NagBlockerDB.chatFilter) then return end
    enabled = true
    wrapAll()
    -- Temporary whisper windows are created later.
    if FCF_OpenTemporaryWindow then
        hooksecurefunc("FCF_OpenTemporaryWindow", function() NB:RewrapChat() end)
    end
end

-- Chat addons may replace AddMessage after us (Chattynator does so after entering the world);
-- put ours back on the outside. Called on every ADDON_LOADED, PLAYER_LOGIN and PLAYER_ENTERING_WORLD.
function NB:RewrapChat()
    if not enabled then return end
    wrapAll()
    if not chattynator() then
        for _, name in ipairs(CHAT_FRAMES or {}) do wrap(_G[name]) end
    end
end
