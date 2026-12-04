local addonName, CN = ...
local widgetFactory, translations, talentModel = CN.widgets, CN.L, CN.talents
CN.MAX_BUILDS_PER_NOTE = 10
local linkKinds = {item=true, spell=true, talent=true, trait=true, trade=true, enchant=true}

--- Insert note text into the active notebook editor if it accepts input.
---@param text string Text to display, insert or process.
---@return boolean inserted Whether a supported link was inserted into the focused notebook editor.
function CN:InsertNoteLink(text)
    local body = self.notebook and self.notebook.body
    if not body or not body:HasFocus() or self:IsSecret(text) or
            type(text) ~= 'string' or #text > 1024 then return false end
    local kind = text:match('|H([%w]+):')
    if not linkKinds[kind] or not text:find('|h',1,true) then return false end
    body:Insert(text)
    if self.notebook.markDirty then self.notebook.markDirty() end
    return true
end

--- Handle posting or inserting a note link according to the requested button and chat behavior.
---@param link string Hyperlink payload identifying the linked object.
---@param text string Text to display, insert or process.
---@param button string|nil Mouse button name passed to the native link handler.
---@param postToChat boolean Whether the link should be posted to chat.
---@return boolean handled Whether the link was posted or handed to the native item-reference handler.
function CN:PostNoteLink(link, text, button, postToChat)
    if self:IsSecret(link) or self:IsSecret(text) then return false end
    local kind = type(link) == 'string' and link:match('^([%w]+):')
    if not linkKinds[kind] or type(text) ~= 'string' or #text > 1024 then return false end
    if postToChat or (IsShiftKeyDown and IsShiftKeyDown()) then
        if not text:find('|H'..link..'|h',1,true) then return false end
        if self.notebook and self.notebook.body then self.notebook.body:ClearFocus() end
        if ChatFrameUtil and ChatFrameUtil.OpenChat then
            if ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow() and ChatFrameUtil.InsertLink then
                ChatFrameUtil.InsertLink(text)
            else ChatFrameUtil.OpenChat(text) end
        elseif ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() and ChatEdit_InsertLink then
            ChatEdit_InsertLink(text)
        elseif ChatFrame_OpenChat then ChatFrame_OpenChat(text)
        else return false end
    elseif SetItemRef then SetItemRef(link,text,button or 'LeftButton')
    else return false end
    return true
end

--- Resolve and post the note link at the editor cursor when one is present.
---@return boolean posted Whether a supported link at the editor cursor was posted.
function CN:PostNoteLinkAtCursor()
    local body = self.notebook and self.notebook.body
    if not body then return false end
    local content, position = body:GetText() or '', body:GetCursorPosition()
    local search = 1
    while true do
        local first, headerEnd = content:find('|H[%w]+:[^|]-|h',search)
        if not first then break end
        local closeFirst, closeEnd = content:find('|h',headerEnd+1,true)
        if not closeFirst then break end
        if position >= first-1 and position <= closeEnd then
            local start = first
            if first > 10 and content:sub(first-10,first-1):match('^|c%x%x%x%x%x%x%x%x$') then
                start = first-10
            end
            local last = content:sub(closeEnd+1,closeEnd+2) == '|r' and closeEnd+2 or closeEnd
            local link = content:sub(first+2,headerEnd-2)
            local posted = self:PostNoteLink(link,content:sub(start,last),'LeftButton',true)
            if posted then return true end
        end
        search = closeEnd+1
    end
    self:Print(translations.SELECT_LINK_TO_POST)
    return false
end

--- Install the additive note-link handling hooks once.
function CN:InitializeNoteLinkHook()
    if self.noteLinkHooked or not hooksecurefunc then return end
    local handler =
        --- Execute the registered callback by insert note link.
        ---@param text string Text to display, insert or process.
        function(text) CN:InsertNoteLink(text) end
    if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == 'function' then
        hooksecurefunc(ChatFrameUtil,'InsertLink',handler)
    elseif type(ChatEdit_InsertLink) == 'function' then
        hooksecurefunc('ChatEdit_InsertLink',handler)
    else return end
    self.noteLinkHooked = true
end

