-- Lightweight Lua 5.1 mock tests. They do not exercise the WoW Forever client.
--- Create a mock client frame with the methods required by this test.
---@return table result Result of the operation.
local function frame()
    return { RegisterEvent =
        --- Provide an intentionally empty callback for the mocked client.
        function() end, SetScript =
        --- Provide an intentionally empty callback for the mocked client.
        function() end }
end

CreateFrame = frame
SlashCmdList = {}
GetLocale =
    --- Execute the registered callback; return `"enUS"`.
    ---@return string text Returns `"enUS"`.
    function() return "enUS" end
GetNormalizedRealmName =
    --- Execute the registered callback; return `"Moon Guard"`.
    ---@return string text Returns `"Moon Guard"`.
    function() return "Moon Guard" end
time =
    --- Execute the registered callback; return `100`.
    ---@return number count Returns `100`.
    function() return 100 end
DEFAULT_CHAT_FRAME = { AddMessage =
    --- Provide an intentionally empty callback for the mocked client.
    function() end }
GetMacroIcons =
    --- Execute the registered callback.
    ---@param icons any Icons supplied to this operation.
    function(icons) icons[#icons + 1] = 134400 end

local cn = {}
assert(loadfile("CharNotes/Strings.lua"))("ElvUI_CharNotes", cn)
assert(loadfile("CharNotes/Core.lua"))("ElvUI_CharNotes", cn)
assert(loadfile("CharNotes/Tags.lua"))("ElvUI_CharNotes", cn)

local key, label = cn:Normalize("Alice-Moon Guard")
assert(key == "alice-moonguard")
assert(label == "Alice-MoonGuard")
assert(cn:Normalize("Bad|Name") == nil)

ElvUICharNotesDB = { entries = { old = { pink = true } }, config = {} }
cn.db = cn:EnsureDB()
assert(cn.db.entries.old.punk == true and cn.db.entries.old.pink == nil)
assert(cn.db.config.contextMenus == true)
assert(cn.db.schema == 4)
assert(cn:FilterBlizzardIcons("134400")[1] == 134400)
assert(cn:FilterBlizzardIcons("dualwield")[1] == "Interface\\Icons\\Ability_DualWield")

local tagId = assert(cn:CreateTag("Bad Guy", "Interface\\Icons\\Ability_DualWield",
    true, true, true, "PORTRAIT", 24))
assert(cn:Store("Alice", "A note", true, {tagId}))
local entry = cn:Get("alice-moonguard")
assert(entry and entry.note == "A note" and entry.punk == true)
assert(cn:Store("Legacy", "Existing note", false))
local legacy = cn:Get("legacy-moonguard")
local legacyUpdated = legacy.updated
assert(cn:SetEntryTags("Legacy", {tagId}))
assert(legacy.note == "Existing note" and legacy.punk == false)
assert(legacy.tags[1] == tagId and legacy.updated > legacyUpdated)
assert(#entry.tags == 1 and entry.tags[1] == tagId)
-- Chat senders can arrive without a realm even though a foreign-realm
-- character is stored with one. Exact matches win; ambiguous realm-less
-- matches must never attach another player's tags.
assert(cn:Store('Another Player-Other Realm', 'Known friend', false, {tagId}))
local remote, way = cn:FindEntryForChatName('Another Player')
assert(remote == cn:Get('Another Player-Other Realm') and way == 'realm-omitted')
assert(cn:FindEntryForChatName('Another Player-OtherRealm') == remote)
assert(cn:FindEntryForChatName('Another Player-WrongRealm') == nil)
assert(cn:Store('Another Player-Second Realm', 'Different player', false, {tagId}))
assert(cn:FindEntryForChatName('Another Player') == nil,
    'Ambiguous realm-less player names must never assign the wrong tag')
assert(cn:FindEntryForChatName('Alice') == entry,
    'Own and other players with exact matching keys must remain unchanged')
-- Forever chat sometimes presents Name-Realm as "Name Realm".
-- The addon stores target data under the actual hyphenated key.
assert(cn:Store('Arthemo-Arcus', 'Known player', false, {tagId}))
local displayMatch, displayReason = cn:FindEntryForChatName('Arthemo Arcus')
assert(displayMatch == cn:Get('Arthemo-Arcus') and displayReason == 'space-as-realm')
assert(cn:FindEntryForChatName('Arthemo-WrongRealm') == nil)
assert(cn:Store('Arthemo Arcus', 'Explicit full name', false, {tagId}))
assert(cn:FindEntryForChatName('Arthemo Arcus') == cn:Get('Arthemo Arcus'),
    'A genuine existing full-name entry must take precedence over a display alias')
assert(cn:TagsForEntry(entry, "tooltip")[1].name == "Bad Guy")
assert(cn:EntryList("bad guy")[1] == entry)
assert(cn:UpdateTag(tagId, "Enemy", "Interface\\Icons\\Ability_Rogue_FeignDeath",
    true, false, false, "TOPRIGHT", 20))
assert(cn:TagsForEntry(entry)[1].name == "Enemy")
assert(cn.db.tags[tagId].showChat == false and cn.db.tags[tagId].frameSize == 20)
assert(cn:Delete("Alice"))
assert(cn:Get("Alice") == nil)

print("core_spec.lua: ok")
