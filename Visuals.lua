local addonName, CN = ...
local translations = CN.L

local frameBorders = setmetatable({}, {__mode = 'k'})
local frameTagIcons = setmetatable({}, {__mode = 'k'})
local frameTagParents = setmetatable({}, {__mode = 'k'})
local tooltipKeys = setmetatable({}, {__mode = 'k'})

--- Determine whether a frame can be accessed without using a forbidden or restricted object.
---@param frame table UI frame passed to this function.
---@return boolean usable Whether the frame can be safely inspected.
local function canUseFrame(frame)
    if CN:IsSecret(frame) then return false end
    local kind = type(frame)
    return (kind == 'table' or kind == 'userdata') and (not frame.IsForbidden or not frame:IsForbidden())
end

--- Validate a nonempty readable unit identifier before calling client unit APIs.
---@param unit string Client unit token.
---@return boolean valid Whether the supplied unit token is readable and nonempty.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function isUnitToken(unit)
    return not CN:IsSecret(unit) and type(unit) == 'string' and unit ~= ''
end

--- Resolve a unit token from frame fields or its guarded unit attribute.
---@param frame table UI frame passed to this function.
---@return string|nil unit Readable unit identifier, or nil when unavailable.
local function frameUnit(frame)
    local unit = frame.unit
    if isUnitToken(unit) then return unit end
    unit = frame.unitID
    if isUnitToken(unit) then return unit end
    unit = frame.__unit
    if isUnitToken(unit) then return unit end
    if frame.GetAttribute then
        local success, attribute = pcall(frame.GetAttribute, frame, 'unit')
        if success and isUnitToken(attribute) then return attribute end
    end
end

--- Retrieve the optional ElvUI unit-frame module through its public lookup API.
---@return table|nil module Optional ElvUI UnitFrames module.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function elvUIUnitFrames()
    local elvUI = CN:GetElvUI()
    if elvUI and type(elvUI.GetModule) == 'function' then
        local success, module = pcall(elvUI.GetModule, elvUI, 'UnitFrames', true)
        if success and type(module) == 'table' then return module end
    end
end

--- Create four addon-owned border textures outside combat and cache them for the parent frame.
---@param parent table Parent UI object for the created region.
---@return table|nil textures Four border textures, or nil if creation is not permitted.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function makeBorder(parent)
    if InCombatLockdown and InCombatLockdown() then return nil end
    if not parent.CreateTexture then return nil end
    local borderTextures = {}
    --- Create and anchor a colored edge texture between the specified points on the parent frame.
    ---@param point1 string First anchor point for the border edge.
    ---@param point2 string Second anchor point for the border edge.
    ---@param firstHorizontalOffset number Horizontal offset at the first anchor.
    ---@param firstVerticalOffset number Vertical offset at the first anchor.
    ---@param secondHorizontalOffset number Horizontal offset at the second anchor.
    ---@param secondVerticalOffset number Vertical offset at the second anchor.
    ---@return table texture Created border edge texture.
    local function line(point1, point2, firstHorizontalOffset, firstVerticalOffset, secondHorizontalOffset, secondVerticalOffset)
        local texture = parent:CreateTexture(nil, 'OVERLAY', nil, 7)
        texture:SetTexture('Interface\\Buttons\\WHITE8X8')
        texture:SetVertexColor(1, .596, .333, 1)
        texture:SetPoint(point1, parent, point1, firstHorizontalOffset, firstVerticalOffset)
        texture:SetPoint(point2, parent, point2, secondHorizontalOffset, secondVerticalOffset)
        return texture
    end
    borderTextures[1] = line('TOPLEFT', 'TOPRIGHT', 0, 0, 0, 0)
    borderTextures[1]:SetHeight(3)
    borderTextures[2] = line('BOTTOMLEFT', 'BOTTOMRIGHT', 0, 0, 0, 0)
    borderTextures[2]:SetHeight(3)
    borderTextures[3] = line('TOPLEFT', 'BOTTOMLEFT', 0, 0, 0, 0)
    borderTextures[3]:SetWidth(3)
    borderTextures[4] = line('TOPRIGHT', 'BOTTOMRIGHT', 0, 0, 0, 0)
    borderTextures[4]:SetWidth(3)
    frameBorders[parent] = borderTextures
    return borderTextures
