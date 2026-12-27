extends Node3D
## El diorama completo con un estilo aplicado: escenario, tres personajes, tajo, luz y cámaras.
## La composición, las poses y las cámaras son iguales en todos los estilos.

const Scenery := preload("res://tools/styles/scenery.gd")
const MeshTools := preload("res://tools/styles/mesh_tools.gd")
const Presets := preload("res://tools/styles/style_presets.gd")
const Proportions := preload("res://tools/styles/proportions.gd")

const SURFACE := preload("res://tools/styles/shaders/surface.gdshader")
const OUTLINE := preload("res://tools/styles/shaders/outline.gdshader")

## Material de la malla original -> rol.
const ROLES := {"piel": "skin", "sombra": "skin_shadow", "labio": "lip", "pelo": "hair", "iris": "iris",
	"ojo": "pupil", "blanco": "eye_white", "tela": "cloth", "ropa": "underwear", "cuero": "leather",
	"acero": "metal", "acero_osc": "metal_dark", "rojo": "accent", "oro": "gold"}
const ENEMY_DYE := Color(0.62, 0.34, 0.27)
const PITCH := -35.264
const YAW := 45.0
const HERO_AT := Vector2(-0.7, 0.9)
const FEMALE_AT := Vector2(-2.7, -0.1)
const ENEMY_AT := Vector2(1.7, 0.45)
const HERO_YAW := 82.0  # 45 = de frente a la cámara; 135 = de lado hacia la derecha

static var _meshes := {}
static var _brush_texture: Texture2D

var index := 0
var style: Dictionary
var colors: Dictionary
var view_scale := 1.0  # el contorno es más grueso en la vista de cerca
var hero: LowpolyCharacter
var female: LowpolyCharacter
var enemy: LowpolyCharacter
var _materials := {}
var _outline: ShaderMaterial


func build(style_index: int, proportion := "Realista", animation := "") -> void:
	index = style_index
	style = Presets.STYLES[index]
	colors = Presets.palette(index)
	_make_textures()
	if style.has("outline"):
		_outline = ShaderMaterial.new()
		_outline.shader = OUTLINE
		_outline.set_shader_parameter("color", Color(style.outline.color))
		_outline.set_shader_parameter("width", style.outline.width)
	var scenery := Scenery.new()
	scenery.build(self, style.geo)
	for mi: MeshInstance3D in scenery.role_of:
		var role: String = scenery.role_of[mi]
		mi.material_override = _material(role, false)
		mi.visible = style.get("leaves", true) or role not in ["leaves", "leaves_red"]
		if role in ["tuft", "leaves", "leaves_red", "grass", "water"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
					if role in ["grass", "water"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif _outline and role not in ["flower_red", "flower_white", "flower_yellow", "glow"]:
			mi.material_overlay = _outline

	var run := animation == "run"
	hero = _character("male", {"face": "joven", "hair": "peinado", "beard": "corta"},
			["shoulders", "chest", "hands", "legs", "boots"], proportion, true, Color.WHITE)
	_place(hero, HERO_AT, HERO_YAW, "ual1/Jog_Fwd" if run else "ual1/Sword_Idle", 0.65 if run else 0.3)
	female = _character("female", {"face": "fino", "hair": "coleta", "hair_color": Color.WHITE},
			["boots", "shoulders"], proportion, false, Color.WHITE)
	_place(female, FEMALE_AT, 58.0, "ual1/Jog_Fwd" if run else "ual1/Idle", 0.55 if run else 0.2)
	if animation.is_empty():
		enemy = _character("male", {"face": "duro", "beard": "larga"},
				["head", "shoulders", "chest", "hands", "legs", "boots"], "Realista", true, ENEMY_DYE)
		_place(enemy, ENEMY_AT, -52.0, "ual1/Sword_Attack", 0.42)
		_slash.call_deferred()
	_lights()


func _character(sex: String, look: Dictionary, gear: Array, proportion: String, armed: bool,
		dye: Color) -> LowpolyCharacter:
	var c := LowpolyCharacter.new()
	c.sex = sex
	for key: String in look:
		if key != "hair_color":
			c.set(key, look[key])
	add_child(c)
	c.build()
	for slot: String in gear:
		c.equip(slot, "knight")
	for mi in c.meshes:
		if not mi.visible:
			continue
		var id := "%s|%s|%s|%s" % [sex, mi.name, style.geo, mi.mesh.resource_path]
		if not _meshes.has(id):
			# La cara no se subdivide: los rasgos flotan a milímetros de la piel.
			_meshes[id] = MeshTools.treat(mi.mesh, style.geo, not String(mi.name).begins_with("Face_"))
		mi.mesh = _meshes[id]
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, null)
	Proportions.apply(c, proportion)
	if armed:
		c.attach_to_hand(_sword(proportion), "r")
	var female_hair := sex == "female"
	for mi in c.meshes:
		if not mi.visible:
			continue
		var face := String(mi.name).begins_with("Face_")
		var armor := String(mi.name).begins_with("Armor_")
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s)
			var role: String = ROLES.get(base.resource_name, "metal")
			if female_hair and role == "hair":
				role = "hair_alt"
			var tint := dye if armor else Color.WHITE
			mi.set_surface_override_material(s, _material(role, face, tint))
		if _outline and not face:
			mi.material_overlay = _outline
		elif _outline:
			mi.material_overlay = _face_outline()
	return c


