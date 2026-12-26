extends CharacterBody3D
## First-person zombie hunter: WASD + mouse look, sprint/crouch/jump, a pump
## shotgun and a pistol (hitscan with pellets, spread, tracers, muzzle flash,
## recoil, pump/reload animations) and a weapon-mounted flashlight (F).
##
## The main scene sets world_ref (for noise/explosions/decals) and toggles
## controls_enabled once the player clicks "begin the hunt".

const ZHM := preload("res://zombie_hunter/src/ZHMaterials.gd")
const ZHA := preload("res://zombie_hunter/src/ZHAudioSynth.gd")
const ZHW := preload("res://zombie_hunter/src/ZHWorldHeight.gd")
const ZHPF := preload("res://zombie_hunter/src/ZHPropFactory.gd")

signal health_changed(current: float, maximum: float)
signal ammo_changed(magazine: int, reserve: int, weapon_name: String)
signal stamina_changed(frac: float)
signal damaged(amount: float, from_pos: Vector3)
signal hit_marker(killed: bool, headshot: bool)
signal died

const WEAPONS := {
	"shotgun": {"name": "Pump Shotgun", "pellets": 8, "damage": 11.0, "spread": 3.4, "interval": 0.95, "mag": 6, "reload": 2.0, "range": 85.0, "kick": 0.030},
	"pistol": {"name": "Pistol", "pellets": 1, "damage": 34.0, "spread": 0.55, "interval": 0.26, "mag": 12, "reload": 1.5, "range": 110.0, "kick": 0.012},
}

@export var walk_speed := 4.6
@export var sprint_speed := 7.3
@export var crouch_speed := 2.3
@export var jump_velocity := 5.4
@export var gravity := 17.0
@export var mouse_sensitivity := 0.0021

var world_ref: Node = null
var controls_enabled := false
var flashlight_on := true

var health := 100.0
var max_health := 100.0
var stamina := 100.0
var alive := true
var current_weapon := "shotgun"
var current_spread_deg := 1.0

var _mags := {"shotgun": 6, "pistol": 12}
var _reserves := {"shotgun": 18, "pistol": 48}
var _pitch := 0.0
var _trigger_held := false
var _fire_t := 0.0
var _reload_t := -1.0
var _reload_total := 1.0
var _switch_t := -1.0
var _switch_pending := ""
var _pump_t := -1.0
var _pump_sound_t := -1.0
var _gun_kick := 0.0
var _pending_recover := 0.0
var _flash_t := 0.0
var _shake := 0.0
var _bob_phase := 0.0
var _land_dip := 0.0
var _was_grounded := true
var _air_time := 0.0
var _step_acc := 0.0
var _since_damage := 99.0
var _stamina_delay := 0.0
var _exhausted := false
var _death_t := 0.0
var _sway_x := 0.0

var head: Node3D
var camera: Camera3D
var gun_root: Node3D
var gun_base_pos := Vector3(0.27, -0.25, -0.55)
var _weapon_groups := {}
var _muzzles := {}
var _flash_quads := {}
var _spots := []
var _pump_group: Node3D
var _flash_light: OmniLight3D
var _gun_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _tracers: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 5  # world (1) + zombies (4)
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	_rng.randomize()

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.37
	cap.height = 1.7
	cs.shape = cap
	cs.position = Vector3(0, 0.92, 0)
	add_child(cs)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.62, 0)
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.near = 0.08
	camera.far = 6000.0
	camera.fov = 75.0
	camera.current = true
	head.add_child(camera)

	_build_weapons()
	_build_tracer_pool()

	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.72, 0.38)
	_flash_light.light_energy = 0.0
	_flash_light.omni_range = 9.0
	_flash_light.position = Vector3(0.27, -0.18, -1.1)
	camera.add_child(_flash_light)

	_gun_player = AudioStreamPlayer.new()
	_gun_player.volume_db = -2.0
	add_child(_gun_player)
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.volume_db = -4.0
	add_child(_sfx_player)
	_emit_ammo()


