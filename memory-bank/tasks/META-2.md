<!-- GENERATED FROM events/ — DO NOT EDIT -->

# META-2: Ongoing code hygiene and maintenance

*Created: 2027-01-01 21:55:34 GMT+5:30*
*Last Updated: 2027-01-01 22:12:41 GMT+5:30*

## Task Information
**Title:** Ongoing code hygiene and maintenance
**Status:** 🔄 IN PROGRESS
**Priority:** HIGH
**Started:** 2027-01-01

## Description
Implement and verify maintenance fixes, retire unused code and consolidate repeated logic. META-1 owns read-only audits.

## Related Files
- `.gitignore`
- `game/active_humanoid.gd`
- `game/anya_body.gd`
- `game/art_model.gd`
- `game/atrium.gd`
- `game/breach.gd`
- `game/checkpoint.gd`
- `game/drill.gd`
- `game/hold.gd`
- `game/humanoid_body.gd`
- `game/lab.gd`
- `game/material_body.gd`
- `game/physics_chamber.gd`
- `game/residents.gd`
- `game/shuttle_course.gd`
- `game/shuttle_dock.gd`
- `game/shuttle_flight.gd`
- `game/station_directory.gd`
- `game/station_nav.gd`
- `game/station_systems.gd`
- `game/supplies.gd`
- `game/tests/agents_test.gd`
- `game/tests/anya_body_test.gd`
- `game/tests/api_settings_test.gd`
- `game/tests/atrium_test.gd`
- `game/tests/audio_lifetime_test.gd`
- `game/tests/breach_test.gd`
- `game/tests/combat_design_test.gd`
- `game/tests/controls_test.gd`
- `game/tests/drill_test.gd`
- `game/tests/encounter_test.gd`
- `game/tests/fieldwork_test.gd`
- `game/tests/fleet_hardpoints_test.gd`
- `game/tests/game_test_tree.gd`
- `game/tests/garden_test.gd`
- `game/tests/gravity_physics_test.gd`
- `game/tests/hold_test.gd`
- `game/tests/integration_design_test.gd`
- `game/tests/intruder_test.gd`
- `game/tests/lab_test.gd`
- `game/tests/layout_test.gd`
- `game/tests/maintenance_test.gd`
- `game/tests/model_catalog_test.gd`
- `game/tests/neighborhood_gravity_test.gd`
- `game/tests/orbital_encounters_test.gd`
- `game/tests/perf_bench_test.gd`
- `game/tests/physics_chamber_test.gd`
- `game/tests/pilot_test.gd`
- `game/tests/pip_agent_test.gd`
- `game/tests/pip_body_test.gd`
- `game/tests/pip_gallery_test.gd`
- `game/tests/pip_scenarios_test.gd`
- `game/tests/playtest_fixes_test.gd`
- `game/tests/residents_test.gd`
- `game/tests/residents_touch_test.gd`
- `game/tests/routes_test.gd`
- `game/tests/routing_design_test.gd`
- `game/tests/shuttle_dock_integration_test.gd`
- `game/tests/shuttle_dock_test.gd`
- `game/tests/skitter_body_test.gd`
- `game/tests/station_chat_test.gd`
- `game/tests/station_systems_test.gd`
- `game/tests/supplies_test.gd`
- `game/tests/terminal_test.gd`
- `game/tests/traversal_test.gd`
- `game/tests/vitality_test.gd`
- `game/tests/voice_turn_test.gd`
- `game/tests/watering_test.gd`
- `game/tests/weapon_armory_test.gd`
- `game/weapon_catalog.gd`
- `memory-bank/implementation-details/code-maintenance.md`
- `memory-bank/implementation-details/inhabitants.md`
- `memory-bank/implementation-details/physics.md`
- `memory-bank/implementation-details/unified-physics-plan.md`

