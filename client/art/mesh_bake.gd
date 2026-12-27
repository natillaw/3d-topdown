extends RefCounted
## Redondea las mallas low poly. Se usa al hornear (client/art/bake.gd), no en mitad de la partida.
## Salida indexada con: NORMAL suavizada, TANGENT = normal soldada (para el contorno),
## CUSTOM0 = posición de reposo y CUSTOM1 = normal de reposo (para que la pincelada no resbale).

const SMOOTH_CREASE := 62.0
const ROUND_CREASE := 100.0


## `crease`: ángulo desde el que una arista queda viva. `subdivide` parte cada triángulo en cuatro.
static func treat(source: Mesh, crease_degrees := ROUND_CREASE, subdivide := true) -> ArrayMesh:
	var surfaces: Array = []
	for s in source.get_surface_count():
		surfaces.append(_unindex(source.surface_get_arrays(s)))
	_face_normals(surfaces)
	if subdivide:
		var welded := _weld(surfaces)
		for data: Dictionary in surfaces:
			_subdivide(data, welded)
		_face_normals(surfaces)
	var all := _weld(surfaces)
	var out := ArrayMesh.new()
	var crease := cos(deg_to_rad(crease_degrees))
	for data: Dictionary in surfaces:
		_add_surface(out, data, all, crease)
	return out


static func _add_surface(out: ArrayMesh, data: Dictionary, all: Dictionary, crease: float) -> void:
	var verts: PackedVector3Array = data.v
	var per: int = data.per
	var v := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var rest := PackedFloat32Array()
	var rest_normals := PackedFloat32Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var seen := {}
	for i in verts.size():
		var face: Vector3 = data.n[i]
		var sum := Vector3.ZERO
		var every := Vector3.ZERO
		for other: Vector3 in all[_key(verts[i])]:
			every += other
			if face.dot(other) > crease:
				sum += other
		var normal := face if sum.length_squared() < 0.0001 else sum.normalized()
		every = every.normalized() if every.length_squared() > 0.0001 else face
		var skin: Array = []
		for k in per:
			skin.append(data.b[i * per + k])
			skin.append(data.w[i * per + k])
		var key := [_key(verts[i]), Vector3i((normal * 500.0).round()), skin]
		if not seen.has(key):
			seen[key] = v.size()
			v.append(verts[i])
			normals.append(normal)
			tangents.append_array([every.x, every.y, every.z, 1.0])
			rest.append_array([verts[i].x, verts[i].y, verts[i].z])
			rest_normals.append_array([normal.x, normal.y, normal.z])
			for k in per:
				bones.append(data.b[i * per + k])
				weights.append(data.w[i * per + k])
		indices.append(seen[key])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_CUSTOM0] = rest
	arrays[Mesh.ARRAY_CUSTOM1] = rest_normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var flags: int = (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	if per > 0:
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		if per == 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)


static func _unindex(arrays: Array) -> Dictionary:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if index.is_empty():
		index = PackedInt32Array(range(verts.size()))
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var per := 0
	if arrays[Mesh.ARRAY_BONES] != null and arrays[Mesh.ARRAY_BONES].size() > 0:
		per = arrays[Mesh.ARRAY_BONES].size() / verts.size()
	var data := {"v": PackedVector3Array(), "n": PackedVector3Array(), "src": PackedVector3Array(), "per": per}
	for i in index:
		data.v.append(verts[i])
		data.src.append(arrays[Mesh.ARRAY_NORMAL][i])
		for k in per:
			bones.append(arrays[Mesh.ARRAY_BONES][i * per + k])
			weights.append(arrays[Mesh.ARRAY_WEIGHTS][i * per + k])
	data.b = bones
	data.w = weights
	return data


## Normal geométrica de cada triángulo, orientada como la que traía la malla.
static func _face_normals(surfaces: Array) -> void:
	for data: Dictionary in surfaces:
		var v: PackedVector3Array = data.v
		var n := PackedVector3Array()
		n.resize(v.size())
		for i in range(0, v.size(), 3):
			var face := (v[i + 2] - v[i]).cross(v[i + 1] - v[i]).normalized()
			if face.dot(data.src[i] + data.src[i + 1] + data.src[i + 2]) < 0.0:
				face = -face
			n[i] = face
			n[i + 1] = face
			n[i + 2] = face
		data.n = n


static func _key(p: Vector3) -> Vector3i:
	return Vector3i((p * 4000.0).round())


## posición -> normales de cara que la tocan (una por dirección, para no pesar por triangulación).
static func _weld(surfaces: Array) -> Dictionary:
	var map := {}
	for data: Dictionary in surfaces:
		for i in data.v.size():
			var key := _key(data.v[i])
			if not map.has(key):
				map[key] = []
			var list: Array = map[key]
			var known := false
			for other: Vector3 in list:
				if other.dot(data.n[i]) > 0.999:
					known = true
					break
			if not known:
				list.append(data.n[i])
	return map


static func _soft_normal(welded: Dictionary, p: Vector3) -> Vector3:
	var sum := Vector3.ZERO
	for n: Vector3 in welded[_key(p)]:
		sum += n
	return sum.normalized()


## Cada triángulo en cuatro; los puntos medios siguen la curva PN (redondea sin abrir grietas).
static func _subdivide(data: Dictionary, welded: Dictionary) -> void:
	var v: PackedVector3Array = data.v
	var per: int = data.per
	var out := {"v": PackedVector3Array(), "src": PackedVector3Array(), "b": PackedInt32Array(),
			"w": PackedFloat32Array()}
	for i in range(0, v.size(), 3):
		var corners: Array = []
		for k in 3:
			corners.append({"p": v[i + k], "s": _skin(data, i + k)})
		for k in 3:
			var a: Vector3 = v[i + k]
			var b: Vector3 = v[i + (k + 1) % 3]
			var na := _soft_normal(welded, a)
			var nb := _soft_normal(welded, b)
			var mid := (a + b) * 0.5 - (na * (b - a).dot(na) + nb * (a - b).dot(nb)) * 0.125 * 0.8
			var skin := {}
			for source: Dictionary in [corners[k]["s"], _skin(data, i + (k + 1) % 3)]:
				for bone: int in source:
					skin[bone] = skin.get(bone, 0.0) + source[bone] * 0.5
			corners.append({"p": mid, "s": skin})
		for tri: Array in [[0, 3, 5], [3, 1, 4], [5, 4, 2], [3, 4, 5]]:
			for c: int in tri:
				out.v.append(corners[c]["p"])
				out.src.append(data.n[i])
				if per > 0:
					var skin: Dictionary = corners[c]["s"]
					var bones := skin.keys()
					bones.sort_custom(func(x: int, y: int) -> bool: return skin[x] > skin[y])
					var total := 0.0
					for k in mini(per, bones.size()):
						total += skin[bones[k]]
					for k in per:
						out.b.append(bones[k] if k < bones.size() else 0)
						out.w.append(skin[bones[k]] / total if k < bones.size() else 0.0)
	data.v = out.v
	data.src = out.src
	data.b = out.b
	data.w = out.w


static func _skin(data: Dictionary, vertex: int) -> Dictionary:
	var skin := {}
	for k in int(data.per):
		var weight: float = data.w[vertex * data.per + k]
		if weight > 0.0:
			var bone: int = data.b[vertex * data.per + k]
			skin[bone] = skin.get(bone, 0.0) + weight
	return skin
