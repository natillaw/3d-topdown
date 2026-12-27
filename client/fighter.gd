class_name Fighter
extends LowpolyCharacter
## Personaje en escena: compone la pose a partir del estado que manda el servidor.
##
## En vez de reproducir un clip entero con el AnimationPlayer, se muestrean las pistas y se mezclan capas:
## piernas (quieto, trote, salto) en la dirección en que se mueve; torso y brazos con el golpe, mirando
## al cursor; y cuerpo entero solo en los golpes comprometidos o estando quieto.

const JOG_SPEED := 3.6  # m/s a los que el trote no patina
const IDLE_CLIP := "ual1/Sword_Idle"
const LOWER := ["root", "pelvis", "thigh_l", "calf_l", "foot_l", "ball_l", "ball_leaf_l",
		"thigh_r", "calf_r", "foot_r", "ball_r", "ball_leaf_r"]

## Cada movimiento: clip, de dónde a dónde (segundos del clip) y en qué instante del clip está el golpe.
## `full` = usa todo el cuerpo aunque se esté moviendo.
const MOVES := {
	"M1_0": {"clip": "ual2/Sword_Regular_A", "from": 0.08, "contact": 0.245, "to": 0.34},
	"M1_1": {"clip": "ual2/Sword_Regular_B", "from": 0.10, "contact": 0.26, "to": 0.36},
	"M1_2": {"clip": "ual2/Sword_Regular_C", "from": 0.46, "contact": 0.69, "to": 0.92},
	"M2": {"clip": "ual1/Sword_Attack", "from": 0.08, "hold": 0.31, "contact": 0.45, "to": 0.56, "full": true},
	"charge": {"clip": "ual2/Shield_Dash", "from": 0.0, "contact": 0.2, "to": 0.75, "full": true},
	"war_cry": {"clip": "ual1/Sword_Attack", "from": 0.02, "contact": 0.33, "to": 0.34},
	"shockwave": {"clip": "ual2/Sword_Heavy_Combo", "from": 2.36, "hold": 2.53, "contact": 2.71, "to": 3.0, "full": true},
	"war_gods_descent": {"clip": "class/standing_melee_run_jump_attack", "from": 0.95, "hold": 1.45, "contact": 1.80,
			"to": 2.2, "full": true},
	"slash": {"clip": "ual1/Sword_Attack", "from": 0.05, "hold": 0.30, "contact": 0.45, "to": 0.66, "full": true},
	"backslash": {"clip": "ual2/Sword_Regular_B", "from": 0.0, "hold": 0.12, "contact": 0.26, "to": 0.40, "full": true},
	"lunge": {"clip": "ual2/Sword_Dash", "from": 0.0, "hold": 0.22, "contact": 0.35, "to": 0.75, "full": true},
	"leap": {"clip": "class/standing_melee_run_jump_attack", "from": 0.95, "hold": 1.35, "contact": 1.80,
			"to": 2.2, "full": true},
}

var sword: Node3D

static var _tracks := {}  # clip -> [[hueso, pista de rotación, pista de posición]]

var _bones: Array[String] = []
var _parents: PackedInt32Array
var _root_bone := 0
var _pelvis := 0
var _spine := 0
var _up := Vector3.UP  # arriba, en el espacio del esqueleto

var _move := {}        # movimiento en curso (entrada de MOVES más sus tiempos)
var _move_time := 0.0
var _move_clip := 0.0  # instante del clip que se está viendo
var _move_weight := 0.0
var _legs_weight := 0.0  # cuánto mandan las piernas del clip del golpe frente a las de andar
var _loco := IDLE_CLIP
var _loco_time := 0.0
var _legs_yaw := 0.0
var _backwards := false
var _velocity := Vector3.ZERO
var _airborne := false
var _height := 0.0
var _rise := 0.0
var _air_time := 0.0
var _guard_weight := 0.0
var _guarding := false
var _flinch := 1.0     # segundos desde el último respingo
var _land := 1.0       # segundos desde que aterrizó
var _stunned := false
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


func arm() -> void:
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

## Empieza un golpe: el contacto del clip cae a los `windup` segundos (cuando el servidor lo resuelve)
## y el resto dura `follow`.
func act(id: String, windup: float, follow: float) -> void:
	if not MOVES.has(id) or _dead:
		return
	_move = (MOVES[id] as Dictionary).duplicate()
	_move["windup"] = maxf(windup, 0.05)
	_move["follow"] = maxf(follow, 0.08)
	_move_time = 0.0
	_move_clip = _move["from"]
	_move_weight = 1.0
	_legs_weight = 1.0 if _move.get("full", false) or _velocity.length() < 0.4 else 0.0
	_cross_fade(0.05)