# ------------------------------------------------------------------ viewmodels

func _gmat(color: Color, rough := 0.55, metal := 0.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _gbox(parent: Node, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(Basis.from_euler(rot), pos)
	parent.add_child(mi)
	return mi


func _gcyl(parent: Node, r: float, length: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = length
	mesh.radial_segments = 10
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(Basis.from_euler(rot), pos)
	parent.add_child(mi)
	return mi


func _make_flashlight(parent: Node, pos: Vector3) -> SpotLight3D:
	_gcyl(parent, 0.021, 0.10, pos, _gmat(Color(0.07, 0.07, 0.08), 0.4, 0.6), Vector3(PI * 0.5, 0, 0))
	var lens_mat := StandardMaterial3D.new()
	lens_mat.albedo_color = Color(0.9, 0.92, 0.88)
	lens_mat.emission_enabled = true
	lens_mat.emission = Color(1.0, 0.94, 0.82)
	lens_mat.emission_energy_multiplier = 2.5
	_gcyl(parent, 0.017, 0.012, pos + Vector3(0, 0, -0.052), lens_mat, Vector3(PI * 0.5, 0, 0))
	var spot := SpotLight3D.new()
	spot.position = pos + Vector3(0, 0, -0.06)
	spot.light_color = Color(1.0, 0.93, 0.82)
	spot.light_energy = 3.4
	spot.spot_range = 78.0
	spot.spot_angle = 26.0
	spot.spot_attenuation = 1.15
	spot.shadow_enabled = true
	parent.add_child(spot)
	_spots.append(spot)
	return spot


func _build_weapons() -> void:
	gun_root = Node3D.new()
	gun_root.name = "GunRoot"
	gun_root.position = gun_base_pos
	camera.add_child(gun_root)
	var dark_metal := _gmat(Color(0.10, 0.10, 0.11), 0.42, 0.75)
	var gun_metal := _gmat(Color(0.28, 0.29, 0.30), 0.38, 0.8)
	var wood := _gmat(Color(0.30, 0.19, 0.10), 0.8, 0.0)
	var glove := _gmat(Color(0.15, 0.13, 0.11), 0.95, 0.0)
	var bead_mat := StandardMaterial3D.new()
	bead_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bead_mat.albedo_color = Color(0.95, 0.95, 0.9)

	# --- Pump shotgun ---
	var sg := Node3D.new()
	sg.name = "Shotgun"
	gun_root.add_child(sg)
	_gbox(sg, Vector3(0.07, 0.12, 0.37), Vector3(0, 0, -0.06), dark_metal)
	_gcyl(sg, 0.021, 0.58, Vector3(0, 0.05, -0.52), gun_metal, Vector3(PI * 0.5, 0, 0))
	_gcyl(sg, 0.017, 0.50, Vector3(0, -0.005, -0.46), dark_metal, Vector3(PI * 0.5, 0, 0))
	_pump_group = Node3D.new()
	_pump_group.position = Vector3(0, -0.005, -0.40)
	sg.add_child(_pump_group)
	_gbox(_pump_group, Vector3(0.062, 0.078, 0.17), Vector3(0, 0, -0.04), wood)
	_gbox(_pump_group, Vector3(0.07, 0.09, 0.10), Vector3(0, -0.07, -0.02), glove)
	_gbox(sg, Vector3(0.055, 0.13, 0.36), Vector3(0, -0.055, 0.26), wood, Vector3(0.5, 0, 0))
	_gbox(sg, Vector3(0.05, 0.09, 0.09), Vector3(0, -0.10, 0.10), glove, Vector3(0.4, 0, 0))
	var bead := MeshInstance3D.new()
	var bead_mesh := SphereMesh.new()
	bead_mesh.radius = 0.008
	bead_mesh.height = 0.016
	bead.mesh = bead_mesh
	bead.material_override = bead_mat
	bead.position = Vector3(0, 0.078, -0.79)
	sg.add_child(bead)
	_make_flashlight(sg, Vector3(0, -0.05, -0.55))
	var sg_muzzle := Node3D.new()
	sg_muzzle.position = Vector3(0, 0.05, -0.82)
	sg.add_child(sg_muzzle)

	# --- Pistol ---
	var pi := Node3D.new()
	pi.name = "Pistol"
	gun_root.add_child(pi)
	_gbox(pi, Vector3(0.05, 0.055, 0.24), Vector3(0, 0.03, -0.18), gun_metal)
	_gbox(pi, Vector3(0.045, 0.05, 0.20), Vector3(0, -0.005, -0.16), dark_metal)
	_gbox(pi, Vector3(0.046, 0.17, 0.075), Vector3(0, -0.115, 0.03), _gmat(Color(0.07, 0.07, 0.08), 0.7, 0.2), Vector3(0.38, 0, 0))
	_gbox(pi, Vector3(0.065, 0.10, 0.09), Vector3(0, -0.13, 0.05), glove, Vector3(0.38, 0, 0))
	_make_flashlight(pi, Vector3(0, -0.052, -0.27))
	var pi_muzzle := Node3D.new()
	pi_muzzle.position = Vector3(0, 0.035, -0.32)
	pi.add_child(pi_muzzle)

	_weapon_groups = {"shotgun": sg, "pistol": pi}
	_muzzles = {"shotgun": sg_muzzle, "pistol": pi_muzzle}
	for key in _weapon_groups:
		var quad_mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.42, 0.42)
		quad.material = ZHM.mat("muzzle_flash")
		quad_mi.mesh = quad
		quad_mi.visible = false
		(_muzzles[key] as Node3D).add_child(quad_mi)
		_flash_quads[key] = quad_mi
	sg.visible = true
	pi.visible = false


func _build_tracer_pool() -> void:
	for i in 20:
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mi.mesh = mesh
		var mat := (ZHM.mat("tracer") as StandardMaterial3D).duplicate()
		mi.material_override = mat
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)  # reparented to world root on first use via _world_node()
		mi.set_meta("active", false)
		_tracers.append({"mi": mi, "mat": mat, "t": 0.0})


func _world_node() -> Node:
	return world_ref if world_ref != null else get_parent()


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	if len < 0.5:
		return
	var slot: Dictionary = _tracers[0]
	for s in _tracers:
		if not bool(s["mi"].get_meta("active")):
			slot = s
			break
	var mi: MeshInstance3D = slot["mi"]
	if mi.get_parent() != _world_node():
		if mi.get_parent() != null:
			mi.reparent(_world_node())
		else:
			_world_node().add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP)
	mi.scale = Vector3(0.022, 0.022, len)
	mi.visible = true
	mi.set_meta("active", true)
	slot["t"] = 0.07
	(slot["mat"] as StandardMaterial3D).albedo_color.a = 0.85


