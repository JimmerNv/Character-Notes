local addonName, CN = ...
local talentModel = {}
CN.talents = talentModel

-- Forever's single specialization per class opens the client-owned read-only preview.
talentModel.spec = { MAGE=1482, DRUID=1484, HUNTER=1485, PALADIN=1486, PRIEST=1487,
    ROGUE=1488, SHAMAN=1489, WARLOCK=1490, WARRIOR=1491 }
talentModel.classes = {'WARRIOR','PALADIN','HUNTER','ROGUE','PRIEST','SHAMAN','MAGE','WARLOCK','DRUID'}
local cache = {}

--- Create an empty talent build for the requested class, defaulting to the player's class.
---@param class string|nil Class token; may default to the current player.
---@return table build Empty build with a class, rank map and choice map.
function talentModel.blank(class)
    return {class = class or select(2, UnitClass('player')), ranks = {}, choices = {}}
end

--- Clone the ranks and choices of a talent build so edits do not mutate the source build.
---@param build table Talent build with ranks and choices.
---@return table|nil build Independent copy of the supplied build, or nil if absent.
function talentModel.copy(build)
    if not build then return nil end
    local result = talentModel.blank(build.class)
    for id, rank in pairs(build.ranks) do result.ranks[id] = rank end
    for id, entry in pairs(build.choices or {}) do result.choices[id] = entry end
    return result
end

--- Read the point-spend requirement represented by the supplied trait conditions.
---@param config number Client talent configuration identifier.
---@param conditions table Trait condition identifiers.
---@return number points Required points derived from the supplied conditions.
local function requirement(config, conditions)
    local points = 0
    for unusedIndex, id in ipairs(conditions or {}) do
        local info = assert(C_Traits.GetConditionInfo(config, id))
        points = math.max(points, info.spentAmountRequired or 0)
    end
    return points
end

