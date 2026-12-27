extends SceneTree
## godot --headless --path . -s res://tests/test_creator.gd  (conserva el guardado que hubiera)

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var backup := FileAccess.get_file_as_bytes(CharacterSave.PATH) if CharacterSave.exists() else PackedByteArray()
	var creator: Node = (load("res://client/creator.tscn") as PackedScene).instantiate()
	root.add_child(creator)
	await process_frame
	creator._set_sex("female")
	creator.hero.hair = "coleta"
	creator.hero.equip("chest", "")
	creator.hero.equip("head", "knight")
	creator._name.text = "Prueba"
	creator.save()
	var data := CharacterSave.load_character()
	check(data["name"] == "Prueba" and data["sex"] == "female" and data["hair"] == "coleta", "guarda nombre, género y pelo")
	check("head" in data["gear"] and not "chest" in data["gear"], "guarda las piezas puestas: %s" % [data["gear"]])
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CharacterSave.PATH))
	else:
		FileAccess.open(CharacterSave.PATH, FileAccess.WRITE).store_buffer(backup)
	quit(1 if failures else 0)
