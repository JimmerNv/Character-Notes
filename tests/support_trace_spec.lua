-- Privacy regression: trace only explicit parameter keys and safe values.
local stamp=200000
--- Execute the registered callback; return `stamp`.
---@return any stamp Returns `stamp`.
function time() return stamp end
--- Execute the registered callback; return `tostring(timestampValue)`.
---@param unusedArgument any Callback argument intentionally not used.
---@param timestampValue any Timestamp value supplied to this operation.
---@return string text Returns `tostring(timestampValue)`.
function date(unusedArgument,timestampValue) return tostring(timestampValue) end
local CN={db={diagnosticLog={},diagnosticErrors={},supportId='11111111-2222-4333-8444-555555555555'},
    IsSecret=
        --- Execute the registered callback; return `type(fieldValue)=='string' and fieldValue=='SECRET_TOKEN'`.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param fieldValue any Field value supplied to this operation.
        ---@return any result Returns `type(fieldValue)=='string' and fieldValue=='SECRET_TOKEN'`.
        function(unusedArgument, fieldValue) return type(fieldValue)=='string' and fieldValue=='SECRET_TOKEN' end}
assert(loadfile('CharNotes/SupportLog.lua'))('ElvUI_CharNotes',CN)
CN:LogFunction('CN.Store','CALL',{name='PRIVATE_PLAYER',note='PRIVATE_BODY',
    noteBytes=12, nameRedacted=true,textRedacted=true,punk=true,tags=2})
CN:LogFunction('C_Traits.PurchaseRank','CALL',{config=42,node=713,rank=2})
CN:LogFunction('C_Traits.PurchaseRank','RETURN',{config=42,node=713,success=true})
CN:LogFunction('P.model','RETURN',{class='DRUID',source='live',modelReady=true,viewerOpen=true})
CN:LogFunction('P.model','FAIL',{reason='SECRET_TOKEN',class='PRIVATE_PLAYER',
    noteBytes=999,anything='TOP_SECRET'})
CN:LogFunction('Unknown.method','CALL',{node=900})
assert(#CN:GetDiagnosticLog()==5,'only whitelisted method names may be traced')
local text=CN:FormatDiagnosticContext(CN:GetDiagnosticLog())
assert(text:find('C_Traits.PurchaseRank(config=42, node=713, rank=2)',1,true))
assert(text:find('P.model(class=DRUID, modelReady=true, source=live, viewerOpen=true)',1,true))
assert(text:find('CN.Store(nameRedacted=true, noteBytes=12, punk=true, tags=2, textRedacted=true)',1,true))
for unusedIndex,value in ipairs({'PRIVATE_PLAYER','PRIVATE_BODY','TOP_SECRET','SECRET_TOKEN'}) do
    assert(not text:find(value,1,true),'private content must never enter diagnostic events')
end
stamp=stamp+60
CN:RecordDiagnosticError('LUA_ERROR','CharNotes/TalentApply.lua:100: artificial failure')
local report=CN:GetDiagnosticErrorReport(1)
assert(report:find('C_Traits.PurchaseRank(config=42, node=713, rank=2)',1,true))
assert(report:find(CN.db.supportId,1,true))
for unusedIndex,value in ipairs({'PRIVATE_PLAYER','PRIVATE_BODY','TOP_SECRET','SECRET_TOKEN'}) do
    assert(not report:find(value,1,true))
end
stamp=stamp+86401
assert(#CN:GetDiagnosticLog()==0,'diagnostics still expire after 24 hours')
print('support_trace_spec.lua: ok')
