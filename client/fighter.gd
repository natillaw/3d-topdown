class_name Fighter
extends LowpolyCharacter
## Personaje en escena: compone la pose a partir del estado que manda el servidor.
##
## En vez de reproducir un clip entero con el AnimationPlayer, se muestrean las pistas y se mezclan capas:
## piernas (quieto, trote, salto) en la dirección en que se mueve; torso y brazos con el golpe, mirando
## al cursor; y cuerpo entero en los golpes comprometidos o estando quieto.
## Los golpes son los clips propios del guerrero ("war/", ver WarriorAnims): el servidor dice cuál y desde qué
## segundo, y aquí corre a tiempo real, así que el contacto que se ve es el que hace daño.

const JOG_SPEED := 3.6  # m/s a los que el trote no patina
const IDLE_CLIP := "war/idle"
const JOG_CLIP := "ual1/Jog_Fwd"
const DEATH := {"clip": "ual1/Death01", "length": 2.3, "rate": 1.35}
const LOWER := ["root", "pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "ball_leaf_l",
		"thigh_r", "calf_r", "foot_r", "ball_r", "ball_leaf_r"]
## Segundo de cada clip en que el arma está más atrás: ahí espera un enemigo mientras avisa.
const TELLS := {"basic_1": 0.05, "basic_2": 0.05, "thrust": 0.07}
const TELL_RAISE := 0.22  # segundos que tarda en llegar a esa pose

var sword: Node3D
## Clase del personaje: sus clips llevan prefijo y sus armas salen de WEAPONS (guerrero: sin prefijo y la espada).
var class_id := "warrior"
var _prefix := ""
const PREFIXES := {"rogue": "rog_", "mage": "mag_", "archer": "arc_"}
## clase -> [[modelo en assets/models/lowpoly, mano, giro en la mano (180 = agarre inverso)], ...]
const WEAPONS := {"rogue": [["dagger", "r", 0.0], ["dagger", "l", 180.0]], "mage": [["staff", "r", 0.0]], "archer": [["bow", "l", 0.0]]}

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
var _loco := IDLE_CLIP
var _loco_time := 0.0
var _legs_yaw := 0.0
var _backwards := false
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
var _fade_from: Array = []  # [rotaciones, posiciones] desde las que se funde
var _fade := 0.0
var _fade_length := 0.1
var _rotations: Array[Quaternion] = []
var _positions: Array[Vector3] = []
var _rest_rotations: Array[Quaternion] = []
var _rest_positions: Array[Vector3] = []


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
	_up = relative.get_rotation_quaternion().inverse() * Vector3.UP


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
	_cross_fade(0.08)


## La versión de la clase de un clip fijo ("idle", "jump_rise"...) si la tiene; si no, la del guerrero.
func _own(clip: String) -> String:
	var own := "war/" + _prefix + clip
	return own if not _prefix.is_empty() and player.has_animation(own) else "war/" + clip


func _arm_class() -> void:
	sword = null
	for spec: Array in WEAPONS[class_id]:
		var path := "res://assets/models/lowpoly/%s.glb" % spec[0]
		if not ResourceLoader.exists(path):
			path = "res://assets/models/lowpoly/sword.glb"
		var weapon := (load(path) as PackedScene).instantiate() as Node3D
		attach_to_hand(weapon, spec[1])
		weapon.transform.basis = weapon.transform.basis * Basis(Vector3.BACK, deg_to_rad(spec[2]))
		if sword == null:
			sword = weapon


func arm() -> void:
	if WEAPONS.has(class_id):
		_arm_class()
		return
	sword = (load("res://assets/models/lowpoly/sword.glb") as PackedScene).instantiate() as Node3D
	attach_to_hand(sword, "r")


## Oscurece o tiñe las piezas de armadura (para distinguir a los enemigos).
func dye(color: Color) -> void:
	for mi in meshes:
		if not String(mi.name).begins_with("Armor_"):
			continue
		for i in mi.mesh.get_surface_count():
			var copy := mi.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
			copy.albedo_color = copy.albedo_color * color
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
	_cross_fade(0.05)
	_clip = "war/" + clip
	_info = WarriorAnims.clips()[clip]
	_clip_time = at
	_rate = rate
	_freeze = freeze
	_weight = 1.0
	_legs_weight = 1.0 if not _info["upper"] or _velocity.length() < 0.4 else 0.0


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
		_cross_fade(0.1)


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
	_cross_fade(0.08)


