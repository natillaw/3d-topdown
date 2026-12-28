class_name Garments
extends RefCounted
## Ropa con forma propia, por código y sobre el esqueleto de siempre: túnica del mago, cuero del pícaro y del arquero
## y malla del guerrero pobre. Casi todo son «fundas» recortadas de la malla del cuerpo (se mueven con ella, así que no
## la atraviesa nada); las faldas van cosidas a las piernas y las mangas y hombreras cuelgan de sus huesos.
## Las alturas se miden en la pose de reposo, desde los huesos, y valen para los dos sexos.

const MeshBake := preload("res://client/art/mesh_bake.gd")
const GROUP := "wear_garment"

static var _shells := {}
static var _skirts := {}
static var _materials := {}


static func clear(character: LowpolyCharacter) -> void:
	for child in character.skeleton.get_children():
		if child.has_meta(GROUP):
			if child is MeshInstance3D:
				character.meshes.erase(child)
			character.skeleton.remove_child(child)
			child.queue_free()


## Capa de los hombros hasta media pierna, en tramos que ondean. `lifted`: cae sobre una falda.
static func cape(c: LowpolyCharacter, color: Color, lifted: bool) -> void:
	var at := _heights(c)
	var from: float = at.neck - 0.045
	var base: Color = ArtKit.PALETTE["cloth"]
	var cloth := ArtKit.material("cloth", Color(color.r / base.r, color.g / base.g, color.b / base.b), true)
	var drape := Drape.new(c, cloth, 0.4, 0.66, from - at.knee + 0.06)
	drape.lift = 0.3 if lifted else 0.24
	var holder := BoneAttachment3D.new()
	holder.bone_name = "spine_03"
	holder.set_meta(GROUP, true)
	c.skeleton.add_child(holder)
	var rest := c.skeleton.get_bone_global_rest(c.skeleton.find_bone("spine_03"))
	drape.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(0, from, -0.205))
	holder.add_child(drape)


## `worn` = {ranura_3d: material} solo con lo que no es de placas. `style`: "robe", "rogue", "archer" o "mail".
## `paints` = {material: {parte: color}} de data/gear_looks.json.
static func dress(character: LowpolyCharacter, style: String, worn: Dictionary, paints: Dictionary) -> void:
	var at := _heights(character)
	if worn.has("legs"):
		_trousers(character, at, paints[worn["legs"]], style)
	if worn.has("boots"):
		_boots(character, at, paints[worn["boots"]], style)
	if worn.has("chest"):
		var paint: Dictionary = paints[worn["chest"]]
		match style:
			"robe":
				_robe(character, at, paint)
			"rogue":
				_rogue(character, at, paint)
			"archer":
				_archer(character, at, paint)
			"mail":
				_mail(character, at, paint)
	if worn.has("shoulders"):
		_shoulders(character, at, paints[worn["shoulders"]], style)


# --- Conjuntos -----------------------------------------------------------------

static func _robe(c: LowpolyCharacter, at: Dictionary, paint: Dictionary) -> void:
	var cloth := Color(String(paint["tela"]))
	var dark := Color(String(paint["acero_osc"]))
	var trim := Color(String(paint["oro"]))
	var torso := ["Body_torso", "Body_legs"]
	var body := [_below(at.neck - 0.02), _above(at.waist - 0.2)]
	_shell(c, torso, body, 0.012, "cloth", cloth)
	_shell(c, torso, body + [_min_x(-0.022), _max_x(0.022), _front()], 0.019, "cloth", trim)  # ribete del frente
	_shell(c, torso, [_below(at.neck - 0.02), _above(at.neck - 0.075)], 0.022, "cloth", trim)  # cuello
	_shell(c, torso, [_below(at.waist + 0.045), _above(at.waist - 0.05)], 0.028, "leather", Color(String(paint["cuero"])))  # fajín
	for side: float in [-1.0, 1.0]:
		var arm := [_beyond(side, 0.0)]
		_shell(c, ["Body_arms"], arm + [_within(side, at.elbow + 0.03)], 0.016, "cloth", cloth)
		_shell(c, ["Body_arms"], arm + [_beyond(side, at.elbow + 0.03), _within(side, at.wrist - 0.015)], 0.008, "cloth", dark)
		var bone := "lowerarm_" + ("l" if side > 0.0 else "r")
		var length: float = at.wrist - at.elbow
		# Manga ancha: se abre hacia la mano y cuelga un poco.
		_tube(c, bone, Vector3(side * length * 0.5, -0.02, 0), 0.052, 0.112, length, side, "cloth", cloth)
		_tube(c, bone, Vector3(side * (length + 0.004), -0.032, 0), 0.108, 0.118, 0.035, side, "cloth", trim)
	_skirt(c, at, at.waist - 0.01, at.shin, 0.5, 1.0, "cloth", cloth, trim)


