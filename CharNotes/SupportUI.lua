local addonName, CN = ...
local translations = CN.L

-- Central repository setting. The game never makes an HTTP/API request.
CN.SUPPORT_REPOSITORY = 'https://github.com/JimmerNv/Character-Notes'
local templates = {bug='bug_report.yml', feature='feature_request.yml', feedback='feedback.yml'}
local fields = {bug='summary', feature='feature', feedback='topic'}
local prefixes = {bug='[Bug] ', feature='[Feature] ', feedback='[Feedback] '}
--- Percent-encode a text value for a GitHub issue-form URL, normalizing line breaks.
---@param textValue string Text value to encode or decode.
---@return string escapedText Percent-encoded input suitable for a GitHub form URL.
local function encode(textValue)
    return (tostring(textValue or ''):gsub('\n', '\r\n'):gsub('([^%w%-_%.~])',
        --- Transform the matched portion of the input text; return `string.format('%%%02X', string.byte(character))`.
        ---@param character string Readable character identity.
        ---@return string text Returns `string.format('%%%02X', string.byte(character))`.
        function(character)
        return string.format('%%%02X', string.byte(character))
    end))
end
--- Create and position an overlay text region for a support-window label.
---@param frame table UI frame passed to this function.
---@param label string Display label or text associated with the control.
---@param horizontalOffset number Horizontal anchor offset in UI units.
---@param verticalOffset number Vertical anchor offset in UI units.
---@return table fontString Created overlay font region.
local function text(frame, label, horizontalOffset, verticalOffset)
    local fontString = frame:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    fontString:SetPoint('TOPLEFT', frame, 'TOPLEFT', horizontalOffset, verticalOffset)
    fontString:SetText(label)
    return fontString
end
--- Create a support action button, record the click diagnostic and invoke the supplied handler.
---@param frame table UI frame passed to this function.
---@param title string Display title or support issue summary.
---@param horizontalOffset number Horizontal anchor offset in UI units.
---@param verticalOffset number Vertical anchor offset in UI units.
---@param width number Requested width in UI units.
---@param handler function Handler invoked when the action is triggered.
---@return table button Created support action button.
local function action(frame, title, horizontalOffset, verticalOffset, width, handler)
    local actionButton = CreateFrame('Button', nil, frame, 'UIPanelButtonTemplate')
    actionButton:SetSize(width, 25)
    actionButton:SetPoint('TOPLEFT', horizontalOffset, verticalOffset)
    actionButton:SetText(title)
    actionButton:SetScript('OnClick',
        --- Respond to a click.
        function()
        if CN.LogEvent then CN:LogEvent('UI_BUTTON_CLICKED', 'support-button') end
        handler()
    end)
    return actionButton
end
-- Section backgrounds are textures on the support window itself, not child
-- frames. A child frame renders above its parent's font strings even when its
-- texture is BACKGROUND: that hid every field label in v1.13.10.
-- Keeping backgrounds on the same frame guarantees OVERLAY labels stay visible.
--- Draw a section background and accent on the parent frame so overlay labels remain visible.
---@param parent table Parent UI object for the created region.
---@param top number Vertical offset from the parent top edge.
---@param height number Requested height in UI units.
---@param purpose string Field role used to select its visual treatment.
local function section(parent, top, height, purpose)
    local background = parent:CreateTexture(nil, 'BACKGROUND')
    background:SetPoint('TOPLEFT', parent, 'TOPLEFT', 12, top)
    background:SetSize(756, height)
    background:SetTexture('Interface\\Buttons\\WHITE8X8')
    if purpose == 'report' then
        background:SetVertexColor(.09, .115, .16, 1)
    elseif purpose == 'link' then
        background:SetVertexColor(.075, .12, .15, 1)
    else
        background:SetVertexColor(.105, .12, .15, 1)
    end
    local marker = parent:CreateTexture(nil, 'BORDER')
    marker:SetTexture('Interface\\Buttons\\WHITE8X8')
    marker:SetPoint('TOPLEFT', parent, 'TOPLEFT', 12, top)
    marker:SetSize(3, height)
    if purpose == 'report' then
        marker:SetVertexColor(.48, .64, .83, 1)
    elseif purpose == 'link' then
        marker:SetVertexColor(.4, .7, .7, 1)
    else
        marker:SetVertexColor(.95, .65, .28, 1)
    end
