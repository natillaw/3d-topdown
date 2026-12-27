## ItemGen — genera items concretos de forma determinista (el RNG lo pone quien llama).
##
## Un item es {id, rarity, tier, stats}: los stats base del item x multiplicador de
## rareza x multiplicador de tier, mas un afijo aleatorio por cada `affixes` de la
## rareza. Con el mismo RNG (misma semilla y estado) siempre sale el mismo item.
class_name ItemGen
extends RefCounted


## Elige una rareza; `bonus` multiplica el peso de cada una por (1 + bonus x posicion),
## asi los jefes y cofres favorecen las raras sin descartar las comunes.
## Piso en el que se sortea el botin (lo pone CombatWorld.load_layout; 0 = ciudad, tiendas y pruebas: sin compuertas). Las
## compuertas de data/items.json (loot.rarity_gates) frenan el azul y el morado en los primeros pisos: el azul es la meta de los pisos
## 5-7 y el morado es del jefe (docs/ECONOMIA.md). `origin` es la clave de loot.rarity_bonus ("normal", "boss"...): los de `bypass` saltan la compuerta.
static var floor_context: int = 0
## Pisos por debajo del mas alto abierto en que se juega (lo pone GameSession): el botin normal cae menos en pisos muy faciles (FloorPayout.loot_mult).
static var farm_gap: int = 0


static func _gate_mult(rarity_id: String, origin: String) -> float:
	if floor_context <= 0:
		return 1.0
	var gate: Dictionary = (ItemCatalog.loot().get("rarity_gates", {}) as Dictionary).get(rarity_id, {})
	if gate.is_empty() or floor_context >= int(gate["floor"]) or (gate.get("bypass", []) as Array).has(origin):
		return 1.0
	return float(gate["mult"])


static func roll_rarity(rng: RandomNumberGenerator, bonus: float = 0.0, origin: String = "") -> String:
	var rarities := ItemCatalog.rarities()
	var total := 0.0
	var weights: Array = []
	for i: int in range(rarities.size()):
		# "unique" nunca sale del azar: solo se consigue con su cadena secreta (UniqueRegistry).
		var weight := 0.0 if String(rarities[i]["id"]) == "unique" else float(rarities[i]["weight"]) * (1.0 + bonus * float(i)) * _gate_mult(String(rarities[i]["id"]), origin)
		weights.append(weight)
		total += weight
	var roll := rng.randf() * total
	for i: int in range(rarities.size()):
		roll -= float(weights[i])
		if roll <= 0.0:
			return String(rarities[i]["id"])
	return String(rarities[rarities.size() - 1]["id"])


## `slot`, `rarity` e `item_id` vacios se eligen al azar; `class_id` filtra los items
## que esa clase puede equipar.
static func roll_item(rng: RandomNumberGenerator, tier: int, rarity: String = "", slot: String = "", class_id: String = "", item_id: String = "", bonus: float = 0.0, origin: String = "") -> Dictionary:
	var base: Dictionary = ItemCatalog.item(item_id)
	if base.is_empty():
		var slots := ItemCatalog.slots()
		var chosen_slot := slot if slot != "" else String(slots[rng.randi_range(0, slots.size() - 1)])
		var candidates := ItemCatalog.items_for(chosen_slot, class_id)
		var in_band: Array = candidates.filter(func(c: Dictionary) -> bool: return ItemCatalog.in_tier_band(c, tier))     # las lineas de armadura mandan en los tiers altos
		if not in_band.is_empty():
			candidates = in_band
		base = candidates[rng.randi_range(0, candidates.size() - 1)]
	var rarity_id := rarity if rarity != "" else roll_rarity(rng, bonus, origin)
	var spec := ItemCatalog.rarity(rarity_id)
	var scale := float(spec["stat_mult"]) * ItemCatalog.tier_multiplier(tier)
	var stats: Dictionary = {}
	for stat: String in base["stats"]:
		stats[stat] = _round_stat(stat, float(base["stats"][stat]) * scale)
	var pool := ItemCatalog.affixes()
	for i: int in range(int(spec["affixes"])):
		var affix: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
		var value := rng.randf_range(float(affix["min"]), float(affix["max"])) * scale
		var stat := String(affix["stat"])
		stats[stat] = _round_stat(stat, float(stats.get(stat, 0.0)) + value)
	var out := {"id": String(base["id"]), "rarity": rarity_id, "tier": tier, "stats": stats}
	var fx := _roll_effects(rng, String(base["slot"]), int(spec.get("effects", 0)), tier)
	if not fx.is_empty():
		out["fx"] = fx
	return out


