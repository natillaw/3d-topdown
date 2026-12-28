class_name InventoryApi
extends RefCounted
## Inventario y equipo del lado del servidor, común a ciudad, piso y arena: valida las órdenes del cliente y
## prepara lo que el cliente puede ver (el cliente nunca lee la simulación).
##
## Uso en un servidor:
##   inventory = InventoryApi.new(world.player)
##   en cada tick:  inventory.apply(message.actions.get("inventory"))   # true si cambió algo que guardar
##                  state["inventory"] = inventory.snapshot()
##                  state["events"].append_array(inventory.take_events())
##
## Órdenes: {"op": "equip"|"drop"|"sell", "index": n, "id": id_del_objeto}, {"op": "unequip", "slot": ranura} y
## {"op": "talent", "id": id_del_talento}, {"op": "respec"} (olvidar los talentos pagando; solo en la ciudad).
## `id` es obligatorio con `index`: si la mochila cambió entre el clic y la orden, no se toca otro objeto.
## Eventos: {"t": "level_up", "level": n} y {"t": "inventory_denied", "reason": motivo}.

var player: PlayerSim
var _events: Array = []
var _cache: Dictionary = {}
var _revision := 0


func _init(p_player: PlayerSim) -> void:
	player = p_player
	# Sin lambdas: retendrían a este objeto y quedaría un ciclo con el jugador.
	player.inventory_changed.connect(_changed)
	player.materials_changed.connect(_changed)
	player.gold_changed.connect(_changed.unbind(1))
	player.class_changed.connect(_changed.unbind(1))
	player.xp_changed.connect(_changed.unbind(3))
	player.talents_changed.connect(_changed)
	player.leveled_up.connect(_leveled_up)


## Todo en una línea para un servidor: ejecuta la orden y deja en `state` la vista y los eventos.
## Devuelve true si cambió algo que guardar.
func serve(command: Variant, state: Dictionary) -> bool:
	var changed := apply(command)
	state["inventory"] = snapshot()
	(state["events"] as Array).append_array(take_events())
	return changed


## Ejecuta una orden. Devuelve true si cambió el inventario; si la rechaza, deja un evento con el motivo.
## Sin orden (null) no hace nada.
func apply(command: Variant) -> bool:
	if command == null:
		return false
	var reason := _run(command)
	if reason != "":
		_events.append({"t": "inventory_denied", "reason": reason})
	return reason == ""


func take_events() -> Array:
	var out := _events
	_events = []
	return out


## Lo que ve el cliente. Se rehace solo cuando algo cambia (`rev`); el cliente no debe modificarlo.
func snapshot() -> Dictionary:
	if _cache.is_empty():
		_cache = _build()
	_cache["can_change"] = player.can_change_gear()
	_cache["can_sell"] = player.safe_zone
	(_cache["talents"] as Dictionary)["in_city"] = player.safe_zone
	return _cache


## Equipo guardado de cada clase, {clase: {ranura: {id, rarity}}}, para vestir al personaje fuera de la
## ciudad sin cargar la partida. No escribe nada.
static func saved_equipment(path: String) -> Dictionary:
	var out := {}
	var progress: Dictionary = ProgressStore.read(path).get("progress", {})
	for id: String in progress:
		var equipment: Dictionary = progress[id].get("equipment", {})
		if not equipment.is_empty():
			out[id] = equipment
	return out


func _run(command: Variant) -> String:
	if not (command is Dictionary) or not ((command as Dictionary).get("op") is String):
		return "unknown"
	var order: Dictionary = command
	var op: String = order["op"]
	if op == "talent":
		return "" if order.get("id") is String and player.pick_talent(order["id"]) else "unknown"
	if op == "respec":
		return player.respec_talents()
	if op == "unequip":
		var slot: Variant = order.get("slot")
		if not (slot is String):
			return "unknown"
		return player.unequip_gear(slot)
	if op not in ["equip", "drop", "sell"]:
		return "unknown"
	var raw: Variant = order.get("index")
	if not (raw is int or raw is float) or float(raw) != floorf(float(raw)):
		return "unknown"
	var index := int(raw)
	if index < 0 or index >= player.bag.size() or not (order.get("id") is String) or order["id"] != player.bag[index]["id"]:
		return "unknown"
	match op:
		"equip":
			return player.equip_from_bag(index)
		"drop":
			return "" if player.discard_from_bag(index) else "unknown"
		_:
			var value := player.sell_from_bag(index)
			return "" if value >= 0 else ("unsellable" if value == -2 else "unsafe")


func _changed() -> void:
	_cache = {}


