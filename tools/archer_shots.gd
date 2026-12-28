extends Node
## CAPTURE_DIR=... godot --path . --fixed-fps 60 --max-fps 60 --position 12000,12000 --audio-driver Dummy res://tools/archer_shots.tscn -- jugada...
## Con CLOSE=1, de cerca, centrado en él y sin marcador.
## El arquero en la arena de verdad: guarda cuadros seguidos en CAPTURE_DIR/<jugada>/NNN.png (tools/archer_sheets.py los monta).

const CROP := Vector2i(480, 360)

## press {tick: botón}; hold [[desde, hasta, botón]]; move: respecto al cursor ("side", "back"); shots [desde, cada, cuántos];
## dist al rival (px); enemy: el rival pelea; at: punto del cursor respecto al arquero (si no, el rival).
var plays := {
	"quieto": {"dist": 230.0, "shots": [4, 14, 30]},
	"rapidas": {"dist": 170.0, "press": {6: "basic", 37: "basic", 70: "basic"}, "shots": [6, 4, 36]},
	"perfecto": {"dist": 190.0, "hold": [[6, 43, "basic"]], "shots": [8, 3, 30]},
	"tensado_flojo": {"dist": 190.0, "hold": [[6, 26, "basic"]], "shots": [6, 3, 24]},
	"corriendo": {"dist": 190.0, "move": "side", "press": {12: "basic", 43: "basic", 76: "basic"}, "shots": [2, 4, 30]},
	"combo_abajo": {"dist": 110.0, "angle": 1.25, "press": {6: "basic", 37: "basic", 70: "basic"}, "shots": [30, 5, 18]},
	"remate": {"dist": 170.0, "hold": [[6, 43, "basic"]], "press": {66: "s3"}, "shots": [70, 3, 24], "look": 0.55},
	"remate_lluvia": {"dist": 170.0, "kit": {"S3": "arc_rain"}, "hold": [[6, 43, "basic"]], "press": {60: "s3"}, "shots": [76, 4, 24], "look": 0.55},
	"atras": {"dist": 150.0, "move": "back", "press": {12: "basic", 43: "basic", 76: "basic"}, "shots": [12, 3, 24]},
	"salto_disparo": {"dist": 180.0, "move": "side", "press": {10: "dodge"}, "hold": [[30, 52, "basic"]], "shots": [8, 3, 30]},
	"gancho": {"dist": 200.0, "at": Vector2(-190, -40), "press": {6: "s1"}, "shots": [6, 3, 24]},
	"gancho_enemigo": {"dist": 190.0, "press": {6: "s1"}, "shots": [6, 3, 24]},
	"rebufo": {"dist": 55.0, "kit": {"S1": "arc_blast"}, "press": {6: "s1"}, "shots": [6, 3, 24]},
	"marca": {"dist": 170.0, "press": {6: "s2", 26: "basic", 50: "basic", 74: "basic", 98: "basic", 122: "basic"}, "shots": [8, 6, 30]},
	"cepo": {"dist": 230.0, "kit": {"S2": "arc_snare"}, "enemy": true, "at": Vector2(100, -50), "press": {4: "s2"}, "shots": [6, 4, 36]},
	"perforante": {"dist": 160.0, "press": {6: "s3"}, "shots": [6, 3, 24]},
	"lluvia": {"dist": 170.0, "kit": {"S3": "arc_rain"}, "press": {6: "s3"}, "shots": [6, 5, 30]},
	"cerca_suelta": {"dist": 190.0, "hold": [[6, 43, "basic"]], "shots": [30, 2, 18]},
	"cerca_tensado": {"dist": 150.0, "angle": 2.2, "hold": [[6, 43, "basic"]], "shots": [10, 3, 18]},
	"golpe_muerte": {"dist": 50.0, "enemy": true, "die": true, "shots": [20, 6, 36]},
	"demo": {"dist": 200.0, "enemy": true, "kit": {"S2": "arc_snare"}, "shots": [4, 4, 180],
		"hold": [[10, 48, "basic"], [200, 238, "basic"], [470, 508, "basic"], [640, 676, "basic"]],
		"press": {62: "basic", 84: "basic", 106: "basic", 130: "s2", 160: "dodge", 270: "s3", 300: "basic", 322: "basic",
			360: "s1", 405: "basic", 427: "basic", 530: "dodge", 560: "basic", 582: "basic", 604: "basic"},
		"walk": [[0, 130, "side"], [130, 200, "back"], [240, 360, "side"], [400, 480, "back"], [520, 640, "side"]]},
}

var arena: Node
var dir := OS.get_environment("CAPTURE_DIR")
var queue: Array = []
var current := ""
var tick := 0
var taken := 0
var pending: Array = []


