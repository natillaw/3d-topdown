extends Node3D
## Cliente de la arena: lee el teclado y el ratón, manda la entrada al servidor y dibuja lo que devuelve.
## No toca la simulación: solo usa los diccionarios de LocalServer.tick().

const PX := 1.0 / 40.0  # 1 m = 40 px de simulación
## Cámara isométrica única y fija: en PvP todos ven lo mismo.
const CAM_PITCH := deg_to_rad(-35.264)
const CAM_YAW := deg_to_rad(45.0)
const CAM_SIZE := 9.75  # metros de alto visibles
const CAM_DISTANCE := 30.0

var server := LocalServer.new()
var hero: Fighter
var foe: Fighter
var camera := Camera3D.new()
var hud := ArenaHud.new()
var fx := CombatFx.new()
var state: Dictionary = {}

var _reticle: MeshInstance3D
var _foe_area: MeshInstance3D
var _own_area: MeshInstance3D
var _own_attack: Dictionary = {}
var _own_left := 0.0
var _aim_point := Vector2(480, 300)
var _foe_state := -1
## Si devuelve algo, sustituye al teclado (capturas automáticas).
var scripted_input: Callable


func _ready() -> void:
	_build_arena()
	var saved := CharacterSave.load_character()
	hero = _fighter(saved["sex"], saved["face"], saved["hair"], saved["beard"], saved["gear"])
	CharacterSave.apply(hero, saved)
	foe = _fighter("male", "duro", "peinado", "corta", ["chest", "hands", "legs", "boots"])
	foe.dye(Color(0.55, 0.3, 0.22))
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAM_SIZE
	camera.far = 80.0  # con la cámara ortogonal, un alcance enorme deja las sombras borrosas
	add_child(camera)
	camera.make_current()
	add_child(hud)
	add_child(fx)
	_reticle = _ring()
	_foe_area = _area(Color(1.0, 0.18, 0.1))
	_own_area = _area(Color(0.25, 0.6, 1.0))
	state = _initial_state()
	var me: Dictionary = state["player"]
	hero.position = Vector3(me["position"][0] * PX, 0, me["position"][1] * PX)
	_update_camera()


func _initial_state() -> Dictionary:
	return server.snapshot()


func _fighter(sex: String, face: String, hair: String, beard: String, gear: Array) -> Fighter:
	var fighter := Fighter.new()
	fighter.sex = sex
	fighter.face = face
	fighter.hair = hair
	fighter.beard = beard
	add_child(fighter)
	fighter.build()
	for slot: String in gear:
		fighter.equip(slot, "knight")
	fighter.arm()
	fighter.player.get_animation("ual1/Jump").loop_mode = Animation.LOOP_LINEAR
	fighter.player.get_animation("ual2/Idle_Shield").loop_mode = Animation.LOOP_LINEAR
	return fighter


func _build_arena() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.62, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.5
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var size := LocalServer.ARENA.size * PX
	_box(Vector3(size.x / 2, -0.25, size.y / 2), Vector3(size.x, 0.5, size.y), Color(0.27, 0.34, 0.2))
	for side: Array in [[Vector3(size.x / 2, 0.6, -0.25), Vector3(size.x + 1, 1.2, 0.5)],
			[Vector3(size.x / 2, 0.6, size.y + 0.25), Vector3(size.x + 1, 1.2, 0.5)],
			[Vector3(-0.25, 0.6, size.y / 2), Vector3(0.5, 1.2, size.y)],
			[Vector3(size.x + 0.25, 0.6, size.y / 2), Vector3(0.5, 1.2, size.y)]]:
		_box(side[0], side[1], Color(0.34, 0.32, 0.3))
	for platform: Dictionary in LocalServer.PLATFORMS:
		var rect: Rect2 = platform["rect"]
		var height: float = platform["height"] * PX
		var center := rect.get_center() * PX
		_box(Vector3(center.x, height / 2, center.y), Vector3(rect.size.x * PX, height, rect.size.y * PX), Color(0.45, 0.42, 0.38))
		_box(Vector3(center.x, height + 0.01, center.y), Vector3(rect.size.x * PX - 0.2, 0.02, rect.size.y * PX - 0.2), Color(0.55, 0.52, 0.46))


