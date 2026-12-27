class_name ArenaHud
extends CanvasLayer
## Barras, habilidades, mensajes y aviso de ataques fuera de la pantalla.

const SLOTS := [["M1", "Clic"], ["S1", "Q"], ["S2", "E"], ["S3", "R"], ["ULTIMATE", "F"]]

var _bars: Dictionary = {}
var _skills: Dictionary = {}
var _message: Label
var _message_left := 0.0
var _threat: Label
var _enemy_bar: ProgressBar


func _ready() -> void:
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -14
	add_child(bottom)
	for spec: Array in [["health", "Vida", Color(0.75, 0.18, 0.15)], ["rage", "Furia", Color(0.85, 0.5, 0.1)],
			["ult", "Definitiva", Color(0.35, 0.45, 0.85)]]:
		_bars[spec[0]] = _bar(bottom, spec[2], Vector2(460, 16))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_child(row)
	for spec: Array in SLOTS:
		_skills[spec[0]] = _slot(row, spec[1])
	_skills["block"] = _slot(row, "Clic der.")
	_skills["jump"] = _slot(row, "Espacio")

	var help := Label.new()
	help.text = "WASD moverse · cursor apuntar · clic atacar (mantener: golpe pesado) · clic der. bloquear\nEspacio saltar · Q E R habilidades · F definitiva · Esc menú"
	help.position = Vector2(14, 10)
	help.add_theme_font_size_override("font_size", 13)
	add_child(help)

	_enemy_bar = _bar(self, Color(0.7, 0.15, 0.12), Vector2(320, 12))
	_enemy_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_enemy_bar.position = Vector2(480, 58)

	_message = _big_label(22, Vector2(0, 190))
	_threat = _big_label(26, Vector2(0, 470))
	_threat.add_theme_color_override("font_color", Color(1, 0.35, 0.25))


func _big_label(size: int, at: Vector2) -> Label:
	var label := Label.new()
	label.position = at
	label.size = Vector2(1280, 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(label)
	return label


func _bar(parent: Node, color: Color, size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = size
	bar.size = size
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.6)
	bar.add_theme_stylebox_override("background", back)
	parent.add_child(bar)
	return bar


func _slot(row: HBoxContainer, key: String) -> Label:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(92, 46)
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	label.set_meta("key", key)
	panel.add_child(label)
	row.add_child(panel)
	return label


func say(text: String, seconds := 0.8) -> void:
	_message.text = text
	_message_left = seconds


func refresh(delta: float, me: Dictionary, foe: Dictionary, threat: String) -> void:
	_set_bar("health", me["health"], me["max_health"])
	_set_bar("rage", me["resource"], me["max_resource"])
	_set_bar("ult", me["ultimate"], 100.0)
	var skills: Dictionary = me["skills"]
	for slot: String in _skills:
		var label: Label = _skills[slot]
		var key: String = label.get_meta("key")
		if slot == "block":
			label.text = "%s\nBloqueo" % key
		elif slot == "jump":
			label.text = "%s\nSalto" % key
		elif skills.has(slot):
			var skill: Dictionary = skills[slot]
			var cooldown: float = skill["cooldown"]
			var ready: bool = cooldown <= 0.05 and me["resource"] >= skill["cost"]
			if slot == "ULTIMATE":
				ready = me["ultimate"] >= 100.0
			label.text = "%s\n%s" % [key, ("%.1f s" % cooldown) if cooldown > 0.05 else String(skill["name"])]
			label.modulate.a = 1.0 if ready else 0.45
	_enemy_bar.visible = not foe.is_empty() and bool(foe["alive"])
	if _enemy_bar.visible:
		_enemy_bar.max_value = foe["max_health"]
		_enemy_bar.value = foe["health"]
	_message_left = maxf(0.0, _message_left - delta)
	_message.visible = _message_left > 0.0
	_threat.text = threat


func _set_bar(id: String, value: float, maximum: float) -> void:
	var bar: ProgressBar = _bars[id]
	bar.max_value = maximum
	bar.value = value
