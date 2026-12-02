class_name TacticalOverlay
extends Control

## Tactical HUD Overlay & Cross-Platform Touch Controller for Samye Monastery:
## 1. Off-Screen & Directional Raid Warning Indicators when Night Spirits attack temples
##    (or early spirit radar when the Stupa's Clear Sky Guardian Boon is active).
## 2. Interactive Mobile / Touch Controls (Virtual Joystick + Chant/Purify, Rally Bell, and Lore buttons),
##    auto-enabled on touch screens or toggleable anytime on Desktop via [T].

var touch_controls_visible: bool = false
var joystick_center: Vector2 = Vector2(120.0, 590.0)
var joystick_radius: float = 58.0
var joystick_knob_offset: Vector2 = Vector2.ZERO
var is_dragging_joystick: bool = false

var raid_pulse_phase: float = 0.0
var active_raid_alerts: Array[Dictionary] = []
var _had_alerts_last_frame: bool = false
var _cycle_timer: DayNightCycle = null
var _phase_manager: MonasteryPhaseManager = null
var _grid_pulse_phase: float = 0.0

var touch_btn_container: HBoxContainer = null
var chant_btn: Button = null
var rally_btn: Button = null
var lore_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	touch_controls_visible = DisplayServer.is_touchscreen_available()
	_cycle_timer = GameClock
	_phase_manager = PhaseManager
	if _cycle_timer:
		_cycle_timer.day_started.connect(func(_day: int) -> void:
			active_raid_alerts.clear()
			_had_alerts_last_frame = false
			queue_redraw()
		)
	_build_touch_buttons()


func _build_touch_buttons() -> void:
	touch_btn_container = HBoxContainer.new()
	touch_btn_container.name = "TouchActionButtons"
	touch_btn_container.alignment = BoxContainer.ALIGNMENT_END
	touch_btn_container.add_theme_constant_override("separation", 12)
	touch_btn_container.anchor_left = 1.0
	touch_btn_container.anchor_top = 1.0
	touch_btn_container.anchor_right = 1.0
	touch_btn_container.anchor_bottom = 1.0
	touch_btn_container.offset_left = -430.0
	touch_btn_container.offset_top = -92.0
	touch_btn_container.offset_right = -24.0
	touch_btn_container.offset_bottom = -24.0
	add_child(touch_btn_container)

	chant_btn = _create_styled_touch_button("â˜¸ï¸ Chant / Purify", Color(0.95, 0.78, 0.22))
	chant_btn.pressed.connect(func() -> void:
		var player := get_tree().get_first_node_in_group("player") as GuruPlayer
		if player:
			player.execute_primary_action()
	)
	touch_btn_container.add_child(chant_btn)

	rally_btn = _create_styled_touch_button("ðŸ”” Rally Monks [Q]", Color(0.35, 0.82, 0.95))
	rally_btn.pressed.connect(func() -> void:
		var player := get_tree().get_first_node_in_group("player") as GuruPlayer
		if player:
			player.ring_sacred_rally_bell()
	)
	touch_btn_container.add_child(rally_btn)

	lore_btn = _create_styled_touch_button("ðŸ“œ Models [L]", Color(0.85, 0.65, 0.98))
	lore_btn.pressed.connect(func() -> void:
		var modal := get_parent().get_node_or_null("SacredLoreModal") as SacredLoreModal
		if modal:
			modal.toggle_modal()
	)
	touch_btn_container.add_child(lore_btn)

	touch_btn_container.visible = touch_controls_visible


func _create_styled_touch_button(label_text: String, border_col: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(126, 56)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.09, 0.14, 0.88)
	style.border_color = border_col
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	btn.add_theme_stylebox_override("normal", style)
	return btn


