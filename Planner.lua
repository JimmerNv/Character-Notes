local addonName, CN = ...
local widgetFactory, translations, talentModel = CN.widgets, CN.L, CN.talents
--- Record a planner diagnostic event through the optional support logger.
---@param method string Diagnostic operation name.
---@param phase string Diagnostic operation phase.
---@param params table|nil Redacted diagnostic parameters.
local function trace(method,phase,params)
    if CN.LogFunction then CN:LogFunction(method,phase,params) end
end

--- Resolve the localized display name for a class token.
---@param token string Client class token.
---@return string name Localized class name or the supplied class token.
local function className(token)
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token] or token
end

--- Resolve the readable name and icon for a talent entry, with fallback display values.
---@param entry table|nil Character or talent entry being processed.
---@return string name Readable entry name.
---@return number|string icon Texture ID or path.
local function entryInfo(entry)
    if not entry then return '?',134400 end
    local spell = C_Spell.GetSpellInfo(entry.spell)
    local name = entry.name and entry.name ~= '' and entry.name
    local icon = entry.icon and entry.icon ~= 0 and entry.icon
    return name or (spell and spell.name) or tostring(entry.spell), icon or (spell and spell.iconID) or 134400
end

--- Attach a descriptive hover hint to a planner button.
---@param button table Button or mouse-button value supplied by the caller.
---@param text string Text to display, insert or process.
local function hint(button, text)
    button:HookScript('OnEnter',
        --- Handle pointer entry.
        ---@param hoveredButton any Hovered button supplied to this operation.
        function(hoveredButton)
        GameTooltip:SetOwner(hoveredButton,'ANCHOR_TOP')
        GameTooltip:SetText(text)
        GameTooltip:Show()
    end)
    button:HookScript('OnLeave',
        --- Handle pointer exit.
        function() GameTooltip:Hide() end)
end

--- Display the selected talent button's entry information in the tooltip.
---@param button table Button or mouse-button value supplied by the caller.
local function tooltip(button)
    local plannerWindow, talentNode = CN.planner, button.node
    local entry = talentModel.entry(talentNode,plannerWindow.build) or talentNode.entries[1]
    local rank = plannerWindow.build.ranks[talentNode.id] or 0
    GameTooltip:SetOwner(button,'ANCHOR_RIGHT')
    -- The trait tooltip receives a rank, unlike the generic spell tooltip.
    if GameTooltip.SetTraitEntry then
        GameTooltip:SetTraitEntry(entry.id,math.max(1,rank))
    elseif GameTooltip.AppendInfo then
        GameTooltip:SetText((entryInfo(entry)))
        GameTooltip:AppendInfo('GetTraitEntry',entry.id,math.max(1,rank))
    elseif entry.spell and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(entry.spell)
    else
        GameTooltip:SetText((entryInfo(entry)))
    end
    GameTooltip:AddLine(('%d / %d'):format(rank,talentNode.max),1,.85,.35)
    local needed = math.max(talentNode.cost,entry.cost)
    if needed>0 then GameTooltip:AddLine(translations.TREE_NEEDS:format(needed),.8,.85,.93,true) end
    for unusedIndex, ids in ipairs({talentNode.required,talentNode.any}) do
        for unusedIndex, id in ipairs(ids) do
            local parent = plannerWindow.model.nodes[id]
            local name = entryInfo(talentModel.entry(parent,plannerWindow.build))
            GameTooltip:AddLine(('%s  %d/%d'):format(name,plannerWindow.build.ranks[id] or 0,parent.max),.8,.85,.93,true)
        end
    end
    if #talentNode.entries>1 then GameTooltip:AddLine(translations.SWITCH_CHOICE,.65,.85,1,true) end
    GameTooltip:Show()
end

--- Update the planner status text.
---@param plannerWindow table Talent planner window and state.
---@param text string Text to display, insert or process.
local function status(plannerWindow,text)
    plannerWindow.message:SetText(text or '')
end

