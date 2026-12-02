class_name GuruPlayer
extends CharacterBody2D

## Player controller for Guru Padmasambhava (Guru Rinpoche).
## - Day Phase: Chants "Om Ma Ni Pema Hom" to empower nearby craftsmen (2x speed) and aid construction.
## - Night Phase: Pulses the Purification Aura to pacify corrupted spirits into Dharmapalas.
## - Visuals: Uses 4-directional turnaround sprites extracted via the `samye-visual-models` skill.

enum FacingDirection {
	DOWN,
	UP,
	LEFT,
	RIGHT
}

@export_group("Movement & Mantra")
@export var speed: float = 300.0
@export var guru_build_power: float = 35.0 ## Extra building speed when Guru aids workers
@export var mantra_radius: float = 220.0
@export var mantra_boost_duration: float = 3.0

@export_group("Visual Presentation")
@export var base_sprite_scale: Vector2 = Vector2(0.24, 0.24)
@export var sprite_foot_offset: Vector2 = Vector2(0.0, -34.0)

@onready var aura: PurificationAura = get_node_or_null("PurificationAura") as PurificationAura
@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
@onready var camera: Camera2D = get_node_or_null("Camera2D") as Camera2D

var cycle_timer: DayNightCycle = null
var audio_manager: MonasteryAudio = null
var is_helping_build: bool = false
var mantra_wave_progress: float = 1.0 ## 0.0 to 1.0 when chanting
var mantra_text_progress: float = 1.0 ## 0.0 to 1.0 for floating chant
var rally_wave_progress: float = 1.0  ## 0.0 to 1.0 when ringing Sacred Rally Bell [Q]

var current_facing: FacingDirection = FacingDirection.DOWN
var directional_textures: Dictionary = {}
var walk_anim_time: float = 0.0

## Touch / Mobile virtual joystick input vector (-1..1)
var virtual_move_input: Vector2 = Vector2.ZERO

## Camera trauma / screen shake state
var shake_intensity: float = 0.0
var shake_timer: float = 0.0
var active_rally_target: Node2D = null
var aura_night_light: PointLight2D = null

## Eight Manifestations stance system
var current_manifestation: int = 0
var stance_switch_cooldown: float = 0.0
var stance_label_progress: float = 1.0
var active_stance_name: String = "COMPASSION"
var _manifestation_frames: SpriteFrames = null
var _overlay_sprite: Sprite2D = null


func _ready() -> void:
	add_to_group("player")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	cycle_timer = GameClock
	audio_manager = TempleAudio

	_setup_guru_turnaround_sprites()
	_setup_guru_night_light()


func _setup_guru_night_light() -> void:
	aura_night_light = PointLight2D.new()
	aura_night_light.name = "GuruAuraNightLight"
	aura_night_light.texture = ModelTextures.create_radial_glow_texture(256)
	aura_night_light.texture_scale = 2.4
	aura_night_light.color = Color(1.0, 0.90, 0.52, 1.0)
	aura_night_light.energy = 0.0
	add_child(aura_night_light)
	if cycle_timer:
		cycle_timer.phase_changed.connect(func(phase: DayNightCycle.Phase) -> void:
			if aura_night_light:
				var tw := create_tween()
				tw.tween_property(aura_night_light, "energy", 0.90 if phase == DayNightCycle.Phase.NIGHT else 0.0, 0.7)
		)
		aura_night_light.energy = 0.90 if cycle_timer.is_night() else 0.0


func _setup_guru_turnaround_sprites() -> void:
	directional_textures[FacingDirection.DOWN] = ModelTextures.get_tex(ModelTextures.GURU_FRONT)
	directional_textures[FacingDirection.UP] = ModelTextures.get_tex(ModelTextures.GURU_BACK)
	directional_textures[FacingDirection.LEFT] = ModelTextures.get_tex(ModelTextures.GURU_LEFT)
	directional_textures[FacingDirection.RIGHT] = ModelTextures.get_tex(ModelTextures.GURU_RIGHT)

	_apply_facing_texture(FacingDirection.DOWN)
	if sprite:
		sprite.scale = base_sprite_scale
		sprite.position = sprite_foot_offset

	# Paper doll overlay: child Sprite2D for manifestation stance visuals
	_overlay_sprite = Sprite2D.new()
	_overlay_sprite.name = "ManifestationOverlay"
	_overlay_sprite.scale = base_sprite_scale
	_overlay_sprite.position = sprite_foot_offset
	_overlay_sprite.z_index = 1  # Always on top of base sprite
	add_child(_overlay_sprite)


