extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_city.tscn — recorre la ciudad, mide FPS y guarda capturas.

# [nombre, punto en casillas, pulsar E]
const STOPS := [["entrada", Vector2(42.5, 57.0), false], ["plaza", Vector2(42.5, 35.0), false],
	["herreria", Vector2(22.0, 29.6), true], ["bardo", Vector2(47.5, 29.6), true], ["torre", Vector2(42.5, 17.5), false],
	["edificio_tapa", Vector2(19.5, 25.5), false]]

var city: Node
var frame := 0
var stop := 0
var dir := OS.get_environment("CAPTURE_DIR")
var frames := 0
var usec := 0


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var started := Time.get_ticks_msec()
	city = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = _drive
	add_child(city)
	print("carga %d ms" % (Time.get_ticks_msec() - started))


func _drive() -> Dictionary:
	var message := InputMessage.new()
	var phase := frame % 120
	if phase == 0 and stop < STOPS.size():
		city.server.world.player.position = (STOPS[stop][1] as Vector2) * 32.0
	message.actions = {"interact": stop < STOPS.size() and STOPS[stop][2] and phase == 20}
	if stop == STOPS.size():  # tramo final andando por la calle, para medir
		message.move_dir = Vector2.RIGHT
	frame += 1
	if phase == 100 and stop < STOPS.size():
		_shot(STOPS[stop][0])
	if phase == 119:
		stop += 1
	if stop == STOPS.size() and frame == STOPS.size() * 120 + 1:
		city.server.world.player.position = Vector2(10.0, 31.5) * 32.0
	if frame == STOPS.size() * 120 + 600:
		print("FPS medio andando: %.0f" % (frames / (usec / 1e6)))
		get_tree().quit()
	return message.to_dict()


func _process(delta: float) -> void:
	if stop >= STOPS.size() and frame > STOPS.size() * 120 + 30:
		frames += 1
		usec += int(delta * 1e6)


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/city_%s.png" % [dir, id])
