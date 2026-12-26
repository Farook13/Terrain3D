extends Node3D
## RAVENWOOD — Zombie Hunter: main scene / world builder.
##
## Run this scene (F6 in the editor, or set it as the project main scene).
## Everything is generated at runtime on top of Terrain3D:
##   1. night sky, moonlight, fog and glow
##   2. a 1 km Terrain3D landscape (town basin, roads, cemetery hill, quarry,
##      pond, mountain rim) painted with dead grass / cliff / asphalt / mud
##   3. the ruined town: houses, church, gas station, safehouse, graveyard,
##      wrecked cars, lamps, barricades, fences, dead trees, rocks, grass
##   4. the first-person hunter, wave-based zombies, pickups, HUD
## Tune the numbers in this file (house specs, lamp positions, wave counts in
## WaveManager.gd) to reshape the town without touching the builders.

const ZHW := preload("res://zombie_hunter/src/ZHWorldHeight.gd")
const ZHM := preload("res://zombie_hunter/src/ZHMaterials.gd")
const ZHPF := preload("res://zombie_hunter/src/ZHPropFactory.gd")
const ZHA := preload("res://zombie_hunter/src/ZHAudioSynth.gd")
const PlayerScript := preload("res://zombie_hunter/src/PlayerHunter.gd")
const WaveScript := preload("res://zombie_hunter/src/WaveManager.gd")
const HUDScript := preload("res://zombie_hunter/src/HUD.gd")

@export var world_seed := 1337

var terrain
var player
var wave_mgr
var hud
var safehouse_pos := Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _moon_light: DirectionalLight3D
var _water_mat: StandardMaterial3D
var _building_positions: Array[Vector2] = []
var _decal_pool: Array = []
var _decal_index := 0
var _explosion_player: AudioStreamPlayer3D


func _sset(obj: Object, prop: String, val: Variant) -> void:
	for p in obj.get_property_list():
		if str(p.get("name", "")) == prop:
			obj.set(prop, val)
			return


# ------------------------------------------------------------------ boot

func _ready() -> void:
	add_to_group("game_world")
	_rng.seed = world_seed
	_rng.randomize()
	hud = HUDScript.new()
	add_child(hud)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	hud.set_loading("Raising mountains, flooding the pond…", 0.04)
	await get_tree().process_frame
	_build_environment()

	hud.set_loading("Waking the hunter…", 0.08)
	player = PlayerScript.new()
	add_child(player)
	var spawn := Vector3(-58, 0, 46)
	spawn.y = ZHW.height_at(spawn.x, spawn.z) + 1.5
	player.global_position = spawn
	var to_town := Vector3(-spawn.x, 0, -spawn.z).normalized()
	player.rotation.y = atan2(-to_town.x, -to_town.z)
	player.world_ref = self
	await get_tree().process_frame

	hud.set_loading("Laying roads and graveyard dirt…", 0.12)
	await _build_terrain()

	hud.set_loading("Building Ravenwood…", 0.55)
	await get_tree().process_frame
	_build_town()
	_build_pond()

	hud.set_loading("Planting dead grass and rocks…", 0.78)
	await get_tree().process_frame
	_scatter_nature()

	hud.set_loading("Stocking caches…", 0.88)
	await get_tree().process_frame
	_place_pickups()
	_attach_ash()
	_start_wind()

	wave_mgr = WaveScript.new()
	add_child(wave_mgr)
	wave_mgr.player_ref = player
	wave_mgr.world_ref = self
	var spawns: Array[Vector3] = []
	for pt in [Vector2(-240, -170), Vector2(28, -152), Vector2(-385, 35), Vector2(45, -365),
			Vector2(305, -335), Vector2(295, 275), Vector2(-320, 125), Vector2(255, -225),
			Vector2(395, 5), Vector2(-15, 335), Vector2(145, 95), Vector2(-155, -125), Vector2(-195, 215)]:
		spawns.append(Vector3(pt.x, ZHW.height_at(pt.x, pt.y), pt.y))
	wave_mgr.spawn_points = spawns
	hud.bind(player, wave_mgr, self)

	hud.set_loading("The dead are waiting.", 1.0)
	hud.set_ready()
	await hud.game_started
	player.controls_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.call("_show_banner", "SURVIVE THE NIGHT", Color(0.92, 0.80, 0.62), 2.6)
	wave_mgr.begin()


# ------------------------------------------------------------------ environment

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.012, 0.02, 0.045)
	sky_mat.sky_horizon_color = Color(0.07, 0.10, 0.16)
	sky_mat.sky_curve = 0.08
	sky_mat.sky_energy_multiplier = 0.55
	sky_mat.ground_bottom_color = Color(0.015, 0.015, 0.02)
	sky_mat.ground_horizon_color = Color(0.07, 0.10, 0.16)
	sky_mat.ground_curve = 0.06
	sky_mat.sun_angle_max = 12.0
	sky_mat.sun_curve = 0.04
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.03
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 0.82
	_sset(env, "glow_enabled", true)
	_sset(env, "glow_intensity", 0.45)
	_sset(env, "glow_strength", 0.9)
	_sset(env, "glow_bloom", 0.06)
	env.fog_enabled = true
	env.fog_light_color = Color(0.085, 0.105, 0.15)
	env.fog_light_energy = 0.9
	env.fog_sun_scatter = 0.12
	env.fog_density = 0.0068
	_sset(env, "fog_height", 1.5)
	_sset(env, "fog_height_density", 0.035)
	_sset(env, "fog_depth_begin", 25.0)
	_sset(env, "fog_depth_end", 420.0)
	_sset(env, "volumetric_fog_enabled", true)
	_sset(env, "volumetric_fog_density", 0.022)
	_sset(env, "volumetric_fog_albedo", Color(0.10, 0.12, 0.16))
	_sset(env, "volumetric_fog_sky_affect", 0.25)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	_moon_light = DirectionalLight3D.new()
	_moon_light.name = "Moonlight"
	_moon_light.rotation_degrees = Vector3(-46, -32, 0)
	_moon_light.light_color = Color(0.62, 0.72, 0.98)
	_moon_light.light_energy = 0.55
	_moon_light.shadow_enabled = true
	_moon_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_moon_light.directional_shadow_blend_splits = true
	_moon_light.directional_shadow_max_distance = 420.0
	_sset(_moon_light, "shadow_blur", 1.6)
	add_child(_moon_light)

	# Visible moon + star dome.
	var back: Vector3 = _moon_light.global_transform.basis.z.normalized()
	var moon := MeshInstance3D.new()
	var moon_mesh := SphereMesh.new()
	moon_mesh.radius = 95.0
	moon_mesh.height = 190.0
	moon_mesh.radial_segments = 24
	moon_mesh.rings = 16
	moon.mesh = moon_mesh
	moon.material_override = ZHM.mat("moon")
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon.position = back * 3100.0 + Vector3(0, 250, 0)
	add_child(moon)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2(10, 10)
	quad.material = ZHM.mat("star")
	mm.mesh = quad
	mm.instance_count = 650
	var placed := 0
	var guard := 0
	while placed < 650 and guard < 6000:
		guard += 1
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
		if dir.length() > 1.0 or dir.length() < 0.2 or dir.normalized().y < 0.10:
			continue
		dir = dir.normalized()
		var s := _rng.randf_range(0.6, 2.4)
		mm.set_instance_transform(placed, Transform3D(Basis().scaled(Vector3.ONE * s), dir * 3400.0))
		placed += 1
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars.extra_cull_margin = 7000.0
	add_child(stars)


