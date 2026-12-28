class_name ArenaHud
extends CanvasLayer
## Vida, Furia, las cinco ranuras del kit, mensajes y aviso de ataques fuera de la pantalla.

const SLOTS := [["M2", "Mantén clic"], ["defence", "Clic der."], ["S1", "Q"], ["S2", "E"], ["S3", "R"]]
const PANEL := Color("17151e")
const TEXT := Color("f2ede4")
const DIM := Color("a9a3b3")
const GOLD := Color("ffc85e")

var _bars: Dictionary = {}
var _slots: Dictionary = {}
var _message: Label
var _message_left := 0.0
var _threat: Label
var _enemy_bar: ProgressBar
var _help: Label
var _class := "warrior"
var _resource := "Furia"

const RESOURCE_COLORS := {"rage": "d9822b", "energy": "c9b23a", "mana": "3f7fd6", "focus": "5bae39"}
const HELP := "WASD moverse · cursor apuntar · clic atacar (mantener: golpe pesado) · clic der. bloquear (justo a tiempo: parry)\nQ E R habilidades · Tab cambiar kit · Esc menú"


func _ready() -> void:
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -14
	add_child(bottom)
	_bars["health"] = _bar(bottom, Color("b8322b"), Vector2(490, 18), "Vida")
	_bars["rage"] = _bar(bottom, Color("d9822b"), Vector2(490, 16), "Furia")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	bottom.add_child(row)
	for spec: Array in SLOTS:
		_slots[spec[0]] = _slot(row, spec[1])

	_help = Label.new()
	_help.text = HELP
	_help.position = Vector2(14, 10)
	_help.add_theme_font_size_override("font_size", 13)
	_outlined(_help)
	add_child(_help)

	_enemy_bar = _bar(self, Color("b8322b"), Vector2(320, 12), "")
	_enemy_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_enemy_bar.position = Vector2(480, 58)

	_message = _big_label(22, Vector2(0, 190))
	_threat = _big_label(26, Vector2(0, 470))
	_threat.add_theme_color_override("font_color", Color("ff5a4a"))


func _outlined(label: Label) -> void:
	label.add_theme_color_override("font_color", TEXT)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", PANEL)


func _big_label(size: int, at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.size = Vector2(1280, 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	_outlined(label)
	add_child(label)
	return label


func _box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	return style


func _bar(parent: Node, color: Color, size: Vector2, title: String) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = size
	bar.size = size
	bar.show_percentage = false
	bar.add_theme_stylebox_override("fill", _box(color))
	bar.add_theme_stylebox_override("background", _box(Color(PANEL, 0.8)))
	parent.add_child(bar)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", TEXT)
	label.set_meta("title", title)
	bar.add_child(label)
	return bar


## Una ranura: tecla, nombre, coste y una cortina que baja mientras se recarga.
func _slot(row: HBoxContainer, key: String) -> Dictionary:
	var panel := Panel.new()
	panel.custom_minimum_size = Vector2(93, 62)
	panel.clip_contents = true
	panel.add_theme_stylebox_override("panel", _box(Color(PANEL, 0.88)))
	row.add_child(panel)
	var wait := ColorRect.new()
	wait.color = Color(0.0, 0.0, 0.0, 0.55)
	wait.size = Vector2(93, 0)
	panel.add_child(wait)
	var labels: Array[Label] = []
	for spec: Array in [[3, 11, DIM], [19, 14, TEXT], [41, 12, GOLD]]:
		var label := Label.new()
		label.position = Vector2(0, spec[0])
		label.size = Vector2(93, 18)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", spec[1])
		label.add_theme_color_override("font_color", spec[2])
		panel.add_child(label)
		labels.append(label)
	labels[0].text = key
	return {"panel": panel, "wait": wait, "name": labels[1], "note": labels[2]}


func say(text: String, seconds := 0.8) -> void:
	_message.text = text
	_message_left = seconds


func refresh(delta: float, me: Dictionary, foe: Dictionary, threat: String) -> void:
	if String(me.get("class", "warrior")) != _class:
		_set_class(me["class"])
	_set_bar("health", me["health"], me["max_health"])
	_set_bar("rage", me["resource"], me["max_resource"])
	for slot: String in _slots:
		var data: Dictionary = me["defence"] if slot == "defence" else me["skills"][slot]
		var parts: Dictionary = _slots[slot]
		var cooldown: float = data["cooldown"]
		var cost: float = data.get("cost", 0.0)
		var short: bool = me["resource"] < cost
		parts["name"].text = String(data["name"]).capitalize()
		parts["wait"].size.y = 62.0 * clampf(cooldown / maxf(float(data.get("wait", 1.0)), 0.01), 0.0, 1.0)
		if cooldown > 0.05:
			parts["note"].text = "%.1f s" % (cooldown / float(me.get("pace", 1.0)))  # en segundos de verdad
		elif slot == "defence":
			parts["note"].text = String(data["note"]) if not short else "Falta " + _resource
		elif slot == "M2" and me["charge"] > 0.0:
			parts["note"].text = "¡Lleno!" if me["charge"] >= 1.0 else "%d %%" % roundi(me["charge"] * 100.0)
		else:
			parts["note"].text = "%d %s" % [roundi(cost), _resource] if cost > 0.0 else "Gratis"
		parts["panel"].modulate.a = 0.55 if cooldown > 0.05 or short else 1.0
	_enemy_bar.visible = not foe.is_empty() and bool(foe["alive"]) and String(foe.get("kind", "")) != "dummy"
	if _enemy_bar.visible:
		_enemy_bar.max_value = foe["max_health"]
		_enemy_bar.value = foe["health"]
	_message_left = maxf(0.0, _message_left - delta)
	_message.visible = _message_left > 0.0
	_threat.text = threat


## Nombre y color del recurso y la línea de ayuda, de los datos de la clase (`help_es` y `resource`).
func _set_class(id: String) -> void:
	_class = id
	var def := ClassCatalog.class_def(id)
	_resource = ClassCatalog.resource_display(id)
	var bar: ProgressBar = _bars["rage"]
	bar.get_child(0).set_meta("title", _resource)
	bar.add_theme_stylebox_override("fill", _box(Color(RESOURCE_COLORS.get(def["resource"]["kind"], "d9822b"))))
	_help.text = String(def.get("help_es", HELP))


func _set_bar(id: String, value: float, maximum: float) -> void:
	var bar: ProgressBar = _bars[id]
	bar.max_value = maximum
	bar.value = value
	var label: Label = bar.get_child(0)
	label.text = "%s %d / %d" % [label.get_meta("title"), ceili(value), roundi(maximum)]