func _apply_facing_texture(facing: FacingDirection) -> void:
	current_facing = facing
	if sprite == null:
		return
	var tex := directional_textures.get(facing) as Texture2D
	if tex:
		sprite.texture = tex


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action("rally_bell") and event.is_pressed() and not event.is_echo():
		ring_sacred_rally_bell()
		return

	if event.is_action("lore_manifestation_switch") and event.is_pressed() and not event.is_echo():
		SwitchManifestation()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			ring_sacred_rally_bell(get_global_mouse_position())
			return

	var is_action_key := event.is_action("purify") or event.is_action("ui_accept")
	if not is_action_key:
		return

	if event.is_pressed() and not event.is_echo():
		execute_primary_action()
	elif not event.is_pressed():
		is_helping_build = false

func SwitchManifestation() -> void:
	if stance_switch_cooldown > 0.0:
		return

	current_manifestation = (current_manifestation + 1) % 8
	var manifest := Manifestation.ManifestationData.get(current_manifestation) as Dictionary
	if manifest.is_empty():
		return

	active_stance_name = manifest.name
	stance_label_progress = 0.0

	# Set cooldown from the manifestation data, default 5.0 seconds
	stance_switch_cooldown = float(manifest.get("cooldown", 5.0))

	# Load overlay SpriteFrames resource (the .tres file) properly
	var overlay_path: String = "res://resources/manifestations/" + manifest.sprite_overlay + ".tres"
	if ResourceLoader.exists(overlay_path):
		_manifestation_frames = load(overlay_path) as SpriteFrames
	else:
		# Fallback: try with just the name for editor environments
		_manifestation_frames = load(overlay_path) as SpriteFrames

	# Apply the overlay texture to the paper doll sprite
	_apply_manifestation_overlay(current_facing)

	# Notify the HUD about the stance change if it exists
	if is_inside_tree():
		var hud := get_tree().get_first_node_in_group("hud_node") as Node2D
		if hud and hud.has_method("set_active_stance"):
			hud.call("set_active_stance", active_stance_name)
	queue_redraw()


func _get_manifestation_texture_for_facing(facing: FacingDirection) -> Texture2D:
	if _manifestation_frames == null:
		return null
	var anim_name := ""
	match facing:
		FacingDirection.DOWN:
			anim_name = "idle_down"
		FacingDirection.UP:
			anim_name = "idle_up"
		FacingDirection.LEFT:
			anim_name = "idle_left"
		FacingDirection.RIGHT:
			anim_name = "idle_right"
	if _manifestation_frames.has_animation(anim_name):
		return _manifestation_frames.get_frame_texture(anim_name, 0) as Texture2D
	return null


## Sets the paper-doll overlay sprite to the current manifestation's directional texture.
## The base sprite is never modified — only the overlay child Sprite2D changes.
func _apply_manifestation_overlay(facing: FacingDirection) -> void:
	if _overlay_sprite == null:
		return
	if _manifestation_frames == null:
		_overlay_sprite.texture = null
		return
	var tex := _get_manifestation_texture_for_facing(facing)
	_overlay_sprite.texture = tex


## Triggers the active phase action (Day Mantra / Build or Night Vajra Purification Pulse)
func execute_primary_action() -> void:
	var is_day := cycle_timer.is_day() if cycle_timer else true
	trigger_mantra_chant()

	if is_day:
		is_helping_build = true
		chant_daytime_mantra()
	else:
		if aura and aura.trigger_pulse():
			trigger_camera_shake(4.2, 0.20)


