## Crafting — fabrica, refina, desencanta y encanta gastando materiales y oro.
##
## Es una operacion de ciudad (no pasa en un tick): comprueba todo antes de gastar, es todo o nada, y la rareza del resultado sale del RNG de
## botin del mundo, asi que con la misma semilla y las mismas acciones el resultado es el mismo.
##
## Profesiones (docs/PROPUESTA_MATERIALES.md): cada estacion tiene una MAESTRIA de 1 a 100 que sube fabricando (naranja siempre, amarillo casi,
## verde a veces, gris nunca), el tier t pide maestria 10 x (t - 1), las recetas se conocen de serie, se compran al entrenador o se aprenden de
## pergaminos, y la maestria empuja la rareza del resultado.
class_name Crafting
extends RefCounted

const SKILL_UP_CHANCE := {"orange": 0.6, "yellow": 0.35, "green": 0.1, "gray": 0.0}
## Rareza del equipo fabricado (docs/ECONOMIA.md): es AZAR y la maestria mejora las probabilidades poco a poco (nada esta garantizado).
## Probabilidades absolutas segun la maestria efectiva m (0-120): azul 2 % + 0,40 % x m (tope 50 %), epico 0,13 % x (m - 40) (tope 10 %), verde 25 % + 0,20 % x m;
## el resto sale comun. REFORZAR (esencia fuerte + oro, desde maestria REINFORCE_SKILL) suma REINFORCE_RARE puntos a la probabilidad de azul.
const REINFORCE_SKILL := 10
const REINFORCE_RARE := 0.30
const RARE_BASE := 0.02
## Encargo al maestro de otra clase: lo fabrica él (maestría fija), cuesta oro de más y nunca pasa de azul.
const MASTER_SKILL := 40
const COMMISSION_GOLD := 60
const RARE_PER_SKILL := 0.004
const EPIC_PER_SKILL := 0.0013
const UNCOMMON_BASE := 0.25
const UNCOMMON_PER_SKILL := 0.002


## Probabilidades de rareza {common, uncommon, rare, epic} de un objeto fabricado. `effective_skill` = maestria + 100 x (bono de la receta - 1 + nodos de oficio).
## `highest_floor` = piso mas alto abierto; las rarezas con `items.json > crafting.rarity_floor` por encima de el pasan a la rareza inferior (0 = sin compuerta: laboratorio y pruebas), salvo un resto de azul (`early_rare`).
static func rarity_odds(effective_skill: float, reinforce: bool = false, highest_floor: int = 0) -> Dictionary:
	var m := clampf(effective_skill, 0.0, 120.0)
	var epic := clampf(EPIC_PER_SKILL * maxf(m - 40.0, 0.0), 0.0, 0.10)
	var rare := clampf(RARE_BASE + RARE_PER_SKILL * m + (REINFORCE_RARE if reinforce else 0.0), 0.0, 0.80)
	var uncommon := clampf(UNCOMMON_BASE + UNCOMMON_PER_SKILL * m, 0.0, 0.45)
	var others := epic + rare + uncommon
	if others > 0.95:                                   # siempre queda al menos un 5 % de comun: nada esta garantizado
		var scale := 0.95 / others
		epic *= scale
		rare *= scale
		uncommon *= scale
	if highest_floor > 0:
		var gates: Dictionary = ItemCatalog.crafting().get("rarity_floor", {})
		if epic > 0.0 and highest_floor < int(gates.get("epic", 0)):
			rare += epic                                    # lo morado aun no es alcanzable: su probabilidad pasa a azul (que a su vez puede estar cerrado)
			epic = 0.0
		if rare > 0.0 and highest_floor < int(gates.get("rare", 0)):
			var early := minf(rare, float(ItemCatalog.crafting().get("early_rare", 0.0)))   # la primera rara, muy de vez en cuando
			uncommon += rare - early
			rare = early
		uncommon = minf(uncommon, 0.95)
	return {"common": 1.0 - epic - rare - uncommon, "uncommon": uncommon, "rare": rare, "epic": epic}


static func roll_craft_rarity(rng: RandomNumberGenerator, effective_skill: float, reinforce: bool = false, highest_floor: int = 0) -> String:
	return roll_from(rng, rarity_odds(effective_skill, reinforce, highest_floor))


## Si `player` puede trabajar él mismo en esa estación (las comunes son de todos).
static func is_own(player: PlayerSim, station: String) -> bool:
	return String(RecipeCatalog.station(station).get("class", player.class_id)) == player.class_id