## El servidor resuelve el golpe AHORA: la pose salta al contacto antes de que la pausa del impacto la congele.
## Sirve también para el pesado cargado, que espera con la espada arriba hasta que se suelta.
func release() -> void:
	if _move.is_empty() or _dead or (not _move.get("charging", false) and _move_time > _move["windup"] + 0.05):
		return
	_move["charging"] = false
	_move["windup"] = _move_time
	_advance(0.0)
	_compose(0.0)


func charging(held: bool) -> void:
	if not _move.is_empty() and _move.has("hold") and held and _move_time < _move["windup"] * 0.75:
		_move["charging"] = true


func flinch() -> void:
	if not _dead:
		_flinch = 0.0


func cancel_move() -> void:
	if not _move.is_empty():
		_move = {}
		_cross_fade(0.08)


## Cae en la dirección del golpe: se gira hacia quien pega y se desploma de espaldas.
func die(blow_from := Vector3.INF) -> void:
	if _dead:
		return
	_dead = true
	if blow_from != Vector3.INF:
		var toward := blow_from - position
		rotation.y = atan2(toward.x, toward.z)
	_move = {"clip": "ual1/Death01", "from": 0.0, "contact": 1.0, "to": 2.3, "windup": 0.75, "follow": 1.0, "full": true}
	_move_time = 0.0
	_move_weight = 1.0
	_legs_weight = 1.0
	_cross_fade(0.08)


func is_dead() -> bool:
	return _dead


## El clip ya pasó por el tramo en que la espada corta (para la estela).
func swinging() -> bool:
	if _move.is_empty() or not _move.has("contact") or _dead:
		return false
	return _move_clip >= _move["contact"] - 0.045 and _move_clip <= _move["contact"] + 0.03 and _move_weight >= 1.0


## Estado de movimiento de este cuadro; `velocity` en m/s del mundo.
func pose(_delta: float, velocity: Vector3, airborne: bool, blocking: bool, alive: bool, stunned := false) -> void:
	if not alive:
		die()
		return
	if _dead:
		_dead = false
		_move = {}
		_move_weight = 0.0
		_cross_fade(0.1)
	_velocity = Vector3(velocity.x, 0, velocity.z)
	if _airborne and not airborne:
		_land = 0.0
		_cross_fade(0.05)
	elif airborne and not _airborne:
		_air_time = 0.0
		_cross_fade(0.06)
	_airborne = airborne
	if blocking != _guarding:
		_guarding = blocking
		_cross_fade(0.05)
	if stunned != _stunned:
		_stunned = stunned
		_cross_fade(0.08)
		if stunned:
			_move = {}


## Gira con suavidad hacia una dirección de la simulación (x, y) -> mundo (x, z).
func face_to(direction: Vector2, delta: float, rate := 14.0) -> void:
	if direction.length_squared() > 0.0001 and not _dead:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.y), minf(1.0, rate * delta))


# --- Composición de la pose ----------------------------------------------------

func _process(delta: float) -> void:
	super(delta)  # golpe en pausa (hit-stop) y destello
	if _bones.is_empty() or _hitstop > 0.0:
		return
	_advance(delta)
	_compose(delta)


