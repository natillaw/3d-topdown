extends SkeletonModifier3D
## La vida de un habitante: su rutina (data/npc_life.json), sus manías al estar de pie, la mirada al héroe
## y el paso de los paseantes. La ciudad llama a update() solo para los que se ven; los huesos se retocan
## encima de la animación en _process_modification(). Todo lo que varía sale del id, siempre igual.

const Props := preload("res://client/npc_props.gd")
const DATA := "res://data/npc_life.json"
## Metros por segundo que anda cada paso a velocidad 1 (medido en el pie de apoyo).
const NATURAL := {"ual1/Walk": 1.027, "ual1/Walk_Formal": 1.027}
const LOOPED := ["ual1/Idle", "ual1/Idle_Talking", "ual1/Idle_Torch", "ual1/Sitting_Idle", "ual1/Sitting_Talking",
	"ual1/Dance", "ual1/Crouch_Idle", "ual1/Walk", "ual1/Walk_Formal", "ual2/Idle_FoldArms", "ual2/Idle_Lantern",
	"ual2/Idle_No", "ual2/Idle_Rail", "ual2/Idle_Shield"]
## Clips en los que las piernas no sostienen el peso de pie: no se les mueve la cadera.
const GROUNDED := ["ual1/Sitting_Idle", "ual1/Sitting_Talking", "ual1/Crouch_Idle", "ual1/Fixing_Kneeling",
	"ual2/Farm_PlantSeed", "ual2/Farm_Harvest", "ual1/Dance", "ual2/Idle_Rail", "ual2/Idle_Rail_Call"]
const SEATED := ["ual1/Sitting_Idle", "ual1/Sitting_Talking"]
const BLEND := 0.35
const NOTICE := 3.0  # metros a los que miran al héroe
const X := 0
const Y := 1
const Z := 2

static var _routines: Dictionary = {}

var character: LowpolyCharacter
var routine: Dictionary
## Desplazamiento visual respecto a su sitio (el banco, detrás del mostrador...), en metros.
var offset := Vector3.ZERO
var rng := RandomNumberGenerator.new()

var act: Dictionary = {}
var _clip := ""
var _speed := 1.0
var _left := 0.0       # segundos que le quedan al acto
var _last_gesture := -1
var _pose := ""
var _old_pose := ""
var _pose_w := 1.0
var _upright := 1.0
var _time := 0.0
var _home_yaw := 0.0
var _talking := false
var _turning := false
var _rest := 0.0
var _walking := false
var _chat := false
var _look := Vector2.ZERO  # giro y cabeceo de la mirada
var _greet := 0.0
var _greet_kind := ""
var _cool := 0.0
var _near := false
var _attach: BoneAttachment3D
var _props := {}  # nombre -> MeshInstance3D
var _bone := {}
var _axis := {}  # hueso -> ejes del modelo (X, Y, Z) en el espacio de su padre en reposo
# manías fijas
var _shift := 0.0
var _hip := 0.0
var _shoulder := 0.0
var _head := Vector2.ZERO
var _spread := 0.0
var _hunch := 0.0
var _width := 0.0
var _toe := 0.0
var _breath := 0.0
var _breath_rate := 0.0
var _anim_rate := 1.0
var _scan := 0.0
# brazos del gesto procedural
var _ur := Vector3.ZERO
var _fr := Vector3.ZERO
var _ul := Vector3.ZERO
var _fl := Vector3.ZERO
var _bend := 0.0
var _twist := 0.0
var _nod := 0.0


static func routines() -> Dictionary:
	if _routines.is_empty():
		_routines = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return _routines


static func routine_of(id: String) -> Dictionary:
	return routines()["npcs"].get(id, routines().get("extras", {}).get(id, routines()["default"]))


