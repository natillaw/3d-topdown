extends Control
## Pantalla de inventario: personaje con sus ranuras, mochila y detalle con comparación. Solo dibuja el
## diccionario que manda el servidor (InventoryApi.snapshot) y pide cambios con la señal `order`.

signal order(command: Dictionary)

const UiTheme := preload("res://client/ui/ui_theme.gd")
const ItemIcon := preload("res://client/item_icon.gd")
const GearLook := preload("res://client/gear_look.gd")
const XpBar := preload("res://client/xp_bar.gd")

const FRAME := Rect2(30, 25, 1220, 670)
const CELL := 56.0
const COLUMNS := 8
## ranura -> [nombre, esquina]
const SLOTS := {
	"head": ["Cabeza", Vector2(50, 106)], "shoulders": ["Hombros", Vector2(50, 184)], "chest": ["Pecho", Vector2(50, 262)],
	"legs": ["Piernas", Vector2(50, 340)], "feet": ["Pies", Vector2(50, 418)],
	"weapon": ["Arma", Vector2(382, 106)], "offhand": ["Mano izq.", Vector2(382, 184)], "back": ["Capa", Vector2(382, 262)],
	"ring": ["Anillo", Vector2(382, 340)],
}
const STAT_NAMES := {"strength": "Fuerza", "agility": "Agilidad", "stamina": "Aguante", "intellect": "Intelecto",
	"armor": "Armadura", "crit_chance": "Crítico", "attack_power_bonus": "Poder de ataque",
	"spell_power_bonus": "Poder de hechizo", "weapon_min": "Daño mínimo", "weapon_max": "Daño máximo"}
const REASONS := {"unknown": "Ese objeto ya no está ahí.", "class": "Tu clase no puede usarlo.",
	"slot": "No va en esa ranura.", "rules": "Aquí el equipo no cuenta.", "busy": "Ahora no puedes cambiar de equipo.",
	"full": "La mochila está llena.", "no_dual_wield": "Tu clase no puede llevar dos armas.",
	"two_handed": "Tu arma ocupa las dos manos.", "unsafe": "Solo se vende en la ciudad.", "unsellable": "Ese objeto no se vende."}


## Una casilla: de la mochila (`index`) o una ranura puesta (`slot`).
class Cell extends Control:
	signal picked
	signal used

	var item: Dictionary = {}
	var slot := ""
	var index := -1
	var selected := false
	var hovered := false

	func _init() -> void:
		size = Vector2(CELL, CELL)
		mouse_entered.connect(func() -> void:
			hovered = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			hovered = false
			queue_redraw())

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click == null or not click.pressed:
			return
		if click.button_index == MOUSE_BUTTON_RIGHT or (click.button_index == MOUSE_BUTTON_LEFT and click.double_click):
			picked.emit()
			used.emit()
		elif click.button_index == MOUSE_BUTTON_LEFT:
			picked.emit()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var border := Color(UiTheme.MUTED, 0.25)
		if not item.is_empty():
			border = Color(item["color"][0], item["color"][1], item["color"][2])
		var fill := UiTheme.NAVY_LIGHT if hovered else UiTheme.NAVY_DARK
		if not item.is_empty():
			fill = fill.lerp(border, 0.18)
		draw_style_box(UiTheme.box(fill, border, 8, 1 if item.is_empty() else 2), rect)
		if not item.is_empty():
			ItemIcon.draw(self, rect.grow(-5), item["id"], item["slot"])
			if not item.get("usable", true):
				draw_line(Vector2(8, size.y - 8), Vector2(size.x - 8, 8), UiTheme.WORSE, 3.0, true)
		elif not slot.is_empty():
			var blank: String = {"weapon": "short_sword", "offhand": "wooden_shield"}.get(slot, "")
			ItemIcon.draw(self, rect.grow(-9), blank, slot, 0.14)
		if selected:
			draw_style_box(UiTheme.box(Color.TRANSPARENT, UiTheme.TEXT, 8, 2), rect.grow(2))


