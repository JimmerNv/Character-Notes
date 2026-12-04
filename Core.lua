local ADDON, CN = ...
local translations = CN.L
_G.ElvUI_CharNotes = CN
CN.ADDON = ADDON
CN.VERSION = '1.13.20'
CN.COLOR = '|cffff9855'
CN.RESET = '|r'
CN.db = nil
CN.seen = {}
CN.initialized = false

--- Remove leading and trailing whitespace without changing internal spacing.
---@param inputText string Text to process.
---@return string trimmedText Text with surrounding whitespace removed.
local function trim(inputText)
    return (inputText:gsub('^%s+', ''):gsub('%s+$', ''))
end

--- Write a prefixed CharNotes message to the default chat frame, falling back to Lua print.
---@param inputText string Text to process.
function CN:Print(inputText)
    local message = self.COLOR .. '[CharNotes]|r ' .. tostring(inputText)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage(message) else print(message) end
end

--- Read the local realm name and remove spaces from its realm identifier.
---@return string realmName Realm identifier without spaces.
---@return number replacements Number of removed whitespace groups returned by Lua gsub.
function CN:LocalRealm()
    local realmName = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ''
    return tostring(realmName):gsub('%s+', '')
end

--- Validate a character name and produce a case-insensitive storage key and a display label. Reject empty, oversized and control-character-containing input; supply the local realm when omitted.
---@param name string Raw character name, optionally containing a realm suffix.
---@return string|nil normalizedKey Lowercase storage key, or nil for invalid input.
---@return string|nil displayName Normalized display name when valid.
function CN:Normalize(name)
    if type(name) ~= 'string' then return nil end
    name = trim(name):gsub('^%[', ''):gsub('%]$', '')
    if name == '' or #name > 128 or name:find('[\r\n\t|]') then return nil end
    local char, realm = name:match('^([^%-]+)%-(.+)$')
    if not char then char, realm = name, self:LocalRealm() end
    if not char or char == '' then return nil end
    realm = (realm or ''):gsub('%s+', '')
    local label = char .. (realm ~= '' and '-' .. realm or '')
    return label:lower(), label
end

-- WoW Forever can return restricted/secret unit tokens and names. Addon
-- code must NOT inspect those values; skip the affected unit instead.
-- issecretvalue / canaccessvalue are the official visibility checks.
--- Determine whether the client restricts access to a value. Never try to reveal protected data.
---@param value any Value supplied by the caller.
---@return boolean restricted Whether access to the value is restricted by the client.
function CN:IsSecret(value)
    if type(issecretvalue) == 'function' then return issecretvalue(value) end
    if type(canaccessvalue) == 'function' then return not canaccessvalue(value) end
    -- Older client builds don't support secret values; pcall fallbacks below
    -- still prevent an unexpected API error from propagating into WoW.
    return false
end

--- Resolve a readable player unit to its normalized identity. Reject missing, non-player or restricted units before inspecting their names.
---@param self table Object whose state this operation uses.
---@param unit string Client unit token.
---@return string|nil normalizedKey Normalized player key, or nil if unavailable.
---@return string|nil displayName Display name when resolved.
local function readUnit(self, unit)
    -- Keep secret values out of UnitExists and out of string comparisons.
    if self:IsSecret(unit) then return nil end
    if type(unit) ~= 'string' or unit == '' then return nil end
    if not UnitExists or not UnitIsPlayer then return nil end

    local exists = UnitExists(unit)
    if self:IsSecret(exists) or not exists then return nil end
    local player = UnitIsPlayer(unit)
    if self:IsSecret(player) or not player then return nil end

    local name, realm
    if UnitFullName then
        name, realm = UnitFullName(unit)
        if self:IsSecret(name) or self:IsSecret(realm) then return nil end
    end
    if not name or name == '' then
        if not UnitName then return nil end
        name, realm = UnitName(unit)
        if self:IsSecret(name) or self:IsSecret(realm) then return nil end
    end
    if type(name) ~= 'string' or name == '' then return nil end
    if realm and type(realm) == 'string' and realm ~= '' then
        return self:Normalize(name .. '-' .. realm)
    end
    return self:Normalize(name)
end

--- Resolve a player unit using the guarded unit reader. Contain client API failures and return nil when a safe identity is unavailable.
---@param unit string Client unit token.
---@return string|nil normalizedKey Normalized player key, or nil if unavailable.
---@return string|nil displayName Display name for a readable player.
function CN:FromUnit(unit)
    -- Defensive fallback for client variants returning a rejected secret
    -- argument before we can inspect it. Never attempt to reveal the secret.
    -- pcall is only for containment, not for bypassing Blizzard restrictions.
    local operationSucceeded, key, label = pcall(readUnit, self, unit)
    if operationSucceeded then return key, label end
    return nil
end

