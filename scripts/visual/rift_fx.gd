extends RefCounted
class_name RiftFx

## Efectos visuales procedurales de RiftBeat: partículas, anillos, textos
## flotantes, destello de pantalla y sacudida de cámara.
## Solo dibuja; no modifica puntaje, vidas ni colisiones.

const MAX_PARTICLES := 220
const MAX_RINGS := 12
const MAX_FLOATERS := 10

var particles: Array[Dictionary] = []
var rings: Array[Dictionary] = []
var floaters: Array[Dictionary] = []
var shake := 0.0
var flash := 0.0
var flash_color := Color.WHITE

var _rng := RandomNumberGenerator.new()
var _time := 0.0


func _init() -> void:
	_rng.seed = 0x5EEDBEA7


func clear() -> void:
	particles.clear()
	rings.clear()
	floaters.clear()
	shake = 0.0
	flash = 0.0


func update(delta: float) -> void:
	_time += delta
	shake = maxf(0.0, shake - delta * 2.8)
	flash = maxf(0.0, flash - delta * 3.2)

	for index in range(particles.size() - 1, -1, -1):
		var particle: Dictionary = particles[index]
		var life := float(particle["life"]) - delta
		if life <= 0.0:
			particles.remove_at(index)
			continue
		particle["life"] = life
		var velocity: Vector2 = particle["vel"]
		velocity.y += float(particle["gravity"]) * delta
		velocity *= maxf(0.0, 1.0 - float(particle["drag"]) * delta)
		particle["vel"] = velocity
		particle["pos"] = Vector2(particle["pos"]) + velocity * delta
		particle["rot"] = float(particle["rot"]) + float(particle["spin"]) * delta

	for index in range(rings.size() - 1, -1, -1):
		var ring: Dictionary = rings[index]
		ring["life"] = float(ring["life"]) - delta
		if float(ring["life"]) <= 0.0:
			rings.remove_at(index)

	for index in range(floaters.size() - 1, -1, -1):
		var floater: Dictionary = floaters[index]
		floater["life"] = float(floater["life"]) - delta
		floater["pos"] = Vector2(floater["pos"]) + Vector2(0.0, -52.0 * delta)
		if float(floater["life"]) <= 0.0:
			floaters.remove_at(index)


## Emite un estallido de partículas.
## kind: "spark" (estela), "shard" (fragmento triangular) o "dot" (punto con brillo).
func burst(
	position: Vector2,
	color: Color,
	count: int,
	speed_min: float,
	speed_max: float,
	kind: String = "spark",
	direction: float = -PI * 0.5,
	spread: float = TAU,
	life: float = 0.6,
	size: float = 3.0,
	gravity: float = 520.0
) -> void:
	for _index in range(count):
		if particles.size() >= MAX_PARTICLES:
			particles.remove_at(0)
		var angle := direction + _rng.randf_range(-spread * 0.5, spread * 0.5)
		var speed := _rng.randf_range(speed_min, speed_max)
		var particle_life := life * _rng.randf_range(0.65, 1.15)
		particles.append({
			"pos": position,
			"vel": Vector2.from_angle(angle) * speed,
			"life": particle_life,
			"max_life": particle_life,
			"size": size * _rng.randf_range(0.7, 1.3),
			"color": color,
			"kind": kind,
			"gravity": gravity,
			"drag": 2.2 if kind == "dot" else 1.4,
			"rot": _rng.randf() * TAU,
			"spin": _rng.randf_range(-9.0, 9.0),
		})


func add_ring(
	position: Vector2,
	color: Color,
	start_radius: float,
	end_radius: float,
	life: float = 0.45,
	width: float = 4.0
) -> void:
	if rings.size() >= MAX_RINGS:
		rings.remove_at(0)
	rings.append({
		"pos": position,
		"color": color,
		"from": start_radius,
		"to": end_radius,
		"life": life,
		"max_life": life,
		"width": width,
	})