--- Create the notebook editor panel and its native text-editing controls.
---@param parent table Parent UI object for the created region.
---@param layer number Frame-level offset above the parent frame.
---@return table panel Newly created notebook panel.
function CN:NotePanel(parent, layer)
    local notebookPanel = CreateFrame('Frame', nil, parent)
    notebookPanel:SetPoint('TOPLEFT', parent, 'TOPLEFT', 1, -63)
    notebookPanel:SetPoint('BOTTOMRIGHT', parent, 'BOTTOMRIGHT', -1, 1)
    notebookPanel:SetFrameLevel(parent:GetFrameLevel()+layer)
    notebookPanel:EnableMouse(true)
    widgetFactory.backdrop(notebookPanel)
    notebookPanel:Hide()
    return notebookPanel
end

--- Trim surrounding whitespace from optional note text.
---@param inputText string Text to process.
---@return string trimmedText Text without surrounding whitespace, or an empty string for absent input.
local function clean(inputText)
    return (inputText or ''):match('^%s*(.-)%s*$')
end

--- Compare two talent builds by their class, ranks and choices.
---@param leftBuild table Left build to compare.
---@param rightBuild table Right build to compare.
---@return boolean equal Whether the class, ranks and choices agree.
local function sameBuild(leftBuild,rightBuild)
    if not leftBuild or not rightBuild then return leftBuild == rightBuild end
    if leftBuild.class ~= rightBuild.class then return false end
    for unusedIndex, field in ipairs({'ranks','choices'}) do
        local left, right = leftBuild[field] or {}, rightBuild[field] or {}
        for key, value in pairs(left) do if right[key] ~= value then return false end end
        for key, value in pairs(right) do if left[key] ~= value then return false end end
    end
    return true
end

--- Compare the saved build collections to detect notebook changes.
---@param leftBuilds table Left builds to compare.
---@param rightBuilds table Right builds to compare.
---@return boolean equal Whether the named build collections match in order and content.
local function sameBuilds(leftBuilds,rightBuilds)
    if #leftBuilds ~= #rightBuilds then return false end
    for buildIndex, entry in ipairs(leftBuilds) do
        if entry.name ~= rightBuilds[buildIndex].name or not sameBuild(entry.build,rightBuilds[buildIndex].build) then return false end
    end
    return true
end

-- Saved notes from v1.12 and earlier have one `build`. Keep reading that
-- field, but use named `builds` for all new edits and received guides.
--- Validate and independently copy the builds attached to a note, enforcing the per-note limit.
---@param note table General note record containing attached builds.
---@return table|nil builds Independent validated named build copies; nil for invalid or oversized input.
---@return string|nil errorMessage Localized validation failure.
function CN:CopyNoteBuilds(note)
    local result = {}
    if type(note) ~= 'table' then return result end
    local source = note.builds
    if type(source) ~= 'table' then
        source = note.build and {{name=translations.DEFAULT_BUILD:format(1), build=note.build}} or {}
    end
    for buildIndex, entry in ipairs(source) do
        if buildIndex > self.MAX_BUILDS_PER_NOTE then return nil, translations.BUILD_LIMIT:format(self.MAX_BUILDS_PER_NOTE) end
        local name = type(entry) == 'table' and type(entry.name) == 'string' and clean(entry.name) or ''
        local build = type(entry) == 'table' and entry.build
        if #name < 1 or #name > 60 or name:find('[\r\n\t]') or type(build) ~= 'table' or
                not talentModel.spec[build.class] or type(build.ranks) ~= 'table' or
                (build.choices and type(build.choices) ~= 'table') then return nil, translations.INVALID_BUILD end
        result[buildIndex] = {name=name, build=talentModel.copy(build)}
    end
    return result
end

