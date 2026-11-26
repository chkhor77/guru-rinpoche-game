class_name BuildingPlot
extends Area2D

## A construction plot for Samye Monastery buildings (Utse Temple, Cardinal Shrines).
## Workers deliver Timber and Sandstone here during the Day to erect structures.
## Visually shows construction progress in distinct architectural stages and progress bars.
## At Night, wilderness spirits target and dismantle them if not defended by Guru Rinpoche,
## triggering archetype-specific visual destruction effects based on each spirit's modal abilities!

signal resources_changed(wood: float, stone: float)
signal progress_changed(progress: float)
signal building_completed()
signal building_dismantled()

enum State {
	BLUEPRINT,
	UNDER_CONSTRUCTION,
	COMPLETED
}

enum ArchitectureStyle {
	AUTO,
	CENTRAL_UTSE,
	WEST_PAVILION,
	EAST_PAVILION,
	FRONT_SHRINE
}

@export_group("Building Identity & Requirements")
@export var building_name: String = "Central Utse Temple"
@export var wood_required: float = 30.0
@export var stone_required: float = 40.0
@export var plot_size: Vector2 = Vector2(160, 160)
@export var is_central_temple: bool = false

@export_group("Visual Model")
@export var architecture_style: ArchitectureStyle = ArchitectureStyle.AUTO
@export var custom_completed_texture: Texture2D = null

var current_state: State = State.BLUEPRINT
var wood_delivered: float = 0.0
var stone_delivered: float = 0.0
var construction_progress: float = 0.0 ## 0.0 to 100.0
var max_shelter_capacity: int = 4
var sheltered_workers: int = 0

var tex_completed: Texture2D = null
var tex_layout: Texture2D = null

# --- Spirit Attack / Ability Affliction Visual State ---
var active_affliction_archetype: int = -1
var affliction_timer: float = 0.0
var affliction_anim_time: float = 0.0

# --- Sacred Rally Bell Priority State ---
var is_rally_priority: bool = false
var rally_priority_timer: float = 0.0

# --- Nighttime Courtyard Lantern Illumination ---
var courtyard_night_light: PointLight2D = null
var _cycle_timer: DayNightCycle = null
var _is_night_time: bool = false
var _lantern_phase: float = 0.0


func _ready() -> void:
	add_to_group("building_plots")
	_ensure_collision_shape()
	_resolve_visual_models()
	_setup_courtyard_lantern_light()

	_cycle_timer = get_tree().root.find_child("DayNightCycle", true, false) as DayNightCycle
	if _cycle_timer:
		_is_night_time = _cycle_timer.is_night()
		_update_courtyard_light()
		_cycle_timer.phase_changed.connect(func(phase: DayNightCycle.Phase) -> void:
			_is_night_time = (phase == DayNightCycle.Phase.NIGHT)
			_update_courtyard_light()
			queue_redraw()
		)
		_cycle_timer.day_started.connect(func(_day: int) -> void:
			sheltered_workers = 0
			affliction_timer = 0.0
			active_affliction_archetype = -1
			queue_redraw()
		)


func _setup_courtyard_lantern_light() -> void:
	courtyard_night_light = PointLight2D.new()
	courtyard_night_light.name = "CourtyardNightLight"
	courtyard_night_light.texture = ModelTextures.create_radial_glow_texture(256)
	courtyard_night_light.texture_scale = 2.4 if is_central_temple else 1.85
	courtyard_night_light.color = Color(1.0, 0.84, 0.45, 1.0)
	courtyard_night_light.energy = 0.0
	add_child(courtyard_night_light)


func _update_courtyard_light() -> void:
	if courtyard_night_light == null:
		return
	var target_e := (0.72 if is_completed() else 0.52) if _is_night_time else 0.0
	var tw := create_tween()
	tw.tween_property(courtyard_night_light, "energy", target_e, 0.7)


func set_rally_priority(active: bool, duration: float = 20.0) -> void:
	is_rally_priority = active and not is_completed()
	rally_priority_timer = duration if is_rally_priority else 0.0
	queue_redraw()