func _spawn_impact(pos: Vector3, normal: Vector3, blood: bool) -> void:
	var p := GPUParticles3D.new()
	p.amount = 14 if not blood else 18
	p.lifetime = 0.45
	p.one_shot = true
	p.explosiveness = 0.92
	var pm := ParticleProcessMaterial.new()
	pm.direction = normal
	pm.spread = 55.0
	pm.gravity = Vector3(0, -6.0, 0)
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.color_ramp = ZHPF._fade_ramp(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	p.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.028
	sm.height = 0.056
	sm.radial_segments = 6
	sm.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.03, 0.03) if blood else Color(0.55, 0.50, 0.42)
	mat.roughness = 0.6
	sm.material = mat
	p.draw_pass_1 = sm
	p.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	_world_node().add_child(p)
	p.global_position = pos
	p.restart()
	p.finished.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)
	if world_ref != null and world_ref.has_method("spawn_hit_decal"):
		world_ref.call("spawn_hit_decal", pos, normal, blood)


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and controls_enabled and alive and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = event.relative
		rotation.y -= rel.x * mouse_sensitivity
		_pitch = clampf(_pitch + rel.y * mouse_sensitivity, deg_to_rad(-82.0), deg_to_rad(82.0))
		_sway_x = clampf(_sway_x - rel.x * 0.0006, -0.05, 0.05)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_trigger_held = mb.pressed and controls_enabled and alive
		elif mb.pressed and controls_enabled and alive:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_switch_to("pistol" if current_weapon == "shotgun" else "shotgun")
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_switch_to("pistol" if current_weapon == "shotgun" else "shotgun")
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and controls_enabled and alive:
			match k.physical_keycode:
				KEY_F:
					flashlight_on = not flashlight_on
					_sfx_player.stream = ZHA.dry_fire()
					_sfx_player.pitch_scale = 0.6
					_sfx_player.play()
					_sfx_player.pitch_scale = 1.0
					_update_flashlights()
				KEY_R:
					_start_reload()
				KEY_1:
					_switch_to("shotgun")
				KEY_2:
					_switch_to("pistol")
				KEY_Q:
					_switch_to("pistol" if current_weapon == "shotgun" else "shotgun")