var _thin: ShaderMaterial

func _face_outline() -> ShaderMaterial:
	# En la cara solo un hilo: un contorno normal emborrona ojos y boca.
	if _thin == null:
		_thin = _outline.duplicate()
		_thin.set_shader_parameter("width", 0.35)
	return _thin


func _sword(proportion: String) -> Node3D:
	var node := Node3D.new()
	var scene := (load("res://assets/models/lowpoly/sword.glb") as PackedScene).instantiate()
	var size: float = Proportions.PRESETS[proportion].get("hand", 1.0)
	for source: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := MeshInstance3D.new()
		var id := "sword|%s|%s" % [source.name, style.geo]
		if not _meshes.has(id):
			_meshes[id] = MeshTools.treat(source.mesh, "flat" if style.geo == "flat" else "smooth", false)
		mi.mesh = _meshes[id]
		mi.scale = Vector3.ONE * size
		for s in mi.mesh.get_surface_count():
			var role: String = ROLES.get(mi.mesh.surface_get_material(s).resource_name, "metal")
			mi.set_surface_override_material(s, _material(role, false))
		if _outline:
			mi.material_overlay = _outline
		node.add_child(mi)
	scene.free()
	return node


func _place(c: LowpolyCharacter, at: Vector2, degrees: float, anim: String, fraction: float) -> void:
	c.position = Scenery.at(at.x, at.y)
	c.rotation_degrees.y = degrees
	c.player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	c.player.play(anim)
	c.player.seek(c.player.get_animation(anim).length * fraction, true)
	c.player.speed_scale = 0.0


func _material(role: String, face: bool, tint := Color.WHITE) -> ShaderMaterial:
	var key := "%s|%s|%s" % [role, face, tint.to_html()]
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	var params: Dictionary = (style.params as Dictionary).duplicate()
	var base_role := role
	var color: Color
	if role == "hair_alt":
		base_role = "hair"
		color = colors.hair_alt
	elif role == "grass":
		color = colors.grass
		params.kind = 1
		params.albedo2 = colors.dirt
		params.albedo3 = colors.grass_light
	elif role == "water":
		color = colors.water
		params.kind = 2
		params.albedo2 = colors.water_deep
		params.albedo3 = colors.foam
		params.spec = 0.7
		params.spec_power = 60.0
		params.spec_hard = 1.0
		params.emission = 0.08
		params.brush = float(params.get("brush", 0.0)) * 0.4
	else:
		color = colors[role]
	if base_role in ["metal", "metal_dark", "gold"]:
		params.merge(style.get("metal", {}), true)
		params.patches = 0.0
	if base_role == "skin":
		params.merge(style.get("skin", {}), true)
	if role in ["grass", "water"]:
		params.rim = 0.0  # en superficies planas la luz de contorno lo lava todo
	if style.get("rim_characters_only", false) and role in ["roof", "wall", "stone", "rock", "moss"]:
		params.rim = 0.0
	if base_role == "hair":
		params.merge(style.get("hair", {}), true)
	if face or base_role == "skin":
		params.merge(style.get("face", {}), true)
	if face:
		# La cara se lee mejor con menos contraste y sin degradados encima.
		params.shade_tint = (params.shade_tint as Vector3).lerp(params.light_tint, 0.42)
		params.rim = 0.0
		params.spec = 0.0
		params.top_light = 0.0
		params.ground_grad = 0.0
		params.wrap = maxf(params.get("wrap", 0.0), 0.5)
		if role in ["iris", "eye_white"]:
			params.emission = 0.16
	if role in ["tuft", "leaves", "leaves_red", "flower_red", "flower_white", "flower_yellow"]:
		params.shade_tint = (params.shade_tint as Vector3).lerp(params.light_tint, 0.3)
		params.rim = 0.0
		params.ground_grad = 0.0
		params.brush = float(params.get("brush", 0.0)) * 0.5
		params.wrap = 0.6
	if role == "glow":
		params.emission = 1.25
		params.brush = 0.0
	if role.begins_with("flower"):
		params.emission = 0.1
	params.albedo = color * tint
	params.brush_tex = _brush_texture
	for name: String in params:
		m.set_shader_parameter(name, params[name])
	_materials[key] = m
	return m


## Textura de pinceladas en mosaico.
static func _make_textures() -> void:
	if _brush_texture:
		return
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
	_brush_texture = ImageTexture.create_from_image(image)


