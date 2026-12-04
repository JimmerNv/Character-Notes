-- Lua 5.1 regression test for optional WIM chat icon integration.
-- Exercise WIM's actual public RegisterStringModifier calling convention.
local cn = {
    db = {
        entries = {
            ['alice-realm'] = { tags = { 1, 2 }, deleted = false },
            ['first last-realm'] = { tags = { 1 }, deleted = false },
            ['deleted-realm'] = { tags = { 1 }, deleted = true },
        },
        tags = {
            [1] = { name = 'Helpful', icon = 134400, showChat = true },
            [2] = { name = 'Hidden', icon = 5678, showChat = false },
        },
    },
}
--- Return the mock secret state for the test client.
---@param value any Value supplied by the caller.
---@return boolean matches Returns `type(value) == 'table' and value.isSecret == true`.
function cn:IsSecret(value) return type(value) == 'table' and value.isSecret == true end
--- Execute the registered callback.
---@param name string Character or object name used by this operation.
---@return nil|string result Returns `name:lower()` when available; otherwise nil.
function cn:Normalize(name)
    if type(name) ~= 'string' or name:find('|', 1, true) or name == '' then return nil end
    return name:lower()
end
--- Execute the registered callback by normalize.
---@param name string Character or object name used by this operation.
---@return any entry Returns `entry` when available; otherwise nil.
---@return string reason Status or failure reason for the operation.
function cn:FindEntryForChatName(name)
    local key = self:Normalize(name)
    local entry = key and self.db.entries[key]
    if entry and not entry.deleted then return entry, 'exact' end
    return nil, 'missing'
