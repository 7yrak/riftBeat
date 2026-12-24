extends Node2D

const ObstacleCatalog = preload("res://scripts/obstacles/obstacle_catalog.gd")
const ObstacleRuntime = preload("res://scripts/obstacles/obstacle_runtime.gd")
const RiftFxScript = preload("res://scripts/visual/rift_fx.gd")
const RiftBackdropScript = preload("res://scripts/visual/rift_backdrop.gd")

enum GameState {
	TITLE,
	PLAYING,
	GAME_OVER,
	VICTORY,
}

const VIEW_SIZE := Vector2(1280.0, 720.0)
const PLAYER_X := 220.0
const PLAYER_SIZE := Vector2(46.0, 56.0)
const LANE_Y := [350.0, 535.0]
const BPM := 120.0
const BEAT_INTERVAL := 60.0 / BPM
const ROUND_DURATION := 45.0
const GRAVITY := 1900.0
const JUMP_SPEED := -720.0
const RIFT_ROLL_TURNS := 1.25
const RIFT_ROLL_SPEED := 10.5
const TRAIL_INTERVAL := 0.045
const TRAIL_LIFETIME := 0.32
const MAX_RIFT_CHARGES := 3
const RIFT_PULSE_RANGE := 330.0
const PULSE_BUTTON_RECT := Rect2(470.0, 620.0, 340.0, 70.0)
const CLICK_SAMPLE_COUNT := 2600
const SAMPLE_RATE := 44100.0
const OBSTACLE_PATTERN := [0, 1, 1, 0, 0, 1, 0, 1, 1, 0, 1, 0]

const COLOR_BG := Color("#06091f")
const COLOR_CYAN := Color("#42f5e9")
const COLOR_PINK := Color("#ff4fd8")
const COLOR_WHITE := Color("#f3f7ff")
const COLOR_MUTED := Color("#7f8ab8")
const COLOR_DANGER := Color("#ff506f")
const COLOR_GOLD := Color("#ffd166")
const COLOR_PANEL := Color("#0b0828")
const TITLE_SCROLL_SPEED := 170.0
const SWITCH_BUTTON_RECT := Rect2(54.0, 620.0, 286.0, 70.0)
const JUMP_BUTTON_RECT := Rect2(940.0, 620.0, 286.0, 70.0)

var game_state: int = GameState.TITLE
var active_lane := 0
var jump_offset := 0.0
var jump_velocity := 0.0
var player_rotation := 0.0
var roll_target := 0.0
var roll_direction := 1.0
var takeoff_squash := 0.0
var landing_impact := 0.0
var trail_timer := 0.0
var elapsed_time := 0.0
var beat_timer := 0.0
var beat_count := 0
var beat_pulse := 0.0
var switch_flash := 0.0
var switch_cooldown := 0.0
var invulnerability := 0.0
var current_gravity_scale := 1.0
var rift_charges := MAX_RIFT_CHARGES
var rift_pulse_cooldown := 0.0
var rift_pulse_flash := 0.0
var pulse_burst_position := Vector2.ZERO
var ambient_time := 0.0
var score := 0
var combo := 0
var best_combo := 0
var lives := 3
var is_paused := false
var obstacles: Array[Dictionary] = []
var jump_trail: Array[Dictionary] = []

# Estado puramente visual: no interviene en puntaje, vidas ni colisiones.
var fx: RiftFx
var backdrop: RiftBackdrop
var scroll_speed := TITLE_SCROLL_SPEED
var scroll_distance := 0.0
var idle_beat_timer := 0.0
var idle_beat_count := 0
var world_tint := COLOR_CYAN
var player_color := COLOR_CYAN
var displayed_score := 0.0
var combo_pop := 0.0
var lives_pop := 0.0
var run_spark_timer := 0.0
var firework_timer := 0.0
var end_screen_time := 0.0
var frame_pulse_target := -1
var button_flash := {"switch": 0.0, "pulse": 0.0, "jump": 0.0, "denied": 0.0}
var font_title: FontVariation
var font_ui: FontVariation
var font_body: Font
var panel_style: StyleBoxFlat
var button_style: StyleBoxFlat

var audio_player: AudioStreamPlayer
var synth_playback: AudioStreamGeneratorPlayback
var click_samples_left := 0
var click_phase := 0.0
var click_frequency := 880.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_visuals()
	_setup_audio()
	get_viewport().size_changed.connect(queue_redraw)
	queue_redraw()


func _exit_tree() -> void:
	if audio_player != null:
		audio_player.stop()
		audio_player.stream = null
	synth_playback = null


func _process(delta: float) -> void:
	ambient_time += delta
	_fill_audio_buffer()
	beat_pulse = maxf(0.0, beat_pulse - delta * 3.8)
	switch_flash = maxf(0.0, switch_flash - delta * 4.5)
	rift_pulse_flash = maxf(0.0, rift_pulse_flash - delta * 4.2)

	if game_state == GameState.PLAYING and not is_paused:
		_update_game(delta)

	_update_visuals(delta)
	queue_redraw()


func _update_game(delta: float) -> void:
	elapsed_time += delta
	beat_timer += delta
	switch_cooldown = maxf(0.0, switch_cooldown - delta)
	invulnerability = maxf(0.0, invulnerability - delta)
	rift_pulse_cooldown = maxf(0.0, rift_pulse_cooldown - delta)
	takeoff_squash = maxf(0.0, takeoff_squash - delta * 7.5)
	landing_impact = maxf(0.0, landing_impact - delta * 5.5)
	_update_jump_trail(delta)

	while beat_timer >= BEAT_INTERVAL:
		beat_timer -= BEAT_INTERVAL
		_on_beat()

	var speed := minf(430.0, 320.0 + elapsed_time * 2.4)
	scroll_speed = speed
	for obstacle in obstacles:
		ObstacleRuntime.update(obstacle, delta, speed, beat_count)

	current_gravity_scale = 1.0
	for obstacle in obstacles:
		current_gravity_scale *= ObstacleRuntime.gravity_scale_at(
			obstacle,
			PLAYER_X,
			active_lane
		)
	current_gravity_scale = clampf(current_gravity_scale, 0.25, 2.2)

	if jump_offset < 0.0 or jump_velocity < 0.0:
		player_rotation = move_toward(
			player_rotation,
			roll_target,
			RIFT_ROLL_SPEED * delta
		)
		trail_timer -= delta
		while trail_timer <= 0.0:
			_add_jump_trail_sample()
			trail_timer += TRAIL_INTERVAL
		jump_velocity += GRAVITY * current_gravity_scale * delta
		jump_offset += jump_velocity * delta
		if jump_offset >= 0.0:
			jump_offset = 0.0
			jump_velocity = 0.0
			player_rotation = roll_target
			landing_impact = 1.0
			_on_landing_fx()

	for index in range(obstacles.size() - 1, -1, -1):
		var obstacle := obstacles[index]

		if not bool(obstacle["passed"]) and float(obstacle["x"]) < PLAYER_X:
			obstacle["passed"] = true
			combo += 1
			best_combo = maxi(best_combo, combo)
			score += int(obstacle["reaction"]["score"]) + combo * 5
			_on_obstacle_passed_fx(obstacle)

		if _obstacle_hits_player(obstacle):
			obstacles.remove_at(index)
			_take_hit()
			continue

		if float(obstacle["x"]) < -120.0 - float(obstacle["width"]) * 0.5:
			obstacles.remove_at(index)

	if elapsed_time >= ROUND_DURATION:
		_finish_game(true)


func _on_beat() -> void:
	beat_count += 1
	beat_pulse = 1.0
	score += 5
	_trigger_click(beat_count % 4 == 1)
	_on_beat_fx(beat_count)

	var cycle_index := int(beat_count / 24)
	var prototype_lane := cycle_index % 2
	var cycle_beat := posmod(beat_count, 24)

	if beat_count > 1 and cycle_beat == 1:
		rift_charges = mini(MAX_RIFT_CHARGES, rift_charges + 1)

	if cycle_beat == 4:
		_spawn_piece("light_gravity_zone", prototype_lane)
	elif cycle_beat == 10:
		_spawn_piece("rhythm_press", 1 - prototype_lane)
	elif cycle_beat == 18:
		_spawn_piece("cracked_block", prototype_lane)
	elif beat_count % 12 == 0:
		_spawn_obstacle(0)
		_spawn_obstacle(1)
	elif beat_count % 2 == 0:
		var pattern_index := posmod((beat_count / 2) - 1, OBSTACLE_PATTERN.size())
		_spawn_obstacle(OBSTACLE_PATTERN[pattern_index])


func _spawn_obstacle(lane: int) -> void:
	var height := 68.0
	if beat_count % 8 == 0:
		height = 82.0
	_spawn_piece("base_block", lane, VIEW_SIZE.x + 70.0, {
		"height": height,
		"max_height": height,
	})


