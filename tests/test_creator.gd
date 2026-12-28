extends SceneTree
## godot --headless --path . -s res://tests/test_creator.gd  (rutas propias: no toca el guardado)

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Rutas propias: ni el personaje ni el progreso del dueño se tocan.
	OS.set_environment("PIXELCOMBAT_CHARACTER", "user://test_creator_character.json")
	OS.set_environment("PIXELCOMBAT_PROGRESS", "user://test_creator_progress.json")
	var path := ProgressStore.client_path()
	_wipe()
	var creator := _open()
	await process_frame
	creator._set_sex("female")
	creator.hero.hair = "coleta"
	creator._name.text = "Prueba"
	check(creator.class_id == "warrior" and creator._skills.get_child_count() == 5, "empieza en guerrero, con sus cinco botones")
	creator.set_class("mage")
	check(creator._skills.get_child_count() == 5 and not creator._phrase.text.is_empty(), "el mago enseña su frase y sus botones")
	creator.save()
	var data := CharacterSave.load_character()
	check(data["name"] == "Prueba" and data["sex"] == "female" and data["hair"] == "coleta", "guarda nombre, género y pelo")
	var state := ProgressStore.read(path)
	var worn: Dictionary = state["progress"]["mage"]["equipment"]
	check(state["class_id"] == "mage" and worn["weapon"]["id"] == "oak_staff" and worn["head"]["id"] == "cloth_hood",
			"guarda la clase con su arma y sus piezas puestas")
	check(not state["progress"].has("warrior") and state["bag"].is_empty(), "un personaje nuevo no arrastra piezas de guerrero")
	creator.free()

	creator = _open()
	await process_frame
	check(creator.class_id == "mage", "la pantalla de personaje abre con la clase guardada")
	creator.set_class("rogue")
	creator.save()
	state = ProgressStore.read(path)
	check(state["class_id"] == "rogue" and state["progress"]["rogue"]["equipment"]["weapon"]["id"] == "hunting_knife",
			"cambiar de clase da sus piezas la primera vez")
	creator.set_class("mage")
	creator.save()
	var again := ProgressStore.read(path)
	check(again["class_id"] == "mage" and again["bag"].size() == state["bag"].size(), "volver a una clase no vuelve a dar piezas")
	creator.free()
	_wipe()
	quit(1 if failures else 0)


func _open() -> Node:
	var creator: Node = (load("res://client/creator.tscn") as PackedScene).instantiate()
	root.add_child(creator)
	return creator


func _wipe() -> void:
	for path: String in ["user://test_creator_character.json", "user://test_creator_progress.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
