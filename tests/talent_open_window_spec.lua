-- Regression: the WoW talent window may already be open when a note build is loaded.
-- Never overwrite Blizzard's VIEW_TRAIT_CONFIG_ID while it is displayed.
local traces = {}
--- Construct the isolated addon instance for the test.
---@return table result Result of the operation.
local function cn()
    return {LogFunction=
        --- Execute the registered callback.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param method string Diagnostic operation name.
        ---@param phase string Diagnostic operation phase.
        ---@param params table|nil Redacted diagnostic parameters.
        function(unusedArgument, method, phase, params)
        traces[#traces+1]={method,phase,params}
    end}
end
local activeConfigAddon = cn()
UnitClass =
    --- Execute the registered callback.
    ---@return string text Returns `'Warrior'`.
    ---@return string reason Returns `'WARRIOR'`.
    function() return 'Warrior', 'WARRIOR' end
GetMaxLevelForPlayerExpansion =
    --- Execute the registered callback; return `70`.
    ---@return number count Returns `70`.
    function() return 70 end
InCombatLockdown =
    --- Execute the registered callback; return `false`.
    ---@return boolean false Returns `false`.
    function() return false end
local viewerOpen=true
PlayerSpellsFrame={IsShown=
    --- Execute the registered callback; return `viewerOpen`.
    ---@return any viewerOpen Returns `viewerOpen`.
    function() return viewerOpen end}
Constants={TraitConsts={VIEW_TRAIT_CONFIG_ID=999}}
local initializeCalls, activeReads, viewReads = 0,0,0
local calls={}
C_ClassTalents={
    InitializeViewLoadout=
        --- Execute the registered callback.
        ---@param spec any Spec supplied to this operation.
        ---@param level any Level supplied to this operation.
        function(spec,level)
        calls[#calls+1]='InitializeViewLoadout'
        initializeCalls=initializeCalls+1
        assert(spec==1491 and level==70)
    end,
    GetTraitTreeForSpec=
        --- Execute the registered callback; return `spec==1491 and 777 or 888`.
        ---@param spec any Spec supplied to this operation.
        ---@return any result Returns `spec==1491 and 777 or 888`.
        function(spec)
        calls[#calls+1]='GetTraitTreeForSpec'
        return spec==1491 and 777 or 888
    end,
}
C_SpecializationInfo={
    GetActiveSpecGroup=
        --- Execute the registered callback; return `1`.
        ---@return number count Returns `1`.
        function() return 1 end,
    GetCombatConfigIDForSpecGroup=
        --- Execute the registered callback; return `42`.
        ---@param group any Group supplied to this operation.
        ---@return number count Returns `42`.
        function(group) assert(group==1);return 42 end,
}
local groups={
    {groupID=101,orderIndex=1,displayName='Arms'},
    {groupID=102,orderIndex=2,displayName='Fury'},
    {groupID=103,orderIndex=3,displayName='Protection'},
}
C_Traits={
    GetConfigInfo=
        --- Execute the registered callback; return `{treeIDs={777}}`.
        ---@param config number Client talent configuration identifier.
        ---@return table result Returns `{treeIDs={777}}`.
        function(config) assert(config==42);return {treeIDs={777}} end,
    GetGroupDisplayInfoByTreeID=
        --- Execute the registered callback; return `groups`.
        ---@param id any Identifier for the selected record, tag, node or build.
        ---@return any groups Returns `groups`.
        function(id) assert(id==777);return groups end,
    GetTreeNodes=
        --- Execute the registered callback; return `{10,20,30}`.
        ---@param id any Identifier for the selected record, tag, node or build.
        ---@return table result Returns `{10,20,30}`.
        function(id) assert(id==777);return {10,20,30} end,
    GetNodeInfo=
        --- Execute the registered callback.
        ---@param config number Client talent configuration identifier.
        ---@param id any Identifier for the selected record, tag, node or build.
        ---@return table result Result of the operation.
        function(config,id)
        if config==42 then activeReads=activeReads+1
        elseif config==999 then viewReads=viewReads+1
        else error('unexpected config') end
        local groupID=({[10]=101,[20]=102,[30]=103})[id]
        return {isVisible=true,maxRanks=2,groupIDs={groupID},entryIDs={id*10},
            posX=600,posY=600,conditionIDs={},visibleEdges={},ranksPurchased=1}
    end,
    GetEntryInfo=
        --- Execute the registered callback; return `{definitionID=id,conditionIDs={}}`.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param id any Identifier for the selected record, tag, node or build.
        ---@return table result Returns `{definitionID=id,conditionIDs={}}`.
        function(unusedArgument,id) return {definitionID=id,conditionIDs={}} end,
    GetDefinitionInfo=
        --- Execute the registered callback; return `{spellID=id*100}`.
        ---@param id any Identifier for the selected record, tag, node or build.
        ---@return table result Returns `{spellID=id*100}`.
        function(id) return {spellID=id*100} end,
    GetTreeCurrencyInfo=
        --- Execute the registered callback; return `{{quantity=3,spent=3}}`.
        ---@param config number Client talent configuration identifier.
        ---@param id any Identifier for the selected record, tag, node or build.
        ---@return table result Returns `{{quantity=3,spent=3}}`.
        function(config,id) return {{quantity=3,spent=3}} end,
}
Enum={TraitEdgeType={RequiredForAvailability=1,SufficientForAvailability=2}}
assert(loadfile('CharNotes/TalentModel.lua'))('ElvUI_CharNotes',activeConfigAddon)
local model=assert(activeConfigAddon.talents.model('WARRIOR'), 'player model must load from live config')
assert(model.id==777 and model.nodes[10] and model.cap==61,
    'live config currency must not lower the full planner maximum for saved future builds')
assert(initializeCalls==0 and activeReads==3 and viewReads==0,
    'must read active config and not initialize shared view while Blizzard talents are open')
local sawLive=false
for unusedIndex, row in ipairs(traces) do
    if row[1]=='P.model' and row[2]=='RETURN' and row[3].source=='live' then sawLive=true end
end
assert(sawLive,'source of model must be logged')
assert(activeConfigAddon.talents.model('DRUID')==nil and initializeCalls==0,
    'cannot load an uncached other-class preview while Blizzard UI owns shared view config')
viewerOpen=false
local current=activeConfigAddon.talents.model('WARRIOR')
assert(current==model,'cached current-class model remains available after closing the talent window')
local viewerFallbackAddon=cn()
assert(loadfile('CharNotes/TalentModel.lua'))('ElvUI_CharNotes',viewerFallbackAddon)
C_ClassTalents.GetTraitTreeForSpec=
    --- Execute the registered callback; return `777`.
    ---@param spec any Spec supplied to this operation.
    ---@return number count Returns `777`.
    function(spec)
    calls[#calls+1]='GetTraitTreeForSpec'
    return 777
end
assert(viewerFallbackAddon.talents.model('WARRIOR'))
assert(initializeCalls==1 and viewReads==3,
    'closed talent window should still use the original preview mode')
assert(calls[#calls-1]=='InitializeViewLoadout' and calls[#calls]=='GetTraitTreeForSpec',
    'initialize preview before asking client for its tree')
print('talent_open_window_spec.lua: ok')
