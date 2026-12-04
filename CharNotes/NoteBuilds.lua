local addonName, CN = ...
local widgetFactory, translations, talentModel = CN.widgets, CN.L, CN.talents

--- Create or display the attached-build management dialog for the current notebook.
function CN:ShowNoteBuilds()
    if self.LogFunction then self:LogFunction('CN.ShowNoteBuilds','CALL',
        {noteOpen=self.notebook and self.notebook:IsShown() or false}) end
    local note = self.notebook
    if not note or not note:IsShown() then
        if self.LogFunction then self:LogFunction('CN.ShowNoteBuilds','FAIL',{reason='unavailable'}) end
        return
    end
    if not self.noteBuildsWindow then
        local buildManagerWindow = CreateFrame('Frame','ElvUICharNotesBuilds',UIParent)
        buildManagerWindow:SetSize(680,470)
        buildManagerWindow:SetPoint('CENTER')
        buildManagerWindow:SetFrameStrata('FULLSCREEN_DIALOG')
        buildManagerWindow:SetClampedToScreen(true)
        buildManagerWindow:SetMovable(true)
        buildManagerWindow:EnableMouse(true)
        buildManagerWindow:RegisterForDrag('LeftButton')
        buildManagerWindow:SetScript('OnDragStart',buildManagerWindow.StartMoving)
        buildManagerWindow:SetScript('OnDragStop',buildManagerWindow.StopMovingOrSizing)
        widgetFactory.backdrop(buildManagerWindow)
        self.noteBuildsWindow = buildManagerWindow
        widgetFactory.action(buildManagerWindow,'X',28,636,-12,
            --- Execute the registered callback by hide.
            function() buildManagerWindow:Hide() end)
        widgetFactory.caption(buildManagerWindow,translations.MANAGE_BUILDS,20,-18,16)
        widgetFactory.caption(buildManagerWindow,translations.BUILD_MANAGER_HINT,20,-48,11)
        local list = widgetFactory.list(buildManagerWindow,20,-87,245,320)
        widgetFactory.caption(buildManagerWindow,translations.BUILD_NAME,290,-89)
        local name = widgetFactory.edit(buildManagerWindow,352,28)
        name:SetMaxLetters(60)
        name:SetPoint('TOPLEFT',290,-112)
        local status = widgetFactory.caption(buildManagerWindow,'',290,-300,12)
        status:SetWidth(350)
        status:SetJustifyH('LEFT')
        local pendingRemoval
        --- Return the notebook that owns the displayed build collection.
        ---@return table|nil notebook Current notebook frame, if initialized.
        local function current() return CN.notebook end
        --- Refresh the build-manager rows and controls from the notebook's current selection.
        local function refresh()
            local noteEditor = current()
            local rows = {}
            for buildIndex, entry in ipairs(noteEditor.builds) do
                local class = entry.build.class
                local label = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
                rows[#rows+1] = {key=buildIndex,label=(entry.name..'  ·  '..label):gsub('|','||')}
            end
            list(rows,
                --- Execute the registered callback.
                ---@param index number Index of the selected list entry.
                function(index)
                pendingRemoval = nil
                noteEditor:selectBuild(index)
                name:SetText(noteEditor.builds[index].name)
                status:SetText('')
                refresh()
            end,noteEditor.activeBuild)
            if noteEditor.activeBuild and not noteEditor.builds[noteEditor.activeBuild] then noteEditor.activeBuild=nil end
        end
        buildManagerWindow.refresh = refresh
        buildManagerWindow.open =
            --- Execute the registered callback by show, raise.
            function()
            pendingRemoval = nil
            local noteEditor=current()
            name:SetText(noteEditor.builds[noteEditor.activeBuild] and noteEditor.builds[noteEditor.activeBuild].name or '')
            status:SetText('')
            refresh()
            buildManagerWindow:Show()
            buildManagerWindow:Raise()
        end
        widgetFactory.action(buildManagerWindow,translations.RENAME_BUILD,170,290,-159,
            --- Execute the registered callback.
            function()
            local noteEditor=current()
            local operationSucceeded, errorMessage=noteEditor:renameBuild(noteEditor.activeBuild,name:GetText())
            status:SetText(operationSucceeded and translations.BUILD_RENAMED or errorMessage)
            pendingRemoval=nil
            refresh()
        end)
        widgetFactory.action(buildManagerWindow,translations.NEW_BUILD,170,472,-159,
            --- Execute the registered callback.
            function()
            local noteEditor=current()
            local currentName=noteEditor.builds[noteEditor.activeBuild] and noteEditor.builds[noteEditor.activeBuild].name
            local newName=name:GetText()
            if newName==currentName then newName=nil end
            local index, errorMessage=noteEditor:addBuild(newName,talentModel.blank(noteEditor.build and noteEditor.build.class))
            if not index then status:SetText(errorMessage); return end
            pendingRemoval=nil
            name:SetText(noteEditor.builds[index].name)
            status:SetText(translations.BUILD_ADDED)
            refresh()
        end)
        widgetFactory.action(buildManagerWindow,translations.EDIT_BUILD,352,290,-202,
            --- Execute the registered callback by hide, show talent planner.
            function()
            local noteEditor=current()
            if not noteEditor.activeBuild then status:SetText(translations.SELECT_BUILD); return end
            buildManagerWindow:Hide()
            CN:ShowTalentPlanner(true)
        end)
        widgetFactory.action(buildManagerWindow,translations.DUPLICATE,170,290,-245,
            --- Execute the registered callback.
            function()
            local noteEditor=current()
            local original=noteEditor.builds[noteEditor.activeBuild]
            if not original then status:SetText(translations.SELECT_BUILD); return end
            local duplicateNumber,newName=2
            repeat
                local suffix=' ('..duplicateNumber..')'
                newName=original.name:sub(1,60-#suffix)..suffix
                duplicateNumber=duplicateNumber+1
                local duplicate=false
                for unusedIndex, entry in ipairs(noteEditor.builds) do
                    if entry.name:lower()==newName:lower() then duplicate=true; break end
                end
                if not duplicate then break end
            until duplicateNumber>100
            local index,errorMessage=noteEditor:addBuild(newName,original.build)
            if not index then status:SetText(errorMessage); return end
            pendingRemoval=nil
            name:SetText(noteEditor.builds[index].name)
            status:SetText(translations.BUILD_ADDED)
            refresh()
        end)
        widgetFactory.action(buildManagerWindow,translations.REMOVE,170,472,-245,
            --- Execute the registered callback.
            function()
            local noteEditor=current()
            if not noteEditor.activeBuild then status:SetText(translations.SELECT_BUILD); return end
            if pendingRemoval~=noteEditor.activeBuild then
                pendingRemoval=noteEditor.activeBuild
                status:SetText(translations.REMOVE_BUILD_CONFIRM)
                return
            end
            noteEditor:removeBuild(noteEditor.activeBuild)
            pendingRemoval=nil
            name:SetText(noteEditor.builds[noteEditor.activeBuild] and noteEditor.builds[noteEditor.activeBuild].name or '')
            status:SetText(translations.BUILD_REMOVED)
            refresh()
        end)
        widgetFactory.action(buildManagerWindow,translations.CLOSE,170,472,-420,
            --- Execute the registered callback by hide.
            function() buildManagerWindow:Hide() end)
        buildManagerWindow:SetScript('OnHide',
            --- Handle the window being hidden.
            function() name:ClearFocus() end)
        buildManagerWindow:Hide()
    end
    self.noteBuildsWindow.open()
    if self.LogFunction then self:LogFunction('CN.ShowNoteBuilds','RETURN',
        {success=true,buildNodes=#note.builds}) end
end
