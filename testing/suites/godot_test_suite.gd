extends RefCounted

## Headless behavioural test suite for the Guru Rinpoche Game.
##
## Run via the thin launcher:
##   godot --headless --path . --import
##   godot --headless --path . --script res://testing/suites/run_tests.gd
##
## This suite is a RefCounted runner, NOT a SceneTree. A --script entry point is
## parsed BEFORE the autoload singletons (GameClock, EventBus, ...) are registered
## as globals, so any suite that references autoload-dependent game classes at parse
## time fails with "Identifier not found". The launcher (run_tests.gd) loads this
## script at RUNTIME -- after autoloads exist -- and calls run_all(), so all game
## class references here resolve correctly.
##
## This is the AUTHORITATIVE architecture gate. It instantiates real objects and
## asserts on real behaviour and project settings -- it never regex-matches source
## text, so it survives renames, file moves and scene extraction.
## (Asset/pixel validation lives in run_all_tests.ps1.)
##
## Runner contract (per the godot-gdscript-headless-testing skill):
##   * _initialize() runs before the first frame and needs no .tscn.
##   * Godot's exit code only reflects what we pass to quit(); SCRIPT ERROR,
##     push_error() and failed assert() never change it, so failures are counted.
##   * Each test returns `true` on its last line. A test that dies on a runtime
##     error hands the runner `null` instead and is counted as a CRASH -- so a
##     broken test can never be mistaken for a passing one, and one crash can
##     never abort the rest of the suite.
##   * Never fail a test with a bare assert(): in a debug build that stops
##     _initialize() before quit() and the process hangs until the CI timeout.
##
## On Windows use the *_console.exe wrapper, otherwise print() output is lost
## (godot.exe is a GUI-subsystem binary and its stdout is not attached).

const SUITE_NAME := "GURU RINPOCHE GAME - HEADLESS BEHAVIOURAL SUITE"

## Tests that run and must pass.
const TESTS: Array[StringName] = [
	&"test_hp01_all_dual_appearance_textures_load",
	&"test_hp01b_random_archetype_pair_is_two_distinct",
	&"test_hp02_building_plot_full_construction_lifecycle",
	&"test_hp03_stupa_dharmapala_ascension_tally",
	&"test_hp04_lore_modal_tab_switching_and_close",
	&"test_hp05_resource_node_three_stage_textures",
	&"test_hp06_stupa_boons_and_spirit_stat_differentiation",
	&"test_hp07_valley_flora_wildlife_and_night_palette",
	&"test_up01_invalid_texture_paths_return_null",
	&"test_up02_reject_construction_work_without_materials",
	&"test_up03_reject_resource_deposit_when_completed",
	&"test_ec01_dismantled_temple_reverts_to_under_construction",
	&"test_ec02_worker_shelter_release_floors_at_zero",
	&"test_ec03_worker_anti_synchronization_traits",
	&"test_bv01_resource_deposit_upper_boundary_clamp",
	&"test_bv02_construction_progress_boundary",
	&"test_bv03_lore_modal_out_of_bounds_tab_guard",
	&"test_arch01_player_uses_character_body_2d",
	&"test_arch02_level_root_enables_y_sort",
	&"test_arch03_compatibility_renderer_configured",
	&"test_arch04_corruption_gauge_replaces_health",
	&"test_arch05_ambient_ecosystem_populates_all_layers",
	&"test_arch06_input_actions_declared_in_project_godot",
	&"test_arch07_physics_layer_names_declared",
	&"test_arch08_movement_bound_to_declared_actions",
]

