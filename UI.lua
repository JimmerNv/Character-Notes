local addonName, CN = ...
local translations = CN.L

local ORANGE = '|cffff9855'
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local EDGES = {
    {'TOPLEFT', 'TOPRIGHT'}, {'BOTTOMLEFT', 'BOTTOMRIGHT'},
    {'TOPLEFT', 'BOTTOMLEFT'}, {'TOPRIGHT', 'BOTTOMRIGHT'},
}

-- Use the dark BagCleaner palette on plain frames. Textures work even when
-- SetBackdrop and ElvUI frame templates are unavailable.
--- Apply the CharNotes backdrop, accent and hover appearance to the supplied frame.
---@param frame table UI frame passed to this function.
---@param alpha number Requested opacity.
---@param accent boolean|nil Whether to apply the accent styling.
---@param hovered boolean|nil Whether the control is currently hovered.
local function backdrop(frame, alpha, accent, hovered)
    if not frame.cnBackground then
        local background = frame:CreateTexture(nil, 'BACKGROUND')
        background:SetTexture(WHITE)
        background:SetAllPoints(frame)
        frame.cnBackground = background
        frame.cnEdges = {}
        for edgeIndex, points in ipairs(EDGES) do
            local edge = frame:CreateTexture(nil, 'BORDER')
            edge:SetTexture(WHITE)
            edge:SetPoint(points[1], frame, points[1])
            edge:SetPoint(points[2], frame, points[2])
            if edgeIndex <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
            frame.cnEdges[edgeIndex] = edge
        end
    end
    if hovered then
        frame.cnBackground:SetVertexColor(.19, .21, .26, 1)
    else
        frame.cnBackground:SetVertexColor(.065, .075, .095, alpha or 1)
    end
    for unusedIndex, edge in ipairs(frame.cnEdges) do
        if hovered then edge:SetVertexColor(1, .73, .34, 1)
        elseif accent then edge:SetVertexColor(.93, .59, .25, 1)
        else edge:SetVertexColor(.25, .32, .41, 1) end
    end
end

--- Create a font region with the specified text, size and color.
---@param parent table Parent UI object for the created region.
---@param text string Text to display, insert or process.
---@param size number Requested display size.
---@param color table|nil Optional display color.
---@return table fontString Created label region.
local function label(parent, text, size, color)
    local fontString = parent:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    fontString:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', size or 12, '')
    fontString:SetTextColor(color == 'muted' and .61 or .97, color == 'muted' and .65 or .82, color == 'muted' and .72 or .45)
    fontString:SetText(text or '')
    return fontString
end

