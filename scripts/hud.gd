class_name MonasteryHUD
extends CanvasLayer

## Event-driven HUD for Samye Monastery.
## Subscribes to signals from DayNightCycle, MonasteryPhaseManager, BuildingPlot, and Stupa
## instead of polling the scene tree every frame.

@export var cycle_timer: DayNightCycle
@export var phase_manager: MonasteryPhaseManager

@onready var margin_container: MarginContainer = $MarginContainer
@onready var vbox: VBoxContainer = $MarginContainer/VBoxContainer
@onready var phase_label: Label = $MarginContainer/VBoxContainer/PhaseLabel
@onready var time_label: Label = $MarginContainer/VBoxContainer/TimeLabel
@onready var foundation_label: Label = $MarginContainer/VBoxContainer/FoundationLabel
@onready var sanctity_label: Label = $MarginContainer/VBoxContainer/SanctityLabel
@onready var controls_label: Label = $MarginContainer/VBoxContainer/ControlsLabel

var lore_modal: SacredLoreModal = null
var tactical_overlay: TacticalOverlay = null
var boons_label: Label = null
var ceremonial_banner: PanelContainer = null
var ceremonial_label: Label = null
var karmic_eclipse_overlay: PanelContainer = null


func _ready() -> void:
	if cycle_timer == null:
		cycle_timer = get_node_or_null("../DayNightCycle") as DayNightCycle
	if phase_manager == null:
		phase_manager = get_node_or_null("../MonasteryPhaseManager") as MonasteryPhaseManager

	_setup_portrait_and_lore_ui()
	_setup_ceremonial_and_eclipse_overlays()
	_connect_gameplay_signals()
	_refresh_buildings_hud()
	_refresh_sanctity_and_protectors()


func _connect_gameplay_signals() -> void:
	if cycle_timer:
		cycle_timer.time_updated.connect(_on_time_updated)
		cycle_timer.phase_changed.connect(_on_phase_changed)
		_update_phase_text(cycle_timer.current_phase)

	if phase_manager:
		phase_manager.monastery_sanctity_changed.connect(_on_sanctity_changed)
		phase_manager.monastery_corrupted.connect(_on_monastery_corrupted)

	for node in get_tree().get_nodes_in_group("building_plots"):
		var plot := node as BuildingPlot
		if plot:
			plot.building_completed.connect(_refresh_buildings_hud)
			plot.building_dismantled.connect(_refresh_buildings_hud)

	var stupa := get_tree().get_first_node_in_group("stupa") as Stupa
	if stupa:
		stupa.dharmapala_joined.connect(func(_total: int) -> void:
			_refresh_sanctity_and_protectors()
		)


func _setup_portrait_and_lore_ui() -> void:
	# 1. Add Guru Rinpoche Close-Up Portrait Frame inside a compact translucent Tibetan HUD card
	var portrait_tex := ModelTextures.get_tex(ModelTextures.GURU_PORTRAIT)
	if portrait_tex and margin_container and vbox:
		margin_container.add_theme_constant_override("margin_left", 10)
		margin_container.add_theme_constant_override("margin_top", 10)
		margin_container.offset_right = 415.0
		margin_container.offset_bottom = 172.0

		var hud_card := PanelContainer.new()
		hud_card.name = "HUDCard"
		var card_style := StyleBoxFlat.new()
		card_style.bg_color = Color(0.08, 0.07, 0.11, 0.78)
		card_style.border_color = Color(0.90, 0.74, 0.30, 0.65)
		card_style.set_border_width_all(1)
		card_style.set_corner_radius_all(8)
		card_style.content_margin_left = 8
		card_style.content_margin_right = 10
		card_style.content_margin_top = 6
		card_style.content_margin_bottom = 6
		hud_card.add_theme_stylebox_override("panel", card_style)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)

		var panel := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.14, 0.10, 0.08, 0.92)
		style.border_color = Color(0.95, 0.80, 0.32, 1.0)
		style.set_border_width_all(2)
		style.set_corner_radius_all(5)
		panel.add_theme_stylebox_override("panel", style)
		panel.custom_minimum_size = Vector2(56, 78)
		panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var tex_rect := TextureRect.new()
		tex_rect.texture = portrait_tex
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex_rect.custom_minimum_size = Vector2(52, 74)
		tex_rect.tooltip_text = "Click to inspect Padmasambhava Model Sheet [L]"
		panel.add_child(tex_rect)

		margin_container.remove_child(vbox)
		vbox.add_theme_constant_override("separation", 2)
		if phase_label:
			phase_label.add_theme_font_size_override("font_size", 15)
		for lbl in [time_label, foundation_label, sanctity_label, controls_label]:
			if lbl:
				lbl.add_theme_font_size_override("font_size", 11)

		hbox.add_child(panel)
		hbox.add_child(vbox)
		hud_card.add_child(hbox)
		margin_container.add_child(hud_card)

	# 2. Add Active Dharmapala Boons Label & Interactive Sacred Lore Button
	if vbox:
		boons_label = Label.new()
		boons_label.name = "BoonsLabel"
		boons_label.text = "Dharmapala Boons: None yet (Cleanse spirits & guide to Stupa)"
		boons_label.add_theme_font_size_override("font_size", 11)
		boons_label.add_theme_color_override("font_color", Color(0.75, 0.94, 0.85, 0.95))
		vbox.add_child(boons_label)

		var lore_btn := Button.new()
		lore_btn.text = "📜 Inspect Sacred Models & Resource Sheets [L / TAB]"
		lore_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lore_btn.custom_minimum_size = Vector2(0, 22)
		lore_btn.add_theme_font_size_override("font_size", 11)
		lore_btn.pressed.connect(func() -> void:
			if lore_modal:
				lore_modal.toggle_modal()
		)
		vbox.add_child(lore_btn)

	# 3. Instantiate TacticalOverlay (Raid Warnings + Touch Controls [T]) & SacredLoreModal
	tactical_overlay = TacticalOverlay.new()
	tactical_overlay.name = "TacticalOverlay"
	add_child(tactical_overlay)

	lore_modal = SacredLoreModal.new()
	lore_modal.name = "SacredLoreModal"
	add_child(lore_modal)


