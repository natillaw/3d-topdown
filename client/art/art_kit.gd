class_name ArtKit
extends RefCounted
## Estilo "pintado a mano" del juego. Guía completa: docs/ESTILO.md.
##
##   ArtKit.material(role, tint)          material compartido para escenario y objetos (sin contorno)
##   ArtKit.apply_character(character)    pinta un LowpolyCharacter/Fighter y le pone contorno
##   ArtKit.environment(day_amount)       sol, cielo, brillo y acabado de color (1 = día, 0 = noche)
##   ArtKit.set_dapple(amount)            opcional: sombra moteada de hojas en el escenario (0..1)

const MeshBake := preload("res://client/art/mesh_bake.gd")
const Environment3D := preload("res://client/art/art_environment.gd")
const CharacterPaint := preload("res://client/art/character_paint.gd")
const PAINT := preload("res://client/art/shaders/paint.gdshader")
const OUTLINE := preload("res://client/art/shaders/outline.gdshader")
const BAKED := "res://client/art/baked/%s.res"

const OUTLINE_WIDTH := 1.5  # píxeles a 720 de alto
const OUTLINE_COLOR := Color("2e141c")

## Paleta por rol (sRGB). Es la única fuente de color del juego.
const PALETTE := {
	# personajes
	"skin": Color("e8a77a"), "skin_shadow": Color("b96e53"), "lip": Color("b35951"), "hair": Color("6b391d"),
	"hair_blonde": Color("dbad52"), "iris": Color("2c78a9"), "pupil": Color("17121a"), "eye_white": Color("f1ece2"),
	"cloth": Color("2e4378"), "underwear": Color("8c485d"), "leather": Color("7a4829"), "metal": Color("a9b5c8"),
	"metal_dark": Color("5c6780"), "accent": Color("c22b26"), "gold": Color("e8b136"),
	# mundo
	"grass": Color("5ca82f"), "grass_light": Color("8eca37"), "dirt": Color("c4995b"), "tuft": Color("72bd30"),
	"rock": Color("8a919c"), "stone": Color("8a919c"), "moss": Color("7eae26"), "foliage": Color("3c8a37"),
	"leaves": Color("5bae39"), "foliage_red": Color("b32925"), "leaves_red": Color("e24535"),
	"wood": Color("6f4227"), "wall": Color("e6d2a6"), "paving": Color("bcae93"), "roof": Color("b4462b"), "water": Color("37d3ce"),
	"water_deep": Color("10709e"), "foam": Color("e4fbf7"), "glow": Color("ffc65b"),
	"flower_red": Color("e83f3a"), "flower_white": Color("f4f1e6"), "flower_yellow": Color("f7c429"),
	# efectos y cielo
	"fx": Color("ffaf35"), "fx_core": Color("fff6d7"), "sky": Color("8ec7e8"),
	# solo efectos
	"blood": Color("a3161c"), "blood_dark": Color("4e0a14"), "holy": Color("a9dcff"), "holy_deep": Color("4b86c9"),
}

## Nombre del material en las mallas de Blender -> rol.
const ROLES := {"piel": "skin", "sombra": "skin_shadow", "labio": "lip", "pelo": "hair", "iris": "iris",
	"ojo": "pupil", "blanco": "eye_white", "tela": "cloth", "ropa": "underwear", "cuero": "leather",
	"acero": "metal", "acero_osc": "metal_dark", "rojo": "accent", "oro": "gold"}

## Colores por defecto de LowpolyCharacter: con ellos se pinta exactamente la paleta.
const DEFAULTS := {"piel": Color(0.81, 0.63, 0.51), "pelo": Color(0.30, 0.20, 0.12), "iris": Color(0.25, 0.37, 0.45)}

const PARAMS := {
	"light_tint": Vector3(1.22, 1.06, 0.8), "shade_tint": Vector3(0.3, 0.37, 0.66), "brush": 0.46,
	"ground_grad": 0.42, "top_light": 0.42, "rim": 0.3, "patches": 0.9,
}
const METAL := {"spec": 0.5, "spec_power": 22.0, "sheen": 0.34, "brush": 0.32, "patches": 0.0}
const PLANTS := ["tuft", "leaves", "leaves_red", "flower_red", "flower_white", "flower_yellow"]
## Rasgos pequeños de la cara: sin contorno, para no ensuciarla.
const NO_OUTLINE := ["skin_shadow", "lip", "iris", "pupil", "eye_white"]