## Rings the Sacred Rally Bell [Q] to prioritize the nearest unfinished temple or resource node
func ring_sacred_rally_bell(origin_override: Vector2 = Vector2.INF) -> Node2D:
	var search_pos := global_position if origin_override == Vector2.INF else origin_override
	rally_wave_progress = 0.0
	if audio_manager:
		audio_manager.play_mantra_chime()
	queue_redraw()

	if not is_inside_tree():
		return null

	var best_target: Node2D = null
	var best_dist := 340.0

	for node in get_tree().get_nodes_in_group("building_plots"):
		var plot := node as BuildingPlot
		if plot and not plot.is_completed():
			var d := search_pos.distance_to(plot.global_position)
			if d < best_dist:
				best_dist = d
				best_target = plot

	for node in get_tree().get_nodes_in_group("resource_nodes"):
		var rnode := node as ResourceNode
		if rnode and rnode.is_available():
			var d := search_pos.distance_to(rnode.global_position)
			if d < best_dist:
				best_dist = d
				best_target = rnode

	# Fallback to any unfinished building plot if none was within 340px
	if best_target == null:
		best_dist = 999999.0
		for node in get_tree().get_nodes_in_group("building_plots"):
			var plot := node as BuildingPlot
			if plot and not plot.is_completed():
				var d := search_pos.distance_to(plot.global_position)
				if d < best_dist:
					best_dist = d
					best_target = plot

	# Clear previous rally beacons and activate the new one
	for node in get_tree().get_nodes_in_group("building_plots"):
		var plot := node as BuildingPlot
		if plot and plot.has_method("set_rally_priority"):
			plot.set_rally_priority(plot == best_target, 20.0)
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		var rnode := node as ResourceNode
		if rnode and rnode.has_method("set_rally_priority"):
			rnode.set_rally_priority(rnode == best_target, 20.0)

	active_rally_target = best_target
	if best_target != null:
		for w in get_tree().get_nodes_in_group("workers"):
			var worker := w as SamyeWorker
			if worker and worker.has_method("assign_rally_target"):
				worker.assign_rally_target(best_target)

	return best_target


## Applies subtle screen-shake trauma to the player Camera2D
func trigger_camera_shake(intensity: float = 4.0, duration: float = 0.20) -> void:
	shake_intensity = maxf(shake_intensity, intensity)
	shake_timer = maxf(shake_timer, duration)


## Plays sacred singing bowl sound and spawns the floating chant "Om Ma Ni Pema Hom"
func trigger_mantra_chant() -> void:
	if audio_manager:
		audio_manager.play_mantra_chime()
	mantra_text_progress = 0.0
	queue_redraw()


## Chants the sacred mantra to double workers' actions for `mantra_boost_duration` seconds!
func chant_daytime_mantra() -> void:
	mantra_wave_progress = 0.0
	queue_redraw()

	var workers := get_tree().get_nodes_in_group("workers")
	for w in workers:
		var worker := w as SamyeWorker
		if worker and global_position.distance_to(worker.global_position) <= mantra_radius:
			worker.apply_mantra_boost(mantra_boost_duration)


func _process(delta: float) -> void:
	var needs_redraw := false

	if mantra_wave_progress < 1.0:
		mantra_wave_progress = minf(1.0, mantra_wave_progress + delta / 0.45)
		needs_redraw = true

	if mantra_text_progress < 1.0:
		mantra_text_progress = minf(1.0, mantra_text_progress + delta / 1.1)
		needs_redraw = true

	if rally_wave_progress < 1.0:
		rally_wave_progress = minf(1.0, rally_wave_progress + delta / 0.55)
		needs_redraw = true

	if stance_switch_cooldown > 0.0:
		stance_switch_cooldown = maxf(0.0, stance_switch_cooldown - delta)
		needs_redraw = true

	if stance_label_progress < 1.0:
		stance_label_progress = minf(1.0, stance_label_progress + delta / 1.4)
		needs_redraw = true

	if shake_timer > 0.0:
		shake_timer = maxf(0.0, shake_timer - delta)
		if camera:
			camera.offset = Vector2(
				randf_range(-shake_intensity, shake_intensity),
				randf_range(-shake_intensity, shake_intensity)
			)
		if shake_timer <= 0.0:
			shake_intensity = 0.0
			if camera:
				camera.offset = Vector2.ZERO

	if needs_redraw:
		queue_redraw()


func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if virtual_move_input.length_squared() > 0.01:
		direction = (direction + virtual_move_input).limit_length(1.0)
	velocity = direction * speed
	move_and_slide()

	_update_directional_sprite(direction, delta)

	# If holding Space near a building plot during Day, help construct it
	if is_helping_build and cycle_timer and cycle_timer.is_day():
		var plot := _get_nearest_building_plot(150.0)
		if plot and plot.needs_work():
			plot.add_construction_work(guru_build_power * delta)