func _spawn_piece(
	piece_id: String,
	lane: int,
	x_position: float = VIEW_SIZE.x + 70.0,
	modifiers: Dictionary = {}
) -> Dictionary:
	var obstacle := ObstacleCatalog.create(
		piece_id,
		lane,
		x_position,
		modifiers
	)
	obstacles.append(obstacle)
	return obstacle


func _obstacle_hits_player(obstacle: Dictionary) -> bool:
	if (
		invulnerability > 0.0
		or not ObstacleRuntime.affects_lane(obstacle, active_lane)
		or not ObstacleRuntime.is_solid(obstacle)
	):
		return false

	var player_rect := Rect2(
		Vector2(
			PLAYER_X - PLAYER_SIZE.x * 0.5,
			LANE_Y[active_lane] - PLAYER_SIZE.y + jump_offset
		),
		PLAYER_SIZE
	).grow(-6.0)
	var obstacle_rect := ObstacleRuntime.collision_rect(
		obstacle,
		LANE_Y[int(obstacle["lane"])]
	).grow(-4.0)
	return player_rect.intersects(obstacle_rect)


func _take_hit() -> void:
	lives -= 1
	combo = 0
	invulnerability = 1.1
	switch_flash = 1.0
	_trigger_damage_tone()
	_on_hit_fx()
	if lives <= 0:
		_finish_game(false)


func _finish_game(won: bool) -> void:
	game_state = GameState.VICTORY if won else GameState.GAME_OVER
	is_paused = false
	obstacles.clear()
	current_gravity_scale = 1.0
	_trigger_click(true)
	_on_finish_fx(won)


func start_game() -> void:
	game_state = GameState.PLAYING
	active_lane = 0
	jump_offset = 0.0
	jump_velocity = 0.0
	player_rotation = 0.0
	roll_target = 0.0
	roll_direction = 1.0
	takeoff_squash = 0.0
	landing_impact = 0.0
	trail_timer = 0.0
	elapsed_time = 0.0
	beat_timer = 0.0
	beat_count = 0
	beat_pulse = 0.0
	switch_flash = 0.0
	switch_cooldown = 0.0
	invulnerability = 0.0
	current_gravity_scale = 1.0
	rift_charges = MAX_RIFT_CHARGES
	rift_pulse_cooldown = 0.0
	rift_pulse_flash = 0.0
	pulse_burst_position = Vector2.ZERO
	score = 0
	combo = 0
	best_combo = 0
	lives = 3
	is_paused = false
	obstacles.clear()
	jump_trail.clear()
	if fx != null:
		fx.clear()
	displayed_score = 0.0
	combo_pop = 0.0
	lives_pop = 0.0
	end_screen_time = 0.0
	_on_beat()


func jump() -> void:
	if game_state != GameState.PLAYING or is_paused:
		return
	if is_zero_approx(jump_offset) and is_zero_approx(jump_velocity):
		jump_velocity = JUMP_SPEED
		roll_direction = 1.0 if active_lane == 0 else -1.0
		roll_target = player_rotation + roll_direction * TAU * RIFT_ROLL_TURNS
		takeoff_squash = 1.0
		trail_timer = 0.0
		_add_jump_trail_sample()
		_on_jump_fx()


func switch_dimension() -> void:
	if game_state != GameState.PLAYING or is_paused or switch_cooldown > 0.0:
		return
	active_lane = 1 - active_lane
	switch_cooldown = 0.16
	switch_flash = 1.0
	_on_switch_fx()


func activate_rift_pulse() -> bool:
	if (
		game_state != GameState.PLAYING
		or is_paused
		or rift_charges <= 0
		or rift_pulse_cooldown > 0.0
	):
		if game_state == GameState.PLAYING and not is_paused and rift_charges <= 0:
			button_flash["denied"] = 1.0
		return false

	var target_index := _find_pulse_target()
	if target_index < 0:
		button_flash["denied"] = 1.0
		return false

	var target := obstacles[target_index]
	var result := ObstacleRuntime.apply_power(target, "rift_pulse")
	if not bool(result["applied"]):
		return false

	rift_charges -= 1
	rift_pulse_cooldown = 0.28
	rift_pulse_flash = 1.0
	pulse_burst_position = Vector2(
		float(target["x"]),
		LANE_Y[int(target["lane"])] - float(target["height"]) * 0.5
	)
	_trigger_click(true)

	_on_pulse_fx(target, bool(result["destroyed"]))
	if bool(result["destroyed"]):
		score += int(target["reaction"]["score"])
		combo += 1
		best_combo = maxi(best_combo, combo)
		obstacles.remove_at(target_index)
	return true


func _find_pulse_target() -> int:
	var closest_index := -1
	var closest_distance := RIFT_PULSE_RANGE + 1.0
	for index in range(obstacles.size()):
		var obstacle := obstacles[index]
		if (
			not ObstacleRuntime.affects_lane(obstacle, active_lane)
			or not ObstacleRuntime.can_receive_power(obstacle, "rift_pulse")
		):
			continue
		var distance := float(obstacle["x"]) - PLAYER_X
		if distance >= -30.0 and distance <= RIFT_PULSE_RANGE and distance < closest_distance:
			closest_distance = distance
			closest_index = index
	return closest_index


func _update_jump_trail(delta: float) -> void:
	for index in range(jump_trail.size() - 1, -1, -1):
		jump_trail[index]["life"] = float(jump_trail[index]["life"]) - delta
		if float(jump_trail[index]["life"]) <= 0.0:
			jump_trail.remove_at(index)


func _add_jump_trail_sample() -> void:
	jump_trail.append({
		"center": _player_center(),
		"rotation": player_rotation,
		"life": TRAIL_LIFETIME,
		"lane": active_lane,
	})


func _toggle_pause() -> void:
	if game_state == GameState.PLAYING:
		is_paused = not is_paused


func show_title() -> void:
	game_state = GameState.TITLE
	is_paused = false
	active_lane = 0
	jump_offset = 0.0
	jump_velocity = 0.0
	player_rotation = 0.0
	roll_target = 0.0
	invulnerability = 0.0
	current_gravity_scale = 1.0
	obstacles.clear()
	jump_trail.clear()
	if fx != null:
		fx.clear()


## Botón Atrás de Android: pausa la partida, desde la pausa o el resultado
## vuelve a la portada y desde la portada sale del juego. Al salir de la app
## (una llamada, otra app) la partida queda en pausa.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and not is_paused:
		_toggle_pause()
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if game_state == GameState.TITLE:
		get_tree().quit()
	elif game_state == GameState.PLAYING and not is_paused:
		_toggle_pause()
	else:
		show_title()


func _handle_primary_action() -> void:
	match game_state:
		GameState.TITLE, GameState.GAME_OVER, GameState.VICTORY:
			start_game()
		GameState.PLAYING:
			jump()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE, KEY_UP, KEY_W, KEY_ENTER:
				_handle_primary_action()
			KEY_TAB, KEY_DOWN, KEY_S, KEY_SHIFT:
				switch_dimension()
			KEY_E, KEY_X, KEY_CTRL:
				activate_rift_pulse()
			KEY_R:
				start_game()
			KEY_ESCAPE, KEY_P:
				_toggle_pause()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenTouch and event.pressed:
		_handle_pointer(event.position)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_handle_pointer(event.position)
		get_viewport().set_input_as_handled()


func _handle_pointer(position: Vector2) -> void:
	if game_state != GameState.PLAYING:
		start_game()
	elif is_paused:
		_toggle_pause()
	elif PULSE_BUTTON_RECT.has_point(position):
		activate_rift_pulse()
	elif position.x < get_viewport_rect().size.x * 0.5:
		switch_dimension()
	else:
		jump()


func _setup_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	audio_player = AudioStreamPlayer.new()
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = SAMPLE_RATE
	generator.buffer_length = 0.12
	audio_player.stream = generator
	audio_player.volume_db = -7.0
	add_child(audio_player)
	audio_player.play()
	synth_playback = audio_player.get_stream_playback()


func _trigger_click(accent: bool) -> void:
	click_samples_left = CLICK_SAMPLE_COUNT
	click_phase = 0.0
	click_frequency = 1040.0 if accent else 720.0


func _trigger_damage_tone() -> void:
	click_samples_left = CLICK_SAMPLE_COUNT * 2
	click_phase = 0.0
	click_frequency = 170.0


func _fill_audio_buffer() -> void:
	if synth_playback == null:
		return
	var frames_available := synth_playback.get_frames_available()
	for _frame in range(frames_available):
		var sample := 0.0
		if click_samples_left > 0:
			var envelope := float(click_samples_left) / float(CLICK_SAMPLE_COUNT)
			envelope = minf(1.0, envelope)
			sample = sin(click_phase) * 0.16 * envelope * envelope
			click_phase += TAU * click_frequency / SAMPLE_RATE
			click_samples_left -= 1
		synth_playback.push_frame(Vector2(sample, sample))


# ---------------------------------------------------------------------------
# Presentación visual
# Todo lo que sigue solo dibuja o actualiza estado visual. La lógica de juego,
# el puntaje y las colisiones viven arriba y no dependen de estas funciones.
# ---------------------------------------------------------------------------