func _update_flashlights() -> void:
	for spot_v in _spots:
		(spot_v as SpotLight3D).visible = flashlight_on


# ------------------------------------------------------------------ weapons

func _weapon_data() -> Dictionary:
	return WEAPONS[current_weapon]


func _emit_ammo() -> void:
	ammo_changed.emit(int(_mags[current_weapon]), int(_reserves[current_weapon]), str(_weapon_data()["name"]))


func _switch_to(name: String) -> void:
	if name == current_weapon or _switch_t >= 0.0 or _reload_t >= 0.0:
		return
	_switch_pending = name
	_switch_t = 0.0
	_sfx_player.stream = ZHA.dry_fire()
	_sfx_player.pitch_scale = 0.75
	_sfx_player.play()
	_sfx_player.pitch_scale = 1.0


func _start_reload() -> void:
	if _reload_t >= 0.0 or _switch_t >= 0.0:
		return
	var wd := _weapon_data()
	if int(_mags[current_weapon]) >= int(wd["mag"]) or int(_reserves[current_weapon]) <= 0:
		return
	_reload_t = 0.0
	_reload_total = float(wd["reload"])
	_trigger_held = false
	_sfx_player.stream = ZHA.reload_shotgun() if current_weapon == "shotgun" else ZHA.reload_pistol()
	_sfx_player.play()


func _finish_reload() -> void:
	var wd := _weapon_data()
	var need := int(wd["mag"]) - int(_mags[current_weapon])
	var take := mini(need, int(_reserves[current_weapon]))
	_mags[current_weapon] = int(_mags[current_weapon]) + take
	_reserves[current_weapon] = int(_reserves[current_weapon]) - take
	_reload_t = -1.0
	_emit_ammo()


