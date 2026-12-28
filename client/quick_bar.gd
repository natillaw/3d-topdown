extends HBoxContainer
## Las tres teclas rápidas del piso (1 vida, 2 recurso, 3 comida), junto a las habilidades: icono, tecla, cuántas
## quedan y la recarga. Apagada si no llevas nada. Solo dibuja state["quick"] (net/floor_server.gd).

const SIDE := Vector2(58, 62)
const SLOTS := [["health", "1", "Vida", "c8463c"], ["resource", "2", "Recurso", "4a86d8"], ["food", "3", "Comida", "c8a46a"]]

var _state: Dictionary = {}


func _init() -> void:
	add_theme_constant_override("separation", 6)
	position = Vector2(895, 720 - 14 - 62)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec: Array in SLOTS:
		var slot := Control.new()
		slot.custom_minimum_size = SIDE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.draw.connect(_draw_slot.bind(slot, spec))
		add_child(slot)


func show_state(state: Dictionary) -> void:
	_state = state
	for slot: Control in get_children():
		slot.queue_redraw()


func _draw_slot(slot: Control, spec: Array) -> void:
	var data: Dictionary = _state.get(spec[0], {"count": 0, "wait": 0.0, "total": 1.0})
	var have := int(data["count"]) > 0
	var fade := 1.0 if have else 0.35
	var font := slot.get_theme_default_font()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(ArenaHud.PANEL, 0.88)
	box.set_corner_radius_all(4)
	slot.draw_style_box(box, Rect2(Vector2.ZERO, SIDE))
	var centre := Vector2(SIDE.x * 0.5, 34)
	slot.draw_circle(centre + Vector2(0, 3), 11.0, Color(Color(spec[3]), fade))
	slot.draw_rect(Rect2(centre + Vector2(-4, -15), Vector2(8, 9)), Color(Color("e8dcc0"), fade))
	slot.draw_string(font, Vector2(5, 13), spec[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(ArenaHud.GOLD, fade))
	slot.draw_string(font, Vector2(0, 58), "×%d" % data["count"] if have else spec[2], HORIZONTAL_ALIGNMENT_CENTER, SIDE.x, 11,
			Color(ArenaHud.TEXT, maxf(fade, 0.5)))
	var wait := float(data["wait"])
	if have and wait > 0.05:
		var height := SIDE.y * clampf(wait / maxf(float(data["total"]), 0.01), 0.0, 1.0)
		slot.draw_rect(Rect2(0, 0, SIDE.x, height), Color(0, 0, 0, 0.6))
		slot.draw_string(font, Vector2(0, 40), "%.0f s" % ceilf(wait), HORIZONTAL_ALIGNMENT_CENTER, SIDE.x, 14, ArenaHud.TEXT)
