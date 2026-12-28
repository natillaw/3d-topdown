extends RefCounted
## Convierte poses descritas en lenguaje de animador (cadera, pecho, pies plantados, dirección de la mano y de
## la hoja) en rotaciones de hueso, con cinemática inversa exacta sobre el esqueleto de cada sexo.
##
## Ejes del personaje: +Z al frente, +X su izquierda. Ángulos en grados; azimut 0 = al frente, + = izquierda.
## Canales (todos interpolados por separado, así la cadera puede adelantarse al pecho y este al brazo):
##   root  [x, z]                    avance del personaje en el mundo; se resta al hornear y sale en los metadatos
##   hip   [x, y, z]                 desplazamiento de la cadera desde el reposo, relativo a root
##   hipr, chest, head [cabeceo +adelante, giro +izquierda, balanceo +hacia su derecha]
##   fl, fr [x, z, giro, talón, altura]  posición de la almohadilla del pie en el mundo; talón + levanta el talón,
##                                   - levanta la punta. Entre dos apoyos el pie se eleva solo.
##   hr, hl [azimut, elevación, alcance 0-1]   muñeca vista desde el hombro, girando con el pecho
##   br, bl [azimut, elevación]      hacia dónde apunta la hoja; elevación > 90 = por detrás de la cabeza
##   er, el [grados]                 giro extra del codo alrededor de la línea hombro-muñeca (+ = codo hacia arriba)
##   two   [0-1]                     mano izquierda sobre la espada, en el punto `along`; manda sobre hl
##   along [m]                       punto del eje de la espada donde va esa mano (-0.20 = junto al pomo de la espada larga)
##   fist  [0-1]                     puño izquierdo cerrado

const LONG_TIP := 1.02   # punta de longsword.glb, el arma del guerrero base
const SHORT_TIP := 0.82  # y de sword.glb, la de las evoluciones
const ROLL_MAX := deg_to_rad(105.0)   # giro máximo del antebrazo a cada lado
const ROLL_STEP := deg_to_rad(22.0)   # y por fotograma
const WRIST_MAX := deg_to_rad(55.0)   # flexión lateral máxima de la muñeca; más allá, la hoja no llega a donde se pide
const DEFAULTS := {
	"root": [0.0, 0.0], "hip": [0.0, 0.0, 0.0], "hipr": [0.0, 0.0, 0.0], "chest": [0.0, 0.0, 0.0],
	"head": [0.0, 0.0, 0.0], "fl": [0.13, 0.05, 8.0, 0.0, 0.0], "fr": [-0.13, 0.05, -8.0, 0.0, 0.0],
	"hr": [-40.0, -50.0, 0.7], "hl": [40.0, -50.0, 0.7], "br": [0.0, 30.0], "bl": [0.0, 30.0],
	"er": [0.0], "el": [0.0], "two": [0.0], "along": [-0.20], "fist": [0.0],
}

var skeleton: Skeleton3D
var rest: Array[Transform3D] = []    # reposo global
var local: Array[Transform3D] = []   # reposo local
var global: Array[Transform3D] = []  # pose global del último solve()
var pose: Array[Quaternion] = []     # pose local del último solve()
var grip := {}                       # lado -> Transform3D del arma en el hueso de la mano
var fingers := {}                    # hueso -> [mano suelta, puño cerrado]
var leg_scale := 1.0
var tip := LONG_TIP                  # largo del arma del clip
var empty_wrist := WRIST_MAX         # cuánto dobla la muñeca de una mano vacía para orientar el pulgar
var stats := {}                      # diagnóstico acumulado del clip
var elbow_step := 0.0                # tope de giro del codo por fotograma (rad); 0 = sin tope

var _id := {}
var _held := Vector3.UP  # hoja que agarra la segunda mano
var _both := 0.0         # cuánto se agarra a dos manos en este fotograma
var _miss := 0.0         # distancia de esa mano al mango
var _excess := 0.0       # lo que le falta al último brazo para llegar
var _frozen := false  # el primer fotograma de un clip enlazado conserva el giro tal cual
var _roll := {}  # lado -> giro del antebrazo en el fotograma anterior; vaciar al empezar un clip
var _poles := {}  # lado -> hacia dónde salía el codo en el fotograma anterior


