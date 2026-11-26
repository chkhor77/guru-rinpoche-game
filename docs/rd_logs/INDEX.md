# R&D Log Index

| Date | Log | Summary |
|---|---|---|
| 2026-11-26 | [MEMORY.md](MEMORY.md) | Comprehensive read-only code & architecture audit; 9 Critical / 16 Warning / 19 Suggestion findings; hardened behavioural test suite and 4-stage CI gate added (Phase 0). |
| 2026-11-26 | Phase 1 — Input & config | Declared [input] actions (move_*, purify, rally_bell, open_lore, close_modal, toggle_touch_controls, restart_run, lore_tab_*); removed runtime InputMap registration from GuruPlayer; added [layer_names]; removed dead Jolt-physics setting and contradictory d3d12 driver; added explicit viewport size; promoted P1-01/02/03 to ARCH-06/07/08 tests. All 4 verification stages green (25 passed, 0 failed). |
| 2026-11-26 | Phase 2 (partial) — Autoloads | Promoted DayNightCycle/MonasteryPhaseManager/MonasteryAudio to autoloads (renamed GameClock/PhaseManager/TempleAudio to avoid the class_name collision) + new EventBus. Removed all 22 find_child("../") lookups across 13 scripts and the 3 system nodes from node_2d.tscn. C5 fixed via force_dawn() + EventBus.player_requested_dawn_restore. KEY GOTCHAS: autoload entries need the "*" enabled prefix; autoload names must not collide with class_names; --script entry points parse BEFORE autoload globals register (test suite restructured as RefCounted runner + SceneTree launcher). All 4 verification stages green (24 compiled, 25 passed, 0 failed). |