## Roadmap gates. These encode the approved refactoring plan: each entry is
## reported as SKIP with its reason, and is promoted into TESTS by the phase
## that satisfies it. A SKIP never fails the build; a promoted test must pass.
const PENDING: Array[Dictionary] = [
	{
		"id": "P2-01",
		"phase": "Phase 2",
		"name": "Shared systems exposed as autoload singletons",
		"reason": "C2: no [autoload]; 13 sites use find_child() from the scene root",
	},
	{
		"id": "P2-02",
		"phase": "Phase 2",
		"name": "Dawn restore routed through TimeOfDay.force_dawn()",
		"reason": "C5: hud.gd mutates cycle state and re-emits another node's signals",
	},
	{
		"id": "P3-01",
		"phase": "Phase 3",
		"name": "Reusable entity scenes exist (spirit / worker / plot / node)",
		"reason": "C3: the project contains exactly one .tscn and zero .tres",
	},
	{
		"id": "P5-01",
		"phase": "Phase 5",
		"name": "Spirit stats are data-driven from a Resource",
		"reason": "C9: archetype code overwrites @exported tuning values",
	},
	{
		"id": "P6-01",
		"phase": "Phase 6",
		"name": "Actors use AnimatedSprite2D with SpriteFrames",
		"reason": "W7: .clinerules mandates AnimatedSprite2D; project uses Sprite2D + Dictionary",
	},
	{
		"id": "P7-01",
		"phase": "Phase 7",
		"name": "Eight Manifestations stance system present",
		"reason": "C7: grep for 'manifestation|stance' across all scripts returns zero matches",
	},
	{
		"id": "P7-02",
		"phase": "Phase 7",
		"name": "Phase-2 Dharmapala placement grid wired up",
		"reason": "C7: MonasteryPhaseManager.can_place_defenders() has zero callers",
	},
]

var passed: int = 0
var failed: int = 0
var skipped: int = 0
var crashed: Array[String] = []
var results: Array[Dictionary] = []


func run_all() -> int:
	print("==================================================================")
	print(" ", SUITE_NAME)
	print("==================================================================")

	for test_name: StringName in TESTS:
		# GUARD (verified on 4.7.2): call() on a nonexistent method raises
		# "Invalid call. Nonexistent function", which ABORTS _initialize() before
		# quit() is reached -- the process then hangs until the CI timeout with
		# exit code 0 from the shell's perspective. Check has_method() first so a
		# renamed or typo'd test fails loudly instead of hanging the build.
		if not has_method(test_name):
			crashed.append(String(test_name))
			failed += 1
			_record(String(test_name), "Crash", String(test_name), "MISSING",
				"listed in TESTS but no such method exists (renamed or typo?)")
			push_error("MISSING test method: %s" % test_name)
			continue
		# A runtime error *inside* a test aborts only that test and makes call()
		# return null instead of true, so it is still counted as a failure.
		if call(test_name) != true:
			crashed.append(String(test_name))
			failed += 1
			_record(String(test_name), "Crash", String(test_name), "CRASH",
				"test did not return true (runtime error, or missing return)")
			push_error("CRASH %s: did not finish (runtime error?)" % test_name)

	_report_pending()

	print("------------------------------------------------------------------")
	print(" SUMMARY: %d Passed | %d Failed | %d Pending | Total run: %d"
		% [passed, failed, skipped, passed + failed])
	if not crashed.is_empty():
		print(" CRASHED: %s" % ", ".join(crashed))
	print("==================================================================")
	return failed


## Records one assertion. Never aborts the suite.
func _assert(id: String, category: String, test_name: String, condition: bool, detail: String) -> void:
	_record(id, category, test_name, "PASS" if condition else "FAIL", detail)
	if condition:
		passed += 1
	else:
		failed += 1
	print("[%s] [%s] %s - %s (%s)" % [
		"PASS" if condition else "FAIL", category, id, test_name, detail])


func _record(id: String, category: String, test_name: String, status: String, detail: String) -> void:
	results.append({
		"id": id,
		"category": category,
		"name": test_name,
		"status": status,
		"detail": detail,
	})