## Empieza un clip. `rolls` = giros de antebrazo con los que acaba el clip anterior, para que enlacen sin tirón.
func restart(rolls := {}) -> void:
	_roll = rolls.duplicate()
	_frozen = not rolls.is_empty()
	stats = {}
	_poles = {}


func rolls() -> Dictionary:
	return _roll.duplicate()


func setup(character: LowpolyCharacter) -> void:
	skeleton = character.skeleton
	for i in skeleton.get_bone_count():
		_id[skeleton.get_bone_name(i)] = i
		rest.append(skeleton.get_bone_global_rest(i))
		local.append(skeleton.get_bone_rest(i))
		global.append(rest[i])
		pose.append(local[i].basis.get_rotation_quaternion())
	leg_scale = rest[_id["pelvis"]].origin.y / 0.949
	for side: String in ["r", "l"]:
		var probe := Node3D.new()
		var attach := character.attach_to_hand(probe, side)
		grip[side] = probe.transform
		attach.free()
	var idle := character.player.get_animation("ual1/Sword_Idle")
	for i in idle.get_track_count():
		var bone := String(idle.track_get_path(i)).get_slice(":", 1)
		if bone.get_slice("_", 0) not in ["index", "middle", "ring", "pinky", "thumb"] \
				or idle.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var q := idle.rotation_track_interpolate(i, 0.0)
		if bone.ends_with("_r"):  # el puño izquierdo es el derecho en espejo
			var twin := bone.trim_suffix("_r") + "_l"
			fingers[bone] = [q, q]
			fingers[twin] = [(fingers.get(twin, [q]) as Array)[0], Quaternion(q.x, -q.y, -q.z, q.w)]
		elif fingers.has(bone):
			fingers[bone][0] = q
		else:
			fingers[bone] = [q, q]


## Interpolación cúbica monótona (sin rebotes que no se hayan puesto a mano) de un canal en el tiempo `t`.
## `keys` = [[tiempo, [valores]], ...] en orden.
static func sample(keys: Array, t: float, loop: bool) -> Array:
	if t <= keys[0][0]:
		return keys[0][1]
	if t >= keys[-1][0]:
		return keys[-1][1]
	var i := 0
	while t > keys[i + 1][0]:
		i += 1
	var h: float = keys[i + 1][0] - keys[i][0]
	var u: float = (t - keys[i][0]) / h
	var out := []
	for c in (keys[i][1] as Array).size():
		out.append(hermite(keys[i][1][c], _tangent(keys, i, c, loop) * h, keys[i + 1][1][c], _tangent(keys, i + 1, c, loop) * h, u))
	return out


static func hermite(a: float, m0: float, b: float, m1: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return (2 * u3 - 3 * u2 + 1) * a + (u3 - 2 * u2 + u) * m0 + (3 * u2 - 2 * u3) * b + (u3 - u2) * m1


static func _tangent(keys: Array, i: int, c: int, loop: bool) -> float:
	var n := keys.size()
	if not loop and (i == 0 or i == n - 1):
		return 0.0
	var prev := i if i > 0 else n - 1
	var next := i if i < n - 1 else 0
	var h0: float = keys[prev][0] - keys[prev - 1][0]
	var h1: float = keys[next + 1][0] - keys[next][0]
	var before: float = (keys[prev][1][c] - keys[prev - 1][1][c]) / h0
	var after: float = (keys[next + 1][1][c] - keys[next][1][c]) / h1
	if before * after <= 0.0:
		return 0.0
	var w0 := 2.0 * h1 + h0
	var w1 := h1 + 2.0 * h0
	return (w0 + w1) / (w0 / before + w1 / after)


## Canales de un clip en el tiempo `t`.
func channels(clip: Dictionary, t: float) -> Dictionary:
	var out := {}
	var tracks: Dictionary = clip["tracks"]
	for id: String in DEFAULTS:
		out[id] = sample(tracks[id], t, clip.get("loop", false)) if tracks.has(id) else DEFAULTS[id]
	out["free_l"] = not tracks.has("bl")
	for id: String in ["fl", "fr"]:  # paso: el pie que cambia de apoyo se levanta
		var keys: Array = tracks.get(id, [])
		for i in keys.size() - 1:
			var a: Array = keys[i][1]
			var b: Array = keys[i + 1][1]
			if t > keys[i][0] and t < keys[i + 1][0] and a[4] == 0.0 and b[4] == 0.0:
				var gap := Vector2(b[0] - a[0], b[1] - a[1]).length()
				if gap > 0.05:
					out[id][4] = minf(0.12, gap * 0.28) * sin(PI * (t - keys[i][0]) / (keys[i + 1][0] - keys[i][0]))
	return out


static func turn(r: Array) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(r[1])) * Basis(Vector3.RIGHT, deg_to_rad(r[0])) * Basis(Vector3.BACK, deg_to_rad(r[2]))


