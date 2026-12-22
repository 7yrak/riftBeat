extends RefCounted
class_name RiftBackdrop

## Fondo procedural de RiftBeat: cielo en degradado, estrellas con paralaje,
## portal que late con el ritmo, dos capas de ciudad, piso en perspectiva,
## líneas de velocidad y ecualizador. Todo se dibuja con primitivas, sin
## texturas externas.

const HORIZON_Y := 292.0
const SKY_TOP := Color("#05031a")
const SKY_HORIZON := Color("#2a0c55")
const FLOOR_FAR := Color("#150937")
const FLOOR_NEAR := Color("#030210")
const CITY_FAR := Color("#1d0f45")
const CITY_NEAR := Color("#0d0626")
const GOLD := Color("#ffd166")
const PORTAL_CENTER := Vector2(1010.0, 214.0)
const PORTAL_RADIUS := 112.0
const STAR_LAYER_SPEED := [0.015, 0.04, 0.09]
const EQ_BARS := 40

var _view := Vector2(1280.0, 720.0)
var _stars: Array[Dictionary] = []
var _city_far: Array[Dictionary] = []
var _city_near: Array[Dictionary] = []
var _city_far_span := 1.0
var _city_near_span := 1.0
var _speed_lines: Array[Dictionary] = []


func _init(view_size: Vector2) -> void:
	_view = view_size
	var random := RandomNumberGenerator.new()
	random.seed = 0x71F7BEA7
	for index in range(72):
		var layer := index % 3
		_stars.append({
			"pos": Vector2(
				random.randf_range(0.0, _view.x),
				random.randf_range(6.0, HORIZON_Y - 30.0)
			),
			"layer": layer,
			"phase": random.randf() * TAU,
			"size": 0.8 + float(layer) * 0.55,
		})
	_city_far = _build_city(random, 54.0, 34.0, 112.0)
	_city_far_span = _city_span(_city_far)
	_city_near = _build_city(random, 72.0, 16.0, 70.0)
	_city_near_span = _city_span(_city_near)
	for _index in range(8):
		_speed_lines.append({
			"y": random.randf_range(250.0, 590.0),
			"offset": random.randf_range(0.0, 2000.0),
			"length": random.randf_range(80.0, 190.0),
			"speed": random.randf_range(1.8, 2.8),
		})


func _build_city(
	random: RandomNumberGenerator,
	average_width: float,
	min_height: float,
	max_height: float
) -> Array[Dictionary]:
	var buildings: Array[Dictionary] = []
	var x := 0.0
	while x < _view.x + 240.0:
		var width := random.randf_range(average_width * 0.55, average_width * 1.35)
		buildings.append({
			"x": x,
			"w": width,
			"h": random.randf_range(min_height, max_height),
			"seed": random.randi_range(0, 9999),
			"antenna": random.randf() < 0.22,
		})
		x += width + random.randf_range(3.0, 12.0)
	return buildings


func _city_span(buildings: Array[Dictionary]) -> float:
	if buildings.is_empty():
		return _view.x
	var last: Dictionary = buildings[buildings.size() - 1]
	return float(last["x"]) + float(last["w"]) + 8.0


func draw(
	canvas: CanvasItem,
	time: float,
	scroll: float,
	beat_pulse: float,
	beat_phase: float,
	tint: Color,
	cyan: Color,
	pink: Color
) -> void:
	_draw_sky(canvas, tint)
	_draw_nebulae(canvas, time, beat_pulse, cyan, pink)
	_draw_stars(canvas, time, scroll)
	_draw_portal(canvas, time, beat_pulse, beat_phase, pink)
	_draw_city(canvas, _city_far, _city_far_span, scroll * 0.1, CITY_FAR, tint, 0.22, beat_pulse, false)
	_draw_city(canvas, _city_near, _city_near_span, scroll * 0.22, CITY_NEAR, tint, 0.35, beat_pulse, true)
	_draw_floor(canvas, scroll, beat_pulse, tint)
	_draw_speed_lines(canvas, scroll, tint)
	_draw_equalizer(canvas, time, beat_pulse, tint)


func _draw_sky(canvas: CanvasItem, tint: Color) -> void:
	var horizon := SKY_HORIZON.lerp(tint.darkened(0.55), 0.18)
	canvas.draw_polygon(
		PackedVector2Array([
			Vector2.ZERO,
			Vector2(_view.x, 0.0),
			Vector2(_view.x, HORIZON_Y),
			Vector2(0.0, HORIZON_Y),
		]),
		PackedColorArray([SKY_TOP, SKY_TOP, horizon, horizon])
	)