func _setup_ceremonial_and_eclipse_overlays() -> void:
	# 1. Ceremonial Dawn / Night Transition Banner at Top-Center
	ceremonial_banner = PanelContainer.new()
	ceremonial_banner.name = "CeremonialBanner"
	ceremonial_banner.anchor_left = 0.5
	ceremonial_banner.anchor_right = 0.5
	ceremonial_banner.offset_left = -260.0
	ceremonial_banner.offset_top = 18.0
	ceremonial_banner.offset_right = 260.0
	ceremonial_banner.offset_bottom = 62.0
	ceremonial_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ceremonial_banner.modulate.a = 0.0

	var b_style := StyleBoxFlat.new()
	b_style.bg_color = Color(0.10, 0.08, 0.14, 0.88)
	b_style.border_color = Color(0.95, 0.82, 0.35, 0.92)
	b_style.set_border_width_all(2)
	b_style.set_corner_radius_all(8)
	ceremonial_banner.add_theme_stylebox_override("panel", b_style)

	ceremonial_label = Label.new()
	ceremonial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ceremonial_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ceremonial_label.add_theme_font_size_override("font_size", 16)
	ceremonial_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
	ceremonial_banner.add_child(ceremonial_label)
	add_child(ceremonial_banner)

	# 2. Karmic Eclipse Overlay (when Monastery Sanctity reaches 0%)
	karmic_eclipse_overlay = PanelContainer.new()
	karmic_eclipse_overlay.name = "KarmicEclipseOverlay"
	karmic_eclipse_overlay.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	karmic_eclipse_overlay.custom_minimum_size = Vector2(540, 250)
	karmic_eclipse_overlay.offset_left = -270.0
	karmic_eclipse_overlay.offset_top = -125.0
	karmic_eclipse_overlay.offset_right = 270.0
	karmic_eclipse_overlay.offset_bottom = 125.0
	karmic_eclipse_overlay.visible = false

	var e_style := StyleBoxFlat.new()
	e_style.bg_color = Color(0.08, 0.06, 0.12, 0.96)
	e_style.border_color = Color(0.92, 0.42, 0.48, 1.0)
	e_style.set_border_width_all(3)
	e_style.set_corner_radius_all(12)
	karmic_eclipse_overlay.add_theme_stylebox_override("panel", e_style)

	var evbox := VBoxContainer.new()
	evbox.alignment = BoxContainer.ALIGNMENT_CENTER
	evbox.add_theme_constant_override("separation", 12)
	karmic_eclipse_overlay.add_child(evbox)

	var title_lbl := Label.new()
	title_lbl.text = "🌒 KARMIC ECLIPSE — SANCTITY DEPLETED"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 20)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	evbox.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = "Night spirits overwhelmed the temple courtyards.\nThrough Guru Rinpoche's deep meditation, harmony can be restored."
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.add_theme_font_size_override("font_size", 13)
	desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.88, 0.95))
	evbox.add_child(desc_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	evbox.add_child(btn_row)

	var restore_btn := Button.new()
	restore_btn.text = "🧘 Meditate & Restore Dawn (Keep Temples)"
	restore_btn.custom_minimum_size = Vector2(230, 40)
	restore_btn.pressed.connect(_on_meditate_restore_dawn)
	btn_row.add_child(restore_btn)

	var restart_btn := Button.new()
	restart_btn.text = "☸️ New Karmic Cycle (Day 1)"
	restart_btn.custom_minimum_size = Vector2(200, 40)
	restart_btn.pressed.connect(_on_new_karmic_cycle)
	btn_row.add_child(restart_btn)

	add_child(karmic_eclipse_overlay)


func _on_time_updated(_normalized_time: float, seconds_left: float) -> void:
	var total_sec := int(ceilf(seconds_left))
	var mins := total_sec / 60
	var secs := total_sec % 60
	time_label.text = "Time Left: %02d:%02d" % [mins, secs]


func _on_phase_changed(phase: DayNightCycle.Phase) -> void:
	_update_phase_text(phase)
	_show_ceremonial_banner(phase)


func _show_ceremonial_banner(phase: DayNightCycle.Phase) -> void:
	if ceremonial_banner == null or ceremonial_label == null:
		return
	var day_num := cycle_timer.current_day if cycle_timer else 1
	if phase == DayNightCycle.Phase.DAY:
		ceremonial_label.text = "☀️ DAWN OF DAY %d — CRAFTSMEN AWAKEN" % day_num
	else:
		ceremonial_label.text = "🌙 NIGHT %d FALLS — SUBJUGATE THE WRATHFUL SPIRITS" % day_num

	ceremonial_banner.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(ceremonial_banner, "modulate:a", 1.0, 0.45)
	tw.tween_interval(2.2)
	tw.tween_property(ceremonial_banner, "modulate:a", 0.0, 0.65)


func _update_phase_text(phase: DayNightCycle.Phase) -> void:
	var phase_name := "Day (Workers Building)" if phase == DayNightCycle.Phase.DAY else "Night (Spirits Attacking!)"
	var day_num := cycle_timer.current_day if cycle_timer else 1
	phase_label.text = "Day %d — %s" % [day_num, phase_name]

	if controls_label:
		if phase == DayNightCycle.Phase.DAY:
			controls_label.text = "[WASD] Move · [SPACE] Mantra (2x) · [Q] Rally · [L] Models · [T] Touch"
			controls_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.45, 0.95))
		else:
			controls_label.text = "[WASD] Move · [SPACE] Cleanse · [Q] Rally · [L] Models · [T] Touch"
			controls_label.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0, 0.95))


