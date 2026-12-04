local ADDON, CN = ...
local translations = CN.L

-- ElvUI 16.01 registers third-party plugins with LibElvUIPlugin-1.0,
-- not via E:RegisterPlugin (which is not part of the public plugin API).
--- Resolve the optional ElvUI engine across supported global layouts; return nil when absent.
---@return table|nil engine ElvUI engine object, or nil when absent or unsupported.
function CN:GetElvUI()
    local elvUI = _G.ElvUI
    if type(elvUI) ~= 'table' then return nil end
    if type(elvUI[1]) == 'table' then return elvUI[1] end
    if type(elvUI.GetModule) == 'function' then return elvUI end
end

--- Find the supported ElvUI plugin registration library without requiring it for standalone operation.
---@param elvUIEngine table Resolved ElvUI engine.
---@return table|nil pluginLibrary Compatible plugin-registration library, or nil.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function getPluginLibrary(elvUIEngine)
    local pluginLibrary = elvUIEngine and elvUIEngine.Libs and elvUIEngine.Libs.EP
    if pluginLibrary and type(pluginLibrary.RegisterPlugin) == 'function' then return pluginLibrary end
    if _G.LibStub then
        local success, lib = pcall(_G.LibStub, 'LibElvUIPlugin-1.0', true)
        if success and lib and type(lib.RegisterPlugin) == 'function' then return lib end
    end
end

--- Build the localized ElvUI options group with callbacks to the existing CharNotes configuration API.
---@return table options Localized AceConfig options group with action and settings callbacks.
local function optionsTable()
    local languages = {}
    for unusedIndex, language in ipairs(CN.LANGUAGE_ORDER) do
        languages[language] = translations[CN.LANGUAGE_LABEL_KEYS[language]]
    end
    return {
        type = 'group', name = 'CharNotes (PUNK)', order = 900,
        args = {
            overview = { type = 'description', order = 1,
                name = translations.ELVUI_OVERVIEW },
            open = { type = 'execute', name = translations.OPEN_NOTES, order = 2,
                func =
                    --- Execute the configured action by show window.
                    function() CN:ShowWindow() end },
            tags = { type = 'execute', name = translations.TAG_MANAGER_TITLE, order = 2.2,
                func =
                    --- Execute the configured action by show window, show tag manager.
                    function() CN:ShowWindow(); CN:ShowTagManager() end },
            language = { type = 'select', name = translations.LANGUAGE, order = 2.5,
                desc = translations.LANGUAGE_RELOAD, values = languages, sorting = CN.LANGUAGE_ORDER,
                get =
                    --- Read the current option value; return `CN.db.config.language`.
                    ---@return any result Returns `CN.db.config.language`.
                    function() return CN.db.config.language end,
                set =
                    --- Apply the new option value by set language.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetLanguage(value) end },
            sound = { type = 'toggle', name = translations.ENABLE_GROUP_SOUND, order = 3,
                get =
                    --- Read the current option value; return `CN.db.config.sound`.
                    ---@return any result Returns `CN.db.config.sound`.
                    function() return CN.db.config.sound end,
                set =
                    --- Apply the new option value by set option.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetOption('sound', value) end },
            soundChoice = { type = 'select', name = translations.SOUND_ON_JOIN, order = 4,
                values = (
                    --- Execute the registered callback; return `result`.
                    ---@return any result Returns `result`.
                    function()
                    local result = {}
                    for unusedIndex, item in ipairs(CN.SOUNDS) do result[item.key] = translations[item.titleKey] end
                    return result
                end)(),
                get =
                    --- Read the current option value by selected sound.
                    ---@return any result Returns `CN:SelectedSound().key`.
                    function() return CN:SelectedSound().key end,
                set =
                    --- Apply the new option value by set sound choice.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetSoundChoice(value) end },
            test = { type = 'execute', name = translations.PREVIEW, order = 5,
                func =
                    --- Execute the configured action by play alert sound.
                    function() CN:PlayAlertSound(true) end },
            popup = { type = 'toggle', name = translations.GROUP_POPUP, order = 6,
                get =
                    --- Read the current option value; return `CN.db.config.popup`.
                    ---@return any result Returns `CN.db.config.popup`.
                    function() return CN.db.config.popup end,
                set =
                    --- Apply the new option value by set option.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetOption('popup', value) end },
            border = { type = 'toggle', name = translations.PUNK_BORDER, order = 7,
                get =
                    --- Read the current option value; return `CN.db.config.border`.
                    ---@return any result Returns `CN.db.config.border`.
                    function() return CN.db.config.border end,
                set =
                    --- Apply the new option value by set option.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetOption('border', value) end },
            tooltip = { type = 'toggle', name = translations.TOOLTIP_NOTE, order = 8,
                get =
                    --- Read the current option value; return `CN.db.config.tooltip`.
                    ---@return any result Returns `CN.db.config.tooltip`.
                    function() return CN.db.config.tooltip end,
                set =
                    --- Apply the new option value by set option.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetOption('tooltip', value) end },
            contextMenus = { type = 'toggle', name = translations.PLAYER_MENUS, order = 8.5,
                desc = translations.PLAYER_MENUS_DESC,
                get =
                    --- Read the current option value; return `CN.db.config.contextMenus`.
                    ---@return any result Returns `CN.db.config.contextMenus`.
                    function() return CN.db.config.contextMenus end,
                set =
                    --- Apply the new option value by set option.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetOption('contextMenus', value) end },
            any = { type = 'toggle', name = translations.ALERT_ALL_NOTES, order = 9,
                get =
                    --- Read the current option value; return `CN.db.config.alertAnyNote`.
                    ---@return any result Returns `CN.db.config.alertAnyNote`.
                    function() return CN.db.config.alertAnyNote end,
                set =
                    --- Apply the new option value by set option.
                    ---@param unusedArgument any Callback argument intentionally not used.
                    ---@param value any Value supplied by the caller.
                    function(unusedArgument, value) CN:SetOption('alertAnyNote', value) end },
            status = { type = 'execute', name = translations.ELVUI_STATUS_BUTTON, order = 10,
                func =
                    --- Execute the configured action by status.
                    function() CN:Status() end },
        },
    }
