extends RefCounted
## Geometría del diorama, hecha a mano en código. Todo se coloca en coordenadas "de pantalla":
## x = derecha, y = hacia la cámara (la cámara del juego mira con un giro de 45°).

const MeshTools := preload("res://tools/styles/mesh_tools.gd")

const RIVER := [Vector2(-11.0, -2.4), Vector2(-7.4, -0.7), Vector2(-5.2, 1.4), Vector2(-4.3, 3.8),
		Vector2(-2.6, 5.8), Vector2(-1.8, 9.5)]
const PATH := [Vector2(-0.6, 10.0), Vector2(0.4, 5.0), Vector2(0.0, 1.4), Vector2(1.6, -0.8),
		Vector2(4.2, -1.6), Vector2(5.3, -2.6)]
const RIVER_HALF := 1.25

var role_of: Dictionary = {}  # MeshInstance3D -> rol
var mode := "flat"
var root: Node3D
var rng := RandomNumberGenerator.new()
var _parts := {}  # rol -> {v, n}


static func at(x: float, y: float, height := 0.0) -> Vector3:
	var k := sqrt(0.5)
	return Vector3((x + y) * k, height, (y - x) * k)


static func screen_of(p: Vector3) -> Vector2:
	var k := sqrt(0.5)
	return Vector2((p.x - p.z) * k, (p.x + p.z) * k)


static func _distance(p: Vector2, line: Array) -> float:
	var best := 1e9
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		best = minf(best, p.distance_to(q))
	return best


func build(parent: Node3D, geometry: String) -> void:
	root = parent
	mode = geometry
	rng.seed = 7
	_ground()
	_water()
	_rocks()
	_tree(at(-4.9, -3.6), 1.0, "foliage_red")
	_tree(at(0.7, -5.0), 0.85, "foliage")
	_tree(at(-8.6, -4.6), 0.8, "foliage")
	_house()
	_flora()
	_fence()
	_commit()


# ── Constructor de piezas ────────────────────────────────────────────────

func _tri(role: String, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	if not _parts.has(role):
		_parts[role] = {"v": PackedVector3Array(), "n": PackedVector3Array()}
	n = n.normalized()
	_parts[role].v.append_array([a, b, c])
	_parts[role].n.append_array([n, n, n])


## Une anillos de puntos con el mismo número de vértices y tapa los extremos.
func _loft(role: String, rings: Array, caps := true) -> void:
	var centers: Array[Vector3] = []
	for ring: Array in rings:
		var c := Vector3.ZERO
		for p: Vector3 in ring:
			c += p
		centers.append(c / ring.size())
	var count: int = rings[0].size()
	for i in rings.size() - 1:
		var inside := (centers[i] + centers[i + 1]) * 0.5
		for j in count:
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][(j + 1) % count]
			var c: Vector3 = rings[i + 1][(j + 1) % count]
			var d: Vector3 = rings[i + 1][j]
			_tri(role, a, b, c, inside)
			_tri(role, a, c, d, inside)
	if caps:
		for end: int in [0, rings.size() - 1]:
			var other := 1 if end == 0 else rings.size() - 2
			for j in count:
				_tri(role, rings[end][j], rings[end][(j + 1) % count], centers[end], centers[other])


func _ring(center: Vector3, rx: float, rz: float, n := 8, turn := 0.0, jitter := 0.0) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * (i + turn) / n
		var k := 1.0 + rng.randf_range(-jitter, jitter)
		out.append(center + Vector3(cos(a) * rx * k, 0, sin(a) * rz * k))
	return out


