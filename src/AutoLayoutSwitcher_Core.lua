-- Core logic: loadout/layout switching, mapping resolution
local ADDON_NAME, ALS = ...

local lastLoadoutID
local deferredSwitchPending = false
local waitingForLayouts = false

function ALS.GetActiveLoadoutID()
	if C_ClassTalents and C_ClassTalents.GetLastSelectedSavedConfigID then
		local specIndex = GetSpecialization()
		if specIndex then
			local specID = select(1, GetSpecializationInfo(specIndex))
			if specID then
				local id = C_ClassTalents.GetLastSelectedSavedConfigID(specID)
				if id and id ~= 0 then return id end
			end
		end
	end
	return nil
end

local function GetActiveLayoutInfo()
	return EditModeManagerFrame:GetActiveLayoutInfo()
end

local function GetLayoutsRaw()
	local layoutInfo = EditModeManagerFrame and EditModeManagerFrame.layoutInfo
	return layoutInfo and layoutInfo.layouts or {}
end

local function GetActiveLayoutIndex()
	local info = GetActiveLayoutInfo()
	if info and info.layoutIndex then return info.layoutIndex end
	if info and info.layoutName then
		for i, li in ipairs(GetLayoutsRaw()) do
			if li.layoutName == info.layoutName then
				return i
			end
		end
	end
	return nil
end

-- Layouts are matched by name: adding or deleting a layout moves the ones after it in
-- the list. Entries saved without a name fall back to their slot and take its name.
local function LocateLayout(entry)
	if not entry then return end
	local layouts = GetLayoutsRaw()
	if entry.layoutName then
		for index, info in ipairs(layouts) do
			if info.layoutName == entry.layoutName then
				entry.layoutIndex = index
				return index, info
			end
		end
		return
	end
	local info = entry.layoutIndex and layouts[entry.layoutIndex]
	if not info then return end
	entry.layoutName = info.layoutName
	return entry.layoutIndex, info
end

local function LayoutsLoaded()
	return EditModeManagerFrame and EditModeManagerFrame.layoutInfo ~= nil
end

local function SetActiveLayout(layoutIndex)
	if InCombatLockdown() then
		ALS.DebugPrint("Cannot set layout in combat")
		return false
	end
	ALS.DebugPrint("Setting active layout to index:", layoutIndex)
	if C_EditMode and C_EditMode.SetActiveLayout then
		C_EditMode.SetActiveLayout(layoutIndex)
		return true
	end
	ALS.DebugPrint("C_EditMode.SetActiveLayout not available")
	return false
end

function ALS.ResolveDefaultLayout()
	local index, info = LocateLayout(ALS.GetDefaultLayout())
	if not index then return end
	return index, index, info.layoutName or ("Layout " .. index)
end

function ALS.ResolveMappingEntry(entry)
	if not entry then return end
	if entry.useDefault then
		local layoutIndex, _, layoutName = ALS.ResolveDefaultLayout()
		return layoutIndex, layoutIndex, layoutName, true
	end
	local index, info = LocateLayout(entry)
	if not index then return end
	return index, index, info.layoutName or ("Layout " .. index)
end

