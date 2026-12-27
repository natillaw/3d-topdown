extends Node
## Un bot juega el duelo en red y guarda una captura.
## CAPTURE_DIR=... godot --path . res://tools/capture_duel.tscn -- --host|--join=127.0.0.1 [--lag=100]

var duel: Node
var tick := 0
var hits := 0
var who := "host"
var last_score: Array = [0, 0]


func _ready() -> void:
	var script := load("res://client/duel.gd") as GDScript
	var options := {"join": "", "lag": 0}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--join="):
			options["join"] = arg.trim_prefix("--join=")
			who = "guest"
		elif arg.begins_with("--lag="):
			options["lag"] = int(arg.trim_prefix("--lag="))
	script.set("options", options)
	duel = (load("res://client/duel.tscn") as PackedScene).instantiate()
	duel.scripted_input = _drive
	add_child(duel)


func _drive(message: InputMessage) -> void:
	tick += 1
	var rival: Dictionary = duel.state["rival"]
	if not rival.is_empty():
		var me: Dictionary = duel.state["player"]
		var to_foe := Vector2(rival["position"][0] - me["position"][0], rival["position"][1] - me["position"][1])
		message.aim_dir = to_foe.normalized()
		if to_foe.length() > 55.0:
			message.move_dir = to_foe.normalized()
		# El anfitrión ataca más a menudo, para que haya un ganador.
		message.actions = {"basic": tick % (35 if who == "host" else 90) == 0 and to_foe.length() < 90.0}
	if duel.state["score"] != last_score:
		last_score = duel.state["score"]
		print("%s ronda: marcador=%s en tick %d" % [who, last_score, tick])
		_shot()
	if tick == (4800 if who == "host" else 4500):
		print("%s marcador=%s vida=%.0f rival=%.0f error='%s'" % [who, duel.state["score"], duel.state["player"]["health"],
				rival.get("health", -1.0), duel.net.error])
		get_tree().quit()


func _shot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/duel_%s.png" % [OS.get_environment("CAPTURE_DIR"), who])
