extends CharacterBody3D
## One zombie: procedurally built body, procedural walk animation, senses
## (sight cone + line-of-sight + hearing) and a small state machine.
##
## States: rising from the ground (grave spawns) -> wander / investigate a
## noise -> chase the player -> attack swipes -> stagger when shot -> death
## fall + sink. Variants: "shambler" (default), "runner" (fast, red eyes),
## "brute" (huge, slow, lots of HP). Set variant/hp_scale/speed_scale and
## player_ref BEFORE adding the zombie to the tree; _ready() builds the body.

const ZHM := preload("res://zombie_hunter/src/ZHMaterials.gd")
const ZHW := preload("res://zombie_hunter/src/ZHWorldHeight.gd")
const ZHA := preload("res://zombie_hunter/src/ZHAudioSynth.gd")

signal died(zombie: Node3D, headshot_kill: bool)

enum State { RISING, IDLE, WANDER, INVESTIGATE, CHASE, ATTACK, STAGGER, DEAD }

var variant := "shambler" : set = set_variant
var hp_scale := 1.0
var speed_scale := 1.0
var player_ref: Node3D = null
var spawn_rising := false

var body_scale := 1.0
var max_hp := 100.0
var current_hp := 100.0
var move_speed := 2.0
var damage := 13.0
var state: int = State.WANDER
var is_dead := false

var home_pos := Vector3.ZERO
var target_pos := Vector3.ZERO
var last_known_player := Vector3.ZERO
var flash := 0.0
var kb_velocity := Vector3.ZERO

var _state_before_stagger: int = State.CHASE
var _stagger_t := 0.0
var _attack_t := -1.0
var _attack_cooldown := 0.0
var _attack_struck := false
var _sense_t := 0.0
var _memory_t := 99.0
var _wander_t := 0.0
var _investigate_t := 0.0
var _groan_t := 6.0
var _anim_phase := 0.0
var _anim_time := 0.0
var _seed := 0.0
var _limp := 1.0
var _death_t := 0.0
var _death_axis := 0
var _can_see_player := false
var _speed_now := 0.0
var _terrain_ref: Node3D = null

var visual: Node3D
var torso_pivot: Node3D
var head_pivot: Node3D
var shoulder_l: Node3D
var shoulder_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var hip_l: Node3D
var hip_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var collision_shape: CollisionShape3D
var groan_player: AudioStreamPlayer3D
var blood_particles: GPUParticles3D
var _flash_mats: Array[StandardMaterial3D] = []


func set_variant(v: String) -> void:
	variant = v


func _ready() -> void:
	add_to_group("zombies")
	collision_layer = 4
	collision_mask = 5  # world (1) + zombies (4)
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(52.0)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_seed = rng.randf_range(0.0, TAU)
	_limp = rng.randf_range(0.55, 1.0)
	match variant:
		"runner":
			body_scale = 0.96
			max_hp = 70.0
			move_speed = 4.7
			damage = 9.0
		"brute":
			body_scale = 1.38
			max_hp = 330.0
			move_speed = 2.6
			damage = 24.0
		_:
			body_scale = 1.0
			max_hp = 100.0
			move_speed = 1.95
			damage = 13.0
	max_hp *= hp_scale
	current_hp = max_hp
	home_pos = global_position
	target_pos = global_position
	_build_body(rng)
	if spawn_rising:
		state = State.RISING
		collision_shape.set_deferred("disabled", true)
		visual.position.y = -1.55 * body_scale


# ------------------------------------------------------------------ body build

func _std_mat(color: Color, rough := 0.88) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.emission_enabled = true
	m.emission = Color(0.65, 0.07, 0.04)
	m.emission_energy_multiplier = 0.0
	_flash_mats.append(m)
	return m


