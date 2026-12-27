extends RefCounted
## Constructor de geometría de escenario: acumula triángulos con su color y clase en una sola
## superficie (material ArtKit.scenery_material()), así cada bloque del mapa es una llamada de dibujo.

enum Kind { PLAIN, METAL, GLOW, PLANT, FLOWER, WINDOW }

var xf := Transform3D.IDENTITY  # dónde se colocan las piezas que se añadan
var rng := RandomNumberGenerator.new()
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedFloat32Array()
static var _spheres := {}  # nivel -> [vértices, caras]


func is_empty() -> bool:
	return _v.is_empty()


func commit() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_CUSTOM2] = _c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	return mesh


func _vertex(p: Vector3, n: Vector3, color: Color, kind: int) -> void:
	_v.append(p)
	_n.append(n)
	_c.append_array([color.r, color.g, color.b, float(kind)])


## Triángulo en coordenadas locales, con sus normales; se orienta solo.
func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, color: Color, kind := 0) -> void:
	var lin := color.srgb_to_linear()
	a = xf * a
	b = xf * b
	c = xf * c
	var basis := xf.basis
	na = (basis * na).normalized()
	nb = (basis * nb).normalized()
	nc = (basis * nc).normalized()
	_vertex(a, na, lin, kind)
	if (c - a).cross(b - a).dot(na + nb + nc) < 0.0:
		_vertex(c, nc, lin, kind)
		_vertex(b, nb, lin, kind)
	else:
		_vertex(b, nb, lin, kind)
		_vertex(c, nc, lin, kind)


## Caja con las aristas suavizadas en la luz (`soft`), como tallada a mano.
func box(center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY, kind := 0, soft := 0.35) -> void:
	var half := size * 0.5
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var face := Vector3.ZERO
			face[axis] = side
			var u := (axis + 1) % 3
			var w := (axis + 2) % 3
			var p: Array[Vector3] = []
			var n: Array[Vector3] = []
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var local := Vector3.ZERO
				local[axis] = side * half[axis]
				local[u] = c.x * half[u]
				local[w] = c.y * half[w]
				var corner := Vector3.ZERO
				corner[axis] = side
				corner[u] = c.x
				corner[w] = c.y
				p.append(center + basis * local)
				n.append(basis * (face.lerp(corner.normalized(), soft)))
			tri(p[0], p[1], p[2], n[0], n[1], n[2], color, kind)
			tri(p[0], p[2], p[3], n[0], n[2], n[3], color, kind)


## Tronco de cono vertical desde `base`, con tapa arriba. `r1` = 0 hace un cono.
func cyl(base: Vector3, r0: float, r1: float, height: float, color: Color, sides := 10, kind := 0, basis := Basis.IDENTITY) -> void:
	var slope := (r0 - r1) / maxf(height, 0.001)
	var up := basis * Vector3.UP
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		var na := basis * (da + Vector3.UP * slope).normalized()
		var nb := basis * (db + Vector3.UP * slope).normalized()
		var p0 := base + basis * (da * r0)
		var p1 := base + basis * (db * r0)
		var q0 := base + basis * (da * r1 + Vector3.UP * height)
		var q1 := base + basis * (db * r1 + Vector3.UP * height)
		tri(p0, p1, q1, na, nb, nb, color, kind)
		if r1 > 0.001:
			tri(p0, q1, q0, na, nb, na, color, kind)
			tri(base + up * height, q0, q1, up, (up * 2.0 + na).normalized(), (up * 2.0 + nb).normalized(), color, kind)


static func _sphere(level: int) -> Array:
	if not _spheres.has(level):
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
		_spheres[level] = [verts, faces]
	return _spheres[level]


## Bola irregular. `floor_y` (relativo al centro) la aplana por debajo.
func ball(center: Vector3, radius: Vector3, color: Color, rough := 0.0, level := 1, kind := 0, floor_y := -99.0) -> void:
	var sphere := _sphere(level)
	var points: Array[Vector3] = []
	var normals: Array[Vector3] = []
	for v: Vector3 in sphere[0]:
		var p := v * radius * (1.0 + rng.randf_range(-rough, rough))
		p.y = maxf(p.y, floor_y)
		points.append(center + p)
		normals.append((v / radius).normalized())
	for f: Array in sphere[1]:
		tri(points[f[0]], points[f[1]], points[f[2]], normals[f[0]], normals[f[1]], normals[f[2]], color, kind)


## Lámina de dos caras (hojas, briznas, pétalos, telas).
func leaf(points: Array, normal: Vector3, color: Color, kind := Kind.PLANT, both := true) -> void:
	var n := normal.normalized()
	for i in range(1, points.size() - 1):
		tri(points[0], points[i], points[i + 1], n, n, n, color, kind)
		if not both:  # hoja pegada a una copa: la cara de atrás nunca se ve
			continue
		# La cara de atrás comparte la normal (hacia la luz) para que no se vea negra.
		var a: Vector3 = xf * (points[0] as Vector3)
		var b: Vector3 = xf * (points[i] as Vector3)
		var c: Vector3 = xf * (points[i + 1] as Vector3)
		var lin := color.srgb_to_linear()
		var wn := (xf.basis * n).normalized()
		if (c - a).cross(b - a).dot(wn) < 0.0:
			var t := b
			b = c
			c = t
		for p: Vector3 in [a, c, b]:
			_vertex(p, wn, lin, kind)