func _update_directional_sprite(direction: Vector2, delta: float) -> void:
	if sprite == null:
		return

	if direction.length_squared() > 0.01:
		walk_anim_time += delta * 10.0
		if absf(direction.x) > absf(direction.y):
			_apply_facing_texture(FacingDirection.LEFT if direction.x < 0.0 else FacingDirection.RIGHT)
		else:
			_apply_facing_texture(FacingDirection.UP if direction.y < 0.0 else FacingDirection.DOWN)

		var bob := sin(walk_anim_time) * 2.5
		sprite.position = sprite_foot_offset + Vector2(0.0, bob)
		sprite.scale = base_sprite_scale * Vector2(1.0, 1.0 + sin(walk_anim_time * 2.0) * 0.02)

		# Sync overlay sprite to match base position & scale
		_apply_manifestation_overlay(current_facing)
		if _overlay_sprite:
			_overlay_sprite.position = sprite.position
			_overlay_sprite.scale = sprite.scale
	else:
		walk_anim_time += delta * 2.5
		var breath := sin(walk_anim_time) * 0.015
		sprite.position = sprite_foot_offset
		sprite.scale = base_sprite_scale * Vector2(1.0 - breath * 0.5, 1.0 + breath)

		# Sync overlay sprite to match base position & scale
		_apply_manifestation_overlay(current_facing)
		if _overlay_sprite:
			_overlay_sprite.position = sprite.position
			_overlay_sprite.scale = sprite.scale


func _get_nearest_building_plot(max_dist: float) -> BuildingPlot:
	var best_plot: BuildingPlot = null
	var best_dist := max_dist

	for node in get_tree().get_nodes_in_group("building_plots"):
		var plot := node as BuildingPlot
		if plot:
			var dist := global_position.distance_to(plot.global_position)
			if dist < best_dist:
				best_dist = dist
				best_plot = plot

	return best_plot


func _draw() -> void:
	# Subtle golden lotus ground shadow/halo beneath Guru Rinpoche's boots
	draw_circle(Vector2(0, 18), 22.0, Color(1.0, 0.9, 0.45, 0.22))
	draw_arc(Vector2(0, 18), 22.0, 0.0, TAU, 32, Color(1.0, 0.85, 0.3, 0.55), 1.5)

	# Expanding golden wave when chanting mantra by day
	if mantra_wave_progress < 1.0:
		var r := mantra_radius * ease(mantra_wave_progress, 0.25)
		var alpha := (1.0 - mantra_wave_progress) * 0.9
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(1.0, 0.9, 0.3, alpha), 3.0)
		draw_circle(Vector2.ZERO, r * 0.35, Color(1.0, 0.95, 0.5, alpha * 0.25))

	# Expanding Dharma Bell wave when ringing Sacred Rally Bell [Q]
	if rally_wave_progress < 1.0:
		var rr := 180.0 * ease(rally_wave_progress, 0.3)
		var r_alpha := (1.0 - rally_wave_progress) * 0.92
		draw_arc(Vector2.ZERO, rr, 0.0, TAU, 40, Color(0.98, 0.78, 0.22, r_alpha), 3.2)
		draw_arc(Vector2.ZERO, rr * 0.65, 0.0, TAU, 32, Color(1.0, 0.95, 0.55, r_alpha * 0.75), 2.0)

	# Floating Sacred Chant: "Om Ma Ni Pema Hom"
	if mantra_text_progress < 1.0:
		var float_y := -96.0 - (mantra_text_progress * 42.0)
		var alpha := (1.0 - mantra_text_progress)
		var chant_text := "Om Ma Ni Pema Hom"

		# Glowing background aura for the text
		var bg_rect := Rect2(-95, float_y - 14, 190, 22)
		draw_rect(bg_rect, Color(0.15, 0.1, 0.05, alpha * 0.75))
		draw_rect(bg_rect, Color(1.0, 0.85, 0.2, alpha * 0.85), false, 1.5)

		# Radiant golden mantra text
		draw_string(ThemeDB.fallback_font, Vector2(-90, float_y + 2), chant_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, Color(1.0, 0.95, 0.5, alpha))

	# Floating Manifestation Stance Name (when switching stances)
	if stance_label_progress < 1.0:
		var s_float_y := -128.0 - (stance_label_progress * 32.0)
		var s_alpha := (1.0 - stance_label_progress)

		# Azure wisdom background aura for the stance name
		var s_bg := Rect2(-120, s_float_y - 16, 240, 24)
		draw_rect(s_bg, Color(0.08, 0.12, 0.18, s_alpha * 0.70))
		draw_rect(s_bg, Color(0.40, 0.75, 1.0, s_alpha * 0.82), false, 1.8)

		# Radiant cyan-light manifestation name
		draw_string(ThemeDB.fallback_font, Vector2(0, s_float_y + 2), "✨ " + active_stance_name + " ✨", HORIZONTAL_ALIGNMENT_CENTER, 240, 16, Color(0.55, 0.88, 1.0, s_alpha))

