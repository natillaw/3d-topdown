extends Node
## CAPTURE_DIR=... godot --path . --fixed-fps 60 res://tools/capture_bandits.tscn [-- fila aviso_maton aviso_arquero ...]
## Los bandidos a la cámara del juego: la fila para comparar siluetas (con un guerrero de referencia) y, en la arena,
## una hoja de cuadros del ataque de cada uno. CLOSE=1 acerca (solo para depurar).

const ATTACKS := {"maton_golpe": ["bandit_thug", "smash", 66.0], "maton_barrido": ["bandit_thug", "sweep", 66.0],
	"maton_hombro": ["bandit_thug", "shoulder", 105.0], "arquero_flecha": ["bandit_archer", "arrow", 190.0],
	"arquero_andanada": ["bandit_archer", "volley", 190.0], "capitan_tajo": ["crow_captain", "slash", 60.0],
	"capitan_estocada": ["crow_captain", "lunge", 120.0], "capitan_picado": ["crow_captain", "dive1", 150.0],
	"espadachin": ["bandit_swordsman", "slash", 55.0], "limo_salto": ["slime", "hop", 90.0],
	"limo_reventon": ["slime", "pulse", 55.0], "arana_tela": ["spider", "web", 150.0], "arana_salto": ["spider", "pounce", 110.0],
	"limo_lados": ["slime", "", 90.0], "limo_muerte": ["slime", "", 60.0], "limo_peque_muerte": ["slime_small", "", 60.0]}
## Hacia dónde mira el bicho en cada cuadro de `limo_lados`: de frente, a la derecha, de espaldas y a la izquierda.
const SIDES := [Vector2(0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7), Vector2(-0.7, 0.7)]

var arena: Node
var dir := OS.get_environment("CAPTURE_DIR")
var queue: Array = []
var current := ""
var tick := 0
var start := -1
var frames: Array[Image] = []
var extras: Array[Fighter] = []


func _ready() -> void:
	queue = Array(OS.get_cmdline_user_args())
	if queue.is_empty():
		queue = ["fila"] + ATTACKS.keys()
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	if OS.get_environment("CLOSE") == "1":
		arena.camera.size = 5.5


func _drive(message: InputMessage) -> void:
	RenderingServer.render_loop_enabled = false
	if current == "" or frames.size() >= _count() or tick > 600:
		if current != "":
			_save()
		if queue.is_empty():
			current = ""
			get_tree().quit()
			return
		current = queue.pop_front()
		_setup()
	tick += 1
	var server: LocalServer = arena.server
	var player: PlayerSim = server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	message.kit = KitPanel.chosen()
	message.practice = "bandit"
	message.hero = "warrior"
	message.aim_dir = (enemy.position - player.position).normalized()
	message.target_pos = enemy.position
	player.health = player.max_health
	if current.ends_with("muerte"):
		message.aim_dir = Vector2(0.7, 0.7)
		if tick < 40:
			enemy.state = EnemySim.State.IDLE
		elif tick == 40:
			enemy.take_damage(100000.0)
		if tick >= 39 and (tick - 39) % 7 == 0:
			_shoot()
		return
	if _lineup():
		var look: Vector2 = SIDES[mini(frames.size(), 3)] if current == "limo_lados" else SIDES[0]
		message.aim_dir = Vector2(0.7, 0.7)
		enemy.state = EnemySim.State.IDLE
		enemy.position = enemy.spawn_position
		enemy.facing = look
		for i in extras.size():
			extras[i].face_to(look)
			extras[i].pose(1.0 / 60.0, Vector3.ZERO, false, false, true)
		var every := 11 if current == "reposo" else 40
		if tick >= 40 and tick % every == 0 and (not current.begins_with("fila") or tick == 40):
			_shoot()
		return
	if start < 0 and enemy.state == EnemySim.State.TELEGRAPH:
		start = tick
	if start >= 0 and (tick - start) % 5 == 0:
		_shoot()


func _setup() -> void:
	tick = 0
	start = -1
	frames = []
	for extra in extras:
		extra.queue_free()
	extras = []
	var server: LocalServer = arena.server
	var world := server.world
	server.set_practice("bandit")
	var player: PlayerSim = world.player
	player.reset(Vector2(480, 500))
	var spec: Array = ATTACKS.get(current, ["slime" if current in ["reposo", "fila_bichos"] else "bandit_swordsman", "", 90.0])
	if world.enemies[0].def_id != StringName(spec[0]):
		world.enemies.clear()
		world.add_enemy(StringName(spec[0]), Vector2(480, 400))
	var enemy: EnemySim = world.enemies[0]
	enemy.revive()
	# Arriba a la derecha del héroe: en pantalla, de frente y sin taparse.
	enemy.position = player.position + Vector2(0.45, -0.9).normalized() * float(spec[2])
	enemy.spawn_position = enemy.position
	enemy.facing = (player.position - enemy.position).normalized()
	if _lineup():
		# En horizontal de pantalla (la diagonal del mundo), separados lo justo.
		var across := Vector2(0.707, -0.707) * 62.0
		enemy.position = player.position + across * -0.5
		enemy.spawn_position = enemy.position
		var i := 0
		var others := ["spider", "slime_small"]
		if current == "fila":
			others = ["bandit_thug", "bandit_archer", "crow_captain"]
		elif current == "limo_lados":
			others = ["slime_small"]
		for kind: String in others:
			var extra: Fighter = arena._fighter("male", "duro", "calvo", "corta", [])
			BanditLook.dress(extra, kind)
			var at: Vector2 = player.position + across * (0.6 + i * 1.05)
			extra.position = Vector3(at.x, 0, at.y) / 40.0
			extras.append(extra)
			i += 1
		player.position -= across * 1.7
		return
	if current.ends_with("muerte"):
		return
	enemy._aggro(false)
	enemy.duel = null
	for attack: Dictionary in enemy.data["attacks"]:
		enemy._attack_cooldowns[attack["id"]] = 0.0 if attack["id"] == spec[1] else 999.0
	enemy.data = enemy.data.duplicate(true)
	enemy.data["attacks"] = enemy.data["attacks"].filter(func(a: Dictionary) -> bool: return a["id"] == spec[1])
	enemy.data.erase("phases")
	enemy.data["ai"].erase("flee")
	for attack: Dictionary in enemy.data["attacks"]:
		attack.erase("chain")
		enemy._start_telegraph(attack)
		if attack.has("leap"):
			enemy.leap_target = player.position


func _lineup() -> bool:
	return current.begins_with("fila") or current in ["reposo", "limo_lados"]


func _count() -> int:
	if current.begins_with("fila"):
		return 1
	return 4 if current == "limo_lados" else 6 if current == "reposo" else 12 if current.ends_with("muerte") else 18


func _shoot() -> void:
	RenderingServer.render_loop_enabled = true
	var into := frames
	into.append(Image.create(1, 1, false, Image.FORMAT_RGB8))
	var slot := into.size() - 1
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var camera: Camera3D = arena.camera
	var lineup := _lineup()
	var middle: Vector3 = arena.hero.position.lerp(arena.foe.position, 0.5) + Vector3.UP * 1.0
	if lineup:
		middle = (arena.hero.position + extras[-1].position) * 0.5 + Vector3.UP * 1.0
	var size := (Vector2(760, 330) if lineup else Vector2(480, 376)) * (image.get_height() / 720.0)
	var at := camera.unproject_position(middle) * (image.get_size().x / get_viewport().get_visible_rect().size.x) - size / 2
	var cut := Image.create(int(size.x), int(size.y), false, image.get_format())
	cut.blit_rect(image, Rect2i(Vector2i(at), Vector2i(size)), Vector2i.ZERO)
	if not lineup:
		cut.resize(360, 282)
	into[slot] = cut


func _save() -> void:
	if frames.is_empty():
		print("sin cuadros: ", current)
		return
	var columns := 1 if current.begins_with("fila") else 2 if current in ["reposo", "limo_lados"] else 6
	var cell := frames[0].get_size()
	var sheet := Image.create(cell.x * columns, cell.y * ceili(frames.size() / float(columns)), false, frames[0].get_format())
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(Vector2i.ZERO, cell - Vector2i(2, 2)), Vector2i(i % columns, i / columns) * cell)
	var suffix := "_cerca" if OS.get_environment("CLOSE") == "1" else ""
	sheet.save_png("%s/%s%s.png" % [dir, current, suffix])
	print("hoja ", current)
