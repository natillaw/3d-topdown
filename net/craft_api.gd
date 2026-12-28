class_name CraftApi
extends RefCounted
## Talleres del lado del servidor (docs/OFICIOS.md): valida las órdenes del cliente sobre `Crafting` y prepara lo que se ve.
##
## Cada taller es de una clase y tiene un maestro. Quien es de esa clase fabrica; los demás le encargan (caro y como mucho
## raro). Las recetas de la estación "common" son de todos y salen en todos los talleres. Cuándo abre cada taller lo
## decide el pueblo (TownMind.is_closed: con la marca `artisans_rescued` de la torre).
##
## Órdenes (InputMessage.actions["craft"]):
##   {"op": "open", "station": id} · {"op": "close"} · {"op": "tier", "tier": n}
##   {"op": "craft", "recipe": id, "reinforce": bool} · {"op": "learn", "recipe": id}
##   {"op": "collect"} · {"op": "cancel", "id": n}
## Eventos: {"t": "craft_denied", "reason"} · {"t": "crafted", name, rarity, rarity_name, color, id, slot, rare, skill_up}

const COMMON := "common"
## Confianza de un maestro que aún no te conoce de nada más: alcanza para lo básico, no para sus recetas buenas.
const DEFAULT_TRUST := 1

var player: PlayerSim
var rng := RandomNumberGenerator.new()
var tower := TowerState.new()
## Nombre con el que se firman las piezas; "" = el de la simulación.
var author := ""
## Hora en segundos (las pruebas ponen la suya).
var clock: Callable = Crafting.now

var station := ""
var tier := 1
var _events: Array = []
var _cache: Dictionary = {}
var _revision := 0


func _init(p_player: PlayerSim) -> void:
	player = p_player
	player.inventory_changed.connect(_changed)
	player.materials_changed.connect(_changed)
	player.gold_changed.connect(_changed.unbind(1))
	player.class_changed.connect(_changed.unbind(1))


## Cuánto confía el maestro de `station_id` en el jugador. ÚNICO sitio donde se consulta: sale del cariño que el pueblo
## le tiene apuntado (tower.town); rescatarlo no basta para sus recetas buenas, hay que ganárselo hablando.
static func master_trust(station_id: String, state: TowerState) -> int:
	var view := _opinion(station_id, state)
	if view.is_empty() or view["trust"] == "frio":
		return DEFAULT_TRUST
	return DEFAULT_TRUST + int(view["affection"] >= 5) + int(view["affection"] >= 8)


## Lo que el maestro de ese taller piensa de ti (TownMind.master_opinion).
static func _opinion(station_id: String, state: TowerState) -> Dictionary:
	return TownMind.master_opinion(state, String(RecipeCatalog.station(station_id).get("class", "")))


## Factor del pueblo sobre el precio de un encargo en el taller abierto.
func _town_price() -> float:
	return float(_opinion(station, tower).get("price", 1.0))


## La pieza básica del oficio de `class_id` que menos material pide, sin oro y de las que se saben de serie ({} si no hay).
static func starter_recipe(class_id: String) -> Dictionary:
	var best := {}
	var best_total := 0
	for id: String in workshops():
		if String(RecipeCatalog.station(id)["class"]) != class_id:
			continue
		for recipe: Dictionary in RecipeCatalog.recipes_for(id):
			if not recipe.has("item") or String(recipe.get("learn", "default")) != "default" or int(recipe.get("skill", 1)) > 1 \
					or RecipeCatalog.gold_at(recipe, 1) > 0 or int(recipe.get("trust", 0)) > DEFAULT_TRUST \
					or not ItemCatalog.can_equip_base(String(recipe["item"]), class_id):
				continue
			var total := 0
			for amount: Variant in (recipe["cost"] as Dictionary).values():
				total += int(amount)
			if best.is_empty() or total < best_total:
				best = recipe
				best_total = total
	return best


## De dónde sale un material, para quien no lo tiene: «vetas (Bosque del Cuervo)».
static func material_source(material: String) -> String:
	var cut := material.rfind("_t")
	var spec := MaterialCatalog.kind(material.substr(0, cut))
	var tier_number := int(material.substr(cut + 2))
	var place := String(TowerCatalog.tier(tier_number).get("name", ""))
	match String(spec.get("source", "")):
		"mine": return "vetas (%s)" % place
		"herbalism": return "plantas (%s)" % place
		"woodcutting": return "árboles (%s)" % place
		"monster": return "lo sueltan los enemigos (%s)" % place
		"refine": return "se refina en «Para todos»"
		"reagent": return "sale al desencantar equipo"
	return ""


func is_open(station_id: String) -> bool:
	return not tower.town.is_closed(station_id, tower)


## Talleres de clase (los que tienen maestro).
static func workshops() -> Array:
	return RecipeCatalog.station_ids().filter(func(id: String) -> bool: return RecipeCatalog.station(id).has("class"))


