-- Regression: the local player's icon working must not mask remote
-- players whose chat sender names omit the realm.
--- Create a mock client frame with the methods required by this test.
---@return table result Result of the operation.
local function frame() return {RegisterEvent=
    --- Provide an intentionally empty callback for the mocked client.
    function() end, SetScript=
    --- Provide an intentionally empty callback for the mocked client.
    function() end} end
CreateFrame = frame
SlashCmdList = {}
GetLocale =
    --- Execute the registered callback; return `'enUS'`.
    ---@return string text Returns `'enUS'`.
    function() return 'enUS' end
GetNormalizedRealmName =
    --- Execute the registered callback; return `'Home Realm'`.
    ---@return string text Returns `'Home Realm'`.
    function() return 'Home Realm' end
DEFAULT_CHAT_FRAME = {AddMessage=
    --- Provide an intentionally empty callback for the mocked client.
    function() end}
time =
    --- Execute the registered callback; return `100`.
    ---@return number count Returns `100`.
    function() return 100 end
GetMacroIcons =
    --- Provide an intentionally empty callback for the mocked client.
    function() end
local cn = {}
cn.GetElvUI =
    --- Execute the registered callback; return `nil`.
    ---@return nil result Result of the operation or nil when unavailable.
    function() return nil end
assert(loadfile('CharNotes/Strings.lua'))('ElvUI_CharNotes', cn)
assert(loadfile('CharNotes/Core.lua'))('ElvUI_CharNotes', cn)
assert(loadfile('CharNotes/Tags.lua'))('ElvUI_CharNotes', cn)
cn.db = cn:EnsureDB()
local icon = 'Interface\\Icons\\INV_Misc_Note_01'
local id = assert(cn:CreateTag('Mark', icon, true, true, true))
assert(cn:Store('Me', '', false, {id}))
assert(cn:Store('Foreign Player-Other Realm', '', false, {id}))
local filters = {}
ChatFrame_AddMessageEventFilter =
    --- Execute the registered callback.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function(event, callback) filters[event] = callback end
assert(loadfile('CharNotes/Visuals.lua'))('ElvUI_CharNotes', cn)
cn:InitializeChatTags()
local filter = assert(filters.CHAT_MSG_WHISPER)
local prefix = '|T'..icon..':16:16|t '
local unusedValue1, own = filter({}, 'CHAT_MSG_WHISPER_INFORM', 'out', 'Me')
assert(own == prefix .. 'out', 'Local icon must still be displayed')
local unusedValue1, incoming = filter({_isWIM=true}, 'CHAT_MSG_WHISPER', 'in', 'Foreign Player')
assert(incoming == prefix .. 'in', 'Incoming foreign player without realm should be matched')
local unusedValue1, explicit = filter({}, 'CHAT_MSG_WHISPER', 'in', 'Foreign Player-WrongRealm')
assert(explicit == nil, 'Wrong explicit realm must not match')
assert(loadfile('CharNotes/WIM.lua'))('ElvUI_CharNotes', cn)
local formatted = '|Hplayer:Foreign Player:123|hForeign Player|h: in'
assert(cn.FormatWIMChatIcons(formatted) == prefix .. formatted,
    'WIM chat must use the exact same resolver as Blizzard chat')
local header = {text='Foreign Player'}
--- Return the mock text state for the test client.
---@return any result Returns `self.text`.
function header:GetText() return self.text end
--- Emulate set text on the test UI object and retain the state needed by the test.
---@param text any Text supplied to this operation.
function header:SetText(text) self.text = text end
local remoteWin = {type='whisper', theUser='Foreign Player', widgets={from=header}}
cn.RefreshWIMWindowTitle(remoteWin)
assert(header.text == prefix:sub(1,-2) .. ' Foreign Player',
    'WIM window titles must resolve the same foreign character without a realm')
assert(cn:Store('Foreign Player-Other Realm 2', '', false, {id}))
local unusedValue, ambiguous = filter({}, 'CHAT_MSG_WHISPER', 'in', 'Foreign Player')
assert(ambiguous == nil, 'Two realms must not silently match the wrong player')
assert(cn.chatIconStats.ambiguous >= 1)
cn.RefreshWIMWindowTitle(remoteWin)
assert(header.text == 'Foreign Player',
    'Ambiguous names must remove any stale WIM title marker')
print('chat_identity_spec.lua: ok')
