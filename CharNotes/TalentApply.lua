local addonName, CN = ...
local talentModel = CN.talents
--- Record a redacted talent-operation diagnostic entry when logging is available.
---@param method string Diagnostic operation name.
---@param phase string Diagnostic operation phase.
---@param params table|nil Redacted diagnostic parameters.
local function trace(method,phase,params)
    if CN.LogFunction then CN:LogFunction(method,phase,params) end
end

-- A saved talent plan is data, never an instruction to respec or refund.
-- No writes take place until the player explicitly confirms the preview.
--- Validate that a talent rank is a nonnegative integer.
---@param rank number Talent rank to validate.
---@return boolean valid Whether the value is a nonnegative integer.
local function validRank(rank)
    return type(rank) == 'number' and rank >= 0 and rank % 1 == 0
end

--- Check whether a value is restricted by the client.
---@param value any Value supplied by the caller.
---@return boolean|nil restricted Whether the value is restricted, or nil without the checker.
local function secret(value)
    return CN.IsSecret and CN:IsSecret(value)
end

--- Pass through readable values and reject restricted ones.
---@param value any Value supplied by the caller.
---@return any value The original readable value; raises an error if restricted.
local function safeValue(value)
    if secret(value) then error('secret value') end
    return value
end

--- Resolve the active talent configuration for the requested model using supported client APIs.
---@param model table Client-derived class talent model.
---@return number configId Active matching talent configuration ID; raises an error for an unavailable or incompatible configuration.
local function activeConfig(model)
    if not C_SpecializationInfo or not C_SpecializationInfo.GetCombatConfigIDForSpecGroup or
        not C_SpecializationInfo.GetActiveSpecGroup then error('combat config API missing') end
    trace('C_SpecializationInfo.GetActiveSpecGroup','CALL',{})
    local group = safeValue(C_SpecializationInfo.GetActiveSpecGroup()) or 1
    trace('C_SpecializationInfo.GetActiveSpecGroup','RETURN',{group=group})
    trace('C_SpecializationInfo.GetCombatConfigIDForSpecGroup','CALL',{group=group})
    local config = safeValue(C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group))
    trace('C_SpecializationInfo.GetCombatConfigIDForSpecGroup','RETURN',{config=config})
    if type(config) ~= 'number' or config <= 0 then error('active config unavailable') end
    trace('C_Traits.GetConfigInfo','CALL',{config=config})
    local info = safeValue(C_Traits.GetConfigInfo(config))
    if type(info) ~= 'table' or type(info.treeIDs) ~= 'table' then error('invalid active config') end
    local matching = false
    for unusedIndex, treeID in ipairs(info.treeIDs) do
        if safeValue(treeID) == model.id then matching = true end
    end
    trace('C_Traits.GetConfigInfo','RETURN',{config=config,tree=model.id,success=matching})
    if not matching then error('active talent tree differs from plan') end
    return config
end