func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(parent: Node, r_top: float, r_bottom: float, length: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bottom
	mesh.height = length
	mesh.radial_segments = 8
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _sphere(parent: Node, r: float, pos: Vector3, scl: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _pivot(parent: Node, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _limb(parent: Node, length: float, r_top: float, r_bottom: float, mat: Material) -> Node3D:
	_cyl(parent, r_top, r_bottom, length, Vector3(0, -length * 0.5, 0), mat)
	var joint := Node3D.new()
	joint.position = Vector3(0, -length, 0)
	parent.add_child(joint)
	return joint


func _build_body(rng: RandomNumberGenerator) -> void:
	var skin_tones := [Color(0.62, 0.63, 0.52), Color(0.55, 0.58, 0.47), Color(0.66, 0.59, 0.49), Color(0.52, 0.56, 0.50)]
	var cloth_tones := [Color(0.30, 0.26, 0.22), Color(0.24, 0.29, 0.32), Color(0.36, 0.21, 0.17), Color(0.27, 0.31, 0.21), Color(0.33, 0.31, 0.28)]
	var pants_tones := [Color(0.20, 0.19, 0.18), Color(0.18, 0.20, 0.24), Color(0.26, 0.22, 0.18)]
	var skin_m := _std_mat(skin_tones[rng.randi() % skin_tones.size()])
	var cloth_m := _std_mat(cloth_tones[rng.randi() % cloth_tones.size()])
	var pants_m := _std_mat(pants_tones[rng.randi() % pants_tones.size()])
	var hair_m: Material = ZHM.mat("wood_burnt")

	visual = Node3D.new()
	visual.name = "Visual"
	visual.scale = Vector3.ONE * body_scale
	if variant == "brute":
		visual.scale = Vector3(body_scale * 1.18, body_scale, body_scale * 1.12)
	elif variant == "runner":
		visual.scale = Vector3(body_scale * 0.9, body_scale, body_scale * 0.95)
	add_child(visual)

	# Pelvis + torso.
	_box(visual, Vector3(0.37, 0.25, 0.25), Vector3(0, 0.96, 0), pants_m)
	torso_pivot = _pivot(visual, Vector3(0, 1.04, 0))
	_box(torso_pivot, Vector3(0.45, 0.58, 0.26), Vector3(0, 0.30, 0), cloth_m)
	_box(torso_pivot, Vector3(0.31, 0.36, 0.02), Vector3(0.04, 0.30, -0.135), ZHM.mat("blood_dark"))

	# Arms (shoulder pivots on the torso).
	shoulder_l = _pivot(torso_pivot, Vector3(-0.28, 0.52, 0))
	shoulder_r = _pivot(torso_pivot, Vector3(0.28, 0.52, 0))
	elbow_l = _limb(shoulder_l, 0.32, 0.05, 0.062, cloth_m)
	elbow_r = _limb(shoulder_r, 0.32, 0.05, 0.062, cloth_m)
	_limb(elbow_l, 0.30, 0.042, 0.05, skin_m)
	_limb(elbow_r, 0.30, 0.042, 0.05, skin_m)
	_box(elbow_l, Vector3(0.075, 0.17, 0.035), Vector3(0, -0.38, 0), skin_m)
	_box(elbow_r, Vector3(0.075, 0.17, 0.035), Vector3(0, -0.38, 0), skin_m)

	# Head.
	head_pivot = _pivot(torso_pivot, Vector3(0, 0.62, 0))
	_cyl(head_pivot, 0.065, 0.075, 0.13, Vector3(0, 0.02, 0), skin_m)
	_sphere(head_pivot, 0.155, Vector3(0, 0.22, 0), Vector3(0.92, 1.12, 1.0), skin_m)
	_box(head_pivot, Vector3(0.17, 0.09, 0.12), Vector3(0, 0.09, -0.085), skin_m)
	_box(head_pivot, Vector3(0.20, 0.045, 0.04), Vector3(0, 0.27, -0.13), hair_m)
	_box(head_pivot, Vector3(0.09, 0.055, 0.02), Vector3(0, 0.045, -0.145), ZHM.mat("plastic_black"))
	var eye_mat := StandardMaterial3D.new()
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if variant == "runner":
		eye_mat.albedo_color = Color(1.0, 0.16, 0.10)
	elif variant == "brute":
		eye_mat.albedo_color = Color(1.0, 0.45, 0.10)
	else:
		eye_mat.albedo_color = Color(0.55, 0.52, 0.42)
	for sx in [-0.056, 0.056]:
		_sphere(head_pivot, 0.022, Vector3(sx, 0.21, -0.138), Vector3.ONE, eye_mat)
	if rng.randf() < 0.68:
		_sphere(head_pivot, 0.16, Vector3(0, 0.28, 0.025), Vector3(0.98, 0.72, 1.02), hair_m)

	# Legs (hip pivots on the visual root).
	hip_l = _pivot(visual, Vector3(-0.115, 0.92, 0))
	hip_r = _pivot(visual, Vector3(0.115, 0.92, 0))
	knee_l = _limb(hip_l, 0.46, 0.058, 0.075, pants_m)
	knee_r = _limb(hip_r, 0.46, 0.058, 0.075, pants_m)
	var shin_l_mat: Material = skin_m if rng.randf() < 0.4 else pants_m
	var shin_r_mat: Material = skin_m if rng.randf() < 0.4 else pants_m
	_limb(knee_l, 0.42, 0.045, 0.058, shin_l_mat)
	_limb(knee_r, 0.42, 0.045, 0.058, shin_r_mat)
	_box(knee_l, Vector3(0.095, 0.06, 0.24), Vector3(0, -0.44, -0.045), skin_m)
	_box(knee_r, Vector3(0.095, 0.06, 0.24), Vector3(0, -0.44, -0.045), skin_m)

	# Collision capsule.
	collision_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.37 * body_scale
	cap.height = 1.72 * body_scale
	collision_shape.shape = cap
	collision_shape.position = Vector3(0, 0.92 * body_scale, 0)
	add_child(collision_shape)

	# Groan voice.
	groan_player = AudioStreamPlayer3D.new()
	groan_player.max_distance = 60.0
	groan_player.unit_size = 2.0
	add_child(groan_player)

	# Blood burst on hit.
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 65.0
	pm.gravity = Vector3(0, -5.0, 0)
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.8
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	blood_particles = GPUParticles3D.new()
	blood_particles.amount = 20
	blood_particles.lifetime = 0.55
	blood_particles.one_shot = true
	blood_particles.explosiveness = 0.9
	blood_particles.emitting = false
	blood_particles.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = 0.035
	bm.height = 0.07
	bm.radial_segments = 6
	bm.rings = 4
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.32, 0.03, 0.03)
	bmat.roughness = 0.35
	bm.material = bmat
	blood_particles.draw_pass_1 = bm
	blood_particles.visibility_aabb = AABB(Vector3(-3, -2, -3), Vector3(6, 6, 6))
	add_child(blood_particles)


# ------------------------------------------------------------------ senses & AI

func hear_noise(pos: Vector3, radius: float) -> void:
	if is_dead or state == State.RISING:
		return
	if global_position.distance_to(pos) <= radius and state != State.CHASE and state != State.ATTACK:
		state = State.INVESTIGATE
		target_pos = pos + Vector3(randf_range(-2.0, 2.0), 0, randf_range(-2.0, 2.0))
		_investigate_t = 7.0
		if randf() < 0.35:
			_play_grown(0.7)


func _play_grown(volume_scale := 1.0) -> void:
	if groan_player.playing:
		return
	groan_player.stream = ZHA.groan(randi() % 3)
	groan_player.pitch_scale = randf_range(0.9, 1.12) * (0.8 if variant == "brute" else 1.0)
	groan_player.volume_db = lerpf(-8.0, 1.0, volume_scale)
	groan_player.play()


func _update_senses(delta: float) -> void:
	_sense_t += delta
	if _sense_t < 0.15:
		return
	_sense_t = 0.0
	_can_see_player = false
	if player_ref == null or is_dead or state == State.RISING:
		return
	var to_player := player_ref.global_position - global_position
	var dist := to_player.length()
	var sight := 27.0
	var flash_on := false
	var pv := player_ref.get("flashlight_on")
	if pv != null:
		flash_on = bool(pv)
	if flash_on:
		sight += 16.0
	if dist > sight:
		_memory_t += 0.15
		return
	var flat_dir := Vector3(to_player.x, 0, to_player.z)
	if flat_dir.length() > 0.01:
		flat_dir = flat_dir.normalized()
		var forward := -global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		if dist > 7.0 and forward.dot(flat_dir) < 0.42:
			_memory_t += 0.15
			return
	# Line of sight against the world (terrain + props on layer 1).
	var from := global_position + Vector3.UP * 1.5 * body_scale
	var to := player_ref.global_position + Vector3.UP * 1.1
	var params := PhysicsRayQueryParameters3D.create(from, to, 1)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(params)
	if hit.is_empty() or hit.position.distance_to(to) < 1.2:
		var was_chasing := state == State.CHASE or state == State.ATTACK
		_can_see_player = true
		_memory_t = 0.0
		last_known_player = player_ref.global_position
		if not was_chasing and state != State.RISING and state != State.STAGGER:
			state = State.CHASE
			if randf() < 0.6:
				groan_player.stream = ZHA.growl()
				groan_player.volume_db = 0.0
				groan_player.play()


func _physics_process(delta: float) -> void:
	if is_dead:
		if not collision_shape.disabled:
			collision_shape.set_deferred("disabled", true)
		return
	_update_senses(delta)
	_groan_t -= delta
	if _groan_t <= 0.0:
		_groan_t = randf_range(3.0, 7.0) if state == State.CHASE else randf_range(5.0, 13.0)
		_play_grown(1.0 if state == State.CHASE else 0.55)

	if state == State.RISING:
		_state_rising(delta)
		_speed_now = 0.0
		return

	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if state == State.STAGGER:
		_stagger_t -= delta
		velocity.x = move_toward(velocity.x, 0.0, delta * 6.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 6.0)
		if _stagger_t <= 0.0:
			state = _state_before_stagger
	elif state == State.ATTACK:
		_state_attack(delta)
	elif state == State.CHASE:
		_state_chase(delta)
	elif state == State.INVESTIGATE:
		_state_investigate(delta)
	else:
		_state_wander(delta)

	# Knockback + gravity + move.
	kb_velocity = kb_velocity.move_toward(Vector3.ZERO, delta * 9.0)
	velocity.x += kb_velocity.x * delta * 8.0
	velocity.z += kb_velocity.z * delta * 8.0
	if is_on_floor():
		velocity.y = -0.6
	else:
		velocity.y -= 20.0 * delta
	move_and_slide()
	# Terrain collision shapes only follow the player, so clamp to the
	# analytic heightfield everywhere else (same trick as premade demo Enemy).
	var ground_y := ZHW.height_at(global_position.x, global_position.z)
	if global_position.y < ground_y + 0.02:
		global_position.y = ground_y + 0.02
		if velocity.y < 0.0:
			velocity.y = 0.0
	_speed_now = Vector2(velocity.x, velocity.z).length()


func _state_rising(delta: float) -> void:
	var rise_speed := 1.55 * body_scale / 2.2
	visual.position.y += rise_speed * delta * 2.2
	if visual.position.y >= 0.0:
		visual.position.y = 0.0
		collision_shape.set_deferred("disabled", false)
		state = State.WANDER
		_wander_t = 0.0


func _steer_toward(dest: Vector3, speed: float, delta: float) -> void:
	var to := dest - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 0.05:
		velocity.x = move_toward(velocity.x, 0.0, delta * 10.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 10.0)
		_speed_now = 0.0
		return
	var desired := to.normalized() * speed
	# Whisker avoidance: cast left/centre/right, bend away from walls.
	var head := global_position + Vector3.UP * 1.3 * body_scale
	var space := get_world_3d().direct_space_state
	var fwd := to.normalized()
	var centre := -space.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + fwd * 2.4, 1)).get("position", head + fwd * 99.0)
	var _c := centre
	var left_dir := fwd.rotated(Vector3.UP, 0.65)
	var left_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + left_dir * 2.4, 1))
	var right_dir := fwd.rotated(Vector3.UP, -0.65)
	var right_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(head, head + right_dir * 2.4, 1))
	var centre_blocked := not _c.is_equal_approx(head + fwd * 99.0) and head.distance_to(_c) < 2.4
	if centre_blocked:
		var left_clear := left_hit.is_empty()
		var right_clear := right_hit.is_empty()
		if left_clear and not right_clear:
			desired += left_dir * speed * 0.9
		elif right_clear and not left_clear:
			desired += right_dir * speed * 0.9
		elif left_clear and right_clear:
			desired += (left_dir if randf() < 0.5 else right_dir) * speed * 0.5
	# Separation from other zombies.
	for other_v in get_tree().get_nodes_in_group("zombies"):
		var other := other_v as Node3D
		if other == null or other == self:
			continue
		var away := global_position - other.global_position
		away.y = 0.0
		var d := away.length()
		var min_d := 1.15 * body_scale
		if d > 0.001 and d < min_d:
			desired += away.normalized() * (min_d - d) * speed * 1.8
	desired = desired.normalized() * speed if desired.length() > 0.01 else Vector3.ZERO
	velocity.x = lerpf(velocity.x, desired.x, clampf(delta * 5.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, desired.z, clampf(delta * 5.0, 0.0, 1.0))
	_face_direction(desired, delta)


func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length() < 0.05:
		return
	var target_yaw := atan2(-dir.x, -dir.z)
	var rate := 2.2 if variant != "runner" else 3.4
	if variant == "brute":
		rate = 1.5
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * rate, 0.0, 1.0))