func _process(delta: float) -> void:
	var needs_redraw := false
	if _is_night_time:
		_lantern_phase += delta * 4.5
		needs_redraw = true

	if affliction_timer > 0.0:
		affliction_timer = maxf(0.0, affliction_timer - delta)
		affliction_anim_time += delta * 6.5
		if affliction_timer <= 0.0:
			active_affliction_archetype = -1
		needs_redraw = true

	if is_rally_priority:
		rally_priority_timer = maxf(0.0, rally_priority_timer - delta)
		if rally_priority_timer <= 0.0 or is_completed():
			is_rally_priority = false
		needs_redraw = true

	if needs_redraw:
		queue_redraw()


func _resolve_visual_models() -> void:
	tex_layout = ModelTextures.get_tex(ModelTextures.SAMYE_TOP_LAYOUT)

	if custom_completed_texture != null:
		tex_completed = custom_completed_texture
		return

	var style := architecture_style
	if style == ArchitectureStyle.AUTO:
		if is_central_temple:
			style = ArchitectureStyle.CENTRAL_UTSE
		elif "West" in building_name:
			style = ArchitectureStyle.WEST_PAVILION
		elif "East" in building_name:
			style = ArchitectureStyle.EAST_PAVILION
		else:
			style = ArchitectureStyle.FRONT_SHRINE

	match style:
		ArchitectureStyle.CENTRAL_UTSE:
			tex_completed = ModelTextures.get_tex(ModelTextures.SAMYE_ISOMETRIC)
		ArchitectureStyle.WEST_PAVILION:
			tex_completed = ModelTextures.get_tex(ModelTextures.SAMYE_SIDE_LEFT)
		ArchitectureStyle.EAST_PAVILION:
			tex_completed = ModelTextures.get_tex(ModelTextures.SAMYE_SIDE_RIGHT)
		_:
			tex_completed = ModelTextures.get_tex(ModelTextures.SAMYE_FRONT)


func _ensure_collision_shape() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		add_child(col)

	var rect := RectangleShape2D.new()
	rect.size = plot_size
	col.shape = rect


## Deposit resource into this building plot
func deposit_resource(type: ResourceNode.ResourceType, amount: float) -> float:
	if current_state == State.COMPLETED:
		return 0.0

	var accepted: float = 0.0
	if type == ResourceNode.ResourceType.TIMBER:
		var needed := wood_required - wood_delivered
		accepted = clampf(amount, 0.0, needed)
		wood_delivered += accepted
	else:
		var needed := stone_required - stone_delivered
		accepted = clampf(amount, 0.0, needed)
		stone_delivered += accepted

	resources_changed.emit(wood_delivered, stone_delivered)
	_check_state()
	queue_redraw()
	return accepted


## Workers spend time building after resources are delivered
func add_construction_work(amount: float) -> void:
	if current_state == State.COMPLETED:
		return

	if has_all_materials():
		current_state = State.UNDER_CONSTRUCTION
		construction_progress = minf(100.0, construction_progress + amount)
		progress_changed.emit(construction_progress)

		if construction_progress >= 100.0:
			current_state = State.COMPLETED
			building_completed.emit()

		queue_redraw()


## Called when night spirits attack and tear down stones/timber.
## `attacker_archetype` triggers the visual ability effect from the attacking Spirit's reference modal.
func dismantle(amount: float, attacker_archetype: int = -1) -> void:
	if attacker_archetype >= 0:
		active_affliction_archetype = attacker_archetype
		affliction_timer = 0.55
		if is_inside_tree():
			var stupa := get_tree().get_first_node_in_group("stupa") as Stupa
			if stupa:
				amount *= stupa.get_stone_guardian_armor_multiplier()
			var phase_mgr := get_tree().root.find_child("MonasteryPhaseManager", true, false) as MonasteryPhaseManager
			if phase_mgr:
				phase_mgr.damage_sanctity(amount * 0.18)

	if construction_progress > 0.0:
		construction_progress = maxf(0.0, construction_progress - amount)
		if construction_progress < 100.0 and current_state == State.COMPLETED:
			current_state = State.UNDER_CONSTRUCTION
		progress_changed.emit(construction_progress)
		building_dismantled.emit()
		queue_redraw()
	elif wood_delivered > 0.0 or stone_delivered > 0.0:
		wood_delivered = maxf(0.0, wood_delivered - amount * 0.5)
		stone_delivered = maxf(0.0, stone_delivered - amount * 0.5)
		resources_changed.emit(wood_delivered, stone_delivered)
		queue_redraw()
	elif attacker_archetype >= 0:
		queue_redraw()


func has_all_materials() -> bool:
	return wood_delivered >= wood_required and stone_delivered >= stone_required


