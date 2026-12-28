extends Control
## Pantalla de un taller: recetas a la izquierda, qué pide y qué tienes en el centro, lo que puede salir a la derecha
## y la cola abajo. Solo dibuja el diccionario que manda el servidor (CraftApi.snapshot) y pide cambios con `order`.

signal order(command: Dictionary)

const UiTheme := preload("res://client/ui/ui_theme.gd")
const ItemIcon := preload("res://client/item_icon.gd")
const InventoryPanel := preload("res://client/inventory_panel.gd")

const FRAME := Rect2(30, 25, 1220, 670)
const REASONS := {"materials": "Te faltan materiales.", "gold": "No tienes oro suficiente.", "queue": "La cola está llena.",
	"skill": "Te falta maestría para esa categoría.", "full": "La mochila está llena: lo terminado espera en la cola.",
	"stack": "No puedes llevar más.", "unknown_recipe": "Aún no conoces la receta.", "closed": "El taller está cerrado.",
	"trust": "El maestro aún no confía en ti para esto.", "class": "No es tu oficio.", "tier": "Esa categoría aún no está abierta.",
	"not_ready": "Todavía no hay nada terminado.", "reinforce": "Aún no se puede reforzar."}
## Segundos que dura la celebración de una pieza rara o mejor.
const PARTY := 3.0


## Destello para lo raro o mejor: rayos del color de la rareza, chispas, el icono grande y el nombre.
class Party extends Control:
	var item: Dictionary = {}
	var age := 0.0

	func _init() -> void:
		size = Vector2(1280, 720)
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func start(made: Dictionary) -> void:
		item = made
		age = 0.0
		visible = true

	func _process(delta: float) -> void:
		if not visible:
			return
		age += delta
		visible = age < PARTY
		queue_redraw()

	func _draw() -> void:
		var color := Color(item["color"][0], item["color"][1], item["color"][2])
		var fade := clampf(minf(age * 5.0, (PARTY - age) * 2.0), 0.0, 1.0)
		var pop := 1.0 - pow(1.0 - clampf(age * 2.5, 0.0, 1.0), 3.0)
		var center := Vector2(640, 330)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.01, 0.04, 0.9 * fade))
		for i in 14:
			var angle := TAU * i / 14.0 + age * 0.35
			draw_colored_polygon(PackedVector2Array([center, center + Vector2.from_angle(angle - 0.09) * 330.0 * pop,
					center + Vector2.from_angle(angle + 0.09) * 330.0 * pop]), Color(color, 0.16 * fade))
		for i in 26:
			var away := 90.0 + fmod(i * 47.0 + age * (60.0 + i % 5 * 22.0), 240.0)
			var at := center + Vector2.from_angle(i * 2.4) * away * pop
			var r := 3.0 + i % 3 * 2.0
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.5, 0), at + Vector2(0, r),
					at + Vector2(-r * 0.5, 0)]), Color(color.lightened(0.4), fade * (1.0 - (away - 90.0) / 240.0)))
		draw_style_box(UiTheme.box(Color(UiTheme.NAVY, fade), Color(color, fade), 18, 3), Rect2(center - Vector2(74, 74) * pop, Vector2(148, 148) * pop))
		if not String(item["slot"]).is_empty():
			ItemIcon.draw(self, Rect2(center - Vector2(56, 56) * pop, Vector2(112, 112) * pop), item["id"], item["slot"], fade)
		UiTheme.text(self, Vector2(240, 462), "¡%s!" % item["rarity_name"], 34, Color(color, fade), HORIZONTAL_ALIGNMENT_CENTER, 800)
		UiTheme.text(self, Vector2(240, 498), item["name"], 22, Color(UiTheme.TEXT, fade), HORIZONTAL_ALIGNMENT_CENTER, 800)


var party := Party.new()
var _state: Dictionary = {}
var _seen := ""
var _common := false  # pestaña "Para todos"
var _chosen := ""
var _reinforce := false
var _list := VBoxContainer.new()
var _detail := VBoxContainer.new()
var _result := VBoxContainer.new()
var _queue := VBoxContainer.new()
var _tabs := HBoxContainer.new()
var _actions := VBoxContainer.new()
var _notice := Label.new()
var _notice_time := 0.0
var _bars: Array[ProgressBar] = []
var _collect: Button