func _state_wander(delta: float) -> void:
	_wander_t -= delta
	var to_target := Vector2(target_pos.x - global_position.x, target_pos.z - global_position.z).length()
	if _wander_t <= 0.0 or to_target < 1.2:
		_wander_t = randf_range(4.0, 9.0)
		var radius := 42.0
		if variant == "runner":
			radius = 26.0
		elif variant == "brute":
			radius = 20.0
		target_pos = home_pos + Vector3(randf_range(-radius, radius), 0, randf_range(-radius, radius))
		target_pos.y = ZHW.height_at(target_pos.x, target_pos.z)
	if randf() < delta * 0.05:
		target_pos = global_position + Vector3(randf_range(-14.0, 14.0), 0, randf_range(-14.0, 14.0))
	_steer_toward(target_pos, move_speed * speed_scale * 0.42, delta)


func _state_investigate(delta: float) -> void:
	_investigate_t -= delta
	var dest := last_known_player if _memory_t < 3.0 else target_pos
	var dist := Vector2(dest.x - global_position.x, dest.z - global_position.z).length()
	if dist > 1.6:
		_steer_toward(dest, move_speed * speed_scale * 0.75, delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, delta * 8.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 8.0)
		rotation.y += delta * 0.55 * sin(_anim_time * 0.7 + _seed)
	if _investigate_t <= 0.0 and _memory_t > 3.0:
		state = State.WANDER
		_wander_t = 0.0