## Progress Tracking
- 2027-01-01 22:12:41 GMT+5:30: Trace shutdown warnings to pending WAV playback release. Add shared test teardown and repeated atrium lifetime regression. No production changes.
  - Modified: `game/tests/agents_test.gd`
  - Modified: `game/tests/anya_body_test.gd`
  - Modified: `game/tests/api_settings_test.gd`
  - Modified: `game/tests/atrium_test.gd`
  - Created: `game/tests/audio_lifetime_test.gd`
  - Modified: `game/tests/breach_test.gd`
  - Modified: `game/tests/combat_design_test.gd`
  - Modified: `game/tests/controls_test.gd`
  - Modified: `game/tests/drill_test.gd`
  - Modified: `game/tests/encounter_test.gd`
  - Modified: `game/tests/fieldwork_test.gd`
  - Modified: `game/tests/fleet_hardpoints_test.gd`
  - Created: `game/tests/game_test_tree.gd`
  - Modified: `game/tests/garden_test.gd`
  - Modified: `game/tests/gravity_physics_test.gd`
  - Modified: `game/tests/hold_test.gd`
  - Modified: `game/tests/integration_design_test.gd`
  - Modified: `game/tests/intruder_test.gd`
  - Modified: `game/tests/lab_test.gd`
  - Modified: `game/tests/layout_test.gd`
  - Modified: `game/tests/maintenance_test.gd`
  - Modified: `game/tests/model_catalog_test.gd`
  - Modified: `game/tests/neighborhood_gravity_test.gd`
  - Modified: `game/tests/orbital_encounters_test.gd`
  - Modified: `game/tests/perf_bench_test.gd`
  - Modified: `game/tests/physics_chamber_test.gd`
  - Modified: `game/tests/pilot_test.gd`
  - Modified: `game/tests/pip_agent_test.gd`
  - Modified: `game/tests/pip_body_test.gd`
  - Modified: `game/tests/pip_gallery_test.gd`
  - Modified: `game/tests/pip_scenarios_test.gd`
  - Modified: `game/tests/playtest_fixes_test.gd`
  - Modified: `game/tests/residents_test.gd`
  - Modified: `game/tests/residents_touch_test.gd`
  - Modified: `game/tests/routes_test.gd`
  - Modified: `game/tests/routing_design_test.gd`
  - Modified: `game/tests/shuttle_dock_integration_test.gd`
  - Modified: `game/tests/shuttle_dock_test.gd`
  - Modified: `game/tests/skitter_body_test.gd`
  - Modified: `game/tests/station_chat_test.gd`
  - Modified: `game/tests/station_systems_test.gd`
  - Modified: `game/tests/supplies_test.gd`
  - Modified: `game/tests/terminal_test.gd`
  - Modified: `game/tests/traversal_test.gd`
  - Modified: `game/tests/vitality_test.gd`
  - Modified: `game/tests/voice_turn_test.gd`
  - Modified: `game/tests/watering_test.gd`
  - Modified: `game/tests/weapon_armory_test.gd`
  - Modified: `memory-bank/implementation-details/code-maintenance.md`
- 2027-01-01 22:04:27 GMT+5:30: Implemented contact-based support (T27b), weld persistence and validation, retired old Anya and hub routing (T23a), shared mesh, material, equipment and flight defaults. Added maintenance, lift and Pip gallery checks. Commits d654e48 through 9f11a82.
  - Modified: `.gitignore`
  - Modified: `game/active_humanoid.gd`
  - Deleted: `game/anya_body.gd`
  - Modified: `game/art_model.gd`
  - Modified: `game/atrium.gd`
  - Modified: `game/breach.gd`
  - Modified: `game/checkpoint.gd`
  - Modified: `game/drill.gd`
  - Modified: `game/hold.gd`
  - Modified: `game/humanoid_body.gd`
  - Modified: `game/lab.gd`
  - Modified: `game/material_body.gd`
  - Modified: `game/physics_chamber.gd`
  - Modified: `game/residents.gd`
  - Modified: `game/shuttle_course.gd`
  - Modified: `game/shuttle_dock.gd`
  - Modified: `game/shuttle_flight.gd`
  - Modified: `game/station_directory.gd`
  - Modified: `game/station_nav.gd`
  - Modified: `game/station_systems.gd`
  - Modified: `game/supplies.gd`
  - Created: `game/tests/maintenance_test.gd`
  - Modified: `game/tests/neighborhood_gravity_test.gd`
  - Modified: `game/tests/physics_chamber_test.gd`
  - Created: `game/tests/pip_gallery_test.gd`
  - Modified: `game/tests/routes_test.gd`
  - Modified: `game/weapon_catalog.gd`
  - Created: `memory-bank/implementation-details/code-maintenance.md`
  - Modified: `memory-bank/implementation-details/inhabitants.md`
  - Modified: `memory-bank/implementation-details/physics.md`
  - Modified: `memory-bank/implementation-details/unified-physics-plan.md`
- 2027-01-01 21:55:34 GMT+5:30: Separate hands-on maintenance from META-1 audits.
  - Created: `memory-bank/implementation-details/code-maintenance.md`
