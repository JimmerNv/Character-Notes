local addonName, CN = ...
local widgetFactory, translations = CN.widgets, CN.L

--- Create the named, styled dialog frame using the requested dimensions.
---@param name string Name used to resolve the requested record or UI object.
---@param width number Requested width in UI units.
---@param height number Requested height in UI units.
---@return table dialog Created dialog frame.
local function window(name, width, height)
    local dialogWindow = CreateFrame('Frame', name, UIParent)
    dialogWindow:SetSize(width, height)
    dialogWindow:SetPoint('CENTER')
    dialogWindow:SetFrameStrata('FULLSCREEN_DIALOG')
    dialogWindow:SetClampedToScreen(true)
    dialogWindow:SetMovable(true)
    dialogWindow:EnableMouse(true)
    dialogWindow:RegisterForDrag('LeftButton')
    dialogWindow:SetScript('OnDragStart', dialogWindow.StartMoving)
    dialogWindow:SetScript('OnDragStop', dialogWindow.StopMovingOrSizing)
    widgetFactory.backdrop(dialogWindow)
    widgetFactory.action(dialogWindow, 'X', 28, width-43, -12,
        --- Execute the registered callback by hide.
        function() dialogWindow:Hide() end)
    dialogWindow:Hide()
    return dialogWindow
end

--- Display the destination selection dialog for sharing the specified saved general note.
---@param id any Identifier for the selected record, tag, node or build.
function CN:ShowGeneralShareDialog(id)
    if not self.db or not self.db.generalNotes[id] then return end
    if not self.generalShareWindow then
        local dialogWindow = window('ElvUICharNotesGeneralShare', 580, 340)
        self.generalShareWindow = dialogWindow
        widgetFactory.caption(dialogWindow, translations.GENERAL_SHARE_TITLE, 20, -19, 16)
        widgetFactory.caption(dialogWindow, translations.GENERAL_CHANNEL, 20, -75)
        local channels = {'PARTY', 'RAID', 'GUILD', 'WHISPER'}
        local buttons = {}
        --- Select a sharing channel and update the dialog's destination controls.
        ---@param channel string Addon-message or chat channel identifier.
        local function choose(channel)
            dialogWindow.channel = channel
            for key, button in pairs(buttons) do
                button.cnAccent = key == channel
                widgetFactory.backdrop(button, 1, button.cnAccent)
            end
            dialogWindow.recipient:SetShown(channel == 'WHISPER')
            dialogWindow.targetButton:SetShown(channel == 'WHISPER')
            dialogWindow.recipientHint:SetShown(channel == 'WHISPER')
        end
        for channelIndex, channel in ipairs(channels) do
            local button = widgetFactory.action(dialogWindow, translations['GENERAL_'..channel], 126, 20+(channelIndex-1)*135, -100,
                --- Execute the registered callback.
                function() choose(channel) end)
            buttons[channel] = button
        end
        dialogWindow.recipientHint = widgetFactory.caption(dialogWindow, translations.GENERAL_RECIPIENT, 20, -155)
        dialogWindow.recipient = widgetFactory.edit(dialogWindow, 298, 28)
        dialogWindow.recipient:SetMaxLetters(128)
        dialogWindow.recipient:SetPoint('TOPLEFT', 20, -177)
        dialogWindow.targetButton = widgetFactory.action(dialogWindow, translations.USE_TARGET, 155, 329, -177,
            --- Execute the registered callback by from unit.
            function()
            local unusedValue, name = CN:FromUnit('target')
            if name then dialogWindow.recipient:SetText(name)
            else dialogWindow.status:SetText(translations.TARGET_UNREADABLE) end
        end)
        dialogWindow.status = widgetFactory.caption(dialogWindow, '', 20, -218, 12)
        dialogWindow.status:SetWidth(530)
        dialogWindow.status:SetJustifyH('LEFT')
        widgetFactory.action(dialogWindow, translations.SHARE, 160, 20, -260,
            --- Execute the registered callback by share general note.
            function()
            local note = CN.db.generalNotes[dialogWindow.noteID]
            if not note or (CN.notebook and CN.notebook.isDirty()) then
                dialogWindow.status:SetText(translations.SAVE_BEFORE_SHARE)
                return
            end
            local success, result = CN:ShareGeneralNote(dialogWindow.noteID, dialogWindow.channel, dialogWindow.recipient:GetText())
            dialogWindow.status:SetText(success and translations.GENERAL_QUEUED:format(result) or result)
        end)
        widgetFactory.action(dialogWindow, translations.CLOSE, 160, 190, -260,
            --- Execute the registered callback by hide.
            function() dialogWindow:Hide() end)
        dialogWindow.chooseChannel = choose
    end
    local dialogWindow = self.generalShareWindow
    dialogWindow.noteID = id
    dialogWindow.recipient:SetText('')
    dialogWindow.status:SetText(translations.GENERAL_SHARE_HINT:format(self.db.generalNotes[id].title))
    dialogWindow.chooseChannel('WHISPER')
    dialogWindow:Show()
    dialogWindow:Raise()
