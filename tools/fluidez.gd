extends Node
## Secuencia fija de enlaces (parado, arranque, golpe corriendo, combo, carreras, defensa, cargado, habilidades y
## golpes andando) para medir y ver el movimiento de cualquier clase. Sin pantalla solo mide; con CAPTURE_DIR guarda
## además hojas de cuadros en juego (una fila por tramo), dibujando solo los cuadros que guarda.
## godot [--headless] --path . --fixed-fps 60 --audio-driver Dummy res://tools/fluidez.tscn -- [class=rogue] [sex=female]
##     [armadura] [cerca] [cada=N] [gif] [solo] [kit=S1:rog_anchor,S3:rog_dance] [tira=combo,danza] [ocho]
## Detecta solo: pies apoyados que patinan más de 3 cm en un paso, giros de más de 40° entre dos cuadros fuera de un
## golpe, pies que atraviesan el suelo y poses congeladas (ningún hueso se mueve 0,2° en 0,3 s). Además mide el salto
## máximo de giro en cada enlace y la distancia de la mano izquierda al mango.
## `ritmo=0.85` mide con el combate frenado. `tira=` guarda esos tramos cuadro a cuadro (cada 2) y `ocho` enseña el reposo mirando a las ocho direcciones.

const LIMBS := ["pelvis", "spine_01", "spine_03", "Head", "upperarm_r", "lowerarm_r", "hand_r", "upperarm_l", "lowerarm_l",
		"hand_l", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
const SLIP := 0.03          # m por paso
const TURN := 40.0          # grados por cuadro fuera de un golpe
const SUNK := 0.03          # m por debajo del reposo del pie
const STILL := 0.2          # grados
const STILL_FRAMES := 18    # 0,3 s
const APPROACH := 58.0      # px: al ir hacia el muñeco se para aquí
## Direcciones de pantalla en coordenadas de la simulación (la cámara está girada 45°).
const UP := Vector2(-0.7071, -0.7071)
const RIGHT := Vector2(0.7071, -0.7071)
const COLUMNS := 8
const ROWS := 5
const CELL := Vector2i(360, 282)
const CROP := Vector2i(400, 312)
## [nombre, cuadros, hacia dónde ("al" al muñeco, "lado", "atras" respecto a él, o Vector2), botón].
## Botón: "" nada, "x" se pulsa 4 cuadros, "=x" se mantiene, "clics" clic repetido.
var line := [
	["parado", 60, Vector2.ZERO, ""], ["arranque", 40, "al", ""], ["golpe corriendo", 14, "al", "basic"],
	["combo", 80, Vector2.ZERO, "clics"], ["salir corriendo", 40, -UP, ""], ["frenada", 40, Vector2.ZERO, ""],
	["correr de lado", 40, RIGHT, ""], ["de espaldas", 40, UP, ""], ["media vuelta", 40, -UP, ""],
	["acercarse", 50, "al", ""], ["defensa", 40, "lado", "dodge"], ["golpe tras defensa", 30, "al", "basic"],
	["acercarse 2", 30, "al", ""], ["cargado", 60, Vector2.ZERO, "=basic"], ["soltar", 40, Vector2.ZERO, ""],
	["habilidad Q", 64, Vector2.ZERO, "s1"], ["acercarse 3", 40, "al", ""], ["habilidad E", 64, Vector2.ZERO, "s2"],
	["acercarse 4", 40, "al", ""], ["habilidad R", 80, Vector2.ZERO, "s3"], ["volver a andar", 40, -RIGHT, ""],
	["acercarse 5", 60, "al", ""], ["golpes de lado", 70, "lado", "clics"], ["acercarse 6", 40, "al", ""],
	["golpes hacia atrás", 70, "atras", "clics"], ["parar", 30, Vector2.ZERO, ""],
]

var arena: Node
var tick := -1
var class_id := "warrior"
var sex := "male"
var kit := {}
var evo := ""  # `evo=ber|muro|cab`: clips y armas de una evolución (el juego aún no deja elegirlas)
var strips: PackedStringArray = []
var _starts: Array[int] = []
var _total := 0
var _last := {}          # hueso -> giro del cuadro anterior
var _feet := {}          # lado -> {down, from, far, segment}
var _links := {}         # tramo -> [grados, hueso, cuadro]
var _turns := {}         # tramo -> [grados, hueso, cuadro, veces]
var _steps := {}         # tramo -> [pasos, patinando, peor]
var _sunk := {}          # tramo -> [peor, cuadros]
var _frozen := {}        # tramo -> cuadros congelados de más
var _still := {}         # pose con la que empezó la quietud
var _still_for := 0
var _hand := []          # [distancia, cuadro]
var _rest := {}
var _spot := Vector3.ZERO
var _dir := OS.get_environment("CAPTURE_DIR")
var _rows := {}          # tramo -> Array[Image]
var slow := 1.0           # `ritmo=`: ritmo del combate
var every_strip := 2     # `cada=N`: cuadros entre fotos de una tira (1 = seguidos)
var _frames := 0         # `gif`: fotos sueltas numeradas en CAPTURE_DIR/gif


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"evo":
				evo = value
			"class":
				class_id = value
			"sex":
				sex = value
			"ritmo":
				slow = float(value)
			"cada":
				every_strip = int(value)
			"tira":
				strips = value.split(",")
			"kit":
				for pair in value.split(","):
					kit[pair.get_slice(":", 0)] = pair.get_slice(":", 1)
	if "ocho" in args:
		line = []
		for i in 8:
			var way := (-UP).rotated(i * PI / 4.0)
			line.append(["ir %d" % i, 16, way, ""])
			line.append(["quieto %d" % i, 54, Vector2.ZERO, ""])
	if "solo" in args:  # solo el combo, desde parado y de perfil (muñeco a la derecha de la pantalla)
		line = [["parado", 30, Vector2.ZERO, ""], ["combo", 110, Vector2.ZERO, "clics"], ["parado 2", 20, Vector2.ZERO, ""]]
	for row: Array in line:
		_starts.append(_total)
		_total += row[1]
	KitPanel.practice = "dummy"
	KitPanel.hero_class = class_id
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	arena.pace = slow
	add_child(arena)
	if "cerca" in args:
		arena.camera.size = 6.5
	var old: Fighter = arena.hero
	if old.sex != sex or "armadura" in args:
		arena.hero = arena._fighter(sex, "neutra" if sex == "female" else "duro", "coleta", "", ["chest", "hands", "legs", "boots"] if "armadura" in args else [])
		old.queue_free()
	if not evo.is_empty():
		_evolve.call_deferred()
	var world: CombatWorld = arena.server.world
	arena.server.set_practice("dummy")
	world.player.reset(world.dummies[0].position - RIGHT * 52.0 if "solo" in args else Vector2(480, 760))
	var skeleton: Skeleton3D = arena.hero.skeleton
	for bone: String in ["ball_l", "ball_leaf_l"]:
		_rest[bone] = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin.y


## El cambio de clase del primer cuadro vuelve a armarlo: se hace después, con el guerrero ya puesto.
func _evolve() -> void:
	for i in 2:
		await get_tree().process_frame
	var hero: Fighter = arena.hero
	for child in hero.skeleton.get_children():
		if child is BoneAttachment3D:
			hero.skeleton.remove_child(child)
			child.queue_free()
	WarriorAnims.arm(hero, evo)
	hero.sword = null
	for child in hero.skeleton.get_children():
		if child is BoneAttachment3D and not child.is_queued_for_deletion():
			hero.sword = child.get_child(0) as Node3D
			break
	hero._prefix = evo + "_"


func _segment() -> int:
	var now := 0
	for i in _starts.size():
		if tick >= _starts[i]:
			now = i
	return now


func _drive(message: InputMessage) -> void:
	if not _dir.is_empty():
		RenderingServer.render_loop_enabled = false
	tick += 1
	if tick >= _total:
		_report()
		_save()
		get_tree().quit()
		return
	var at := _segment()
	var row: Array = line[at]
	var since := tick - _starts[at]
	var world: CombatWorld = arena.server.world
	var player: PlayerSim = world.player
	if player.evolution != evo:  # las skills cambian de clips al equiparse
		player.evolution = evo
		player.set_loadout(player.loadout.keys().reduce(func(out: Dictionary, slot: String) -> Dictionary:
				out[slot] = StringName(String(player.loadout[slot]["id"]))
				return out, {}))
	player.health = player.max_health
	player.resource.generate(200.0)
	if String(row[3]).begins_with("s") and since == 0:
		player.cooldowns = {}
	var to: Vector2 = world.dummies[0].position - player.position
	message.practice = "dummy"
	message.kit = kit
	message.aim_dir = to.normalized()
	message.target_pos = world.dummies[0].position
	if row[2] is Vector2:
		message.move_dir = row[2]
	elif row[2] == "al" and to.length() > APPROACH:
		message.move_dir = to.normalized()
	elif row[2] == "lado":
		message.move_dir = to.normalized().orthogonal()
	elif row[2] == "atras":
		message.move_dir = -to.normalized()
	var button: String = row[3]
	if button == "defensa" or (row[0] == "defensa" and class_id == "warrior"):
		message.actions = {"dodge": true}  # el guerrero bloquea mientras la mantiene
	elif button == "clics":
		message.actions = {"basic": since % 10 < 4}
	elif button.begins_with("="):
		message.actions = {button.substr(1): true}
	elif not button.is_empty() and since < 4:
		message.actions = {button: true}


func _process(_delta: float) -> void:
	if tick < 0 or tick >= _total:
		return
	_measure.call_deferred(_segment(), tick)
	if _dir.is_empty():
		return
	var at := _segment()
	var since := tick - _starts[at]
	var length: int = line[at][1]
	var keep := false
	if not strips.is_empty():
		keep = line[at][0] in strips and since % every_strip == 0
	elif String(line[at][0]).begins_with("quieto"):
		keep = since in [30, 48]
	elif not String(line[at][0]).begins_with("acercarse") and not String(line[at][0]).begins_with("ir "):
		var every := maxi(1, length / COLUMNS)
		keep = since % every == every / 2 and since / every < COLUMNS
	if keep:
		RenderingServer.render_loop_enabled = true
		_shot(at)


func _turn_of(a: Quaternion, b: Quaternion) -> float:
	return rad_to_deg(a.angle_to(b))


## En un golpe (anticipación, contacto y el primer arrastre de la hoja), su preparación o la voltereta sí se puede
## girar de golpe; la recuperación y todo lo demás tienen que ir suaves.
func _striking(hero: Fighter) -> bool:
	if hero._clip.is_empty():
		return false
	if not hero._info.has("contact"):
		return hero._clip.ends_with("roll") or hero._clip.ends_with("ready") or hero._clip.ends_with("_in") or hero._clip.ends_with("raise")
	return hero._clip_time <= float(hero._info["contact"][1]) + 0.08


func _measure(at: int, frame: int) -> void:
	var hero: Fighter = arena.hero
	var skeleton := hero.skeleton
	var id: String = line[at][0]
	var since := frame - _starts[at]
	if id == OS.get_environment("VER"):  # traza cuadro a cuadro de un tramo
		var world: CombatWorld = arena.server.world
		print("%3d %-22s t %.3f peso %.2f piernas %.2f | v %.2f gesto %s loco '%s' run %.2f | estado %d pos %s | pie_l %s pie_r %s" % [since, hero._clip, hero._clip_time, hero._weight, hero._legs_weight,
				hero._velocity.length(), hero._gesture, hero._loco, hero._run, world.player.state, world.player.position.round(), hero._soles["l"]["on"], hero._soles["r"]["on"]])
	var pose := {}
	var moved := false
	for bone: String in LIMBS:
		var i := skeleton.find_bone(bone)
		var q := (skeleton.global_basis * skeleton.get_bone_global_pose(i).basis).get_rotation_quaternion()
		pose[bone] = q
		if _last.has(bone) and frame > 2:
			var jump := _turn_of(_last[bone], q)
			if since < 4 and jump > float(_links.get(id, [0.0])[0]):
				_links[id] = [jump, bone, since]
			if jump > TURN and not _striking(hero):
				var entry: Array = _turns.get_or_add(id, [0.0, "", 0, 0])
				entry[3] += 1
				if OS.get_environment("VER") == "giros":
					print("gira %s %d %s %.0f° clip %s t %.3f gesto %s run %.2f hold %.2f" % [id, since, bone, jump, hero._clip, hero._clip_time, hero._gesture, hero._run, hero._hold_shown])
				if jump > entry[0]:
					entry[0] = jump
					entry[1] = bone
					entry[2] = since
		moved = moved or not _still.has(bone) or _turn_of(_still[bone], q) > STILL
	_last = pose
	if moved:
		_still = pose.duplicate()
		_still_for = 0
	else:
		_still_for += 1
		if _still_for == STILL_FRAMES:
			_frozen[id] = int(_frozen.get(id, 0)) + STILL_FRAMES
		elif _still_for > STILL_FRAMES:
			_frozen[id] = int(_frozen.get(id, 0)) + 1
	var deep := 0.0
	# Una embestida o un salto de habilidad (más de 8 m/s) arrastra los pies a propósito; en la voltereta van por el aire.
	var dashing := hero.position.distance_to(_spot) > 8.0 / 60.0
	_spot = hero.position
	var rolling := hero._clip.ends_with("roll")
	for side: String in ["l", "r"]:
		var ball := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("ball_" + side)).origin
		var toe := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("ball_leaf_" + side)).origin
		if dashing or rolling:
			_feet.erase(side)
			continue
		deep = maxf(deep, maxf(float(_rest["ball_l"]) - (ball.y - hero.position.y), float(_rest["ball_leaf_l"]) - (toe.y - hero.position.y)))
		if id == OS.get_environment("PIE"):
			var sole: Dictionary = hero._soles[side]
			print("%3d %s alto %.3f x %.2f z %.2f | cuerpo %.2f %.2f | on %s paso %.2f off %.2f | fase %.2f %s t %.3f piernas %.2f v %.1f" % [since, side, ball.y - hero.position.y - float(_rest["ball_l"]), ball.x, ball.z, hero.position.x, hero.position.z,
					sole["on"], sole["step"], (sole["off"] as Vector3).length(), hero._phase, hero._clip, hero._clip_time, hero._legs_weight, hero._velocity.length()])
		var down := ball.y - hero.position.y < float(_rest["ball_l"]) + 0.02 and frame > 2
		var foot: Dictionary = _feet.get_or_add(side, {"down": false, "from": ball, "far": 0.0, "id": id, "since": since})
		if down and not foot["down"]:
			foot["from"] = ball
			foot["far"] = 0.0
			foot["id"] = id
			foot["since"] = since
		elif down:
			foot["far"] = maxf(foot["far"], Vector2(ball.x - foot["from"].x, ball.z - foot["from"].z).length())
		elif foot["down"]:
			_step(foot)
		foot["down"] = down
	if deep > SUNK and frame > 2:
		var entry: Array = _sunk.get_or_add(id, [0.0, 0])
		entry[0] = maxf(entry[0], deep)
		entry[1] += 1
	if Fighter.GRIPS.has(hero.class_id) and hero._hold_shown > 0.99 and hero.sword != null:
		var fist := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("hand_l")) * (hero._fists["l"] as Transform3D)
		_hand.append([(hero.sword.global_transform * (Fighter.GRIPS[hero.class_id] as Vector3)).distance_to(fist.origin), frame])


