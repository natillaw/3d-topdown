class_name Fighter
extends LowpolyCharacter
## Personaje en escena: compone la pose a partir del estado que manda el servidor.
##
## En vez de reproducir un clip entero con el AnimationPlayer, se muestrean las pistas y se mezclan capas:
## piernas (quieto, carrera, pasos en guardia, salto) en la dirección en que se mueve; torso y brazos con el golpe,
## mirando al cursor; y cuerpo entero en los golpes comprometidos o estando quieto.
## Encima van tres correcciones (docs/MOVIMIENTO.md):
##  - los cambios de animación se mezclan por inercia: lo que falta para llegar a la pose nueva, y la velocidad que
##    llevaba cada hueso, se apagan en 0,1-0,2 s. Nunca hay un corte ni un fundido congelado.
##  - los pies apoyados se clavan en el suelo; si el cuerpo se va o gira, dan un paso.
##  - la mano izquierda no suelta el mango salvo que el clip lo pida (canal `grip` de los metadatos).
## Nada de esto retrasa al personaje: la posición es siempre la del servidor.
## Los golpes son los clips propios del guerrero ("war/", ver WarriorAnims): el servidor dice cuál y desde qué
## segundo, y aquí corre a tiempo real, así que el contacto que se ve es el que hace daño.

const FOOT_DOWN := 0.025   # por debajo de esta altura el pie está apoyado
const STEP_TIME := 0.13    # lo que tarda un paso de recolocación
const ARMS_EASE := 0.085   # semivida de los brazos al cambiar de andar: de la guardia a la carrera cambian de lado entero
const LEAVE_EASE := 0.06
const DRAW_EASE := 0.09
## Codo izquierdo hacia fuera y abajo al agarrar el mango: sin esto, a media mezcla el codo casi estirado salta de lado.
const ELBOW_OUT := Vector3(0.5, -0.6, -0.2)   # y al soltar un golpe para echar a correr
const DEATH := {"clip": "ual1/Death01", "length": 2.3, "rate": 1.35}
const LOWER := ["root", "pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "ball_leaf_l",
		"thigh_r", "calf_r", "foot_r", "ball_r", "ball_leaf_r"]
const LIMB_CHAINS := {"l": ["upperarm_l", "lowerarm_l", "hand_l"], "r": ["upperarm_r", "lowerarm_r", "hand_r"]}
## Segundo de cada clip en que el arma está más atrás: ahí espera un enemigo mientras avisa.
const TELLS := {"basic_1": 0.05, "basic_2": 0.05, "thrust": 0.07}
const TELL_RAISE := 0.22  # segundos que tarda en llegar a esa pose
## Arrastrado (vórtice, gancho...): lo que tarda la capa en entrar y en salir, y los brazos que llevan arma.
const DRAG_IN := 0.12
const DRAG_OUT := 0.2
const ARMED := {"warrior": ["r", "l"], "rogue": ["r", "l"], "mage": ["r"], "archer": ["l"]}

var sword: Node3D
var _blade_tip := Vector3.ZERO
var trail_side := "r"  # mano cuya hoja deja estela; "l" en el zarpazo izquierdo del berserker
## Clase del personaje: sus clips llevan prefijo y sus armas salen de WEAPONS (guerrero: sin prefijo y la espada larga).
var class_id := "warrior"
var _prefix := ""
const PREFIXES := {"rogue": "rog_", "mage": "mag_", "archer": "arc_"}
## clase -> [[modelo en assets/models/lowpoly, mano, giro en la mano (180 = agarre inverso)], ...]
const WEAPONS := {"warrior": [["longsword", "r", 0.0]], "rogue": [["dagger", "r", 0.0], ["dagger", "l", 180.0]], "mage": [["staff", "r", 0.0]], "archer": [["bow", "l", 0.0]]}
## Armas a dos manos: dónde agarra la izquierda, medido desde la derecha a lo largo del arma. Agarra lo que pida el clip (`grip`).
const GRIPS := {"warrior": Vector3(0, -0.20, 0), "mage": Vector3(0, 0.28, 0)}

static var _tracks := {}  # clip -> [[hueso, pista de rotación, pista de posición]]

var _bones: Array[String] = []
var _parents: PackedInt32Array
var _root_bone := 0
var _pelvis := 0
var _spine := 0
var _up := Vector3.UP  # arriba, en el espacio del esqueleto

var _clip := ""         # golpe en curso ("" = ninguno)
var _info := {}         # sus metadatos
var _clip_time := 0.0
var _rate := 1.0
var _freeze := -1.0     # segundo del clip en el que espera (avisos de enemigo)
var _queue: Array = []  # lo que sigue en un aviso: [segundos hasta entrar, clip, desde, ritmo, espera]
var _weight := 0.0
var _legs_weight := 0.0 # cuánto mandan las piernas del golpe frente a las de andar
var _behind := 0.0      # retraso acumulado en las pausas de impacto; se recupera enseguida
var _loco := "idle"  # "" = andando o corriendo
var _loco_time := 0.0
var _phase := 0.0       # ciclo de la zancada, 0-1; en 0 pisa el pie izquierdo
## Encara la puntería aunque se mueva (lo pone la arena al disparar con arco).
var strafing := false
var _way := 0.0         # hacia dónde se anda respecto al cuerpo, en radianes (+ = izquierda)
var _run := 0.0         # 0 pasos en guardia, 1 carrera
var _gesture := ""      # arranque o frenada en curso
var _gesture_time := 0.0
var _legs_yaw := 0.0
var _drift := Vector3.ZERO  # velocidad suavizada: de su diferencia con la real sale la inclinación
var _lean := Vector3.ZERO
var _velocity := Vector3.ZERO
var _airborne := false
var _height := 0.0
var _rise := 0.0
var _guard_weight := 0.0
var _guarding := false
var _guard_hit := 1.0  # segundos desde el último golpe parado
var _flinch := 1.0     # segundos desde el último respingo
var _flinch_clip := "war/flinch_l"
var _land := 1.0       # segundos desde que aterrizó
var _reaction := ""    # "", "stagger" u "opened"
var _reaction_time := 0.0
var _dead := false
var _swing_yaw := 0.0  # lo que le falta al cuerpo para acabar un giro de golpe
var _swing_speed := 0.0
var _swing_half := 0.045
var _ahead := 0.0      # giro extra del cuerpo mientras rueda hacia donde avanza
var _heading := 0.0
var _blend := 0.0      # mezcla pedida para este cuadro (semivida en segundos)
var _half := 0.05
var _arms := 0.0       # semivida aparte para torso y brazos en la mezcla pedida (0 = la misma)
var _arms_half := 0.05
var _posed_root := Quaternion.IDENTITY  # la raíz del último cuadro, ya inclinada
var _off: PackedVector3Array  # por hueso: giro que falta (vector de rotación) y su velocidad
var _off_speed: PackedVector3Array
var _slide := Vector3.ZERO    # lo mismo para el sitio de la cadera
var _slide_speed := Vector3.ZERO
var _hold := 1.0        # cuánto pide la pose que la izquierda agarre
var _hold_shown := 1.0
var _fists := {}        # lado -> sitio del puño en el hueso de la mano
var _chains := {}       # lado -> huesos del brazo
var _legs := {}         # lado -> huesos de la pierna
var _soles := {}        # lado -> estado del pie (ver _plant)
var _ball_height := 0.0
var _rotations: Array[Quaternion] = []  # pose mezclada del último cuadro, sin las correcciones de pies y manos
var _positions: Array[Vector3] = []
var _past: Array[Quaternion] = []       # y la del anterior
var _past_pelvis := Vector3.ZERO
var _rest_rotations: Array[Quaternion] = []
var _rest_positions: Array[Vector3] = []
var _frame := Basis.IDENTITY     # del espacio del personaje al del esqueleto
var _pulled := false             # en este cuadro tiran de él
var _drag_dir := Vector2.ZERO    # hacia dónde (mundo)
var _drag_force := 0.0
var _drag_velocity := Vector3.ZERO  # m/s que mueve el tirón
var _drag_weight := 0.0          # cuánto manda la capa de arrastrado
var _drag_angle := 0.0           # de dónde tiran respecto al frente (+ = izquierda), suavizado
var _drag_look := 0.0            # hacia dónde se vuelve a mirar, sin saltos al cruzar la espalda
var _drag_time := 0.0


