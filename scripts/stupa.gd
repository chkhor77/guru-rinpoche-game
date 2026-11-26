class_name Stupa
extends Area2D

## Sacred Buddhist Stupa (Chorten) where subjugated Dharmapalas reside.
## Once a Dharmapala reaches the Stupa, it ascends into the sanctuary,
## increasing the protector tally and freeing the screen so Guru Rinpoche is never blocked.

signal dharmapala_joined(total_practicing: int)

@export var stupa_radius: float = 110.0
@export var stupa_name: String = "Great Enlightenment Stupa"
@export var model_draw_size: Vector2 = Vector2(196, 162)

var practicing_count: int = 0
var cleansed_by_archetype: Dictionary = {0: 0, 1: 0, 2: 0, 3: 0}
var ascension_pulse_time: float = 1.0
var boon_orbit_phase: float = 0.0
var stupa_iso_tex: Texture2D = null
var sanctuary_light: PointLight2D = null
var _cycle_timer: DayNightCycle = null


func _ready() -> void:
	add_to_group("stupa")
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_ensure_collision_shape()
	stupa_iso_tex = ModelTextures.get_tex(ModelTextures.STUPA_ISOMETRIC)
	_setup_sanctuary_light()

	_cycle_timer = get_tree().root.find_child("DayNightCycle", true, false) as DayNightCycle
	if _cycle_timer:
		_cycle_timer.day_started.connect(_on_dawn_stone_guardian_repair)
		_cycle_timer.phase_changed.connect(_on_phase_changed_light)
		_on_phase_changed_light(_cycle_timer.current_phase)

	queue_redraw()


func _setup_sanctuary_light() -> void:
	sanctuary_light = PointLight2D.new()
	sanctuary_light.name = "SanctuaryNightLight"
	sanctuary_light.texture = ModelTextures.create_radial_glow_texture(256)
	sanctuary_light.texture_scale = 2.6
	sanctuary_light.color = Color(1.0, 0.88, 0.50, 1.0)
	sanctuary_light.energy = 0.0
	sanctuary_light.position = Vector2(0, -18)
	add_child(sanctuary_light)


func _on_phase_changed_light(phase: DayNightCycle.Phase) -> void:
	if sanctuary_light == null:
		return
	var target_e := 0.85 if phase == DayNightCycle.Phase.NIGHT else 0.0
	var tw := create_tween()
	tw.tween_property(sanctuary_light, "energy", target_e, 0.8)


func _ensure_collision_shape() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		add_child(col)

	var circle := CircleShape2D.new()
	circle.radius = stupa_radius
	col.shape = circle


func _on_body_entered(body: Node2D) -> void:
	var spirit := body as CorruptedSpirit
	if spirit and spirit.is_subjugated and not spirit.is_ascended:
		spirit.ascend_into_stupa(self)


func register_ascended_dharmapala(archetype: int = 0) -> void:
	practicing_count += 1
	var clamped_arch := clampi(archetype, 0, 3)
	cleansed_by_archetype[clamped_arch] = int(cleansed_by_archetype.get(clamped_arch, 0)) + 1
	ascension_pulse_time = 0.0

	if is_inside_tree():
		var phase_mgr := get_tree().root.find_child("MonasteryPhaseManager", true, false) as MonasteryPhaseManager
		if phase_mgr:
			phase_mgr.restore_sanctity(8.0)

	dharmapala_joined.emit(practicing_count)
	queue_redraw()


func add_practicing_spirit(archetype: int = 0) -> void:
	register_ascended_dharmapala(archetype)


## Clear Sky Guardian Boon (Mist Demon Cleansed): reduces Night fog & reveals raids early
func has_clear_sky_boon() -> bool:
	return int(cleansed_by_archetype.get(0, 0)) > 0


## Courage Flame Guardian Boon (Fire Imp Cleansed): +15% monk move/harvest/build speed per guardian (up to +30%)
func get_courage_flame_speed_multiplier() -> float:
	return 1.0 + minf(0.30, float(int(cleansed_by_archetype.get(1, 0))) * 0.15)


## Cave Light Guardian Boon (Shadow Cave Cleansed): Crystal Lantern sanctuary slows hostile spirits by 28%
func get_cave_light_slow_multiplier() -> float:
	return 0.72 if int(cleansed_by_archetype.get(2, 0)) > 0 else 1.0


## Temple Guardian Giant Boon (Stone Giant Cleansed): reduces dismantle damage by 30% & repairs temples at Dawn
func get_stone_guardian_armor_multiplier() -> float:
	return 0.70 if int(cleansed_by_archetype.get(3, 0)) > 0 else 1.0