static func _rogue(c: LowpolyCharacter, at: Dictionary, paint: Dictionary) -> void:
	var vest := Color(String(paint["acero_osc"]))
	var shirt := Color(String(paint["tela"]))
	var strap := Color(String(paint["cuero"]))
	_shirt(c, at, shirt)
	_vest(c, at, vest, at.waist - 0.04, 0.045)
	var mid: float = (at.neck + at.waist) * 0.5
	for turn: float in [-0.85, 0.85]:  # correas cruzadas
		var normal := Vector3(sin(turn), cos(turn), 0)
		_shell(c, ["Body_torso"], [Plane(normal, normal.y * mid + 0.022), Plane(-normal, -normal.y * mid + 0.022),
				_below(at.neck - 0.04), _above(at.waist)], 0.028, "leather", strap)
	_belt(c, at, strap)
	_shell(c, ["Body_torso"], [_below(at.neck + 0.035), _above(at.neck - 0.07)], 0.034, "cloth", Color(String(paint["rojo"])))  # pañuelo
	_pauldron(c, at, 1.0, 0.078, vest, strap, 2)
	for side: float in [-1.0, 1.0]:
		_bands(c, at, side, strap, 3)
	for x: float in [-0.14, 0.13]:  # bolsillas
		_box(c, "pelvis", Vector3(x, at.waist - 0.09 - at.pelvis, 0.135), Vector3(0.07, 0.085, 0.045), "leather", strap)


static func _archer(c: LowpolyCharacter, at: Dictionary, paint: Dictionary) -> void:
	var leather := Color(String(paint["acero"]))
	var shirt := Color(String(paint["tela"]))
	var strap := Color(String(paint["acero_osc"]))
	_shirt(c, at, shirt)
	_vest(c, at, leather, at.waist - 0.12, 0.028)
	var normal := Vector3(sin(0.75), cos(0.75), 0)  # una sola correa, la del carcaj
	var mid: float = (at.neck + at.waist) * 0.5
	_shell(c, ["Body_torso"], [Plane(normal, normal.y * mid + 0.028), Plane(-normal, -normal.y * mid + 0.028),
			_below(at.neck - 0.04), _above(at.waist)], 0.028, "leather", strap)
	_belt(c, at, strap)
	_skirt(c, at, at.waist - 0.03, at.pelvis - 0.2, 0.62, 0.72, "leather", leather, strap)  # faldón corto y abierto
	_pauldron(c, at, 1.0, 0.098, leather, strap, 3)
	# Brazal largo en el brazo del arco.
	_shell(c, ["Body_arms"], [_beyond(1.0, at.elbow + 0.035), _within(1.0, at.wrist + 0.02)], 0.02, "leather", strap)
	_shell(c, ["Body_hands"], [_beyond(-1.0, 0.0)], 0.006, "leather", strap)  # guante de tiro
	_bands(c, at, -1.0, strap, 2)


