extends RefCounted
## Cambia de escena con una pantalla de "Cargando…" mientras se construye la siguiente.


static func change_scene(tree: SceneTree, path: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var back := ColorRect.new()
	back.color = Color("17151e")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var label := Label.new()
	label.text = "Cargando…"
	label.add_theme_font_size_override("font_size", 26)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	layer.add_child(label)
	tree.root.add_child(layer)
	for i in 2:  # que llegue a verse antes de bloquear
		await tree.process_frame
	tree.change_scene_to_file(path)
	for i in 3:
		await tree.process_frame
	layer.queue_free()