--- Read the player's current talent configuration, allocated ranks, choices and available points. Reject invalid models, combat restrictions and unavailable APIs.
---@param model table Client-derived class talent model.
---@return table|nil liveState Current live allocation state, or nil.
---@return string|nil reason Failure reason if the live state cannot be read.
function talentModel.readLive(model)
    trace('P.readLive','CALL',{class=model and model.class,tree=model and model.id})
    --- Return the failure result and reason expected by the enclosing talent operation.
    ---@param reason string Failure reason supplied by the operation.
    ---@return nil result Failure sentinel for the live-state reader.
    ---@return string reason Diagnostic failure reason.
    local function fail(reason)
        trace('P.readLive','FAIL',{class=model and model.class,reason=reason})
        return nil,reason
    end
    if not model or not model.nodes or not talentModel.valid then return fail('invalid') end
    if (InCombatLockdown and InCombatLockdown()) then return fail('combat') end
    if not C_Traits or type(C_Traits.GetNodeInfo) ~= 'function' or
        type(C_Traits.GetConfigInfo) ~= 'function' or
        type(C_Traits.ConfigHasStagedChanges) ~= 'function' or
        type(C_Traits.GetTreeCurrencyInfo) ~= 'function' then return fail('api') end
    local operationSucceeded, result, reason = pcall(
        --- Run the guarded client operation.
        ---@return nil|table result Returns `{config=config, build=build, unspent=unspent}` when available; otherwise nil.
        ---@return string|nil reason Status or failure reason for the operation.
        function()
        local class = safeValue(select(2,UnitClass('player')))
        if class ~= model.class then return nil, 'class' end
        local config = activeConfig(model)
        trace('C_Traits.ConfigHasStagedChanges','CALL',{config=config})
        local hasStaged = safeValue(C_Traits.ConfigHasStagedChanges(config))
        trace('C_Traits.ConfigHasStagedChanges','RETURN',{config=config,staged=not not hasStaged})
        if hasStaged then return nil, 'staged' end
        local build = talentModel.blank(class)
        -- Examine every server node, not only the planner's display nodes. A
        -- spent hidden/unrecognised talent must not be silently overwritten.
        trace('C_Traits.GetTreeNodes','CALL',{tree=model.id})
        local ids = safeValue(C_Traits.GetTreeNodes(model.id))
        if type(ids) ~= 'table' then return nil, 'api' end
        trace('C_Traits.GetTreeNodes','RETURN',{tree=model.id,nodes=#ids})
        for unusedIndex, id in ipairs(ids) do
            id = safeValue(id)
            trace('C_Traits.GetNodeInfo','CALL',{config=config,node=id})
            local info = safeValue(C_Traits.GetNodeInfo(config, id))
            if type(info) ~= 'table' then return nil, 'api' end
            local rank = safeValue(info.ranksPurchased)
            if not validRank(rank) then return nil, 'api' end
            trace('C_Traits.GetNodeInfo','RETURN',{config=config,node=id,rank=rank})
            if rank > 0 then
                local node = model.nodes[id]
                if not node then return nil, 'unknown' end
                if rank > node.max then return nil, 'unknown' end
                build.ranks[id] = rank
                local entry = info.activeEntry and safeValue(info.activeEntry.entryID)
                if #node.entries > 1 then
                    if type(entry) ~= 'number' then return nil, 'choice' end
                    build.choices[id] = entry
                end
            end
        end
        trace('C_Traits.GetTreeCurrencyInfo','CALL',{config=config,tree=model.id})
        local currencies = safeValue(C_Traits.GetTreeCurrencyInfo(config, model.id, false))
        if type(currencies) ~= 'table' or type(currencies[1]) ~= 'table' then return nil, 'currency' end
        local unspent = safeValue(currencies[1].quantity)
        if not validRank(unspent) then return nil, 'currency' end
        trace('C_Traits.GetTreeCurrencyInfo','RETURN',{config=config,tree=model.id,available=unspent})
        if not talentModel.valid(model, build) then return nil, 'unknown' end
        return {config=config, build=build, unspent=unspent}
    end)
    if not operationSucceeded then return fail('api') end
    if not result then return fail(reason or 'api') end
    local count=0
    for unusedIndex in pairs(result.build.ranks) do count=count+1 end
    trace('P.readLive','RETURN',{class=model.class,config=result.config,
        available=result.unspent,buildNodes=count})
    return result, reason
end

--- Return talent nodes in a deterministic allocation order.
---@param model table Client-derived class talent model.
---@return table nodes Talent nodes ordered deterministically for allocation.
local function sortedNodes(model)
    local nodes = {}
    for unusedIndex, node in pairs(model.nodes) do nodes[#nodes+1] = node end
    table.sort(nodes,
        --- Compare two entries for the requested sort order.
        ---@param leftNode table Left node to compare.
        ---@param rightNode table Right node to compare.
        ---@return boolean matches True when the documented condition or operation succeeds; otherwise false.
        function(leftNode,rightNode)
        if leftNode.tree ~= rightNode.tree then return leftNode.tree < rightNode.tree end
        if leftNode.row ~= rightNode.row then return leftNode.row < rightNode.row end
        return leftNode.id < rightNode.id
    end)
    return nodes
end

-- Pure preflight: can be regression-tested without making any game API calls.
--- Calculate a feasible sequence of missing ranks from the requested build and live state. Preserve existing allocations, reject incompatible choices or ranks, and report unallocated points when the available budget is insufficient.
---@param model table Client-derived class talent model.
---@param wanted table Requested target talent build.
---@param live table Current live talent state.
---@return table|nil transferPlan Ordered allocation steps and remaining-point information, or nil.
---@return string|nil reason Validation or compatibility failure reason.
function talentModel.planTransfer(model, wanted, live)
    trace('P.planTransfer','CALL',{class=model and model.class,
        available=live and live.unspent,tree=model and model.id})
    if not model or not wanted or not live or not talentModel.valid(model, wanted) or
        not talentModel.valid(model, live.build) or not validRank(live.unspent) then
        return nil, 'invalid'
    end
    if wanted.class ~= model.class or live.build.class ~= model.class then return nil, 'class' end
    local target = talentModel.copy(live.build)
    local retained = talentModel.totals(model, live.build)
    for id, rank in pairs(wanted.ranks) do
        local node = model.nodes[id]
        if not node then return nil, 'invalid' end
        local held = target.ranks[id] or 0
        local selected = wanted.choices and wanted.choices[id]
        local present = target.choices[id]
        if held > 0 and #node.entries > 1 and (not selected or not present or selected ~= present) then
            return nil, 'choice'
        end
        if held == 0 and #node.entries > 1 then
            if not selected then return nil, 'choice' end
            target.choices[id] = selected
        end
        if rank > held then target.ranks[id] = rank end
    end
    -- The target started as a full copy of the live build, so extra learned
    -- talents are preserved even when the saved plan omits them.
    if not talentModel.valid(model, target) then return nil, 'conflict' end

    local simulated = talentModel.copy(live.build)
    local steps = {}
    local needed = 0
    for id, rank in pairs(target.ranks) do needed = needed + rank-(simulated.ranks[id] or 0) end
    local remaining = math.min(needed, live.unspent)
    local ordered = sortedNodes(model)
    while remaining > 0 do
        local changed = false
        local used, spent = talentModel.totals(model, simulated)
        for unusedIndex, node in ipairs(ordered) do
            local targetRank = target.ranks[node.id] or 0
            local currentRank = simulated.ranks[node.id] or 0
            if currentRank < targetRank then
                local candidate = talentModel.copy(simulated)
                candidate.choices[node.id] = target.choices[node.id]
                local entry = talentModel.entry(node, candidate)
                if entry and talentModel.canAdd(model, candidate, node, used, spent) then
                    candidate.ranks[node.id] = currentRank+1
                    if talentModel.valid(model, candidate) then
                        simulated = candidate
                        steps[#steps+1] = {node=node.id, entry=entry.id,
                            rank=currentRank+1, previous=currentRank,
                            choice=(#node.entries > 1)}
                        remaining = remaining-1
                        changed = true
                        break
                    end
                end
            end
        end
        if not changed then return nil, 'conflict' end
    end
    trace('P.planTransfer','RETURN',{class=model.class,steps=#steps,
        wanted=needed,remaining=needed-#steps,retained=retained})
    return {steps=steps, remaining=needed-#steps, retained=retained,
        needed=needed, config=live.config, before=talentModel.copy(live.build),
        unspent=live.unspent, target=target}
end

--- Compare talent ranks and choices to detect a changed requested build.
---@param leftBuild table Left build to compare.
---@param rightBuild table Right build to compare.
---@return boolean equal Whether the ranks and choices match the compared build.
local function sameBuild(leftBuild,rightBuild)
    if not leftBuild or not rightBuild or leftBuild.class ~= rightBuild.class then return false end
    for unusedIndex, key in ipairs({'ranks','choices'}) do
        local left, right = leftBuild[key] or {},rightBuild[key] or {}
        for id, fieldValue in pairs(left) do if right[id] ~= fieldValue then return false end end
        for id, fieldValue in pairs(right) do if left[id] ~= fieldValue then return false end end
    end
    return true
end

--- Compare planned allocation steps to detect changes since the preview.
---@param leftSteps table Left steps to compare.
---@param rightSteps table Right steps to compare.
---@return boolean equal Whether the planned allocation sequences are equal.
local function sameSteps(leftSteps,rightSteps)
    if #leftSteps ~= #rightSteps then return false end
    for i=1,#leftSteps do
        for unusedIndex, field in ipairs({'node','entry','rank','choice'}) do
            if leftSteps[i][field] ~= rightSteps[i][field] then return false end
        end
    end
    return true
end

--- Read the live talent state and compute a transfer preview without changing the configuration.
---@param model table Client-derived class talent model.
---@param wanted table Requested target talent build.
---@return table|nil preview Validated transfer preview, or nil.
---@return string|nil reason Failure reason when no preview can be built.
function talentModel.previewTransfer(model, wanted)
    trace('P.previewTransfer','CALL',{class=model and model.class,tree=model and model.id})
    local live, errorMessage = talentModel.readLive(model)
    if not live then
        trace('P.previewTransfer','FAIL',{class=model and model.class,reason=errorMessage})
        return nil, errorMessage
    end
    local plan,reason = talentModel.planTransfer(model, wanted, live)
    trace('P.previewTransfer',plan and 'RETURN' or 'FAIL',
        {class=model and model.class,reason=reason,steps=plan and #plan.steps,
        remaining=plan and plan.remaining})
    return plan,reason
end

-- Stage additions only. The player must press Apply Changes in the WoW
-- talent UI (or discard them); this addon must never commit a config.
-- Abort on every rejected/unverifiable write; never refund or respec.
--- Revalidate the preview against the current configuration and stage only the verified missing ranks. Do not commit the configuration; final confirmation remains with the player.
---@param model table Client-derived class talent model.
---@param wanted table Requested target talent build.
---@param preview table Previously calculated transfer preview.
---@return boolean success Whether all requested staging operations succeeded.
---@return string result Staging status or failure reason.
---@return number|nil stagedCount Number of staged ranks on success.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function talentModel.applyTransfer(model, wanted, preview)
    trace('P.applyTransfer','CALL',{class=model and model.class,
        steps=preview and preview.steps and #preview.steps or 0,
        config=preview and preview.config})
    --- Return the failure result and reason expected by the enclosing talent operation.
    ---@param reason string Failure reason supplied by the operation.
    ---@return boolean success Always false on this failure path.
    ---@return string reason Diagnostic failure reason.
    local function fail(reason)
        trace('P.applyTransfer','FAIL',{class=model and model.class,reason=reason})
        return false,reason
    end
    if not preview or not preview.steps or #preview.steps == 0 then return fail('nothing') end
    if not C_Traits or type(C_Traits.PurchaseRank) ~= 'function' or
        type(C_Traits.RollbackConfig) ~= 'function' then
        return fail('api')
    end
    local live, errorMessage = talentModel.readLive(model)
    if not live then return fail(errorMessage) end
    local updated, why = talentModel.planTransfer(model, wanted, live)
    if not updated then return fail(why) end
    if preview.config ~= updated.config or preview.unspent ~= updated.unspent or
        not sameBuild(preview.before, updated.before) or
        not sameSteps(preview.steps, updated.steps) then return fail('changed') end
    for unusedIndex, step in ipairs(updated.steps) do
        if step.choice and type(C_Traits.SetSelection) ~= 'function' then return fail('api') end
    end
    local config = live.config
    local attempted = false
    --- Stage the verified talent operations through the client APIs and check their results, without committing the configuration.
    ---@return boolean success Whether all requested changes were staged and verified.
    ---@return string status Staged status or failure reason.
    local function stage()
        for unusedIndex, step in ipairs(updated.steps) do
            attempted = true
            local success
            if step.choice then
                trace('C_Traits.SetSelection','CALL',{config=config,node=step.node,
                    entry=step.entry,rank=step.rank})
                success = C_Traits.SetSelection(config, step.node, step.entry)
                trace('C_Traits.SetSelection',success==false and 'FAIL' or 'RETURN',
                    {config=config,node=step.node,entry=step.entry,success=success~=false})
            else
                trace('C_Traits.PurchaseRank','CALL',{config=config,node=step.node,rank=step.rank})
                success = C_Traits.PurchaseRank(config, step.node)
                trace('C_Traits.PurchaseRank',success==false and 'FAIL' or 'RETURN',
                    {config=config,node=step.node,success=success~=false})
            end
            if success == false then return false, 'rejected' end
            trace('C_Traits.GetNodeInfo','CALL',{config=config,node=step.node})
            local node = C_Traits.GetNodeInfo(config, step.node)
            trace('C_Traits.GetNodeInfo','RETURN',{config=config,node=step.node,
                rank=node and node.ranksPurchased})
            if type(node) ~= 'table' or secret(node.ranksPurchased) or
                not validRank(node.ranksPurchased) or node.ranksPurchased < step.rank then
                return false, 'unverified'
            end
            if step.choice and (not node.activeEntry or
                secret(node.activeEntry.entryID) or node.activeEntry.entryID ~= step.entry) then
                return false, 'unverified'
            end
        end
        -- Fail closed if the client did not keep the points pending.
        -- Do NOT call C_ClassTalents.CommitConfig: final approval belongs to
        -- the player in WoW's talent window.
        trace('C_Traits.ConfigHasStagedChanges','CALL',{config=config})
        local pending = safeValue(C_Traits.ConfigHasStagedChanges(config))
        trace('C_Traits.ConfigHasStagedChanges','RETURN',{config=config,staged=not not pending})
        if not pending then
            return false, 'unverified'
        end
        return true, 'staged'
    end
    local operationSucceeded, success, result = pcall(stage)
    if not operationSucceeded or not success then
        if attempted then
            trace('C_Traits.RollbackConfig','CALL',{config=config})
            local rollOk, rolled = pcall(C_Traits.RollbackConfig, config)
            trace('C_Traits.RollbackConfig',rollOk and rolled~=false and 'RETURN' or 'FAIL',
                {config=config,success=rollOk and rolled~=false})
        end
        return fail(operationSucceeded and result or 'api')
    end
    trace('P.applyTransfer','RETURN',{class=model.class,steps=#updated.steps,
        config=config,result='staged',pending=true})
    if CN.LogEvent then CN:LogEvent('TALENT_POINTS_STAGED',
        'class=' .. tostring(model.class) .. '; points=' .. #updated.steps) end
    return true, result, #updated.steps
end