# ------------------------------------------------------------------ terrain

func _pbr_texture_asset(asset_name: String, albedo_path: String, normal_path: String, tint: Color, uv_scale: float, normal_depth: float, displacement: float) -> Terrain3DTextureAsset:
	var alb := load(albedo_path) as Texture2D
	if alb == null:
		return null
	var ta := Terrain3DTextureAsset.new()
	ta.name = asset_name
	ta.albedo_texture = alb
	var nrm := load(normal_path) as Texture2D
	if nrm != null:
		ta.normal_texture = nrm
	ta.normal_depth = normal_depth
	ta.albedo_color = tint
	ta.uv_scale = uv_scale
	ta.displacement_scale = displacement
	ta.ao_strength = 0.9
	return ta


func _proc_texture_asset(asset_name: String, c0: Color, c1: Color, size: int) -> Terrain3DTextureAsset:
	var grad := Gradient.new()
	grad.set_color(0, c0)
	grad.set_color(1, c1)
	var fnl := FastNoiseLite.new()
	fnl.seed = 9001
	fnl.frequency = 0.004
	fnl.fractal_octaves = 4
	var alb_tex := NoiseTexture2D.new()
	alb_tex.width = size
	alb_tex.height = size
	alb_tex.seamless = true
	alb_tex.noise = fnl
	alb_tex.color_ramp = grad
	await alb_tex.changed
	var alb_img: Image = alb_tex.get_image()
	for y in alb_img.get_height():
		for x in alb_img.get_width():
			var clr := alb_img.get_pixel(x, y)
			clr.a = clr.v
			alb_img.set_pixel(x, y, clr)
	alb_img.generate_mipmaps()
	var nrm_tex := NoiseTexture2D.new()
	nrm_tex.width = size
	nrm_tex.height = size
	nrm_tex.as_normal_map = true
	nrm_tex.seamless = true
	nrm_tex.noise = fnl
	await nrm_tex.changed
	var nrm_img: Image = nrm_tex.get_image()
	for y in nrm_img.get_height():
		for x in nrm_img.get_width():
			var c2 := nrm_img.get_pixel(x, y)
			c2.a = 0.85
			nrm_img.set_pixel(x, y, c2)
	nrm_img.generate_mipmaps()
	var ta := Terrain3DTextureAsset.new()
	ta.name = asset_name
	ta.albedo_texture = ImageTexture.create_from_image(alb_img)
	ta.normal_texture = ImageTexture.create_from_image(nrm_img)
	return ta


func _card_mesh_asset(asset_name: String, color: Color, lod_range: float) -> Terrain3DMeshAsset:
	var ma := Terrain3DMeshAsset.new()
	ma.name = asset_name
	ma.set_generated_type(Terrain3DMeshAsset.TYPE_TEXTURE_CARD)
	ma.height_offset = 0.5
	ma.lod0_range = lod_range
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	ma.material_override = mat
	return ma


