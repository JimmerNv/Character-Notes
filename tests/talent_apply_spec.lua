-- Focused safety tests: additions only, no implicit respec, and verified writes.
local CN = {IsSecret=function() return false end, LogEvent=function(self,k,v)
    self.lastEvent={k,v}
end}
assert(loadfile('CharNotes/TalentModel.lua'))('ElvUI_CharNotes',CN)
assert(loadfile('CharNotes/TalentApply.lua'))('ElvUI_CharNotes',CN)
local P=CN.talents
UnitClass=function() return 'Warrior','WARRIOR' end
InCombatLockdown=function() return false end
C_SpecializationInfo={GetActiveSpecGroup=function() return 1 end,
    GetCombatConfigIDForSpecGroup=function() return 42 end}
local nodes={
    [10]={id=10,tree=1,max=3,cost=0,row=0,required={},any={},entries={{id=100,spell=1000,cost=0}}},
    [20]={id=20,tree=1,max=1,cost=3,row=2,required={},any={},entries={{id=200,spell=2000,cost=3}}},
    [30]={id=30,tree=2,max=1,cost=0,row=0,required={},any={},entries={{id=301,spell=3001,cost=0},{id=302,spell=3002,cost=0}}},
}
local model={id=777,class='WARRIOR',cap=6,nodes=nodes,
    trees={{index=1,name='Arms',nodes={nodes[10],nodes[20]}},{index=2,name='Fury',nodes={nodes[30]}},{index=3,name='Protection',nodes={}}}}
