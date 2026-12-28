extends Control
## Talentos: con un punto libre se elige uno de los ofrecidos; debajo, los ya cogidos. Solo dibuja lo que manda el
## servidor (InventoryApi.snapshot()["talents"]) y pide la elección con `order`.

signal order(command: Dictionary)

const UiTheme := preload("res://client/ui/ui_theme.gd")

const FRAME := Rect2(190, 90, 900, 540)
const CARD := Vector2(270, 250)
const CARD_AT := Vector2(220, 190)
const STEP := 285.0

var _state: Dictionary = {}
var _cards: Array = []  # por carta: {name, text, button}
var _ids: Array = []
var forget := Button.new()  # olvidar y volver a elegir, pagando al maestro (solo en la ciudad)


func _init() -> void:
	size = Vector2(1280, 720)
	theme = UiTheme.get_theme()
	visible = false
	for i in 3:
		var at := CARD_AT + Vector2(i * STEP, 0)
		var title := _label(at + Vector2(10, 98), Vector2(CARD.x - 20, 56), 21, UiTheme.TEXT)
		var text := _label(at + Vector2(16, 160), Vector2(CARD.x - 32, 84), 15, UiTheme.MUTED)
		var button := Button.new()
		button.text = "Elegir"
		button.position = at + Vector2(60, CARD.y + 8)
		button.size = Vector2(150, 34)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: choose(i))
		add_child(button)
		_cards.append({"name": title, "text": text, "button": button})
	forget.position = Vector2(820, 582)
	forget.size = Vector2(240, 34)
	forget.focus_mode = Control.FOCUS_NONE
	forget.visible = false
	forget.pressed.connect(func() -> void: order.emit({"op": "respec"}))
	add_child(forget)
	var close := Button.new()
	close.text = "Cerrar (T)"
	close.focus_mode = Control.FOCUS_NONE
	close.position = Vector2(958, 108)
	close.pressed.connect(func() -> void: visible = false)
	add_child(close)


func _label(at: Vector2, box: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = at
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size = box
	label.custom_minimum_size = Vector2(box.x, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


func show_state(state: Dictionary) -> void:
	if state == _state:
		return
	_state = state
	_ids = (state["offer"] as Array).map(func(e: Dictionary) -> String: return e["id"])
	for i in _cards.size():
		var card: Dictionary = _cards[i]
		var shown := i < _ids.size()
		for node: Control in card.values():
			node.visible = shown
		if shown:
			var entry: Dictionary = state["offer"][i]
			(card["name"] as Label).text = entry["name"]
			(card["text"] as Label).text = "\n".join(entry["lines"])
	var cost: int = state.get("respec_cost", 0)
	forget.visible = state.get("in_city", false) and cost > 0
	forget.text = "Olvidar · %d de oro" % cost
	forget.disabled = int(state.get("gold", 0)) < cost
	forget.tooltip_text = "Te falta oro para pagar al maestro." if forget.disabled else "Pagas al maestro y vuelves a elegir todos tus talentos."
	queue_redraw()


## Elige la carta `i` (la usa también la captura).
func choose(i: int) -> void:
	if i < _ids.size():
		order.emit({"op": "talent", "id": _ids[i]})


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.6))
	draw_style_box(UiTheme.box(UiTheme.NAVY, UiTheme.GOLD_DIM, 16, 2), FRAME)
	if _state.is_empty():
		return
	UiTheme.text(self, Vector2(220, 134), "Talentos", 26, UiTheme.TEXT)
	var free: int = _state["free"]
	var head := "Elige uno (%s %d)." % ["te queda" if free == 1 else "te quedan", free] if free > 0 and not _ids.is_empty() else (
			"Nada que elegir: el siguiente llega al nivel %d." % _state["next"] if _state["next"] > 0 else "Nada que elegir por ahora.")
	UiTheme.text(self, Vector2(220, 170), head, 16, UiTheme.GOLD if free > 0 else UiTheme.MUTED)
	for i in _ids.size():
		var at := CARD_AT + Vector2(i * STEP, 0)
		draw_style_box(UiTheme.box(Color(1, 1, 1, 0.04), UiTheme.GOLD_DIM, 12, 1), Rect2(at, CARD))
		_icon(String(_state["offer"][i].get("icon", "star")), at + Vector2(CARD.x * 0.5, 54))
	draw_line(Vector2(220, 500), Vector2(1060, 500), UiTheme.GOLD_DIM, 1.0)
	UiTheme.text(self, Vector2(220, 522), "Cogidos", 15, UiTheme.MUTED)
	var taken: Array = _state["taken"]
	for i in mini(taken.size(), 8):
		var at := Vector2(220 + 425 * (i / 4), 546 + 21 * (i % 4))
		var entry: Dictionary = taken[i]
		UiTheme.text(self, at, "%s: %s" % [entry["name"], ", ".join(entry["lines"])], 13, UiTheme.TEXT)
	if taken.is_empty():
		UiTheme.text(self, Vector2(220, 546), "Todavía ninguno.", 13, UiTheme.MUTED)