func needs_resource(type: ResourceNode.ResourceType) -> bool:
	if current_state == State.COMPLETED:
		return false
	if type == ResourceNode.ResourceType.TIMBER:
		return wood_delivered < wood_required
	else:
		return stone_delivered < stone_required


func needs_work() -> bool:
	return has_all_materials() and current_state != State.COMPLETED


func is_completed() -> bool:
	return current_state == State.COMPLETED


func can_shelter_worker() -> bool:
	return is_completed() and sheltered_workers < max_shelter_capacity


func register_worker_sheltered() -> void:
	sheltered_workers += 1


func release_worker_shelter() -> void:
	sheltered_workers = maxi(0, sheltered_workers - 1)


func _check_state() -> void:
	if has_all_materials() and current_state == State.BLUEPRINT:
		current_state = State.UNDER_CONSTRUCTION


func _draw() -> void:
	var half := plot_size / 2.0
	var shake_offset := Vector2.ZERO
	if affliction_timer > 0.0:
		var shake_amp := 3.5 if active_affliction_archetype == 3 else 1.8
		shake_offset = Vector2(sin(affliction_anim_time * 7.0) * shake_amp, cos(affliction_anim_time * 5.3) * (shake_amp * 0.6))

	var rect := Rect2(-half + shake_offset, plot_size)

	# 1. Blended Octagonal Carved Stone Courtyard Terrace (replaces hard pasted rectangle card)
	_draw_blended_stone_terrace(half, shake_offset)

	if current_state == State.COMPLETED:
		# --- FULLY CONSECRATED SAMYE MONASTERY TEMPLE ---
		draw_circle(shake_offset, half.x * 1.12, Color(1.0, 0.90, 0.45, 0.14))
		draw_arc(shake_offset, half.x * 1.12, 0.0, TAU, 48, Color(1.0, 0.86, 0.35, 0.55), 2.0)

		if tex_completed:
			var draw_w := plot_size.x * (1.45 if is_central_temple else 1.35)
			var aspect := float(tex_completed.get_height()) / float(maxi(1, tex_completed.get_width()))
			var draw_h := draw_w * aspect
			var dst_rect := Rect2(Vector2(-draw_w * 0.5, half.y - draw_h + 12.0) + shake_offset, Vector2(draw_w, draw_h))
			draw_texture_rect(tex_completed, dst_rect, false)
		else:
			draw_rect(rect, Color(0.96, 0.95, 0.92, 1.0))
			draw_rect(Rect2(-half.x, -half.y, plot_size.x, 26), Color(0.68, 0.16, 0.16, 1.0))

	elif current_state == State.UNDER_CONSTRUCTION or construction_progress > 0.0:
		# --- UNDER ACTIVE CONSTRUCTION (Etched Mandala Base + Progressive Reveal + Scaffolding) ---
		var pct := clampf(construction_progress / 100.0, 0.08, 1.0)
		_draw_mandala_blueprint(half * 0.72, shake_offset, 0.42)

		if tex_completed:
			var draw_w := plot_size.x * (1.45 if is_central_temple else 1.35)
			var tex_w := float(tex_completed.get_width())
			var tex_h := float(tex_completed.get_height())
			var draw_h := draw_w * (tex_h / maxf(1.0, tex_w))

			var visible_h := draw_h * pct
			var src_h := tex_h * pct
			var src_rect := Rect2(0.0, tex_h - src_h, tex_w, src_h)
			var dst_rect := Rect2(Vector2(-draw_w * 0.5, (half.y + 12.0) - visible_h) + shake_offset, Vector2(draw_w, visible_h))
			draw_texture_rect_region(tex_completed, dst_rect, src_rect)
		else:
			var wall_height := plot_size.y * pct
			var rising_rect := Rect2(-half.x, half.y - wall_height, plot_size.x, wall_height)
			draw_rect(rising_rect, Color(0.78, 0.32, 0.22, 0.95))

		# Cedar scaffolding poles & cross-bracing
		draw_line(Vector2(-half.x - 4, half.y) + shake_offset, Vector2(-half.x - 4, -half.y) + shake_offset, Color(0.48, 0.32, 0.18, 0.85), 3.0)
		draw_line(Vector2(half.x + 4, half.y) + shake_offset, Vector2(half.x + 4, -half.y) + shake_offset, Color(0.48, 0.32, 0.18, 0.85), 3.0)
		draw_line(Vector2(-half.x - 4, 0) + shake_offset, Vector2(half.x + 4, 0) + shake_offset, Color(0.58, 0.40, 0.22, 0.70), 2.0)

	else:
		# --- BLENDED BLUEPRINT FOUNDATION (Glowing Golden Chalk Mandala on Carved Stone Pavers) ---
		_draw_mandala_blueprint(half * 0.78, shake_offset, 0.78)

	# 2. Four Corner Stone Lanterns (Warm Golden Glow during Night!)
	_draw_corner_lanterns(half, shake_offset)

	# =========================================================================
	# Spirit Attack / Destruction Overlay Based on Modal Abilities
	# =========================================================================
	if affliction_timer > 0.0 and active_affliction_archetype >= 0:
		_draw_spirit_affliction_effect(half)

	# =========================================================================
	# Sacred Rally Bell Priority Beacon (when prioritized by Guru Rinpoche [Q])
	# =========================================================================
	if is_rally_priority:
		var pulse_r := half.x * 1.05 + sin(rally_priority_timer * 6.0) * 6.0
		draw_arc(Vector2.ZERO, pulse_r, 0.0, TAU, 40, Color(1.0, 0.88, 0.25, 0.85), 3.0)
		draw_string(ThemeDB.fallback_font, Vector2(-110, -half.y - 56.0), "🔔 RALLY PRIORITY (%ds)" % int(ceilf(rally_priority_timer)), HORIZONTAL_ALIGNMENT_CENTER, 220, 12, Color(1.0, 0.92, 0.35))

	# =========================================================================
	# Prominent Floating Progress Bar & Progress Text Header
	# =========================================================================
	var header_y := -half.y - 36.0

	# 1. Building Name
	draw_string(ThemeDB.fallback_font, Vector2(-120, header_y - 18), building_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 13, Color(1.0, 0.95, 0.7))

	# 2. Progress Bar
	var bar_w := 140.0
	var bar_h := 10.0
	var bar_rect := Rect2(-bar_w / 2.0, header_y, bar_w, bar_h)

	draw_rect(bar_rect, Color(0.12, 0.12, 0.15, 0.85))
	var fill_ratio := 1.0 if current_state == State.COMPLETED else (construction_progress / 100.0)
	var fill_w := bar_w * fill_ratio
	var fill_col := Color(0.4, 0.85, 0.45) if current_state == State.COMPLETED else Color(1.0, 0.75, 0.25)
	draw_rect(Rect2(-bar_w / 2.0, header_y, fill_w, bar_h), fill_col)
	draw_rect(bar_rect, Color(0.9, 0.85, 0.7, 0.7), false, 1.0)

	# 3. Progress Percentage Text
	var status_text: String
	if current_state == State.COMPLETED:
		status_text = "100% Completed (Consecrated)"
	elif has_all_materials():
		status_text = "Constructing: %d%%" % int(construction_progress)
	else:
		status_text = "Waiting Materials (🪵 %.0f/%.0f | 🪨 %.0f/%.0f)" % [wood_delivered, wood_required, stone_delivered, stone_required]

	draw_string(ThemeDB.fallback_font, Vector2(-120, header_y + 24), status_text, HORIZONTAL_ALIGNMENT_CENTER, 240, 11, Color(1.0, 1.0, 0.9))