func _setup_visuals() -> void:
	fx = RiftFxScript.new()
	backdrop = RiftBackdropScript.new(VIEW_SIZE)

	font_body = ThemeDB.fallback_font
	font_title = FontVariation.new()
	font_title.base_font = font_body
	font_title.variation_embolden = 0.85
	font_title.set_spacing(TextServer.SPACING_GLYPH, 5)
	font_ui = FontVariation.new()
	font_ui.base_font = font_body
	font_ui.variation_embolden = 0.45
	font_ui.set_spacing(TextServer.SPACING_GLYPH, 2)

	panel_style = StyleBoxFlat.new()
	panel_style.set_corner_radius_all(16)
	panel_style.set_border_width_all(2)
	panel_style.shadow_size = 14
	panel_style.anti_aliasing = true

	button_style = StyleBoxFlat.new()
	button_style.set_corner_radius_all(22)
	button_style.set_border_width_all(3)
	button_style.anti_aliasing = true


func _update_visuals(delta: float) -> void:
	if fx == null:
		return
	fx.update(delta)
	for key in button_flash.keys():
		button_flash[key] = maxf(0.0, float(button_flash[key]) - delta * 4.0)
	combo_pop = maxf(0.0, combo_pop - delta * 4.5)
	lives_pop = maxf(0.0, lives_pop - delta * 1.6)

	var target_tint := _lane_color(active_lane)
	if game_state == GameState.GAME_OVER:
		target_tint = COLOR_DANGER
	elif game_state == GameState.VICTORY:
		target_tint = COLOR_GOLD
	world_tint = world_tint.lerp(target_tint, clampf(delta * 5.0, 0.0, 1.0))
	player_color = player_color.lerp(_lane_color(active_lane), clampf(delta * 14.0, 0.0, 1.0))
	displayed_score = move_toward(
		displayed_score,
		float(score),
		maxf(60.0, absf(float(score) - displayed_score) * 9.0) * delta
	)

	if game_state == GameState.PLAYING:
		if is_paused:
			return
		scroll_distance += scroll_speed * delta
		_emit_run_sparks(delta)
		return

	# Fuera de la partida el escenario sigue latiendo con un pulso propio.
	var idle_speed := TITLE_SCROLL_SPEED if game_state == GameState.TITLE else 70.0
	scroll_speed = move_toward(scroll_speed, idle_speed, delta * 260.0)
	scroll_distance += scroll_speed * delta
	end_screen_time += delta
	idle_beat_timer += delta
	while idle_beat_timer >= BEAT_INTERVAL:
		idle_beat_timer -= BEAT_INTERVAL
		idle_beat_count += 1
		beat_pulse = 1.0
		if idle_beat_count % 4 == 1:
			fx.add_ring(_player_center(), Color(player_color, 0.55), 30.0, 86.0, 0.5, 2.0)

	if game_state == GameState.VICTORY:
		firework_timer -= delta
		if firework_timer <= 0.0:
			firework_timer = 0.42
			_launch_firework()


func _emit_run_sparks(delta: float) -> void:
	if not is_zero_approx(jump_offset):
		return
	run_spark_timer -= delta
	if run_spark_timer > 0.0:
		return
	run_spark_timer = 0.05
	fx.burst(
		Vector2(PLAYER_X - 22.0, float(LANE_Y[active_lane]) - 3.0),
		player_color,
		1,
		140.0,
		280.0,
		"spark",
		PI + 0.25,
		0.5,
		0.32,
		2.2,
		260.0
	)


func _launch_firework() -> void:
	var colors := [COLOR_CYAN, COLOR_PINK, COLOR_GOLD, COLOR_WHITE]
	var position := Vector2(fx.randf_range(180.0, 1100.0), fx.randf_range(110.0, 330.0))
	var color: Color = colors[int(fx.randf_range(0.0, 3.99))]
	fx.burst(position, color, 26, 110.0, 320.0, "dot", 0.0, TAU, 1.1, 2.6, 160.0)
	fx.add_ring(position, Color(color, 0.6), 8.0, 90.0, 0.6, 2.0)


func _on_beat_fx(beat_number: int) -> void:
	if fx == null:
		return
	if beat_number % 4 == 1:
		fx.add_ring(_player_center(), Color(player_color, 0.5), 30.0, 92.0, 0.45, 2.0)
	fx.burst(
		Vector2(PLAYER_X, float(LANE_Y[active_lane])),
		Color(player_color, 0.9),
		3,
		60.0,
		150.0,
		"dot",
		-PI * 0.5,
		1.4,
		0.35,
		1.6,
		260.0
	)


func _on_jump_fx() -> void:
	if fx == null:
		return
	button_flash["jump"] = 1.0
	fx.burst(
		Vector2(PLAYER_X, float(LANE_Y[active_lane]) - 2.0),
		Color(COLOR_WHITE.lerp(player_color, 0.5), 0.85),
		9,
		60.0,
		190.0,
		"dot",
		-PI * 0.5,
		2.6,
		0.42,
		2.4,
		320.0
	)


func _on_landing_fx() -> void:
	if fx == null:
		return
	fx.burst(
		Vector2(PLAYER_X, float(LANE_Y[active_lane]) - 2.0),
		player_color,
		12,
		150.0,
		330.0,
		"spark",
		-PI * 0.5,
		PI * 0.9,
		0.38,
		2.4,
		900.0
	)
	fx.add_shake(0.14)


func _on_switch_fx() -> void:
	if fx == null:
		return
	button_flash["switch"] = 1.0
	var new_color := _lane_color(active_lane)
	var center := _player_center()
	fx.burst(center, new_color, 16, 130.0, 320.0, "spark", 0.0, TAU, 0.42, 2.6, 0.0)
	fx.add_ring(center, new_color, 18.0, 84.0, 0.35, 3.0)
	fx.add_flash(new_color, 0.07)


func _on_obstacle_passed_fx(obstacle: Dictionary) -> void:
	if fx == null:
		return
	var gained := int(obstacle["reaction"]["score"]) + combo * 5
	combo_pop = 1.0
	fx.add_floater(
		"+%d" % gained,
		Vector2(PLAYER_X + 46.0, float(LANE_Y[active_lane]) - 104.0),
		COLOR_GOLD,
		20,
		0.7
	)
	if combo > 0 and combo % 5 == 0:
		fx.add_floater("COMBO x%d" % combo, Vector2(VIEW_SIZE.x * 0.5, 196.0), COLOR_GOLD, 36, 1.1)
		fx.add_ring(_player_center(), COLOR_GOLD, 26.0, 130.0, 0.55, 3.0)
		fx.burst(_player_center(), COLOR_GOLD, 18, 120.0, 300.0, "dot", -PI * 0.5, TAU, 0.7, 2.4, 200.0)
		fx.add_flash(COLOR_GOLD, 0.06)


func _on_hit_fx() -> void:
	if fx == null:
		return
	var center := _player_center()
	lives_pop = 1.0
	fx.add_shake(0.95)
	fx.add_flash(COLOR_DANGER, 0.55)
	fx.burst(center, COLOR_DANGER, 18, 160.0, 420.0, "shard", -PI * 0.5, TAU, 0.75, 7.0, 700.0)
	fx.burst(center, COLOR_WHITE, 10, 120.0, 300.0, "spark", -PI * 0.5, TAU, 0.45, 2.4, 300.0)
	fx.add_ring(center, COLOR_DANGER, 24.0, 120.0, 0.5, 4.0)
	fx.add_floater("-1 VIDA", center + Vector2(0.0, -70.0), COLOR_DANGER, 24, 0.9)


func _on_pulse_fx(target: Dictionary, destroyed: bool) -> void:
	if fx == null:
		return
	button_flash["pulse"] = 1.0
	var color := _lane_color(int(target["lane"]))
	fx.add_ring(pulse_burst_position, COLOR_WHITE, 16.0, 120.0, 0.45, 4.0)
	fx.add_flash(COLOR_WHITE, 0.12)
	fx.add_shake(0.38)
	if destroyed:
		fx.burst(pulse_burst_position, color, 20, 160.0, 460.0, "shard", -PI * 0.35, PI * 1.6, 0.9, 8.0, 900.0)
		fx.burst(pulse_burst_position, COLOR_WHITE, 12, 200.0, 420.0, "spark", 0.0, TAU, 0.4, 2.6, 0.0)
		fx.add_floater(
			"QUIEBRE +%d" % int(target["reaction"]["score"]),
			pulse_burst_position + Vector2(0.0, -70.0),
			COLOR_WHITE,
			24,
			0.9
		)