func _box(role: String, center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var rings: Array = []
	for y: float in [-0.5, 0.5]:
		var ring: Array = []
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			ring.append(center + basis * (Vector3(c.x, y, c.y) * size))
		rings.append(ring)
	_loft(role, rings)


## Bola irregular (icosfera deformada). `keep` recorta por debajo de esa altura local.
func _blob(role: String, center: Vector3, radius: Vector3, rough := 0.12, level := 1, floor_y := -99.0) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t),
			Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1),
			Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append(v.normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
			[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11],
			[6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for step in level:
		var mids := {}
		var next: Array = []
		for f: Array in faces:
			var m: Array = []
			for k in 3:
				var a: int = f[k]
				var b: int = f[(k + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not mids.has(key):
					mids[key] = verts.size()
					verts.append((verts[a] + verts[b]).normalized())
				m.append(mids[key])
			next.append_array([[f[0], m[0], m[2]], [f[1], m[1], m[0]], [f[2], m[2], m[1]], [m[0], m[1], m[2]]])
		faces = next
	var points: Array[Vector3] = []
	for v in verts:
		var p := v * radius * (1.0 + rng.randf_range(-rough, rough))
		p.y = maxf(p.y, floor_y)
		points.append(center + p)
	for f: Array in faces:
		_tri(role, points[f[0]], points[f[1]], points[f[2]], center)


## Lámina de dos caras (hojas, briznas, pétalos).
func _leaf(role: String, points: Array, normal: Vector3) -> void:
	for i in range(1, points.size() - 1):
		var c: Vector3 = (points[0] + points[i] + points[i + 1]) / 3.0
		_tri(role, points[0], points[i], points[i + 1], c - normal)
		_tri(role, points[0], points[i], points[i + 1], c + normal)


func _commit() -> void:
	for role: String in _parts:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _parts[role].v
		arrays[Mesh.ARRAY_NORMAL] = _parts[role].n
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# Las láminas y las piezas rectas no se subdividen; lo orgánico sí.
		var organic := role in ["rock", "moss", "wood", "foliage", "foliage_red", "leaves", "leaves_red"]
		var treated := MeshTools.treat(mesh, mode, organic and role not in ["leaves", "leaves_red", "wood"])
		_instance(treated, role)


func _instance(mesh: Mesh, role: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	root.add_child(mi)
	role_of[mi] = role
	return mi


# ── Suelo y agua ─────────────────────────────────────────────────────────

func _height(p: Vector2) -> float:
	var d := _distance(p, RIVER) + 0.12 * sin(p.x * 3.1) * sin(p.y * 2.3)
	var bed := -0.5 * (1.0 - smoothstep(RIVER_HALF - 0.45, RIVER_HALF + 0.25, d))
	var bumps := 0.035 * sin(p.x * 1.7 + 1.3) * sin(p.y * 1.3) if _distance(p, PATH) > 1.2 else 0.0
	return bed + bumps * smoothstep(RIVER_HALF + 0.2, RIVER_HALF + 1.2, d)


## Rejilla de suelo. COLOR.r = camino, COLOR.g = orilla; la mezcla la hace el material.
func _grid(role: String, step: float, height: Callable, color: Callable, keep: Callable) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGB_FLOAT)
	var half := 15.0
	var n := int(half * 2.0 / step)
	var index := 0
	for j in n:
		for i in n:
			var quad: Array[Vector2] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				quad.append(Vector2(-half + (i + c.x) * step, -half + (j + c.y) * step))
			if not keep.call((quad[0] + quad[2]) * 0.5):
				continue
			for p in quad:
				var h: float = height.call(p)
				var e := 0.1
				var normal := Vector3(float(height.call(p - Vector2(e, 0))) - float(height.call(p + Vector2(e, 0))),
						2 * e, 0.0)
				var dz := float(height.call(p - Vector2(0, e))) - float(height.call(p + Vector2(0, e)))
				var world_normal := at(normal.x, dz) + Vector3.UP * normal.y
				st.set_normal(world_normal.normalized())
				st.set_color(color.call(p))
				var w := at(p.x, p.y, h)
				st.set_custom(0, Color(w.x, w.y, w.z))
				st.set_custom(1, Color(0, 1, 0))
				st.add_vertex(w)
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.add_index(index + k)
			index += 4
	_instance(st.commit(), role)


func _ground() -> void:
	var colors := func(p: Vector2) -> Color:
		var path := 1.0 - smoothstep(0.35, 1.15, _distance(p, PATH))
		var bank := 1.0 - smoothstep(RIVER_HALF - 0.1, RIVER_HALF + 0.7, _distance(p, RIVER))
		return Color(path, bank, 0.0)
	_grid_custom("grass", colors)


func _grid_custom(role: String, color: Callable) -> void:
	_grid(role, 0.2, _height, color, func(_p: Vector2) -> bool: return true)


func _water() -> void:
	var color := func(p: Vector2) -> Color:
		return Color(clampf(_distance(p, RIVER) / RIVER_HALF, 0.0, 1.0), 0.0, 0.0)
	_grid("water", 0.2, func(_p: Vector2) -> float: return -0.14, color,
			func(p: Vector2) -> bool: return _distance(p, RIVER) < RIVER_HALF + 0.35)


# ── Rocas, árboles, casa y plantas ───────────────────────────────────────

func _rock(p: Vector3, r: Vector3) -> void:
	var state := rng.state
	_blob("rock", p, r, 0.13, 1, -r.y * 0.35)
	# Musgo: la mitad de arriba de la misma bola, un poco inflada y con el borde irregular.
	rng.state = state
	var before := 0
	if _parts.has("moss"):
		before = _parts.moss.v.size()
	_blob("moss", p, r * 1.045, 0.13, 1, -r.y * 0.35)
	var v: PackedVector3Array = _parts.moss.v
	var n: PackedVector3Array = _parts.moss.n
	var keep_v := v.slice(0, before)
	var keep_n := n.slice(0, before)
	for i in range(before, v.size(), 3):
		var c := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		if c.y - p.y > r.y * (0.34 + 0.18 * sin(c.x * 9.0) * sin(c.z * 8.0)):
			keep_v.append_array(v.slice(i, i + 3))
			keep_n.append_array(n.slice(i, i + 3))
	_parts.moss.v = keep_v
	_parts.moss.n = keep_n


func _rocks() -> void:
	_rock(at(-5.9, -0.7, 0.3), Vector3(0.95, 0.72, 0.85))
	_rock(at(-4.6, -1.3, 0.15), Vector3(0.55, 0.45, 0.6))
	_rock(at(3.9, 2.6, 0.22), Vector3(0.8, 0.6, 0.7))
	for stone: Vector3 in [Vector3(-3.0, 3.6, 0.22), Vector3(-5.6, 3.3, 0.3), Vector3(-3.9, 1.9, 0.16),
			Vector3(3.0, 3.2, 0.2), Vector3(-1.4, 5.4, 0.18), Vector3(-7.1, 0.3, 0.24)]:
		_blob("rock", at(stone.x, stone.y, stone.z * 0.2), Vector3(stone.z, stone.z * 0.7, stone.z), 0.18, 0)


func _tree(base: Vector3, size: float, crown: String) -> void:
	var rings: Array = []
	for row: Array in [[0.0, 0.52, 0.0], [0.18, 0.34, 0.0], [0.7, 0.27, 0.05], [1.35, 0.23, 0.14], [1.9, 0.19, 0.12],
			[2.35, 0.1, 0.06]]:
		rings.append(_ring(base + Vector3(row[2], row[0], row[2] * 0.3) * size, row[1] * size, row[1] * size, 9, 0.0, 0.1))
	_loft("wood", rings)
	for root_dir: float in [0.3, 2.4, 4.2, 5.4]:
		var d := Vector3(cos(root_dir), 0, sin(root_dir))
		_loft("wood", [_ring(base + d * 0.25 * size + Vector3.UP * 0.22 * size, 0.12 * size, 0.12 * size, 5),
				_ring(base + d * 0.75 * size - Vector3.UP * 0.02, 0.04 * size, 0.04 * size, 5)])
	for branch: Vector3 in [Vector3(-0.75, 2.35, 0.2), Vector3(0.8, 2.25, -0.1), Vector3(0.1, 2.5, 0.7)]:
		_loft("wood", [_ring(base + Vector3(0.08, 1.45, 0) * size, 0.14 * size, 0.14 * size, 6),
				_ring(base + branch * size, 0.06 * size, 0.06 * size, 6)])
	var leaves := "leaves_red" if crown == "foliage_red" else "leaves"
	var clumps := [[0.0, 2.95, 0.0, 1.05], [-0.95, 2.55, 0.2, 0.75], [0.95, 2.5, -0.15, 0.72], [0.15, 2.45, 0.85, 0.68],
			[-0.2, 2.6, -0.85, 0.66], [0.35, 3.55, 0.15, 0.62], [-0.6, 3.25, 0.35, 0.58]]
	for clump: Array in clumps:
		var c := base + Vector3(clump[0], clump[1], clump[2]) * size
		var r: float = clump[3] * size
		_blob(crown, c, Vector3(r, r * 0.82, r), 0.1, 1)
		for i in 90:
			var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			if d.y < -0.5:
				continue
			var p := c + d * Vector3(r, r * 0.82, r) * 1.03
			var side := d.cross(Vector3.UP).normalized() * 0.09 * size
			var down := d.cross(side).normalized() * 0.13 * size
			_leaf(leaves, [p - down + d * 0.04, p + side, p + down + d * 0.07, p - side], d)
	for i in 34:  # hojas caídas
		var a := rng.randf() * TAU
		var p := base + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.4, 1.8) * size + Vector3.UP * 0.045
		var u := Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * 0.08
		var w := u.cross(Vector3.UP) * 0.6
		if crown == "foliage_red":
			_leaf(leaves, [p - u, p + w, p + u, p - w], Vector3.UP)


func _house() -> void:
	var c := at(6.3, -4.1)  # las caras +X y +Z quedan a la vista
	var hx := 1.5
	var hz := 1.4
	var h := 2.0
	_box("stone", c + Vector3(0, 0.16, 0), Vector3(hx * 2 + 0.16, 0.32, hz * 2 + 0.16))
	_box("wall", c + Vector3(0, h / 2 + 0.2, 0), Vector3(hx * 2, h, hz * 2))
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
		_box("wood", c + Vector3(corner.x * hx, h / 2 + 0.2, corner.y * hz), Vector3(0.18, h, 0.18))
	for y: float in [0.36, h + 0.14]:
		_box("wood", c + Vector3(0, y, hz), Vector3(hx * 2 + 0.1, 0.13, 0.1))
		_box("wood", c + Vector3(hx, y, 0), Vector3(0.1, 0.13, hz * 2 + 0.1))
	# Ventana cálida en la cara +Z y puerta en la +X.
	var w := c + Vector3(-0.2, 1.3, hz + 0.02)
	_box("wood", w, Vector3(0.95, 0.95, 0.08))
	_box("glow", w + Vector3(0, 0, 0.035), Vector3(0.74, 0.74, 0.04))
	_box("wood", w + Vector3(0, 0, 0.07), Vector3(0.06, 0.76, 0.03))
	_box("wood", w + Vector3(0, 0, 0.07), Vector3(0.76, 0.06, 0.03))
	_box("wood", w + Vector3(0, -0.56, 0.12), Vector3(1.1, 0.16, 0.24))
	for i in 9:
		_blob(["flower_red", "flower_white", "flower_yellow"][i % 3], w + Vector3(-0.44 + i * 0.11, -0.42, 0.14),
				Vector3.ONE * 0.07, 0.2, 0)
		_blob("foliage", w + Vector3(-0.44 + i * 0.11, -0.47, 0.13), Vector3.ONE * 0.08, 0.2, 0)
	_box("wood", c + Vector3(hx + 0.02, 0.95, 0.15), Vector3(0.1, 1.45, 0.85))
	_box("metal", c + Vector3(hx + 0.09, 0.95, -0.14), Vector3(0.06, 0.09, 0.09))
	# Tejado a dos aguas con hileras de tejas, cumbrera a lo largo de Z.
	var eave := h + 0.2
	var rise := 1.25
	var run := hx + 0.35
	var slope := Vector2(run, rise).length()
	var angle := atan2(rise, run)
	for side: float in [1.0, -1.0]:
		var basis := Basis(Vector3.BACK, -angle * side)
		var normal := basis * Vector3.UP
		for row in 6:
			var t := (row + 0.5) / 6.0
			var p := c + Vector3(side * run * (1.0 - t), eave - 0.12 + rise * t, 0) + normal * (0.05 + 0.004 * row)
			for k in 8:
				var z := -hz - 0.25 + (hz * 2 + 0.5) * (k + 0.5) / 8.0 + (0.08 if row % 2 else -0.08)
				_box("roof", p + Vector3(0, 0, z), Vector3(slope / 6.0 + 0.09, 0.09, (hz * 2 + 0.5) / 8.0 - 0.025),
						basis * Basis(Vector3.BACK, side * 0.09))
	_box("wood", c + Vector3(0, eave + rise - 0.02, 0), Vector3(0.2, 0.2, hz * 2 + 0.62))
	for z: float in [hz, -hz]:  # hastiales
		var tri: Array = [c + Vector3(-hx, eave, z), c + Vector3(hx, eave, z), c + Vector3(0, eave + rise - 0.15, z)]
		var back: Array = []
		for p: Vector3 in tri:
			back.append(p - Vector3(0, 0, signf(z) * 0.1))
		_loft("wall", [tri, back])
	_box("wood", c + Vector3(0, eave + 0.45, hz + 0.02), Vector3(0.12, 0.9, 0.08))
	_box("stone", c + Vector3(-0.75, eave + 1.05, -0.5), Vector3(0.42, 0.9, 0.42))


func _fence() -> void:
	for i in 5:
		var p := at(2.6 + i * 0.62, -4.2 + 0.1 * sin(i * 2.0))
		_box("wood", p + Vector3.UP * 0.35, Vector3(0.14, 0.72, 0.14), Basis(Vector3.UP, i * 0.6))
		if i < 4:
			var q := at(2.6 + (i + 1) * 0.62, -4.2 + 0.1 * sin((i + 1) * 2.0))
			var basis := Basis.looking_at(q - p)
			for y: float in [0.28, 0.54]:
				_box("wood", (p + q) * 0.5 + Vector3.UP * y, Vector3(0.06, 0.09, p.distance_to(q)), basis)


func _free_spot(margin := 0.4) -> Vector2:
	while true:
		var p := Vector2(rng.randf_range(-9.5, 9.5), rng.randf_range(-7.0, 7.5))
		if _distance(p, RIVER) > RIVER_HALF + margin and _distance(p, PATH) > 0.85 \
				and not (p.x > 4.2 and p.y < -1.8):
			return p
	return Vector2.ZERO


func _tuft(p: Vector2, size: float, role := "tuft") -> void:
	var base := at(p.x, p.y, _height(p) - 0.01)
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf()
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP) * 0.035 * size
		var tip := base + out * 0.14 * size + Vector3.UP * rng.randf_range(0.14, 0.28) * size
		_leaf(role, [base + out * 0.03 - side, base + out * 0.03 + side, tip], out + Vector3.UP)


func _flower(p: Vector2, role: String) -> void:
	var base := at(p.x, p.y, _height(p))
	var head := base + Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(0.14, 0.27), rng.randf_range(-0.05, 0.05))
	_leaf("tuft", [base + Vector3(-0.012, 0, 0), base + Vector3(0.012, 0, 0), head], Vector3(0, 0, 1))
	for i in 5:
		var a := TAU * i / 5.0
		var d := Vector3(cos(a), 0.12, sin(a))
		var side := Vector3(-sin(a), 0, cos(a)) * 0.04
		_leaf(role, [head, head + d * 0.055 + side, head + d * 0.1, head + d * 0.055 - side], Vector3.UP)
	_blob("flower_yellow" if role != "flower_yellow" else "flower_red", head + Vector3.UP * 0.02,
			Vector3.ONE * 0.028, 0.1, 0)


func _flora() -> void:
	for i in 230:
		_tuft(_free_spot(0.25), rng.randf_range(0.7, 1.25))
	for i in 70:  # juncos en la orilla
		var k := rng.randi_range(0, RIVER.size() - 2)
		var a: Vector2 = RIVER[k]
		var b: Vector2 = RIVER[k + 1]
		var normal := (b - a).orthogonal().normalized() * (1.0 if i % 2 else -1.0)
		_tuft(a.lerp(b, rng.randf()) + normal * (RIVER_HALF + rng.randf_range(0.05, 0.35)), rng.randf_range(1.0, 1.7))
	var clusters := [[-2.6, -2.2, "flower_red"], [-6.6, -2.2, "flower_white"], [2.7, -2.9, "flower_yellow"],
			[3.2, 2.2, "flower_white"], [4.9, 3.0, "flower_red"], [-1.9, 2.9, "flower_yellow"],
			[-3.6, -3.0, "flower_white"], [1.9, 4.2, "flower_red"], [6.6, 0.4, "flower_yellow"],
			[-7.2, 2.6, "flower_red"], [4.9, -1.0, "flower_white"], [-0.6, -3.2, "flower_red"]]
	for cluster: Array in clusters:
		for i in 11:
			var p := Vector2(cluster[0], cluster[1]) + Vector2(rng.randfn(0, 0.3), rng.randfn(0, 0.22))
			if _distance(p, RIVER) > RIVER_HALF:
				_flower(p, cluster[2])
				if i % 3 == 0:
					_tuft(p + Vector2(0.08, 0.05), 0.9)
	for i in 70:  # piedrecitas del camino
		var k := rng.randi_range(0, PATH.size() - 2)
		var p := (PATH[k] as Vector2).lerp(PATH[k + 1], rng.randf()) + Vector2(rng.randfn(0, 0.4), rng.randfn(0, 0.4))
		_blob("rock", at(p.x, p.y, 0.0), Vector3(0.07, 0.035, 0.06) * rng.randf_range(0.6, 1.4), 0.2, 0)