func is_dead() -> bool:
	return _dead


## Estado de este cuadro; `velocity` en m/s del mundo, `reaction`: "", "stagger" u "opened".
func pose(_delta: float, velocity: Vector3, airborne: bool, blocking: bool, alive: bool, reaction := "") -> void:
	if not alive:
		die()
		return
	if _dead:
		_dead = false
		_clip = ""
		_cross_fade(0.1)
	_velocity = Vector3(velocity.x, 0, velocity.z)
	if _airborne and not airborne:
		_land = 0.0
	if airborne != _airborne:
		_airborne = airborne
		_cross_fade(0.06)
	if blocking != _guarding:
		_guarding = blocking
		if blocking:
			cancel_move()
		_cross_fade(0.05)
	if reaction != _reaction:
		cancel_move()
		_reaction = reaction
		_reaction_time = 0.0
		_cross_fade(0.12 if reaction == "opened" else 0.08)


## Gira con suavidad hacia una dirección de la simulación (x, y) -> mundo (x, z).
func face_to(direction: Vector2, delta: float, rate := 14.0) -> void:
	if direction.length_squared() > 0.0001 and not _dead:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.y), minf(1.0, rate * delta))


# --- Composición de la pose ----------------------------------------------------

func _process(delta: float) -> void:
	super(delta)  # golpe en pausa (hit-stop) y destello
	if _bones.is_empty():
		return
	if _hitstop > 0.0:
		_behind += delta
		return
	# Tras la pausa el golpe corre algo más hasta alcanzar al servidor.
	var extra := minf(_behind, delta * 0.7)
	_behind -= extra
	_advance(delta, extra)
	_compose()


func _advance(delta: float, extra := 0.0) -> void:
	_flinch += delta
	_guard_hit += delta
	_land += delta
	_reaction_time += delta
	_rise = (position.y - _height) / maxf(delta, 0.001)
	_height = position.y
	_fade = maxf(0.0, _fade - delta)
	_guard_weight = move_toward(_guard_weight, 1.0 if _guarding else 0.0, delta * 20.0)

	# Piernas: hacia donde se anda; si es hacia atrás, mirando al frente y el trote al revés.
	var speed := _velocity.length()
	var clip := _own("idle")
	var yaw := 0.0
	var rate := 1.0
	if _airborne:
		clip = _own("jump_rise" if _rise > 0.0 else "jump_fall")
	elif speed > 0.3:
		clip = JOG_CLIP
		var angle := wrapf(atan2(_velocity.x, _velocity.z) - rotation.y, -PI, PI)
		# Histéresis para no parpadear al moverse de lado.
		_backwards = absf(angle) > deg_to_rad(95.0 if _backwards else 115.0)
		yaw = clampf(wrapf(angle - PI, -PI, PI) if _backwards else angle, -deg_to_rad(80.0), deg_to_rad(80.0))
		rate = clampf(speed / JOG_SPEED, 0.45, 1.6) * (-1.0 if _backwards else 1.0)
		var run := _prefix + ("walk_back" if _backwards else "run")
		if not _prefix.is_empty() and WarriorAnims.clips().has(run):
			clip = "war/" + run  # carrera propia; la de espaldas ya va hacia atrás
			rate = clampf(speed / float(WarriorAnims.clips()[run].get("speed", 5.0)), 0.45, 1.5)
		# De lado, si la clase tiene el paso lateral: hacia la izquierda se reproduce tal cual, a la derecha al revés.
		var side := _prefix + "walk_side"
		if absf(angle) > deg_to_rad(60.0) and absf(angle) < deg_to_rad(120.0) and not _prefix.is_empty() and WarriorAnims.clips().has(side):
			clip = "war/" + side
			_backwards = false
			yaw = angle - signf(angle) * PI / 2.0
			rate = clampf(speed / float(WarriorAnims.clips()[side].get("speed", 3.6)), 0.45, 1.5) * signf(angle)
	if clip != _loco:
		_loco = clip
		_cross_fade(0.1)
	_loco_time = fposmod(_loco_time + delta * rate, player.get_animation(_loco).length)  # hacia atrás también gira en bucle
	_legs_yaw = lerp_angle(_legs_yaw, yaw, minf(1.0, 16.0 * delta))
	_advance_clip(delta + extra)
	var full: bool = not _airborne and (_clip.is_empty() or not _info["upper"] or speed < 0.4)
	_legs_weight = move_toward(_legs_weight, 1.0 if full else 0.0, delta * 8.0)


