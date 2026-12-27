extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_creator.tscn  (no guarda nada)

func _ready() -> void:
	var creator := (load("res://client/creator.tscn") as PackedScene).instantiate()
	add_child(creator)
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("CAPTURE_DIR") + "/creator.png")
	get_tree().quit()