--- Create a styled action button with the requested dimensions and click handler.
---@param parent table Parent UI object for the created region.
---@param text string Text to display, insert or process.
---@param frameWidth number Requested frame width in UI units.
---@param frameHeight number Requested frame height in UI units.
---@param action any Action supplied to this operation.
---@param emphasize boolean|nil Whether to use emphasized button styling.
---@return table button Created styled action button.
local function button(parent, text, frameWidth, frameHeight, action, emphasize)
    local buttonFrame = CreateFrame('Button', nil, parent)
    buttonFrame:SetSize(frameWidth, frameHeight or 27)
    local fontString2 = buttonFrame:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    fontString2:SetFont(STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', 12, '')
    fontString2:SetTextColor(1, .83, .39)
    fontString2:SetPoint('CENTER')
    buttonFrame:SetFontString(fontString2)
    buttonFrame:SetText(text)
    buttonFrame.cnAccent = emphasize
    backdrop(buttonFrame, emphasize and .96 or .88, emphasize)
    buttonFrame:SetScript('OnEnter',
        --- Handle pointer entry.
        ---@param self table Object whose state this operation uses.
        function(self) backdrop(self, nil, nil, true) end)
    buttonFrame:SetScript('OnLeave',
        --- Handle pointer exit.
        ---@param self table Object whose state this operation uses.
        function(self) backdrop(self, self.cnAccent and .96 or .88, self.cnAccent) end)
    if action then
        buttonFrame:SetScript('OnClick',
            --- Respond to a click.
            ---@param ... any Remaining arguments supplied by the caller or client callback.
            ---@return string text Returns `action(...)`.
            function(...)
            if CN.LogEvent then CN:LogEvent('UI_BUTTON_CLICKED', 'common-button') end
            return action(...)
        end)
    end
    return buttonFrame
end

--- Attach the addon-owned caret visual to an edit box without replacing native editing behavior.
---@param editBox table Native edit box being edited or resized.
---@param multi boolean Whether the edit box supports multiple lines.
---@return table caret Created visual caret region.
local function attachEditCaret(editBox, multi)
    -- The client caret can disappear against custom backdrops. Draw a steady,
    -- high-contrast insertion mark at the EditBox cursor's actual position.
    local caret = editBox:CreateTexture(nil, 'OVERLAY')
    caret:SetTexture(WHITE)
    caret:SetVertexColor(.30, .72, 1, 1)
    caret:SetSize(3, 16)
    caret:SetPoint('TOPLEFT', editBox, 'TOPLEFT', multi and 4 or 9, multi and -6 or -5)
    caret:Hide()
    editBox:HookScript('OnCursorChanged',
        --- React to cursor movement by has focus.
        ---@param self table Object whose state this operation uses.
        ---@param horizontalOffset number Horizontal anchor offset in UI units.
        ---@param verticalOffset number Vertical anchor offset in UI units.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param height number Requested height in UI units.
        function(self, horizontalOffset, verticalOffset, unusedArgument, height)
        if type(horizontalOffset) ~= 'number' or type(verticalOffset) ~= 'number' then return end
        caret:ClearAllPoints()
        caret:SetPoint('TOPLEFT', self, 'TOPLEFT', horizontalOffset + (multi and 4 or 9), verticalOffset - (multi and 6 or 5))
        caret:SetHeight(math.max(12, math.min(height or 16, 24)))
        if self:HasFocus() then caret:Show() end
    end)
    editBox:HookScript('OnEditFocusGained',
        --- Update state when the editor gains focus.
        function() caret:Show() end)
    editBox:HookScript('OnEditFocusLost',
        --- Update state when the editor loses focus.
        function() caret:Hide() end)
    return caret
end

--- Create a styled native edit box with the requested size and multiline behavior.
---@param parent table Parent UI object for the created region.
---@param frameWidth number Requested frame width in UI units.
---@param frameHeight number Requested frame height in UI units.
---@param multi boolean Whether the edit box supports multiple lines.
---@return table editBox Created native edit box.
local function edit(parent, frameWidth, frameHeight, multi)
    local editBox = CreateFrame('EditBox', nil, parent)
    editBox:SetSize(frameWidth, frameHeight or 27)
    editBox:SetAutoFocus(false)
    editBox:EnableMouse(true)
    if multi and editBox.SetAltArrowKeyMode then editBox:SetAltArrowKeyMode(false) end
    if multi and editBox.SetHistoryLines then editBox:SetHistoryLines(0) end
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetTextColor(.94, .96, .99)
    editBox:SetTextInsets(multi and 4 or 9, multi and 4 or 9, multi and 6 or 5, multi and 6 or 5)
    attachEditCaret(editBox, multi)
    if multi then
        editBox:SetMultiLine(true)
        editBox:SetMaxLetters(0)
        editBox:SetJustifyH('LEFT')
        editBox:SetJustifyV('TOP')
        editBox:SetScript('OnEscapePressed',
            --- Handle Escape in the edit box by clear focus.
            ---@param self table Object whose state this operation uses.
            function(self) self:ClearFocus() end)
    else
        backdrop(editBox, .82)
        editBox:SetScript('OnEnterPressed',
            --- Handle Enter in the edit box by clear focus.
            ---@param self table Object whose state this operation uses.
            function(self) self:ClearFocus() end)
        editBox:SetScript('OnEscapePressed',
            --- Handle Escape in the edit box by clear focus.
            ---@param self table Object whose state this operation uses.
            function(self) self:ClearFocus() end)
    end
    return editBox
end

--- Create a check control with the supplied click handler.
---@param parent table Parent UI object for the created region.
---@param onClick function Callback invoked by a click.
---@return table checkbox Created check control.
local function check(parent, onClick)
    local buttonFrame = CreateFrame('CheckButton', nil, parent)
    buttonFrame:SetSize(19, 19)
    backdrop(buttonFrame, .93)
    local iconTexture = buttonFrame:CreateTexture(nil, 'ARTWORK')
    iconTexture:SetTexture(WHITE)
    iconTexture:SetVertexColor(1, .66, .26)
    iconTexture:SetPoint('TOPLEFT', 4, -4)
    iconTexture:SetPoint('BOTTOMRIGHT', -4, 4)
    buttonFrame:SetCheckedTexture(iconTexture)
    if onClick then
        buttonFrame:SetScript('OnClick',
            --- Respond to a click.
            ---@param ... any Remaining arguments supplied by the caller or client callback.
            ---@return string text Returns `onClick(...)`.
            function(...)
            if CN.LogEvent then CN:LogEvent('UI_BUTTON_CLICKED', 'checkbox') end
            return onClick(...)
        end)
    end
    return buttonFrame
end

--- Attach scroll controls to the supplied scroll frame and return the function that refreshes their range and state.
---@param box table UI container or scroll control.
---@param scroll table Native scroll frame.
---@param child table Content region owned by the scroll frame.
---@param increment number Distance scrolled per mouse-wheel step.
---@return function refresh Callback to refresh the scrollbar range and position.
local function addScrollControl(box, scroll, child, increment)
    local rail = CreateFrame('Slider', nil, box)
    rail:SetWidth(7)
    rail:SetPoint('TOPRIGHT', box, 'TOPRIGHT', -5, -8)
    rail:SetPoint('BOTTOMRIGHT', box, 'BOTTOMRIGHT', -5, 8)
    rail:SetOrientation('VERTICAL')
    rail:SetMinMaxValues(0, 0)
    rail:SetValueStep(1)
    local track = rail:CreateTexture(nil, 'BACKGROUND')
    track:SetTexture(WHITE)
    track:SetVertexColor(.20, .23, .29, .9)
    track:SetAllPoints()
    rail:SetThumbTexture(WHITE)
    local thumb = rail:GetThumbTexture()
    if thumb then thumb:SetSize(7, 33); thumb:SetVertexColor(.65, .70, .77, 1) end
    local refreshing = false
    --- Update the scroll range and control state for the current child dimensions.
    local function refresh()
        if refreshing then return end
        refreshing = true
        local max = math.max(0, (child:GetHeight() or 0) - (scroll:GetHeight() or 0))
        rail:SetMinMaxValues(0, max)
        if max < 1 then
            scroll:SetVerticalScroll(0)
            rail:Hide()
        else
            rail:Show()
            local fieldValue = math.min(math.max(0, scroll:GetVerticalScroll() or 0), max)
            scroll:SetVerticalScroll(fieldValue)
            rail:SetValue(fieldValue)
        end
        refreshing = false
    end
    rail:SetScript('OnValueChanged',
        --- React to a control value change.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param value any Value supplied by the caller.
        function(unusedArgument, value)
        if not refreshing and math.abs((scroll:GetVerticalScroll() or 0) - value) > .5 then
            scroll:SetVerticalScroll(value)
        end
    end)
    --- Scroll the associated content by the configured mouse-wheel increment.
    ---@param unusedArgument any Callback argument intentionally not used.
    ---@param delta number Requested rank change or scroll delta.
    local function wheel(unusedArgument, delta)
        local unusedValue, max = rail:GetMinMaxValues()
        local current = scroll:GetVerticalScroll() or 0
        local newValue = math.min(max or 0, math.max(0, current - delta * (increment or 35)))
        scroll:SetVerticalScroll(newValue)
        rail:SetValue(newValue)
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript('OnMouseWheel', wheel)
    -- The EditBox fills the viewport and receives mouse events itself. Forward
    -- its wheel events to the same scroll handler used by the ScrollFrame.
    child:EnableMouseWheel(true)
    child:SetScript('OnMouseWheel', wheel)
    scroll:SetScript('OnVerticalScroll',
        --- Handle OnVerticalScroll from the client.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param value any Value supplied by the caller.
        function(unusedArgument, value)
        if not refreshing and math.abs(rail:GetValue() - value) > .5 then
            rail:SetValue(value)
        end
    end)
    scroll:SetScript('OnSizeChanged',
        --- Handle OnSizeChanged from the client.
        function() refresh() end)
    return refresh
end

--- Adjust editor and scroll dimensions to fit the current text while respecting the minimum height.
---@param editBox table Native edit box being edited or resized.
---@param scroll table Native scroll frame.
---@param refresh any Refresh supplied to this operation.
---@param minimum number Minimum editor content height.
local function resizeEditToContent(editBox, scroll, refresh, minimum)
    local value = editBox:GetText() or ''
    local calc = 0
    if editBox.GetStringHeight then
        local success, stringHeight = pcall(editBox.GetStringHeight, editBox)
        if success and type(stringHeight) == 'number' then calc = stringHeight end
    end
    -- GetStringHeight may be unavailable on some Forever forks.
    local unusedValue, newlines = value:gsub('\n', '\n')
    local approxLines = newlines + math.ceil(#value / 48)
    local height = math.max(minimum or 220, calc + 22, (approxLines + 2) * 15)
    if math.abs((editBox:GetHeight() or 0) - height) > 1 then editBox:SetHeight(height) end
    if refresh then refresh() end
end

--- Create and position a visual divider in the parent frame.
---@param parent table Parent UI object for the created region.
---@param horizontalOffset number Horizontal anchor offset in UI units.
---@param verticalOffset number Vertical anchor offset in UI units.
---@param width number Requested width in UI units.
---@return table divider Created divider texture.
local function separator(parent, horizontalOffset, verticalOffset, width)
    local line = parent:CreateTexture(nil, 'ARTWORK')
    line:SetTexture(WHITE)
    line:SetVertexColor(.32, .36, .43, .75)
    line:SetSize(width, 1)
    line:SetPoint('TOPLEFT', horizontalOffset, verticalOffset)
    return line
end

CN.widgets = {button = button, label = label, edit = edit, backdrop = backdrop,
    scroll = addScrollControl, resizeEdit = resizeEditToContent, attachCaret = attachEditCaret}

--- Refresh visible UI labels and text resources for the selected language.
function CN:ApplyLanguageTheme()
    if not self.headerBlue or not self.headerYellow then return end
    local russian = self.locale == 'ruRU'
    if russian then
        self.headerBlue:Show()
        self.headerYellow:Show()
        self.headerTitle:SetTextColor(1, 1, 1)
        self.headerSubtitle:SetText('Slava Ukraini!  •  Слава Україні!')
        self.headerSubtitle:SetTextColor(.02, .13, .25)
    else
        self.headerBlue:Hide()
        self.headerYellow:Hide()
        self.headerTitle:SetTextColor(.97, .82, .45)
        self.headerSubtitle:SetText(translations.SUBTITLE)
        self.headerSubtitle:SetTextColor(.61, .65, .72)
    end
end

--- Create the standalone Character Notes windows and attach their controls and handlers once.
function CN:InitializeUI()
    if self.window then return end
    local dialogWindow = CreateFrame('Frame', 'ElvUICharNotesWindow', UIParent)
    dialogWindow:SetSize(800, 590)
    dialogWindow:SetPoint('CENTER')
    dialogWindow:SetFrameStrata('DIALOG')
    dialogWindow:SetMovable(true)
    dialogWindow:EnableMouse(true)
    dialogWindow:RegisterForDrag('LeftButton')
    dialogWindow:SetScript('OnDragStart', dialogWindow.StartMoving)
    dialogWindow:SetScript('OnDragStop', dialogWindow.StopMovingOrSizing)
    backdrop(dialogWindow)
    dialogWindow:Hide()
    self.window = dialogWindow

    local headerBlue = dialogWindow:CreateTexture(nil, 'BACKGROUND', nil, 1)
    headerBlue:SetTexture(WHITE)
    headerBlue:SetVertexColor(0, .341, .718, 1)
    headerBlue:SetPoint('TOPLEFT', dialogWindow, 'TOPLEFT', 1, -1)
    headerBlue:SetPoint('TOPRIGHT', dialogWindow, 'TOPRIGHT', -1, -1)
    headerBlue:SetHeight(30)
    headerBlue:Hide()
    self.headerBlue = headerBlue
    local headerYellow = dialogWindow:CreateTexture(nil, 'BACKGROUND', nil, 1)
    headerYellow:SetTexture(WHITE)
    headerYellow:SetVertexColor(1, .843, 0, 1)
    headerYellow:SetPoint('TOPLEFT', dialogWindow, 'TOPLEFT', 1, -31)
    headerYellow:SetPoint('TOPRIGHT', dialogWindow, 'TOPRIGHT', -1, -31)
    headerYellow:SetHeight(30)
    headerYellow:Hide()
    self.headerYellow = headerYellow

    local title = label(dialogWindow, 'CharNotes  v' .. tostring(self.VERSION or ''), 16)
    title:SetPoint('TOPLEFT', 20, -16)
    self.headerTitle = title
    local subtitle = label(dialogWindow, translations.SUBTITLE, 11, 'muted')
    subtitle:SetPoint('TOPLEFT', 21, -40)
    self.headerSubtitle = subtitle
    local close = button(dialogWindow, 'X', 26, 26,
        --- Execute the registered callback by hide.
        function() dialogWindow:Hide() end)
    close:SetPoint('TOPRIGHT', -13, -12)
    local options = button(dialogWindow, translations.OPTIONS, 89, 26,
        --- Execute the registered callback by show options.
        function() CN:ShowOptions() end)
    options:SetPoint('RIGHT', close, 'LEFT', -9, 0)
    local journal = button(dialogWindow, translations.GENERAL_NOTES, 155, 26,
        --- Execute the registered callback by show notebook.
        function() CN:ShowNotebook() end)
    local planner = button(dialogWindow, translations.TALENT_PLANNER, 155, 26,
        --- Execute the registered callback by show talent planner.
        function() CN:ShowTalentPlanner() end)
    planner:SetPoint('RIGHT', options, 'LEFT', -8, 0)
    journal:SetPoint('RIGHT', planner, 'LEFT', -8, 0)
    local support = button(dialogWindow, translations.SUPPORT, 88, 26,
        --- Execute the registered callback by show support.
        function() CN:ShowSupport() end)
    support:SetPoint('RIGHT', journal, 'LEFT', -8, 0)
    dialogWindow:SetClampedToScreen(true)
    dialogWindow:HookScript('OnShow',
        --- Refresh or initialize state when the window is shown by set scale.
        function()
        dialogWindow:SetScale(math.min(1, (UIParent:GetWidth()-12)/800, (UIParent:GetHeight()-12)/590))
    end)
    dialogWindow:HookScript('OnHide',
        --- Handle the window being hidden by close note views.
        function() CN:CloseNoteViews() end)
    separator(dialogWindow, 19, -62, 762)
    self:ApplyLanguageTheme()

    local listHeading = label(dialogWindow, translations.PLAYERS_HEADER, 12)
    listHeading:SetPoint('TOPLEFT', 21, -79)
    local listCount = label(dialogWindow, '', 11, 'muted')
    listCount:SetPoint('TOPRIGHT', -522, -80)
    listCount:SetJustifyH('RIGHT')
    self.listCount = listCount
    local search = edit(dialogWindow, 259, 28, false)
    search:SetPoint('TOPLEFT', 20, -103)
    self.search = search
    local hint = label(search, translations.SEARCH_HINT, 11, 'muted')
    hint:SetPoint('LEFT', 10, 0)
    search:SetScript('OnTextChanged',
        --- React to an edit-box text change by refresh list.
        ---@param editBox table Native edit box being edited or resized.
        function(editBox)
        hint:SetShown(editBox:GetText() == '')
        CN:RefreshList()
    end)
    search:HookScript('OnEditFocusGained',
        --- Update state when the editor gains focus.
        function() hint:Hide() end)
    search:HookScript('OnEditFocusLost',
        --- Update state when the editor loses focus.
        ---@param editBox table Native edit box being edited or resized.
        function(editBox) hint:SetShown(editBox:GetText() == '') end)
    self.searchHint = hint

    local listPane = CreateFrame('Frame', nil, dialogWindow)
    listPane:SetPoint('TOPLEFT', 20, -144)
    listPane:SetSize(259, 312)
    backdrop(listPane, .57)
    self.listPane = listPane
    local listScroll = CreateFrame('ScrollFrame', nil, listPane)
    listScroll:SetPoint('TOPLEFT', 7, -7)
    listScroll:SetPoint('BOTTOMRIGHT', -18, 7)
    local listContent = CreateFrame('Frame', nil, listScroll)
    listContent:SetSize(229, 1)
    listScroll:SetScrollChild(listContent)
    self.listContent = listContent
    self.listScroll = listScroll
    self.listButtons = {}
    self.refreshListScroll = addScrollControl(listPane, listScroll, listContent, 35)
    local empty = label(listPane, translations.EMPTY_LIST, 11, 'muted')
    empty:SetPoint('TOPLEFT', 14, -18)
    empty:SetWidth(213)
    self.emptyListLabel = empty

    local nameTitle = label(dialogWindow, translations.CHARACTER_HEADER, 12)
    nameTitle:SetPoint('TOPLEFT', 298, -79)
    local nameEdit = edit(dialogWindow, 482, 28, false)
    nameEdit:SetPoint('TOPLEFT', 298, -103)
    nameEdit:SetMaxLetters(128)
    nameEdit:SetScript('OnTextChanged',
        --- React to an edit-box text change by update ignore ui.
        function() CN:UpdateIgnoreUI() end)
    self.nameEdit = nameEdit

    local punk = check(dialogWindow)
    punk:SetPoint('TOPLEFT', 299, -148)
    punk:SetChecked(false)
    self.punkCheck = punk
    local punkLabel = label(dialogWindow, translations.PUNK_HINT, 12)
    punkLabel:SetPoint('LEFT', punk, 'RIGHT', 9, 0)
    local ignored = check(dialogWindow)
    ignored:SetPoint('TOPLEFT', 545, -148)
    self.ignoreCheck = ignored
    local ignoredLabel = label(dialogWindow, translations.IGNORE_HINT, 12)
    ignoredLabel:SetPoint('LEFT', ignored, 'RIGHT', 8, 0)
    local targetButton = button(dialogWindow, translations.USE_TARGET, 112, 27,
        --- Execute the registered callback by from unit, open editor, print.
        function()
        local unusedValue, name = CN:FromUnit('target')
        if name then
            CN:OpenEditor(name)
        else
            CN:Print(translations.TARGET_UNREADABLE)
        end
    end)
    targetButton:SetPoint('TOPLEFT', 668, -143)

    local noteTitle = label(dialogWindow, translations.NOTE_HEADER, 12)
    noteTitle:SetPoint('TOPLEFT', 298, -179)
    local count = label(dialogWindow, translations.NOTE_SIZE:format(0), 11, 'muted')
    count:SetPoint('TOPRIGHT', -21, -180)
    self.noteCounter = count
    local noteBox = CreateFrame('Frame', nil, dialogWindow)
    noteBox:SetPoint('TOPLEFT', 298, -201)
    noteBox:SetSize(482, 215)
    backdrop(noteBox, .65)
    local noteScroll = CreateFrame('ScrollFrame', nil, noteBox)
    noteScroll:SetPoint('TOPLEFT', 9, -9)
    noteScroll:SetPoint('BOTTOMRIGHT', -18, 9)
    local note = edit(noteScroll, 449, 197, true)
    noteScroll:SetScrollChild(note)
    self.noteEdit = note
    self.noteScroll = noteScroll
    self.refreshNoteScroll = addScrollControl(noteBox, noteScroll, note, 38)
    note:SetScript('OnTextChanged',
        --- React to an edit-box text change by get text.
        ---@param self table Object whose state this operation uses.
        function(self)
        resizeEditToContent(self, noteScroll, CN.refreshNoteScroll, 196)
        local len = #(self:GetText() or '')
        count:SetText(translations.NOTE_SIZE:format(len))
        if len > 1200 then count:SetTextColor(1, .37, .38) else count:SetTextColor(.65, .69, .76) end
    end)
    note:HookScript('OnCursorChanged',
        --- React to cursor movement.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param cursorX any Cursor x supplied to this operation.
        ---@param cursorY any Cursor y supplied to this operation.
        ---@param width number Requested width in UI units.
        ---@param height number Requested height in UI units.
        function(unusedArgument, cursorX, cursorY, width, height)
        if type(cursorY) ~= 'number' or type(height) ~= 'number' then return end
        local offset = noteScroll:GetVerticalScroll() or 0
        local top, bottom = -cursorY, -cursorY + height
        local target = offset
        if top < offset then target = math.max(0, top - 7)
        elseif bottom > offset + noteScroll:GetHeight() then
            target = bottom - noteScroll:GetHeight() + 8
        end
        if math.abs(target - offset) > 1 then noteScroll:SetVerticalScroll(target) end
    end)

    local tags = button(dialogWindow, translations.EDIT_TAGS, 105, 31,
        --- Execute the registered callback by show tag manager.
        function() CN:ShowTagManager() end)
    tags:SetPoint('TOPLEFT', 298, -429)
    local tagSummary = CreateFrame('Frame', nil, dialogWindow)
    tagSummary:SetPoint('LEFT', tags, 'RIGHT', 9, 0)
    tagSummary:SetSize(368, 31)
    self.tagSummary = tagSummary
    self.tagSummaryIcons = {}
    self.editorTags = {}

    local save = button(dialogWindow, translations.SAVE, 107, 31,
        --- Execute the registered callback by save editor.
        function() CN:SaveEditor() end, true)
    save:SetPoint('TOPLEFT', 298, -483)
    local deleteButton = button(dialogWindow, translations.REMOVE, 103, 31,
        --- Execute the registered callback by delete editor.
        function() CN:DeleteEditor() end)
    deleteButton:SetPoint('LEFT', save, 'RIGHT', 8, 0)
    local newButton = button(dialogWindow, translations.NEW, 69, 31,
        --- Execute the registered callback by open editor.
        function() CN:OpenEditor('') end)
    newButton:SetPoint('LEFT', deleteButton, 'RIGHT', 8, 0)
    local share = button(dialogWindow, translations.SHARE_WITH_GUILD, 155, 31,
        --- Execute the registered callback by ask share guild.
        function()
        CN:AskShareGuild(CN.nameEdit:GetText())
    end)
    share:SetPoint('LEFT', newButton, 'RIGHT', 8, 0)

    separator(dialogWindow, 19, -529, 762)
    local exp = button(dialogWindow, translations.EXPORT, 105, 29,
        --- Execute the registered callback by show transfer.
        function() CN:ShowTransfer(false) end)
    exp:SetPoint('TOPLEFT', 20, -544)
    local imp = button(dialogWindow, translations.IMPORT, 105, 29,
        --- Execute the registered callback by show transfer.
        function() CN:ShowTransfer(true) end)
    imp:SetPoint('LEFT', exp, 'RIGHT', 7, 0)
    local inbox = button(dialogWindow, translations.GUILD_INBOX, 138, 29,
        --- Execute the registered callback by show guild inbox.
        function() CN:ShowGuildInbox() end)
    inbox:SetPoint('LEFT', imp, 'RIGHT', 7, 0)
    local soundText = label(dialogWindow, translations.ALERT_SOUND, 11)
    soundText:SetPoint('TOPLEFT', 405, -553)
    local sound = button(dialogWindow, '', 157, 29,
        --- Execute the registered callback by cycle sound.
        function() CN:CycleSound() end)
    sound:SetPoint('TOPLEFT', 467, -544)
    self.soundCycleButton = sound
    local test = button(dialogWindow, translations.TEST, 58, 29,
        --- Execute the registered callback by play alert sound.
        function() CN:PlayAlertSound(true) end)
    test:SetPoint('LEFT', sound, 'RIGHT', 7, 0)
    local enabled = check(dialogWindow,
        --- Execute the registered callback by set option, get checked.
        ---@param buttonFrame table Button UI object.
        function(buttonFrame)
        CN:SetOption('sound', not not buttonFrame:GetChecked())
    end)
    enabled:SetPoint('LEFT', test, 'RIGHT', 10, 0)
    self.soundEnableCheck = enabled
    local enabledText = label(dialogWindow, translations.ON, 11, 'muted')
    enabledText:SetPoint('LEFT', enabled, 'RIGHT', 5, 0)
    local footer = label(dialogWindow, translations.FOOTER, 10, 'muted')
    footer:SetPoint('BOTTOMLEFT', 21, 5)
    self:UpdateSoundUI()
    self:RefreshList()

    local alert = CreateFrame('Frame', nil, UIParent)
    alert:SetSize(440, 108)
    alert:SetPoint('TOP', 0, -138)
    alert:SetFrameStrata('TOOLTIP')
    backdrop(alert, 1, true)
    alert:Hide()
    local warning = label(alert, translations.POPUP_WARNING, 15)
    warning:SetPoint('TOP', 0, -12)
    local who = label(alert, '', 14)
    who:SetPoint('TOP', 0, -43)
    local reason = label(alert, '', 11)
    reason:SetPoint('TOP', 0, -70)
    reason:SetWidth(412)
    reason:SetJustifyH('CENTER')
    reason:SetWordWrap(true)
    local dismiss = button(alert, 'X', 23, 23,
        --- Execute the registered callback.
        function() alert:Hide() end)
    dismiss:SetPoint('TOPRIGHT', -5, -5)
    self.alert = alert
    self.alertName = who
    self.alertReason = reason

    -- Forever announces the game menu after showing it. Close our own
    -- dialogs so a frame above the game menu cannot intercept its clicks.
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback('GameMenuFrame.Shown',
            --- Handle GameMenuFrame.Shown from the client.
            function()
            for unusedIndex, name in ipairs({'window', 'transfer', 'guildInboxWindow', 'guildInboxDetail', 'guildShareConfirm', 'tagManager', 'alert'}) do
                local frame = CN[name]
                if frame then frame:Hide() end
            end
            CN.pendingGuildShareName = nil
        end, self)
    end
end

--- Refresh the current character editor's assigned tag controls.
function CN:RefreshEditorTags()
    if not self.tagSummary then return end
    local fakeEntry = {tags = self.editorTags or {}}
    local tags = self:TagsForEntry(fakeEntry)
    for index, tag in ipairs(tags) do
        local icon = self.tagSummaryIcons[index]
        if not icon then
            icon = CreateFrame('Button', nil, self.tagSummary)
            icon:SetSize(25, 25)
            icon.texture = icon:CreateTexture(nil, 'ARTWORK')
            icon.texture:SetAllPoints()
            icon:SetScript('OnEnter',
                --- Handle pointer entry.
                ---@param frame table UI frame passed to this function.
                function(frame)
                if GameTooltip then
                    GameTooltip:SetOwner(frame, 'ANCHOR_TOP')
                    GameTooltip:SetText(frame.tagName or '', 1, .75, .3)
                    GameTooltip:Show()
                end
            end)
            icon:SetScript('OnLeave',
                --- Handle pointer exit.
                function() if GameTooltip then GameTooltip:Hide() end end)
            self.tagSummaryIcons[index] = icon
        end
        icon:ClearAllPoints()
        icon:SetPoint('LEFT', self.tagSummary, 'LEFT', (index - 1) * 29, 0)
        icon.texture:SetTexture(tag.icon)
        icon.tagName = tag.name
        icon:Show()
    end
    for index = #tags + 1, #self.tagSummaryIcons do self.tagSummaryIcons[index]:Hide() end
end

--- Refresh the displayed sound selection and dependent options.
function CN:UpdateSoundUI()
    if not self.db then return end
    local sound = self:SelectedSound()
    if self.soundCycleButton then self.soundCycleButton:SetText(translations[sound.titleKey] .. '  >') end
    if self.soundEnableCheck then self.soundEnableCheck:SetChecked(self.db.config.sound) end
    if self.soundChoices then
        for key, box in pairs(self.soundChoices) do box:SetChecked(key == sound.key) end
    end
end

--- Refresh the displayed language selection and localized labels.
function CN:UpdateLanguageUI()
    if self.languageDropdown then self.languageDropdown:Update() end
    self:ApplyLanguageTheme()
end

--- Create a positioned, labeled options checkbox and attach its change callback.
---@param panel any Panel supplied to this operation.
---@param text string Text to display, insert or process.
---@param verticalOffset number Vertical anchor offset in UI units.
---@param onClick function Callback invoked by a click.
---@return table checkbox Created labeled options checkbox.
local function optionCheck(panel, text, verticalOffset, onClick)
    local box = check(panel, onClick)
    box:SetPoint('TOPLEFT', 17, -verticalOffset)
    local caption = label(panel, text, 12)
    caption:SetPoint('LEFT', box, 'RIGHT', 9, 0)
    return box
end

--- Create or display the standalone options window.
function CN:ShowOptions()
    self:ShowWindow()
    if not self.window then return end
    if not self.optionsPanel then
        local panel = CreateFrame('Frame', nil, self.window)
        panel:SetSize(362, 455)
        panel:SetPoint('TOPRIGHT', self.window, 'TOPRIGHT', -19, -66)
        panel:EnableMouse(true)
        backdrop(panel)
        panel:Hide()
        self.optionsPanel = panel
        self.window:HookScript('OnHide',
            --- Handle the window being hidden.
            function() panel:Hide() end)

        local title = label(panel, translations.OPTIONS_TITLE, 15)
        title:SetPoint('TOPLEFT', 16, -13)
        local close = button(panel, 'X', 24, 24,
            --- Execute the registered callback.
            function() panel:Hide() end)
        close:SetPoint('TOPRIGHT', -9, -9)

        local languageHeading = label(panel, translations.LANGUAGE, 12)
        languageHeading:SetPoint('TOPLEFT', 16, -47)
        local dropdown = CreateFrame('DropdownButton', nil, panel, 'WowStyle2DropdownTemplate')
        dropdown:SetWidth(154)
        dropdown:SetPoint('TOPRIGHT', -20, -40)
        dropdown:SetupMenu(
            --- Execute the registered callback by set language.
            ---@param unusedArgument any Callback argument intentionally not used.
            ---@param menu any Menu supplied to this operation.
            function(unusedArgument, menu)
            --- Check whether a language is the current configured language.
            ---@param language string Requested language selection.
            ---@return boolean selected Whether the supplied language is selected.
            local function isSelected(language)
                return CN.db.config.language == language
            end
            --- Apply the selected language through the existing configuration API.
            ---@param language string Requested language selection.
            local function selectLanguage(language)
                CN:SetLanguage(language)
            end
            for unusedIndex, language in ipairs(CN.LANGUAGE_ORDER) do
                menu:CreateRadio(translations[CN.LANGUAGE_LABEL_KEYS[language]], isSelected, selectLanguage, language)
            end
            if #CN.LANGUAGE_ORDER > 7 then menu:SetScrollMode(180) end
        end)
        self.languageDropdown = dropdown
        local reloadHint = label(panel, translations.LANGUAGE_RELOAD, 10, 'muted')
        reloadHint:SetPoint('TOPLEFT', 16, -73)
        separator(panel, 16, -92, 330)

        local heading = label(panel, translations.SOUND_ON_JOIN, 12, 'muted')
        heading:SetPoint('TOPLEFT', 16, -131)
        local preview = button(panel, translations.PREVIEW, 99, 24,
            --- Execute the registered callback by play alert sound.
            function() CN:PlayAlertSound(true) end)
        preview:SetPoint('TOPRIGHT', -16, -126)
        self.soundChoices = {}
        for soundIndex, sound in ipairs(self.SOUNDS) do
            local key = sound.key
            self.soundChoices[key] = optionCheck(panel, translations[sound.titleKey], 160 + (soundIndex - 1) * 24,
                --- Execute the registered callback by set sound choice.
                function()
                CN:SetSoundChoice(key)
            end)
        end

        separator(panel, 16, -278, 330)
        local appearance = label(panel, translations.DISPLAY_OPTIONS, 12, 'muted')
        appearance:SetPoint('TOPLEFT', 16, -290)
        self.optionChecks = {}
        local options = {
            {'sound', translations.ENABLE_GROUP_SOUND, 101},
            {'popup', translations.GROUP_POPUP, 314},
            {'border', translations.PUNK_BORDER, 341},
            {'tooltip', translations.TOOLTIP_NOTE, 368},
            {'alertAnyNote', translations.ALERT_ALL_NOTES, 395},
            {'contextMenus', translations.PLAYER_MENUS, 422},
        }
        for unusedIndex, option in ipairs(options) do
            local key = option[1]
            self.optionChecks[key] = optionCheck(panel, option[2], option[3],
                --- Execute the registered callback by set option.
                ---@param box table UI container or scroll control.
                function(box)
                CN:SetOption(key, not not box:GetChecked())
            end)
        end

    end
    for key, box in pairs(self.optionChecks) do box:SetChecked(self.db.config[key]) end
    self:UpdateSoundUI()
    self:UpdateLanguageUI()
    self.optionsPanel:SetFrameLevel(self.window:GetFrameLevel() + 15)
    self.optionsPanel:Show()
end

--- Refresh the character note list from the active search and selection state.
function CN:RefreshList()
    if not self.listContent or not self.db then return end
    local searchQuery = self.search and self.search:GetText() or ''
    local items = self:EntryList(searchQuery)
    local holder = self.listContent
    holder:SetHeight(math.max(1, #items * 31))
    if self.listCount then self.listCount:SetText((#items == 1 and translations.ONE_ENTRY or translations.MANY_ENTRIES):format(#items)) end
    if self.emptyListLabel then
        self.emptyListLabel:SetShown(#items == 0)
        self.emptyListLabel:SetText(searchQuery ~= '' and translations.EMPTY_SEARCH or translations.EMPTY_LIST)
    end
    for rowIndex, entry in ipairs(items) do
        local rowButton = self.listButtons[rowIndex]
        if not rowButton then
            rowButton = CreateFrame('Button', nil, holder)
            rowButton:SetSize(229, 29)
            local background = rowButton:CreateTexture(nil, 'BACKGROUND')
            background:SetAllPoints()
            background:SetTexture(WHITE)
            rowButton.bg = background
            local name = rowButton:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
            name:SetPoint('LEFT', 9, 0)
            name:SetWidth(209)
            name:SetJustifyH('LEFT')
            rowButton.text = name
            rowButton:SetScript('OnEnter',
                --- Handle pointer entry.
                ---@param self table Object whose state this operation uses.
                function(self) self.bg:SetVertexColor(.27, .30, .39, .95) end)
            rowButton:SetScript('OnLeave',
                --- Handle pointer exit.
                ---@param self table Object whose state this operation uses.
                function(self)
                if self.selected then self.bg:SetVertexColor(.25, .27, .35, .92)
                else self.bg:SetVertexColor(.15, .17, .22, .86) end
            end)
            self.listButtons[rowIndex] = rowButton
        end
        rowButton:ClearAllPoints()
        rowButton:SetPoint('TOPLEFT', holder, 'TOPLEFT', 0, -(rowIndex - 1) * 31)
        rowButton.text:SetText((entry.punk and ORANGE .. '[PUNK]|r  ' or '') ..
            (self:IsPlayerIgnored(entry.name) and '|cff7fb4ff' .. translations.IGNORE_MARKER .. '|r  ' or '') ..
            (entry.name or '?'))
        local currentKey = self.currentName and self:Normalize(self.currentName)
        local itemKey = self:Normalize(entry.name or '')
        rowButton.selected = currentKey ~= nil and currentKey == itemKey
        if rowButton.selected then rowButton.bg:SetVertexColor(.25, .27, .35, .92)
        else rowButton.bg:SetVertexColor(.15, .17, .22, .86) end
        rowButton:SetScript('OnClick',
            --- Respond to a click by open editor.
            function() CN:OpenEditor(entry.name) end)
        rowButton:Show()
    end
    for i = #items + 1, #self.listButtons do self.listButtons[i]:Hide() end
    if self.refreshListScroll then self.refreshListScroll() end
end

--- Create or show the main character notes window and refresh its contents.
function CN:ShowWindow()
    if not self.window then return end
    self:CloseNoteViews()
    self.window:Show()
    self.window:Raise()
    self:RefreshList()
end

--- Load the given player's note and tag assignments into the character editor.
---@param name string Name used to resolve the requested record or UI object.
function CN:OpenEditor(name)
    self:ShowWindow()
    name = name or ''
    local entry = self:Get(name)
    self.currentName = (entry and entry.name) or name
    self.nameEdit:SetText(self.currentName)
    self.noteEdit:SetText(entry and entry.note or '')
    self.punkCheck:SetChecked(entry and entry.punk or false)
    self.ignoreCheck:SetChecked(name ~= '' and self:IsPlayerIgnored(self.currentName) or false)
    self.editorTags = self:CloneTagIds(entry and entry.tags)
    self:RefreshEditorTags()
    if self.noteScroll then self.noteScroll:SetVerticalScroll(0) end
    self.nameEdit:ClearFocus()
    self.noteEdit:ClearFocus()
    self:RefreshList()
end

--- Validate and save the current editor contents through the character-note storage API.
function CN:SaveEditor()
    local name = self.nameEdit:GetText()
    local success, errorMessage = self:Store(name, self.noteEdit:GetText(), self.punkCheck:GetChecked(), self.editorTags)
    if not success then self:Print(errorMessage); return end
    self:SetPlayerIgnored(name, self.ignoreCheck:GetChecked())
    self.currentName = name
    self:Print(translations.NOTE_SAVED)
    self:RefreshList()
end

--- Delete the character note selected in the editor through the existing confirmation/action flow.
function CN:DeleteEditor()
    local name = self.nameEdit:GetText()
    if name == '' then return end
    self:Delete(name)
    self.currentName = nil
    self.nameEdit:SetText('')
    self.noteEdit:SetText('')
    self.punkCheck:SetChecked(false)
    self.ignoreCheck:SetChecked(false)
    self.editorTags = {}
    self:RefreshEditorTags()
    self:Print(translations.NOTE_REMOVED)
    self:RefreshList()
end

--- Create or display the custom-tag management window.
function CN:ShowTagManager()
    if not self.tagManager then
        local tagManagerWindow = CreateFrame('Frame', 'ElvUICharNotesTagManager', UIParent)
        tagManagerWindow:SetSize(760, 630)
        tagManagerWindow:SetPoint('CENTER', 0, 20)
        tagManagerWindow:SetFrameStrata('FULLSCREEN_DIALOG')
        tagManagerWindow:SetMovable(true)
        tagManagerWindow:EnableMouse(true)
        tagManagerWindow:RegisterForDrag('LeftButton')
        tagManagerWindow:SetScript('OnDragStart', tagManagerWindow.StartMoving)
        tagManagerWindow:SetScript('OnDragStop', tagManagerWindow.StopMovingOrSizing)
        backdrop(tagManagerWindow)
        tagManagerWindow:Hide()
        self.tagManager = tagManagerWindow

        local title = label(tagManagerWindow, translations.TAG_MANAGER_TITLE, 16)
        title:SetPoint('TOPLEFT', 18, -16)
        local hint = label(tagManagerWindow, translations.TAG_MANAGER_HINT, 11, 'muted')
        hint:SetPoint('TOPLEFT', 19, -42)
        local close = button(tagManagerWindow, 'X', 26, 26,
            --- Execute the registered callback by hide.
            function() tagManagerWindow:Hide() end)
        close:SetPoint('TOPRIGHT', -13, -12)
        separator(tagManagerWindow, 18, -65, 724)

        local listBox = CreateFrame('Frame', nil, tagManagerWindow)
        listBox:SetPoint('TOPLEFT', 18, -82)
        listBox:SetSize(245, 420)
        backdrop(listBox, .57)
        local scroll = CreateFrame('ScrollFrame', nil, listBox)
        scroll:SetPoint('TOPLEFT', 6, -6)
        scroll:SetPoint('BOTTOMRIGHT', -18, 6)
        local content = CreateFrame('Frame', nil, scroll)
        content:SetSize(216, 1)
        scroll:SetScrollChild(content)
        self.tagListContent = content
        self.tagListRows = {}
        self.refreshTagListScroll = addScrollControl(listBox, scroll, content, 34)
        local empty = label(listBox, translations.TAG_NO_TAGS, 11, 'muted')
        empty:SetPoint('TOPLEFT', 13, -16)
        self.tagListEmpty = empty

        local nameLabel = label(tagManagerWindow, translations.TAG_NAME, 12)
        nameLabel:SetPoint('TOPLEFT', 286, -84)
        local nameEdit = edit(tagManagerWindow, 300, 28, false)
        nameEdit:SetPoint('TOPLEFT', 286, -104)
        nameEdit:SetMaxLetters(40)
        self.tagNameEdit = nameEdit
        local newTag = button(tagManagerWindow, translations.TAG_NEW, 125, 28,
            --- Execute the registered callback by select tag.
            function() CN:SelectTag(nil) end)
        newTag:SetPoint('TOPRIGHT', -18, -104)

        local iconLabel = label(tagManagerWindow, translations.TAG_ICON, 12)
        iconLabel:SetPoint('TOPLEFT', 286, -146)
        local iconSearch = edit(tagManagerWindow, 265, 25, false)
        iconSearch:SetPoint('TOPRIGHT', -18, -138)
        local iconSearchHint = label(iconSearch, translations.TAG_ICON_SEARCH, 10, 'muted')
        iconSearchHint:SetPoint('LEFT', 8, 0)
        iconSearch:SetScript('OnTextChanged',
            --- React to an edit-box text change by refresh tag icon selection.
            ---@param field any Field supplied to this operation.
            function(field)
            iconSearchHint:SetShown(field:GetText() == '')
            CN.tagIconPage = 1
            CN:RefreshTagIconSelection()
        end)
        iconSearch:HookScript('OnEditFocusGained',
            --- Update state when the editor gains focus.
            function() iconSearchHint:Hide() end)
        iconSearch:HookScript('OnEditFocusLost',
            --- Update state when the editor loses focus.
            ---@param field any Field supplied to this operation.
            function(field)
            iconSearchHint:SetShown(field:GetText() == '')
        end)
        self.tagIconSearch = iconSearch
        self.tagIconButtons = {}
        self.tagIconPage = 1
        for index = 1, 40 do
            local icon = CreateFrame('Button', nil, tagManagerWindow)
            icon:SetSize(38, 38)
            local column = (index - 1) % 10
            local row = math.floor((index - 1) / 10)
            icon:SetPoint('TOPLEFT', 286 + column * 44, -168 - row * 44)
            icon.texture = icon:CreateTexture(nil, 'ARTWORK')
            icon.texture:SetPoint('TOPLEFT', 3, -3)
            icon.texture:SetPoint('BOTTOMRIGHT', -3, 3)
            icon:SetScript('OnClick',
                --- Respond to a click by refresh tag icon selection.
                ---@param frame table UI frame passed to this function.
                function(frame)
                if not frame.iconPath then return end
                CN.tagSelectedIcon = frame.iconPath
                CN:RefreshTagIconSelection()
            end)
            icon:SetScript('OnEnter',
                --- Handle pointer entry.
                ---@param frame table UI frame passed to this function.
                function(frame)
                backdrop(frame, nil, nil, true)
                if GameTooltip then
                    GameTooltip:SetOwner(frame, 'ANCHOR_TOP')
                    GameTooltip:SetText(frame.iconName, 1, .75, .3)
                    GameTooltip:Show()
                end
            end)
            icon:SetScript('OnLeave',
                --- Handle pointer exit.
                ---@param frame table UI frame passed to this function.
                function(frame)
                backdrop(frame, .88, frame.iconPath == CN.tagSelectedIcon)
                if GameTooltip then GameTooltip:Hide() end
            end)
            self.tagIconButtons[index] = icon
        end

        local previous = button(tagManagerWindow, '<', 36, 24,
            --- Execute the registered callback by refresh tag icon selection.
            function()
            CN.tagIconPage = math.max(1, (CN.tagIconPage or 1) - 1)
            CN:RefreshTagIconSelection()
        end)
        previous:SetPoint('TOPLEFT', 286, -347)
        local page = label(tagManagerWindow, '', 10, 'muted')
        page:SetPoint('LEFT', previous, 'RIGHT', 10, 0)
        page:SetWidth(120)
        page:SetJustifyH('CENTER')
        self.tagIconPageLabel = page
        local nextPage = button(tagManagerWindow, '>', 36, 24,
            --- Execute the registered callback by refresh tag icon selection.
            function()
            CN.tagIconPage = math.min(CN.tagIconPageCount or 1, (CN.tagIconPage or 1) + 1)
            CN:RefreshTagIconSelection()
        end)
        nextPage:SetPoint('LEFT', page, 'RIGHT', 10, 0)

        local tooltipCheck = check(tagManagerWindow)
        tooltipCheck:SetPoint('TOPLEFT', 286, -384)
        self.tagTooltipCheck = tooltipCheck
        local tooltipText = label(tagManagerWindow, translations.TAG_TOOLTIP, 11)
        tooltipText:SetPoint('LEFT', tooltipCheck, 'RIGHT', 7, 0)
        local chatCheck = check(tagManagerWindow)
        chatCheck:SetPoint('TOPLEFT', 286, -413)
        self.tagChatCheck = chatCheck
        local chatText = label(tagManagerWindow, translations.TAG_CHAT, 11)
        chatText:SetPoint('LEFT', chatCheck, 'RIGHT', 7, 0)
        local framesCheck = check(tagManagerWindow)
        framesCheck:SetPoint('TOPLEFT', 286, -442)
        self.tagFramesCheck = framesCheck
        local framesText = label(tagManagerWindow, translations.TAG_FRAMES, 11)
        framesText:SetPoint('LEFT', framesCheck, 'RIGHT', 7, 0)

        local pointLabel = label(tagManagerWindow, translations.TAG_POSITION, 11)
        pointLabel:SetPoint('TOPLEFT', 286, -478)
        local point = CreateFrame('DropdownButton', nil, tagManagerWindow, 'WowStyle2DropdownTemplate')
        point:SetWidth(190)
        point:SetPoint('TOPLEFT', 402, -469)
        point:SetupMenu(
            --- Execute the registered callback.
            ---@param unusedArgument any Callback argument intentionally not used.
            ---@param menu any Menu supplied to this operation.
            function(unusedArgument, menu)
            for unusedIndex, value in ipairs(CN.TAG_FRAME_POINTS) do
                menu:CreateRadio(translations[CN.TAG_FRAME_POINT_KEYS[value]],
                    --- Execute the registered callback; return `CN.tagFramePoint == candidate`.
                    ---@param candidate any Candidate supplied to this operation.
                    ---@return boolean matches Returns `CN.tagFramePoint == candidate`.
                    function(candidate) return CN.tagFramePoint == candidate end,
                    --- Execute the registered callback.
                    ---@param candidate any Candidate supplied to this operation.
                    function(candidate) CN.tagFramePoint = candidate end, value)
            end
        end)
        self.tagPointDropdown = point

        local sizeLabel = label(tagManagerWindow, translations.TAG_FRAME_SIZE, 11)
        sizeLabel:SetPoint('TOPLEFT', 286, -514)
        local size = CreateFrame('DropdownButton', nil, tagManagerWindow, 'WowStyle2DropdownTemplate')
        size:SetWidth(190)
        size:SetPoint('TOPLEFT', 402, -505)
        size:SetupMenu(
            --- Execute the registered callback.
            ---@param unusedArgument any Callback argument intentionally not used.
            ---@param menu any Menu supplied to this operation.
            function(unusedArgument, menu)
            for unusedIndex, value in ipairs(CN.TAG_FRAME_SIZES) do
                menu:CreateRadio(translations.TAG_SIZE_PIXELS:format(value),
                    --- Execute the registered callback; return `CN.tagFrameSize == candidate`.
                    ---@param candidate any Candidate supplied to this operation.
                    ---@return boolean matches Returns `CN.tagFrameSize == candidate`.
                    function(candidate) return CN.tagFrameSize == candidate end,
                    --- Execute the registered callback.
                    ---@param candidate any Candidate supplied to this operation.
                    function(candidate) CN.tagFrameSize = candidate end, value)
            end
        end)
        self.tagFrameSizeDropdown = size

        local save = button(tagManagerWindow, translations.TAG_SAVE, 130, 30,
            --- Execute the registered callback by save tag editor.
            function() CN:SaveTagEditor() end, true)
        save:SetPoint('BOTTOMLEFT', 286, 20)
        local delete = button(tagManagerWindow, translations.TAG_DELETE, 165, 30,
            --- Execute the registered callback by delete tag editor.
            function() CN:DeleteTagEditor() end)
        delete:SetPoint('LEFT', save, 'RIGHT', 8, 0)
        self.tagDeleteButton = delete
        local done = button(tagManagerWindow, translations.TAG_DONE, 105, 30,
            --- Execute the registered callback by refresh editor tags, hide.
            function()
            CN:RefreshEditorTags()
            tagManagerWindow:Hide()
        end)
        done:SetPoint('BOTTOMRIGHT', -18, 20)
    end
    if self.tagSelectedId and self.db.tags[self.tagSelectedId] then self:SelectTag(self.tagSelectedId)
    else self:SelectTag(nil) end
    self.tagManager:Show()
    self.tagManager:Raise()
end

--- Refresh the icon catalog and selection controls for the current tag search.
function CN:RefreshTagIconSelection()
    local query = self.tagIconSearch and self.tagIconSearch:GetText() or ''
    local catalog = self:FilterBlizzardIcons(query)
    local pageSize = 40
    self.tagIconPageCount = math.max(1, math.ceil(#catalog / pageSize))
    self.tagIconPage = math.min(self.tagIconPageCount, math.max(1, self.tagIconPage or 1))
    local first = (self.tagIconPage - 1) * pageSize
    for index, icon in ipairs(self.tagIconButtons or {}) do
        local item = catalog[first + index]
        if item then
            icon.iconPath, icon.iconName = item, self:GetBlizzardIconName(item)
            icon.texture:SetTexture(item)
            backdrop(icon, .88, item == self.tagSelectedIcon)
            icon:Show()
        else
            icon.iconPath, icon.iconName = nil, nil
            icon:Hide()
        end
    end
    if self.tagIconPageLabel then
        self.tagIconPageLabel:SetText(('%d / %d'):format(self.tagIconPage, self.tagIconPageCount))
    end
end

--- Load the selected tag definition into the tag editor.
---@param id any Identifier for the selected record, tag, node or build.
function CN:SelectTag(id)
    local tag = id and self.db.tags[id]
    self.tagSelectedId = tag and id or nil
    self.pendingTagDeleteId = nil
    if self.tagDeleteButton then self.tagDeleteButton:SetText(translations.TAG_DELETE) end
    self.tagNameEdit:SetText(tag and tag.name or '')
    self.tagSelectedIcon = tag and tag.icon or self.BLIZZARD_ICONS[1][1]
    if self.tagIconSearch then self.tagIconSearch:SetText('') end
    local catalog = self:GetBlizzardIconCatalog()
    for index, item in ipairs(catalog) do
        if item == self.tagSelectedIcon then self.tagIconPage = math.ceil(index / 40); break end
    end
    self.tagTooltipCheck:SetChecked(not tag or tag.showTooltip)
    self.tagChatCheck:SetChecked(not tag or tag.showChat)
    self.tagFramesCheck:SetChecked(tag and tag.showFrames or false)
    self.tagFramePoint = tag and tag.framePoint or 'TOPRIGHT'
    self.tagFrameSize = tag and self:ValidTagFrameSize(tag.frameSize) or 18
    if self.tagPointDropdown then self.tagPointDropdown:Update() end
    if self.tagFrameSizeDropdown then self.tagFrameSizeDropdown:Update() end
    self:RefreshTagIconSelection()
    self:RefreshTagManager(self.tagSelectedId, true)
end

--- Check whether an assignment list contains the requested tag ID.
---@param tags table|nil Assigned tag identifiers.
---@param id any Identifier for the selected record, tag, node or build.
---@return boolean assigned Whether the assignment list contains the tag ID.
local function tagAssigned(tags, id)
    for unusedIndex, value in ipairs(tags or {}) do if value == id then return true end end
    return false
end

--- Update a tag assignment in the editor and refresh the affected controls.
---@param id any Identifier for the selected record, tag, node or build.
---@param enabled boolean Whether the requested setting or display is enabled.
---@return boolean changed Whether the editor assignment change was accepted.
function CN:ToggleEditorTag(id, enabled)
    local nextTags = {}
    for unusedIndex, value in ipairs(self.editorTags or {}) do if value ~= id then nextTags[#nextTags + 1] = value end end
    if enabled then
        if #nextTags >= self.MAX_TAGS_PER_ENTRY then
            self:Print(translations.TAG_LIMIT:format(self.MAX_TAGS_PER_ENTRY))
            return false
        end
        nextTags[#nextTags + 1] = id
    end
    table.sort(nextTags)
    self.editorTags = nextTags
    -- Existing notes persist tag assignments immediately. This avoids a
    -- surprising second save step after closing the tag manager, while new
    -- notes still keep the selection pending until their first normal save.
    if self.currentName and self:Get(self.currentName) then
        self:SetEntryTags(self.currentName, nextTags)
    end
    self:RefreshEditorTags()
    return true
end

--- Refresh the tag list and selected editor state, optionally preserving pending editor changes.
---@param selectedId string|nil Optional tag ID to select after refreshing.
---@param keepEditor boolean|nil Whether to preserve the current editor input.
function CN:RefreshTagManager(selectedId, keepEditor)
    if not self.tagListContent then return end
    local tags = self:TagDefinitions()
    self.tagListContent:SetHeight(math.max(1, #tags * 34))
    self.tagListEmpty:SetShown(#tags == 0)
    for index, tag in ipairs(tags) do
        local row = self.tagListRows[index]
        if not row then
            row = CreateFrame('Button', nil, self.tagListContent)
            row:SetSize(216, 32)
            row.check = check(row)
            row.check:SetPoint('LEFT', 5, 0)
            row.icon = row:CreateTexture(nil, 'ARTWORK')
            row.icon:SetSize(24, 24)
            row.icon:SetPoint('LEFT', 30, 0)
            row.text = row:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
            row.text:SetPoint('LEFT', 61, 0)
            row.text:SetWidth(148)
            row.text:SetJustifyH('LEFT')
            row:SetScript('OnEnter',
                --- Handle pointer entry.
                ---@param frame table UI frame passed to this function.
                function(frame) backdrop(frame, nil, nil, true) end)
            row:SetScript('OnLeave',
                --- Handle pointer exit.
                ---@param frame table UI frame passed to this function.
                function(frame) backdrop(frame, .75, frame.tagId == CN.tagSelectedId) end)
            self.tagListRows[index] = row
        end
        local id = tag.id
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', 0, -(index - 1) * 34)
        row.tagId = id
        row.icon:SetTexture(tag.icon)
        row.text:SetText(tag.name)
        row.check:SetChecked(tagAssigned(self.editorTags, id))
        row.check:SetScript('OnClick',
            --- Respond to a click by toggle editor tag.
            ---@param box table UI container or scroll control.
            function(box)
            if not CN:ToggleEditorTag(id, not not box:GetChecked()) then box:SetChecked(false) end
        end)
        row:SetScript('OnClick',
            --- Respond to a click by select tag.
            function() CN:SelectTag(id) end)
        backdrop(row, .75, id == selectedId)
        row:Show()
    end
    for index = #tags + 1, #self.tagListRows do self.tagListRows[index]:Hide() end
    if self.refreshTagListScroll then self.refreshTagListScroll() end
    if selectedId and not keepEditor and self.db.tags[selectedId] then self:SelectTag(selectedId) end
end

--- Validate and persist the tag editor's name, icon and visibility settings.
function CN:SaveTagEditor()
    local id, errorMessage
    if self.tagSelectedId then
        local success
        success, errorMessage = self:UpdateTag(self.tagSelectedId, self.tagNameEdit:GetText(), self.tagSelectedIcon,
            self.tagTooltipCheck:GetChecked(), self.tagChatCheck:GetChecked(), self.tagFramesCheck:GetChecked(),
            self.tagFramePoint, self.tagFrameSize)
        if success then id = self.tagSelectedId end
    else
        id, errorMessage = self:CreateTag(self.tagNameEdit:GetText(), self.tagSelectedIcon,
            self.tagTooltipCheck:GetChecked(), self.tagChatCheck:GetChecked(), self.tagFramesCheck:GetChecked(),
            self.tagFramePoint, self.tagFrameSize)
        if id then self:ToggleEditorTag(id, true) end
    end
    if not id then self:Print(errorMessage); return end
    self:SelectTag(id)
    self:RefreshHighlights()
end

--- Remove the selected tag through the tag deletion flow.
function CN:DeleteTagEditor()
    local id = self.tagSelectedId
    if not id then self:Print(translations.TAG_SELECT_FIRST); return end
    if self.pendingTagDeleteId ~= id then
        self.pendingTagDeleteId = id
        self.tagDeleteButton:SetText(translations.TAG_DELETE_CONFIRM)
        return
    end
    self:ToggleEditorTag(id, false)
    self:DeleteTag(id)
    self:SelectTag(nil)
    self:RefreshTagManager(nil, true)
    self:RefreshHighlights()
end

--- Display the group-entry warning window for the specified player and note.
---@param name string Name used to resolve the requested record or UI object.
---@param note any Note text or note record, according to the caller contract.
function CN:ShowAlert(name, note)
    if not self.alert then return end
    self.alertName:SetText(name)
    self.alertReason:SetText(note and note:sub(1, 185) or '')
    self.alert:Show()
    self.alertTick = (self.alertTick or 0) + 1
    local id = self.alertTick
    if C_Timer and C_Timer.After then
        C_Timer.After(12,
            --- Execute the registered callback.
            function() if id == CN.alertTick then CN.alert:Hide() end end)
    end
end

--- Display the character note import or export dialog according to the requested mode.
---@param importMode boolean Whether the transfer dialog imports rather than exports.
function CN:ShowTransfer(importMode)
    if not self.transfer then
        local transferWindow = CreateFrame('Frame', 'ElvUICharNotesTransfer', UIParent)
        transferWindow:SetSize(700, 420)
        transferWindow:SetPoint('CENTER', 0, 30)
        transferWindow:SetFrameStrata('FULLSCREEN_DIALOG')
        transferWindow:SetMovable(true)
        transferWindow:EnableMouse(true)
        transferWindow:RegisterForDrag('LeftButton')
        transferWindow:SetScript('OnDragStart', transferWindow.StartMoving)
        transferWindow:SetScript('OnDragStop', transferWindow.StopMovingOrSizing)
        backdrop(transferWindow)
        transferWindow:Hide()
        local title = label(transferWindow, translations.TRANSFER_TITLE, 16)
        title:SetPoint('TOPLEFT', 18, -15)
        local instr = label(transferWindow, '', 11)
        instr:SetPoint('TOPLEFT', 18, -47)
        instr:SetWidth(650)
        instr:SetJustifyH('LEFT')
        self.transferInstr = instr
        local box = CreateFrame('Frame', nil, transferWindow)
        box:SetPoint('TOPLEFT', 17, -80)
        box:SetSize(655, 276)
        backdrop(box)
        local scrollFrame = CreateFrame('ScrollFrame', nil, box)
        scrollFrame:SetPoint('TOPLEFT', 8, -8)
        scrollFrame:SetPoint('BOTTOMRIGHT', -28, 8)
        local editBox = edit(scrollFrame, 608, 252, true)
        scrollFrame:SetScrollChild(editBox)
        local refreshTransfer = addScrollControl(box, scrollFrame, editBox, 40)
        editBox:SetScript('OnTextChanged',
            --- React to an edit-box text change.
            ---@param self table Object whose state this operation uses.
            function(self)
            resizeEditToContent(self, scrollFrame, refreshTransfer, 252)
        end)
        self.transferEdit = editBox
        local run = button(transferWindow, translations.RUN_IMPORT, 150, 27,
            --- Execute the registered callback by import data, print.
            function()
            local imported, errorMessage = CN:ImportData(CN.transferEdit:GetText())
            CN:Print(imported and translations.IMPORT_DONE:format(imported) or errorMessage)
        end)
        run:SetPoint('BOTTOMLEFT', 18, 15)
        self.transferRun = run
        local close = button(transferWindow, translations.CLOSE, 120, 27,
            --- Execute the registered callback by hide.
            function() transferWindow:Hide() end)
        close:SetPoint('BOTTOMRIGHT', -19, 15)
        self.transfer = transferWindow
    end
    self.transferRun:SetShown(importMode)
    self.transferInstr:SetText(importMode and translations.IMPORT_INSTRUCTIONS or translations.EXPORT_INSTRUCTIONS)
    self.transferEdit:SetText(importMode and '' or self:ExportData())
    self.transfer:Show()
    self.transferEdit:SetFocus()
    if not importMode then self.transferEdit:HighlightText() end
end

--- Create or show the shared character-note inbox window.
function CN:ShowGuildInbox()
    if not self.guildInboxWindow then
        local guildInboxWindowValue = CreateFrame('Frame', 'ElvUICharNotesInbox', UIParent)
        guildInboxWindowValue:SetSize(680, 460)
        guildInboxWindowValue:SetPoint('CENTER', 0, 30)
        guildInboxWindowValue:SetFrameStrata('FULLSCREEN_DIALOG')
        guildInboxWindowValue:SetMovable(true)
        guildInboxWindowValue:EnableMouse(true)
        guildInboxWindowValue:RegisterForDrag('LeftButton')
        guildInboxWindowValue:SetScript('OnDragStart', guildInboxWindowValue.StartMoving)
        guildInboxWindowValue:SetScript('OnDragStop', guildInboxWindowValue.StopMovingOrSizing)
        backdrop(guildInboxWindowValue)
        guildInboxWindowValue:Hide()
        local title = label(guildInboxWindowValue, translations.GUILD_INBOX_TITLE, 16)
        title:SetPoint('TOPLEFT', 16, -17)
        local hint = label(guildInboxWindowValue, translations.GUILD_INBOX_HINT, 11)
        hint:SetPoint('TOPLEFT', 16, -48)
        local close = button(guildInboxWindowValue, translations.CLOSE, 95, 25,
            --- Execute the registered callback.
            function() guildInboxWindowValue:Hide() end)
        close:SetPoint('BOTTOMRIGHT', -15, 12)
        local pane = CreateFrame('Frame', nil, guildInboxWindowValue)
        pane:SetPoint('TOPLEFT', 16, -78)
        pane:SetSize(646, 320)
        backdrop(pane, .4)
        local scroll = CreateFrame('ScrollFrame', nil, pane)
        scroll:SetPoint('TOPLEFT', 4, -4)
        scroll:SetPoint('BOTTOMRIGHT', -28, 4)
        local content = CreateFrame('Frame', nil, scroll)
        content:SetSize(600, 1)
        scroll:SetScrollChild(content)
        self.refreshInboxScroll = addScrollControl(pane, scroll, content, 77)
        self.guildInboxContent = content
        self.guildInboxItems = {}
        self.guildInboxWindow = guildInboxWindowValue
    end
    self:RefreshInbox()
    self.guildInboxWindow:Show()
    self.guildInboxWindow:Raise()
end

--- Refresh the shared character-note inbox list from the current stored entries.
function CN:RefreshInbox()
    if not self.guildInboxContent or not self.db then return end
    local entries = self.db.inbox
    local holder = self.guildInboxContent
    holder:SetHeight(math.max(1, #entries * 76))
    for inboxIndex, entry in ipairs(entries) do
        local row = self.guildInboxItems[inboxIndex]
        if not row then
            row = CreateFrame('Frame', nil, holder)
            row:SetSize(592, 74)
            local background = row:CreateTexture(nil, 'BACKGROUND')
            background:SetAllPoints()
            background:SetTexture(WHITE)
            background:SetVertexColor(.14, .16, .21, .8)
            row.head = label(row, '', 12)
            row.head:SetPoint('TOPLEFT', 8, -6)
            row.note = label(row, '', 11)
            row.note:SetPoint('TOPLEFT', 8, -29)
            row.note:SetWidth(415)
            row.note:SetHeight(41)
            row.note:SetJustifyH('LEFT')
            row.note:SetJustifyV('TOP')
            row.note:SetWordWrap(true)
            row.accept = button(row, translations.VIEW, 102, 24)
            row.accept:SetPoint('TOPRIGHT', -5, -7)
            row.reject = button(row, translations.REJECT, 102, 24)
            row.reject:SetPoint('TOPRIGHT', -5, -36)
            self.guildInboxItems[inboxIndex] = row
        end
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', 0, -(inboxIndex - 1) * 76)
        row.head:SetText(translations.INBOX_ENTRY:format(entry.entry.punk and ORANGE .. '[PUNK]|r' or translations.NOTE_TAG, entry.entry.name, entry.sender))
        row.note:SetText((entry.entry.note ~= '' and entry.entry.note or translations.NO_NOTE_TEXT):sub(1, 300):gsub('|', '||'))
        row.accept:SetScript('OnClick',
            --- Respond to a click by show guild inbox detail.
            function() CN:ShowGuildInboxDetail(inboxIndex) end)
        row.reject:SetScript('OnClick',
            --- Respond to a click by reject inbox.
            function() CN:RejectInbox(inboxIndex) end)
        row:Show()
    end
    for i = #entries + 1, #self.guildInboxItems do self.guildInboxItems[i]:Hide() end
    if self.refreshInboxScroll then self.refreshInboxScroll() end
end


--- Display the selected incoming character-note record and its accept/reject controls.
---@param index number Index of the selected list entry.
function CN:ShowGuildInboxDetail(index)
    local item = self.db and self.db.inbox[index]
    if not item then return end
    if not self.guildInboxDetail then
        local inboxDetailWindow = CreateFrame('Frame', 'ElvUICharNotesInboxDetail', UIParent)
        inboxDetailWindow:SetSize(670, 415)
        inboxDetailWindow:SetPoint('CENTER', 0, 45)
        inboxDetailWindow:SetFrameStrata('TOOLTIP')
        inboxDetailWindow:SetMovable(true)
        inboxDetailWindow:EnableMouse(true)
        inboxDetailWindow:RegisterForDrag('LeftButton')
        inboxDetailWindow:SetScript('OnDragStart', inboxDetailWindow.StartMoving)
        inboxDetailWindow:SetScript('OnDragStop', inboxDetailWindow.StopMovingOrSizing)
        backdrop(inboxDetailWindow)
        inboxDetailWindow:Hide()
        local title = label(inboxDetailWindow, '', 15)
        title:SetPoint('TOPLEFT', 18, -15)
        title:SetWidth(610)
        title:SetJustifyH('LEFT')
        local detailBox = CreateFrame('Frame', nil, inboxDetailWindow)
        detailBox:SetPoint('TOPLEFT', 18, -52)
        detailBox:SetSize(634, 298)
        backdrop(detailBox, .57)
        local scroll = CreateFrame('ScrollFrame', nil, detailBox)
        scroll:SetPoint('TOPLEFT', 8, -8)
        scroll:SetPoint('BOTTOMRIGHT', -18, 8)
        local note = edit(scroll, 602, 280, true)
        scroll:SetScrollChild(note)
        local refresh = addScrollControl(detailBox, scroll, note, 40)
        note:HookScript('OnEditFocusGained',
            --- Update state when the editor gains focus by clear focus.
            ---@param self table Object whose state this operation uses.
            function(self) self:ClearFocus() end)
        self.guildInboxDetailTitle = title
        self.guildInboxDetailText = note
        self.guildInboxDetailScroll = scroll
        self.refreshGuildInboxDetailScroll = refresh
        self.guildInboxDetail = inboxDetailWindow
        local accept = button(inboxDetailWindow, translations.ACCEPT_NOTE, 180, 28,
            --- Execute the registered callback by accept inbox, hide.
            function()
            local inboxIndex2 = CN.guildInboxDetailIndex
            if CN.db.inbox[inboxIndex2] then CN:AcceptInbox(inboxIndex2) end
            inboxDetailWindow:Hide()
        end)
        accept:SetPoint('BOTTOMLEFT', 18, 16)
        local reject = button(inboxDetailWindow, translations.REJECT, 110, 28,
            --- Execute the registered callback by reject inbox, hide.
            function()
            local inboxIndex2 = CN.guildInboxDetailIndex
            if CN.db.inbox[inboxIndex2] then CN:RejectInbox(inboxIndex2) end
            inboxDetailWindow:Hide()
        end)
        reject:SetPoint('LEFT', accept, 'RIGHT', 8, 0)
        local close = button(inboxDetailWindow, translations.CLOSE, 110, 28,
            --- Execute the registered callback by hide.
            function() inboxDetailWindow:Hide() end)
        close:SetPoint('BOTTOMRIGHT', -20, 16)
    end
    self.guildInboxDetailIndex = index
    self.guildInboxDetailTitle:SetText(translations.GUILD_DETAIL_TITLE:format(item.entry.name, item.sender))
    self.guildInboxDetailText:SetText(item.entry.note or '')
    resizeEditToContent(self.guildInboxDetailText, self.guildInboxDetailScroll,
        self.refreshGuildInboxDetailScroll, 280)
    self.guildInboxDetailScroll:SetVerticalScroll(0)
    self.guildInboxDetailText:SetCursorPosition(0)
    self.guildInboxDetail:Show()
    self.guildInboxDetail:Raise()
end

-- Created only when the user explicitly shares a guild note.  A standalone
-- confirmation avoids tainting Blizzard's shared StaticPopupDialogs table.
--- Present the explicit confirmation dialog for sharing the selected character note with the guild.
---@param playerName string Character name, optionally including a realm.
function CN:ShowGuildSharePrompt(playerName)
    if not self.guildShareConfirm then
        local confirmationWindow = CreateFrame('Frame', nil, UIParent)
        confirmationWindow:SetSize(460, 150)
        confirmationWindow:SetPoint('CENTER')
        confirmationWindow:SetFrameStrata('DIALOG')
        confirmationWindow:EnableMouse(true)
        backdrop(confirmationWindow)
        local title = label(confirmationWindow, ORANGE .. translations.GUILD_SHARE_TITLE .. '|r', 14)
        title:SetPoint('TOPLEFT', 18, -16)
        local info = label(confirmationWindow, '', 12, 'muted')
        info:SetPoint('TOPLEFT', 18, -49)
        info:SetWidth(422)
        info:SetJustifyH('LEFT')
        self.guildShareConfirmText = info
        local confirmButton = button(confirmationWindow, translations.SHARE, 135, 29,
            --- Execute the registered callback by hide, share guild.
            function()
            local name = CN.pendingGuildShareName
            CN.pendingGuildShareName = nil
            confirmationWindow:Hide()
            if name then CN:ShareGuild(name) end
        end, true)
        confirmButton:SetPoint('BOTTOMRIGHT', -126, 15)
        local cancelButton = button(confirmationWindow, translations.CANCEL, 110, 29,
            --- Execute the registered callback by hide.
            function()
            CN.pendingGuildShareName = nil
            confirmationWindow:Hide()
        end)
        cancelButton:SetPoint('LEFT', confirmButton, 'RIGHT', 8, 0)
        confirmationWindow:Hide()
        self.guildShareConfirm = confirmationWindow
    end
    self.pendingGuildShareName = playerName
    self.guildShareConfirmText:SetText(translations.GUILD_SHARE_CONFIRM:format(tostring(playerName)))
    self.guildShareConfirm:Show()
    self.guildShareConfirm:Raise()
end