func _state_chase(delta: float) -> void:
	_memory_t += delta
	if player_ref != null:
		var goal: Vector3 = player_ref.global_position if _can_see_player else last_known_player
		var dist := global_position.distance_to(player_ref.global_position)
		var reach := 2.45 * body_scale
		if dist < reach and _can_see_player:
			state = State.ATTACK
			_attack_t = 0.0
			_attack_struck = false
			return
		_steer_toward(goal, move_speed * speed_scale, delta)
	elif _memory_t > 4.0:
		state = State.WANDER
		_wander_t = 0.0
	if _memory_t > 4.0 and not _can_see_player:
		state = State.INVESTIGATE
		_investigate_t = 5.0


func _state_attack(delta: float) -> void:
	_attack_t += delta
	var dur := 0.48
	var p := clampf(_attack_t / dur, 0.0, 1.0)
	velocity.x = move_toward(velocity.x, 0.0, delta * 10.0)
	velocity.z = move_toward(velocity.z, 0.0, delta * 10.0)
	if player_ref != null:
		var to_p := player_ref.global_position - global_position
		to_p.y = 0.0
		if to_p.length() > 0.01:
			_face_direction(to_p.normalized(), delta * 2.2)
		if p > 0.38 and not _attack_struck:
			_attack_struck = true
			var reach := 2.5 * body_scale
			if global_position.distance_to(player_ref.global_position) < reach:
				if player_ref.has_method("take_damage"):
					player_ref.call("take_damage", damage * randf_range(0.8, 1.2), global_position)
				groan_player.stream = ZHA.growl()
				groan_player.volume_db = 1.0
				groan_player.play()
	if p >= 1.0:
		_attack_t = -1.0
		_attack_cooldown = 1.15
		if _can_see_player and player_ref != null and global_position.distance_to(player_ref.global_position) < 3.2 * body_scale:
			state = State.ATTACK
			_attack_t = 0.0
			_attack_struck = false
		elif _can_see_player:
			state = State.CHASE
		else:
			state = State.INVESTIGATE
			_investigate_t = 4.0