## Se llama una vez al cargar la ciudad: crea los trastos, fija las manías y deja puesto el primer acto.
func setup(p_character: LowpolyCharacter, id: String, yaw: float) -> void:
	character = p_character
	routine = routine_of(id)
	rng.seed = id.hash()
	for clip: String in LOOPED:
		character.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	character.skeleton.add_child(self)
	for bone: String in ["root", "pelvis", "spine_01", "spine_03", "neck_01", "Head", "upperarm_l", "lowerarm_l", "hand_l",
			"upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "thigh_r", "foot_l", "foot_r"]:
		var index := character.skeleton.find_bone(bone)
		_bone[bone] = index
		var parent := character.skeleton.get_bone_parent(index)
		var rest := Basis.IDENTITY if parent < 0 else character.skeleton.get_bone_global_rest(parent).basis.orthonormalized()
		# En reposo y no en la pose animada: para retoques de pocos grados basta y no recalcula el esqueleto.
		var into := rest.inverse()
		_axis[index] = [into * Vector3.RIGHT, into * Vector3.UP, into * Vector3.BACK]
	var spot: Array = routine.get("offset", [0.0, 0.0])
	offset = Vector3(spot[0], 0.0, spot[1])
	_home_yaw = deg_to_rad(float(routine["yaw"])) if routine.has("yaw") else yaw
	character.rotation.y = _home_yaw
	character.scale *= rng.randf_range(0.96, 1.04)
	_shift = rng.randf_range(0.025, 0.06) * (1.0 if rng.randf() < 0.5 else -1.0)
	_hip = -_shift * rng.randf_range(0.9, 1.7)
	_shoulder = rng.randf_range(-0.07, 0.07)
	_head = Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.08, 0.1))
	_spread = rng.randf_range(-0.04, 0.16)
	_hunch = float(routine.get("hunch", rng.randf_range(-0.05, 0.07)))
	_width = rng.randf_range(-0.07, 0.03)
	_toe = rng.randf_range(-0.05, 0.2)
	_breath = rng.randf_range(0.015, 0.035)
	_breath_rate = rng.randf_range(1.4, 2.4)
	_anim_rate = rng.randf_range(0.9, 1.18)
	_scan = float(routine.get("scan", rng.randf_range(0.15, 0.4)))
	_time = rng.randf_range(0.0, 60.0)
	_attach = BoneAttachment3D.new()
	_attach.bone_name = "root"
	character.skeleton.add_child(_attach)
	var acts: Array = [routine["main"]] + routine.get("gestures", [])
	if routine.has("rest"):
		acts.append(routine["rest"])
	for entry: Dictionary in acts:
		_make_prop(String(entry.get("prop", "")))
	_make_prop(String(routine.get("carry", "")))
	_start(routine["main"], 0.0)
	# Cada uno entra en un punto distinto de su rutina y de su ciclo.
	_left *= rng.randf()
	_pose_w = 1.0
	_upright = 0.0 if _clip in GROUNDED else 1.0
	character.player.seek(rng.randf() * character.length_of(_clip), true)


func _make_prop(prop: String) -> void:
	if prop.is_empty() or _props.has(prop):
		return
	var mesh := MeshInstance3D.new()
	mesh.name = prop
	mesh.mesh = Props.mesh(prop)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visible = false
	_attach.add_child(mesh)
	_props[prop] = mesh


func _start(entry: Dictionary, blend := BLEND) -> void:
	act = entry
	_speed = float(entry.get("speed", 1.0)) * _anim_rate
	_play(String(entry.get("clip", "ual1/Idle")), blend, _speed)
	_set_pose(String(entry.get("pose", "")))
	var span: Array = entry.get("time", [])
	if span.is_empty():
		_left = character.length_of(_clip) / _speed - BLEND
	else:
		_left = rng.randf_range(span[0], span[1])
	var held := String(entry.get("prop", ""))
	for prop: String in _props:
		(_props[prop] as MeshInstance3D).visible = prop == held or prop == String(routine.get("carry", ""))


func _play(clip: String, blend: float, speed: float) -> void:
	if clip == _clip and clip in LOOPED:
		character.set_speed(speed)
		return
	_clip = clip
	character.play(clip, blend, speed)


func _set_pose(pose: String) -> void:
	if pose == _pose:
		return
	_old_pose = _pose
	_pose = pose
	_pose_w = 0.0