func _report_pending() -> void:
	print("------------------------------------------------------------------")
	print(" PENDING REFACTOR GATES (not yet required to pass)")
	for entry: Dictionary in PENDING:
		skipped += 1
		print("[SKIP] [%s] %s - %s (%s)" % [
			entry.get("phase", "?"),
			entry.get("id", "?"),
			entry.get("name", "?"),
			entry.get("reason", ""),
		])


# ===========================================================================
# Happy Path
# ===========================================================================

## HP-01: Guru, Builder Monk and all 4 dual-appearance spirit pairs load.
func test_hp01_all_dual_appearance_textures_load() -> bool:
	var paths: Array[String] = [
		ModelTextures.GURU_FRONT, ModelTextures.MONK_FRONT,
		ModelTextures.SPIRIT_CORRUPTED_FRONT, ModelTextures.SPIRIT_CLEANSED_FRONT,
		ModelTextures.FIRE_IMP_CORRUPTED_FRONT, ModelTextures.FIRE_IMP_CLEANSED_FRONT,
		ModelTextures.SHADOW_CAVE_CORRUPTED_FRONT, ModelTextures.SHADOW_CAVE_CLEANSED_FRONT,
		ModelTextures.STONE_GIANT_CORRUPTED_FRONT, ModelTextures.STONE_GIANT_CLEANSED_FRONT,
	]
	var missing: Array[String] = []
	for p: String in paths:
		if ModelTextures.get_tex(p) == null:
			missing.append(p)
	_assert("HP-01", "Happy Path", "Guru, Monk & all 4 dual-appearance spirit pairs load",
		missing.is_empty(),
		"10/10 turnarounds loaded" if missing.is_empty() else "missing: %s" % ", ".join(missing))
	return true


## HP-01B: roll_random_archetype_pair() yields 2 distinct models, alternating.
## NOTE: the alternation assertion depends on roll_*() resetting the static
## _pair_spawn_counter -- that mutable static is finding C6 and is removed in
## Phase 2, at which point this assertion moves onto the spawner.
func test_hp01b_random_archetype_pair_is_two_distinct() -> bool:
	var pair: Array[CorruptedSpirit.SpiritArchetype] = CorruptedSpirit.roll_random_archetype_pair()
	var pick_a: CorruptedSpirit.SpiritArchetype = CorruptedSpirit.pick_from_active_pair()
	var pick_b: CorruptedSpirit.SpiritArchetype = CorruptedSpirit.pick_from_active_pair()
	_assert("HP-01B", "Happy Path", "Random 2-model spirit pair selection",
		pair.size() == 2 and pair[0] != pair[1] and pick_a == pair[0] and pick_b == pair[1],
		"selected distinct archetypes %d & %d" % [pair[0], pair[1]])
	return true


## HP-02: BuildingPlot Blueprint -> Under Construction -> Completed.
func test_hp02_building_plot_full_construction_lifecycle() -> bool:
	var plot := BuildingPlot.new()
	plot.wood_required = 30.0
	plot.stone_required = 40.0
	var wood_accepted: float = plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 30.0)
	var stone_accepted: float = plot.deposit_resource(ResourceNode.ResourceType.SANDSTONE, 40.0)
	var state_after_materials: BuildingPlot.State = plot.current_state
	plot.add_construction_work(100.0)
	_assert("HP-02", "Happy Path", "BuildingPlot full construction lifecycle",
		is_equal_approx(wood_accepted, 30.0)
			and is_equal_approx(stone_accepted, 40.0)
			and state_after_materials == BuildingPlot.State.UNDER_CONSTRUCTION
			and plot.is_completed(),
		"Blueprint -> Under Construction -> Completed (100%)")
	plot.free()
	return true


## HP-03: Stupa tallies ascending Dharmapalas and fires its pulse.
func test_hp03_stupa_dharmapala_ascension_tally() -> bool:
	var stupa := Stupa.new()
	stupa.register_ascended_dharmapala()
	stupa.register_ascended_dharmapala()
	_assert("HP-03", "Happy Path", "Stupa Dharmapala ascension tally",
		stupa.practicing_count == 2 and is_zero_approx(stupa.ascension_pulse_time),
		"practicing_count == 2, ascension pulse triggered")
	stupa.free()
	return true


