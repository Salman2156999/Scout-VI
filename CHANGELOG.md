# Changelog

Dates are when a version was built. Versions before 0.2.0 were never published. None is fully verified in the game.
What was seen in the game is in [docs/TESTING.md](docs/TESTING.md).

## 0.2.0 - 2026-12-30

The first public beta, 0.2.0-beta.1. Seen in the game: locations kept over a full restart, and Scout absent from Story Mode.

### Added
- Locations and favourites are kept between sessions, in Scout's own file, with a second copy kept by `ScoutBackup.luau`.
  If one is damaged or missing, the other is used. The game's saves are not touched.
- Names from the street and the neighbourhood, with a number when a name is taken.
- Rename, with a keyboard drawn on the phone; delete, with a question first.
- Eight categories, each with its own icon.
- Sorting by newest, nearest or oldest.
- The three latest locations on the home page, with distance and category.

### Changed
- Up to 200 locations instead of 50.
- The date shown for a location is the real one, not the game's clock.

### Known issues
- The locations saved in the first play sessions got the neighbourhood's name but no street. The cause isn't known yet.
- "Restored from backup" can appear when nothing had to be restored.

## 0.1.3 - 2026-12-30

First playable in-game build.

### Fixed
- Scout closed by itself soon after opening. The game goes on reporting the phone's old display number after the change,
  and Scout took that for a lost display. In the next game session it was opened 22 times and never closed by itself.
- The phone kept showing its passcode picture in the first game test. The likely cause is the point above together with
  the next one. The player confirmed that it stayed away in 0.1.3.
- The phone's own display is now put back on closing even when the game reports the old number, unless a call or another display has taken over.
- Cross and Circle on a DualSense that is reported as another kind of pad: by its name, or with `install.ps1 -Prompts playstation`.
- Space and Ctrl, the phone's own keys, count as the keyboard and are shown as such.

### Added
- Log lines about the phone's own state while Scout is open.

## 0.1.2 - 2026-12-30

### Added
- Runs only in a Sandbox Mode session, told by a small marker, `ScoutSandbox.asi`. Story Mode is left alone.
- The installer refuses to run without Sandbox Mode, or if the marker is set to load in the story.

## 0.1.1 - 2026-12-30

### Added
- One clear look for the selected button on every page: bright teal with a light outline.
- Button prompts that follow the device in use.

### Fixed
- A message no longer follows the player to the next page.
- An unexpected answer from the game's pause check can't keep Scout from opening.

## 0.1.0 - 2026-12-30

### Added
- First prototype: phone icon, Save Location, Saved Locations, Favourites, waypoints, simulated tests.

### Fixed during review, before any install
- The render target is never freed while it may still be in use.
- A deleted phone is noticed.
- On slow frames, the press that closes Scout no longer reaches the phone.