## Draws an integrated chamfered stone terrace floor that blends naturally into valley grass
func _draw_blended_stone_terrace(half: Vector2, shake_offset: Vector2) -> void:
	var pad := half + Vector2(14.0, 12.0)
	var bevel := 22.0
	var outer_pts := PackedVector2Array([
		Vector2(-pad.x + bevel, -pad.y), Vector2(pad.x - bevel, -pad.y),
		Vector2(pad.x, -pad.y + bevel), Vector2(pad.x, pad.y - bevel),
		Vector2(pad.x - bevel, pad.y), Vector2(-pad.x + bevel, pad.y),
		Vector2(-pad.x, pad.y - bevel), Vector2(-pad.x, -pad.y + bevel)
	])
	for idx in range(outer_pts.size()):
		outer_pts[idx] += shake_offset

	# Soft mossy ambient shadow & limestone terrace slab
	draw_circle(shake_offset + Vector2(0, 6), pad.x * 1.15, Color(0.08, 0.14, 0.10, 0.24))
	draw_colored_polygon(outer_pts, Color(0.46, 0.43, 0.36, 0.78))

	var inner_pad := half * 0.92
	var inner_bevel := 16.0
	var inner_pts := PackedVector2Array([
		Vector2(-inner_pad.x + inner_bevel, -inner_pad.y), Vector2(inner_pad.x - inner_bevel, -inner_pad.y),
		Vector2(inner_pad.x, -inner_pad.y + inner_bevel), Vector2(inner_pad.x, inner_pad.y - inner_bevel),
		Vector2(inner_pad.x - inner_bevel, inner_pad.y), Vector2(-inner_pad.x + inner_bevel, inner_pad.y),
		Vector2(-inner_pad.x, inner_pad.y - inner_bevel), Vector2(-inner_pad.x, -inner_pad.y + inner_bevel)
	])
	for idx in range(inner_pts.size()):
		inner_pts[idx] += shake_offset
	draw_colored_polygon(inner_pts, Color(0.58, 0.54, 0.45, 0.68))

	# Subtle carved perimeter curbing
	for idx in range(outer_pts.size()):
		draw_line(outer_pts[idx], outer_pts[(idx + 1) % outer_pts.size()], Color(0.84, 0.76, 0.54, 0.58), 2.0)