## HP-04: SacredLoreModal opens on a requested tab, switches, and closes.
func test_hp04_lore_modal_tab_switching_and_close() -> bool:
	var modal := SacredLoreModal.new()
	modal.toggle_modal(12)
	var opened_on_cedar: bool = modal.is_open and modal.current_tab == 12
	modal.toggle_modal(13)
	var opened_on_quarry: bool = modal.is_open and modal.current_tab == 13
	modal.toggle_modal()
	_assert("HP-04", "Happy Path", "SacredLoreModal tab switching and close",
		opened_on_cedar and opened_on_quarry and not modal.is_open,
		"opened on tab 12 (Cedar Grove), tab 13 (Stone Quarry), then toggled closed")
	modal.free()
	return true


## HP-05: ResourceNode resolves distinct Full / Mid / Low stage textures.
func test_hp05_resource_node_three_stage_textures() -> bool:
	var node := ResourceNode.new()
	node.resource_type = ResourceNode.ResourceType.TIMBER
	node.max_resources = 300.0
	node.current_resources = 300.0
	node._load_resource_textures()
	var full_tex: Texture2D = node.get_active_stage_texture()
	node.current_resources = 150.0
	var mid_tex: Texture2D = node.get_active_stage_texture()
	node.current_resources = 40.0
	var low_tex: Texture2D = node.get_active_stage_texture()
	_assert("HP-05", "Happy Path", "ResourceNode 3-stage visual model",
		full_tex != null and mid_tex != null and low_tex != null
			and full_tex != mid_tex and mid_tex != low_tex,
		"Full/Mid/Low textures all resolve and are distinct stages")
	node.free()
	return true


## HP-06: All 4 Dharmapala boons apply, and archetypes have distinct stats.
func test_hp06_stupa_boons_and_spirit_stat_differentiation() -> bool:
	var stupa := Stupa.new()
	for archetype_id: int in [0, 1, 2, 3]:
		stupa.register_ascended_dharmapala(archetype_id)
	var swift := CorruptedSpirit.new()
	swift.setup_archetype(CorruptedSpirit.SpiritArchetype.FIRE_IMP)
	var heavy := CorruptedSpirit.new()
	heavy.setup_archetype(CorruptedSpirit.SpiritArchetype.STONE_GIANT)
	var rally_plot := BuildingPlot.new()
	rally_plot.set_rally_priority(true, 15.0)
	_assert("HP-06", "Happy Path", "Dharmapala boons, spirit stat differentiation & rally priority",
		stupa.has_clear_sky_boon()
			and stupa.get_courage_flame_speed_multiplier() > 1.0
			and stupa.get_cave_light_slow_multiplier() < 1.0
			and stupa.get_stone_guardian_armor_multiplier() < 1.0
			and swift.move_speed > heavy.move_speed
			and heavy.dismantle_power_per_sec > swift.dismantle_power_per_sec
			and rally_plot.is_rally_priority,
		"all 4 boons active; Fire Imp (%.0f spd) faster than Stone Giant (%.0f spd); rally set"
			% [swift.move_speed, heavy.move_speed])
	stupa.free()
	swift.free()
	heavy.free()
	rally_plot.free()
	return true


