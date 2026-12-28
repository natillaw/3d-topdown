class_name Wearables
extends RefCounted
## Prendas y trastos sueltos colgados de los huesos: capuchas, gorros, cintas, el sombrero del mago y las
## armas guardadas a la espalda o al cinto. Todo hecho con ArtKit o con los modelos que ya hay.

const MageFx := preload("res://client/fx/mage_fx.gd")
const MODELS := "res://assets/models/lowpoly/%s.glb"
const HEAD := "wear_head"
const CARRY := "wear_carry"
const HAIR_CUT := 0.186  # altura sobre el hueso de la cabeza a la que queda el borde de gorros y sombreros

static var _meshes := {}
static var _trimmed := {}


## Quita lo que colgara de ese grupo (HEAD o CARRY).
static func clear(character: LowpolyCharacter, group: String) -> void:
	for child in character.skeleton.get_children():
		if child.has_meta(group):
			if child is MeshInstance3D:  # el pelo recortado
				character.meshes.erase(child)
			character.skeleton.remove_child(child)
			child.queue_free()


## `kind`: "hood", "cap", "hat", "feather", "band", "bandana", "wizard" o, según la clase, "cowl" (capucha de cuero),
## "point" (gorro de punta con pluma) o "coif" (cofia de malla con casquete). `gem`: color de la rareza o null.
## Deja la cara a la vista y recorta el pelo que atravesaría la prenda.
static func headwear(character: LowpolyCharacter, kind: String, color: Color, dark: Color, gem: Variant) -> void:
	var holder := _holder(character, "Head", HEAD)
	var size := 0.96 if character.sex == "female" else 1.0
	var cloth := _paint("cloth" if kind in ["hood", "bandana", "band"] else "leather", color)
	var trim := _paint("leather", dark)
	var front := Vector3(0, 0.215, 0.15)  # donde va la gema de la rareza
	match kind:
		"wizard":
			for piece: Array in MageFx.hat_pieces():
				_add(holder, character, "Head", piece[0], piece[1], piece[2] * size, Basis(Vector3.RIGHT, piece[3]))
			front = Vector3(0, 0.26, 0.155)
		"hood":
			_add(holder, character, "Head", _hood(), cloth, Vector3(0, 0.135, -0.012) * size, Basis.from_scale(Vector3.ONE * size))
			_add(holder, character, "Head", _tube(0.105, 0.2, 0.11), cloth, Vector3(0, -0.075, -0.02) * size, Basis.from_scale(Vector3(size, size, size * 0.82)))
			front = Vector3(0, 0.287, 0.11)
		"cowl", "coif":
			var mail := kind == "coif"
			var skin := _paint("metal" if mail else "leather", color)
			_add(holder, character, "Head", _hood(), skin, Vector3(0, 0.135, -0.012) * size, Basis.from_scale(Vector3.ONE * size * 1.02))
			_add(holder, character, "Head", _tube(0.105, 0.15 if mail else 0.2, 0.09 if mail else 0.11), skin, Vector3(0, -0.065, -0.02) * size,
					Basis.from_scale(Vector3(size, size, size * 0.82)))
			if mail:  # casquete de acero encima de la malla
				var steel := _paint("metal", dark)
				_add(holder, character, "Head", _dome(0.162, 0.125), steel, Vector3(0, 0.19, -0.012) * size, Basis.from_scale(Vector3(size, size, size * 1.04)))
				_add(holder, character, "Head", _ring(0.15, 0.172), steel, Vector3(0, 0.195, -0.012) * size, Basis.from_scale(Vector3(size, size * 0.8, size * 1.04)))
			else:  # pico que cae hacia atrás
				_add(holder, character, "Head", _tube(0.006, 0.085, 0.15), skin, Vector3(0, 0.215, -0.17) * size, Basis(Vector3.RIGHT, -2.0))
			front = Vector3(0, 0.3, 0.115)
		"point":  # gorro de punta, sin visera, con la vuelta doblada y una pluma
			var felt := _paint("leather", color)
			var scale := Basis.from_scale(Vector3(size, size, size * 1.06))
			_add(holder, character, "Head", _dome(0.142, 0.11), felt, Vector3(0, 0.17, 0.004) * size, scale)
			_add(holder, character, "Head", _tube(0.01, 0.13, 0.23), felt, Vector3(0, 0.3, -0.06) * size, Basis(Vector3.RIGHT, -0.55))
			_add(holder, character, "Head", _tube(0.152, 0.148, 0.045), trim, Vector3(0, 0.185, 0.004) * size, scale)
			_add(holder, character, "Head", _box(Vector3(0.012, 0.21, 0.05)), _paint("accent", ArtKit.PALETTE["accent"]),
					Vector3(0.145, 0.29, -0.05) * size, Basis(Vector3.RIGHT, -0.7))
			front = Vector3(0, 0.19, 0.162)
		"cap", "feather":
			_add(holder, character, "Head", _dome(0.142, 0.128), cloth, Vector3(0, 0.172, 0.004) * size, Basis.from_scale(Vector3(size, size, size * 1.06)))
			_add(holder, character, "Head", _tube(0.146, 0.148, 0.03), trim, Vector3(0, 0.178, 0.004) * size, Basis.from_scale(Vector3(size, size, size * 1.06)))
			_add(holder, character, "Head", _box(Vector3(0.14, 0.016, 0.065)), trim, Vector3(0, 0.192, 0.168) * size, Basis(Vector3.RIGHT, 0.04))
			front = Vector3(0, 0.2, 0.165)
			if kind == "feather":
				_add(holder, character, "Head", _box(Vector3(0.012, 0.19, 0.055)), _paint("accent", ArtKit.PALETTE["accent"]),
						Vector3(0.14, 0.28, -0.03) * size, Basis(Vector3.RIGHT, -0.6))
		"hat":  # de ala ancha
			_add(holder, character, "Head", _tube(0.225, 0.23, 0.018), trim, Vector3(0, 0.186, 0.0) * size, Basis(Vector3.RIGHT, -0.08))
			_add(holder, character, "Head", _tube(0.112, 0.142, 0.115), cloth, Vector3(0, 0.245, 0.0) * size, Basis.from_scale(Vector3.ONE * size))
			_add(holder, character, "Head", _tube(0.14, 0.145, 0.028), trim, Vector3(0, 0.205, 0.0) * size, Basis.from_scale(Vector3.ONE * size))
			front = Vector3(0, 0.215, 0.145)
		"band", "bandana":
			if kind == "bandana":
				_add(holder, character, "Head", _dome(0.138, 0.118), cloth, Vector3(0, 0.168, 0.004) * size, Basis.from_scale(Vector3(size, size, size * 1.06)))
			_add(holder, character, "Head", _tube(0.138, 0.137, 0.034), trim if kind == "bandana" else cloth, Vector3(0, 0.178, 0.004) * size,
					Basis.from_scale(Vector3(size, size, size * 1.06)))
			for side: float in [-1.0, 1.0]:
				_add(holder, character, "Head", _box(Vector3(0.042, 0.17, 0.018)), cloth, Vector3(side * 0.035, 0.09, -0.16) * size,
						Basis.from_euler(Vector3(0.4, 0, side * 0.3)))
			front = Vector3(0, 0.18, 0.156)
	if gem != null:
		_add(holder, character, "Head", _ball(0.02), _paint("gold", gem), front * size)
	_tuck_hair(character, kind)