## Oro que cobra un maestro por hacerle un encargo a alguien que no es de su oficio. `town_price` es lo que el pueblo
## le cobra de más o de menos a ese héroe (TownMind.master_opinion).
static func commission_price(recipe: Dictionary, tier: int, town_price: float = 1.0) -> int:
	return roundi((roundi(COMMISSION_GOLD * ItemCatalog.tier_multiplier(tier)) + 3 * RecipeCatalog.gold_at(recipe, tier)) * town_price)


## El maestro acepta encargos de equipo que enseñaría: ni recetas de botín ni secretas.
static func commissionable(recipe: Dictionary) -> bool:
	return recipe.has("item") and String(recipe.get("learn", "default")) in ["default", "trainer"]


## Probabilidades de rareza de `recipe` tal como las tiraría ahora `_resolve`: las propias o, en un encargo, las del
## maestro con tope en azul.
static func odds_for(player: PlayerSim, recipe: Dictionary, reinforce: bool = false, highest_floor: int = 0, commission: bool = false) -> Dictionary:
	var effective := float(MASTER_SKILL if commission else player.skill_of(String(recipe["station"])))
	# La maestria empuja la rareza (como el bono de calidad de la receta): hasta +1 con maestria 100.
	# quality_bonus 1,0 es neutro (todas las recetas de equipo lo llevan): otro valor suma o resta 100 puntos de maestria por unidad.
	effective += 100.0 * (float(recipe.get("quality_bonus", 1.0)) - 1.0 + (0.0 if commission else player.trade_bonus("craft_quality_pct")))
	var odds := rarity_odds(effective, reinforce, highest_floor)
	if commission:
		odds["rare"] += odds["epic"]
		odds["epic"] = 0.0
	return odds


static func roll_from(rng: RandomNumberGenerator, odds: Dictionary) -> String:
	var roll := rng.randf()
	for id: String in ["epic", "rare", "uncommon"]:
		roll -= float(odds[id])
		if roll < 0.0:
			return id
	return "common"


## Coste extra de reforzar una receta de equipo: esencia fuerte del tier y oro igual al de la receta.
static func reinforce_cost(recipe: Dictionary, tier: int) -> Dictionary:
	return {"materials": {MaterialCatalog.material_id("strongess", tier): 1 + tier}, "gold": RecipeCatalog.gold_at(recipe, tier)}


## Se puede reforzar una receta de equipo si la maestria del taller llega a REINFORCE_SKILL y, con `highest_floor` > 0,
## si el azul ya es alcanzable (`items.json > crafting.rarity_floor.rare`): antes no daria nada y gastaria esencia y oro.
static func can_reinforce(player: PlayerSim, recipe: Dictionary, highest_floor: int = 0) -> bool:
	if highest_floor > 0 and highest_floor < reinforce_floor():
		return false
	return not (RecipeCatalog.is_refine(recipe) or RecipeCatalog.is_consumable(recipe) or RecipeCatalog.is_orb(recipe)) and player.skill_of(String(recipe["station"])) >= REINFORCE_SKILL


## Piso desde el que se puede reforzar (el del azul fabricado).
static func reinforce_floor() -> int:
	return int((ItemCatalog.crafting().get("rarity_floor", {}) as Dictionary).get("rare", 0))


static func _rarity_index(rarity_id: String) -> int:
	var rarities := ItemCatalog.rarities()
	for i: int in range(rarities.size()):
		if String(rarities[i]["id"]) == rarity_id:
			return i
	return 0


