class_name ShopApi
extends RefCounted
## La tienda de Albor, del lado del servidor: vende lo básico (equipo común de inicio, pociones y comida) y compra
## lo que sobra. Lo bueno no se vende: se fabrica o se gana. El precio sigue lo que la mercader opina de ti.
##
## Órdenes (InputMessage.actions["shop"]): {"op": "open"} · {"op": "close"} · {"op": "buy", "id": id} ·
## {"op": "sell", "index": n, "id": id_del_objeto}
## Eventos: {"t": "shop_denied", "reason"} · {"t": "bought"|"sold", "name", "gold"}

var player: PlayerSim
var tower := TowerState.new()
var _open := false
var _events: Array = []
var _cache: Dictionary = {}
var _revision := 0


func _init(p_player: PlayerSim) -> void:
	player = p_player
	player.inventory_changed.connect(_changed)
	player.gold_changed.connect(_changed.unbind(1))
	player.class_changed.connect(_changed.unbind(1))


## Cuánto cobra respecto al precio normal: la opinión del pueblo, sin rebajar nunca más de `shop.min_factor`.
func factor() -> float:
	return maxf(tower.town.price("merchant", tower), float(ItemCatalog.shop().get("min_factor", 0.85)))


## Precio de compra de `id` (equipo básico o consumible a la venta); -1 si la tienda no lo tiene.
func price(id: String) -> int:
	var base := 0.0
	if _basic_items().has(id):
		base = float(ItemCatalog.item(id)["value"]) * float(ItemCatalog.shop().get("price_mult", 3))
	elif _consumables().has(id):
		base = float(ConsumableCatalog.item(id)["price"])
	else:
		return -1
	return maxi(roundi(base * factor()), 1)


## Ejecuta una orden. true si cambió algo que guardar; si la rechaza, deja un evento con el motivo.
func apply(command: Variant) -> bool:
	if not (command is Dictionary) or not ((command as Dictionary).get("op") is String):
		return false
	var order: Dictionary = command
	var reason := ""
	var changed := false
	match String(order["op"]):
		"open":
			_open = true
		"close":
			_open = false
		"buy":
			reason = _buy(str(order.get("id", ""))) if _open else "closed"
			changed = reason == ""
		"sell":
			reason = _sell(order) if _open else "closed"
			changed = reason == ""
		_:
			reason = "unknown"
	if reason != "":
		_events.append({"t": "shop_denied", "reason": reason})
	_changed()
	return changed


func take_events() -> Array:
	var out := _events
	_events = []
	return out


## Lo que ve el cliente ({} si la tienda está cerrada).
func snapshot() -> Dictionary:
	if not _open:
		return {}
	if _cache.is_empty():
		_cache = _build()
	return _cache


func _changed() -> void:
	_cache = {}


## Equipo de tienda que puede llevar tu clase: lo marcado `shop`, sin las líneas de armadura.
func _basic_items() -> Array:
	return ItemCatalog.shop_items(player.class_id).map(func(e: Dictionary) -> String: return String(e["id"])) \
			.filter(func(id: String) -> bool: return not id.begins_with("line_"))


func _consumables() -> Array:
	return ConsumableCatalog.sold_ids().filter(func(id: String) -> bool:
		var classes: Array = ConsumableCatalog.item(id).get("classes", [])
		return classes.is_empty() or classes.has(player.class_id))


func _buy(id: String) -> String:
	var cost := price(id)
	if cost < 0:
		return "unknown"
	if player.gold < cost:
		return "gold"
	var name := ""
	if ConsumableCatalog.has(id):
		if player.consumable_count(id) >= ConsumableCatalog.stack_limit(id):
			return "stack"
		player.add_consumable(id, 1)
		name = String(ConsumableCatalog.item(id)["name"])
	else:
		if not player.bag_has_room():
			return "full"
		player.add_item(ItemGen.roll_item(RandomNumberGenerator.new(), 1, "common", "", "", id))  # común: sin azar
		name = String(ItemCatalog.item(id)["name"])
	player.spend_gold(cost)
	_events.append({"t": "bought", "name": name, "gold": cost})
	return ""


func _sell(order: Dictionary) -> String:
	var raw: Variant = order.get("index")
	if not (raw is int or raw is float):
		return "unknown"
	var index := int(raw)
	if index < 0 or index >= player.bag.size() or str(order.get("id", "")) != player.bag[index]["id"]:
		return "unknown"
	var name := String(ItemCatalog.item(String(player.bag[index]["id"]))["name"])
	var value := player.sell_from_bag(index)
	if value < 0:
		return "unsellable"
	_events.append({"t": "sold", "name": name, "gold": value})
	return ""


func _build() -> Dictionary:
	_revision += 1
	var stock: Array = []
	for id: String in _consumables():
		var entry := ConsumableCatalog.item(id)
		stock.append({"id": id, "name": String(entry["name"]), "slot": "", "note": String(entry.get("description", "")),
			"price": price(id), "have": player.consumable_count(id), "stats": {}})
	for id: String in _basic_items():
		var base := ItemCatalog.item(id)
		stock.append({"id": id, "name": String(base["name"]), "slot": String(base["slot"]), "note": "",
			"price": price(id), "have": 0, "stats": (base["stats"] as Dictionary).duplicate()})
	var bag: Array = []
	for i in player.bag.size():
		var piece: Dictionary = player.bag[i]
		var base := ItemCatalog.item(String(piece["id"]))
		var color := ItemCatalog.rarity_color(String(piece["rarity"]))
		bag.append({"index": i, "id": String(piece["id"]), "slot": String(base["slot"]), "color": [color.r, color.g, color.b],
			"name": ItemCatalog.name_at_tier(base, int(piece.get("tier", 1))), "plain": String(piece["rarity"]) == "common",
			"sell": ItemCatalog.sell_value(piece) if ItemCatalog.can_sell(piece) else -1})
	return {"rev": _revision, "gold": player.gold, "factor": factor(), "stock": stock, "bag": bag}