func build() -> void:
	super()
	WarriorAnims.install(self)
	player.stop()
	for i in skeleton.get_bone_count():
		_bones.append(skeleton.get_bone_name(i))
		_parents.append(skeleton.get_bone_parent(i))
		_rotations.append(skeleton.get_bone_rest(i).basis.get_rotation_quaternion())
		_positions.append(skeleton.get_bone_rest(i).origin)
	_rest_rotations = _rotations.duplicate()
	_rest_positions = _positions.duplicate()
	_root_bone = skeleton.find_bone("root")
	_pelvis = skeleton.find_bone("pelvis")
	_spine = skeleton.find_bone("spine_01")
	var relative := Basis.IDENTITY
	var node: Node3D = skeleton
	while node != self:
		relative = node.transform.basis * relative
		node = node.get_parent() as Node3D
	_frame = Basis(relative.get_rotation_quaternion().inverse())
	_up = _frame * Vector3.UP
	_past = _rotations.duplicate()
	_past_pelvis = _positions[_pelvis]
	_off.resize(_bones.size())
	_off_speed.resize(_bones.size())
	for side: String in ["l", "r"]:
		_chains[side] = PackedInt32Array()
		for bone: String in LIMB_CHAINS[side]:
			_chains[side].append(skeleton.find_bone(bone))
		_legs[side] = PackedInt32Array()
		for bone: String in ["thigh_", "calf_", "foot_", "ball_"]:
			_legs[side].append(skeleton.find_bone(bone + side))
		_soles[side] = {"on": false, "at": Vector3.ZERO, "yaw": 0.0, "off": Vector3.ZERO, "twist": 0.0, "step": -1.0, "wait": 0.0}
		var probe := Node3D.new()
		var attach := attach_to_hand(probe, side)
		_fists[side] = probe.transform
		attach.free()
	_ball_height = skeleton.get_bone_global_rest(_legs["l"][3]).origin.y


## Cambia de clase: clips con su prefijo y sus armas.
func set_class(id: String) -> void:
	if id == class_id:
		return
	class_id = id
	_prefix = PREFIXES.get(id, "")
	_clip = ""
	_queue = []
	_reaction = ""
	for child in skeleton.get_children():
		if child is BoneAttachment3D:
			skeleton.remove_child(child)
			child.queue_free()
	arm()
	_gesture = ""
	_blend_in(0.05)


## La versión de la clase de un clip fijo ("idle", "jump_rise"...) si la tiene; si no, la del guerrero.
func _own(clip: String) -> String:
	var own := "war/" + _prefix + clip
	return own if not _prefix.is_empty() and player.has_animation(own) else "war/" + clip


func arm() -> void:
	sword = null
	_blade_tip = Vector3.ZERO
	for spec: Array in WEAPONS[class_id]:
		var path := "res://assets/models/lowpoly/%s.glb" % spec[0]
		if not ResourceLoader.exists(path):
			path = "res://assets/models/lowpoly/sword.glb"
		var weapon := (load(path) as PackedScene).instantiate() as Node3D
		attach_to_hand(weapon, spec[1])
		weapon.transform.basis = weapon.transform.basis * Basis(Vector3.BACK, deg_to_rad(spec[2]))
		if sword == null:
			sword = weapon


## Oscurece o tiñe las piezas de armadura (para distinguir a los enemigos).
func dye(color: Color) -> void:
	for mi in meshes:
		if not String(mi.name).begins_with("Armor_"):
			continue
		for i in mi.mesh.get_surface_count():
			var copy := mi.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
			copy.albedo_color = copy.albedo_color * color
			mi.set_surface_override_material(i, copy)


## Repinta la armadura por material ("tela", "acero"…) o por pieza y material ("legs.tela") con un color
## exacto y el acabado de cuero o tela, no de metal. Con {} vuelve al color de fábrica.
func repaint(colors: Dictionary) -> void:
	if colors.is_empty() and not get_meta("painted", false):
		return  # no quita un tinte que no sea suyo (el rival de práctica)
	set_meta("painted", not colors.is_empty())
	for mi in meshes:
		if not String(mi.name).begins_with("Armor_"):
			continue
		var slot := String(mi.name).trim_prefix("Armor_")
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			var id := base.resource_name
			var hex := String(colors.get(slot + "." + id, colors.get(id, "")))
			var copy: StandardMaterial3D = null
			if not hex.is_empty():
				copy = base.duplicate() as StandardMaterial3D
				copy.albedo_color = Color(hex)
				copy.resource_name = "role:" + ("leather" if id in ["cuero", "acero_osc"] else "cloth")
			mi.set_surface_override_material(i, copy)


# --- Órdenes -----------------------------------------------------------------

## El servidor cambia de animación: entra `clip` por el segundo `at`. "" corta la que hubiera.
func start_clip(clip: String, at := 0.0) -> void:
	if _dead:
		return
	if clip.is_empty():
		cancel_move()
		return
	if clip == "parry":
		clip = _own(clip).trim_prefix("war/")
	_queue = []
	_behind = 0.0
	_enter(clip, at)


func _enter(clip: String, at: float, rate := 1.0, freeze := -1.0) -> void:
	# Al cargar el arco las manos van de la cadera a la cabeza: con la mezcla corta era un latigazo de un cuadro.
	_blend_in(0.03, DRAW_EASE if class_id == "archer" and WarriorAnims.clips().get(clip, {}).has("draw") else 0.0)
	# Si venía corriendo hacia el golpe, el primero entra con una zancada larga que aprovecha la inercia.
	if clip == "basic_1" and _prefix.is_empty() and _drift.length() > 2.5 and _drift.normalized().dot(global_basis.z) > 0.5 and not _airborne:
		clip = "basic_1_run"
	_gesture = ""
	_clip = "war/" + clip
	_info = WarriorAnims.clips()[clip]
	_clip_time = at
	_rate = rate
	_freeze = freeze
	_weight = 1.0
	_legs_weight = 1.0 if not _info["upper"] or _velocity.length() < 0.4 or clip == "basic_1_run" else 0.0