func _step(foot: Dictionary) -> void:
	var entry: Array = _steps.get_or_add(foot["id"], [0, 0, 0.0])
	entry[0] += 1
	if foot["far"] > SLIP:
		entry[1] += 1
		if OS.get_environment("VER") == "pasos":
			print("patina %s %.0f cm, apoyo de %d a %d" % [foot["id"], foot["far"] * 100, foot["since"], tick - _starts[_segment()]])
	entry[2] = maxf(entry[2], foot["far"])


func _report() -> void:
	for side: String in _feet:
		if _feet[side]["down"]:
			_step(_feet[side])
	var sum := [0, 0, 0.0, 0, 0, 0]
	print("### %s %s" % [class_id, sex])
	print("| tramo | salto en el enlace | pasos que patinan (peor) | giros >40° fuera de golpe | pie bajo el suelo | congelada |")
	print("|---|---|---|---|---|---|")
	for row: Array in line:
		var id: String = row[0]
		var link: Array = _links.get(id, [0.0, "", 0])
		var step: Array = _steps.get(id, [0, 0, 0.0])
		var turn: Array = _turns.get(id, [0.0, "", 0, 0])
		var sunk: Array = _sunk.get(id, [0.0, 0])
		var still := float(_frozen.get(id, 0)) / 60.0
		sum[0] += step[1]
		sum[1] += step[0]
		sum[2] = maxf(sum[2], step[2])
		sum[3] += turn[3]
		sum[4] += sunk[1]
		sum[5] += int(_frozen.get(id, 0))
		print("| %s | %.0f° %s | %d/%d (%.0f cm) | %s | %s | %s |" % [id, link[0], link[1], step[1], step[0], step[2] * 100,
				"%d (%.0f° %s +%d)" % [turn[3], turn[0], turn[1], turn[2]] if turn[3] > 0 else "-",
				"%.0f cm, %d c." % [sunk[0] * 100, sunk[1]] if sunk[1] > 0 else "-", "%.1f s" % still if still > 0.0 else "-"])
	var hand := "-"
	if _hand.size() > 20:
		_hand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		hand = "peor %.1f cm, p95 %.1f" % [_hand[0][0] * 100, _hand[_hand.size() / 20][0] * 100]
	print("RESUMEN %s %s: patinan %d/%d pasos (peor %.0f cm) | giros %d | suelo %d cuadros | congelada %.1f s | mano %s" % [
			class_id, sex, sum[0], sum[1], sum[2] * 100, sum[3], sum[4], sum[5] / 60.0, hand])