static var _materials := {}
static var _meshes := {}  # malla original -> redondeada
static var _brush: Texture2D
static var _textures := {}
static var _outline: ShaderMaterial
static var _outlined := true
static var _dapple := 0.0


## Material compartido de escenario u objeto. Roles: claves de PALETTE; además "grass" (suelo con
## camino y orilla según COLOR), "grass_flat" (hierba lisa) y "water" (COLOR.r = distancia al centro).
## `moving`: la pincelada viaja con el objeto en vez de quedarse fija en el mundo.
static func material(role: String, tint := Color.WHITE, moving := false) -> ShaderMaterial:
	return _material(role, PALETTE.get("grass" if role == "grass_flat" else role, Color.MAGENTA) * tint,
			false, 2 if moving else 0, false)


## Material único del escenario fundido (client/world/world_kit.gd): color y clase por vértice.
static func scenery_material() -> ShaderMaterial:
	if not _materials.has("scenery"):
		var result := _material("cloth", Color.WHITE, false, 0, false).duplicate() as ShaderMaterial
		result.set_shader_parameter("world_paint", true)
		result.set_shader_parameter("dapple", _dapple)
		result.set_meta("world", true)
		_materials["scenery"] = result
	return _materials["scenery"]


## Pinta un personaje ya construido (build()). Vale para cambios posteriores de equipo, aspecto,
## dye() y flash(). Llamarlo una sola vez basta; repetirlo no hace daño.
static func apply_character(character: LowpolyCharacter, detail := true) -> void:
	var paint := character.get_node_or_null("ArtPaint")
	if paint == null:
		paint = CharacterPaint.new()
		paint.name = "ArtPaint"
		paint.character = character
		paint.detail = detail
		character.add_child(paint)
	if paint.is_inside_tree():
		paint.update()


## Sol, ambiente, brillo y acabado. Añádelo a la escena; después, `set_day(cantidad)`.
static func environment(day_amount := 1.0) -> Node3D:
	var node: Node3D = Environment3D.new()
	node.set_day(day_amount)
	return node


## Enciende o apaga el contorno de todos los personajes, o cambia su grosor.
static func set_outline(enabled: bool, width := OUTLINE_WIDTH) -> void:
	_outlined = enabled
	_outline_material().set_shader_parameter("width", width)
	for key: String in _materials:
		if _materials[key].get_meta("outline", false):
			_materials[key].next_pass = _outline_material() if enabled else null


## Sombra moteada de hojas y claros de sol sobre el escenario (no en los personajes). 0 la quita;
## 0.55 es un bosque luminoso. Vale para los materiales ya creados y los que se creen después.
static func set_dapple(amount: float) -> void:
	_dapple = clampf(amount, 0.0, 1.0)
	for key: String in _materials:
		if _materials[key].get_meta("world", false):
			_materials[key].set_shader_parameter("dapple", _dapple)


## Ajusta una cámara ortogonal a píxeles enteros: sin esto los bordes finos hierven al desplazarse.
static func snap_camera(camera: Camera3D, viewport_height: float) -> void:
	var step := camera.size / viewport_height
	var basis := camera.global_transform.basis
	var local := basis.inverse() * camera.global_position
	local.x = snappedf(local.x, step)
	local.y = snappedf(local.y, step)
	camera.global_position = basis * local


## Malla redondeada: de memoria, de client/art/baked/ o, si falta, calculada ahora (lento).
static func rounded(source: Mesh, crease := MeshBake.ROUND_CREASE, subdivide := true) -> ArrayMesh:
	if source.has_meta("art"):
		return source
	var key := [source, crease, subdivide]
	if not _meshes.has(key):
		var id := bake_id(source, crease, subdivide)
		var baked: ArrayMesh
		if ResourceLoader.exists(BAKED % id):
			baked = load(BAKED % id)
		else:
			push_warning("ArtKit: falta la malla horneada %s (ejecuta client/art/bake.gd)" % id)
			baked = MeshBake.treat(source, crease, subdivide)
		baked.set_meta("art", true)
		# Se conservan los materiales originales: dye() y _paint() los leen.
		for s in source.get_surface_count():
			baked.surface_set_material(s, source.surface_get_material(s))
		_meshes[key] = baked
	return _meshes[key]


## Identifica una malla por su geometría, así un modelo cambiado no reutiliza un horneado viejo.
static func bake_id(source: Mesh, crease: float, subdivide: bool) -> String:
	var parts: Array = [crease, subdivide]
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var material := source.surface_get_material(s)
		parts.append(hash([arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_BONES], arrays[Mesh.ARRAY_WEIGHTS],
				material.resource_name if material else ""]))
	return "%08x" % hash(parts)