## HP-07: Valley flora generated, wildlife balanced, night palette stays readable.
func test_hp07_valley_flora_wildlife_and_night_palette() -> bool:
	var valley := ValleyEnvironment.new()
	valley._generate_valley_details()
	var ambient := AmbientEcosystem.new()
	ambient._init_birds()
	ambient._init_critters()
	var lighting := DayNightLighting.new()
	var glow: GradientTexture2D = ModelTextures.create_radial_glow_texture(64)
	_assert("HP-07", "Happy Path", "Valley flora, wildlife balance & moonlit night palette",
		valley.flowers.size() > 40
			and valley.grass_tufts.size() > 80
			and ambient.bird_count <= 6 and ambient.critter_count <= 6
			and lighting.night_color.r >= 0.50 and lighting.night_color.g >= 0.55
			and glow != null,
		"flowers=%d grass=%d wildlife=%d/%d night_color=(%.2f,%.2f,%.2f)" % [
			valley.flowers.size(), valley.grass_tufts.size(),
			ambient.bird_count, ambient.critter_count,
			lighting.night_color.r, lighting.night_color.g, lighting.night_color.b])
	valley.free()
	ambient.free()
	lighting.free()
	return true


# ===========================================================================
# Unhappy Path
# ===========================================================================

## UP-01: Empty and missing texture paths degrade to null instead of crashing.
func test_up01_invalid_texture_paths_return_null() -> bool:
	var empty_tex: Texture2D = ModelTextures.get_tex("")
	var missing_tex: Texture2D = ModelTextures.get_tex("res://assets/sprites/does_not_exist_999.png")
	_assert("UP-01", "Unhappy Path", "Invalid texture paths return null",
		empty_tex == null and missing_tex == null,
		"both empty and non-existent paths returned null without crashing")
	return true


## UP-02: Construction work is rejected until all materials are delivered.
func test_up02_reject_construction_work_without_materials() -> bool:
	var plot := BuildingPlot.new()
	plot.wood_required = 30.0
	plot.stone_required = 40.0
	plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 10.0)
	plot.add_construction_work(50.0)
	_assert("UP-02", "Unhappy Path", "Reject construction work without full materials",
		is_zero_approx(plot.construction_progress)
			and plot.current_state == BuildingPlot.State.BLUEPRINT,
		"progress stayed 0.0% and state stayed BLUEPRINT")
	plot.free()
	return true


## UP-03: Deposits are refused once the building is completed.
func test_up03_reject_resource_deposit_when_completed() -> bool:
	var plot := BuildingPlot.new()
	plot.wood_required = 30.0
	plot.stone_required = 40.0
	plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 30.0)
	plot.deposit_resource(ResourceNode.ResourceType.SANDSTONE, 40.0)
	plot.add_construction_work(100.0)
	var excess: float = plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 15.0)
	_assert("UP-03", "Unhappy Path", "Reject resource deposit when completed",
		is_zero_approx(excess) and is_equal_approx(plot.wood_delivered, 30.0),
		"accepted 0.0 excess timber; wood_delivered stayed at 30.0")
	plot.free()
	return true


# ===========================================================================
# Edge Cases
# ===========================================================================

## EC-01: A completed temple damaged at night reverts to UNDER_CONSTRUCTION.
func test_ec01_dismantled_temple_reverts_to_under_construction() -> bool:
	var plot := BuildingPlot.new()
	plot.wood_required = 20.0
	plot.stone_required = 20.0
	plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 20.0)
	plot.deposit_resource(ResourceNode.ResourceType.SANDSTONE, 20.0)
	plot.add_construction_work(100.0)
	var was_completed: bool = plot.is_completed()
	plot.dismantle(25.0)
	_assert("EC-01", "Edge Case", "Dismantled temple reverts state",
		was_completed
			and plot.current_state == BuildingPlot.State.UNDER_CONSTRUCTION
			and is_equal_approx(plot.construction_progress, 75.0),
		"reverted from COMPLETED to UNDER_CONSTRUCTION at 75.0%")
	plot.free()
	return true


## EC-02: Releasing more shelter slots than were taken never goes negative.
func test_ec02_worker_shelter_release_floors_at_zero() -> bool:
	var plot := BuildingPlot.new()
	plot.release_worker_shelter()
	plot.release_worker_shelter()
	_assert("EC-02", "Edge Case", "Worker shelter release floors at zero",
		plot.sheltered_workers == 0,
		"sheltered_workers clamped at 0 after 2 unmatched releases")
	plot.free()
	return true