func _shoot() -> void:
	var wd := _weapon_data()
	if int(_mags[current_weapon]) <= 0:
		_sfx_player.stream = ZHA.dry_fire()
		_sfx_player.play()
		_fire_t = 0.35
		_start_reload()
		return
	_mags[current_weapon] = int(_mags[current_weapon]) - 1
	_fire_t = float(wd["interval"])
	_emit_ammo()
	_gun_player.stream = ZHA.shotgun() if current_weapon == "shotgun" else ZHA.pistol()
	_gun_player.play()
	if world_ref != null and world_ref.has_method("make_noise"):
		world_ref.call("make_noise", global_position, 115.0 if current_weapon == "shotgun" else 75.0)
	# Recoil + muzzle flash.
	var kick := float(wd["kick"])
	_pitch += kick
	_pending_recover += kick * 0.45
	_gun_kick = 1.0
	_flash_t = 0.05
	_flash_light.light_energy = 5.0
	var flash_quad: MeshInstance3D = _flash_quads[current_weapon]
	flash_quad.visible = true
	flash_quad.scale = Vector3.ONE * _rng.randf_range(0.9, 1.25)
	if current_weapon == "shotgun":
		_pump_t = 0.0
		_pump_sound_t = 0.22
	# Pellets.
	var pellets := int(wd["pellets"])
	var spread_tan := tan(deg_to_rad(float(wd["spread"])))
	var cam_basis := camera.global_transform.basis
	var origin := camera.global_position
	var muzzle_pos: Vector3 = (_muzzles[current_weapon] as Node3D).global_position
	var traced := 0
	for i in pellets:
		var local_dir := Vector3(_rng.randf_range(-spread_tan, spread_tan), _rng.randf_range(-spread_tan, spread_tan), -1.0).normalized()
		var dir := (cam_basis * local_dir).normalized()
		var range_v := float(wd["range"])
		var params := PhysicsRayQueryParameters3D.create(origin, origin + dir * range_v, 5)
		params.exclude = [get_rid()]
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(params)
		var end_pos := origin + dir * range_v
		if not hit.is_empty():
			end_pos = hit.position
			var collider: Object = hit.collider
			var normal: Vector3 = hit.normal
			if collider.has_meta("explosive"):
				if world_ref != null and world_ref.has_method("explode_at"):
					world_ref.call("explode_at", end_pos)
				else:
					get_tree().call_group("game_world", "explode_at", end_pos)
			elif collider.has_method("take_damage") and (collider as Node).is_in_group("zombies"):
				var headshot := false
				if collider.has_method("is_headshot_at"):
					headshot = bool(collider.call("is_headshot_at", end_pos))
				var dist := origin.distance_to(end_pos)
				var falloff := clampf(1.15 - dist / range_v, 0.35, 1.0)
				var died := bool(collider.call("take_damage", float(wd["damage"]) * falloff, end_pos, dir, headshot))
				hit_marker.emit(died, headshot)
				_sfx_player.stream = ZHA.flesh_hit()
				_sfx_player.play()
				_spawn_impact(end_pos, normal, true)
			else:
				_spawn_impact(end_pos, normal, false)
		if traced < 2 or current_weapon == "pistol":
			_spawn_tracer(muzzle_pos, end_pos)
			traced += 1


func add_ammo(kind: String, amount: int) -> void:
	if _reserves.has(kind):
		_reserves[kind] = int(_reserves[kind]) + amount
		_emit_ammo()


func heal(amount: float) -> void:
	if not alive:
		return
	health = minf(max_health, health + amount)
	health_changed.emit(health, max_health)


func take_damage(amount: float, from_pos: Vector3) -> void:
	if not alive or _death_t > 0.0:
		return
	health -= amount
	_since_damage = 0.0
	_shake = minf(_shake + 0.4, 0.9)
	_sfx_player.stream = ZHA.player_hurt()
	_sfx_player.play()
	damaged.emit(amount, from_pos)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		health = 0.0
		alive = false
		controls_enabled = false
		_trigger_held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		died.emit()


# ------------------------------------------------------------------ movement & animation