--- Initialize and migrate account-wide SavedVariables, supplying missing collections and configuration without replacing existing user data.
---@return table database Initialized account-wide SavedVariables table.
function CN:EnsureDB()
    if type(ElvUICharNotesDB) ~= 'table' then ElvUICharNotesDB = {} end
    local database = ElvUICharNotesDB
    self.db = database
    if type(database.generalNotes) ~= 'table' then database.generalNotes = {} end
    if type(database.talentTemplates) ~= 'table' then database.talentTemplates = {} end
    if type(database.entries) ~= 'table' then database.entries = {} end
    if type(database.tags) ~= 'table' then database.tags = {} end
    if type(database.ignored) ~= 'table' then database.ignored = {} end
    if type(database.trusted) ~= 'table' then database.trusted = {} end
    if type(database.inbox) ~= 'table' then database.inbox = {} end
    if type(database.generalInbox) ~= 'table' then database.generalInbox = {} end
    if type(database.config) ~= 'table' then database.config = {} end
    local configuration = database.config
    if not self.LANGUAGE_LABEL_KEYS[configuration.language] then configuration.language = 'client' end
    if type(configuration.sound) ~= 'boolean' then configuration.sound = true end
    if type(configuration.soundChoice) ~= 'string' then configuration.soundChoice = 'RAID_WARNING' end
    if type(configuration.popup) ~= 'boolean' then configuration.popup = true end
    if type(configuration.border) ~= 'boolean' then configuration.border = true end
    if type(configuration.tooltip) ~= 'boolean' then configuration.tooltip = true end
    if type(configuration.alertAnyNote) ~= 'boolean' then configuration.alertAnyNote = false end
    -- Earlier versions could not distinguish their default of false from an
    -- explicit opt-out. Enable the new menu once and retain later choices.
    if configuration.menuDefaultEnabled130 ~= true or type(configuration.contextMenus) ~= 'boolean' then
        configuration.contextMenus = true
        configuration.menuDefaultEnabled130 = true
    end
    if type(database.node) ~= 'string' or database.node == '' then
        database.node = tostring(time()) .. '-' .. tostring(math.random(10000, 99999))
    end
    if self.InitializeSupportLog then self:InitializeSupportLog() end
    self:SanitizeTagDefinitions()
    -- Migrate an unfinished pre-release that used the accidental "pink" name.
    for unusedIndex, characterEntry in pairs(database.entries) do
        if type(characterEntry) == 'table' then
            if characterEntry.punk == nil then characterEntry.punk = (characterEntry.pink == true) end
            characterEntry.pink = nil
            characterEntry.tags = self:NormalizeTagIds(characterEntry.tags)
        end
    end
    database.schema = 4
    return database
end

--- Retrieve a non-deleted character note by normalized player name.
---@param name string Name used to resolve the requested record or UI object.
---@return table|nil entry Non-deleted note record, or nil when no active record exists.
function CN:Get(name)
    local key = self:Normalize(name)
    if not key or not self.db then return nil end
    local characterEntry = self.db.entries[key]
    return type(characterEntry) == 'table' and not characterEntry.deleted and characterEntry or nil
end

-- Chat events and WIM sometimes omit the sender's realm even when a note was
-- saved under Name-Realm. Exact names are always preferred. Only for a name
-- without an explicit realm do we try a realm-independent lookup, and only
-- if exactly one active entry has that character name. This must NEVER turn
-- an explicit cross-realm identity into a tag for a different player.
-- No names are copied into diagnostic counters or support logs.
--- Resolve a chat sender against stored notes. Prefer exact matches, then supported name aliases; reject deleted or ambiguous matches rather than guessing.
---@param name string Name used to resolve the requested record or UI object.
---@return table|nil entry Matching non-deleted note, or nil.
---@return string matchType Lookup outcome, including exact, space-as-realm, realm-omitted, missing or ambiguous.
function CN:FindEntryForChatName(name)
    if self:IsSecret(name) or type(name) ~= 'string' then return nil, 'invalid' end
    local key = self:Normalize(name)
    local entries = self.db and self.db.entries
    if not key or type(entries) ~= 'table' then return nil, 'invalid' end
    local exact = entries[key]
    if type(exact) == 'table' then
        if not exact.deleted then return exact, 'exact' end
        return nil, 'deleted'
    end
    local rawName = trim(name)
    -- WoW Forever displays some Name-Realm identities with a space in
    -- the chat hyperlink, e.g. "Arthemo Arcus", while their tooltip / saved
    -- note uses "Arthemo-Arcus". Do not rewrite any SavedVariables keys.
    -- An exact match above wins; only use this alternative if it is itself
    -- present as an active entry. Never rewrite an explicit hyphenated realm.
    if not rawName:find('-', 1, true) then
        local first, second = rawName:match('^(%S+)%s+(%S+)$')
        if first and second then
            local aliasKey = self:Normalize(first .. '-' .. second)
            local alias = aliasKey and entries[aliasKey]
            if type(alias) == 'table' and not alias.deleted then
                return alias, 'space-as-realm'
            end
        end
    end
    -- A supplied realm is authoritative: do not guess across realms.
    if rawName:find('-', 1, true) then return nil, 'missing' end
    local wanted = rawName:lower()
    local candidate
    for storedKey, entry in pairs(entries) do
        if type(storedKey) == 'string' and type(entry) == 'table' and not entry.deleted then
            -- Use the normalized SavedVariables key, not the display name.
            local character = storedKey:match('^(.-)%-')
            if character == wanted then
                if candidate then return nil, 'ambiguous' end
                candidate = entry
            end
        end
    end
    if candidate then return candidate, 'realm-omitted' end
    return nil, 'missing'
end