--- Assign display rows and columns to the talent tree's nodes based on their client positions.
---@param tree table Talent tree model.
local function layout(tree)
    -- Ignore isolated off-grid coordinates present in some Forever builds.
    local xCoordinates, yCoordinates = {}, {}
    for unusedIndex, talentNode in ipairs(tree.nodes) do
        xCoordinates[#xCoordinates+1] = talentNode.x
        yCoordinates[#yCoordinates+1] = talentNode.y
    end
    table.sort(xCoordinates)
    table.sort(yCoordinates)
    assert(#xCoordinates > 0)
    local mid = math.ceil(#xCoordinates/2)
    local left, top = math.huge, math.huge
    for i = #tree.nodes, 1, -1 do
        local talentNode = tree.nodes[i]
        if math.abs(talentNode.x-xCoordinates[mid]) > 2400 or math.abs(talentNode.y-yCoordinates[mid]) > 4200 then
            table.remove(tree.nodes, i)
        else
            left, top = math.min(left,talentNode.x), math.min(top,talentNode.y)
        end
    end
    assert(#tree.nodes > 0)
    for unusedIndex, talentNode in ipairs(tree.nodes) do
        talentNode.col = math.floor((talentNode.x-left)/600+.5)
        talentNode.row = math.floor((talentNode.y-top)/600+.5)
        tree.cols = math.max(tree.cols or 4, talentNode.col+1)
        tree.rows = math.max(tree.rows or 7, talentNode.row+1)
    end
end

--- Record a redacted talent-model diagnostic event when available.
---@param method string Diagnostic operation name.
---@param phase string Diagnostic operation phase.
---@param params table|nil Redacted diagnostic parameters.
local function trace(method, phase, params)
    if CN.LogFunction then CN:LogFunction(method, phase, params) end
end

--- Resolve the active configuration for the player's class and requested tree; reject incompatible or unavailable configurations.
---@param class string|nil Class token; may default to the current player.
---@param treeID number Client talent tree identifier.
---@return number|nil configId Matching active configuration identifier, or nil.
---@return string|nil reason Failure reason if configuration resolution failed.
local function activeTalentConfig(class, treeID)
    local playerClass = select(2, UnitClass('player'))
    if playerClass ~= class then return nil, 'class' end
    local api = C_SpecializationInfo
    if not api or not api.GetActiveSpecGroup or not api.GetCombatConfigIDForSpecGroup then
        return nil, 'api'
    end
    trace('C_SpecializationInfo.GetActiveSpecGroup', 'CALL', {})
    local group = api.GetActiveSpecGroup() or 1
    trace('C_SpecializationInfo.GetActiveSpecGroup', 'RETURN', {group=group})
    trace('C_SpecializationInfo.GetCombatConfigIDForSpecGroup','CALL',{group=group})
    local config = api.GetCombatConfigIDForSpecGroup(group)
    trace('C_SpecializationInfo.GetCombatConfigIDForSpecGroup','RETURN',{config=config})
    if type(config)~='number' or config<=0 then return nil, 'api' end
    trace('C_Traits.GetConfigInfo','CALL',{config=config})
    local info = C_Traits.GetConfigInfo(config)
    if not info or type(info.treeIDs)~='table' then return nil, 'api' end
    local matching = false
    for unusedIndex, id in ipairs(info.treeIDs) do
        if id==treeID then matching=true end
    end
    trace('C_Traits.GetConfigInfo','RETURN',{config=config,tree=treeID,success=matching})
    if not matching then return nil, 'class' end
    return config
end

--- Build the class talent model from readable client trait data, using the supported viewer or active-configuration path.
---@param class string|nil Class token; may default to the current player.
---@param viewerOpen boolean Whether the native talent viewer is already open.
---@return table model Client-derived talent model; invalid client data can raise an error.
local function readModel(class, viewerOpen)
    local spec = assert(talentModel.spec[class])
    local maxLevel = GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() or 60
    local config
    if not viewerOpen then
        -- Preserve the original ordering: initialize the view before reading its tree.
        config = Constants.TraitConsts.VIEW_TRAIT_CONFIG_ID
        trace('C_ClassTalents.InitializeViewLoadout','CALL',{spec=spec,maxLevel=maxLevel})
        C_ClassTalents.InitializeViewLoadout(spec, maxLevel)
        trace('C_ClassTalents.InitializeViewLoadout','RETURN',{success=true})
    end
    trace('C_ClassTalents.GetTraitTreeForSpec','CALL',{spec=spec})
    local id = assert(C_ClassTalents.GetTraitTreeForSpec(spec))
    trace('C_ClassTalents.GetTraitTreeForSpec','RETURN',{spec=spec,tree=id})
    if viewerOpen then
        -- Blizzard also uses VIEW_TRAIT_CONFIG_ID. When its talent window is
        -- already open, never overwrite that shared preview configuration.
        -- Reading the current player's live configuration is safe and read-only.
        config = assert(activeTalentConfig(class, id))
    end
    trace('P.readModel','CALL',{class=class,config=config,tree=id,
        viewerOpen=viewerOpen,source=viewerOpen and 'live' or 'view'})
    local groups = assert(C_Traits.GetGroupDisplayInfoByTreeID(id))
    assert(#groups == 3)
    table.sort(groups,
        --- Compare two entries for the requested sort order; return `leftGroup.orderIndex < rightGroup.orderIndex`.
        ---@param leftGroup table Left group to compare.
        ---@param rightGroup table Right group to compare.
        ---@return boolean matches Returns `leftGroup.orderIndex < rightGroup.orderIndex`.
        function(leftGroup,rightGroup) return leftGroup.orderIndex < rightGroup.orderIndex end)
    local model = {id=id, class=class, trees={}, nodes={}, cap=maxLevel-9}
    local grouped = {}
    for treeIndex, group in ipairs(groups) do
        local tree = {name=group.displayName, nodes={}, index=treeIndex}
        model.trees[treeIndex], grouped[group.groupID] = tree, tree
    end
    trace('C_Traits.GetTreeNodes','CALL',{tree=id})
    local ids = assert(C_Traits.GetTreeNodes(id))
    trace('C_Traits.GetTreeNodes','RETURN',{tree=id,nodes=#ids})
    for unusedIndex, nodeID in ipairs(ids) do
        trace('C_Traits.GetNodeInfo','CALL',{config=config,node=nodeID})
        local info = assert(C_Traits.GetNodeInfo(config, nodeID))
        trace('C_Traits.GetNodeInfo','RETURN',{config=config,node=nodeID,
            rank=info.ranksPurchased,active=info.isVisible~=false})
        local tree
        for unusedIndex, groupID in ipairs(info.groupIDs or {}) do tree = tree or grouped[groupID] end
        if tree and info.isVisible ~= false and (info.maxRanks or 0)>0 and info.entryIDs and #info.entryIDs>0 then
            local node = {id=nodeID, tree=tree.index, max=info.maxRanks, x=info.posX, y=info.posY,
                cost=requirement(config,info.conditionIDs), entries={}, required={}, any={}, edges=info.visibleEdges}
            for unusedIndex, entryID in ipairs(info.entryIDs) do
                local entry = assert(C_Traits.GetEntryInfo(config, entryID))
                local def = assert(C_Traits.GetDefinitionInfo(entry.definitionID))
                node.entries[#node.entries+1] = {id=entryID, spell=def.spellID,
                    name=def.overrideName, icon=def.overrideIcon, cost=requirement(config,entry.conditionIDs)}
            end
            tree.nodes[#tree.nodes+1] = node
        end
    end
    for unusedIndex, tree in ipairs(model.trees) do
        layout(tree)
        for unusedIndex, node in ipairs(tree.nodes) do model.nodes[node.id] = node end
    end
    for unusedIndex, node in pairs(model.nodes) do
        for unusedIndex, edge in ipairs(node.edges or {}) do
            local target = model.nodes[edge.targetNode]
            if target then
                local types = Enum.TraitEdgeType
                if edge.type == types.RequiredForAvailability then
                    target.required[#target.required+1] = node.id
                elseif edge.type == types.SufficientForAvailability then
                    target.any[#target.any+1] = node.id
                end
            end
        end
    end
    trace('C_Traits.GetTreeCurrencyInfo','CALL',{config=config,tree=id})
    local currencies = C_Traits.GetTreeCurrencyInfo(config,id,false)
    local currency = currencies and currencies[1]
    local cap = currency and (currency.quantity or 0)+(currency.spent or 0)
    -- The active config has only the talent points earned *today*. A saved
    -- planner build may target a future level; using live currency as the
    -- planner's maximum would make those stored builds look invalid whenever
    -- Blizzard's talent window happened to be open.
    if not viewerOpen and cap and cap > 0 then model.cap = cap end
    local nodeCount=0
    for unusedIndex in pairs(model.nodes) do nodeCount=nodeCount+1 end
    trace('P.readModel','RETURN',{class=class,tree=id,nodes=nodeCount,cap=model.cap,source=viewerOpen and 'live' or 'view'})
    return model
end

--- Return a cached class model or attempt to read one from the client; return nil if unavailable.
---@param class string|nil Class token; may default to the current player.
---@return table|nil model Cached or newly read model for the requested class, or nil when unavailable.
function talentModel.model(class)
    local cached = cache[class]
    local viewerOpen = PlayerSpellsFrame and PlayerSpellsFrame.IsShown and PlayerSpellsFrame:IsShown() or false
    trace('P.model','CALL',{class=class,cacheHit=cached~=nil,viewerOpen=viewerOpen})
    if cached then
        trace('P.model','RETURN',{class=class,source='cached',modelReady=true})
        return cached
    end
    if InCombatLockdown and InCombatLockdown() then
        trace('P.model','FAIL',{class=class,reason='combat',viewerOpen=viewerOpen})
        return nil
    end
    -- When the client talent window is open, we cannot initialize another
    -- class's shared view config. Current-class plans use the active config.
    if viewerOpen and select(2,UnitClass('player')) ~= class then
        trace('P.model','FAIL',{class=class,reason='class',viewerOpen=true})
        return nil
    end
    local operationSucceeded, model = pcall(readModel, class, viewerOpen)
    if operationSucceeded and model then
        cache[class] = model
        trace('P.model','RETURN',{class=class,source=viewerOpen and 'live' or 'view',modelReady=true})
        return model
    end
    -- Do not persist the raw error message: it could contain user data.
    trace('P.model','FAIL',{class=class,reason='api',viewerOpen=viewerOpen})
end

--- Resolve the selected or default talent entry for a node in the specified build.
---@param node table Talent node from the model.
---@param build table Talent build with ranks and choices.
---@return table|nil entry Selected or default modeled talent entry, or nil if the choice is unknown.
function talentModel.entry(node, build)
    local choice = build.choices and build.choices[node.id]
    for unusedIndex, entry in ipairs(node.entries) do
        if choice == nil or entry.id == choice then return entry end
    end
end

--- Compute the total allocated ranks and spending per tree for a build.
---@param model table Client-derived class talent model.
---@param build table Talent build with ranks and choices.
---@return number total Total allocated ranks.
---@return table perTree Point totals indexed by tree.
function talentModel.totals(model, build)
    local sum, trees = 0, {0,0,0}
    for id, rank in pairs(build.ranks) do
        local talentNode = model.nodes[id]
        if talentNode then trees[talentNode.tree] = trees[talentNode.tree]+rank; sum = sum+rank end
    end
    return sum, trees
end

--- Check point requirements and prerequisite links for a prospective talent entry.
---@param node table Talent node from the model.
---@param model table Client-derived class talent model.
---@param ranks table Allocated rank map keyed by node ID.
---@param spent table Points spent per talent tree.
---@param entry table|nil Character or talent entry being processed.
---@return boolean unlocked Whether the entry satisfies its point and prerequisite requirements.
local function unlocked(node, model, ranks, spent, entry)
    if spent[node.tree] < math.max(node.cost, entry.cost) then return false end
    for unusedIndex, id in ipairs(node.required) do
        if (ranks[id] or 0)<model.nodes[id].max then return false end
    end
    for unusedIndex, id in ipairs(node.any) do
        if (ranks[id] or 0)==model.nodes[id].max then return true end
    end
    return #node.any == 0
end

--- Determine whether another rank fits the node limit, point budget and prerequisites.
---@param model table Client-derived class talent model.
---@param build table Talent build with ranks and choices.
---@param node table Talent node from the model.
---@param used number Total allocated talent points.
---@param spent table Points spent per talent tree.
---@return boolean|nil allowed True when an entry exists and can receive another rank; false or nil otherwise.
function talentModel.canAdd(model, build, node, used, spent)
    local entry = talentModel.entry(node, build)
    return entry and used < model.cap and (build.ranks[node.id] or 0) < node.max
        and unlocked(node, model, build.ranks, spent, entry)
end

-- Replay the requested allocation from zero. This also catches refunds that
-- would strand a higher row or leave a cycle of mutually supporting points.
--- Validate the build's ranks, choices, dependencies and spending against the model.
---@param model table Client-derived class talent model.
---@param build table Talent build with ranks and choices.
---@return boolean valid Whether the build can be replayed within the model's constraints.
function talentModel.valid(model, build)
    if not model or build.class ~= model.class then return false end
    local pending, placed, spent = {}, {}, {0,0,0}
    local total = 0
    for id, rank in pairs(build.ranks) do
        local node = model.nodes[id]
        if not node or type(rank) ~= 'number' or rank < 1 or rank > node.max or rank%1 ~= 0
            or not talentModel.entry(node,build) then return false end
        pending[id] = rank
        total = total + rank
    end
    if total > model.cap then return false end
    while next(pending) do
        local changed = false
        for id, rank in pairs(pending) do
            local node = model.nodes[id]
            if unlocked(node,model,placed,spent,talentModel.entry(node,build)) then
                placed[id],pending[id] = rank,nil
                spent[node.tree] = spent[node.tree]+rank
                changed = true
            end
        end
        if not changed then return false end
    end
    return true
end

--- Return an adjusted build with the requested rank change if it remains valid.
---@param model table Client-derived class talent model.
---@param build table Talent build with ranks and choices.
---@param id number Talent node identifier whose rank should be changed.
---@param delta number Requested rank change or scroll delta.
---@return table|nil build Independent adjusted build, or nil if the allocation would be invalid.
function talentModel.adjust(model, build, id, delta)
    local candidate = talentModel.copy(build)
    local rank = (candidate.ranks[id] or 0)+delta
    candidate.ranks[id] = rank ~= 0 and rank or nil
    if talentModel.valid(model,candidate) then return candidate end
end

--- Read the player's current talent build into a separate planner record, without applying changes.
---@param model table Client-derived class talent model.
---@return table|nil build Current live talent build, or nil when capture fails.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function talentModel.capture(model)
    local build = talentModel.blank()
    if not model or build.class ~= model.class then return end
    --- Read the live ranks and choices for the modeled talent nodes.
    ---@return table|nil build Captured ranks and choices for the modeled talent configuration, or nil.
    local function read()
        local spec = C_SpecializationInfo
        local config = assert(spec.GetCombatConfigIDForSpecGroup(spec.GetActiveSpecGroup() or 1))
        if C_Traits.ConfigHasStagedChanges and C_Traits.ConfigHasStagedChanges(config) then return end
        local info = assert(C_Traits.GetConfigInfo(config))
        local found = false
        for unusedIndex, id in ipairs(info.treeIDs) do if id == model.id then found = true end end
        if not found then return end
        for unusedIndex, id in ipairs(assert(C_Traits.GetTreeNodes(model.id))) do
            local nodeInfo = assert(C_Traits.GetNodeInfo(config,id))
            if (assert(nodeInfo.ranksPurchased)) > 0 then
                if not model.nodes[id] then return end
                build.ranks[id] = nodeInfo.ranksPurchased
                if nodeInfo.activeEntry then build.choices[id] = nodeInfo.activeEntry.entryID end
            end
        end
        if talentModel.valid(model,build) then return build end
    end
    local operationSucceeded, result = pcall(read)
    if operationSucceeded then return result end
end
