<!-- GENERATED FROM events/ — DO NOT EDIT -->

# T4c: Checkpoint recovery

*Created: 2026-12-26 16:10:03 GMT+5:30*
*Last Updated: 2026-12-27 12:37:00 GMT+5:30*

## Task Information
**Title:** Checkpoint recovery
**Status:** 🔄 IN PROGRESS
**Priority:** HIGH
**Started:** 2026-12-26

## Description
Restore suit, ammo, hatch and hunter state after relaunch.

## Dependencies
- **Depends On:** T4b

## Related Files
- `README.md`
- `game/checkpoint.gd`
- `game/hold.gd`
- `memory-bank/systemPatterns.md`

## Progress Tracking
- 2026-12-27 12:37:00 GMT+5:30: Added one persistent checkpoint per native scene. Tested held cargo, pilot, equipment, ammo and gravity across a fresh scene. Boarding hatch and hunter remain outside the native lab.
  - Created: `game/checkpoint.gd`
  - Modified: `game/hold.gd`
  - Modified: `README.md`
  - Modified: `memory-bank/systemPatterns.md`
- 2026-12-26 16:10:03 GMT+5:30: Planned T4c. Restore suit, ammo, hatch and hunter state after relaunch.
