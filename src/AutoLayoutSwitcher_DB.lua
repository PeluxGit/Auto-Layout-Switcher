-- Database schema and persistence layer
local ADDON_NAME, ALS = ...
if not ALS then
    ALS = {}
    _G[ADDON_NAME] = ALS
end

-- Settings are per character, since loadouts and character layouts belong to one character:
-- AutoLayoutSwitcherCharDB = {
--     mappings = { [loadoutID] = { layoutName, layoutIndex, loadoutName, specID } or { useDefault = true, loadoutName, specID } },
--     defaultLayout = { layoutName, layoutIndex },
--     renamesSeen = number,   -- entries of the account rename list already applied
--     pruneLegacy = true,     -- copied from the account-wide settings; drop other characters' loadouts
--     legacyDefault = true,   -- default copied from the account-wide settings, not checked yet
-- }
-- AutoLayoutSwitcherDB (account-wide) = {
--     debug = boolean,
--     accountLayoutRenames = { { from, to }, ... },  -- renames of account layouts, for every character
--     mappings, defaultLayout,                       -- settings from before they were per character
-- }

local function AccountDB()
    AutoLayoutSwitcherDB = AutoLayoutSwitcherDB or {}
    AutoLayoutSwitcherDB.accountLayoutRenames = AutoLayoutSwitcherDB.accountLayoutRenames or {}
    return AutoLayoutSwitcherDB
end

local function CopyEntry(entry)
    local copy = {}
    for k, v in pairs(entry) do copy[k] = v end
    return copy
end

local function CharDB()
    local account = AccountDB()
    if not AutoLayoutSwitcherCharDB then
        local db = { mappings = {}, renamesSeen = #account.accountLayoutRenames }
        -- First login since settings became per character: start from the account-wide ones.
        if account.mappings or account.defaultLayout then
            for loadoutID, entry in pairs(account.mappings or {}) do
                db.mappings[loadoutID] = CopyEntry(entry)
            end
            db.defaultLayout = account.defaultLayout and CopyEntry(account.defaultLayout)
            -- It may be another character's layout: if so, drop it without a message.
            db.legacyDefault = db.defaultLayout and true or nil
            db.pruneLegacy = true
            -- The copy predates every logged rename.
            db.renamesSeen = 0
        end
        AutoLayoutSwitcherCharDB = db
    end
    AutoLayoutSwitcherCharDB.mappings = AutoLayoutSwitcherCharDB.mappings or {}
    return AutoLayoutSwitcherCharDB
end

ALS.CharDB = CharDB

function ALS.SaveMapping(loadoutID, layoutIndex, layoutName, useDefault, loadoutName)
    -- The spec lets a recreated loadout find this mapping by name (see TrySwitchLayout).
    local existing = CharDB().mappings[loadoutID]
    local specID = ALS.GetOwnedLoadouts()[loadoutID] or (existing and existing.specID)
    if useDefault then
        CharDB().mappings[loadoutID] = { useDefault = true, loadoutName = loadoutName, specID = specID }
    else
        CharDB().mappings[loadoutID] = {
            layoutIndex = layoutIndex,
            layoutName = layoutName,
            loadoutName = loadoutName,
            specID = specID,
        }
    end
end

function ALS.GetMapping(loadoutID)
    return CharDB().mappings[loadoutID]
end

function ALS.ClearMapping(loadoutID)
    CharDB().mappings[loadoutID] = nil
end

function ALS.GetAllMappings()
    return CharDB().mappings
end

function ALS.SaveDefaultLayout(layoutIndex, layoutName)
    CharDB().defaultLayout = {
        layoutIndex = layoutIndex,
        layoutName = layoutName,
    }
end

function ALS.ClearDefaultLayout()
    CharDB().defaultLayout = nil
end

function ALS.GetDefaultLayout()
    return CharDB().defaultLayout
end

-- Account layouts are shared by every character, so their renames are logged for the others.
function ALS.LogAccountLayoutRename(from, to)
    local renames = AccountDB().accountLayoutRenames
    renames[#renames + 1] = { from = from, to = to }
    CharDB().renamesSeen = #renames
end

-- Applies account layout renames made on other characters since this one last logged in.
function ALS.ApplyAccountLayoutRenames()
    local renames = AccountDB().accountLayoutRenames
    local db = CharDB()
    for i = (db.renamesSeen or 0) + 1, #renames do
        local from, to = renames[i].from, renames[i].to
        for _, entry in pairs(db.mappings) do
            if entry.layoutName == from then entry.layoutName = to end
        end
        if db.defaultLayout and db.defaultLayout.layoutName == from then
            db.defaultLayout.layoutName = to
        end
    end
    db.renamesSeen = #renames
end