## Quita el pelo que atravesaría la prenda: bajo una capucha, todo; bajo gorros y sombreros queda solo lo que
## asoma entero por debajo del borde (la melena sigue).
static func _tuck_hair(character: LowpolyCharacter, kind: String) -> void:
	if kind == "band":
		return
	var head := character.skeleton.get_bone_global_rest(character.skeleton.find_bone("Head")).origin
	for mi: MeshInstance3D in character.meshes.duplicate():
		if String(mi.name) != "Hair_" + character.hair or not mi.visible:
			continue
		mi.visible = false
		if kind in ["hood", "cowl", "coif"]:
			return
		var mesh := _trim(mi.mesh, head, HAIR_CUT + 0.02 if kind == "wizard" else HAIR_CUT)
		if mesh.get_surface_count() == 0:
			return
		var cut := MeshInstance3D.new()
		cut.name = "Trim_hair"
		cut.set_meta(HEAD, true)
		cut.mesh = mesh
		cut.skin = mi.skin
		character.skeleton.add_child(cut)
		cut.skeleton = NodePath("..")
		cut.layers = mi.layers
		character.meshes.append(cut)
		for i in mesh.get_surface_count():
			cut.set_surface_override_material(i, mi.get_surface_override_material(i))


static func _trim(source: Mesh, head: Vector3, height: float) -> ArrayMesh:
	var key := [source, height]
	if not _trimmed.has(key):
		var rounded := ArtKit.rounded(source)
		var out := ArrayMesh.new()
		for s in rounded.get_surface_count():
			var arrays := rounded.surface_get_arrays(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array()
			for i in range(0, indices.size(), 3):
				var top := maxf(vertices[indices[i]].y, maxf(vertices[indices[i + 1]].y, vertices[indices[i + 2]].y)) - head.y
				if top < height:
					kept.append_array(PackedInt32Array([indices[i], indices[i + 1], indices[i + 2]]))
			if kept.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = kept
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, rounded.surface_get_format(s))
			out.surface_set_material(out.get_surface_count() - 1, source.surface_get_material(s))
		out.set_meta("art", true)  # ya viene redondeada
		_trimmed[key] = out
	return _trimmed[key]