func _box(at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	add_child(instance)


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material


func _ring() -> MeshInstance3D:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.16
	torus.outer_radius = 0.22
	torus.material = _flat_material(Color(1, 1, 1, 0.8))
	var instance := MeshInstance3D.new()
	instance.mesh = torus
	add_child(instance)
	return instance


func _area(color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = ImmediateMesh.new()
	instance.set_meta("color", color)
	add_child(instance)
	return instance


## Dibuja en el suelo la forma de un ataque: contorno completo y relleno según el progreso.
func _draw_area(area: MeshInstance3D, attack: Dictionary, origin: Vector3, progress: float) -> void:
	var mesh := area.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var shape: String = attack.get("shape", "")
	if shape not in ["cone", "line", "circle"]:
		return
	var color: Color = area.get_meta("color")
	var dir := Vector2(attack["dir"][0], attack["dir"][1]).normalized()
	var reach: float = attack["range"] * PX
	for layer: Array in [[1.0, 0.18], [progress, 0.38]]:
		var points: Array[Vector3] = []
		var length: float = reach * layer[0]
		if length <= 0.01:
			continue
		if shape == "line":
			var side := dir.orthogonal() * float(attack["width"]) * PX / 2.0
			var tip := dir * length
			for corner: Vector2 in [side, side + tip, -side + tip, side, -side + tip, -side]:
				points.append(origin + Vector3(corner.x, 0.04, corner.y))
		else:
			var arc: float = TAU if shape == "circle" else deg_to_rad(attack["arc"])
			for i in 24:
				var a := dir.angle() - arc / 2 + arc * i / 24.0
				var b := dir.angle() - arc / 2 + arc * (i + 1) / 24.0
				points.append(origin + Vector3(0, 0.04, 0))
				points.append(origin + Vector3(cos(a) * length, 0.04, sin(a) * length))
				points.append(origin + Vector3(cos(b) * length, 0.04, sin(b) * length))
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _flat_material(Color(color, layer[1])))
		for point in points:
			mesh.surface_add_vertex(point)
		mesh.surface_end()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://client/menu.tscn")


func _read_input() -> Dictionary:
	var message := InputMessage.new()
	var me: Dictionary = state["player"]
	var feet := Vector2(me["position"][0], me["position"][1])
	var aim := _aim_point - feet
	message.aim_dir = aim.normalized() if aim.length_squared() > 4.0 else Vector2(me["aim"][0], me["aim"][1])
	message.target_pos = _aim_point
	if scripted_input.is_valid():
		scripted_input.call(message)
		_aim_point = feet + message.aim_dir * 120.0
		return message.to_dict()
	# Arriba en pantalla es siempre W: la entrada se gira lo mismo que la cámara.
	message.move_dir = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).normalized().rotated(-CAM_YAW)
	message.actions = {
		"basic": Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),
		"dodge": Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),  # "dodge" = defensa de la clase
		"jump": Input.is_physical_key_pressed(KEY_SPACE),
		"s1": Input.is_physical_key_pressed(KEY_Q),
		"s2": Input.is_physical_key_pressed(KEY_E),
		"s3": Input.is_physical_key_pressed(KEY_R),
		"ultimate": Input.is_physical_key_pressed(KEY_F),
	}
	return message.to_dict()


func _physics_process(delta: float) -> void:
	state = server.tick(_read_input(), delta)
	for event: Dictionary in state["events"]:
		_on_event(event)


