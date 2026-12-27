extends Node
## CAPTURE_DIR=... godot --path . --fixed-fps 60 --position 12000,12000 res://tools/capture_arena.tscn
## Prepara cada jugada, pulsa los botones y guarda la imagen en el cuadro en que se ve mejor el efecto.

## Cada jugada: distancia al enemigo (px), botones por tick y capturas [evento, cuadros después, nombre].
var plays := [
	{"dist": 62.0, "length": 110, "press": {20: "basic", 44: "basic", 68: "basic"},
		"shots": [["strike", 3, "m1_tajo"], ["strike", 3, "m1_reves"], ["strike", 4, "m1_remate"]]},
	{"dist": 62.0, "length": 60, "crit": true, "press": {10: "basic"}, "shots": [["hit", 5, "critico"]]},
	{"dist": 62.0, "length": 150, "hold": [10, 100, "basic"], "heavy": true,
		"shots": [["M2", 4, "pesado"], ["M2", 14, "pesado_numeros"]]},
	{"dist": 150.0, "length": 80, "press": {10: "s1"}, "shots": [["strike", 4, "carga"]]},
	{"dist": 62.0, "length": 100, "press": {10: "s2"}, "shots": [["strike", 9, "grito"], ["strike", 50, "grito_aura"]]},
	{"dist": 150.0, "length": 90, "press": {10: "s3"}, "shots": [["strike", 6, "onda_sale"], ["strike", 13, "onda"]]},
	{"dist": 120.0, "length": 200, "press": {10: "ultimate"},
		"shots": [["strike", 5, "definitiva"], ["strike", 50, "definitiva_fuego"]]},
	{"dist": 50.0, "length": 400, "enemy": true, "shots": [["telegraph", 0, "aviso"], ["hurt", 5, "dano"]]},
	{"dist": 50.0, "length": 400, "enemy": true, "hold": [0, 400, "dodge"], "shots": [["blocked", 5, "bloqueo"]]},
	{"dist": 50.0, "length": 400, "enemy": true, "parry": true, "shots": [["parry", 5, "parry"]]},
]

var arena: Node
var dir := OS.get_environment("CAPTURE_DIR")
var play := -1
var tick := 0
var waiting := 0  # índice de la próxima captura de la jugada
var countdown := -1


func _ready() -> void:
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)


func _next_play() -> void:
	play += 1
	tick = 0
	waiting = 0
	countdown = -1
	if play >= plays.size():
		get_tree().quit()
		return
	var server: LocalServer = arena.server
	var player: PlayerSim = server.world.player
	var enemy: EnemySim = server.world.enemies[0]
	player.reset(Vector2(520, 640))
	player.resource.generate(100.0)
	player.ultimate_charge = 100.0
	enemy.revive()
	enemy.position = player.position + Vector2(0.7, -0.7).normalized() * float(plays[play]["dist"])
	enemy.facing = (player.position - enemy.position).normalized()


func _drive(message: InputMessage) -> void:
	if play < 0 or tick >= int(plays[play]["length"]):
		_next_play()
		if play >= plays.size():
			return
	tick += 1
	var setup: Dictionary = plays[play]
	var player: PlayerSim = arena.server.world.player
	var enemy: EnemySim = arena.server.world.enemies[0]
	player.health = player.max_health
	enemy.health = enemy.max_health
	if not setup.get("enemy", false):
		enemy.apply_status("stun", 0.5, 0.0)
	message.aim_dir = (enemy.position - player.position).normalized()
	message.target_pos = enemy.position
	var actions := {}
	var press: Dictionary = setup.get("press", {})
	for at: int in press:
		if tick >= at and tick < at + 4:
			actions[press[at]] = true
	if setup.has("hold"):
		var hold: Array = setup["hold"]
		if tick >= hold[0] and tick < hold[1]:
			actions[hold[2]] = true
	if setup.get("parry", false):
		actions["dodge"] = enemy.state == EnemySim.State.TELEGRAPH and enemy.telegraph_progress() > 0.85 \
				or enemy.state == EnemySim.State.ACTIVE
	if setup.get("crit", false):
		player._force_crit = true
	message.actions = actions
	_watch(setup, enemy)


## Espera el evento de la siguiente captura, cuenta los cuadros y la guarda.
func _watch(setup: Dictionary, enemy: EnemySim) -> void:
	var shots: Array = setup["shots"]
	if waiting >= shots.size():
		return
	var shot: Array = shots[waiting]
	if countdown < 0:
		var found: bool = shot[0] == "telegraph" and enemy.state == EnemySim.State.TELEGRAPH and enemy.telegraph_progress() > 0.6
		for event: Dictionary in arena.state["events"]:
			found = found or event["t"] == shot[0] or (event["t"] == "strike" and event["slot"] == shot[0])
		# Dos capturas seguidas pueden colgar del mismo golpe: la segunda se cuenta desde la primera.
		found = found or (waiting > 0 and shots[waiting - 1][2] in ["pesado", "grito", "onda_sale", "definitiva"])
		if not found:
			return
		countdown = shot[1]
		if waiting > 0 and shots[waiting - 1][2] in ["pesado", "grito", "onda_sale", "definitiva"]:
			countdown = shot[1] - shots[waiting - 1][1]
	if countdown == 0:
		waiting += 1
		countdown = -1
		_shot(shot[2])
	else:
		countdown -= 1


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/arena_%s.png" % [dir, id])
	print("captura ", id)
