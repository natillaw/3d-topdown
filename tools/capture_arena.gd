extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_arena.tscn  — juega solo y guarda capturas.

var arena: Node
var tick := 0
var shots := {}
var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	arena = load("res://client/arena.tscn").instantiate()
	arena.scripted_input = _drive
	add_child(arena)


func _drive(message: InputMessage) -> void:
	tick += 1
	var me: Dictionary = arena.state["player"]
	var feet := Vector2(me["position"][0], me["position"][1])
	var enemy: Dictionary = arena.state["enemies"][0]
	var to_foe := Vector2(enemy["position"][0], enemy["position"][1]) - feet
	message.aim_dir = to_foe.normalized()
	var telegraph: bool = enemy["state"] == EnemySim.State.TELEGRAPH
	if to_foe.length() > 60.0 and tick < 420:
		message.move_dir = to_foe.normalized()
	message.actions = {"basic": tick % 40 == 0 and to_foe.length() < 90.0}
	if tick == 250:
		message.actions["s3"] = true
	if tick > 420:
		message.move_dir = Vector2.ZERO
		message.actions = {"jump": tick == 470, "dodge": tick > 520 and tick < 600, "ultimate": tick == 890}
	var player: PlayerSim = arena.server.world.player
	if tick == 610:
		player.take_damage(99999.0)
	if tick == 880:
		player.ultimate_charge = 100.0
	if telegraph and enemy["telegraph"] > 0.5:
		_shot("aviso")
	if me["state"] == 1 and tick > 90:
		_shot("ataque")
	for moment: Array in [[40, "inicio"], [262, "onda"], [488, "salto"], [535, "bloqueo"], [720, "muerte"],
			[850, "revive"], [935, "definitiva"]]:
		if tick == moment[0]:
			_shot(moment[1])
	if tick == 960:
		get_tree().quit()


func _shot(id: String) -> void:
	if shots.has(id):
		return
	shots[id] = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/arena_%s.png" % [dir, id])
