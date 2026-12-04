local addonName, CN = ...
local translations = CN.L
local addonID = 'CharacterNotesAlerts'

--- Return the localized text for the Titan Panel button.
---@return string label Localized Titan Panel launcher label.
function TitanPanelCharacterNotesAlerts_GetButtonText()
    return translations.TITAN_LABEL
end

--- Return the localized tooltip text for the Titan Panel button.
---@return string tooltip Localized launcher tooltip text.
function TitanPanelCharacterNotesAlerts_GetTooltipText()
    return translations.TITAN_OPEN_NOTES
end

--- Register the optional Titan Panel launcher without making it a required dependency.
function CN:InitializeTitan()
    -- The template queues the button for registration during its OnLoad script.
    local button = CreateFrame('Button', 'TitanPanel' .. addonID .. 'Button', UIParent, 'TitanPanelComboTemplate')
    button.registry = {
        id = addonID,
        category = 'Information',
        version = self.VERSION,
        menuText = translations.TITAN_TITLE,
        buttonTextFunction = 'TitanPanelCharacterNotesAlerts_GetButtonText',
        tooltipTitle = translations.TITAN_TITLE,
        tooltipTextFunction = 'TitanPanelCharacterNotesAlerts_GetTooltipText',
        icon = 'Interface\\Icons\\INV_Misc_Note_01',
        iconWidth = 16,
        controlVariables = { ShowIcon = true },
        savedVariables = { ShowIcon = 1 },
    }
    button:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    button:HookScript('OnClick',
        --- Respond to a click by show window.
        ---@param unusedArgument any Callback argument intentionally not used.
        ---@param mouseButton any Mouse button supplied to this operation.
        function(unusedArgument, mouseButton)
        if mouseButton == 'LeftButton' then CN:ShowWindow() end
    end)
end