func _refresh_buildings_hud() -> void:
	var plots := get_tree().get_nodes_in_group("building_plots")
	var completed := 0
	var total := plots.size()
	for p in plots:
		var plot := p as BuildingPlot
		if plot and plot.is_completed():
			completed += 1

	if total > 0:
		foundation_label.text = "Samye Temples: %d / %d Completed" % [completed, total]


func _on_sanctity_changed(_current: float, _max_val: float) -> void:
	_refresh_sanctity_and_protectors()


func _on_monastery_corrupted() -> void:
	if karmic_eclipse_overlay:
		karmic_eclipse_overlay.visible = true


func _on_meditate_restore_dawn() -> void:
	if karmic_eclipse_overlay:
		karmic_eclipse_overlay.visible = false
	if phase_manager:
		phase_manager.restore_sanctity(phase_manager.max_sanctity)
	for s_node in get_tree().get_nodes_in_group("spirits"):
		var sp := s_node as CorruptedSpirit
		if sp and not sp.is_subjugated:
			sp.queue_free()
	if cycle_timer:
		cycle_timer.current_phase = DayNightCycle.Phase.DAY
		cycle_timer.elapsed_phase_time = 0.0
		cycle_timer.phase_changed.emit(DayNightCycle.Phase.DAY)
		cycle_timer.day_started.emit(cycle_timer.current_day)


func _on_new_karmic_cycle() -> void:
	if karmic_eclipse_overlay:
		karmic_eclipse_overlay.visible = false
	get_tree().reload_current_scene()


func _refresh_sanctity_and_protectors() -> void:
	var stupa := get_tree().get_first_node_in_group("stupa") as Stupa
	var practicing_count: int = stupa.practicing_count if stupa else 0
	var sanct_val := phase_manager.current_sanctity if phase_manager else 100.0
	var max_s := phase_manager.max_sanctity if phase_manager else 100.0
	sanctity_label.text = "Sanctity: %d / %d | 🛕 Stupa Protectors: %d" % [int(sanct_val), int(max_s), practicing_count]
	if boons_label and stupa:
		boons_label.text = stupa.get_active_boons_summary()