## Motivo por el que no se puede fabricar `recipe_id` en `tier` (o "" si se puede): unknown, unknown_recipe (no la conoces), busy (fuera de zona
## segura), class (es el taller de otra clase: solo por encargo), tier (mayor que `max_tier`), skill (maestria baja para ese tier), materials, gold, full (mochila llena) o stack (tope de pila).
static func reason(player: PlayerSim, recipe_id: String, tier: int, max_tier: int, reinforce: bool = false, commission: bool = false, town_price: float = 1.0) -> String:
	var recipe := RecipeCatalog.recipe(recipe_id)
	if recipe.is_empty():
		return "unknown"
	if not player.rule("allow_gear"):
		return "rules"                                  # en PvP no se fabrica: la maestria y el equipo no cuentan
	if not player.safe_zone:
		return "busy"
	if commission:
		if is_own(player, String(recipe["station"])) or reinforce:
			return "unknown"
		if not commissionable(recipe):
			return "unknown_recipe"
	elif not is_own(player, String(recipe["station"])):
		return "class"
	elif not player.knows_recipe(recipe_id):
		return "unknown_recipe"
	if tier < 1 or tier > max_tier or tier > MaterialCatalog.tier_count():
		return "tier"
	if not commission and player.skill_of(String(recipe["station"])) < RecipeCatalog.SKILL_PER_TIER * (tier - 1):
		return "skill"
	if not player.has_materials(RecipeCatalog.cost_at(recipe, tier)):
		return "materials"
	if player.gold < (commission_price(recipe, tier, town_price) if commission else RecipeCatalog.gold_at(recipe, tier)):
		return "gold"
	if reinforce:
		if not can_reinforce(player, recipe):
			return "reinforce"                          # solo equipo y con maestria suficiente
		var extra := reinforce_cost(recipe, tier)
		if not player.has_materials(extra["materials"]):
			return "materials"
		if player.gold < RecipeCatalog.gold_at(recipe, tier) + int(extra["gold"]):
			return "gold"
	if RecipeCatalog.is_refine(recipe):
		return ""
	if RecipeCatalog.is_orb(recipe):
		return "stack" if player.orb_count(String(recipe["orb"])) >= OrbCatalog.stack_limit() else ""
	if RecipeCatalog.is_consumable(recipe):
		var made := RecipeCatalog.consumable_at(recipe, tier)
		if player.consumable_count(made) >= ConsumableCatalog.stack_limit(made):
			return "stack"                              # el tope de pila de pociones es bajo: no se fabrican de mas
	elif not player.bag_has_room():
		return "full"
	return ""


## Gasta el coste, tira la subida de maestria y el producto (sin entregarlo). Devuelve {skill_up, difficulty, product: {item | consumable | material+amount}}.
static func _resolve(player: PlayerSim, rng: RandomNumberGenerator, recipe: Dictionary, tier: int, reinforce: bool = false, highest_floor: int = 0, commission: bool = false, author: String = "", town_price: float = 1.0) -> Dictionary:
	var station := String(recipe["station"])
	var skill := player.skill_of(station)
	player.spend_materials(RecipeCatalog.cost_at(recipe, tier))
	player.spend_gold(commission_price(recipe, tier, town_price) if commission else RecipeCatalog.gold_at(recipe, tier))
	if reinforce:
		var extra := reinforce_cost(recipe, tier)
		player.spend_materials(extra["materials"])
		player.spend_gold(int(extra["gold"]))
	var difficulty := RecipeCatalog.difficulty(recipe, tier, skill)
	var chance := float(SKILL_UP_CHANCE[difficulty])
	var skill_up := not commission and chance > 0.0 and skill < RecipeCatalog.MAX_SKILL and rng.randf() < chance
	var product: Dictionary = {}
	if RecipeCatalog.is_refine(recipe):
		product = {"material": MaterialCatalog.material_id(String(recipe["material"]), tier), "amount": int(recipe.get("yield", 1))}
	elif RecipeCatalog.is_consumable(recipe):
		product = {"consumable": RecipeCatalog.consumable_at(recipe, tier)}
	elif RecipeCatalog.is_orb(recipe):
		product = {"orb": String(recipe["orb"])}
	else:
		var rarity_id := roll_from(rng, odds_for(player, recipe, reinforce, highest_floor, commission))
		var made := ItemGen.roll_item(rng, tier, rarity_id, "", "", String(recipe["item"]))
		made["crafted"] = true                              # se vende por `crafting.sell_mult` del valor (ItemCatalog.sell_value)
		_sign(player, made, recipe, commission, author)
		product = {"item": made}
	return {"skill_up": skill_up, "difficulty": difficulty, "product": product}


## Quién lo hizo y la primera línea de su historia.
static func _sign(player: PlayerSim, made: Dictionary, recipe: Dictionary, commission: bool, author: String) -> void:
	var spec := RecipeCatalog.station(String(recipe["station"]))
	var name := author if not author.is_empty() else player.character_name
	var maker := String(spec.get("master", name)) if commission else name
	made["maker"] = maker
	var fact := "%s por %s (%s)" % [spec.get("verb", "Hecho"), maker, spec.get("name", "taller")]
	if commission:
		fact += ", por encargo de %s" % name
	made["history"] = [fact]