func _on_finish_fx(won: bool) -> void:
	if fx == null:
		return
	end_screen_time = 0.0
	idle_beat_timer = 0.0
	if won:
		firework_timer = 0.0
		fx.add_flash(COLOR_GOLD, 0.3)
		for _index in range(3):
			_launch_firework()
	else:
		var center := _player_center()
		fx.add_shake(0.7)
		fx.burst(center, player_color, 26, 180.0, 480.0, "shard", -PI * 0.5, TAU, 1.0, 8.0, 800.0)
		fx.add_ring(center, COLOR_DANGER, 20.0, 200.0, 0.8, 5.0)


func _lane_color(lane: int) -> Color:
	return COLOR_CYAN if lane == 0 else COLOR_PINK


func _beat_phase() -> float:
	if game_state == GameState.PLAYING:
		return clampf(beat_timer / BEAT_INTERVAL, 0.0, 1.0)
	return clampf(idle_beat_timer / BEAT_INTERVAL, 0.0, 1.0)


func _beat_index() -> int:
	return beat_count if game_state == GameState.PLAYING else idle_beat_count


func _draw() -> void:
	if fx == null:
		return
	frame_pulse_target = (
		_find_pulse_target() if game_state == GameState.PLAYING else -1
	)

	backdrop.draw(
		self,
		ambient_time,
		scroll_distance,
		beat_pulse,
		_beat_phase(),
		world_tint,
		COLOR_CYAN,
		COLOR_PINK
	)

	draw_set_transform(fx.shake_offset())
	_draw_lanes()
	_draw_obstacles()
	_draw_player()
	if game_state != GameState.VICTORY:
		fx.draw(self)
	fx.draw_floaters(self, font_ui)
	draw_set_transform(Vector2.ZERO)

	_draw_screen_effects()
	_draw_hud()
	_draw_touch_controls()

	match game_state:
		GameState.TITLE:
			_draw_title()
		GameState.GAME_OVER:
			_draw_end_screen(false)
		GameState.VICTORY:
			_draw_end_screen(true)
			# Los fuegos artificiales de la victoria quedan sobre el panel.
			fx.draw(self)

	if is_paused:
		_draw_pause()


func _draw_lanes() -> void:
	for lane in range(2):
		var lane_color := _lane_color(lane)
		var is_active := lane == active_lane
		var y: float = LANE_Y[lane]
		var strength := 1.0 if is_active else 0.3
		var pulse := beat_pulse * strength

		_draw_vertical_gradient(
			Rect2(0.0, y, VIEW_SIZE.x, 48.0),
			Color(lane_color, 0.14 * strength + pulse * 0.06),
			Color(lane_color, 0.0)
		)
		draw_line(Vector2(0.0, y), Vector2(VIEW_SIZE.x, y), Color(lane_color, 0.05 * strength + pulse * 0.03), 24.0)
		draw_line(Vector2(0.0, y), Vector2(VIEW_SIZE.x, y), Color(lane_color, 0.14 * strength + pulse * 0.06), 10.0)
		draw_line(
			Vector2(0.0, y),
			Vector2(VIEW_SIZE.x, y),
			Color(lane_color.lightened(0.35), 0.95 * strength),
			3.0 if is_active else 2.0
		)
		_draw_rhythm_ticks(y, lane_color, strength)

		if is_active:
			# Plataforma de impacto bajo el cubo: late con cada pulso.
			var pad_radius := 44.0 + beat_pulse * 10.0
			_draw_ellipse_outline(
				Vector2(PLAYER_X, y + 2.0),
				pad_radius,
				8.0 + beat_pulse * 2.0,
				Color(lane_color, 0.35 + beat_pulse * 0.45),
				2.0
			)

		_draw_glow_text(
			"DIMENSIÓN %s" % ("CYAN" if lane == 0 else "MAGENTA"),
			Vector2(28.0, y - 16.0),
			14,
			Color(lane_color, 0.85 if is_active else 0.32),
			Color(lane_color, 0.35 if is_active else 0.0),
			font_ui,
			false
		)


func _draw_rhythm_ticks(lane_y: float, color: Color, strength: float) -> void:
	# Cada marca llega bajo el cubo exactamente en un pulso de 120 BPM.
	var spacing := maxf(90.0, scroll_speed * BEAT_INTERVAL)
	var phase := _beat_phase()
	var first := -int(ceil(PLAYER_X / spacing)) - 1
	var last := int(ceil((VIEW_SIZE.x - PLAYER_X) / spacing)) + 1
	for step in range(first, last + 1):
		var x := PLAYER_X + (float(step) - phase) * spacing
		if x < -20.0 or x > VIEW_SIZE.x + 20.0:
			continue
		var downbeat := posmod(_beat_index() + step, 4) == 1
		var near := 1.0 - clampf(absf(x - PLAYER_X) / 300.0, 0.0, 1.0)
		var alpha := (0.22 + near * 0.55) * strength
		var tick_height := 12.0 if downbeat else 6.0
		draw_line(
			Vector2(x, lane_y + 5.0),
			Vector2(x, lane_y + 5.0 + tick_height),
			Color(color, alpha),
			3.0 if downbeat else 2.0
		)
		if downbeat:
			_draw_diamond(Vector2(x, lane_y + 24.0), 4.0, Color(color, alpha))


func _draw_obstacles() -> void:
	for obstacle in obstacles:
		if String(obstacle["visual"]["shape"]) == "gravity_zone":
			_draw_gravity_zone(obstacle)
	for index in range(obstacles.size()):
		var obstacle := obstacles[index]
		if String(obstacle["visual"]["shape"]) != "gravity_zone":
			_draw_solid_obstacle(obstacle, index == frame_pulse_target)


func _draw_gravity_zone(obstacle: Dictionary) -> void:
	var lane := int(obstacle["lane"])
	var zone_color := _lane_color(lane)
	var lane_y: float = LANE_Y[lane]
	var rect := Rect2(
		Vector2(
			float(obstacle["x"]) - float(obstacle["width"]) * 0.5,
			lane_y - float(obstacle["height"])
		),
		Vector2(float(obstacle["width"]), float(obstacle["height"]))
	)
	var opacity := 0.85 if lane == active_lane else 0.25

	_draw_vertical_gradient(rect, Color(zone_color, 0.02 * opacity), Color(zone_color, 0.24 * opacity))
	draw_line(rect.position, Vector2(rect.position.x, rect.end.y), Color(zone_color, 0.5 * opacity), 2.0)
	draw_line(Vector2(rect.end.x, rect.position.y), rect.end, Color(zone_color, 0.5 * opacity), 2.0)

	var wave := PackedVector2Array()
	for step in range(25):
		var t := float(step) / 24.0
		wave.append(Vector2(
			rect.position.x + rect.size.x * t,
			rect.position.y + sin(ambient_time * 4.0 + t * 12.0) * 4.0
		))
	draw_polyline(wave, Color(zone_color, 0.22 * opacity), 9.0, true)
	draw_polyline(wave, Color(zone_color.lightened(0.3), 0.85 * opacity), 2.5, true)

	for mote in range(14):
		var travel := fposmod(ambient_time * 60.0 + mote * 31.0, rect.size.y)
		var mote_position := Vector2(
			rect.position.x + fposmod(mote * 41.0, rect.size.x),
			rect.end.y - travel
		)
		var fade := 1.0 - travel / rect.size.y
		draw_circle(mote_position, 2.2, Color(zone_color.lightened(0.4), 0.7 * fade * opacity))

	for marker in range(5):
		var marker_x := rect.position.x + 32.0 + marker * 56.0
		if marker_x > rect.end.x - 10.0:
			continue
		var drift := fmod(ambient_time * 42.0 + marker * 19.0, 72.0)
		var marker_y := rect.end.y - 22.0 - drift
		var arrow_color := Color(zone_color, 0.6 * opacity * (1.0 - drift / 72.0))
		draw_line(Vector2(marker_x, marker_y + 16.0), Vector2(marker_x, marker_y - 10.0), arrow_color, 3.0)
		draw_polyline(
			PackedVector2Array([
				Vector2(marker_x - 7.0, marker_y - 3.0),
				Vector2(marker_x, marker_y - 11.0),
				Vector2(marker_x + 7.0, marker_y - 3.0),
			]),
			arrow_color,
			3.0
		)

	var gravity_percent := roundi(float(obstacle["gravity"]["scale"]) * 100.0)
	_draw_glow_text(
		"GRAVEDAD %d%%" % gravity_percent,
		Vector2(rect.position.x + 14.0, rect.position.y + 28.0),
		14,
		Color(zone_color.lightened(0.3), 0.9 * opacity),
		Color(zone_color, 0.3 * opacity),
		font_ui,
		false
	)


