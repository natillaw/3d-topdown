extends Node
## Primeros planos de piel, cara y armadura (distancia del creador) y vista a tamaño de juego.
## CAPTURE_DIR=... TAG=antes godot ... res://tools/styles/closeup.tscn   (SHADOWS=0 sin sombras propias)

const Diorama := preload("res://tools/styles/diorama.gd")


func _ready() -> void:
	var tag := OS.get_environment("TAG")
	await _shot(tag + "_cerca", Vector2i(1280, 720), false)
	await _shot(tag + "_juego", Vector2i(640, 360), true)
	get_tree().quit()


func _shot(file: String, size: Vector2i, game: bool) -> void:
	var view := Diorama.viewport(size)
	add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	var art := ArtKit.environment(1.0)
	world.add_child(art)
	art.sun.shadow_enabled = OS.get_environment("SHADOWS") != "0"
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	ground.material_override = ArtKit.material("grass_flat")
	world.add_child(ground)
	var right := Vector3(1, 0, -1).normalized()
	# [sexo, piezas, posición, giro respecto a mirar a cámara]
	var people := [["male", [], -1.65, 10], ["male", LowpolyCharacter.SLOTS, -0.55, -25],
			["male", LowpolyCharacter.SLOTS, 0.55, 165], ["female", [], 1.65, 10]]
	for entry: Array in people:
		var c := Fighter.new()
		c.sex = entry[0]
		c.face = "joven"
		c.hair = "peinado" if entry[0] == "male" else "coleta"
		c.beard = "corta" if entry[0] == "male" else "sin"
		world.add_child(c)
		c.build()
		for slot: String in entry[1]:
			c.equip(slot, "knight")
		c.arm()
		ArtKit.apply_character(c)
		c.position = right * float(entry[2]) * 0.82
		c.rotation.y = deg_to_rad(45.0 + float(entry[3]))
		c.set_process(false)
		c.player.play("ual1/Idle")
		c.player.seek(0.4, true)
		c.player.speed_scale = 0.0
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 9.75 if game else 1.9
	var basis := Basis.from_euler(Vector3(deg_to_rad(-35.264 if game else -8.0), deg_to_rad(45.0), 0))
	cam.transform = Transform3D(basis, Vector3(0, 0.8 if game else 1.0, 0) + basis.z * 25.0)
	world.add_child(cam)
	cam.make_current()
	for i in 8:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("CAPTURE_DIR"), file])
	view.queue_free()
	await get_tree().process_frame
