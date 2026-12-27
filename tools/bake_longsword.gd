extends SceneTree
## Hornea solo la malla pintada de longsword.glb, con los mismos ajustes que ArtKit usa para lo que se lleva en la mano.
## godot --headless --path . -s res://tools/bake_longsword.gd


func _init() -> void:
	var sword := (load("res://assets/models/lowpoly/longsword.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in sword.find_children("*", "MeshInstance3D", true, false):
		var id := ArtKit.bake_id(mi.mesh, ArtKit.MeshBake.SMOOTH_CREASE, false)
		var mesh := ArtKit.MeshBake.treat(mi.mesh, ArtKit.MeshBake.SMOOTH_CREASE, false)
		var error := ResourceSaver.save(mesh, "res://client/art/baked/%s.res" % id, ResourceSaver.FLAG_COMPRESS)
		assert(error == OK)
		print("HORNEADO ", id)
	sword.free()
	quit()