func _draw_solid_obstacle(obstacle: Dictionary, is_pulse_target: bool) -> void:
	var lane := int(obstacle["lane"])
	var lane_y: float = LANE_Y[lane]
	var obstacle_color := _lane_color(lane)
	var rect := ObstacleRuntime.collision_rect(obstacle, lane_y)
	var affects_active_lane := ObstacleRuntime.affects_lane(obstacle, active_lane)
	var opacity := 1.0 if affects_active_lane else 0.26
	var is_active := bool(obstacle["rhythm"]["active"])
	if not is_active:
		opacity *= 0.4
	var glow := (0.08 + beat_pulse * 0.07) * opacity

	# Halo de neón y reflejo sobre la pista.
	draw_rect(rect.grow(16.0), Color(obstacle_color, glow * 0.45), true)
	draw_rect(rect.grow(7.0), Color(obstacle_color, glow), true)
	_draw_vertical_gradient(
		Rect2(rect.position.x, lane_y + 3.0, rect.size.x, minf(rect.size.y * 0.5, 42.0)),
		Color(obstacle_color, 0.18 * opacity),
		Color(obstacle_color, 0.0)
	)

	_draw_vertical_gradient(
		rect,
		Color(obstacle_color.lightened(0.2), 0.5 * opacity),
		Color(obstacle_color.darkened(0.6), 0.62 * opacity)
	)
	draw_rect(rect, Color(obstacle_color.lightened(0.3), opacity), false, 3.0)
	draw_line(
		rect.position + Vector2(3.0, 2.0),
		Vector2(rect.end.x - 3.0, rect.position.y + 2.0),
		Color(COLOR_WHITE, 0.75 * opacity),
		2.0
	)

	match String(obstacle["visual"]["shape"]):
		"press":
			_draw_press_details(rect, obstacle_color, opacity, is_active)
		"cracked":
			_draw_cracked_details(rect, obstacle_color, opacity, is_pulse_target)
		_:
			var center := rect.get_center()
			for chevron in range(2):
				var offset_x := 9.0 - chevron * 14.0 + sin(ambient_time * 8.0) * 2.0
				draw_polyline(
					PackedVector2Array([
						center + Vector2(offset_x + 7.0, -11.0),
						center + Vector2(offset_x - 5.0, 0.0),
						center + Vector2(offset_x + 7.0, 11.0),
					]),
					Color(COLOR_WHITE, (0.75 - chevron * 0.3) * opacity),
					3.0,
					true
				)
			for stripe in range(2):
				var stripe_y := rect.end.y - 10.0 - stripe * 8.0
				draw_line(
					Vector2(rect.position.x + 7.0, stripe_y),
					Vector2(rect.end.x - 7.0, stripe_y),
					Color(obstacle_color.lightened(0.2), 0.45 * opacity),
					2.0
				)


func _draw_press_details(rect: Rect2, color: Color, opacity: float, is_active: bool) -> void:
	var cap_rect := Rect2(rect.position.x - 10.0, rect.position.y, rect.size.x + 20.0, 16.0)
	draw_rect(cap_rect, Color(COLOR_PANEL, 0.9 * opacity), true)
	var segments := 6
	var segment_width := cap_rect.size.x / float(segments)
	for segment in range(segments):
		if segment % 2 == 0:
			draw_rect(
				Rect2(cap_rect.position.x + segment * segment_width, cap_rect.position.y, segment_width, cap_rect.size.y),
				Color(COLOR_GOLD if is_active else COLOR_MUTED, 0.85 * opacity),
				true
			)
	draw_rect(cap_rect, Color(color.lightened(0.3), opacity), false, 2.0)

	var piston_top := rect.position.y + 16.0
	draw_line(
		Vector2(rect.get_center().x, piston_top),
		Vector2(rect.get_center().x, rect.end.y - 18.0),
		Color(COLOR_WHITE, 0.25 * opacity),
		12.0
	)
	draw_line(
		Vector2(rect.get_center().x, piston_top),
		Vector2(rect.get_center().x, rect.end.y - 18.0),
		Color(COLOR_WHITE, 0.6 * opacity),
		4.0
	)
	for light in range(3):
		var light_color := COLOR_DANGER if is_active else COLOR_MUTED
		var light_position := Vector2(rect.position.x + 17.0 + light * 20.0, rect.end.y - 11.0)
		var blink := 0.6 + 0.4 * beat_pulse if is_active else 0.5
		draw_circle(light_position, 8.0, Color(light_color, 0.25 * opacity * blink))
		draw_circle(light_position, 4.0, Color(light_color, opacity * blink))


func _draw_cracked_details(rect: Rect2, color: Color, opacity: float, is_pulse_target: bool) -> void:
	var center := rect.get_center()
	var core_pulse := 0.6 + 0.4 * sin(ambient_time * 7.0)
	draw_circle(center, 22.0, Color(COLOR_WHITE, 0.08 * opacity * core_pulse))
	draw_circle(center, 12.0, Color(color.lightened(0.5), 0.35 * opacity * core_pulse))

	var crack := PackedVector2Array([
		center + Vector2(-4.0, -36.0),
		center + Vector2(6.0, -14.0),
		center + Vector2(-8.0, 2.0),
		center + Vector2(8.0, 18.0),
		center + Vector2(1.0, 36.0),
	])
	draw_polyline(crack, Color(color.lightened(0.6), 0.35 * opacity), 8.0, true)
	draw_polyline(crack, Color(COLOR_WHITE, 0.95 * opacity), 2.5, true)
	draw_line(crack[1], crack[1] + Vector2(14.0, -6.0), Color(COLOR_WHITE, 0.7 * opacity), 2.0, true)
	draw_line(crack[3], crack[3] + Vector2(-14.0, 8.0), Color(COLOR_WHITE, 0.7 * opacity), 2.0, true)

	if is_pulse_target:
		# Retícula giratoria: el Rift Pulse alcanza este bloque.
		var spin := ambient_time * 3.0
		var radius := 46.0 + sin(ambient_time * 10.0) * 3.0
		for arc in range(4):
			var start := spin + arc * PI * 0.5
			draw_arc(center, radius, start, start + 0.9, 10, Color(COLOR_WHITE, 0.9), 3.0, true)
		_draw_text_centered_at("PULSO", Vector2(center.x, rect.position.y - 24.0), 14, COLOR_WHITE, font_ui)


func _draw_player() -> void:
	var lane_y: float = LANE_Y[active_lane]
	var center := _player_center()
	var blink := invulnerability > 0.0 and int(invulnerability * 12.0) % 2 == 0
	var opacity := 0.3 if blink else 1.0
	var air_height := clampf(-jump_offset / 145.0, 0.0, 1.0)
	var grounded := is_zero_approx(jump_offset)
	var shadow_width := lerpf(42.0, 23.0, air_height)
	var body_scale := Vector2.ONE
	body_scale.x += takeoff_squash * 0.16 + landing_impact * 0.22
	body_scale.y -= takeoff_squash * 0.13 + landing_impact * 0.18
	if grounded:
		body_scale *= 1.0 + beat_pulse * 0.07

	if game_state == GameState.PLAYING:
		_draw_dimension_ghost()
	if switch_flash > 0.0:
		_draw_switch_beam()
	_draw_jump_trail()
	draw_ellipse_shadow(
		Vector2(PLAYER_X, lane_y + 4.0),
		shadow_width,
		lerpf(10.0, 5.0, air_height)
	)
	if landing_impact > 0.0:
		_draw_landing_wave(player_color)
	if rift_pulse_flash > 0.0:
		_draw_pulse_beam(center)

	var glow_strength := 0.1 + beat_pulse * 0.1 + switch_flash * 0.14
	draw_circle(center, 74.0 + switch_flash * 22.0, Color(player_color, glow_strength * 0.35))
	draw_circle(center, 52.0 + switch_flash * 16.0, Color(player_color, glow_strength * 0.7))
	draw_circle(center, 38.0, Color(player_color, glow_strength))

	var points := _square_points(center, 28.0, player_rotation, body_scale)
	draw_polygon(
		points,
		PackedColorArray([
			Color(player_color.lightened(0.45), opacity),
			Color(player_color.lightened(0.15), opacity),
			Color(player_color.darkened(0.3), opacity),
			Color(player_color.darkened(0.05), opacity),
		])
	)
	var accent_color := _lane_color(1 - active_lane)
	draw_colored_polygon(
		PackedVector2Array([points[0], points[1], points[2]]),
		Color(accent_color, 0.28 * opacity)
	)
	var bevel := _square_points(center, 21.0, player_rotation, body_scale)
	draw_polyline(_closed_points(bevel), Color(COLOR_WHITE, 0.28 * opacity), 1.5, true)
	draw_polyline(_closed_points(points), Color(COLOR_WHITE, opacity), 3.0, true)

	var core_points := _square_points(center, 10.0, player_rotation + PI * 0.25, Vector2.ONE)
	draw_circle(center, 14.0 + beat_pulse * 4.0, Color(COLOR_WHITE, (0.15 + beat_pulse * 0.25) * opacity))
	draw_colored_polygon(core_points, Color(COLOR_BG, 0.9 * opacity))
	draw_polyline(_closed_points(core_points), Color(COLOR_WHITE, 0.85 * opacity), 2.0, true)
	var slash_start := center + Vector2(-10.0, 0.0).rotated(player_rotation)
	var slash_end := center + Vector2(10.0, 0.0).rotated(player_rotation)
	draw_line(slash_start, slash_end, Color(accent_color, opacity), 3.0, true)


