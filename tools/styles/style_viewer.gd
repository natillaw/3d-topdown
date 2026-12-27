extends Node
## Visor del estilo: C de cerca, O contorno, N día/noche, L sombra de hojas, Esc salir.
## godot --path . res://tools/styles/style_viewer.tscn

const Diorama := preload("res://tools/styles/diorama.gd")

var diorama: Node3D
var cameras: Array = []
var close := false
var outline := true
var night := false
var dapple := false


func _ready() -> void:
	var view := Diorama.viewport(Vector2i(1280, 720))
	add_child(view)
	diorama = Diorama.new()
	view.add_child(diorama)
	diorama.build()
	cameras = [diorama.camera(false), diorama.camera(true)]
	cameras[0].make_current()
	var screen := TextureRect.new()
	screen.texture = view.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	var help := Label.new()
	help.text = "C: de cerca · O: contorno · N: día/noche · L: sombra de hojas · Esc: salir"
	help.position = Vector2(12, 8)
	help.add_theme_constant_override("outline_size", 6)
	add_child(help)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_C:
			close = not close
			cameras[int(close)].make_current()
		KEY_O:
			outline = not outline
			ArtKit.set_outline(outline)
		KEY_N:
			night = not night
			diorama.art.set_day(0.0 if night else 1.0)
		KEY_L:
			dapple = not dapple
			ArtKit.set_dapple(0.55 if dapple else 0.0)
		KEY_ESCAPE:
			get_tree().quit()