func max_tier() -> int:
	return clampi(TowerCatalog.tier_of_floor(tower.highest_unlocked()), 1, MaterialCatalog.tier_count())


## Ejecuta una orden. true si cambió algo que guardar; si la rechaza, deja un evento con el motivo.
func apply(command: Variant) -> bool:
	if not (command is Dictionary) or not ((command as Dictionary).get("op") is String):
		return false
	var order: Dictionary = command
	var reason := ""
	var changed := false
	match String(order["op"]):
		"open":
			var id := str(order.get("station", ""))
			if not workshops().has(id):
				reason = "unknown"
			elif not is_open(id):
				reason = "closed"
			else:
				station = id
				tier = max_tier()
		"close":
			station = ""
		"tier":
			var wanted: Variant = order.get("tier")
			if (wanted is int or wanted is float) and int(wanted) >= 1 and int(wanted) <= max_tier():
				tier = int(wanted)
		"craft", "learn", "collect", "cancel":
			if station.is_empty() or not is_open(station):
				reason = "closed"
			else:
				reason = _work(order)
				changed = reason == ""
		_:
			reason = "unknown"
	if reason != "":
		_events.append({"t": "craft_denied", "reason": reason})
	_changed()
	return changed


func _work(order: Dictionary) -> String:
	var op: String = order["op"]
	if op == "collect":
		return _collect()
	if op == "cancel":
		var raw: Variant = order.get("id")
		if not (raw is int or raw is float):
			return "unknown"
		var cancelled := Crafting.cancel(player, int(raw), float(clock.call()))
		return "" if cancelled["ok"] else String(cancelled["reason"])
	var recipe := RecipeCatalog.recipe(str(order.get("recipe", "")))
	# Solo lo del taller abierto o lo común.
	if recipe.is_empty() or String(recipe["station"]) not in [station, COMMON]:
		return "unknown"
	if _locked(recipe):
		return "trust"
	if op == "learn":
		var learned := Crafting.learn(player, recipe["id"])
		return "" if learned["ok"] else String(learned["reason"])
	var commission := not Crafting.is_own(player, recipe["station"])
	var reinforce := bool(order.get("reinforce", false))
	var floor_number := tower.highest_unlocked()
	if reinforce and not Crafting.can_reinforce(player, recipe, floor_number):
		return "reinforce"
	# La suerte sale del mundo y de cuántos encargos llevas: volver a cargar no cambia el resultado.
	rng.seed = hash([tower.world_seed, player.craft_serial, recipe["id"]])
	var result := Crafting.enqueue(player, rng, recipe["id"], tier, max_tier(), float(clock.call()), reinforce,
			floor_number, commission, author, _town_price())
	return "" if result["ok"] else String(result["reason"])


func _collect() -> String:
	var waiting := player.craft_queue.any(func(e: Dictionary) -> bool: return Crafting.remaining(e, float(clock.call())) <= 0.0)
	var delivered := Crafting.collect(player, float(clock.call()))
	for entry: Dictionary in delivered:
		var view := _product_view(entry["product"])
		view.merge({"t": "crafted", "skill_up": entry["skill_up"]})
		_events.append(view)
	if delivered.is_empty():
		return "full" if waiting else "not_ready"
	return ""


func take_events() -> Array:
	var out := _events
	_events = []
	return out


## Lo que ve el cliente del taller abierto ({} si no hay ninguno). La lista se rehace solo cuando algo cambia (`rev`);
## la cola lleva el tiempo al día.
func snapshot() -> Dictionary:
	if station.is_empty():
		return {}
	if _cache.is_empty():
		_cache = _build()
	var at := float(clock.call())
	var queue: Array = []
	for entry: Dictionary in player.craft_queue:
		var view := _product_view(entry["product"])
		view.merge({"entry": int(entry["id"]), "left": ceilf(Crafting.remaining(entry, at)),
			"total": float(entry["ready"]) - float(entry["started"])})
		queue.append(view)
	_cache["queue"] = queue
	return _cache


func _changed() -> void:
	_cache = {}


func _locked(recipe: Dictionary) -> bool:
	return int(recipe.get("trust", 0)) > master_trust(station, tower)


func _build() -> Dictionary:
	_revision += 1
	var spec := RecipeCatalog.station(station)
	var commission := not Crafting.is_own(player, station)
	var floor_number := tower.highest_unlocked()
	var recipes: Array = []
	for id: String in [station, COMMON]:
		for recipe: Dictionary in RecipeCatalog.recipes_for(id):
			var view := _recipe_view(recipe, id != COMMON and commission, floor_number)
			if not view.is_empty():
				recipes.append(view)
	# Primero lo que se puede pedir ya; al final, lo que el maestro aún no enseña.
	var rank := func(r: Dictionary) -> int:
		return 3 if r["locked"] else (2 if r["learn"] > 0 else (0 if r["reason"] in ["", "full", "stack"] else 1))
	var ordered: Array = []
	for wanted in 4:
		ordered.append_array(recipes.filter(func(r: Dictionary) -> bool: return rank.call(r) == wanted))
	return {
		"rev": _revision, "station": station, "name": String(spec["name"]), "master": String(spec["master"]),
		"commission": commission, "class_name": ClassCatalog.display_name(String(spec["class"])),
		"skill": player.skill_of(station), "tier": tier, "max_tier": max_tier(), "gold": player.gold,
		"slots": RecipeCatalog.queue_slots(player.skill_of(station)), "recipes": ordered,
	}