## Alterna el acto principal con los gestos, sin repetir el último.
func _next() -> void:
	var gestures: Array = routine.get("gestures", [])
	if act != routine["main"] or gestures.is_empty():
		_start(routine["main"])
		return
	var pick := rng.randi() % gestures.size()
	if pick == _last_gesture:
		pick = (pick + 1) % gestures.size()
	_last_gesture = pick
	_start(gestures[pick])


## `walk` es [x, y, dir x, dir y, velocidad en px/s, charla] del servidor, o [] si no pasea.
func update(delta: float, walk: Array, talking: bool, hero: Vector3) -> void:
	_time += delta
	_cool = maxf(0.0, _cool - delta)
	_greet = maxf(0.0, _greet - delta)
	_pose_w = minf(1.0, _pose_w + delta / BLEND)
	_upright = move_toward(_upright, 0.0 if _clip in GROUNDED or _walking else 1.0, delta / BLEND)
	var to_hero := hero - character.position
	var away := Vector2(to_hero.x, to_hero.z).length()
	var seated := _clip in SEATED
	var speed := 0.0 if walk.is_empty() else float(walk[4]) / 40.0
	var chat := walk.size() > 5
	var want := _home_yaw
	_walking = speed > 0.12
	if _walking:
		_rest = 0.0
		_chat = false
		_talking = false
		var gait := String(routine.get("walk", "ual1/Walk"))
		if _clip != gait:
			_clip = gait
			character.play(gait, 0.25, 1.0)
			_set_pose(String(routine.get("walk_pose", "")))
			var carried := String(routine.get("carry", ""))
			for prop: String in _props:
				(_props[prop] as MeshInstance3D).visible = prop == carried
			act = {}
		character.set_speed(speed / (float(NATURAL[gait]) * character.scale.x))
		want = atan2(float(walk[2]), float(walk[3]))
	else:
		var talk := talking or chat
		if talk != _talking or (chat != _chat):
			_talking = talk
			_chat = chat
			if talk:
				_start(routine.get("talk", {"clip": "ual1/Sitting_Talking" if seated else "ual1/Idle_Talking", "time": [3.0, 5.0]}))
			else:
				_start(routine["main"])
		if act.is_empty():  # acaba de pararse
			_start(routine.get("rest", routine["main"]))
		if not walk.is_empty():
			_rest += delta
			want = atan2(float(walk[2]), float(walk[3]))
			# Antes de volver se dan la vuelta, andando en el sitio.
			if not chat and _rest > 1.1:
				want += PI
		if talking and not seated:
			want = atan2(to_hero.x, to_hero.z)
		_left -= delta
		if _left <= 0.0:
			if _talking:
				# Turnos: hablar, escuchar asintiendo.
				var talk_clip := "ual1/Sitting_Talking" if seated else "ual1/Idle_Talking"
				var idle_clip := "ual1/Sitting_Idle" if seated else "ual1/Idle"
				_start({"clip": idle_clip if _clip == talk_clip else talk_clip, "time": [1.2, 3.2]})
			else:
				_next()
	_turn(delta, want, seated)
	_watch(delta, to_hero, away, talking)


func _turn(delta: float, want: float, seated: bool) -> void:
	if seated:
		return
	var diff := angle_difference(character.rotation.y, want)
	character.rotation.y += clampf(diff * 7.0, -4.2, 4.2) * delta
	if _walking:
		_turning = false
		return
	# Girar parado mueve los pies.
	if not _turning and absf(diff) > 0.55 and not _clip in GROUNDED:
		_turning = true
		_clip = "ual1/Walk"
		character.play(_clip, 0.2, 0.9)
	elif _turning and absf(diff) < 0.15:
		_turning = false
		if not act.is_empty():
			_play(String(act.get("clip", "ual1/Idle")), 0.25, _speed)


