class_name KitPanel
extends PanelContainer
## Elección del kit antes de pelear: una variante por tecla y, en práctica, con quién. Se recuerda durante la sesión
## (no se guarda en la partida) y viaja al servidor en la entrada.

signal closed

const KEYS := {"S1": "Q", "S2": "E", "S3": "R"}
const RIVALS := [["dummy", "Muñeco", "No muere ni pega. Para probar combos."], ["bandit", "Bandido", "Espadachín que pelea en serio."]]

## clase:ranura -> id de la variante elegida.
static var kit := {}
static var hero_class := "warrior"
static var practice := "dummy"

var with_rival := true
var _buttons: Array[Array] = []  # [botón, elegido: Callable]


## Lo elegido, completo: lo que falte es la variante A.
static func chosen() -> Dictionary:
	var out := {}
	var variants: Dictionary = ClassCatalog.class_def(hero_class)["variants"]
	for slot: String in variants:
		var picked := String(kit.get(hero_class + ":" + slot, ""))
		out[slot] = picked if (variants[slot] as Array).has(picked) else String(variants[slot][0])
	return out


func _ready() -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = Color("17151ef0")
	back.set_corner_radius_all(10)
	back.set_content_margin_all(22)
	add_theme_stylebox_override("panel", back)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_build()


func _build() -> void:
	for child in get_children():
		child.queue_free()
	_buttons = []
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_text(box, "Elige tu clase y tu kit", 24, Color("ffc85e"))
	var classes := _row(box, "")
	for id: String in ClassCatalog.all_ids():
		var title := ClassCatalog.display_name(id)
		var ready_now := LocalServer.class_ready(id)
		_option(classes, title, "" if ready_now else "Pronto", func() -> void:
				hero_class = id
				_build.call_deferred(), func() -> bool: return hero_class == id)
		var button: Button = _buttons.back()[0]
		button.disabled = not ready_now
		button.custom_minimum_size = Vector2(173, 46)
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.text = title if ready_now else title + "\nPronto"
	var variants: Dictionary = ClassCatalog.class_def(hero_class)["variants"]
	for slot: String in variants:
		var row := _row(box, KEYS[slot])
		for id: String in variants[slot]:
			var skill := SkillCatalog.skill(StringName(id))
			_option(row, "%s · %s" % [String(skill["hud_label_es"]).capitalize(), skill["role"]], skill["description"],
					func() -> void: kit[hero_class + ":" + slot] = id, func() -> bool: return chosen()[slot] == id)
	if with_rival:
		var row := _row(box, "Con")
		for rival: Array in RIVALS:
			_option(row, rival[1], rival[2], func() -> void: practice = rival[0], func() -> bool: return practice == rival[0])
	var go := Button.new()
	go.text = "Empezar" if with_rival else "Listo"
	go.custom_minimum_size.y = 42
	go.focus_mode = Control.FOCUS_NONE
	var gold := StyleBoxFlat.new()
	gold.bg_color = Color("ffc85e")
	gold.set_corner_radius_all(6)
	for state: String in ["normal", "hover", "pressed"]:
		go.add_theme_stylebox_override(state, gold)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		go.add_theme_color_override(state, Color("17151e"))
	go.pressed.connect(close)
	box.add_child(go)
	_text(box, "Tab: volver a esta pantalla · Esc: menú", 13, Color("a9a3b3"))
	_refresh()


func close() -> void:
	visible = false
	closed.emit()


func _row(box: VBoxContainer, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_text(row, key, 20, Color("ffc85e")).custom_minimum_size.x = 44
	return row


func _text(parent: Node, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(label)
	return label


func _option(row: HBoxContainer, title: String, line: String, pick: Callable, picked: Callable) -> void:
	var button := Button.new()
	button.text = "%s\n%s" % [title, line]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = Vector2(350, 78)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(func() -> void:
		pick.call()
		_refresh())
	row.add_child(button)
	_buttons.append([button, picked])


func _refresh() -> void:
	for entry in _buttons:
		var button: Button = entry[0]
		var on: bool = entry[1].call()
		var style := StyleBoxFlat.new()
		style.bg_color = Color("3a3130") if on else Color("25222f")
		style.border_color = Color("ffc85e") if on else Color("3b3747")
		style.set_border_width_all(2)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(10)
		for state: String in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, style)
		for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(state, Color("f2ede4") if on else Color("a9a3b3"))
