extends Node
## CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 --audio-driver Dummy res://tools/record_bandit.tscn -- arquero guerrero
## El bandido peleando en la arena de verdad, en cuadros sueltos a 15 por segundo (CAPTURE_DIR/<pelea>/NNN.png).

const CROP := Vector2i(720, 540)
const EVERY := 4

## hero, dist al bandido (px), segundos, semilla del bandido y vida con la que empieza (1 = entera).
var fights := {
	"arquero": {"hero": "archer", "dist": 200.0, "seconds": 12.0, "seed": 3, "life": 1.0},
	"guerrero": {"hero": "warrior", "dist": 150.0, "seconds": 12.0, "seed": 9, "life": 0.47, "plan": "feint"},
}

var arena: Node
var dir := OS.get_environment("CAPTURE_DIR")
var queue: Array = []
var current := ""
var tick := 0
var pending: Array = []
var seen := {}      # lo que ha pasado en la toma, para comprobarla sin mirar todos los cuadros
var _wait := 0.0    # aviso visto
var _focus := Vector3.INF


func _ready() -> void:
	queue = Array(OS.get_cmdline_user_args())
	if queue.is_empty():
		queue = fights.keys()
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	for layer in arena.find_children("*", "CanvasLayer", true, false):
		layer.visible = false  # sin marcador: que se vea la pelea


func _next() -> void:
	for i in pending.size():
		(pending[i] as Image).save_png("%s/%s/%03d.png" % [dir, current, i])
	if current != "":
		print("pelea ", current, ": ", pending.size(), " cuadros ", seen)
	pending = []
	seen = {}
	if queue.is_empty():
		current = ""
		get_tree().quit()
		return
	current = queue.pop_front()
	tick = 0
	if fights[current]["hero"] == "warrior":
		for slot: String in ["chest", "hands", "legs", "boots"]:
			arena.hero.equip(slot, "knight")  # sin partida guardada saldría sin ropa
	_focus = Vector3.INF
	DirAccess.make_dir_recursive_absolute("%s/%s" % [dir, current])


func _note(what: String) -> void:
	if not seen.has(what):
		seen[what] = []
	if seen[what].size() < 6:
		seen[what].append(snappedf(tick / 60.0, 0.1))


func _drive(message: InputMessage) -> void:
	# Sin GPU dibujar es lo caro: solo se dibujan los cuadros que se guardan.
	RenderingServer.render_loop_enabled = false
	if current == "" or tick >= int(float(fights[current]["seconds"]) * 60.0):
		_next()
		if current == "":
			return
	var setup: Dictionary = fights[current]
	var server: LocalServer = arena.server
	var player: PlayerSim = server.world.player
	message.hero = setup["hero"]
	message.kit = {"S1": "arc_grapple", "S2": "arc_mark", "S3": "arc_pierce"} if setup["hero"] == "archer" \
			else {"S1": "charge", "S2": "war_cry", "S3": "piercing_thrust"}
	message.practice = "bandit"
	tick += 1
	if tick <= 2:
		return
	var enemy: EnemySim = server.world.enemies[0]
	if tick == 3:
		player.reset(Vector2(520, 700))
		enemy.revive()
		enemy._rng.seed = int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else setup["seed"]
		enemy.position = player.position + Vector2(0.9, -0.45).normalized() * float(setup["dist"])
		enemy.health = enemy.max_health * float(setup["life"])
		enemy.duel.pause = 0.2
		enemy.duel.plan = setup.get("plan", "slash")
		player.resource.generate(100.0)
	player.health = maxf(player.health, player.max_health * 0.6)  # es una muestra: nadie muere
	var to: Vector2 = enemy.position - player.position
	var distance := to.length()
	message.aim_dir = to.normalized()
	message.target_pos = enemy.position
	_wait = _wait + 1.0 / 60.0 if enemy.state == EnemySim.State.TELEGRAPH else 0.0
	if setup["hero"] == "archer":
		# Retrocede disparando, de lado y sin salirse del centro.
		var move := -to.normalized() + to.normalized().orthogonal() * (1.0 if tick % 360 < 180 else -1.0)
		var home: Vector2 = Vector2(480, 600) - player.position
		if home.length() > 190.0:
			move += home.normalized() * 1.8
		if distance < 250.0 and tick > 40:
			message.move_dir = move.normalized()
		message.actions = {"basic": tick % 28 < 4}
	else:
		if distance > 52.0:
			message.move_dir = to.normalized()
		var actions := {}
		if _wait > 0.22 and enemy.threatens(player.position):
			message.move_dir = -to.normalized() if String(enemy.current_attack["shape"]) != "line" else to.normalized().orthogonal()
		elif _wait == 0.0:
			if distance < 80.0:
				actions["basic"] = tick % 26 < 4
			if tick % 250 < 4:
				actions["s3"] = true
		message.actions = actions
	if enemy.state == EnemySim.State.TELEGRAPH:
		_note("aviso_" + String(enemy.current_attack["id"]))
	if enemy.duel.guard_left > 0.0:
		_note("guardia")
	if enemy.duel.stepping():
		_note("paso")
	if enemy.duel.rushing:
		_note("carrera")
	for event: Dictionary in arena.state.get("events", []):
		if event["t"] in ["deflect", "hurt"]:
			_note(event["t"])
	if tick % EVERY == 0 and OS.get_environment("DRY") == "":   # DRY=1: sin dibujar, para elegir la semilla
		RenderingServer.render_loop_enabled = true
		_shot()


func _shot() -> void:
	var into := pending
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var camera: Camera3D = arena.camera
	var middle: Vector3 = arena.hero.position.lerp(arena.foe.position, 0.5) + Vector3.UP * 0.9
	# El encuadre solo se mueve si la pelea se sale: así el suelo está quieto y el clip pesa poco.
	if _focus == Vector3.INF:
		_focus = middle
	var off := middle - _focus
	if off.length() > 1.6:
		_focus += off.normalized() * minf(off.length() - 1.6, 0.35)
	var scale := image.get_height() / 720.0
	var size := Vector2(CROP) * scale
	var at := camera.unproject_position(_focus) * (image.get_size().x / get_viewport().get_visible_rect().size.x) - size / 2
	at = at.clamp(Vector2.ZERO, Vector2(image.get_size()) - size)
	into.append(image.get_region(Rect2i(Vector2i(at), Vector2i(size))))