func _watch(delta: float, to_hero: Vector3, away: float, talking: bool) -> void:
	var goal := Vector2(sin(_time * 0.37) * sin(_time * 0.13 + 2.0), sin(_time * 0.23) * 0.2) * _scan * 2.0 + _head
	var near := away < NOTICE
	var rel := angle_difference(character.rotation.y, atan2(to_hero.x, to_hero.z))
	if (near and absf(rel) < 2.2) or talking:
		goal = Vector2(clampf(rel, -1.25, 1.25), clampf((0.9 - 1.6 * character.scale.x) / maxf(away, 0.8), -0.35, 0.1))
		if near and not _near and _cool <= 0.0 and rng.randf() < float(routine.get("greet", 0.4)):
			_cool = 25.0
			_greet = 1.8
			var free := not _walking and not act.has("prop") and not act.has("pose") and not _clip in GROUNDED
			_greet_kind = "wave" if free and rng.randf() < 0.65 else "nod"
	_near = near
	_look = _look.lerp(goal, 1.0 - exp(-5.0 * delta))


# ---------------------------------------------------------------- huesos

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or character == null:
		return
	var breath := sin(_time * _breath_rate)
	var stand := _upright
	if stand > 0.01:
		var shift := _shift * stand
		var hip := _hip * stand
		var pelvis: int = _bone["pelvis"]
		var axes: Array = _axis[pelvis]
		var local: Vector3 = axes[0] * shift - axes[1] * (absf(shift) * 0.12)
		skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_pose_position(pelvis) + local)
		_roll(skeleton, pelvis, Z, hip)
		# Las piernas deshacen lo de la cadera para que los pies no se muevan del sitio.
		for side in 2:
			var sign := 1.0 if side == 0 else -1.0
			var thigh: int = _bone["thigh_l" if side == 0 else "thigh_r"]
			var lean := -shift / 0.82 - hip + _width * sign * stand
			_roll(skeleton, thigh, Z, lean)
			_roll(skeleton, thigh, Y, _toe * sign * stand)
			_roll(skeleton, _bone["foot_l" if side == 0 else "foot_r"], Z, -(lean + hip))
	_bend = 0.0
	_twist = 0.0
	_nod = 0.0
	var arms_old := _old_pose if _pose_w < 1.0 else ""
	if not arms_old.is_empty():
		_arms(skeleton, arms_old, 1.0 - _pose_w)
	var bend := _bend * (1.0 - _pose_w)
	var twist := _twist * (1.0 - _pose_w)
	var nod := _nod * (1.0 - _pose_w)
	_bend = 0.0
	_twist = 0.0
	_nod = 0.0
	if not _pose.is_empty():
		_pose_angles(_pose)
		bend += _bend * _pose_w
		twist += _twist * _pose_w
		nod += _nod * _pose_w
	var spine: int = _bone["spine_01"]
	_roll(skeleton, spine, Z, -_hip * stand * 0.7)
	_roll(skeleton, spine, X, _hunch + bend + breath * _breath)
	var chest: int = _bone["spine_03"]
	_roll(skeleton, chest, Y, twist + _look.x * 0.18)
	_roll(skeleton, chest, Z, _shoulder * (0.4 + 0.6 * stand))
	_roll(skeleton, chest, X, breath * _breath * 0.6)
	if not _pose.is_empty():
		_arms(skeleton, _pose, _pose_w)
	else:
		# Brazos algo separados o pegados, y suben un poco al respirar.
		var spread := _spread + breath * _breath * 0.8
		_roll(skeleton, _bone["upperarm_l"], Z, spread)
		_roll(skeleton, _bone["upperarm_r"], Z, -spread)
	if _greet > 0.0:
		var w := smoothstep(0.0, 0.3, _greet) * smoothstep(0.0, 0.3, 1.8 - _greet)
		if _greet_kind == "wave":
			_aim(skeleton, "upperarm_r", "lowerarm_r", Vector3(-0.85, 0.05, 0.25), w)
			_aim(skeleton, "lowerarm_r", "hand_r", Vector3(-0.15 + sin(_greet * 13.0) * 0.45, 1.0, 0.15), w)
		else:
			nod += maxf(0.0, sin(_greet * 7.0)) * 0.28 * w
	var neck: int = _bone["neck_01"]
	var head: int = _bone["Head"]
	_roll(skeleton, neck, Y, _look.x * 0.35)
	_roll(skeleton, neck, X, (_look.y + nod) * 0.4)
	_roll(skeleton, head, Y, _look.x * 0.45)
	_roll(skeleton, head, X, (_look.y + nod) * 0.6 - _hunch * 0.5)
	_roll(skeleton, head, Z, _shoulder * -0.6)
	_place_props(skeleton)


