class_name ValleyEnvironment
extends Node2D

## Hand-Crafted Studio Ghibli-Inspired Himalayan Valley Ground Canvas for Samye Monastery.
## Breaks up the flat ground fill with undulating alpine meadow patches, winding cobblestone
## and packed-earth monastery paths linking the Stupa, Temples, Cedar Groves & Sandstone Quarries,
## swaying grass blades, Himalayan Blue Poppies & Marigolds, mossy boulders, and Lungta prayer flags.

@export var terrain_bounds: Rect2 = Rect2(-500.0, -240.0, 2150.0, 1180.0)

var wind_time: float = 0.0
var meadow_patches: Array[Dictionary] = []
var grass_tufts: Array[Dictionary] = []
var flowers: Array[Dictionary] = []
var boulders: Array[Dictionary] = []
var stone_path_segments: Array[PackedVector2Array] = []
var pebble_stones: Array[Dictionary] = []
var prayer_flag_lines: Array[Dictionary] = []


func _ready() -> void:
	z_index = -1
	_generate_valley_details()
	queue_redraw()


func _generate_valley_details() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 108778 # Auspicious Samye seed for deterministic lush valley layout

	# 1. Undulating Alpine Meadow Patches (warm chartreuse, emerald & mossy plateaus)
	meadow_patches.clear()
	for i in range(42):
		meadow_patches.append({
			"pos": Vector2(
				rng.randf_range(terrain_bounds.position.x + 80.0, terrain_bounds.end.x - 80.0),
				rng.randf_range(terrain_bounds.position.y + 80.0, terrain_bounds.end.y - 80.0)
			),
			"radius": rng.randf_range(90.0, 220.0),
			"aspect_y": rng.randf_range(0.55, 0.82),
			"color": (
				Color(0.28, 0.48, 0.34, 0.42) if i % 3 == 0
				else (Color(0.20, 0.38, 0.28, 0.38) if i % 3 == 1 else Color(0.32, 0.50, 0.31, 0.28))
			)
		})

	# 2. Winding Monastery Dirt & Cobble Paths linking Stupa, 3 Temples, Forest & Quarries
	stone_path_segments.clear()
	stone_path_segments.append(PackedVector2Array([
		Vector2(576, 110), Vector2(576, 220), Vector2(576, 330), Vector2(576, 515)
	]))
	stone_path_segments.append(PackedVector2Array([
		Vector2(-150, 320), Vector2(60, 325), Vector2(300, 330), Vector2(576, 330),
		Vector2(852, 330), Vector2(1090, 325), Vector2(1300, 330)
	]))
	stone_path_segments.append(PackedVector2Array([
		Vector2(300, 330), Vector2(430, 195), Vector2(576, 110), Vector2(720, 195), Vector2(852, 330)
	]))
	stone_path_segments.append(PackedVector2Array([
		Vector2(180, 180), Vector2(300, 330), Vector2(240, 490)
	]))
	stone_path_segments.append(PackedVector2Array([
		Vector2(960, 180), Vector2(852, 330), Vector2(920, 490)
	]))

	# Stepping flagstones along paths
	pebble_stones.clear()
	for seg in stone_path_segments:
		for s_idx in range(seg.size() - 1):
			var a := seg[s_idx]
			var b := seg[s_idx + 1]
			var steps := int(a.distance_to(b) / 34.0)
			for k in range(steps):
				var t := float(k) / float(maxi(1, steps))
				var p := a.lerp(b, t) + Vector2(rng.randf_range(-14.0, 14.0), rng.randf_range(-10.0, 10.0))
				pebble_stones.append({
					"pos": p,
					"rx": rng.randf_range(7.0, 14.0),
					"ry": rng.randf_range(4.5, 9.0),
					"color": Color(0.58 + rng.randf_range(-0.05, 0.05), 0.54 + rng.randf_range(-0.04, 0.04), 0.45, 0.62)
				})

	# 3. Alpine Grass Tufts across the valley
	grass_tufts.clear()
	for i in range(160):
		var gp := Vector2(
			rng.randf_range(-320.0, 1450.0),
			rng.randf_range(-80.0, 740.0)
		)
		grass_tufts.append({
			"pos": gp,
			"height": rng.randf_range(7.0, 13.0),
			"phase": rng.randf_range(0.0, TAU),
			"color": Color(0.36, 0.58, 0.34, 0.78) if i % 2 == 0 else Color(0.29, 0.50, 0.32, 0.72)
		})

	# 4. Alpine Wildflower Clusters (Himalayan Blue Poppies, Golden Marigolds, White Edelweiss)
	var flower_palette: Array[Color] = [
		Color(0.32, 0.68, 0.98, 0.92), # Himalayan Blue Poppy
		Color(0.98, 0.78, 0.22, 0.94), # Golden Marigold
		Color(0.96, 0.95, 0.90, 0.90), # Alpine Edelweiss
		Color(0.92, 0.46, 0.58, 0.88)  # Wild Himalayan Rose
	]
	flowers.clear()
	for i in range(95):
		var fp := Vector2(
			rng.randf_range(-300.0, 1420.0),
			rng.randf_range(-60.0, 720.0)
		)
		# Keep flowers gently around paths & fringes rather than directly inside central temple footprints
		if fp.x > 220.0 and fp.x < 930.0 and fp.y > 240.0 and fp.y < 420.0:
			fp.y += 220.0 if i % 2 == 0 else -190.0
		flowers.append({
			"pos": fp,
			"size": rng.randf_range(2.6, 4.4),
			"color": flower_palette[i % flower_palette.size()],
			"phase": rng.randf_range(0.0, TAU)
		})

	# 5. Decorative Mossy Foothill Boulders around Valley Edges
	boulders.clear()
	for i in range(18):
		var bp := Vector2(
			rng.randf_range(-340.0, 1460.0),
			rng.randf_range(-100.0, 760.0)
		)
		if bp.x > 160.0 and bp.x < 1000.0 and bp.y > 40.0 and bp.y < 540.0:
			bp.y = -55.0 if i % 2 == 0 else 610.0
		boulders.append({
			"pos": bp,
			"r": rng.randf_range(10.0, 19.0)
		})

	# 6. Swaying Tibetan Lungta Prayer Flag Strings around Stupa & Temple Approach
	prayer_flag_lines = [
		{"a": Vector2(440, 140), "b": Vector2(335, 220)},
		{"a": Vector2(712, 140), "b": Vector2(815, 220)},
		{"a": Vector2(420, 480), "b": Vector2(732, 480)}
	]