## Arma y escudo guardados (la capa no se dibuja: rígida quedaba como una tabla al correr). {} quita todo.
static func carry(character: LowpolyCharacter, equipment: Dictionary) -> void:
	clear(character, CARRY)
	for slot: String in ["weapon", "offhand"]:
		var piece: Dictionary = equipment.get(slot, {})
		if piece.is_empty():
			continue
		var shape := String((ItemCatalog.item(String(piece["id"])).get("look", {}) as Dictionary).get("piece", ""))
		var off := slot == "offhand"
		if shape.begins_with("shield"):
			_shield(character, shape == "shield_spartan")
		elif shape.begins_with("weapon_dagger"):
			var side := -1.0 if off else 1.0
			_model(character, "pelvis", "dagger", Vector3(side * 0.232, 0.06, -0.01), Basis(Vector3.RIGHT, 0.4) * Basis(Vector3.BACK, PI + side * 0.1))
		elif String(piece["id"]) == "hunter_quiver":
			_model(character, "spine_03", "quiver", Vector3(0.09, -0.04, -0.235), Basis(Vector3.BACK, -0.45))
		elif String(piece["id"]) == "spell_tome":
			var book := _holder(character, "pelvis", CARRY)
			_add(book, character, "pelvis", _box(Vector3(0.05, 0.17, 0.13)), _paint("cloth", Color("5a2f6e")), Vector3(-0.245, -0.02, 0.02))
			_add(book, character, "pelvis", _box(Vector3(0.056, 0.035, 0.136)), _paint("gold", ArtKit.PALETTE["gold"]), Vector3(-0.245, -0.02, 0.02))
		elif shape == "weapon_wand":
			_model(character, "pelvis", "staff", Vector3(0.235, -0.04, 0.0), (Basis(Vector3.RIGHT, 0.3) * Basis(Vector3.BACK, 0.12)).scaled(Vector3.ONE * 0.36))
		elif shape.begins_with("weapon_staff"):
			_model(character, "spine_03", "staff", Vector3(-0.02, -0.03, -0.215), Basis(Vector3.BACK, 0.55))
		elif shape in ["weapon_bow", "weapon_crossbow"]:
			_model(character, "spine_03", "bow", Vector3(-0.02, -0.04, -0.2), Basis(Vector3.BACK, -0.6) * Basis(Vector3.UP, PI / 2))
		elif shape == "weapon_mace":
			var mace := _holder(character, "spine_03", CARRY)
			var turn := Basis(Vector3.BACK, deg_to_rad(-150.0))
			var grip := Vector3(-0.19, 0.25, -0.21)
			_add(mace, character, "spine_03", _tube(0.022, 0.022, 0.68), _paint("wood", ArtKit.PALETTE["wood"]), grip + turn * Vector3(0, 0.2, 0), turn)
			_add(mace, character, "spine_03", _box(Vector3(0.13, 0.15, 0.13)), _paint("metal", ArtKit.PALETTE["metal_dark"]), grip + turn * Vector3(0, 0.6, 0), turn)
		else:
			var great := shape == "weapon_longsword"
			_model(character, "spine_03", "longsword" if great else "sword", Vector3(-0.2, 0.26, -0.2),
					Basis(Vector3.BACK, deg_to_rad(-150.0)) * Basis(Vector3.UP, PI / 2))


static func _shield(character: LowpolyCharacter, bronze: bool) -> void:
	var holder := _holder(character, "spine_03", CARRY)
	var face := Basis(Vector3.RIGHT, PI / 2)
	var at := Vector3(0, -0.05, -0.255)
	var radius := 0.27 if bronze else 0.235
	_add(holder, character, "spine_03", _tube(radius, radius, 0.04), _paint("gold" if bronze else "wood",
			Color("c98f42") if bronze else Color("9a6232")), at, face)
	var rim := _ring(radius - 0.025, radius + 0.012)
	_add(holder, character, "spine_03", rim, _paint("metal", Color("8a5a2c") if bronze else ArtKit.PALETTE["metal"]), at + Vector3(0, 0, -0.008), face)
	_add(holder, character, "spine_03", _ball(0.065), _paint("metal", ArtKit.PALETTE["metal"]), at + Vector3(0, 0, -0.02), Basis.from_scale(Vector3(1, 1, 0.6)))


# --- Piezas ------------------------------------------------------------------

static func _holder(character: LowpolyCharacter, bone: String, group: String) -> BoneAttachment3D:
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	holder.set_meta(group, true)
	character.skeleton.add_child(holder)
	return holder


