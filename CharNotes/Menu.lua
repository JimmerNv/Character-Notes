local addonName, CN = ...
local translations = CN.L

-- UnitPopup tags used by Blizzard and supported ElvUI unit frames.
local playerMenus = {
    'SELF', 'PLAYER', 'ENEMY_PLAYER', 'PARTY', 'RAID_PLAYER', 'RAID', 'TARGET', 'FOCUS',
    'FRIEND', 'FRIEND_OFFLINE', 'GUILD', 'GUILD_OFFLINE', 'CHAT_ROSTER',
    'COMMUNITIES_WOW_MEMBER', 'COMMUNITIES_GUILD_MEMBER',
}
local registrations = {}
local decorated = setmetatable({}, {__mode = 'k'})

--- Check whether character context-menu integration is currently enabled.
---@return boolean|nil enabled Configured context-menu flag, or nil before database initialization.
local function enabled()
    return CN.db and CN.db.config.contextMenus
end

--- Dispatch a selected CharNotes context-menu action for the resolved player.
---@param action any Action supplied to this operation.
---@param name string Name used to resolve the requested record or UI object.
local function runAction(action, name)
    if not enabled() then return end
    if name then
        action(CN, name)
    else
        CN:Print(translations.MENU_IDENTITY_UNAVAILABLE)
    end
end

--- Append the permitted CharNotes actions to the supplied menu root for the player.
---@param root table Root menu or UI container.
---@param name string Name used to resolve the requested record or UI object.
local function addEntries(root, name)
    if not enabled() or not root or type(root.CreateButton) ~= 'function' or decorated[root] then return end
    if root.CreateDivider then root:CreateDivider() end
    root:CreateButton(CN.COLOR .. translations.ADD_NOTE .. CN.RESET,
        --- Execute the registered callback.
        function() runAction(CN.OpenEditor, name) end)
    root:CreateButton(CN.COLOR .. translations.TOGGLE_PUNK .. CN.RESET,
        --- Execute the registered callback.
        function() runAction(CN.TogglePunk, name) end)
    root:CreateButton(CN.COLOR .. (CN:IsPlayerIgnored(name) and translations.REMOVE_IGNORE or translations.ADD_IGNORE) .. CN.RESET,
        --- Execute the registered callback.
        function() runAction(CN.ToggleIgnore, name) end)
    decorated[root] = true
end

--- Resolve the character in a player context menu and append the addon entries.
---@param owner table|nil Owner of the menu or UI context.
---@param root table Root menu or UI container.
---@param data any Input data to validate or interpret.
local function buildPlayerMenu(owner, root, data)
    if not enabled() then return end
    -- Keep the identity from this menu even if the target changes before clicking.
    addEntries(root, CN:ResolveContext(data, owner))
end

--- Resolve the character in a unit context menu and append the addon entries.
---@param unusedArgument any Callback argument intentionally not used.
---@param root table Root menu or UI container.
---@param data any Input data to validate or interpret.
local function buildUnitMenu(unusedArgument, root, data)
    if not enabled() or CN:IsSecret(data) or type(data) ~= 'table' then return end
    -- Generic target and focus menus also open for NPCs.
    local unusedValue, name = CN:FromUnit(data.unit)
    if name then addEntries(root, name) end
end

--- Register additive context-menu extensions using the supported menu API.
---@return boolean registered Whether the additive menu API registered at least one supported extension.
function CN:RegisterMenus()
    if not enabled() then
        for tag, handle in pairs(registrations) do
            if type(handle) == 'table' and type(handle.Unregister) == 'function' then
                if pcall(handle.Unregister, handle) then registrations[tag] = nil end
            end
        end
        self.menuHookCount = 0
        self.menuState = translations.OFF
        return false
    end

    local menu = _G.Menu
    if not menu or type(menu.ModifyMenu) ~= 'function' then
        self.menuHookCount = 0
        self.menuState = translations.MENUS_WAITING
        return false
    end

    local count, lastError = 0
    for unusedIndex, which in ipairs(playerMenus) do
        local tag = 'MENU_UNIT_' .. which
        if not registrations[tag] then
            local builder = (which == 'TARGET' or which == 'FOCUS') and buildUnitMenu or buildPlayerMenu
            local success, result = pcall(menu.ModifyMenu, tag, builder)
            if success then
                registrations[tag] = result or true
            else
                lastError = result
            end
        end
        if registrations[tag] then count = count + 1 end
    end
    self.menuHookCount = count
    self.menuState = lastError and translations.MENUS_ERROR:format(tostring(lastError)) or translations.MENUS_REGISTERED
    return count > 0
end