func _on_event(event: Dictionary) -> void:
	match String(event["t"]):
		"skill":
			_own_attack = event
			_own_left = event["windup"] + event["active"] + event["recovery"]
			_play_skill(hero, event)
		"strike":
			fx.strike(event, hero)
		"hit":
			var heavy: bool = event["slot"] in ["M2", "ULTIMATE"]
			hero.hitstop(0.07 if heavy or event["critical"] else 0.035)
			foe.flash()
			fx.hit(foe, _at(event["from"], 0.0), event["damage"], event["critical"], heavy)
		"hurt":
			hero.flash(Color(1, 0.2, 0.15))
			fx.hurt(hero.position, event["amount"])
		"parry":
			hud.say("¡Parry!")
			fx.parry(hero.position, _at(event["from"], 0.0))
		"blocked":
			hud.say("Bloqueado", 0.4)
			fx.block(hero.position, _at(event["from"], 0.0))
		"evaded":
			hud.say("Fuera de alcance", 0.4)
		"denied":
			hud.say({"cooldown": "Aún no está lista", "cost": "Falta Furia", "resource": "Falta Furia"}.get(event["reason"], "No disponible"), 0.6)
		"enemy_died":
			hud.say("Enemigo abatido", 1.5)


## Animación de una habilidad; vale para el propio personaje y para el rival.
func _play_skill(fighter: Fighter, event: Dictionary) -> void:
	var windup: float = event["windup"]
	var follow: float = event["active"] + event["recovery"]
	match String(event["slot"]):
		"M1":
			var combo: int = event["combo"]
			fighter.attack(["ual2/Sword_Regular_A", "ual2/Sword_Regular_B", "ual2/Sword_Regular_C"][combo % 3],
					0.5, windup, follow, 0.0, 0.6 if combo % 3 == 2 else 1.0)
		"M2":
			fighter.attack("ual1/Sword_Attack", 0.45, windup, follow)
		"S1":
			fighter.attack("ual2/Shield_Dash", 0.6, windup + event["active"], event["recovery"])
		"S2":
			fighter.attack("ual2/Idle_Shield_Break", 0.4, windup, follow)
		"S3":
			fighter.attack("ual2/Sword_Regular_C", 0.35, windup, follow, 0.0, 0.7)
		_:
			fighter.attack("class/standing_melee_run_jump_attack", 0.55, windup, follow, 0.2, 0.8)


## Punto de la simulación (array [x, y] del evento) en el mundo.
func _at(point: Array, height: float) -> Vector3:
	return Vector3(point[0] * PX, height * PX, point[1] * PX)


func _process(delta: float) -> void:
	var me: Dictionary = state["player"]
	_pose_player(hero, me, delta)

	var enemy: Dictionary = state["enemies"][0]
	var spot := Vector2(enemy["position"][0], enemy["position"][1])
	var foe_before := foe.position
	foe.position = Vector3(spot.x * PX, 0, spot.y * PX)
	var foe_speed := foe_before.distance_to(foe.position) / maxf(delta, 0.001)
	foe.face_to(Vector2(enemy["facing"][0], enemy["facing"][1]), delta, 10.0)
	_update_foe_attack(enemy)
	foe.pose(delta, foe_speed, false, false, enemy["alive"])

	_update_camera()
	_own_left = maxf(0.0, _own_left - delta)
	_telegraph_own(me)
	hud.refresh(delta, me, enemy, _threat(enemy))


## Coloca y anima un personaje a partir del estado de un jugador.
func _pose_player(fighter: Fighter, data: Dictionary, delta: float) -> void:
	var before := fighter.position
	fighter.position = Vector3(data["position"][0] * PX, data["z"] * PX, data["position"][1] * PX)
	var moved := Vector2(fighter.position.x - before.x, fighter.position.z - before.z)
	var velocity := Vector2(data["velocity"][0], data["velocity"][1]) * PX
	if data["state"] != 0:
		fighter.face_to(Vector2(data["attack_dir"][0], data["attack_dir"][1]), delta, 1000.0)  # gira al instante
	elif data["blocking"]:
		fighter.face_to(Vector2(data["aim"][0], data["aim"][1]), delta)
	elif velocity.length() > 0.2 or moved.length() > 0.02:
		fighter.face_to(velocity, delta)
	fighter.pose(delta, velocity.length(), data["airborne"], data["blocking"], data["alive"])