## Draws the sacred Samye Mandala & Dharma Wheel in glowing golden chalk directly onto stone pavers
func _draw_mandala_blueprint(radius_vec: Vector2, shake_offset: Vector2, alpha_scale: float) -> void:
	var r := minf(radius_vec.x, radius_vec.y)
	var gold := Color(0.98, 0.85, 0.36, alpha_scale)
	var soft_gold := Color(0.98, 0.85, 0.36, alpha_scale * 0.20)
	draw_circle(shake_offset, r * 0.88, soft_gold)
	draw_arc(shake_offset, r * 0.88, 0.0, TAU, 40, gold, 1.8)
	draw_arc(shake_offset, r * 0.54, 0.0, TAU, 32, gold, 1.5)
	draw_arc(shake_offset, r * 0.18, 0.0, TAU, 20, gold, 1.6)
	# Cardinal Mandala Gates & 8-spoke Dharma lines
	for i in range(8):
		var ang := float(i) * (TAU / 8.0)
		var p_in := shake_offset + Vector2(cos(ang), sin(ang)) * (r * 0.18)
		var p_out := shake_offset + Vector2(cos(ang), sin(ang)) * (r * 0.88)
		draw_line(p_in, p_out, Color(gold.r, gold.g, gold.b, alpha_scale * 0.65), 1.4)
		if i % 2 == 0:
			var gate_center := shake_offset + Vector2(cos(ang), sin(ang)) * (r * 0.94)
			draw_rect(Rect2(gate_center - Vector2(6, 6), Vector2(12, 12)), Color(gold.r, gold.g, gold.b, alpha_scale * 0.55))


## Draws 4 Corner Stone Lanterns with warm flickering amber light at Night
func _draw_corner_lanterns(half: Vector2, shake_offset: Vector2) -> void:
	var corner_offsets: Array[Vector2] = [
		Vector2(-half.x + 8.0, -half.y + 8.0),
		Vector2(half.x - 8.0, -half.y + 8.0),
		Vector2(-half.x + 8.0, half.y - 8.0),
		Vector2(half.x - 8.0, half.y - 8.0)
	]
	var flicker := 0.88 + 0.12 * sin(_lantern_phase * 2.3)
	for pos in corner_offsets:
		var p := pos + shake_offset
		draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color(0.42, 0.40, 0.36, 0.95))
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(0.68, 0.64, 0.54, 0.95))
		if _is_night_time:
			draw_circle(p, 16.0 * flicker, Color(1.0, 0.72, 0.22, 0.24))
			draw_circle(p, 4.0, Color(1.0, 0.90, 0.42, 0.96))
		else:
			draw_circle(p, 2.5, Color(0.88, 0.76, 0.42, 0.65))