func _build_terrain() -> void:
	terrain = Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.free_editor_textures = false
	add_child(terrain)
	terrain.material.world_background = Terrain3DMaterial.NONE
	terrain.material.auto_shader_enabled = true
	terrain.material.dual_scaling_enabled = true
	terrain.material.macro_variation_enabled = true
	terrain.material.projection_enabled = true
	terrain.material.set_shader_param("auto_slope", 0.5)
	terrain.material.set_shader_param("blend_sharpness", 0.55)
	terrain.material.set_shader_param("bias_distance", 512.0)
	terrain.region_size = Terrain3D.SIZE_512
	terrain.tessellation_level = 3
	terrain.mesh_size = 96
	terrain.cull_margin = 420.0
	terrain.collision_radius = 128.0
	terrain.collision_layer = 1
	terrain.collision_mask = 1
	terrain.collision_target = player
	terrain.clipmap_target = player
	terrain.light_target = _moon_light

	# Texture assets: real PBR ground/rock from the demo set when present,
	# the generated road PNG for asphalt, procedural mud otherwise
	# (the demo textures are in project/demo).
	var ground_alb := "res://demo/assets/textures/ground037_alb_ht.png"
	var ground_nrm := "res://demo/assets/textures/ground037_nrm_rgh.png"
	var rock_alb := "res://demo/assets/textures/rock023_alb_ht.png"
	var rock_nrm := "res://demo/assets/textures/rock023_nrm_rgh.png"
	var tex_dead := _pbr_texture_asset("DeadGround", ground_alb, ground_nrm, Color(0.50, 0.48, 0.38), 0.07, 1.3, 0.15)
	if tex_dead == null:
		tex_dead = await _proc_texture_asset("DeadGround", Color(0.30, 0.28, 0.16), Color(0.42, 0.36, 0.20), 512)
		tex_dead.uv_scale = 0.03
	var tex_cliff := _pbr_texture_asset("CliffRock", rock_alb, rock_nrm, Color(0.62, 0.60, 0.57), 0.06, 1.6, 0.5)
	if tex_cliff == null:
		tex_cliff = await _proc_texture_asset("CliffRock", Color(0.28, 0.26, 0.24), Color(0.45, 0.42, 0.38), 512)
		tex_cliff.uv_scale = 0.04
	var tex_asphalt: Terrain3DTextureAsset = null
	var road_tex := ZHM.road_asphalt_texture()
	if road_tex != null:
		tex_asphalt = Terrain3DTextureAsset.new()
		tex_asphalt.name = "Asphalt"
		tex_asphalt.albedo_texture = road_tex
		tex_asphalt.albedo_color = Color(0.78, 0.78, 0.80)
		tex_asphalt.uv_scale = 0.05
		tex_asphalt.ao_strength = 0.9
	else:
		tex_asphalt = await _proc_texture_asset("Asphalt", Color(0.13, 0.13, 0.14), Color(0.24, 0.24, 0.25), 256)
		tex_asphalt.uv_scale = 0.05
	var tex_mud := _pbr_texture_asset("Mud", ground_alb, ground_nrm, Color(0.34, 0.27, 0.19), 0.09, 1.2, 0.1)
	if tex_mud == null:
		tex_mud = await _proc_texture_asset("Mud", Color(0.20, 0.15, 0.10), Color(0.32, 0.25, 0.17), 512)
		tex_mud.uv_scale = 0.035
	terrain.assets.set_texture_asset(0, tex_dead)
	terrain.assets.set_texture_asset(1, tex_cliff)
	terrain.assets.set_texture_asset(2, tex_asphalt)
	terrain.assets.set_texture_asset(3, tex_mud)
	terrain.assets.set_mesh_asset(0, _card_mesh_asset("DeadGrass", Color(0.30, 0.28, 0.17), 110.0))
	terrain.assets.set_mesh_asset(1, _card_mesh_asset("Scrub", Color(0.15, 0.16, 0.10), 170.0))

	# Heightmap image (1024x1024, one pixel per metre), chunked so the
	# loading screen stays alive while it generates.
	hud.set_loading("Raising mountains, flooding the pond…", 0.15)
	var img := Image.create_empty(1024, 1024, false, Image.FORMAT_RF)
	for yi in 1024:
		var z := float(yi) - 512.0
		for xi in 1024:
			var x := float(xi) - 512.0
			img.set_pixel(xi, yi, Color(ZHW.height_at(x, z), 0, 0, 1))
		if yi % 128 == 127:
			hud.set_loading("Shaping the valley…", 0.15 + 0.25 * float(yi) / 1024.0)
			await get_tree().process_frame
	var images: Array[Image] = []
	images.resize(3)
	images[0] = img
	terrain.data.import_images(images, Vector3(-512, 0, -512), 0.0, 1.0)
	await get_tree().process_frame
	await get_tree().process_frame

	hud.set_loading("Painting roads…", 0.45)
	await _paint_controls()
	terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL, true, false)
	await get_tree().process_frame


func _paint_controls() -> void:
	var data = terrain.data
	var counter := 0
	# Asphalt: both roads.
	for x_i in range(-430, 431, 2):
		for z_i in range(-6, 7, 2):
			data.set_control_auto(Vector3(x_i, 0, z_i), false)
			data.set_control_base_id(Vector3(x_i, 0, z_i), 2)
			counter += 1
			if counter % 2500 == 0:
				await get_tree().process_frame
	for z_i in range(-340, 266, 2):
		for x_i in range(-6, 7, 2):
			data.set_control_auto(Vector3(x_i, 0, z_i), false)
			data.set_control_base_id(Vector3(x_i, 0, z_i), 2)
			counter += 1
			if counter % 2500 == 0:
				await get_tree().process_frame
	# Mud: cemetery grounds, pond shore, safehouse yard, church path.
	_paint_ellipse(data, Vector2(-240, -170), 62, 44, 3)
	_paint_ellipse(data, Vector2(-320, 125), 52, 52, 3)
	_paint_rect(data, Rect2(-138, 72, 48, 46), 3)
	_paint_rect(data, Rect2(-4, -104, 8, 40), 3)
	# Quarry floor reads as broken rock.
	_paint_ellipse(data, Vector2(295, 275), 46, 46, 1)


func _paint_ellipse(data, center: Vector2, rx: float, rz: float, tex_id: int) -> void:
	var xi := int(center.x - rx)
	while float(xi) <= center.x + rx:
		var zi := int(center.y - rz)
		while float(zi) <= center.y + rz:
			var nx := (float(xi) - center.x) / rx
			var nz := (float(zi) - center.y) / rz
			if nx * nx + nz * nz <= 1.0:
				data.set_control_auto(Vector3(xi, 0, zi), false)
				data.set_control_base_id(Vector3(xi, 0, zi), tex_id)
			zi += 2
		xi += 2


func _paint_rect(data, rect: Rect2, tex_id: int) -> void:
	var xi := int(rect.position.x)
	while float(xi) <= rect.position.x + rect.size.x:
		var zi := int(rect.position.y)
		while float(zi) <= rect.position.y + rect.size.y:
			data.set_control_auto(Vector3(xi, 0, zi), false)
			data.set_control_base_id(Vector3(xi, 0, zi), tex_id)
			zi += 2
		xi += 2


# ------------------------------------------------------------------ town placement

func _place(node: Node3D, x: float, z: float, yaw_deg := 0.0, sink := 0.0) -> Node3D:
	node.position = Vector3(x, ZHW.height_at(x, z) - sink, z)
	node.rotation.y = deg_to_rad(yaw_deg)
	add_child(node)
	return node