end

--- Create the support input container and edit box with the requested multiline and read-only behavior. Keep the text selectable and scroll long content.
---@param parent table Parent UI object for the created region.
---@param width number Requested width in UI units.
---@param height number Requested height in UI units.
---@param multiline boolean Whether multiple lines of text are allowed.
---@param readonly boolean Whether user changes to the field are rejected.
---@param purpose string Field role used to select its visual treatment.
---@return table container Outer input frame.
---@return table editBox Native edit box within the container.
local function input(parent, width, height, multiline, readonly, purpose)
    local outer = CreateFrame('Frame', nil, parent)
    outer:SetSize(width, height)
    local background = outer:CreateTexture(nil, 'BACKGROUND')
    background:SetAllPoints()
    background:SetTexture('Interface\\Buttons\\WHITE8X8')
    background:SetVertexColor(.035, .045, .065, 1)
    -- Thin borders keep dark editable fields visibly separate from previews.
    local sides = {
        {'TOPLEFT', 'TOPRIGHT'}, {'BOTTOMLEFT', 'BOTTOMRIGHT'},
        {'TOPLEFT', 'BOTTOMLEFT'}, {'TOPRIGHT', 'BOTTOMRIGHT'},
    }
    for index, points in ipairs(sides) do
        local edge = outer:CreateTexture(nil, 'BORDER')
        edge:SetTexture('Interface\\Buttons\\WHITE8X8')
        edge:SetPoint(points[1], outer, points[1])
        edge:SetPoint(points[2], outer, points[2])
        if index <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
        if purpose == 'report' then
            edge:SetVertexColor(.38, .52, .68, 1)
        elseif purpose == 'link' or readonly then
            edge:SetVertexColor(.35, .6, .63, 1)
        else
            edge:SetVertexColor(.43, .48, .58, 1)
        end
    end

    local scroll
    local edit
    if multiline then
        -- A real scroll frame is necessary for longer descriptions and logs.
        scroll = CreateFrame('ScrollFrame', nil, outer, 'UIPanelScrollFrameTemplate')
        scroll:SetPoint('TOPLEFT', 6, -5)
        scroll:SetPoint('BOTTOMRIGHT', -25, 5)
        edit = CreateFrame('EditBox', nil, scroll)
        edit:SetWidth(width - 37)
        edit:SetHeight(math.max(height - 10, 30))
    else
        -- Single-line title and URL fields must not have scroll arrows.
        edit = CreateFrame('EditBox', nil, outer)
        edit:SetPoint('TOPLEFT', outer, 'TOPLEFT', 7, -4)
        edit:SetPoint('BOTTOMRIGHT', outer, 'BOTTOMRIGHT', -7, 4)
    end
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetTextColor(1, 1, 1)
    edit:SetMultiLine(multiline)
    -- WoW EditBoxes may otherwise truncate long prefilled GitHub URLs.
    edit:SetMaxLetters(0)
    edit:SetScript('OnEscapePressed',
        --- Handle Escape in the edit box by clear focus.
        ---@param self table Object whose state this operation uses.
        function(self) self:ClearFocus() end)
    if not multiline then edit:SetScript('OnEnterPressed',
        --- Handle Enter in the edit box by clear focus.
        ---@param self table Object whose state this operation uses.
        function(self) self:ClearFocus() end) end
    if readonly then edit:SetScript('OnTextChanged',
        --- React to an edit-box text change by set text.
        ---@param self table Object whose state this operation uses.
        ---@param userInput boolean Whether a text-change event originated from user input.
        function(self, userInput)
        if userInput and self._fixed then self:SetText(self._fixed) end
    end) end
    if multiline then
        edit:SetScript('OnCursorChanged',
            --- React to cursor movement.
            function()
            if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
        end)
        scroll:SetScrollChild(edit)
        edit:HookScript('OnTextChanged',
            --- React to an edit-box text change by get text, set height.
            ---@param self table Object whose state this operation uses.
            function(self)
            -- Grow the scroll child for long stacktraces / diagnostic reports.
            local value = self:GetText() or ''
            local lines = 0
            for segment in (value .. '\n'):gmatch('(.-)\n') do
                lines = lines + math.max(1, math.ceil(#segment / math.max(25, math.floor((width - 42) / 7))))
            end
            self:SetHeight(math.max(height - 10, (lines + 1) * 16))
        end)
    end
    return outer, edit
end
-- Use an isolated copy dialog instead of selecting text inside the support
-- window. The original edit box can lose focus when other UI handlers run.
-- Keep the copy edit box focused and selected until the dialog is closed.
--- Open the isolated copy dialog with the supplied report or link text and maintain selection until the dialog is dismissed.
---@param value string Text to display and copy.
---@param caption string Button or dialog caption.
---@param isReport boolean Whether the copy dialog contains a technical report.
function CN:ShowSupportCopy(value, caption, isReport)
    if not self.supportCopyWindow then
        local popup = CreateFrame('Frame', 'ElvUICharNotesSupportCopy', UIParent)
        popup:SetPoint('CENTER')
        popup:SetFrameStrata('FULLSCREEN_DIALOG')
        popup:SetFrameLevel(500)
        popup:SetClampedToScreen(true)
        popup:EnableMouse(true)
        popup:SetMovable(true)
        popup:RegisterForDrag('LeftButton')
        popup:SetScript('OnDragStart', popup.StartMoving)
        popup:SetScript('OnDragStop', popup.StopMovingOrSizing)
        popup:Hide()
        self.supportCopyWindow = popup

        local background = popup:CreateTexture(nil, 'BACKGROUND')
        background:SetAllPoints()
        background:SetTexture('Interface\\Buttons\\WHITE8X8')
        background:SetVertexColor(.055, .07, .09, .99)
        local heading = text(popup, '', 18, -16)
        local linkField, linkEdit = input(popup, 700, 34, false, true)
        linkField:SetPoint('TOPLEFT', 18, -58)
        local reportField, reportEdit = input(popup, 700, 216, true, true)
        reportField:SetPoint('TOPLEFT', 18, -58)
        local instructions = popup:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
        instructions:SetPoint('BOTTOMLEFT', popup, 'BOTTOMLEFT', 18, 50)
        instructions:SetText(translations.SUPPORT_COPY_HINT)
        local closeX = CreateFrame('Button', nil, popup, 'UIPanelCloseButton')
        closeX:SetPoint('TOPRIGHT', popup, 'TOPRIGHT', -4, -4)
        closeX:SetScript('OnClick',
            --- Respond to a click.
            function() popup:Hide() end)
        local close = CreateFrame('Button', nil, popup, 'UIPanelButtonTemplate')
        close:SetSize(130, 25)
        close:SetPoint('BOTTOMRIGHT', popup, 'BOTTOMRIGHT', -18, 14)
        close:SetText(translations.SUPPORT_CLOSE)
        close:SetScript('OnClick',
            --- Respond to a click.
            function() popup:Hide() end)

        -- WoW Forever sometimes clears EditBox selection after a mouse click.
        -- Unlike a one-frame HighlightText, this maintains the selection
        -- throughout copy mode. The loop stops completely when the copy
        -- dialog closes. No OS clipboard/API access or keyboard interception.
        local keeper = CreateFrame('Frame', nil, popup)
        keeper:Hide()
        keeper:SetScript('OnUpdate',
            --- Process the frame update by hide.
            ---@param self table Object whose state this operation uses.
            function(self)
            local target = popup.activeCopyEdit
            if not target or not popup:IsShown() then self:Hide(); return end
            if not target:HasFocus() then target:SetFocus() end
            target:HighlightText(0, #(target:GetText() or ''))
        end)
        popup.copyKeeper = keeper
        popup.linkField, popup.linkEdit = linkField, linkEdit
        popup.reportField, popup.reportEdit = reportField, reportEdit
        popup.heading = heading
        --- Dismiss the copy dialog through its existing focus and close behavior.
        ---@param self table Object whose state this operation uses.
        local function escape(self) popup:Hide() end
        linkEdit:SetScript('OnEscapePressed', escape)
        reportEdit:SetScript('OnEscapePressed', escape)
        popup:SetScript('OnHide',
            --- Handle the window being hidden.
            function()
            keeper:Hide()
            local target = popup.activeCopyEdit
            popup.activeCopyEdit = nil
            if target then target:ClearFocus() end
        end)
    end
    local popup = self.supportCopyWindow
    local target
    if isReport then
        popup:SetSize(736, 362)
        popup.linkField:Hide()
        popup.reportField:Show()
        target = popup.reportEdit
    else
        popup:SetSize(736, 180)
        popup.reportField:Hide()
        popup.linkField:Show()
        target = popup.linkEdit
    end
    popup.heading:SetText(caption or translations.SUPPORT_COPY_HINT)
    -- Store a private snapshot; do not modify the editable support report.
    target._fixed = tostring(value or '')
    target:SetText(target._fixed)
    popup.activeCopyEdit = target
    popup:Show()
    popup:Raise()
    target:SetFocus()
    target:HighlightText(0, #(target:GetText() or ''))
    popup.copyKeeper:Show()
end
--- Format a support-log timestamp, falling back to a safe text representation.
---@param timestampValue number Timestamp to format.
---@return string formattedTimestamp Display timestamp or fallback text.
local function timestamp(timestampValue)
    if type(date) == 'function' then return date('%Y-%m-%d %H:%M:%S', timestampValue) end
    return tostring(timestampValue or '')
end
--- Build a prefilled GitHub issue-form URL for the selected support request type. No network request is made by the addon.
---@param kind string Support request category: bug, feature or feedback.
---@param title string Display title or support issue summary.
---@param description string User-provided support description.
---@return string url Prefilled GitHub issue-form URL for the selected request.
function CN:GetSupportLink(kind, title, description)
    kind = templates[kind] and kind or 'bug'
    local url = self.SUPPORT_REPOSITORY .. '/issues/new?template=' .. templates[kind]
    local prefix = prefixes[kind]
    local shortTitle = (title or ''):sub(1, 120)
    if shortTitle ~= '' then
        url = url .. '&title=' .. encode(prefix .. shortTitle) .. '&' .. fields[kind] .. '=' .. encode(shortTitle)
    end
    local sid = self.db and self.db.supportId or ''
    if sid ~= '' then url = url .. '&support-id=' .. encode(sid) end
    -- GitHub's Issue Forms accept query parameters matching field IDs. For
    -- long text / logs prefer the separately selectable report, not a huge URL.
    local target = kind == 'bug' and 'reproduction' or (kind == 'feature' and 'motivation' or 'feedback')
    if description and #description > 0 and #description <= 600 then
        local withDescription = url .. '&' .. target .. '=' .. encode(description)
        if #withDescription < 1600 then url = withDescription end
    end
    return url
end
--- Assemble the user-provided support description and permitted technical context for copying into an issue.
---@param kind string Support request category: bug, feature or feedback.
---@param title string Display title or support issue summary.
---@param description string User-provided support description.
---@param errorIndex number|nil Optional index of the selected diagnostic error.
---@return string report Plain-text support report for copying.
function CN:BuildSupportReport(kind, title, description, errorIndex)
    local parts = {
        'Title: ' .. tostring(title or ''),
        'Description: ' .. tostring(description or ''),
        '',
        'Addon: Character Notes',
        'Addon version: ' .. tostring(self.VERSION or ''),
        'Support ID: ' .. tostring(self.db and self.db.supportId or ''),
    }
    if type(GetBuildInfo) == 'function' then
        local success, version, build = pcall(GetBuildInfo)
        if success and not self:IsSecret(version) and not self:IsSecret(build) then
            parts[#parts+1] = 'WoW version/build: ' .. tostring(version) .. ' / ' .. tostring(build)
        end
    end
    if type(GetLocale) == 'function' then
        local success, locale = pcall(GetLocale)
        if success and not self:IsSecret(locale) then parts[#parts+1] = 'Locale: ' .. tostring(locale) end
    end
    if type(UnitClass) == 'function' then
        local success, unusedValue, token = pcall(UnitClass, 'player')
        if success and not self:IsSecret(token) and type(token) == 'string' then parts[#parts+1] = 'Class: ' .. token end
    end
    if kind == 'bug' then
        local technical = self:GetDiagnosticErrorReport(errorIndex)
        parts[#parts+1] = ''
        parts[#parts+1] = 'Technical log:'
        if technical then
            parts[#parts+1] = technical
        else
            parts[#parts+1] = 'No captured addon error. Recent diagnostic events:'
            local now = type(time) == 'function' and time() or 0
            local rows = {}
            for unusedIndex, row in ipairs(self:GetDiagnosticLog()) do
                if type(row.at) == 'number' and row.at >= now - 300 then rows[#rows+1] = row end
            end
            parts[#parts+1] = self:FormatDiagnosticContext(rows)
        end
    end
    return table.concat(parts, '\n')
end
--- Create or show the support request window and its report/link previews.
function CN:ShowSupport()
    if not self.supportWindow then
        local supportWindowValue = CreateFrame('Frame', 'ElvUICharNotesSupport', UIParent)
        supportWindowValue:SetSize(780, 690)
        supportWindowValue:SetPoint('CENTER')
        -- The main window also uses DIALOG; ensure Support is always above it.
        supportWindowValue:SetFrameStrata('FULLSCREEN_DIALOG')
        supportWindowValue:SetFrameLevel(200)
        supportWindowValue:SetMovable(true)
        supportWindowValue:EnableMouse(true)
        supportWindowValue:RegisterForDrag('LeftButton')
        supportWindowValue:SetScript('OnDragStart', supportWindowValue.StartMoving)
        supportWindowValue:SetScript('OnDragStop', supportWindowValue.StopMovingOrSizing)
        supportWindowValue:SetClampedToScreen(true)
        local background = supportWindowValue:CreateTexture(nil, 'BACKGROUND')
        background:SetTexture('Interface\\Buttons\\WHITE8X8')
        background:SetAllPoints()
        background:SetVertexColor(.04, .05, .07, 1)
        supportWindowValue:Hide()
        self.supportWindow = supportWindowValue
        -- Distinct panels for user input, editable report preview, and URL.
        section(supportWindowValue, -80, 175, 'entry')
        section(supportWindowValue, -285, 249, 'report')
        section(supportWindowValue, -539, 75, 'link')
        text(supportWindowValue, 'CharNotes - ' .. translations.SUPPORT .. ' - v' .. tostring(CN.VERSION or ''), 17, -13)
        -- Standard close control in the title bar, additionally to the bottom button.
        local closeX = CreateFrame('Button', nil, supportWindowValue, 'UIPanelCloseButton')
        closeX:SetPoint('TOPRIGHT', supportWindowValue, 'TOPRIGHT', -4, -3)
        closeX:SetScript('OnClick',
            --- Respond to a click.
            function()
            if CN.LogEvent then CN:LogEvent('UI_BUTTON_CLICKED', 'support-close-x') end
            supportWindowValue:Hide()
        end)
        local kind, errorIndex = 'bug', 1
        local titleBox, titleEdit = input(supportWindowValue, 745, 28, false, false, 'entry')
        titleBox:SetPoint('TOPLEFT', 17, -107)
        text(supportWindowValue, translations.SUPPORT_TITLE, 22, -88)
        local descriptionBox, descriptionEdit = input(supportWindowValue, 745, 82, true, false, 'entry')
        descriptionBox:SetPoint('TOPLEFT', 17, -166)
        text(supportWindowValue, translations.SUPPORT_DESCRIPTION, 22, -147)
        local reportBox, reportEdit = input(supportWindowValue, 745, 210, true, false, 'report')
        reportBox:SetPoint('TOPLEFT', 17, -317)
        text(supportWindowValue, translations.SUPPORT_REPORT, 22, -294)
        local linkBox, linkEdit = input(supportWindowValue, 745, 28, false, true, 'link')
        linkBox:SetPoint('TOPLEFT', 17, -566)
        -- Clicking the link opens a focused, isolated copy field as well.
        linkEdit:SetScript('OnMouseUp',
            --- Handle OnMouseUp from the client by show support copy, get text.
            ---@param self table Object whose state this operation uses.
            ---@param button table Button or mouse-button value supplied by the caller.
            function(self, button)
            if button == 'LeftButton' then
                CN:ShowSupportCopy(self:GetText(), translations.SUPPORT_SELECT_LINK, false)
            end
        end)
        text(supportWindowValue, translations.SUPPORT_LINK, 22, -545)
        local status = text(supportWindowValue, '', 22, -263)
        status:SetWidth(440)
        status:SetJustifyH('LEFT')
        local hint = text(supportWindowValue, translations.SUPPORT_HINT, 17, -603)
        hint:SetWidth(745)
        hint:SetJustifyH('LEFT')
        --- Refresh the support window's preview content from the current input fields.
        local function redraw()
            local errors = CN.db and CN.db.diagnosticErrors or {}
            if #errors == 0 then errorIndex = 1 end
            if errorIndex > #errors then errorIndex = #errors end
            if errorIndex < 1 then errorIndex = 1 end
            local diagnosticError = errors[errorIndex]
            if diagnosticError then
                status:SetText(translations.SUPPORT_LAST_ERROR .. ' ' .. errorIndex .. '/' .. #errors .. ' - ' .. timestamp(diagnosticError.lastAt) .. ' (x' .. tostring(diagnosticError.count) .. ')')
            else status:SetText(translations.SUPPORT_NO_ERRORS) end
            reportEdit:SetText(CN:BuildSupportReport(kind, titleEdit:GetText(), descriptionEdit:GetText(), errorIndex))
            local link = CN:GetSupportLink(kind, titleEdit:GetText(), descriptionEdit:GetText())
            linkEdit._fixed = link
            linkEdit:SetText(link)
            -- Show the beginning of the repository URL rather than its tail.
            if linkEdit.SetCursorPosition then linkEdit:SetCursorPosition(0) end
        end
        --- Change the active support request type and update the corresponding input and preview state.
        ---@param newKind string New support category to select.
        local function change(newKind)
            kind = newKind
            redraw()
        end
        action(supportWindowValue, translations.SUPPORT_BUG, 17, -43, 190,
            --- Execute the registered callback.
            function() change('bug') end)
        action(supportWindowValue, translations.SUPPORT_FEATURE, 215, -43, 190,
            --- Execute the registered callback.
            function() change('feature') end)
        action(supportWindowValue, translations.SUPPORT_FEEDBACK, 413, -43, 190,
            --- Execute the registered callback.
            function() change('feedback') end)
        action(supportWindowValue, translations.SUPPORT_PREVIOUS, 488, -254, 90,
            --- Execute the registered callback.
            function() errorIndex = errorIndex - 1; redraw() end)
        action(supportWindowValue, translations.SUPPORT_NEXT, 585, -254, 82,
            --- Execute the registered callback.
            function() errorIndex = errorIndex + 1; redraw() end)
        local confirm = false
        action(supportWindowValue, translations.SUPPORT_CLEAR_SHORT or translations.SUPPORT_CLEAR, 674, -254, 89,
            --- Execute the registered callback by clear diagnostic log.
            function()
            if not confirm then confirm = true; status:SetText(translations.SUPPORT_CLEAR_CONFIRM); return end
            confirm = false
            CN:ClearDiagnosticLog()
            errorIndex = 1
            redraw()
        end)
        titleEdit:HookScript('OnTextChanged', redraw)
        descriptionEdit:HookScript('OnTextChanged', redraw)
        action(supportWindowValue, translations.SUPPORT_SELECT_LINK, 17, -638, 140,
            --- Execute the registered callback by show support copy.
            function()
            CN:ShowSupportCopy(linkEdit:GetText(), translations.SUPPORT_SELECT_LINK, false)
        end)
        action(supportWindowValue, translations.SUPPORT_SELECT_REPORT, 163, -638, 150,
            --- Execute the registered callback by show support copy.
            function()
            CN:ShowSupportCopy(reportEdit:GetText(), translations.SUPPORT_SELECT_REPORT, true)
        end)
        action(supportWindowValue, translations.SUPPORT_SELECT_ALL, 319, -638, 134,
            --- Execute the registered callback by build support report, show support copy.
            function()
            local all = linkEdit:GetText() .. '\n\n' .. CN:BuildSupportReport(kind, titleEdit:GetText(), descriptionEdit:GetText(), errorIndex)
            CN:ShowSupportCopy(all, translations.SUPPORT_SELECT_ALL, true)
        end)
        action(supportWindowValue, translations.SUPPORT_CLOSE, 619, -638, 144,
            --- Execute the registered callback.
            function() supportWindowValue:Hide() end)
        supportWindowValue:SetScript('OnHide',
            --- Handle the window being hidden by hide.
            function()
            if CN.supportCopyWindow then CN.supportCopyWindow:Hide() end
        end)
        supportWindowValue:SetScript('OnShow',
            --- Refresh or initialize state when the window is shown by set scale.
            ---@param self table Object whose state this operation uses.
            function(self)
            self:SetScale(math.min(1, (UIParent:GetWidth() - 20) / 800, (UIParent:GetHeight() - 20) / 710))
            redraw()
        end)
        redraw()
    end
    self.supportWindow:Show()
    self.supportWindow:Raise()
end