## Entrega el producto. false si no cabe (mochila llena o pila de consumible al tope): no se pierde, se queda en la cola.
static func _deliver(player: PlayerSim, product: Dictionary) -> bool:
	if product.has("material"):
		player.add_material(String(product["material"]), int(product["amount"]))
	elif product.has("orb"):
		if player.orb_count(String(product["orb"])) >= OrbCatalog.stack_limit():
			return false
		player.give_orb(String(product["orb"]))
	elif product.has("consumable"):
		if player.consumable_count(String(product["consumable"])) >= ConsumableCatalog.stack_limit(String(product["consumable"])):
			return false
		player.add_consumable(String(product["consumable"]), 1)
	else:
		if not player.bag_has_room():
			return false
		player.add_item(product["item"])
	return true


## Fabrica al instante (atajo de laboratorio y de pruebas; el juego usa `enqueue`). Devuelve {"ok": true, "item"|"consumable"|"material": ..., "skill_up": bool} o {"ok": false, "reason": motivo}.
static func craft(player: PlayerSim, rng: RandomNumberGenerator, recipe_id: String, tier: int, max_tier: int, highest_floor: int = 0) -> Dictionary:
	var why := reason(player, recipe_id, tier, max_tier)
	if why != "":
		return {"ok": false, "reason": why}
	var resolved := _resolve(player, rng, RecipeCatalog.recipe(recipe_id), tier, false, highest_floor)
	if bool(resolved["skill_up"]):
		player.add_skill(String(RecipeCatalog.recipe(recipe_id)["station"]), 1)
	_deliver(player, resolved["product"])
	var out := {"ok": true, "skill_up": resolved["skill_up"], "difficulty": resolved["difficulty"]}
	out.merge(resolved["product"])
	return out


# --- Cola de fabricacion (con tiempo; sigue corriendo con el juego cerrado) -------------------------------------------------------------

## Hora actual en segundos (reloj del sistema): el progreso de la cola se guarda con marcas de tiempo y por eso avanza con el juego cerrado.
static func now() -> float:
	return Time.get_unix_time_from_system()


## Entradas de la cola de una estacion.
static func queue_of(player: PlayerSim, station: String) -> Array:
	return player.craft_queue.filter(func(entry: Dictionary) -> bool: return String(entry["station"]) == station)


## Segundos que le quedan a una entrada (0 si esta lista). Si el reloj retrocede, nunca queda mas que su duracion total.
static func remaining(entry: Dictionary, at: float) -> float:
	return clampf(float(entry["ready"]) - at, 0.0, float(entry["ready"]) - float(entry["started"]))


## Encarga una fabricacion: gasta materiales y oro ya, y el producto llega cuando pasa su tiempo. Ademas de los motivos de `reason`: queue (cola llena).
## Devuelve {"ok": true, "entry": {...}} o {"ok": false, "reason": motivo}.
static func enqueue(player: PlayerSim, rng: RandomNumberGenerator, recipe_id: String, tier: int, max_tier: int, at: float, reinforce: bool = false, highest_floor: int = 0, commission: bool = false, author: String = "", town_price: float = 1.0) -> Dictionary:
	var recipe := RecipeCatalog.recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "unknown"}
	var station := String(recipe["station"])
	if queue_of(player, station).size() >= RecipeCatalog.queue_slots(player.skill_of(station)) and not recipe.is_empty():
		# la cola llena se comprueba despues de lo demas para dar el motivo mas util
		var other := _reason_without_bag(player, recipe_id, tier, max_tier, reinforce, commission, town_price)
		return {"ok": false, "reason": other if other != "" else "queue"}
	var why := _reason_without_bag(player, recipe_id, tier, max_tier, reinforce, commission, town_price)
	if why != "":
		return {"ok": false, "reason": why}
	var seconds := RecipeCatalog.duration(recipe, tier, player.skill_of(station)) * maxf(1.0 + player.trade_bonus("craft_time_pct"), 0.4)
	var resolved := _resolve(player, rng, recipe, tier, reinforce, highest_floor, commission, author, town_price)
	player.craft_serial += 1
	var entry := {"id": player.craft_serial, "recipe_id": recipe_id, "station": station, "tier": tier, "started": at, "ready": at + seconds,
		"skill_up": resolved["skill_up"], "difficulty": resolved["difficulty"], "product": resolved["product"]}
	if commission:
		entry["commission"] = true
		entry["town_price"] = town_price  # lo que se pagó, para devolver lo justo si se cancela
	player.craft_queue.append(entry)
	player.inventory_changed.emit()
	return {"ok": true, "entry": entry}