func _beam(parent: Node, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var dir := b - a
	var len := dir.length()
	if len < 0.01:
		return
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r * 0.8
	mesh.bottom_radius = r
	mesh.height = len
	mesh.radial_segments = 5
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir / len)), (a + b) * 0.5)
	parent.add_child(mi)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _place_house(x: float, z: float, yaw: float, style: String) -> void:
	var house := ZHPF.make_house(_rng, style == "burnt", style == "boarded")
	_place(house, x, z, yaw, 0.05)
	_building_positions.append(Vector2(x, z))
	if style == "burnt":
		var debris := ZHPF.make_debris_pile(_rng, true)
		var fx := sin(deg_to_rad(yaw))
		var fz := cos(deg_to_rad(yaw))
		_place(debris, x + fx * 7.0, z + fz * 7.0, _rng.randf_range(0, 360))
	elif _rng.randf() < 0.4:
		var crates := ZHPF.make_crates(_rng, 3)
		_place(crates, x + _rng.randf_range(-4, 4), z + _rng.randf_range(-4, 4), _rng.randf_range(0, 360))


func _build_town() -> void:
	# Houses along Main Street (north side faces south/+Z, south side faces north).
	for spec in [[-185, -17, 0, "boarded"], [-125, -17, 0, "normal"], [-68, -17, 0, "normal"], [62, -17, 0, "burnt"], [118, -17, 0, "normal"], [178, -17, 0, "boarded"]]:
		_place_house(float(spec[0]), float(spec[1]), float(spec[2]), str(spec[3]))
	for spec in [[-150, 17, 180, "normal"], [-88, 17, 180, "burnt"], [88, 17, 180, "normal"], [142, 17, 180, "boarded"], [205, 17, 180, "normal"]]:
		_place_house(float(spec[0]), float(spec[1]), float(spec[2]), str(spec[3]))
	# Church road houses.
	_place_house(-17, -205, 90, "normal")
	_place_house(-17, -70, 90, "burnt")
	_place_house(17, -95, -90, "boarded")
	_place_house(17, 95, -90, "normal")
	_place_house(-17, 150, 90, "normal")

	# Church (tower front lands near z=-104 on Church Road).
	var church := ZHPF.make_church(_rng)
	_place(church, 0, -118, 0, 0.02)
	_building_positions.append(Vector2(0, -118))

	# Gas station + priced sign.
	var gas := ZHPF.make_gas_station(_rng)
	_place(gas, 92, 48, 180, 0.03)
	_building_positions.append(Vector2(92, 48))

	# Safehouse: fortified house, sandbag corner, watchtower, fire barrel.
	safehouse_pos = Vector3(-108, ZHW.height_at(-108, 92), 92)
	_place_house(-122, 102, 140, "boarded")
	var sb1 := ZHPF.make_sandbag_wall(10.0, 4, _rng)
	_place(sb1, -103, 87, 55)
	var sb2 := ZHPF.make_sandbag_wall(9.0, 4, _rng)
	_place(sb2, -97, 103, 125)
	var tower := ZHPF.make_watchtower(_rng)
	_place(tower, -92, 74, 128)
	var sf_fire := ZHPF.make_barrel(_rng, "fire")
	_place(sf_fire, -108, 91, 0)
	for bp in [Vector2(-116, 86), Vector2(-100, 97), Vector2(-128, 112)]:
		var barrel := ZHPF.make_barrel(_rng, "plain")
		_place(barrel, bp.x, bp.y, _rng.randf_range(0, 360))
	var sf_sign := ZHPF.make_warning_sign("SAFEHOUSE")
	_place(sf_sign, -90, 82, -45)
	var sf_crates := ZHPF.make_crates(_rng, 5)
	_place(sf_crates, -112, 108, 30)

	# Barn, silo, pasture fences, hay bales.
	var barn := ZHPF.make_barn(_rng)
	_place(barn, 255, -225, -48, 0.04)
	_building_positions.append(Vector2(255, -225))
	var silo := ZHPF.make_silo(_rng)
	_place(silo, 267, -213, 0)
	for seg in [[232, -248, 0], [258, -248, 90], [258, -222, 180], [232, -222, -90]]:
		var fence := ZHPF.make_fence_wood(26.0, _rng)
		_place(fence, float(seg[0]), float(seg[1]), float(seg[2]))
	for bp in [Vector2(244, -206), Vector2(262, -238), Vector2(238, -232)]:
		var bale := ZHPF.make_hay_bale(_rng)
		_place(bale, bp.x, bp.y, _rng.randf_range(0, 360))

	# Graveyard: iron perimeter with a gate gap on the east side.
	var fence_n := ZHPF.make_fence_iron(110.0)
	_place(fence_n, -295, -208, 0)
	var fence_s := ZHPF.make_fence_iron(110.0)
	_place(fence_s, -185, -132, 180)
	var fence_w := ZHPF.make_fence_iron(76.0)
	_place(fence_w, -295, -132, 90)
	var fence_e1 := ZHPF.make_fence_iron(31.0)
	_place(fence_e1, -185, -132, 90)
	var fence_e2 := ZHPF.make_fence_iron(31.0)
	_place(fence_e2, -185, -177, 90)
	var gate := ZHPF.make_cemetery_gate(7.0)
	_place(gate, -185, -170, 90)
	var maus := ZHPF.make_mausoleum(_rng)
	_place(maus, -272, -188, 78, 0.03)
	for gx in range(-288, -192, 7):
		for gz in range(-202, -138, 8):
			if _rng.randf() < 0.24:
				continue
			if absf(float(gz) + 170.0) < 4.0:
				continue  # entrance path
			var stone := ZHPF.make_tombstone(_rng)
			_place(stone, float(gx) + _rng.randf_range(-1.4, 1.4), float(gz) + _rng.randf_range(-1.4, 1.4), 88.0 + _rng.randf_range(-14, 14), 0.06)
	for tp in [Vector2(-282, -196), Vector2(-205, -150), Vector2(-258, -148), Vector2(-214, -198)]:
		var dt := ZHPF.make_dead_tree(_rng)
		_place(dt, tp.x, tp.y, _rng.randf_range(0, 360))
	var gallows := ZHPF.make_gallows()
	_place(gallows, -178, -118, -30)
	var grave_sign := ZHPF.make_warning_sign("GRAVEYARD")
	_place(grave_sign, -176, -166, -90)

	# Pond dock + sign, quarry crane + signs.
	var dock := ZHPF.make_dock(_rng, 9.0)
	_place(dock, -340, 110, 54, -0.30)
	var pond_sign := ZHPF.make_warning_sign("DEEP WATER")
	_place(pond_sign, -312, 96, 120)
	var crane := ZHPF.make_crane(_rng)
	_place(crane, 272, 246, 40, 0.02)
	var quarry_sign := ZHPF.make_warning_sign("QUARRY")
	_place(quarry_sign, 284, 236, 175)

	# Town square furniture.
	var well := ZHPF.make_well(_rng)
	_place(well, 13, -13, 20)
	var booth := ZHPF.make_phone_booth(_rng)
	_place(booth, -13, 12, 165)
	var shelter := ZHPF.make_bus_shelter(_rng)
	_place(shelter, 28, 10, 178)
	var stall1 := ZHPF.make_market_stall(_rng)
	_place(stall1, 15, 17, 185)
	var stall2 := ZHPF.make_market_stall(_rng)
	_place(stall2, -16, -16, 8)
	var signpost := ZHPF.make_signpost([
		["Old Church", 180], ["Graveyard", -100], ["Safehouse", -46], ["Gas Station", 61], ["Quarry", 43]])
	_place(signpost, -9, -9, 0)

	# Street lamps and power poles with sagging wires.
	_place_lamps()
	_place_power_lines()

	# Wrecked vehicles.
	var car_specs := [
		[-255, 2.8, 84, 1, false], [-95, -2.6, -93, 2, false], [-38, 3.1, 96, 1, false],
		[52, -2.4, -78, 1, true], [150, 2.7, 101, 2, false], [285, -2.0, 88, 1, false],
		[2.4, -185, 8, 1, false], [-2.6, -60, 186, 2, false], [2.8, 120, -6, 1, false],
		[-2.2, 235, 178, 1, true], [310, 3.2, 80, 1, true]]
	for spec in car_specs:
		var car := ZHPF.make_car(_rng, int(spec[3]), bool(spec[4]))
		_place(car, float(spec[0]), float(spec[1]), float(spec[2]), 0.04)
		if int(spec[3]) >= 2 and _rng.randf() < 0.35:
			car.rotation.z = 1.45
			car.position.y += 0.75
	_commit_building_positions()

	# Road barricades.
	for spec in [[335, 0, -90], [-335, 0, 90], [0, 285, 180], [0, -88, 0]]:
		var barricade := ZHPF.make_barricade(_rng)
		_place(barricade, float(spec[0]), float(spec[1]), float(spec[2]))

	# Fire barrels, explosive barrels, crate clusters, debris.
	for fp in [Vector2(-60, -58), Vector2(6, -99), Vector2(278, 260), Vector2(-332, 116), Vector2(12, 13), Vector2(238, -210)]:
		var fb := ZHPF.make_barrel(_rng, "fire")
		_place(fb, fp.x, fp.y, _rng.randf_range(0, 360))
	for ep in [Vector2(86, 57), Vector2(100, 53), Vector2(327, 5), Vector2(283, 256), Vector2(64, -7)]:
		var eb := ZHPF.make_barrel(_rng, "explosive")
		_place(eb, ep.x, ep.y, _rng.randf_range(0, 360))
	for cp in [Vector2(-44, -14), Vector2(70, -12), Vector2(-14, -52), Vector2(180, 20), Vector2(30, 180)]:
		var crates := ZHPF.make_crates(_rng, 4)
		_place(crates, cp.x, cp.y, _rng.randf_range(0, 360))
	var tipped := ZHPF.make_barrel(_rng, "plain")
	_place(tipped, -48, -18, 30, -0.30)
	tipped.rotation.z = PI * 0.5
	for dp in [Vector2(-88, 24), Vector2(62, -10), Vector2(120, -24), Vector2(-140, -22), Vector2(18, -70), Vector2(-20, 120), Vector2(230, 8)]:
		var debris := ZHPF.make_debris_pile(_rng, false)
		_place(debris, dp.x + _rng.randf_range(-3, 3), dp.y + _rng.randf_range(-3, 3), _rng.randf_range(0, 360))