static func aim(yaw: float, az: float, el: float) -> Vector3:
	var a := deg_to_rad(az + yaw)
	var e := deg_to_rad(el)
	return Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e))


func solve(c: Dictionary, t := 0.0) -> void:
	for i in rest.size():
		pose[i] = local[i].basis.get_rotation_quaternion()
	var root := Vector3(c["root"][0], 0, c["root"][1])
	var hips := turn(c["hipr"])
	var chest := turn(c["chest"])
	var pelvis := rest[_id["pelvis"]]
	_place("pelvis", hips * pelvis.basis, pelvis.origin + Vector3(c["hip"][0], c["hip"][1], c["hip"][2]) * leg_scale)
	var hq := hips.get_rotation_quaternion()
	var cq := chest.get_rotation_quaternion()
	_orient("spine_01", Basis(hq.slerp(cq, 0.35)))
	_orient("spine_02", Basis(hq.slerp(cq, 0.7)))
	_orient("spine_03", chest)
	var look := turn(c["head"]).get_rotation_quaternion()
	_orient("neck_01", Basis(cq.slerp(look, 0.45)))
	_orient("Head", Basis(look))
	for side: String in ["l", "r"]:
		_leg(side, c["f" + side], c["hipr"][1], root, t)
	var yaw: float = c["chest"][1]
	var two: float = c["two"][0]
	var blade_l := Vector3.ZERO if c["free_l"] else aim(yaw, c["bl"][0], c["bl"][1])
	_both = two
	var rolls_before := _roll.duplicate()
	var stats_before := stats.duplicate()
	var right := Vector3.ZERO  # correcciones de cada muñeca para que las dos manos estén de verdad en el mango
	var left := Vector3.ZERO
	for attempt in (24 if two > 0.0 else 1):
		_roll = rolls_before.duplicate()
		stats = stats_before.duplicate()
		_arm("r", c["hr"], c["er"][0], yaw, chest, aim(yaw, c["br"][0], c["br"][1]), Vector3.INF, 0.0, t, right)
		var held := weapon("r")
		var twin: Transform3D = grip["l"]
		var spot := held * Vector3(0, c["along"][0], 0)
		_held = held.basis.y
		_arm("l", c["hl"], c["el"][0], yaw, chest, blade_l, spot - held.basis * (twin.basis.inverse() * twin.origin), two, t, left)
		var miss := spot - weapon("l").origin
		if two < 1.0:
			break
		_miss = miss.length()
		if _miss < 0.003:
			break
		if _excess > 0.0:  # la izquierda no llega: la derecha acerca el arma
			right += (at("upperarm_l") - spot).normalized() * minf(_excess, 0.12)
		else:
			left += miss * 0.75
	if two >= 1.0:
		_note("mano_izq_cm", _miss * 100.0, t)
	var fist: float = maxf(c["fist"][0], two)
	for bone: String in fingers:
		pose[_id[bone]] = (fingers[bone][0] as Quaternion).slerp(fingers[bone][1], fist)
	_finish()


func _place(bone: String, basis: Basis, origin: Vector3) -> void:
	global[_id[bone]] = Transform3D(basis.orthonormalized(), origin)