var _state: Dictionary = {}
var _seen := ""
var _look: Dictionary = {}  # aspecto del personaje (CharacterSave)
var _cells: Array[Cell] = []
var _slot_cells: Dictionary = {}
var _selected: Cell
var _hovered: Cell
var _armed := ""  # orden destructiva esperando el segundo clic
var _hero: LowpolyCharacter
var _viewport := SubViewport.new()
var _xp := XpBar.new()
var _detail := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _buttons := VBoxContainer.new()
var _notice := Label.new()
var _notice_time := 0.0
var _empty := Label.new()


func _init() -> void:
	size = Vector2(1280, 720)
	theme = UiTheme.get_theme()
	visible = false


## `look` es el diccionario de CharacterSave: el aspecto y el nombre.
func setup(look: Dictionary) -> void:
	_look = look
	_build_preview()
	for i in 40:
		var cell := _cell(Vector2(462 + (i % COLUMNS) * (CELL + 4), 106 + (i / COLUMNS) * (CELL + 4)))
		cell.index = i
		_cells.append(cell)
	for slot: String in SLOTS:
		var cell := _cell(SLOTS[slot][1])
		cell.slot = slot
		_slot_cells[slot] = cell
	_empty.text = "La mochila está vacía"
	_empty.position = Vector2(562, 232)
	_empty.size = Vector2(276, 40)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.NAVY, UiTheme.GOLD_DIM, 8))
	add_child(_empty)
	_xp.position = Vector2(462, 52)
	_xp.size = Vector2(472, 22)
	add_child(_xp)
	_scroll.position = Vector2(956, 106)
	_scroll.size = Vector2(280, 450)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_detail.custom_minimum_size.x = 268
	_detail.add_theme_constant_override("separation", 5)
	_scroll.add_child(_detail)
	_buttons.position = Vector2(956, 570)
	_buttons.size = Vector2(278, 90)
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override("separation", 8)
	add_child(_buttons)
	_notice.position = Vector2(462, 630)
	_notice.size = Vector2(476, 24)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_color_override("font_color", UiTheme.WORSE)
	add_child(_notice)
	var close := Button.new()
	close.text = "Cerrar (I)"
	close.focus_mode = Control.FOCUS_NONE
	close.position = Vector2(1118, 40)
	close.pressed.connect(func() -> void: visible = false)
	add_child(close)


func _cell(at: Vector2) -> Cell:
	var cell := Cell.new()
	cell.position = at
	add_child(cell)
	cell.picked.connect(select.bind(cell))
	cell.used.connect(_use.bind(cell))
	cell.mouse_entered.connect(hover.bind(cell))
	cell.mouse_exited.connect(hover.bind(null))
	return cell


## Figura del personaje en su propio mundo, con una luz como la del juego.
func _build_preview() -> void:
	var holder := SubViewportContainer.new()
	holder.position = Vector2(114, 100)
	holder.size = Vector2(260, 384)
	holder.stretch = true
	holder.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_hero.rotation.y += event.relative.x * 0.012)
	add_child(holder)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	holder.add_child(_viewport)
	var sun := DirectionalLight3D.new()
	sun.transform = Transform3D(Basis.looking_at(-Vector3(-0.5, 0.65, 0.6).normalized()), Vector3.ZERO)
	_viewport.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.2
	camera.position = Vector3(0, 0.93, 4)
	_viewport.add_child(camera)
	_hero = LowpolyCharacter.new()
	_hero.sex = _look["sex"]
	_viewport.add_child(_hero)
	_hero.build()
	CharacterSave.apply(_hero, _look)
	ArtKit.apply_character(_hero)
	_hero.rotation.y = 0.3
	_hero.player.get_animation("ual1/Idle").loop_mode = Animation.LOOP_LINEAR
	_hero.play("ual1/Idle", 0.0)


## Pone al día la pantalla con lo que dice el servidor; no hace nada si no ha cambiado.
func show_state(state: Dictionary) -> void:
	var key := "%d|%s|%s" % [state["rev"], state["can_change"], state["can_sell"]]
	if key == _seen:
		return
	_seen = key
	_state = state
	var bag: Array = state["bag"]
	for i in _cells.size():
		_cells[i].item = bag[i] if i < bag.size() else {}
		_cells[i].queue_redraw()
	var equipment: Dictionary = state["equipment"]
	for slot: String in _slot_cells:
		_slot_cells[slot].item = equipment.get(slot, {})
		_slot_cells[slot].queue_redraw()
	_empty.visible = bag.is_empty()
	GearLook.dress(_hero, equipment, true, state["class"])
	Wearables.carry(_hero, equipment)
	_xp.show_xp(state["level"], state["xp"], state["xp_next"])
	_armed = ""
	_refresh_detail()
	queue_redraw()


## Aviso corto (una orden que el servidor no aceptó).
func deny(reason: String) -> void:
	_notice.text = REASONS.get(reason, "No se puede.")
	_notice_time = 3.0


func select(cell: Cell) -> void:
	if _selected != null:
		_selected.selected = false
		_selected.queue_redraw()
	_selected = cell
	cell.selected = true
	cell.queue_redraw()
	_armed = ""
	_refresh_detail()


func hover(cell: Cell) -> void:
	_hovered = cell
	_refresh_detail()


func cell_at(index: int) -> Cell:
	return _cells[index]


func slot_cell(slot: String) -> Cell:
	return _slot_cells[slot]


## Doble clic o clic derecho: ponerse lo de la mochila o quitarse lo puesto.
func _use(cell: Cell) -> void:
	if cell.item.is_empty():
		return
	if cell.slot.is_empty():
		order.emit({"op": "equip", "index": cell.index, "id": cell.item["id"]})
	else:
		order.emit({"op": "unequip", "slot": cell.slot})