func _leveled_up(level: int, _unlocked: Array) -> void:
	_cache = {}
	var growth := Progression.growth(player.class_id)
	var gains: Array = []
	for stat: String in ["strength", "agility", "intellect", "stamina", "armor"]:
		if float(growth.get(stat + "_per_level", 0.0)) > 0.0:
			gains.append(TalentCatalog.effect_text(stat, growth[stat + "_per_level"]))
	_events.append({"t": "level_up", "level": level, "gains": " · ".join(gains), "pick": not player.talent_offer().is_empty()})


## Lo que enseña la pantalla de talentos.
func _talent_view() -> Dictionary:
	var entry := func(id: String) -> Dictionary:
		var node := TalentCatalog.node(player.class_id, id)
		if not TalentCatalog.trait_of(id).is_empty():
			var data := TalentCatalog.trait_of(id)
			return {"id": id, "name": data["name"], "branch": "Combate", "lines": [data["text"]], "icon": data["icon"]}
		var lines: Array = []
		for key: String in node.get("effects", {}):
			lines.append(TalentCatalog.effect_text(key, node["effects"][key]))
		return {"id": id, "name": String(node.get("name", id)), "branch": TalentCatalog.branch_name(player.class_id, id), "lines": lines,
				"icon": String(node.get("icon", "star"))}
	var next := TalentCatalog.pick_levels().filter(func(v: int) -> bool: return v > player.level)
	return {"free": player.talent_points_free(), "offer": player.talent_offer().map(entry),
		"taken": player.talents.keys().map(entry), "next": 0 if next.is_empty() else next[0],
		"respec_cost": player.respec_cost(), "gold": player.gold}


func _build() -> Dictionary:
	_revision += 1
	var bag: Array = []
	for i in player.bag.size():
		var view := _view(player.bag[i])
		view["usable"] = ItemCatalog.can_equip_base(view["id"], player.class_id)
		view["into"] = player.equip_slot_for(i)
		var reason := player.equip_reason(i)
		view["blocked"] = "" if reason == "busy" else reason
		bag.append(view)
	var equipment := {}
	for slot: String in player.equipment:
		equipment[slot] = _view(player.equipment[slot])
	var materials: Array = []
	for id: String in player.materials:
		materials.append({"id": id, "name": MaterialCatalog.display_name(id), "amount": int(player.materials[id])})
	var stats := {}
	for stat: String in ["strength", "agility", "stamina", "intellect", "armor"]:
		stats[stat] = player.stats.get_stat(StringName(stat))
	stats["health"] = player.max_health
	stats["attack_power"] = player.stats.get_attack_power()
	stats["spell_power"] = player.stats.get_spell_power()
	stats["crit_chance"] = player.stats.get_crit_chance()
	stats["weapon_min"] = player.stats.get_stat(&"weapon_min")
	stats["weapon_max"] = player.stats.get_stat(&"weapon_max")
	return {
		"rev": _revision, "class": player.class_id, "class_name": ClassCatalog.display_name(player.class_id),
		"main_stat": String(player.stats.main_stat), "level": player.level, "xp": player.xp, "xp_next": player.xp_to_next(),
		"gold": player.gold, "bag_size": ItemCatalog.bag_size(), "bag": bag, "equipment": equipment,
		"materials": materials, "stats": stats, "talents": _talent_view(),
	}


func _view(piece: Dictionary) -> Dictionary:
	var id := String(piece["id"])
	var rarity := String(piece["rarity"])
	var base := ItemCatalog.item(id)
	var color := ItemCatalog.rarity_color(rarity)
	var title := ItemCatalog.name_at_tier(base, int(piece.get("tier", 1)))
	var fx: Array = piece.get("fx", [])
	var effects: Array = []
	var lines := ItemCatalog.effect_lines(piece)
	for i in lines.size():
		effects.append({"name": String(ItemCatalog.effect(String(fx[i]["id"])).get("name", "")), "text": lines[i].replace(",0 %", " %")})
	var passive := UniqueRegistry.passive(String(base.get("passive", "")))
	if not passive.is_empty():
		effects.append({"name": String(passive["name"]), "text": String(passive["text"])})
	if not fx.is_empty():
		title += " " + String(ItemCatalog.effect(String(fx[0]["id"])).get("name", ""))
	return {
		"id": id, "name": title, "slot": String(base["slot"]), "slot_name": ItemCatalog.slot_name(String(base["slot"])),
		"hands": ItemCatalog.hands(id), "rarity": rarity, "rarity_name": String(ItemCatalog.rarity(rarity)["name"]),
		"color": [color.r, color.g, color.b], "tier": int(piece.get("tier", 1)),
		"stats": (piece["stats"] as Dictionary).duplicate(), "effects": effects,
		"maker": String(piece.get("maker", "")), "history": (piece.get("history", []) as Array).duplicate(),
		"sell": ItemCatalog.sell_value(piece) if ItemCatalog.can_sell(piece) else -1,
	}