## Textura de pinceladas compartida (la usan los materiales y los efectos).
static func brush_texture() -> Texture2D:
	return _brush_texture()


# ── Fundido de personajes ────────────────────────────────────────────────
# Cada vértice lleva en CUSTOM2 su color (lineal) y su clase, así todo el cuerpo es una sola
# superficie con un solo material. Sumar NO_LINE a la clase quita el contorno.

enum Paint { PLAIN, SKIN, METAL, FACE, EYE }
const NO_LINE := 8

## Pintura de cerca por clase (pelo, tela y cuero usan PARAMS). brush = contraste de la pincelada,
## scale < 1 = pinceladas más grandes, jitter = cuánto rompen el paso de luz a sombra.
const CHARACTER_PARAMS := {
	"skin_brush": 0.035, "skin_scale": 0.38, "skin_jitter": 0.1,
	"metal_brush": 0.06, "metal_scale": 0.4, "metal_jitter": 0.14,
	"shadow_floor": 0.55,  # la sombra propia solo oscurece con suavidad
}

static var _bodies := {}    # apariencia -> [ArrayMesh, Skin]
static var _arrays := {}    # malla redondeada -> [arrays por superficie]
static var _held := {}      # malla en mano + colores -> ArrayMesh
static var _painted := {}   # brush_space -> material de personajes


## Uso interno: pone en `target` la malla fundida de las piezas `shown`.
static func merge_body(character: LowpolyCharacter, shown: Array[MeshInstance3D], target: MeshInstance3D, detail := true) -> void:
	var pieces: Array = []
	var key: Array = [detail]
	for mi in shown:
		var looks := _looks(character, mi)
		if looks.is_empty():
			mi.layers = 1  # sin materiales conocidos: se dibuja tal cual
			continue
		pieces.append([mi, looks])
		key.append([mi.mesh.get_instance_id(), looks])
	if pieces.is_empty():
		target.mesh = null
		return
	if not _bodies.has(key):
		_bodies[key] = _merge(pieces, detail)
	target.mesh = _bodies[key][0]
	target.skin = _bodies[key][1]


## Uso interno: copia fundida y pintada de un arma o escudo. false si no se sabe pintar.
static func merge_held(source: MeshInstance3D, target: MeshInstance3D) -> bool:
	var looks := _looks(null, source)
	if looks.is_empty():
		return false
	var key := [source.mesh.get_instance_id(), looks]
	if not _held.has(key):
		_held[key] = _merge([[source, looks]])[0]
	target.mesh = _held[key]
	return true


## [color, clase] de cada superficie de una pieza, según su material y quién la lleva.
static func _looks(character: LowpolyCharacter, mi: MeshInstance3D) -> Array:
	var out: Array = []
	var face := String(mi.name).begins_with("Face_")
	for s in mi.mesh.get_surface_count():
		var source := mi.mesh.surface_get_material(s) as StandardMaterial3D
		var current := mi.get_surface_override_material(s) as StandardMaterial3D
		if mi.material_override is StandardMaterial3D:
			current = mi.material_override
		if source == null:
			source = current
		if source == null:
			return []
		var named := ROLES.has(source.resource_name)
		var role: String = ROLES.get(source.resource_name, "metal")
		var color: Color = PALETTE[role] if named else source.albedo_color
		if current != null and current != source:
			var id := current.resource_name
			if character != null and id in ["piel", "sombra", "labio", "pelo", "iris"]:  # color elegido
				color = _character_color(role, current.albedo_color)
			elif id.begins_with("role:"):  # repaint(): color exacto y acabado propio (cuero, tela)
				role = id.trim_prefix("role:")
				color = current.albedo_color
			elif id.is_empty():  # repintado con un color exacto (tela de los habitantes)
				color = current.albedo_color
			else:  # dye(): copia del original oscurecida
				var from := source.albedo_color
				var to := current.albedo_color
				color *= Color(to.r / maxf(from.r, 0.01), to.g / maxf(from.g, 0.01), to.b / maxf(from.b, 0.01))
		var kind := Paint.PLAIN
		if face:
			if role in ["iris", "eye_white"]:
				kind = Paint.EYE
			elif role != "hair":
				kind = Paint.FACE
		elif role == "skin":
			kind = Paint.SKIN
		elif role in ["metal", "metal_dark", "gold"]:
			kind = Paint.METAL
		var no_line := role in NO_OUTLINE or (face and role == "hair")
		out.append([color.to_html(false), int(kind) + (NO_LINE if no_line else 0)])
	return out