func _shot(at: int) -> void:
	var into: Array = _rows.get_or_add(at, [])
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var camera: Camera3D = arena.camera
	var size := Vector2(CROP) * (image.get_height() / 720.0)
	var spot := camera.unproject_position(arena.hero.position + Vector3.UP * (0.6 if "cerca" in OS.get_cmdline_user_args() else 1.1)) * (image.get_size().x / get_viewport().get_visible_rect().size.x) - size / 2
	var cut := Image.create(int(size.x), int(size.y), false, image.get_format())
	cut.blit_rect(image, Rect2i(Vector2i(spot), Vector2i(size)), Vector2i.ZERO)
	if "gif" in OS.get_cmdline_user_args():
		var large := cut.duplicate() as Image
		large.resize(440, 440 * CELL.y / CELL.x, Image.INTERPOLATE_LANCZOS)
		DirAccess.make_dir_recursive_absolute(_dir + "/gif")
		large.save_png("%s/gif/%04d.png" % [_dir, _frames])
		_frames += 1
	cut.resize(CELL.x, CELL.y)
	into.append(cut)


## Una fila por tramo (las tiras, las que hagan falta), cinco filas por hoja; el orden sale en el registro.
func _save() -> void:
	if _dir.is_empty():
		return
	var columns := 2 if _rows.size() > 0 and String(line[_rows.keys()[0]][0]).begins_with("quieto") else COLUMNS
	var rows: Array = []  # [nombre, cuadros]
	var pool: Array = []
	for at: int in _rows:
		var cells: Array = _rows[at]
		if columns == 2:
			pool.append_array(cells)
			continue
		for i in range(0, cells.size(), columns):
			rows.append([line[at][0], cells.slice(i, i + columns)])
	if columns == 2:  # ocho direcciones: cuatro por fila
		columns = 8
		for i in range(0, pool.size(), 8):
			rows.append(["ocho", pool.slice(i, i + 8)])
	var prefix := "%s/%s_%s" % [_dir, class_id, sex]
	if not strips.is_empty():
		prefix += "_tira"
	elif columns == 8 and line[0][0] == "ir 0":
		prefix += "_ocho"
	for page in ceili(rows.size() / float(ROWS)):
		var part := rows.slice(page * ROWS, (page + 1) * ROWS)
		var sheet := Image.create(CELL.x * columns, CELL.y * part.size(), false, (part[0][1][0] as Image).get_format())
		sheet.fill(Color.BLACK)
		for y in part.size():
			for x in (part[y][1] as Array).size():
				sheet.blit_rect(part[y][1][x], Rect2i(Vector2i.ZERO, CELL - Vector2i(3, 3)), Vector2i(x, y) * CELL)
		sheet.save_png("%s_%d.png" % [prefix, page + 1])
		print("hoja %s_%d.png: %s" % [prefix.get_file(), page + 1, ", ".join(part.map(func(r: Array) -> String: return r[0]))])