func _draw_dimension_ghost() -> void:
	var other_lane := 1 - active_lane
	var ghost_center := Vector2(PLAYER_X, float(LANE_Y[other_lane]) - PLAYER_SIZE.y * 0.5)
	var ghost_color := Color(_lane_color(other_lane), 0.22 + beat_pulse * 0.12)
	var ghost := _square_points(ghost_center, 24.0, 0.0, Vector2.ONE)
	for side in range(4):
		draw_dashed_line(ghost[side], ghost[(side + 1) % 4], ghost_color, 2.0, 6.0)


func _draw_switch_beam() -> void:
	var top := float(LANE_Y[0]) - PLAYER_SIZE.y
	var bottom := float(LANE_Y[1])
	var beam := Rect2(PLAYER_X - 16.0, top, 32.0, bottom - top)
	draw_rect(beam, Color(player_color, switch_flash * 0.12), true)
	draw_rect(beam.grow_individual(-10.0, 0.0, -10.0, 0.0), Color(player_color, switch_flash * 0.3), true)
	draw_line(
		Vector2(PLAYER_X, top),
		Vector2(PLAYER_X, bottom),
		Color(COLOR_WHITE, switch_flash * 0.8),
		2.0
	)


func _draw_pulse_beam(center: Vector2) -> void:
	var pulse_radius := 44.0 + (1.0 - rift_pulse_flash) * 120.0
	draw_arc(center, pulse_radius, 0.0, TAU, 48, Color(COLOR_WHITE, rift_pulse_flash * 0.72), 4.0, true)
	draw_line(center, pulse_burst_position, Color(player_color, rift_pulse_flash * 0.25), 18.0, true)
	draw_line(center, pulse_burst_position, Color(player_color, rift_pulse_flash * 0.7), 7.0, true)
	draw_line(center, pulse_burst_position, Color(COLOR_WHITE, rift_pulse_flash * 0.9), 2.0, true)
	draw_circle(
		pulse_burst_position,
		18.0 + (1.0 - rift_pulse_flash) * 30.0,
		Color(COLOR_WHITE, rift_pulse_flash * 0.3)
	)


func _player_center() -> Vector2:
	return Vector2(
		PLAYER_X,
		LANE_Y[active_lane] - PLAYER_SIZE.y * 0.5 + jump_offset
	)


func _square_points(
	center: Vector2,
	half_extent: float,
	rotation: float,
	scale: Vector2
) -> PackedVector2Array:
	var points := PackedVector2Array()
	for local_point in [
		Vector2(-half_extent, -half_extent),
		Vector2(half_extent, -half_extent),
		Vector2(half_extent, half_extent),
		Vector2(-half_extent, half_extent),
	]:
		points.append(center + (local_point * scale).rotated(rotation))
	return points


func _closed_points(points: PackedVector2Array) -> PackedVector2Array:
	var closed := points.duplicate()
	if not points.is_empty():
		closed.append(points[0])
	return closed


func _draw_jump_trail() -> void:
	for sample in jump_trail:
		var life_ratio := clampf(float(sample["life"]) / TRAIL_LIFETIME, 0.0, 1.0)
		var trail_color := _lane_color(int(sample["lane"]))
		var points := _square_points(
			Vector2(sample["center"]),
			25.0 * (0.7 + life_ratio * 0.3),
			float(sample["rotation"]),
			Vector2.ONE
		)
		draw_colored_polygon(points, Color(trail_color, life_ratio * 0.1))
		draw_polyline(_closed_points(points), Color(trail_color, life_ratio * 0.4), 2.0, true)


func _draw_landing_wave(color: Color) -> void:
	var expansion := 1.0 - landing_impact
	_draw_ellipse_outline(
		Vector2(PLAYER_X, LANE_Y[active_lane] + 3.0),
		40.0 + expansion * 80.0,
		7.0 + expansion * 9.0,
		Color(color, landing_impact * 0.8),
		3.0
	)


func draw_ellipse_shadow(center: Vector2, radius_x: float, radius_y: float) -> void:
	var points := PackedVector2Array()
	for step in range(24):
		var angle := TAU * float(step) / 24.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, Color(0.0, 0.0, 0.0, 0.4))


func _draw_ellipse_outline(
	center: Vector2,
	radius_x: float,
	radius_y: float,
	color: Color,
	width: float
) -> void:
	var points := PackedVector2Array()
	for step in range(29):
		var angle := TAU * float(step) / 28.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_polyline(points, color, width, true)


func _draw_screen_effects() -> void:
	var edge := Color(0.0, 0.0, 0.03, 0.55)
	var low_lives := game_state == GameState.PLAYING and lives == 1
	if low_lives:
		edge = edge.lerp(Color(COLOR_DANGER, 0.5), 0.25 + 0.2 * sin(ambient_time * 6.0))
	if fx.flash > 0.0 and fx.flash_color == COLOR_DANGER:
		edge = edge.lerp(Color(COLOR_DANGER, 0.8), fx.flash)
	var clear := Color(edge, 0.0)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(VIEW_SIZE.x, 0.0), Vector2(VIEW_SIZE.x, 80.0), Vector2(0.0, 80.0)]),
		PackedColorArray([edge, edge, clear, clear])
	)
	draw_polygon(
		PackedVector2Array([Vector2(0.0, VIEW_SIZE.y - 90.0), Vector2(VIEW_SIZE.x, VIEW_SIZE.y - 90.0), VIEW_SIZE, Vector2(0.0, VIEW_SIZE.y)]),
		PackedColorArray([clear, clear, edge, edge])
	)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(120.0, 0.0), Vector2(120.0, VIEW_SIZE.y), Vector2(0.0, VIEW_SIZE.y)]),
		PackedColorArray([edge, clear, clear, edge])
	)
	draw_polygon(
		PackedVector2Array([Vector2(VIEW_SIZE.x - 120.0, 0.0), Vector2(VIEW_SIZE.x, 0.0), VIEW_SIZE, Vector2(VIEW_SIZE.x - 120.0, VIEW_SIZE.y)]),
		PackedColorArray([clear, edge, edge, clear])
	)
	if fx.flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(fx.flash_color, fx.flash * 0.2), true)


func _draw_hud() -> void:
	if game_state == GameState.TITLE:
		return

	# Puntaje y combo. Si el cubo pasa por detrás, el panel se vuelve translúcido.
	var score_panel := Rect2(22.0, 18.0, 316.0, 92.0)
	var player_hidden := score_panel.grow(30.0).has_point(_player_center())
	_draw_panel(score_panel, world_tint, 0.35 if player_hidden else 1.0)
	_draw_text("PUNTOS", Vector2(42.0, 46.0), 13, COLOR_MUTED, font_ui)
	_draw_glow_text(
		"%06d" % roundi(displayed_score),
		Vector2(40.0, 90.0),
		34,
		COLOR_WHITE,
		Color(world_tint, 0.35),
		font_title,
		false
	)
	draw_line(Vector2(226.0, 34.0), Vector2(226.0, 96.0), Color(COLOR_WHITE, 0.1), 2.0)
	var combo_color := COLOR_GOLD if combo >= 5 else COLOR_CYAN.lerp(COLOR_WHITE, 0.2)
	_draw_text("COMBO", Vector2(244.0, 46.0), 13, COLOR_MUTED, font_ui)
	_draw_glow_text(
		"x%d" % combo,
		Vector2(242.0, 88.0),
		int(28.0 + combo_pop * 9.0),
		combo_color,
		Color(combo_color, 0.25 + combo_pop * 0.4),
		font_title,
		false
	)

	# Vidas como diamantes.
	var lives_panel := Rect2(VIEW_SIZE.x - 250.0, 18.0, 228.0, 92.0)
	_draw_panel(lives_panel, world_tint, 1.0)
	_draw_text("VIDAS", Vector2(lives_panel.position.x + 20.0, 46.0), 13, COLOR_MUTED, font_ui)
	for index in range(3):
		var heart_center := Vector2(lives_panel.position.x + 44.0 + index * 62.0, 78.0)
		if index < lives:
			var heart_color := _lane_color(active_lane)
			draw_circle(heart_center, 20.0 + beat_pulse * 3.0, Color(heart_color, 0.12))
			_draw_diamond(heart_center, 14.0, heart_color)
			_draw_diamond(heart_center + Vector2(-3.0, -3.0), 5.0, Color(COLOR_WHITE, 0.7))
		else:
			var lost_glow := lives_pop if index == lives else 0.0
			var lost_size := 14.0 + lost_glow * 10.0
			_draw_diamond_outline(heart_center, lost_size, Color(COLOR_MUTED.lerp(COLOR_DANGER, lost_glow), 0.45 + lost_glow * 0.5), 2.0)

	# Barra de progreso con marcas por compás.
	var progress := clampf(elapsed_time / ROUND_DURATION, 0.0, 1.0)
	var bar := Rect2(392.0, 38.0, 496.0, 14.0)
	panel_style.bg_color = Color(COLOR_WHITE, 0.08)
	panel_style.border_color = Color(COLOR_WHITE, 0.14)
	panel_style.shadow_size = 0
	draw_style_box(panel_style, bar.grow(3.0))
	if progress > 0.0:
		var fill_end := bar.position.x + bar.size.x * progress
		var fill_color := COLOR_CYAN.lerp(COLOR_PINK, progress)
		draw_polygon(
			PackedVector2Array([
				bar.position,
				Vector2(fill_end, bar.position.y),
				Vector2(fill_end, bar.end.y),
				Vector2(bar.position.x, bar.end.y),
			]),
			PackedColorArray([COLOR_CYAN, fill_color, fill_color, COLOR_CYAN])
		)
		draw_circle(Vector2(fill_end, bar.get_center().y), 10.0 + beat_pulse * 4.0, Color(fill_color, 0.3))
		draw_circle(Vector2(fill_end, bar.get_center().y), 5.0, COLOR_WHITE)
	var measures := int(ROUND_DURATION / (BEAT_INTERVAL * 4.0))
	for measure in range(1, measures):
		var tick_x := bar.position.x + bar.size.x * float(measure) / float(measures)
		draw_line(Vector2(tick_x, bar.position.y + 3.0), Vector2(tick_x, bar.end.y - 3.0), Color(COLOR_BG, 0.6), 1.0)
	_draw_text_centered(
		"%02d s" % ceili(maxf(0.0, ROUND_DURATION - elapsed_time)),
		84.0,
		18,
		COLOR_WHITE.lerp(COLOR_MUTED, 0.4),
		font_ui
	)

	if current_gravity_scale < 0.95:
		var badge_color := _lane_color(active_lane)
		var badge := Rect2(VIEW_SIZE.x * 0.5 - 130.0, 98.0, 260.0, 30.0)
		panel_style.bg_color = Color(badge_color, 0.16)
		panel_style.border_color = Color(badge_color, 0.7)
		panel_style.shadow_color = Color(badge_color, 0.25)
		panel_style.shadow_size = 8
		draw_style_box(panel_style, badge)
		_draw_text_centered(
			"GRAVEDAD LIGERA  %d%%" % roundi(current_gravity_scale * 100.0),
			119.0,
			15,
			badge_color.lightened(0.3),
			font_ui
		)