function ALS.TrySwitchLayout(force, triggerEvent)
	local loadoutID = ALS.GetActiveLoadoutID()
	ALS.DebugPrint("=== TrySwitchLayout called ===")
	ALS.DebugPrint("  force:", force)
	ALS.DebugPrint("  triggerEvent:", triggerEvent or "unknown")
	ALS.DebugPrint("  loadoutID:", loadoutID)
	ALS.DebugPrint("  lastLoadoutID:", lastLoadoutID)
	
	if not loadoutID then
		ALS.DebugPrint("  No active loadout, aborting")
		deferredSwitchPending = false
		return
	end
	
	local activeLoadoutName
	if C_Traits and C_Traits.GetConfigInfo then
		local info = C_Traits.GetConfigInfo(loadoutID)
		activeLoadoutName = info and info.name
		ALS.DebugPrint("  Active loadout:", activeLoadoutName or "unknown")
	end

	if not force and loadoutID == lastLoadoutID then
		ALS.DebugPrint("  Already processed this loadout, skipping")
		return
	end

	-- Early in a login Edit Mode may not have its layouts yet: try again once it does.
	if not LayoutsLoaded() then
		ALS.DebugPrint("  Layouts not loaded yet, waiting for them")
		waitingForLayouts = true
		return
	end
	waitingForLayouts = false

	local owned = ALS.GetOwnedLoadouts()
	ALS.PruneOtherCharacters(owned, loadoutID)
	ALS.RevertMissingLayouts()
	local mappingEntry = ALS.GetMapping(loadoutID)
	ALS.DebugPrint("  Direct ID mapping:", mappingEntry and "exists" or "nil")
	if mappingEntry then
		ALS.DebugPrint("    layoutIndex:", mappingEntry.layoutIndex)
		ALS.DebugPrint("    layoutName:", mappingEntry.layoutName)
		ALS.DebugPrint("    useDefault:", mappingEntry.useDefault)
		ALS.DebugPrint("    loadoutName:", mappingEntry.loadoutName)
	end

	-- A loadout that was deleted and saved again gets a new ID: pick up the old loadout's
	-- mapping by name, but only one from this spec whose loadout no longer exists, and only
	-- when exactly one matches.
	if not mappingEntry and activeLoadoutName and not ALS.CharDB().pruneLegacy then
		ALS.DebugPrint("  Attempting name-based fallback for:", activeLoadoutName)
		local specID = owned[loadoutID]
		local match, matches = nil, 0
		for id, entry in pairs(ALS.GetAllMappings()) do
			if not owned[id] and entry.loadoutName == activeLoadoutName
				and (entry.specID == nil or entry.specID == specID) then
				match = entry
				matches = matches + 1
			end
		end
		if matches == 1 then
			ALS.DebugPrint("  Name fallback matched")
			mappingEntry = match
		else
			ALS.DebugPrint("  Name fallback found", matches, "matches, not using any")
		end
	end
	
	local desiredLayoutIndex, _, desiredLayoutName, usesDefault = ALS.ResolveMappingEntry(mappingEntry)
	ALS.DebugPrint("  After resolve:")
	ALS.DebugPrint("    desiredLayoutIndex:", desiredLayoutIndex)
	ALS.DebugPrint("    desiredLayoutName:", desiredLayoutName)
	ALS.DebugPrint("    usesDefault:", usesDefault)

	if not desiredLayoutIndex then
		deferredSwitchPending = false
		lastLoadoutID = loadoutID
		return
	end

	local activeIndex = GetActiveLayoutIndex()
	ALS.DebugPrint("  activeIndex:", activeIndex)

	local needsSwitch = (desiredLayoutIndex ~= activeIndex)
	ALS.DebugPrint("  needsSwitch:", needsSwitch, force and " (force recheck)" or "")

	if needsSwitch then
		if not InCombatLockdown() then
			ALS.DebugPrint("  Calling SetActiveLayout with index:", desiredLayoutIndex)
			if not SetActiveLayout(desiredLayoutIndex) then
				deferredSwitchPending = false
				lastLoadoutID = loadoutID
				return
			end
			local layoutLabel = desiredLayoutName or ("Layout " .. tostring(desiredLayoutIndex))
			local loadoutLabel = activeLoadoutName or (mappingEntry and mappingEntry.loadoutName) or ("ID " .. tostring(loadoutID))
			local msg = string.format("AutoLayoutSwitcher: Switched to layout '%s' for loadout '%s'", layoutLabel, loadoutLabel)
			if ALS.GetDebug and ALS.GetDebug() then
				msg = string.format("%s (slot %s, id %s, trigger: %s)", msg, tostring(desiredLayoutIndex), tostring(loadoutID), triggerEvent or "unknown")
			end
			print(msg)
			deferredSwitchPending = false
		else
			print("AutoLayoutSwitcher: Cannot switch layout in combat. Will retry after combat ends.")
			deferredSwitchPending = true
		end
	else
		if force then
			ALS.DebugPrint("  Force flag set but layout already correct - skipping redundant switch")
		end
		ALS.DebugPrint("  No switch needed - already on correct layout")
		deferredSwitchPending = false
	end
	
	-- Always update lastLoadoutID after processing to prevent duplicate switches
	lastLoadoutID = loadoutID
end

