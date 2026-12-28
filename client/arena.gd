extends Node3D
## Cliente de la arena: lee el teclado y el ratón, manda la entrada al servidor y dibuja lo que devuelve.
## No toca la simulación: solo usa los diccionarios de LocalServer.tick().

const GearLook := preload("res://client/gear_look.gd")
const PX := 1.0 / 40.0  # 1 m = 40 px de simulación
## Cámara isométrica única y fija: en PvP todos ven lo mismo.
const CAM_PITCH := deg_to_rad(-35.264)
const CAM_YAW := deg_to_rad(45.0)
const CAM_SIZE := 9.75  # metros de alto visibles
const CAM_DISTANCE := 30.0

var server := LocalServer.new()
var hero: Fighter
var foe: Fighter
var dummy := TrainingDummy.new()
var camera := Camera3D.new()
var hud := ArenaHud.new()
var fx := CombatFx.new()
var state: Dictionary = {}
var world_fx := WorldFx.new()  # proyectiles y zonas
var _class_fx := {}            # Fighter -> ClassFx de su clase (o null)

var _reticle: MeshInstance3D
var _guard_area: MeshInstance3D
var _panel: KitPanel
var _foe_velocity := Vector3.ZERO
var _foe_slide := Vector3.ZERO  # el empujón se ve como un deslizamiento, no como un salto
var _foe_spot := Vector3.INF
var _foe_kind := ""
var _warning := 0  # aviso en el suelo del ataque del rival
var _was_charged := false
var _aim_point := Vector2(480, 300)
var _foe_state := -1
var _bandit_wear: Array[Node3D] = []
var _fury_ring: MeshInstance3D
var _fury_next := 0.0    # segundos hasta renovarla
var _foe_dash := false
var _feint_time := 0.0   # segundos de aviso de la finta vistos en el cuadro anterior
var _wardrobe: Dictionary = {}  # equipo guardado por clase: {clase: {ranura: {id, rarity}}}
## Archivo del progreso. Vacío = el del jugador, salvo con entrada automática (capturas y pruebas), que no lo lee.
var save_path := ""
## Si devuelve algo, sustituye al teclado (capturas automáticas).
var scripted_input: Callable


func _ready() -> void:
	_build_arena()
	var saved := CharacterSave.load_character()
	if save_path.is_empty() and not scripted_input.is_valid():
		save_path = ProgressStore.client_path()
	_wardrobe = InventoryApi.saved_equipment(save_path)
	hero = _fighter(saved["sex"], saved["face"], saved["hair"], saved["beard"], [])
	saved["gear"] = []
	CharacterSave.apply(hero, saved)
	GearLook.dress(hero, _wardrobe.get("warrior", {}))
	foe = _fighter("male", "duro", "calvo", "corta", ["chest", "hands", "legs", "boots"])
	_dress_bandit()
	add_child(dummy)
	dummy.visible = false
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAM_SIZE
	camera.far = 80.0  # con la cámara ortogonal, un alcance enorme deja las sombras borrosas
	add_child(camera)
	camera.make_current()
	add_child(hud)
	add_child(fx)
	add_child(world_fx)
	_reticle = _ring()
	_guard_area = _sector(0.85, 150.0)
	state = _initial_state()
	var me: Dictionary = state["player"]
	hero.position = Vector3(me["position"][0] * PX, 0, me["position"][1] * PX)
	_update_camera()
	if not scripted_input.is_valid():
		open_panel()


## Pantalla para elegir el kit. Mientras está abierta, el personaje no recibe órdenes.
func open_panel() -> void:
	if _panel == null:
		_panel = KitPanel.new()
		_panel.with_rival = _has_practice()
		hud.add_child(_panel)
	_panel.visible = true


func _has_practice() -> bool:
	return true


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
	ArtKit.apply_character(fighter)
	return fighter