local bought={ [10]=1, [20]=0, [30]=0 }
local choice=301
local currency=3
local staged=false
local purchaseCalls,commitCalls,rollbackCalls,selectionCalls=0,0,0,0
local shouldReject,noopPurchase=false,false
C_Traits={
    GetConfigInfo=function() return {treeIDs={777}} end,
    ConfigHasStagedChanges=function() return staged end,
    GetTreeNodes=function() return {10,20,30} end,
    GetTreeCurrencyInfo=function() return {{quantity=currency,spent=0}} end,
    GetNodeInfo=function(_,id)
        return {ranksPurchased=bought[id],activeEntry=bought[id]>0 and {entryID=id==30 and choice or id*10} or nil}
    end,
    PurchaseRank=function(_,id)
        purchaseCalls=purchaseCalls+1
        if shouldReject then return false end
        if not noopPurchase then bought[id]=bought[id]+1;currency=currency-1;staged=true end
        return true
    end,
    SetSelection=function(_,id,entry)
        selectionCalls=selectionCalls+1
        choice=entry
        bought[id]=1
        currency=currency-1
        staged=true
        return true
    end,
    RollbackConfig=function()
        rollbackCalls=rollbackCalls+1
        bought[10],bought[20],bought[30]=1,0,0
        currency=3
        staged=false
        return true
    end,
}
C_ClassTalents={CommitConfig=function() commitCalls=commitCalls+1;staged=false;return true end}
local want={class='WARRIOR',ranks={[10]=3,[20]=1,[30]=1},choices={[30]=301}}
assert(P.valid(model,want))
local before=assert(P.readLive(model))
assert(before.unspent==3 and before.build.ranks[10]==1)
local planned=assert(P.planTransfer(model,want,before))
assert(#planned.steps==3 and planned.remaining==1 and planned.needed==4)
assert(planned.steps[1].node==10 and planned.steps[2].node==10 and planned.steps[3].node==20,
    'points must follow the prerequisite order')
assert(bought[10]==1 and purchaseCalls==0,'preview must be read only')
local original=P.copy(want)
local success, state, stagedCount=P.applyTransfer(model,want,planned)
assert(success and state=='staged' and stagedCount==3, 'points must be staged, not committed')
assert(bought[10]==3 and bought[20]==1 and bought[30]==0 and staged and commitCalls==0,
    'only missing available points must be staged; manual approval remains in WoW')
assert(want.ranks[10]==original.ranks[10] and want.ranks[30]==original.ranks[30],
    'applying must not modify the saved plan')
assert(CN.lastEvent[1]=='TALENT_POINTS_STAGED')
assert(not P.applyTransfer(model,want,planned),'pending talent changes must block another transfer')
assert(commitCalls==0, 'addon must never call CommitConfig')

-- A second read must reject changes between preview and confirmation.
bought[10],bought[20],bought[30],currency,staged=1,0,0,3,false
local stale=assert(P.previewTransfer(model,want))
bought[10]=2;currency=2
local calls=purchaseCalls
local ok,why=P.applyTransfer(model,want,stale)
assert(not ok and why=='changed' and purchaseCalls==calls)

-- Detect mutually incompatible saved/current choices and NEVER change them.
bought[10],bought[20],bought[30],currency,choice,staged=1,0,1,2,302,false
local plannedChoice,whyChoice=P.previewTransfer(model,want)
assert(not plannedChoice and whyChoice=='choice' and selectionCalls==0)

-- When a player has extra points absent from the guide, preserve them.
bought[10],bought[20],bought[30],currency,choice,staged=1,0,1,2,301,false
local extra=assert(P.previewTransfer(model,want))
assert(extra.before.ranks[30]==1 and extra.target.ranks[30]==1)

-- With a free point and a selected choice talent, use SetSelection, not PurchaseRank.
bought[10],bought[20],bought[30],currency,staged=3,1,0,1,false
local choose=assert(P.previewTransfer(model,want))
assert(#choose.steps==1 and choose.steps[1].choice and choose.steps[1].node==30)
assert(P.applyTransfer(model,want,choose))
assert(selectionCalls==1 and bought[30]==1 and choice==301 and staged and commitCalls==0,
    'choice talent should remain pending for manual confirmation')

-- Reject foreign staged changes BEFORE touching them.
bought[10],bought[20],bought[30],currency=1,0,0,3
staged=true
local blocked,reason=P.previewTransfer(model,want)
assert(not blocked and reason=='staged')
staged=false

-- A failed purchase or a false success is rolled back, never committed.
local rejected=assert(P.previewTransfer(model,want))
shouldReject=true
local prevCommit=commitCalls
ok,why=P.applyTransfer(model,want,rejected)
assert(not ok and why=='rejected' and rollbackCalls>=1 and commitCalls==prevCommit)
shouldReject=false
noopPurchase=true
rejected=assert(P.previewTransfer(model,want))
ok,why=P.applyTransfer(model,want,rejected)
assert(not ok and why=='unverified' and commitCalls==prevCommit)
noopPurchase=false

-- Even without the entire commit API, an addon may stage points, but it MUST
-- never confirm them for the player.
bought[10],bought[20],bought[30],currency,staged=1,0,0,3,false
local originalCommit=C_ClassTalents
C_ClassTalents=nil
rejected=assert(P.previewTransfer(model,want))
local okStage,stageStatus=P.applyTransfer(model,want,rejected)
assert(okStage and stageStatus=='staged' and staged and commitCalls==0,
    'manual talent confirmation must work without the commit API')
C_ClassTalents=originalCommit

-- A client not showing pending changes after successful writes must fail closed.
bought[10],bought[20],bought[30],currency,staged=1,0,0,3,false
local pendingCheck=C_Traits.ConfigHasStagedChanges
local reads=0
C_Traits.ConfigHasStagedChanges=function()
    reads=reads+1
    if reads==1 then return false end -- preflight
    if reads==2 then return false end -- revalidation
    return false -- post-stage: should have been pending
end
local previousRollbacks=rollbackCalls
rejected=assert(P.previewTransfer(model,want))
-- preview above is the first read; applyTransfer reads it a second time.
ok,why=P.applyTransfer(model,want,rejected)
assert(not ok and why=='unverified' and rollbackCalls==previousRollbacks+1 and commitCalls==0,
    'missing staged state must not be reported as a successful commit')
C_Traits.ConfigHasStagedChanges=pendingCheck

-- A selection API is only required when the preview actually needs one.
local selectFn=C_Traits.SetSelection
C_Traits.SetSelection=nil
rejected=assert(P.previewTransfer(model,want))
assert(P.applyTransfer(model,want,rejected),'normal rank-only plans may proceed without selection API')
assert(staged and commitCalls==0)
C_Traits.SetSelection=selectFn

-- No real mutations in combat or if required APIs cannot be verified.
InCombatLockdown=function() return true end
blocked,reason=P.previewTransfer(model,want)
assert(not blocked and reason=='combat')
InCombatLockdown=function() return false end
bought[10],bought[20],bought[30],currency,staged=1,0,0,3,false
local old=C_Traits.RollbackConfig
C_Traits.RollbackConfig=nil
rejected=assert(P.previewTransfer(model,want))
ok,why=P.applyTransfer(model,want,rejected)
assert(not ok and why=='api')
C_Traits.RollbackConfig=old

-- Keep zero private-data usage: only node ID/class/count in the event.
assert(not CN.lastEvent[2]:find('Player',1,true))
print('talent_apply_spec.lua: ok')