static func _source_arrays(mi: MeshInstance3D, detail: bool) -> Array:
	var held := mi.skin == null
	# La cara no se subdivide: los rasgos flotan a milímetros de la piel.
	var mesh := rounded(mi.mesh, MeshBake.SMOOTH_CREASE if held else MeshBake.ROUND_CREASE,
			detail and not held and not String(mi.name).begins_with("Face_"))
	if not _arrays.has(mesh):
		var all: Array = []
		for s in mesh.get_surface_count():
			all.append(mesh.surface_get_arrays(s))
		_arrays[mesh] = all
	return _arrays[mesh]


## Une las superficies de varias piezas en una. Devuelve [malla, skin].
static func _merge(pieces: Array, detail := true) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var rest := PackedFloat32Array()
	var rest_normals := PackedFloat32Array()
	var paint := PackedFloat32Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var skin := Skin.new()
	var binds := {}  # "hueso|pose" -> índice en la skin fundida
	var sources: Array = []
	var per := 0
	for piece: Array in pieces:
		var arrays := _source_arrays(piece[0], detail)
		sources.append(arrays)
		for surface: Array in arrays:
			if surface[Mesh.ARRAY_BONES] != null:
				per = maxi(per, surface[Mesh.ARRAY_BONES].size() / surface[Mesh.ARRAY_VERTEX].size())
	for p in pieces.size():
		var mi: MeshInstance3D = pieces[p][0]
		var remap := PackedInt32Array()
		var same := true
		if per > 0 and mi.skin != null:
			for i in mi.skin.get_bind_count():
				var bone_name := mi.skin.get_bind_name(i)
				var id := "%s|%d|%s" % [bone_name, mi.skin.get_bind_bone(i), mi.skin.get_bind_pose(i)]
				if not binds.has(id):
					binds[id] = skin.get_bind_count()
					if String(bone_name).is_empty():
						skin.add_bind(mi.skin.get_bind_bone(i), mi.skin.get_bind_pose(i))
					else:
						skin.add_named_bind(bone_name, mi.skin.get_bind_pose(i))
				remap.append(binds[id])
				same = same and binds[id] == i
		for s in sources[p].size():
			var surface: Array = sources[p][s]
			var look: Array = pieces[p][1][s]
			var color := Color(look[0]).srgb_to_linear()
			var count: int = surface[Mesh.ARRAY_VERTEX].size()
			var first := vertices.size()
			vertices.append_array(surface[Mesh.ARRAY_VERTEX])
			normals.append_array(surface[Mesh.ARRAY_NORMAL])
			tangents.append_array(surface[Mesh.ARRAY_TANGENT])
			rest.append_array(surface[Mesh.ARRAY_CUSTOM0])
			rest_normals.append_array(surface[Mesh.ARRAY_CUSTOM1])
			var at := paint.size()
			paint.resize(at + count * 4)
			for i in count:
				paint[at] = color.r
				paint[at + 1] = color.g
				paint[at + 2] = color.b
				paint[at + 3] = look[1]
				at += 4
			if per > 0:
				var source_bones: PackedInt32Array = surface[Mesh.ARRAY_BONES]
				var source_weights: PackedFloat32Array = surface[Mesh.ARRAY_WEIGHTS]
				var width := source_bones.size() / count
				if same and width == per:
					bones.append_array(source_bones)
					weights.append_array(source_weights)
				else:
					var base := bones.size()
					bones.resize(base + count * per)
					weights.resize(base + count * per)
					for i in count:
						for k in width:
							var bone := source_bones[i * width + k]
							bones[base + i * per + k] = bone if same else remap[bone]
							weights[base + i * per + k] = source_weights[i * width + k]
			var source_indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
			var start := indices.size()
			indices.resize(start + source_indices.size())
			for i in source_indices.size():
				indices[start + i] = source_indices[i] + first
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vertices
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TANGENT] = tangents
	out[Mesh.ARRAY_CUSTOM0] = rest
	out[Mesh.ARRAY_CUSTOM1] = rest_normals
	out[Mesh.ARRAY_CUSTOM2] = paint
	out[Mesh.ARRAY_INDEX] = indices
	var flags: int = (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
			| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
	if per > 0:
		out[Mesh.ARRAY_BONES] = bones
		out[Mesh.ARRAY_WEIGHTS] = weights
		if per == 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)
	mesh.surface_set_material(0, _painted_material(1 if per > 0 else 2))
	return [mesh, skin if per > 0 else null]