static func _mail(c: LowpolyCharacter, at: Dictionary, paint: Dictionary) -> void:
	var leather := Color(String(paint["cuero"]))
	var steel := Color("787f8c")
	var links := Color("555b68")
	var torso := ["Body_torso", "Body_legs"]
	_shell(c, torso, [_below(at.neck - 0.02), _above(at.waist - 0.06)], 0.012, "metal", steel)
	for side: float in [-1.0, 1.0]:
		_shell(c, ["Body_arms"], [_beyond(side, 0.0), _within(side, at.elbow + 0.05)], 0.014, "metal", steel)
		_bands(c, at, side, leather, 2)
	var y: float = at.waist
	while y < at.neck - 0.08:  # hileras de anillas
		_shell(c, torso, [_below(y + 0.012), _above(y)], 0.015, "metal", links)
		y += 0.05
	_vest(c, at, leather, at.waist, 0.085)
	_belt(c, at, leather.darkened(0.3))
	_skirt(c, at, at.waist - 0.02, at.pelvis - 0.22, 0.2, 0.7, "metal", steel, links)


static func _shirt(c: LowpolyCharacter, at: Dictionary, color: Color) -> void:
	_shell(c, ["Body_torso", "Body_legs"], [_below(at.neck - 0.02), _above(at.waist - 0.08)], 0.008, "cloth", color)
	for side: float in [-1.0, 1.0]:
		_shell(c, ["Body_arms"], [_beyond(side, 0.0), _within(side, at.elbow + 0.02)], 0.01, "cloth", color)


## Chaleco abierto en pico: espalda entera y dos delanteros separados `open` a cada lado.
static func _vest(c: LowpolyCharacter, at: Dictionary, color: Color, bottom: float, open: float) -> void:
	var torso := ["Body_torso", "Body_legs"]
	var span := [_below(at.neck - 0.055), _above(bottom), _within(1.0, at.shoulder - 0.03), _within(-1.0, at.shoulder - 0.03)]
	_shell(c, torso, span + [_back()], 0.02, "leather", color)
	_shell(c, torso, span + [_front(), _min_x(open)], 0.02, "leather", color)
	_shell(c, torso, span + [_front(), _max_x(-open)], 0.02, "leather", color)


static func _belt(c: LowpolyCharacter, at: Dictionary, color: Color) -> void:
	var torso := ["Body_torso", "Body_legs"]
	_shell(c, torso, [_below(at.waist + 0.025), _above(at.waist - 0.045)], 0.031, "leather", color)
	_box(c, "pelvis", Vector3(0, at.waist - 0.01 - at.pelvis, 0.155), Vector3(0.06, 0.055, 0.02), "gold", ArtKit.PALETTE["gold"])


static func _bands(c: LowpolyCharacter, at: Dictionary, side: float, color: Color, count: int) -> void:
	var from: float = at.wrist - 0.02
	for i in count:
		var x := from - i * 0.052
		_shell(c, ["Body_arms"], [_beyond(side, x - 0.032), _within(side, x)], 0.018, "leather", color)


static func _trousers(c: LowpolyCharacter, at: Dictionary, paint: Dictionary, style: String) -> void:
	var color := Color(String(paint["acero_osc" if style == "robe" else "cuero"])).darkened(0.1)
	# También la malla del torso: baja hasta las ingles y por delante asomaba el color del cuerpo.
	_shell(c, ["Body_torso", "Body_legs"], [_below(at.waist - 0.02), _above(0.1)], 0.011, "cloth", color)


## Botas blandas: hasta media caña, con la vuelta doblada (la del arquero, más alta).
static func _boots(c: LowpolyCharacter, at: Dictionary, paint: Dictionary, style: String) -> void:
	var color := Color(String(paint["acero_osc" if style == "rogue" else "cuero"]))
	var top: float = at.knee - (0.06 if style == "archer" else 0.17)
	_shell(c, ["Body_feet", "Body_legs"], [_below(top)], 0.015, "leather", color)
	_shell(c, ["Body_legs"], [_below(top), _above(top - 0.055)], 0.028, "leather", color.lightened(0.18))


static func _shoulders(c: LowpolyCharacter, at: Dictionary, paint: Dictionary, style: String) -> void:
	if style == "robe":
		# Esclavina: cubre los hombros y se mueve con los brazos.
		_shell(c, ["Body_torso", "Body_arms"], [_below(at.neck), _above(at.neck - 0.18), _within(1.0, at.shoulder + 0.07),
				_within(-1.0, at.shoulder + 0.07)], 0.032, "cloth", Color(String(paint["acero_osc"])))
	else:
		var color := Color(String(paint["cuero"]))
		for side: float in ([1.0] if style != "mail" else [1.0, -1.0]):
			_pauldron(c, at, side, 0.105, color, Color(String(paint["oro"])), 2)


