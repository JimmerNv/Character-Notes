local _, CN = ...

-- Diagnostic records are metadata only. Never accept note titles, note bodies,
-- player names, chat messages or arbitrary UI labels as event details.
local MAX_EVENTS, MAX_ERRORS = 3000, 20
local DAY, WINDOW = 86400, 300
local allowed = {
    NOTE_SAVED=true, NOTE_DELETED=true, PUNK_TOGGLED=true,
    TAGS_ASSIGNED=true, TAG_CREATED=true, TAG_UPDATED=true, TAG_DELETED=true,
    POINT_ADDED=true, POINT_REMOVED=true, CHOICE_CHANGED=true,
    TALENT_ACTION_BLOCKED=true, TALENTS_RESET=true, CLASS_SELECTED=true,
    UI_BUTTON_CLICKED=true, ADDON_INITIALIZED=true,
    FUNCTION_CALL=true, FUNCTION_RETURN=true, FUNCTION_FAIL=true,
}

local function now()
    if type(time) == 'function' then
        local ok, value = pcall(time)
        if ok and type(value) == 'number' then return math.floor(value) end
    end
    return 0
end

local function uuid()
    -- Pseudorandom support ID, not a security credential. Not based on
    -- character/account names, notes, BattleTag or any other identifier.
    local result = {}
    for i=1,16 do result[i] = math.random(0,255) end
    result[7] = (result[7] % 16) + 64 -- RFC 4122 v4
    result[9] = (result[9] % 64) + 128
    local hex = {}
    for i=1,16 do hex[i] = string.format('%02x', result[i]) end
    return table.concat(hex, '', 1, 4) .. '-' .. table.concat(hex, '', 5, 6) .. '-' ..
        table.concat(hex, '', 7, 8) .. '-' .. table.concat(hex, '', 9, 10) .. '-' ..
        table.concat(hex, '', 11, 16)
end

