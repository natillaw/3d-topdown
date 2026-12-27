extends Node
## Diorama en vivo. Teclas 1-5 cambian de estilo, P alterna proporciones, C cambia de cámara.

const Diorama := preload("res://tools/styles/diorama.gd")
const Presets := preload("res://tools/styles/style_presets.gd")
const PROPORTIONS := ["Realista", "Heroico"]

var index := 0
var proportion := 0
var close := false
var view: SubViewport
var screen: Control
var label: Label


func _ready() -> void:
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	var back := ColorRect.new()
	back.color = Color("16141c")
	back.size = Vector2(1280, 720)
	add_child(back)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.z_index = 1
	add_child(label)
	_rebuild()


func _rebuild() -> void:
	if view:
		view.queue_free()
		screen.queue_free()
	var size := Vector2i(568, 720) if close else Vector2i(1280, 720)
	view = Diorama.viewport(index, size)
	add_child(view)
	var diorama: Node3D = Diorama.new()
	view.add_child(diorama)
	diorama.build(index, PROPORTIONS[proportion])
	if close and diorama._outline:
		diorama._outline.set_shader_parameter("width", diorama.style.outline.close)
		diorama._face_outline().set_shader_parameter("width", 0.6)
	diorama.camera(close).make_current()
	screen = diorama.display(view, Vector2(size))
	screen.position.x = (1280 - size.x) / 2.0
	add_child(screen)
	label.text = "%d · %s   |   %s   |   1-5 estilo · P proporciones · C cámara" % [
			index + 1, Presets.STYLES[index].name, PROPORTIONS[proportion]]


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode >= KEY_1 and key.keycode < KEY_1 + Presets.STYLES.size():
		index = key.keycode - KEY_1
	elif key.keycode == KEY_P:
		proportion = (proportion + 1) % PROPORTIONS.size()
	elif key.keycode == KEY_C:
		close = not close
	else:
		return
	_rebuild()