func _commit_building_positions() -> void:
	pass  # positions are recorded live in _place_house


func _place_lamps() -> void:
	# [x, z, target_x, target_z, faulty] - the lamp arm reaches toward the target.
	var specs := [
		[12, 12, 0, 0, false], [-12, 12, 0, 0, false], [12, -12, 0, 0, false], [-12, -12, 0, 0, true],
		[-210, -9, -210, 0, false], [-140, 9, -140, 0, false], [-70, -9, -70, 0, true],
		[70, 9, 70, 0, false], [140, -9, 140, 0, false], [210, 9, 210, 0, false],
		[9, -80, 0, -80, false], [-9, 60, 0, 60, false], [9, 150, 0, 150, false], [5, -99, 0, -92, false]]
	for spec in specs:
		var lx := float(spec[0])
		var lz := float(spec[1])
		var lamp := ZHPF.make_lamp(bool(spec[4]))
		var yaw := rad_to_deg(atan2(float(spec[2]) - lx, float(spec[3]) - lz))
		_place(lamp, lx, lz, yaw)


func _place_power_lines() -> void:
	var pole_tops: Array[Vector3] = []
	var x := -308.0
	while x <= 308.0:
		var pole := ZHPF.make_power_pole()
		_place(pole, x, -9.5, 90)
		pole_tops.append(pole.position)
		x += 56.0
	var wire_root := Node3D.new()
	wire_root.name = "Wires"
	add_child(wire_root)
	var wire_mat: Material = ZHM.mat("plastic_black")
	for i in pole_tops.size() - 1:
		var a: Vector3 = pole_tops[i]
		var b: Vector3 = pole_tops[i + 1]
		if absf(a.x) > 270.0:
			continue
		for off in [-0.95, 0.95]:
			var p0 := a + Vector3(0, 8.28, off)
			var p1 := b + Vector3(0, 8.28, off)
			var mid := (p0 + p1) * 0.5 + Vector3(0, -1.15, 0)
			_beam(wire_root, p0, mid, 0.022, wire_mat)
			_beam(wire_root, mid, p1, 0.022, wire_mat)
		for off in [-0.62, 0.62]:
			var q0 := a + Vector3(0, 7.45, off)
			var q1 := b + Vector3(0, 7.45, off)
			var mid2 := (q0 + q1) * 0.5 + Vector3(0, -0.95, 0)
			_beam(wire_root, q0, mid2, 0.018, wire_mat)
			_beam(wire_root, mid2, q1, 0.018, wire_mat)