local function prune(log, cutoff, limit)
    if type(log) ~= 'table' then return {} end
    local kept = {}
    for _, row in ipairs(log) do
        if type(row) == 'table' and type(row.at) == 'number' and row.at >= cutoff and
            row.at <= now() + 60 and type(row.event) == 'string' then
            kept[#kept + 1] = row
        end
    end
    while #kept > limit do table.remove(kept, 1) end
    return kept
end

function CN:InitializeSupportLog()
    local d = self.db
    if not d then return end
    if type(d.supportId) ~= 'string' or not d.supportId:match('^[a-f0-9]+%-[a-f0-9]+%-[a-f0-9]+%-[a-f0-9]+%-[a-f0-9]+$') or #d.supportId ~= 36 then
        d.supportId = uuid()
    end
    d.diagnosticLog = prune(d.diagnosticLog, now() - DAY, MAX_EVENTS)
    if type(d.diagnosticErrors) ~= 'table' then d.diagnosticErrors = {} end
    while #d.diagnosticErrors > MAX_ERRORS do table.remove(d.diagnosticErrors, 1) end
end

function CN:LogEvent(event, details)
    if not self.db or not allowed[event] then return end
    local maxLength = (event=='FUNCTION_CALL' or event=='FUNCTION_RETURN' or event=='FUNCTION_FAIL') and 320 or 120
    if type(details) ~= 'string' or #details > maxLength or details:find('[\r\n|]') then details = '' end
    -- Only generated, safe fields are passed by internal call sites.
    local log = self.db.diagnosticLog
    if type(log) ~= 'table' then return end
    log[#log + 1] = {at=now(), event=event, detail=details}
    if #log > MAX_EVENTS or (#log > 1 and log[1].at < now() - DAY) then
        self.db.diagnosticLog = prune(log, now() - DAY, MAX_EVENTS)
    end
end

-- Explicit, bounded call tracing. Never dump a Lua argument table or a user string:
-- notes, player names, talent-build labels and chat text may be in those values.
local traceMethods = {
    ['CN.ShowTalentPlanner']=true, ['CN.ShowNoteBuilds']=true,
    ['CN.Store']=true, ['CN.Delete']=true, ['CN.TogglePunk']=true,
    ['CN.SaveGeneralNote']=true, ['CN.SetEntryTags']=true,
    ['CN.CreateTag']=true, ['CN.UpdateTag']=true, ['CN.DeleteTag']=true,
    ['Planner.Refresh']=true, ['Planner.AcceptBuild']=true,
    ['Planner.TransferWindow']=true, ['Planner.TransferConfirm']=true,
    ['P.model']=true, ['P.readModel']=true, ['P.readLive']=true,
    ['P.planTransfer']=true, ['P.previewTransfer']=true,
    ['P.applyTransfer']=true, ['P.capture']=true,
    ['C_ClassTalents.InitializeViewLoadout']=true,
    ['C_ClassTalents.GetTraitTreeForSpec']=true,
    ['C_Traits.GetConfigInfo']=true, ['C_Traits.GetTreeNodes']=true,
    ['C_Traits.GetNodeInfo']=true, ['C_Traits.GetTreeCurrencyInfo']=true,
    ['C_Traits.ConfigHasStagedChanges']=true,
    ['C_Traits.PurchaseRank']=true, ['C_Traits.SetSelection']=true,
    ['C_Traits.RollbackConfig']=true,
    ['C_SpecializationInfo.GetActiveSpecGroup']=true,
    ['C_SpecializationInfo.GetCombatConfigIDForSpecGroup']=true,
}
local traceNumbers = {
    spec=true, config=true, tree=true, node=true, entry=true, rank=true,
    previous=true, expected=true, actual=true, group=true,
    nodes=true, points=true, available=true, steps=true, remaining=true,
    retained=true, wanted=true, total=true, cap=true, maxLevel=true,
    buildNodes=true, index=true, noteBytes=true, titleBytes=true,
    tags=true, builds=true, frameSize=true,
}
local traceBools = {
    fromNote=true, noteOpen=true, viewerOpen=true, cacheHit=true,
    modelReady=true, success=true, pending=true, selected=true,
    staged=true, active=true, confirm=true, isChoice=true,
    nameRedacted=true, textRedacted=true, punk=true,
    showTooltip=true, showChat=true, showFrames=true,
    hasIcon=true, created=true, changed=true,
}
local traceClasses = {
    WARRIOR=true, PALADIN=true, HUNTER=true, ROGUE=true, PRIEST=true,
    SHAMAN=true, MAGE=true, WARLOCK=true, DRUID=true,
}
local traceWords = {
    note=true, direct=true, saved=true, live=true, preview=true,
    cached=true, view=true, ready=true, empty=true, staged=true,
    invalid=true, api=true, combat=true, class=true, choice=true,
    currency=true, unknown=true, conflict=true, nothing=true,
    changed=true, rejected=true, unverified=true, success=true,
    failed=true, blocked=true, opened=true, loaded=true,
    missing=true, pending=true, unavailable=true, confirmed=true,
    attempted=true, skipped=true, true_value=true,
    no_model=true, active_config=true, view_config=true,
    selected=true, deferred=true,
}

-- phase: CALL, RETURN or FAIL. All keys and string values use fixed allowlists.
function CN:LogFunction(method, phase, params)
    if not self.db or not traceMethods[method] then return end
    local events = {CALL='FUNCTION_CALL', RETURN='FUNCTION_RETURN', FAIL='FUNCTION_FAIL'}
    local event = events[phase]
    if not event then return end
    local fields = {}
    if type(params) == 'table' then
        local keys = {}
        for key in pairs(params) do
            if traceNumbers[key] or traceBools[key] or key == 'class' or
                key == 'reason' or key == 'source' or key == 'result' then
                keys[#keys+1] = key
            end
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local value = params[key]
            local safe = false
            if self.IsSecret then
                local ok, secret = pcall(self.IsSecret, self, value)
                safe = ok and not secret
            else safe = true end
            if safe then
                if traceNumbers[key] and type(value)=='number' and value >= 0 and value < 1000000000 and value%1 == 0 then
                    fields[#fields+1] = key .. '=' .. tostring(value)
                elseif traceBools[key] and type(value)=='boolean' then
                    fields[#fields+1] = key .. '=' .. tostring(value)
                elseif key=='class' and traceClasses[value] then
                    fields[#fields+1] = key .. '=' .. value
                elseif (key=='reason' or key=='source' or key=='result') and traceWords[value] then
                    fields[#fields+1] = key .. '=' .. value
                end
            end
        end
    end
    -- Keep old LogEvent callers untouched. The log still expires after 24 hours.
    self:LogEvent(event, method .. '(' .. table.concat(fields, ', ') .. ')')
end

function CN:GetDiagnosticLog()
    if not self.db then return {} end
    self.db.diagnosticLog = prune(self.db.diagnosticLog, now() - DAY, MAX_EVENTS)
    return self.db.diagnosticLog
end

function CN:ClearDiagnosticLog()
    if not self.db then return end
    self.db.diagnosticLog = {}
    self.db.diagnosticErrors = {}
end

local function recent(self, stamp)
    local rows = {}
    for _, row in ipairs(self:GetDiagnosticLog()) do
        if row.at >= stamp - WINDOW and row.at <= stamp then
            rows[#rows + 1] = {at=row.at, event=row.event, detail=row.detail}
        end
    end
    return rows
end

function CN:RecordDiagnosticError(source, message)
    if not self.db or type(source) ~= 'string' or type(message) ~= 'string' then return end
    local stamp = now()
    -- No locals or user content are introspected. Error text may nonetheless
    -- contain sensitive data supplied by other code: review before publishing.
    local normalized = message:sub(1, 2000)
    local signature = source .. ':' .. normalized:sub(1, 300)
    local errors = self.db.diagnosticErrors
    if type(errors) ~= 'table' then errors = {}; self.db.diagnosticErrors = errors end
    for _, row in ipairs(errors) do
        if row.signature == signature then
            row.lastAt = stamp
            row.count = (tonumber(row.count) or 1) + 1
            row.context = recent(self, stamp)
            return
        end
    end
    errors[#errors + 1] = {
        at=stamp, lastAt=stamp, count=1, source=source, signature=signature,
        message=normalized, context=recent(self, stamp),
        supportId=self.db.supportId,
    }
    while #errors > MAX_ERRORS do table.remove(errors, 1) end
end

function CN:InstallErrorCapture()
    if self._diagnosticHandler or type(geterrorhandler) ~= 'function' or type(seterrorhandler) ~= 'function' then return end
    local previous = geterrorhandler()
    if type(previous) ~= 'function' then return end
    local function handler(message)
        -- Keep other addons' errors out of our SavedVariables.
        if type(message) == 'string' and (message:find('CharNotes/', 1, true) or
                message:find('ElvUI_CharNotes', 1, true)) then
            pcall(CN.RecordDiagnosticError, CN, 'LUA_ERROR', message)
        end
        return previous(message)
    end
    local ok = pcall(seterrorhandler, handler)
    if ok then self._diagnosticHandler = handler end
end

function CN:FormatDiagnosticContext(rows)
    local formatted = {}
    for _, row in ipairs(rows or {}) do
        if type(row) == 'table' then
            local when = type(date) == 'function' and date('%Y-%m-%d %H:%M:%S', row.at) or tostring(row.at)
            formatted[#formatted + 1] = when .. ' | ' .. tostring(row.event) .. ' | ' .. tostring(row.detail or '')
        end
    end
    return table.concat(formatted, '\n')
end

-- Prepares a support-ready technical section; no notes, chats or talent builds.
-- It is NOT sent automatically. Review error text before publication.
function CN:GetDiagnosticErrorReport(index)
    local errorRow = self.db and self.db.diagnosticErrors and self.db.diagnosticErrors[index]
    if type(errorRow) ~= 'table' then return nil end
    local lines = {
        'Addon: Character Notes',
        'Addon version: ' .. tostring(self.VERSION),
        'Support ID: ' .. tostring(self.db.supportId or ''),
        'First occurrence: ' .. tostring(errorRow.at),
        'Last occurrence: ' .. tostring(errorRow.lastAt),
        'Occurrences: ' .. tostring(errorRow.count),
        'Source: ' .. tostring(errorRow.source),
        'Error/stack: ' .. tostring(errorRow.message),
        'Events from five minutes before the latest occurrence:',
        self:FormatDiagnosticContext(errorRow.context),
    }
    if type(GetBuildInfo) == 'function' then
        local ok, version, build = pcall(GetBuildInfo)
        if ok and not self:IsSecret(version) and not self:IsSecret(build) then
            lines[#lines + 1] = 'WoW version/build: ' .. tostring(version) .. ' / ' .. tostring(build)
        end
    end
    if type(GetLocale) == 'function' then
        local ok, locale = pcall(GetLocale)
        if ok and not self:IsSecret(locale) then lines[#lines + 1] = 'Locale: ' .. tostring(locale) end
    end
    return table.concat(lines, '\n')
end
