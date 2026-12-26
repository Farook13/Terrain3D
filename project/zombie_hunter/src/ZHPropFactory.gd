extends RefCounted
## Procedural prop builders for Ravenwood.
##
## Every builder returns a Node3D rooted at ground level (y = 0 at the terrain,
## front of the prop facing +Z) with one shared StaticBody3D for collision.
## Props are assembled from optimised primitive meshes (cached by size) using
## the shared ZHMaterials palette, so a whole town costs a few hundred draw
## calls rather than needing imported models. Swap any builder's internals for
## a real .glb/.tscn later without touching placement code in ZombieHunter.gd.
##
## Lights that should flicker are added to the "dyn_lights" group with meta:
##   base_energy (float), mode ("steady" | "fire" | "faulty" | "pulse"), phase
## Flame cones go to group "flames" with meta: phase, base_scale.
## ZombieHunter.gd ticks both groups every frame.

const ZHM := preload("res://zombie_hunter/src/ZHMaterials.gd")

static var _box_meshes: Dictionary = {}
static var _cyl_meshes: Dictionary = {}
static var _box_shapes: Dictionary = {}
static var _cyl_shapes: Dictionary = {}
static var _unit_sphere: SphereMesh = null
static var _unit_taper: CylinderMesh = null
static var _fence_plane: PlaneMesh = null
static var _prism_cache: Dictionary = {}


static func _box_mesh(size: Vector3) -> BoxMesh:
	var key := str(size.snappedf(0.01))
	if _box_meshes.has(key):
		return _box_meshes[key]
	var m := BoxMesh.new()
	m.size = size
	_box_meshes[key] = m
	return m


static func _cyl_mesh(r_top: float, r_bottom: float, h: float, segments: int) -> CylinderMesh:
	var key := "%0.2f|%0.2f|%0.2f|%d" % [r_top, r_bottom, h, segments]
	if _cyl_meshes.has(key):
		return _cyl_meshes[key]
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bottom
	m.height = h
	m.radial_segments = segments
	m.rings = 1
	_cyl_meshes[key] = m
	return m


static func _box_shape(size: Vector3) -> BoxShape3D:
	var key := str(size.snappedf(0.01))
	if _box_shapes.has(key):
		return _box_shapes[key]
	var s := BoxShape3D.new()
	s.size = size
	_box_shapes[key] = s
	return s


static func _cyl_shape(r: float, h: float) -> CylinderShape3D:
	var key := "%0.2f|%0.2f" % [r, h]
	if _cyl_shapes.has(key):
		return _cyl_shapes[key]
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	_cyl_shapes[key] = s
	return s


static func _sphere() -> SphereMesh:
	if _unit_sphere == null:
		_unit_sphere = SphereMesh.new()
		_unit_sphere.radius = 0.5
		_unit_sphere.height = 1.0
		_unit_sphere.radial_segments = 10
		_unit_sphere.rings = 6
	return _unit_sphere


static func _taper() -> CylinderMesh:
	if _unit_taper == null:
		_unit_taper = CylinderMesh.new()
		_unit_taper.top_radius = 0.35
		_unit_taper.bottom_radius = 1.0
		_unit_taper.height = 1.0
		_unit_taper.radial_segments = 7
		_unit_taper.rings = 1
	return _unit_taper


static func _tri3(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	for v in [a, b, c]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x + v.z, v.y + v.z) * 0.22)
		st.add_vertex(v)