## Gira un hueso alrededor de un eje del modelo (+Z delante, +X su izquierda), encima de la animación.
func _roll(skeleton: Skeleton3D, bone: int, axis: int, angle: float) -> void:
	if absf(angle) < 0.002:
		return
	skeleton.set_bone_pose_rotation(bone, Quaternion(_axis[bone][axis], angle) * skeleton.get_bone_pose_rotation(bone))


## Apunta `bone` para que su hijo quede en la dirección `toward`, con peso `w`.
func _aim(skeleton: Skeleton3D, bone: String, child: String, toward: Vector3, w: float) -> void:
	if toward == Vector3.ZERO or w <= 0.001:
		return
	var index: int = _bone[bone]
	var pose := skeleton.get_bone_global_pose(index)
	var from := (skeleton.get_bone_global_pose(_bone[child]).origin - pose.origin).normalized()
	var turn := Quaternion.IDENTITY.slerp(Quaternion(from, toward.normalized()), w)
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(index)).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(index, (parent.inverse() * Basis(turn) * pose.basis.orthonormalized()).get_rotation_quaternion())


func _arms(skeleton: Skeleton3D, pose: String, w: float) -> void:
	_pose_angles(pose)
	_aim(skeleton, "upperarm_r", "lowerarm_r", _ur, w)
	_aim(skeleton, "lowerarm_r", "hand_r", _fr, w)
	_aim(skeleton, "upperarm_l", "lowerarm_l", _ul, w)
	_aim(skeleton, "lowerarm_l", "hand_l", _fl, w)


