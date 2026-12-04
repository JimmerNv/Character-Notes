-- Optional WIM (WoW Instant Messenger) integration.
-- WIM's message renderer and its window title are independent display paths.
-- Keep the existing chat filter, but also mark the actual WIM whisper window:
-- some WIM configurations do not preserve a usable player hyperlink in text.
local addonName, CN = ...

local windowTitles = setmetatable({}, {__mode = 'k'})

--- Resolve a readable character identity and build the texture escapes for its chat-visible tags. Update only aggregate lookup diagnostics.
---@param character string Readable character identity.
---@return table|nil icons Texture escapes for chat-visible tags, or nil if none.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function getTagIcons(character)
    if not CN.db or not CN.db.entries or CN:IsSecret(character) or type(character) ~= 'string' then
        return nil
    end
    local entry, match = CN:FindEntryForChatName(character)
    if match == 'space-as-realm' then
        CN.wimSpaceAsRealmMatchCount = (CN.wimSpaceAsRealmMatchCount or 0) + 1
    elseif match == 'realm-omitted' then
        CN.wimAliasMatchCount = (CN.wimAliasMatchCount or 0) + 1
    elseif match == 'ambiguous' then
        CN.wimAmbiguousMatchCount = (CN.wimAmbiguousMatchCount or 0) + 1
    end
    if not entry then return nil end
    local tags = CN:TagsForEntry(entry, 'chat')
    if not tags or #tags == 0 then return nil end
    local icons = {}
    for unusedIndex, tag in ipairs(tags) do
        icons[#icons + 1] = '|T' .. tostring(tag.icon) .. ':16:16|t'
    end
    return icons
end

-- WIM's sender link is present in its default message format, but not all
-- formats expose it. The window header is handled separately below.
--- Insert missing tag texture escapes before the first player hyperlink in a formatted WIM line. Preserve the link and the rest of the text; leave protected or unrecognized messages unchanged.
---@param message string Already formatted WIM chat line.
---@return string message Formatted message with missing icons inserted when applicable.
local function decorateWIMMessage(message)
    if CN:IsSecret(message) or type(message) ~= 'string' or not CN.db then return message end
    if not message:find('|Hplayer:', 1, true) then return message end

    local sawSender = false
    return (message:gsub('(|Hplayer:([^|]+)|h)',
        --- Transform the matched portion of the input text.
        ---@param link string Hyperlink payload identifying the linked object.
        ---@param payload string Encoded input payload.
        ---@return any result Result of the operation.
        function(link, payload)
        if sawSender then return link end
        sawSender = true
        local player = payload:match('^(.-):%d+$') or payload
        local icons = getTagIcons(player)
        if not icons then return link end
        local missing = {}
        for unusedIndex, icon in ipairs(icons) do
            if not message:find(icon, 1, true) then missing[#missing + 1] = icon end
        end
        if #missing == 0 then return link end
        CN.wimDecoratedMessageCount = (CN.wimDecoratedMessageCount or 0) + 1
        return table.concat(missing, ' ') .. ' ' .. link
    end))
end

-- Do not change WIM's FontString methods or its protected chat handlers.
-- WIM exposes OnWindowCreated/OnWindowShow callbacks via CreateModule;
-- update the visible whisper partner's name through its ordinary FontString.
-- Remember only the title that we ourselves last wrote, so WoW/WIM changes
-- (class colour, a recycled window, renaming) are never overwritten with a
-- stale value. No character names or notes are stored in diagnostic logs.
--- Update the visible whisper partner title with its chat-visible tags. Remember the original title so recycled windows and changed tags do not retain stale decorations.
---@param whisperWindow table WIM conversation window.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function refreshWindowTitle(whisperWindow)
    if type(whisperWindow) ~= 'table' and type(whisperWindow) ~= 'userdata' then return end
    if whisperWindow.type ~= 'whisper' or whisperWindow.isBN or CN:IsSecret(whisperWindow.theUser) then return end
    local label = whisperWindow.widgets and whisperWindow.widgets.from
    if not label or type(label.GetText) ~= 'function' or type(label.SetText) ~= 'function' then return end
    local operationSucceeded, current = pcall(label.GetText, label)
    if not operationSucceeded or CN:IsSecret(current) or type(current) ~= 'string' or current == '' then return end
    local previous = windowTitles[whisperWindow]
    local base = previous and current == previous.decorated and previous.base or current
    local icons = getTagIcons(whisperWindow.theUser)
    local decorated = icons and (table.concat(icons, ' ') .. ' ' .. base) or base
    if decorated ~= current then
        local success = pcall(label.SetText, label, decorated)
        if not success then return end
        CN.wimDecoratedWindowCount = (CN.wimDecoratedWindowCount or 0) + 1
    end
    windowTitles[whisperWindow] = {base = base, decorated = decorated}
end

--- Refresh the titles of active WIM windows through its window registry, if the optional addon provides it.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function CN:RefreshWIMWindows()
    local wim = _G.WIM
    if type(wim) ~= 'table' or type(wim.GetWindowSoupBowl) ~= 'function' then return end
    local operationSucceeded, bowl = pcall(wim.GetWindowSoupBowl)
    if not operationSucceeded or type(bowl) ~= 'table' or type(bowl.windows) ~= 'table' then return end
    for unusedIndex, record in ipairs(bowl.windows) do
        if type(record) == 'table' and record.inUse and record.obj then
            refreshWindowTitle(record.obj)
        end
    end
end

--- Register the optional WIM message modifier and window callbacks once, then refresh existing windows. A missing WIM installation is not an error.
---@return boolean registered Whether at least one WIM integration path was successfully registered.
function CN:InitializeWIM()
    local wim = _G.WIM
    if type(wim) ~= 'table' then return false end

    if not self.wimModifierRegistered and type(wim.RegisterStringModifier) == 'function' then
        local operationSucceeded = pcall(wim.RegisterStringModifier, decorateWIMMessage)
        if operationSucceeded then
            self.wimModifierRegistered = true
            if self.LogEvent then self:LogEvent('WIM_CHAT_ICONS', 'modifier_registered') end
        end
    end

    if not self.wimWindowModuleRegistered and type(wim.CreateModule) == 'function' then
        -- WIM modules are enabled after VARIABLES_LOADED. CharNotes usually
        -- initializes at PLAYER_LOGIN, so a late module needs Enable() itself.
        local operationSucceeded, module = pcall(wim.CreateModule, 'CharacterNotesIcons', true)
        if operationSucceeded and type(module) == 'table' and type(module.Enable) == 'function' then
            module.OnWindowCreated =
                --- Refresh the tag display for the WIM window lifecycle event.
                ---@param unusedArgument any Callback argument intentionally not used.
                ---@param whisperWindow table WIM conversation window.
                function(unusedArgument, whisperWindow) refreshWindowTitle(whisperWindow) end
            module.OnWindowShow =
                --- Refresh the tag display for the WIM window lifecycle event.
                ---@param unusedArgument any Callback argument intentionally not used.
                ---@param whisperWindow table WIM conversation window.
                function(unusedArgument, whisperWindow) refreshWindowTitle(whisperWindow) end
            module.OnWindowPopped =
                --- Refresh the tag display for the WIM window lifecycle event.
                ---@param unusedArgument any Callback argument intentionally not used.
                ---@param whisperWindow table WIM conversation window.
                function(unusedArgument, whisperWindow) refreshWindowTitle(whisperWindow) end
            local enabledOK, enabledResult = pcall(module.Enable, module)
            if enabledOK and enabledResult ~= false then
                self.wimWindowModuleRegistered = true
                if self.LogEvent then self:LogEvent('WIM_CHAT_ICONS', 'window_module_registered') end
            end
        end
    end

    -- Also decorate windows that existed before this integration initialized.
    if self.wimWindowModuleRegistered then self:RefreshWIMWindows() end
    return self.wimModifierRegistered or self.wimWindowModuleRegistered or false
end

-- Exported solely for focused offline tests; no stored history is modified.
CN.FormatWIMChatIcons = decorateWIMMessage
CN.RefreshWIMWindowTitle = refreshWindowTitle