func add_floater(
	text: String,
	position: Vector2,
	color: Color,
	font_size: int = 22,
	life: float = 0.9
) -> void:
	if floaters.size() >= MAX_FLOATERS:
		floaters.remove_at(0)
	floaters.append({
		"text": text,
		"pos": position,
		"color": color,
		"size": font_size,
		"life": life,
		"max_life": life,
	})


func add_shake(amount: float) -> void:
	shake = clampf(maxf(shake, amount), 0.0, 1.2)


func add_flash(color: Color, amount: float) -> void:
	flash_color = color
	flash = clampf(maxf(flash, amount), 0.0, 1.0)


func shake_offset() -> Vector2:
	if shake <= 0.0:
		return Vector2.ZERO
	var strength := shake * shake * 14.0
	return Vector2(
		sin(_time * 71.0) + sin(_time * 43.0) * 0.5,
		cos(_time * 59.0) + sin(_time * 37.0) * 0.5
	) * strength * 0.66


func randf_range(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


func draw(canvas: CanvasItem) -> void:
	for ring in rings:
		var ratio := 1.0 - float(ring["life"]) / float(ring["max_life"])
		var eased := 1.0 - pow(1.0 - ratio, 3.0)
		var radius := lerpf(float(ring["from"]), float(ring["to"]), eased)
		var ring_color: Color = ring["color"]
		var alpha := (1.0 - ratio) * ring_color.a
		canvas.draw_arc(
			Vector2(ring["pos"]),
			radius,
			0.0,
			TAU,
			40,
			Color(ring_color, alpha * 0.25),
			float(ring["width"]) * 3.0,
			true
		)
		canvas.draw_arc(
			Vector2(ring["pos"]),
			radius,
			0.0,
			TAU,
			40,
			Color(ring_color, alpha),
			float(ring["width"]) * (1.0 - ratio * 0.6),
			true
		)

	for particle in particles:
		var life_ratio := clampf(float(particle["life"]) / float(particle["max_life"]), 0.0, 1.0)
		var color: Color = particle["color"]
		var position: Vector2 = particle["pos"]
		var size := float(particle["size"])
		match String(particle["kind"]):
			"spark":
				var velocity: Vector2 = particle["vel"]
				var tail := position - velocity * 0.035
				canvas.draw_line(
					tail,
					position,
					Color(color, life_ratio * 0.9),
					size * (0.4 + life_ratio * 0.6),
					true
				)
			"shard":
				var rotation := float(particle["rot"])
				var shard_size := size * (0.5 + life_ratio * 0.5)
				canvas.draw_colored_polygon(
					PackedVector2Array([
						position + Vector2(shard_size * 1.4, 0.0).rotated(rotation),
						position + Vector2(-shard_size, shard_size).rotated(rotation),
						position + Vector2(-shard_size * 0.6, -shard_size).rotated(rotation),
					]),
					Color(color, life_ratio)
				)
			_:
				canvas.draw_circle(position, size * 2.4 * life_ratio, Color(color, life_ratio * 0.18))
				canvas.draw_circle(position, size * life_ratio, Color(color, life_ratio))


func draw_floaters(canvas: CanvasItem, font: Font) -> void:
	for floater in floaters:
		var life_ratio := clampf(float(floater["life"]) / float(floater["max_life"]), 0.0, 1.0)
		var appear := clampf((1.0 - life_ratio) * 6.0, 0.0, 1.0)
		var alpha := minf(appear, life_ratio * 2.2)
		var font_size := int(float(floater["size"]) * (0.8 + appear * 0.2))
		var text := String(floater["text"])
		var color: Color = floater["color"]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var origin := Vector2(floater["pos"]) - Vector2(width * 0.5, 0.0)
		canvas.draw_string_outline(
			font,
			origin,
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			8,
			Color(color, alpha * 0.25)
		)
		canvas.draw_string_outline(
			font,
			origin,
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			3,
			Color(0.02, 0.02, 0.08, alpha * 0.8)
		)
		canvas.draw_string(
			font,
			origin,
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			Color(color, alpha)
		)
