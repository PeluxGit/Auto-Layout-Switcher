# Changelog

## [Unreleased]

### Added

- With EllesmereUI installed, ALS acts as a plugin.  The options are on an Auto Layout Switcher page in the EllesmereUI options. `/als` opens it instead of the usual addon settings.

### Changed

- Settings are now saved per character, including the default layout. Each character starts from the settings you had before.
- A loadout set to an Edit Mode layout that has since been deleted now switches to the default layout instead of not switching, and a chat message says so. A deleted default layout is cleared.

### Fixed

- Adding or deleting an Edit Mode layout no longer points loadouts at the wrong layout. Loadouts now find their layout by name, and renaming a layout in Edit Mode keeps its loadouts on it.

- The options panel now scrolls when you have more loadouts than fit, instead of running past the bottom of the window.
- The layout switch at login no longer gets skipped when Edit Mode loads its layouts late.
- A party or raid member changing spec no longer switches your layout back to the mapped one.
- A loadout without a layout no longer borrows the layout of an unrelated loadout with the same name. Only a deleted loadout from the same spec is matched, as when you delete a loadout and save it again.
- "Switched to layout" is no longer printed when the switch didn't happen.

## [2026-10-20]

### Changed

- Updated interface version to 120105

## [2026-08-15]

### Changed

- Updated interface version to 120100

## [2026-02-13]

### Changed

- Updated interface version to 120001

## [2026-01-21]

### Changed

- Updated interface version to 120000

## [v2025-11-24]

### Initial release

- Automatically switch Edit Mode layouts when activating talent loadouts (per loadout, not just per spec).
- Per-loadout mapping UI in Game Menu → Options → AddOns → Auto Layout Switcher.
- Default layout support for loadouts that should share one layout.
- Basic slash commands: open options (`/als`), list mappings (`/als list`), toggle debug, test API info dump.