end

--- Create or show the shared general-note inbox and its preview controls.
function CN:ShowGeneralInbox()
    if not self.generalInboxWindow then
        local dialogWindow = window('ElvUICharNotesGeneralInbox', 780, 495)
        self.generalInboxWindow = dialogWindow
        widgetFactory.caption(dialogWindow, translations.GENERAL_INBOX_TITLE, 20, -18, 16)
        widgetFactory.caption(dialogWindow, translations.GENERAL_INBOX_HINT, 20, -46, 11)
        local list = widgetFactory.list(dialogWindow, 20, -84, 230, 350)
        local box = CreateFrame('Frame', nil, dialogWindow)
        box:SetPoint('TOPLEFT', 265, -84)
        box:SetSize(494, 350)
        widgetFactory.backdrop(box)
        local scroll = CreateFrame('ScrollFrame', nil, box)
        scroll:SetPoint('TOPLEFT', 7, -7)
        scroll:SetPoint('BOTTOMRIGHT', -18, 7)
        local preview = widgetFactory.edit(scroll, 466, 333, true)
        scroll:SetScrollChild(preview)
        local resize = widgetFactory.scroll(box, scroll, preview, 38)
        preview:HookScript('OnEditFocusGained',
            --- Update state when the editor gains focus by clear focus.
            ---@param self table Object whose state this operation uses.
            function(self) self:ClearFocus() end)
        dialogWindow.preview, dialogWindow.previewScroll, dialogWindow.resizePreview = preview, scroll, resize
        local selected
        --- Refresh the displayed general-note inbox contents and selection.
        local function refresh()
            local rows = {}
            for inboxIndex, item in ipairs(CN.db.generalInbox) do
                rows[#rows+1] = {key=inboxIndex, label=translations.GENERAL_INBOX_ITEM:format(item.note.title:gsub('|','||'), item.sender)}
            end
            if not CN.db.generalInbox[selected] then selected = nil end
            list(rows,
                --- Execute the registered callback.
                ---@param index number Index of the selected list entry.
                function(index)
                selected = index
                refresh()
            end, selected)
            local item = CN.db.generalInbox[selected]
            if item then
                local builds = CN:CopyNoteBuilds(item.note) or {}
                local names = {}
                for unusedIndex, entry in ipairs(builds) do
                    local class=entry.build.class
                    names[#names+1]=entry.name..' ('..(LOCALIZED_CLASS_NAMES_MALE and
                        LOCALIZED_CLASS_NAMES_MALE[class] or class)..')'
                end
                local summary = #names > 0 and (translations.TALENT_PLANNER..': '..table.concat(names,', ')) or ''
                preview:SetText(translations.GENERAL_PREVIEW:format(item.note.title, item.sender,
                    translations['GENERAL_'..item.channel] or item.channel, summary, item.note.body))
            else preview:SetText(translations.GENERAL_SELECT_NOTE) end
            preview:SetCursorPosition(0)
            scroll:SetVerticalScroll(0)
            widgetFactory.resizeEdit(preview, scroll, resize, 333)
        end
        dialogWindow.refreshInbox = refresh
        widgetFactory.action(dialogWindow, translations.ACCEPT_NOTE, 145, 20, -448,
            --- Execute the registered callback by accept general inbox.
            function()
            if selected then CN:AcceptGeneralInbox(selected); selected = nil; refresh() end
        end)
        widgetFactory.action(dialogWindow, translations.REJECT, 120, 175, -448,
            --- Execute the registered callback by reject general inbox.
            function()
            if selected then CN:RejectGeneralInbox(selected); selected = nil; refresh() end
        end)
        widgetFactory.action(dialogWindow, translations.CLOSE, 120, 640, -448,
            --- Execute the registered callback by hide.
            function() dialogWindow:Hide() end)
    end
    self:RefreshGeneralInbox()
    self.generalInboxWindow:Show()
    self.generalInboxWindow:Raise()
end

--- Refresh the general-note inbox when an existing view is available.
function CN:RefreshGeneralInbox()
    if self.generalInboxWindow and self.generalInboxWindow.refreshInbox then
        self.generalInboxWindow.refreshInbox()
    end
end