func _init() -> void:
	size = Vector2(1280, 720)
	theme = UiTheme.get_theme()
	visible = false
	_tabs.position = Vector2(50, 104)
	_tabs.add_theme_constant_override("separation", 6)
	add_child(_tabs)
	_scroll(_list, Rect2(50, 148, 340, 530), 4)
	_scroll(_detail, Rect2(412, 104, 380, 310), 6)
	_scroll(_result, Rect2(820, 104, 410, 380), 6)
	_actions.position = Vector2(412, 420)
	_actions.size = Vector2(380, 92)
	_actions.alignment = BoxContainer.ALIGNMENT_END
	add_child(_actions)
	_scroll(_queue, Rect2(412, 548, 818, 132), 5)
	_notice.position = Vector2(412, 516)
	_notice.size = Vector2(380, 22)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_color_override("font_color", UiTheme.WORSE)
	add_child(_notice)
	var close := Button.new()
	close.text = "Cerrar (F)"
	close.focus_mode = Control.FOCUS_NONE
	close.position = Vector2(1118, 40)
	close.pressed.connect(func() -> void: order.emit({"op": "close"}))
	add_child(close)
	add_child(party)


func _scroll(box: VBoxContainer, rect: Rect2, gap: int) -> void:
	var scroll := ScrollContainer.new()
	scroll.position = rect.position
	scroll.size = rect.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	box.custom_minimum_size.x = rect.size.x - 12
	box.add_theme_constant_override("separation", gap)
	scroll.add_child(box)


## Pone al día la pantalla; {} la cierra.
func show_state(state: Dictionary) -> void:
	if state.is_empty():
		visible = false
		party.visible = false
		_seen = ""
		return
	if not visible:
		visible = true
		_common = false
		_chosen = ""
		_reinforce = false
	_state = state
	var queue: Array = state["queue"]
	var ready := queue.filter(func(e: Dictionary) -> bool: return e["left"] <= 0.0).size()
	var key := "%d|%s|%s|%s|%d|%d" % [state["rev"], _common, _chosen, _reinforce, queue.size(), ready]
	if key != _seen:
		_seen = key
		_refresh()
	for i in mini(_bars.size(), queue.size()):
		var entry: Dictionary = queue[i]
		var left: float = entry["left"]
		_bars[i].value = 1.0 - left / maxf(entry["total"], 1.0)
		(_bars[i].get_child(0) as Label).text = "¡Listo!" if left <= 0.0 else RecipeCatalog.format_time(left)


func choose(recipe_id: String) -> void:
	for recipe: Dictionary in _state["recipes"]:
		if recipe["recipe"] == recipe_id:
			_common = recipe["common"]
			_chosen = recipe_id
			show_state(_state)


func deny(reason: String) -> void:
	_notice.text = REASONS.get(reason, "No se puede.")
	_notice_time = 3.0


## Algo recogido: lo raro o mejor se celebra; lo demás, un aviso.
func made(item: Dictionary) -> void:
	if item["rare"]:
		party.start(item)
		return
	var extra: String = " · Sube tu maestría" if item["skill_up"] else ""
	_notice.text = "Recogido: %s%s" % [item["name"], extra]
	_notice.add_theme_color_override("font_color", UiTheme.BETTER)
	_notice_time = 3.0


func _process(delta: float) -> void:
	_notice_time -= delta
	_notice.visible = _notice_time > 0.0
	if not _notice.visible:
		_notice.add_theme_color_override("font_color", UiTheme.WORSE)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.6))
	draw_style_box(UiTheme.box(UiTheme.NAVY, UiTheme.GOLD_DIM, 16, 2), FRAME)
	draw_line(Vector2(400, 100), Vector2(400, 678), UiTheme.GOLD_DIM, 1.0)
	draw_line(Vector2(806, 100), Vector2(806, 510), UiTheme.GOLD_DIM, 1.0)
	draw_line(Vector2(412, 542), Vector2(1230, 542), UiTheme.GOLD_DIM, 1.0)
	if _state.is_empty():
		return
	UiTheme.text(self, Vector2(50, 66), "%s · %s" % [_state["name"], _state["master"]], 26, UiTheme.TEXT)
	var sub := "Oficio de %s: %s lo hace por encargo, caro y como mucho raro." % [_state["class_name"].to_lower(), _state["master"]] \
			if _state["commission"] else "Tu oficio · maestría %d de %d" % [_state["skill"], RecipeCatalog.MAX_SKILL]
	UiTheme.text(self, Vector2(50, 90), sub, 14, UiTheme.MUTED)
	UiTheme.text(self, Vector2(880, 68), "%d de oro" % _state["gold"], 17, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 200)


func _refresh() -> void:
	for box: Control in [_tabs, _list, _detail, _result, _queue, _actions]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	for tab: Array in [[false, "Encargos" if _state["commission"] else "Mi taller"], [true, "Para todos"]]:
		var button := _button(_tabs, tab[1], "PrimaryButton" if _common == tab[0] else "", false, func() -> void:
			_common = tab[0]
			_chosen = ""
			show_state(_state))
		button.custom_minimum_size.x = 164
	var shown: Array = (_state["recipes"] as Array).filter(func(r: Dictionary) -> bool: return r["common"] == _common)
	var current: Dictionary = {}
	for recipe: Dictionary in shown:
		if current.is_empty() or recipe["recipe"] == _chosen:
			current = recipe
	for recipe: Dictionary in shown:
		_entry(recipe, recipe == current)
	_fill_detail(current)
	_fill_result(current)
	_fill_queue()
	queue_redraw()


func _entry(recipe: Dictionary, selected: bool) -> void:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(326, 40)
	button.clip_text = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text = "          " + String(recipe["name"])
	var color := UiTheme.TEXT
	if recipe["locked"] or recipe["learn"] > 0:
		color = Color(UiTheme.MUTED, 0.75)
	elif not String(recipe["reason"]).is_empty():
		color = UiTheme.MUTED
	button.add_theme_color_override("font_color", color)
	button.add_theme_font_size_override("font_size", 14)
	if selected:
		button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.NAVY_DARK, UiTheme.GOLD, 9, 2, 14.0))
	button.draw.connect(func() -> void:
		_icon(button, Rect2(8, 5, 30, 30), recipe, 0.45 if recipe["locked"] else 1.0)
		if recipe["locked"] or recipe["learn"] > 0:
			UiTheme.text(button, Vector2(240, 25), "bloqueada" if recipe["locked"] else "por aprender", 11, UiTheme.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 78)
		elif String(recipe["reason"]).is_empty():
			button.draw_circle(Vector2(310, 20), 4.0, UiTheme.BETTER))
	button.pressed.connect(func() -> void:
		_chosen = recipe["recipe"]
		show_state(_state))
	_list.add_child(button)


func _icon(on: CanvasItem, rect: Rect2, recipe: Dictionary, alpha := 1.0) -> void:
	if not String(recipe["slot"]).is_empty():
		ItemIcon.draw(on, rect, recipe["id"], recipe["slot"], alpha)
		return
	# Materiales y pociones: un rombo.
	var c := rect.get_center()
	var r := rect.size.x * 0.34
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]),
			Color(Color("c8a46a"), alpha))


func _fill_detail(recipe: Dictionary) -> void:
	if recipe.is_empty():
		_line(_detail, "Nada que hacer aquí todavía.", UiTheme.MUTED, 14)
		return
	_line(_detail, recipe["name"], UiTheme.TEXT, 21)
	if _state["max_tier"] > 1:
		var row := HBoxContainer.new()
		_detail.add_child(row)
		for t in range(1, int(_state["max_tier"]) + 1):
			_button(row, "Categoría %d" % t, "PrimaryButton" if t == _state["tier"] else "", false,
					func() -> void: order.emit({"op": "tier", "tier": t}))
	if not recipe["usable"]:
		_line(_detail, "Tu clase no puede usarlo.", UiTheme.WORSE, 13)
	_line(_detail, "Pide", UiTheme.MUTED, 14)
	for part: Dictionary in recipe["cost"]:
		_row(_detail, part["name"], "%d de %d" % [mini(part["have"], 999), part["need"]],
				UiTheme.BETTER if part["have"] >= part["need"] else UiTheme.WORSE)
	if recipe["gold"] > 0:
		_row(_detail, "Oro del encargo" if recipe["commission"] else "Oro", "%d de %d" % [_state["gold"], recipe["gold"]],
				UiTheme.BETTER if _state["gold"] >= recipe["gold"] else UiTheme.WORSE)
	_row(_detail, "Tiempo", RecipeCatalog.format_time(recipe["seconds"]), UiTheme.TEXT)
	for part: Dictionary in recipe["cost"]:  # de dónde sale lo que falta
		if part["have"] < part["need"] and not String(part.get("source", "")).is_empty():
			_line(_detail, "%s: %s" % [part["name"], part["source"]], UiTheme.MUTED, 13)
	if recipe["locked"]:
		_line(_actions, "%s aún no confía en ti para enseñarte esta receta." % _state["master"], UiTheme.GOLD, 14)
		return
	if recipe["learn"] > 0:
		if _state["skill"] < recipe["skill_needed"]:
			_line(_actions, "Pide maestría %d." % recipe["skill_needed"], UiTheme.WORSE, 13)
		_button(_actions, "Aprender · %d de oro" % recipe["learn"], "PrimaryButton",
				_state["skill"] < recipe["skill_needed"] or _state["gold"] < recipe["learn"],
				func() -> void: order.emit({"op": "learn", "recipe": recipe["recipe"]}))
		return
	var why := String(recipe["reason"])
	if why == "full" or why == "stack":
		why = ""  # se puede encargar: espera en la cola hasta que haya sitio
	if (_state["queue"] as Array).size() >= _state["slots"] and why.is_empty():
		why = "queue"
	if not why.is_empty():
		_line(_actions, REASONS.get(why, "No se puede."), UiTheme.WORSE, 13)
	if not (recipe["reinforce_odds"] as Array).is_empty():
		_button(_actions, "Reforzar: %s" % ("sí" if _reinforce else "no"), "", false, func() -> void:
			_reinforce = not _reinforce
			show_state(_state))
	var verb := "Encargar a %s" % _state["master"] if recipe["commission"] else "Fabricar"
	_button(_actions, verb, "PrimaryButton", not why.is_empty(), func() -> void:
		order.emit({"op": "craft", "recipe": recipe["recipe"], "reinforce": _reinforce and not (recipe["reinforce_odds"] as Array).is_empty()}))


