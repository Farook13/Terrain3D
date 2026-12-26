extends RefCounted
## Deterministic heightfield for the Ravenwood zombie-hunter map.
##
## This single function is the source of truth for the whole world:
##   * ZombieHunter.gd samples it once per pixel to build the Terrain3D heightmap.
##   * Every prop, zombie, pickup and tree is placed with height_at(), so scenery
##     always sits exactly on the generated terrain even before it exists.
##
## World layout (1024 m x 1024 m, centred on the origin, +X east, +Z south):
##   * Ravenwood town ......... flattened basin around the crossroads (0, 0)
##   * Main Street ............ east-west road along z = 0
##   * Church Road ............ north-south road along x = 0
##   * Old Church ............. plateau at (0, -132)
##   * Graveyard .............. wooded mound at (-240, -170)
##   * Safehouse .............. plateau at (-115, 95)
##   * Gas station ............ plateau at (92, 48)
##   * Farm / barn ............ plateau at (255, -225)
##   * Pond ................... depression at (-320, 125), water plane at y = -1.4
##   * Quarry ................. pit at (295, 275)
##   * Mountain rim ........... raised ring beyond ~320 m, enclosing the valley

const WORLD_SIZE := 1024.0
const HALF := 512.0
const SEED := 1337

const CEMETERY_CENTER := Vector2(-240.0, -170.0)
const CHURCH_CENTER := Vector2(0.0, -132.0)
const SAFEHOUSE_CENTER := Vector2(-115.0, 95.0)
const GAS_CENTER := Vector2(92.0, 48.0)
const BARN_CENTER := Vector2(255.0, -225.0)
const POND_CENTER := Vector2(-320.0, 125.0)
const QUARRY_CENTER := Vector2(295.0, 275.0)
const WATER_Y := -1.4

static var _noise_hill: FastNoiseLite = null
static var _noise_detail: FastNoiseLite = null
static var _noise_ridge: FastNoiseLite = null


static func _ensure_noises() -> void:
	if _noise_hill != null:
		return
	_noise_hill = FastNoiseLite.new()
	_noise_hill.seed = SEED
	_noise_hill.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_hill.frequency = 0.0045
	_noise_hill.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise_hill.fractal_octaves = 5
	_noise_hill.fractal_lacunarity = 2.0
	_noise_hill.fractal_gain = 0.5

	_noise_detail = FastNoiseLite.new()
	_noise_detail.seed = SEED + 17
	_noise_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_detail.frequency = 0.045
	_noise_detail.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise_detail.fractal_octaves = 3

	_noise_ridge = FastNoiseLite.new()
	_noise_ridge.seed = SEED + 43
	_noise_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_ridge.frequency = 0.008
	_noise_ridge.fractal_octaves = 4