## Media luna que acaba en la punta de la espada enemiga.
func _slash() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var attach := enemy.skeleton.get_node_or_null("Hand_r") as Node3D
	var sword := attach.get_child(0) as Node3D
	var tip := sword.global_transform * Vector3(0, 0.82, 0)
	var center := enemy.global_position + Vector3.UP * 1.1
	var reach := tip - center
	reach.y *= 0.35
	var radius := clampf(reach.length(), 1.05, 1.5)
	var end := atan2(reach.x, reach.z)
	var sweep: float = 2.7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 24
	for i in steps + 1:
		var t := i / float(steps)
		var a := end - sweep * (1.0 - t)
		var dir := Vector3(sin(a), 0, cos(a))
		var height := center.y + lerpf(0.55, clampf(tip.y - center.y, -0.4, 0.3), t)
		var width := 0.5 * sin(PI * clampf(t * 0.86, 0.0, 1.0)) + 0.02
		for side in 2:
			st.set_uv(Vector2(t, side))
			var r := radius - width * (1.0 - side)
			st.add_vertex(Vector3(center.x, height, center.z) + dir * r)
	for i in steps:
		for k: int in [0, 1, 3, 0, 3, 2]:
			st.add_index(i * 2 + k)
	var m := ShaderMaterial.new()
	var solid: bool = style.get("solid_fx", false)
	m.shader = load("res://tools/styles/shaders/slash_solid.gdshader" if solid else "res://tools/styles/shaders/slash.gdshader")
	m.set_shader_parameter("core", colors.fx_core)
	m.set_shader_parameter("tail", colors.fx)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for i in 14:  # chispas
		var a := end - 0.12 * i + 0.3
		var p := center + Vector3(sin(a), 0, cos(a)) * (radius + 0.1 + 0.02 * ((i * 7) % 11))
		p.y += -0.35 + 0.1 * ((i * 5) % 9)
		var spark := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * (0.03 + 0.012 * (i % 3))
		spark.mesh = mesh
		spark.position = p
		spark.rotation = Vector3(0.7, a, 0.6)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = colors.fx_core if i % 2 else colors.fx
		spark.material_override = glow
		add_child(spark)


func _lights() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	env.environment = e
	e.background_mode = Environment.BG_COLOR
	e.background_color = colors.sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	if style.has("glow"):
		e.glow_enabled = true
		e.glow_intensity = style.glow
		e.glow_bloom = 0.0
		e.glow_hdr_threshold = 1.05
		e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	add_child(env)
	var sun := DirectionalLight3D.new()
	var d: Vector3 = style.sun
	add_child(sun)
	sun.look_at_from_position(Scenery.at(d.x, d.z, d.y), Vector3.ZERO)
	sun.light_color = Color.WHITE
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 2.0
	sun.shadow_blur = style.get("softness", 1.0)
	var lamp := OmniLight3D.new()  # la ventana cálida
	lamp.position = Scenery.at(6.3, -4.1) + Vector3(-0.2, 1.2, 1.9)
	lamp.light_color = Color(1.0, 0.62, 0.25)
	lamp.light_energy = 1.3
	lamp.omni_range = 2.6
	add_child(lamp)


# ── Cámaras ──────────────────────────────────────────────────────────────

func camera(close: bool) -> Camera3D:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 80.0
	var target := Vector3(0, 0.8, 0)
	var basis := Basis.from_euler(Vector3(deg_to_rad(PITCH), deg_to_rad(YAW), 0))
	cam.size = 9.75
	if close:
		basis = Basis.from_euler(Vector3(deg_to_rad(-8.0), deg_to_rad(HERO_YAW - 30.0), 0))
		cam.size = 1.28
		target = hero.bone_position("spine_03") + Vector3.UP * 0.02
	cam.transform = Transform3D(basis, target + basis.z * 25.0)
	add_child(cam)
	if style.has("post"):
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2.ONE
		quad.mesh = mesh
		quad.extra_cull_margin = 100.0
		quad.position.z = -1.0
		var m := ShaderMaterial.new()
		m.render_priority = 100
		m.shader = load("res://tools/styles/shaders/post_pixel.gdshader")
		var ramp := Presets.ramp(colors)
		m.set_shader_parameter("palette", ramp)
		m.set_shader_parameter("palette_size", ramp.size())
		m.set_shader_parameter("dither", 0.04)
		quad.material_override = m
		cam.add_child(quad)
	return cam


## SubViewport listo para mostrar la escena a `size` píxeles (con el factor de píxel del estilo).
static func viewport(style_index: int, size: Vector2i) -> SubViewport:
	var s: Dictionary = Presets.STYLES[style_index]
	var factor: int = s.get("pixel", 1)
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(ceili(size.x / float(factor)), ceili(size.y / float(factor)))
	view.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X][s.get("msaa", 2)]
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.positional_shadow_atlas_size = 1024
	return view


## Control que enseña el viewport a tamaño final: píxeles duros o acabado de color.
func display(view: SubViewport, size: Vector2) -> Control:
	var factor: int = style.get("pixel", 1)
	var holder := Control.new()
	holder.clip_contents = true
	holder.size = size
	var rect := TextureRect.new()
	rect.texture = view.get_texture()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.size = Vector2(view.size * factor) if factor > 1 else size
	rect.position = ((size - rect.size) / 2).floor()
	if factor > 1:
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if style.has("grade"):
		var m := ShaderMaterial.new()
		m.shader = load("res://tools/styles/shaders/grade.gdshader")
		for name: String in style.grade:
			m.set_shader_parameter(name, style.grade[name])
		rect.material = m
	holder.add_child(rect)
	return holder