func _physics_process(delta: float) -> void:
	_since_damage += delta
	_fire_t = maxf(0.0, _fire_t - delta)
	# Reload / switch timers.
	if _reload_t >= 0.0:
		_reload_t += delta
		if _reload_t >= _reload_total:
			_finish_reload()
	if _switch_t >= 0.0:
		_switch_t += delta
		if _switch_t >= 0.14 and not _switch_pending.is_empty():
			current_weapon = _switch_pending
			_switch_pending = ""
			for key in _weapon_groups:
				(_weapon_groups[key] as Node3D).visible = key == current_weapon
			_emit_ammo()
		if _switch_t >= 0.30:
			_switch_t = -1.0
	if _pump_sound_t > 0.0:
		_pump_sound_t -= delta
		if _pump_sound_t <= 0.0:
			_sfx_player.stream = ZHA.pump()
			_sfx_player.play()

	# Slow natural regen up to 40 HP; medkits do the rest.
	if alive and _since_damage > 7.0 and health > 0.0 and health < 40.0:
		health = minf(40.0, health + 5.0 * delta)
		health_changed.emit(health, max_health)

	var crouching := controls_enabled and alive and (Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C))
	var head_y_target := 1.05 if crouching else 1.62
	head.position.y = lerpf(head.position.y, head_y_target, clampf(delta * 9.0, 0.0, 1.0))

	var input_vec := Vector2.ZERO
	if controls_enabled and alive:
		if Input.is_physical_key_pressed(KEY_W):
			input_vec.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S):
			input_vec.y += 1.0
		if Input.is_physical_key_pressed(KEY_A):
			input_vec.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D):
			input_vec.x += 1.0
	var basis_yaw := global_transform.basis
	var fwd := -basis_yaw.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := basis_yaw.x
	right.y = 0.0
	right = right.normalized()
	var wish_dir := (right * input_vec.x - fwd * input_vec.y)
	if wish_dir.length() > 0.01:
		wish_dir = wish_dir.normalized()

	var want_sprint := controls_enabled and alive and Input.is_physical_key_pressed(KEY_SHIFT) and input_vec.y < 0.0 and not crouching
	if _exhausted and stamina > 25.0:
		_exhausted = false
	var sprinting := want_sprint and not _exhausted and stamina > 1.0
	if sprinting:
		stamina = maxf(0.0, stamina - 17.0 * delta)
		_stamina_delay = 0.9
		if stamina <= 0.0:
			_exhausted = true
	elif _stamina_delay > 0.0:
		_stamina_delay -= delta
	else:
		stamina = minf(100.0, stamina + 12.0 * delta)
	stamina_changed.emit(stamina / 100.0)

	var speed := walk_speed
	if crouching:
		speed = crouch_speed
	elif sprinting:
		speed = sprint_speed
	if _reload_t >= 0.0:
		speed *= 0.62
	var wish := wish_dir * speed * (1.0 if input_vec.length() > 0.01 else 0.0)

	var grounded := is_on_floor()
	if grounded:
		_air_time = 0.0
		if controls_enabled and alive and Input.is_physical_key_pressed(KEY_SPACE) and not crouching:
			velocity.y = jump_velocity
			grounded = false
	else:
		_air_time += delta
		velocity.y -= gravity * delta
	var accel := 10.0 if grounded else 2.0
	velocity.x = lerpf(velocity.x, wish.x, clampf(delta * accel, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, wish.z, clampf(delta * accel, 0.0, 1.0))
	move_and_slide()

	if grounded and not is_on_floor() and _air_time > 0.05 and velocity.y < -1.0:
		_land_dip = clampf(-velocity.y * 0.012, 0.04, 0.16)
		if world_ref != null and world_ref.has_method("make_noise"):
			world_ref.call("make_noise", global_position, 9.0)
	# Safety clamp to the analytic terrain (collision shapes follow the player).
	var ground_y := ZHW.height_at(global_position.x, global_position.z)
	if global_position.y < ground_y + 0.02 and velocity.y <= 0.5:
		global_position.y = ground_y + 0.02
		if velocity.y < 0.0:
			velocity.y = 0.0

	# Footstep noise + bob phase.
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if grounded and hspeed > 0.4:
		_bob_phase += delta * hspeed * 1.7
		_step_acc += hspeed * delta
		var stride := 1.6 if crouching else (2.4 if sprinting else 2.0)
		if _step_acc >= stride:
			_step_acc = 0.0
			if world_ref != null and world_ref.has_method("make_noise"):
				var radius := 2.5 if crouching else (13.0 if sprinting else 7.0)
				world_ref.call("make_noise", global_position, radius)
	# Camera FOV kick when sprinting.
	var target_fov := 82.0 if sprinting else 75.0
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 4.0, 0.0, 1.0))
	# Spread grows while moving/sprinting.
	var base_spread := float(_weapon_data()["spread"])
	var move_spread := clampf(hspeed / sprint_speed, 0.0, 1.0) * (2.2 if current_weapon == "shotgun" else 1.1)
	current_spread_deg = base_spread + move_spread + (1.2 if not grounded else 0.0)