func _draw_nebulae(
	canvas: CanvasItem,
	time: float,
	beat_pulse: float,
	cyan: Color,
	pink: Color
) -> void:
	var blobs := [
		[Vector2(170.0, 120.0), 210.0, cyan],
		[Vector2(620.0, 70.0), 170.0, pink],
		[Vector2(1180.0, 110.0), 190.0, cyan.lerp(pink, 0.5)],
	]
	for index in range(blobs.size()):
		var blob: Array = blobs[index]
		var drift := Vector2(sin(time * 0.11 + index), cos(time * 0.09 + index * 2.0)) * 18.0
		var center: Vector2 = blob[0]
		var radius: float = blob[1]
		var color: Color = blob[2]
		var strength := 1.0 + beat_pulse * 0.35
		canvas.draw_circle(center + drift, radius, Color(color, 0.022 * strength))
		canvas.draw_circle(center + drift * 1.4, radius * 0.5, Color(color, 0.04 * strength))


func _draw_stars(canvas: CanvasItem, time: float, scroll: float) -> void:
	for index in range(_stars.size()):
		var star: Dictionary = _stars[index]
		var layer := int(star["layer"])
		var position: Vector2 = star["pos"]
		position.x = fposmod(position.x - scroll * float(STAR_LAYER_SPEED[layer]), _view.x)
		var shimmer := 0.3 + 0.35 * sin(time * (1.2 + layer * 0.6) + float(star["phase"]))
		var size := float(star["size"])
		canvas.draw_circle(position, size, Color(0.78, 0.86, 1.0, shimmer))
		if layer == 2 and shimmer > 0.55:
			canvas.draw_line(position - Vector2(size * 3.0, 0.0), position + Vector2(size * 3.0, 0.0), Color(1.0, 1.0, 1.0, (shimmer - 0.55) * 0.9), 1.0)
			canvas.draw_line(position - Vector2(0.0, size * 3.0), position + Vector2(0.0, size * 3.0), Color(1.0, 1.0, 1.0, (shimmer - 0.55) * 0.9), 1.0)


func _draw_portal(
	canvas: CanvasItem,
	time: float,
	beat_pulse: float,
	beat_phase: float,
	pink: Color
) -> void:
	var radius := PORTAL_RADIUS + beat_pulse * 7.0
	canvas.draw_circle(PORTAL_CENTER, radius * 2.0, Color(pink, 0.035 + beat_pulse * 0.025))
	canvas.draw_circle(PORTAL_CENTER, radius * 1.45, Color(pink, 0.06 + beat_pulse * 0.04))
	canvas.draw_circle(PORTAL_CENTER, radius * 1.15, Color(GOLD, 0.05 + beat_pulse * 0.03))

	# Disco en franjas, al estilo de un sol retro, con cortes que descienden.
	var slices := 36
	var gap_scroll := fmod(time * 0.35, 1.0)
	for slice in range(slices):
		var t0 := float(slice) / float(slices)
		var t1 := float(slice + 1) / float(slices)
		var y0 := PORTAL_CENTER.y - radius + t0 * radius * 2.0
		var y1 := PORTAL_CENTER.y - radius + t1 * radius * 2.0
		if y0 > HORIZON_Y:
			break
		if t0 > 0.5:
			var band := fmod((t0 - 0.5) * 7.0 + gap_scroll, 1.0)
			if band < 0.28 + (t0 - 0.5) * 0.7:
				continue
		var mid := (t0 + t1) * 0.5
		var dy := (mid - 0.5) * 2.0
		var half_width := sqrt(maxf(0.0, 1.0 - dy * dy)) * radius
		var color := GOLD.lerp(pink, clampf(mid * 1.25, 0.0, 1.0))
		canvas.draw_rect(
			Rect2(PORTAL_CENTER.x - half_width, y0, half_width * 2.0, minf(y1, HORIZON_Y) - y0 + 0.5),
			Color(color, 0.88)
		)

	# Onda que sale del portal en cada pulso.
	var wave_radius := radius + beat_phase * 120.0
	canvas.draw_arc(PORTAL_CENTER, wave_radius, PI, TAU, 48, Color(pink, (1.0 - beat_phase) * 0.35), 3.0, true)
	canvas.draw_arc(PORTAL_CENTER, wave_radius + 22.0, PI, TAU, 48, Color(GOLD, (1.0 - beat_phase) * 0.15), 2.0, true)


