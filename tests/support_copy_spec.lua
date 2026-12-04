-- Mock regression checks for the isolated support copy dialog.
-- These do not verify actual clipboard support in a WoW Forever client.
--- Provide a no-op test double for an optional client operation.
local function noop() end
local frames = {}
--- Create a mock client frame with the methods required by this test.
---@param kind string Operation or record type identifier.
---@param name string Character or object name used by this operation.
---@param parent table Parent UI object for the created region.
---@return any mockFrame Returns `mockFrame`.
local function frame(kind, name, parent)
    local mockFrame = {kind=kind, name=name, parent=parent, children={}, scripts={}, shown=true, text='', focus=false}
    --- Emulate set script on the test UI object and retain the state needed by the test.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function mockFrame:SetScript(event, callback) self.scripts[event] = callback end
    --- Emulate hook script on the test UI object and retain the state needed by the test.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function mockFrame:HookScript(event, callback)
        local previous = self.scripts[event]
        self.scripts[event] =
            --- Execute the registered callback.
            ---@param ... any Remaining arguments supplied by the caller or client callback.
            function(...) if previous then previous(...) end; callback(...) end
    end
    --- Emulate show on the test UI object and retain the state needed by the test.
    function mockFrame:Show()
        self.shown = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    --- Emulate hide on the test UI object and retain the state needed by the test.
    function mockFrame:Hide()
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    --- Return the mock shown state for the test client.
    ---@return any result Returns `self.shown`.
    function mockFrame:IsShown() return self.shown end
    --- Return the mock visible state for the test client.
    ---@return any result Returns `self.shown and (not self.parent or self.parent:IsVisible())`.
    function mockFrame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    --- Emulate set text on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetText(value)
        self.text = value
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
    end
    --- Return the mock text state for the test client.
    ---@return any result Returns `self.text`.
    function mockFrame:GetText() return self.text end
    --- Emulate set focus on the test UI object and retain the state needed by the test.
    function mockFrame:SetFocus() self.focus = true end
    --- Emulate clear focus on the test UI object and retain the state needed by the test.
    function mockFrame:ClearFocus() self.focus = false end
    --- Return the mock focus state for the test client.
    ---@return any result Returns `self.focus`.
    function mockFrame:HasFocus() return self.focus end
    --- Emulate highlight text on the test UI object and retain the state needed by the test.
    ---@param first any First supplied to this operation.
    ---@param last any Last supplied to this operation.
    function mockFrame:HighlightText(first, last) self.highlight = {first,last}; self.highlightCalls = (self.highlightCalls or 0) + 1 end
    --- Execute the registered callback; return `frame('FontString', nil, self)`.
    ---@return any result Returns `frame('FontString', nil, self)`.
    function mockFrame:CreateFontString() return frame('FontString', nil, self) end
    --- Execute the registered callback; return `frame('Texture', nil, self)`.
    ---@return any result Returns `frame('Texture', nil, self)`.
    function mockFrame:CreateTexture() return frame('Texture', nil, self) end
    --- Emulate set width on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetWidth(value) self.width = value end
    --- Emulate set height on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetHeight(value) self.height = value end
    --- Return the mock width state for the test client.
    ---@return any result Returns `self.width or 1024`.
    function mockFrame:GetWidth() return self.width or 1024 end
    --- Return the mock height state for the test client.
    ---@return any result Returns `self.height or 768`.
    function mockFrame:GetHeight() return self.height or 768 end
    --- Emulate set size on the test UI object and retain the state needed by the test.
    ---@param width number Requested width in UI units.
    ---@param height number Requested height in UI units.
    function mockFrame:SetSize(width, height) self.width, self.height = width,height end
    --- Emulate raise on the test UI object and retain the state needed by the test.
    function mockFrame:Raise() end
    setmetatable(mockFrame, {__index=
        --- Execute the registered callback; return `noop`.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param key string Identifier used to select the corresponding record or option.
        ---@return any noop Returns `noop`.
        function(unusedArgument, key)
        if type(key)=='string' and key:match('^[A-Z]') then return noop end
    end})
    if parent then parent.children[#parent.children+1] = mockFrame end
    frames[#frames+1] = mockFrame
    return mockFrame
end
CreateFrame = frame
UIParent = frame('Frame', 'UIParent')
ChatFontNormal = {}
GetLocale =
    --- Execute the registered callback; return `'enUS'`.
    ---@return string text Returns `'enUS'`.
    function() return 'enUS' end
local CN = {VERSION='1.13.11', db={supportId='1234-5678', diagnosticErrors={}}}
CN.IsSecret =
    --- Execute the registered callback; return `false`.
    ---@return boolean false Returns `false`.
    function() return false end
CN.GetDiagnosticErrorReport =
    --- Execute the registered callback; return `nil`.
    ---@return nil result Result of the operation or nil when unavailable.
    function() return nil end
CN.GetDiagnosticLog =
    --- Execute the registered callback; return `{}`.
    ---@return table result Returns `{}`.
    function() return {} end
CN.FormatDiagnosticContext =
    --- Execute the registered callback; return `''`.
    ---@return string text Returns `''`.
    function() return '' end
CN.LogEvent =
    --- Provide an intentionally empty callback for the mocked client.
    function() end
assert(loadfile('CharNotes/Strings.lua'))('ElvUI_CharNotes', CN)
assert(loadfile('CharNotes/SupportUI.lua'))('ElvUI_CharNotes', CN)

--- Create or retrieve the test button.
---@param label any Label supplied to this operation.
---@return any mockFrame Returns `mockFrame`.
local function button(label)
    for unusedIndex, mockFrame in ipairs(frames) do
        if mockFrame.kind=='Button' and mockFrame.text == label then return mockFrame end
    end
    error('Missing button: '..label)
end
--- Invoke the registered click handler to simulate user interaction.
---@param label any Label supplied to this operation.
local function click(label)
    local clickedButton=button(label)
    assert(clickedButton.scripts.OnClick, 'No handler for '..label)
    clickedButton.scripts.OnClick(clickedButton)
end

CN:ShowSupport()
local window = assert(CN.supportWindow)
local foundTitle, panels, labels = false, 0, {}
for unusedIndex, child in ipairs(window.children) do
    if child.kind == 'FontString' then
        labels[child.text] = true
        if child.text == 'CharNotes - ' .. CN.L.SUPPORT .. ' - v1.13.11' then foundTitle = true end
    end
    if child.kind == 'Texture' and child.width == 756 then panels = panels + 1 end
end
assert(foundTitle, 'support window has version without PUNK branding')
assert(panels == 3, 'all three support groups use background textures, not overlay frames')
for unusedIndex, label in ipairs({CN.L.SUPPORT_TITLE, CN.L.SUPPORT_DESCRIPTION, CN.L.SUPPORT_REPORT, CN.L.SUPPORT_LINK}) do
    assert(labels[label], 'visible support field label is missing: ' .. label)
end
--- Collect matching mock descendants by object type.
---@param mockFrame any Mock frame supplied to this operation.
---@param kind string Operation or record type identifier.
---@return number total Returns `total`.
local function descendantsOfType(mockFrame, kind)
    local total = mockFrame.kind == kind and 1 or 0
    for unusedIndex, child in ipairs(mockFrame.children) do total = total + descendantsOfType(child, kind) end
    return total
end
assert(descendantsOfType(window, 'ScrollFrame') == 2, 'only multiline fields get scrollbars')
click(CN.L.SUPPORT_SELECT_LINK)
local popup = assert(CN.supportCopyWindow)
assert(popup:IsShown(), 'copy popup is visible')
assert(popup.activeCopyEdit == popup.linkEdit, 'link uses the isolated copy field')
local link = popup.linkEdit:GetText()
assert(link:find('https://github.com/JimmerNv/Character-Notes/issues/new?',1,true), 'correct GitHub URL')
assert(link:find('support-id=1234-5678',1,true), 'support ID is in URL')
assert(popup.linkEdit:HasFocus(), 'focus is granted on opening')
assert(popup.linkEdit.highlight[2] == #link, 'complete URL selected')

-- A different UI handler steals focus or clears selection after the click.
-- Copy mode should restore focus and selection while the dialog is shown.
popup.linkEdit.focus = false
popup.linkEdit.highlight = nil
popup.copyKeeper.scripts.OnUpdate(popup.copyKeeper, 0.016)
assert(popup.linkEdit:HasFocus(), 'focus recovered after external focus loss')
assert(popup.linkEdit.highlight[2] == #link, 'selection recovered')

popup.linkEdit.scripts.OnEscapePressed(popup.linkEdit)
assert(not popup:IsShown(), 'escape closes copy dialog')
assert(not popup.copyKeeper:IsShown(), 'focus keeper stops when dialog closes')
assert(not popup.linkEdit:HasFocus(), 'copy field releases focus')

click(CN.L.SUPPORT_SELECT_REPORT)
assert(popup.activeCopyEdit==popup.reportEdit, 'report uses multiline copy field')
assert(popup.reportEdit:GetText():find('Support ID: 1234-5678', 1, true), 'report includes anonymous ID')
assert(popup.reportEdit.highlight[2]==#popup.reportEdit:GetText(), 'complete report selected')
popup:Hide()
click(CN.L.SUPPORT_SELECT_ALL)
local all = popup.reportEdit:GetText()
assert(all:find('github.com/JimmerNv/Character-Notes/issues/new',1,true))
assert(all:find('Addon: Character Notes',1,true))
assert(popup.reportEdit.highlight[2] == #all)
popup:Hide()
CN.supportWindow:Hide()
print('PASS: isolated copy dialog, persistent selection, focus recovery, Esc, report & all')