## Aviso de un enemigo: prepara el golpe, espera con el arma atrás y descarga para que el contacto caiga dentro de
## `hit_in` segundos. "heavy" es el golpe pesado con su carga.
func telegraph(clip: String, hit_in: float) -> void:
	if _dead:
		return
	_behind = 0.0
	if clip == "heavy":
		var clips := WarriorAnims.clips()
		var raise: float = clips["heavy_raise"]["chain"]
		_enter("heavy_raise", 0.0)
		_queue = [[raise, "heavy_hold", 0.0, 1.0, -1.0],
				[maxf(0.0, hit_in - raise - float(clips["heavy_release"]["contact"][0])), "heavy_release", 0.0, 1.0, -1.0]]
		return
	var tell: float = TELLS[clip]
	var swing: float = float(WarriorAnims.clips()[clip]["contact"][0]) - tell
	_enter(clip, 0.0, tell / TELL_RAISE, tell)
	_queue = [[maxf(0.0, hit_in - swing), clip, tell, 1.0, -1.0]]


## Respingo hacia el lado del golpe. `from`: dónde está quien pega.
func flinch(from := Vector3.INF) -> void:
	if _dead or _reaction == "opened":
		return
	_flinch = 0.0
	var side := (from - position).dot(global_basis.x) if from != Vector3.INF else 0.0
	_flinch_clip = _own("flinch_r" if side > 0.0 else "flinch_l")


## Ha parado un golpe con la guardia.
func guard_hit() -> void:
	_guard_hit = 0.0


func cancel_move() -> void:
	_queue = []
	if not _clip.is_empty() and not _dead:
		_clip = ""
		_blend_in(0.05)


## Cae en la dirección del golpe: se gira hacia quien pega y se desploma de espaldas.
func die(blow_from := Vector3.INF) -> void:
	if _dead:
		return
	cancel_move()
	_dead = true
	if blow_from != Vector3.INF:
		var toward := blow_from - position
		rotation.y = atan2(toward.x, toward.z)
	_clip = DEATH["clip"]
	_info = {"length": DEATH["length"], "loop": false, "upper": false}
	var own := _prefix + "death"
	if WarriorAnims.clips().has(own):
		_clip = "war/" + own
		_info = WarriorAnims.clips()[own]
	_clip_time = 0.0
	_rate = DEATH["rate"] if _clip == DEATH["clip"] else 1.0
	_freeze = _info["length"]
	_weight = 1.0
	_legs_weight = 1.0
	_gesture = ""
	_blend_in(0.05)


func is_dead() -> bool:
	return _dead


## Estado de este cuadro; `velocity` en m/s del mundo (lo que anda por su pie), `reaction`: "", "stagger" u "opened",
## `drag`: [x, y, fuerza, px/s] mientras tiran de él (ver DragMark).
func pose(_delta: float, velocity: Vector3, airborne: bool, blocking: bool, alive: bool, reaction := "", drag := []) -> void:
	_pulled = not drag.is_empty()
	_drag_velocity = Vector3.ZERO
	if _pulled:
		_drag_dir = Vector2(drag[0], drag[1])
		_drag_force = drag[2]
		_drag_velocity = Vector3(drag[0], 0, drag[1]) * (float(drag[3]) / 40.0)
	if not alive:
		die()
		return
	if _dead:
		_dead = false
		_clip = ""
		_blend_in(0.06)
	_velocity = Vector3(velocity.x, 0, velocity.z)
	if _airborne and not airborne:
		_land = 0.0
	if airborne != _airborne:
		_airborne = airborne
		_gesture = ""
		_blend_in(0.03)
	if blocking != _guarding:
		_guarding = blocking
		if blocking:
			cancel_move()
		_gesture = ""
		_blend_in(0.045)
	if reaction != _reaction:
		cancel_move()
		_reaction = reaction
		_reaction_time = 0.0
		_gesture = ""
		_blend_in(0.06 if reaction == "opened" else 0.04)


## Se orienta hacia una dirección de la simulación (x, y) -> mundo (x, z). El nodo gira en el acto y el cuerpo que se ve
## lo acaba por inercia: deprisa en los golpes, con más calma al andar.
func face_to(direction: Vector2, sharp := false) -> void:
	if direction.length_squared() > 0.0001 and not _dead:
		var before := rotation.y
		rotation.y = atan2(direction.x, direction.y)
		var turned := wrapf(before - rotation.y, -PI, PI)
		_swing_yaw = wrapf(_swing_yaw + turned, -PI, PI)
		if absf(turned) > 0.02:
			_swing_half = 0.028 if sharp else 0.045


## Andando de lado con el arco no hay pausa de impacto: la pose se quedaba quieta mientras el cuerpo seguía y patinaba.
func hitstop(seconds: float) -> void:
	if strafing and _velocity.length() > 0.5:
		return
	super(seconds)


# --- Composición de la pose ----------------------------------------------------

func _process(delta: float) -> void:
	super(delta)  # golpe en pausa (hit-stop) y destello
	if _bones.is_empty():
		return
	if _hitstop > 0.0:
		_behind += delta
		_finish_pose(delta)  # la pose se para, pero el cuerpo sigue: los pies apoyados no van con él
		return
	# Tras la pausa el golpe corre algo más hasta alcanzar al servidor.
	var extra := minf(_behind, delta * 0.7)
	_behind -= extra
	_advance(delta, extra)
	_compose(delta)


func _advance(delta: float, extra := 0.0) -> void:
	_flinch += delta
	_guard_hit += delta
	_land += delta
	_reaction_time += delta
	_rise = (position.y - _height) / maxf(delta, 0.001)
	_height = position.y
	_guard_weight = 1.0 if _guarding else 0.0  # el paso de una pose a otra lo suaviza la inercia
	_advance_drag(delta)
	_advance_legs(delta)
	_advance_clip(delta + extra)
	var speed := _velocity.length()
	var lunge := _clip == "war/basic_1_run" and _clip_time < 0.2
	# Tras el contacto las piernas salen primero, sea cual sea el golpe.
	var leaving := speed > 0.4 and _clip_time > _contact_end()
	var full: bool = (not _airborne or bool(_info.get("air", false))) and (_clip.is_empty() or speed < 0.4 or lunge or (not _info["upper"] and not leaving))
	# Las piernas cambian de dueño (el golpe o la zancada) de una vez y la inercia lo suaviza: un fundido por peso entre
	# dos piernas muy distintas daba latigazos de rodilla.
	var goal := 1.0 if full else 0.0
	if _legs_weight != goal:
		_legs_weight = goal
		if not _clip.is_empty():
			_blend_in(0.055)


