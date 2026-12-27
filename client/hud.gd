class_name ArenaHud
extends CanvasLayer
## Interfaz de combate: retrato y barras, enemigo, minimapa, habilidades, mensajes y avisos.
## arena.gd y duel.gd usan `say()` y `refresh()`.

const UiTheme := preload("res://client/ui/ui_theme.gd")
const StatBar := preload("res://client/ui/stat_bar.gd")
const Portrait := preload("res://client/ui/portrait.gd")
const SkillIcon := preload("res://client/ui/skill_icon.gd")
const Minimap := preload("res://client/ui/minimap.gd")
const Pill := preload("res://client/ui/pill.gd")

## [ranura, tecla, icono, nombre por defecto]
const SLOTS := [["M1", "Clic", "combo", "Combo"], ["block", "Der.", "block", "Bloqueo"], ["S1", "Q", "charge", "Carga"],
	["S2", "E", "shout", "Grito"], ["S3", "R", "wave", "Onda"], ["ULTIMATE", "F", "ultimate", "Descenso"],
	["jump", "Espacio", "jump", "Salto"]]
const ENEMY_NAMES := {"bandit_swordsman": "Espadachín del Cuervo"}
const HELP := [["W A S D", "Moverse"], ["Cursor", "Apuntar"], ["Clic", "Atacar (mantener: golpe pesado)"],
	["Clic derecho", "Bloquear"], ["Espacio", "Saltar"], ["Q  E  R", "Habilidades"], ["F", "Definitiva"],
	["H", "Mostrar u ocultar esta ayuda"], ["Esc", "Volver al menú"]]

var _root := Control.new()
var _portrait := Portrait.new()
var _health := StatBar.new()
var _fury := StatBar.new()
var _ult := StatBar.new()
var _skills: Dictionary = {}
var _enemy := Control.new()
var _enemy_name := Label.new()
var _enemy_bar := StatBar.new()
var _enemy_key := ""
var _map := Minimap.new()
var _message := Pill.new()
var _message_left := 0.0
var _threat := Pill.new()
var _threat_time := 0.0
var _help: PanelContainer


func _ready() -> void:
	_root.theme = UiTheme.get_theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_player()
	_build_enemy()
	_build_skills()
	_build_map()
	_build_help()
	_message.position = Vector2(640, 204)
	_root.add_child(_message)
	_threat.font_size = 22
	_threat.fill = Color(0.42, 0.05, 0.04, 0.92)
	_threat.border = Color(1.0, 0.45, 0.30)
	_root.add_child(_threat)


func _panel(parent: Control, rect: Rect2, style: StyleBox) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel


func _label(parent: Control, text: String, rect: Rect2, size: int, color := UiTheme.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.clip_text = true
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label


func _place(parent: Control, node: Control, rect: Rect2) -> void:
	node.position = rect.position
	node.size = rect.size
	parent.add_child(node)


func _build_player() -> void:
	_panel(_root, Rect2(56, 14, 288, 92), UiTheme.box(UiTheme.NAVY, UiTheme.GOLD_DIM, 14))
	var saved := CharacterSave.load_character()
	_label(_root, String(saved["name"]), Rect2(112, 17, 224, 22), 16, UiTheme.GOLD.lightened(0.3))
	_health.trail = true
	_place(_root, _health, Rect2(108, 41, 226, 22))
	_fury.color = UiTheme.FURY.darkened(0.12)
	_fury.caption = "Furia"
	_place(_root, _fury, Rect2(108, 65, 226, 17))
	_ult.color = UiTheme.ULT.darkened(0.1)
	_ult.caption = "Definitiva"
	_ult.show_max = false
	_ult.suffix = " %"
	_place(_root, _ult, Rect2(100, 84, 234, 17))
	_place(_root, _portrait, Rect2(14, 16, 90, 90))


func _build_enemy() -> void:
	_place(_root, _enemy, Rect2(465, 8, 350, 62))
	_enemy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel(_enemy, Rect2(0, 0, 350, 62), UiTheme.box(UiTheme.NAVY, Color(0.75, 0.35, 0.28, 0.85), 14))
	_enemy_name = _label(_enemy, "", Rect2(12, 4, 326, 22), 16)
	_enemy_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_bar.trail = true
	_place(_enemy, _enemy_bar, Rect2(14, 30, 322, 22))
	_enemy.visible = false


func _build_skills() -> void:
	var row_width := SLOTS.size() * 70.0 + (SLOTS.size() - 1) * 8.0
	var x := (1280.0 - row_width) / 2.0
	_panel(_root, Rect2(x - 12, 614, row_width + 24, 100), UiTheme.box(Color(UiTheme.NAVY, 0.78), UiTheme.GOLD_DIM, 16))
	for spec: Array in SLOTS:
		var slot := SkillIcon.new()
		slot.key = spec[1]
		slot.icon = spec[2]
		slot.title = spec[3]
		_place(_root, slot, Rect2(x, 616, 70, 92))
		_skills[spec[0]] = slot
		x += 78.0


func _build_map() -> void:
	_map.diameter = 156.0
	_map.place = "Arena"
	_place(_root, _map, Rect2(1280 - 156 - 16, 12, 156, 156 + Minimap.TITLE))
	var shapes: Array = []
	for platform: Dictionary in LocalServer.PLATFORMS:
		var high: bool = platform["height"] > 40.0
		shapes.append({"kind": "platform", "rect": platform["rect"],
				"color": Color(0.70, 0.66, 0.56) if high else Color(0.52, 0.49, 0.43)})
	_map.set_world(LocalServer.ARENA.size, shapes)


func _build_help() -> void:
	var hint := PanelContainer.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.NAVY, 0.75), UiTheme.GOLD_DIM, 13, 1, 12.0))
	hint.position = Vector2(14, 680)
	_root.add_child(hint)
	var text := Label.new()
	text.text = "H: controles"
	text.add_theme_font_size_override("font_size", 13)
	hint.add_child(text)

	_help = PanelContainer.new()
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.position = Vector2(14, 236)
	_help.visible = false
	_root.add_child(_help)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	_help.add_child(list)
	var title := Label.new()
	title.text = "Controles"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", UiTheme.GOLD.lightened(0.2))
	list.add_child(title)
	list.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	list.add_child(grid)
	for row: Array in HELP:
		for i in 2:
			var cell := Label.new()
			cell.text = row[i]
			cell.add_theme_font_size_override("font_size", 14)
			if i == 0:
				cell.add_theme_color_override("font_color", UiTheme.GOLD.lightened(0.2))
			grid.add_child(cell)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H:
		toggle_help()