func _build_pond() -> void:
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.035, 0.075, 0.09, 0.94)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.metallic = 0.85
	water_mat.roughness = 0.14
	var nrm := load("res://demo/assets/textures/ground037_nrm_rgh.png") as Texture2D
	if nrm != null:
		water_mat.normal_texture = nrm
		water_mat.normal_scale = 0.55
	water_mat.uv1_scale = Vector3(5, 5, 5)
	_water_mat = water_mat
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(95, 95)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	water.mesh = plane
	water.material_override = water_mat
	water.position = Vector3(-320, ZHW.WATER_Y, 125)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _scatter_nature() -> void:
	# Demo PBR rocks around the quarry, rim and fields.
	var rock_scenes: Array[PackedScene] = []
	for path in ["res://demo/assets/models/RockA.tscn", "res://demo/assets/models/RockB.tscn", "res://demo/assets/models/RockC.tscn"]:
		var rs := load(path) as PackedScene
		if rs != null:
			rock_scenes.append(rs)
	if not rock_scenes.is_empty():
		for i in 42:
			var rock: Node3D = rock_scenes[_rng.randi() % rock_scenes.size()].instantiate()
			var px := 0.0
			var pz := 0.0
			if i < 16:
				var ang := _rng.randf_range(0, TAU)
				var rad := _rng.randf_range(48, 95)
				px = 295 + cos(ang) * rad
				pz = 275 + sin(ang) * rad
			elif i < 28:
				var ang2 := _rng.randf_range(0, TAU)
				var rad2 := _rng.randf_range(330, 465)
				px = cos(ang2) * rad2
				pz = sin(ang2) * rad2
			else:
				px = _rng.randf_range(-460, 460)
				pz = _rng.randf_range(-460, 460)
			var s := _rng.randf_range(0.7, 2.3)
			rock.scale = Vector3.ONE * s
			rock.position = Vector3(px, ZHW.height_at(px, pz) - 0.45 * s, pz)
			rock.rotation = Vector3(_rng.randf_range(-0.15, 0.15), _rng.randf_range(0, TAU), _rng.randf_range(-0.15, 0.15))
			add_child(rock)
	# Rock piles.
	for i in 10:
		var px2 := _rng.randf_range(-420, 420)
		var pz2 := _rng.randf_range(-420, 420)
		if ZHW.on_road(px2, pz2, 8.0) or Vector2(px2, pz2).length() < 190.0:
			continue
		var pile := ZHPF.make_rock_pile(_rng)
		_place(pile, px2, pz2, _rng.randf_range(0, 360))

	_scatter_trees()
	_scatter_grass()


func _good_scatter_spot(x: float, z: float, max_slope: float) -> bool:
	if ZHW.on_road(x, z, 7.5):
		return false
	if ZHW.height_at(x, z) < ZHW.WATER_Y + 0.4:
		return false
	if ZHW.slope_at(x, z) > max_slope:
		return false
	for bp in _building_positions:
		if Vector2(x, z).distance_squared_to(bp) < 110.0:
			return false
	return true


func _scatter_trees() -> void:
	var placed := 0
	var tries := 0
	while placed < 110 and tries < 4000:
		tries += 1
		var x := _rng.randf_range(-495, 495)
		var z := _rng.randf_range(-495, 495)
		var d_center := Vector2(x, z).length()
		if d_center < 150.0 and _rng.randf() < 0.88:
			continue
		if x > -300 and x < -180 and z > -215 and z < -125:
			continue  # graveyard gets its own placed trees
		if not _good_scatter_spot(x, z, 0.5):
			continue
		var tree := ZHPF.make_dead_tree(_rng)
		_place(tree, x, z, _rng.randf_range(0, 360), 0.05)
		placed += 1
	var pines := 0
	tries = 0
	while pines < 55 and tries < 3000:
		tries += 1
		var x2 := _rng.randf_range(-495, 495)
		var z2 := _rng.randf_range(-495, 495)
		if Vector2(x2, z2).length() < 275.0:
			continue
		if not _good_scatter_spot(x2, z2, 0.55):
			continue
		var pine := ZHPF.make_pine(_rng)
		_place(pine, x2, z2, _rng.randf_range(0, 360), 0.05)
		pines += 1


func _scatter_grass() -> void:
	var grass: Array[Transform3D] = []
	var tries := 0
	while grass.size() < 3200 and tries < 40000:
		tries += 1
		var x := _rng.randf_range(-495, 495)
		var z := _rng.randf_range(-495, 495)
		if not _good_scatter_spot(x, z, 0.42):
			continue
		var s := _rng.randf_range(0.55, 1.35)
		var basis := Basis.from_euler(Vector3(0, _rng.randf_range(0, TAU), 0)).scaled(Vector3.ONE * s)
		grass.append(Transform3D(basis, Vector3(x, ZHW.height_at(x, z), z)))
	terrain.instancer.add_transforms(0, grass)
	var scrub: Array[Transform3D] = []
	tries = 0
	while scrub.size() < 260 and tries < 12000:
		tries += 1
		var x2 := _rng.randf_range(-495, 495)
		var z2 := _rng.randf_range(-495, 495)
		if not _good_scatter_spot(x2, z2, 0.5):
			continue
		var s2 := _rng.randf_range(1.6, 2.9)
		var basis2 := Basis.from_euler(Vector3(0, _rng.randf_range(0, TAU), 0)).scaled(Vector3.ONE * s2)
		scrub.append(Transform3D(basis2, Vector3(x2, ZHW.height_at(x2, z2), z2)))
	terrain.instancer.add_transforms(1, scrub)


# ------------------------------------------------------------------ pickups, decals, atmosphere

func spawn_pickup(kind: String, pos: Vector3, y_override := -9999.0) -> void:
	var node := ZHPF.make_pickup(kind)
	if y_override > -9000.0:
		node.position = pos + Vector3(0, y_override, 0)
	else:
		node.position = Vector3(pos.x, ZHW.height_at(pos.x, pos.z), pos.z)
	add_child(node)
	var area := node.get_node("Area") as Area3D
	area.body_entered.connect(_on_pickup_body.bind(kind, node))