## La capa de arrastrado entra y sale poco a poco; atacar, defenderse o quedar abierto mandan sobre ella.
func _advance_drag(delta: float) -> void:
	var goal := 0.0
	if _pulled and not _dead and not _airborne and _reaction.is_empty():
		goal = 0.25 if not _clip.is_empty() else (0.3 if _guarding else 1.0)
	if _pulled and _drag_dir != Vector2.ZERO:
		var local := global_basis.inverse() * Vector3(_drag_dir.x, 0, _drag_dir.y)
		var angle := atan2(local.x, local.z)
		_drag_angle = angle if _drag_weight <= 0.0 else lerp_angle(_drag_angle, angle, 1.0 - exp(-delta / 0.08))
	_drag_weight = move_toward(_drag_weight, goal, delta / (DRAG_IN if goal > _drag_weight else DRAG_OUT))
	if _drag_weight <= 0.0:
		_drag_look = 0.0
		return
	_drag_time += delta
	var look := clampf(_drag_angle, -1.35, 1.35)
	if absf(_drag_angle) > 2.6 and _drag_look != 0.0:
		look = 1.35 * signf(_drag_look)  # justo detrás: sigue mirando por el mismo hombro
	_drag_look = move_toward(_drag_look, look, delta * 7.0)


## Piernas: quieto, carrera hacia donde mira o pasos en guardia en cualquier dirección, con el ritmo de la velocidad real.
func _advance_legs(delta: float) -> void:
	var speed := _velocity.length()
	var cruise := _drift.length()
	var free := _clip.is_empty() and not _guarding and _reaction.is_empty() and not _airborne
	_gesture_time += delta
	if not _gesture.is_empty() and _gesture_time >= player.get_animation(_own(_gesture)).length:
		_gesture = ""
		_blend_in(0.05, ARMS_EASE)
	if free and speed > 1.0 and (cruise < 0.8 or _velocity.dot(_drift) < -0.5 * speed * cruise) and (_gesture != "push" or _gesture_time > 0.12):
		if _owns("push"):
			_gesture = "push"  # arranque o media vuelta
			_gesture_time = 0.0
		_phase = 0.76  # el derecho acaba de empujar: el siguiente apoyo es el izquierdo
		_blend_in(0.035, ARMS_EASE)
	elif free and speed < 0.5 and cruise > 2.5 and _gesture != "brake" and _owns("brake"):
		_gesture = "brake"
		_gesture_time = 0.0
		_blend_in(0.035, ARMS_EASE)
	elif _gesture == "brake" and speed > 1.0:
		_gesture = ""

	_drift = _drift.lerp(_velocity, 1.0 - exp(-delta / 0.11))
	_lean = _lean.lerp((_velocity - _drift).limit_length(5.0), 1.0 - exp(-delta / 0.035))

	var clip := "idle"
	var yaw := 0.0
	if _airborne:
		clip = "jump_rise" if _rise > 0.0 else "jump_fall"
	elif speed > 0.3:
		clip = ""
		_way = lerp_angle(_way, wrapf(atan2(_velocity.x, _velocity.z) - rotation.y, -PI, PI), 1.0 if not _loco.is_empty() else 1.0 - exp(-delta / 0.04))
		# Encarando la puntería (`strafing`) de lado se anda con pasos cruzados, no con la carrera torcida: patinaba.
		var cone := deg_to_rad(55.0 if strafing else 110.0)
		var fast := smoothstep(3.3, 4.3, speed) * smoothstep(cone, cone - deg_to_rad(30.0), absf(_way))
		_run = move_toward(_run, fast, delta * 8.0) if _loco.is_empty() else fast
		yaw = clampf(_way, -1.2, 1.2) * _run
		_phase = fposmod(_phase + delta * speed / _cycle(), 1.0)
	if clip != _loco:
		_loco = clip
		_loco_time = 0.0
		_blend_in(0.05, ARMS_EASE if _clip.is_empty() else 0.0)
	_loco_time += delta
	_legs_yaw = lerp_angle(_legs_yaw, yaw, minf(1.0, 16.0 * delta))


## Segundo del golpe en curso en que acaba el contacto (el infinito si no tiene).
func _contact_end() -> float:
	return float(_info["contact"][1]) if _info.has("contact") and not _info["loop"] else INF


func _advance_clip(delta: float) -> void:
	if not _queue.is_empty():
		_queue[0][0] -= delta
		if _queue[0][0] <= 0.0:
			var next: Array = _queue.pop_front()
			var same: bool = _clip == "war/" + next[1]
			_enter(next[1], next[2] - next[0], next[3], next[4])
			if same:
				_blend = 0.0
			return
	if _clip.is_empty():
		return
	_clip_time += delta * _rate
	if _freeze >= 0.0:
		_clip_time = minf(_clip_time, _freeze)
		return
	if _info["loop"]:
		return
	# Pasado el golpe, el resto del clip vuelve a la guardia; si se echa a andar, el golpe se suelta ya: las piernas
	# salen primero (ver `_advance`) y el torso llega por inercia, sin pasar por la guardia. (Un fundido por peso entre dos
	# poses tan distintas cambiaba de camino de un cuadro a otro y daba latigazos.)
	# `leave`: segundo desde el que, andando, el torso ya suelta el gesto (el arco no sigue hacia atrás tras darse la vuelta).
	var chain: float = _info["chain"]
	var flying: bool = _airborne and _info.has("air")
	if flying and not _info["air"]:  # en vuelo manda el clip entero o cede a la pose de vuelo
		_weight -= delta / 0.08
	if _weight <= 0.0:
		_clip = ""
	elif not flying and _clip_time > float(_info.get("leave", minf(chain, lerpf(_contact_end(), chain, 0.6)))) and _velocity.length() > 0.4:
		_clip = ""
		_blend_in(LEAVE_EASE, ARMS_EASE)
	elif _clip_time >= float(_info["length"]):
		_clip = ""
		_blend_in(0.05)


# --- Mezcla por inercia ---------------------------------------------------------

## La pose va a cambiar de golpe: en este cuadro se mide lo que falta y se apaga con esta semivida (segundos). Torso y
## brazos pueden ir más despacio (`arms`) para que las piernas respondan antes; si en el mismo cuadro entra un golpe,
## manda la más corta.
func _blend_in(half: float, arms := 0.0) -> void:
	var upper := maxf(half, arms)
	_arms = upper if _blend == 0.0 else minf(_arms, upper)
	_blend = half if _blend == 0.0 else minf(_blend, half)


