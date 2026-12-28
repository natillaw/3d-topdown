extends Control
## Aviso de subida de nivel, «Talento por elegir» y la pantalla de talentos (T), en una pieza para cualquier escena.
##
## En el servidor (tras armar el estado):  inventory.serve(message.actions.get("inventory"), state)   # InventoryApi
## En la escena:
##   layer.add_child(level_ui)          # const LevelUi := preload("res://client/level_ui.gd")
##   level_ui.put_order(input)          # antes de mandar la entrada
##   level_ui.show_state(state)         # con el estado recibido
## Con `level_ui.is_open()` la escena no debe mover al personaje. T y Esc los atiende la propia pieza.

const LevelUpToast := preload("res://client/level_up_toast.gd")
const TalentPanel := preload("res://client/talent_panel.gd")

var panel := TalentPanel.new()
var toast := LevelUpToast.new()
var hint := Label.new()
var blocked := false  # hay otra pantalla abierta: T no hace nada
var _orders: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1280, 720)
	hint.text = "Talento por elegir (T)"
	hint.position = Vector2(14, 82)
	hint.visible = false
	hint.add_theme_color_override("font_color", Color("ffd47a"))
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_constant_override("outline_size", 4)
	hint.add_theme_color_override("font_outline_color", Color("101018"))
	add_child(hint)
	add_child(toast)
	add_child(panel)
	panel.order.connect(func(command: Dictionary) -> void: _orders.append(command))


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	panel.visible = not panel.visible and not blocked
	if panel.visible:
		hint.visible = false


## Mete en la entrada la orden pendiente, si la hay.
func put_order(input: Dictionary) -> void:
	if _orders.is_empty():
		return
	input["actions"] = (input["actions"] as Dictionary).duplicate()
	input["actions"]["inventory"] = _orders.pop_front()


func show_state(state: Dictionary) -> void:
	for event: Dictionary in state.get("events", []):
		if event["t"] == "level_up":
			toast.show_level(int(event["level"]), event["gains"], event["pick"])
	var view: Dictionary = (state.get("inventory", {}) as Dictionary).get("talents", {})
	if view.is_empty():
		return
	panel.show_state(view)
	hint.visible = not panel.visible and view["free"] > 0 and not (view["offer"] as Array).is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	if key == KEY_T or (key == KEY_ESCAPE and panel.visible):
		toggle()
	elif not panel.visible:
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()
