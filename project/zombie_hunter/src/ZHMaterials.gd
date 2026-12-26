extends RefCounted
## Shared material palette + small procedural textures for the zombie-hunter map.
##
## Most surfaces use small procedural textures generated in code (128-256px
## noise images): weathered wood planks, brick, cracked concrete, rust, roof
## shingles, an alpha-scissored iron fence and soft particle sprites. The
## generated PNGs in res://zombie_hunter/textures/ (ruined building wall, road
## asphalt, rusty car paint, flames) are loaded when present and fall back to
## the procedural versions otherwise. Materials are cached and shared by all
## props, which keeps draw calls cheap.

static var _cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


static func _std(albedo: Color, roughness := 0.9, metallic := 0.0, tex: Texture2D = null, uv_scale := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	m.metallic = metallic
	if tex != null:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _emissive(albedo: Color, emission: Color, energy: float, tex: Texture2D = null) -> StandardMaterial3D:
	var m := _std(albedo, 0.6, 0.0, tex)
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m


static func _png_texture(cache_key: String, path: String) -> Texture2D:
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[cache_key] = tex
	return tex


## Generated art (project/zombie_hunter/textures). Each returns null when the
## PNG is missing/not imported yet, so materials fall back to procedural art.
static func building_wall_texture() -> Texture2D:
	return _png_texture("building_wall", "res://zombie_hunter/textures/building_wall.png")


static func road_asphalt_texture() -> Texture2D:
	return _png_texture("road_asphalt", "res://zombie_hunter/textures/road_asphalt.png")


static func car_body_texture() -> Texture2D:
	return _png_texture("car_body", "res://zombie_hunter/textures/car_body.png")


static func fire_flame_texture() -> Texture2D:
	return _png_texture("fire_flame", "res://zombie_hunter/textures/fire_flame.png")


static func mat(key: String) -> Material:
	if _cache.has(key):
		return _cache[key]
	var m: Material = _make(key)
	_cache[key] = m
	return m


## Same base material multiplied by a tint (cached per tint).
static func tinted(key: String, tint: Color) -> Material:
	var ckey := "%s|%s" % [key, tint.to_html()]
	if _cache.has(ckey):
		return _cache[ckey]
	var base: StandardMaterial3D = mat(key).duplicate()
	base.albedo_color = base.albedo_color * tint
	_cache[ckey] = base
	return base


static func _make(key: String) -> Material:
	match key:
		"wood_dark":
			return _std(Color(0.30, 0.21, 0.13), 0.95, 0.0, wood_texture(), 2.0)
		"wood_plank":
			return _std(Color(0.52, 0.40, 0.27), 0.92, 0.0, wood_texture(), 2.0)
		"wood_burnt":
			return _std(Color(0.07, 0.06, 0.055), 1.0, 0.0, wood_texture(), 2.0)
		"bark":
			return _std(Color(0.16, 0.12, 0.09), 1.0, 0.0, wood_texture(), 3.0)
		"brick":
			var btex := building_wall_texture()
			if btex != null:
				return _std(Color(0.94, 0.90, 0.86), 0.95, 0.0, btex, 1.7)
			return _std(Color(0.62, 0.42, 0.32), 0.95, 0.0, brick_texture(), 2.0)
		"brick_dark":
			var bdtex := building_wall_texture()
			if bdtex != null:
				return _std(Color(0.52, 0.46, 0.42), 0.97, 0.0, bdtex, 1.7)
			return _std(Color(0.40, 0.30, 0.25), 0.97, 0.0, brick_texture(), 2.0)
		"concrete":
			var ctex := building_wall_texture()
			if ctex != null:
				return _std(Color(0.80, 0.80, 0.78), 0.94, 0.0, ctex, 1.5)
			return _std(Color(0.55, 0.55, 0.53), 0.94, 0.0, concrete_texture(), 2.0)
		"concrete_dark":
			var cdtex := building_wall_texture()
			if cdtex != null:
				return _std(Color(0.48, 0.48, 0.47), 0.96, 0.0, cdtex, 1.5)
			return _std(Color(0.34, 0.34, 0.33), 0.96, 0.0, concrete_texture(), 2.0)
		"stone":
			return _std(Color(0.48, 0.48, 0.46), 0.95, 0.0, concrete_texture(), 3.0)
		"roof_shingle":
			return _std(Color(0.23, 0.22, 0.24), 0.9, 0.05, shingle_texture(), 3.0)
		"roof_rust":
			return _std(Color(0.45, 0.30, 0.20), 0.85, 0.35, rust_texture(), 2.0)
		"metal_rust":
			return _std(Color(0.50, 0.34, 0.24), 0.8, 0.55, rust_texture(), 2.0)
		"metal_dark":
			return _std(Color(0.16, 0.17, 0.18), 0.55, 0.8)
		"metal_grey":
			return _std(Color(0.45, 0.47, 0.49), 0.45, 0.85)
		"chrome":
			return _std(Color(0.75, 0.78, 0.82), 0.22, 1.0)
		"glass_dark":
			var g := _std(Color(0.05, 0.09, 0.12), 0.08, 0.9)
			g.metallic_specular = 1.0
			return g
		"tire":
			return _std(Color(0.045, 0.045, 0.05), 0.98)
		"plastic_black":
			return _std(Color(0.08, 0.08, 0.09), 0.7, 0.1)
		"cloth_tarp":
			return _std(Color(0.30, 0.32, 0.22), 1.0)
		"sandbag":
			return _std(Color(0.45, 0.40, 0.28), 1.0, 0.0, concrete_texture(), 2.0)
		"pine_dark":
			return _std(Color(0.07, 0.11, 0.07), 1.0)
		"trunk_dead":
			return _std(Color(0.28, 0.25, 0.22), 1.0, 0.0, bark_texture(), 2.0)
		"hay":
			return _std(Color(0.55, 0.46, 0.26), 1.0)
		"bone":
			return _std(Color(0.72, 0.68, 0.58), 0.9)
		"blood_dark":
			return _std(Color(0.22, 0.03, 0.03), 0.55)
		"lamp_head":
			return _emissive(Color(0.35, 0.22, 0.08), Color(1.0, 0.58, 0.22), 3.2)
		"window_warm":
			return _emissive(Color(0.40, 0.26, 0.10), Color(1.0, 0.62, 0.28), 1.6)
		"window_church":
			return _emissive(Color(0.16, 0.20, 0.22), Color(0.85, 0.45, 0.20), 0.9)
		"fire_coal":
			return _emissive(Color(0.20, 0.06, 0.02), Color(1.0, 0.35, 0.08), 2.6)
		"flame":
			var ftex := fire_flame_texture()
			var f := _emissive(Color(0.9, 0.4, 0.1, 0.55) if ftex == null else Color(1.0, 0.85, 0.65, 0.9), Color(1.0, 0.45, 0.12), 3.0, ftex)
			if ftex != null:
				f.emission_texture = ftex
				f.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			f.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			f.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			f.cull_mode = BaseMaterial3D.CULL_DISABLED
			return f
		"iron_fence":
			var f := _std(Color(0.10, 0.11, 0.12), 0.6, 0.7, fence_texture())
			f.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			f.alpha_scissor_threshold = 0.45
			f.cull_mode = BaseMaterial3D.CULL_DISABLED
			return f
		"moon":
			var mm := StandardMaterial3D.new()
			mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mm.albedo_color = Color(0.82, 0.88, 1.0)
			mm.disable_fog = true
			return mm
		"star":
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.albedo_color = Color(1, 1, 1, 0.9)
			sm.albedo_texture = radial_texture()
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			sm.disable_fog = true
			sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			return sm
		"tracer":
			var tm := StandardMaterial3D.new()
			tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			tm.albedo_color = Color(1.0, 0.72, 0.35, 0.85)
			tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			tm.disable_fog = true
			return tm
		"muzzle_flash":
			var mf := StandardMaterial3D.new()
			mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mf.albedo_color = Color(1.0, 0.72, 0.30, 0.95)
			mf.albedo_texture = flash_star_texture()
			mf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mf.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mf.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mf.disable_fog = true
			mf.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			return mf
		"ammo_green":
			return _std(Color(0.20, 0.28, 0.16), 0.7, 0.3)
		"medkit_white":
			return _std(Color(0.82, 0.82, 0.80), 0.6)
		"medkit_cross":
			return _emissive(Color(0.55, 0.08, 0.08), Color(0.8, 0.1, 0.1), 0.7)
		"shell_red":
			return _emissive(Color(0.55, 0.10, 0.08), Color(0.7, 0.12, 0.08), 0.5)
		"brass":
			return _std(Color(0.65, 0.50, 0.22), 0.35, 0.9)
		"car_paint":
			var ptex := car_body_texture()
			if ptex != null:
				return _std(Color(1, 1, 1), 0.38, 0.65, ptex, 1.0)
			return _std(Color(1, 1, 1), 0.38, 0.65)
		"asphalt":
			var atex := road_asphalt_texture()
			if atex != null:
				return _std(Color(0.82, 0.82, 0.84), 0.96, 0.0, atex, 2.0)
			return _std(Color(0.16, 0.16, 0.17), 0.96)
		"sign_yellow":
			return _emissive(Color(0.62, 0.48, 0.10), Color(0.9, 0.65, 0.15), 0.35)
	return _std(Color(0.6, 0.2, 0.6), 0.9)  # magenta = you hit an unknown key


# ------------------------------------------------------------------ textures

static func _noise_image(size: int, seed_value: int, freq: float, ntype: int) -> Image:
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = ntype
	n.frequency = freq
	n.fractal_octaves = 4
	for y in size:
		for x in size:
			var v := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img


static func wood_texture() -> Texture2D:
	if _tex_cache.has("wood"):
		return _tex_cache["wood"]
	var size := 256
	var plank_h := 32
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 101
	n.frequency = 0.06
	n.fractal_octaves = 3
	for y in size:
		var row := y / plank_h
		var row_hash := fmod(absf(sin(float(row) * 12.9898) * 43758.5453), 1.0)
		var in_gap := (y % plank_h) < 3
		for x in size:
			var grain := n.get_noise_2d(float(x) * 0.4, float(y) * 3.0) * 0.5 + 0.5
			var streak := 0.82 + grain * 0.35
			var v := (0.55 + row_hash * 0.45) * streak
			if in_gap:
				v *= 0.35
			img.set_pixel(x, y, Color(v, v * 0.92, v * 0.85, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["wood"] = tex
	return tex


static func bark_texture() -> Texture2D:
	if _tex_cache.has("bark"):
		return _tex_cache["bark"]
	var img := _noise_image(128, 202, 0.09, FastNoiseLite.TYPE_SIMPLEX_SMOOTH)
	for y in 128:
		for x in 128:
			var c := img.get_pixel(x, y)
			var ridge := 0.55 + c.r * 0.7
			img.set_pixel(x, y, Color(ridge * 0.8, ridge * 0.68, ridge * 0.55, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["bark"] = tex
	return tex


static func brick_texture() -> Texture2D:
	if _tex_cache.has("brick"):
		return _tex_cache["brick"]
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 303
	n.frequency = 0.08
	n.fractal_octaves = 3
	var bh := 21
	var bw := 52
	for y in size:
		var row := y / bh
		var y_in := y % bh
		var xoff := (row % 2) * bw / 2
		for x in size:
			var x_in := (x + xoff) % bw
			var mortar := y_in < 3 or x_in < 3
			var v := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var c: Color
			if mortar:
				c = Color(0.52 + v * 0.16, 0.50 + v * 0.15, 0.46 + v * 0.13)
			else:
				var tint := 0.62 + v * 0.55
				c = Color(tint, tint * 0.62, tint * 0.48)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["brick"] = tex
	return tex


static func concrete_texture() -> Texture2D:
	if _tex_cache.has("concrete"):
		return _tex_cache["concrete"]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 404
	n.frequency = 0.05
	n.fractal_octaves = 4
	var blotch := FastNoiseLite.new()
	blotch.seed = 405
	blotch.noise_type = FastNoiseLite.TYPE_CELLULAR
	blotch.frequency = 0.03
	for y in size:
		for x in size:
			var v := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var b := blotch.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var shade := 0.62 + v * 0.45 - (1.0 - b) * 0.22
			img.set_pixel(x, y, Color(shade, shade, shade * 0.98, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["concrete"] = tex
	return tex


static func rust_texture() -> Texture2D:
	if _tex_cache.has("rust"):
		return _tex_cache["rust"]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 505
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.045
	n.cellular_return_type = FastNoiseLite.RETURN_VALUE
	for y in size:
		for x in size:
			var v := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var dark := smoothstep(0.45, 0.75, v)
			var c := Color(0.52, 0.30, 0.16).lerp(Color(0.20, 0.14, 0.11), dark)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["rust"] = tex
	return tex


static func shingle_texture() -> Texture2D:
	if _tex_cache.has("shingle"):
		return _tex_cache["shingle"]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 606
	n.frequency = 0.09
	var rh := 16
	for y in size:
		var row := y / rh
		var y_in := y % rh
		var xoff := (row % 2) * 11
		for x in size:
			var x_gap := ((x + xoff) % 22) < 2
			var v := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var shade := 0.55 + v * 0.5
			if y_in > rh - 4:
				shade *= 0.45
			if x_gap:
				shade *= 0.6
			img.set_pixel(x, y, Color(shade, shade, shade * 1.06, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["shingle"] = tex
	return tex


static func fence_texture() -> Texture2D:
	if _tex_cache.has("fence"):
		return _tex_cache["fence"]
	var w := 256
	var h := 128
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var bar := Color(0.9, 0.9, 0.9, 1.0)  # white alpha shape: material colour tints it
	for x in w:
		var in_bar := (x % 18) < 4
		if not in_bar:
			continue
		for y in h:
			# Spear tip: taper the top 14 px of each bar.
			var tip := 14 + int((float(x % 18) / 4.0) * 10.0)
			if y < tip and (float(x % 18) < 1.0 or float(x % 18) > 3.0):
				continue
			img.set_pixel(x, y, bar)
	# Horizontal rails.
	for y in [26, 28, 29, 30, 98, 100, 101, 102]:
		for x in w:
			img.set_pixel(x, y, bar)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["fence"] = tex
	return tex


static func radial_texture() -> Texture2D:
	if _tex_cache.has("radial"):
		return _tex_cache["radial"]
	var size := 64
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["radial"] = tex
	return tex


static func flash_star_texture() -> Texture2D:
	if _tex_cache.has("flash_star"):
		return _tex_cache["flash_star"]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var v := Vector2(float(x) - c, float(y) - c)
			var d := v.length() / c
			var ang := atan2(v.y, v.x)
			var spikes := pow(absf(cos(ang * 3.0)), 6.0) * 0.7 + pow(absf(cos(ang * 7.0 + 0.4)), 10.0) * 0.5
			var a := clampf(1.0 - d, 0.0, 1.0) * (0.35 + spikes) + clampf(1.0 - d * 4.0, 0.0, 1.0) * 0.8
			img.set_pixel(x, y, Color(1.0, 0.75, 0.4, clampf(a, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache["flash_star"] = tex
	return tex


## Dark splat alpha texture for blood/scorch ground decals (flat disc meshes).
static func splat_texture(seed_value: int, inner: Color) -> Texture2D:
	var key := "splat_%d" % seed_value
	if _tex_cache.has(key):
		return _tex_cache[key]
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.07
	n.fractal_octaves = 3
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / (c * 0.82)
			var v := n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var a := clampf((1.0 - d) * 1.6, 0.0, 1.0) * (0.45 + v * 0.75)
			img.set_pixel(x, y, Color(inner.r, inner.g, inner.b, clampf(a, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex
