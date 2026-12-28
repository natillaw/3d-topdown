extends Node
## CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 res://tools/capture_arena.tscn [-- nombres...]
## Prepara cada jugada, pulsa los botones y guarda una hoja de cuadros seguidos (para juzgar el movimiento).
## CLOSE=1 acerca la cámara (solo para depurar; el juego usa siempre la suya).

const CROP := Vector2i(460, 360)
const COLUMNS := 6

## dist al rival (px); press {tick: botón}; hold [[desde, hasta, botón]...]; move: hacia dónde anda respecto al cursor
## ("forward", "side", "back"); shots [desde, cada cuántos ticks, cuántos]; kit: variantes; dummy: contra el muñeco;
## enemy: el rival pelea. Para el bandido: class (clase del héroe), plan, life (parte de su vida), every (pulsa el clic cada N
## ticks) y event "dash" o "guard" (empieza cuando se aparta o levanta la espada).
const B := {"S1": "iron_counter", "S2": "ground_stomp", "S3": "whirlwind"}
var plays := {
	"combo": {"dist": 62.0, "press": {4: "basic", 16: "basic", 34: "basic"}, "shots": [4, 3, 24]},
	"combo_muneco": {"dist": 62.0, "dummy": true, "press": {4: "basic", 16: "basic", 34: "basic"}, "shots": [4, 3, 24]},
	"combo_lado": {"dist": 90.0, "move": "side", "press": {20: "basic", 32: "basic", 50: "basic"}, "shots": [18, 3, 24]},
	"combo_atras": {"dist": 70.0, "move": "back", "press": {20: "basic", 32: "basic", 50: "basic"}, "shots": [18, 3, 24]},
	"trote": {"dist": 200.0, "move": "side", "shots": [2, 3, 12]},
	"pesado": {"dist": 58.0, "hold": [[4, 110, "basic"]], "shots": [16, 5, 24]},
	"carga": {"dist": 160.0, "press": {4: "s1", 45: "s3"}, "shots": [4, 4, 24]},
	"contra": {"dist": 50.0, "enemy": true, "kit": B, "counter": true, "event": "counter", "shots": [0, 3, 18]},
	"grito": {"dist": 60.0, "press": {4: "s2"}, "shots": [4, 4, 18]},
	"pisoton": {"dist": 62.0, "kit": B, "press": {4: "s2", 26: "s3"}, "shots": [4, 5, 30]},
	"estocada": {"dist": 100.0, "press": {4: "s3"}, "shots": [4, 3, 18]},
	"torbellino": {"dist": 58.0, "kit": B, "press": {4: "s3"}, "shots": [4, 3, 30]},
	"bloqueo": {"dist": 50.0, "enemy": true, "hold": [[0, 900, "dodge"]], "event": "blocked", "shots": [0, 3, 12]},
	"parry": {"dist": 50.0, "enemy": true, "parry": true, "event": "parry", "shots": [0, 4, 18]},
	"tajo_rival": {"dist": 50.0, "enemy": true, "event": "telegraph", "shots": [0, 4, 24]},
	"estocada_rival": {"dist": 110.0, "enemy": true, "lunge": true, "event": "telegraph", "shots": [0, 4, 18]},
	"salto_rival": {"dist": 130.0, "enemy": true, "wall": true, "event": "telegraph", "shots": [0, 4, 24]},
	"bandido_acercarse": {"dist": 230.0, "enemy": true, "move": "back", "wide": 1.8, "shots": [10, 6, 24]},
	"bandido_guardia": {"dist": 180.0, "enemy": true, "class": "mage", "every": 24, "event": "deflect", "shots": [0, 3, 18]},
	"bandido_paso": {"dist": 180.0, "enemy": true, "class": "mage", "every": 40, "no_guard": true, "calm": true, "event": "dash", "shots": [0, 3, 12]},
	"bandido_finta": {"dist": 55.0, "enemy": true, "plan": "feint", "event": "telegraph", "shots": [0, 4, 24]},
	"bandido_furia": {"dist": 90.0, "enemy": true, "life": 0.35, "shots": [6, 6, 24]},
	"muerte": {"dist": 62.0, "kill": true, "press": {4: "basic"}, "shots": [4, 6, 18]},
}

var arena: Node
var dir := OS.get_environment("CAPTURE_DIR")
var queue: Array = []
var current := ""
var tick := 0
var start := -1
var taken := 0
var frames: Array[Image] = []


func _ready() -> void:
	queue = Array(OS.get_cmdline_user_args())
	if queue.is_empty():
		queue = plays.keys()
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	if OS.get_environment("CLOSE") == "1":
		arena.camera.size = 5.0


func _next_play() -> void:
	if queue.is_empty():
		current = ""
		get_tree().quit()
		return
	current = queue.pop_front()
	var setup: Dictionary = plays[current]
	tick = 0
	start = -1
	taken = 0
	frames = []
	var server: LocalServer = arena.server
	var player: PlayerSim = server.world.player
	server.set_practice("dummy" if setup.get("dummy", false) else "bandit")
	server._set_class(0, setup.get("class", "warrior"))
	player.choose_kit(setup.get("kit", KitPanel.chosen()))
	var enemy: Object = _rival()
	player.reset(Vector2(520, 700))
	player.resource.generate(100.0)
	enemy.revive()
	arena.fx._combo_left = 0.0
	arena.fx._combo.visible = false
	enemy.position = player.position + Vector2(0.9, -0.45).normalized() * float(setup["dist"])
	if setup.get("wall", false):
		player.position = Vector2(770, 420)
		enemy.position = Vector2(770, 540)
	enemy.facing = (player.position - enemy.position).normalized()
	if setup.get("dummy", false):
		return
	if setup.get("lunge", false):
		enemy._attack_cooldowns["slash"] = 99.0
		enemy.duel.plan = "lunge"
	if setup.has("plan"):
		enemy.duel.plan = setup["plan"]
		enemy.duel.pause = 0.0
	if setup.has("life"):
		enemy.health = enemy.max_health * float(setup["life"])
	if setup.get("kill", false):
		enemy.health = 5.0