func _recipe_view(recipe: Dictionary, commission: bool, floor_number: int) -> Dictionary:
	var id := String(recipe["id"])
	var learn := String(recipe.get("learn", "default"))
	var known := player.knows_recipe(id)
	if commission:
		if not Crafting.commissionable(recipe):
			return {}
	elif not known and learn != "trainer":
		return {}  # las de botín y las secretas no se anuncian
	var cost: Array = []
	var needed := RecipeCatalog.cost_at(recipe, tier)
	for material: String in needed:
		cost.append({"name": MaterialCatalog.display_name(material), "need": int(needed[material]),
			"have": player.material_count(material), "source": material_source(material)})
	var reason := Crafting.reason(player, id, tier, max_tier(), false, commission, _town_price())
	var product := {}
	if recipe.has("item"):
		var base := ItemCatalog.item(String(recipe["item"]))
		var stats := {}
		for stat: String in base["stats"]:
			stats[stat] = float(base["stats"][stat]) * ItemCatalog.tier_multiplier(tier)
		product = {"item": {"id": base["id"], "rarity": "common", "tier": tier, "stats": stats}}
	elif recipe.has("material"):
		product = {"material": MaterialCatalog.material_id(String(recipe["material"]), tier), "amount": int(recipe.get("yield", 1))}
	elif recipe.has("consumable"):
		product = {"consumable": RecipeCatalog.consumable_at(recipe, tier)}
	else:
		product = {"orb": recipe["orb"]}
	var view := _product_view(product)
	var odds: Array = []
	var reinforce_odds: Array = []
	if recipe.has("item"):
		odds = _grades(Crafting.odds_for(player, recipe, false, floor_number, commission))
		if not commission and Crafting.can_reinforce(player, recipe, floor_number):
			reinforce_odds = _grades(Crafting.odds_for(player, recipe, true, floor_number))
	view.merge({
		"recipe": id, "common": String(recipe["station"]) == COMMON, "commission": commission, "cost": cost,
		"gold": Crafting.commission_price(recipe, tier, _town_price()) if commission else RecipeCatalog.gold_at(recipe, tier),
		"seconds": RecipeCatalog.duration(recipe, tier, player.skill_of(String(recipe["station"]))),
		"reason": reason, "locked": _locked(recipe),
		"learn": RecipeCatalog.learn_price(recipe) if not known and not commission else 0,
		"skill_needed": int(recipe.get("skill", 1)), "stats": (product["item"]["stats"] if product.has("item") else {}),
		"odds": odds, "reinforce_odds": reinforce_odds,
		"usable": not recipe.has("item") or ItemCatalog.can_equip_base(String(recipe["item"]), player.class_id),
	})
	return view


## Grados posibles, del peor al mejor, con su probabilidad y color.
func _grades(odds: Dictionary) -> Array:
	var out: Array = []
	for rarity: String in ["common", "uncommon", "rare", "epic"]:
		if float(odds[rarity]) > 0.0005:
			var color := ItemCatalog.rarity_color(rarity)
			out.append({"name": String(ItemCatalog.rarity(rarity)["name"]), "chance": float(odds[rarity]),
				"color": [color.r, color.g, color.b]})
	return out


## Nombre, rareza, color e icono de un producto de la cola.
func _product_view(product: Dictionary) -> Dictionary:
	var out := {"name": "", "id": "", "slot": "", "rarity": "common", "rarity_name": "", "color": [0.95, 0.93, 0.89], "rare": false}
	if product.has("item"):
		var piece: Dictionary = product["item"]
		var base := ItemCatalog.item(String(piece["id"]))
		var rarity := String(piece["rarity"])
		var color := ItemCatalog.rarity_color(rarity)
		out.merge({"name": ItemCatalog.name_at_tier(base, int(piece["tier"])), "id": String(piece["id"]), "slot": String(base["slot"]),
			"rarity": rarity, "rarity_name": String(ItemCatalog.rarity(rarity)["name"]), "color": [color.r, color.g, color.b],
			"rare": ItemCatalog.rarity_rank(rarity) >= ItemCatalog.rarity_rank("rare")}, true)
	elif product.has("material"):
		out["name"] = "%s × %d" % [MaterialCatalog.display_name(String(product["material"])), int(product["amount"])]
	elif product.has("consumable"):
		out["name"] = String(ConsumableCatalog.item(String(product["consumable"])).get("name", product["consumable"]))
	else:
		out["name"] = OrbCatalog.display_name(String(product["orb"]))
	return out
