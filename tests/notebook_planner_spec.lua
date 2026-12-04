-- Focused mocks for the planner, note persistence, and visible edit cursor.
--- Provide a no-op test double for an optional client operation.
local function noop() end
local nativeTemplateAvailable=true
--- Create a mock client frame with the methods required by this test.
---@param kind string Operation or record type identifier.
---@param name string Character or object name used by this operation.
---@param parent table Parent UI object for the created region.
---@param template any Template supplied to this operation.
---@return any mockFrame Returns `mockFrame`.
local function frame(kind, name, parent, template)
    if type(name)=='table' and parent==nil then parent=name end
    local mockFrame = {kind=kind, parent=parent, children={}, textures={}, scripts={}, shown=true, text='', focus=false}
    --- Emulate set script on the test UI object and retain the state needed by the test.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function mockFrame:SetScript(event, callback) self.scripts[event]=callback end
    --- Return the mock script state for the test client.
    ---@param event string Event identifier.
    ---@return any result Returns `self.scripts[event]`.
    function mockFrame:GetScript(event) return self.scripts[event] end
    --- Emulate hook script on the test UI object and retain the state needed by the test.
    ---@param event string Event identifier.
    ---@param callback function Action invoked by the surrounding operation.
    function mockFrame:HookScript(event, callback)
        local old=self.scripts[event]
        self.scripts[event]=
            --- Execute the registered callback.
            ---@param ... any Remaining arguments supplied by the caller or client callback.
            function(...) if old then old(...) end; callback(...) end
    end
    --- Execute the registered callback; return `texture`.
    ---@return any texture Returns `texture`.
    function mockFrame:CreateTexture()
        local texture=frame('Texture',self)
        self.textures[#self.textures+1]=texture
        return texture
    end
    --- Execute the registered callback; return `frame('FontString',self)`.
    ---@return any result Returns `frame('FontString',self)`.
    function mockFrame:CreateFontString() return frame('FontString',self) end
    --- Execute the registered callback; return `frame('Line',self)`.
    ---@return any result Returns `frame('Line',self)`.
    function mockFrame:CreateLine() return frame('Line',self) end
    --- Emulate show on the test UI object and retain the state needed by the test.
    function mockFrame:Show() self.shown=true end
    --- Emulate hide on the test UI object and retain the state needed by the test.
    function mockFrame:Hide() self.shown=false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
    --- Return the mock shown state for the test client.
    ---@return any result Returns `self.shown`.
    function mockFrame:IsShown() return self.shown end
    --- Return the mock focus state for the test client.
    ---@return any result Returns `self.focus`.
    function mockFrame:HasFocus() return self.focus end
    --- Emulate clear focus on the test UI object and retain the state needed by the test.
    function mockFrame:ClearFocus() self.focus=false end
    --- Emulate set focus on the test UI object and retain the state needed by the test.
    function mockFrame:SetFocus()
        self.focus=true
        if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
    end
    --- Emulate insert on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:Insert(value)
        local position=self:GetCursorPosition()
        self.text=self.text:sub(1,position)..value..self.text:sub(position+1)
        self:SetCursorPosition(position+#value)
        if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
    end
    --- Emulate set hyperlinks enabled on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetHyperlinksEnabled(value) self.hyperlinks=value end
    --- Emulate set alt arrow key mode on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetAltArrowKeyMode(value) self.altArrowMode=value end
    --- Emulate set history lines on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetHistoryLines(value) self.historyLines=value end
    --- Emulate enable mouse on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:EnableMouse(value) self.mouseEnabled=value end
    --- Emulate enable mouse wheel on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:EnableMouseWheel(value) self.mouseWheelEnabled=value end
    --- Return the mock cursor position state for the test client.
    ---@return any result Returns `rawget(self,'position') or 0`.
    function mockFrame:GetCursorPosition() return rawget(self,'position') or 0 end
    --- Emulate set cursor position on the test UI object and retain the state needed by the test.
    ---@param cursorPosition any Cursor position supplied to this operation.
    function mockFrame:SetCursorPosition(cursorPosition)
        self.cursorSetCalls=(self.cursorSetCalls or 0)+1
        self.position=cursorPosition
        if self.scripts.OnCursorChanged then self.scripts.OnCursorChanged(self,cursorPosition*7,-10,1,16) end
    end
    --- Emulate set text on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetText(value) self.text=value end
    --- Return the mock text state for the test client.
    ---@return any result Returns `self.text`.
    function mockFrame:GetText() return self.text end
    --- Emulate set height on the test UI object and retain the state needed by the test.
    ---@param frameHeight number Requested frame height in UI units.
    function mockFrame:SetHeight(frameHeight) self.height=frameHeight end
    --- Return the mock height state for the test client.
    ---@return any result Returns `rawget(self,'height') or 300`.
    function mockFrame:GetHeight() return rawget(self,'height') or 300 end
    --- Emulate set width on the test UI object and retain the state needed by the test.
    ---@param frameWidth number Requested frame width in UI units.
    function mockFrame:SetWidth(frameWidth) self.width=frameWidth end
    --- Return the mock width state for the test client.
    ---@return any result Returns `rawget(self,'width') or 480`.
    function mockFrame:GetWidth() return rawget(self,'width') or 480 end
    --- Return the mock frame level state for the test client.
    ---@return number count Returns `1`.
    function mockFrame:GetFrameLevel() return 1 end
    --- Return the mock object type state for the test client.
    ---@return any result Returns `self.kind`.
    function mockFrame:GetObjectType() return self.kind end
    --- Emulate set point on the test UI object and retain the state needed by the test.
    ---@param ... any Remaining arguments supplied by the caller or client callback.
    function mockFrame:SetPoint(...) self.point={...} end
    --- Emulate set font string on the test UI object and retain the state needed by the test.
    ---@param textRegion any Text region supplied to this operation.
    function mockFrame:SetFontString(textRegion) self.fontString=textRegion end
    --- Return the mock font string state for the test client.
    ---@return any result Returns `self.fontString`.
    function mockFrame:GetFontString() return self.fontString end
    --- Return the mock vertical scroll state for the test client.
    ---@return any result Returns `rawget(self,'verticalScroll') or 0`.
    function mockFrame:GetVerticalScroll() return rawget(self,'verticalScroll') or 0 end
    --- Emulate set vertical scroll on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetVerticalScroll(value) self.verticalScroll=value end
    --- Return the mock vertical scroll range state for the test client.
    ---@return number count Result of the operation.
    function mockFrame:GetVerticalScrollRange()
        return math.max(0,(self.EditBox and self.EditBox:GetHeight() or 0)-self:GetHeight())
    end
    --- Emulate set min max values on the test UI object and retain the state needed by the test.
    ---@param low any Low supplied to this operation.
    ---@param high any High supplied to this operation.
    function mockFrame:SetMinMaxValues(low,high) self.min,self.max=low,high end
    --- Return the mock min max values state for the test client.
    ---@return any result Returns `rawget(self,'min') or 0`.
    ---@return any result2 Returns `rawget(self,'max') or 0`.
    function mockFrame:GetMinMaxValues() return rawget(self,'min') or 0,rawget(self,'max') or 0 end
    --- Return the mock value state for the test client.
    ---@return any result Returns `rawget(self,'value') or 0`.
    function mockFrame:GetValue() return rawget(self,'value') or 0 end
    --- Emulate set value on the test UI object and retain the state needed by the test.
    ---@param value any Value supplied by the caller.
    function mockFrame:SetValue(value) self.value=value end
    --- Return the mock thumb texture state for the test client.
    ---@return any result Returns `frame('Texture',self)`.
    function mockFrame:GetThumbTexture() return frame('Texture',self) end
    setmetatable(mockFrame,{__index=
        --- Execute the registered callback; return `noop`.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param key string Identifier used to select the corresponding record or option.
        ---@return any noop Returns `noop`.
        function(unusedArgument,key)
        if type(key)=='string' and key:match('^[A-Z]') then return noop end
    end})
    if parent then parent.children[#parent.children+1]=mockFrame end
    if kind=='ScrollFrame' and template=='InputScrollFrameTemplate' and nativeTemplateAvailable then
        mockFrame.EditBox=frame('EditBox',nil,mockFrame)
        mockFrame.CharCount=frame('FontString',nil,mockFrame)
        mockFrame.EditBox:SetScript('OnTextChanged',
            --- React to an edit-box text change.
            ---@param self table Object whose state this operation uses.
            function(self)
            self.nativeTextChanges=(self.nativeTextChanges or 0)+1
        end)
        mockFrame.EditBox:SetScript('OnCursorChanged',
            --- React to cursor movement.
            ---@param self table Object whose state this operation uses.
            function(self)
            self.nativeCursorChanges=(self.nativeCursorChanges or 0)+1
        end)
        mockFrame:SetScript('OnMouseWheel',
            --- Respond to mouse-wheel scrolling by get vertical scroll, set vertical scroll, get vertical scroll range.
            ---@param self table Object whose state this operation uses.
            ---@param delta number Requested rank change or scroll delta.
            function(self,delta)
            local nextValue=self:GetVerticalScroll()-delta*35
            self:SetVerticalScroll(math.max(0,math.min(self:GetVerticalScrollRange(),nextValue)))
        end)
    end
    return mockFrame
end
CreateFrame=frame
UIParent=frame('Frame')
STANDARD_TEXT_FONT='Fonts\\FRIZQT__.TTF'
ChatFontNormal={}
GetLocale=
    --- Execute the registered callback; return `'enUS'`.
    ---@return string text Returns `'enUS'`.
    function() return 'enUS' end
GetNormalizedRealmName=
    --- Execute the registered callback; return `'MoonGuard'`.
    ---@return string text Returns `'MoonGuard'`.
    function() return 'MoonGuard' end
UnitClass=
    --- Execute the registered callback.
    ---@return string text Returns `'Warrior'`.
    ---@return string reason Returns `'WARRIOR'`.
    function() return 'Warrior','WARRIOR' end
time=
    --- Execute the registered callback; return `1000`.
    ---@return number count Returns `1000`.
    function() return 1000 end
date=
    --- Execute the registered callback; return `'today'`.
    ---@return string text Returns `'today'`.
    function() return 'today' end
local shiftDown=false
IsShiftKeyDown=
    --- Execute the registered callback; return `shiftDown`.
    ---@return any shiftDown Returns `shiftDown`.
    function() return shiftDown end
local controlDown=false
IsControlKeyDown=
    --- Execute the registered callback; return `controlDown`.
    ---@return any controlDown Returns `controlDown`.
    function() return controlDown end
local posted,opened
ChatFrameUtil={
    InsertLink=
        --- Execute the registered callback; return `false`.
        ---@return boolean false Returns `false`.
        function() return false end,
    GetActiveWindow=
        --- Execute the registered callback; return `nil`.
        ---@return nil result Result of the operation or nil when unavailable.
        function() return nil end,
    OpenChat=
        --- Execute the registered callback.
        ---@param value any Value supplied by the caller.
        function(value) posted=value end,
}
SetItemRef=
    --- Execute the registered callback.
    ---@param link any Link supplied to this operation.
    ---@param text any Text supplied to this operation.
    function(link,text) opened={link,text} end
hooksecurefunc=
    --- Handle the post-hook without replacing the original client function.
    ---@param collection any Collection supplied to this operation.
    ---@param name string Character or object name used by this operation.
    ---@param handler function Handler invoked when the action is triggered.
    function(collection,name,handler)
    local old=collection[name]
    collection[name]=
        --- Execute the registered callback; return `result`.
        ---@param ... any Remaining arguments supplied by the caller or client callback.
        ---@return any result Returns `result`.
        function(...)
        local result=old(...)
        handler(...)
        return result
    end
end
SlashCmdList={}
DEFAULT_CHAT_FRAME={AddMessage=noop}
C_Spell={GetSpellInfo=
    --- Execute the registered callback; return `{name='Talent '..id,iconID=134400}`.
    ---@param id any Identifier for the selected record, tag, node or build.
    ---@return table result Returns `{name='Talent '..id,iconID=134400}`.
    function(id) return {name='Talent '..id,iconID=134400} end,
    GetSpellLink=
        --- Execute the registered callback; return `'|cff71d5ff|Hspell:'..id..'|h[Talent '..id..']|h|r'`.
        ---@param id any Identifier for the selected record, tag, node or build.
        ---@return string text Returns `'|cff71d5ff|Hspell:'..id..'|h[Talent '..id..']|h|r'`.
        function(id) return '|cff71d5ff|Hspell:'..id..'|h[Talent '..id..']|h|r' end}
LOCALIZED_CLASS_NAMES_MALE={WARRIOR='Warrior'}
GameTooltip=frame('Tooltip')
--- Emulate set trait entry on the test UI object and retain the state needed by the test.
---@param unusedArgument any Callback argument intentionally not used.
---@param rank number Talent rank to validate.
function GameTooltip:SetTraitEntry(unusedArgument,rank) self.rank=rank end
--- Provide an intentionally empty callback for the mocked client.
function GameTooltip:AddLine() end
--- Emulate set owner on the test UI object and retain the state needed by the test.
function GameTooltip:SetOwner() end

local cn={}
--- Load the requested source file using the mocked addon namespace.
---@param name string Character or object name used by this operation.
local function load(name)
    assert(loadfile('CharNotes/'..name..'.lua'))('ElvUI_CharNotes',cn)
end
load('Strings'); load('Core'); load('Tags'); load('TalentModel'); load('TalentApply'); load('UI'); load('Notebook'); load('GeneralShare'); load('NoteBuilds'); load('Planner'); load('Sync')
ElvUICharNotesDB={}
cn.db=cn:EnsureDB()

local edit=cn.widgets.edit(frame('Frame'),480,244,true)
local caret=edit.textures[1]
assert(caret and not caret:IsShown(), 'caret starts hidden')
assert(edit.mouseEnabled==true,'clicks must reach the editable text, not only its scroll frame')
assert(edit.altArrowMode==false and edit.historyLines==0,
    'multi-line notes use plain arrow keys, without history navigation')
edit.position=15
edit.focus=true
edit.scripts.OnEditFocusGained(edit)
assert(caret:IsShown(), 'caret is visible when writing')
assert(edit.position==15 and not edit.cursorSetCalls,
    'focus does not reset the position selected by a mouse click')
edit.scripts.OnCursorChanged(edit,20,-30,1,16)
assert(caret.point and caret.point[4]==24 and caret.point[5]==-36,
    'caret tracks actual insertion position')
edit.focus=false
edit.scripts.OnEditFocusLost(edit)
assert(not caret:IsShown(), 'caret hides when leaving the edit box')

local node={id=101,tree=1,max=3,cost=0,required={},any={},col=0,row=0,
    entries={{id=111,spell=222,cost=0}}}
local model={class='WARRIOR',cap=4,nodes={[101]=node},trees={
    {index=1,name='Arms',cols=4,rows=7,nodes={node}},
    {index=2,name='Fury',cols=4,rows=7,nodes={}},
    {index=3,name='Protection',cols=4,rows=7,nodes={}},
}}
cn.talents.model=
    --- Execute the registered callback; return `model`.
    ---@return any model Returns `model`.
    function() return model end
cn.window=frame('Frame',UIParent)
local note={shown=true,build=nil,builds={},dirty=false}
--- Return the mock shown state for the test client.
---@return any result Returns `self.shown`.
function note:IsShown() return self.shown end
--- Execute the registered callback.
function note.markDirty() note.dirty=true end
--- Execute the registered callback by refresh build label.
---@param build table Talent build with ranks and choices.
function note:setBuild(build)
    self.build=cn.talents.copy(build)
    self.builds[1]={name='Build 1',build=cn.talents.copy(build)}
    self.activeBuild=1
    self.markDirty()
    self:refreshBuildLabel()
end
--- Execute the registered callback.
function note:refreshBuildLabel()
    assert(self==note, 'build label must receive its notebook instance')
    self.labelRefreshes=(self.labelRefreshes or 0)+1
end
cn.notebook=note
--- Emulate show window on the test UI object and retain the state needed by the test.
function cn:ShowWindow() error('opening the planner hid the note') end
cn:ShowTalentPlanner(true)
assert(cn.planner.parent==UIParent and cn.planner.note==note and note:IsShown(),
    'note and planner must be separate visible windows')
local button=assert(cn.planner.panes[1].buttons[1])
button.scripts.OnClick(button,'LeftButton')
assert(note.dirty and note.build.ranks[101]==1 and GameTooltip.rank==1,
    'first rank attaches to note and shows first-rank text')
button.scripts.OnClick(button,'LeftButton')
assert(note.build.ranks[101]==2 and GameTooltip.rank==2,
    'second rank attaches to note and shows second-rank text')
button.scripts.OnClick(button,'RightButton')
assert(note.build.ranks[101]==1 and GameTooltip.rank==1 and note.labelRefreshes==3,
    'right-click refunds a rank and updates the linked note label')
local id=assert(cn:SaveGeneralNote(nil,'My build','Remarks',note.build))
note.build=cn.db.generalNotes[id].build
assert(cn.planner.close and cn.planner.close.text=='X','planner close button missing')
cn.planner.close.scripts.OnClick()
assert(not cn.planner:IsShown() and note:IsShown(),
    'close button must hide the planner and keep the note visible')
cn:ShowTalentPlanner(true)
assert(cn.planner.build.ranks[101]==1,'saved build reopens from note')
-- Opening a blank general note and selecting an existing one must not ask to
-- discard unchanged content; actual edits still require confirmation.
cn.notebook=nil
--- Emulate show window on the test UI object and retain the state needed by the test.
function cn:ShowWindow() self.window:Show() end
cn:ShowNotebook()
local notebook=cn.notebook
assert(notebook and not notebook.isDirty(),'new empty note starts clean')
assert(notebook.nativeNoteEditor and notebook.body.parent.EditBox==notebook.body,
    'general notes use the client scrollable EditBox when available')
assert(not notebook.body.scripts.OnMouseDown and not notebook.body.scripts.OnMouseUp
    and not notebook.body.scripts.OnArrowPressed,
    'selection and arrow movement remain under native EditBox control')
notebook.title.scripts.OnTextChanged(notebook.title)
assert(not notebook.isDirty(),'spurious text-change events must not mark it dirty')
--- Find a button in the mock UI by its requested label.
---@param root table Root menu or UI container.
---@param key string Identifier used to select the corresponding record or option.
---@return any result Result of the operation.
local function findButton(root,key)
    if root.kind=='Button' and root.key==key then return root end
    for unusedIndex,child in ipairs(root.children) do
        local result=findButton(child,key)
        if result then return result end
    end
end
local savedButton=assert(findButton(notebook,id),'saved note is listed')
savedButton.scripts.OnClick(savedButton)
assert(notebook.id==id and not notebook.isDirty(),'selecting existing note from blank opens directly')
notebook.loadNote(nil)
notebook.title:SetText('Draft')
savedButton.scripts.OnClick(savedButton)
assert(notebook.id==nil and notebook.isDirty(),'changed draft requires a discard decision')
cn:ShowGeneralShareDialog(id)
local share=cn.generalShareWindow
--- Find a text-labeled button in the mock UI.
---@param root table Root menu or UI container.
---@param value any Value supplied by the caller.
---@return any result Result of the operation.
local function findTextButton(root,value)
    if root.kind=='Button' and root.text==value then return root end
    for unusedIndex,child in ipairs(root.children) do
        local result=findTextButton(child,value)
        if result then return result end
    end
end
local shareButton=assert(findTextButton(share,cn.L.SHARE))
shareButton.scripts.OnClick()
assert(share.status.text==cn.L.SAVE_BEFORE_SHARE,'unsaved edits cannot be shared')
notebook.loadNote(id)
share.chooseChannel('GUILD')
local sent
--- Execute the registered callback.
---@param noteID any Note id supplied to this operation.
---@param channel string Addon-message or chat channel identifier.
---@return boolean true Returns `true`.
---@return number value2 Returns `2`.
function cn:ShareGeneralNote(noteID,channel) sent={noteID,channel}; return true,2 end
shareButton.scripts.OnClick()
assert(sent[1]==id and sent[2]=='GUILD' and share.status.text==cn.L.GENERAL_QUEUED:format(2),
    'share dialog must send selected saved note')
cn.db.generalInbox[1]={sender='Alice-MoonGuard',channel='GUILD',
    note={title='A received note',body='Full text\nwith details',build=nil}}
cn:ShowGeneralInbox()
local inbox=cn.generalInboxWindow
local proposal=assert(findButton(inbox,1))
proposal.scripts.OnClick(proposal)
assert(inbox.preview.text:find('Full text\nwith details',1,true),'inbox must preview full body')
local accept=assert(findTextButton(inbox,cn.L.ACCEPT_NOTE))
accept.scripts.OnClick()
assert(#cn.db.generalInbox==0 and cn.db.generalNotes[id].title=='My build',
    'accepting inbox note must preserve the existing saved note')
-- Legacy single builds load as the first named build. Manage several builds,
-- edit only the selected one, and persist the selection with the note.
notebook.loadNote(id)
assert(#notebook.builds==1 and notebook.builds[1].build.ranks[101]==1)
cn:ShowNoteBuilds()
local manager=cn.noteBuildsWindow
assert(manager:IsShown(),'build manager opens alongside the note')
local create=assert(findTextButton(manager,cn.L.NEW_BUILD))
create.scripts.OnClick()
assert(#notebook.builds==2 and notebook.activeBuild==2 and notebook.isDirty(),
    'adding a second build modifies the note')
local editBuild=assert(findTextButton(manager,cn.L.EDIT_BUILD))
editBuild.scripts.OnClick()
assert(cn.planner.note==notebook and cn.planner:IsShown(),
    'selected build opens in the separate planner')
local secondButton=assert(cn.planner.panes[1].buttons[1])
secondButton.scripts.OnClick(secondButton,'LeftButton')
secondButton.scripts.OnClick(secondButton,'LeftButton')
assert(notebook.builds[1].build.ranks[101]==1 and notebook.builds[2].build.ranks[101]==2,
    'planner changes affect only the selected build')
controlDown=true
secondButton.scripts.OnClick(secondButton,'LeftButton')
controlDown=false
assert(notebook.builds[2].build.ranks[101]==2 and
    notebook.body.text:find('|Hspell:222|h',1,true),
    'control-click inserts a talent link without assigning a point')
cn.planner:Hide()
cn:ShowNoteBuilds()
--- Locate the requested mock edit box.
---@param root table Root menu or UI container.
---@return any result Result of the operation.
local function findEdit(root)
    if root.kind=='EditBox' then return root end
    for unusedIndex,child in ipairs(root.children) do
        local result=findEdit(child)
        if result then return result end
    end
end
local name=assert(findEdit(manager))
name:SetText('Tank build')
assert(findTextButton(manager,cn.L.RENAME_BUILD)).scripts.OnClick()
assert(notebook.builds[2].name=='Tank build','build name changes persist in draft')
assert(findTextButton(manager,cn.L.DUPLICATE)).scripts.OnClick()
assert(#notebook.builds==3 and notebook.activeBuild==3)
local remove=assert(findTextButton(manager,cn.L.REMOVE))
remove.scripts.OnClick(); assert(#notebook.builds==3,'first remove click only asks for confirmation')
remove.scripts.OnClick(); assert(#notebook.builds==2,'second remove click removes one build')
local save=assert(findTextButton(notebook,cn.L.SAVE))
save.scripts.OnClick()
assert(#cn.db.generalNotes[id].builds==2 and cn.db.generalNotes[id].builds[2].name=='Tank build'
    and cn.db.generalNotes[id].builds[2].build.ranks[101]==2,
    'save retains multiple named builds and their separate talent allocations')
notebook.loadNote(id)
assert(#notebook.builds==2 and notebook.activeBuild==2 and not notebook.isDirty())
notebook:selectBuild(1)
assert(notebook.isDirty() and notebook.build.ranks[101]==1)
notebook.loadNote(id)
assert(notebook.activeBuild==2 and notebook.build.ranks[101]==2,
    'reloading restores the saved active build')
local itemLink='|cff0070dd|Hitem:12345|h[Blue Sword]|h|r'
notebook.body.focus=true
ChatFrameUtil.InsertLink(itemLink)
assert(notebook.body.mouseEnabled and notebook.body.hyperlinks==false
    and notebook.body.text:find(itemLink,1,true) and notebook.isDirty(),
    'a shift-clicked item link is inserted at the note cursor')
assert(notebook.body.nativeTextChanges and notebook.body.nativeTextChanges>0,
    'native text change handler remains installed when the note becomes dirty')
notebook.body.focus=false
assert(not cn:InsertNoteLink(itemLink),'unfocused notes must not capture links')
local linkStart=assert(notebook.body.text:find('|Hitem:12345',1,true))
notebook.body:SetCursorPosition(linkStart+4)
assert(notebook.body.nativeCursorChanges and notebook.body.nativeCursorChanges>0,
    'native cursor handler remains installed')
assert(findTextButton(notebook,cn.L.POST_LINK)).scripts.OnClick()
assert(posted==itemLink,'link button opens chat with the link at the caret')
notebook.body:SetCursorPosition(#notebook.body.text)
assert(not cn:PostNoteLinkAtCursor(),'button requires caret within a link')
local spellLink='|cff71d5ff|Hspell:67890|h[Spell]|h|r'
notebook.body.focus=true
ChatFrameUtil.InsertLink(spellLink)
assert(notebook.body.text:find(spellLink,1,true),'spell links are also accepted')
local scroll=notebook.body.parent
scroll.height=200
notebook.body:SetHeight(900)
assert(notebook.body.mouseWheelEnabled and notebook.body.scripts.OnMouseWheel,
    'wheel over the EditBox must reach the ScrollFrame')
scroll:SetVerticalScroll(200)
notebook.body.scripts.OnMouseWheel(notebook.body,1)
assert(scroll:GetVerticalScroll()==165,'wheel scrolls over the editable text')
notebook.body.scripts.OnCursorChanged(notebook.body,20,-400,1,16)
assert(scroll:GetVerticalScroll()==165,
    'native cursor callback does not jump after scrolling')
nativeTemplateAvailable=false
cn.notebook=nil
cn:ShowNotebook()
local fallback=cn.notebook
assert(not fallback.nativeNoteEditor and not fallback.body.scripts.OnMouseUp
    and not fallback.body.scripts.OnArrowPressed,
    'missing template uses a plain editor without synthetic cursor moves')
fallback.body.focus=false
fallback.body.parent.scripts.OnMouseDown(fallback.body.parent,'LeftButton')
assert(fallback.body:HasFocus(),'clicking empty scroll space focuses the fallback editor')
-- The transfer button opens a separate preview. Applying always requires
-- two explicit clicks, and never modifies a saved build in the planner.
local launcher=assert(findTextButton(cn.planner,cn.L.TRANSFER_BUTTON))
cn.planner.model=model
cn.planner.build={class='WARRIOR',ranks={[101]=2},choices={}}
local originalPreview=cn.talents.previewTransfer
local originalApply=cn.talents.applyTransfer
cn.talents.previewTransfer=
    --- Execute the registered callback; return `{steps={{node=101,entry=111,rank=2,previous=1}},remaining=0,retained=0}`.
    ---@return table result Returns `{steps={{node=101,entry=111,rank=2,previous=1}},remaining=0,retained=0}`.
    function()
    return {steps={{node=101,entry=111,rank=2,previous=1}},remaining=0,retained=0}
end
local applied=0
cn.talents.applyTransfer=
    --- Execute the registered callback.
    ---@return boolean true Returns `true`.
    ---@return string reason Returns `'staged'`.
    ---@return number value3 Returns `1`.
    function()
    applied=applied+1
    return true,'staged',1
end
launcher.scripts.OnClick()
local transfer=assert(cn.planner.transfer)
assert(transfer:IsShown(),'transfer preview must open as a separate dialog')
local applyButton=assert(findTextButton(transfer,cn.L.TRANSFER_APPLY))
applyButton.scripts.OnClick()
assert(applied==0 and applyButton.text==cn.L.TRANSFER_CONFIRM,
    'first click must only request a second confirmation')
applyButton.scripts.OnClick()
assert(applied==1,'second confirmed click applies once')
assert(cn.planner.build.ranks[101]==2,'transfer must not rewrite the saved plan')
transfer:Hide()
cn.talents.previewTransfer=originalPreview
cn.talents.applyTransfer=originalApply
local manifest=assert(io.open('CharNotes/ElvUI_CharNotes.toc','r')):read('*a')
assert(cn.VERSION==manifest:match('## Version: ([^\r\n]+)'),
    'runtime and release version must agree')
print('notebook_planner_spec.lua: ok')
