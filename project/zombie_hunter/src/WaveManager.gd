extends Node
## Wave director: builds each wave's zombie queue, trickle-spawns them from
## points around town (graveyard, churchyard, forest, quarry...), tracks the
## score and calls intermissions between waves. The main scene assigns
## spawn_points / player_ref / world_ref, then calls begin().

const ZombieScript := preload("res://zombie_hunter/src/Zombie.gd")
const ZHW := preload("res://zombie_hunter/src/ZHWorldHeight.gd")
const ZHA := preload("res://zombie_hunter/src/ZHAudioSynth.gd")

signal wave_started(wave: int, total: int)
signal zombies_left_changed(left: int, total: int)
signal wave_cleared(wave: int)
signal score_changed(score: int)
signal zombie_killed(points: int, headshot: bool, variant: String)
signal intermission_started(seconds: float)

var spawn_points: Array[Vector3] = []
var player_ref: Node3D = null
var world_ref: Node = null

var wave := 0
var score := 0
var active := false

var _queue: Array[String] = []
var _alive := 0
var _wave_total := 0
var _in_wave := false
var _spawn_t := 0.0
var _intermission_t := 0.0
var _sting_player: AudioStreamPlayer


func _ready() -> void:
	_sting_player = AudioStreamPlayer.new()
	_sting_player.volume_db = -9.0
	add_child(_sting_player)


func begin() -> void:
	if active:
		return
	active = true
	_start_next_wave()


func zombies_left() -> int:
	return _queue.size() + _alive


func _start_next_wave() -> void:
	wave += 1
	_wave_total = mini(6 + wave * 3, 42)
	_queue.clear()
	var brutes := 0
	if wave >= 4:
		brutes = (wave - 2) / 2
	var runners := int(float(_wave_total) * clampf(0.10 + float(wave) * 0.03, 0.0, 0.35))
	var shamblers := _wave_total - runners - brutes
	for i in shamblers:
		_queue.append("shambler")
	for i in runners:
		_queue.append("runner")
	for i in brutes:
		_queue.append("brute")
	_queue.shuffle()
	_in_wave = true
	_spawn_t = 0.6
	_sting_player.stream = ZHA.wave_sting()
	_sting_player.play()
	wave_started.emit(wave, _wave_total)
	zombies_left_changed.emit(zombies_left(), _wave_total)


func _process(delta: float) -> void:
	if not active:
		return
	if _in_wave:
		if not _queue.is_empty() and _alive < _max_alive():
			_spawn_t -= delta
			if _spawn_t <= 0.0:
				_spawn_t = randf_range(0.7, 1.4)
				_spawn_one()
		elif _queue.is_empty() and _alive <= 0:
			_in_wave = false
			var bonus := 200 + wave * 50
			score += bonus
			score_changed.emit(score)
			wave_cleared.emit(wave)
			if world_ref != null and world_ref.has_method("on_wave_cleared"):
				world_ref.call("on_wave_cleared", wave)
			intermission_started.emit(6.0)
			_intermission_t = 6.0
	else:
		_intermission_t -= delta
		if _intermission_t <= 0.0:
			_start_next_wave()


func _max_alive() -> int:
	return mini(6 + wave, 15)


func _pick_spawn_point() -> Vector3:
	if spawn_points.is_empty():
		return Vector3(60, 0, -60)
	var candidates: Array[Vector3] = []
	var ppos := player_ref.global_position if player_ref != null else Vector3.ZERO
	for pt in spawn_points:
		if pt.distance_to(ppos) > 42.0:
			candidates.append(pt)
	if candidates.is_empty():
		candidates = spawn_points
	var chosen: Vector3 = candidates[randi() % candidates.size()]
	chosen += Vector3(randf_range(-9.0, 9.0), 0, randf_range(-9.0, 9.0))
	chosen.y = ZHW.height_at(chosen.x, chosen.z)
	return chosen


func _spawn_one() -> void:
	if _queue.is_empty():
		return
	var variant: String = _queue.pop_back()
	var z: CharacterBody3D = ZombieScript.new()
	z.set("variant", variant)
	z.set("hp_scale", minf(1.0 + 0.13 * float(wave - 1), 2.2))
	z.set("speed_scale", minf(1.0 + 0.025 * float(wave), 1.35))
	z.set("player_ref", player_ref)
	var rising := randf() < 0.45
	z.set("spawn_rising", rising)
	var pos := _pick_spawn_point()
	z.global_position = pos
	add_child(z)
	if rising:
		_dirt_burst(pos + Vector3.UP * 0.3)
		# Face a random direction while climbing out.
		z.rotation.y = randf_range(0.0, TAU)
	z.died.connect(_on_zombie_died)
	_alive += 1
	zombies_left_changed.emit(zombies_left(), _wave_total)


func _dirt_burst(pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.7
	p.one_shot = true
	p.explosiveness = 0.95
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.4
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 38.0
	pm.gravity = Vector3(0, -6.0, 0)
	pm.initial_velocity_min = 1.4
	pm.initial_velocity_max = 3.2
	pm.scale_min = 0.7
	pm.scale_max = 1.5
	p.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	sm.radial_segments = 6
	sm.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.24, 0.16)
	sm.material = mat
	p.draw_pass_1 = sm
	p.visibility_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 8, 8))
	add_child(p)
	p.global_position = pos
	p.restart()
	p.finished.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


func _on_zombie_died(zombie: Node3D, headshot: bool) -> void:
	_alive = maxi(0, _alive - 1)
	var variant := str(zombie.get("variant"))
	var points := 100
	if variant == "runner":
		points = 125
	elif variant == "brute":
		points = 400
	if headshot:
		points += 50
	score += points
	score_changed.emit(score)
	zombie_killed.emit(points, headshot, variant)
	zombies_left_changed.emit(zombies_left(), _wave_total)
	if world_ref != null and world_ref.has_method("on_zombie_killed"):
		world_ref.call("on_zombie_killed", zombie, headshot)