end

--- Find the portrait region associated with a unit frame, if available.
---@param frame table UI frame passed to this function.
---@return table|nil portrait Associated portrait region, if found.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function portraitForFrame(frame)
    local portrait = frame.Portrait or frame.portrait or frame.PortraitTexture
    if portrait then return portrait end
    if frame.GetName then
        local success, name = pcall(frame.GetName, frame)
        if success and type(name) == 'string' then return _G[name .. 'Portrait'] end
    end
end

--- Locate or create a mouse-transparent display layer for unit-frame tag icons.
---@param frame table UI frame passed to this function.
---@return table parent Frame or overlay used to anchor the tag textures.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function tagIconParent(frame)
    -- ElvUI renders its health/power elements above textures created directly
    -- on the unit frame. Its RaisedElementParent is the intended overlay layer.
    local raised = frame.RaisedElementParent
    if canUseFrame(raised) and raised.CreateTexture then return raised end

    -- Blizzard's modern unit frames also contain several child-frame layers.
    -- An anonymous high-level child keeps our textures above that artwork and
    -- follows the unit frame without changing its secure attributes.
    local overlay = frameTagParents[frame]
    if overlay then return overlay end
    if type(CreateFrame) ~= 'function' then return frame end
    overlay = CreateFrame('Frame', nil, frame)
    overlay:SetAllPoints(frame)
    overlay:EnableMouse(false)
    if frame.GetFrameLevel and overlay.SetFrameLevel then
        local success, level = pcall(frame.GetFrameLevel, frame)
        if success and not CN:IsSecret(level) and type(level) == 'number' then
            overlay:SetFrameLevel(level + 100)
        end
    end
    frameTagParents[frame] = overlay
    return overlay
end

--- Update the unit-frame icon textures for the entry's frame-visible tags; hide unused textures and respect display settings.
---@param frame table UI frame passed to this function.
---@param entry table|nil Character or talent entry being processed.
---@param enabled boolean Whether the requested setting or display is enabled.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function refreshTagIcons(frame, entry, enabled)
    local tags = enabled and CN:TagsForEntry(entry, 'frames') or {}
    local icons = frameTagIcons[frame]
    local locked = InCombatLockdown and InCombatLockdown()
    if #tags > 0 and not icons then
        if locked then return end
        local parent = tagIconParent(frame)
        if not parent.CreateTexture then return end
        icons = {}
        icons.parent = parent
        frameTagIcons[frame] = icons
    end
    if not icons then return end
    local pointOffsets = {}
    for index, tag in ipairs(tags) do
        local icon = icons[index]
        if not icon then
            if locked then break end
            icon = icons.parent:CreateTexture(nil, 'OVERLAY', nil, 7)
            icons[index] = icon
        end
        local point = tag.framePoint or 'TOPRIGHT'
        local size = CN:ValidTagFrameSize(tag.frameSize)
        local offset = pointOffsets[point] or 0
        pointOffsets[point] = offset + size + 1
        local anchor = frame
        if not locked then
            icon:SetSize(size, size)
            icon:ClearAllPoints()
            if point == 'PORTRAIT' then
                anchor = portraitForFrame(frame) or frame
                icon:SetPoint('CENTER', anchor, 'CENTER', offset, 0)
            elseif point == 'TOPLEFT' then
                icon:SetPoint('TOPLEFT', anchor, 'TOPLEFT', offset, 0)
            elseif point == 'BOTTOMLEFT' then
                icon:SetPoint('BOTTOMLEFT', anchor, 'BOTTOMLEFT', offset, 0)
            elseif point == 'BOTTOMRIGHT' then
                icon:SetPoint('BOTTOMRIGHT', anchor, 'BOTTOMRIGHT', -offset, 0)
            else
                icon:SetPoint('TOPRIGHT', anchor, 'TOPRIGHT', -offset, 0)
            end
        end
        icon:SetTexture(tag.icon)
        icon:Show()
    end
    for index = #tags + 1, #icons do icons[index]:Hide() end