func _ready() -> void:
	queue = Array(OS.get_cmdline_user_args())
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)
	if OS.get_environment("SEX") != "":
		var old: Node = arena.hero
		arena.hero = arena._fighter(OS.get_environment("SEX"), "duro", "coleta" if OS.get_environment("SEX") == "female" else "corto", "", [])
		old.queue_free()
	if OS.get_environment("CLOSE") == "1":
		arena.camera.size = 4.5
		for layer in arena.find_children("*", "CanvasLayer", true, false):
			layer.visible = false


func _next() -> void:
	_flush()
	if queue.is_empty():
		current = ""
		get_tree().quit()
		return
	current = queue.pop_front()
	tick = 0
	taken = 0
	DirAccess.make_dir_recursive_absolute("%s/%s" % [dir, current])


## Los cuadros se guardan al acabar la jugada: comprimir en medio frenaría la toma.
func _flush() -> void:
	for i in pending.size():
		(pending[i] as Image).save_png("%s/%s/%03d.png" % [dir, current, i])
	if current != "":
		print("jugada ", current, ": ", pending.size())
	pending = []


func _drive(message: InputMessage) -> void:
	# Sin GPU dibujar es lo caro: solo se dibujan los cuadros que se guardan. Necesita --fixed-fps; quitarlo si el juego
	# llega a usar partículas de GPU, que solo avanzan en los cuadros dibujados.
	RenderingServer.render_loop_enabled = false
	if current == "" or taken >= int(plays[current]["shots"][2]) or tick > 1200:
		_next()
		if current == "":
			return
	var setup: Dictionary = plays[current]
	var server: LocalServer = arena.server
	var player: PlayerSim = server.world.player
	message.hero = "archer"
	message.kit = setup.get("kit", {"S1": "arc_grapple", "S2": "arc_mark", "S3": "arc_pierce"})
	message.practice = "bandit"
	tick += 1
	if tick <= 2:
		return
	var enemy: Object = server.world.enemies[0]
	if tick == 3:
		player.reset(Vector2(520, 700))
		player.position = Vector2(520, 700)
		enemy.revive()
		enemy.position = player.position + Vector2(0.9, -0.45).normalized().rotated(setup.get("angle", 0.0)) * float(setup["dist"])
		enemy.spawn_position = enemy.position
		enemy.facing = (player.position - enemy.position).normalized()
		player.resource.current_amount = 100.0
	if not setup.get("die", false):
		player.health = player.max_health
		enemy.health = enemy.max_health
	elif tick == 3:
		player.health = 4.0
	if not setup.get("enemy", false):
		enemy.duel.reset()  # quieto: ni ronda ni se aparta
		for attack: Dictionary in enemy.data["attacks"]:
			enemy._attack_cooldowns[attack["id"]] = 9.0
		if enemy.state == EnemySim.State.CHASE:
			enemy.position = enemy.spawn_position
	var to: Vector2 = enemy.position - player.position
	var aim := to.normalized()
	message.aim_dir = aim
	message.target_pos = enemy.position
	if setup.has("at") and tick < 30:
		message.target_pos = Vector2(520, 700) + (setup["at"] as Vector2)
		message.aim_dir = (message.target_pos - player.position).normalized()
	var move := String(setup.get("move", ""))
	for walk: Array in setup.get("walk", []):
		if tick >= walk[0] and tick < walk[1]:
			move = walk[2]
	if move == "side":
		message.move_dir = aim.orthogonal()
	elif move == "back":
		message.move_dir = -aim
	var actions := {}
	var press: Dictionary = setup.get("press", {})
	for at: int in press:
		if tick >= at and tick < at + 4:
			actions[press[at]] = true
	for hold: Array in setup.get("hold", []):
		if tick >= hold[0] and tick < hold[1]:
			actions[hold[2]] = true
	message.actions = actions
	var shots: Array = setup["shots"]
	if tick >= int(shots[0]) and (tick - int(shots[0])) % int(shots[1]) == 0 and taken < int(shots[2]):
		taken += 1
		RenderingServer.render_loop_enabled = true
		_shot()


func _shot() -> void:
	var into := pending
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var camera: Camera3D = arena.camera
	var middle: Vector3 = arena.hero.position.lerp(arena._target().position, 0.0 if plays[current].has("at") or OS.get_environment("CLOSE") == "1" or current.begins_with("cerca") else float(plays[current].get("look", 0.4))) + Vector3.UP * 0.9
	var scale := image.get_height() / 720.0
	var size := Vector2(CROP) * scale
	var at := camera.unproject_position(middle) * (image.get_size().x / get_viewport().get_visible_rect().size.x) - size / 2
	at = at.clamp(Vector2.ZERO, Vector2(image.get_size()) - size)
	var cut := image.get_region(Rect2i(Vector2i(at), Vector2i(size)))
	if scale != 1.0:
		cut.resize(CROP.x, CROP.y)
	into.append(cut)
