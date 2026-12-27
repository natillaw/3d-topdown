extends Node3D
## Diorama de muestra del estilo: escenario, héroe, personaje femenino, enemigo, luz y cámaras.
## Todo el aspecto sale de client/art (ArtKit); aquí solo está la composición.

const Scenery := preload("res://tools/styles/scenery.gd")

const ENEMY_DYE := Color(0.62, 0.34, 0.27)
const PITCH := -35.264
const YAW := 45.0
const HERO_AT := Vector2(-0.7, 0.9)
const FEMALE_AT := Vector2(-2.7, -0.1)
const ENEMY_AT := Vector2(1.7, 0.45)
const HERO_YAW := 82.0  # 45 = de frente a la cámara; 135 = de lado hacia la derecha

var hero: Fighter
var female: Fighter
var enemy: Fighter
var art: Node3D


## `posed` = false deja los personajes libres para animarlos (muestra en movimiento).
func build(posed := true) -> void:
	var scenery := Scenery.new()
	scenery.build(self)
	for mi: MeshInstance3D in scenery.role_of:
		var role: String = scenery.role_of[mi]
		mi.material_override = ArtKit.material(role)
		if role in ["grass", "water"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero = character("male", {"face": "joven", "hair": "peinado", "beard": "corta"},
			["shoulders", "chest", "hands", "legs", "boots"], true)
	female = character("female", {"face": "fino", "hair": "coleta"}, ["boots", "shoulders"], false)
	blonde(female)
	enemy = character("male", {"face": "duro", "beard": "larga"}, LowpolyCharacter.SLOTS, true)
	enemy.dye(ENEMY_DYE)  # después de pintar, a propósito: ArtKit debe seguirle
	_place(hero, HERO_AT, HERO_YAW, "ual1/Sword_Idle", 0.3, posed)
	_place(female, FEMALE_AT, 58.0, "ual1/Idle", 0.2, posed)
	_place(enemy, ENEMY_AT, -52.0, "ual1/Sword_Attack" if posed else "ual1/Sword_Idle", 0.42, posed)
	if posed:
		_slash.call_deferred()
	art = ArtKit.environment(1.0)
	add_child(art)
	var lamp := OmniLight3D.new()  # la ventana cálida
	lamp.position = Scenery.at(6.3, -4.1) + Vector3(-0.2, 1.2, 1.9)
	lamp.light_color = Color(1.0, 0.62, 0.25)
	lamp.light_energy = 1.3
	lamp.omni_range = 2.6
	add_child(lamp)


func character(sex: String, look: Dictionary, gear: Array, armed: bool) -> Fighter:
	var c := Fighter.new()
	c.sex = sex
	for key: String in look:
		c.set(key, look[key])
	add_child(c)
	c.build()
	for slot: String in gear:
		c.equip(slot, "knight")
	if armed:
		c.arm()
	ArtKit.apply_character(c)
	return c


## Rubio del diorama: un color exacto, igual que repinta la ciudad a sus habitantes.
func blonde(c: LowpolyCharacter) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = ArtKit.PALETTE.hair_blonde
	for mi in c.meshes:
		if String(mi.name) == "Hair_" + c.hair:
			mi.set_surface_override_material(0, paint)


func _place(c: LowpolyCharacter, at: Vector2, degrees: float, anim: String, fraction: float, posed: bool) -> void:
	c.position = Scenery.at(at.x, at.y)
	c.rotation_degrees.y = degrees
	c.player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	c.player.play(anim)
	c.player.seek(c.player.get_animation(anim).length * fraction, true)
	if posed:
		c.player.speed_scale = 0.0
		c.set_process(false)  # el rig volvería a poner la velocidad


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
	m.shader = load("res://tools/styles/shaders/slash.gdshader")
	m.set_shader_parameter("core", ArtKit.PALETTE.fx_core)
	m.set_shader_parameter("tail", ArtKit.PALETTE.fx)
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
		glow.albedo_color = ArtKit.PALETTE.fx_core if i % 2 else ArtKit.PALETTE.fx
		spark.material_override = glow
		add_child(spark)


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
	return cam


## SubViewport con su propio mundo, con el antialiasing del estilo.
static func viewport(size: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = size
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.positional_shadow_atlas_size = 1024
	return view