func _draw_city(
	canvas: CanvasItem,
	buildings: Array[Dictionary],
	span: float,
	offset: float,
	base_color: Color,
	tint: Color,
	edge_alpha: float,
	beat_pulse: float,
	windows: bool
) -> void:
	var shift := fposmod(offset, span)
	for repeat in range(2):
		for building in buildings:
			var x := float(building["x"]) - shift + float(repeat) * span
			var width := float(building["w"])
			if x > _view.x or x + width < 0.0:
				continue
			var height := float(building["h"])
			var top := HORIZON_Y - height
			canvas.draw_rect(Rect2(x, top, width, height), base_color)
			canvas.draw_line(Vector2(x, top), Vector2(x + width, top), Color(tint, edge_alpha), 2.0)
			if bool(building["antenna"]):
				var antenna_x := x + width * 0.5
				canvas.draw_line(Vector2(antenna_x, top), Vector2(antenna_x, top - 18.0), base_color.lightened(0.1), 2.0)
				canvas.draw_circle(Vector2(antenna_x, top - 19.0), 2.2, Color(Color("#ff506f"), 0.55 + beat_pulse * 0.45))
			if windows:
				var building_seed := int(building["seed"])
				for window in range(3):
					var lit := posmod(building_seed + window * 7, 5) < 2
					if not lit:
						continue
					var window_x := x + 6.0 + posmod(building_seed + window * 13, maxi(1, int(width - 14.0)))
					var window_y := top + 8.0 + window * 13.0
					if window_y > HORIZON_Y - 8.0:
						continue
					canvas.draw_rect(
						Rect2(window_x, window_y, 5.0, 4.0),
						Color(tint.lerp(GOLD, 0.4), 0.35 + beat_pulse * 0.4)
					)


func _draw_floor(canvas: CanvasItem, scroll: float, beat_pulse: float, tint: Color) -> void:
	canvas.draw_polygon(
		PackedVector2Array([
			Vector2(0.0, HORIZON_Y),
			Vector2(_view.x, HORIZON_Y),
			Vector2(_view.x, _view.y),
			Vector2(0.0, _view.y),
		]),
		PackedColorArray([FLOOR_FAR, FLOOR_FAR, FLOOR_NEAR, FLOOR_NEAR])
	)

	# Brillo del horizonte.
	canvas.draw_line(Vector2(0.0, HORIZON_Y), Vector2(_view.x, HORIZON_Y), Color(tint, 0.07), 16.0)
	canvas.draw_line(Vector2(0.0, HORIZON_Y), Vector2(_view.x, HORIZON_Y), Color(tint, 0.45 + beat_pulse * 0.3), 2.0)

	# Rejilla en perspectiva que se desplaza con el mundo.
	var vanishing := Vector2(_view.x * 0.5, HORIZON_Y - 60.0)
	var spacing := 150.0
	var shift := fposmod(scroll, spacing)
	var grid_alpha := 0.09 + beat_pulse * 0.06
	for index in range(-7, 17):
		var bottom_x := float(index) * spacing - shift
		var top_x := vanishing.x + (bottom_x - vanishing.x) * 0.24
		canvas.draw_line(
			Vector2(top_x, HORIZON_Y),
			Vector2(bottom_x, _view.y),
			Color(tint, grid_alpha),
			1.5
		)
	for row in range(1, 9):
		var depth := pow(float(row) / 8.0, 2.1)
		var y := HORIZON_Y + depth * (_view.y - HORIZON_Y)
		canvas.draw_line(
			Vector2(0.0, y),
			Vector2(_view.x, y),
			Color(tint, grid_alpha * (0.4 + depth)),
			1.0 + depth
		)


func _draw_speed_lines(canvas: CanvasItem, scroll: float, tint: Color) -> void:
	for line in _speed_lines:
		var travel := _view.x + 400.0
		var x := fposmod(float(line["offset"]) - scroll * float(line["speed"]), travel) - 200.0
		var y := float(line["y"])
		var length := float(line["length"])
		canvas.draw_line(Vector2(x, y), Vector2(x + length, y), Color(tint, 0.06), 2.0)
		canvas.draw_line(Vector2(x, y), Vector2(x + length * 0.35, y), Color(1.0, 1.0, 1.0, 0.07), 1.0)


func _draw_equalizer(canvas: CanvasItem, time: float, beat_pulse: float, tint: Color) -> void:
	var bar_width := _view.x / float(EQ_BARS)
	for bar in range(EQ_BARS):
		var wave := (
			0.5
			+ 0.3 * sin(time * 3.1 + bar * 0.7)
			+ 0.2 * sin(time * 5.3 + bar * 1.9)
		)
		var height := 6.0 + wave * 22.0 + beat_pulse * (18.0 + 16.0 * sin(bar * 2.3))
		var x := float(bar) * bar_width + 2.0
		canvas.draw_rect(
			Rect2(x, _view.y - height, bar_width - 4.0, height),
			Color(tint, 0.1 + beat_pulse * 0.08)
		)
		canvas.draw_rect(
			Rect2(x, _view.y - height, bar_width - 4.0, 2.0),
			Color(tint.lightened(0.4), 0.3 + beat_pulse * 0.3)
		)