func get_active_boons_summary() -> String:
	var parts: PackedStringArray = []
	if int(cleansed_by_archetype.get(0, 0)) > 0:
		parts.append("☁️ Clear Sky (%d)" % int(cleansed_by_archetype.get(0, 0)))
	if int(cleansed_by_archetype.get(1, 0)) > 0:
		parts.append("🔥 Courage Flame +%d%%" % int(roundf((get_courage_flame_speed_multiplier() - 1.0) * 100.0)))
	if int(cleansed_by_archetype.get(2, 0)) > 0:
		parts.append("🔮 Cave Light (-28% Spirit Spd)")
	if int(cleansed_by_archetype.get(3, 0)) > 0:
		parts.append("🪨 Stone Armor (-30% Dmg)")
	if parts.is_empty():
		return "Dharmapala Boons: None yet (Cleanse spirits & guide to Stupa)"
	return "Dharmapala Boons: " + " | ".join(parts)


func _on_dawn_stone_guardian_repair(_day: int) -> void:
	if int(cleansed_by_archetype.get(3, 0)) <= 0 or not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group("building_plots"):
		var plot := node as BuildingPlot
		if plot and plot.has_all_materials() and not plot.is_completed() and plot.construction_progress > 0.0:
			plot.add_construction_work(8.0)


func _process(delta: float) -> void:
	var needs_redraw := false
	if ascension_pulse_time < 1.0:
		ascension_pulse_time = minf(1.0, ascension_pulse_time + delta / 0.6)
		needs_redraw = true
	if practicing_count > 0:
		boon_orbit_phase += delta * 1.4
		needs_redraw = true
	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	# 1. Meditation Sanctuary Sacred Circle (Golden floor mandala)
	draw_circle(Vector2.ZERO, stupa_radius, Color(1.0, 0.92, 0.6, 0.14))
	draw_arc(Vector2.ZERO, stupa_radius, 0.0, TAU, 48, Color(1.0, 0.85, 0.35, 0.65), 2.0)

	# 2. Golden ascension pulse wave when a Dharmapala enters
	if ascension_pulse_time < 1.0:
		var r := stupa_radius * (0.3 + 0.7 * ease(ascension_pulse_time, 0.3))
		var a := (1.0 - ascension_pulse_time) * 0.9
		draw_arc(Vector2(0, -32), r, 0.0, TAU, 36, Color(1.0, 0.9, 0.4, a), 3.0)

	# 3. Render the Isometric Stupa Model from the `samye-visual-models` skill
	if stupa_iso_tex:
		var dst_rect := Rect2(Vector2(-model_draw_size.x * 0.5, -model_draw_size.y * 0.68), model_draw_size)
		draw_texture_rect(stupa_iso_tex, dst_rect, false)
	else:
		# Fallback procedural Stupa
		draw_rect(Rect2(-32, -8, 64, 20), Color(0.85, 0.82, 0.78, 1.0))
		draw_rect(Rect2(-26, -18, 52, 10), Color(0.92, 0.9, 0.86, 1.0))
		draw_circle(Vector2(0, -32), 22.0, Color(0.98, 0.98, 0.96, 1.0))
		draw_rect(Rect2(-12, -36, 24, 6), Color(0.75, 0.2, 0.2, 1.0))
		var spire_pts: PackedVector2Array = [
			Vector2(-8, -54),
			Vector2(8, -54),
			Vector2(2, -82),
			Vector2(-2, -82)
		]
		draw_colored_polygon(spire_pts, Color(1.0, 0.84, 0.25, 1.0))
		draw_circle(Vector2(0, -88), 6.0, Color(1.0, 0.92, 0.4, 1.0))

	# 4. Orbiting Dharmapala Boon Gems around the Stupa Sanctuary Ring
	var boon_colors: Array[Color] = [
		Color(0.62, 0.86, 1.0, 0.92), # 0: Clear Sky Guardian (Mist)
		Color(1.0, 0.65, 0.22, 0.92), # 1: Courage Flame Guardian (Fire Imp)
		Color(0.76, 0.56, 1.0, 0.92), # 2: Cave Light Guardian (Shadow Cave)
		Color(0.88, 0.78, 0.42, 0.92) # 3: Temple Guardian Giant (Stone Giant)
	]
	for arch_idx in range(4):
		var count_for_arch: int = int(cleansed_by_archetype.get(arch_idx, 0))
		if count_for_arch > 0:
			var ang := boon_orbit_phase + float(arch_idx) * (TAU / 4.0)
			var orb_pos := Vector2(cos(ang) * (stupa_radius * 0.82), sin(ang) * (stupa_radius * 0.52) - 8.0)
			var col := boon_colors[arch_idx]
			draw_circle(orb_pos, 9.0, Color(col.r, col.g, col.b, 0.28))
			draw_circle(orb_pos, 5.2, col)
			draw_circle(orb_pos, 2.2, Color(1.0, 0.98, 0.90, 0.95))

	# 5. Label & Count of Dharmapalas residing in the Stupa
	var label_txt := "%s\n[ %d Dharmapala%s Preserved in Stupa ]" % [
		stupa_name,
		practicing_count,
		"s" if practicing_count != 1 else ""
	]
	draw_string(ThemeDB.fallback_font, Vector2(-160, -118), label_txt, HORIZONTAL_ALIGNMENT_CENTER, 320, 13, Color(1.0, 0.95, 0.7))