end

--- Register the options group once when ElvUI options become available and notify the configuration registry.
---@return boolean registered Whether the CharNotes options group is present.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function CN:TryRegisterElvUIOptions()
    local elvUIEngine = self:GetElvUI()
    if not elvUIEngine then return false end
    if not elvUIEngine.Options or type(elvUIEngine.Options.args) ~= 'table' then
        self.elvuiPluginState = translations.ELVUI_WAITING
        return false
    end
    -- Called by the official library when ElvUI_Options becomes available.
    if elvUIEngine.Options.args.cnPunk then return true end
    elvUIEngine.Options.args.cnPunk = optionsTable()
    self.elvuiPluginState = translations.ELVUI_READY
    if elvUIEngine.Libs and elvUIEngine.Libs.ACR and type(elvUIEngine.Libs.ACR.NotifyChange) == 'function' then
        pcall(elvUIEngine.Libs.ACR.NotifyChange, elvUIEngine.Libs.ACR, 'ElvUI')
    elseif _G.LibStub then
        local success, ACR = pcall(_G.LibStub, 'AceConfigRegistry-3.0', true)
        if success and ACR and ACR.NotifyChange then pcall(ACR.NotifyChange, ACR, 'ElvUI') end
    end
    return true
end

-- ElvUI formats the complete line AFTER Blizzard chat filters have run.
-- Prefixing ChatFrame filters' message argument therefore puts the marker
-- after the sender colon. AddPluginIcons is the intended public integration:
-- it prefixes the sender's clickable link, for whispers AND party/guild chat.
-- The callback is called with GUID first, then sender name. It must not use
-- secrets as table keys (WoW Forever has modern restricted chat values).
--- Register the native ElvUI sender-icon callback. Return no icon for protected values or unresolved names; avoid rewriting the chat message body.
---@return boolean registered Whether the sender-icon callback is registered.
function CN:InitializeElvUIChatIcons()
    if self.elvuiChatPluginRegistered then return true end
    local elvUIEngine = self:GetElvUI()
    if not elvUIEngine or type(elvUIEngine.GetModule) ~= 'function' then return false end
    local success, chat = pcall(elvUIEngine.GetModule, elvUIEngine, 'Chat', true)
    if not success or type(chat) ~= 'table' or type(chat.AddPluginIcons) ~= 'function' then return false end

    local callback =
        --- Execute the configured action by find entry for chat name, tags for entry.
        ---@param identity string Readable player name or GUID supplied by the integration.
        ---@return nil|string result Returns `table.concat(icons, ' ') .. ' '` when available; otherwise nil.
        --- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
        function(identity)
        CN.elvuiChatIconCalls = (CN.elvuiChatIconCalls or 0) + 1
        if CN:IsSecret(identity) then
            CN.elvuiChatIconSecret = (CN.elvuiChatIconSecret or 0) + 1
            return nil
        end
        if type(identity) ~= 'string' or not CN.db then return nil end
        -- A Player-GUID alone is not a character name; ElvUI will retry
        -- the callback with the visible sender's name.
        if identity:sub(1, 7) == 'Player-' then return nil end
        local entry = CN:FindEntryForChatName(identity)
        if not entry then return nil end
        local tags = CN:TagsForEntry(entry, 'chat')
        if #tags == 0 then return nil end
        local icons = {}
        for unusedIndex, tag in ipairs(tags) do
            icons[#icons + 1] = '|T' .. tostring(tag.icon) .. ':16:16|t'
        end
        CN.elvuiChatIconMatches = (CN.elvuiChatIconMatches or 0) + 1
        return table.concat(icons, ' ') .. ' '
    end
    local added, errorMessage = pcall(chat.AddPluginIcons, chat, callback)
    if not added then
        if self.LogEvent then self:LogEvent('ELVUI_CHAT_ICONS', 'registration_failed') end
        return false
    end
    self.elvuiChatPluginRegistered = true
    if self.LogEvent then self:LogEvent('ELVUI_CHAT_ICONS', 'plugin_registered') end
    return true
end

--- Initialize the optional ElvUI chat and options integrations, retrying registration through supported load-time callbacks.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function CN:InitializeElvUI()
    -- Register before the ElvUI options plugin is marked initialized.
    -- Some clients create their chat module after the first callback;
    -- PLAYER_ENTERING_WORLD retries until it is available.
    self:InitializeElvUIChatIcons()
    if self.elvuiHooked then return end
    local elvUIEngine = self:GetElvUI()
    if not elvUIEngine then return end
    local pluginLibrary = getPluginLibrary(elvUIEngine)
    if pluginLibrary then
        -- EP:RegisterPlugin calls its callback immediately when options are already
        -- loaded, and otherwise delays it until ElvUI_Options is initialized.
        local success, errorMessage = pcall(pluginLibrary.RegisterPlugin, pluginLibrary, ADDON,
            --- Run the guarded client operation by try register elv ui options.
            function()
            CN:TryRegisterElvUIOptions()
        end)
        if success then
            self.elvuiHooked = true
            self.elvuiPluginState = translations.ELVUI_REGISTERED
            if elvUIEngine.Options and elvUIEngine.Options.args and elvUIEngine.Options.args.cnPunk then
                self.elvuiPluginState = translations.ELVUI_READY
            end
            return
        end
        self:Print(translations.ELVUI_REGISTER_ERROR:format(tostring(errorMessage)))
    end
    -- Rare compatible forks that do not expose the library still get an
    -- options entry once ElvUI_Options is loaded. Retry on ADDON_LOADED.
    self.elvuiPluginState = translations.ELVUI_FALLBACK
    self:TryRegisterElvUIOptions()
end