# ------------------------------------------------------------------ damage

func is_headshot_at(hit_pos: Vector3) -> bool:
	var local := global_transform.affine_inverse() * hit_pos
	return local.y > 1.38 * body_scale


func take_damage(amount: float, hit_pos: Vector3, from_dir: Vector3, headshot := false) -> bool:
	if is_dead or state == State.RISING:
		return false
	var dealt := amount * (3.0 if headshot else 1.0)
	current_hp -= dealt
	flash = 1.0
	blood_particles.global_position = hit_pos
	blood_particles.restart()
	if randf() < 0.4:
		_play_grown(0.8)
	if current_hp <= 0.0:
		_die(headshot)
		return true
	kb_velocity += Vector3(from_dir.x, 0, from_dir.z).normalized() * (2.4 if variant != "brute" else 0.8)
	if state != State.STAGGER:
		_state_before_stagger = state
	state = State.STAGGER
	_stagger_t = 0.30 if variant != "brute" else 0.16
	return false


func _die(headshot_kill: bool) -> void:
	is_dead = true
	state = State.DEAD
	_death_t = 0.0
	_death_axis = randi() % 3
	collision_shape.set_deferred("disabled", true)
	groan_player.stream = ZHA.groan(randi() % 3)
	groan_player.pitch_scale = 0.55
	groan_player.volume_db = 1.0
	groan_player.play()
	died.emit(self, headshot_kill)


