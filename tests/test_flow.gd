extends SceneTree
## Recorre los cambios de escena: menú, creador, ciudad, arena y vuelta con Esc.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.set_environment("PIXELCOMBAT_PROGRESS", "user://test_flow_progress.json")
	OS.set_environment("PIXELCOMBAT_CHARACTER", "user://test_flow_character.json")  # nunca la partida real
	var failures := 0
	ProgressStore.choose_class("mage", ProgressStore.client_path())  # la arena tiene que entrar con ella
	for path: String in ["res://client/menu.tscn", "res://client/creator.tscn", "res://client/city.tscn", "res://client/arena.tscn"]:
		change_scene_to_file(path)
		for i in 30:
			await physics_frame
		var ok := current_scene != null and current_scene.scene_file_path == path
		print(("ok   " if ok else "FAIL ") + path)
		failures += 0 if ok else 1
	var mage: bool = current_scene.hero.class_id == "mage"
	print(("ok   " if mage else "FAIL ") + "la arena usa la clase de la partida")
	failures += 0 if mage else 1
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	for i in 10:
		await physics_frame
	var back := current_scene != null and current_scene.scene_file_path == "res://client/menu.tscn"
	print(("ok   " if back else "FAIL ") + "Esc vuelve al menú desde la arena")
	quit(1 if failures or not back else 0)
