-- Regression: the WoW talent window may already be open when a note build is loaded.
-- Never overwrite Blizzard's VIEW_TRAIT_CONFIG_ID while it is displayed.
local traces = {}
local function cn()
    return {LogFunction=function(_, method, phase, params)
        traces[#traces+1]={method,phase,params}
    end}
end
local C = cn()
UnitClass = function() return 'Warrior', 'WARRIOR' end
GetMaxLevelForPlayerExpansion = function() return 70 end
InCombatLockdown = function() return false end
local viewerOpen=true
PlayerSpellsFrame={IsShown=function() return viewerOpen end}
Constants={TraitConsts={VIEW_TRAIT_CONFIG_ID=999}}
local initializeCalls, activeReads, viewReads = 0,0,0
local calls={}
C_ClassTalents={
    InitializeViewLoadout=function(spec,level)
        calls[#calls+1]='InitializeViewLoadout'
        initializeCalls=initializeCalls+1
        assert(spec==1491 and level==70)
    end,
    GetTraitTreeForSpec=function(spec)
        calls[#calls+1]='GetTraitTreeForSpec'
        return spec==1491 and 777 or 888
    end,
}
C_SpecializationInfo={
    GetActiveSpecGroup=function() return 1 end,
    GetCombatConfigIDForSpecGroup=function(group) assert(group==1);return 42 end,
}
local groups={
    {groupID=101,orderIndex=1,displayName='Arms'},
    {groupID=102,orderIndex=2,displayName='Fury'},
    {groupID=103,orderIndex=3,displayName='Protection'},
}
C_Traits={
    GetConfigInfo=function(config) assert(config==42);return {treeIDs={777}} end,
    GetGroupDisplayInfoByTreeID=function(id) assert(id==777);return groups end,
    GetTreeNodes=function(id) assert(id==777);return {10,20,30} end,
    GetNodeInfo=function(config,id)
        if config==42 then activeReads=activeReads+1
        elseif config==999 then viewReads=viewReads+1
        else error('unexpected config') end
        local groupID=({[10]=101,[20]=102,[30]=103})[id]
        return {isVisible=true,maxRanks=2,groupIDs={groupID},entryIDs={id*10},
            posX=600,posY=600,conditionIDs={},visibleEdges={},ranksPurchased=1}
    end,
    GetEntryInfo=function(_,id) return {definitionID=id,conditionIDs={}} end,
    GetDefinitionInfo=function(id) return {spellID=id*100} end,
    GetTreeCurrencyInfo=function(config,id) return {{quantity=3,spent=3}} end,
}
Enum={TraitEdgeType={RequiredForAvailability=1,SufficientForAvailability=2}}
assert(loadfile('CharNotes/TalentModel.lua'))('ElvUI_CharNotes',C)
local model=assert(C.talents.model('WARRIOR'), 'player model must load from live config')
assert(model.id==777 and model.nodes[10] and model.cap==61,
    'live config currency must not lower the full planner maximum for saved future builds')
assert(initializeCalls==0 and activeReads==3 and viewReads==0,
    'must read active config and not initialize shared view while Blizzard talents are open')
local sawLive=false
for _, row in ipairs(traces) do
    if row[1]=='P.model' and row[2]=='RETURN' and row[3].source=='live' then sawLive=true end
end
assert(sawLive,'source of model must be logged')
assert(C.talents.model('DRUID')==nil and initializeCalls==0,
    'cannot load an uncached other-class preview while Blizzard UI owns shared view config')
viewerOpen=false
local current=C.talents.model('WARRIOR')
assert(current==model,'cached current-class model remains available after closing the talent window')
local D=cn()
assert(loadfile('CharNotes/TalentModel.lua'))('ElvUI_CharNotes',D)
C_ClassTalents.GetTraitTreeForSpec=function(spec)
    calls[#calls+1]='GetTraitTreeForSpec'
    return 777
end
assert(D.talents.model('WARRIOR'))
assert(initializeCalls==1 and viewReads==3,
    'closed talent window should still use the original preview mode')
assert(calls[#calls-1]=='InitializeViewLoadout' and calls[#calls]=='GetTraitTreeForSpec',
    'initialize preview before asking client for its tree')
print('talent_open_window_spec.lua: ok')