func _draw_touch_controls() -> void:
	if game_state != GameState.PLAYING:
		return
	_draw_button(
		SWITCH_BUTTON_RECT,
		"CAMBIAR",
		_lane_color(1 - active_lane),
		"switch",
		float(button_flash["switch"])
	)
	var pulse_ready := frame_pulse_target >= 0 and rift_charges > 0
	var pulse_color := COLOR_WHITE if pulse_ready else COLOR_MUTED
	var denied := float(button_flash["denied"])
	if denied > 0.0:
		pulse_color = pulse_color.lerp(COLOR_DANGER, denied)
	var pulse_rect := PULSE_BUTTON_RECT
	pulse_rect.position.x += sin(ambient_time * 60.0) * 5.0 * denied
	_draw_button(pulse_rect, "PULSO", pulse_color, "pulse", float(button_flash["pulse"]) + (0.25 * beat_pulse if pulse_ready else 0.0))
	for charge in range(MAX_RIFT_CHARGES):
		var pip := Vector2(pulse_rect.end.x - 74.0 + charge * 22.0, pulse_rect.get_center().y)
		if charge < rift_charges:
			_draw_diamond(pip, 6.0, Color(pulse_color, 0.95))
		else:
			_draw_diamond_outline(pip, 6.0, Color(pulse_color, 0.4), 1.5)
	_draw_button(
		JUMP_BUTTON_RECT,
		"SALTAR",
		_lane_color(active_lane),
		"jump",
		float(button_flash["jump"])
	)


func _draw_button(rect: Rect2, text: String, color: Color, icon: String, flash: float) -> void:
	var button_rect := rect.grow(flash * 4.0)
	button_style.bg_color = Color(color.darkened(0.55), 0.55 + flash * 0.2)
	button_style.border_color = Color(color, 0.8 + flash * 0.2)
	button_style.shadow_color = Color(color, 0.2 + flash * 0.35)
	button_style.shadow_size = int(8.0 + flash * 14.0)
	draw_style_box(button_style, button_rect)
	if flash > 0.0:
		button_style.bg_color = Color(color, flash * 0.25)
		button_style.border_color = Color(color, 0.0)
		button_style.shadow_size = 0
		draw_style_box(button_style, button_rect)
	draw_line(
		button_rect.position + Vector2(22.0, 6.0),
		Vector2(button_rect.end.x - 22.0, button_rect.position.y + 6.0),
		Color(COLOR_WHITE, 0.14),
		2.0
	)

	_draw_icon(icon, Vector2(button_rect.position.x + 50.0, button_rect.get_center().y), color)

	var label_center := Vector2(button_rect.get_center().x + (8.0 if icon == "pulse" else 18.0), button_rect.get_center().y)
	if icon == "pulse":
		label_center.x -= 26.0
	var text_size := font_ui.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
	var origin := Vector2(label_center.x - text_size.x * 0.5, label_center.y + text_size.y * 0.3)
	draw_string_outline(font_ui, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(color, 0.18 + flash * 0.3))
	draw_string(font_ui, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, color.lightened(0.25))


func _draw_icon(icon: String, icon_center: Vector2, color: Color) -> void:
	match icon:
		"switch":
			for direction: float in [-1.0, 1.0]:
				var arrow_x := icon_center.x + direction * 8.0
				var tip_y := icon_center.y + direction * 13.0
				draw_line(Vector2(arrow_x, icon_center.y - direction * 12.0), Vector2(arrow_x, tip_y), color, 3.0, true)
				draw_polyline(
					PackedVector2Array([
						Vector2(arrow_x - 6.0, tip_y - direction * 6.0),
						Vector2(arrow_x, tip_y),
						Vector2(arrow_x + 6.0, tip_y - direction * 6.0),
					]),
					color,
					3.0,
					true
				)
		"pulse":
			draw_circle(icon_center, 5.0, color)
			draw_arc(icon_center, 11.0, 0.0, TAU, 24, Color(color, 0.8), 2.0, true)
			draw_arc(icon_center, 17.0, 0.0, TAU, 28, Color(color, 0.4), 2.0, true)
		"jump":
			for chevron in range(2):
				var chevron_y := icon_center.y + 6.0 - chevron * 11.0
				draw_polyline(
					PackedVector2Array([
						Vector2(icon_center.x - 11.0, chevron_y + 6.0),
						Vector2(icon_center.x, chevron_y - 5.0),
						Vector2(icon_center.x + 11.0, chevron_y + 6.0),
					]),
					Color(color, 1.0 - chevron * 0.35),
					3.5,
					true
				)


func _draw_title() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.01, 0.01, 0.05, 0.3), true)
	_draw_logo(176.0)
	_draw_text_centered("DOS DIMENSIONES · UN SOLO RITMO", 226.0, 19, Color(COLOR_WHITE, 0.9), font_ui)

	var card_width := 200.0
	var gap := 22.0
	var start_x := (VIEW_SIZE.x - (card_width * 3.0 + gap * 2.0)) * 0.5
	var cards := [
		["switch", "CAMBIAR", "Mitad izquierda", "Salta entre dimensiones", COLOR_PINK],
		["pulse", "PULSO", "Botón central", "Rompe bloques agrietados", COLOR_WHITE],
		["jump", "SALTAR", "Mitad derecha", "Rift Roll sobre obstáculos", COLOR_CYAN],
	]
	for index in range(cards.size()):
		var card: Array = cards[index]
		var rect := Rect2(start_x + index * (card_width + gap), 262.0, card_width, 156.0)
		var bob := sin(ambient_time * 2.0 + index * 0.9) * 3.0
		rect.position.y += bob
		_draw_title_card(rect, card[0], card[1], card[2], card[3], card[4])

	var prompt_alpha := 0.65 + beat_pulse * 0.35
	_draw_glow_text(
		"TOCA PARA EMPEZAR",
		Vector2(VIEW_SIZE.x * 0.5, 482.0),
		30,
		Color(COLOR_WHITE, prompt_alpha),
		Color(world_tint, 0.3 + beat_pulse * 0.4),
		font_title,
		true
	)
	_draw_text_centered(
		"Sobrevive 45 segundos siguiendo el pulso",
		516.0,
		16,
		Color(COLOR_MUTED, 0.95),
		font_body
	)
	_draw_text_centered(
		"Teclado: Tab cambia · E pulsa · Espacio salta · P pausa",
		606.0,
		15,
		Color(COLOR_MUTED, 0.8),
		font_body
	)


