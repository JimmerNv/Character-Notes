-- Optional WIM (WoW Instant Messenger) integration.
-- WIM's message renderer and its window title are independent display paths.
-- Keep the existing chat filter, but also mark the actual WIM whisper window:
-- some WIM configurations do not preserve a usable player hyperlink in text.
local _, CN = ...

local windowTitles = setmetatable({}, {__mode = 'k'})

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
    for _, tag in ipairs(tags) do
        icons[#icons + 1] = '|T' .. tostring(tag.icon) .. ':16:16|t'
    end
    return icons
end

-- WIM's sender link is present in its default message format, but not all
-- formats expose it. The window header is handled separately below.
local function decorateWIMMessage(message)
    if CN:IsSecret(message) or type(message) ~= 'string' or not CN.db then return message end
    if not message:find('|Hplayer:', 1, true) then return message end

    local sawSender = false
    return (message:gsub('(|Hplayer:([^|]+)|h)', function(link, payload)
        if sawSender then return link end
        sawSender = true
        local player = payload:match('^(.-):%d+$') or payload
        local icons = getTagIcons(player)
        if not icons then return link end
        local missing = {}
        for _, icon in ipairs(icons) do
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
local function refreshWindowTitle(win)
    if type(win) ~= 'table' and type(win) ~= 'userdata' then return end
    if win.type ~= 'whisper' or win.isBN or CN:IsSecret(win.theUser) then return end
    local label = win.widgets and win.widgets.from
    if not label or type(label.GetText) ~= 'function' or type(label.SetText) ~= 'function' then return end
    local ok, current = pcall(label.GetText, label)
    if not ok or CN:IsSecret(current) or type(current) ~= 'string' or current == '' then return end
    local previous = windowTitles[win]
    local base = previous and current == previous.decorated and previous.base or current
    local icons = getTagIcons(win.theUser)
    local decorated = icons and (table.concat(icons, ' ') .. ' ' .. base) or base
    if decorated ~= current then
        local success = pcall(label.SetText, label, decorated)
        if not success then return end
        CN.wimDecoratedWindowCount = (CN.wimDecoratedWindowCount or 0) + 1
    end
    windowTitles[win] = {base = base, decorated = decorated}
end

function CN:RefreshWIMWindows()
    local wim = _G.WIM
    if type(wim) ~= 'table' or type(wim.GetWindowSoupBowl) ~= 'function' then return end
    local ok, bowl = pcall(wim.GetWindowSoupBowl)
    if not ok or type(bowl) ~= 'table' or type(bowl.windows) ~= 'table' then return end
    for _, record in ipairs(bowl.windows) do
        if type(record) == 'table' and record.inUse and record.obj then
            refreshWindowTitle(record.obj)
        end
    end
end

function CN:InitializeWIM()
    local wim = _G.WIM
    if type(wim) ~= 'table' then return false end

    if not self.wimModifierRegistered and type(wim.RegisterStringModifier) == 'function' then
        local ok = pcall(wim.RegisterStringModifier, decorateWIMMessage)
        if ok then
            self.wimModifierRegistered = true
            if self.LogEvent then self:LogEvent('WIM_CHAT_ICONS', 'modifier_registered') end
        end
    end

    if not self.wimWindowModuleRegistered and type(wim.CreateModule) == 'function' then
        -- WIM modules are enabled after VARIABLES_LOADED. CharNotes usually
        -- initializes at PLAYER_LOGIN, so a late module needs Enable() itself.
        local ok, module = pcall(wim.CreateModule, 'CharacterNotesIcons', true)
        if ok and type(module) == 'table' and type(module.Enable) == 'function' then
            module.OnWindowCreated = function(_, win) refreshWindowTitle(win) end
            module.OnWindowShow = function(_, win) refreshWindowTitle(win) end
            module.OnWindowPopped = function(_, win) refreshWindowTitle(win) end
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