func _drive(message: InputMessage) -> void:
	# Sin GPU dibujar es lo caro: solo se dibujan los cuadros que se guardan. Necesita --fixed-fps; quitarlo si el juego
	# llega a usar partículas de GPU, que solo avanzan en los cuadros dibujados.
	RenderingServer.render_loop_enabled = false
	if current == "" or taken >= int(plays[current]["shots"][2]) or tick > 900:
		if current != "":
			_save()
		_next_play()
		if current == "":
			return
	tick += 1
	var setup: Dictionary = plays[current]
	var player: PlayerSim = arena.server.world.player
	var enemy: Object = _rival()
	message.kit = setup.get("kit", KitPanel.chosen())
	message.practice = "dummy" if setup.get("dummy", false) else "bandit"
	message.hero = setup.get("class", "warrior")
	player.health = player.max_health
	if not setup.get("enemy", false) and enemy is EnemySim:
		enemy.duel.reset()  # quieto: ni ronda, ni se aparta, ni desvía
		for attack: Dictionary in enemy.data["attacks"]:
			enemy._attack_cooldowns[attack["id"]] = 9.0
		enemy.position = enemy.position if enemy.state != EnemySim.State.CHASE else enemy.spawn_position
		if tick == 1:
			enemy.spawn_position = enemy.position
	var aim: Vector2 = (enemy.position - player.position).normalized()
	message.aim_dir = aim
	message.target_pos = enemy.position
	match String(setup.get("move", "")):
		"side":
			message.move_dir = aim.orthogonal()
		"back":
			message.move_dir = -aim
	var actions := {}
	if setup.has("every") and tick % int(setup["every"]) < 4:
		actions["basic"] = true
	if setup.get("calm", false):
		for attack: Dictionary in enemy.data["attacks"]:
			enemy._attack_cooldowns[attack["id"]] = 9.0
		enemy.speed_boost = 0.0
	if setup.get("no_guard", false):
		enemy.duel._guard_wait = 9.0
	var press: Dictionary = setup.get("press", {})
	for at: int in press:
		if tick >= at and tick < at + 4:
			actions[press[at]] = true
	for hold: Array in setup.get("hold", []):
		if tick >= hold[0] and tick < hold[1]:
			actions[hold[2]] = true
	if setup.get("counter", false):
		actions["s1"] = enemy.state == EnemySim.State.TELEGRAPH and enemy.telegraph_progress() > 0.6 and tick % 2 == 0
	if setup.get("parry", false):
		actions["dodge"] = enemy.state == EnemySim.State.TELEGRAPH and enemy.telegraph_progress() > 0.8 \
				or enemy.state == EnemySim.State.ACTIVE
	message.actions = actions
	_watch(setup, enemy)


func _rival() -> Object:
	var world: CombatWorld = arena.server.world
	return world.dummies[0] if world.enemies.is_empty() else world.enemies[0]


## Desde el tick pedido (o desde el evento), guarda un cuadro cada tantos ticks.
func _watch(setup: Dictionary, enemy: Object) -> void:
	var shots: Array = setup["shots"]
	if start < 0:
		var event: String = setup.get("event", "")
		var found := event == "" and tick >= int(shots[0])
		if event == "telegraph":
			found = enemy.state == EnemySim.State.TELEGRAPH
		elif event == "dash":
			found = enemy.duel.stepping()
		for happened: Dictionary in arena.state["events"]:
			found = found or happened["t"] == event
		if not found:
			return
		start = tick
	if (tick - start) % int(shots[1]) == 0 and taken < int(shots[2]):
		taken += 1
		RenderingServer.render_loop_enabled = true
		_shot()


func _shot() -> void:
	var into := frames
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var camera: Camera3D = arena.camera
	var middle: Vector3 = arena.hero.position.lerp(arena._target().position, 0.5 if plays[current].has("wide") else 0.0 if plays[current].has("move") else 0.4) + Vector3.UP * 1.3
	var size := Vector2(CROP) * (image.get_height() / 720.0) * float(plays[current].get("wide", 1.0))
	var at := camera.unproject_position(middle) * (image.get_size().x / get_viewport().get_visible_rect().size.x) - size / 2
	var cut := Image.create(int(size.x), int(size.y), false, image.get_format())
	cut.blit_rect(image, Rect2i(Vector2i(at), Vector2i(size)), Vector2i.ZERO)
	cut.resize(360, 282)
	into.append(cut)


func _save() -> void:
	if frames.is_empty():
		print("sin cuadros: ", current)
		return
	var rows := ceili(frames.size() / float(COLUMNS))
	var sheet := Image.create(360 * COLUMNS, 282 * rows, false, frames[0].get_format())
	sheet.fill(Color.BLACK)
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(0, 0, 358, 280), Vector2i(i % COLUMNS, i / COLUMNS) * Vector2i(360, 282))
	var suffix := "_cerca" if OS.get_environment("CLOSE") == "1" else ""
	sheet.save_png("%s/%s%s.png" % [dir, current, suffix])
	print("hoja ", current)