func _build_arena() -> void:
	add_child(ArtKit.environment(1.0))
	var size := LocalServer.ARENA.size * PX
	_box(Vector3(size.x / 2, -0.25, size.y / 2), Vector3(size.x + 40.0, 0.5, size.y + 40.0), "grass_flat")  # sigue más allá de los muros
	for side: Array in [[Vector3(size.x / 2, 0.6, -0.25), Vector3(size.x + 1, 1.2, 0.5)],
			[Vector3(size.x / 2, 0.6, size.y + 0.25), Vector3(size.x + 1, 1.2, 0.5)],
			[Vector3(-0.25, 0.6, size.y / 2), Vector3(0.5, 1.2, size.y)],
			[Vector3(size.x + 0.25, 0.6, size.y / 2), Vector3(0.5, 1.2, size.y)]]:
		_box(side[0], side[1], "stone")
	for at: Vector2 in LocalServer.COLUMNS:
		_column(Vector3(at.x, 0, at.y) * PX)
	for wall: Array in LocalServer.WALLS:
		_low_wall(Vector3(wall[0].x, 0, wall[0].y) * PX, Vector3(wall[1].x, 0, wall[1].y) * PX)


## Columna rota: baja, para que no esconda a quien pasa por detrás.
func _column(at: Vector3) -> void:
	var radius := LocalServer.COLUMN_RADIUS * PX
	_box(at + Vector3.UP * 0.1, Vector3(radius * 1.9, 0.2, radius * 1.9), "stone")
	for part: Array in [[0.2, 0.34, 0.92, "wall"], [0.34, 1.0, 0.78, "wall"], [1.0, 1.12, 0.86, "stone"], [1.12, 1.32, 0.74, "wall"]]:
		_drum(at, part[0], part[1], radius * part[2], part[3])
	_drum(at, 1.28, 1.5, radius * 0.66, "wall").rotation = Vector3(0.2, 0.6, 0.12)  # el trozo partido de arriba