## Gira un hueso respecto a su orientación de reposo en el mundo; la posición sale de su padre.
func _orient(bone: String, rotation: Basis) -> void:
	var i: int = _id[bone]
	_place(bone, rotation * rest[i].basis, _joint(i))


func _joint(i: int) -> Vector3:
	return global[skeleton.get_bone_parent(i)] * local[i].origin


## Base con Y a lo largo del hueso y Z lo más cerca posible de `z`.
static func _along(y: Vector3, z: Vector3) -> Basis:
	var side := y.cross(z)
	if side.length_squared() < 0.000001:
		side = y.cross(Vector3(0.3, 0.5, 0.8))
	side = side.normalized()
	return Basis(side, y, side.cross(y))


func _leg(side: String, foot: Array, hip_yaw: float, root: Vector3, t: float) -> void:
	var out := 1.0 if side == "l" else -1.0
	var thigh: int = _id["thigh_" + side]
	var calf: int = _id["calf_" + side]
	var ankle: int = _id["foot_" + side]
	var ball: int = _id["ball_" + side]
	var hip := _joint(thigh)
	var upper := local[calf].origin.length()
	var lower := local[ankle].origin.length()
	var yaw := Basis(Vector3.UP, deg_to_rad(foot[2]))
	var pad: Vector3 = Vector3(foot[0], 0, foot[1]) * leg_scale - root + Vector3.UP * (rest[ball].origin.y + foot[4])
	var from_ball := rest[ankle].origin - rest[ball].origin
	var heel := Vector3(0, 0, from_ball.z - 0.05)
	var pitch: float = foot[3]
	var target := Vector3.ZERO
	var tilt := Basis.IDENTITY
	for attempt in 40:
		tilt = yaw * Basis(Vector3.RIGHT, deg_to_rad(pitch))
		target = pad + tilt * from_ball
		if pitch < 0.0:  # punta arriba: pivota en el talón
			target = pad + yaw * heel + tilt * (from_ball - heel)
		if hip.distance_to(target) <= (upper + lower) * 0.995 or pitch > 70.0:
			break
		pitch = maxf(pitch, 0.0) + 2.0  # la pierna no llega: levanta el talón antes que despegar el pie
	var span := hip.distance_to(target)
	if span > (upper + lower) * 0.998:
		_note("pierna_corta", span / (upper + lower), t)
		span = (upper + lower) * 0.998
	var line := (target - hip).normalized()
	var pole := yaw * Vector3(0.05 * out, 0, 1) * 0.6 + Basis(Vector3.UP, deg_to_rad(hip_yaw)) * Vector3(0.15 * out, 0, 1) * 0.4
	pole += Vector3.UP * 0.6 * clampf(line.y + 1.0, 0.0, 1.0)
	pole = (pole - line * pole.dot(line)).normalized()
	var bend := acos(clampf((upper * upper + span * span - lower * lower) / (2.0 * upper * span), -1.0, 1.0))
	var thigh_dir := line * cos(bend) + pole * sin(bend)
	global[thigh] = Transform3D(_along(thigh_dir, -pole), hip)
	var knee := hip + thigh_dir * upper
	global[calf] = Transform3D(_along((hip + line * span - knee).normalized(), -pole), knee)
	global[ankle] = Transform3D((tilt * rest[ankle].basis).orthonormalized(), _joint(ankle))
	# Con el talón arriba y el pie apoyado, los dedos siguen planos en el suelo.
	var toe := minf(pitch, 0.0) + maxf(pitch, 0.0) * clampf(foot[4] / 0.08, 0.0, 0.7)
	global[ball] = Transform3D((yaw * Basis(Vector3.RIGHT, deg_to_rad(toe)) * rest[ball].basis).orthonormalized(), _joint(ball))