func toggle_touch_controls() -> void:
	touch_controls_visible = not touch_controls_visible
	if touch_btn_container:
		touch_btn_container.visible = touch_controls_visible
	if not touch_controls_visible:
		is_dragging_joystick = false
		joystick_knob_offset = Vector2.ZERO
		var player := get_tree().get_first_node_in_group("player") as GuruPlayer
		if player:
			player.virtual_move_input = Vector2.ZERO
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.is_action("toggle_touch_controls"):
			toggle_touch_controls()
			get_viewport().set_input_as_handled()
			return

	if not touch_controls_visible:
		return

	var vp_size := get_viewport_rect().size
	joystick_center = Vector2(116.0, vp_size.y - 106.0)

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.position.distance_to(joystick_center) <= joystick_radius * 1.45:
				is_dragging_joystick = true
				_update_joystick_from_screen_pos(mb.position)
				get_viewport().set_input_as_handled()
			elif not mb.pressed and is_dragging_joystick:
				is_dragging_joystick = false
				joystick_knob_offset = Vector2.ZERO
				_apply_joystick_to_player()
				queue_redraw()
	elif event is InputEventMouseMotion and is_dragging_joystick:
		var mm := event as InputEventMouseMotion
		_update_joystick_from_screen_pos(mm.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and st.position.distance_to(joystick_center) <= joystick_radius * 1.45:
			is_dragging_joystick = true
			_update_joystick_from_screen_pos(st.position)
		elif not st.pressed and is_dragging_joystick:
			is_dragging_joystick = false
			joystick_knob_offset = Vector2.ZERO
			_apply_joystick_to_player()
			queue_redraw()
	elif event is InputEventScreenDrag and is_dragging_joystick:
		var sd := event as InputEventScreenDrag
		_update_joystick_from_screen_pos(sd.position)


func _update_joystick_from_screen_pos(screen_pos: Vector2) -> void:
	joystick_knob_offset = (screen_pos - joystick_center).limit_length(joystick_radius)
	_apply_joystick_to_player()
	queue_redraw()


func _apply_joystick_to_player() -> void:
	var player := get_tree().get_first_node_in_group("player") as GuruPlayer
	if player:
		player.virtual_move_input = (joystick_knob_offset / maxf(1.0, joystick_radius)).limit_length(1.0)


func _process(delta: float) -> void:
	raid_pulse_phase += delta * 6.0

	# Animate grid pulse phase for defense grid visuals
	_grid_pulse_phase = fmod(_grid_pulse_phase + delta * 1.8, TAU)

	_collect_raid_alerts()
	var has_alerts := not active_raid_alerts.is_empty()
	var is_defending := _phase_manager != null and _phase_manager.can_place_defenders()
	if has_alerts or _had_alerts_last_frame or touch_controls_visible or is_defending:
		queue_redraw()
	_had_alerts_last_frame = has_alerts


func _collect_raid_alerts() -> void:
	active_raid_alerts.clear()
	if not is_inside_tree():
		return

	if _cycle_timer == null:
		_cycle_timer = GameClock
	if _cycle_timer and not _cycle_timer.is_night():
		return

	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return

	var vp_rect := get_viewport_rect()
	var center_screen := vp_rect.size * 0.5
	var canvas_xform := get_viewport().get_canvas_transform()

	# 1. Alert for any off-screen (or distant) BuildingPlot actively taking spirit damage at Night
	for node in get_tree().get_nodes_in_group("building_plots"):
		var plot := node as BuildingPlot
		if plot and plot.affliction_timer > 0.0:
			var screen_pos := canvas_xform * plot.global_position
			if not vp_rect.grow(-72.0).has_point(screen_pos):
				var short_name := plot.building_name.split(" (")[0]
				active_raid_alerts.append({
					"screen_pos": screen_pos,
					"dir": (screen_pos - center_screen).normalized(),
					"label": "âš ï¸ %s Under Attack!" % short_name,
					"color": Color(1.0, 0.38, 0.30, 0.95)
				})

	# 2. If Clear Sky Guardian Boon is active at Night, show early radar pips for off-screen incoming spirits
	var stupa := get_tree().get_first_node_in_group("stupa") as Stupa
	if stupa and stupa.has_clear_sky_boon():
		for s_node in get_tree().get_nodes_in_group("spirits"):
			var spirit := s_node as CorruptedSpirit
			if spirit and spirit.visible and not spirit.is_subjugated and not spirit.is_ascended:
				var sp_screen := canvas_xform * spirit.global_position
				if not vp_rect.grow(-48.0).has_point(sp_screen):
					active_raid_alerts.append({
						"screen_pos": sp_screen,
						"dir": (sp_screen - center_screen).normalized(),
						"label": "â˜ï¸ Spirit Sighted",
						"color": Color(0.55, 0.88, 1.0, 0.88)
					})


func _draw() -> void:
	var vp_size := get_viewport_rect().size
	var center := vp_size * 0.5

	# 1. Draw Directional Raid Warning Arrows & Badges along viewport perimeter
	for alert in active_raid_alerts:
		var dir: Vector2 = alert["dir"]
		var col: Color = alert["color"]
		var pulse := 0.65 + 0.35 * sin(raid_pulse_phase)
		col.a *= pulse

		var edge_dist := minf(vp_size.x * 0.42, vp_size.y * 0.40)
		var badge_pos := center + dir * edge_dist
		badge_pos.x = clampf(badge_pos.x, 76.0, vp_size.x - 76.0)
		badge_pos.y = clampf(badge_pos.y, 64.0, vp_size.y - 64.0)

		var tip := badge_pos + dir * 16.0
		var perp := Vector2(-dir.y, dir.x)
		var tri := PackedVector2Array([
			tip,
			badge_pos - dir * 6.0 + perp * 10.0,
			badge_pos - dir * 6.0 - perp * 10.0
		])
		draw_colored_polygon(tri, col)
		draw_circle(badge_pos, 14.0, Color(0.10, 0.08, 0.14, 0.82 * pulse))
		draw_arc(badge_pos, 14.0, 0.0, TAU, 24, col, 2.2)
		draw_string(ThemeDB.fallback_font, badge_pos + Vector2(-120.0, 28.0), String(alert["label"]), HORIZONTAL_ALIGNMENT_CENTER, 240, 11, col)

	# 2. Draw Virtual Touch Joystick when enabled ([T] or touchscreen)
	if touch_controls_visible:
		joystick_center = Vector2(116.0, vp_size.y - 106.0)
		draw_circle(joystick_center, joystick_radius, Color(0.10, 0.09, 0.14, 0.62))
		draw_arc(joystick_center, joystick_radius, 0.0, TAU, 36, Color(0.95, 0.80, 0.32, 0.78), 2.5)
		var knob_pos := joystick_center + joystick_knob_offset
		draw_circle(knob_pos, 24.0, Color(0.98, 0.85, 0.35, 0.88))
		draw_arc(knob_pos, 24.0, 0.0, TAU, 24, Color(1.0, 0.96, 0.75, 0.95), 2.0)
		draw_string(ThemeDB.fallback_font, joystick_center + Vector2(-60.0, joystick_radius + 20.0), "Touch Move [T]", HORIZONTAL_ALIGNMENT_CENTER, 120, 11, Color(1.0, 0.92, 0.65, 0.85))

	# 3. Draw Defense Grid during Night phase
	_draw_defense_grid()

## Draws the sacred defense grid, purification field rings, and guardian icons
## atop the HUD layer during the Night (DEFENDING) phase.
## World coordinates are projected to screen space via the viewport canvas transform.
func _draw_defense_grid() -> void:
	if _phase_manager == null or not _phase_manager.can_place_defenders():
		return

	var canvas_xform := get_viewport().get_canvas_transform()
	if canvas_xform == null:
		return

	var half_cell := _phase_manager.grid_cell_size * 0.5
	var field_color := _phase_manager.field_color

	# 1. Draw grid cells
	for row in range(_phase_manager.grid_rows):
		for col in range(_phase_manager.grid_columns):
			var world_tl := _phase_manager.grid_to_world(Vector2i(col, row)) - Vector2(half_cell, half_cell)
			var screen_tl := canvas_xform * world_tl
			var screen_size: Vector2 = canvas_xform.get_scale() * Vector2(_phase_manager.grid_cell_size, _phase_manager.grid_cell_size)
			var screen_rect := Rect2(screen_tl, Vector2(absf(screen_size.x), absf(screen_size.y)))

			if _phase_manager.is_cell_occupied(col, row):
				var pulse := 0.75 + 0.25 * sin(_grid_pulse_phase + float(col + row) * 0.9)
				var occ_col := Color(field_color.r, field_color.g, field_color.b, field_color.a * pulse * 0.45)
				draw_rect(screen_rect, occ_col)
				draw_rect(screen_rect, Color(field_color.r, field_color.g, field_color.b, field_color.a * pulse), false, 1.6)
			else:
				draw_rect(screen_rect, Color(0.25, 0.22, 0.30, 0.18))
				draw_rect(screen_rect, Color(0.45, 0.55, 0.70, 0.30), false, 1.0)

	# 2. Draw purification field rings for each active defender
	for def_data in _phase_manager.get_defender_data_for_overlay():
		var gpos := Vector2i(int(def_data.get("grid_col", 0)), int(def_data.get("grid_row", 0)))
		var world_center := _phase_manager.grid_to_world(gpos)
		var screen_center := canvas_xform * world_center

		var energy_ratio := float(def_data.get("field_energy", 0.0)) / maxf(0.01, _phase_manager.max_field_energy)
		var pulse := 0.80 + 0.20 * sin(_grid_pulse_phase + float(gpos.x + gpos.y) * 1.2)
		var ring_alpha := field_color.a * energy_ratio * pulse

		# Scale radius from world units to screen units via canvas transform
		var scale_radius: float = canvas_xform.get_scale().x * _phase_manager.purification_field_radius

		# Ground glow
		draw_circle(screen_center, scale_radius * 0.30, Color(field_color.r, field_color.g, field_color.b, 0.12 * energy_ratio))

		# Outer ring
		draw_arc(screen_center, scale_radius * 0.30, 0.0, TAU, 36, Color(field_color.r, field_color.g, field_color.b, ring_alpha), 2.2)

		# Inner luminous ring
		var inner_radius: float = scale_radius * 0.14
		draw_arc(screen_center, inner_radius, _grid_pulse_phase, _grid_pulse_phase + PI * 1.2, 24, Color(0.85, 0.95, 1.0, ring_alpha * 0.70), 2.0)

		# Archetype-specific color tint for the core
		var arch := int(def_data.get("archetype", 0))
		var arch_colors := [
			Color(0.48, 0.82, 1.0, 0.50),  # MIST -> Blue
			Color(1.0, 0.68, 0.22, 0.50),  # FIRE -> Orange
			Color(0.72, 0.62, 1.0, 0.50),  # SHADOW -> Purple
			Color(0.88, 0.78, 0.36, 0.50)   # STONE -> Gold
		]
		var accent: Color = arch_colors[clampi(arch, 0, 3)]
		draw_circle(screen_center, 8.0, Color(accent.r, accent.g, accent.b, ring_alpha * 0.55))

	# 3. Label showing number of placed defenders
	var count := _phase_manager.get_defender_count()
	if count > 0:
		var grid_w := float(_phase_manager.grid_columns) * _phase_manager.grid_cell_size
		var grid_h := float(_phase_manager.grid_rows) * _phase_manager.grid_cell_size
		var label_world := Vector2(
			_phase_manager.grid_origin.x + grid_w * 0.5,
			_phase_manager.grid_origin.y + grid_h + 10.0
		)
		var label_screen := canvas_xform * label_world
		draw_string(ThemeDB.fallback_font, label_screen, "⚜ Dharmapala Defenders: %d" % count, HORIZONTAL_ALIGNMENT_CENTER, 280, 13, Color(field_color.r, field_color.g, field_color.b, 0.82))

