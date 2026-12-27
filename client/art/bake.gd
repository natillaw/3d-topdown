extends SceneTree
## Hornea las mallas redondeadas de personajes y espada, y la textura de pinceladas.
## Ejecutar tras cambiar un modelo:  godot --headless --path . -s res://client/art/bake.gd

const DIR := "res://client/art/baked"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for file in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + "/" + file)
	var start := Time.get_ticks_msec()
	var done := {}
	for sex: String in ["male", "female"]:
		var character := LowpolyCharacter.new()
		character.sex = sex
		root.add_child(character)
		character.build()
		for slot: String in LowpolyCharacter.SLOTS:
			character.equip(slot, "knight")
		for mi in character.meshes:
			var face := String(mi.name).begins_with("Face_")
			_bake(mi.mesh, ArtKit.MeshBake.ROUND_CREASE, not face, done)
			_bake(mi.mesh, ArtKit.MeshBake.ROUND_CREASE, false, done)  # versión ligera (habitantes)
		character.free()
	# Armas: todos los modelos sueltos de la carpeta que no son un cuerpo.
	for file in DirAccess.get_files_at("res://assets/models/lowpoly"):
		if not file.ends_with(".glb") or file.begins_with("lowpoly_"):
			continue
		var sword := (load("res://assets/models/lowpoly/" + file) as PackedScene).instantiate()
		for mi: MeshInstance3D in sword.find_children("*", "MeshInstance3D", true, false):
			_bake(mi.mesh, ArtKit.MeshBake.SMOOTH_CREASE, false, done)
		sword.free()
	var image := ArtKit.paint_strokes()
	ResourceSaver.save(image, DIR + "/brush.res")
	ResourceSaver.save(ArtKit.paint_noise(), DIR + "/noise.res", ResourceSaver.FLAG_COMPRESS)
	ResourceSaver.save(ArtKit.paint_cobbles(), DIR + "/cobbles.res", ResourceSaver.FLAG_COMPRESS)
	var bytes := 0
	for file in DirAccess.get_files_at(DIR):
		bytes += FileAccess.get_file_as_bytes(DIR + "/" + file).size()
	print("HORNEADO %d mallas, %.2f MB, %d ms" % [done.size(), bytes / 1048576.0, Time.get_ticks_msec() - start])
	quit()


func _bake(source: Mesh, crease: float, subdivide: bool, done: Dictionary) -> void:
	var id := ArtKit.bake_id(source, crease, subdivide)
	if done.has(id):
		return
	done[id] = true
	var mesh := ArtKit.MeshBake.treat(source, crease, subdivide)
	var error := ResourceSaver.save(mesh, "%s/%s.res" % [DIR, id], ResourceSaver.FLAG_COMPRESS)
	assert(error == OK)
