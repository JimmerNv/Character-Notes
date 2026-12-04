-- WIM's actual public module/window callbacks are a second icon display
-- path, independent of player hyperlinks in its formatted chat messages.
-- Lua mock: this is not a live WoW Forever verification.
local icon1, icon2 = '|T134400:16:16|t', '|T5678:16:16|t'
local cn = {
    db = {
        entries = {
            ['alice-realm'] = {tags = {'tag1','tag2'}},
            ['bob-realm'] = {tags = {'tag2'}},
        },
        tags = {
            tag1 = {icon = 134400, showChat = true},
            tag2 = {icon = 5678, showChat = false},
        },
    },
}
--- Return the mock secret state for the test client.
---@param fieldValue any Field value supplied to this operation.
---@return boolean matches Returns `type(fieldValue) == 'table' and fieldValue.secret`.
function cn:IsSecret(fieldValue) return type(fieldValue) == 'table' and fieldValue.secret end
--- Execute the registered callback.
---@param name string Character or object name used by this operation.
---@return nil|string result Returns `name:lower()` when available; otherwise nil.
function cn:Normalize(name)
    if type(name) ~= 'string' then return end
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
--- Execute the registered callback; return `out`.
---@param entry table|nil Character or talent entry being processed.
---@param kind string Operation or record type identifier.
---@return any out Returns `out`.
function cn:TagsForEntry(entry, kind)
    local out = {}
    for unusedIndex, key in ipairs(entry.tags or {}) do
        local tag = self.db.tags[key]
        if tag and (kind ~= 'chat' or tag.showChat) then
            out[#out + 1] = tag
        end
    end
    return out
end
assert(loadfile('CharNotes/WIM.lua'))('ElvUI_CharNotes', cn)
--- Construct the mock title label with readable text state.
---@param value any Value supplied by the caller.
---@return table result Result of the operation.
local function label(value)
    return {
        text = value,
        GetText =
            --- Execute the registered callback; return `self.text`.
            ---@param self table Object whose state this operation uses.
            ---@return any result Returns `self.text`.
            function(self) return self.text end,
        SetText =
            --- Execute the registered callback.
            ---@param self table Object whose state this operation uses.
            ---@param value any Value supplied by the caller.
            function(self, value) self.text = value end,
    }
end
local header = label('Alice')
local whisperWindow = {type='whisper', theUser='Alice-Realm', widgets={from=header}}
local chatWindow = {type='chat', theUser='Guild', widgets={from=label('Guild')}}
local bnWindow = {type='whisper', isBN=true, theUser='Alice-Realm', widgets={from=label('BNet friend')}}
local secretWindow = {type='whisper', theUser={secret=true}, widgets={from=label('Unknown')}}
local bowl = {windows={
    {inUse=true, obj=whisperWindow}, {inUse=true, obj=chatWindow},
    {inUse=true, obj=bnWindow}, {inUse=true, obj=secretWindow},
}}
local module, modified, enableCalls, registerCalls = nil, nil, 0, 0
WIM = {
    RegisterStringModifier =
        --- Execute the registered callback.
        ---@param callback function Action invoked by the surrounding operation.
        function(callback)
        modified = callback
        registerCalls = registerCalls + 1
    end,
    CreateModule =
        --- Execute the registered callback; return `module`.
        ---@param name string Character or object name used by this operation.
        ---@param enabled boolean Whether the requested setting or display is enabled.
        ---@return any module Returns `module`.
        function(name, enabled)
        assert(name == 'CharacterNotesIcons' and enabled == true)
        module = {
            Enable =
                --- Execute the registered callback.
                function()
                enableCalls = enableCalls + 1
            end,
        }
        return module
    end,
    GetWindowSoupBowl =
        --- Execute the registered callback; return `bowl`.
        ---@return any bowl Returns `bowl`.
        function() return bowl end,
}
assert(cn:InitializeWIM())
assert(cn.wimModifierRegistered and cn.wimWindowModuleRegistered)
assert(type(modified) == 'function' and type(module.OnWindowCreated) == 'function')
assert(enableCalls == 1 and registerCalls == 1)
assert(header.text == icon1 .. ' Alice', 'WIM header must show the tag even without a sender chat link')
assert(chatWindow.widgets.from.text == 'Guild', 'Do not mark chat channel windows')
assert(bnWindow.widgets.from.text == 'BNet friend', 'Do not infer character notes for BNet friends')
assert(secretWindow.widgets.from.text == 'Unknown', 'Do not use secret window identities')
assert(modified('No player link in this message') == 'No player link in this message', 'Do not rewrite unrelated text')
assert(cn:InitializeWIM() and registerCalls == 1 and enableCalls == 1,
    'Repeated init must not add another WIM modifier or module')
assert(header.text == icon1 .. ' Alice', 'Repeated refresh must not double the header icon')
module:OnWindowShow(whisperWindow)
assert(header.text == icon1 .. ' Alice', 'Repeated WIM window show must not double the icon')

-- A second tag appears instantly when the tag changes, without editing WIM.
cn.db.tags.tag2.showChat = true
cn:RefreshWIMWindows()
assert(header.text == icon1 .. ' ' .. icon2 .. ' Alice')
cn.db.tags.tag1.showChat = false
cn:RefreshWIMWindows()
assert(header.text == icon2 .. ' Alice', 'A removed chat icon must disappear from the header')
cn.db.tags.tag2.showChat = false
cn:RefreshWIMWindows()
assert(header.text == 'Alice', 'Disabling chat icons must restore the original WIM title')

-- WIM can recycle one physical frame for a different whisper recipient.
header:SetText('Bob')
whisperWindow.theUser = 'Bob-Realm'
cn.db.tags.tag2.showChat = true
module:OnWindowCreated(whisperWindow)
assert(header.text == icon2 .. ' Bob', 'Recycled WIM windows must show only the new partner\'s tags')

-- WIM may rename the title while a window is in use (new Who information).
header:SetText('Bob (Warrior)')
module:OnWindowPopped(whisperWindow)
assert(header.text == icon2 .. ' Bob (Warrior)', 'WIM title updates must be retained')

-- A WIM release may expose the window-module API but no string modifiers.
cn.wimWindowModuleRegistered = nil
cn.wimModifierRegistered = nil
WIM.RegisterStringModifier = nil
assert(cn:InitializeWIM(), 'Window title integration must work without message modifier API')
assert(header.text == icon2 .. ' Bob (Warrior)')
print('wim_window_spec.lua: ok')