## Hombrera de placas de cuero solapadas en el brazo de ese lado (+1 = izquierdo).
static func _pauldron(c: LowpolyCharacter, at: Dictionary, side: float, radius: float, color: Color, trim: Color, plates: int) -> void:
	var bone := "upperarm_" + ("l" if side > 0.0 else "r")
	for i in plates:
		var dome := SphereMesh.new()
		dome.is_hemisphere = true
		dome.radius = radius - i * 0.012
		dome.height = dome.radius * 0.8
		dome.radial_segments = 10
		dome.rings = 4
		_hang(c, bone, dome, Vector3(side * (0.015 + i * 0.055), 0.028 - i * 0.008, 0), "leather", color if i % 2 == 0 else color.darkened(0.15),
				Basis(Vector3.BACK, -side * (0.35 + i * 0.12)))
	var rim := TorusMesh.new()
	rim.inner_radius = radius - 0.012
	rim.outer_radius = radius + 0.008
	rim.rings = 12
	rim.ring_segments = 6
	_hang(c, bone, rim, Vector3(side * 0.012, 0.022, 0), "leather", trim, Basis(Vector3.BACK, -side * 0.35))


# --- Piezas ----------------------------------------------------------------------

static func _heights(c: LowpolyCharacter) -> Dictionary:
	var bone := func(id: String) -> Vector3: return c.skeleton.get_bone_global_rest(c.skeleton.find_bone(id)).origin
	return {"neck": bone.call("neck_01").y, "waist": bone.call("spine_01").y, "pelvis": bone.call("pelvis").y,
		"knee": bone.call("calf_l").y, "shin": bone.call("foot_l").y + 0.14, "hip": bone.call("thigh_l").x,
		"shoulder": bone.call("upperarm_l").x, "elbow": bone.call("lowerarm_l").x, "wrist": bone.call("hand_l").x}


# Semiespacios que se quedan (Godot: «dentro» es por debajo del plano).
static func _below(y: float) -> Plane:
	return Plane(Vector3.UP, y)


static func _above(y: float) -> Plane:
	return Plane(Vector3.DOWN, -y)


static func _front() -> Plane:
	return Plane(Vector3.FORWARD, 0.0)  # z >= 0


static func _back() -> Plane:
	return Plane(Vector3.BACK, 0.02)


static func _min_x(x: float) -> Plane:  # x >= valor
	return Plane(Vector3.LEFT, -x)


static func _max_x(x: float) -> Plane:  # x <= valor
	return Plane(Vector3.RIGHT, x)


## Del lado `side` (+1 izquierdo, -1 derecho), más allá de la distancia `x` del centro.
static func _beyond(side: float, x: float) -> Plane:
	return Plane(Vector3(-side, 0, 0), -x)


## Sin pasar de la distancia `x` del centro hacia el lado `side`.
static func _within(side: float, x: float) -> Plane:
	return Plane(Vector3(side, 0, 0), x)


static func _material(role: String, color: Color) -> Array:
	var key := "%s %s" % [role, color.to_html()]
	if not _materials.has(key):
		var base := StandardMaterial3D.new()
		base.albedo_color = color
		var paint := StandardMaterial3D.new()
		paint.resource_name = "role:" + role  # ArtKit: color exacto con ese acabado
		paint.albedo_color = color
		paint.roughness = 1.0
		_materials[key] = [base, paint]
	return _materials[key]


## Funda: los trozos de `bodies` dentro de todos los `planes`, separados `inflate` de la piel.
static func _shell(c: LowpolyCharacter, bodies: Array, planes: Array, inflate: float, role: String, color: Color) -> void:
	for source: MeshInstance3D in c.meshes.duplicate():
		if not String(source.name) in bodies or source.has_meta(GROUP):
			continue
		var key := [source.mesh, planes, inflate]
		if not _shells.has(key):
			_shells[key] = _cut(ArtKit.rounded(source.mesh), planes, inflate)
		if _shells[key] != null:
			_skinned(c, _shells[key], source.skin, role, color)