func _arm(side: String, reach: Array, swivel: float, yaw: float, chest: Basis, blade: Vector3, fixed: Vector3, fix: float, t: float, nudge := Vector3.ZERO) -> void:
	var out := 1.0 if side == "l" else -1.0
	var upper_id: int = _id["upperarm_" + side]
	var lower_id: int = _id["lowerarm_" + side]
	var hand_id: int = _id["hand_" + side]
	var upper := local[lower_id].origin.length()
	var lower := local[hand_id].origin.length()
	var facing := Basis(Vector3.UP, deg_to_rad(yaw))
	var direction := aim(yaw, reach[0], reach[1])
	# El hombro acompaña: sube con el brazo en alto y se adelanta cuando el brazo cruza.
	var inside := chest.inverse() * direction
	var lift := deg_to_rad(clampf(inside.y * 30.0, -6.0, 26.0))
	var forward := deg_to_rad(clampf(inside.z * 14.0 - inside.x * out * 8.0, -16.0, 20.0))
	_orient("clavicle_" + side, chest * Basis(Vector3.BACK, lift * out) * Basis(Vector3.UP, -forward * out))
	var shoulder := _joint(upper_id)
	var target := shoulder + direction * (upper + lower) * clampf(reach[2], 0.2, 0.995)
	if fix > 0.0:
		target = target.lerp(fixed, fix)
	target += nudge
	var span := shoulder.distance_to(target)
	_excess = span - (upper + lower) * 0.998
	if _excess > 0.0:
		span = (upper + lower) * 0.998
	span = maxf(span, absf(upper - lower) + 0.02)
	var line := (target - shoulder).normalized()
	# Codo: abajo y hacia fuera con la mano baja; hacia fuera y al frente con la mano en alto.
	var high := clampf(line.y * 0.9 + 0.25, 0.0, 1.0)
	var across := clampf((facing.inverse() * line).x * -out, 0.0, 1.0)
	var pole := facing * Vector3(out * 0.65, -0.75, -0.5).lerp(Vector3(out, -0.25, 0.35), high) \
			.lerp(Vector3(out * 0.7, -0.55, 0.45), across * 0.7)
	var flat := pole - line * pole.dot(line)
	pole = Basis(line, deg_to_rad(swivel) * -out) * flat.normalized()
	if elbow_step > 0.0:  # con la mano alineada con `pole` el codo no está definido y saltaba de lado a lado
		var last: Vector3 = _poles.get(side, Vector3.ZERO)
		last -= line * last.dot(line)
		if last.length_squared() > 0.000001:
			last = last.normalized()
			var step := elbow_step * clampf(flat.length() * 1.5, 0.15, 1.0)
			pole = Basis(line, clampf(last.signed_angle_to(pole, line), -step, step)) * last
		_poles[side] = pole
	var bend := acos(clampf((upper * upper + span * span - lower * lower) / (2.0 * upper * span), -1.0, 1.0))
	# El codo acompaña un poco al giro del antebrazo que traía del fotograma anterior.
	var roll: float = _roll.get(side, 0.0)
	pole = Basis(line, roll * 0.25) * pole
	var upper_dir := line * cos(bend) + pole * sin(bend)
	global[upper_id] = Transform3D(_along(upper_dir, -pole), shoulder)
	var elbow := shoulder + upper_dir * upper
	var fore := (shoulder + line * span - elbow).normalized()
	var forearm := _along(fore, -pole)
	if elbow_step > 0.0:  # con el codo doblado más de 90° sobre esa línea, lo anterior daba media vuelta
		forearm = Basis(Quaternion(upper_dir, fore)) * global[upper_id].basis
	var empty := blade == Vector3.ZERO
	if empty:  # mano vacía: pulgar arriba y al frente, muñeca recta
		var natural := facing * Vector3(-out * 0.15, 0.55, 0.8)
		blade = (natural - fore * natural.dot(fore)).normalized()
	if fix > 0.0:
		blade = blade.slerp(_held, fix)
	# Giro del antebrazo: lleva el pulgar hacia la hoja, dentro de lo que da una muñeca y sin saltos. Cuando la hoja
	# pasa en línea con el brazo el giro no está definido: ahí se conserva el que traía y dobla la muñeca.
	var angle := blade.angle_to(fore)
	var inline := forearm.inverse() * blade
	var wanted := atan2(inline.x, inline.z)
	var sure := smoothstep(deg_to_rad(12.0), deg_to_rad(45.0), minf(angle, PI - angle))
	# La mano que acompaña en el mango gira más suelta: el agarre manda sobre la muñeca.
	var roll_max := ROLL_MAX + deg_to_rad(35.0) * fix
	var roll_step := ROLL_STEP * (1.0 + 1.5 * maxf(fix, _both))
	if not _roll.has(side):
		roll = clampf(wanted, -roll_max, roll_max)
	elif not _frozen:
		var near := roll + wrapf(wanted - roll, -PI, PI)
		# Por el camino corto, salvo que deje la muñeca atascada en su tope: entonces da la vuelta.
		wanted = clampf(near if absf(near) < roll_max + deg_to_rad(70.0) else wanted, -roll_max, roll_max)
		roll += clampf(wanted - roll, -roll_step, roll_step) * sure
	_roll[side] = roll
	var thumb := forearm * Vector3(sin(roll), 0, cos(roll))
	var tilt := clampf(angle, deg_to_rad(38.0), deg_to_rad(135.0))
	var straight := fore * cos(tilt) + thumb * sin(tilt)
	var edge := fore * sin(tilt) - thumb * cos(tilt)
	var bent := straight.angle_to(blade)
	if empty and fix <= 0.0:
		bent = minf(bent, empty_wrist)
	_note("muneca_" + side, rad_to_deg(bent), t)
	var hand := _along(straight, edge)
	if bent > 0.001:
		var axis := straight.cross(blade)
		if axis.length_squared() > 0.000001:
			hand = Basis(axis.normalized(), minf(bent, WRIST_MAX + deg_to_rad(30.0) * fix)) * hand
	hand = (hand * (grip[side] as Transform3D).basis.inverse()).orthonormalized()
	global[lower_id] = Transform3D(forearm * Basis(Vector3.UP, roll * 0.55), elbow)
	global[hand_id] = Transform3D(hand, _joint(hand_id))


