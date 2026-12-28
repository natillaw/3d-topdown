extends Node
## Secuencia fija de enlaces (parado → correr → golpe → combo → correr → frenar → girar → bloquear → golpe) para medir
## y ver el movimiento. Sin pantalla solo mide; con CAPTURE_DIR guarda además los cuadros en juego.
## Con "arquero", su propia secuencia y, en vez del mango, cuánto se aparta la mano de la cuerda mientras tira.
## godot [--headless] --path . --fixed-fps 60 --position 12000,12000 --audio-driver Dummy res://tools/fluidez.tscn [-- arquero sex=female armadura cerca]
## Medidas: salto máximo de giro por hueso en los 4 cuadros de cada enlace, patinaje de los pies apoyados y distancia de
## la mano izquierda al mango.

const LIMBS := ["pelvis", "spine_01", "spine_03", "Head", "upperarm_r", "lowerarm_r", "hand_r", "upperarm_l", "lowerarm_l",
		"thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
const GRIP := Vector3(0, -0.20, 0)
## [desde, nombre, dirección de avance (o "al" = hacia el muñeco), botón]. El botón se pulsa los primeros 4 cuadros; "=" lo mantiene.
const LINE := [
	[0, "parado", Vector2.ZERO, ""], [30, "arranque", "al", ""], [72, "golpe corriendo", "al", "basic"], [84, "combo 2", Vector2.ZERO, "basic"],
	[104, "combo 3", Vector2.ZERO, "basic"], [146, "salir corriendo", Vector2(-0.6, 0.8), ""], [186, "frenada", Vector2.ZERO, ""],
	[216, "correr", Vector2(-0.6, 0.8), ""], [246, "media vuelta", Vector2(0.6, -0.8), ""], [290, "bloqueo", Vector2.ZERO, "=dodge"],
	[330, "bloqueo de lado", Vector2(0.8, 0.6), "=dodge"], [365, "soltar y golpe", "al", "basic"], [400, "correr y pesado", "al", "=basic"],
	[470, "soltar pesado", Vector2.ZERO, ""], [515, "correr y estocada", Vector2(-0.6, 0.8), ""], [540, "estocada", Vector2.ZERO, "s3"], [600, "fin", Vector2.ZERO, ""],
]

const ARCHER := [
	[0, "parado", Vector2.ZERO, ""], [30, "rápida 1", Vector2.ZERO, "basic"], [60, "rápida 2", Vector2.ZERO, "basic"], [93, "rápida 3", Vector2.ZERO, "basic"],
	[150, "arranque", Vector2(0.8, 0.6), ""], [180, "tiro corriendo", Vector2(0.8, 0.6), "basic"], [212, "tiro corriendo 2", Vector2(-0.6, 0.8), "basic"],
	[260, "media vuelta", Vector2(0.6, -0.8), ""], [290, "frenada", Vector2.ZERO, ""], [320, "tensado", Vector2.ZERO, "=basic"], [356, "suelta", Vector2.ZERO, ""],
	[400, "voltereta", Vector2(-0.8, 0.6), "dodge"], [430, "tensado tras voltereta", Vector2.ZERO, "=basic"], [450, "suelta 2", Vector2.ZERO, ""],
	[500, "gancho", Vector2.ZERO, "s1"], [560, "perforante", Vector2.ZERO, "s3"], [625, "cepo", Vector2.ZERO, "s2"], [675, "fin", Vector2.ZERO, ""],
]

var line: Array = LINE
var archer := false
var arena: Node
var tick := -1
var frames := 0
var _last := {}
var _feet := {}
var _links := {}
var _slips := {}   # tramo -> [metros, cuadros apoyados]
var _hand := []    # [distancia, cuadro]
var _rest_ball := 0.0
var _dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	KitPanel.practice = "dummy"
	archer = "arquero" in OS.get_cmdline_user_args()
	if archer:
		line = ARCHER
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	for arg in OS.get_cmdline_user_args():
		if arg == "cerca":
			arena.camera.size = 5.0
		if arg.begins_with("sex="):
			var old: Fighter = arena.hero
			arena.hero = arena._fighter(arg.get_slice("=", 1), "neutra" if "female" in arg else "duro", "coleta", "", ["chest", "hands", "legs", "boots"] if "armadura" in OS.get_cmdline_user_args() else [])
			old.queue_free()
	var world: CombatWorld = arena.server.world
	arena.server.set_practice("dummy")
	world.player.reset(Vector2(480, 760))
	world.player.resource.generate(100.0)
	var skeleton: Skeleton3D = arena.hero.skeleton
	_rest_ball = skeleton.get_bone_global_rest(skeleton.find_bone("ball_l")).origin.y


func _segment() -> Array:
	var now: Array = line[0]
	for row: Array in line:
		if tick >= row[0]:
			now = row
	return now


func _drive(message: InputMessage) -> void:
	tick += 1
	var row := _segment()
	if row[1] == "fin" and tick > int(row[0]) + 20:
		_report()
		get_tree().quit()
		return
	var world: CombatWorld = arena.server.world
	var to: Vector2 = world.dummies[0].position - world.player.position
	message.practice = "dummy"
	message.kit = {"S1": "charge", "S2": "war_cry", "S3": "piercing_thrust"}
	if archer:
		message.hero = "archer"
		message.kit = {"S1": "arc_grapple", "S2": "arc_snare", "S3": "arc_pierce"}
	message.aim_dir = to.normalized()
	message.target_pos = world.dummies[0].position
	message.move_dir = message.aim_dir if row[2] is String else row[2]
	var button: String = row[3]
	if button.begins_with("="):
		message.actions[button.substr(1)] = true
	elif not button.is_empty() and tick < int(row[0]) + 4:
		message.actions[button] = true
	if row[2] is String and to.length() < 58.0:
		message.move_dir = Vector2.ZERO


func _process(_delta: float) -> void:
	if tick < 2:
		return
	_measure.call_deferred()
	if not _dir.is_empty() and tick % 2 == 0:
		_shot()


func _measure() -> void:
	var hero: Fighter = arena.hero
	var skeleton := hero.skeleton
	var row := _segment()
	var since := tick - int(row[0])
	for bone: String in LIMBS:
		var i := skeleton.find_bone(bone)
		var q := (skeleton.global_basis * skeleton.get_bone_global_pose(i).basis).get_rotation_quaternion()
		if _last.has(bone) and since < 4:
			var jump := rad_to_deg((_last[bone] as Quaternion).angle_to(q))
			if jump > float(_links.get(row[1], [0.0])[0]):
				_links[row[1]] = [jump, bone, since]
		_last[bone] = q
	for side: String in ["l", "r"]:
		var ball := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("ball_" + side)).origin
		var down := ball.y - hero.position.y < _rest_ball + 0.02
		if down and _feet.get(side, [false])[0]:
			var slip: Array = _slips.get_or_add(row[1], [0.0, 0])
			slip[0] += Vector2(ball.x - _feet[side][1].x, ball.z - _feet[side][1].z).length()
			slip[1] += 1
		_feet[side] = [down, ball]
	if archer:
		var gear := skeleton.get_node_or_null("ArcherGear") as ArcherGear
		if gear != null and gear._pulling:
			var hand := (gear._bone_world(gear._left) * gear._bow.transform).affine_inverse() * (gear._bone_world(gear._right) * gear._grip_right.origin)
			_hand.append([Vector2(hand.x, maxf(0.0, absf(hand.y) - 0.03)).length(), tick])
		return
	var fist := skeleton.find_child("Izquierda", true, false) as Node3D
	if fist == null:
		fist = Node3D.new()
		fist.name = "Izquierda"
		hero.attach_to_hand(fist, "l")
	_hand.append([(hero.sword.global_transform * GRIP).distance_to(fist.global_position), tick])