## Renders archetype-specific destruction visuals matching the 4 Spirit Reference Sheets
func _draw_spirit_affliction_effect(half: Vector2) -> void:
	var intensity := clampf(affliction_timer / 0.55, 0.0, 1.0)
	var t := affliction_anim_time

	match active_affliction_archetype:
		0: # MIST_DEMON: "Creates Fog · Hides Pathways · Swirling Mist Illusions"
			for i in range(6):
				var ang := float(i) * (TAU / 6.0) + t * 0.45
				var r_dist := half.x * (0.42 + 0.22 * sin(t + float(i)))
				var p := Vector2(cos(ang) * r_dist, sin(ang) * r_dist * 0.65 - 10.0)
				draw_circle(p, 28.0 + 6.0 * sin(t * 1.5 + float(i)), Color(0.55, 0.62, 0.78, 0.34 * intensity))
				draw_circle(p + Vector2(6, -4), 18.0, Color(0.88, 0.91, 0.98, 0.28 * intensity))
			draw_arc(Vector2(0, -8), half.x * 0.85, t * 0.5, t * 0.5 + PI * 1.35, 32, Color(0.75, 0.82, 0.96, 0.55 * intensity), 3.0)

		1: # FIRE_IMP: "Uncontrolled Sparks · Runs Wildly · Reacts Strongly to Frustration"
			draw_circle(Vector2(0, 6), half.x * 0.82, Color(0.78, 0.16, 0.12, 0.22 * intensity))
			for i in range(8):
				var ang := float(i) * (TAU / 8.0) + t * 1.2
				var burst_r := half.x * (0.35 + fmod(t * 0.55 + float(i) * 0.17, 0.65))
				var spark_pos := Vector2(cos(ang) * burst_r, sin(ang) * burst_r * 0.7 - 14.0)
				draw_circle(spark_pos, 7.5, Color(0.94, 0.47, 0.12, 0.75 * intensity))
				draw_circle(spark_pos + Vector2(0, -5), 4.0, Color(1.0, 0.90, 0.32, 0.90 * intensity))
				# Uncontrolled spark streak
				var tail := spark_pos - Vector2(cos(ang) * 14.0, sin(ang) * 10.0 - 12.0)
				draw_line(spark_pos, tail, Color(1.0, 0.55, 0.15, 0.80 * intensity), 2.2)

		2: # SHADOW_CAVE: "Creates Darker Shadows · Unstable Crystal Energy · Floating Shards"
			draw_circle(Vector2(0, 0), half.x * 0.90, Color(0.10, 0.08, 0.14, 0.42 * intensity))
			for i in range(5):
				var ang := float(i) * (TAU / 5.0) - t * 0.8
				var shard_pos := Vector2(cos(ang) * half.x * 0.68, sin(ang) * half.y * 0.52 - 12.0)
				# Floating purple crystal shard diamond
				var shard_pts := PackedVector2Array([
					shard_pos + Vector2(0, -10),
					shard_pos + Vector2(6, 0),
					shard_pos + Vector2(0, 10),
					shard_pos + Vector2(-6, 0)
				])
				draw_colored_polygon(shard_pts, Color(0.61, 0.36, 0.88, 0.82 * intensity))
				# Unstable crystal lightning arc toward center
				var mid := (shard_pos + Vector2(0, -8)) * 0.5 + Vector2(sin(t * 3.0 + float(i)) * 10.0, cos(t * 2.5 + float(i)) * 8.0)
				draw_line(shard_pos, mid, Color(0.82, 0.62, 1.0, 0.85 * intensity), 2.0)
				draw_line(mid, Vector2(0, -8), Color(0.61, 0.36, 0.88, 0.75 * intensity), 2.0)

		3: # STONE_GIANT: "Cracked Stone Hammer · Rubble & Fallen Stones · Seismic Force"
			var shock_r := half.x * (0.35 + fmod(t * 0.45, 0.75))
			draw_arc(Vector2(0, 12), shock_r, 0.0, TAU, 36, Color(0.48, 0.30, 0.18, 0.72 * intensity), 3.5)
			draw_arc(Vector2(0, 12), shock_r * 0.68, 0.0, TAU, 32, Color(0.40, 0.38, 0.35, 0.65 * intensity), 2.5)
			for i in range(6):
				var ang := float(i) * (TAU / 6.0) + 0.3
				var rock_r := half.x * (0.45 + 0.18 * absf(sin(t + float(i))))
				var rpos := Vector2(cos(ang) * rock_r, sin(ang) * rock_r * 0.6 + 8.0)
				draw_rect(Rect2(rpos - Vector2(6, 5), Vector2(12, 10)), Color(0.39, 0.38, 0.35, 0.88 * intensity))
				draw_rect(Rect2(rpos - Vector2(4, 5), Vector2(6, 4)), Color(0.35, 0.41, 0.20, 0.82 * intensity))