func _process(delta: float) -> void:
	_notice_time -= delta
	_notice.visible = _notice_time > 0.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.6))
	draw_style_box(UiTheme.box(UiTheme.NAVY, UiTheme.GOLD_DIM, 16, 2), FRAME)
	draw_style_box(UiTheme.box(UiTheme.NAVY_DARK, Color.TRANSPARENT, 12, 0), Rect2(118, 100, 252, 384))
	draw_line(Vector2(948, 100), Vector2(948, 664), UiTheme.GOLD_DIM, 1.0)
	if _state.is_empty():
		return
	UiTheme.text(self, Vector2(50, 68), String(_look["name"]), 24, UiTheme.TEXT)
	UiTheme.text(self, Vector2(50, 88), _state["class_name"], 14, UiTheme.MUTED)
	for slot: String in SLOTS:
		var at: Vector2 = SLOTS[slot][1]
		UiTheme.text(self, at + Vector2(-4, CELL + 14), SLOTS[slot][0], 11, UiTheme.MUTED, HORIZONTAL_ALIGNMENT_CENTER, CELL + 8)
	_draw_stats()
	var bag: Array = _state["bag"]
	UiTheme.text(self, Vector2(462, 428), "Mochila %d / %d" % [bag.size(), _state["bag_size"]], 15, UiTheme.MUTED)
	UiTheme.text(self, Vector2(734, 428), "%d de oro" % _state["gold"], 17, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	var y := 462.0
	UiTheme.text(self, Vector2(462, y), "Materiales", 14, UiTheme.MUTED)
	var materials: Array = _state["materials"]
	if materials.is_empty():
		UiTheme.text(self, Vector2(462, y + 22), "Ninguno todavía", 13, Color(UiTheme.MUTED, 0.6))
	for i in mini(materials.size(), 14):
		var at := Vector2(462 + (i % 2) * 240, y + 22 + (i / 2) * 20)
		var text := "%d × %s" % [materials[i]["amount"], materials[i]["name"]]
		if i == 13 and materials.size() > 14:
			text = "y %d más" % (materials.size() - 13)
		UiTheme.text(self, at, text, 13)
	UiTheme.text(self, Vector2(462, 672), "Doble clic o clic derecho: ponerse o quitarse · Esc: cerrar", 12,
			UiTheme.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 472)


func _draw_stats() -> void:
	var stats: Dictionary = _state["stats"]
	var magic := String(_state["main_stat"]) == "intellect"
	var rows := [
		["Vida", "%d" % roundi(stats["health"])],
		["Poder de hechizo" if magic else "Poder de ataque", "%d" % roundi(stats["spell_power" if magic else "attack_power"])],
		["Daño del arma", "%d-%d" % [roundi(stats["weapon_min"]), roundi(stats["weapon_max"])]],
		["Armadura", "%d" % roundi(stats["armor"])],
		["Crítico", _percent(stats["crit_chance"])],
		["Fuerza", "%d" % roundi(stats["strength"])],
		["Agilidad", "%d" % roundi(stats["agility"])],
		["Aguante", "%d" % roundi(stats["stamina"])],
		["Intelecto", "%d" % roundi(stats["intellect"])],
	]
	UiTheme.text(self, Vector2(50, 516), "Estadísticas", 14, UiTheme.MUTED)
	for i in rows.size():
		var at := Vector2(50 + (i / 5) * 210, 542 + (i % 5) * 26)
		UiTheme.text(self, at, rows[i][0], 14, UiTheme.MUTED)
		UiTheme.text(self, at, rows[i][1], 15, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 188)


# --- Detalle ------------------------------------------------------------------


func _refresh_detail() -> void:
	for box: Control in [_detail, _buttons]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var cell := _hovered if _hovered != null and not _hovered.item.is_empty() else _selected
	_scroll.scroll_vertical = 0
	if cell == null or cell.item.is_empty():
		var empty: bool = _state.get("bag", [1]).is_empty() and (_state.get("equipment", {}) as Dictionary).is_empty()
		_line("No tienes ningún objeto." if empty else "Elige un objeto para ver qué hace.", UiTheme.MUTED, 14)
		return
	var item := cell.item
	var rarity := Color(item["color"][0], item["color"][1], item["color"][2])
	_line(item["name"], rarity, 19)
	var kind := "%s · %s" % [item["slot_name"], item["rarity_name"]]
	if item["hands"] == 2:
		kind += " · dos manos"
	if item["tier"] > 1:
		kind += " · categoría %d" % item["tier"]
	_line(kind, UiTheme.MUTED, 13)
	if not item["maker"].is_empty():
		_line("Hecho por " + item["maker"], UiTheme.TEXT, 13)
	_effects(item, cell.slot.is_empty())  # lo que cambia cómo juegas va antes que los números
	if cell.slot.is_empty():
		_compare(item)
	else:
		_line("Lo llevas puesto", UiTheme.GOLD, 13)
		for stat: String in item["stats"]:
			_row(STAT_NAMES[stat], _amount(stat, item["stats"][stat]), "", UiTheme.TEXT)
	if not item["history"].is_empty():
		_line("Historia", UiTheme.MUTED, 13)
		for fact: String in item["history"]:
			_line("· " + fact, UiTheme.TEXT, 13)
	if cell == _selected:
		_actions(cell)


## Los efectos especiales del objeto y, en la mochila, los que dejarías de tener al cambiarlo.
func _effects(item: Dictionary, in_bag: bool) -> void:
	for effect: Dictionary in item["effects"]:
		_line("★ Efecto " + effect["name"], UiTheme.GOLD, 15)
		_line(effect["text"], UiTheme.TEXT, 14)
	if not in_bag:
		return
	for piece: Dictionary in _replaced(item):
		for effect: Dictionary in piece["effects"]:
			_line("Pierdes: " + effect["text"], UiTheme.WORSE, 13)


## Lo que volvería a la mochila al ponerse `item`.
func _replaced(item: Dictionary) -> Array:
	var equipment: Dictionary = _state["equipment"]
	var worn: Array = []
	if equipment.has(item["into"]):
		worn.append(equipment[item["into"]])
	if item["hands"] == 2 and equipment.has("offhand") and not ItemCatalog.is_free_hand(equipment["offhand"]["id"]):
		worn.append(equipment["offhand"])
	return worn


## Cada número del objeto y lo que ganas o pierdes frente a lo que llevas en esa ranura.
func _compare(item: Dictionary) -> void:
	var worn := _replaced(item)
	var names: Array = worn.map(func(w: Dictionary) -> String: return w["name"])
	_line("Frente a: " + (" y ".join(names) if not names.is_empty() else "nada puesto"), UiTheme.MUTED, 13)
	var old := {}
	for piece: Dictionary in worn:
		for stat: String in piece["stats"]:
			old[stat] = float(old.get(stat, 0.0)) + float(piece["stats"][stat])
	var stats: Array = item["stats"].keys()
	stats.append_array(old.keys().filter(func(s: String) -> bool: return not item["stats"].has(s)))
	for stat: String in stats:
		var value := float(item["stats"].get(stat, 0.0))
		var delta := value - float(old.get(stat, 0.0))
		var same := is_zero_approx(delta)
		var change := "=" if same else ("▲ " if delta > 0 else "▼ ") + _amount(stat, delta)
		_row(STAT_NAMES[stat], _amount(stat, value).trim_prefix("+"), change,
				UiTheme.MUTED if same else (UiTheme.BETTER if delta > 0 else UiTheme.WORSE))


func _actions(cell: Cell) -> void:
	var item := cell.item
	var can: bool = _state["can_change"]
	if not cell.slot.is_empty():
		var full: bool = _state["bag"].size() >= _state["bag_size"]
		if full:
			_line(REASONS["full"], UiTheme.WORSE, 13)
		_button("Quitar", "PrimaryButton", not can or full, _use.bind(cell))
		return
	var blocked: String = item["blocked"]
	if not item["usable"]:
		blocked = "class"
	if not blocked.is_empty():
		_line(REASONS.get(blocked, "No se puede."), UiTheme.WORSE, 13)
	_button("Equipar", "PrimaryButton", not can or not blocked.is_empty(), _use.bind(cell))
	var sell: bool = _state["can_sell"] and item["sell"] >= 0
	var op := "sell" if sell else "drop"
	var label := "Vender · %d de oro" % item["sell"] if sell else "Tirar"
	var key := "%s%d" % [op, cell.index]
	_button("¿Seguro? Pulsa otra vez" if _armed == key else label, "", false, func() -> void:
		if _armed == key:
			_armed = ""
			order.emit({"op": op, "index": cell.index, "id": item["id"]})
		else:
			_armed = key
			_refresh_detail.call_deferred())


func _percent(value: float) -> String:
	return ("%.1f" % (value * 100.0)).trim_suffix(".0").replace(".", ",") + " %"


func _amount(stat: String, value: float) -> String:
	if stat == "crit_chance":
		return ("+" if value >= 0.0 else "") + _percent(value)
	var text := "%+.1f" % value
	return text.trim_suffix(".0").replace(".", ",")


func _line(text: String, color: Color, size_px: int) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 268
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", size_px)
	_detail.add_child(label)


func _row(title: String, value: String, change: String, color: Color) -> void:
	var row := HBoxContainer.new()
	_detail.add_child(row)
	for part: Array in [[title, UiTheme.MUTED, 140, HORIZONTAL_ALIGNMENT_LEFT], [value, UiTheme.TEXT, 52, HORIZONTAL_ALIGNMENT_RIGHT],
			[change, color, 68, HORIZONTAL_ALIGNMENT_RIGHT]]:
		var label := Label.new()
		label.text = part[0]
		label.custom_minimum_size.x = part[2]
		label.horizontal_alignment = part[3]
		label.add_theme_color_override("font_color", part[1])
		label.add_theme_font_size_override("font_size", 14)
		row.add_child(label)


func _button(text: String, variation: String, disabled: bool, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.disabled = disabled
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(278, 38)
	button.pressed.connect(action)
	_buttons.add_child(button)