## Gable prism with ridge along Z (rotate the node for a ridge along X).
## Manual normals + a double-sided material override make winding irrelevant.
static func _prism_mesh(w: float, h: float, d: float) -> ArrayMesh:
	var key := "%0.2f|%0.2f|%0.2f" % [w, h, d]
	if _prism_cache.has(key):
		return _prism_cache[key]
	var A := Vector3(-w * 0.5, 0, -d * 0.5)
	var B := Vector3(w * 0.5, 0, -d * 0.5)
	var C := Vector3(0, h, -d * 0.5)
	var D := Vector3(-w * 0.5, 0, d * 0.5)
	var E := Vector3(w * 0.5, 0, d * 0.5)
	var F := Vector3(0, h, d * 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_front := Vector3(0, 0, 1)
	var n_back := Vector3(0, 0, -1)
	var n_left := Vector3(-h, w * 0.5, 0).normalized()
	var n_right := Vector3(h, w * 0.5, 0).normalized()
	var n_bottom := Vector3(0, -1, 0)
	_tri3(st, D, E, F, n_front)
	_tri3(st, B, A, C, n_back)
	_tri3(st, A, F, C, n_left)
	_tri3(st, A, D, F, n_left)
	_tri3(st, B, C, F, n_right)
	_tri3(st, B, F, E, n_right)
	_tri3(st, A, B, E, n_bottom)
	_tri3(st, A, E, D, n_bottom)
	var mesh := st.commit()
	_prism_cache[key] = mesh
	return mesh


static func register_light(light: Light3D, mode: String, phase := 0.0) -> void:
	light.set_meta("base_energy", light.light_energy)
	light.set_meta("mode", mode)
	light.set_meta("phase", phase)
	light.add_to_group("dyn_lights")


class Builder:
	extends RefCounted
	var root: Node3D
	var body: StaticBody3D = null
	var _ds_mats: Dictionary = {}

	func _init(p_root: Node3D, with_collision := true) -> void:
		root = p_root
		if with_collision:
			body = StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			root.add_child(body)

	func _xform_to_root(parent: Node, local: Transform3D) -> Transform3D:
		var xf := local
		var node: Node = parent
		while node != null and node != root:
			if node is Node3D:
				xf = (node as Node3D).transform * xf
			node = node.get_parent()
		return xf

	func _add_collision(parent: Node, shape: Shape3D, local: Transform3D) -> void:
		if body == null:
			return
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = _xform_to_root(parent, local)
		body.add_child(cs)

	func box(size: Vector3, pos: Vector3, material: Material, rot := Vector3.ZERO, collide := true, parent: Node = null) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = ZHPropFactory._box_mesh(size)
		mi.material_override = material
		var xf := Transform3D(Basis.from_euler(rot), pos)
		mi.transform = xf
		var p: Node = parent if parent != null else root
		p.add_child(mi)
		if collide:
			_add_collision(p, ZHPropFactory._box_shape(size), xf)
		return mi

	func collide_box(size: Vector3, pos: Vector3, rot := Vector3.ZERO, parent: Node = null) -> void:
		var p: Node = parent if parent != null else root
		_add_collision(p, ZHPropFactory._box_shape(size), Transform3D(Basis.from_euler(rot), pos))

	func cyl(r_top: float, r_bottom: float, h: float, pos: Vector3, material: Material, rot := Vector3.ZERO, collide := true, segments := 10, parent: Node = null) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = ZHPropFactory._cyl_mesh(r_top, r_bottom, h, segments)
		mi.material_override = material
		var xf := Transform3D(Basis.from_euler(rot), pos)
		mi.transform = xf
		var p: Node = parent if parent != null else root
		p.add_child(mi)
		if collide:
			_add_collision(p, ZHPropFactory._cyl_shape(maxf(r_top, r_bottom), h), xf)
		return mi

	func sphere(pos: Vector3, scl: Vector3, material: Material, rot := Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = ZHPropFactory._sphere()
		mi.material_override = material
		mi.transform = Transform3D(Basis.from_euler(rot).scaled(scl), pos)
		var p: Node = parent if parent != null else root
		p.add_child(mi)
		return mi

	## Tapered limb/beam between two points (branches, legs, cables, braces).
	func beam(a: Vector3, b: Vector3, r_base: float, material: Material, collide := false, parent: Node = null) -> MeshInstance3D:
		var dir := b - a
		var len := dir.length()
		if len < 0.001:
			len = 0.001
		var basis := Basis(Quaternion(Vector3.UP, dir / len)).scaled(Vector3(r_base, len, r_base))
		var mi := MeshInstance3D.new()
		mi.mesh = ZHPropFactory._taper()
		mi.material_override = material
		var xf := Transform3D(basis, (a + b) * 0.5)
		mi.transform = xf
		var p: Node = parent if parent != null else root
		p.add_child(mi)
		if collide:
			var sh := CylinderShape3D.new()
			sh.radius = r_base
			sh.height = len
			_add_collision(p, sh, xf)
		return mi

	func gable(w: float, h: float, d: float, pos: Vector3, material: Material, rot := Vector3.ZERO, collide := false) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = ZHPropFactory._prism_mesh(w, h, d)
		var mid := _ds_mats.get(material.get_instance_id())
		if mid == null:
			mid = (material as StandardMaterial3D).duplicate()
			(mid as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
			_ds_mats[material.get_instance_id()] = mid
		mi.material_override = mid
		mi.transform = Transform3D(Basis.from_euler(rot), pos)
		root.add_child(mi)
		return mi

	## Gable roof: two sloped panels + inset gable-end triangles.
	## span = building width across the slopes, length = along the ridge.
	## ridge_along_x: ridge runs along X (slopes face +/-Z); else along Z.
	func pitched_roof(span: float, roof_h: float, length: float, y_base: float, mat_roof: Material, mat_gable: Material, ridge_along_x := true, center := Vector3.ZERO) -> void:
		var half_span := span * 0.5 + 0.55
		var slope_len := sqrt(half_span * half_span + roof_h * roof_h)
		var pitch := atan2(roof_h, half_span)
		var overhang_y := y_base + roof_h * 0.5 - 0.06
		if ridge_along_x:
			box(Vector3(length + 1.2, 0.12, slope_len), center + Vector3(0, overhang_y, half_span * 0.5), mat_roof, Vector3(pitch, 0, 0), false)
			box(Vector3(length + 1.2, 0.12, slope_len), center + Vector3(0, overhang_y, -half_span * 0.5), mat_roof, Vector3(-pitch, 0, 0), false)
			gable(span + 0.1, roof_h - 0.04, length - 0.1, center + Vector3(0, y_base, 0), mat_gable, Vector3(0, PI * 0.5, 0))
			box(Vector3(length + 1.25, 0.14, 0.2), center + Vector3(0, y_base + roof_h + 0.02, 0), ZHM.mat("wood_dark"), Vector3.ZERO, false)
		else:
			box(Vector3(slope_len, 0.12, length + 1.2), center + Vector3(half_span * 0.5, overhang_y, 0), mat_roof, Vector3(0, 0, -pitch), false)
			box(Vector3(slope_len, 0.12, length + 1.2), center + Vector3(-half_span * 0.5, overhang_y, 0), mat_roof, Vector3(0, 0, pitch), false)
			gable(span + 0.1, roof_h - 0.04, length - 0.1, center + Vector3(0, y_base, 0), mat_gable, Vector3.ZERO)
			box(Vector3(0.2, 0.14, length + 1.25), center + Vector3(0, y_base + roof_h + 0.02, 0), ZHM.mat("wood_dark"), Vector3.ZERO, false)

	func pivot(pos: Vector3, rot := Vector3.ZERO, parent: Node = null) -> Node3D:
		var n := Node3D.new()
		n.transform = Transform3D(Basis.from_euler(rot), pos)
		var p: Node = parent if parent != null else root
		p.add_child(n)
		return n

	## Wall in a pivot's local XY plane (pivot +Z = outward), with rectangular
	## openings punched through. Openings are Rect2(x0, y_bottom, w, h) where
	## x is measured from the wall centre. Returns nothing; dress openings via
	## window_dressing() using the same Rect2 values.
	func wall(pivot_node: Node3D, length: float, height: float, thick: float, openings: Array, material: Material) -> void:
		var cursor := -length * 0.5
		var sorted := openings.duplicate()
		sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
		for r_v in sorted:
			var r: Rect2 = r_v
			var x0 := r.position.x
			var y0 := r.position.y
			var x1 := r.position.x + r.size.x
			var y1 := r.position.y + r.size.y
			if x0 > cursor + 0.01:
				_panel(pivot_node, cursor, x0, 0.0, height, thick, material)
			if y0 > 0.01:
				_panel(pivot_node, x0, x1, 0.0, y0, thick, material)
			if y1 < height - 0.01:
				_panel(pivot_node, x0, x1, y1, height, thick, material)
			cursor = x1
		if cursor < length * 0.5 - 0.01:
			_panel(pivot_node, cursor, length * 0.5, 0.0, height, thick, material)

	func _panel(parent: Node, x0: float, x1: float, y0: float, y1: float, thick: float, material: Material) -> void:
		var size := Vector3(x1 - x0, y1 - y0, thick)
		var pos := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0)
		box(size, pos, material, Vector3.ZERO, true, parent)

	## Glass / boards / frame for a wall opening previously punched with wall().
	## style: "glass", "boarded", "dark", "lit", "church"
	func window_dressing(pivot_node: Node3D, r: Rect2, style: String, rng: RandomNumberGenerator) -> void:
		var cx := r.position.x + r.size.x * 0.5
		var cy := r.position.y + r.size.y * 0.5
		var frame_mat: Material = ZHM.mat("wood_dark")
		var glass_mat: Material = ZHM.mat("glass_dark")
		if style == "lit":
			glass_mat = ZHM.mat("window_warm")
		elif style == "church":
			glass_mat = ZHM.mat("window_church")
		if style != "dark":
			box(Vector3(r.size.x, r.size.y, 0.04), Vector3(cx, cy, 0.0), glass_mat, Vector3.ZERO, false, pivot_node)
		# Frame trim.
		box(Vector3(r.size.x + 0.16, 0.09, 0.10), Vector3(cx, r.position.y + r.size.y + 0.02, 0.10), frame_mat, Vector3.ZERO, false, pivot_node)
		box(Vector3(r.size.x + 0.16, 0.09, 0.10), Vector3(cx, r.position.y - 0.02, 0.10), frame_mat, Vector3.ZERO, false, pivot_node)
		box(Vector3(0.09, r.size.y, 0.10), Vector3(r.position.x - 0.02, cy, 0.10), frame_mat, Vector3.ZERO, false, pivot_node)
		box(Vector3(0.09, r.size.y, 0.10), Vector3(r.position.x + r.size.x + 0.02, cy, 0.10), frame_mat, Vector3.ZERO, false, pivot_node)
		# Mullion cross.
		box(Vector3(0.05, r.size.y, 0.06), Vector3(cx, cy, 0.04), frame_mat, Vector3.ZERO, false, pivot_node)
		if style == "boarded":
			var board_mat: Material = ZHM.mat("wood_plank")
			for i in 3:
				var by := r.position.y + r.size.y * (0.22 + 0.28 * float(i))
				var tilt := rng.randf_range(-0.10, 0.10)
				box(Vector3(r.size.x + 0.45, 0.22, 0.05), Vector3(cx + rng.randf_range(-0.05, 0.05), by, 0.20), board_mat, Vector3(0, 0, tilt), false, pivot_node)
			var diag := rng.randf_range(0.5, 0.8) * (1.0 if rng.randf() < 0.5 else -1.0)
			box(Vector3(r.size.x + 0.4, 0.2, 0.05), Vector3(cx, cy, 0.24), board_mat, Vector3(0, 0, diag), false, pivot_node)


static func make_label(text: String, pos: Vector3, pixel_size := 0.01, color := Color(0.9, 0.87, 0.78), parent: Node = null, font_size := 64) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = pixel_size
	l.modulate = color
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.position = pos
	if parent != null:
		parent.add_child(l)
	return l


# ------------------------------------------------------------------ buildings

static func _window_style(rng: RandomNumberGenerator, burnt: bool, boarded: bool) -> String:
	if burnt:
		return "dark"
	if boarded or rng.randf() < 0.30:
		return "boarded"
	if rng.randf() < 0.06:
		return "lit"
	if rng.randf() < 0.18:
		return "dark"
	return "glass"


static func make_house(rng: RandomNumberGenerator, burnt := false, boarded := false) -> Node3D:
	var root := Node3D.new()
	root.name = "House"
	var b := Builder.new(root)
	var w := rng.randf_range(8.0, 11.0)
	var d := rng.randf_range(7.0, 9.5)
	var tall := rng.randf() < 0.35
	var h := rng.randf_range(3.1, 3.9) + (2.3 if tall else 0.0)
	var roof_h := rng.randf_range(1.9, 2.9)
	var wall_mat: Material
	var pick := rng.randf()
	if burnt:
		wall_mat = ZHM.tinted("brick_dark", Color(0.45, 0.42, 0.40))
	elif pick < 0.45:
		wall_mat = ZHM.mat("brick")
	elif pick < 0.8:
		wall_mat = ZHM.tinted("wood_plank", Color(0.85, 0.78, 0.68))
	else:
		wall_mat = ZHM.tinted("concrete", Color(0.72, 0.68, 0.58))
	var roof_mat: Material = ZHM.tinted("roof_shingle", Color(0.8, 0.8, 0.85)) if rng.randf() < 0.6 else ZHM.mat("roof_rust")
	var thick := 0.28
	var base_y := 0.12

	var door_x := -w * 0.25
	var door := Rect2(door_x - 0.55, 0.0, 1.1, 2.15)
	var front_wins: Array = [door, Rect2(w * 0.16, 1.25, 1.35, 1.4)]
	var back_wins: Array = [Rect2(-w * 0.30, 1.25, 1.3, 1.4), Rect2(w * 0.20, 1.25, 1.2, 1.4)]
	var side_wins: Array = [Rect2(-0.65, 1.25, 1.3, 1.4)]
	if tall:
		front_wins.append(Rect2(-w * 0.36, h - 2.15, 1.1, 1.25))
		front_wins.append(Rect2(w * 0.16, h - 2.15, 1.35, 1.25))
		back_wins.append(Rect2(-w * 0.30, h - 2.15, 1.3, 1.25))
		back_wins.append(Rect2(w * 0.20, h - 2.15, 1.2, 1.25))
		side_wins.append(Rect2(-0.6, h - 2.15, 1.2, 1.25))

	var front_p := b.pivot(Vector3(0, base_y, d * 0.5))
	var back_p := b.pivot(Vector3(0, base_y, -d * 0.5), Vector3(0, PI, 0))
	var left_p := b.pivot(Vector3(-w * 0.5, base_y, 0), Vector3(0, -PI * 0.5, 0))
	var right_p := b.pivot(Vector3(w * 0.5, base_y, 0), Vector3(0, PI * 0.5, 0))
	b.wall(front_p, w, h, thick, front_wins, wall_mat)
	b.wall(back_p, w, h, thick, back_wins, wall_mat)
	b.wall(left_p, d, h, thick, side_wins, wall_mat)
	b.wall(right_p, d, h, thick, side_wins.duplicate(), wall_mat)
	for r_v in front_wins:
		var r: Rect2 = r_v
		if r == door:
			continue
		b.window_dressing(front_p, r, _window_style(rng, burnt, boarded), rng)
	for r_v in back_wins:
		b.window_dressing(back_p, r_v, _window_style(rng, burnt, boarded), rng)
	for r_v in side_wins:
		b.window_dressing(left_p, r_v, _window_style(rng, burnt, boarded), rng)
		b.window_dressing(right_p, r_v, _window_style(rng, burnt, boarded), rng)

	# Foundation skirt (sinks into sloped ground), floor, corner posts.
	var found_mat: Material = ZHM.tinted("stone", Color(0.75, 0.74, 0.72)) if not burnt else ZHM.mat("concrete_dark")
	b.box(Vector3(w + 0.2, 1.0, d + 0.2), Vector3(0, -0.38, 0), found_mat, Vector3.ZERO, false)
	b.box(Vector3(w - 0.1, 0.12, d - 0.1), Vector3(0, 0.03, 0), ZHM.mat("wood_dark") if not burnt else ZHM.mat("wood_burnt"), Vector3.ZERO, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.box(Vector3(0.20, h, 0.20), Vector3(sx * (w * 0.5 - 0.02), base_y + h * 0.5, sz * (d * 0.5 - 0.02)), ZHM.mat("wood_dark"), Vector3.ZERO, false)

	# Roof.
	if burnt:
		var burnt_mat: Material = ZHM.mat("wood_burnt")
		for i in 5:
			var rx := -w * 0.35 + float(i) * w * 0.175
			var sag := rng.randf_range(0.4, 1.0)
			b.beam(Vector3(rx, base_y + h, d * 0.42), Vector3(rx + rng.randf_range(-0.3, 0.3), base_y + h + roof_h * 0.45 - sag, rng.randf_range(-0.6, 0.4)), 0.075, burnt_mat)
			b.beam(Vector3(rx, base_y + h, -d * 0.42), Vector3(rx, base_y + h + roof_h * 0.3 - sag, rng.randf_range(-0.4, 0.6)), 0.075, burnt_mat)
		b.cyl(w * 0.28, w * 0.34, 0.07, Vector3(rng.randf_range(-1.0, 1.0), 0.12, rng.randf_range(-1.0, 1.0)), ZHM.mat("concrete_dark"), Vector3.ZERO, false, 10)
	else:
		b.pitched_roof(d, roof_h, w, base_y + h, roof_mat, wall_mat, true)
	b.box(Vector3(0.55, roof_h + 0.9, 0.55), Vector3(w * 0.28, base_y + h + roof_h * 0.35, 0), ZHM.mat("brick_dark"))
	b.box(Vector3(0.75, 0.14, 0.75), Vector3(w * 0.28, base_y + h + roof_h * 0.35 + (roof_h + 0.9) * 0.5 + 0.05, 0), ZHM.mat("concrete"), Vector3.ZERO, false)

	# Door + steps + optional porch.
	var door_cx := door_x
	if burnt and rng.randf() < 0.6:
		b.box(Vector3(1.05, 2.05, 0.06), Vector3(door_cx - 0.9, 0.95, d * 0.5 + 0.42), ZHM.mat("wood_burnt"), Vector3(0, 0.3, 0.16), false)
	else:
		var ajar := rng.randf_range(-1.15, -0.05) if not boarded else 0.0
		var hinge := b.pivot(Vector3(door_x - 0.55, base_y, d * 0.5 - 0.05), Vector3(0, ajar, 0))
		b.box(Vector3(1.08, 2.08, 0.07), Vector3(0.55, 1.05, 0), ZHM.mat("wood_dark") if not burnt else ZHM.mat("wood_burnt"), Vector3.ZERO, true, hinge)
		b.sphere(Vector3(0.95, 1.02, 0.10), Vector3(0.07, 0.07, 0.07), ZHM.mat("metal_grey"), Vector3.ZERO, hinge)
		if boarded:
			for i in 2:
				b.box(Vector3(1.8, 0.24, 0.05), Vector3(door_cx, base_y + 0.65 + float(i) * 0.85, d * 0.5 + 0.22), ZHM.mat("wood_plank"), Vector3(0, 0, rng.randf_range(-0.05, 0.05)), false)
	b.box(Vector3(1.5, 0.14, 0.5), Vector3(door_cx, 0.05, d * 0.5 + 0.35), ZHM.mat("stone"), Vector3.ZERO, false)
	if not burnt and rng.randf() < 0.55:
		b.box(Vector3(2.7, 0.12, 1.5), Vector3(door_cx, 0.06, d * 0.5 + 0.85), ZHM.mat("wood_plank"), Vector3.ZERO, false)
		for px in [-1.15, 1.15]:
			b.cyl(0.055, 0.065, 2.35, Vector3(door_cx + px, 1.2, d * 0.5 + 1.45), ZHM.mat("wood_dark"))
		b.box(Vector3(2.95, 0.09, 1.75), Vector3(door_cx, 2.5, d * 0.5 + 0.85), roof_mat, Vector3(0.34, 0, 0), false)

	# Interior dressing.
	if burnt:
		for i in 4:
			var p0 := Vector3(rng.randf_range(-w * 0.3, w * 0.3), 0.25, rng.randf_range(-d * 0.3, d * 0.3))
			var p1 := p0 + Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(0.05, 0.5), rng.randf_range(-1.6, 1.6))
			b.beam(p0, p1, 0.06, ZHM.mat("wood_burnt"))
	else:
		# Table with cans + bottle.
		var tp := Vector3(w * 0.14, 0, 0.2)
		b.box(Vector3(1.8, 0.07, 0.95), tp + Vector3(0, 0.74, 0), ZHM.mat("wood_plank"))
		for lx in [-0.8, 0.8]:
			for lz in [-0.38, 0.38]:
				b.box(Vector3(0.07, 0.74, 0.07), tp + Vector3(lx, 0.37, lz), ZHM.mat("wood_dark"), Vector3.ZERO, false)
		for i in 3:
			b.cyl(0.045, 0.045, 0.12, tp + Vector3(-0.5 + float(i) * 0.45, 0.84, rng.randf_range(-0.25, 0.25)), ZHM.mat("metal_grey"), Vector3.ZERO, false, 8)
		b.cyl(0.04, 0.055, 0.3, tp + Vector3(0.62, 0.93, -0.2), ZHM.tinted("glass_dark", Color(0.4, 0.8, 0.5)), Vector3.ZERO, false, 8)
		# Chairs (one tipped over).
		for ci in 2:
			var ch_pos := tp + Vector3(-0.4 + float(ci) * 1.1, 0, 0.85)
			var ch_rot := Vector3.ZERO if ci == 0 else Vector3(0, 0.4, 1.35)
			var ch_y := 0.0 if ci == 0 else 0.28
			b.box(Vector3(0.45, 0.06, 0.45), ch_pos + Vector3(0, 0.45 + ch_y, 0), ZHM.mat("wood_plank"), ch_rot, ci == 0)
			b.box(Vector3(0.45, 0.55, 0.06), ch_pos + Vector3(0, 0.78 + ch_y, 0.22), ZHM.mat("wood_plank"), ch_rot, false)
		# Wardrobe / shelves / bed / rug.
		b.box(Vector3(1.5, 2.0, 0.55), Vector3(-w * 0.28, 1.05, -d * 0.5 + 0.42), ZHM.mat("wood_dark"))
		b.box(Vector3(1.0, 0.32, 2.05), Vector3(w * 0.30, 0.28, -d * 0.22), ZHM.mat("wood_dark"))
		b.box(Vector3(0.95, 0.20, 1.95), Vector3(w * 0.30, 0.52, -d * 0.22), ZHM.tinted("cloth_tarp", Color(1.7, 1.6, 1.45)), Vector3.ZERO, false)
		b.box(Vector3(0.55, 0.13, 0.35), Vector3(w * 0.30, 0.66, -d * 0.22 - 0.65), ZHM.tinted("medkit_white", Color(0.8, 0.78, 0.72)), Vector3.ZERO, false)
		b.box(Vector3(2.3, 0.025, 1.6), Vector3(0, 0.10, 0.4), ZHM.tinted("cloth_tarp", Color(1.25, 0.42, 0.40)), Vector3.ZERO, false)
	return root


static func make_church(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Church"
	var b := Builder.new(root)
	var stone: Material = ZHM.tinted("stone", Color(0.92, 0.90, 0.86))
	var w := 11.0
	var d := 20.0
	var h := 8.2
	var nave_cz := -1.0
	var thick := 0.45

	var side_wins: Array = [Rect2(-6.8, 2.1, 1.5, 4.4), Rect2(-0.75, 2.1, 1.5, 4.4), Rect2(5.3, 2.1, 1.5, 4.4)]
	var left_p := b.pivot(Vector3(-w * 0.5, 0.10, nave_cz), Vector3(0, -PI * 0.5, 0))
	var right_p := b.pivot(Vector3(w * 0.5, 0.10, nave_cz), Vector3(0, PI * 0.5, 0))
	var back_p := b.pivot(Vector3(0, 0.10, nave_cz - d * 0.5), Vector3(0, PI, 0))
	b.wall(left_p, d, h, thick, side_wins, stone)
	b.wall(right_p, d, h, thick, side_wins.duplicate(), stone)
	b.wall(back_p, w, h, thick, [Rect2(-0.75, 2.1, 1.5, 4.4)], stone)
	for i in side_wins.size():
		var style := "church" if i < 2 else "dark"
		b.window_dressing(left_p, side_wins[i], style, rng)
		b.window_dressing(right_p, side_wins[i], "church" if i != 1 else "dark", rng)
	b.window_dressing(back_p, Rect2(-0.75, 2.1, 1.5, 4.4), "church", rng)

	# Tower attached to the nave front.
	var tw := 4.6
	var th := 15.5
	var tower_cz := nave_cz + d * 0.5 + 1.6
	var door := Rect2(-1.05, 0.0, 2.1, 3.5)
	var rose := Rect2(-1.15, 8.4, 2.3, 2.3)
	var belfry := Rect2(-0.95, 12.3, 1.9, 2.2)
	var tf_p := b.pivot(Vector3(0, 0.10, tower_cz + tw * 0.5), Vector3.ZERO)
	var tb_p := b.pivot(Vector3(0, 0.10, tower_cz - tw * 0.5), Vector3(0, PI, 0))
	var tl_p := b.pivot(Vector3(-tw * 0.5, 0.10, tower_cz), Vector3(0, -PI * 0.5, 0))
	var tr_p := b.pivot(Vector3(tw * 0.5, 0.10, tower_cz), Vector3(0, PI * 0.5, 0))
	var slit := Rect2(-0.3, 5.2, 0.6, 1.9)
	var slit2 := Rect2(-0.3, 10.2, 0.6, 1.6)
	b.wall(tf_p, tw, th, 0.5, [door, rose, belfry], stone)
	b.wall(tb_p, tw, th, 0.5, [Rect2(-0.5, 6.0, 1.0, 2.2)], stone)
	b.wall(tl_p, tw, th, 0.5, [slit, slit2], stone)
	b.wall(tr_p, tw, th, 0.5, [slit.duplicate(), slit2.duplicate()], stone)
	b.window_dressing(tf_p, rose, "church", rng)
	b.window_dressing(tf_p, belfry, "dark", rng)
	b.window_dressing(tl_p, slit, "dark", rng)
	b.window_dressing(tr_p, slit, "dark", rng)
	b.window_dressing(tb_p, Rect2(-0.5, 6.0, 1.0, 2.2), "church", rng)

	# Bell silhouetted in the belfry, tower cap, spire, cross.
	b.cyl(0.16, 0.44, 0.72, Vector3(0, 13.4, tower_cz), ZHM.tinted("metal_rust", Color(1.1, 0.95, 0.55)), Vector3.ZERO, false, 10)
	b.box(Vector3(2.6, 0.18, 0.18), Vector3(0, 14.0, tower_cz), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	b.box(Vector3(tw + 0.7, 0.35, tw + 0.7), Vector3(0, th + 0.25, tower_cz), stone)
	b.cyl(0.03, 3.05, 6.6, Vector3(0, th + 0.4 + 3.3, tower_cz), ZHM.tinted("roof_shingle", Color(0.75, 0.82, 1.05)), Vector3(0, PI * 0.25, 0), false, 4)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.cyl(0.02, 0.34, 1.5, Vector3(sx * (tw * 0.5 + 0.1), th + 1.1, tower_cz + sz * (tw * 0.5 + 0.1)), stone, Vector3.ZERO, false, 4)
	var cross_y := th + 0.4 + 6.6 + 0.5
	b.box(Vector3(0.10, 1.35, 0.10), Vector3(0, cross_y, tower_cz), ZHM.mat("brass"), Vector3.ZERO, false)
	b.box(Vector3(0.75, 0.10, 0.10), Vector3(0, cross_y + 0.28, tower_cz), ZHM.mat("brass"), Vector3.ZERO, false)

	# Rose window ring over the door + wide steps.
	var rose_ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.02
	torus.outer_radius = 1.28
	torus.rings = 20
	torus.ring_segments = 8
	rose_ring.mesh = torus
	rose_ring.material_override = stone
	rose_ring.transform = Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0, 0)), Vector3(0, 9.65, tower_cz + tw * 0.5 + 0.26))
	root.add_child(rose_ring)
	for i in 3:
		b.box(Vector3(4.6 - float(i) * 0.8, 0.16, 0.55), Vector3(0, 0.10 + float(i) * 0.17, tower_cz + tw * 0.5 + 0.55 + float(i) * 0.42), stone, Vector3.ZERO, false)

	# Open double door (one leaf swung inside).
	var hinge := b.pivot(Vector3(-1.05, 0.10, tower_cz + tw * 0.5 - 0.08), Vector3(0, -1.85, 0))
	b.box(Vector3(1.02, 3.4, 0.09), Vector3(0.52, 1.72, 0), ZHM.mat("wood_dark"), Vector3.ZERO, true, hinge)
	b.box(Vector3(1.02, 3.4, 0.09), Vector3(0.52, 1.72, 0), ZHM.mat("wood_dark"), Vector3.ZERO, true, b.pivot(Vector3(1.05, 0.10, tower_cz + tw * 0.5 - 0.08), Vector3(0, -0.18, 0)))

	# Nave roof + buttresses.
	b.pitched_roof(w, 4.6, d, 0.10 + h, ZHM.tinted("roof_shingle", Color(0.7, 0.74, 0.85)), stone, false, Vector3(0, 0, nave_cz))
	for bz in [-8.0, -1.0, 6.0]:
		for sx in [-1.0, 1.0]:
			b.box(Vector3(0.75, 6.4, 1.15), Vector3(sx * (w * 0.5 + 0.42), 3.3, nave_cz + bz), stone, Vector3(0, 0, -sx * 0.10))

	# Interior: floor, pews, altar with candles.
	b.box(Vector3(w - 0.2, 0.12, d - 0.2), Vector3(0, 0.04, nave_cz), ZHM.mat("concrete_dark"), Vector3.ZERO, false)
	for row in 7:
		var pz := 5.6 - float(row) * 1.85
		for sx in [-2.75, 2.75]:
			var fallen := row == 4 and sx > 0.0
			var prot := Vector3(0, 0, 1.35) if fallen else Vector3.ZERO
			var py := 0.28 if fallen else 0.0
			b.box(Vector3(3.7, 0.09, 0.44), Vector3(sx, 0.50 + py, pz), ZHM.mat("wood_dark"), prot)
			b.box(Vector3(3.7, 0.52, 0.07), Vector3(sx, 0.78 + py, pz + 0.24), ZHM.mat("wood_dark"), prot)
			b.box(Vector3(0.09, 0.86, 0.46), Vector3(sx - 1.82, 0.45 + py, pz), ZHM.mat("wood_dark"), prot, false)
			b.box(Vector3(0.09, 0.86, 0.46), Vector3(sx + 1.82, 0.45 + py, pz), ZHM.mat("wood_dark"), prot, false)
	b.box(Vector3(5.2, 0.24, 2.1), Vector3(0, 0.16, nave_cz - d * 0.5 + 2.3), stone)
	b.box(Vector3(2.5, 1.05, 0.9), Vector3(0, 0.80, nave_cz - d * 0.5 + 1.7), ZHM.mat("wood_dark"))
	b.box(Vector3(2.6, 0.06, 1.0), Vector3(0, 1.36, nave_cz - d * 0.5 + 1.7), ZHM.tinted("medkit_white", Color(0.72, 0.70, 0.64)), Vector3.ZERO, false)
	b.box(Vector3(0.06, 0.62, 0.06), Vector3(0, 1.70, nave_cz - d * 0.5 + 1.7), ZHM.mat("brass"), Vector3.ZERO, false)
	b.box(Vector3(0.38, 0.06, 0.06), Vector3(0, 1.80, nave_cz - d * 0.5 + 1.7), ZHM.mat("brass"), Vector3.ZERO, false)
	for i in 6:
		var cx := -0.95 + float(i % 3) * 0.95
		var cz := nave_cz - d * 0.5 + 1.35 + float(i / 3) * 0.28
		b.cyl(0.026, 0.026, 0.24, Vector3(cx, 1.51, cz), ZHM.mat("bone"), Vector3.ZERO, false, 6)
		b.sphere(Vector3(cx, 1.68, cz), Vector3(0.045, 0.075, 0.045), ZHM.mat("fire_coal"), Vector3.ZERO)
	var candle_light := OmniLight3D.new()
	candle_light.light_color = Color(1.0, 0.62, 0.30)
	candle_light.light_energy = 1.25
	candle_light.omni_range = 11.0
	candle_light.position = Vector3(0, 2.3, nave_cz - d * 0.5 + 2.2)
	root.add_child(candle_light)
	register_light(candle_light, "fire")
	return root


static func make_barn(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Barn"
	var b := Builder.new(root)
	var wall_mat: Material = ZHM.tinted("wood_plank", Color(0.62, 0.32, 0.24))
	var w := 10.0
	var d := 14.0
	var h := 5.2
	var thick := 0.22
	var front_big := Rect2(-1.7, 0.0, 3.4, 3.8)
	var front_loft := Rect2(-0.8, h - 1.7, 1.6, 1.3)
	var front_p := b.pivot(Vector3(0, 0.12, d * 0.5))
	var back_p := b.pivot(Vector3(0, 0.12, -d * 0.5), Vector3(0, PI, 0))
	var left_p := b.pivot(Vector3(-w * 0.5, 0.12, 0), Vector3(0, -PI * 0.5, 0))
	var right_p := b.pivot(Vector3(w * 0.5, 0.12, 0), Vector3(0, PI * 0.5, 0))
	var side_win := Rect2(-0.65, 2.5, 1.3, 1.2)
	b.wall(front_p, w, h, thick, [front_big, front_loft], wall_mat)
	b.wall(back_p, w, h, thick, [Rect2(-0.55, 0, 1.1, 2.2), Rect2(2.2, 2.6, 1.1, 1.1)], wall_mat)
	b.wall(left_p, d, h, thick, [side_win, Rect2(3.4, 2.5, 1.3, 1.2)], wall_mat)
	b.wall(right_p, d, h, thick, [side_win.duplicate(), Rect2(-3.4, 2.5, 1.3, 1.2)], wall_mat)
	b.window_dressing(back_p, Rect2(2.2, 2.6, 1.1, 1.1), "boarded", rng)
	b.window_dressing(left_p, side_win, "dark", rng)
	b.window_dressing(right_p, side_win, "dark", rng)
	# Sliding door, half open on its rail.
	b.box(Vector3(3.3, 3.7, 0.09), Vector3(2.05, 1.97, d * 0.5 + 0.22), wall_mat)
	b.box(Vector3(3.9, 0.16, 0.16), Vector3(0, 3.95, d * 0.5 + 0.20), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	for sgn in [-0.72, 0.72]:
		b.box(Vector3(4.1, 0.22, 0.05), Vector3(2.05, 1.97, d * 0.5 + 0.29), ZHM.mat("wood_dark"), Vector3(0, 0, sgn), false)
	b.pitched_roof(w, 3.6, d, 0.12 + h, ZHM.mat("roof_rust"), wall_mat, false)
	b.box(Vector3(w + 0.2, 0.9, d + 0.2), Vector3(0, -0.32, 0), ZHM.mat("stone"), Vector3.ZERO, false)
	b.box(Vector3(w - 0.2, 0.12, d - 0.2), Vector3(0, 0.03, 0), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	# Loft floor + bales in the gloom, ladder, crates.
	b.box(Vector3(w - 1.2, 0.12, 4.4), Vector3(0, 3.45, -d * 0.5 + 2.6), ZHM.mat("wood_plank"))
	for i in 2:
		var bale := make_hay_bale(rng)
		bale.position = Vector3(-2.2 + float(i) * 3.4, 3.51, -d * 0.5 + 2.8)
		bale.rotation.y = rng.randf_range(-0.4, 0.4)
		root.add_child(bale)
	for i in 2:
		var bale2 := make_hay_bale(rng)
		bale2.position = Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-2.0, 2.0))
		bale2.rotation.y = rng.randf_range(0.0, TAU)
		root.add_child(bale2)
	b.beam(Vector3(-1.6, 0, d * 0.5 - 1.4), Vector3(-1.6, 3.5, -d * 0.5 + 3.6), 0.05, ZHM.mat("wood_dark"))
	collide_only_ladder(b, -1.95, d, h)
	return root


static func collide_only_ladder(b: Builder, x: float, d: float, h: float) -> void:
	var lean := Vector3(x, 1.7, 0.6)
	b.collide_box(Vector3(0.7, 3.6, 0.18), lean, Vector3(atan2(4.4, 1.8) - PI * 0.5, 0, 0))


static func make_silo(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Silo"
	var b := Builder.new(root)
	b.cyl(1.6, 1.6, 9.0, Vector3(0, 4.5, 0), ZHM.mat("metal_rust"), Vector3.ZERO, true, 14)
	for by in [2.5, 5.0, 7.5]:
		b.cyl(1.67, 1.67, 0.18, Vector3(0, by, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false, 14)
	b.cyl(0.06, 1.88, 1.9, Vector3(0, 9.9, 0), ZHM.mat("roof_rust"), Vector3.ZERO, false, 14)
	b.box(Vector3(0.07, 8.2, 0.07), Vector3(-0.26, 4.4, 1.66), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	b.box(Vector3(0.07, 8.2, 0.07), Vector3(0.26, 4.4, 1.66), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	for i in 13:
		b.cyl(0.028, 0.028, 0.52, Vector3(0, 0.9 + float(i) * 0.62, 1.69), ZHM.mat("metal_dark"), Vector3(0, 0, PI * 0.5), false, 6)
	b.box(Vector3(0.5, 1.3, 0.35), Vector3(0.8, 0.85, 1.55), ZHM.mat("metal_rust"), Vector3(0.5, 0, 0), false)
	return root


static func make_mausoleum(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Mausoleum"
	var b := Builder.new(root)
	var stone: Material = ZHM.tinted("stone", Color(0.80, 0.80, 0.78))
	var w := 6.0
	var d := 7.0
	var h := 4.2
	var thick := 0.4
	var door := Rect2(-0.75, 0.0, 1.5, 2.7)
	var front_p := b.pivot(Vector3(0, 0.12, d * 0.5))
	var back_p := b.pivot(Vector3(0, 0.12, -d * 0.5), Vector3(0, PI, 0))
	var left_p := b.pivot(Vector3(-w * 0.5, 0.12, 0), Vector3(0, -PI * 0.5, 0))
	var right_p := b.pivot(Vector3(w * 0.5, 0.12, 0), Vector3(0, PI * 0.5, 0))
	b.wall(front_p, w, h, thick, [door], stone)
	b.wall(back_p, w, h, thick, [], stone)
	b.wall(left_p, d, h, thick, [Rect2(-0.35, 2.2, 0.7, 1.6)], stone)
	b.wall(right_p, d, h, thick, [Rect2(-0.35, 2.2, 0.7, 1.6)], stone)
	b.window_dressing(left_p, Rect2(-0.35, 2.2, 0.7, 1.6), "dark", rng)
	b.window_dressing(right_p, Rect2(-0.35, 2.2, 0.7, 1.6), "dark", rng)
	# Sealed iron door with bars.
	b.box(Vector3(1.46, 2.66, 0.10), Vector3(0, 1.45, d * 0.5 - 0.10), ZHM.mat("metal_dark"))
	for i in 4:
		b.box(Vector3(0.06, 2.5, 0.05), Vector3(-0.52 + float(i) * 0.35, 1.45, d * 0.5 + 0.02), ZHM.mat("metal_grey"), Vector3.ZERO, false)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.10
	tor.outer_radius = 0.15
	ring.mesh = tor
	ring.material_override = ZHM.mat("metal_grey")
	ring.position = Vector3(0.45, 1.35, d * 0.5 + 0.10)
	root.add_child(ring)
	# Columns, entablature, pediment, steps, flat roof.
	for sx in [-1.0, 1.0]:
		b.cyl(0.26, 0.30, h, Vector3(sx * (w * 0.5 - 0.55), h * 0.5 + 0.12, d * 0.5 + 0.38), stone, Vector3.ZERO, true, 10)
		b.box(Vector3(0.72, 0.22, 0.72), Vector3(sx * (w * 0.5 - 0.55), h + 0.20, d * 0.5 + 0.38), stone, Vector3.ZERO, false)
	b.box(Vector3(w + 0.8, 0.42, d + 0.8), Vector3(0, h + 0.32, 0), stone)
	b.gable(w + 0.4, 1.15, 2.0, Vector3(0, h + 0.5, d * 0.5 - 0.8), stone)
	b.box(Vector3(w - 0.2, 0.14, d - 0.2), Vector3(0, 0.04, 0), ZHM.mat("concrete_dark"), Vector3.ZERO, false)
	b.box(Vector3(2.6, 0.16, 0.7), Vector3(0, 0.06, d * 0.5 + 0.65), stone, Vector3.ZERO, false)
	b.box(Vector3(2.2, 0.16, 0.5), Vector3(0, 0.20, d * 0.5 + 0.40), stone, Vector3.ZERO, false)
	return root


static func make_gas_station(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "GasStation"
	var b := Builder.new(root)
	var w := 12.0
	var d := 7.0
	var h := 4.0
	var wall_mat: Material = ZHM.tinted("brick", Color(0.80, 0.74, 0.68))
	var thick := 0.3
	var win_l := Rect2(-4.7, 0.55, 3.3, 2.3)
	var win_r := Rect2(1.4, 0.55, 3.3, 2.3)
	var door := Rect2(-0.55, 0.0, 1.1, 2.35)
	var front_p := b.pivot(Vector3(0, 0.12, d * 0.5))
	var back_p := b.pivot(Vector3(0, 0.12, -d * 0.5), Vector3(0, PI, 0))
	var left_p := b.pivot(Vector3(-w * 0.5, 0.12, 0), Vector3(0, -PI * 0.5, 0))
	var right_p := b.pivot(Vector3(w * 0.5, 0.12, 0), Vector3(0, PI * 0.5, 0))
	b.wall(front_p, w, h, thick, [win_l, door, win_r], wall_mat)
	b.wall(back_p, w, h, thick, [Rect2(-1.5, 0, 1.2, 2.4)], wall_mat)
	b.wall(left_p, d, h, thick, [Rect2(-0.7, 1.0, 1.4, 1.6)], wall_mat)
	b.wall(right_p, d, h, thick, [], wall_mat)
	b.window_dressing(front_p, win_l, "lit", rng)
	b.window_dressing(front_p, win_r, "glass", rng)
	b.window_dressing(left_p, Rect2(-0.7, 1.0, 1.4, 1.6), "boarded", rng)
	# Door ajar with glass.
	var hinge := b.pivot(Vector3(-0.55, 0.12, d * 0.5 - 0.05), Vector3(0, -0.85, 0))
	b.box(Vector3(1.06, 2.3, 0.06), Vector3(0.54, 1.16, 0), ZHM.mat("metal_dark"), Vector3.ZERO, true, hinge)
	b.box(Vector3(0.8, 0.9, 0.03), Vector3(0.54, 1.62, 0.045), ZHM.mat("glass_dark"), Vector3.ZERO, false, hinge)
	# Flat roof + fascia with the name in lights.
	b.box(Vector3(w + 0.9, 0.28, d + 0.9), Vector3(0, h + 0.24, 0), ZHM.mat("concrete_dark"))
	b.box(Vector3(w + 0.9, 0.85, 0.18), Vector3(0, h - 0.08, d * 0.5 + 0.42), ZHM.tinted("metal_rust", Color(0.9, 0.55, 0.45)))
	make_label("GAS · MART", Vector3(0, h - 0.08, d * 0.5 + 0.55), 0.012, Color(1.0, 0.62, 0.28), root, 96)
	# Interior: shelves with dusty stock, counter, fridge.
	b.box(Vector3(w - 0.4, 0.1, d - 0.4), Vector3(0, 0.03, 0), ZHM.mat("concrete"), Vector3.ZERO, false)
	var product_tints := [Color(0.55, 0.2, 0.15), Color(0.2, 0.35, 0.5), Color(0.6, 0.5, 0.2), Color(0.3, 0.45, 0.3), Color(0.5, 0.45, 0.4)]
	for s in 3:
		var sx := -3.6 + float(s) * 3.4
		b.box(Vector3(2.2, 1.7, 0.42), Vector3(sx, 0.92, -d * 0.5 + 0.55), ZHM.mat("metal_grey"))
		for i in 9:
			var px := sx - 0.85 + float(i % 3) * 0.8
			var py := 0.45 + float(i / 3) * 0.5
			b.box(Vector3(0.30, 0.34, 0.10), Vector3(px, py, -d * 0.5 + 0.78), ZHM.tinted("cloth_tarp", product_tints[(i + s) % product_tints.size()]), Vector3.ZERO, false)
	b.box(Vector3(2.5, 1.05, 0.62), Vector3(3.9, 0.62, 1.2), ZHM.mat("concrete_dark"))
	b.box(Vector3(0.45, 0.35, 0.4), Vector3(3.5, 1.32, 1.2), ZHM.mat("plastic_black"), Vector3.ZERO, false)
	b.box(Vector3(1.1, 1.9, 0.7), Vector3(-5.2, 1.02, -1.8), ZHM.tinted("medkit_white", Color(0.75, 0.76, 0.74)))
	var mart_light := OmniLight3D.new()
	mart_light.light_color = Color(1.0, 0.78, 0.52)
	mart_light.light_energy = 1.1
	mart_light.omni_range = 9.0
	mart_light.position = Vector3(0, 3.1, 0.4)
	root.add_child(mart_light)
	register_light(mart_light, "steady")
	# Canopy over the pumps.
	var canopy_cz := d * 0.5 + 5.6
	b.box(Vector3(11.5, 0.32, 7.8), Vector3(0, 4.45, canopy_cz), ZHM.mat("roof_rust"))
	b.box(Vector3(11.5, 0.42, 0.16), Vector3(0, 4.35, canopy_cz + 3.85), ZHM.tinted("shell_red", Color(1.3, 1.2, 1.2)), Vector3.ZERO, false)
	for px in [-5.0, 5.0]:
		for pz in [canopy_cz - 3.2, canopy_cz + 3.2]:
			b.cyl(0.14, 0.16, 4.3, Vector3(px, 2.15, pz), ZHM.mat("metal_grey"))
	for lx in [-2.6, 2.6]:
		b.box(Vector3(1.7, 0.07, 0.3), Vector3(lx, 4.26, canopy_cz), ZHM.mat("lamp_head"), Vector3.ZERO, false)
	var canopy_light := OmniLight3D.new()
	canopy_light.light_color = Color(1.0, 0.82, 0.58)
	canopy_light.light_energy = 1.8
	canopy_light.omni_range = 14.0
	canopy_light.position = Vector3(0, 3.9, canopy_cz)
	root.add_child(canopy_light)
	register_light(canopy_light, "steady")
	# Pumps.
	for px in [-2.2, 2.2]:
		var pump_root_pos := Vector3(px, 0, canopy_cz + 0.6)
		b.box(Vector3(0.58, 1.18, 0.42), pump_root_pos + Vector3(0, 0.59, 0), ZHM.tinted("metal_rust", Color(1.25, 0.55, 0.45)))
		b.box(Vector3(0.44, 0.4, 0.05), pump_root_pos + Vector3(0, 0.92, 0.22), ZHM.tinted("medkit_white", Color(0.85, 0.85, 0.8)), Vector3.ZERO, false)
		b.box(Vector3(0.62, 0.10, 0.46), pump_root_pos + Vector3(0, 1.23, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false)
		b.box(Vector3(0.07, 0.55, 0.07), pump_root_pos + Vector3(0.34, 0.72, 0.12), ZHM.mat("plastic_black"), Vector3(0.2, 0, 0.15), false)
		b.cyl(0.09, 0.09, 0.85, pump_root_pos + Vector3(-0.75, 0.42, 0.45), ZHM.tinted("sign_yellow", Color(1.1, 1.05, 0.9)))
		b.cyl(0.09, 0.09, 0.85, pump_root_pos + Vector3(0.75, 0.42, 0.45), ZHM.tinted("sign_yellow", Color(1.1, 1.05, 0.9)))
	# Tall price sign (flickers).
	var sign_x := w * 0.5 + 2.2
	var sign_z := canopy_cz + 2.0
	b.cyl(0.11, 0.14, 7.4, Vector3(sign_x, 3.7, sign_z), ZHM.mat("metal_dark"))
	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_color = Color(0.72, 0.70, 0.64)
	sign_mat.emission_enabled = true
	sign_mat.emission = Color(1.0, 0.80, 0.52)
	sign_mat.emission_energy_multiplier = 0.85
	var sign_panel := b.box(Vector3(3.1, 1.9, 0.18), Vector3(sign_x, 6.6, sign_z), sign_mat)
	b.box(Vector3(3.3, 0.22, 0.24), Vector3(sign_x, 7.62, sign_z), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	make_label("GAS\n3.99", Vector3(sign_x, 6.6, sign_z + 0.16), 0.011, Color(0.75, 0.16, 0.10), root, 110)
	sign_panel.set_meta("mat", sign_mat)
	sign_panel.set_meta("mode", "sign")
	sign_panel.set_meta("base_energy", 0.85)
	sign_panel.set_meta("phase", rng.randf_range(0.0, TAU))
	sign_panel.add_to_group("flicker_mats")
	# Tire stack + ice box.
	for i in 3:
		var tire_mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.30
		tm.outer_radius = 0.52
		tm.rings = 14
		tm.ring_segments = 8
		tire_mi.mesh = tm
		tire_mi.material_override = ZHM.mat("tire")
		tire_mi.position = Vector3(-w * 0.5 - 0.7, 0.20 + float(i) * 0.34, canopy_cz - 1.5)
		root.add_child(tire_mi)
	b.collide_box(Vector3(1.05, 0.55, 1.05), Vector3(-w * 0.5 - 0.7, 0.28, canopy_cz - 1.5))
	b.box(Vector3(1.3, 1.0, 0.75), Vector3(w * 0.5 - 0.6, 0.57, d * 0.5 + 1.1), ZHM.tinted("medkit_white", Color(0.7, 0.85, 0.95)))
	return root


# ------------------------------------------------------------------ vehicles & nature

static func make_car(rng: RandomNumberGenerator, stage := 1, truck := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Truck" if truck else "Car"
	var b := Builder.new(root)
	var paint_tints := [Color(0.78, 0.28, 0.22), Color(0.30, 0.42, 0.68), Color(0.72, 0.72, 0.68), Color(0.82, 0.62, 0.28), Color(0.32, 0.45, 0.30), Color(0.52, 0.50, 0.55)]
	var paint_col: Color = paint_tints[rng.randi() % paint_tints.size()]
	if stage >= 2:
		paint_col = Color(0.09, 0.075, 0.065)
	elif stage == 1:
		paint_col = paint_col * 0.78
	var paint: Material = ZHM.tinted("car_paint", paint_col)
	var glass: Material = ZHM.mat("glass_dark")
	var wheel_r := 0.43 if truck else 0.34
	var wheel_positions: Array = []
	if truck:
		wheel_positions = [[-0.95, 1.55], [0.95, 1.55], [-0.95, -1.65], [0.95, -1.65]]
	else:
		wheel_positions = [[-0.84, 1.38], [0.84, 1.38], [-0.84, -1.38], [0.84, -1.38]]
	for wi in wheel_positions.size():
		var wp: Array = wheel_positions[wi]
		var wx: float = wp[0]
		var wz: float = wp[1]
		if stage >= 2 and wi == 0:
			continue  # missing wheel, burnt out
		var wy := wheel_r * (0.78 if (stage >= 2 and wi == 2) else 1.0)
		b.cyl(wheel_r, wheel_r, 0.25, Vector3(wx, wy, wz), ZHM.mat("tire") if stage < 2 else ZHM.mat("wood_burnt"), Vector3(0, 0, PI * 0.5), true, 12)
		b.cyl(wheel_r * 0.48, wheel_r * 0.48, 0.27, Vector3(wx, wy, wz), ZHM.mat("metal_grey"), Vector3(0, 0, PI * 0.5), false, 10)

	if truck:
		b.box(Vector3(1.85, 0.42, 4.9), Vector3(0, 0.78, 0), ZHM.mat("metal_dark"))
		b.box(Vector3(1.85, 0.95, 1.55), Vector3(0, 1.42, 1.55), paint)
		b.box(Vector3(1.65, 0.55, 0.06), Vector3(0, 1.62, 2.34), glass, Vector3(-0.18, 0, 0), false)
		b.box(Vector3(1.95, 0.10, 1.6), Vector3(0, 1.95, 1.55), paint, Vector3.ZERO, false)
		# Open cargo bed with side walls.
		for sx in [-0.88, 0.88]:
			b.box(Vector3(0.08, 0.72, 3.1), Vector3(sx, 1.32, -0.85), paint, Vector3.ZERO, false)
		b.box(Vector3(1.82, 0.72, 0.08), Vector3(0, 1.32, -2.38), paint, Vector3.ZERO, false)
		if stage >= 1:
			b.box(Vector3(1.1, 0.7, 1.1), Vector3(-0.2, 1.3, -1.2), ZHM.mat("wood_plank"), Vector3(0, 0.4, 0), false)
			b.beam(Vector3(0.3, 1.15, -0.8), Vector3(-0.5, 1.7, -1.8), 0.05, ZHM.mat("wood_dark"))
	else:
		b.box(Vector3(1.78, 0.52, 4.4), Vector3(0, 0.62, 0), paint)
		b.box(Vector3(1.70, 0.30, 4.15), Vector3(0, 0.34, 0), ZHM.tinted("car_paint", paint_col * 0.55), Vector3.ZERO, false)
		b.box(Vector3(1.70, 0.13, 1.15), Vector3(0, 0.90, 1.62), paint, Vector3(-0.10, 0, 0), false)
		var cabin_h := 0.50 if stage < 2 else 0.34
		b.box(Vector3(1.58, cabin_h, 1.95), Vector3(0, 0.90 + cabin_h * 0.5, -0.28), glass, Vector3.ZERO, false)
		b.box(Vector3(1.62, 0.07, 1.85), Vector3(0, 0.95 + cabin_h, -0.28), paint, Vector3.ZERO, false)
		for sx in [-0.80, 0.80]:
			b.box(Vector3(0.05, 0.16, 0.24), Vector3(sx, 1.02, 0.78), paint, Vector3.ZERO, false)
		if stage >= 1 and rng.randf() < 0.55:
			# Door hanging ajar on its front hinge.
			var hinge := b.pivot(Vector3(-0.89, 0.62, 0.62), Vector3(0, rng.randf_range(-1.0, -0.45), 0))
			b.box(Vector3(0.05, 0.52, 1.05), Vector3(0, 0, -0.53), paint, Vector3.ZERO, true, hinge)
	# Bumpers, lights, exhaust.
	b.box(Vector3(1.84, 0.18, 0.22), Vector3(0, 0.48, 2.28 if not truck else 2.45), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	b.box(Vector3(1.84, 0.18, 0.22), Vector3(0, 0.48, -2.28 if not truck else -2.48), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	var light_mat: Material = ZHM.tinted("glass_dark", Color(2.0, 1.9, 1.6)) if stage == 0 else ZHM.mat("glass_dark")
	for sx in [-0.55, 0.55]:
		b.box(Vector3(0.36, 0.13, 0.05), Vector3(sx, 0.80, 2.21 if not truck else 2.34), light_mat, Vector3.ZERO, false)
		b.box(Vector3(0.34, 0.11, 0.05), Vector3(sx, 0.82, -2.21 if not truck else -2.46), ZHM.tinted("shell_red", Color(0.8, 0.7, 0.7)), Vector3.ZERO, false)
	b.cyl(0.04, 0.045, 0.3, Vector3(0.65, 0.18, -2.35 if not truck else -2.55), ZHM.mat("metal_grey"), Vector3(PI * 0.5, 0, 0), false, 8)
	if stage >= 2:
		for i in 3:
			b.box(Vector3(rng.randf_range(0.1, 0.2), 0.02, rng.randf_range(0.3, 0.7)), Vector3(rng.randf_range(-0.7, 0.7), 0.06, rng.randf_range(-1.8, 1.8)), ZHM.mat("wood_burnt"), Vector3(0, rng.randf_range(0, TAU), 0), false)
	return root


static func make_dead_tree(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "DeadTree"
	var b := Builder.new(root)
	var mat: Material = ZHM.mat("trunk_dead")
	var h := rng.randf_range(3.8, 5.4)
	b.cyl(0.10, 0.30, h, Vector3(0, h * 0.5 - 0.15, 0), mat, Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05)), true, 8)
	var branches := 4 + rng.randi() % 3
	for i in branches:
		var y0 := h * rng.randf_range(0.52, 0.97)
		var az := rng.randf_range(0.0, TAU)
		var elev := deg_to_rad(rng.randf_range(22.0, 58.0))
		var len := rng.randf_range(1.2, 2.4)
		var dir := Vector3(cos(az) * cos(elev), sin(elev), sin(az) * cos(elev))
		var start := Vector3(0, y0, 0)
		var end := start + dir * len
		b.beam(start, end, 0.085, mat)
		if rng.randf() < 0.7:
			var twig_dir := (dir + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.1, 0.6), rng.randf_range(-0.5, 0.5))).normalized()
			b.beam(start + dir * len * 0.55, start + dir * len * 0.55 + twig_dir * rng.randf_range(0.6, 1.1), 0.04, mat)
	for i in 3:
		var az2 := rng.randf_range(0.0, TAU)
		b.beam(Vector3(0, 0.35, 0), Vector3(cos(az2) * 0.55, -0.18, sin(az2) * 0.55), 0.09, mat)
	return root


static func make_pine(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Pine"
	var b := Builder.new(root)
	var s := rng.randf_range(0.85, 1.35)
	b.cyl(0.09, 0.17, 2.8, Vector3(0, 1.4, 0), ZHM.mat("bark"), Vector3.ZERO, true, 7)
	b.cyl(0.03, 1.75, 2.4, Vector3(0, 3.4, 0), ZHM.mat("pine_dark"), Vector3.ZERO, false, 8)
	b.cyl(0.03, 1.32, 2.2, Vector3(0, 4.7, 0), ZHM.mat("pine_dark"), Vector3.ZERO, false, 8)
	b.cyl(0.02, 0.88, 2.0, Vector3(0, 5.9, 0), ZHM.mat("pine_dark"), Vector3.ZERO, false, 8)
	root.scale = Vector3.ONE * s
	return root


static func make_tombstone(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Tombstone"
	var b := Builder.new(root, false)
	var stone: Material = ZHM.tinted("stone", Color(rng.randf_range(0.62, 0.95), rng.randf_range(0.62, 0.92), rng.randf_range(0.60, 0.88)))
	b.box(Vector3(0.92, 0.14, 0.56), Vector3(0, 0.04, 0), stone, Vector3.ZERO, false)
	var variant := rng.randi() % 3
	if variant == 0:
		b.box(Vector3(0.72, 0.96, 0.13), Vector3(0, 0.58, 0), stone, Vector3.ZERO, false)
		b.cyl(0.36, 0.36, 0.13, Vector3(0, 1.04, 0), stone, Vector3(PI * 0.5, 0, 0), false, 12)
	elif variant == 1:
		b.box(Vector3(0.17, 1.18, 0.13), Vector3(0, 0.68, 0), stone, Vector3.ZERO, false)
		b.box(Vector3(0.64, 0.16, 0.13), Vector3(0, 0.96, 0), stone, Vector3.ZERO, false)
		b.box(Vector3(0.30, 0.24, 0.30), Vector3(0, 0.20, 0), stone, Vector3.ZERO, false)
	else:
		b.cyl(0.15, 0.25, 1.15, Vector3(0, 0.68, 0), stone, Vector3.ZERO, false, 4)
		b.cyl(0.02, 0.23, 0.38, Vector3(0, 1.44, 0), stone, Vector3(0, PI * 0.25, 0), false, 4)
	# Weathered lean; the caller sets rotation.y only, preserving this tilt.
	root.rotation = Vector3(rng.randf_range(-0.09, 0.09), 0.0, rng.randf_range(-0.11, 0.11))
	return root


static func make_hay_bale(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "HayBale"
	var b := Builder.new(root)
	b.cyl(0.70, 0.70, 1.15, Vector3(0, 0.70, 0), ZHM.mat("hay"), Vector3(0, 0, PI * 0.5), true, 12)
	for bx in [-0.34, 0.34]:
		b.cyl(0.715, 0.715, 0.07, Vector3(bx, 0.70, 0), ZHM.tinted("hay", Color(0.55, 0.48, 0.78)), Vector3(0, 0, PI * 0.5), false, 12)
	return root


# ------------------------------------------------------------------ fences, lamps, poles

static func make_fence_wood(length: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "WoodFence"
	var b := Builder.new(root)
	var mat: Material = ZHM.tinted("wood_dark", Color(1.05, 1.0, 0.95))
	var spacing := 2.2
	var x := 0.0
	var prev_x := -1.0
	while x <= length + 0.01:
		b.box(Vector3(0.14, 1.18, 0.14), Vector3(x, 0.52, rng.randf_range(-0.03, 0.03)), mat, Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.09, 0.09)))
		if prev_x >= 0.0:
			var mid_x := (prev_x + x) * 0.5
			var span_len := x - prev_x
			if rng.randf() > 0.14:
				b.box(Vector3(span_len, 0.10, 0.05), Vector3(mid_x, 0.95, 0.09), mat, Vector3(0, 0, rng.randf_range(-0.06, 0.06)))
			if rng.randf() > 0.22:
				var droop := rng.randf_range(-0.16, 0.02)
				b.box(Vector3(span_len, 0.10, 0.05), Vector3(mid_x, 0.60, 0.09), mat, Vector3(0, 0, droop))
		prev_x = x
		x += spacing
	return root


static func make_fence_iron(length: float) -> Node3D:
	var root := Node3D.new()
	root.name = "IronFence"
	var b := Builder.new(root)
	if _fence_plane == null:
		_fence_plane = PlaneMesh.new()
		_fence_plane.size = Vector2(3.0, 1.7)
		_fence_plane.orientation = PlaneMesh.FACE_Z
	var mat: Material = ZHM.mat("iron_fence")
	var x := 0.0
	while x < length - 0.01:
		var seg := minf(3.0, length - x)
		var mi := MeshInstance3D.new()
		mi.mesh = _fence_plane
		mi.material_override = mat
		mi.scale = Vector3(seg / 3.0, 1.0, 1.0)
		mi.position = Vector3(x + seg * 0.5, 0.98, 0)
		root.add_child(mi)
		b.collide_box(Vector3(seg, 1.75, 0.12), Vector3(x + seg * 0.5, 0.95, 0))
		x += seg
	var px := 0.0
	while px <= length + 0.01:
		b.box(Vector3(0.15, 1.9, 0.15), Vector3(px, 0.95, 0), ZHM.mat("metal_dark"))
		b.sphere(Vector3(px, 1.98, 0), Vector3(0.19, 0.19, 0.19), ZHM.mat("metal_dark"))
		px += 3.0
	return root


static func make_lamp(faulty := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Lamp"
	var b := Builder.new(root)
	var pole_mat: Material = ZHM.tinted("metal_dark", Color(0.55, 0.72, 0.62))
	b.cyl(0.15, 0.20, 0.55, Vector3(0, 0.27, 0), pole_mat, Vector3.ZERO, true, 10)
	b.cyl(0.065, 0.095, 5.1, Vector3(0, 2.8, 0), pole_mat, Vector3.ZERO, true, 10)
	b.beam(Vector3(0, 5.15, 0), Vector3(0, 5.38, 1.15), 0.045, pole_mat)
	b.box(Vector3(0.27, 0.11, 0.74), Vector3(0, 5.32, 1.30), ZHM.mat("metal_dark"), Vector3(0.06, 0, 0), false)
	var lens_mat: Material = ZHM.mat("lamp_head")
	if faulty:
		lens_mat = (ZHM.mat("lamp_head") as StandardMaterial3D).duplicate()
	b.box(Vector3(0.20, 0.035, 0.56), Vector3(0, 5.25, 1.32), lens_mat, Vector3(0.06, 0, 0), false)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.26)
	light.light_energy = 1.55
	light.omni_range = 17.0
	light.omni_attenuation = 1.15
	light.position = Vector3(0, 4.95, 1.32)
	root.add_child(light)
	register_light(light, "faulty" if faulty else "steady")
	if faulty:
		light.set_meta("emission_mat", lens_mat)
	return root


static func make_power_pole() -> Node3D:
	var root := Node3D.new()
	root.name = "PowerPole"
	var b := Builder.new(root)
	b.cyl(0.13, 0.19, 9.0, Vector3(0, 4.5, 0), ZHM.mat("bark"), Vector3.ZERO, true, 8)
	b.box(Vector3(2.3, 0.12, 0.12), Vector3(0, 8.15, 0), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	b.box(Vector3(1.7, 0.11, 0.11), Vector3(0, 7.35, 0), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	for ix in [-0.95, -0.32, 0.32, 0.95]:
		b.cyl(0.045, 0.055, 0.14, Vector3(ix, 8.28, 0), ZHM.mat("bone"), Vector3.ZERO, false, 6)
	return root


# ------------------------------------------------------------------ barrels, fire, crates

static func _particle_quad(size: float, color: Color, additive: bool, tex: Texture2D = null) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.albedo_texture = tex if tex != null else ZHM.radial_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q


static func _fade_ramp(c0: Color, c1: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([c0, c1])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func make_fire_particles() -> Node3D:
	var root := Node3D.new()
	root.name = "FireParticles"
	# Flames.
	var fire_pm := ParticleProcessMaterial.new()
	fire_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fire_pm.emission_sphere_radius = 0.17
	fire_pm.direction = Vector3(0, 1, 0)
	fire_pm.spread = 17.0
	fire_pm.gravity = Vector3(0, 0.35, 0)
	fire_pm.initial_velocity_min = 0.9
	fire_pm.initial_velocity_max = 1.7
	fire_pm.scale_min = 0.65
	fire_pm.scale_max = 1.35
	fire_pm.color_ramp = _fade_ramp(Color(1.0, 0.62, 0.20, 0.95), Color(0.75, 0.16, 0.03, 0.0))
	var fire := GPUParticles3D.new()
	fire.amount = 26
	fire.lifetime = 0.65
	fire.local_coords = false
	fire.process_material = fire_pm
	fire.draw_pass_1 = _particle_quad(0.30, Color(1.0, 0.58, 0.18, 0.85), true, ZHM.fire_flame_texture())
	fire.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 9, 8))
	root.add_child(fire)
	# Smoke.
	var smoke_pm := ParticleProcessMaterial.new()
	smoke_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke_pm.emission_sphere_radius = 0.15
	smoke_pm.direction = Vector3(0, 1, 0)
	smoke_pm.spread = 26.0
	smoke_pm.gravity = Vector3(0.12, 0.30, 0)
	smoke_pm.initial_velocity_min = 0.45
	smoke_pm.initial_velocity_max = 0.85
	smoke_pm.scale_min = 1.1
	smoke_pm.scale_max = 2.1
	smoke_pm.color_ramp = _fade_ramp(Color(0.55, 0.55, 0.58, 0.5), Color(0.4, 0.4, 0.42, 0.0))
	var smoke := GPUParticles3D.new()
	smoke.amount = 10
	smoke.lifetime = 2.6
	smoke.local_coords = false
	smoke.process_material = smoke_pm
	smoke.draw_pass_1 = _particle_quad(0.85, Color(0.30, 0.30, 0.32, 0.32), false)
	smoke.visibility_aabb = AABB(Vector3(-5, -2, -5), Vector3(10, 10, 10))
	root.add_child(smoke)
	# Rising embers.
	var ember_pm := ParticleProcessMaterial.new()
	ember_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ember_pm.emission_sphere_radius = 0.22
	ember_pm.direction = Vector3(0, 1, 0)
	ember_pm.spread = 30.0
	ember_pm.gravity = Vector3(0.05, -0.15, 0)
	ember_pm.initial_velocity_min = 1.2
	ember_pm.initial_velocity_max = 2.4
	ember_pm.scale_min = 0.05
	ember_pm.scale_max = 0.12
	var embers := GPUParticles3D.new()
	embers.amount = 14
	embers.lifetime = 1.6
	embers.local_coords = false
	embers.process_material = ember_pm
	embers.draw_pass_1 = _particle_quad(0.09, Color(1.0, 0.55, 0.15, 0.95), true)
	embers.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 9, 8))
	root.add_child(embers)
	return root


static func make_barrel(rng: RandomNumberGenerator, mode := "fire") -> Node3D:
	var root := Node3D.new()
	root.name = "Barrel"
	var b := Builder.new(root)
	var explosive := mode == "explosive"
	var body_mat: Material = ZHM.tinted("metal_rust", Color(1.30, 0.52, 0.45)) if explosive else ZHM.mat("metal_rust")
	b.cyl(0.31, 0.33, 0.92, Vector3(0, 0.46, 0), body_mat, Vector3.ZERO, true, 12)
	for by in [0.24, 0.68]:
		b.cyl(0.345, 0.345, 0.07, Vector3(0, by, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false, 12)
	if explosive:
		b.cyl(0.315, 0.315, 0.06, Vector3(0, 0.93, 0), ZHM.mat("shell_red"), Vector3.ZERO, false, 12)
		b.box(Vector3(0.34, 0.22, 0.03), Vector3(0, 0.52, 0.325), ZHM.tinted("medkit_white", Color(0.85, 0.83, 0.78)), Vector3.ZERO, false)
		b.body.set_meta("explosive", true)
		root.add_to_group("explosives")
	elif mode == "fire":
		b.cyl(0.27, 0.27, 0.07, Vector3(0, 0.93, 0), ZHM.mat("fire_coal"), Vector3.ZERO, false, 10)
		b.beam(Vector3(-0.24, 0.98, -0.08), Vector3(0.22, 1.01, 0.10), 0.035, ZHM.mat("wood_burnt"))
		b.beam(Vector3(-0.18, 1.00, 0.14), Vector3(0.24, 0.97, -0.12), 0.03, ZHM.mat("wood_burnt"))
		for i in 3:
			var fo := Vector3(rng.randf_range(-0.10, 0.10), 1.30, rng.randf_range(-0.10, 0.10))
			var flame := b.cyl(0.02, 0.17, 0.78, fo, ZHM.mat("flame"), Vector3(rng.randf_range(-0.14, 0.14), 0, rng.randf_range(-0.14, 0.14)), false, 7)
			flame.scale = Vector3.ONE * rng.randf_range(0.8, 1.15)
			flame.set_meta("phase", rng.randf_range(0.0, TAU))
			flame.set_meta("base_scale", flame.scale)
			flame.add_to_group("flames")
		var parts := make_fire_particles()
		parts.position = Vector3(0, 1.0, 0)
		root.add_child(parts)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.55, 0.22)
		light.light_energy = 1.8
		light.omni_range = 9.0
		light.omni_attenuation = 1.2
		light.position = Vector3(0, 1.5, 0)
		root.add_child(light)
		register_light(light, "fire")
	else:
		b.cyl(0.30, 0.30, 0.05, Vector3(0, 0.93, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false, 12)
	return root


static func make_crates(rng: RandomNumberGenerator, count := 4) -> Node3D:
	var root := Node3D.new()
	root.name = "Crates"
	var b := Builder.new(root)
	var size := 0.62
	for i in count:
		var level := i / 4
		var local_i := i % 4
		var px := -0.45 + float(local_i % 2) * 0.68 + rng.randf_range(-0.05, 0.05)
		var pz := -0.45 + float(local_i / 2) * 0.68 + rng.randf_range(-0.05, 0.05)
		if level > 0:
			px = rng.randf_range(-0.35, 0.35)
			pz = rng.randf_range(-0.35, 0.35)
		var py := size * 0.5 + float(level) * size * 0.96
		var mat: Material = ZHM.mat("wood_plank") if i % 2 == 0 else ZHM.mat("wood_dark")
		var tipped := rng.randf() < 0.15
		b.box(Vector3(size, size, size), Vector3(px, py, pz), mat, Vector3(PI * 0.5 if tipped else 0, rng.randf_range(0, TAU), 0))
	return root


# ------------------------------------------------------------------ defences & landmarks

static func make_sandbag_wall(length: float, rows: int, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Sandbags"
	var b := Builder.new(root, false)
	var mats: Array = [ZHM.mat("sandbag"), ZHM.tinted("sandbag", Color(0.82, 0.80, 0.72)), ZHM.tinted("sandbag", Color(0.70, 0.66, 0.60))]
	var cols := maxi(2, int(length / 0.56))
	for r in rows:
		var y := 0.17 + float(r) * 0.27
		var xoff := 0.28 if r % 2 == 1 else 0.0
		for c in cols:
			if rng.randf() < 0.07 and r == rows - 1:
				continue
			var bx := -length * 0.5 + 0.3 + float(c) * 0.56 + xoff
			if bx > length * 0.5 - 0.2:
				continue
			b.sphere(Vector3(bx, y, rng.randf_range(-0.04, 0.04)), Vector3(0.60, 0.29, 0.42), mats[rng.randi() % mats.size()], Vector3(0, rng.randf_range(-0.2, 0.2), 0))
	b.collide_box(Vector3(length, float(rows) * 0.30, 0.55), Vector3(0, float(rows) * 0.15, 0))
	return root


static func make_watchtower(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Watchtower"
	var b := Builder.new(root)
	var wood: Material = ZHM.mat("wood_dark")
	var leg_base := 1.65
	var leg_top := 1.15
	var plat_y := 5.0
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.beam(Vector3(sx * leg_base, 0, sz * leg_base), Vector3(sx * leg_top, plat_y, sz * leg_top), 0.09, wood, true)
	for lvl in [1.6, 3.2]:
		var spread := lerpf(leg_base, leg_top, lvl / plat_y)
		b.box(Vector3(spread * 2.0 + 0.15, 0.09, 0.09), Vector3(0, lvl, spread), wood, Vector3.ZERO, false)
		b.box(Vector3(spread * 2.0 + 0.15, 0.09, 0.09), Vector3(0, lvl, -spread), wood, Vector3.ZERO, false)
		b.box(Vector3(0.09, 0.09, spread * 2.0 + 0.15), Vector3(spread, lvl, 0), wood, Vector3.ZERO, false)
		b.box(Vector3(0.09, 0.09, spread * 2.0 + 0.15), Vector3(-spread, lvl, 0), wood, Vector3.ZERO, false)
	b.box(Vector3(3.1, 0.16, 3.1), Vector3(0, plat_y + 0.05, 0), ZHM.mat("wood_plank"))
	# Railing (gap at the back ladder).
	for i in 4:
		var px := -1.45 + float(i) * 0.97
		b.cyl(0.035, 0.035, 1.0, Vector3(px, plat_y + 0.6, 1.48), wood, Vector3.ZERO, false, 6)
	b.box(Vector3(3.0, 0.07, 0.07), Vector3(0, plat_y + 1.08, 1.48), wood, Vector3.ZERO, false)
	b.box(Vector3(3.0, 0.07, 0.07), Vector3(0, plat_y + 0.62, 1.48), wood, Vector3.ZERO, false)
	for sx in [-1.48, 1.48]:
		b.box(Vector3(0.07, 0.07, 3.0), Vector3(sx, plat_y + 1.08, 0), wood, Vector3.ZERO, false)
	# Ladder up the back.
	b.beam(Vector3(-0.3, 0, -2.15), Vector3(-0.3, plat_y, -1.35), 0.04, wood)
	b.beam(Vector3(0.3, 0, -2.15), Vector3(0.3, plat_y, -1.35), 0.04, wood)
	for i in 12:
		var t := float(i) / 11.0
		var ly := lerpf(0.35, plat_y - 0.2, t)
		var lz := lerpf(-2.05, -1.42, t)
		b.cyl(0.028, 0.028, 0.55, Vector3(0, ly, lz), wood, Vector3(0, 0, PI * 0.5), false, 6)
	# Roof on four posts.
	for sx in [-1.35, 1.35]:
		for sz in [-1.35, 1.35]:
			b.cyl(0.04, 0.045, 2.1, Vector3(sx, plat_y + 1.05, sz), wood, Vector3.ZERO, false, 6)
	b.cyl(0.03, 2.75, 1.35, Vector3(0, plat_y + 1.55 + 0.68, 0), ZHM.mat("roof_rust"), Vector3(0, PI * 0.25, 0), false, 4)
	# Floodlight aimed out over the front (+Z) and down.
	var flood := SpotLight3D.new()
	flood.light_color = Color(1.0, 0.88, 0.70)
	flood.light_energy = 2.6
	flood.spot_range = 44.0
	flood.spot_angle = 37.0
	flood.spot_attenuation = 1.1
	flood.position = Vector3(0.9, plat_y + 1.75, 1.25)
	flood.rotation = Vector3(-0.62, PI + 0.22, 0)
	root.add_child(flood)
	register_light(flood, "steady")
	b.box(Vector3(0.30, 0.18, 0.22), Vector3(0.9, plat_y + 1.82, 1.22), ZHM.mat("metal_dark"), Vector3(-0.62, 0.22, 0), false)
	# Crates + barrel on the platform.
	var crates := make_crates(rng, 2)
	crates.position = Vector3(-0.95, plat_y + 0.13, -0.9)
	root.add_child(crates)
	return root


static func make_barricade(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Barricade"
	var b := Builder.new(root)
	for i in 3:
		var px := -2.6 + float(i) * 2.6 + rng.randf_range(-0.15, 0.15)
		var pz := rng.randf_range(-0.2, 0.2)
		var yaw := rng.randf_range(-0.12, 0.12)
		b.box(Vector3(2.3, 0.52, 0.62), Vector3(px, 0.26, pz), ZHM.mat("concrete_dark"), Vector3(0, yaw, 0))
		b.box(Vector3(2.3, 0.38, 0.30), Vector3(px, 0.71, pz), ZHM.mat("concrete"), Vector3(0, yaw, 0))
	b.beam(Vector3(-1.3, 1.45, 0.42), Vector3(1.25, 0.55, 0.42), 0.055, ZHM.mat("wood_plank"))
	b.beam(Vector3(-1.25, 0.55, 0.46), Vector3(1.3, 1.45, 0.46), 0.055, ZHM.mat("wood_dark"))
	b.box(Vector3(1.95, 0.52, 0.05), Vector3(0, 1.08, 0.44), ZHM.mat("wood_plank"), Vector3.ZERO, false)
	make_label("ROAD CLOSED", Vector3(0, 1.08, 0.50), 0.006, Color(0.85, 0.18, 0.12), root, 76)
	for sx in [-3.7, 3.7]:
		var barrel := make_barrel(rng, "plain")
		barrel.position = Vector3(sx, 0, rng.randf_range(-0.3, 0.5))
		barrel.rotation.y = rng.randf_range(0, TAU)
		root.add_child(barrel)
	b.beam(Vector3(-2.4, 0.12, 0.9), Vector3(-0.6, 0.10, 1.3), 0.045, ZHM.mat("wood_dark"))
	b.beam(Vector3(1.2, 0.12, 0.8), Vector3(2.6, 0.09, 1.2), 0.045, ZHM.mat("wood_plank"))
	return root


static func make_gallows() -> Node3D:
	var root := Node3D.new()
	root.name = "Gallows"
	var b := Builder.new(root)
	for sx in [-1.15, 1.15]:
		b.box(Vector3(0.20, 3.5, 0.20), Vector3(sx, 1.75, 0), ZHM.mat("wood_dark"))
	b.box(Vector3(3.1, 0.17, 0.17), Vector3(0, 3.35, 0), ZHM.mat("wood_dark"))
	for sx in [-1.0, 1.0]:
		b.beam(Vector3(sx * 1.15, 2.2, 0), Vector3(sx * 0.55, 3.28, 0), 0.055, ZHM.mat("wood_dark"))
	b.box(Vector3(2.5, 0.55, 1.3), Vector3(0, 0.28, 0), ZHM.mat("wood_plank"))
	b.box(Vector3(2.5, 0.09, 0.62), Vector3(0, 0.60, 0.34), ZHM.mat("wood_dark"), Vector3(0.5, 0, 0), false)
	b.cyl(0.018, 0.018, 1.15, Vector3(0, 2.72, 0), ZHM.tinted("hay", Color(0.8, 0.72, 0.55)), Vector3.ZERO, false, 6)
	var noose := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.15
	tor.outer_radius = 0.21
	noose.mesh = tor
	noose.material_override = ZHM.tinted("hay", Color(0.8, 0.72, 0.55))
	noose.position = Vector3(0, 2.05, 0)
	noose.rotation.x = PI * 0.5
	root.add_child(noose)
	return root


static func make_well(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Well"
	var b := Builder.new(root)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var px := cos(ang) * 0.85
		var pz := sin(ang) * 0.85
		b.box(Vector3(0.64, 0.84, 0.30), Vector3(px, 0.42, pz), ZHM.mat("stone"), Vector3(0, -ang + PI * 0.5, 0))
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.70
	tor.outer_radius = 1.00
	tor.rings = 16
	rim.mesh = tor
	rim.material_override = ZHM.mat("stone")
	rim.position = Vector3(0, 0.86, 0)
	root.add_child(rim)
	b.cyl(0.78, 0.78, 0.05, Vector3(0, 0.52, 0), ZHM.mat("plastic_black"), Vector3.ZERO, false, 12)
	for sx in [-1.08, 1.08]:
		b.box(Vector3(0.15, 2.35, 0.15), Vector3(sx, 1.45, 0), ZHM.mat("wood_dark"))
	b.pitched_roof(2.3, 0.62, 2.9, 2.55, ZHM.mat("roof_shingle"), ZHM.mat("wood_dark"), true)
	b.cyl(0.045, 0.045, 1.95, Vector3(0, 2.02, 0), ZHM.mat("wood_dark"), Vector3(0, 0, PI * 0.5), false, 8)
	b.cyl(0.016, 0.016, 0.85, Vector3(0, 1.58, 0), ZHM.tinted("hay", Color(0.8, 0.72, 0.55)), Vector3.ZERO, false, 5)
	b.box(Vector3(0.30, 0.27, 0.30), Vector3(0, 1.05, 0), ZHM.mat("wood_plank"), Vector3(0, 0.3, 0), false)
	return root


static func make_phone_booth(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "PhoneBooth"
	var b := Builder.new(root)
	var red: Material = ZHM.tinted("car_paint", Color(0.48, 0.10, 0.08))
	b.box(Vector3(1.06, 0.09, 1.06), Vector3(0, 0.045, 0), ZHM.mat("metal_dark"))
	for sx in [-0.48, 0.48]:
		for sz in [-0.48, 0.48]:
			b.box(Vector3(0.10, 2.45, 0.10), Vector3(sx, 1.32, sz), red)
	b.box(Vector3(1.14, 0.30, 1.14), Vector3(0, 2.58, 0), red, Vector3.ZERO, false)
	b.cyl(0.03, 0.82, 0.38, Vector3(0, 2.90, 0), ZHM.tinted("metal_rust", Color(0.8, 0.6, 0.55)), Vector3(0, PI * 0.25, 0), false, 4)
	var sign_mat: Material = ZHM.tinted("medkit_white", Color(0.95, 0.93, 0.85))
	b.box(Vector3(1.16, 0.24, 1.16), Vector3(0, 2.38, 0), sign_mat, Vector3.ZERO, false)
	make_label("PHONE", Vector3(0, 2.38, 0.60), 0.0045, Color(0.15, 0.15, 0.18), root, 64)
	# Glass sides + back, door ajar at the front.
	b.box(Vector3(0.94, 1.55, 0.04), Vector3(0, 1.45, -0.50), ZHM.mat("glass_dark"), Vector3.ZERO, false)
	for sx in [-0.50, 0.50]:
		b.box(Vector3(0.04, 1.55, 0.94), Vector3(sx, 1.45, 0), ZHM.mat("glass_dark"), Vector3.ZERO, false)
	var hinge := b.pivot(Vector3(-0.50, 0.09, 0.50), Vector3(0, -0.75, 0))
	b.box(Vector3(0.96, 2.22, 0.05), Vector3(0.48, 1.12, 0), red, Vector3.ZERO, false, hinge)
	b.box(Vector3(0.76, 1.35, 0.03), Vector3(0.48, 1.42, 0.03), ZHM.mat("glass_dark"), Vector3.ZERO, false, hinge)
	# Phone unit inside.
	b.box(Vector3(0.24, 0.52, 0.12), Vector3(0, 1.52, -0.42), ZHM.mat("plastic_black"), Vector3.ZERO, false)
	b.box(Vector3(0.07, 0.28, 0.06), Vector3(-0.20, 1.50, -0.40), ZHM.mat("plastic_black"), Vector3.ZERO, false)
	b.box(Vector3(1.02, 0.09, 1.02), Vector3(0, 0.62, 0), red, Vector3.ZERO, false)
	return root


static func make_bus_shelter(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "BusShelter"
	var b := Builder.new(root)
	var frame: Material = ZHM.mat("metal_dark")
	for px in [-1.7, 1.7]:
		b.cyl(0.05, 0.06, 2.5, Vector3(px, 1.25, -0.85), frame)
		b.cyl(0.05, 0.06, 2.5, Vector3(px, 1.25, 0.75), frame)
	b.box(Vector3(3.9, 0.09, 1.85), Vector3(0, 2.52, -0.05), ZHM.mat("roof_rust"), Vector3(0.05, 0, 0), false)
	b.box(Vector3(3.5, 1.65, 0.05), Vector3(0, 1.35, -0.85), ZHM.mat("glass_dark"), Vector3.ZERO, false)
	b.box(Vector3(0.05, 1.65, 1.5), Vector3(-1.7, 1.35, -0.1), ZHM.mat("glass_dark"), Vector3.ZERO, false)
	for i in 3:
		b.box(Vector3(3.3, 0.06, 0.16), Vector3(0, 0.55, -0.72 + float(i) * 0.20), ZHM.mat("wood_plank"), Vector3.ZERO, false)
	b.box(Vector3(3.3, 0.08, 0.08), Vector3(0, 0.42, -0.52), frame, Vector3.ZERO, false)
	# Poster panel with a warning.
	b.box(Vector3(0.05, 1.4, 1.0), Vector3(1.72, 1.25, -0.1), ZHM.tinted("medkit_white", Color(0.78, 0.76, 0.70)), Vector3.ZERO, false)
	var poster := make_label("STAY INSIDE\nAFTER DARK", Vector3(1.77, 1.25, -0.1), 0.005, Color(0.70, 0.12, 0.10), root, 72)
	poster.rotation.y = PI * 0.5
	var bin := make_barrel(rng, "plain")
	bin.position = Vector3(2.15, 0, 0.55)
	bin.scale = Vector3.ONE * 0.9
	root.add_child(bin)
	return root


static func make_market_stall(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "MarketStall"
	var b := Builder.new(root)
	for sx in [-1.55, 1.55]:
		for sz in [-1.0, 1.0]:
			b.cyl(0.045, 0.055, 2.45, Vector3(sx, 1.22, sz), ZHM.mat("wood_dark"), Vector3.ZERO, true, 7)
	b.box(Vector3(3.3, 0.08, 2.0), Vector3(0, 0.95, 0), ZHM.mat("wood_plank"))
	for sx in [-1.45, 1.45]:
		for sz in [-0.85, 0.85]:
			b.box(Vector3(0.09, 0.95, 0.09), Vector3(sx, 0.47, sz), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	var tarp_tints := [Color(0.75, 0.78, 0.60), Color(0.62, 0.68, 0.78), Color(0.78, 0.68, 0.55)]
	b.box(Vector3(3.7, 0.06, 2.6), Vector3(0, 2.48, 0), ZHM.tinted("cloth_tarp", tarp_tints[rng.randi() % tarp_tints.size()]), Vector3(0.15, 0, 0.09), false)
	b.box(Vector3(3.4, 0.15, 0.08), Vector3(0, 2.28, 1.08), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	make_label("NO MARKET TODAY", Vector3(0, 2.06, 1.12), 0.0045, Color(0.85, 0.80, 0.68), root, 64)
	var produce_tints := [Color(1.3, 0.5, 0.4), Color(0.7, 0.9, 0.5), Color(0.9, 0.75, 0.45)]
	for i in 7:
		b.sphere(Vector3(rng.randf_range(-1.3, 1.3), 1.05, rng.randf_range(-0.7, 0.7)), Vector3(0.12, 0.12, 0.12), ZHM.tinted("cloth_tarp", produce_tints[i % 3]), Vector3.ZERO)
	var crate := make_crates(rng, 2)
	crate.position = Vector3(2.0, 0, 0.4)
	root.add_child(crate)
	return root


static func make_signpost(entries: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "Signpost"
	var b := Builder.new(root)
	b.cyl(0.07, 0.10, 3.1, Vector3(0, 1.55, 0), ZHM.mat("wood_dark"), Vector3.ZERO, true, 8)
	b.sphere(Vector3(0, 3.18, 0), Vector3(0.17, 0.17, 0.17), ZHM.mat("wood_dark"))
	for i in entries.size():
		var entry: Array = entries[i]
		var text := str(entry[0])
		var yaw := deg_to_rad(float(entry[1]))
		var y := 2.78 - float(i) * 0.44
		var pivot := b.pivot(Vector3(0, y, 0), Vector3(0, yaw, 0))
		b.box(Vector3(1.75, 0.30, 0.05), Vector3(0, 0, 0.82), ZHM.mat("wood_plank"), Vector3.ZERO, false, pivot)
		make_label(text, Vector3(0, 0, 0.86), 0.0042, Color(0.88, 0.84, 0.72), pivot, 56)
	return root


static func make_warning_sign(text: String) -> Node3D:
	var root := Node3D.new()
	root.name = "WarningSign"
	var b := Builder.new(root)
	b.cyl(0.045, 0.055, 2.7, Vector3(0, 1.35, 0), ZHM.mat("metal_grey"), Vector3.ZERO, true, 8)
	b.box(Vector3(0.88, 0.88, 0.05), Vector3(0, 2.42, -0.015), ZHM.mat("metal_dark"), Vector3(0, 0, PI * 0.25), false)
	b.box(Vector3(0.80, 0.80, 0.05), Vector3(0, 2.42, 0.015), ZHM.mat("sign_yellow"), Vector3(0, 0, PI * 0.25), false)
	b.box(Vector3(1.2, 0.42, 0.045), Vector3(0, 1.72, 0.02), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	make_label(text, Vector3(0, 1.72, 0.06), 0.0042, Color(0.90, 0.86, 0.74), root, 56)
	return root


static func make_cemetery_gate(width := 6.0) -> Node3D:
	var root := Node3D.new()
	root.name = "CemeteryGate"
	var b := Builder.new(root)
	for sx in [-1.0, 1.0]:
		var px := sx * width * 0.5
		b.box(Vector3(0.68, 2.7, 0.68), Vector3(px, 1.35, 0), ZHM.mat("stone"))
		b.cyl(0.03, 0.62, 0.52, Vector3(px, 2.96, 0), ZHM.mat("stone"), Vector3(0, PI * 0.25, 0), false, 4)
		b.sphere(Vector3(px, 3.34, 0), Vector3(0.30, 0.30, 0.30), ZHM.mat("stone"))
	b.box(Vector3(width + 0.9, 0.18, 0.30), Vector3(0, 2.78, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	b.box(Vector3(width * 0.66, 0.58, 0.06), Vector3(0, 2.36, 0.17), ZHM.mat("wood_plank"), Vector3.ZERO, false)
	make_label("RAVENWOOD CEMETERY", Vector3(0, 2.36, 0.23), 0.0062, Color(0.88, 0.84, 0.72), root, 64)
	return root


static func make_debris_pile(rng: RandomNumberGenerator, burnt := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Debris"
	var b := Builder.new(root, false)
	var mats: Array = [ZHM.mat("wood_burnt"), ZHM.mat("concrete_dark"), ZHM.mat("wood_dark")] if burnt else [ZHM.mat("wood_plank"), ZHM.mat("concrete"), ZHM.mat("wood_dark")]
	for i in 7:
		var ang := rng.randf_range(0, TAU)
		var rad := rng.randf_range(0.15, 1.15)
		var sz := Vector3(rng.randf_range(0.7, 1.9), rng.randf_range(0.07, 0.22), rng.randf_range(0.3, 0.7))
		b.box(sz, Vector3(cos(ang) * rad, rng.randf_range(0.08, 0.38), sin(ang) * rad), mats[i % mats.size()], Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0, TAU), rng.randf_range(-0.2, 0.2)), false)
	for i in 3:
		b.sphere(Vector3(rng.randf_range(-1.0, 1.0), 0.14, rng.randf_range(-1.0, 1.0)), Vector3(rng.randf_range(0.4, 0.7), rng.randf_range(0.25, 0.4), rng.randf_range(0.4, 0.6)), mats[1], Vector3(0, rng.randf_range(0, TAU), 0))
	return root


static func make_rock_pile(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "RockPile"
	var b := Builder.new(root, false)
	for i in 5:
		var ang := TAU * float(i) / 5.0 + rng.randf_range(-0.3, 0.3)
		var rad := rng.randf_range(0.2, 0.9)
		var scl := Vector3(rng.randf_range(0.8, 1.6), rng.randf_range(0.5, 0.9), rng.randf_range(0.8, 1.4))
		b.sphere(Vector3(cos(ang) * rad, scl.y * 0.30, sin(ang) * rad), scl, ZHM.tinted("stone", Color(0.8, 0.8, 0.82)), Vector3(0, rng.randf_range(0, TAU), 0))
	return root


static func make_dock(rng: RandomNumberGenerator, length := 9.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Dock"
	var b := Builder.new(root)
	var plank_count := int(length / 0.55)
	for i in plank_count:
		if rng.randf() < 0.07:
			continue
		var mat: Material = ZHM.mat("wood_dark") if i % 2 == 0 else ZHM.mat("wood_plank")
		b.box(Vector3(2.0, 0.07, 0.50), Vector3(rng.randf_range(-0.03, 0.03), 0.35, float(i) * 0.55), mat, Vector3(0, rng.randf_range(-0.03, 0.03), 0))
	for pz in [0.8, 3.0, 5.2, 7.4, length - 0.6]:
		for sx in [-0.9, 0.9]:
			b.cyl(0.07, 0.08, 1.8, Vector3(sx, -0.45, pz), ZHM.mat("bark"), Vector3.ZERO, false, 7)
	b.box(Vector3(2.5, 0.08, 1.7), Vector3(0, 0.36, length + 0.4), ZHM.mat("wood_plank"))
	# Half-sunk rowboat at the end.
	var boat := Node3D.new()
	root.add_child(boat)
	boat.position = Vector3(1.9, 0.02, length + 0.6)
	boat.rotation = Vector3(0, 0.55, 0.10)
	var bb := Builder.new(boat, false)
	bb.box(Vector3(1.05, 0.22, 2.7), Vector3(0, 0, 0), ZHM.mat("wood_dark"), Vector3.ZERO, false)
	bb.box(Vector3(0.07, 0.42, 2.5), Vector3(-0.52, 0.24, 0), ZHM.mat("wood_plank"), Vector3(0, 0, 0.28), false)
	bb.box(Vector3(0.07, 0.42, 2.5), Vector3(0.52, 0.24, 0), ZHM.mat("wood_plank"), Vector3(0, 0, -0.28), false)
	bb.box(Vector3(0.95, 0.06, 0.4), Vector3(0, 0.20, -0.4), ZHM.mat("wood_plank"), Vector3.ZERO, false)
	bb.cyl(0.025, 0.025, 1.8, Vector3(0.75, 0.25, 0.3), ZHM.mat("wood_dark"), Vector3(0, 0.4, PI * 0.5), false, 6)
	return root


static func make_crane(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.name = "Crane"
	var b := Builder.new(root)
	var rust: Material = ZHM.mat("metal_rust")
	for sx in [-1.05, 1.05]:
		b.box(Vector3(0.85, 0.72, 3.8), Vector3(sx, 0.38, 0), ZHM.mat("metal_dark"))
	b.cyl(1.55, 1.65, 0.55, Vector3(0, 1.0, 0), rust, Vector3.ZERO, true, 12)
	b.box(Vector3(1.45, 1.35, 1.55), Vector3(0.75, 1.95, 0.85), rust)
	b.box(Vector3(1.25, 0.6, 0.06), Vector3(0.75, 2.25, 1.65), ZHM.mat("glass_dark"), Vector3.ZERO, false)
	# Lattice mast.
	for sx in [-0.9, 0.9]:
		for sz in [-0.9, 0.9]:
			b.beam(Vector3(sx, 1.2, sz), Vector3(sx * 0.5, 7.6, sz * 0.5), 0.09, rust)
	for i in 4:
		var ty := 2.6 + float(i) * 1.5
		var spread := lerpf(0.9, 0.45, float(i) / 3.0)
		b.box(Vector3(spread * 2.0 + 0.18, 0.09, 0.09), Vector3(0, ty, spread), rust, Vector3.ZERO, false)
		b.box(Vector3(spread * 2.0 + 0.18, 0.09, 0.09), Vector3(0, ty, -spread), rust, Vector3.ZERO, false)
		b.box(Vector3(0.09, 0.09, spread * 2.0 + 0.18), Vector3(spread, ty, 0), rust, Vector3.ZERO, false)
		b.box(Vector3(0.09, 0.09, spread * 2.0 + 0.18), Vector3(-spread, ty, 0), rust, Vector3.ZERO, false)
	# Jib toward +Z, counter-jib back, tie bars.
	b.beam(Vector3(0, 7.2, 0.3), Vector3(0, 10.6, 11.5), 0.11, rust)
	b.beam(Vector3(0, 7.2, -0.3), Vector3(0, 8.4, -4.2), 0.10, rust)
	b.beam(Vector3(0, 7.6, 0), Vector3(0, 10.45, 11.2), 0.028, ZHM.mat("metal_dark"))
	b.box(Vector3(1.25, 1.5, 0.85), Vector3(0, 6.55, -4.05), ZHM.mat("concrete_dark"))
	# Cable, hook and a suspended concrete block.
	b.cyl(0.025, 0.025, 5.2, Vector3(0, 7.55, 10.6), ZHM.mat("plastic_black"), Vector3.ZERO, false, 5)
	b.box(Vector3(0.42, 0.55, 0.42), Vector3(0, 4.75, 10.6), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	b.box(Vector3(1.7, 1.15, 1.15), Vector3(0, 3.85, 10.6), ZHM.mat("concrete"), Vector3(0, 0.2, 0.07), false)
	return root


static func make_pickup(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Pickup"
	var area := Area3D.new()
	area.name = "Area"
	area.collision_layer = 8
	area.collision_mask = 2
	area.set_meta("kind", kind)
	area.add_to_group("pickups")
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.05
	cs.shape = sph
	cs.position = Vector3(0, 0.9, 0)
	area.add_child(cs)
	root.add_child(area)
	var spinner := Node3D.new()
	spinner.name = "Spinner"
	spinner.position = Vector3(0, 0.95, 0)
	root.add_child(spinner)
	var b := Builder.new(spinner, false)
	if kind == "shells":
		b.box(Vector3(0.54, 0.27, 0.38), Vector3(0, -0.16, 0), ZHM.mat("ammo_green"), Vector3.ZERO, false)
		b.box(Vector3(0.58, 0.07, 0.42), Vector3(0, 0.01, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false)
		for i in 4:
			b.cyl(0.033, 0.036, 0.18, Vector3(-0.17 + float(i) * 0.115, 0.13, 0.10), ZHM.mat("shell_red"), Vector3.ZERO, false, 8)
		b.box(Vector3(0.05, 0.12, 0.05), Vector3(-0.20, 0.0, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false)
		b.box(Vector3(0.05, 0.12, 0.05), Vector3(0.20, 0.0, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false)
		b.box(Vector3(0.45, 0.05, 0.05), Vector3(0, 0.06, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false)
	elif kind == "pistol":
		b.box(Vector3(0.40, 0.21, 0.30), Vector3(0, -0.14, 0), ZHM.mat("ammo_green"), Vector3.ZERO, false)
		b.box(Vector3(0.44, 0.06, 0.34), Vector3(0, -0.01, 0), ZHM.mat("metal_dark"), Vector3.ZERO, false)
		for i in 5:
			b.cyl(0.018, 0.020, 0.08, Vector3(-0.14 + float(i) * 0.07, 0.06, 0.06), ZHM.mat("brass"), Vector3.ZERO, false, 6)
	else:  # health
		b.box(Vector3(0.54, 0.36, 0.40), Vector3(0, -0.10, 0), ZHM.mat("medkit_white"), Vector3.ZERO, false)
		b.box(Vector3(0.34, 0.11, 0.03), Vector3(0, -0.10, 0.215), ZHM.mat("medkit_cross"), Vector3.ZERO, false)
		b.box(Vector3(0.11, 0.34, 0.03), Vector3(0, -0.10, 0.215), ZHM.mat("medkit_cross"), Vector3.ZERO, false)
		b.box(Vector3(0.34, 0.03, 0.11), Vector3(0, 0.095, 0), ZHM.mat("medkit_cross"), Vector3.ZERO, false)
		b.box(Vector3(0.11, 0.03, 0.34), Vector3(0, 0.095, 0), ZHM.mat("medkit_cross"), Vector3.ZERO, false)
	var texts := {"shells": "SHELLS", "pistol": "+ AMMO", "health": "+ HEALTH"}
	var label := make_label(texts.get(kind, kind), Vector3(0, 1.72, 0), 0.005, Color(0.92, 0.88, 0.76) if kind != "health" else Color(0.95, 0.55, 0.5), root, 56)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	return root


