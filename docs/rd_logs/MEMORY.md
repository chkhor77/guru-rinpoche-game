# MEMORY — Guru Rinpoche Game R&D Brain
Last updated: 2026-11-26

## Environment quirks (Windows, Godot 4.7.2)

1. **`godot.exe` is a GUI-subsystem binary.** `print()` output is not attached to the console, so `> log.txt` captures nothing and you get exit code 0 + an empty log (looks like a pass). Always use `Godot_v4.7.2-stable_win64_console.exe` for CI; auto-detect it via `.vscode/settings.json` (`godotTools.editorPath.godot4`) then swap `.exe` → `_console.exe`.

2. **`call()` on a missing method hangs CI.** In `SceneTree._initialize()`, `call()` on a nonexistent method raises `SCRIPT ERROR: Invalid call` which **aborts `_initialize()` before `quit()`** — the process hangs until CI timeout with exit code 0. Guard every scheduled test with `has_method(test_name)` first, and never fail a test with a bare `assert()` (that also stops before `quit()`).

3. **Godot's exit code only reflects what the runner passes to `quit()`.** Script errors, `push_error()`, and failed asserts never change it. The runner must count failures itself and `quit(1 if failed > 0 else 0)`. Verify the runner on purpose at least once (a broken runner always exits 0 passes CI forever).

4. **Runtime-synthesized `AudioStreamWAV` leaks.** `audio_manager.gd` builds 97 k + 132 k samples on the main thread; at exit 2 `ObjectDB` instances leak (`AudioStreamWAV`, `AudioStreamPlaybackWAV`). Pre-render to `.ogg` and `preload()` instead (finding W6).

5. **Godot 4 autoload entries need the `*` enabled prefix in project.godot.** Writing `Name="res://path"` registers the autoload as DISABLED — its name never becomes a global and every reference fails with "Identifier not declared". Use `Name="*res://path"`. Verified on 4.7.2.

6. **Autoload names must NOT collide with a `class_name`.** When they do, `Identifier` resolves to the *class* (a static) in value position: `x = DayNightCycle` → "cannot be assigned", `DayNightCycle.method()` → "cannot call non-static on the class". Keep `class_name` for types/enums and give the autoload a distinct name (e.g. GameClock, PhaseManager, TempleAudio).

7. **A `--script` entry point is parsed BEFORE autoload globals register.** So a SceneTree test runner that references autoload-dependent classes at parse time fails with "Identifier not found". Fix: a thin `SceneTree` launcher with no game/autoload refs that `load()`s the real RefCounted suite at runtime (after autoloads exist) and calls its `run_all()`. compile_check works for the same reason (it `load()`s at runtime in `_initialize()`).

8. **Autoload `_ready()` order follows [autoload] listing order.** EventBus must be listed before autoloads that connect to it in `_ready()` (we list EventBus first).

## Architecture facts worth carrying forward

9. **`find_child("DayNightCycle", true, false)` is unbounded recursive descent.** Used at 13 call sites; `tactical_overlay.gd:181` re-runs it from `_collect_raid_alerts()` inside `_process()` — a per-frame full-tree scan. Every consumer guards with `if cycle_timer:`, so renaming the node breaks 11 scripts silently. Promote to autoloads (finding C2). ✅ Done in Phase 2.

10. **`static var` survives `reload_current_scene()`.** `CorruptedSpirit.active_archetype_pair` / `_pair_spawn_counter` never reset on restart — wave model parity drifts across sessions. Move wave composition into `NightWaveSpawner` or a `WaveConfig` Resource (finding C6). **Not yet done.**

11. **`InputMap.add_action()` in `_ready()`.** `purify`/`rally_bell` don't exist until GuruPlayer is ready; `Input.get_vector()` on missing actions returns `Vector2.ZERO` silently. Declare all actions in `project.godot [input]` (finding C1/W11). ✅ Done in Phase 1.

12. **One scene, zero resources.** `tscn: 1`, `tres: 0`. `@export var spirit_scene: PackedScene` can never be assigned; `night_wave_spawner.gd` hand-builds `Sprite2D` + `CollisionShape2D` + `CorruptionComponent` in code (finding C3). **Phase 3.**

13. **`project.godot` had no `[input]`, no `[autoload]`, no `[layer_names]`, no viewport size, and a dead `3d/physics_engine="Jolt Physics"`** on a pure-2D game (finding W10). ✅ Phase 1 added `[input]`/`[layer_names]`/viewport; Phase 2 added `[autoload]`.

14. **`CorruptionComponent` is the best-designed script in the project** — clean typed component with `corruption_changed` / `cleansed` signals; keep as the reference for refactors.

## Test-suite state on this branch (`refactor/audit-2026-11`)

- `testing/suites/run_tests.gd`: thin `SceneTree` launcher (no game/autoload refs) that loads the suite at runtime and forwards its failure count to `quit()`.
- `testing/suites/godot_test_suite.gd`: `RefCounted` behavioural runner — 25/25 PASS + 7 pending refactor gates, `has_method()` crash guard, returns failure count.
- `testing/suites/compile_check.gd`: vendored copy of the skill's compile check (`.agents/` is not committed).
- `testing/suites/verify.ps1`: single entry point — import → compile → tests → smoke (300 frames), each stage bounded by a job timeout.
- `testing/suites/run_all_tests.ps1`: left intact; its pixel-level asset tests (HP-02/03/04, UP-04, BV-01/02, EC-05/06/07) have no replacement yet. Its text-matchers against `node_2d.gd`/`node_2d.tscn` will break during Phase 3 renames — retire them then.

## Remaining Phase 2 leftovers (cosmetic, not blocking)

- Redundant `if cycle_timer == null: cycle_timer = GameClock` guards and `@export var cycle_timer/phase_manager` declarations were never collapsed/demoted (the batch regex didn't apply). Functionally harmless — the autoload is assigned either way.
- C6 (`CorruptedSpirit` static wave state) not yet done.

## Pending approvals before Phase 2 finishes / Phase 5-7
- C8: wire `MonasterySite` into the level, or delete it + the foundation branch of `MonasteryPhaseManager`.
- C7: implement Eight Manifestations + defense grid now, or defer to Milestone 2 in `.clinerules`.