## EC-03: Each monk rolls independent traits so Day 2+ monks never walk in lockstep.
func test_ec03_worker_anti_synchronization_traits() -> bool:
	var first := SamyeWorker.new()
	var second := SamyeWorker.new()
	first._reroll_personal_traits()
	second._reroll_personal_traits()
	_assert("EC-03", "Edge Case", "Builder monk anti-synchronization traits",
		first.shelter_offset != second.shelter_offset
			and first.work_offset != second.work_offset
			and first.harvest_offset != second.harvest_offset,
		"both monks rolled independent shelter/work/harvest offsets")
	first.free()
	second.free()
	return true


# ===========================================================================
# Boundary Values
# ===========================================================================

## BV-01: Deposits clamp to exactly the remaining capacity.
func test_bv01_resource_deposit_upper_boundary_clamp() -> bool:
	var plot := BuildingPlot.new()
	plot.wood_required = 30.0
	plot.stone_required = 40.0
	plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 29.5)
	var accepted: float = plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 100.0)
	_assert("BV-01", "Boundary", "Resource deposit upper boundary clamp",
		is_equal_approx(accepted, 0.5) and is_equal_approx(plot.wood_delivered, 30.0),
		"accepted exactly 0.5 and clamped wood_delivered at 30.0")
	plot.free()
	return true


## BV-02: 99.9% is not complete; overshoot clamps to exactly 100.0%.
func test_bv02_construction_progress_boundary() -> bool:
	var plot := BuildingPlot.new()
	plot.wood_required = 30.0
	plot.stone_required = 40.0
	plot.deposit_resource(ResourceNode.ResourceType.TIMBER, 30.0)
	plot.deposit_resource(ResourceNode.ResourceType.SANDSTONE, 40.0)
	plot.add_construction_work(99.9)
	var incomplete_at_99_9: bool = not plot.is_completed()
	plot.add_construction_work(250.0)
	_assert("BV-02", "Boundary", "Construction progress 99.9% vs 100.0% boundary",
		incomplete_at_99_9 and plot.is_completed()
			and is_equal_approx(plot.construction_progress, 100.0),
		"incomplete at 99.9%; completed and clamped at 100.0% after a 250.0 overshoot")
	plot.free()
	return true


## BV-03: Out-of-range tab indices leave current_tab inside the valid range.
func test_bv03_lore_modal_out_of_bounds_tab_guard() -> bool:
	var modal := SacredLoreModal.new()
	modal.toggle_modal(99)
	var safe_after_high: bool = modal.current_tab >= 0 and modal.current_tab < modal.sheets.size()
	modal.toggle_modal(-5)
	var safe_after_low: bool = modal.current_tab >= 0 and modal.current_tab < modal.sheets.size()
	_assert("BV-03", "Boundary", "SacredLoreModal out-of-bounds tab guard",
		safe_after_high and safe_after_low and modal.sheets.size() == 14,
		"current_tab stayed valid for both 99 and -5 across %d sheets" % modal.sheets.size())
	modal.free()
	return true


# ===========================================================================
# Architecture invariants (.clinerules compliance)
#
# These are behavioural replacements for the source-text assertions in
# run_all_tests.ps1 (HP-05..HP-16). They resolve the level through
# application/run/main_scene and the actors through their global class_name,
# so they keep passing across the Phase 3 file renames and scene extraction.
# ===========================================================================

## ARCH-01: .clinerules requires CharacterBody2D for player characters and enemies.
func test_arch01_player_uses_character_body_2d() -> bool:
	var player := GuruPlayer.new()
	var spirit := CorruptedSpirit.new()
	var worker := SamyeWorker.new()
	var ok: bool = player is CharacterBody2D and spirit is CharacterBody2D and worker is CharacterBody2D
	_assert("ARCH-01", "Architecture", "Actors use CharacterBody2D (.clinerules)",
		ok,
		"GuruPlayer, CorruptedSpirit and SamyeWorker all extend CharacterBody2D")
	player.free()
	spirit.free()
	worker.free()
	return true