--- Validate and save a character note, preserving existing tags when omitted. Update its revision and notify dependent displays and synchronization.
---@param name string Character name, optionally including a realm.
---@param note string Player note text.
---@param punk boolean Requested PUNK flag.
---@param tags table|nil Optional assigned tag IDs; nil preserves the prior assignments.
---@return boolean success Whether the note was stored.
---@return string|nil errorMessage Localized validation failure, if any.
--- Side effects: updates the applicable SavedVariables state.
function CN:Store(name, note, punk, tags)
    if self.LogFunction then self:LogFunction('CN.Store','CALL',
        {nameRedacted=true,textRedacted=true,noteBytes=type(note)=='string' and #note or 0,
        punk=not not punk,tags=type(tags)=='table' and #tags or 0}) end
    local key, label = self:Normalize(name)
    if not key then return false, translations.INVALID_CHARACTER end
    if type(note) ~= 'string' then note = '' end
    note = trim(note)
    if #note > 1200 then return false, translations.NOTE_TOO_LONG end
    local previousEntry = self.db.entries[key]
    if tags == nil and previousEntry then tags = previousEntry.tags end
    self.db.entries[key] = {
        name = label, note = note, punk = not not punk,
        tags = self:NormalizeTagIds(tags),
        updated = math.max(time(), (previousEntry and tonumber(previousEntry.updated) or 0) + 1),
        writer = self.db.node, deleted = false,
    }
    if self.LogEvent then self:LogEvent('NOTE_SAVED', 'character') end
    self:Changed(key)
    if self.LogFunction then self:LogFunction('CN.Store','RETURN',{success=true,punk=not not punk}) end
    return true
end

--- Replace a character note with a revisioned deletion marker so synchronization does not restore stale data.
---@param name string Name used to resolve the requested record or UI object.
---@return boolean deleted True when the deletion marker was written; false for an invalid identity.
--- Side effects: updates the applicable SavedVariables state.
function CN:Delete(name)
    if self.LogFunction then self:LogFunction('CN.Delete','CALL',{nameRedacted=true}) end
    local key, label = self:Normalize(name)
    if not key then return false end
    local previousEntry = self.db.entries[key]
    self.db.entries[key] = {
        name = label, note = '', punk = false, deleted = true,
        updated = math.max(time(), (previousEntry and tonumber(previousEntry.updated) or 0) + 1),
        writer = self.db.node,
    }
    if self.LogEvent then self:LogEvent('NOTE_DELETED', 'character') end
    self:Changed(key)
    if self.LogFunction then self:LogFunction('CN.Delete','RETURN',{success=true}) end
    return true
end

--- Toggle the player's PUNK flag while preserving the note and tags; report the change to the user.
---@param name string Name used to resolve the requested record or UI object.
---@return boolean success Whether the flag was updated.
---@return string|nil errorMessage Failure reason when available.
function CN:TogglePunk(name)
    if self.LogFunction then self:LogFunction('CN.TogglePunk','CALL',{nameRedacted=true}) end
    local previousEntry = self:Get(name)
    local newValue = not (previousEntry and previousEntry.punk)
    local operationSucceeded, errorMessage = self:Store(name, previousEntry and previousEntry.note or '', newValue, previousEntry and previousEntry.tags)
    if operationSucceeded and self.LogEvent then self:LogEvent('PUNK_TOGGLED', newValue and 'enabled' or 'disabled') end
    if operationSucceeded then self:Print((newValue and translations.PUNK_MARKED or translations.PUNK_UNMARKED):format(previousEntry and previousEntry.name or name)) end
    if self.LogFunction then self:LogFunction('CN.TogglePunk',operationSucceeded and 'RETURN' or 'FAIL',
        {success=operationSucceeded,punk=newValue}) end
    return operationSucceeded, errorMessage
end

--- Read the number of ignored players using the supported modern or legacy friend-list API.
---@return number|nil count Number of ignored players, or nil when neither API is usable.
local function ignoreCount()
    local api = C_FriendList and C_FriendList.GetNumIgnores
    if type(api) == 'function' then
        local operationSucceeded, count = pcall(api)
        if operationSucceeded and type(count) == 'number' then return count end
    end
    if type(GetNumIgnores) == 'function' then
        local operationSucceeded, count = pcall(GetNumIgnores)
        if operationSucceeded and type(count) == 'number' then return count end
    end
end

--- Read the ignored player name at a given list index, tolerating alternative client API result shapes.
---@param index number Index of the selected list entry.
---@return string|nil name Readable ignored character name, or nil when unavailable.
local function ignoreNameAt(index)
    local api = C_FriendList and C_FriendList.GetIgnoreName
    if type(api) == 'function' then
        local operationSucceeded, name = pcall(api, index)
        if operationSucceeded and type(name) == 'string' then return name end
    end
    api = C_FriendList and C_FriendList.GetIgnoreInfo
    if type(api) == 'function' then
        local operationSucceeded, info = pcall(api, index)
        if operationSucceeded then
            if type(info) == 'string' then return info end
            if type(info) == 'table' then return info.name or info.fullName or info.accountName end
        end
    end
    if type(GetIgnoreName) == 'function' then
        local operationSucceeded, name = pcall(GetIgnoreName, index)
        if operationSucceeded and type(name) == 'string' then return name end
    end
end

--- Resolve a character against the client ignore list and cached normalized identities.
---@param name string Name used to resolve the requested record or UI object.
---@return string|nil ignoredName Client or cached ignore-list name matching the requested identity.
--- Side effects: updates the applicable SavedVariables state.
function CN:FindIgnoredName(name)
    local key = self:Normalize(name)
    if not key then return nil end
    local count = ignoreCount()
    if count ~= nil then
        for index = 1, count do
            local ignoredName = ignoreNameAt(index)
            local ignoredKey = ignoredName and self:Normalize(ignoredName)
            if ignoredKey == key then
                self.db.ignored[key] = ignoredName
                return ignoredName
            end
        end
        self.db.ignored[key] = nil
        return nil
    end
    return self.db and self.db.ignored[key] or nil
end

--- Test whether the given character is present in the ignore list.
---@param name string Name used to resolve the requested record or UI object.
---@return boolean ignored Whether the character is present in the ignore list.
function CN:IsPlayerIgnored(name)
    return self:FindIgnoredName(name) ~= nil
end

--- Rebuild the local ignore-name cache from readable client ignore-list entries.
--- Side effects: updates the applicable SavedVariables state.
function CN:RefreshIgnoreCache()
    if not self.db then return end
    local count = ignoreCount()
    if count == nil then return end
    local nextIgnored = {}
    for index = 1, count do
        local name = ignoreNameAt(index)
        if name then
            local key, label = self:Normalize(name)
            if key then nextIgnored[key] = label end
        end
    end
    self.db.ignored = nextIgnored
end

--- Refresh dependent UI elements to reflect the current ignore state.
function CN:UpdateIgnoreUI()
    if not self.ignoreCheck or not self.nameEdit then return end
    local name = self.nameEdit:GetText()
    self.ignoreCheck:SetChecked(name ~= '' and self:IsPlayerIgnored(name) or false)
end

--- Request adding or removing a character through the available client ignore API and contain API errors.
---@param name string Name used to resolve the requested record or UI object.
---@param ignored boolean Requested ignore state.
---@return boolean success Whether the selected ignore API accepted the request.
local function changeIgnore(name, ignored)
    local api
    if ignored then
        api = C_FriendList and C_FriendList.AddIgnore or _G.AddIgnore
    else
        api = C_FriendList and C_FriendList.DelIgnore or _G.DelIgnore
    end
    if type(api) ~= 'function' then return false end
    local operationSucceeded, result = pcall(api, name)
    return operationSucceeded and result ~= false
end

--- Validate the character, update the ignore state only when needed, and refresh the cache and UI. Optionally suppress user-facing feedback.
---@param name string Name used to resolve the requested record or UI object.
---@param ignored boolean Requested ignore state.
---@param silent boolean|nil Whether user-facing feedback should be suppressed.
---@return boolean success Whether the operation succeeded.
---@return boolean|string changedOrError Whether the state changed, or a localized failure message.
--- Side effects: updates the applicable SavedVariables state.
function CN:SetPlayerIgnored(name, ignored, silent)
    local key, label = self:Normalize(name)
    if not key then return false, translations.INVALID_CHARACTER end
    ignored = not not ignored
    local listedName = self:FindIgnoredName(label)
    if ignored == (listedName ~= nil) then return true, false end
    if not changeIgnore(listedName or label, ignored) then
        if not silent then self:Print(translations.IGNORE_UNAVAILABLE) end
        return false, translations.IGNORE_UNAVAILABLE
    end
    if ignored then self.db.ignored[key] = label else self.db.ignored[key] = nil end
    if not silent then
        self:Print((ignored and translations.IGNORE_ADDED or translations.IGNORE_REMOVED):format(label))
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(.4,
            --- Execute the registered callback by refresh ignore cache, update ignore ui, refresh list.
            function()
            CN:RefreshIgnoreCache()
            CN:UpdateIgnoreUI()
            if CN.RefreshList then CN:RefreshList() end
        end)
    end
    return true, true
end

--- Invert the current ignore state of the given character.
---@param name string Name used to resolve the requested record or UI object.
---@return boolean success Whether the ignore-state operation succeeded.
---@return boolean|string changedOrError Whether the state changed, or a localized error.
function CN:ToggleIgnore(name)
    local ignored = not self:IsPlayerIgnored(name)
    local operationSucceeded, errorMessage = self:SetPlayerIgnored(name, ignored)
    if operationSucceeded and ignored and not self:Get(name) then self:Store(name, '', false, {}) end
    return operationSucceeded, errorMessage
end

--- Refresh dependent lists, visual markers, WIM titles and group state after a record changes.
---@param key string Changed record key; retained for callers, not inspected by this implementation.
function CN:Changed(key)
    if self.RefreshList then self:RefreshList() end
    if self.RefreshHighlights then self:RefreshHighlights() end
    if self.RefreshWIMWindows then self:RefreshWIMWindows() end
    -- Do not force re-alert the whole group after each data edit/sync.
    if self.CheckGroup then self:CheckGroup(false) end
end

--- Collect active notes matching the name, note text or tag search, sorted by PUNK status and then name.
---@param query string|nil Optional search text.
---@return table entries Matching active character records, sorted with PUNK entries first and then by name.
function CN:EntryList(query)
    local items = {}
    query = (query or ''):lower()
    for key, characterEntry in pairs(self.db.entries) do
        local tagMatch = false
        if query ~= '' and type(characterEntry) == 'table' then
            for unusedIndex, tag in ipairs(self:TagsForEntry(characterEntry)) do
                if tag.name:lower():find(query, 1, true) then tagMatch = true; break end
            end
        end
        if type(characterEntry) == 'table' and not characterEntry.deleted and
            (query == '' or key:find(query, 1, true) or (characterEntry.note or ''):lower():find(query, 1, true) or tagMatch) then
            items[#items + 1] = characterEntry
        end
    end
    table.sort(items,
        --- Compare two entries for the requested sort order.
        ---@param leftEntry table Left entry to compare.
        ---@param rightEntry table Right entry to compare.
        ---@return any result Result of the operation.
        function(leftEntry, rightEntry)
        if leftEntry.punk ~= rightEntry.punk then return leftEntry.punk end
        return (leftEntry.name or ''):lower() < (rightEntry.name or ''):lower()
    end)
    return items
end

CN.SOUNDS = {
    {key = 'RAID_WARNING', titleKey = 'SOUND_RAID_WARNING'},
    {key = 'ALARM_CLOCK_WARNING_1', titleKey = 'SOUND_ALARM_CLOCK'},
    {key = 'READY_CHECK', titleKey = 'SOUND_READY_CHECK'},
    {key = 'TELL_MESSAGE', titleKey = 'SOUND_MESSAGE'},
    {key = 'LEVEL_UP', titleKey = 'SOUND_LEVEL_UP', fallbackKey = 'UI_GARRISON_COMMAND_TABLE_FOLLOWER_LEVEL_UP'},
}

--- Resolve the configured alert sound to its catalog entry and index, defaulting to the first sound.
---@return table sound Selected sound catalog entry.
---@return number index Its position in the sound catalog.
function CN:SelectedSound()
    for index, sound in ipairs(self.SOUNDS) do
        if sound.key == self.db.config.soundChoice then return sound, index end
    end
    return self.SOUNDS[1], 1
end

--- Store the selected sound key and update dependent sound controls.
---@param key string Identifier used to select the corresponding record or option.
--- Side effects: updates the applicable SavedVariables state.
function CN:SetSoundChoice(key)
    self.db.config.soundChoice = key
    self:UpdateSoundUI()
    self:PlayAlertSound(true)
end

--- Advance the configured alert sound to the next available catalog entry.
function CN:CycleSound()
    local unusedValue, index = self:SelectedSound()
    self:SetSoundChoice(self.SOUNDS[(index % #self.SOUNDS) + 1].key)
end

--- Play the configured notification sound, optionally for an explicit preview.
---@param test boolean|nil Whether this is an explicit test or preview.
function CN:PlayAlertSound(test)
    if not test and not self.db.config.sound then return end
    local sound = self:SelectedSound()
    local id
    if SOUNDKIT then
        id = SOUNDKIT[sound.key] or (sound.fallbackKey and SOUNDKIT[sound.fallbackKey]) or SOUNDKIT.RAID_WARNING
    end
    if test and not id then self:Print(translations.NO_SOUND_KIT) end
    if id and PlaySound then pcall(PlaySound, id, 'Master') end
end

--- Validate and persist the requested language, update the language control and request a client UI reload if the locale changes.
---@param language string Requested language selection.
---@return boolean success True for an accepted language selection; false for an unsupported language.
--- Side effects: updates the applicable SavedVariables state.
function CN:SetLanguage(language)
    if not self.LANGUAGE_LABEL_KEYS[language] then
        self:Print(translations.LANGUAGE_USAGE)
        return false
    end
    self.db.config.language = language
    if self.UpdateLanguageUI then self:UpdateLanguageUI() end
    if self:ResolveLocale(language) ~= self.locale then
        local reload = (C_UI and C_UI.Reload) or ReloadUI
        if type(reload) == 'function' then
            local operationSucceeded, result = pcall(reload)
            if operationSucceeded and result ~= false then return true end
        end
        self:Print(translations.LANGUAGE_RELOAD_MANUAL)
    end
    return true
end

--- Update a configuration flag and propagate its effect to the relevant UI or visual integration.
---@param key string Identifier used to select the corresponding record or option.
---@param enabled boolean Whether the requested setting or display is enabled.
--- Side effects: updates the applicable SavedVariables state.
function CN:SetOption(key, enabled)
    self.db.config[key] = enabled
    if key == 'sound' then
        self:UpdateSoundUI()
    elseif key == 'border' then
        self:RefreshHighlights()
    elseif key == 'contextMenus' then
        local registered = self:RegisterMenus()
        if enabled then
            self:Print(registered and translations.MENUS_ENABLED or self.menuState)
        else
            self:Print(translations.MENUS_DISABLED)
        end
    end
    local check = self.optionChecks and self.optionChecks[key]
    if check then check:SetChecked(enabled) end
end

--- Present a group-entry warning for a marked character using the configured notification options.
---@param name string Name used to resolve the requested record or UI object.
---@param note string Player note text.
function CN:Alert(name, note)
    if self.db.config.popup and self.ShowAlert then self:ShowAlert(name, note) end
    local reason = note ~= '' and translations.GROUP_REASON:format(note:sub(1, 180):gsub('|', '||')) or translations.MARKED_PLAYER
    self:Print(translations.GROUP_WARNING:format(name, reason))
    self:PlayAlertSound(false)
end

--- Inspect readable group member identities and alert once for newly encountered matching players.
function CN:CheckGroup()
    if not self.db then return end
    local now, units = {}, {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do units[#units + 1] = 'raid' .. i end
    elseif IsInGroup and IsInGroup() then
        local partyMemberCount = GetNumSubgroupMembers and GetNumSubgroupMembers() or
            (GetNumPartyMembers and GetNumPartyMembers()) or 0
        for i = 1, partyMemberCount do units[#units + 1] = 'party' .. i end
    end
    for unusedIndex, unit in ipairs(units) do
        local key, full = self:FromUnit(unit)
        if key then
            -- UnitIsUnit may also produce secrets/restricted-call errors.
            local operationSucceeded, isSelf = pcall(
                --- Run the guarded client operation.
                ---@return any result Result of the operation or nil when unavailable.
                function()
                if not UnitIsUnit then return false end
                local value = UnitIsUnit(unit, 'player')
                if self:IsSecret(value) then return nil end
                return value and true or false
            end)
            -- If identity access is restricted, skip this player entirely.
            if operationSucceeded and isSelf == false then
                now[key] = true
                local characterEntry = self.db.entries[key]
                if characterEntry and not characterEntry.deleted and (characterEntry.punk or self.db.config.alertAnyNote) and not self.seen[key] then
                    self:Alert(characterEntry.name or full, characterEntry.note or '')
                end
            end
        end
    end
    self.seen = now
end

--- Check that a name is a nonempty string and is not restricted by the client.
---@param self table Object whose state this operation uses.
---@param value any Value supplied by the caller.
---@return boolean readable Whether the supplied value is a nonempty, unrestricted string.
local function isReadableName(self, value)
    return not self:IsSecret(value) and type(value) == 'string' and value ~= ''
end

--- Resolve a context-menu target from readable menu data or owner unit information without inspecting restricted values.
---@param self table Object whose state this operation uses.
---@param data any Input data to validate or interpret.
---@param owner table|nil Owner of the menu or UI context.
---@return string|nil name Resolved character display name or nil for an unsupported context.
local function resolveContextSafe(self, data, owner)
    if self:IsSecret(data) then return nil end
    if type(data) == 'table' then
        local unusedValue, label = self:FromUnit(data.unit)
        if label then return label end

        -- Blizzard separates Name-Realm into name and surname on UnitPopup.
        local name = data.name
        if not isReadableName(self, name) then name = data.playerName end
        if isReadableName(self, name) then
            if not name:find('-', 1, true) then
                local realm = data.surname
                if self:IsSecret(realm) then return nil end
                if not isReadableName(self, realm) then realm = data.realm end
                if self:IsSecret(realm) then return nil end
                if isReadableName(self, realm) then name = name .. '-' .. realm end
            end
            local unusedValue, normalized = self:Normalize(name)
            if normalized then return normalized end
        end

        -- A menu's explicit unit outranks the owner's unit or the current target.
        if self:IsSecret(data.unit) or data.unit ~= nil then return nil end
    end
    if not self:IsSecret(owner) and owner then
        local unit = owner.unit
        if self:IsSecret(unit) then return nil end
        if unit == nil and owner.GetAttribute then
            unit = owner:GetAttribute('unit')
        end
        local unusedValue, label = self:FromUnit(unit)
        return label
    end
end

--- Safely obtain the character identity for a context menu; return nil if resolution fails.
---@param data any Input data to validate or interpret.
---@param owner table|nil Owner of the menu or UI context.
---@return string|nil name Safely resolved character display name, or nil.
function CN:ResolveContext(data, owner)
    local operationSucceeded, label = pcall(resolveContextSafe, self, data, owner)
    if operationSucceeded then return label end
    return nil
end

-- Targeted in-game check without writing player identities or notes to the
-- diagnostic log. Useful when one player's icon renders but another does not.
--- Print diagnostic information about character lookup and assigned/visible tags without modifying the record.
---@param name string|nil Name to inspect, or nil to use the current target.
function CN:CheckChatIconLookup(name)
    if type(name) ~= 'string' or trim(name) == '' then
        local unusedValue, label = self:FromUnit('target')
        name = label
    end
    if self:IsSecret(name) or type(name) ~= 'string' or trim(name) == '' then
        self:Print('Icon check: target a player or use /cn iconcheck Name[-Realm]')
        return
    end
    local entry, reason = self:FindEntryForChatName(name)
    local total = entry and #(entry.tags or {}) or 0
    local visible = entry and #self:TagsForEntry(entry, 'chat') or 0
    self:Print('Icon check: lookup=' .. tostring(reason) ..
        ', assignedTags=' .. tostring(total) .. ', chatVisible=' .. tostring(visible))
end

--- Print the available CharNotes slash commands.
function CN:Help()
    for unusedIndex, key in ipairs({
        'HELP_HEADER', 'HELP_MAIN', 'HELP_NOTE', 'HELP_OPTIONS', 'LANGUAGE_USAGE',
        'HELP_TRANSFER', 'HELP_SYNC', 'HELP_GUILD', 'HELP_MISC',
    }) do
        self:Print(translations[key])
    end
    self:Print('/cn notes — ' .. translations.GENERAL_NOTES .. '   /cn talents — ' .. translations.TALENT_PLANNER .. '   /cn support — ' .. translations.SUPPORT)
end

--- Parse and dispatch the CharNotes slash command and its arguments.
---@param text string Text to display, insert or process.
function CN:Slash(text)
    text = trim(text or '')
    if text == '' then self:ShowWindow(); return end
    local cmd, rest = text:match('^(%S+)%s*(.-)$')
    cmd = cmd:lower()
    if cmd == 'help' then self:Help()
    elseif cmd == 'support' then self:ShowSupport()
    elseif cmd == 'notes' then self:ShowNotebook()
    elseif cmd == 'talents' then self:ShowTalentPlanner()
    elseif cmd == 'status' or cmd == 'diag' then self:Status()
    elseif cmd == 'iconcheck' then self:CheckChatIconLookup(rest)
    elseif cmd == 'options' then self:ShowOptions()
    elseif cmd == 'tags' then self:ShowWindow(); self:ShowTagManager()
    elseif cmd == 'language' or cmd == 'lang' then self:SetLanguage(rest:lower())
    elseif cmd == 'add' or cmd == 'edit' then
        if rest ~= '' then self:OpenEditor(rest) else self:Print(translations.ENTER_CHARACTER) end
    elseif cmd == 'mark' or cmd == 'punk' then
        if rest ~= '' then self:TogglePunk(rest) else self:Print(translations.USAGE_PUNK) end
    elseif cmd == 'ignore' then
        if rest ~= '' then self:ToggleIgnore(rest) else self:Print(translations.USAGE_IGNORE) end
    elseif cmd == 'note' then
        local who, note = rest:match('^(%S+)%s*|%s*(.*)$')
        if who then
            local characterEntry = self:Get(who)
            local operationSucceeded, errorMessage = self:Store(who, note, characterEntry and characterEntry.punk or false)
            self:Print(operationSucceeded and translations.NOTE_SAVED or errorMessage)
        else self:Print(translations.USAGE_NOTE) end
    elseif cmd == 'menus' then
        if rest == 'on' or rest == 'off' then
            self:SetOption('contextMenus', rest == 'on')
        else
            self:Print(translations.MENUS_STATE:format(self.db.config.contextMenus and translations.ON or translations.OFF))
        end
    elseif cmd == 'sound' then
        if rest == 'next' then self:CycleSound()
        elseif rest == 'test' then self:PlayAlertSound(true)
        elseif rest == 'on' or rest == 'off' then
            self:SetOption('sound', rest == 'on')
            self:Print(rest == 'on' and translations.SOUND_ENABLED or translations.SOUND_DISABLED)
        else
            local sound = self:SelectedSound()
            self:Print(translations.SOUND_STATE:format(translations[sound.titleKey]))
        end
    elseif cmd == 'target' then
        local unusedValue, name = self:FromUnit('target')
        if name then self:OpenEditor(name) else self:Print(translations.NO_PLAYER_TARGET) end
    elseif cmd == 'export' then self:ShowTransfer(false)
    elseif cmd == 'import' then self:ShowTransfer(true)
    elseif cmd == 'trust' then self:Trust(rest, true)
    elseif cmd == 'untrust' then self:Trust(rest, false)
    elseif cmd == 'peers' then self:ListTrusted()
    elseif cmd == 'sync' then self:StartSync(rest)
    elseif cmd == 'guild' then self:AskShareGuild(rest)
    elseif cmd == 'inbox' then self:ShowGuildInbox()
    elseif cmd == 'accept' then self:AcceptInbox(tonumber(rest))
    elseif cmd == 'reject' then self:RejectInbox(tonumber(rest))
    else self:Help() end
end

-- Forever has the modern WoW event system. PARTY_MEMBERS_CHANGED was removed
-- and can raise an invalid-event error before our OnEvent handler is attached.
CN.events = CreateFrame('Frame')
CN.events:RegisterEvent('ADDON_LOADED')
CN.events:RegisterEvent('PLAYER_LOGIN')
CN.events:RegisterEvent('PLAYER_ENTERING_WORLD')
CN.events:RegisterEvent('GROUP_ROSTER_UPDATE')
pcall(CN.events.RegisterEvent, CN.events, 'IGNORELIST_UPDATE')

CN.startup = CN.startup or {}
--- Run an initialization component through the guarded startup path and record its status.
---@param id any Identifier for the selected record, tag, node or build.
---@param callback function Action invoked by the surrounding operation.
local function startPart(id, callback)
    if CN.startup[id] == true then return end
    local operationSucceeded, errorMessage = pcall(callback)
    CN.startup[id] = operationSucceeded and true or tostring(errorMessage)
    if not operationSucceeded then
        if CN.RecordDiagnosticError then CN:RecordDiagnosticError('STARTUP_' .. id, errorMessage) end
        CN:Print(translations.STARTUP_ERROR:format(translations['COMPONENT_' .. id], tostring(errorMessage)))
    end
end

--- Print addon initialization and integration diagnostics.
function CN:Status()
    local elvUI = self:GetElvUI()
    local menu = _G.Menu and type(_G.Menu.ModifyMenu) == 'function'
    self:Print(translations.STATUS_VERSION:format(self.VERSION, elvUI and 'ElvUI' or translations.MODE_STANDALONE))
    if elvUI then
        self:Print(translations.STATUS_ELVUI:format(self.elvuiPluginState or translations.STATUS_NOT_INITIALIZED))
        self:Print(translations.STATUS_COMPONENT:format('ElvUI chat tag icons',
            'plugin=' .. tostring(self.elvuiChatPluginRegistered == true) ..
            ', calls=' .. tostring(self.elvuiChatIconCalls or 0) ..
            ', matches=' .. tostring(self.elvuiChatIconMatches or 0) ..
            ', secret=' .. tostring(self.elvuiChatIconSecret or 0)))
    end
    self:Print(translations.STATUS_SECRET_API:format(type(issecretvalue) == 'function' and translations.YES or translations.NO,
        type(canaccessvalue) == 'function' and translations.YES or translations.NO))
    self:Print(translations.STATUS_MENU_API:format(menu and translations.YES or translations.NO, self.db and self.db.config.contextMenus and translations.ON or translations.OFF,
        self.menuHookCount or 0, self.menuState or translations.STATUS_NOT_INITIALIZED, self.groupTooltipHookCount or 0))
    if self.notebook then
        self:Print(translations.STATUS_COMPONENT:format(translations.GENERAL_NOTES,
            self.notebook.nativeNoteEditor and 'InputScrollFrameTemplate' or 'ScrollFrame'))
    end
    for unusedIndex, id in ipairs({'UI', 'Menus', 'Visuals', 'Sync', 'ElvUI'}) do
        local state = self.startup and self.startup[id]
        if state ~= true and (id ~= 'ElvUI' or elvUI) then
            self:Print(translations.STATUS_COMPONENT:format(translations['COMPONENT_' .. id], tostring(state or translations.STATUS_NOT_INITIALIZED)))
        end
    end
    -- Safe technical counters: never print player identities or note contents.
    local wim = _G.WIM
    local registrations = self.chatTagFilterRegistrations or {}
    --- Count entries in a collection, rather than relying on its sequence length.
    ---@param collection table Collection whose keys are counted.
    ---@return number total Number of keys in the supplied collection.
    local function count(collection)
        local total = 0
        for unusedIndex in pairs(collection or {}) do total = total + 1 end
        return total
    end
    self:Print(translations.STATUS_COMPONENT:format('WIM icons',
        'loaded=' .. tostring(type(wim) == 'table') ..
        ', modifier=' .. tostring(self.wimModifierRegistered == true) ..
        ', title=' .. tostring(self.wimWindowModuleRegistered == true) ..
        ', chatFilters=' .. tostring(count(registrations.modern) + count(registrations.legacy)) ..
        ', updates=' .. tostring(self.wimDecoratedMessageCount or 0) .. '/' ..
        tostring(self.wimDecoratedWindowCount or 0) ..
        ', realmOmitted=' .. tostring(self.wimAliasMatchCount or 0) ..
        ', spaceAsRealm=' .. tostring(self.wimSpaceAsRealmMatchCount or 0) ..
        ', ambiguous=' .. tostring(self.wimAmbiguousMatchCount or 0)))
    local counts = self.chatIconStats or {}
    self:Print(translations.STATUS_COMPONENT:format('Chat icon filters',
        'seen=' .. tostring(counts.seen or 0) ..
        ', matched=' .. tostring(counts.matched or 0) ..
        ', noEntry=' .. tostring(counts.missing or 0) ..
        ', noVisibleTag=' .. tostring(counts.hidden or 0) ..
        ', realmOmitted=' .. tostring(counts.realmOmitted or 0) ..
        ', spaceAsRealm=' .. tostring(counts.spaceAsRealm or 0) ..
        ', ambiguous=' .. tostring(counts.ambiguous or 0) ..
        ', secret=' .. tostring(counts.secret or 0)))
end

--- Load the saved configuration and prepare the runtime localization/settings state.
local function loadSettings()
    if CN.db then return end
    CN.db = CN:EnsureDB()
    CN:LoadLocale(CN.db.config.language)
end

--- Finish initializing the addon and optional integrations once the client is ready.
function CN:FinishInitialize()
    loadSettings()
    if self.initialized then return end
    self.initialized = true
    if self.LogEvent then self:LogEvent('ADDON_INITIALIZED', 'runtime') end
    if self.InstallErrorCapture then self:InstallErrorCapture() end
    -- Problems in one integration must not block slash commands or other modules.
    startPart('UI',
        --- Execute the registered callback by initialize ui.
        function() self:InitializeUI() end)
    startPart('Menus',
        --- Execute the registered callback by register menus.
        function() self:RegisterMenus() end)
    startPart('Visuals',
        --- Execute the registered callback by initialize visuals.
        function() self:InitializeVisuals() end)
    startPart('Sync',
        --- Execute the registered callback by initialize sync.
        function() self:InitializeSync() end)
    if self:GetElvUI() then
        startPart('ElvUI',
            --- Execute the registered callback by initialize elv ui.
            function() self:InitializeElvUI() end)
    end
    self:Print(translations.STARTED:format(self.VERSION))
    self:CheckGroup()
end

CN.events:SetScript('OnEvent',
    --- Dispatch the registered client event by register menus, initialize chat tags, initialize wim.
    ---@param unusedArgument any Callback argument intentionally not used.
    ---@param event string Event identifier.
    ---@param addon any Addon supplied to this operation.
    function(unusedArgument, event, addon)
    if event == 'ADDON_LOADED' then
        if addon == ADDON then
            loadSettings()
        elseif CN.initialized then
            if addon == 'Blizzard_Menu' or addon == 'Blizzard_UnitPopup' or addon == 'Blizzard_UnitPopupShared' then
                CN:RegisterMenus()
            elseif addon == 'WIM' then
                if CN.InitializeChatTags then CN:InitializeChatTags() end
                if CN.InitializeWIM then CN:InitializeWIM() end
            elseif addon == 'ElvUI' then
                startPart('ElvUI',
                    --- Execute the registered callback by initialize elv ui.
                    function() CN:InitializeElvUI() end)
            elseif addon == 'ElvUI_Options' then
                CN:TryRegisterElvUIOptions()
            end
        end
        if CN.db and (addon == ADDON or addon == 'Titan') and type(_G.TitanPanelButton_OnLoad) == 'function' then
            startPart('Titan',
                --- Execute the registered callback by initialize titan.
                function() CN:InitializeTitan() end)
        end
    elseif event == 'PLAYER_LOGIN' then
        CN:FinishInitialize()
    elseif CN.initialized and event == 'IGNORELIST_UPDATE' then
        CN:RefreshIgnoreCache()
        CN:UpdateIgnoreUI()
        if CN.RefreshList then CN:RefreshList() end
    elseif CN.initialized and (event == 'PLAYER_ENTERING_WORLD' or event == 'GROUP_ROSTER_UPDATE') then
        if event == 'PLAYER_ENTERING_WORLD' and CN.InitializeWIM then CN:InitializeWIM() end
        if event == 'PLAYER_ENTERING_WORLD' and CN.InitializeElvUIChatIcons then CN:InitializeElvUIChatIcons() end
        CN:CheckGroup()
        if CN.RefreshHighlights then CN:RefreshHighlights() end
    end
end)

SLASH_ELVUICHARNOTES1 = '/cn'
SLASH_ELVUICHARNOTES2 = '/charnotes'
SlashCmdList.ELVUICHARNOTES =
    --- Execute the registered callback by slash.
    ---@param message string Chat, transport or diagnostic message handled by this function.
    function(message) CN:Slash(message) end
