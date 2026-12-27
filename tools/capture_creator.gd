extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_creator.tscn  (no guarda nada)
## Fotografía el creador con los dos cuerpos, de cuerpo entero y de cara.


func _ready() -> void:
	var creator := (load("res://client/creator.tscn") as PackedScene).instantiate()
	add_child(creator)
	for sex: String in ["male", "female"]:
		if creator.hero.sex != sex:
			creator._set_sex(sex)
		for zoom: float in [0.0, 1.0]:
			creator.zoom = zoom
			creator._aim()
			await get_tree().create_timer(0.8).timeout
			await RenderingServer.frame_post_draw
			var name := "creator_%s%s.png" % ["hombre" if sex == "male" else "mujer", "_cara" if zoom > 0.0 else ""]
			get_viewport().get_texture().get_image().save_png(OS.get_environment("CAPTURE_DIR") + "/" + name)
	print("INFO llamadas %d" % (get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
	get_tree().quit()