func _process(delta: float) -> void:
	if not alive:
		_death_t += delta
		var p := clampf(_death_t / 1.1, 0.0, 1.0)
		head.rotation.z = lerpf(head.rotation.z, 0.95, clampf(delta * 3.0, 0.0, 1.0))
		head.position.y = lerpf(head.position.y, 0.55, clampf(delta * 2.2, 0.0, 1.0))
		gun_root.visible = p < 0.85
		return

	# Recoil recovery pulls the pitch part-way back.
	if _pending_recover > 0.001:
		var rec := _pending_recover * clampf(delta * 5.0, 0.0, 1.0)
		_pitch -= rec
		_pending_recover -= rec
	# Damage shake.
	_shake = move_toward(_shake, 0.0, delta * 1.8)
	var shake_x := randf_range(-1.0, 1.0) * _shake * 0.02
	var shake_y := randf_range(-1.0, 1.0) * _shake * 0.02
	_land_dip = move_toward(_land_dip, 0.0, delta * 0.5)
	head.rotation = Vector3(_pitch + shake_y, 0.0, shake_x)

	# Firing.
	_gun_kick = move_toward(_gun_kick, 0.0, delta * 5.5)
	if _trigger_held and controls_enabled and _fire_t <= 0.0 and _reload_t < 0.0 and _switch_t < 0.0:
		_shoot()
	if _flash_t > 0.0:
		_flash_t -= delta
		_flash_light.light_energy = maxf(0.0, _flash_t / 0.05) * 5.0
		if _flash_t <= 0.0:
			_flash_qui_hide()
	# Tracers fade.
	for slot in _tracers:
		if bool(slot["mi"].get_meta("active")):
			slot["t"] = float(slot["t"]) - delta
			var m := slot["mat"] as StandardMaterial3D
			m.albedo_color.a = clampf(float(slot["t"]) / 0.07, 0.0, 1.0) * 0.85
			if float(slot["t"]) <= 0.0:
				(slot["mi"] as MeshInstance3D).visible = false
				(slot["mi"] as MeshInstance3D).set_meta("active", false)
	# Pump animation.
	if _pump_t >= 0.0:
		_pump_t += delta
		var pp := clampf(_pump_t / 0.30, 0.0, 1.0)
		_pump_group.position.z = -0.40 + sin(pp * PI) * 0.11
		if pp >= 1.0:
			_pump_t = -1.0
			_pump_group.position.z = -0.40

	# Gun sway/bob/dips + wall pull-in.
	var hspeed := Vector2(velocity.x, velocity.z).length()
	var bob := sin(_bob_phase * 2.0) * 0.012 * clampf(hspeed / walk_speed, 0.0, 1.4) if is_on_floor() else 0.0
	var dip := 0.0
	if _reload_t >= 0.0:
		dip = -0.16 + sin(clampf(_reload_t / _reload_total, 0.0, 1.0) * PI) * 0.10
	elif _switch_t >= 0.0:
		dip = -sin(clampf(_switch_t / 0.30, 0.0, 1.0) * PI) * 0.22
	_sway_x = move_toward(_sway_x, 0.0, delta * 6.0)
	gun_root.position = gun_base_pos + Vector3(_sway_x, bob + dip - _land_dip, _gun_kick * 0.085)
	gun_root.rotation = Vector3(_gun_kick * 0.07 + dip * 0.8, _sway_x * 2.2, 0.0)
	var wall_pull := 0.0
	var params := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position - camera.global_transform.basis.z * 0.95, 1)
	params.exclude = [get_rid()]
	var whit := get_world_3d().direct_space_state.intersect_ray(params)
	if not whit.is_empty():
		var d := camera.global_position.distance_to(whit.position)
		wall_pull = clampf(0.95 - d, 0.0, 0.38)
	gun_root.position.z += wall_pull
	# Flashlight spots follow the toggle.
	_update_flashlights()


func _flash_qui_hide() -> void:
	for key in _flash_quads:
		(_flash_quads[key] as MeshInstance3D).visible = false
	_flash_light.light_energy = 0.0
