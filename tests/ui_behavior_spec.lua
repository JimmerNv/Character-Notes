-- Mock behavior tests for Character Notes Alerts.
-- This is not an in-game WoW Forever integration test.

--- Provide a no-op test double for an optional client operation.
local function noop() end

--- Create a mock texture or font region for this test.
---@return boolean matches True when the documented condition or operation succeeds; otherwise false.
local function region()
    return setmetatable({text = ''}, {
        __index =
            --- Execute the registered callback.
            ---@param unusedArgument any Callback argument intentionally not used.
            ---@param key string Identifier used to select the corresponding record or option.
            ---@return any result Result of the operation.
            function(unusedArgument, key)
            if key == 'GetText' then return
                --- Execute the registered callback; return `self.text`.
                ---@param self table Object whose state this operation uses.
                ---@return any result Returns `self.text`.
                function(self) return self.text end end
            if key == 'SetText' then return
                --- Execute the registered callback.
                ---@param self table Object whose state this operation uses.
                ---@param value any Value supplied by the caller.
                function(self, value) self.text = value end end
            return noop
        end,
    })
end

--- Create a mock client frame with the methods required by this test.
---@param kind string Operation or record type identifier.
---@param name string Character or object name used by this operation.
---@param parent table Parent UI object for the created region.
---@return any value Returns `value`.
local function frame(kind, name, parent)
    local value = {
        kind = kind,
        name = name,
        parent = parent,
        children = {},
        scripts = {},
        shown = true,
        text = '',
    }
    --- Emulate register event on the test UI object and retain the state needed by the test.
    function value:RegisterEvent() end
    --- Emulate set script on the test UI object and retain the state needed by the test.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function value:SetScript(event, callback) self.scripts[event] = callback end
    --- Emulate hook script on the test UI object and retain the state needed by the test.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function value:HookScript(event, callback) self.scripts[event] = callback end
    --- Execute the registered callback; return `region()`.
    ---@return any result Returns `region()`.
    function value:CreateTexture() return region() end
    --- Execute the registered callback; return `region()`.
    ---@return any result Returns `region()`.
    function value:CreateFontString() return region() end
    --- Emulate set font string on the test UI object and retain the state needed by the test.
    ---@param fontString any Font string supplied to this operation.
    function value:SetFontString(fontString) self.fontString = fontString end
    --- Emulate set text on the test UI object and retain the state needed by the test.
    ---@param text any Text supplied to this operation.
    function value:SetText(text) self.text = text end
    --- Return the mock text state for the test client.
    ---@return any result Returns `self.text`.
    function value:GetText() return self.text end
    --- Emulate show on the test UI object and retain the state needed by the test.
    function value:Show() self.shown = true end
    --- Emulate hide on the test UI object and retain the state needed by the test.
    function value:Hide() self.shown = false end
    --- Return the mock shown state for the test client.
    ---@return any result Returns `self.shown`.
    function value:IsShown() return self.shown end
    --- Emulate raise on the test UI object and retain the state needed by the test.
    function value:Raise() end
    --- Emulate set size on the test UI object and retain the state needed by the test.
    function value:SetSize() end
    --- Emulate set point on the test UI object and retain the state needed by the test.
    function value:SetPoint() end
    --- Emulate set frame strata on the test UI object and retain the state needed by the test.
    function value:SetFrameStrata() end
    --- Emulate enable mouse on the test UI object and retain the state needed by the test.
    function value:EnableMouse() end
    --- Emulate register for drag on the test UI object and retain the state needed by the test.
    function value:RegisterForDrag() end
    if parent and parent.children then parent.children[#parent.children + 1] = value end
    return value
end

CreateFrame = frame
UIParent = frame('Frame', 'UIParent')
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
STANDARD_TEXT_FONT = 'Fonts\\FRIZQT__.TTF'
ChatFontNormal = {}
IsInGuild =
    --- Execute the registered callback; return `true`.
    ---@return boolean true Returns `true`.
    function() return true end
UnitExists =
    --- Execute the registered callback; return `true`.
    ---@return boolean true Returns `true`.
    function() return true end
UnitIsPlayer =
    --- Execute the registered callback; return `true`.
    ---@return boolean true Returns `true`.
    function() return true end
UnitFullName =
    --- Execute the registered callback.
    ---@return string text Returns `'Alice'`.
    ---@return string reason Returns `'Moon Guard'`.
    function() return 'Alice', 'Moon Guard' end
UnitName = UnitFullName
issecretvalue =
    --- Execute the registered callback; return `false`.
    ---@return boolean false Returns `false`.
    function() return false end
C_FriendList = {}

local timers = {}
C_Timer = {
    After =
        --- Execute the registered callback.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param callback function Action invoked by the surrounding operation.
        function(unusedArgument, callback) timers[#timers + 1] = callback end,
}

local cn = {}
assert(loadfile('CharNotes/Strings.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Core.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Tags.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Sync.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/UI.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Menu.lua'))('CharNotes', cn)
assert(loadfile('CharNotes/Visuals.lua'))('CharNotes', cn)
cn.GetElvUI =
    --- Execute the registered callback; return `nil`.
    ---@return nil result Result of the operation or nil when unavailable.
    function() return nil end

local preserved = {
    name = 'Existing-MoonGuard', note = 'Keep me', punk = false,
    tags = {}, updated = 10, writer = 'old-node', deleted = false,
}
ElvUICharNotesDB = {entries = {['existing-moonguard'] = preserved}, config = {}}
cn.db = cn:EnsureDB()
assert(cn.db.entries['existing-moonguard'] == preserved, 'saved note was replaced during migration')

assert(cn:Store('Alice', 'Reliable tank', false, {}))
assert(cn:Get('Alice').note == 'Reliable tank')
assert(cn:Store('Alice', 'Updated note', true, {}))
assert(cn:Get('Alice').note == 'Updated note' and cn:Get('Alice').punk == true)
assert(cn:Delete('Alice'))
assert(cn:Get('Alice') == nil)
assert(cn:Store('Alice', 'Reliable tank', false, {}))

-- The standalone confirmation must not share on cancellation.
local shares = {}
cn.ShareGuild =
    --- Execute the registered callback.
    ---@param self table Object whose state this operation uses.
    ---@param name string Character or object name used by this operation.
    function(self, name)
    assert(self.pendingGuildShareName == nil, 'confirmation state was not cleared before sharing')
    shares[#shares + 1] = name
end
cn:ShowGuildSharePrompt('Alice-MoonGuard')
local prompt = assert(cn.guildShareConfirm)
local shareButton, cancelButton
for unusedIndex, child in ipairs(prompt.children) do
    if child.text == cn.L.SHARE then shareButton = child end
    if child.text == cn.L.CANCEL then cancelButton = child end
end
assert(shareButton and cancelButton, 'confirmation buttons missing')
cancelButton.scripts.OnClick()
assert(#shares == 0, 'cancel executed the confirmed action')
assert(cn.pendingGuildShareName == nil, 'cancel left pending confirmation state')

cn:ShowGuildSharePrompt('Alice-MoonGuard')
shareButton.scripts.OnClick()
assert(#shares == 1 and shares[1] == 'Alice-MoonGuard', 'accept did not execute once')
assert(cn.pendingGuildShareName == nil, 'accept left pending confirmation state')

-- AskShareGuild must open the prompt instead of sending directly.
local prompted
cn.ShowGuildSharePrompt =
    --- Execute the registered callback.
    ---@param unusedArgument any Callback argument intentionally not used.
    ---@param name string Character or object name used by this operation.
    function(unusedArgument, name) prompted = name end
cn.ShareGuild =
    --- Execute the registered callback.
    function() error('AskShareGuild bypassed confirmation') end
cn:AskShareGuild('Alice')
assert(prompted == 'Alice-MoonGuard')

-- Alert windows open and close through the addon-owned frame.
cn.alert = frame('Frame')
cn.alertName = region()
cn.alertReason = region()
cn:ShowAlert('Alice-MoonGuard', 'Reliable tank')
assert(cn.alert.shown and cn.alertName.text == 'Alice-MoonGuard')
assert(#timers > 0)
timers[#timers]()
assert(not cn.alert.shown, 'alert timer did not close the warning')

-- Sound configuration remains functional.
local played
SOUNDKIT = {RAID_WARNING = 42}
PlaySound =
    --- Execute the registered callback.
    ---@param id any Identifier for the selected record, tag, node or build.
    ---@param channel string Addon-message or chat channel identifier.
    function(id, channel) played = {id, channel} end
cn.db.config.sound = true
cn.db.config.soundChoice = 'RAID_WARNING'
cn:PlayAlertSound(true)
assert(played and played[1] == 42 and played[2] == 'Master')

-- Context menu registration is additive and callbacks still work.
local builders = {}
Menu = {
    ModifyMenu =
        --- Execute the registered callback.
        ---@param tag any Tag supplied to this operation.
        ---@param builder any Builder supplied to this operation.
        ---@return table result Result of the operation.
        function(tag, builder)
        builders[tag] = builder
        return {Unregister =
            --- Execute the registered callback.
            function() builders[tag] = nil end}
    end,
}
cn.db.config.contextMenus = true
assert(cn:RegisterMenus())
local root = {buttons = {}}
--- Execute the registered callback.
function root:CreateDivider() self.divider = true end
--- Execute the registered callback.
---@param text any Text supplied to this operation.
---@param callback function Action invoked by the surrounding operation.
function root:CreateButton(text, callback)
    self.buttons[#self.buttons + 1] = {text = text, callback = callback}
end
local opened
cn.OpenEditor =
    --- Execute the registered callback.
    ---@param unusedArgument any Callback argument intentionally not used.
    ---@param name string Character or object name used by this operation.
    function(unusedArgument, name) opened = name end
assert(builders.MENU_UNIT_TARGET)
builders.MENU_UNIT_TARGET(nil, root, {unit = 'target'})
assert(root.divider and #root.buttons == 3)
root.buttons[1].callback()
assert(opened == 'Alice-MoonGuard')

-- Tooltip notes and tags remain additive.
local tooltip = {lines = {}, shown = false}
--- Execute the registered callback.
---@param text any Text supplied to this operation.
function tooltip:AddLine(text) self.lines[#self.lines + 1] = text end
--- Emulate show on the test UI object and retain the state needed by the test.
function tooltip:Show() self.shown = true end
cn.db.config.tooltip = true
cn:TooltipUnit(tooltip, 'target')
assert(tooltip.shown and #tooltip.lines >= 2)
assert(tooltip.lines[1]:find('CharNotes', 1, true))
assert(tooltip.lines[#tooltip.lines]:find('Reliable tank', 1, true))

print('ui_behavior_spec.lua: ok')
