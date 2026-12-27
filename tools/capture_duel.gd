extends Node
## Un duelo en red jugado por dos guiones, con una hoja de cuadros del anfitrión.
## Anfitrión: CAPTURE_DIR=... godot --path . --position 12000,12000 --audio-driver Dummy res://tools/capture_duel.tscn -- --host
## Invitado:  godot --headless --path . res://tools/capture_duel.tscn -- --join=127.0.0.1 [--lag=100]

const KITS := {"host": {"S1": "charge", "S2": "ground_stomp", "S3": "piercing_thrust"},
		"guest": {"S1": "iron_counter", "S2": "war_cry", "S3": "whirlwind"}}
## Tick (desde que están los dos) -> botón. El anfitrión carga y remata; luego el invitado gira y el otro bloquea.
const PLANS := {"host": {40: "s1", 72: "s3", 130: "s2", 150: "basic", 215: "dodge"}, "guest": {200: "s3"}}
const LENGTH := 330
const EVERY := 8

var duel: Node
var tick := -1
var who := "host"
var frames: Array[Image] = []


func _ready() -> void:
	var options := {"join": "", "lag": 0}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--join="):
			options["join"] = arg.trim_prefix("--join=")
			who = "guest"
		elif arg.begins_with("--lag="):
			options["lag"] = int(arg.trim_prefix("--lag="))
	(load("res://client/duel.gd") as GDScript).set("options", options)
	duel = (load("res://client/duel.tscn") as PackedScene).instantiate()
	duel.scripted_input = _drive
	add_child(duel)


func _drive(message: InputMessage) -> void:
	message.kit = KITS[who]
	var rival: Dictionary = duel.state["rival"]
	if rival.is_empty():
		if tick >= LENGTH:
			get_tree().quit()  # el otro ya ha terminado
		return
	tick += 1
	var me: Dictionary = duel.state["player"]
	message.aim_dir = Vector2(rival["position"][0] - me["position"][0], rival["position"][1] - me["position"][1]).normalized()
	var far := Vector2(rival["position"][0] - me["position"][0], rival["position"][1] - me["position"][1]).length()
	if (tick < 40 and far > 160.0) or (tick > 100 and who == "host" and far > 60.0):
		message.move_dir = message.aim_dir
	for at: int in PLANS[who]:
		var length := 80 if PLANS[who][at] == "dodge" else 4
		if tick >= at and tick < at + length:
			message.actions[PLANS[who][at]] = true
	if who == "host" and tick >= 40 and tick % EVERY == 0:
		_shot()
	if tick == LENGTH:
		print("%s: vida=%.0f rival=%.0f kit=%s rival=%s error='%s'" % [who, me["health"], rival["health"],
				me["skills"]["S1"]["name"], rival["skills"]["S1"]["name"], duel.net.error])
		if who == "host":
			_save()
	if tick == LENGTH + (10 if who == "host" else 60):
		get_tree().quit()


func _shot() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if frames.is_empty():
		image.save_png("%s/duelo_pantalla.png" % OS.get_environment("CAPTURE_DIR"))
	var size := Vector2i(image.get_width() / 2, int(image.get_width() / 2.0 * 0.6))
	var cut := image.get_region(Rect2i((image.get_size() - size) / 2, size))
	cut.resize(360, 216)
	frames.append(cut)


func _save() -> void:
	var sheet := Image.create(360 * 6, 216 * ceili(frames.size() / 6.0), false, frames[0].get_format())
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(0, 0, 358, 214), Vector2i(i % 6 * 360, i / 6 * 216))
	sheet.save_png("%s/duelo.png" % OS.get_environment("CAPTURE_DIR"))
