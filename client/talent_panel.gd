extends Control
## Talentos: con un punto libre se elige uno de los ofrecidos; debajo, los ya cogidos. Solo dibuja lo que manda el
## servidor (InventoryApi.snapshot()["talents"]) y pide la elección con `order`.

signal order(command: Dictionary)

const UiTheme := preload("res://client/ui/ui_theme.gd")

const FRAME := Rect2(190, 90, 900, 540)
const CARD := Vector2(270, 220)

var _state: Dictionary = {}
var _cards: Array[Button] = []
var _ids: Array = []


func _init() -> void:
	size = Vector2(1280, 720)
	theme = UiTheme.get_theme()
	visible = false
	for i in 3:
		var card := Button.new()
		card.position = Vector2(220 + i * (CARD.x + 15), 200)
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.size = CARD
		card.focus_mode = Control.FOCUS_NONE
		card.pressed.connect(func() -> void: choose(i))
		add_child(card)
		_cards.append(card)
	var close := Button.new()
	close.text = "Cerrar (T)"
	close.focus_mode = Control.FOCUS_NONE
	close.position = Vector2(958, 108)
	close.pressed.connect(func() -> void: visible = false)
	add_child(close)


func show_state(state: Dictionary) -> void:
	if state == _state:
		return
	_state = state
	_ids = (state["offer"] as Array).map(func(e: Dictionary) -> String: return e["id"])
	for i in _cards.size():
		var card := _cards[i]
		card.visible = i < _ids.size()
		if card.visible:
			var entry: Dictionary = state["offer"][i]
			card.text = "%s\n%s\n\n%s\n\nElegir" % [entry["name"], entry["branch"], "\n".join(entry["lines"])]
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
	var head := "Elige uno (te quedan %d)." % free if free > 0 and not _ids.is_empty() else (
			"Nada que elegir: el siguiente llega al nivel %d." % _state["next"] if _state["next"] > 0 else "Nada que elegir por ahora.")
	UiTheme.text(self, Vector2(220, 170), head, 16, UiTheme.GOLD if free > 0 else UiTheme.MUTED)
	draw_line(Vector2(220, 445), Vector2(1060, 445), UiTheme.GOLD_DIM, 1.0)
	UiTheme.text(self, Vector2(220, 472), "Cogidos", 15, UiTheme.MUTED)
	var taken: Array = _state["taken"]
	for i in mini(taken.size(), 10):
		var at := Vector2(220 + 425 * (i / 5), 498 + 25 * (i % 5))
		var entry: Dictionary = taken[i]
		UiTheme.text(self, at, "%s: %s" % [entry["name"], ", ".join(entry["lines"])], 13, UiTheme.TEXT)
	if taken.is_empty():
		UiTheme.text(self, Vector2(220, 498), "Todavía ninguno.", 13, UiTheme.MUTED)