## Icono dibujado, en un círculo de 36 px de radio.
func _icon(name: String, c: Vector2) -> void:
	var gold := UiTheme.GOLD
	draw_circle(c, 36.0, Color(0, 0, 0, 0.35))
	draw_arc(c, 36.0, 0.0, TAU, 40, UiTheme.GOLD_DIM, 2.0, true)
	var shape := func(points: Array) -> void:
		draw_colored_polygon(PackedVector2Array(points.map(func(p: Vector2) -> Vector2: return c + p)), gold)
	match name:
		"wave":
			for r: float in [9.0, 18.0, 27.0]:
				draw_arc(c + Vector2(0, 10), r, PI * 1.15, PI * 1.85, 16, gold, 4.0, true)
		"slash", "sword", "axe":
			shape.call([Vector2(20, -22), Vector2(23, -13), Vector2(-9, 16), Vector2(-15, 10)])
			draw_line(c + Vector2(-18, 5), c + Vector2(-5, 20), gold, 5.0, true)
			draw_line(c + Vector2(-13, 14), c + Vector2(-21, 22), gold, 6.0, true)
		"drop":
			shape.call([Vector2(0, -24), Vector2(12, 0), Vector2(-12, 0)])
			draw_circle(c + Vector2(0, 7), 14.0, gold)
		"shield":
			shape.call([Vector2(-18, -20), Vector2(18, -20), Vector2(15, 6), Vector2(0, 23), Vector2(-15, 6)])
		"eye":
			shape.call([Vector2(-25, 0), Vector2(-9, -13), Vector2(9, -13), Vector2(25, 0), Vector2(9, 13), Vector2(-9, 13)])
			draw_circle(c, 9.0, Color("101018"))
			draw_circle(c, 3.5, gold)
		"snow":
			for k in 3:
				var dir := Vector2.from_angle(PI / 3.0 * k + PI / 2.0) * 23.0
				draw_line(c - dir, c + dir, gold, 4.0, true)
				for end: float in [-1.0, 1.0]:
					for side: float in [-0.7, 0.7]:
						draw_line(c + dir * end * 0.62, c + dir * end * 0.62 + (dir * end).rotated(side) * 0.3, gold, 2.5, true)
		"skull":
			draw_circle(c + Vector2(0, -5), 17.0, gold)
			draw_rect(Rect2(c + Vector2(-9, 8), Vector2(18, 12)), gold)
			for x: float in [-7.0, 7.0]:
				draw_circle(c + Vector2(x, -4), 4.5, Color("101018"))
		_:  # estrella (y "burst")
			var points: Array = []
			for k in 16:
				points.append(Vector2.from_angle(TAU * k / 16.0 - PI / 2.0) * (25.0 if k % 2 == 0 else 10.0))
			shape.call(points)
