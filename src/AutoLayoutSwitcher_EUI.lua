-- EllesmereUI plugin page, shown instead of the Blizzard settings panel when EUI is installed
local ADDON_NAME, ALS = ...

if not (EllesmereUI and EllesmereUI.RegisterPlugin) then return end

local NONE_VALUE = "ALS_NONE"
local DEFAULT_VALUE = "ALS_DEFAULT"
local MODULE_KEY = "General"

local function LayoutChoices(layouts, firstValues, firstLabels)
    local values, order = { _noLoc = true }, {}
    for i, v in ipairs(firstValues) do
        values[v] = firstLabels[i]
        order[#order + 1] = v
    end
    for _, layout in ipairs(layouts) do
        values[layout.index] = layout.name
        order[#order + 1] = layout.index
    end
    return values, order
end

local function LayoutName(layouts, index)
    for _, layout in ipairs(layouts) do
        if layout.index == index then return layout.name end
    end
end

local function DefaultLayoutCfg(layouts)
    local values, order = LayoutChoices(layouts, { NONE_VALUE }, { "Not set" })
    return {
        type = "dropdown", text = "Default layout",
        tooltip = "The layout used by loadouts set to \"Default layout\".",
        values = values, order = order,
        getValue = function() return (ALS.ResolveDefaultLayout()) or NONE_VALUE end,
        setValue = function(v)
            if v == NONE_VALUE then
                ALS.ClearDefaultLayout()
            else
                ALS.SaveDefaultLayout(v, LayoutName(layouts, v))
            end
            ALS.TrySwitchLayout(true)
        end,
    }
end

local function LoadoutCfg(layouts, loadout)
    local values, order = LayoutChoices(layouts, { NONE_VALUE, DEFAULT_VALUE },
        { "None (do not switch)", "Default layout" })
    return {
        type = "dropdown", text = loadout.name,
        values = values, order = order,
        getValue = function()
            local entry = ALS.GetMapping(loadout.id)
            if not entry then return NONE_VALUE end
            if entry.useDefault then return DEFAULT_VALUE end
            return (ALS.ResolveMappingEntry(entry)) or DEFAULT_VALUE
        end,
        setValue = function(v)
            if v == NONE_VALUE then
                ALS.ClearMapping(loadout.id)
            elseif v == DEFAULT_VALUE then
                ALS.SaveMapping(loadout.id, nil, nil, true, loadout.name)
            else
                ALS.SaveMapping(loadout.id, v, LayoutName(layouts, v), false, loadout.name)
            end
            if loadout.id == ALS.GetActiveLoadoutID() then
                ALS.TrySwitchLayout(true)
            end
        end,
    }
end

local function BuildPage(_, parent, yOffset)
    local W = EllesmereUI.Widgets
    local blank = EllesmereUI.BlankRowCfg and EllesmereUI.BlankRowCfg() or { type = "label", text = "" }
    ALS.RevertMissingLayouts()
    local layouts = ALS.GetLayouts()
    local y = yOffset
    local _, h
    parent._showRowDivider = true

    _, h = W:Spacer(parent, y, 12); y = y - h
    _, h = W:SectionHeader(parent, "DEFAULT", y); y = y - h
    _, h = W:DualRow(parent, y, DefaultLayoutCfg(layouts), blank); y = y - h

    for _, spec in ipairs(ALS.GetSpecs()) do
        _, h = W:Spacer(parent, y, 8); y = y - h
        _, h = W:SectionHeader(parent, spec.name or "", y); y = y - h
        local loadouts = ALS.GetLoadoutsForSpec(spec.id)
        if #loadouts == 0 then
            _, h = W:DualRow(parent, y, { type = "label", text = "No saved loadouts" }, blank); y = y - h
        end
        for i = 1, #loadouts, 2 do
            local right = loadouts[i + 1]
            _, h = W:DualRow(parent, y, LoadoutCfg(layouts, loadouts[i]),
                right and LoadoutCfg(layouts, right) or blank)
            y = y - h
        end
    end
    return math.abs(y)
end

ALS.euiRegistered = EllesmereUI.RegisterPlugin(ADDON_NAME, {
    label = "Auto Layout Switcher",
    modules = {
        {
            key = MODULE_KEY,
            title = "Loadouts",
            description = "Pick the Edit Mode layout each talent loadout switches to.",
            pages = { "Loadouts" },
            buildPage = BuildPage,
        },
    },
}) == true

-- Rebuild the page when loadouts or layouts are added, renamed or removed.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("TRAIT_CONFIG_LIST_UPDATED")
watcher:RegisterEvent("TRAIT_CONFIG_UPDATED")
watcher:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
watcher:SetScript("OnEvent", function()
    if not ALS.euiRegistered then return end
    local key = EllesmereUI.GetPluginModuleKey(ADDON_NAME, MODULE_KEY)
    if EllesmereUI.GetActiveModule and EllesmereUI:GetActiveModule() == key then
        EllesmereUI:RefreshPage(true)
    end
    EllesmereUI:InvalidateModulePageCache(key)
end)