func _advance_clip(delta: float) -> void:
	if not _queue.is_empty():
		_queue[0][0] -= delta
		if _queue[0][0] <= 0.0:
			var next: Array = _queue.pop_front()
			var same: bool = _clip == "war/" + next[1]
			_enter(next[1], next[2] - next[0], next[3], next[4])
			if same:
				_fade = 0.0
			return
	if _clip.is_empty():
		return
	_clip_time += delta * _rate
	if _freeze >= 0.0:
		_clip_time = minf(_clip_time, _freeze)
		return
	if _info["loop"]:
		return
	# Pasado el enlace, el resto del clip vuelve a la guardia; si se echa a andar se suelta antes.
	if _clip_time > float(_info["chain"]) and _velocity.length() > 0.4:
		_weight -= delta / 0.12
	if _clip_time >= float(_info["length"]) or _weight <= 0.0:
		var ended := _weight > 0.0
		_clip = ""
		if ended:
			_cross_fade(0.08)


func _compose() -> void:
	# Cada cuadro parte del reposo: un hueso que el clip no mueve no debe arrastrar (ni acumular) lo del cuadro anterior.
	var rotations := _rest_rotations.duplicate()
	var positions := _rest_positions.duplicate()
	_sample(_loco, _loco_time, rotations, positions)
	var still := _velocity.length() < 0.4
	if _land < 0.32 and not _airborne:
		var dip := 1.0 - smoothstep(0.12, 0.32, _land)
		_layer(_own("jump_land"), _land, rotations, positions, dip if still else 0.0, dip * (1.0 if still else 0.5))
	if _guard_weight > 0.0:
		_layer(_own("block"), 0.0, rotations, positions, _guard_weight if still else 0.0, _guard_weight)
		if _guard_hit < 0.3:
			_layer(_own("block_hit"), _guard_hit, rotations, positions, _guard_weight if still else 0.0, _guard_weight)
	if not _reaction.is_empty():
		_layer(_own(_reaction), _reaction_time, rotations, positions, 1.0, 1.0)
	var legs := 0.0
	if not _clip.is_empty():
		legs = _legs_weight * _weight
		_layer(_clip, _clip_time, rotations, positions, legs, _weight)
	if _flinch < 0.3:
		var amount := sin(PI * _flinch / 0.3) * (0.45 if not _clip.is_empty() else 0.85)
		_layer(_flinch_clip, _flinch, rotations, positions, 0.0, amount)

	if _fade > 0.0 and not _fade_from.is_empty():
		var keep := smoothstep(0.0, 1.0, _fade / _fade_length)
		for i in _bones.size():
			rotations[i] = (rotations[i] as Quaternion).slerp(_fade_from[0][i], keep)
			positions[i] = (positions[i] as Vector3).lerp(_fade_from[1][i], keep)
	_rotations.assign(rotations)
	_positions.assign(positions)

	for i in _bones.size():
		skeleton.set_bone_pose_rotation(i, rotations[i])
		skeleton.set_bone_pose_position(i, positions[i])
	# Cadera hacia donde se anda; el torso se queda mirando al cursor.
	var turn := _legs_yaw * (1.0 - legs)
	if absf(turn) > 0.01 and not _dead:
		var base: Quaternion = rotations[_root_bone]
		var pelvis: Quaternion = rotations[_pelvis]
		var torso: Quaternion = base * pelvis * (rotations[_spine] as Quaternion)
		var turned := base.inverse() * Quaternion(_up, turn) * base * pelvis
		skeleton.set_bone_pose_rotation(_pelvis, turned)
		skeleton.set_bone_pose_rotation(_spine, (base * turned).inverse() * torso)


## Mezcla un instante de `clip` sobre la pose: `legs` para cadera y piernas, `torso` para el resto.
## El torso conserva la orientación que tiene en su clip aunque la cadera sea la de andar.
func _layer(clip: String, time: float, rotations: Array, positions: Array, legs: float, torso: float) -> void:
	if legs <= 0.0 and torso <= 0.0:
		return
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
	var lean := torso * lerpf(0.5, 1.0, clampf(legs / maxf(torso, 0.001), 0.0, 1.0))
	rotations[_spine] = hips.inverse() * spine_now.slerp(spine_clip, lean)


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


func _cross_fade(length: float) -> void:
	_fade_from = [_rotations.duplicate(), _positions.duplicate()]
	_fade = length
	_fade_length = length