## `at` se mide desde el hueso en reposo, con los ejes del personaje (+X su izquierda, +Z al frente).
static func _add(holder: BoneAttachment3D, character: LowpolyCharacter, bone: String, mesh: Mesh, material: Material, at: Vector3,
		turn := Basis.IDENTITY) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	var rest := character.skeleton.get_bone_global_rest(character.skeleton.find_bone(bone))
	node.transform = rest.affine_inverse() * Transform3D(turn, rest.origin + at)
	holder.add_child(node)


static func _model(character: LowpolyCharacter, bone: String, model: String, at: Vector3, turn: Basis) -> void:
	var holder := _holder(character, bone, CARRY)
	var node := (load(MODELS % model) as PackedScene).instantiate() as Node3D
	var rest := character.skeleton.get_bone_global_rest(character.skeleton.find_bone(bone))
	node.transform = rest.affine_inverse() * Transform3D(turn, rest.origin + at)
	holder.add_child(node)


## Material de ArtKit con ese color exacto (el tinte corrige el color de la paleta).
static func _paint(role: String, color: Color) -> Material:
	var base: Color = ArtKit.PALETTE[role]
	return ArtKit.material(role, Color(color.r / maxf(base.r, 0.01), color.g / maxf(base.g, 0.01), color.b / maxf(base.b, 0.01)), true)


static func _tube(top: float, bottom: float, height: float) -> Mesh:
	var key := "tube %.3f %.3f %.3f" % [top, bottom, height]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 12
		mesh.rings = 0
		mesh.cap_top = height < 0.12
		mesh.cap_bottom = height < 0.06
		_meshes[key] = mesh
	return _meshes[key]


static func _ring(inner: float, outer: float) -> Mesh:
	var key := "ring %.3f %.3f" % [inner, outer]
	if not _meshes.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 20
		mesh.ring_segments = 6
		_meshes[key] = mesh
	return _meshes[key]


static func _dome(radius: float, height: float) -> Mesh:
	var key := "dome %.3f %.3f" % [radius, height]
	if not _meshes.has(key):
		var mesh := SphereMesh.new()
		mesh.is_hemisphere = true
		mesh.radius = radius
		mesh.height = height
		mesh.radial_segments = 14
		mesh.rings = 6
		_meshes[key] = mesh
	return _meshes[key]


static func _ball(radius: float) -> Mesh:
	var key := "ball %.3f" % radius
	if not _meshes.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 10
		mesh.rings = 5
		_meshes[key] = mesh
	return _meshes[key]


static func _box(size: Vector3) -> Mesh:
	var key := "box %s" % size
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_meshes[key] = mesh
	return _meshes[key]


## Capucha: un cascarón redondo abierto por delante, que deja ver la cara, visto por dentro y por fuera.
static func _hood() -> ArrayMesh:
	if not _meshes.has("hood"):
		var radius := Vector3(0.152, 0.168, 0.162)
		var rows := 12
		var columns := 20
		var points: Array = []
		for r in rows + 1:
			var line: Array = []
			var lat := lerpf(PI / 2, -1.0, float(r) / rows)
			for c in columns + 1:
				var lon := TAU * c / columns  # 0 = al frente
				var dir := Vector3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat))
				# Lo que caería delante de la cara se recoge en el borde de la abertura.
				if dir.z > 0.0:
					var face := Vector2(dir.x / 0.74, (dir.y + 0.12) / 0.8)
					if face.length() < 1.0:
						var edge := face.normalized() if face.length() > 0.001 else Vector2.UP
						dir = Vector3(edge.x * 0.74, edge.y * 0.8 - 0.12, 0.0)
						dir.z = sqrt(maxf(0.0, 1.0 - dir.x * dir.x - dir.y * dir.y))
				line.append(dir * radius)
			points.append(line)
		_meshes["hood"] = _sheet(points)
	return _meshes["hood"]


## Lámina de dos caras a partir de una rejilla de puntos.
static func _sheet(points: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 2:
		tool.set_smooth_group(side)
		for r in points.size() - 1:
			for c in (points[r] as Array).size() - 1:
				var a: Vector3 = points[r][c]
				var b: Vector3 = points[r][c + 1]
				var d: Vector3 = points[r + 1][c]
				var e: Vector3 = points[r + 1][c + 1]
				for triangle: Array in [[a, b, e], [a, e, d]]:
					if (triangle[0] - triangle[1]).length() < 0.001 and (triangle[1] - triangle[2]).length() < 0.001:
						continue
					if side == 1:
						triangle.reverse()
					for v: Vector3 in triangle:
						tool.add_vertex(v)
	tool.generate_normals()
	return tool.commit()