func _on_pickup_body(body: Node3D, kind: String, root: Node3D) -> void:
	if body != player or not is_instance_valid(root):
		return
	if kind == "health":
		player.call("heal", 45.0)
		hud.call("_show_banner", "+45 HEALTH", Color(0.95, 0.55, 0.5), 1.1)
	elif kind == "shells":
		player.call("add_ammo", "shotgun", 12)
		hud.call("_show_banner", "+12 SHOTGUN SHELLS", Color(0.92, 0.88, 0.78), 1.1)
	else:
		player.call("add_ammo", "pistol", 24)
		hud.call("_show_banner", "+24 PISTOL ROUNDS", Color(0.92, 0.88, 0.78), 1.1)
	var sfx := player.get("_sfx_player") as AudioStreamPlayer
	if sfx != null:
		sfx.stream = ZHA.pickup()
		sfx.play()
	root.queue_free()


func _place_pickups() -> void:
	spawn_pickup("health", Vector3(-104, 0, 90))
	spawn_pickup("shells", Vector3(-112, 0, 99))
	spawn_pickup("shells", Vector3(-104, 0, 90) + Vector3(2, 0, 2))
	spawn_pickup("health", Vector3(2.5, 0, -126))
	spawn_pickup("pistol", Vector3(92, 0, 43))
	spawn_pickup("shells", Vector3(255, 0, -216))
	spawn_pickup("shells", Vector3(13, 0, -14))
	spawn_pickup("health", Vector3(286, 0, 259))
	spawn_pickup("pistol", Vector3(-240, 0, -162))
	spawn_pickup("health", Vector3(-92, 0, 74), 5.35)


func spawn_hit_decal(pos: Vector3, normal: Vector3, blood: bool, scale := 1.0) -> void:
	if _decal_pool.size() < 28:
		var mi := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.5
		mesh.bottom_radius = 0.5
		mesh.height = 0.02
		mesh.radial_segments = 14
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_decal_pool.append(mi)
	var mi: MeshInstance3D = _decal_pool[_decal_index % _decal_pool.size()]
	_decal_index += 1
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ZHM.splat_texture(77 if blood else 7, Color(0.30, 0.03, 0.03) if blood else Color(0.02, 0.02, 0.02))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.4 if blood else 0.9
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	var y_axis := normal.normalized()
	var x_axis := Vector3.UP.cross(y_axis)
	if x_axis.length() < 0.1:
		x_axis = Vector3.RIGHT
	else:
		x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	var s := scale * _rng.randf_range(0.8, 1.3)
	var basis := Basis(x_axis * s, y_axis, z_axis * s)
	mi.global_transform = Transform3D(basis, pos + normal.normalized() * 0.03)
	mi.rotate_object_local(Vector3.UP, _rng.randf_range(0, TAU))


func _attach_ash() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 15.0
	pm.direction = Vector3(0.12, -1, 0.06)
	pm.spread = 7.0
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 1.1
	pm.initial_velocity_max = 2.1
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var p := GPUParticles3D.new()
	p.amount = 220
	p.lifetime = 5.5
	p.local_coords = true
	p.process_material = pm
	p.draw_pass_1 = ZHPF._particle_quad(0.085, Color(0.85, 0.86, 0.9, 0.55), false)
	p.visibility_aabb = AABB(Vector3(-18, -12, -18), Vector3(36, 30, 36))
	p.position = Vector3(0, 6, 0)
	player.add_child(p)


func _start_wind() -> void:
	var audio := AudioStreamPlayer.new()
	audio.stream = ZHA.wind_loop()
	audio.volume_db = -13.0
	add_child(audio)
	audio.play()


# ------------------------------------------------------------------ gameplay hooks

func make_noise(pos: Vector3, radius: float) -> void:
	for node_v in get_tree().get_nodes_in_group("zombies"):
		var z := node_v as Node3D
		if z != null and z.has_method("hear_noise"):
			z.call("hear_noise", pos, radius)


func on_zombie_killed(zombie: Node3D, headshot: bool) -> void:
	var pos := zombie.global_position
	spawn_hit_decal(pos + Vector3(0, 0.05, 0), Vector3.UP, true, 1.5)
	var variant := str(zombie.get("variant"))
	var roll := _rng.randf()
	if variant == "brute":
		spawn_pickup("health", pos)
		spawn_pickup("shells", pos + Vector3(1.2, 0, 0.6))
	elif roll < 0.10:
		spawn_pickup("health", pos)
	elif roll < 0.30:
		spawn_pickup("shells", pos)
	elif roll < 0.40:
		spawn_pickup("pistol", pos)
	if headshot and _rng.randf() < 0.3:
		hud.call("_show_banner", "HEADSHOT!", Color(0.95, 0.35, 0.25), 1.0)


func on_wave_cleared(_wave: int) -> void:
	# Resupply caches at the safehouse between waves.
	spawn_pickup("shells", safehouse_pos + Vector3(3, 0, -2))
	spawn_pickup("health", safehouse_pos + Vector3(-3, 0, 3))
	spawn_pickup("pistol", safehouse_pos + Vector3(0, 0, -5))


func explode_at(pos: Vector3) -> void:
	var best: Node3D = null
	var best_d := 2.0
	for node_v in get_tree().get_nodes_in_group("explosives"):
		var root := node_v as Node3D
		if root == null or (root.has_meta("exploded") and bool(root.get_meta("exploded"))):
			continue
		var d := pos.distance_to(root.global_position + Vector3.UP * 0.5)
		if d < best_d:
			best_d = d
			best = root
	if best != null:
		_detonate(best, best.global_position + Vector3.UP * 0.5)