## ARCH-02: .clinerules requires 2D top-down depth via Y-Sort on the level root.
func test_arch02_level_root_enables_y_sort() -> bool:
	var main_path: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_path == "":
		_assert("ARCH-02", "Architecture", "Level root enables Y-Sort (.clinerules)",
			false, "application/run/main_scene is not configured")
		return true
	var scene: PackedScene = load(main_path) as PackedScene
	if scene == null:
		_assert("ARCH-02", "Architecture", "Level root enables Y-Sort (.clinerules)",
			false, "main scene could not be loaded from '%s'" % main_path)
		return true
	var level_root: Node = scene.instantiate()
	var enabled: bool = level_root is Node2D and (level_root as Node2D).y_sort_enabled
	_assert("ARCH-02", "Architecture", "Level root enables Y-Sort (.clinerules)",
		enabled,
		"y_sort_enabled = %s on '%s' (%s)" % [enabled, level_root.name, main_path])
	level_root.free()
	return true


## ARCH-03: .clinerules requires the Compatibility renderer, desktop and mobile.
func test_arch03_compatibility_renderer_configured() -> bool:
	var desktop: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	var mobile: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""))
	_assert("ARCH-03", "Architecture", "Compatibility renderer configured (.clinerules)",
		desktop == "gl_compatibility" and mobile == "gl_compatibility",
		"desktop='%s' mobile='%s'" % [desktop, mobile])
	return true


## ARCH-04: .clinerules mandates a non-violent Corruption gauge instead of HP.
func test_arch04_corruption_gauge_replaces_health() -> bool:
	var gauge := CorruptionComponent.new()
	gauge.max_corruption = 100.0
	var flags: Array[bool] = [false]
	gauge.cleansed.connect(func() -> void: flags[0] = true)
	gauge.cleanse(40.0)
	var partial: float = gauge.current_corruption
	gauge.cleanse(100.0)
	var drained_to_zero: bool = is_zero_approx(gauge.current_corruption)
	var no_health_on_spirit: bool = not _has_property_containing(CorruptedSpirit.new(), "health")
	_assert("ARCH-04", "Architecture", "Corruption gauge replaces health (.clinerules)",
		is_equal_approx(partial, 60.0) and drained_to_zero and gauge.is_cleansed
			and flags[0] and no_health_on_spirit,
		"cleanse(40) -> 60; overshoot clamps to 0, is_cleansed + cleansed fired; no HP property")
	gauge.free()
	return true


## ARCH-05: The ambient ecosystem populates every day and night layer it exports.
func test_arch05_ambient_ecosystem_populates_all_layers() -> bool:
	var ambient := AmbientEcosystem.new()
	ambient._init_birds()
	ambient._init_critters()
	ambient._init_fog_banks()
	ambient._init_night_wisps()
	var ok: bool = (
		ambient.birds.size() == ambient.bird_count
		and ambient.critters.size() == ambient.critter_count
		and ambient.fog_banks.size() == ambient.fog_bank_count
		and ambient.night_wisps.size() == ambient.night_wisp_count
	)
	_assert("ARCH-05", "Architecture", "Ambient ecosystem populates all exported layers",
		ok,
		"birds=%d/%d critters=%d/%d fog=%d/%d wisps=%d/%d" % [
			ambient.birds.size(), ambient.bird_count,
			ambient.critters.size(), ambient.critter_count,
			ambient.fog_banks.size(), ambient.fog_bank_count,
			ambient.night_wisps.size(), ambient.night_wisp_count])
	ambient.free()
	return true