func _fill_result(recipe: Dictionary) -> void:
	if recipe.is_empty():
		return
	_line(_result, "Puede salir", UiTheme.MUTED, 14)
	var picture := Control.new()
	picture.custom_minimum_size = Vector2(0, 96)
	picture.draw.connect(func() -> void:
		var rect := Rect2(150, 2, 92, 92)
		picture.draw_style_box(UiTheme.box(UiTheme.NAVY_DARK, UiTheme.GOLD_DIM, 12, 1), rect)
		_icon(picture, rect.grow(-10), recipe))
	_result.add_child(picture)
	var odds: Array = recipe["reinforce_odds"] if _reinforce and not (recipe["reinforce_odds"] as Array).is_empty() else recipe["odds"]
	if odds.is_empty():
		_line(_result, "Siempre: %s" % recipe["name"], UiTheme.TEXT, 15)
		return
	for grade: Dictionary in odds:
		var color := Color(grade["color"][0], grade["color"][1], grade["color"][2])
		var row := Control.new()
		row.custom_minimum_size = Vector2(0, 24)
		row.draw.connect(func() -> void:
			UiTheme.text(row, Vector2(0, 17), grade["name"], 15, color)
			row.draw_style_box(UiTheme.box(UiTheme.NAVY_DARK, Color.TRANSPARENT, 4, 0), Rect2(116, 7, 220, 10))
			row.draw_style_box(UiTheme.box(color, Color.TRANSPARENT, 4, 0), Rect2(116, 7, maxf(220.0 * grade["chance"], 6.0), 10))
			UiTheme.text(row, Vector2(342, 17), "%d %%" % maxi(roundi(grade["chance"] * 100.0), 1), 14, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 48))
		_result.add_child(row)
	_line(_result, "Como común da", UiTheme.MUTED, 13)
	for stat: String in recipe["stats"]:
		var value: float = recipe["stats"][stat]
		var text := "%d %%" % roundi(value * 100.0) if stat == "crit_chance" else ("%.1f" % value).trim_suffix(".0").replace(".", ",")
		_row(_result, InventoryPanel.STAT_NAMES[stat], text, UiTheme.TEXT)
	if odds.size() > 1:
		_line(_result, "Los grados mejores suben estos números y añaden otros.", UiTheme.MUTED, 12)


func _fill_queue() -> void:
	_bars.clear()
	var queue: Array = _state["queue"]
	var head := HBoxContainer.new()
	_queue.add_child(head)
	var title := Label.new()
	title.text = "Cola · %d de %d" % [queue.size(), _state["slots"]]
	title.add_theme_color_override("font_color", UiTheme.MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var ready := queue.any(func(e: Dictionary) -> bool: return e["left"] <= 0.0)
	_collect = _button(head, "Recoger", "PrimaryButton", not ready, func() -> void: order.emit({"op": "collect"}))
	for entry: Dictionary in queue:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_queue.add_child(row)
		var name := Label.new()
		name.text = entry["name"]  # la rareza no se dice hasta recogerlo
		name.custom_minimum_size.x = 260
		name.clip_text = true
		row.add_child(name)
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.step = 0.001
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(380, 20)
		var left := Label.new()
		left.size = Vector2(380, 20)
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		left.add_theme_font_size_override("font_size", 12)
		left.add_theme_constant_override("outline_size", 4)
		left.add_theme_color_override("font_outline_color", Color.BLACK)
		bar.add_child(left)
		row.add_child(bar)
		_bars.append(bar)
		if entry["left"] > 0.0:
			_button(row, "Cancelar", "", false, func() -> void: order.emit({"op": "cancel", "id": entry["entry"]}))


func _button(parent: Control, text: String, variation: String, disabled: bool, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.disabled = disabled
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _line(parent: Control, text: String, color: Color, size_px: int) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = parent.custom_minimum_size.x if parent.custom_minimum_size.x > 0 else 368.0
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", size_px)
	parent.add_child(label)


func _row(parent: Control, title: String, value: String, color: Color) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var name := Label.new()
	name.text = title
	name.add_theme_color_override("font_color", UiTheme.MUTED)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	var amount := Label.new()
	amount.text = value
	amount.add_theme_color_override("font_color", color)
	row.add_child(amount)