func _process(delta: float) -> void:
	wind_time += delta * 2.1
	queue_redraw()


func _draw() -> void:
	# 1. Soft undulating alpine meadow patches
	for mp in meadow_patches:
		var pos: Vector2 = mp["pos"]
		var r: float = mp["radius"]
		var ay: float = mp["aspect_y"]
		draw_set_transform(pos, 0.0, Vector2(1.0, ay))
		draw_circle(Vector2.ZERO, r, mp["color"])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. Earth & Cobblestone Monastery Paths
	for seg in stone_path_segments:
		draw_polyline(seg, Color(0.42, 0.36, 0.27, 0.52), 34.0, true)
		draw_polyline(seg, Color(0.54, 0.47, 0.36, 0.42), 20.0, true)

	for st in pebble_stones:
		var p: Vector2 = st["pos"]
		draw_set_transform(p, 0.0, Vector2(1.0, float(st["ry"]) / maxf(1.0, float(st["rx"]))))
		draw_circle(Vector2.ZERO, float(st["rx"]), st["color"])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 3. Mossy Mountain Boulders
	for b in boulders:
		var p: Vector2 = b["pos"]
		var r: float = b["r"]
		draw_circle(p + Vector2(2, 4), r, Color(0.08, 0.14, 0.10, 0.30))
		draw_circle(p, r, Color(0.46, 0.44, 0.40, 0.90))
		draw_circle(p + Vector2(-r * 0.2, -r * 0.25), r * 0.65, Color(0.56, 0.54, 0.48, 0.85))
		draw_circle(p + Vector2(-r * 0.25, -r * 0.45), r * 0.45, Color(0.32, 0.52, 0.28, 0.80))

	# 4. Swaying Alpine Grass Tufts
	for gt in grass_tufts:
		var p: Vector2 = gt["pos"]
		var h: float = gt["height"]
		var sway := sin(wind_time + float(gt["phase"])) * 2.6
		var col: Color = gt["color"]
		draw_line(p, p + Vector2(-3.0 + sway, -h), col, 1.5)
		draw_line(p, p + Vector2(sway * 1.1, -h * 1.15), col.lightened(0.1), 1.6)
		draw_line(p, p + Vector2(3.5 + sway * 0.8, -h * 0.9), col, 1.4)

	# 5. Alpine Wildflowers (Blue Poppies, Marigolds & Edelweiss)
	for fl in flowers:
		var p: Vector2 = fl["pos"]
		var s: float = fl["size"]
		var col: Color = fl["color"]
		var sway := sin(wind_time * 1.3 + float(fl["phase"])) * 1.8
		var head := p + Vector2(sway, -4.5)
		draw_line(p, head, Color(0.24, 0.48, 0.26, 0.85), 1.4)
		for petal in range(4):
			var ang := float(petal) * (TAU / 4.0) + wind_time * 0.2
			draw_circle(head + Vector2(cos(ang), sin(ang)) * (s * 0.55), s * 0.55, col)
		draw_circle(head, s * 0.38, Color(1.0, 0.92, 0.42, 0.95))

	# 6. Fluttering Tibetan Lungta Prayer Flags
	var flag_cols: Array[Color] = [
		Color(0.20, 0.52, 0.92, 0.92), # Blue (Sky)
		Color(0.95, 0.95, 0.92, 0.92), # White (Air)
		Color(0.86, 0.24, 0.22, 0.92), # Red (Fire)
		Color(0.22, 0.68, 0.34, 0.92), # Green (Water)
		Color(0.96, 0.78, 0.18, 0.92)  # Yellow (Earth)
	]
	for line_data in prayer_flag_lines:
		var a: Vector2 = line_data["a"]
		var b: Vector2 = line_data["b"]
		# Wooden posts
		draw_line(a + Vector2(0, 10), a + Vector2(0, -28), Color(0.42, 0.26, 0.14), 3.0)
		draw_line(b + Vector2(0, 10), b + Vector2(0, -28), Color(0.42, 0.26, 0.14), 3.0)
		var top_a := a + Vector2(0, -26)
		var top_b := b + Vector2(0, -26)
		draw_line(top_a, top_b, Color(0.82, 0.76, 0.65, 0.75), 1.3)
		var count := 10
		for fi in range(count):
			var t := float(fi + 0.5) / float(count)
			var base_p := top_a.lerp(top_b, t)
			var sag := sin(t * PI) * 8.0
			var flutter := sin(wind_time * 2.2 + float(fi) * 0.6) * 2.8
			var fc := flag_cols[fi % flag_cols.size()]
			var pts := PackedVector2Array([
				base_p + Vector2(-5.0, sag),
				base_p + Vector2(5.0, sag),
				base_p + Vector2(5.0 + flutter, sag + 11.0),
				base_p + Vector2(-5.0 + flutter, sag + 11.0)
			])
			draw_colored_polygon(pts, fc)