end
--- Execute the registered callback; return `result`.
---@param entry table|nil Character or talent entry being processed.
---@param target string|nil Destination or display target, depending on the operation.
---@return any result Returns `result`.
function cn:TagsForEntry(entry, target)
    local result = {}
    for unusedIndex, id in ipairs(entry.tags or {}) do
        local tag = self.db.tags[id]
        if tag and (target ~= 'chat' or tag.showChat) then result[#result + 1] = tag end
    end
    return result
end

local icon = '|T134400:16:16|t'
local whisper = '|Hplayer:Alice-Realm:345|hAlice|h: Hello!'
assert(loadfile('CharNotes/WIM.lua'))('ElvUI_CharNotes', cn)
assert(cn:InitializeWIM() == false)
assert(cn.FormatWIMChatIcons(whisper) == icon .. ' ' .. whisper)
assert(cn.FormatWIMChatIcons(whisper) == icon .. ' ' .. whisper)
assert(cn.FormatWIMChatIcons('|HBNplayer:Alice-Realm:345|hAlice|h: Hello!') == '|HBNplayer:Alice-Realm:345|hAlice|h: Hello!')
assert(cn.FormatWIMChatIcons('Unlinked message: Alice') == 'Unlinked message: Alice')
assert(cn.FormatWIMChatIcons('|Hplayer:Deleted-Realm:0|hDeleted|h') == '|Hplayer:Deleted-Realm:0|hDeleted|h')
assert(cn.FormatWIMChatIcons('|Hplayer:Unknown-Realm:0|hUnknown|h') == '|Hplayer:Unknown-Realm:0|hUnknown|h')
assert(cn.FormatWIMChatIcons('|Hplayer:First Last-Realm:12|hFirst Last|h') == icon .. ' |Hplayer:First Last-Realm:12|hFirst Last|h')
assert(cn.FormatWIMChatIcons(icon .. ' ' .. whisper) == icon .. ' ' .. whisper)
local second = '|T5678:16:16|t'
cn.db.tags[2].showChat = true
assert(cn.FormatWIMChatIcons(whisper) == icon .. ' ' .. second .. ' ' .. whisper,
    'WIM must render every visible chat tag, not just the first one')
assert(cn.FormatWIMChatIcons('|Hplayer:Alice-Realm:12|hAlice|h: Hi |Hplayer:First Last-Realm:7|hFriend|h') ==
    icon .. ' ' .. second .. ' |Hplayer:Alice-Realm:12|hAlice|h: Hi |Hplayer:First Last-Realm:7|hFriend|h',
    'Only the actual WIM sender may receive inline tags; not links quoted in messages')
cn.db.tags[2].showChat = false

local secret = {isSecret = true}
assert(cn.FormatWIMChatIcons(secret) == secret)

local registered, count = nil, 0
WIM = { RegisterStringModifier =
    --- Execute the registered callback.
    ---@param modifier any Modifier supplied to this operation.
    function(modifier) registered = modifier; count = count + 1 end }
assert(cn:InitializeWIM() == true)
assert(registered == cn.FormatWIMChatIcons and count == 1)
assert(cn:InitializeWIM() == true and count == 1)
assert(registered(whisper, { _isWIM = true }) == icon .. ' ' .. whisper)
cn.db.tags[1].showChat = false
assert(registered(whisper) == whisper)
cn.db.tags[1].showChat = true
cn.db.entries['alice-realm'].deleted = true
assert(registered(whisper) == whisper)
cn.db.entries['alice-realm'].deleted = false

local filter
ChatFrame_AddMessageEventFilter =
    --- Execute the registered callback.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function(event, callback)
    if event == 'CHAT_MSG_WHISPER' then filter = callback end
end
assert(loadfile('CharNotes/Visuals.lua'))('ElvUI_CharNotes', cn)
cn:InitializeChatTags()
assert(type(filter) == 'function')
-- WIM's own string modifier decorates the SENDER link. Its chat filter
-- must not also prefix the message body (the v1.13.19 regression).
local filtered, message = filter({_isWIM = true}, 'CHAT_MSG_WHISPER', 'Hello', 'Alice-Realm')
assert(filtered == false and message == nil,
    'WIM must not decorate message text when the sender-link modifier is active')
local formatted = '|Hplayer:Alice-Realm:345|hAlice|h: Hello'
assert(cn.FormatWIMChatIcons(formatted) == icon .. ' ' .. formatted,
    'WIM modifier must decorate the player name, not the message body')

-- If the chat event filter did not run, WIM's modifier still decorates the
-- player hyperlink. Regular Blizzard chat must remain unchanged.
filtered, message = filter({}, 'CHAT_MSG_WHISPER', 'Hello', 'Alice-Realm')
assert(filtered == false and message == icon .. ' Hello', 'Blizzard chat icons must remain unchanged')

-- Outgoing whispers should keep the icon for the conversation partner as
-- supplied by the normal chat filter, even though WIM's default formatting
-- renders the local player's name in its hyperlink.
local ownNameLine = '|Hplayer:MyPlayer-Realm:346|hMyPlayer|h: ' .. message
assert(cn.FormatWIMChatIcons(ownNameLine) == ownNameLine,
    'WIM must preserve outgoing partner tags without inventing sender tags')

-- Modern WoW Forever clients expose ChatFrameUtil as the chat filter API.
-- WIM selects that API when it exists; our tag integration must do likewise.
local modern, calls = {}, 0
ChatFrameUtil = {AddMessageEventFilter =
    --- Execute the registered callback.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function(event, callback)
    assert(type(event) == 'string' and type(callback) == 'function')
    modern[event] = callback
    calls = calls + 1
end}
cn:InitializeChatTags()
local chatTypes = {
    'CHAT_MSG_WHISPER', 'CHAT_MSG_WHISPER_INFORM', 'CHAT_MSG_GUILD', 'CHAT_MSG_OFFICER',
    'CHAT_MSG_PARTY', 'CHAT_MSG_PARTY_LEADER', 'CHAT_MSG_RAID', 'CHAT_MSG_RAID_LEADER',
    'CHAT_MSG_RAID_WARNING', 'CHAT_MSG_INSTANCE_CHAT', 'CHAT_MSG_INSTANCE_CHAT_LEADER',
    'CHAT_MSG_CHANNEL', 'CHAT_MSG_SAY', 'CHAT_MSG_YELL', 'CHAT_MSG_EMOTE', 'CHAT_MSG_TEXT_EMOTE',
}
for unusedIndex, chatEvent in ipairs(chatTypes) do
    assert(type(modern[chatEvent]) == 'function', chatEvent .. ' must support tag icons')
    local ignore, prefixed = modern[chatEvent]({_isWIM = true}, chatEvent, 'Message', 'Alice-Realm')
    assert(ignore == false and prefixed == nil, chatEvent .. ' must not double the WIM name icon')
end
cn:InitializeChatTags()
assert(calls == 16, 'Modern chat API filters must only be registered once')

-- If the modern API is present when the addon loads, the legacy fallback
-- should not also register the same event, which could cause doubled tags.
local legacyCount = 0
ChatFrame_AddMessageEventFilter =
    --- Execute the registered callback.
    function() legacyCount = legacyCount + 1 end
local cn2 = {
    db = cn.db, Normalize = cn.Normalize, IsSecret = cn.IsSecret,
    FindEntryForChatName = cn.FindEntryForChatName,
    TagsForEntry = cn.TagsForEntry,
}
assert(loadfile('CharNotes/Visuals.lua'))('ElvUI_CharNotes', cn2)
cn2:InitializeChatTags()
assert(legacyCount == 0)

-- The old chat registration is still supported when ChatFrameUtil is absent.
ChatFrameUtil = nil
cn2:InitializeChatTags()
assert(legacyCount == 16, 'Legacy fallback must register every supported chat event')
cn2:InitializeChatTags()
assert(legacyCount == 16, 'Legacy registration must not duplicate callbacks')

-- If the modern API exists but rejects a registration (transient partial
-- initialization), the old API is a safe fallback instead of losing tags.
local failedModern, oldFallback = 0, 0
ChatFrameUtil = {AddMessageEventFilter =
    --- Execute the registered callback.
    function() failedModern = failedModern + 1; error('API unavailable') end}
ChatFrame_AddMessageEventFilter =
    --- Execute the registered callback.
    function() oldFallback = oldFallback + 1 end
local cn3 = {db = cn.db, Normalize = cn.Normalize, IsSecret = cn.IsSecret,
    FindEntryForChatName = cn.FindEntryForChatName,
    FindEntryForChatName = cn.FindEntryForChatName,
    TagsForEntry = cn.TagsForEntry}
assert(loadfile('CharNotes/Visuals.lua'))('ElvUI_CharNotes', cn3)
cn3:InitializeChatTags()
assert(failedModern == 16 and oldFallback == 16,
    'Failed modern registration must fall back to legacy chat filters')
print('wim_spec.lua: ok')
