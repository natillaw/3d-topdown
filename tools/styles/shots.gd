extends Node
## Capturas fijas del diorama para las láminas (las monta tools/styles/sheets.py).
## CAPTURE_DIR=... godot --path . --position 12000,12000 --audio-driver Dummy res://tools/styles/shots.tscn

const Diorama := preload("res://tools/styles/diorama.gd")
const Scenery := preload("res://tools/styles/scenery.gd")

var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	for width: float in [0.0, 1.0, 1.5, 2.0]:
		var tag := "sin" if width == 0.0 else "%d" % int(width * 10)
		ArtKit.set_outline(width > 0.0, maxf(width, 0.1))
		await _shot("juego_" + tag, Vector2i(1280, 720), "game")
		await _shot("cerca_" + tag, Vector2i(568, 720), "close")
	ArtKit.set_outline(true)
	await _shot("detalle", Vector2i(900, 720), "detail")
	await _shot("enemigo", Vector2i(640, 720), "enemy")
	await _shot("noche", Vector2i(1280, 720), "game", 0.0)
	ArtKit.set_dapple(0.55)
	await _shot("moteado", Vector2i(1280, 720), "game")
	get_tree().quit()


func _shot(file: String, size: Vector2i, framing: String, day := 1.0) -> void:
	var view := Diorama.viewport(size)
	add_child(view)
	var diorama: Node3D = Diorama.new()
	view.add_child(diorama)
	diorama.build()
	diorama.art.set_day(day)
	for material in [ArtKit.material("water")]:
		material.set_shader_parameter("water_speed", 0.0)
	var cam: Camera3D = diorama.camera(framing != "game")
	if framing == "detail":
		cam.size = 0.82
		var head: Vector3 = diorama.hero.bone_position("Head")
		cam.position = head + Vector3.DOWN * 0.1 + cam.basis.z * 25.0
	elif framing == "enemy":
		cam.size = 2.2
		var basis := Basis.from_euler(Vector3(deg_to_rad(Diorama.PITCH), deg_to_rad(Diorama.YAW), 0))
		cam.transform = Transform3D(basis, diorama.enemy.position + Vector3.UP * 0.9 + basis.z * 25.0)
	cam.make_current()
	for i in 8:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s.png" % [dir, file])
	view.queue_free()
	await get_tree().process_frame