## Direcciones de brazo y antebrazo de cada gesto propio (ZERO = lo que diga la animación), más la
## inclinación del torso, su giro y el cabeceo. Lado derecho = -X.
func _pose_angles(pose: String) -> void:
	_ur = Vector3.ZERO
	_fr = Vector3.ZERO
	_ul = Vector3.ZERO
	_fl = Vector3.ZERO
	var t := _time * _anim_rate
	match pose:
		"hammer":  # sube despacio, cae de golpe y rebota
			var beat := fposmod(t * 1.25, 1.0)
			var up := smoothstep(0.0, 0.7, beat) if beat < 0.7 else 1.0 - smoothstep(0.7, 0.82, beat)
			_ur = Vector3(-0.35, -0.8, 0.45).lerp(Vector3(-0.55, 0.15, 0.3), up)
			_fr = Vector3(0.15, -0.35, 0.95).lerp(Vector3(0.05, 1.0, 0.1), up)
			_ul = Vector3(0.2, -0.85, 0.5)
			_fl = Vector3(-0.35, -0.3, 0.9)
			_bend = 0.3 - up * 0.16
			_twist = -0.18 * up
			_nod = 0.3
		"sweep":
			var s := sin(t * 3.1)
			_ur = Vector3(-0.2, -0.75, 0.45)
			_fr = Vector3(0.65, -0.1, 0.7)
			_ul = Vector3(0.1, -0.95, 0.3)
			_fl = Vector3(-0.55, -0.55, 0.65)
			_bend = 0.22
			_twist = s * 0.3
			_nod = 0.2
		"strum":
			_ul = Vector3(0.55, -0.75, 0.3)
			_fl = Vector3(0.05, 0.25, 0.95)
			_ur = Vector3(-0.35, -0.9, 0.15)
			_fr = Vector3(0.75, -0.12 + sin(t * 9.0) * 0.32, 0.6)
			_nod = 0.08 + sin(t * 4.5) * 0.14
			_twist = sin(t * 2.25) * 0.26
			_bend = sin(t * 4.5) * 0.05
		"polish":  # jarra en la izquierda, la derecha frota
			_ul = Vector3(0.25, -0.9, 0.35)
			_fl = Vector3(-0.45, 0.2, 0.85)
			_ur = Vector3(-0.25, -0.9, 0.35)
			_fr = Vector3(0.65 + cos(t * 7.0) * 0.14, 0.28 + sin(t * 7.0) * 0.14, 0.7)
			_nod = 0.25
		"drink":
			var sip := smoothstep(0.0, 1.0, sin(t * 2.0) * 1.6 + 0.4)
			_ur = Vector3(-0.3, -0.85, 0.45).lerp(Vector3(-0.45, -0.35, 0.8), sip)
			_fr = Vector3(0.2, 0.1, 1.0).lerp(Vector3(0.55, 0.8, -0.05), sip)
			_nod = -0.22 * sip
			_bend = -0.08 * sip
		"carry":
			_ur = Vector3(-0.2, -1.0, 0.1)
			_fr = Vector3(0.12, 0.0, 1.0)
			_ul = Vector3(0.2, -1.0, 0.1)
			_fl = Vector3(-0.12, 0.0, 1.0)
		"read":
			_ur = Vector3(-0.28, -0.85, 0.42)
			_fr = Vector3(0.28, 0.45, 0.85)
			_ul = Vector3(0.28, -0.85, 0.42)
			_fl = Vector3(-0.28, 0.45, 0.85)
			_nod = 0.3 + sin(t * 0.7) * 0.12
		"hips":
			_ur = Vector3(-0.75, -0.65, -0.18)
			_fr = Vector3(0.65, -0.65, 0.2)
			_ul = Vector3(0.75, -0.65, -0.18)
			_fl = Vector3(-0.65, -0.65, 0.2)
			_bend = -0.05
			_twist = sin(t * 0.8) * 0.12
		"back":  # manos a la espalda
			_ur = Vector3(-0.22, -0.95, -0.28)
			_fr = Vector3(0.75, -0.55, -0.4)
			_ul = Vector3(0.22, -0.95, -0.28)
			_fl = Vector3(-0.75, -0.55, -0.4)
			_bend = -0.04 + sin(t * 1.1) * 0.03
		"beckon":  # llama con el brazo en alto
			var s := sin(t * 7.0)
			_ur = Vector3(-0.7, 0.0, 0.6)
			_fr = Vector3(0.0, 0.75 + s * 0.35, 0.5 - s * 0.45)
			_ul = Vector3(0.75, -0.65, -0.18)
			_fl = Vector3(-0.65, -0.65, 0.2)
			_bend = 0.06
		"point":
			_ur = Vector3(-0.4, -0.05, 0.9)
			_fr = Vector3(-0.15, 0.08 + sin(t * 2.0) * 0.08, 1.0)
			_twist = sin(t * 0.9) * 0.15
		"lookout":  # mano de visera
			_ur = Vector3(-0.75, 0.15, 0.6)
			_fr = Vector3(0.75, 0.6, 0.0)
			_twist = sin(t * 0.55) * 0.5
			_nod = -0.08
		"ribs":
			_ul = Vector3(0.22, -1.0, 0.12)
			_fl = Vector3(-0.9, 0.05, 0.45)
			_ur = Vector3(-0.15, -1.0, 0.15)
			_fr = Vector3(0.55, -0.35, 0.65)
			_bend = 0.22 + sin(t * 2.6) * 0.04
			_nod = 0.18
		"spear":  # lanza plantada en la izquierda
			_ul = Vector3(0.55, -0.8, 0.2)
			_fl = Vector3(0.1, 0.1, 1.0)
		"staff":
			_ur = Vector3(-0.45, -0.85, 0.25)
			_fr = Vector3(0.0, 0.1, 1.0)
		"rest_on":  # las dos manos sobre el puño de algo plantado delante
			_ur = Vector3(-0.2, -0.85, 0.45)
			_fr = Vector3(0.6, -0.12, 0.75)
			_ul = Vector3(0.2, -0.85, 0.45)
			_fl = Vector3(-0.6, -0.12, 0.75)
		"sky":  # abre los brazos al cielo
			var s := sin(t * 1.5)
			_ur = Vector3(-0.85, 0.3 + s * 0.2, 0.2)
			_fr = Vector3(-0.35, 0.95, 0.25 + s * 0.2)
			_ul = Vector3(0.85, 0.3 - s * 0.2, 0.2)
			_fl = Vector3(0.35, 0.95, 0.25 - s * 0.2)
			_nod = -0.3
			_bend = -0.1
		"stretch":
			var s := smoothstep(-0.2, 0.7, sin(t * 1.7))
			_ur = Vector3(-0.6, 0.2 + s * 0.7, 0.0)
			_fr = Vector3(0.2, 1.0, -0.2 * s)
			_ul = Vector3(0.6, 0.2 + s * 0.7, 0.0)
			_fl = Vector3(-0.2, 1.0, -0.2 * s)
			_bend = -0.14 * s
			_nod = -0.2 * s
		"scratch":
			_ur = Vector3(-0.8, 0.1, 0.35)
			_fr = Vector3(0.75, 0.7 + sin(t * 11.0) * 0.08, -0.25)
			_nod = 0.15