## ARCH-06: Every gameplay input action declared in project.godot [input] exists
## with at least one bound event (C1 — no runtime registration required).
func test_arch06_input_actions_declared_in_project_godot() -> bool:
	var actions: Array[String] = [
		"move_up", "move_down", "move_left", "move_right",
		"purify", "rally_bell", "open_lore", "close_modal",
		"toggle_touch_controls", "restart_run",
		"lore_tab_next", "lore_tab_prev",
	]
	var missing: Array[String] = []
	var unbound: Array[String] = []
	for name: String in actions:
		if not InputMap.has_action(name):
			missing.append(name)
		elif InputMap.action_get_events(name).is_empty():
			unbound.append(name)
	_assert("ARCH-06", "Architecture", "Gameplay input actions declared in [input]",
		missing.is_empty() and unbound.is_empty(),
		"%d/%d actions declared and bound" % [actions.size() - missing.size() - unbound.size(), actions.size()]
			+ (" missing: %s" % ", ".join(missing) if not missing.is_empty() else "")
			+ (" unbound: %s" % ", ".join(unbound) if not unbound.is_empty() else ""))
	return true


## ARCH-07: 2D physics layer names declared (W9 — layer 2 no longer unnamed).
func test_arch07_physics_layer_names_declared() -> bool:
	var expected: Array[String] = ["World", "Actors", "AuraFields", "Structures", "Dharmapalas"]
	var found: Array[String] = []
	for layer: int in [1, 2, 3, 4, 5]:
		var name: String = str(ProjectSettings.get_setting("layer_names/2d_physics/layer_%d" % layer, ""))
		if not name.is_empty():
			found.append(name)
	_assert("ARCH-07", "Architecture", "2D physics layer names declared",
		found.size() == expected.size(),
		"declared layers: %s" % ", ".join(found))
	return true


## ARCH-08: Player movement bound to dedicated move_* actions, not ui_* (W11).
## Verifies WASD lives on move_* and is NOT injected into the engine-reserved ui_*.
func test_arch08_movement_bound_to_declared_actions() -> bool:
	var move_up := InputMap.action_get_events("move_up")
	var move_down := InputMap.action_get_events("move_down")
	var move_left := InputMap.action_get_events("move_left")
	var move_right := InputMap.action_get_events("move_right")
	var purify := InputMap.action_get_events("purify")
	var ui_up := InputMap.action_get_events("ui_up")
	var ui_left := InputMap.action_get_events("ui_left")

	var wasd_on_move: bool = (
		_input_action_has_keycode(move_up, 87)      # W
			and _input_action_has_keycode(move_down, 83)  # S
			and _input_action_has_keycode(move_left, 65)  # A
			and _input_action_has_keycode(move_right, 68) # D
	)
	var space_on_purify := _input_action_has_keycode(purify, 32)  # SPACE
	var wasd_not_on_ui: bool = (
		not _input_action_has_keycode(ui_up, 87)      # W not injected into ui_up
			and not _input_action_has_keycode(ui_left, 65)  # A not injected into ui_left
	)
	var ok: bool = wasd_on_move and space_on_purify and wasd_not_on_ui
	_assert("ARCH-08", "Architecture", "Movement uses dedicated move_* actions (.clinerules / W11)",
		ok,
		"WASD on move_*=%s, SPACE on purify=%s, WASD not on ui_*=%s" % [wasd_on_move, space_on_purify, wasd_not_on_ui])
	return true


## Returns true if any bound event for `events` uses `keycode`.
## File-scope helper (nested funcs are "standalone lambdas" that cannot be called in GDScript 4.7).
func _input_action_has_keycode(events: Array[InputEvent], keycode: int) -> bool:
	for ev: InputEvent in events:
		if ev is InputEventKey and ev.keycode == keycode:
			return true
	return false



## True when any property name on `obj` contains `needle` (case-insensitive).
func _has_property_containing(obj: Object, needle: String) -> bool:
	var lowered: String = needle.to_lower()
	for prop: Dictionary in obj.get_property_list():
		if str(prop.get("name", "")).to_lower().contains(lowered):
			obj.free()
			return true
	obj.free()
	return false