func toggle_help() -> void:
	_help.visible = not _help.visible


func say(text: String, seconds := 0.8) -> void:
	_message.show_text(text)
	_message.modulate.a = 1.0
	_message_left = seconds


func refresh(delta: float, me: Dictionary, foe: Dictionary, threat: String) -> void:
	var fury: float = me.get("resource", 0.0)
	var ultimate: float = me.get("ultimate", 0.0)
	_health.set_value(me.get("health", 0.0), me.get("max_health", 1.0))
	_fury.set_value(fury, me.get("max_resource", 100.0))
	_ult.set_value(floorf(ultimate), 100.0)
	_portrait.level = int(me.get("level", 0))
	_refresh_skills(me, fury, ultimate)
	_refresh_enemy(foe)
	_refresh_map(me, foe)

	if _message_left > 0.0:
		_message_left -= delta
		_message.modulate.a = clampf(_message_left / 0.25, 0.0, 1.0)
		if _message_left <= 0.0:
			_message.show_text("")
	if threat.is_empty():
		_threat.show_text("")
		_threat_time = 0.0
	else:
		# El texto trae la flecha del lado; aquí se dibuja en el borde correspondiente.
		var side := -1 if threat.begins_with("◀") else 1
		_threat_time += delta
		_threat.show_text(threat.replace("◀", "").replace("▶", "").strip_edges(), side)
		_threat.position = Vector2(640.0 + side * 540.0, 360.0)
		_threat.scale = Vector2.ONE * (1.0 + 0.06 * sin(_threat_time * 12.0))


func _refresh_skills(me: Dictionary, fury: float, ultimate: float) -> void:
	var skills: Dictionary = me.get("skills", {})
	for id: String in _skills:
		var slot: SkillIcon = _skills[id]
		if id == "block":
			slot.set_state(0.0, true, me.get("blocking", false))
		elif id == "jump":
			slot.set_state(0.0, true, me.get("airborne", false))
		elif skills.has(id):
			var skill: Dictionary = skills[id]
			var title := String(skill.get("name", "")).to_lower().capitalize()
			if not title.is_empty() and title != slot.title:
				slot.title = title
				slot.queue_redraw()
			var charge := clampf(ultimate / 100.0, 0.0, 1.0) if id == "ULTIMATE" else -1.0
			slot.set_state(skill.get("cooldown", 0.0), fury >= float(skill.get("cost", 0.0)), false, charge)
		else:
			slot.set_state(0.0, false)


func _refresh_enemy(foe: Dictionary) -> void:
	_enemy.visible = not foe.is_empty() and bool(foe.get("alive", false))
	if not _enemy.visible:
		_enemy_bar.reset()
		return
	var id := String(foe.get("id", ""))
	var title: String = ENEMY_NAMES.get(id, id.capitalize() if not id.is_empty() else "Rival")
	if foe.has("level"):
		title += "  ·  Nv. %d" % int(foe["level"])
	if title != _enemy_key:
		_enemy_key = title
		_enemy_name.text = title
		_enemy_bar.reset()
	_enemy_bar.set_value(foe.get("health", 0.0), foe.get("max_health", 1.0))


func _refresh_map(me: Dictionary, foe: Dictionary) -> void:
	if me.has("position"):
		var aim: Array = me.get("aim", [0.0, -1.0])
		_map.set_player(Vector2(me["position"][0], me["position"][1]), Vector2(aim[0], aim[1]))
	var points: Array = []
	if foe.has("position") and foe.get("alive", false):
		points.append({"position": Vector2(foe["position"][0], foe["position"][1]).round(), "type": "enemy"})
	_map.set_points(points)
