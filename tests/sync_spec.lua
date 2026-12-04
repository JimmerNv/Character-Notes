-- CN4 import/export tests with WoW APIs mocked. No live client behavior is tested.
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
    --- Execute the registered callback; return `"MoonGuard"`.
    ---@return string text Returns `"MoonGuard"`.
    function() return "MoonGuard" end
time =
    --- Execute the registered callback; return `500`.
    ---@return number count Returns `500`.
    function() return 500 end
DEFAULT_CHAT_FRAME = { AddMessage =
    --- Provide an intentionally empty callback for the mocked client.
    function() end }

--- Load the addon modules into a fresh mocked client state.
---@return any cn Returns `cn`.
local function loadAddon()
    local cn = {}
    assert(loadfile("CharNotes/Strings.lua"))("ElvUI_CharNotes", cn)
    assert(loadfile("CharNotes/Core.lua"))("ElvUI_CharNotes", cn)
    assert(loadfile("CharNotes/Tags.lua"))("ElvUI_CharNotes", cn)
    assert(loadfile("CharNotes/Sync.lua"))("ElvUI_CharNotes", cn)
    cn.db = cn:EnsureDB()
    return cn
end

ElvUICharNotesDB = {}
local source = loadAddon()
local tagId = assert(source:CreateTag("Good Guy", "Interface\\Icons\\Spell_Holy_GreaterHeal",
    true, true, true, "TOPLEFT", 24))
assert(source:Store("Alice", "Helpful player", false, {tagId}))
local exported = source:ExportData()
assert(exported:sub(1, 4) == "CN4\n")

ElvUICharNotesDB = {}
local target = loadAddon()
assert(target:ImportData(exported) == 1)
local imported = assert(target:Get("Alice"))
assert(imported.note == "Helpful player" and #imported.tags == 1)
local importedTag = assert(target.db.tags[imported.tags[1]])
assert(importedTag.name == "Good Guy")
assert(importedTag.icon == "Interface\\Icons\\Spell_Holy_GreaterHeal")
assert(importedTag.showFrames == true and importedTag.framePoint == "TOPLEFT")
assert(importedTag.showChat == true and importedTag.frameSize == 24)

-- Guild sharing must not copy local tag definitions or assignments.
source.pendingOut = {}
assert(source:QueueRecord(source:Get("Alice"), "G"))
local guildPayload = {}
for unusedIndex, packet in ipairs(source.pendingOut) do
    local part = packet.msg:match("^[GS]|%d+|%d+|%d+|([0-9A-F]+)$")
    guildPayload[#guildPayload + 1] = part
end
local guildExport = "CN4\n" .. table.concat(guildPayload)
ElvUICharNotesDB = {}
local guildTarget = loadAddon()
assert(guildTarget:ImportData(guildExport) == 1)
local guildEntry = assert(guildTarget:Get("Alice"))
assert(#guildEntry.tags == 0 and next(guildTarget.db.tags) == nil)

-- Legacy CN2 data remains accepted and must not discard local tags when newer.
local legacy = "CN2\n" .. (
    --- Execute the registered callback.
    ---@return string text Result of the operation.
    function()
    local raw = table.concat({"Alice-MoonGuard", "502", "legacy", "0", "0", "Legacy text"}, "\t")
    return (raw:gsub(".",
        --- Transform the matched portion of the input text; return `string.format("%02X", string.byte(character))`.
        ---@param character string Readable character identity.
        ---@return string text Returns `string.format("%02X", string.byte(character))`.
        function(character) return string.format("%02X", string.byte(character)) end))
end)()
assert(target:ImportData(legacy) == 1)
assert(target:Get("Alice").tags[1] == imported.tags[1])

print("sync_spec.lua: ok")
