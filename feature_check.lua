local eventFilters = {}
local ignored = {}

--- Create a mock client frame with the methods required by this test.
---@return table result Result of the operation.
local function frame()
  return {
    RegisterEvent =
        --- Provide an intentionally empty callback for the mocked client.
        function() end,
    SetScript =
        --- Provide an intentionally empty callback for the mocked client.
        function() end,
  }
end

CreateFrame = frame
SlashCmdList = {}
GetLocale =
    --- Execute the registered callback; return `'enUS'`.
    ---@return string text Returns `'enUS'`.
    function() return 'enUS' end
GetNormalizedRealmName =
    --- Execute the registered callback; return `'Moon Guard'`.
    ---@return string text Returns `'Moon Guard'`.
    function() return 'Moon Guard' end
time =
    --- Execute the registered callback; return `1000`.
    ---@return number count Returns `1000`.
    function() return 1000 end
DEFAULT_CHAT_FRAME = {AddMessage =
    --- Provide an intentionally empty callback for the mocked client.
    function() end}
ChatFrame_AddMessageEventFilter =
    --- Execute the registered callback.
    ---@param event string Event identifier.
    ---@param filter any Filter supplied to this operation.
    function(event, filter) eventFilters[event] = filter end
C_Timer = {After =
    --- Execute the registered callback.
    ---@param unusedArgument any Callback argument intentionally not used.
    ---@param callback function Action invoked by the surrounding operation.
    function(unusedArgument, callback) callback() end}
C_FriendList = {
  GetNumIgnores =
      --- Execute the registered callback; return `#ignored`.
      ---@return number count Returns `#ignored`.
      function() return #ignored end,
  GetIgnoreName =
      --- Execute the registered callback; return `ignored[index]`.
      ---@param index number Index of the selected list entry.
      ---@return any result Returns `ignored[index]`.
      function(index) return ignored[index] end,
  AddIgnore =
      --- Execute the registered callback.
      ---@param name string Character or object name used by this operation.
      function(name) ignored[#ignored + 1] = name end,
  DelIgnore =
      --- Execute the registered callback.
      ---@param name string Character or object name used by this operation.
      function(name)
    for index = #ignored, 1, -1 do
      if ignored[index] == name then table.remove(ignored, index) end
    end
  end,
}

local cn = {}
assert(loadfile('CharNotes/Strings.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Core.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Tags.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Sync.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/ElvUI.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Visuals.lua'))('CharNotes', cn)

ElvUICharNotesDB = {
  entries = {},
  tags = {
    legacy = {id = 'legacy', name = 'Legacy', icon = 'Interface\\Icons\\INV_Misc_Note_01'},
  },
  config = {},
}
cn.db = cn:EnsureDB()
assert(cn.db.tags.legacy.showChat == true)
assert(cn.db.tags.legacy.frameSize == 18)

local tagId = assert(cn:CreateTag('Friendly', 'Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend',
  true, true, true, 'TOPRIGHT', 24))
assert(cn:Store('Alice', 'Reliable player', false, {tagId}))
local entry = assert(cn:Get('Alice'))
assert(#cn:TagsForEntry(entry, 'chat') == 1)
assert(cn:TagsForEntry(entry, 'frames')[1].frameSize == 24)

cn:InitializeChatTags()
local filter = assert(eventFilters.CHAT_MSG_GUILD)
local blocked, message, author = filter(nil, 'CHAT_MSG_GUILD', 'Hello!', 'Alice-Moon Guard')
assert(blocked == false)
assert(author == 'Alice-Moon Guard')
assert(message:find('|T', 1, true) and message:find('Hello!', 1, true))

local exported = cn:ExportData()
assert(exported:sub(1, 3) == 'CN4')
cn.db.entries, cn.db.tags = {}, {}
assert(cn:ImportData(exported) == 1)
entry = assert(cn:Get('Alice'))
local importedTag = assert(cn:TagsForEntry(entry, 'chat')[1])
assert(importedTag.showChat == true and importedTag.frameSize == 24)

assert(cn:SetPlayerIgnored('Alice', true))
assert(cn:IsPlayerIgnored('Alice'))
assert(cn:SetPlayerIgnored('Alice', false))
assert(not cn:IsPlayerIgnored('Alice'))

print('feature_check.lua: ok')