func _draw_logo(baseline_y: float) -> void:
	var size := 96
	var first := "RIFT"
	var second := "BEAT"
	var gap := 26.0
	var first_width := font_title.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var second_width := font_title.get_string_size(second, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var total := first_width + gap + second_width
	var origin := Vector2((VIEW_SIZE.x - total) * 0.5, baseline_y)
	var glitch := fmod(ambient_time, 3.2) < 0.12
	var jitter := Vector2(sin(ambient_time * 90.0) * 7.0, 0.0) if glitch else Vector2.ZERO
	var split := 3.0 + beat_pulse * 3.0

	for part in [[first, origin, COLOR_CYAN], [second, origin + Vector2(first_width + gap, 0.0), COLOR_PINK]]:
		var text: String = part[0]
		var position: Vector2 = part[1]
		var color: Color = part[2]
		draw_string_outline(font_title, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 22, Color(color, 0.1 + beat_pulse * 0.08))
		draw_string_outline(font_title, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color(color, 0.22))
		draw_string(font_title, position + Vector2(-split, 0.0) + jitter, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(COLOR_CYAN, 0.55))
		draw_string(font_title, position + Vector2(split, 0.0) - jitter, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(COLOR_PINK, 0.55))
		draw_string(font_title, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color.lightened(0.35))

	var line_y := baseline_y + 16.0
	var half := total * 0.5 * (0.85 + beat_pulse * 0.15)
	var mid_x := VIEW_SIZE.x * 0.5
	draw_polygon(
		PackedVector2Array([
			Vector2(mid_x - half, line_y),
			Vector2(mid_x + half, line_y),
			Vector2(mid_x + half, line_y + 3.0),
			Vector2(mid_x - half, line_y + 3.0),
		]),
		PackedColorArray([Color(COLOR_CYAN, 0.0), Color(COLOR_PINK, 0.0), COLOR_PINK, COLOR_CYAN])
	)
	draw_line(Vector2(mid_x - half * 0.7, line_y + 1.5), Vector2(mid_x + half * 0.7, line_y + 1.5), Color(COLOR_WHITE, 0.6), 2.0)


func _draw_title_card(
	rect: Rect2,
	icon: String,
	title: String,
	place: String,
	description: String,
	color: Color
) -> void:
	_draw_panel(rect, color, 1.0)
	var icon_center := Vector2(rect.get_center().x, rect.position.y + 42.0)
	draw_circle(icon_center, 24.0 + beat_pulse * 3.0, Color(color, 0.12))
	_draw_icon(icon, icon_center, color)
	_draw_text_centered_at(title, Vector2(rect.get_center().x, rect.position.y + 96.0), 20, color.lightened(0.2), font_ui)
	_draw_text_centered_at(place, Vector2(rect.get_center().x, rect.position.y + 120.0), 14, Color(COLOR_WHITE, 0.85), font_body)
	_draw_text_centered_at(description, Vector2(rect.get_center().x, rect.position.y + 141.0), 13, COLOR_MUTED, font_body)


func _draw_end_screen(won: bool) -> void:
	var appear := clampf(end_screen_time * 3.0, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - appear, 3.0)
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.01, 0.01, 0.05, 0.72 * eased), true)

	var color := COLOR_GOLD if won else COLOR_DANGER
	var panel := Rect2(330.0, 150.0 + (1.0 - eased) * 40.0, 620.0, 380.0)
	_draw_panel(panel, color, eased)

	var headline := "RITMO COMPLETADO" if won else "RITMO PERDIDO"
	_draw_glow_text(
		headline,
		Vector2(VIEW_SIZE.x * 0.5, panel.position.y + 78.0),
		46,
		Color(color.lightened(0.2), eased),
		Color(color, 0.35 * eased),
		font_title,
		true
	)
	_draw_text_centered(
		"Sobreviviste los 45 segundos" if won else "Te quedaste sin vidas",
		panel.position.y + 114.0,
		17,
		Color(COLOR_WHITE, 0.8 * eased),
		font_body
	)

	var stats := [
		["PUNTOS", "%06d" % score, COLOR_WHITE],
		["MEJOR COMBO", "x%d" % best_combo, COLOR_GOLD],
		["TIEMPO", "%d s" % mini(int(ROUND_DURATION), int(elapsed_time)), COLOR_CYAN],
	]
	var stat_width := 172.0
	var stat_gap := 16.0
	var stat_x := panel.get_center().x - (stat_width * 3.0 + stat_gap * 2.0) * 0.5
	for index in range(stats.size()):
		var stat: Array = stats[index]
		var stat_rect := Rect2(stat_x + index * (stat_width + stat_gap), panel.position.y + 146.0, stat_width, 104.0)
		var stat_color: Color = stat[2]
		panel_style.bg_color = Color(stat_color, 0.06 * eased)
		panel_style.border_color = Color(stat_color, 0.3 * eased)
		panel_style.shadow_size = 0
		draw_style_box(panel_style, stat_rect)
		_draw_text_centered_at(stat[0], Vector2(stat_rect.get_center().x, stat_rect.position.y + 32.0), 13, Color(COLOR_MUTED, eased), font_ui)
		_draw_glow_text(
			stat[1],
			Vector2(stat_rect.get_center().x, stat_rect.position.y + 80.0),
			30,
			Color(stat_color, eased),
			Color(stat_color, 0.2 * eased),
			font_title,
			true
		)

	var prompt_alpha := (0.65 + beat_pulse * 0.35) * eased
	_draw_glow_text(
		"TOCA PARA JUGAR OTRA VEZ",
		Vector2(VIEW_SIZE.x * 0.5, panel.position.y + 312.0),
		24,
		Color(COLOR_WHITE, prompt_alpha),
		Color(color, 0.3 * eased),
		font_ui,
		true
	)
	_draw_text_centered(
		"También puedes presionar R",
		panel.position.y + 346.0,
		15,
		Color(COLOR_MUTED, eased),
		font_body
	)


func _draw_pause() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.01, 0.01, 0.05, 0.72), true)
	var panel := Rect2(420.0, 250.0, 440.0, 170.0)
	_draw_panel(panel, world_tint, 1.0)
	_draw_glow_text("PAUSA", Vector2(VIEW_SIZE.x * 0.5, 330.0), 54, COLOR_WHITE, Color(world_tint, 0.4), font_title, true)
	_draw_text_centered("Toca la pantalla o presiona P para continuar", 378.0, 16, COLOR_MUTED, font_body)
	if OS.has_feature("mobile"):
		_draw_text_centered("Atrás vuelve a la portada", 402.0, 16, COLOR_MUTED, font_body)


func _draw_panel(rect: Rect2, accent: Color, alpha: float) -> void:
	panel_style.bg_color = Color(COLOR_PANEL, 0.82 * alpha)
	panel_style.border_color = Color(accent, 0.5 * alpha)
	panel_style.shadow_color = Color(accent, 0.14 * alpha)
	panel_style.shadow_size = 14
	draw_style_box(panel_style, rect)
	draw_line(
		rect.position + Vector2(18.0, 2.0),
		Vector2(rect.end.x - 18.0, rect.position.y + 2.0),
		Color(accent.lightened(0.4), 0.45 * alpha),
		2.0
	)


func _draw_vertical_gradient(rect: Rect2, top_color: Color, bottom_color: Color) -> void:
	draw_polygon(
		PackedVector2Array([
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]),
		PackedColorArray([top_color, top_color, bottom_color, bottom_color])
	)


func _draw_diamond(center: Vector2, half_size: float, color: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array([
			center + Vector2(0.0, -half_size),
			center + Vector2(half_size, 0.0),
			center + Vector2(0.0, half_size),
			center + Vector2(-half_size, 0.0),
		]),
		color
	)


func _draw_diamond_outline(center: Vector2, half_size: float, color: Color, width: float) -> void:
	draw_polyline(
		PackedVector2Array([
			center + Vector2(0.0, -half_size),
			center + Vector2(half_size, 0.0),
			center + Vector2(0.0, half_size),
			center + Vector2(-half_size, 0.0),
			center + Vector2(0.0, -half_size),
		]),
		color,
		width,
		true
	)


func _draw_text(text: String, position: Vector2, font_size: int, color: Color, font: Font = null) -> void:
	var used_font := font if font != null else font_body
	draw_string(used_font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_glow_text(
	text: String,
	position: Vector2,
	font_size: int,
	color: Color,
	glow_color: Color,
	font: Font,
	centered: bool
) -> void:
	var origin := position
	if centered:
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		origin.x -= width * 0.5
	if glow_color.a > 0.0:
		draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(6, font_size / 3), Color(glow_color, glow_color.a * 0.5))
		draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, glow_color)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_text_centered_at(text: String, position: Vector2, font_size: int, color: Color, font: Font = null) -> void:
	var used_font := font if font != null else font_body
	var width := used_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(used_font, Vector2(position.x - width * 0.5, position.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_text_centered(text: String, baseline_y: float, font_size: int, color: Color, font: Font = null) -> void:
	_draw_text_centered_at(text, Vector2(VIEW_SIZE.x * 0.5, baseline_y), font_size, color, font)