-- Loadouts mapped to a layout that no longer exists go back to the default layout,
-- and a default layout that no longer exists is cleared.
function ALS.RevertMissingLayouts()
	-- Until Edit Mode has loaded the layouts there is nothing to check against.
	if not LayoutsLoaded() then return end
	ALS.ApplyAccountLayoutRenames()
	-- Settings copied from the account-wide ones may still hold other characters' loadouts,
	-- whose layouts this character can't see: leave those alone.
	local owned = ALS.CharDB().pruneLegacy and ALS.GetOwnedLoadouts()
	for loadoutID, entry in pairs(ALS.GetAllMappings()) do
		if (not owned or owned[loadoutID]) and not entry.useDefault and not LocateLayout(entry) then
			ALS.SaveMapping(loadoutID, nil, nil, true, entry.loadoutName)
			print(string.format("AutoLayoutSwitcher: The layout for loadout '%s' no longer exists, so it now uses the default layout.",
				entry.loadoutName or tostring(loadoutID)))
		end
	end
	local db = ALS.CharDB()
	local default = ALS.GetDefaultLayout()
	if default and not LocateLayout(default) then
		ALS.ClearDefaultLayout()
		if not db.legacyDefault then
			print("AutoLayoutSwitcher: The default layout no longer exists, so it has been cleared.")
		end
	end
	db.legacyDefault = nil
end

-- Edit Mode layouts have no lasting ID, so a rename has to be followed as it happens.
-- The snapshot of names by slot tells which name a renamed layout had before.
local layoutNamesBySlot = {}

local function SnapshotLayoutNames()
	wipe(layoutNamesBySlot)
	for index, info in ipairs(GetLayoutsRaw()) do
		layoutNamesBySlot[index] = info.layoutName
	end
end

local function FollowRename(_, layoutIndex, layoutName)
	local oldName = layoutNamesBySlot[layoutIndex]
	local info = GetLayoutsRaw()[layoutIndex]
	-- Edit Mode refuses invalid names; then nothing changed.
	if oldName and info and info.layoutName == layoutName and oldName ~= layoutName then
		ALS.ApplyAccountLayoutRenames()
		-- Other characters share account layouts: they pick the rename up at their next login.
		if info.layoutType == Enum.EditModeLayoutType.Account then
			ALS.LogAccountLayoutRename(oldName, layoutName)
		end
		for _, entry in pairs(ALS.GetAllMappings()) do
			if entry.layoutName == oldName then entry.layoutName = layoutName end
		end
		local default = ALS.GetDefaultLayout()
		if default and default.layoutName == oldName then default.layoutName = layoutName end
	end
	SnapshotLayoutNames()
end

function ALS.HookLayoutChanges()
	if not EditModeManagerFrame then return end
	hooksecurefunc(EditModeManagerFrame, "UpdateLayoutInfo", SnapshotLayoutNames)
	hooksecurefunc(EditModeManagerFrame, "MakeNewLayout", SnapshotLayoutNames)
	hooksecurefunc(EditModeManagerFrame, "DeleteLayout", SnapshotLayoutNames)
	hooksecurefunc(EditModeManagerFrame, "RenameLayout", FollowRename)
	SnapshotLayoutNames()
end

-- Loadout IDs of this character, each with its spec ID.
function ALS.GetOwnedLoadouts()
	local owned = {}
	for i = 1, GetNumSpecializations() do
		local specID = GetSpecializationInfo(i)
		if specID then
			for _, configID in ipairs(C_ClassTalents.GetConfigIDsBySpecID(specID) or {}) do
				owned[configID] = specID
			end
		end
	end
	return owned
end

-- Settings copied from the account-wide ones hold every character's loadouts: drop the
-- other characters' once this one's loadouts are known (its active loadout is among them).
function ALS.PruneOtherCharacters(owned, activeLoadoutID)
	local db = ALS.CharDB()
	if not db.pruneLegacy or not owned[activeLoadoutID] then return end
	for loadoutID in pairs(db.mappings) do
		if not owned[loadoutID] then db.mappings[loadoutID] = nil end
	end
	db.pruneLegacy = nil
end

-- Edit Mode loaded or changed its layouts.
function ALS.OnLayoutsUpdated()
	ALS.RevertMissingLayouts()
	if waitingForLayouts then
		ALS.TrySwitchLayout(true, "EDIT_MODE_LAYOUTS_UPDATED")
	end
end

-- Export deferredSwitchPending accessor for Events module
function ALS.IsDeferredSwitchPending()
	return deferredSwitchPending
end