func _detonate(root: Node3D, pos: Vector3) -> void:
	if root.has_meta("exploded") and bool(root.get_meta("exploded")):
		return
	root.set_meta("exploded", true)
	root.remove_from_group("explosives")
	_blacken(root)
	# Sound, light flash, burst.
	var audio := AudioStreamPlayer3D.new()
	audio.stream = ZHA.boom()
	audio.max_distance = 160.0
	add_child(audio)
	audio.global_position = pos
	audio.play()
	audio.finished.connect(func() -> void:
		if is_instance_valid(audio):
			audio.queue_free()
	)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.60, 0.25)
	flash.light_energy = 6.0
	flash.omni_range = 16.0
	flash.position = pos + Vector3.UP * 0.6
	add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.4)
	tw.tween_callback(func() -> void:
		if is_instance_valid(flash):
			flash.queue_free()
	)
	_burst(pos, Color(1.0, 0.52, 0.16), 42, 6.5, 0.06)
	_burst(pos, Color(0.16, 0.15, 0.14), 22, 3.5, 0.09)
	spawn_hit_decal(pos + Vector3(0, -0.4, 0), Vector3.UP, false, 3.2)
	# Damage.
	for node_v in get_tree().get_nodes_in_group("zombies").duplicate():
		var z := node_v as Node3D
		if z == null or bool(z.get("is_dead")):
			continue
		var d := z.global_position.distance_to(pos)
		if d < 9.5:
			var dmg := lerpf(85.0, 15.0, clampf(d / 9.5, 0.0, 1.0))
			var dir := (z.global_position - pos)
			dir.y = 0.0
			if dir.length() > 0.01:
				dir = dir.normalized()
			if z.has_method("take_damage"):
				z.call("take_damage", dmg, z.global_position + Vector3.UP * 1.2, dir, false)
	if player != null and is_instance_valid(player):
		var pd := player.global_position.distance_to(pos)
		if pd < 7.5:
			player.call("take_damage", lerpf(38.0, 6.0, clampf(pd / 7.5, 0.0, 1.0)), pos)
	# Chain nearby barrels with a short fuse delay.
	var chain: Array[Node3D] = []
	for node_v in get_tree().get_nodes_in_group("explosives"):
		var other := node_v as Node3D
		if other != null and other != root and other.global_position.distance_to(pos) < 9.0:
			chain.append(other)
	for i in chain.size():
		var other2: Node3D = chain[i]
		var delay := 0.18 * float(i + 1)
		await get_tree().create_timer(delay).timeout
		if is_instance_valid(other2):
			_detonate(other2, other2.global_position + Vector3.UP * 0.5)


func _blacken(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).material_override = ZHM.mat("wood_burnt")
		elif child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", true)
		_blacken(child)


func _burst(pos: Vector3, color: Color, amount: int, speed: float, radius: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 0.95
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.35
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.gravity = Vector3(0, -3.0, 0)
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.scale_min = 0.7
	pm.scale_max = 1.6
	pm.damping_min = 1.5
	pm.damping_max = 2.5
	p.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 6
	sm.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.4
	sm.material = mat
	p.draw_pass_1 = sm
	p.visibility_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 12, 12))
	add_child(p)
	p.global_position = pos
	p.restart()
	p.finished.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


# ------------------------------------------------------------------ per-frame atmosphere

func _process(delta: float) -> void:
	_time += delta
	var t := _time
	# Flickering lights (lamps, fires, floodlights...).
	for node_v in get_tree().get_nodes_in_group("dyn_lights"):
		var light := node_v as Light3D
		if light == null:
			continue
		var base := float(light.get_meta("base_energy"))
		var mode := str(light.get_meta("mode"))
		var phase := float(light.get_meta("phase"))
		var energy := base
		match mode:
			"fire":
				energy = base * (0.84 + 0.13 * sin(t * 11.0 + phase) + 0.09 * sin(t * 23.0 + phase * 2.0) + 0.06 * sin(t * 5.0 + phase))
			"faulty":
				var cycle := floor(t * 9.0 + phase)
				var h := fposmod(sin(cycle * 12.9898) * 43758.5453, 1.0)
				if h < 0.12:
					energy = base * 0.12
				elif h < 0.22:
					energy = base * 0.45
				else:
					energy = base * (0.9 + 0.1 * sin(t * 31.0 + phase))
			"pulse":
				energy = base * (0.75 + 0.25 * sin(t * 2.2 + phase))
			_:
				energy = base
		light.light_energy = energy
		if light.has_meta("emission_mat"):
			var em := light.get_meta("emission_mat") as StandardMaterial3D
			if em != null and base > 0.01:
				em.emission_energy_multiplier = 3.2 * clampf(energy / base, 0.0, 1.2)
	# Flame cones breathe.
	for node_v in get_tree().get_nodes_in_group("flames"):
		var flame := node_v as Node3D
		if flame == null:
			continue
		var phase2 := float(flame.get_meta("phase"))
		var bs: Vector3 = flame.get_meta("base_scale")
		var flick := 1.0 + 0.15 * sin(t * 13.0 + phase2) + 0.09 * sin(t * 29.0 + phase2 * 1.7)
		flame.scale = Vector3(bs.x / flick, bs.y * flick, bs.z / flick)
	# Flickering sign materials.
	for node_v in get_tree().get_nodes_in_group("flicker_mats"):
		var mi := node_v as MeshInstance3D
		if mi == null:
			continue
		var mat := mi.get_meta("mat") as StandardMaterial3D
		if mat == null:
			continue
		var base2 := float(mi.get_meta("base_energy"))
		var phase3 := float(mi.get_meta("phase"))
		var cycle2 := floor(t * 1.7 + phase3)
		var h2 := fposmod(sin(cycle2 * 78.233) * 12543.21, 1.0)
		mat.emission_energy_multiplier = base2 * (0.15 if h2 < 0.10 else 1.0)
	# Pickups spin and bob.
	for node_v in get_tree().get_nodes_in_group("pickups"):
		var area := node_v as Node3D
		var root := area.get_parent() as Node3D
		if root == null:
			continue
		var spinner := root.get_node_or_null("Spinner") as Node3D
		if spinner != null:
			spinner.rotation.y += delta * 1.5
			spinner.position.y = 0.95 + sin(t * 2.0 + float(root.get_instance_id() % 628) * 0.01) * 0.07
	# Pond water drift.
	if _water_mat != null:
		_water_mat.uv1_offset = Vector2(t * 0.008, t * 0.005)