## El material único de personajes (brush_space 1) o de lo que llevan en la mano (2).
static func _painted_material(brush_space: int) -> ShaderMaterial:
	if not _painted.has(brush_space):
		var material := _material("cloth", Color.WHITE, false, brush_space, true).duplicate() as ShaderMaterial
		material.set_shader_parameter("vertex_paint", true)
		for key: String in CHARACTER_PARAMS:
			material.set_shader_parameter(key, CHARACTER_PARAMS[key])
		material.set_meta("outline", true)
		material.next_pass = _outline_material() if _outlined else null
		_materials["painted%d" % brush_space] = material
		_painted[brush_space] = material
	return _painted[brush_space]


## Lleva un color de personaje (piel, pelo, ojos) al tono pintado: el color por defecto cae
## exactamente en la paleta y los demás se desplazan lo mismo en tono, saturación y brillo.
static func _character_color(role: String, chosen: Color) -> Color:
	var base: Color = DEFAULTS["pelo" if role == "hair" else "iris" if role == "iris" else "piel"]
	if role == "skin_shadow":
		base = base.darkened(0.22)
	elif role == "lip":
		base = base.lerp(Color(0.55, 0.22, 0.2), 0.45)
	var target: Color = PALETTE[role]
	var boost := lerpf(target.v / base.v, 1.0, smoothstep(base.v, 0.95, chosen.v))
	return Color.from_hsv(fposmod(chosen.h + target.h - base.h, 1.0),
			clampf(chosen.s * target.s / base.s, 0.0, 1.0), clampf(chosen.v * boost, 0.0, 1.0))


static func _outline_material() -> ShaderMaterial:
	if _outline == null:
		_outline = ShaderMaterial.new()
		_outline.shader = OUTLINE
		_outline.set_shader_parameter("color", OUTLINE_COLOR)
		_outline.set_shader_parameter("width", OUTLINE_WIDTH)
	return _outline


static func _material(role: String, color: Color, face: bool, brush_space: int, outline: bool) -> ShaderMaterial:
	var key := "%s|%s|%s|%d|%s" % [role, color.to_html(), face, brush_space, outline]
	if _materials.has(key):
		return _materials[key]
	var params := PARAMS.duplicate()
	params.brush_space = brush_space
	if role == "grass" or role == "grass_flat":
		params.merge({"kind": 1, "ground_mask": role == "grass", "albedo2": PALETTE.dirt,
				"albedo3": PALETTE.grass_light, "albedo4": PALETTE.paving, "rim": 0.0}, true)
	elif role == "water":
		params.merge({"kind": 2, "albedo2": PALETTE.water_deep, "albedo3": PALETTE.foam, "spec": 0.7,
				"spec_power": 60.0, "spec_hard": 1.0, "emission": 0.08, "brush": 0.184, "rim": 0.0}, true)
	if role in ["metal", "metal_dark", "gold"]:
		params.merge(METAL, true)
	if face or role == "skin":
		params.merge({"brush": 0.08, "ground_grad": 0.0}, true)
	if face:  # menos contraste y sin degradados: se lee mejor
		params.merge({"shade_tint": (params.shade_tint as Vector3).lerp(params.light_tint, 0.42), "rim": 0.0,
				"spec": 0.0, "top_light": 0.0, "ground_grad": 0.0}, true)
		if role in ["iris", "eye_white"]:
			params.emission = 0.16
	if role in PLANTS:
		params.merge({"shade_tint": (params.shade_tint as Vector3).lerp(params.light_tint, 0.3), "rim": 0.0,
				"ground_grad": 0.0, "brush": 0.23}, true)
	if role == "glow":
		params.merge({"emission": 1.25, "brush": 0.0}, true)
	if role.begins_with("flower"):
		params.emission = 0.1
	# El degradado hacia el suelo y la luz de arriba no se aplican a suelo ni agua.
	if params.get("kind", 0) != 0:
		params.merge({"ground_grad": 0.0, "top_light": 0.0}, true)
	params.albedo = color
	params.brush_tex = _brush_texture()
	params.noise_tex = _baked_texture("noise", paint_noise)
	params.cobble_tex = _baked_texture("cobbles", paint_cobbles)
	var result := ShaderMaterial.new()
	result.shader = PAINT
	if brush_space != 1 and not face and not outline and role != "glow":
		result.set_meta("world", true)
		params.dapple = _dapple
	for name: String in params:
		result.set_shader_parameter(name, params[name])
	if outline:
		result.set_meta("outline", true)
		result.next_pass = _outline_material() if _outlined else null
	_materials[key] = result
	return result