## Efectos del objeto (afijos con efecto real): tantos como marca su rareza, sin repetir, de los que caben en su ranura.
## El valor se escala un 10 % por tier; los efectos con signo negativo (menos dano recibido...) se mantienen negativos.
static func _roll_effects(rng: RandomNumberGenerator, slot: String, count: int, tier: int) -> Array:
	var out: Array = []
	if count <= 0:
		return out
	var pool: Array = ItemCatalog.effects().filter(func(e: Dictionary) -> bool: return (e["slots"] as Array).has(slot))
	var scale := 1.0 + 0.1 * float(maxi(tier - 1, 0))
	for i: int in range(mini(count, pool.size())):
		var index := rng.randi_range(0, pool.size() - 1)
		var spec: Dictionary = pool[index]
		pool.remove_at(index)
		var value := rng.randf_range(float(spec["min"]), float(spec["max"])) * scale
		out.append({"id": String(spec["id"]), "v": snappedf(value, 0.0005)})
	return out


## Objeto unico: stats de un raro (no mas) con rareza `unique`; la pasiva viene del propio objeto base.
static func make_unique(rng: RandomNumberGenerator, tier: int, item_id: String) -> Dictionary:
	var item := roll_item(rng, tier, "rare", "", "", item_id)
	item["rarity"] = "unique"
	return item


## Botin de un enemigo muerto: devuelve el item o {} si no suelta nada.
## `kind`: "normal", "mid_boss" o "boss" (tambien la clave del bonus de rareza).
## `table` es el bloque `loot` del enemigo (opcional): `chance` cambia la probabilidad y
## `slots` limita las ranuras que puede soltar.
static func roll_drop(rng: RandomNumberGenerator, tier: int, kind: String, table: Dictionary = {}) -> Dictionary:
	var loot := ItemCatalog.loot()
	var bonus := float((loot["rarity_bonus"] as Dictionary).get(kind, 0.0))
	# Items propios del enemigo (`items`: [{id, chance}]): cada uno tira por separado, antes del botin generico.
	for entry: Dictionary in table.get("items", []):
		if rng.randf() < float(entry["chance"]):
			return roll_item(rng, tier, "", "", "", String(entry["id"]), bonus, kind)
	var chance := float(loot["boss_chance"]) if kind != "normal" else float(loot["normal_chance"])
	chance = float(table.get("chance", chance))
	if kind == "normal":
		chance *= FloorPayout.loot_mult(farm_gap)
	if rng.randf() >= chance:
		return {}
	var slot := ""
	var slots: Array = table.get("slots", [])
	if not slots.is_empty():
		slot = String(slots[rng.randi_range(0, slots.size() - 1)])
	return roll_item(rng, tier, _boss_epic(rng, kind), slot, "", "", bonus, kind)


## Un jefe final casi siempre suelta morado (loot.boss_epic_chance): "" = tirada normal.
static func _boss_epic(rng: RandomNumberGenerator, kind: String) -> String:
	if (kind == "boss" or kind == "floor_chest_boss") and rng.randf() < float(ItemCatalog.loot().get("boss_epic_chance", 0.0)):
		return "epic"
	return ""


## Cofre al completar un piso por primera vez: siempre da un item.
static func roll_chest(rng: RandomNumberGenerator, tier: int, spike: String) -> Dictionary:
	var key := "floor_chest" if spike == "" else "floor_chest_" + spike
	var bonus := float((ItemCatalog.loot()["rarity_bonus"] as Dictionary).get(key, 0.0))
	return roll_item(rng, tier, _boss_epic(rng, key), "", "", "", bonus, key)


## Recompensa de cofres y eventos: `key` es una entrada de items.json loot.rarity_bonus (chest_wood, chest_iron...).
static func roll_reward(rng: RandomNumberGenerator, tier: int, key: String) -> Dictionary:
	var bonus := float((ItemCatalog.loot()["rarity_bonus"] as Dictionary).get(key, 0.0))
	return roll_item(rng, tier, "", "", "", "", bonus, key)


static func _round_stat(stat: String, value: float) -> float:
	if stat == "crit_chance":
		return snappedf(value, 0.001)
	return snappedf(value, 0.1)