static func _spin_of(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var sine := Vector3(q.x, q.y, q.z)
	var size := sine.length()
	return sine * (2.0 if size < 0.0001 else 2.0 * atan2(size, q.w) / size)


static func _turn_by(spin: Vector3) -> Quaternion:
	var angle := spin.length()
	return Quaternion.IDENTITY if angle < 0.00001 else Quaternion(spin / angle, angle)


## Apaga las diferencias con un muelle sin rebote y las suma a la pose pedida.
func _inertia(delta: float, rotations: Array, positions: Array) -> void:
	if _blend > 0.0:
		_half = _blend
		_arms_half = _arms
		_blend = 0.0
		var before_r := _rest_rotations.duplicate()
		var before_p := _rest_positions.duplicate()
		_target(-delta, before_r, before_p)
		for i in _bones.size():
			_off[i] = _spin_of(_rotations[i] * (rotations[i] as Quaternion).inverse())
			_off_speed[i] = ((_spin_of(_rotations[i] * _past[i].inverse()) - _spin_of((rotations[i] as Quaternion) * (before_r[i] as Quaternion).inverse()))
					/ delta).limit_length(14.0)
		_slide = _positions[_pelvis] - positions[_pelvis]
		_slide_speed = ((_positions[_pelvis] - _past_pelvis - positions[_pelvis] + before_p[_pelvis]) / delta).limit_length(3.0)
	var rate := 1.386 / _half
	var fade := exp(-rate * delta)
	var slow := 1.386 / _arms_half
	var slow_fade := exp(-slow * delta)
	for i in _bones.size():
		var upper := not _bones[i] in LOWER
		var pace := slow if upper else rate
		var keep := slow_fade if upper else fade
		var off := _off[i]
		var speed := _off_speed[i]
		if off.length_squared() + speed.length_squared() < 0.000001:
			continue
		var push := speed + off * pace
		off = (off + push * delta) * keep
		_off[i] = off
		_off_speed[i] = (speed - push * pace * delta) * keep
		rotations[i] = _turn_by(off) * (rotations[i] as Quaternion)
	var shove := _slide_speed + _slide * rate
	_slide = (_slide + shove * delta) * fade
	_slide_speed = (_slide_speed - shove * rate * delta) * fade
	positions[_pelvis] += _slide


# --- Pose -------------------------------------------------------------------------

func _compose(delta: float) -> void:
	delta = maxf(delta, 0.001)
	var rotations := _rest_rotations.duplicate()
	var positions := _rest_positions.duplicate()
	_target(0.0, rotations, positions)
	_inertia(delta, rotations, positions)
	_past.assign(_rotations)
	_past_pelvis = _positions[_pelvis]
	_rotations.assign(rotations)
	_positions.assign(positions)

	# Desde aquí solo correcciones de este cuadro: giro pendiente, inclinación, pies y mano izquierda.
	var rate := 1.386 / _swing_half
	var push := _swing_speed + _swing_yaw * rate
	_swing_yaw = (_swing_yaw + push * delta) * exp(-rate * delta)
	_swing_speed = (_swing_speed - push * rate * delta) * exp(-rate * delta)
	if not _dead:
		var here := (skeleton.global_basis.inverse() * _lean) * (0.4 if not _clip.is_empty() else 1.0)
		var tilt := _turn_by(_up.cross(here) * deg_to_rad(2.6))
		# Una voltereta rueda hacia donde se avanza; al salir de ella el cuerpo vuelve a encarar.
		var ahead := 0.0
		if _info.has("along") and not _clip.is_empty() and _clip_time < float(_info["along"]):
			if _drift.length() > 0.5:
				_heading = atan2(_drift.x, _drift.z)
			ahead = wrapf(_heading - rotation.y - _swing_yaw, -PI, PI)
		if ahead == 0.0 and _ahead != 0.0:  # lo que faltaba lo apaga el giro de siempre
			_swing_yaw = wrapf(_swing_yaw + _ahead, -PI, PI)
			_swing_half = 0.03
		_ahead = ahead
		# La voltereta empieza girando el cuerpo de golpe: despega a la vez, para que los pies no barran el suelo.
		if _info.has("along") and not _clip.is_empty() and _clip_time < 0.12:
			var hop := 0.09 * (1.0 - smoothstep(0.06, 0.12, _clip_time))
			positions[_pelvis] += _place_of(_parents[_pelvis], rotations, positions).basis.inverse() * (_up * hop)
		rotations[_root_bone] = tilt * Quaternion(_up, _swing_yaw + ahead) * (rotations[_root_bone] as Quaternion)
	_posed_root = rotations[_root_bone]
	_correct(delta, rotations, positions)


## La última pose otra vez, con sus correcciones: en la pausa de un golpe.
func _finish_pose(delta: float) -> void:
	if _rotations.is_empty():
		return
	var rotations := _rotations.duplicate()
	rotations[_root_bone] = _posed_root
	_correct(maxf(delta, 0.001), rotations, _positions.duplicate())


## Pies en el suelo y mano izquierda al mango, y a los huesos.
func _correct(delta: float, rotations: Array, positions: Array) -> void:
	_plant(delta, rotations, positions)
	_hold_shown = move_toward(_hold_shown, _hold, delta * 14.0)
	if GRIPS.has(class_id) and _hold_shown > 0.01:
		_grip(rotations, positions)
	for i in _bones.size():
		skeleton.set_bone_pose_rotation(i, rotations[i])
		skeleton.set_bone_pose_position(i, positions[i])


## Pose que piden las capas, `shift` segundos después de ahora. Parte del reposo: un hueso que el clip no mueve no debe
## arrastrar lo del cuadro anterior. Deja en `_hold` cuánto agarra la izquierda.
func _target(shift: float, rotations: Array, positions: Array) -> void:
	_hold = 0.0 if class_id == "mage" else 1.0  # el mago solo agarra a dos manos si su clip lo pide
	var still := _velocity.length() < 0.4
	if not _gesture.is_empty():
		_sample(_own(_gesture), _gesture_time + shift, rotations, positions)
	elif _loco.is_empty():
		_stride(fposmod(_phase + shift * _velocity.length() / _cycle(), 1.0), rotations, positions)
	else:
		_sample(_own(_loco), _loco_time + shift, rotations, positions)
	if _land < 0.32 and not _airborne:
		var dip := 1.0 - smoothstep(0.12, 0.32, _land)
		_layer(_own("jump_land"), _land + shift, rotations, positions, dip if still else 0.0, dip * (1.0 if still else 0.5))
	if _guard_weight > 0.0:
		_layer(_own("block"), 0.0, rotations, positions, _guard_weight if still else 0.0, _guard_weight)
		if _guard_hit < 0.3:
			_layer(_own("block_hit"), _guard_hit + shift, rotations, positions, _guard_weight if still else 0.0, _guard_weight)
	if not _reaction.is_empty():
		_layer(_own(_reaction), _reaction_time + shift, rotations, positions, 1.0, 1.0)
	var legs := 0.0
	if not _clip.is_empty():
		legs = _legs_weight * _weight
		_layer(_clip, _clip_time + shift * _rate, rotations, positions, legs, _weight)
	if _flinch < 0.3:
		var amount := sin(PI * _flinch / 0.3) * (0.45 if not _clip.is_empty() else 0.85)
		_layer(_flinch_clip, _flinch + shift, rotations, positions, 0.0, amount)
	# Cadera hacia donde se corre; el torso se queda mirando al frente.
	var turn := _legs_yaw * (1.0 - legs)
	if absf(turn) > 0.01 and not _dead:
		var base: Quaternion = rotations[_root_bone]
		var pelvis: Quaternion = rotations[_pelvis]
		var torso: Quaternion = base * pelvis * (rotations[_spine] as Quaternion)
		var turned := base.inverse() * Quaternion(_up, turn) * base * pelvis
		rotations[_pelvis] = turned
		rotations[_spine] = (base * turned).inverse() * torso
	if _drag_weight > 0.0 and not _dead:
		_dragged(shift, rotations, positions)


## Arrastrado: el cuerpo se echa en contra del tirón con las rodillas dobladas, un pie por delante frenando, los
## brazos buscan equilibrio y la cabeza mira a donde lo llevan. Se suma a lo que ya hubiera, en la proporción del peso.
func _dragged(shift: float, rotations: Array, positions: Array) -> void:
	var weight := smoothstep(0.0, 1.0, _drag_weight)
	var own := smoothstep(0.3, 1.5, _velocity.length())  # si además anda, las piernas son suyas
	var legs := weight * (1.0 - 0.85 * own)
	var torso := weight * (1.0 - 0.1 * own)
	var time := _drag_time + shift
	var live := 0.55 + 0.65 * _drag_force
	var wobble := (sin(time * TAU * 1.7) + 0.6 * sin(time * TAU * 3.1 + 1.3)) / 1.6 * live
	var sway := (sin(time * TAU * 1.15 + 0.7) + 0.6 * sin(time * TAU * 2.6)) / 1.6 * live
	var pull := _frame * Vector3(sin(_drag_angle), 0, cos(_drag_angle))
	var ahead := _frame * Vector3.BACK   # +Z: el frente del personaje
	var left := _frame * Vector3.RIGHT   # +X: su izquierda
	# Pies donde estaban antes de echar el cuerpo atrás.
	var feet := {}
	for side: String in ["l", "r"]:
		feet[side] = _place_of(_legs[side][2], rotations, positions)
	var held := _place_of(_parents[_pelvis], rotations, positions).basis.inverse()
	positions[_pelvis] += held * ((-pull * 0.13 - _up * 0.02) * legs)
	var away := _up.cross(-pull).normalized()
	var lean := deg_to_rad(23.0 + 8.0 * _drag_force + 5.0 * wobble) * torso
	var roll := Quaternion(pull, deg_to_rad(8.0) * sway * torso)
	_turn(_pelvis, Quaternion(away, lean * 0.45), rotations, positions)
	_turn(_spine, roll * Quaternion(away, lean * 0.55), rotations, positions)
	_turn(skeleton.find_bone("spine_02"), Quaternion(_up, _drag_look * 0.28 * torso), rotations, positions)
	# La cabeza mira hacia donde tiran y no se va atrás con la espalda.
	var gaze := Quaternion(away, -lean * 0.35)
	_turn(skeleton.find_bone("neck_01"), Quaternion(_up, _drag_look * 0.25 * torso) * gaze, rotations, positions)
	_turn(skeleton.find_bone("Head"), Quaternion(_up, _drag_look * 0.3 * torso), rotations, positions)
	# Retenido y sin moverse: patalea un poco para no quedarse clavado.
	var still := 1.0 - smoothstep(0.1, 0.8, _drag_velocity.length())
	var lead_left := smoothstep(-0.45, 0.45, sin(_drag_angle) + 0.15)
	for side: String in ["l", "r"]:
		var bones: PackedInt32Array = _legs[side]
		var ankle: Transform3D = feet[side]
		var out := left if side == "l" else -left
		var lead := lead_left if side == "l" else 1.0 - lead_left
		var spot := ankle.origin + (out * 0.05 - pull * 0.06).lerp(pull * 0.24 + out * 0.04, lead) * legs
		var tap := pow(maxf(0.0, sin(time * TAU * 1.4 + (0.0 if side == "l" else PI))), 4.0)
		spot += _up * (0.07 * tap * still * legs)
		_swing_to(bones.slice(0, 3), spot, ankle.basis, rotations, positions)
	for side: String in ["l", "r"]:
		_balance(side, torso, pull, left if side == "l" else -left, ahead, wobble, sway, rotations, positions)


## Un brazo buscando el equilibrio. A dos manos solo se mueve la derecha (la izquierda la sigue con `_grip`):
## codos abiertos y la hoja caída y cabeceando. El resto se abre hacia fuera y aletea.
func _balance(side: String, amount: float, pull: Vector3, out: Vector3, ahead: Vector3, wobble: float, sway: float,
		rotations: Array, positions: Array) -> void:
	var armed: bool = side in ARMED[class_id]
	var two := class_id == "warrior"
	var chain: PackedInt32Array = _chains[side]
	var shoulder := _place_of(chain[0], rotations, positions).origin
	var hand := _place_of(chain[2], rotations, positions)
	var wrist := hand.origin
	var spot := wrist
	var facing := hand.basis
	var flap := wobble if side == "l" else sway
	if two:
		_turn(chain[0], Quaternion(ahead, deg_to_rad(22.0 if side == "l" else -22.0) * amount), rotations, positions)
		if side == "l":
			return
		shoulder = _place_of(chain[0], rotations, positions).origin
		spot += (out * 0.20 + pull * 0.18 - _up * (0.24 + 0.11 * wobble)) * amount
		var left := _frame * Vector3.RIGHT
		facing = Basis(left, deg_to_rad(34.0 + 20.0 * wobble) * amount) * Basis(_up, deg_to_rad(-22.0 * sway) * amount) * facing
	else:
		var along := pull - out * minf(0.0, pull.dot(out))  # sin cruzar el brazo por delante del cuerpo
		var toward := (out * 0.85 + along * 0.45 + ahead * 0.2 + _up * (-0.15 + 0.45 * flap)).normalized()
		var goal := shoulder + toward * 0.47
		if armed:
			goal = goal.lerp(wrist + out * 0.14 + _up * (0.08 * flap), 0.55)
		spot = wrist.lerp(goal, amount)
		var turn := Quaternion((wrist - shoulder).normalized(), (spot - shoulder).normalized())
		# El arma acompaña menos que la mano: el bastón y el arco siguen de pie.
		facing = Basis(Quaternion.IDENTITY.slerp(turn, 0.35 if armed else 1.0)) * facing
	_swing_to(chain, spot, facing, rotations, positions)


## Como `_reach`, pero girando antes el miembro entero hacia el sitio: el codo o la rodilla no cambian de lado de golpe.
## Sin llegar a estirarlo del todo, que ahí un centímetro son muchos grados.
func _swing_to(chain: PackedInt32Array, spot: Vector3, facing: Basis, rotations: Array, positions: Array) -> void:
	var root := _place_of(chain[0], rotations, positions).origin
	var middle := _place_of(chain[1], rotations, positions).origin
	var end := _place_of(chain[2], rotations, positions).origin
	var length := root.distance_to(middle) + middle.distance_to(end)
	var line := spot - root
	if line.length() > length * 0.96:
		spot = root + line.normalized() * maxf(length * 0.96, minf(end.distance_to(root), line.length()))
	_turn(chain[0], Quaternion((end - root).normalized(), (spot - root).normalized()), rotations, positions)
	_reach(chain, spot, facing, rotations, positions)


## Gira un hueso en el espacio del esqueleto, sin saber cómo están orientados sus padres.
func _turn(bone: int, by: Quaternion, rotations: Array, positions: Array) -> void:
	var parent := _place_of(_parents[bone], rotations, positions).basis.get_rotation_quaternion()
	rotations[bone] = (parent.inverse() * by * parent * (rotations[bone] as Quaternion)).normalized()


## Zancada en la dirección `_way`: los cuatro pasos en guardia y la carrera comparten ciclo, así que se mezclan sin tropezar.
func _stride(phase: float, rotations: Array, positions: Array) -> void:
	var ahead := _step(0 if cos(_way) >= 0.0 else 2)
	var aside := _step(1 if sin(_way) >= 0.0 else 3)
	var run := _own("run")
	var side := sin(_way) * sin(_way)
	if _run < 1.0:
		_sample(ahead, phase * player.get_animation(ahead).length, rotations, positions)
		if side > 0.01:
			_mix(aside, phase * player.get_animation(aside).length, rotations, positions, side)
	if _run > 0.0:
		_mix(run, phase * player.get_animation(run).length, rotations, positions, _run)


## Paso en guardia hacia delante (0), izquierda (1), atrás (2) o derecha (3). Una clase puede tener solo carrera y
## "walk_back": lo que le falte sale de esos dos antes que de los pasos del guerrero, que llevan la espada larga.
func _step(way: int) -> String:
	var clip := _own(["step_f", "step_l", "step_b", "step_r"][way])
	if _prefix.is_empty() or clip.begins_with("war/" + _prefix) or not _owns("run"):
		return clip
	return _own("walk_back") if cos(_way) < 0.0 and _owns("walk_back") else _own("run")


func _owns(clip: String) -> bool:
	return WarriorAnims.clips().has(_prefix + clip)


## Metros que avanza un ciclo entero del clip: con eso los pies no patinan.
func _stride_of(clip: String, speed: float) -> float:
	var info: Dictionary = WarriorAnims.clips()[clip.trim_prefix("war/")]
	return float(info["length"]) * float(info.get("speed", speed))


func _cycle() -> float:
	return lerpf(_stride_of(_step(0 if cos(_way) >= 0.0 else 2), 2.6), _stride_of(_own("run"), 5.0), _run)


func _mix(clip: String, time: float, rotations: Array, positions: Array, weight: float) -> void:
	if weight >= 1.0:
		_sample(clip, time, rotations, positions)
		return
	var other := rotations.duplicate()
	var places := positions.duplicate()
	_sample(clip, time, other, places)
	for i in _bones.size():
		rotations[i] = (rotations[i] as Quaternion).slerp(other[i], weight)
		positions[i] = (positions[i] as Vector3).lerp(places[i], weight)


## Mezcla un instante de `clip` sobre la pose: `legs` para cadera y piernas, `torso` para el resto.
## El torso conserva la orientación que tiene en su clip aunque la cadera sea la de andar.
func _layer(clip: String, time: float, rotations: Array, positions: Array, legs: float, torso: float) -> void:
	if legs <= 0.0 and torso <= 0.0:
		return
	_hold = lerpf(_hold, _grip_of(clip, time), torso)
	var other := rotations.duplicate()
	var places := positions.duplicate()
	_sample(clip, time, other, places)
	var spine_now: Quaternion = rotations[_root_bone] * rotations[_pelvis] * rotations[_spine]
	var spine_clip: Quaternion = other[_root_bone] * other[_pelvis] * other[_spine]
	for i in _bones.size():
		var weight := legs if _bones[i] in LOWER else torso
		if weight > 0.0:
			rotations[i] = (rotations[i] as Quaternion).slerp(other[i], weight)
			positions[i] = (positions[i] as Vector3).lerp(places[i], weight)
	var hips: Quaternion = rotations[_root_bone] * rotations[_pelvis]
	# Con las piernas andando, el torso solo se inclina a medias: los clips se agachan mucho y doblarían la cintura.
	var lean := torso * lerpf(0.6, 1.0, clampf(legs / maxf(torso, 0.001), 0.0, 1.0))
	rotations[_spine] = hips.inverse() * spine_now.slerp(spine_clip, lean)


## Cuánto agarra la izquierda en ese instante del clip: 0 la suelta.
func _grip_of(clip: String, time: float) -> float:
	var info: Dictionary = WarriorAnims.clips().get(clip.trim_prefix("war/"), {})
	var grip: Variant = info.get("grip", 0.0)
	if not grip is Array:
		return grip
	for i in range(1, grip.size()):
		if time <= grip[i][0]:
			return lerpf(grip[i - 1][1], grip[i][1], inverse_lerp(grip[i - 1][0], grip[i][0], maxf(time, 0.0)))
	return grip[-1][1]


func _sample(clip: String, time: float, rotations: Array, positions: Array) -> void:
	var anim := player.get_animation(clip)
	if not _tracks.has(clip):
		var found := {}
		for track in anim.get_track_count():
			var kind := anim.track_get_type(track)
			var bone := skeleton.find_bone(String(anim.track_get_path(track)).get_slice(":", 1))
			if bone < 0 or kind not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
				continue
			if not found.has(bone):
				found[bone] = [bone, -1, -1]
			found[bone][1 if kind == Animation.TYPE_ROTATION_3D else 2] = track
		_tracks[clip] = found.values()
	var at := fposmod(time, anim.length) if anim.loop_mode != Animation.LOOP_NONE else clampf(time, 0.0, anim.length)
	for entry: Array in _tracks[clip]:
		if entry[1] >= 0:
			rotations[entry[0]] = anim.rotation_track_interpolate(entry[1], at)
		if entry[2] >= 0:
			positions[entry[0]] = anim.position_track_interpolate(entry[2], at)


# --- Pies y mano izquierda ---------------------------------------------------------

## Transformación de un hueso en el espacio del esqueleto, sumando los de sus padres.
func _place_of(bone: int, rotations: Array, positions: Array) -> Transform3D:
	var out := Transform3D(Basis(rotations[bone] as Quaternion), positions[bone])
	var parent := _parents[bone]
	while parent >= 0:
		out = Transform3D(Basis(rotations[parent] as Quaternion), positions[parent]) * out
		parent = _parents[parent]
	return out


## Lleva el extremo de un miembro de dos huesos a `spot` con la orientación `facing`, sin cambiar hacia dónde dobla.
## Devuelve lo que le ha faltado para llegar.
func _reach(chain: PackedInt32Array, spot: Vector3, facing: Basis, rotations: Array, positions: Array, bias := Vector3.ZERO) -> float:
	var trunk := _place_of(_parents[chain[0]], rotations, positions)
	var a := trunk * Transform3D(Basis(rotations[chain[0]] as Quaternion), positions[chain[0]])
	var b := a * Transform3D(Basis(rotations[chain[1]] as Quaternion), positions[chain[1]])
	var c := b * (positions[chain[2]] as Vector3)
	var upper := a.origin.distance_to(b.origin)
	var lower := b.origin.distance_to(c)
	var line := spot - a.origin
	var limit := (upper + lower) * 0.999
	var short := maxf(0.0, line.length() - limit)
	var span := clampf(line.length(), absf(upper - lower) + 0.01, limit)
	line = line.normalized()
	var pole := b.origin - a.origin + bias * upper
	pole -= line * pole.dot(line)
	if pole.length_squared() < 0.000001:
		pole = a.basis.z - line * a.basis.z.dot(line)
	pole = pole.normalized()
	var bend := acos(clampf((upper * upper + span * span - lower * lower) / (2.0 * upper * span), -1.0, 1.0))
	var elbow := a.origin + (line * cos(bend) + pole * sin(bend)) * upper
	var end := a.origin + line * span
	var first := Basis(Quaternion((b.origin - a.origin).normalized(), (elbow - a.origin).normalized())) * a.basis
	var middle := first * Basis(rotations[chain[1]] as Quaternion)
	middle = Basis(Quaternion((middle * (positions[chain[2]] as Vector3)).normalized(), (end - elbow).normalized())) * middle
	rotations[chain[0]] = (trunk.basis.inverse() * first).get_rotation_quaternion()
	rotations[chain[1]] = (first.inverse() * middle).get_rotation_quaternion()
	rotations[chain[2]] = (middle.inverse() * facing).get_rotation_quaternion()
	return short


## La izquierda vuelve al mango después de todas las mezclas. Si no llega, la derecha le acerca la espada.
func _grip(rotations: Array, positions: Array) -> void:
	var right: PackedInt32Array = _chains["r"]
	var left: PackedInt32Array = _chains["l"]
	var fist: Transform3D = _fists["l"]
	var hand := _place_of(left[2], rotations, positions)
	for attempt in 3:
		var holder := _place_of(right[2], rotations, positions)
		var weapon: Transform3D = holder * (_fists["r"] as Transform3D)
		var palm := hand.basis * fist.basis
		var facing := Basis(Quaternion.IDENTITY.slerp(Quaternion(palm.y.normalized(), weapon.basis.y.normalized()), _hold_shown)) * hand.basis
		var wrist := weapon * (GRIPS[class_id] as Vector3) - facing * fist.origin
		var short := _reach(left, hand.origin.lerp(wrist, _hold_shown), facing, rotations, positions, ELBOW_OUT * _hold_shown)
		if short < 0.002:
			return
		var shoulder := _place_of(left[0], rotations, positions).origin
		_reach(right, holder.origin + (shoulder - wrist).normalized() * (short + 0.01) * _hold_shown, holder.basis, rotations, positions)


## [mano, vector hasta la punta] del arma en la pose de este cuadro, en el mundo.
func blade() -> Array[Vector3]:
	if _blade_tip == Vector3.ZERO:
		var mesh := sword as MeshInstance3D if sword is MeshInstance3D else sword.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var box := mesh.mesh.get_aabb()
		_blade_tip = Vector3(0, maxf(box.end.y, 0.5), 0)
	var fist: Transform3D = skeleton.global_transform * skeleton.get_bone_global_pose((_chains[trail_side] as PackedInt32Array)[2]) * (_fists[trail_side] as Transform3D)
	return [fist.origin, fist.basis * _blade_tip]


## Pies apoyados clavados en el suelo. Cada uno guarda dónde pisó; si el cuerpo se aleja o gira demasiado da un paso,
## y si el clip lo levanta lo suelta sin tirón.
func _plant(delta: float, rotations: Array, positions: Array) -> void:
	if _dead or _airborne or _ahead != 0.0:
		for side: String in _soles:
			_soles[side].merge({"on": false, "off": Vector3.ZERO, "twist": 0.0, "step": -1.0}, true)
		return
	var world := skeleton.global_transform
	var limit := 0.11 if _velocity.length() > 2.0 else 0.2
	# Arrastrado sin andar por su pie: la suela patina y los pasos son cortos, adelantados hacia donde lo llevan.
	var dragged := _drag_weight > 0.3 and _velocity.length() < 0.6
	var drift := _drag_velocity if dragged else Vector3.ZERO
	var lead := drift.limit_length(3.0) * 0.06
	if dragged:
		limit = 0.18
	for side: String in ["l", "r"]:
		var bones: PackedInt32Array = _legs[side]
		var sole: Dictionary = _soles[side]
		var ankle := _place_of(bones[2], rotations, positions)
		var ball := ankle * (positions[bones[3]] as Vector3)
		var toes := ball - ankle.origin
		var spot := world * ball
		var yaw := atan2((world.basis * toes).x, (world.basis * toes).z)
		var down := ball.y < _ball_height + FOOT_DOWN
		var off := Vector3(sole["at"].x - spot.x, 0, sole["at"].z - spot.z)
		var twist := wrapf(sole["yaw"] - yaw, -PI, PI)
		var lift := 0.0
		if sole["on"]:
			sole["at"] += drift * (0.35 * delta)
			off += drift * (0.35 * delta)
			if dragged:
				off = off.limit_length(0.34)
				sole["at"] = Vector3(spot.x + off.x, sole["at"].y, spot.z + off.z)
			var other: Dictionary = _soles["r" if side == "l" else "l"]
			sole["off"] = off
			sole["twist"] = twist
			# Parado con los pies fuera de sitio: los recoloca de uno en uno.
			sole["wait"] = sole["wait"] + delta if _velocity.length() < 0.3 and (off.length() > 0.06 or absf(twist) > 0.25) else 0.0
			if not down:
				sole["on"] = false
			elif _left_behind(off, drift, limit) or absf(twist) > 0.6 or sole["wait"] > 0.2:
				if other["step"] < 0.0 or off.length() > limit * 1.5 or absf(twist) > 0.9:
					sole["twist"] = clampf(twist, -0.8, 0.8)
					sole["on"] = false
					sole["step"] = 0.0
					sole["wait"] = 0.0
		if not sole["on"]:
			if sole["step"] >= 0.0:
				var from: float = 1.0 - smoothstep(0.0, 1.0, sole["step"])
				sole["step"] += delta / (STEP_TIME * (0.85 if dragged else 1.0))
				var to: float = 1.0 - smoothstep(0.0, 1.0, sole["step"])
				sole["off"] = lead + ((sole["off"] as Vector3) - lead) * (to / maxf(from, 0.001))
				sole["twist"] *= to / maxf(from, 0.001)
				# El pie se levanta antes de moverse y baja ya en su sitio: nada de arrastrar la suela. De lado y deprisa, más alto.
				lift = (0.13 if strafing else 0.09) * smoothstep(0.0, 0.18, sole["step"]) * (1.0 - smoothstep(0.78, 1.0, sole["step"]))
				if sole["step"] >= 1.0 - 0.5 * delta / STEP_TIME:  # al cuadro más cercano: con el ritmo frenado, quedarse en 0,98 lo plantaba tarde
					sole["step"] = -1.0
			else:
				if not dragged:
					sole["off"] *= exp(-delta / 0.04)
				sole["twist"] *= exp(-delta / 0.04)
			if down and sole["step"] < 0.0:
				sole["on"] = true
				sole["at"] = spot + sole["off"]
				sole["yaw"] = yaw + sole["twist"]
		var moved: Vector3 = world.basis.inverse() * (sole["off"] as Vector3) + _up * lift
		var sunk := _ball_height - 0.012 + lift - (ball + moved).dot(_up)  # ni las mezclas hunden el pie ni le quitan el paso
		if sunk > 0.0:
			moved += _up * sunk
		if moved.length_squared() < 0.000001 and absf(sole["twist"]) < 0.01:
			continue
		var turned := Basis(_up, sole["twist"]) * ankle.basis
		var target := ball + moved - Basis(_up, sole["twist"]) * toes
		if _drag_weight > 0.0:
			_swing_to(bones.slice(0, 3), target, turned, rotations, positions)
		else:
			_reach(bones.slice(0, 3), target, turned, rotations, positions)


## Si el pie apoyado se ha quedado fuera de sitio. Arrastrado, cuenta lo que se ha quedado atrás.
static func _left_behind(off: Vector3, drift: Vector3, limit: float) -> bool:
	if drift.length() < 0.2:
		return off.length() > limit
	return off.dot(drift.normalized()) < -limit or off.length() > 0.33