## Pasa de orientaciones globales a rotaciones locales y completa dedos y puntas.
func _finish() -> void:
	_frozen = false
	for i in rest.size():
		var parent := skeleton.get_bone_parent(i)
		if parent < 0:
			continue
		var bone := skeleton.get_bone_name(i)
		if fingers.has(bone) or bone.contains("leaf"):
			global[i] = global[parent] * Transform3D(Basis(pose[i]), local[i].origin)
		else:
			pose[i] = (global[parent].basis.inverse() * global[i].basis).get_rotation_quaternion()


func pelvis_position() -> Vector3:
	return global[0].affine_inverse() * at("pelvis")


func at(bone: String) -> Vector3:
	return global[_id[bone]].origin


## Arma en la mano `side`, en el espacio del personaje.
func weapon(side := "r") -> Transform3D:
	return global[_id["hand_" + side]] * (grip[side] as Transform3D)


## Distancia mínima de la hoja al propio cuerpo en metros y la parte más cercana; negativa = lo atraviesa.
func clearance(side := "r") -> Array:
	var blade := weapon(side)
	var worst := 9.0
	var where := ""
	for part: Array in [["pelvis", "spine_02", 0.125], ["spine_02", "spine_03", 0.13], ["spine_03", "neck_01", 0.13],
			["Head", "Head", 0.12], ["thigh_l", "calf_l", 0.075], ["thigh_r", "calf_r", 0.075],
			["calf_l", "foot_l", 0.055], ["calf_r", "foot_r", 0.055],
			["upperarm_l", "lowerarm_l", 0.05] if side == "r" else ["upperarm_r", "lowerarm_r", 0.05]]:
		var a := at(part[0])
		var b := at(part[1])
		if part[0] == "Head":
			a += Vector3.UP * 0.1
			b = a + Vector3.UP * 0.02
		var near := Geometry3D.get_closest_points_between_segments(blade * Vector3(0, 0.14, 0), blade * Vector3(0, tip, 0), a, b)
		var gap := near[0].distance_to(near[1]) - float(part[2])
		if gap < worst:
			worst = gap
			where = part[0]
	return [worst, where]


func _note(id: String, value: float, t: float) -> void:
	if not stats.has(id) or value > stats[id][0]:
		stats[id] = [value, t]