## Textura de pinceladas en mosaico (siempre la misma).
static func _brush_texture() -> Texture2D:
	if _brush:
		return _brush
	if ResourceLoader.exists(BAKED % "brush"):
		_brush = ImageTexture.create_from_image(load(BAKED % "brush"))
	else:
		_brush = ImageTexture.create_from_image(paint_strokes())
	return _brush


static func _baked_texture(name: String, paint: Callable) -> Texture2D:
	if not _textures.has(name):
		var image: Image = load(BAKED % name) if ResourceLoader.exists(BAKED % name) else paint.call()
		_textures[name] = ImageTexture.create_from_image(image)
	return _textures[name]


## Valor interpolado en una rejilla que se repite cada `period` celdas.
static func _lattice(values: PackedFloat32Array, period: int, x: float, y: float) -> float:
	var ix := int(x) % period
	var iy := int(y) % period
	var fx := x - floorf(x)
	var fy := y - floorf(y)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var jx := (ix + 1) % period
	var jy := (iy + 1) % period
	return lerpf(lerpf(values[iy * period + ix], values[iy * period + jx], fx),
			lerpf(values[jy * period + ix], values[jy * period + jx], fx), fy)


## Ruido del suelo y de la sombra moteada: r = 32 celdas, g = 96, b = mezcla de dos tamaños.
static func paint_noise() -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var coarse := PackedFloat32Array()
	var fine := PackedFloat32Array()
	for i in 32 * 32:
		coarse.append(rng.randf())
	for i in 96 * 96:
		fine.append(rng.randf())
	var size := 512
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var a := _lattice(coarse, 32, x * 32.0 / size, y * 32.0 / size)
			var b := _lattice(fine, 96, x * 96.0 / size, y * 96.0 / size)
			image.set_pixel(x, y, Color(a, b, a * 0.65 + b * 0.35))
	image.generate_mipmaps()
	return image


## Empedrado de 16x16 piedras que se repite: r = distancia al centro, g = hasta la junta, b = tono.
static func paint_cobbles() -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	const STONES := 16
	var points: Array[Vector2] = []
	var tones: Array[float] = []
	for i in STONES * STONES:
		points.append(Vector2(0.15 + 0.7 * rng.randf(), 0.15 + 0.7 * rng.randf()))
		tones.append(rng.randf())
	var size := 512
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5) * STONES / size
			var cell := Vector2i(p)
			var near := 8.0
			var next := 8.0
			var tone := 0.0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var other := cell + Vector2i(dx, dy)
					var id := posmod(other.y, STONES) * STONES + posmod(other.x, STONES)
					var d := p.distance_squared_to(Vector2(other) + points[id])
					if d < near:
						next = near
						near = d
						tone = tones[id]
					elif d < next:
						next = d
			image.set_pixel(x, y, Color(sqrt(near), sqrt(next) - sqrt(near), tone))
	image.generate_mipmaps()
	return image


static func paint_strokes() -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var size := 256
	var data := PackedFloat32Array()
	data.resize(size * size)
	data.fill(0.5)
	for stroke in 1500:
		var center := Vector2(rng.randf() * size, rng.randf() * size)
		var dir := Vector2.from_angle(rng.randf_range(-0.5, 0.5) - 0.9)
		var long := rng.randf_range(9.0, 24.0)
		var wide := rng.randf_range(2.5, 6.0)
		var value := rng.randf_range(0.05, 0.95)
		for y in range(-int(long), int(long) + 1):
			for x in range(-int(long), int(long) + 1):
				var p := Vector2(x, y)
				var d := Vector2(p.dot(dir) / long, p.dot(dir.orthogonal()) / wide).length()
				if d < 1.0:
					var at := Vector2i(posmod(int(center.x) + x, size), posmod(int(center.y) + y, size))
					var i := at.y * size + at.x
					data[i] = lerpf(data[i], value, (1.0 - d * d * d) * 0.75)
	var image := Image.create_empty(size, size, false, Image.FORMAT_L8)
	for y in size:
		for x in size:
			image.set_pixel(x, y, Color(data[y * size + x], 0, 0))
	image.generate_mipmaps()
	return image