## Como `reason` pero sin exigir sitio en la mochila ni en la pila: eso se mira al recoger (el producto espera en la cola).
static func _reason_without_bag(player: PlayerSim, recipe_id: String, tier: int, max_tier: int, reinforce: bool = false, commission: bool = false, town_price: float = 1.0) -> String:
	var why := reason(player, recipe_id, tier, max_tier, reinforce, commission, town_price)
	return "" if why == "full" or why == "stack" else why


## Entrega las fabricaciones terminadas (las que no caben esperan en la cola). Devuelve [{recipe_id, product, skill_up}].
static func collect(player: PlayerSim, at: float) -> Array:
	var delivered: Array = []
	for entry: Dictionary in player.craft_queue.duplicate():
		if remaining(entry, at) > 0.0 or not _deliver(player, entry["product"]):
			continue
		if bool(entry["skill_up"]):
			player.add_skill(String(entry["station"]), 1)
		player.craft_queue.erase(entry)
		delivered.append({"recipe_id": entry["recipe_id"], "product": entry["product"], "skill_up": entry["skill_up"]})
	if not delivered.is_empty():
		player.inventory_changed.emit()
	return delivered


## Cancela una fabricacion en curso y devuelve parte de lo gastado. {"ok": true, "refund": {...}, "gold": n} o {"ok": false, "reason": unknown | ready}.
static func cancel(player: PlayerSim, entry_id: int, at: float) -> Dictionary:
	for entry: Dictionary in player.craft_queue:
		if int(entry["id"]) != entry_id:
			continue
		if remaining(entry, at) <= 0.0:
			return {"ok": false, "reason": "ready"}
		var recipe := RecipeCatalog.recipe(String(entry["recipe_id"]))
		var fraction := float(RecipeCatalog.timing()["refund"])
		var refund: Dictionary = {}
		var cost := RecipeCatalog.cost_at(recipe, int(entry["tier"]))
		for id: String in cost:
			var back := int(floor(float(cost[id]) * fraction))
			if back > 0:
				refund[id] = back
				player.add_material(id, back)
		var paid := commission_price(recipe, int(entry["tier"]), float(entry.get("town_price", 1.0))) if entry.get("commission", false) else RecipeCatalog.gold_at(recipe, int(entry["tier"]))
		var gold_back := int(floor(float(paid) * fraction))
		player.add_gold(gold_back)
		player.craft_queue.erase(entry)
		player.inventory_changed.emit()
		return {"ok": true, "refund": refund, "gold": gold_back}
	return {"ok": false, "reason": "unknown"}


## Aprender una receta del entrenador: pide la maestria de la receta y oro. Devuelve {"ok"} o {"ok": false, "reason"} (unknown, known, class, not_trainer, skill, gold, busy).
static func learn(player: PlayerSim, recipe_id: String) -> Dictionary:
	var recipe := RecipeCatalog.recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "unknown"}
	if not player.safe_zone:
		return {"ok": false, "reason": "busy"}
	if player.knows_recipe(recipe_id):
		return {"ok": false, "reason": "known"}
	if not is_own(player, String(recipe["station"])):
		return {"ok": false, "reason": "class"}
	if String(recipe.get("learn", "default")) != "trainer":
		return {"ok": false, "reason": "not_trainer"}
	if player.skill_of(String(recipe["station"])) < int(recipe.get("skill", 1)):
		return {"ok": false, "reason": "skill"}
	if not player.spend_gold(RecipeCatalog.learn_price(recipe)):
		return {"ok": false, "reason": "gold"}
	player.learn_recipe(recipe_id)
	return {"ok": true}


# --- Desencantar y encantar ----------------------------------------------------------------------------------------


## Reactivos que da desencantar un objeto de esa rareza: {kind: [min, max, probabilidad]}.
const DISENCHANT := {
	"common": {"dust": [1, 2, 1.0]},
	"uncommon": {"dust": [1, 2, 1.0], "strongess": [1, 1, 0.6]},
	"rare": {"strongess": [1, 2, 1.0], "core": [1, 1, 0.35]},
	"epic": {"strongess": [1, 2, 1.0], "core": [1, 2, 0.8]},
	"legendary": {"core": [2, 3, 1.0]},
}