--- Return a selected build to its originating note/editor context.
---@param plannerWindow table Talent planner window and state.
---@param build table Selected talent build to return to the originating editor.
local function accept(plannerWindow,build)
    local nodeCount=0
    for unusedIndex in pairs(build.ranks or {}) do nodeCount=nodeCount+1 end
    trace('Planner.AcceptBuild','CALL',{class=build.class,buildNodes=nodeCount,fromNote=plannerWindow.note~=nil})
    plannerWindow.build = build
    plannerWindow.drafts[build.class] = build
    if plannerWindow.note then
        plannerWindow.note:setBuild(build)
    end
    status(plannerWindow)
    plannerWindow:Refresh()
    trace('Planner.AcceptBuild','RETURN',{class=build.class,success=true})
end

--- Handle a talent-node click by validating the requested planner allocation change.
---@param button table Button or mouse-button value supplied by the caller.
---@param key string Mouse button supplied by the click handler.
local function talentClick(button, key)
    local plannerWindow, node = CN.planner,button.node
    if plannerWindow.note and IsControlKeyDown and IsControlKeyDown() then
        local entry = talentModel.entry(node,plannerWindow.build) or node.entries[1]
        local link
        if entry and entry.spell then
            if C_Spell and C_Spell.GetSpellLink then link=C_Spell.GetSpellLink(entry.spell)
            elseif GetSpellLink then link=GetSpellLink(entry.spell) end
        end
        if link and not CN:IsSecret(link) and plannerWindow.note.body then
            plannerWindow.note.body:Insert(link)
            plannerWindow.note.markDirty()
            status(plannerWindow,translations.TALENT_LINK_ADDED)
        else status(plannerWindow,translations.TALENT_LINK_UNAVAILABLE) end
        return
    end
    local candidate
    if IsShiftKeyDown() and #node.entries>1 then
        candidate = talentModel.copy(plannerWindow.build)
        local current = talentModel.entry(node,candidate)
        for choiceIndex,talentEntry in ipairs(node.entries) do
            if talentEntry==current then
                candidate.choices[node.id] = node.entries[choiceIndex%#node.entries+1].id
                break
            end
        end
        if not talentModel.valid(plannerWindow.model,candidate) then candidate = nil end
    else
        candidate = talentModel.adjust(plannerWindow.model,plannerWindow.build,node.id,key=='RightButton' and -1 or 1)
    end
    if candidate then
        if CN.LogEvent then
            local before = tonumber(plannerWindow.build.ranks[node.id]) or 0
            local after = tonumber(candidate.ranks[node.id]) or 0
            local kind = after > before and 'POINT_ADDED' or (after < before and 'POINT_REMOVED' or 'CHOICE_CHANGED')
            CN:LogEvent(kind, 'class=' .. tostring(plannerWindow.build.class) .. '; node=' .. tostring(node.id) .. '; rank=' .. before .. '->' .. after)
        end
        accept(plannerWindow,candidate); tooltip(button)
    else
        if CN.LogEvent then CN:LogEvent('TALENT_ACTION_BLOCKED', 'class=' .. tostring(plannerWindow.build.class)) end
        status(plannerWindow,translations.BLOCKED_RANK)
    end
end

--- Create an addon-owned talent-node button for the requested tree pane.
---@param pane table Talent tree display pane.
---@return table button Created talent-node button.
local function talentButton(pane)
    local talentButtonFrame = CreateFrame('Button',nil,pane)
    talentButtonFrame:SetSize(33,33)
    widgetFactory.backdrop(talentButtonFrame)
    talentButtonFrame.icon = talentButtonFrame:CreateTexture(nil,'ARTWORK')
    talentButtonFrame.icon:SetPoint('TOPLEFT',2,-2)
    talentButtonFrame.icon:SetPoint('BOTTOMRIGHT',-2,2)
    talentButtonFrame.icon:SetTexCoord(.07,.93,.07,.93)
    talentButtonFrame.rank = talentButtonFrame:CreateFontString(nil,'OVERLAY','NumberFontNormalSmall')
    talentButtonFrame.rank:SetPoint('BOTTOMRIGHT',2,-2)
    talentButtonFrame.rank:SetShadowOffset(1,-1)
    talentButtonFrame:RegisterForClicks('LeftButtonUp','RightButtonUp')
    talentButtonFrame:SetScript('OnClick',talentClick)
    talentButtonFrame:SetScript('OnEnter',tooltip)
    talentButtonFrame:SetScript('OnLeave',
        --- Handle pointer exit.
        function() GameTooltip:Hide() end)
    return talentButtonFrame
end

--- Draw a talent tree's nodes, links and rank state using the model and spending totals.
---@param plannerWindow table Talent planner window and state.
---@param pane table Talent tree display pane.
---@param tree table Talent tree model.
---@param used number Total allocated talent points.
---@param spent table Points spent per talent tree.
local function drawPane(plannerWindow,pane,tree,used,spent)
    for unusedIndex, talentButtonFrame in ipairs(pane.buttons) do talentButtonFrame:Hide() end
    for unusedIndex, line in ipairs(pane.lines) do line:Hide() end
    pane.title:SetText(tree and (tree.name .. '   ' .. spent[tree.index]) or '')
    if not tree then return end
    --- Calculate a node's display coordinates from the tree layout.
    ---@param talentNode table Talent node from the model.
    ---@return number horizontalOffset Horizontal offset of the node center within the tree pane.
    ---@return number verticalOffset Vertical offset of the node center within the tree pane.
    local function center(talentNode)
        return 25+talentNode.col*192/(tree.cols-1), -48-talentNode.row*213/(tree.rows-1)
    end
    local lines = 0
    for nodeIndex,talentNode in ipairs(tree.nodes) do
        local horizontalOffset,verticalOffset = center(talentNode)
        local talentButtonFrame = pane.buttons[nodeIndex] or talentButton(pane)
        pane.buttons[nodeIndex] = talentButtonFrame
        talentButtonFrame.node = talentNode
        talentButtonFrame:ClearAllPoints()
        talentButtonFrame:SetPoint('CENTER',pane,'TOPLEFT',horizontalOffset,verticalOffset)
        local unusedValue,icon = entryInfo(talentModel.entry(talentNode,plannerWindow.build))
        talentButtonFrame.icon:SetTexture(icon)
        local rank = plannerWindow.build.ranks[talentNode.id] or 0
        local enabled = rank>0 or talentModel.canAdd(plannerWindow.model,plannerWindow.build,talentNode,used,spent)
        talentButtonFrame.icon:SetDesaturated(not enabled)
        talentButtonFrame.rank:SetText(rank..'/'..talentNode.max)
        talentButtonFrame.rank:SetTextColor(rank>0 and 1 or .85,rank>0 and .82 or .9,rank>0 and .35 or 1)
        widgetFactory.backdrop(talentButtonFrame,1,rank>0)
        talentButtonFrame:Show()
        for unusedIndex, sources in ipairs({talentNode.required,talentNode.any}) do
            for unusedIndex, id in ipairs(sources) do
                local sourceNode = plannerWindow.model.nodes[id]
                if sourceNode.tree == talentNode.tree then
                    lines = lines+1
                    local line = pane.lines[lines] or pane:CreateLine(nil,'BORDER')
                    pane.lines[lines] = line
                    local sourceOffsetX,sourceOffsetY = center(sourceNode)
                    line:SetThickness(2)
                    line:SetColorTexture(.55,.63,.76,1)
                    line:SetStartPoint('TOPLEFT',pane,sourceOffsetX,sourceOffsetY)
                    line:SetEndPoint('TOPLEFT',pane,horizontalOffset,verticalOffset)
                    line:Show()
                end
            end
        end
    end
end

--- Build and refresh the saved-template controls for the planner window.
---@param plannerWindow table Talent planner window and state.
local function templates(plannerWindow)
    if not plannerWindow.library then
        local lib = CN:NotePanel(plannerWindow,20)
        lib:ClearAllPoints()
        lib:SetAllPoints(plannerWindow)
        plannerWindow.library = lib
        local heading = widgetFactory.caption(lib,translations.TEMPLATES,22,-20,16)
        local list = widgetFactory.list(lib,22,-62,329,365)
        widgetFactory.caption(lib,translations.NOTE_TITLE,375,-68)
        local name = widgetFactory.edit(lib,377,28)
        name:SetPoint('TOPLEFT',375,-92)
        local feedback = widgetFactory.caption(lib,'',375,-144)
        feedback:SetWidth(376)
        --- Return the class-specific collection of saved talent templates.
        ---@return table templates Saved templates for the current build's class.
        local function bucket()
            local all = CN.db.talentTemplates
            all[plannerWindow.build.class] = all[plannerWindow.build.class] or {}
            return all[plannerWindow.build.class]
        end
        local selected
        --- Refresh the template list for the current planner build.
        local function refresh()
            local rows = {}
            for title in pairs(bucket()) do rows[#rows+1] = {key=title,label=title} end
            table.sort(rows,
                --- Compare two entries for the requested sort order; return `leftTemplate.key:lower()<rightTemplate.key:lower()`.
                ---@param leftTemplate table Left template to compare.
                ---@param rightTemplate table Right template to compare.
                ---@return string text Returns `leftTemplate.key:lower()<rightTemplate.key:lower()`.
                function(leftTemplate,rightTemplate) return leftTemplate.key:lower()<rightTemplate.key:lower() end)
            list(rows,
                --- Execute the registered callback.
                ---@param key string Identifier used to select the corresponding record or option.
                function(key)
                selected = key
                name:SetText(key)
                feedback:SetText('')
                refresh()
            end,selected)
        end
        widgetFactory.action(lib,translations.SAVE,180,375,-193,
            --- Execute the registered callback.
            function()
            local title = name:GetText():match('^%s*(.-)%s*$')
            if title=='' then feedback:SetText(translations.NEED_TITLE); return end
            if bucket()[title] and selected~=title then feedback:SetText(translations.SELECT_TEMPLATE); return end
            if not talentModel.valid(plannerWindow.model,plannerWindow.build) then feedback:SetText(translations.INVALID_BUILD); return end
            bucket()[title] = talentModel.copy(plannerWindow.build)
            selected = title
            refresh()
            feedback:SetText(translations.NOTE_SAVED)
        end)
        widgetFactory.action(lib,translations.LOAD_BUILD,180,570,-193,
            --- Execute the registered callback.
            function()
            if not selected then feedback:SetText(translations.SELECT_TEMPLATE); return end
            local saved = bucket()[selected]
            if not talentModel.valid(plannerWindow.model,saved) then feedback:SetText(translations.INVALID_BUILD); return end
            lib:Hide()
            accept(plannerWindow,talentModel.copy(saved))
        end)
        widgetFactory.action(lib,translations.DUPLICATE,180,375,-235,
            --- Execute the registered callback.
            function()
            if not selected then feedback:SetText(translations.SELECT_TEMPLATE); return end
            local title, duplicateNumber = selected,2
            while bucket()[title] do title=selected..' ('..duplicateNumber..')'; duplicateNumber=duplicateNumber+1 end
            bucket()[title] = talentModel.copy(bucket()[selected])
            selected = title
            name:SetText(title)
            refresh()
        end)
        widgetFactory.action(lib,translations.REMOVE,180,570,-235,
            --- Execute the registered callback.
            function()
            if not selected then feedback:SetText(translations.SELECT_TEMPLATE); return end
            bucket()[selected] = nil
            selected = nil
            name:SetText('')
            feedback:SetText('')
            refresh()
        end)
        widgetFactory.action(lib,translations.BACK,180,570,-369,
            --- Execute the registered callback.
            function() lib:Hide() end)
        lib:SetScript('OnHide',
            --- Handle the window being hidden.
            function() name:ClearFocus() end)
        lib.open =
            --- Execute the registered callback.
            function()
            selected = nil
            name:SetMaxLetters(100)
            name:SetText('')
            feedback:SetText('')
            heading:SetText(translations.TEMPLATES .. '  ·  ' .. className(plannerWindow.build.class))
            refresh()
            lib:Show()
        end
    end
    plannerWindow.library.open()
end

-- An independent confirmation dialog keeps the actual talent mutation away
-- from editing a saved build or opening its planner.
--- Create or reuse the talent-transfer preview and confirmation window.
---@param plannerWindow table Talent planner window and state.
---@return table dialog Reused or newly created talent-transfer dialog.
local function transferWindow(plannerWindow)
    if plannerWindow.transfer then return plannerWindow.transfer end
    local transferDialog = CreateFrame('Frame','ElvUICharNotesTalentTransfer',UIParent)
    transferDialog:SetSize(610,475)
    transferDialog:SetPoint('CENTER')
    transferDialog:SetFrameStrata('FULLSCREEN_DIALOG')
    transferDialog:SetClampedToScreen(true)
    transferDialog:EnableMouse(true)
    widgetFactory.backdrop(transferDialog)
    transferDialog:Hide()
    transferDialog.title = widgetFactory.caption(transferDialog,translations.TRANSFER_TITLE,20,-18,16)
    local closeButton = widgetFactory.button(transferDialog,'X',26,26,
        --- Execute the registered callback.
        function() transferDialog:Hide() end)
    closeButton:SetPoint('TOPRIGHT',-13,-12)
    local help = widgetFactory.caption(transferDialog,translations.TRANSFER_HINT,20,-52,11)
    help:SetWidth(570)
    help:SetJustifyH('LEFT')

    local box = CreateFrame('ScrollFrame',nil,transferDialog)
    box:SetSize(570,302)
    box:SetPoint('TOPLEFT',20,-104)
    widgetFactory.backdrop(box)
    box:EnableMouseWheel(true)
    local child = CreateFrame('Frame',nil,box)
    child:SetSize(555,302)
    box:SetScrollChild(child)
    local details = widgetFactory.label(child,'',12)
    details:SetPoint('TOPLEFT',10,-10)
    details:SetWidth(530)
    details:SetJustifyH('LEFT')
    details:SetJustifyV('TOP')
    box:SetScript('OnMouseWheel',
        --- Respond to mouse-wheel scrolling by get height, set vertical scroll, get vertical scroll.
        ---@param self table Object whose state this operation uses.
        ---@param delta number Requested rank change or scroll delta.
        function(self,delta)
        local max = math.max(0,(child:GetHeight() or 0)-(self:GetHeight() or 0))
        self:SetVerticalScroll(math.max(0,math.min(max,(self:GetVerticalScroll() or 0)-delta*36)))
    end)
    local message = widgetFactory.caption(transferDialog,'',20,-416,11)
    message:SetWidth(570)
    message:SetJustifyH('LEFT')
    local plan, armed
    local apply
    apply = widgetFactory.action(transferDialog,translations.TRANSFER_APPLY,228,20,-436,
        --- Execute the registered callback.
        function()
        trace('Planner.TransferConfirm','CALL',{class=plannerWindow.build and plannerWindow.build.class,
            steps=plan and #plan.steps or 0,confirm=armed})
        if not plan or #plan.steps==0 then
            trace('Planner.TransferConfirm','FAIL',{reason='nothing'})
            return
        end
        if not armed then
            armed = true
            apply:SetText(translations.TRANSFER_CONFIRM)
            message:SetText(translations.TRANSFER_CONFIRM_HINT)
            trace('Planner.TransferConfirm','RETURN',{result='pending'})
            return
        end
        armed = false
        apply:SetText(translations.TRANSFER_APPLY)
        local operationSucceeded, why, count = talentModel.applyTransfer(plannerWindow.model,plannerWindow.build,plan)
        trace('Planner.TransferConfirm',operationSucceeded and 'RETURN' or 'FAIL',
            {class=plannerWindow.build and plannerWindow.build.class,reason=operationSucceeded and 'staged' or why,points=count})
        plan = nil -- never allow an old preview to be applied twice
        if operationSucceeded then
            message:SetText(translations.TRANSFER_SUBMITTED:format(count))
            apply:Disable()
            if CN.LogEvent then CN:LogEvent('TALENT_APPLY_CLICKED','class=' .. tostring(plannerWindow.build.class)) end
        else
            message:SetText(translations.TRANSFER_FAILED:format(translations['TRANSFER_REASON_' .. string.upper(tostring(why))] or translations.TRANSFER_REASON_API))
            apply:Disable()
        end
    end)
    widgetFactory.action(transferDialog,translations.CLOSE,160,427,-436,
        --- Execute the registered callback.
        function() transferDialog:Hide() end)
    --- Format a planned allocation step for the transfer preview.
    ---@param step table Validated talent transfer step.
    ---@return string description Localized preview text describing the allocation step.
    local function describe(step)
        local node = plannerWindow.model.nodes[step.node]
        local name = '?'
        if node then
            for unusedIndex, entry in ipairs(node.entries) do
                if entry.id == step.entry then name = entryInfo(entry); break end
            end
        end
        local tree = node and plannerWindow.model.trees[node.tree]
        return translations.TRANSFER_LINE:format(tree and tree.name or '?', name,step.previous,step.rank)
    end
    transferDialog.open =
        --- Execute the registered callback.
        function()
        trace('Planner.TransferWindow','CALL',{class=plannerWindow.build and plannerWindow.build.class,modelReady=plannerWindow.model~=nil})
        armed = false
        apply:SetText(translations.TRANSFER_APPLY)
        plan = nil
        if not plannerWindow.model or not talentModel.valid(plannerWindow.model, plannerWindow.build) then
            message:SetText(translations.INVALID_BUILD)
            details:SetText(translations.INVALID_BUILD)
            apply:Disable()
        else
            local proposed, why = talentModel.previewTransfer(plannerWindow.model, plannerWindow.build)
            if not proposed then
                details:SetText(translations['TRANSFER_REASON_' .. string.upper(tostring(why))] or translations.TRANSFER_REASON_API)
                message:SetText(translations.TRANSFER_CANNOT)
                apply:Disable()
            else
                plan = proposed
                local lines = {translations.TRANSFER_SUMMARY:format(#plan.steps,plan.remaining,plan.retained),' '}
                for unusedIndex, step in ipairs(plan.steps) do lines[#lines+1] = describe(step) end
                if #plan.steps == 0 then lines[#lines+1] = translations.TRANSFER_NOTHING end
                if plan.remaining > 0 then lines[#lines+1] = ' '; lines[#lines+1] = translations.TRANSFER_DEFERRED end
                details:SetText(table.concat(lines,'\n'))
                message:SetText(translations.TRANSFER_REVIEW)
                if #plan.steps>0 then apply:Enable() else apply:Disable() end
            end
        end
        trace('Planner.TransferWindow','RETURN',{class=plannerWindow.build and plannerWindow.build.class,
            steps=plan and #plan.steps or 0,remaining=plan and plan.remaining or 0,modelReady=plannerWindow.model~=nil})
        local height = 302
        if details.GetStringHeight then
            local operationSucceeded, value = pcall(details.GetStringHeight,details)
            if operationSucceeded and type(value)=='number' then height = math.max(height,value+35) end
        end
        child:SetHeight(height)
        box:SetVerticalScroll(0)
        transferDialog:Show()
        transferDialog:Raise()
    end
    transferDialog:SetScript('OnHide',
        --- Handle the window being hidden.
        function() armed=false; plan=nil end)
    plannerWindow.transfer = transferDialog
    return transferDialog
end

--- Create the standalone talent planner and its class, tree, template and transfer controls.
---@return table planner Created standalone talent planner frame.
local function makePlanner()
    local plannerWindow = CreateFrame('Frame','ElvUICharNotesPlanner',UIParent)
    plannerWindow:SetSize(800,520)
    plannerWindow:SetPoint('TOPLEFT',CN.window,'TOPRIGHT',12,0)
    plannerWindow:SetFrameStrata('DIALOG')
    plannerWindow:SetClampedToScreen(true)
    plannerWindow:SetMovable(true)
    plannerWindow:EnableMouse(true)
    plannerWindow:RegisterForDrag('LeftButton')
    plannerWindow:SetScript('OnDragStart',plannerWindow.StartMoving)
    plannerWindow:SetScript('OnDragStop',plannerWindow.StopMovingOrSizing)
    widgetFactory.backdrop(plannerWindow)
    plannerWindow:Hide()
    plannerWindow.heading = widgetFactory.caption(plannerWindow,'',19,-14,16)
    local close = widgetFactory.button(plannerWindow,'X',26,26,
        --- Execute the registered callback by hide.
        function() plannerWindow:Hide() end)
    close:SetPoint('TOPRIGHT',-13,-12)
    plannerWindow.close = close
    plannerWindow.budget = widgetFactory.label(plannerWindow,'',14)
    plannerWindow.budget:SetPoint('TOPRIGHT',-53,-16)
    plannerWindow.message = widgetFactory.caption(plannerWindow,'',19,-397)
    plannerWindow.message:SetWidth(753)
    plannerWindow.message:SetJustifyH('LEFT')
    plannerWindow.panes, plannerWindow.classButtons = {},{}
    --- Refresh the planner from its current build and the available talent model.
    function plannerWindow:Refresh()
        local model,build = self.model,self.build
        trace('Planner.Refresh','CALL',{class=build and build.class,modelReady=model~=nil,
            fromNote=self.note~=nil})
        local entry = self.note and self.note.builds[self.note.activeBuild]
        self.heading:SetText(translations.TALENT_PLANNER .. '  ·  ' ..
            (entry and (entry.name .. '  ·  ') or '') .. className(build.class))
        local used,trees = 0,{}
        if model then used,trees = talentModel.totals(model,build) end
        self.budget:SetText(model and translations.POINTS_LEFT:format(model.cap-used,model.cap) or '')
        for treeIndex,pane in ipairs(self.panes) do drawPane(self,pane,model and model.trees[treeIndex],used,trees) end
        for token,classButton in pairs(self.classButtons) do
            widgetFactory.backdrop(classButton,1,token==build.class)
            classButton.icon:SetDesaturated(token~=build.class)
        end
        if not model then status(self,translations.TREE_UNAVAILABLE)
        elseif not talentModel.valid(model,build) then status(self,translations.INVALID_BUILD) end
        trace('Planner.Refresh','RETURN',{class=build and build.class,modelReady=model~=nil,
            points=used})
    end
    for classIndex,token in ipairs(talentModel.classes) do
        local classButton = CreateFrame('Button',nil,plannerWindow)
        classButton:SetSize(35,35)
        classButton:SetPoint('TOPLEFT',20+(classIndex-1)*44,-43)
        widgetFactory.backdrop(classButton)
        local icon = classButton:CreateTexture(nil,'ARTWORK')
        classButton.icon = icon
        icon:SetPoint('TOPLEFT',2,-2)
        icon:SetPoint('BOTTOMRIGHT',-2,2)
        icon:SetTexture('Interface\\Icons\\ClassIcon_'..token)
        classButton:SetScript('OnClick',
            --- Respond to a click by refresh.
            function()
            local model = talentModel.model(token)
            local draft = plannerWindow.drafts[token] or talentModel.blank(token)
            if CN.LogEvent then CN:LogEvent('CLASS_SELECTED', 'class=' .. tostring(token)) end
            plannerWindow.classSelected = true
            plannerWindow.model,plannerWindow.build = model,draft
            if plannerWindow.note and model and talentModel.valid(model,draft) then
                accept(plannerWindow,draft)
            else
                status(plannerWindow)
                plannerWindow:Refresh()
            end
        end)
        plannerWindow.classButtons[token] = classButton
        hint(classButton,className(token))
    end
    for i=1,3 do
        local pane = CreateFrame('Frame',nil,plannerWindow)
        pane:SetSize(245,288)
        pane:SetPoint('TOPLEFT',19+(i-1)*257,-96)
        widgetFactory.backdrop(pane)
        pane.title = widgetFactory.label(pane,'',13)
        pane.title:SetPoint('TOP',0,-8)
        pane.buttons,pane.lines = {},{}
        plannerWindow.panes[i] = pane
    end
    widgetFactory.action(plannerWindow,translations.LIVE_BUILD,178,19,-443,
        --- Execute the registered callback.
        function()
        local build = talentModel.capture(plannerWindow.model)
        if build then accept(plannerWindow,build) else status(plannerWindow,translations.IMPORT_FAILED) end
    end)
    widgetFactory.action(plannerWindow,translations.TEMPLATES,127,209,-443,
        --- Execute the registered callback.
        function()
        if plannerWindow.model then templates(plannerWindow) else status(plannerWindow,translations.TREE_UNAVAILABLE) end
    end)
    widgetFactory.action(plannerWindow,translations.RESET_BUILD,125,349,-443,
        --- Execute the registered callback.
        function()
        if plannerWindow.model then
            if CN.LogEvent then CN:LogEvent('TALENTS_RESET', 'class=' .. tostring(plannerWindow.build.class)) end
            accept(plannerWindow,talentModel.blank(plannerWindow.build.class))
        end
    end)
    widgetFactory.action(plannerWindow,translations.TRANSFER_BUTTON,150,484,-443,
        --- Execute the registered callback.
        function() transferWindow(plannerWindow).open() end)
    local back = widgetFactory.action(plannerWindow,translations.BACK,142,642,-443,
        --- Execute the registered callback by hide.
        function() plannerWindow:Hide() end)
    widgetFactory.caption(plannerWindow,translations.TALENT_CLICKS,20,-488,11)
    widgetFactory.caption(plannerWindow,translations.TALENT_LINK_HINT,20,-506,11)
    plannerWindow.back = back
    plannerWindow:SetScript('OnHide',
        --- Handle the window being hidden.
        function()
        if plannerWindow.library then plannerWindow.library:Hide() end
        if plannerWindow.transfer then plannerWindow.transfer:Hide() end
        plannerWindow.note = nil
    end)
    return plannerWindow
end

--- Open the planner using the note's selected build or a new build for the relevant class.
---@param fromNote any Optional originating note context for the talent planner.
function CN:ShowTalentPlanner(fromNote)
    local noteOpen=fromNote and self.notebook and self.notebook:IsShown() or false
    local viewerOpen=PlayerSpellsFrame and PlayerSpellsFrame.IsShown and PlayerSpellsFrame:IsShown() or false
    trace('CN.ShowTalentPlanner','CALL',{fromNote=not not fromNote,noteOpen=not not noteOpen,
        viewerOpen=not not viewerOpen,source=noteOpen and 'note' or 'direct'})
    if not self.window then
        trace('CN.ShowTalentPlanner','FAIL',{reason='unavailable'})
        return
    end
    if not self.window:IsShown() then self:ShowWindow() end
    local note = fromNote and self.notebook and self.notebook:IsShown() and self.notebook or nil
    self.planner = self.planner or makePlanner()
    local plannerWindow = self.planner
    plannerWindow.note = note
    plannerWindow.classSelected = false
    plannerWindow.build = talentModel.copy(note and note.build) or talentModel.blank()
    plannerWindow.drafts = {[plannerWindow.build.class]=plannerWindow.build}
    plannerWindow.model = talentModel.model(plannerWindow.build.class)
    plannerWindow.back:SetText(note and translations.HIDE_PLANNER or translations.BACK)
    status(plannerWindow)
    plannerWindow:Refresh()
    plannerWindow:Show()
    plannerWindow:Raise()
    trace('CN.ShowTalentPlanner','RETURN',{class=plannerWindow.build.class,modelReady=plannerWindow.model~=nil,
        fromNote=note~=nil,viewerOpen=not not viewerOpen})
end