func _drum(at: Vector3, bottom: float, top: float, radius: float, role: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = top - bottom
	mesh.radial_segments = 12
	mesh.rings = 1
	return _solid(mesh, at + Vector3.UP * (bottom + top) / 2.0, role)


## Muro bajo de sillares con un pilar redondo en cada punta. Va a lo largo de X.
func _low_wall(from: Vector3, to: Vector3) -> void:
	var thick := LocalServer.WALL_RADIUS * PX * 2.0
	const BLOCKS := 4
	var width := from.distance_to(to) / BLOCKS
	for i in BLOCKS:
		var at := from.lerp(to, (i + 0.5) / BLOCKS)
		var height := 0.72 + 0.1 * float(i % 2)
		_box(at + Vector3.UP * height / 2.0, Vector3(width - 0.03, height, thick * 0.92), "stone")
		_box(at + Vector3.UP * (height + 0.06), Vector3(width - 0.06, 0.12, thick * 1.04), "wall")
	for end: Vector3 in [from, to]:
		_drum(end, 0.0, 0.94, thick * 0.55, "stone")
		_drum(end, 0.94, 1.06, thick * 0.62, "wall")


func _box(at: Vector3, size: Vector3, role: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_solid(mesh, at, role)


func _solid(mesh: Mesh, at: Vector3, role: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = ArtKit.material(role)
	instance.position = at
	add_child(instance)
	return instance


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


## Arco del suelo que protege el bloqueo; mira hacia +Z.
func _sector(reach: float, arc: float) -> MeshInstance3D:
	var points := PackedVector3Array()
	for i in 16:
		for edge: Array in [[i, 0.75], [i, 1.0], [i + 1, 1.0], [i, 0.75], [i + 1, 1.0], [i + 1, 0.75]]:
			var angle: float = deg_to_rad(arc) * (edge[0] / 16.0 - 0.5)
			points.append(Vector3(sin(angle), 0, cos(angle)) * reach * float(edge[1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _flat_material(Color(ArtKit.PALETTE["holy"], 0.6)))
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.visible = false
	add_child(instance)
	return instance


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if event.physical_keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://client/menu.tscn")
	elif event.physical_keycode == KEY_TAB and not event.echo and not scripted_input.is_valid():
		if _panel.visible:
			_panel.close()
		else:
			open_panel()


func _read_input() -> Dictionary:
	var message := InputMessage.new()
	var me: Dictionary = state["player"]
	var feet := Vector2(me["position"][0], me["position"][1])
	var aim := _aim_point - feet
	message.aim_dir = aim.normalized() if aim.length_squared() > 4.0 else Vector2(me["aim"][0], me["aim"][1])
	message.target_pos = _aim_point
	message.kit = KitPanel.chosen()
	message.practice = KitPanel.practice
	message.hero = KitPanel.hero_class
	if scripted_input.is_valid():
		scripted_input.call(message)
		_aim_point = feet + message.aim_dir * 120.0
		return message.to_dict()
	if _panel.visible:
		return message.to_dict()
	# Arriba en pantalla es siempre W: la entrada se gira lo mismo que la cámara.
	message.move_dir = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).normalized().rotated(-CAM_YAW)
	message.actions = {
		"basic": Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),
		"dodge": Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),  # "dodge" = defensa de la clase
		"s1": Input.is_physical_key_pressed(KEY_Q),
		"s2": Input.is_physical_key_pressed(KEY_E),
		"s3": Input.is_physical_key_pressed(KEY_R),
	}
	return message.to_dict()


func _physics_process(delta: float) -> void:
	state = server.tick(_read_input(), delta)
	_sync_class(hero, state["player"])
	for event: Dictionary in state["events"]:
		_on_event(event)
	var enemy: Dictionary = state["enemies"][0]
	_tick_class(hero, state["player"], enemy, delta)
	world_fx.apply(state, {0: _class_fx.get(hero)})
	_track_foe(enemy, delta)
	if enemy["kind"] != "dummy" and enemy["state"] != _foe_state:
		_on_foe_phase(enemy)
		_foe_state = enemy["state"]
	if enemy["kind"] != "dummy":
		_tick_foe(enemy)


## Velocidad del rival (para sus piernas) y empujones, medidos tick a tick.
func _track_foe(enemy: Dictionary, delta: float) -> void:
	var spot := Vector3(enemy["position"][0] * PX, enemy["z"] * PX, enemy["position"][1] * PX)
	if _foe_spot != Vector3.INF:
		var step := spot - _foe_spot
		step.y = 0.0
		if step.length() > 1.0:  # revive en otro sitio
			step = Vector3.ZERO
			_foe_velocity = Vector3.ZERO
		elif step.length() > 0.12 and enemy.get("state", -1) != EnemySim.State.ACTIVE:
			_foe_slide -= step
			step = Vector3.ZERO
		# Lo que lo arrastran no es andar: las piernas solo siguen lo que anda por su pie.
		var drag: Array = enemy.get("drag", [])
		if not drag.is_empty() and step != Vector3.ZERO:
			step -= Vector3(drag[0], 0, drag[1]) * (float(drag[3]) * PX * delta)
		_foe_velocity = _foe_velocity.lerp(step / delta, 0.35)
	_foe_spot = spot


## Pausa del golpe [quien pega, quien recibe]: corta en los ligeros, larga en los fuertes y los remates.
const LIGHT_STOP := [0.03, 0.045]
const STRONG_STOP := [0.055, 0.08]
const FINISHER_STOP := [0.1, 0.14]  # el remate se tiene que sentir: el mundo se para un instante


## Lo que se golpea: el muñeco o el rival.
func _target() -> Node3D:
	return dummy if _foe_kind == "dummy" else foe


## El índice del jugador de esta pantalla en el servidor (en un duelo, el segundo es el 1).
func _local_player() -> int:
	return 0


## El cuerpo que se ve de quien dice el servidor, o null si no se dibuja. El arquero puede ser el rival.
func _fighter_of(who: Dictionary) -> Node3D:
	if who.has("player"):
		return hero if int(who["player"]) == _local_player() else foe
	if who.has("dummy"):
		return dummy
	return foe if int(who.get("enemy", -1)) == 0 else null


## Contra quién pega `fighter`: en un duelo, lo que hace el rival cae sobre nuestro personaje.
func _opponent_of(fighter: Fighter) -> Node3D:
	return _target() if fighter == hero else hero


## Pausa y sacudida de un golpe en los dos cuerpos.
func _impact(attacker: Fighter, victim: Node3D, event: Dictionary) -> void:
	var stop: Array = LIGHT_STOP
	if event["finisher"]:
		stop = FINISHER_STOP
	elif event["slot"] in ["M2", "S1", "S2"] or event["combo"] >= 2 or event["critical"] or event["id"] == "piercing_thrust":
		stop = STRONG_STOP
	attacker.hitstop(stop[0])
	if victim is Fighter:
		victim.hitstop(stop[1])
		victim.flash()
		victim.flinch(attacker.position)
	else:
		(victim as TrainingDummy).hit(attacker.position, 1.6 if stop != LIGHT_STOP else 0.9)


## El personaje toma la clase que dice el servidor, con sus armas, su ropa y sus efectos.
func _sync_class(fighter: Fighter, view: Dictionary) -> void:
	var id := String(view.get("class", "warrior"))
	if id == fighter.class_id:
		return
	fighter.set_class(id)  # primero: al cambiar de clase se quita todo lo que cuelga de los huesos
	_dress(fighter, id)
	var old: ClassFx = _class_fx.get(fighter)
	if old != null:
		old.queue_free()
	var own := ClassFx.create(id, fighter, fx)
	_class_fx[fighter] = own
	if own != null:
		add_child(own)


func _tick_class(fighter: Fighter, view: Dictionary, rival: Dictionary, delta: float) -> void:
	var own: ClassFx = _class_fx.get(fighter)
	if own != null:
		own.tick(view, rival, delta)


## Ropa de cada clase: `gear` = piezas puestas, `dye` un tinte sobre todas o `paint` un color por material. Sin ello, el guerrero: la del personaje.
## El bandido: cuero pardo y granate, pañuelo en la cabeza y faja. Se le reconoce de lejos frente a las cuatro clases.
func _dress_bandit() -> void:
	foe.repaint({"tela": "#a42a40", "acero": "#8a5c44", "acero_osc": "#543a30", "cuero": "#764c38", "oro": "#b98a4a",
			"rojo": "#a42a40", "legs.tela": "#6c544a"})
	var cloth := ArtKit.material("accent", Color(0.7, 0.9, 1.5), true)
	var cap := SphereMesh.new()
	cap.is_hemisphere = true
	cap.radius = 0.134
	cap.height = 0.14
	_wear(["Head", "head"], cap, Vector3(0, 1.755, -0.005), cloth)
	var band := CylinderMesh.new()
	band.top_radius = 0.137
	band.bottom_radius = 0.135
	band.height = 0.045
	band.cap_top = false
	band.cap_bottom = false
	_wear(["Head", "head"], band, Vector3(0, 1.762, -0.005), cloth)
	var tail := BoxMesh.new()
	tail.size = Vector3(0.05, 0.2, 0.025)
	for side: float in [-1.0, 1.0]:
		_wear(["Head", "head"], tail, Vector3(side * 0.04, 1.66, -0.15), cloth, Vector3(0.45, 0, side * 0.3))
	var sash := CylinderMesh.new()
	sash.top_radius = 0.205
	sash.bottom_radius = 0.215
	sash.height = 0.13
	sash.cap_top = false
	sash.cap_bottom = false
	var waist := _wear(["spine_01"], sash, Vector3(0, 1.055, 0.0), cloth)
	waist.scale.z *= 0.84
	var end := BoxMesh.new()
	end.size = Vector3(0.09, 0.3, 0.03)
	_wear(["pelvis"], end, Vector3(0.11, 0.87, 0.19), cloth, Vector3(-0.08, 0, 0.12))


## Cuelga una prenda suelta de un hueso, colocada en coordenadas del personaje en reposo.
func _wear(bones: Array, mesh: Mesh, at: Vector3, material: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var bone := -1
	for id: String in bones:
		bone = foe.skeleton.find_bone(id) if bone < 0 else bone
	var holder := BoneAttachment3D.new()
	holder.bone_name = foe.skeleton.get_bone_name(bone)
	foe.skeleton.add_child(holder)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.transform = foe.skeleton.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.from_euler(turn), at)
	holder.add_child(piece)
	_bandit_wear.append(holder)
	return piece


## La furia se lee sin tapar las piernas: aro rojo fino a los pies y llamas bajas.
func _tick_fury(furious: bool) -> void:
	if _fury_ring == null:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.66
		torus.outer_radius = 0.72
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = ArtKit.PALETTE["accent"]
		_fury_ring = MeshInstance3D.new()
		_fury_ring.mesh = torus
		_fury_ring.material_override = paint
		_fury_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fury_ring.position.y = 0.04
		_fury_ring.scale.y = 0.3
		foe.add_child(_fury_ring)
	_fury_ring.visible = furious
	_fury_next -= get_physics_process_delta_time()
	if furious and _fury_next <= 0.0:
		var side := Vector3.FORWARD.rotated(Vector3.UP, Time.get_ticks_msec() * 0.0043) * 0.55
		fx.art.dust(foe.position + side - Vector3.UP * 0.08, 0.34, "fire", 1)
		fx.art.dust(foe.position - side - Vector3.UP * 0.08, 0.34, "hurt", 1)
		_fury_next = 0.14


func _dress(fighter: Fighter, id: String) -> void:
	if fighter == foe:
		for piece: Variant in _bandit_wear:
			if is_instance_valid(piece):
				piece.visible = false
	var look: Dictionary = ClassCatalog.class_def(id).get("arena_look", {})
	# El héroe enseña su equipo guardado; sin él, el guerrero va en ropa interior y las demás con su atuendo.
	if fighter == hero and (_wardrobe.has(id) or not look.has("gear")):
		GearLook.dress(hero, _wardrobe.get(id, {}), id != "mage")  # el mago ya lleva su sombrero
		return
	var gear: Array = look.get("gear", ["chest", "hands", "legs", "boots"])
	for slot: String in LowpolyCharacter.SLOTS:
		fighter.equip(slot, "knight" if slot in gear else "")
	fighter.repaint(look.get("paint", {}))
	if look.has("dye"):
		fighter.dye(Color(look["dye"]))


func _on_event(event: Dictionary) -> void:
	var own: ClassFx = _class_fx.get(hero)
	var custom := own != null and own.event(event)
	match String(event["t"]):
		"clip":
			hero.start_clip(event["clip"], event["at"])
			if not custom:
				fx.swing(hero, event["clip"], event["at"], event["ramp"])
		"strike":
			if not custom:
				fx.strike(event, hero)
		"hit":
			_impact(hero, _target(), event)
			if event["reaction"] == "interrupt":
				fx.note(_target().position, "¡Interrumpido!")
			if not custom:
				fx.hit(_target(), _at(event["from"], 0.0), event)
		"hurt":
			hero.flash(Color(1, 0.2, 0.15))
			hero.flinch(_at(event["from"], 0.0))
			hero.hitstop(0.06)
			fx.hurt(hero.position, event["amount"])
			if not state["player"]["alive"]:
				hero.die(_at(event["from"], 0.0))
		"parry":
			hero.start_clip("parry")
			hero.hitstop(0.05)
			foe.hitstop(0.1)
			fx.parry(hero.position, _at(event["from"], 0.0))
		"counter":
			hero.hitstop(0.05)
			foe.hitstop(0.09)
			fx.counter(hero.position, _at(event["from"], 0.0))
		"blocked":
			hero.guard_hit()
			hero.hitstop(0.035)
			foe.hitstop(0.035)
			fx.block(hero.position, _at(event["from"], 0.0))
		"evaded":
			if not custom:
				hud.say("Fuera de alcance", 0.4)
		"denied":
			var lacking := "Falta " + ClassCatalog.resource_display(hero.class_id)
			hud.say({"cooldown": "Aún no está lista", "cost": lacking, "resource": lacking, "target": "Sin blanco"}.get(event["reason"], "No disponible"), 0.6)
		"deflect":
			foe.guard_hit()
			foe.hitstop(0.035)
			fx.block(foe.position, _at(event["from"], 0.0))
			fx.note(foe.position, "¡Desviada!")
		"enemy_died":
			hud.say("Enemigo abatido", 1.5)
			foe.die(_at(event["from"], 0.0))


## Punto de la simulación (array [x, y] del evento) en el mundo.
func _at(point: Array, height: float) -> Vector3:
	return Vector3(point[0] * PX, height * PX, point[1] * PX)


func _process(delta: float) -> void:
	var me: Dictionary = state["player"]
	_pose_player(hero, me, delta)

	var enemy: Dictionary = state["enemies"][0]
	if enemy["kind"] != _foe_kind:
		_foe_kind = enemy["kind"]
		_foe_slide = Vector3.ZERO
		_foe_spot = Vector3.INF
		foe.visible = _foe_kind != "dummy"
		dummy.visible = _foe_kind == "dummy"
	_foe_slide = _foe_slide.lerp(Vector3.ZERO, minf(1.0, 14.0 * delta))
	var target := _target()
	target.position = Vector3(enemy["position"][0] * PX, enemy["z"] * PX, enemy["position"][1] * PX) + _foe_slide
	if target == foe:
		var facing: Array = enemy["facing"]
		if enemy.has("attack") and enemy["state"] in [EnemySim.State.TELEGRAPH, EnemySim.State.ACTIVE, EnemySim.State.RECOVER]:
			facing = enemy["attack"]["dir"]
		foe.face_to(Vector2(facing[0], facing[1]))
		foe.pose(delta, _foe_velocity, enemy["z"] > 1.0, enemy.get("guard", false), enemy["alive"], enemy["reaction"], enemy.get("drag", []))
	fx.opened(target, enemy["opened"] if enemy["alive"] else 0.0)

	_update_camera()
	hud.refresh(delta, me, enemy, _threat(enemy))


## Segundos que el arquero sigue encarando la puntería después de disparar (retrocede a clics sin darse la vuelta).
const AIM_HOLD := 0.5


## Solo orientación: mientras dispara y un poco después, las piernas andan de lado o hacia atrás.
func _keeps_aim(fighter: Fighter, data: Dictionary, delta: float) -> bool:
	if fighter.class_id != "archer" or not data["alive"]:
		return false
	var shooting: bool = data["state"] != 0 or bool((data.get("kit", {}) as Dictionary).get("drawing", false))
	var left := AIM_HOLD if shooting else maxf(0.0, float(fighter.get_meta("aim_hold", 0.0)) - delta)
	fighter.set_meta("aim_hold", left)
	return left > 0.0


## Coloca y anima un personaje a partir del estado de un jugador.
func _pose_player(fighter: Fighter, data: Dictionary, delta: float) -> void:
	var before := fighter.position
	fighter.position = Vector3(data["position"][0] * PX, data["z"] * PX, data["position"][1] * PX)
	var moved := Vector2(fighter.position.x - before.x, fighter.position.z - before.z)
	var velocity := Vector2(data["velocity"][0], data["velocity"][1]) * PX
	# Tras el contacto, si se echa a andar, las piernas mandan y el cuerpo se gira hacia donde va.
	var aiming := _keeps_aim(fighter, data, delta)
	fighter.strafing = aiming
	# Si se golpea andando hacia atrás, sigue de cara al rival: darse la vuelta entre golpe y golpe del combo lo rompía.
	var leaving: bool = data["state"] == PlayerSim.AttackState.RECOVERY and velocity.length() > 2.6 \
			and velocity.normalized().dot(Vector2(data["attack_dir"][0], data["attack_dir"][1])) > -0.35
	if data["state"] != 0 and not leaving and not (aiming and data["state"] == PlayerSim.AttackState.RECOVERY):
		fighter.face_to(Vector2(data["attack_dir"][0], data["attack_dir"][1]), true)
	elif data["blocking"] or aiming:
		fighter.face_to(Vector2(data["aim"][0], data["aim"][1]))
	elif velocity.length() > 0.2 or moved.length() > 0.02:
		fighter.face_to(velocity)
	fighter.pose(delta, Vector3(velocity.x, 0, velocity.y), data["airborne"], data["blocking"], data["alive"], data["reaction"], data.get("drag", []))
	if fighter == hero:
		fx.keep_clear = hero
		_guard_area.visible = data["blocking"]
		_guard_area.position = fighter.position + Vector3.UP * 0.04
		_guard_area.rotation.y = atan2(data["aim"][0], data["aim"][1])
		if data["charge"] >= 1.0 and not _was_charged:
			var own: ClassFx = _class_fx.get(hero)
			if own == null or not own.event({"t": "charged"}):
				fx.charged(hero)
		_was_charged = data["charge"] >= 1.0


## Lo que el rival hace sin cambiar de fase: la finta, el paso de lado y la furia.
func _tick_foe(enemy: Dictionary) -> void:
	if enemy.get("state", -1) == EnemySim.State.TELEGRAPH and float(enemy["attack"].get("feint_at", 0.0)) > 0.0:
		var windup: float = enemy["attack"]["windup"]
		var feint: float = enemy["attack"]["feint_at"]
		var now: float = float(enemy["telegraph"]) * windup
		if _feint_time < feint and now >= feint:
			foe.start_clip("basic_1", 0.03)  # amaga: arranca el tajo...
		elif _feint_time < windup - 0.3 and now >= windup - 0.3:
			foe.telegraph("heavy", windup - now)  # ...y vuelve a armarlo, con destello, para pegar de verdad
			foe.flash(Color(1.0, 0.85, 0.35))
			fx.art.impact(foe.sword.global_position, "fire", 1.1)
		_feint_time = now
	else:
		_feint_time = 0.0
	if enemy.get("dash", false) and not _foe_dash:
		fx.landed(foe.position)  # polvo del paso de lado
	_foe_dash = enemy.get("dash", false)
	_tick_fury(enemy.get("enraged", false) and enemy["alive"])


## Cambio de fase del enemigo, tick a tick: aviso, golpe o corte.
func _on_foe_phase(enemy: Dictionary) -> void:
	var phase: int = enemy["state"]
	if phase == EnemySim.State.TELEGRAPH and enemy["attack"]["shape"] == "buff":
		# El grito de furia: no amenaza el suelo, se ve y se oye venir lo que sigue.
		foe.start_clip("war_cry")
		fx.art.shockwave(foe.position, 2.2, "hurt", 0.45, false)
		fx.note(foe.position, "¡Furia!")
		fx.shake(0.06)
	elif phase == EnemySim.State.TELEGRAPH:
		var attack: Dictionary = enemy["attack"]
		# El salto cae al final del vuelo; los demás, al acabar el aviso.
		var flight: float = attack["active"] if attack["leap"] else 0.0
		foe.telegraph(attack["clip"], attack["windup"] + flight)
		var at := _at(attack["at"] if attack["leap"] else enemy["position"], 0.0)
		_warning = fx.warn(attack, at, attack["windup"] + flight)
	elif phase == EnemySim.State.ACTIVE and not enemy["attack"]["leap"]:
		fx.trail(foe, "hurt", 0.14)
	elif _foe_state == EnemySim.State.TELEGRAPH and phase != EnemySim.State.ACTIVE:
		fx.stop(_warning)
		foe.cancel_move()


## Aviso cuando el enemigo prepara un ataque y la cámara no lo ve.
func _threat(enemy: Dictionary) -> String:
	if not enemy["alive"] or enemy.get("state", -1) != EnemySim.State.TELEGRAPH or enemy["attack"]["shape"] == "buff":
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
	ArtKit.snap_camera(camera, 720.0)
	camera.h_offset = 0.0  # el temblor se aplica después de calcular el punto apuntado
	camera.v_offset = 0.0
	if not scripted_input.is_valid():
		_aim_point = _ground_under(get_viewport().get_mouse_position()) / PX
	_reticle.position = Vector3(_aim_point.x * PX, 0.05, _aim_point.y * PX)
	var shake := fx.shake_offset()
	camera.h_offset = shake.x
	camera.v_offset = shake.y


## Punto (x, z) del suelo bajo el cursor.
func _ground_under(screen: Vector2) -> Vector2:
	var from := camera.project_ray_origin(screen)
	var ray := camera.project_ray_normal(screen)
	var point := from - ray * (from.y / ray.y)
	return Vector2(point.x, point.z)