static func _skinned(c: LowpolyCharacter, mesh: ArrayMesh, skin: Skin, role: String, color: Color) -> void:
	var node := MeshInstance3D.new()
	node.name = "Garment"
	node.set_meta(GROUP, true)
	node.mesh = mesh
	node.skin = skin
	c.skeleton.add_child(node)
	node.skeleton = NodePath("..")
	c.meshes.append(node)
	var pair := _material(role, color)
	for s in mesh.get_surface_count():
		if mesh.surface_get_material(s) == null:
			mesh.surface_set_material(s, pair[0])
		node.set_surface_override_material(s, pair[1])


static func _cut(source: ArrayMesh, planes: Array, inflate: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var per := 4
	for s in source.get_surface_count():
		var a := source.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		per = b.size() / v.size()
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if index.is_empty():
			index = PackedInt32Array(range(v.size()))
		for t in range(0, index.size(), 3):
			var polygon: Array = []  # [punto, normal, vértice de origen (huesos y pesos)]
			for k in 3:
				var i := index[t + k]
				polygon.append([v[i], n[i], i])
			for plane: Plane in planes:
				var out: Array = []
				for k in polygon.size():
					var p: Array = polygon[k]
					var q: Array = polygon[(k + 1) % polygon.size()]
					var dp := plane.distance_to(p[0])
					var dq := plane.distance_to(q[0])
					if dp <= 0.0:
						out.append(p)
					if (dp <= 0.0) != (dq <= 0.0):
						var f := dp / (dp - dq)
						out.append([(p[0] as Vector3).lerp(q[0], f), (p[1] as Vector3).lerp(q[1], f).normalized(), p[2] if f < 0.5 else q[2]])
				polygon = out
				if polygon.size() < 3:
					break
			for k in range(1, polygon.size() - 1):
				for corner: Array in [polygon[0], polygon[k], polygon[k + 1]]:
					vertices.append(corner[0] + corner[1] * inflate)
					normals.append(corner[1])
					for j in per:
						bones.append(b[corner[2] * per + j])
						weights.append(w[corner[2] * per + j])
	return _mesh(vertices, normals, bones, weights, per)


static func _mesh(vertices: PackedVector3Array, normals: PackedVector3Array, bones: PackedInt32Array, weights: PackedFloat32Array,
		per := 4) -> ArrayMesh:
	if vertices.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(range(vertices.size()))
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	var mesh := MeshBake.treat(raw, MeshBake.ROUND_CREASE, false)  # tangentes y reposo, como las horneadas
	mesh.set_meta("art", true)
	return mesh


## Falda abierta por delante, cosida a las piernas en cuatro alturas (cadera, muslo, rodilla, espinilla): cada lado
## sigue a su pierna, así que corre, rueda y ataca sin que la atraviese. `gap` es media abertura en radianes y
## `flare` cuánto se abre abajo.
static func _skirt(c: LowpolyCharacter, at: Dictionary, top: float, bottom: float, gap: float, flare: float, role: String,
		color: Color, trim: Color) -> void:
	var female := c.sex == "female"
	for band: Array in [[0.0, 1.0, color, 0.0], [0.9, 1.0, trim, 0.006]]:
		var key := [c.sex, top, bottom, gap, flare, band[0], band[3]]
		if not _skirts.has(key):
			_skirts[key] = _skirt_mesh(at, top, bottom, gap, flare, female, band[0], band[1], band[3])
		var skin := Skin.new()
		for bone: String in ["pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r"]:
			var id := c.skeleton.find_bone(bone)
			skin.add_bind(id, c.skeleton.get_bone_global_rest(id).affine_inverse())
		_skinned(c, _skirts[key], skin, role, band[2])


static func _skirt_mesh(at: Dictionary, top: float, bottom: float, gap: float, flare: float, female: bool, from: float,
		to: float, out: float) -> ArrayMesh:
	const ROWS := 10
	const COLUMNS := 24
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var grid: Array = []
	var narrow := 0.93 if female else 1.0
	for r in ROWS + 1:
		var f := lerpf(from, to, float(r) / ROWS)
		var y := lerpf(top, bottom, f)
		var wide := clampf(f * 2.2, 0.0, 1.0) * 0.55 + f * f * 0.45  # sale en la cadera y se abre abajo
		var radius := Vector2(0.182 + wide * 0.15 * flare + out, 0.158 + wide * 0.155 * flare + out) * narrow
		var line: Array = []
		for k in COLUMNS + 1:
			var angle := lerpf(gap, TAU - gap, float(k) / COLUMNS)  # 0 = al frente, +X = izquierda
			var fold := 1.0 + 0.07 * cos(angle * 9.0) * f
			var p := Vector3(sin(angle) * radius.x * fold, y, cos(angle) * radius.y * fold - 0.03)
			var left := clampf(0.5 + sin(angle) * 1.4, 0.0, 1.0)
			var leg := clampf((top - 0.03 - y) / 0.2, 0.0, 1.0)
			var shin := clampf((at.knee + 0.06 - y) / 0.3, 0.0, 1.0) * (0.55 if cos(angle) < 0.0 else 0.25)
			line.append([p, Vector3(sin(angle), 0.15, cos(angle)).normalized(),
				[1.0 - leg, leg * (1.0 - shin) * left, leg * (1.0 - shin) * (1.0 - left), leg * shin * left, leg * shin * (1.0 - left)]])
		grid.append(line)
	for side: float in [1.0, -1.0]:
		for r in ROWS:
			for k in COLUMNS:
				var quad := [grid[r][k], grid[r + 1][k], grid[r + 1][k + 1], grid[r][k + 1]]
				for i: int in ([0, 1, 2, 0, 2, 3] if side > 0.0 else [2, 1, 0, 3, 2, 0]):
					var corner: Array = quad[i]
					vertices.append(corner[0] - corner[1] * (0.0 if side > 0.0 else 0.004))
					normals.append(corner[1] * side)
					_weights(corner[2], bones, weights)
	return _mesh(vertices, normals, bones, weights)


## Los cuatro huesos que más pesan de `all` (índice = bind de la skin).
static func _weights(all: Array, bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	var order := range(all.size())
	order.sort_custom(func(a: int, b: int) -> bool: return all[a] > all[b])
	var total: float = all[order[0]] + all[order[1]] + all[order[2]] + all[order[3]]
	for k in 4:
		bones.append(order[k])
		weights.append(all[order[k]] / total)


## Cuelga una malla suelta de un hueso, en coordenadas de reposo relativas a él.
static func _hang(c: LowpolyCharacter, bone: String, mesh: Mesh, offset: Vector3, role: String, color: Color,
		turn := Basis.IDENTITY) -> void:
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	holder.set_meta(GROUP, true)
	c.skeleton.add_child(holder)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var base: Color = ArtKit.PALETTE[role]
	node.material_override = ArtKit.material(role, Color(color.r / maxf(base.r, 0.01), color.g / maxf(base.g, 0.01),
			color.b / maxf(base.b, 0.01)), true)
	var rest := c.skeleton.get_bone_global_rest(c.skeleton.find_bone(bone))
	node.transform = rest.affine_inverse() * Transform3D(turn, rest.origin + offset)
	holder.add_child(node)


static func _box(c: LowpolyCharacter, bone: String, offset: Vector3, size: Vector3, role: String, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_hang(c, bone, mesh, offset, role, color)


## Tubo abierto a lo largo del brazo, más ancho hacia la mano.
static func _tube(c: LowpolyCharacter, bone: String, offset: Vector3, near: float, far: float, length: float, side: float,
		role: String, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = far
	mesh.bottom_radius = near
	mesh.height = length
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.radial_segments = 10
	mesh.rings = 0
	_hang(c, bone, mesh, offset, role, color, Basis(Vector3.BACK, -side * PI / 2.0))
