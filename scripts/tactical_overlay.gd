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

var touch_btn_container: HBoxContainer = null
var chant_btn: Button = null
var rally_btn: Button = null
var lore_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	touch_controls_visible = DisplayServer.is_touchscreen_available()
	_cycle_timer = get_tree().root.find_child("DayNightCycle", true, false) as DayNightCycle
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

	chant_btn = _create_styled_touch_button("☸️ Chant / Purify", Color(0.95, 0.78, 0.22))
	chant_btn.pressed.connect(func() -> void:
		var player := get_tree().get_first_node_in_group("player") as GuruPlayer
		if player:
			player.execute_primary_action()
	)
	touch_btn_container.add_child(chant_btn)

	rally_btn = _create_styled_touch_button("🔔 Rally Monks [Q]", Color(0.35, 0.82, 0.95))
	rally_btn.pressed.connect(func() -> void:
		var player := get_tree().get_first_node_in_group("player") as GuruPlayer
		if player:
			player.ring_sacred_rally_bell()
	)
	touch_btn_container.add_child(rally_btn)

	lore_btn = _create_styled_touch_button("📜 Models [L]", Color(0.85, 0.65, 0.98))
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
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_T:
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
	_collect_raid_alerts()
	var has_alerts := not active_raid_alerts.is_empty()
	if has_alerts or _had_alerts_last_frame or touch_controls_visible:
		queue_redraw()
	_had_alerts_last_frame = has_alerts


func _collect_raid_alerts() -> void:
	active_raid_alerts.clear()
	if not is_inside_tree():
		return

	if _cycle_timer == null:
		_cycle_timer = get_tree().root.find_child("DayNightCycle", true, false) as DayNightCycle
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
					"label": "⚠️ %s Under Attack!" % short_name,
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
						"label": "☁️ Spirit Sighted",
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