## El básico es tan corto que su aviso solo parpadearía: se dibujan los de las habilidades.
func _telegraph_own(me: Dictionary) -> void:
	var basic: bool = _own_attack.get("slot", "") == "M1"
	_telegraph(_own_area, _own_attack, 0.0 if basic else _own_left, hero, me)


## Área en el suelo mientras un jugador prepara su ataque.
func _telegraph(area: MeshInstance3D, attack: Dictionary, left: float, fighter: Fighter, data: Dictionary) -> void:
	if left > 0.0 and data["state"] == 1:
		var shape := attack.duplicate()
		if shape["shape"] == "circle":
			shape["range"] = minf(shape["range"], 130.0)
		_draw_area(area, shape, fighter.position,
				1.0 - (left - attack["active"] - attack["recovery"]) / maxf(attack["windup"], 0.01))
	else:
		(area.mesh as ImmediateMesh).clear_surfaces()


func _update_foe_attack(enemy: Dictionary) -> void:
	var phase: int = enemy["state"]
	if enemy.has("attack") and phase == EnemySim.State.TELEGRAPH:
		var attack: Dictionary = enemy["attack"]
		if _foe_state != EnemySim.State.TELEGRAPH:
			var lunge: bool = attack["shape"] == "line"
			foe.attack("ual2/Sword_Dash" if lunge else "ual1/Sword_Attack", 0.45, attack["windup"],
					attack["active"] + attack["recovery"])
		_draw_area(_foe_area, attack, foe.position, enemy["telegraph"])
	else:
		(_foe_area.mesh as ImmediateMesh).clear_surfaces()
	_foe_state = phase


## Aviso cuando el enemigo prepara un ataque y la cámara no lo ve.
func _threat(enemy: Dictionary) -> String:
	if not enemy["alive"] or enemy["state"] != EnemySim.State.TELEGRAPH:
		return ""
	var chest := foe.position + Vector3.UP
	if not camera.is_position_behind(chest) and get_viewport().get_visible_rect().has_point(camera.unproject_position(chest)):
		return ""
	var local := camera.global_transform.affine_inverse() * chest
	return "◀ ¡Ataque!" if local.x < 0.0 else "¡Ataque! ▶"


## La cámara sigue al personaje; el cursor marca el punto del suelo al que se apunta.
func _update_camera() -> void:
	var look := Basis(Vector3.UP, CAM_YAW) * Basis(Vector3.RIGHT, CAM_PITCH)
	camera.global_transform = Transform3D(look, hero.position + Vector3.UP * 0.8 + look.z * CAM_DISTANCE)
	camera.h_offset = 0.0  # el temblor se aplica después de calcular el punto apuntado
	camera.v_offset = 0.0
	if not scripted_input.is_valid():
		_aim_point = _ground_under(get_viewport().get_mouse_position()) / PX
	var height := 0.0
	for platform: Dictionary in LocalServer.PLATFORMS:
		if (platform["rect"] as Rect2).has_point(_aim_point):
			height = maxf(height, platform["height"] * PX)
	_reticle.position = Vector3(_aim_point.x * PX, height + 0.05, _aim_point.y * PX)
	var shake := fx.shake_offset()
	camera.h_offset = shake.x
	camera.v_offset = shake.y


## Punto (x, z) bajo el cursor: la superficie más alta que toca el rayo, plataforma o suelo.
func _ground_under(screen: Vector2) -> Vector2:
	var from := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	var heights: Array[float] = [0.0]
	for platform: Dictionary in LocalServer.PLATFORMS:
		heights.append(platform["height"])
	heights.sort()
	heights.reverse()
	for height: float in heights:
		var point := from + ray * ((height * PX - from.y) / ray.y)
		var flat := Vector2(point.x, point.z)
		if height == 0.0 or LocalServer.PLATFORMS.any(func(p: Dictionary) -> bool:
				return p["height"] == height and (p["rect"] as Rect2).has_point(flat / PX)):
			return flat
	return Vector2.ZERO
