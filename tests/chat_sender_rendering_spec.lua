-- Regression using the REAL resolver: Forever chat often shows "Arthemo Arcus"
-- while the target and saved note use "Arthemo-Arcus".
CreateFrame =
    --- Execute the registered callback.
    ---@return table result Result of the operation.
    function() return {RegisterEvent=
    --- Provide an intentionally empty callback for the mocked client.
    function() end, SetScript=
    --- Provide an intentionally empty callback for the mocked client.
    function() end} end
SlashCmdList = {}
GetLocale =
    --- Execute the registered callback; return `'deDE'`.
    ---@return string text Returns `'deDE'`.
    function() return 'deDE' end
GetNormalizedRealmName =
    --- Execute the registered callback; return `'LocalRealm'`.
    ---@return string text Returns `'LocalRealm'`.
    function() return 'LocalRealm' end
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
issecretvalue =
    --- Execute the registered callback; return `type(value) == 'table' and value.secret == true`.
    ---@param value any Value supplied by the caller.
    ---@return boolean matches Returns `type(value) == 'table' and value.secret == true`.
    function(value) return type(value) == 'table' and value.secret == true end
local cn = {}
assert(loadfile('CharNotes/Strings.lua'))('ElvUI_CharNotes', cn)
assert(loadfile('CharNotes/Core.lua'))('ElvUI_CharNotes', cn)
assert(loadfile('CharNotes/Tags.lua'))('ElvUI_CharNotes', cn)
cn.db = cn:EnsureDB()
local icon = 'Interface\\Icons\\INV_Misc_Note_01'
local markup = '|T' .. icon .. ':16:16|t'
local tag = assert(cn:CreateTag('Red', icon, true, true, true))
assert(cn:Store('Arthemo-Arcus', '', false, {tag}))
assert(cn:Store('Nasten Thunderclaw', '', false, {tag}))
local remote, via = cn:FindEntryForChatName('Arthemo Arcus')
assert(remote == cn:Get('Arthemo-Arcus') and via == 'space-as-realm', 'Chat alias Arthemo Arcus must map to exact existing Arthemo-Arcus note')
assert(cn:FindEntryForChatName('Arthemo-OtherRealm') == nil, 'Explicit other realm must not be hijacked')
assert(cn:FindEntryForChatName('Unknown Unknown') == nil, 'Never infer absent players')
local own, ownHow = cn:FindEntryForChatName('Nasten Thunderclaw')
assert(own == cn:Get('Nasten Thunderclaw') and ownHow == 'exact', 'Exact local full name wins')

-- ElvUI's public AddPluginIcons callback is invoked after ChatFrame event
-- filtering and BEFORE the sender hyperlink is formatted into the line.
local elvChat, callback = {}, nil
--- Execute the registered callback.
---@param callbackFunction function Action invoked by the surrounding operation.
function elvChat:AddPluginIcons(callbackFunction) assert(not callback); callback=callbackFunction end
ElvUI = {{GetModule =
    --- Execute the registered callback; return `elvChat`.
    ---@param unusedArgument any Callback argument intentionally not used.
    ---@param name string Character or object name used by this operation.
    ---@return any elvChat Returns `elvChat`.
    function(unusedArgument, name) if name == 'Chat' then return elvChat end end}}
assert(loadfile('CharNotes/ElvUI.lua'))('ElvUI_CharNotes', cn)
assert(cn:InitializeElvUIChatIcons())
assert(cn:InitializeElvUIChatIcons(), 'Already-registered callback remains idempotent')
assert(type(callback) == 'function')
assert(callback('Player-1111-ABCD') == nil, 'Cannot guess a name from arbitrary GUID')
assert(callback('Arthemo Arcus') == markup .. ' ', 'ElvUI sender icon must resolve the remote alias')
assert(callback('Nasten Thunderclaw') == markup .. ' ', 'Own sender still supported')
assert(callback('Unknown Unknown') == nil, 'No false tags')
assert(callback({secret=true}) == nil, 'A secret sender must be skipped without reading it')
-- Verify filtering no longer prefixes the BODY when the sender icon is active.
local filters = {}
ChatFrameUtil = {AddMessageEventFilter=
    --- Execute the registered callback.
    ---@param event string Event identifier.
    ---@param filter any Filter supplied to this operation.
    function(event, filter) filters[event]=filter end}
assert(loadfile('CharNotes/Visuals.lua'))('ElvUI_CharNotes', cn)
cn:InitializeChatTags()
local ignore, body = filters.CHAT_MSG_PARTY({}, 'CHAT_MSG_PARTY', 'message text', 'Arthemo Arcus')
assert(ignore == false and body == nil, 'ElvUI icon is displayed beside NAME, not message content')
-- HTML-like test representation mirrors ElvUI MessageFormatter pflag..sender.
local expectedLine = '[' .. callback('Arthemo Arcus') .. 'Arthemo Arcus]: message text'
assert(expectedLine == '[' .. markup .. ' Arthemo Arcus]: message text')

-- WIM has its own string modifier. It must use the exact same resolver
-- for the same remote player, including the space/hyphen alias.
assert(loadfile('CharNotes/WIM.lua'))('ElvUI_CharNotes', cn)
local wimLine = '|Hplayer:Arthemo Arcus:123|h[Arthemo Arcus]|h: hello'
assert(cn.FormatWIMChatIcons(wimLine) == markup .. ' ' .. wimLine,
    'WIM chat must decorate remote sender')
local externalLine = '|Hplayer:Arthemo-OtherRealm:123|h[Arthemo OtherRealm]|h: hello'
assert(cn.FormatWIMChatIcons(externalLine) == externalLine, 'Never mark wrong explicit realm')
WIM = {RegisterStringModifier =
    --- Provide an intentionally empty callback for the mocked client.
    function() end}
assert(cn:InitializeWIM())
ignore, body = filters.CHAT_MSG_PARTY({_isWIM=true}, 'CHAT_MSG_PARTY', 'message text', 'Arthemo Arcus')
assert(ignore == false and body == nil, 'WIM modifier must exclusively decorate the sender')

-- If the ElvUI and WIM integrations are absent, fall back to the existing
-- Blizzard chat filter without breaking standalone installations.
cn.elvuiChatPluginRegistered = nil
cn.wimModifierRegistered = nil
ignore, body = filters.CHAT_MSG_PARTY({}, 'CHAT_MSG_PARTY', 'message text', 'Arthemo Arcus')
assert(ignore == false and body == markup .. ' message text', 'Legacy fallback remains functional')
print('chat_sender_rendering_spec.lua: ok')