## Destruye el objeto de la mochila y da reactivos del tier del objeto. Solo en zona segura y nunca los unicos.
static func disenchant(player: PlayerSim, rng: RandomNumberGenerator, bag_index: int) -> Dictionary:
	if bag_index < 0 or bag_index >= player.bag.size():
		return {"ok": false, "reason": "unknown"}
	if not player.safe_zone:
		return {"ok": false, "reason": "busy"}
	var piece: Dictionary = player.bag[bag_index]
	var rarity := String(piece.get("rarity", "common"))
	if not DISENCHANT.has(rarity):
		return {"ok": false, "reason": "unique"}
	var tier := clampi(int(piece.get("tier", 1)), 1, MaterialCatalog.tier_count())
	var table: Dictionary = DISENCHANT[rarity]
	var got: Dictionary = {}
	for kind_id: String in table:
		var spec: Array = table[kind_id]
		if rng.randf() < float(spec[2]):
			got[MaterialCatalog.material_id(kind_id, tier)] = rng.randi_range(int(spec[0]), int(spec[1]))
	player.bag.remove_at(bag_index)
	for id: String in got:
		player.add_material(id, int(got[id]))
	player.inventory_changed.emit()
	return {"ok": true, "materials": got}


## Efectos que puede llevar un objeto concreto (los de su ranura) y cuantos admite su rareza (uncommon+ admite al menos 1).
static func enchant_options(piece: Dictionary) -> Array:
	var slot := String(ItemCatalog.item(String(piece.get("id", ""))).get("slot", ""))
	return ItemCatalog.effects().filter(func(e: Dictionary) -> bool: return (e["slots"] as Array).has(slot))


static func enchant_cap(piece: Dictionary) -> int:
	var rank := ItemCatalog.rarity_rank(String(piece.get("rarity", "common")))
	if rank < ItemCatalog.rarity_rank("uncommon") or String(piece.get("rarity", "")) == "unique":
		return 0
	return maxi(int(ItemCatalog.rarity(String(piece["rarity"])).get("effects", 0)), 1)


## Coste de encantar: {material_id: n} y oro. Verde: 2 esencias fuertes; azul o mejor: 1 nucleo + 1 esencia fuerte.
static func enchant_cost(piece: Dictionary) -> Dictionary:
	var tier := clampi(int(piece.get("tier", 1)), 1, MaterialCatalog.tier_count())
	var materials: Dictionary = {}
	if ItemCatalog.rarity_rank(String(piece.get("rarity", "common"))) <= ItemCatalog.rarity_rank("uncommon"):
		materials[MaterialCatalog.material_id("strongess", tier)] = 2
	else:
		materials[MaterialCatalog.material_id("core", tier)] = 1
		materials[MaterialCatalog.material_id("strongess", tier)] = 1
	return {"materials": materials, "gold": int(round(25.0 * ItemCatalog.tier_multiplier(tier)))}


## Pone el efecto `effect_id` (elegido, no al azar) en el objeto de la mochila: si ya llega al tope de su rareza sustituye el primero.
static func enchant(player: PlayerSim, bag_index: int, effect_id: String) -> Dictionary:
	if bag_index < 0 or bag_index >= player.bag.size():
		return {"ok": false, "reason": "unknown"}
	if not player.safe_zone:
		return {"ok": false, "reason": "busy"}
	var piece: Dictionary = player.bag[bag_index]
	var cap := enchant_cap(piece)
	if cap <= 0:
		return {"ok": false, "reason": "rarity"}
	var spec := ItemCatalog.effect(effect_id)
	if spec.is_empty() or not enchant_options(piece).any(func(e: Dictionary) -> bool: return String(e["id"]) == effect_id):
		return {"ok": false, "reason": "effect"}
	var cost := enchant_cost(piece)
	if not player.has_materials(cost["materials"]):
		return {"ok": false, "reason": "materials"}
	if player.gold < int(cost["gold"]):
		return {"ok": false, "reason": "gold"}
	player.spend_materials(cost["materials"])
	player.spend_gold(int(cost["gold"]))
	var scale := 1.0 + 0.1 * float(maxi(int(piece.get("tier", 1)) - 1, 0))
	var entry := {"id": effect_id, "v": snappedf((float(spec["min"]) + float(spec["max"])) * 0.5 * scale, 0.0005)}
	var fx: Array = (piece.get("fx", []) as Array).duplicate(true)
	var replaced := false
	for i: int in range(fx.size()):
		if String((fx[i] as Dictionary)["id"]) == effect_id:
			fx[i] = entry
			replaced = true
	if not replaced:
		if fx.size() >= cap:
			fx[0] = entry
		else:
			fx.append(entry)
	piece["fx"] = fx
	player.bag[bag_index] = piece
	player.inventory_changed.emit()
	return {"ok": true, "item": piece}