--- Validate and persist a general note and its independent talent builds; return its identifier or a localized error.
---@param id number|nil Existing general-note ID, or nil to create a note.
---@param title string Display title or support issue summary.
---@param body string General-note body text.
---@param buildsOrBuild table|nil Named build collection or a legacy single talent build.
---@param activeBuild number|nil Optional index of the selected attached build.
---@return number|nil noteId Saved note identifier; nil if validation failed.
---@return string|nil errorMessage Localized validation failure.
--- Side effects: updates the applicable SavedVariables state.
function CN:SaveGeneralNote(id, title, body, buildsOrBuild, activeBuild)
    if self.LogFunction then self:LogFunction('CN.SaveGeneralNote','CALL',
        {nameRedacted=true,textRedacted=true,titleBytes=type(title)=='string' and #title or 0,
        noteBytes=type(body)=='string' and #body or 0,
        builds=type(buildsOrBuild)=='table' and #buildsOrBuild or 0,created=id==nil}) end
    title = clean(title)
    if title == '' then return nil, translations.NEED_TITLE end
    local source = {builds=buildsOrBuild}
    if type(buildsOrBuild) == 'table' and buildsOrBuild.class then source = {build=buildsOrBuild} end
    local builds, errorMessage = self:CopyNoteBuilds(source)
    if not builds then return nil, errorMessage end
    local selected = #builds > 0 and math.min(math.max(tonumber(activeBuild) or 1,1),#builds) or nil
    if selected then selected = math.floor(selected) end
    local notes = self.db.generalNotes
    local previousEntry = id and notes[id]
    if not previousEntry then
        id = (self.db.nextNoteID or 0)+1
        while notes[id] do id = id+1 end
        self.db.nextNoteID = id
    end
    local now = time()
    notes[id] = {title=title, body=body or '', created=previousEntry and previousEntry.created or now,
        updated=now, builds=builds, activeBuild=selected,
        build=selected and talentModel.copy(builds[selected].build) or nil}
    if self.LogEvent then self:LogEvent('NOTE_SAVED', 'general; ' .. (previousEntry and 'updated' or 'created')) end
    if self.LogFunction then self:LogFunction('CN.SaveGeneralNote','RETURN',
        {success=true,created=previousEntry==nil,builds=#builds}) end
    return id
end

--- Collect general notes matching the search text for the notebook list.
---@param search string|nil Optional search text.
---@return table rows Matching general-note records with their identifiers, in display order.
function CN:FindGeneralNotes(search)
    local query = clean(search):lower()
    local rows = {}
    for id, note in pairs(self.db.generalNotes) do
        local matched = note.title:lower():find(query,1,true) or note.body:lower():find(query,1,true)
        if not matched then
            for unusedIndex, entry in ipairs(note.builds or {}) do
                if type(entry.name) == 'string' and entry.name:lower():find(query,1,true) then
                    matched = true; break
                end
            end
        end
        if matched then
            rows[#rows+1] = {id=id, note=note}
        end
    end
    table.sort(rows,
        --- Compare two entries for the requested sort order.
        ---@param leftNote table Left note to compare.
        ---@param rightNote table Right note to compare.
        ---@return boolean matches True when the documented condition or operation succeeds; otherwise false.
        function(leftNote,rightNote)
        if leftNote.note.updated == rightNote.note.updated then return leftNote.id > rightNote.id end
        return leftNote.note.updated > rightNote.note.updated
    end)
    return rows
end

--- Close the note-related views through their existing window state.
function CN:CloseNoteViews()
    if self.noteEdit then self.noteEdit:ClearFocus() end
    if self.nameEdit then self.nameEdit:ClearFocus() end
    if self.search then self.search:ClearFocus() end
    if self.notebook then self.notebook:Hide() end
    if self.planner then self.planner:Hide() end
end

--- Create a positioned notebook action button and attach its callback.
---@param parent table Parent UI object for the created region.
---@param caption string Button or dialog caption.
---@param width number Requested width in UI units.
---@param horizontalOffset number Horizontal anchor offset in UI units.
---@param verticalOffset number Vertical anchor offset in UI units.
---@param callback function Action invoked by the surrounding operation.
---@return table button Created notebook action button.
local function action(parent, caption, width, horizontalOffset, verticalOffset, callback)
    local actionButton = widgetFactory.button(parent, caption, width, 28, callback)
    actionButton:SetPoint('TOPLEFT', horizontalOffset, verticalOffset)
    return actionButton
end
widgetFactory.action = action

--- Create a positioned notebook text label.
---@param parent table Parent UI object for the created region.
---@param text string Text to display, insert or process.
---@param horizontalOffset number Horizontal anchor offset in UI units.
---@param verticalOffset number Vertical anchor offset in UI units.
---@param size number Requested display size.
---@return table label Created font region.
local function caption(parent, text, horizontalOffset, verticalOffset, size)
    local line = widgetFactory.label(parent,text,size or 12)
    line:SetPoint('TOPLEFT',horizontalOffset,verticalOffset)
    return line
end
widgetFactory.caption = caption

-- Scrollable lists reuse visible controls as the data changes.
--- Create the scrollable notebook list and return its row-display function and container.
---@param parent table Parent UI object for the created region.
---@param horizontalOffset number Horizontal anchor offset in UI units.
---@param verticalOffset number Vertical anchor offset in UI units.
---@param width number Requested width in UI units.
---@param height number Requested height in UI units.
---@return function displayRows Function that updates rows, selection and row callbacks.
---@return table container Created list container.
function widgetFactory.list(parent, horizontalOffset, verticalOffset, width, height)
    local box = CreateFrame('Frame',nil,parent)
    box:SetSize(width,height)
    box:SetPoint('TOPLEFT',horizontalOffset,verticalOffset)
    widgetFactory.backdrop(box)
    local scroll = CreateFrame('ScrollFrame',nil,box)
    scroll:SetPoint('TOPLEFT',5,-5)
    scroll:SetPoint('BOTTOMRIGHT',-17,5)
    local child = CreateFrame('Frame',nil,scroll)
    child:SetSize(width-24,1)
    scroll:SetScrollChild(child)
    local refresh = widgetFactory.scroll(box,scroll,child,32)
    local pool = {}
    --- Populate the notebook list with rows, selection state and selection callbacks.
    ---@param rows table Ordered collection of rows to display or format.
    ---@param onSelect function Callback invoked for a selected row.
    ---@param selected any Current selected row identifier.
    local function display(rows, onSelect, selected)
        for rowIndex, item in ipairs(rows) do
            if not pool[rowIndex] then
                local rowButton = widgetFactory.button(child,'',width-24,29,
                    --- Execute the registered callback.
                    ---@param self table Object whose state this operation uses.
                    function(self) onSelect(self.key) end)
                rowButton:SetPoint('TOPLEFT',0,-(rowIndex-1)*32)
                local fontString = rowButton:GetFontString()
                fontString:ClearAllPoints()
                fontString:SetPoint('LEFT',8,0)
                fontString:SetWidth(width-40)
                fontString:SetJustifyH('LEFT')
                fontString:SetWordWrap(false)
                pool[rowIndex] = rowButton
            end
            local rowButton = pool[rowIndex]
            rowButton:SetText(item.label)
            rowButton.key = item.key
            rowButton:SetScript('OnClick',
                --- Respond to a click.
                ---@param self table Object whose state this operation uses.
                function(self) onSelect(self.key) end)
            rowButton.cnAccent = selected == item.key
            widgetFactory.backdrop(rowButton,1,rowButton.cnAccent)
            rowButton:Show()
        end
        for i=#rows+1,#pool do pool[i]:Hide() end
        child:SetHeight(math.max(1,#rows*32))
        refresh()
    end
    return display,box
end

--- Create or display the notebook window with its saved-note list, editor and build controls.
--- Side effects: updates the applicable SavedVariables state.
function CN:ShowNotebook()
    self:ShowWindow()
    if self.optionsPanel then self.optionsPanel:Hide() end
    if not self.notebook then
        local notebookPanel = self:NotePanel(self.window,24)
        self.notebook = notebookPanel
        caption(notebookPanel,translations.GENERAL_NOTES,19,-13,16)
        action(notebookPanel,translations.PLAYERS_HEADER,190,587,-8,
            --- Execute the registered callback by show window.
            function() self:ShowWindow() end)
        local search = widgetFactory.edit(notebookPanel,231,28)
        search:SetPoint('TOPLEFT',20,-69)
        caption(notebookPanel,translations.SEARCH_HINT,20,-48)
        local list, listBox = widgetFactory.list(notebookPanel,20,-107,231,330)
        local empty = caption(listBox,translations.EMPTY_LIST,10,-15)
        local title = widgetFactory.edit(notebookPanel,508,28)
        title:SetMaxLetters(160)
        title:SetPoint('TOPLEFT',269,-69)
        caption(notebookPanel,translations.NOTE_TITLE,269,-48)
        caption(notebookPanel,translations.NOTE_HEADER,269,-112)
        local linkHint = caption(notebookPanel,translations.NOTE_LINK_HINT,345,-112,11)
        linkHint:SetWidth(270)
        linkHint:SetJustifyH('RIGHT')
        local box = CreateFrame('Frame',nil,notebookPanel)
        box:SetPoint('TOPLEFT',269,-136)
        box:SetSize(508,256)
        widgetFactory.backdrop(box)
        -- Use the client's complete scrollable editor when available. Its
        -- EditBox owns native click placement, selection, and arrow movement.
        local operationSucceeded, template = pcall(CreateFrame,'ScrollFrame',nil,box,'InputScrollFrameTemplate')
        local candidate = operationSucceeded and template and template.EditBox
        local valid, kind = false, nil
        if candidate and type(candidate) ~= 'function' and candidate.GetObjectType then
            valid, kind = pcall(candidate.GetObjectType,candidate)
        end
        local native = valid and kind == 'EditBox'
        if operationSucceeded and template and not native then template:Hide() end
        local scroll, body, resize
        if native then
            scroll, body = template, template.EditBox
            scroll:SetPoint('TOPLEFT',6,-6)
            scroll:SetPoint('BOTTOMRIGHT',-22,6)
            if scroll.CharCount and type(scroll.CharCount) ~= 'function' then
                scroll.CharCount:Hide()
            end
            body:SetAutoFocus(false)
            body:EnableMouse(true)
            body:SetMultiLine(true)
            body:SetMaxLetters(0)
            if body.SetAltArrowKeyMode then body:SetAltArrowKeyMode(false) end
            if body.SetHistoryLines then body:SetHistoryLines(0) end
            body:SetFontObject(ChatFontNormal)
            body:SetTextColor(.94,.96,.99)
            body:SetTextInsets(4,4,6,6)
            body:SetScript('OnEscapePressed',
                --- Handle Escape in the edit box by clear focus.
                ---@param self table Object whose state this operation uses.
                function(self) self:ClearFocus() end)
            widgetFactory.attachCaret(body,true)
            --- Update the note editor dimensions for its current text and available space.
            local function sizeEditor()
                local width = scroll:GetWidth()
                if width and width > 30 then body:SetWidth(width-8) end
            end
            scroll:HookScript('OnSizeChanged',sizeEditor)
            scroll:HookScript('OnShow',sizeEditor)
            sizeEditor()
            scroll:EnableMouse(true)
            scroll:HookScript('OnMouseDown',
                --- Handle OnMouseDown from the client.
                ---@param unusedArgument any Callback argument intentionally not used.
                ---@param button table Button or mouse-button value supplied by the caller.
                function(unusedArgument,button)
                if button == 'LeftButton' then body:SetFocus() end
            end)
            if not body:GetScript('OnMouseWheel') then
                body:EnableMouseWheel(true)
                body:SetScript('OnMouseWheel',
                    --- Respond to mouse-wheel scrolling.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param delta number Requested rank change or scroll delta.
                    function(unusedArgument,delta)
                    local wheel = scroll:GetScript('OnMouseWheel')
                    if wheel then wheel(scroll,delta) end
                end)
            end
        else
            scroll = CreateFrame('ScrollFrame',nil,box)
            scroll:SetPoint('TOPLEFT',6,-6)
            scroll:SetPoint('BOTTOMRIGHT',-18,6)
            body = widgetFactory.edit(scroll,480,244,true)
            scroll:SetScrollChild(body)
            resize = widgetFactory.scroll(box,scroll,body,35)
            scroll:EnableMouse(true)
            scroll:SetScript('OnMouseDown',
                --- Handle OnMouseDown from the client.
                ---@param unusedArgument any Callback argument intentionally not used.
                ---@param button table Button or mouse-button value supplied by the caller.
                function(unusedArgument,button)
                if button == 'LeftButton' then body:SetFocus() end
            end)
            local cursorPosition
            body:HookScript('OnCursorChanged',
                --- React to cursor movement.
                ---@param unusedArgument any Callback argument intentionally not used.
                ---@param horizontalOffset number Horizontal anchor offset in UI units.
                ---@param verticalOffset number Vertical anchor offset in UI units.
                ---@param cursorWidth any Cursor width supplied to this operation.
                ---@param cursorHeight any Cursor height supplied to this operation.
                function(unusedArgument,horizontalOffset,verticalOffset,cursorWidth,cursorHeight)
                if type(verticalOffset) ~= 'number' or type(cursorHeight) ~= 'number' then return end
                local position = body:GetCursorPosition()
                if position == cursorPosition then return end
                cursorPosition = position
                local offset = scroll:GetVerticalScroll() or 0
                local top, bottom = -verticalOffset, -verticalOffset + cursorHeight
                if top < offset then scroll:SetVerticalScroll(math.max(0,top))
                elseif bottom > offset+scroll:GetHeight() then
                    scroll:SetVerticalScroll(bottom-scroll:GetHeight())
                end
            end)
        end
        notebookPanel.nativeNoteEditor = native
        -- Hyperlinks remain editable. Posting a saved link uses the button.
        if body.SetHyperlinksEnabled then body:SetHyperlinksEnabled(false) end
        action(notebookPanel,translations.POST_LINK,155,620,-104,
            --- Execute the registered callback by post note link at cursor.
            function() CN:PostNoteLinkAtCursor() end)
        local stamp = caption(notebookPanel,'',269,-403,11)
        local attached = caption(notebookPanel,'',269,-422,11)
        attached:SetWidth(340)
        --- Refresh the displayed name and state of the currently selected talent build.
        function notebookPanel:refreshBuildLabel()
            local entry = self.builds and self.builds[self.activeBuild]
            attached:SetText(entry and translations.ATTACHED_BUILDS:format(#self.builds,entry.name:gsub('|','||'),
                (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[entry.build.class] or entry.build.class))
                or translations.NO_ATTACHED_BUILDS)
        end
        --- Mark the current note editor as having unsaved changes.
        local function dirty()
            if notebookPanel.loading then return end
            notebookPanel.dirty = title:GetText() ~= notebookPanel.savedTitle or body:GetText() ~= notebookPanel.savedBody
                or notebookPanel.activeBuild ~= notebookPanel.savedActiveBuild or not sameBuilds(notebookPanel.builds,notebookPanel.savedBuilds)
            local note = self.db.generalNotes[notebookPanel.id]
            stamp:SetText(notebookPanel.dirty and translations.UNSAVED or
                (note and translations.NOTE_DATES:format(date('%x',note.created),date('%x %H:%M',note.updated)) or ''))
        end
        notebookPanel.markDirty = dirty
        notebookPanel.isDirty =
            --- Execute the registered callback; return `notebookPanel.dirty`.
            ---@return any result Returns `notebookPanel.dirty`.
            function() dirty(); return notebookPanel.dirty end
        --- Select an existing attached talent build by index and refresh the editor state.
        ---@param index number Index of the selected list entry.
        ---@return boolean selected Whether the requested build could be selected.
        function notebookPanel:selectBuild(index)
            if not self.builds[index] then return false end
            if index == self.activeBuild then return true end
            if CN.planner and CN.planner.note == self then CN.planner:Hide() end
            self.activeBuild = index
            self.build = talentModel.copy(self.builds[index].build)
            self.markDirty()
            self:refreshBuildLabel()
            return true
        end
        --- Validate and append an independent named build to the note, respecting its build limit.
        ---@param name string Name used to resolve the requested record or UI object.
        ---@param build table Talent build with ranks and choices.
        ---@return number|nil buildIndex Index of the newly selected build; nil on failure.
        ---@return string|nil errorMessage Localized validation failure.
        function notebookPanel:addBuild(name, build)
            if #self.builds >= CN.MAX_BUILDS_PER_NOTE then
                return nil, translations.BUILD_LIMIT:format(CN.MAX_BUILDS_PER_NOTE)
            end
            name = clean(name)
            if name == '' then
                local buildNumber = #self.builds+1
                name = translations.DEFAULT_BUILD:format(buildNumber)
                local used = true
                while used do
                    used = false
                    for unusedIndex, entry in ipairs(self.builds) do
                        if entry.name:lower() == name:lower() then buildNumber=buildNumber+1; name=translations.DEFAULT_BUILD:format(buildNumber); used=true; break end
                    end
                end
            end
            if #name > 60 or name:find('[\r\n\t]') then return nil, translations.BUILD_NAME_INVALID end
            for unusedIndex, entry in ipairs(self.builds) do
                if entry.name:lower() == name:lower() then return nil, translations.BUILD_NAME_DUPLICATE end
            end
            build = talentModel.copy(build) or talentModel.blank(self.build and self.build.class)
            self.builds[#self.builds+1] = {name=name, build=build}
            self.activeBuild = #self.builds
            self.build = talentModel.copy(build)
            self.markDirty()
            self:refreshBuildLabel()
            return self.activeBuild
        end
        --- Replace the currently selected build with a copy of the supplied build or add one when none is selected.
        ---@param build table Talent build with ranks and choices.
        ---@return number|nil buildIndex Index of the selected or newly created build; nil on failure.
        ---@return string|nil errorMessage Localized failure when adding a build.
        function notebookPanel:setBuild(build)
            if not self.activeBuild then return self:addBuild(nil,build) end
            self.builds[self.activeBuild].build = talentModel.copy(build)
            self.build = talentModel.copy(build)
            self.markDirty()
            self:refreshBuildLabel()
            return self.activeBuild
        end
        --- Validate and rename the specified build without affecting its allocation data.
        ---@param index number Index of the selected list entry.
        ---@param name string Name used to resolve the requested record or UI object.
        ---@return boolean renamed Whether the requested rename was valid and accepted.
        ---@return string|nil errorMessage Localized validation failure.
        function notebookPanel:renameBuild(index,name)
            local entry = self.builds[index]
            name = clean(name)
            if not entry or name == '' or #name > 60 or name:find('[\r\n\t]') then
                return false, translations.BUILD_NAME_INVALID
            end
            for buildIndex, other in ipairs(self.builds) do
                if buildIndex ~= index and other.name:lower() == name:lower() then return false, translations.BUILD_NAME_DUPLICATE end
            end
            entry.name = name
            self.markDirty()
            self:refreshBuildLabel()
            return true
        end
        --- Remove the selected build and update the active selection.
        ---@param index number Index of the selected list entry.
        ---@return boolean removed Whether the selected build was removed.
        function notebookPanel:removeBuild(index)
            if not self.builds[index] then return false end
            if CN.planner and CN.planner.note == self then CN.planner:Hide() end
            table.remove(self.builds,index)
            if #self.builds == 0 then self.activeBuild,self.build=nil,nil
            else
                self.activeBuild = math.min(self.activeBuild - (index < self.activeBuild and 1 or 0),#self.builds)
                self.build = talentModel.copy(self.builds[self.activeBuild].build)
            end
            self.markDirty()
            self:refreshBuildLabel()
            return true
        end
        title:SetScript('OnTextChanged',dirty)
        body:HookScript('OnTextChanged',
            --- React to an edit-box text change.
            function()
            if not native then widgetFactory.resizeEdit(body,scroll,resize,244) end
            dirty()
        end)
        local loadNote, refresh
        local confirm = CreateFrame('Frame',nil,notebookPanel)
        confirm:SetAllPoints(notebookPanel)
        confirm:SetFrameLevel(notebookPanel:GetFrameLevel()+15)
        confirm:EnableMouse(true)
        widgetFactory.backdrop(confirm)
        local message = caption(confirm,'',65,-170,15)
        action(confirm,OKAY or 'OK',140,70,-220,
            --- Execute the registered callback.
            function()
            local callback = confirm.pending
            confirm:Hide()
            if callback then callback() end
        end)
        action(confirm,translations.CANCEL,140,220,-220,
            --- Execute the registered callback.
            function() confirm:Hide() end)
        confirm:Hide()
        --- Present a confirmation prompt and invoke the supplied action only after confirmation.
        ---@param text string Text to display, insert or process.
        ---@param callback function Action invoked by the surrounding operation.
        local function ask(text, callback)
            title:ClearFocus()
            body:ClearFocus()
            message:SetText(text)
            confirm.pending = callback
            confirm:Show()
        end
        --- Load the selected saved general note into the editor using the notebook selection flow.
        ---@param id any Identifier for the selected record, tag, node or build.
        local function selectNote(id)
            if id and id == notebookPanel.id then return end
            dirty()
            if notebookPanel.dirty then ask(translations.DISCARD_NOTE,
                --- Execute the registered callback.
                function() loadNote(id) end)
            else loadNote(id) end
        end
        refresh =
            --- Execute the registered callback by find general notes.
            function()
            local rows = {}
            for unusedIndex, item in ipairs(self:FindGeneralNotes(search:GetText())) do
                rows[#rows+1] = {key=item.id,label=item.note.title:gsub('|','||')}
            end
            list(rows,selectNote,notebookPanel.id)
            empty:SetShown(#rows==0)
        end
        loadNote =
            --- Execute the registered callback by hide, copy note builds, refresh build label.
            ---@param id any Identifier for the selected record, tag, node or build.
            function(id)
            if id ~= notebookPanel.id and self.planner and self.planner.note == notebookPanel then self.planner:Hide() end
            if id ~= notebookPanel.id and self.noteBuildsWindow then self.noteBuildsWindow:Hide() end
            local note = self.db.generalNotes[id]
            notebookPanel.id = id
            notebookPanel.builds = self:CopyNoteBuilds(note) or {}
            notebookPanel.activeBuild = note and note.activeBuild or (#notebookPanel.builds > 0 and 1 or nil)
            if not notebookPanel.builds[notebookPanel.activeBuild] then notebookPanel.activeBuild = #notebookPanel.builds > 0 and 1 or nil end
            notebookPanel.build = notebookPanel.activeBuild and talentModel.copy(notebookPanel.builds[notebookPanel.activeBuild].build) or nil
            notebookPanel.loading = true
            title:SetText(note and note.title or '')
            body:SetText(note and note.body or '')
            notebookPanel.savedTitle, notebookPanel.savedBody = title:GetText(), body:GetText()
            notebookPanel.savedBuilds = self:CopyNoteBuilds({builds=notebookPanel.builds}) or {}
            notebookPanel.savedActiveBuild = notebookPanel.activeBuild
            body:SetCursorPosition(0)
            scroll:SetVerticalScroll(0)
            notebookPanel.loading, notebookPanel.dirty = false,false
            stamp:SetText(note and translations.NOTE_DATES:format(date('%x',note.created),date('%x %H:%M',note.updated)) or '')
            notebookPanel:refreshBuildLabel()
            refresh()
        end
        notebookPanel.title, notebookPanel.body, notebookPanel.loadNote, notebookPanel.refresh = title,body,loadNote,refresh
        search:SetScript('OnTextChanged',refresh)
        action(notebookPanel,translations.SHARE_GENERAL,110,335,-8,
            --- Execute the registered callback by show general share dialog.
            function()
            if not notebookPanel.id or notebookPanel.isDirty() then stamp:SetText(translations.SAVE_BEFORE_SHARE); return end
            self:ShowGeneralShareDialog(notebookPanel.id)
        end)
        action(notebookPanel,translations.GENERAL_INBOX,120,455,-8,
            --- Execute the registered callback by show general inbox.
            function() self:ShowGeneralInbox() end)
        action(notebookPanel,translations.MANAGE_BUILDS,155,620,-409,
            --- Execute the registered callback by show note builds.
            function() self:ShowNoteBuilds() end)
        action(notebookPanel,translations.NEW,231,20,-449,
            --- Execute the registered callback.
            function() selectNote(nil) end)
        action(notebookPanel,translations.SAVE,100,269,-449,
            --- Execute the registered callback by save general note.
            function()
            local id, errorMessage = self:SaveGeneralNote(notebookPanel.id,title:GetText(),body:GetText(),notebookPanel.builds,notebookPanel.activeBuild)
            if id then loadNote(id) else stamp:SetText(errorMessage) end
        end)
        action(notebookPanel,translations.REMOVE,100,377,-449,
            --- Execute the registered callback.
            --- Side effects: updates the applicable SavedVariables state.
            function()
            if notebookPanel.id then ask(translations.DELETE_NOTE,
                --- Execute the registered callback.
                --- Side effects: updates the applicable SavedVariables state.
                function()
                self.db.generalNotes[notebookPanel.id] = nil
                loadNote(nil)
            end) end
        end)
        action(notebookPanel,translations.SHOW_PLANNER,292,485,-449,
            --- Execute the registered callback by show talent planner.
            function() self:ShowTalentPlanner(true) end)
        notebookPanel:SetScript('OnHide',
            --- Handle the window being hidden by hide.
            function()
            search:ClearFocus(); title:ClearFocus(); body:ClearFocus(); confirm:Hide()
            if self.planner and self.planner.note == notebookPanel then self.planner:Hide() end
            if self.noteBuildsWindow then self.noteBuildsWindow:Hide() end
        end)
        loadNote(nil)
    end
    self.notebook:Show()
    self.notebook.refresh()
    self:InitializeNoteLinkHook()
end