# ------------------------------------------------------------------ animation

func _process(delta: float) -> void:
	_anim_time += delta
	# Hit flash decay.
	if flash > 0.0:
		flash = maxf(0.0, flash - delta * 5.0)
		for m in _flash_mats:
			m.emission_energy_multiplier = flash * 0.55

	if is_dead:
		_death_t += delta
		var p := clampf(_death_t / 0.75, 0.0, 1.0)
		var ease := 1.0 - pow(1.0 - p, 2.0)
		var settle := sin(_death_t * 9.0) * 0.03 * (1.0 - p) if p < 1.0 else 0.0
		var angle := PI * 0.5 * ease + settle
		match _death_axis:
			0:
				visual.rotation = Vector3(angle, 0, 0)
			1:
				visual.rotation = Vector3(-angle, 0, 0)
			_:
				visual.rotation = Vector3(0, 0, (angle if _seed > PI else -angle))
		if _death_t > 0.75:
			visual.rotation = Vector3(visual.rotation.x, visual.rotation.y, visual.rotation.z)
		if _death_t > 6.0:
			visual.position.y -= delta * 0.28
			if visual.position.y < -1.5 * body_scale:
				queue_free()
		return

	var speed_factor := clampf(_speed_now / 2.0, 0.0, 1.6)
	_anim_phase += delta * (1.4 + _speed_now * 1.55) * (0.8 if variant == "brute" else 1.0)
	var ph := _anim_phase
	var t := _anim_time
	var attacking := _attack_t >= 0.0
	var attack_p := clampf(_attack_t / 0.48, 0.0, 1.0) if attacking else 0.0
	var attack_swing := sin(attack_p * PI) if attacking else 0.0

	# Legs: shambling opposite swing with a limp on one side.
	var swing := 0.52 * speed_factor
	hip_l.rotation.x = sin(ph) * swing
	hip_r.rotation.x = sin(ph + PI) * swing * _limp
	knee_l.rotation.x = -maxf(0.0, sin(ph - 0.9)) * 0.55 * speed_factor - 0.06
	knee_r.rotation.x = -maxf(0.0, sin(ph + PI - 0.9)) * 0.55 * speed_factor * _limp - 0.06

	# Arms: raised reaching forward, swaying; runners swing theirs.
	if variant == "runner" and _speed_now > 0.5:
		shoulder_l.rotation.x = sin(ph) * 0.65
		shoulder_r.rotation.x = sin(ph + PI) * 0.65
		elbow_l.rotation.x = -0.9
		elbow_r.rotation.x = -0.9
	else:
		var reach := 1.28 + attack_swing * 0.30
		shoulder_l.rotation.x = reach + sin(ph * 0.9 + _seed) * 0.12 + attack_swing * 0.15
		shoulder_r.rotation.x = reach - 0.12 + cos(ph * 0.8 + _seed) * 0.12 + attack_swing * 0.22
		elbow_l.rotation.x = -0.32 + sin(t * 1.7 + _seed) * 0.10 - attack_swing * 0.25
		elbow_r.rotation.x = -0.42 + cos(t * 1.5 + _seed) * 0.10 - attack_swing * 0.30
	shoulder_l.rotation.z = 0.14 + sin(t * 0.9 + _seed) * 0.07
	shoulder_r.rotation.z = -0.14 + cos(t * 0.8 + _seed) * 0.07

	# Torso lean/bob and head wobble; stagger snaps the head back.
	var stagger_snap := 0.0
	if state == State.STAGGER:
		stagger_snap = clampf(_stagger_t / 0.30, 0.0, 1.0) * 0.55
	torso_pivot.rotation.x = 0.13 + absf(sin(ph)) * 0.035 * speed_factor + attack_swing * 0.30 - stagger_snap * 0.35
	torso_pivot.rotation.z = sin(ph * 0.5) * 0.05 * speed_factor + sin(t * 0.8 + _seed) * 0.035
	head_pivot.rotation.x = 0.10 - attack_swing * 0.15 + stagger_snap
	head_pivot.rotation.z = sin(_seed) * 0.22 + sin(t * 0.7 + _seed) * 0.07
	head_pivot.rotation.y = sin(t * 0.45 + _seed * 2.0) * 0.18
	visual.position.y = absf(sin(ph)) * 0.045 * speed_factor if state != State.RISING else visual.position.y