func _report() -> void:
	print("--- salto máximo por hueso en cada enlace (grados por cuadro)")
	for id: String in _links:
		print("%-18s %5.0f  %s cuadro %d" % [id, _links[id][0], _links[id][1], _links[id][2]])
	var total := 0.0
	var count := 0
	print("--- patinaje de pies apoyados (m/s)")
	for id: String in _slips:
		total += _slips[id][0]
		count += _slips[id][1]
		print("%-18s %.2f" % [id, _slips[id][0] / maxf(1.0, _slips[id][1]) * 60.0])
	print("media %.2f" % (total / maxf(1.0, count) * 60.0))
	var held := _hand.slice(0 if archer else 3)
	if archer:  # cuadros con la mano a más de 5 cm de la cuerda
		print("lejos de la cuerda: ", held.filter(func(h: Array) -> bool: return h[0] > 0.05).map(func(h: Array) -> String: return "%d:%.0f" % [h[1], h[0] * 100]))
	held.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("--- mano a %s (cm): peor %.1f (cuadro %d), percentil 95 %.1f, mediana %.1f" % ["la cuerda" if archer else "el mango",
			held[0][0] * 100, held[0][1], held[held.size() / 20][0] * 100, held[held.size() / 2][0] * 100])


func _shot() -> void:
	frames += 1
	var index := frames
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	image.save_jpg("%s/%04d.jpg" % [_dir, index], 0.92)