func _place_props(skeleton: Skeleton3D) -> void:
	var base := Transform3D.IDENTITY
	var based := false
	for prop: String in _props:
		var mesh: MeshInstance3D = _props[prop]
		if not mesh.visible:
			continue
		if not based:
			based = true
			base = skeleton.get_bone_global_pose(_bone["root"]).affine_inverse()
		var right := _fist(skeleton, "lowerarm_r", "hand_r")
		var left := _fist(skeleton, "lowerarm_l", "hand_l")
		var at := Transform3D.IDENTITY
		match prop:
			"hammer":
				var fore := (right - skeleton.get_bone_global_pose(_bone["lowerarm_r"]).origin).normalized()
				at = Transform3D(_upward(fore.cross(Vector3.RIGHT)), right)
			"mug":
				var drinking := _pose != "polish"
				var hold := right if drinking else left
				var tip := smoothstep(1.2, 1.45, hold.y) * -0.9
				at = Transform3D(Basis(Vector3.RIGHT, tip), hold + Vector3(0, -0.02, 0.03))
			"broom":
				var ground := left + (left - right) * ((left.y - 0.04) / maxf(right.y - left.y, 0.08))
				ground.y = 0.04
				var along := right - ground
				at = Transform3D(_upward(along) * Basis.from_scale(Vector3(1, maxf(along.length() + 0.14, 0.9) / 1.36, 1)), ground)
			"basket":
				at = Transform3D(Basis.IDENTITY, right + Vector3(-0.06, -0.02, 0))
			"lute":
				var chest := skeleton.get_bone_global_pose(_bone["spine_03"]).origin
				at = Transform3D(Basis(Vector3.UP, -0.35) * Basis(Vector3.BACK, 0.62), chest + Vector3(-0.12, -0.24, 0.22))
			"spear":
				at = Transform3D(Basis.IDENTITY, Vector3(left.x + 0.02, 0.0, left.z))
			"staff":
				var hold := (right + left) * 0.5 if _pose == "rest_on" else right
				var tall := clampf(hold.y / 1.55, 0.6, 1.0) if _pose == "rest_on" else 1.0
				at = Transform3D(Basis.from_scale(Vector3(1, tall, 1)), Vector3(hold.x, 0.0, hold.z + 0.02))
			"shield":
				var elbow := skeleton.get_bone_global_pose(_bone["lowerarm_l"]).origin
				at = Transform3D(Basis(Vector3.UP, 0.25), elbow.lerp(left, 0.55) + Vector3(0.03, 0.0, 0.1))
			"crate":
				at = Transform3D(Basis.IDENTITY, (right + left) * 0.5 + Vector3(0, 0.08, 0.06))
			"map":
				at = Transform3D(Basis(Vector3.RIGHT, -0.7), (right + left) * 0.5 + Vector3(0, 0.07, 0.02))
		mesh.transform = base * at


func _fist(skeleton: Skeleton3D, forearm: String, hand: String) -> Vector3:
	var wrist := skeleton.get_bone_global_pose(_bone[hand]).origin
	return wrist + (wrist - skeleton.get_bone_global_pose(_bone[forearm]).origin).normalized() * 0.08


## Base cuyo eje +Y apunta a `up`.
func _upward(up: Vector3) -> Basis:
	var y := up.normalized()
	var x := y.cross(Vector3.BACK).normalized() if absf(y.z) < 0.99 else Vector3.RIGHT
	return Basis(x, y, x.cross(y))
