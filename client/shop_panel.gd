extends Control
## La tienda: lo que venden a la izquierda, tu mochila a la derecha. Solo dibuja el diccionario del servidor
## (ShopApi.snapshot) y pide compras y ventas con `order`.

signal order(command: Dictionary)

const UiTheme := preload("res://client/ui/ui_theme.gd")
const ItemIcon := preload("res://client/item_icon.gd")
const InventoryPanel := preload("res://client/inventory_panel.gd")

const FRAME := Rect2(30, 25, 1220, 670)
const REASONS := {"gold": "No tienes oro suficiente.", "full": "La mochila está llena.", "stack": "No puedes llevar más.",
	"unsellable": "Eso no se vende.", "unknown": "Eso ya no está ahí.", "closed": "La tienda está cerrada."}

var _state: Dictionary = {}
var _seen := -1
var _armed := -1  # objeto de la mochila que espera el segundo clic (lo que no es común)
var _stock := VBoxContainer.new()
var _bag := VBoxContainer.new()
var _notice := Label.new()
var _notice_time := 0.0


func _init() -> void:
	size = Vector2(1280, 720)
	theme = UiTheme.get_theme()
	visible = false
	for spec: Array in [[_stock, Rect2(50, 140, 600, 500)], [_bag, Rect2(680, 140, 550, 500)]]:
		var scroll := ScrollContainer.new()
		scroll.position = spec[1].position
		scroll.size = spec[1].size
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		var box: VBoxContainer = spec[0]
		box.custom_minimum_size.x = spec[1].size.x - 14
		box.add_theme_constant_override("separation", 4)
		scroll.add_child(box)
	_notice.position = Vector2(340, 652)
	_notice.size = Vector2(600, 24)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_notice)
	var close := Button.new()
	close.text = "Cerrar (F)"
	close.focus_mode = Control.FOCUS_NONE
	close.position = Vector2(1118, 40)
	close.pressed.connect(func() -> void: order.emit({"op": "close"}))
	add_child(close)


## Pone al día la pantalla; {} la cierra.
func show_state(state: Dictionary) -> void:
	visible = not state.is_empty()
	if not visible:
		_seen = -1
		_armed = -1
		return
	_state = state
	if state["rev"] != _seen:
		_seen = state["rev"]
		_refresh()


func deny(reason: String) -> void:
	_say(REASONS.get(reason, "No se puede."), UiTheme.WORSE)


## Algo comprado o vendido.
func done(event: Dictionary) -> void:
	if event["t"] == "bought":
		_say("Comprado: %s (%d de oro)" % [event["name"], event["gold"]], UiTheme.BETTER)
	else:
		_say("Vendido: %s (+%d de oro)" % [event["name"], event["gold"]], UiTheme.GOLD)


func _say(text: String, color: Color) -> void:
	_notice.text = text
	_notice.add_theme_color_override("font_color", color)
	_notice_time = 3.0


func _process(delta: float) -> void:
	_notice_time -= delta
	_notice.visible = _notice_time > 0.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.6))
	draw_style_box(UiTheme.box(UiTheme.NAVY, UiTheme.GOLD_DIM, 16, 2), FRAME)
	draw_line(Vector2(665, 108), Vector2(665, 640), UiTheme.GOLD_DIM, 1.0)
	if _state.is_empty():
		return
	UiTheme.text(self, Vector2(50, 66), "Tienda de Albor", 26, UiTheme.TEXT)
	var percent := roundi((float(_state["factor"]) - 1.0) * 100.0)
	var mood := "Precios de siempre." if percent == 0 else ("El pueblo te aprecia: %d %% de rebaja." % -percent if percent < 0
			else "No se fían de ti: %d %% de recargo." % percent)
	UiTheme.text(self, Vector2(50, 90), mood, 14, UiTheme.MUTED)
	UiTheme.text(self, Vector2(880, 68), "%d de oro" % _state["gold"], 19, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	UiTheme.text(self, Vector2(50, 128), "Se vende", 15, UiTheme.MUTED)
	UiTheme.text(self, Vector2(680, 128), "Tu mochila", 15, UiTheme.MUTED)


func _refresh() -> void:
	for box: Control in [_stock, _bag]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	for entry: Dictionary in _state["stock"]:
		var notes: Array = []
		for stat: String in entry["stats"]:
			notes.append("%s %s" % [InventoryPanel.STAT_NAMES[stat], str(entry["stats"][stat]).trim_suffix(".0").replace(".", ",")])
		var title: String = entry["name"] + (" (llevas %d)" % entry["have"] if entry["have"] > 0 else "")
		var row := _row(_stock, entry, title, " · ".join(notes) if not notes.is_empty() else String(entry["note"]), UiTheme.TEXT)
		_button(row, "Comprar · %d" % entry["price"], _state["gold"] < entry["price"],
				func() -> void: order.emit({"op": "buy", "id": entry["id"]}))
	for entry: Dictionary in _state["bag"]:
		var color := Color(entry["color"][0], entry["color"][1], entry["color"][2])
		var row := _row(_bag, entry, entry["name"], "", color)
		var index: int = entry["index"]
		var label := "¿Seguro?" if _armed == index else "Vender · %d" % entry["sell"]
		_button(row, "No se vende" if entry["sell"] < 0 else label, entry["sell"] < 0, func() -> void:
			if entry["plain"] or _armed == index:
				_armed = -1
				order.emit({"op": "sell", "index": index, "id": entry["id"]})
			else:
				_armed = index
				_refresh.call_deferred())
	if (_state["bag"] as Array).is_empty():
		var empty := Label.new()
		empty.text = "No llevas nada que vender."
		empty.add_theme_color_override("font_color", UiTheme.MUTED)
		_bag.add_child(empty)
	queue_redraw()


func _row(parent: Control, entry: Dictionary, title: String, note: String, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 46
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(40, 40)
	icon.draw.connect(func() -> void:
		var rect := Rect2(0, 3, 40, 40)
		icon.draw_style_box(UiTheme.box(UiTheme.NAVY_DARK, Color(color, 0.5), 8, 1), rect)
		if String(entry["slot"]).is_empty():
			icon.draw_circle(rect.get_center() + Vector2(0, 3), 11.0, Color("c8463c") if "health" in entry["id"] else Color("c8a46a"))
			icon.draw_rect(Rect2(rect.get_center() + Vector2(-4, -15), Vector2(8, 9)), Color("e8dcc0"))
		else:
			ItemIcon.draw(icon, rect.grow(-4), entry["id"], entry["slot"]))
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	for line: Array in [[title, color, 15, 1], [note, UiTheme.MUTED, 12, 2]]:  # la explicación, entera: hasta dos renglones
		if String(line[0]).is_empty():
			continue
		var label := Label.new()
		label.text = line[0]
		if line[3] > 1:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.max_lines_visible = line[3]
		else:
			label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_color", line[1])
		label.add_theme_font_size_override("font_size", line[2])
		text.add_child(label)
	return row


func _button(row: Control, text: String, disabled: bool, pressed: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(140, 34)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(pressed)
	row.add_child(button)