## Smoothstep with explicit edges (avoids argument-order confusion).
static func sstep(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _apply_plateau(h: float, x: float, z: float, center: Vector2, r_in: float, r_out: float, target: float) -> float:
	var d := Vector2(x, z).distance_to(center)
	var t := 1.0 - sstep(r_in, r_out, d)
	return lerpf(h, target, t)


## Gentle "designed ground" height used for town plots and road profiles:
## small rolling noise, then the flat plateaus stamped on top.
static func design_height(x: float, z: float) -> float:
	_ensure_noises()
	var h := _noise_hill.get_noise_2d(x, z) * 2.2 + _noise_detail.get_noise_2d(x, z) * 0.35
	h = _apply_plateau(h, x, z, CHURCH_CENTER, 34.0, 72.0, 1.2)
	h = _apply_plateau(h, x, z, SAFEHOUSE_CENTER, 38.0, 78.0, 1.6)
	h = _apply_plateau(h, x, z, BARN_CENTER, 40.0, 82.0, 2.2)
	h = _apply_plateau(h, x, z, GAS_CENTER, 30.0, 62.0, 0.8)
	h = _apply_plateau(h, x, z, CEMETERY_CENTER, 44.0, 88.0, 6.5)
	h = _apply_plateau(h, x, z, POND_CENTER, 34.0, 72.0, -3.2)
	h = _apply_plateau(h, x, z, QUARRY_CENTER, 40.0, 88.0, -11.0)
	return h


## Full terrain height (hills + mountain rim + town basin + roads) at a world XZ.
static func height_at(x: float, z: float) -> float:
	_ensure_noises()
	var p := Vector2(x, z)
	var d_center := p.length()

	# Wild land: rolling hills with a little ground detail.
	var h := _noise_hill.get_noise_2d(x, z) * 13.0 + _noise_detail.get_noise_2d(x, z) * 0.7

	# Mountain rim enclosing the valley (ridged noise for craggy peaks).
	var rim_t := sstep(300.0, 495.0, d_center)
	if rim_t > 0.001:
		var ridge := 1.0 - absf(_noise_ridge.get_noise_2d(x, z))
		h += rim_t * rim_t * (24.0 + ridge * ridge * 34.0)

	# Town basin: calm the hills down towards the crossroads.
	var town_t := 1.0 - sstep(140.0, 235.0, d_center)
	if town_t > 0.001:
		var gentle := _noise_hill.get_noise_2d(x, z) * 2.2 + _noise_detail.get_noise_2d(x, z) * 0.35
		h = lerpf(h, gentle, town_t * 0.92)

	# Plots: church, safehouse, barn, gas station, cemetery mound, pond, quarry pit.
	h = _apply_plateau(h, x, z, CHURCH_CENTER, 34.0, 72.0, 1.2)
	h = _apply_plateau(h, x, z, SAFEHOUSE_CENTER, 38.0, 78.0, 1.6)
	h = _apply_plateau(h, x, z, BARN_CENTER, 40.0, 82.0, 2.2)
	h = _apply_plateau(h, x, z, GAS_CENTER, 30.0, 62.0, 0.8)
	h = _apply_plateau(h, x, z, CEMETERY_CENTER, 44.0, 88.0, 6.5 + _noise_detail.get_noise_2d(x, z) * 0.4)
	h = _apply_plateau(h, x, z, POND_CENTER, 34.0, 72.0, -3.2 + _noise_detail.get_noise_2d(x, z) * 0.25)
	h = _apply_plateau(h, x, z, QUARRY_CENTER, 40.0, 88.0, -11.0 + _noise_detail.get_noise_2d(x, z) * 0.6)

	# Roads last (they must win everywhere they pass): flatten to the design
	# profile sampled on each road's centreline so plots and roads agree.
	var main_mask := (1.0 - sstep(5.5, 12.0, absf(z))) * (1.0 - sstep(430.0, 500.0, absf(x)))
	if main_mask > 0.001:
		h = lerpf(h, design_height(x, 0.0), main_mask * 0.97)
	var church_mask := (1.0 - sstep(5.5, 12.0, absf(x))) * sstep(-352.0, -340.0, z) * (1.0 - sstep(262.0, 278.0, z))
	if church_mask > 0.001:
		var road_target := design_height(0.0, z)
		# Where the roads cross, average both profiles so the junction is smooth.
		if main_mask > 0.001:
			road_target = lerpf(design_height(x, 0.0), road_target, church_mask / maxf(main_mask + church_mask, 0.001))
		h = lerpf(h, road_target, church_mask * 0.97)

	return h


static func ground_pos(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


## 0 = flat, 1 = cliff. Used to reject scatter (trees/grass) on steep slopes.
static func slope_at(x: float, z: float) -> float:
	var e := 2.0
	var hx := height_at(x + e, z) - height_at(x - e, z)
	var hz := height_at(x, z + e) - height_at(x, z - e)
	return clampf(Vector2(hx, hz).length() / (2.0 * e), 0.0, 1.0)


## True when (x, z) lies on the paved roads (used for scatter rejection + painting).
static func on_road(x: float, z: float, half_width := 5.6) -> bool:
	if absf(z) <= half_width and absf(x) <= 432.0:
		return true
	if absf(x) <= half_width and z >= -344.0 and z <= 268.0:
		return true
	return false