end

local chatTagEvents = {
    'CHAT_MSG_SAY', 'CHAT_MSG_YELL', 'CHAT_MSG_GUILD', 'CHAT_MSG_OFFICER',
    'CHAT_MSG_PARTY', 'CHAT_MSG_PARTY_LEADER', 'CHAT_MSG_RAID', 'CHAT_MSG_RAID_LEADER',
    'CHAT_MSG_RAID_WARNING', 'CHAT_MSG_INSTANCE_CHAT', 'CHAT_MSG_INSTANCE_CHAT_LEADER',
    'CHAT_MSG_WHISPER', 'CHAT_MSG_WHISPER_INFORM', 'CHAT_MSG_CHANNEL',
    'CHAT_MSG_EMOTE', 'CHAT_MSG_TEXT_EMOTE',
}

--- Process readable chat messages through the legacy/modern chat filter contract. Leave native ElvUI and WIM rendering paths alone when registered; otherwise prefix missing visible tag icons without blocking messages.
---@param frame table UI frame passed to this function.
---@param unusedArgument string Chat event identifier; intentionally unused by this filter.
---@param message string Original chat event message text.
---@param author string Chat event sender name.
---@param ... any Remaining arguments supplied by the caller or client callback.
---@return boolean suppress Always false; CharNotes does not suppress these messages.
---@return string|nil message Replacement text only when adding a fallback icon prefix.
---@return string|nil author Original sender for the replacement event.
---@return ... eventArguments Original remaining event arguments when replacing the message.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function chatTagFilter(frame, unusedArgument, message, author, ...)
    -- WIM uses Blizzard filters and its own string modifier. Keep them
    -- independent; the latter also supports non-default WIM chat formatting.
    -- Only aggregate counters are recorded. Never log player names/messages.
    local stats = CN.chatIconStats
    if not stats then
        stats = {seen = 0, matched = 0, missing = 0, hidden = 0, secret = 0, realmOmitted = 0, ambiguous = 0}
        CN.chatIconStats = stats
    end
    stats.seen = stats.seen + 1
    -- ElvUI has an official pre-sender icon API. WIM has its own string
    -- modifier. Avoid putting the very same icon into the message BODY:
    -- this previously made own tags appear after the player's colon.
    if frame and frame._isWIM and CN.wimModifierRegistered then return false end
    if CN.elvuiChatPluginRegistered and not (frame and frame._isWIM) then return false end
    if not CN.db or not CN.db.entries then return false end
    if CN:IsSecret(message) or CN:IsSecret(author) then
        stats.secret = stats.secret + 1
        return false
    end
    if type(message) ~= 'string' or type(author) ~= 'string' then return false end
    local entry, match = CN:FindEntryForChatName(author)
    if not entry then
        if match == 'ambiguous' then
            stats.ambiguous = stats.ambiguous + 1
        else
            stats.missing = stats.missing + 1
        end
        return false
    end
    if match == 'realm-omitted' then
        stats.realmOmitted = stats.realmOmitted + 1
    elseif match == 'space-as-realm' then
        stats.spaceAsRealm = (stats.spaceAsRealm or 0) + 1
    end
    local tags = CN:TagsForEntry(entry, 'chat')
    if #tags == 0 then
        stats.hidden = stats.hidden + 1
        return false
    end
    stats.matched = stats.matched + 1
    local icons = {}
    for unusedIndex, tag in ipairs(tags) do
        icons[#icons + 1] = '|T' .. tostring(tag.icon) .. ':16:16|t'
    end
    local prefix = table.concat(icons, ' ') .. ' '
    -- Some WIM/client versions run the filters once for the standard chat
    -- frame and again for the WIM frame. Keep the second pass idempotent.
    if message:sub(1, #prefix) == prefix then return false end
    return false, prefix .. message, author, ...
end

--- Register supported player-chat events with the available chat filter APIs, without registering the same path twice.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function CN:InitializeChatTags()
    if not self.chatTagFilter then self.chatTagFilter = chatTagFilter end
    -- Retail-based WoW Forever clients use ChatFrameUtil, whereas older
    -- clients use ChatFrame_AddMessageEventFilter. WIM itself prefers the
    -- modern API; our filter must be registered with the same API as WIM.
    local util = _G.ChatFrameUtil
    local modern = util and util.AddMessageEventFilter
    local legacy = _G.ChatFrame_AddMessageEventFilter
    local registration = self.chatTagFilterRegistrations
    if not registration then
        registration = {modern = {}, legacy = {}}
        self.chatTagFilterRegistrations = registration
    end
    if type(modern) ~= 'function' and type(legacy) ~= 'function' then return end
    local modernCount, legacyCount = 0, 0
    for unusedIndex, event in ipairs(chatTagEvents) do
        local accepted = false
        if type(modern) == 'function' then
            if registration.modern[event] then
                accepted = true
            else
                local success, acceptedByAPI = pcall(modern, event, chatTagFilter)
                if success and acceptedByAPI ~= false then
                    registration.modern[event] = true
                    modernCount = modernCount + 1
                    accepted = true
                end
            end
        end
        -- The legacy function is used only when modern registration is
        -- absent or failed, never twice for the same event on one pass.
        if not accepted and type(legacy) == 'function' and not registration.legacy[event] then
            local success, acceptedByAPI = pcall(legacy, event, chatTagFilter)
            if success and acceptedByAPI ~= false then
                registration.legacy[event] = true
                legacyCount = legacyCount + 1
            end
        end
    end
    if self.LogEvent and (modernCount > 0 or legacyCount > 0) then
        self:LogEvent('CHAT_TAG_FILTER', modernCount > 0 and 'modern' or 'legacy')
    end
end

--- Update PUNK highlighting and optional tag icons for a readable unit associated with a frame.
---@param frame table UI frame passed to this function.
---@param unit string Client unit token.
---@param showTags boolean Whether tag icons should be displayed.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function refreshUnitFrame(frame, unit, showTags)
    if not canUseFrame(frame) then return end
    local visible = frame.IsVisible or frame.IsShown
    if not visible then return end
    local success, shown = pcall(visible, frame)
    if not success or CN:IsSecret(shown) or not shown then return end
    local resolvedUnit = unit or frameUnit(frame)
    local key = CN:FromUnit(resolvedUnit)
    local entry = key and CN.db.entries[key]
    local shouldShow = CN.db.config.border and entry and not entry.deleted and entry.punk or false
    local overlay = frameBorders[frame]
    if shouldShow and not overlay then overlay = makeBorder(frame) end
    if overlay then
        for unusedIndex, texture in ipairs(overlay) do texture:SetShown(shouldShow) end
    end
    refreshTagIcons(frame, entry, showTags ~= false and entry and not entry.deleted)
end

--- Resolve a unit identity and test whether its active character note is marked PUNK.
---@param unit string Client unit token.
---@return boolean marked Whether the readable unit has an active PUNK note.
function CN:IsPunkUnit(unit)
    if not self.db or not self.db.config.border then return false end
    local key = self:FromUnit(unit)
    local characterEntry = key and self.db.entries[key]
    return characterEntry and not characterEntry.deleted and characterEntry.punk or false
end

--- Refresh the visible compact group member frames.
---@param group any Group supplied to this operation.
local function refreshCompactGroup(group)
    if not canUseFrame(group) or type(group.memberUnitFrames) ~= 'table' then return end
    for unusedIndex, frame in ipairs(group.memberUnitFrames) do refreshUnitFrame(frame) end
end

--- Refresh the supported native unit-frame displays without replacing their handlers.
local function refreshBlizzardFrames()
    refreshUnitFrame(_G.PlayerFrame, 'player')
    refreshUnitFrame(_G.TargetFrame, 'target')
    refreshUnitFrame(_G.FocusFrame, 'focus')
    refreshUnitFrame(_G.TargetFrameToT, 'targettarget')
    local party = _G.PartyFrame
    if canUseFrame(party) then
        for i = 1, 4 do
            refreshUnitFrame(party['MemberFrame' .. i], 'party' .. i)
        end
    end
    refreshCompactGroup(_G.CompactPartyFrame)
    local raid = _G.CompactRaidFrameContainer
    if canUseFrame(raid) and raid.GetChildren then
        for unusedIndex, frame in ipairs({raid:GetChildren()}) do
            refreshUnitFrame(frame) -- Flat raid layout.
            refreshCompactGroup(frame) -- Grouped raid layout.
        end
    end
end

--- Refresh the supported Blizzard and optional ElvUI unit-frame markers.
function CN:RefreshHighlights()
    if not self.db then return end
    refreshBlizzardFrames()
    local unitFrames = elvUIUnitFrames()
    if unitFrames and type(unitFrames.units) == 'table' then
        -- ElvUI stores these frames by their literal unit token. Preserve that
        -- token because current oUF frames expose it primarily as __unit and it
        -- may otherwise be unavailable on protected frames.
        for unit, frame in pairs(unitFrames.units) do
            refreshUnitFrame(frame, isUnitToken(unit) and unit or nil)
        end
    end
    -- Keep explicit fallbacks for ElvUI versions which do not publish units or
    -- populate the table after Character Notes has initialized.
    refreshUnitFrame((unitFrames and unitFrames.player) or _G.ElvUF_Player, 'player')
    refreshUnitFrame(_G.ElvUF_Target, 'target')
    refreshUnitFrame(_G.ElvUF_Focus, 'focus')
    refreshUnitFrame(_G.ElvUF_TargetTarget, 'targettarget')
    refreshUnitFrame(_G.ElvUF_MouseOver, 'mouseover')
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for unusedIndex, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
            if canUseFrame(plate) then
                local unit = plate.namePlateUnitToken
                if not isUnitToken(unit) then
                    local frame = plate.UnitFrame
                    unit = canUseFrame(frame) and frameUnit(frame) or nil
                end
                refreshUnitFrame(plate, unit, false)
            end
        end
    end
end

-- WoW Forever/12.x: GameTooltip:GetUnit() can return a secret unit token.
-- ElvUI's group-frame OnEnter is a more reliable entry point: the frame's
-- fixed partyN/raidN slot is known to us without inspecting protected values.
-- The *identity* of that unit still has to be accessible; we never bypass
-- a secret UnitName/UnitFullName result.
local groupFrameUnits = setmetatable({}, {__mode = 'k'})

--- Resolve a group unit from frame metadata or supported group-frame naming conventions.
---@param frame table UI frame passed to this function.
---@return string|nil unit Resolved group unit token, or nil for an unrecognized frame.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function groupUnitFromFrame(frame)
    for unusedValue = 1, 7 do
        if not canUseFrame(frame) then return nil end
        local mapped = groupFrameUnits[frame]
        if mapped then return mapped end
        local unit = frameUnit(frame)
        if unit and (unit:match('^party%d+$') or unit:match('^raid%d+$')) then return unit end
        if frame.GetName then
            local success, name = pcall(frame.GetName, frame)
            if success and not CN:IsSecret(name) and type(name) == 'string' then
                local index = name:match('^ElvUF_Party(%d+)$')
                if index and tonumber(index) <= 4 then return 'party' .. index end
                index = name:match('^ElvUF_Raid(%d+)$')
                if index and tonumber(index) <= 40 then return 'raid' .. index end
            end
        end
        if not frame.GetParent then return nil end
        local success, parent = pcall(frame.GetParent, frame)
        if not success then return nil end
        frame = parent
    end
end

-- Fallback only to *readable* text which is already displayed in a unit
-- tooltip. Do not extract/compare restricted tooltip strings or GUIDs.
--- Resolve a normalized player identity from readable unit-tooltip text.
---@param tip table Tooltip being inspected or decorated.
---@return string|nil key Normalized character key from readable tooltip text.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function displayedNameKey(tip)
    if not tip.GetName then return nil end
    local success, tipName = pcall(tip.GetName, tip)
    if not success or CN:IsSecret(tipName) or type(tipName) ~= 'string' then return nil end
    local line = _G[tipName .. 'TextLeft1']
    if not line or not line.GetText then return nil end
    local readOK, displayName = pcall(line.GetText, line)
    if not readOK or CN:IsSecret(displayName) or type(displayName) ~= 'string' then return nil end
    -- Strip display-only coloring; reject titles or decorated strings instead
    -- of assuming they belong to a named player.
    displayName = displayName:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
    displayName = displayName:match('^%s*(.-)%s*$')
    if not displayName or displayName == '' or displayName:find('[\r\n\t|]') then return nil end
    local key = CN:Normalize(displayName)
    return key
end

--- Determine whether a tooltip represents a unit rather than an unrelated object.
---@param tip table Tooltip being inspected or decorated.
---@return boolean isUnit Whether the tooltip represents a unit.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
local function isUnitTooltip(tip)
    if tip.IsTooltipType and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
        local success, result = pcall(tip.IsTooltipType, tip, Enum.TooltipDataType.Unit)
        if success and not CN:IsSecret(result) then return result and true or false end
    end
    return true -- Older supported clients do not have IsTooltipType.
end

--- Append the applicable note and tag information to a readable player tooltip; avoid duplicate additions for the same tooltip identity.
---@param tip table Tooltip being inspected or decorated.
---@param knownGroupUnit string|nil Optional group unit token already resolved by the caller.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function CN:TooltipUnit(tip, knownGroupUnit)
    if not self.db or not self.db.config.tooltip or not canUseFrame(tip) or not tip.AddLine then return end
    if not isUnitTooltip(tip) then return end

    local key
    -- The explicit, *literal* party/raid unit from our frame hook takes
    -- precedence over GetUnit() (which may be a secret).
    if knownGroupUnit and not self:IsSecret(knownGroupUnit) then
        key = self:FromUnit(knownGroupUnit)
    end
    if not key and tip.GetUnit then
        local success, unusedValue, unit = pcall(tip.GetUnit, tip)
        if success and not self:IsSecret(unit) then key = self:FromUnit(unit) end
    end
    if not key and tip.GetOwner then
        local success, owner = pcall(tip.GetOwner, tip)
        if success then
            local groupUnit = groupUnitFromFrame(owner)
            if groupUnit then key = self:FromUnit(groupUnit) end
        end
    end
    if not key then key = displayedNameKey(tip) end
    local characterEntry = key and self.db.entries[key]
    if not characterEntry or characterEntry.deleted then return end
    if tooltipKeys[tip] == key then return end
    tooltipKeys[tip] = key
    local ignored = self:IsPlayerIgnored(characterEntry.name)
    tip:AddLine('|cffff9855CharNotes' .. (characterEntry.punk and '  [PUNK]' or '') .. '|r' ..
        (ignored and '  |cff7fb4ff' .. translations.IGNORE_MARKER .. '|r' or ''))
    local tooltipTags = self:TagsForEntry(characterEntry, 'tooltip')
    if #tooltipTags > 0 then
        local parts = {}
        for unusedIndex, tag in ipairs(tooltipTags) do
            parts[#parts + 1] = '|T' .. tag.icon .. ':16:16|t |cffffc56b' .. tag.name .. '|r'
        end
        tip:AddLine(table.concat(parts, '   '), 1, 1, 1, true)
    end
    if characterEntry.note and characterEntry.note ~= '' then
        tip:AddLine('|cffffffff' .. characterEntry.note:sub(1, 420):gsub('|', '||') .. '|r', 1, 1, 1, true)
    end
    tip:Show()
end

--- Install additive tooltip post-hooks for supported group frames.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function CN:HookGroupFrameTooltips()
    if not self:GetElvUI() then return end
    local unitFrames = elvUIUnitFrames()
    local added = 0
    --- Attach the unit tooltip callback to a named group frame when the frame is available.
    ---@param unit string Client unit token.
    ---@param globalName string Global name of the client frame to hook.
    --- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
    local function hook(unit, globalName)
        local frame = (unitFrames and unitFrames[unit]) or _G[globalName]
        if not canUseFrame(frame) or groupFrameUnits[frame] or not frame.HookScript then return end
        local success = pcall(frame.HookScript, frame, 'OnEnter',
            --- Run the guarded client operation by tooltip unit.
            function()
            -- ElvUI normally sets the unit tooltip in its original OnEnter.
            local tip = _G.GameTooltip
            if not canUseFrame(tip) or not tip.IsShown then return end
            local visible, shown = pcall(tip.IsShown, tip)
            if visible and not CN:IsSecret(shown) and shown then CN:TooltipUnit(tip, unit) end
        end)
        if success then groupFrameUnits[frame] = unit; added = added + 1 end
    end
    for i = 1, 4 do hook('party' .. i, 'ElvUF_Party' .. i) end
    for i = 1, 40 do hook('raid' .. i, 'ElvUF_Raid' .. i) end
    self.groupTooltipHookCount = (self.groupTooltipHookCount or 0) + added
end

--- Initialize the tooltip, group-frame and chat icon display paths and their refresh events.
--- Uses the guarded client/API path; unavailable or restricted data must not be forced into ordinary Lua operations.
function CN:InitializeVisuals()
    self:InitializeChatTags()
    if self.InitializeElvUIChatIcons then self:InitializeElvUIChatIcons() end
    if self.InitializeWIM then self:InitializeWIM() end
    local gameTooltip = GameTooltip
    if gameTooltip then
        --- Forget the previous decoration identity when a tooltip is cleared.
        ---@param tip table Tooltip being inspected or decorated.
        local function clearTooltipKey(tip) tooltipKeys[tip] = nil end
        gameTooltip:HookScript('OnHide', clearTooltipKey)
        pcall(gameTooltip.HookScript, gameTooltip, 'OnTooltipCleared', clearTooltipKey)
        if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit,
                --- Decorate the unit tooltip after the client populates it by tooltip unit.
                ---@param tip table Tooltip being inspected or decorated.
                function(tip) CN:TooltipUnit(tip) end)
        else
            gameTooltip:HookScript('OnTooltipSetUnit',
                --- Handle OnTooltipSetUnit from the client by tooltip unit.
                ---@param tip table Tooltip being inspected or decorated.
                function(tip) CN:TooltipUnit(tip) end)
        end
    end
    self:HookGroupFrameTooltips()
    local eventFrame = CreateFrame('Frame')
    for unusedIndex, event in ipairs({'PLAYER_TARGET_CHANGED', 'PLAYER_FOCUS_CHANGED', 'UPDATE_MOUSEOVER_UNIT',
        'NAME_PLATE_UNIT_ADDED', 'NAME_PLATE_UNIT_REMOVED', 'UNIT_NAME_UPDATE', 'PLAYER_REGEN_ENABLED'}) do
        eventFrame:RegisterEvent(event)
    end
    eventFrame:SetScript('OnEvent',
        --- Dispatch the registered client event by hook group frame tooltips, refresh highlights.
        function()
        CN:HookGroupFrameTooltips()
        CN:RefreshHighlights()
    end)
    eventFrame.elapsed = 0
    eventFrame.hookElapsed = 0
    eventFrame:SetScript('OnUpdate',
        --- Process the frame update by hook group frame tooltips, refresh highlights.
        ---@param self table Object whose state this operation uses.
        ---@param elapsedSeconds number Time elapsed in seconds.
        function(self, elapsedSeconds)
        self.hookElapsed = self.hookElapsed + elapsedSeconds
        if self.hookElapsed >= 3 then
            self.hookElapsed = 0
            CN:HookGroupFrameTooltips()
        end
        self.elapsed = self.elapsed + elapsedSeconds
        if self.elapsed >= .9 then
            self.elapsed = 0
            CN:RefreshHighlights()
        end
    end)
    self.visualEvents = eventFrame
    self:RefreshHighlights()
end