func _advance(delta: float) -> void:
	_flinch += delta
	_land += delta
	_air_time += delta
	_rise = (position.y - _height) / maxf(delta, 0.001)
	_height = position.y
	_fade = maxf(0.0, _fade - delta)
	_guard_weight = move_toward(_guard_weight, 1.0 if _guarding else 0.0, delta * 20.0)

	# Piernas: hacia donde se anda; si es hacia atrás, mirando al frente y el trote al revés.
	var speed := _velocity.length()
	var clip := IDLE_CLIP
	var yaw := 0.0
	var rate := 1.0
	if _airborne:
		clip = "ual1/Jump"
	elif speed > 0.3:
		clip = "ual1/Jog_Fwd"
		var angle := wrapf(atan2(_velocity.x, _velocity.z) - rotation.y, -PI, PI)
		# Histéresis para no parpadear al moverse de lado.
		_backwards = absf(angle) > deg_to_rad(95.0 if _backwards else 115.0)
		yaw = clampf(wrapf(angle - PI, -PI, PI) if _backwards else angle, -deg_to_rad(80.0), deg_to_rad(80.0))
		rate = clampf(speed / JOG_SPEED, 0.45, 1.6) * (-1.0 if _backwards else 1.0)
	if clip != _loco:
		_loco = clip
		_cross_fade(0.1)
	_loco_time = fposmod(_loco_time + delta * rate, player.get_animation(_loco).length)  # hacia atrás también gira en bucle
	_legs_yaw = lerp_angle(_legs_yaw, yaw, minf(1.0, 16.0 * delta))

	if _move.is_empty():
		_move_weight = 0.0
		return
	_move_time += delta
	var windup: float = _move["windup"]
	var follow: float = _move["follow"]
	var from: float = _move["from"]
	var contact: float = _move["contact"]
	var hold: float = _move.get("hold", -1.0)
	var end: float = _move["to"]
	var after := _move_time - windup
	if _move.get("charging", false):
		_move_clip = lerpf(from, hold, smoothstep(0.0, windup * 0.75, _move_time))
		after = -1.0
	elif after < 0.0:
		if hold >= 0.0:  # aviso: sube, espera arriba y descarga de golpe
			var swing := minf(0.09, windup * 0.4)
			if _move_time < windup - swing:
				_move_clip = lerpf(from, hold, smoothstep(0.0, minf(windup * 0.6, windup - swing), _move_time))
			else:
				_move_clip = lerpf(hold, contact, (_move_time - windup + swing) / swing)
		else:
			_move_clip = lerpf(from, contact, pow(_move_time / windup, 1.4))
	if after >= -0.0001:
		var progress := clampf(after / follow, 0.0, 1.0)
		_move_clip = lerpf(contact, end, 1.0 - pow(1.0 - progress, 2.0))
		# La pose final aguanta un instante: el siguiente tajo del combo la recoge sin volver a reposo.
		if not _dead:
			_move_weight = 1.0 - clampf((after - follow - 0.07) / 0.12, 0.0, 1.0)
			if _move_weight <= 0.0:
				_move = {}
				return
	var full: bool = _move.get("full", false) or _velocity.length() < 0.4
	_legs_weight = move_toward(_legs_weight, 1.0 if full else 0.0, delta * 8.0)


func _compose(delta: float) -> void:
	# Cada cuadro parte del reposo: un hueso que el clip no mueve no debe arrastrar (ni acumular) lo del cuadro anterior.
	var rotations := _rest_rotations.duplicate()
	var positions := _rest_positions.duplicate()
	var loco_time := _loco_time
	if _loco == "ual1/Jump":
		loco_time = _air_time
	_sample(_loco, loco_time, rotations, positions)
	if _airborne:
		# Despegue y caída: piernas recogidas al subir, estiradas al bajar.
		var tuck := clampf(0.5 + _rise / 8.0, 0.0, 1.0)
		_layer("ual1/Jump_Start", 0.55, rotations, positions, tuck * 0.8, tuck * 0.8)
	elif _land < 0.2:
		var dip := sin(PI * _land / 0.2) * (0.45 if _velocity.length() > 0.3 else 0.9)
		_layer("ual1/Jump_Land", 0.12, rotations, positions, dip, dip * 0.6)
	var still := _velocity.length() < 0.4
	if _guard_weight > 0.0:
		_layer("ual2/Sword_Block", 0.3, rotations, positions, _guard_weight if still else 0.0, _guard_weight)
	if _stunned:
		# Doblado y sin guardia: se tiene que ver de un vistazo que está abierto.
		var sway := 0.18 + sin(_air_time * 6.0) * 0.045
		_layer("ual1/Crouch_Idle", 0.0, rotations, positions, 0.35 if still else 0.0, 0.15)
		_layer("ual1/Hit_Head", sway, rotations, positions, 0.0, 0.85)
	var legs := 0.0
	if not _move.is_empty():
		legs = _legs_weight * _move_weight
		_layer(_move["clip"], _move_clip, rotations, positions, legs, _move_weight)
	if _flinch < 0.25:
		var amount := sin(PI * _flinch / 0.25) * 0.75
		_layer("ual1/Hit_Chest", 0.04 + _flinch * 0.8, rotations, positions, 0.0, amount)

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
