## ItemCatalog — rarezas, ranuras, items base, afijos y botin, desde `data/items.json`.
##
## Esquema:
##   bag_size, tier_scale: tamano de la mochila y +X de stats por tier (0.30 = +30 %)
##   rarities: [{id, name, color [r,g,b], stat_mult, affixes, weight}] de peor a mejor
##   slots: [{id, name}]
##   items: [{id, name, slot, classes?, stats: {stat: valor}}]; `classes` restringe quien
##          puede equiparlo (las armas); sin el campo, todas las clases
##   affixes: [{stat, min, max}] bonus aleatorios (tantos como `affixes` de la rareza)
##   (rarities y items llevan `value_mult` / `value`: precio de venta)
##   loot: {normal_chance, boss_chance, gold_per_xp, rarity_bonus: {origen: bonus}}; el bonus
##          multiplica el peso de cada rareza por (1 + bonus x posicion)
## `look` (opcional) en un item base: {slot, piece, variants} es la capa LPC que el item
## muestra en el personaje (ver ClassLook); sin `look` (anillos) no se ve.
##   effects: [{id, name, stat, min, max, slots, text}] afijos con efecto real (la clave `stat` es un bono que PlayerSim
##            suma igual que los del arbol de talentos); cada rareza lleva `effects` de ellos
## Un item concreto es un Diccionario {id, rarity, tier, stats, fx?} (ver ItemGen); `fx` = [{id, v}].
class_name ItemCatalog
extends RefCounted

const PATH := "res://data/items.json"
## Stats que un item puede dar (los que PlayerSim sabe sumar).
const STATS := ["strength", "agility", "stamina", "intellect", "armor", "crit_chance", "attack_power_bonus", "spell_power_bonus", "weapon_min", "weapon_max"]

static var _data: Dictionary = {}
static var _errors: Array[String] = []
static var _loaded: bool = false


static func errors() -> Array[String]:
	_ensure_loaded()
	return _errors.duplicate()


static func bag_size() -> int:
	_ensure_loaded()
	return int(_data.get("bag_size", 40))


static func tier_multiplier(tier: int) -> float:
	_ensure_loaded()
	return 1.0 + float(_data.get("tier_scale", 0.3)) * float(maxi(tier - 1, 0))


static func rarities() -> Array:
	_ensure_loaded()
	return (_data.get("rarities", []) as Array).duplicate(true)


static func rarity_ids() -> Array:
	return rarities().map(func(r: Dictionary) -> String: return String(r["id"]))


static func rarity(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("rarities", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


## Posicion de la rareza (0 = la peor).
static func rarity_rank(id: String) -> int:
	return rarity_ids().find(id)


static func rarity_color(id: String) -> Color:
	var spec := rarity(id)
	if spec.is_empty():
		return Color.WHITE
	var c: Array = spec["color"]
	return Color(float(c[0]), float(c[1]), float(c[2]))


## Oro que da vender el item: valor base x multiplicador de rareza x multiplicador de tier.
## Los objetos unicos (uno por servidor) no se venden: valdrian ~25 veces un raro y romperian la economia.
static func can_sell(entry: Dictionary) -> bool:
	if String(entry.get("rarity", "")) == "unique":
		return false
	return not bool(item(String(entry.get("id", ""))).get("unique", false))


static func sell_value(entry: Dictionary) -> int:
	var base := item(String(entry.get("id", "")))
	var spec := rarity(String(entry.get("rarity", "common")))
	if base.is_empty() or spec.is_empty():
		return 0
	var effects_mult := 1.0 + 0.25 * float((entry.get("fx", []) as Array).size())       # cada efecto encarece el objeto
	var crafted_mult := float(crafting().get("sell_mult", 1.0)) if bool(entry.get("crafted", false)) else 1.0   # lo fabricado se vende barato: no imprime oro
	return maxi(1, int(round(float(base["value"]) * float(spec["value_mult"]) * tier_multiplier(int(entry.get("tier", 1))) * effects_mult * crafted_mult)))


## Manos que ocupa un item de arma: 1 (espada corta, daga, maza, varita) o 2 (espadon, arco, baston). Lo que no es arma, 0.
static func hands(item_id: String) -> int:
	var base := item(item_id)
	if base.is_empty() or String(base.get("slot", "")) != "weapon":
		return 0
	return int(base.get("hands", 1))


## Objeto de mano izquierda que no ocupa la mano (el carcaj va a la espalda): se puede llevar con un arma de dos manos.
static func is_free_hand(item_id: String) -> bool:
	return bool(item(item_id).get("free_hand", false))


## ¿Puede ir `item_id` en la ranura `slot`? Su ranura propia, o un arma de una mano en la mano izquierda (doble arma).
static func fits_slot(item_id: String, slot: String) -> bool:
	var own := String(item(item_id).get("slot", ""))
	return own == slot or (slot == "offhand" and own == "weapon" and hands(item_id) == 1)


static func slots() -> Array:
	_ensure_loaded()
	return (_data.get("slots", []) as Array).map(func(s: Dictionary) -> String: return String(s["id"]))


static func slot_name(id: String) -> String:
	_ensure_loaded()
	for entry: Variant in _data.get("slots", []):
		if String((entry as Dictionary)["id"]) == id:
			return String((entry as Dictionary)["name"])
	return id


static func has_item(id: String) -> bool:
	return not item(id).is_empty()


static func item(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("items", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


static func items() -> Array:
	_ensure_loaded()
	return (_data.get("items", []) as Array).duplicate(true)


static func affixes() -> Array:
	_ensure_loaded()
	return (_data.get("affixes", []) as Array).duplicate(true)


## Afijos con efecto (data/items.json > effects).
static func effects() -> Array:
	_ensure_loaded()
	return (_data.get("effects", []) as Array).duplicate(true)


static func effect(id: String) -> Dictionary:
	_ensure_loaded()
	for entry: Variant in _data.get("effects", []):
		if String((entry as Dictionary)["id"]) == id:
			return (entry as Dictionary).duplicate(true)
	return {}


## Bonos que dan los efectos de un objeto concreto: {clave_de_bono: valor}.
static func effect_bonus(entry: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for fx: Variant in entry.get("fx", []):
		var spec := effect(String((fx as Dictionary).get("id", "")))
		if spec.is_empty():
			continue
		var stat := String(spec["stat"])
		out[stat] = float(out.get(stat, 0.0)) + float((fx as Dictionary).get("v", 0.0))
	return out


## Lineas legibles de los efectos de un objeto ("+4,5 % de dano").
static func effect_lines(entry: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for fx: Variant in entry.get("fx", []):
		var spec := effect(String((fx as Dictionary).get("id", "")))
		if spec.is_empty():
			continue
		out.append(String(spec["text"]).replace("{v}", str(snappedf(float((fx as Dictionary).get("v", 0.0)) * 100.0, 0.1)).replace(".", ",")))
	return out


## Color con el que se tine el icono de un anillo (blanco si no tiene).
static func tint(id: String) -> Color:
	var spec := item(id)
	var raw: Variant = spec.get("tint")
	if raw is Array and (raw as Array).size() >= 3:
		return Color(float(raw[0]), float(raw[1]), float(raw[2]))
	return Color.WHITE


## Objetos basicos que vende el mercader (`shop: true`) y que `class_id` puede llevar.
static func shop_items(class_id: String = "") -> Array:
	return items().filter(func(e: Dictionary) -> bool: return bool(e.get("shop", false)) and (class_id == "" or can_equip_base(String(e["id"]), class_id)))


## Configuracion del mercader: {stock, tier_lag, rarity_weights}.
static func shop() -> Dictionary:
	_ensure_loaded()
	return (_data.get("shop", {}) as Dictionary).duplicate(true)


## Fabricacion (`items.json > crafting`): {rarity_floor: {rareza: piso}, sell_mult}.
static func crafting() -> Dictionary:
	_ensure_loaded()
	return (_data.get("crafting", {}) as Dictionary).duplicate(true)


static func loot() -> Dictionary:
	_ensure_loaded()
	return (_data.get("loot", {}) as Dictionary).duplicate(true)


## Items base de una ranura que `class_id` puede equipar ("" = sin filtrar clase).
static func items_for(slot: String, class_id: String = "") -> Array:
	var out: Array = []
	for entry: Dictionary in items():
		if String(entry["slot"]) != slot:
			continue
		if bool(entry.get("unique", false)):
			continue                    # los objetos unicos nunca salen al azar: solo por su cadena secreta
		if class_id != "" and not can_equip_base(String(entry["id"]), class_id):
			continue
		out.append(entry)
	return out


static func can_equip_base(item_id: String, class_id: String) -> bool:
	var base := item(item_id)
	if base.is_empty():
		return false
	if not base.has("classes"):
		return true
	return (base["classes"] as Array).has(class_id)


## Nombre de un objeto base a un tier: las lineas de armadura (`tier_names`, 10 nombres) cambian de nombre al subir de tier.
static func name_at_tier(base: Dictionary, tier: int) -> String:
	var names: Variant = base.get("tier_names")
	if names is Array and not (names as Array).is_empty():
		return String((names as Array)[clampi(tier - 1, 0, (names as Array).size() - 1)])
	return String(base.get("name", "?"))


## Un objeto base puede salir de botin a este tier (`tier_min` / `tier_max` opcionales; sin ellos, a cualquiera).
static func in_tier_band(base: Dictionary, tier: int) -> bool:
	return tier >= int(base.get("tier_min", 1)) and tier <= int(base.get("tier_max", 9999))


## Nombre para mostrar: "Raro Espada de hierro".
static func display_name(entry: Dictionary) -> String:
	var base := item(String(entry.get("id", "")))
	if base.is_empty():
		return "?"
	var prefix := String(rarity(String(entry.get("rarity", "common")))["name"]) if rarity(String(entry.get("rarity", "common"))).has("name") else ""
	var title := name_at_tier(base, int(entry.get("tier", 1)))
	var fx: Array = entry.get("fx", [])
	if not fx.is_empty():
		title = "%s %s" % [title, String(effect(String((fx[0] as Dictionary).get("id", ""))).get("name", ""))]   # "Espada ancha del Verdugo"
	return title if prefix == "" or String(entry.get("rarity", "common")) == "common" else "%s (%s)" % [title, prefix]


## Capa LPC que muestra un item concreto: [slot_visual, [pieza, variante]] o [] si no se
## ve. La variante sube con la rareza (cada tres rangos pasa a la siguiente).
static func look_layer(entry: Dictionary) -> Array:
	var base := item(String(entry.get("id", "")))
	if base.is_empty() or not base.has("look"):
		return []
	var look: Dictionary = base["look"]
	var piece := String(look["piece"])
	var variants: Array = look["variants"]
	var by_tier := false
	var from_tier := 1
	var tier := int(entry.get("tier", 1))
	for step: Dictionary in look.get("ladder", []):
		if tier >= int(step["tier"]):
			piece = String(step["piece"])
			variants = step["variants"]
			by_tier = bool(step.get("by_tier", false))
			from_tier = int(step["tier"])
	var pick := mini(variants.size() - 1, maxi(rarity_rank(String(entry.get("rarity", "common"))), 0) / 3)
	if by_tier:
		pick = clampi(tier - from_tier, 0, variants.size() - 1)
	var pair: Array = [piece, String(variants[pick])]
	if look.has("fallback"):                # prenda alternativa para el cuerpo que no tiene la pieza (ver LpcComposer.layers_from)
		pair.append(String((look["fallback"] as Dictionary)["piece"]))
		pair.append(String((look["fallback"] as Dictionary)["variant"]))
	return [String(look["slot"]), pair]


## Un item concreto es valido si su base existe, su rareza existe y solo trae stats conocidos.
static func is_valid_item(entry: Variant) -> bool:
	if not (entry is Dictionary):
		return false
	var dict: Dictionary = entry
	if not has_item(String(dict.get("id", ""))) or rarity_rank(String(dict.get("rarity", ""))) < 0 or not (dict.get("stats") is Dictionary):
		return false
	for stat: Variant in (dict["stats"] as Dictionary):
		if not STATS.has(String(stat)):
			return false
	if dict.has("fx"):
		if not (dict["fx"] is Array):
			return false
		for fx: Variant in (dict["fx"] as Array):
			if not (fx is Dictionary) or effect(String((fx as Dictionary).get("id", ""))).is_empty() or not _is_number((fx as Dictionary).get("v")):
				return false
	return true


## Copia del item con los tipos que dejan los JSON arreglados (tier entero).
static func normalized(entry: Dictionary) -> Dictionary:
	var copy := entry.duplicate(true)
	copy["tier"] = int(copy.get("tier", 1))
	return copy


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	_errors = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (parsed is Dictionary):
		_errors.append("%s: JSON invalido" % PATH)
		return
	var problems := validate(parsed)
	for problem: String in problems:
		_errors.append(problem)
	if problems.is_empty():
		_data = parsed


static func validate(data: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	if not _is_number(data.get("bag_size")) or float(data["bag_size"]) < 1.0:
		problems.append("bag_size debe ser >= 1")
	if not _is_number(data.get("tier_scale")) or float(data["tier_scale"]) < 0.0:
		problems.append("tier_scale debe ser >= 0")
	var rarity_ids_seen: Array = []
	var last_mult := 0.0
	var rarities_data: Variant = data.get("rarities")
	if not (rarities_data is Array) or (rarities_data as Array).is_empty():
		problems.append("falta la lista 'rarities'")
	else:
		for entry: Variant in rarities_data:
			if not (entry is Dictionary) or String((entry as Dictionary).get("id", "")).is_empty():
				problems.append("una rareza no tiene id")
				continue
			var spec: Dictionary = entry
			var id := String(spec["id"])
			if rarity_ids_seen.has(id):
				problems.append("rareza duplicada: %s" % id)
			rarity_ids_seen.append(id)
			if not (spec.get("color") is Array) or (spec["color"] as Array).size() < 3:
				problems.append("rareza %s: color debe ser [r, g, b]" % id)
			if not _is_number(spec.get("stat_mult")) or float(spec["stat_mult"]) < last_mult or float(spec["stat_mult"]) <= 0.0:
				problems.append("rareza %s: stat_mult debe ser > 0 y no bajar respecto a la anterior" % id)
			else:
				last_mult = float(spec["stat_mult"])
			if not _is_number(spec.get("affixes")) or int(spec["affixes"]) < 0:
				problems.append("rareza %s: affixes debe ser >= 0" % id)
			if spec.has("effects") and (not _is_number(spec["effects"]) or int(spec["effects"]) < 0):
				problems.append("rareza %s: effects debe ser >= 0" % id)
			if not _is_number(spec.get("weight")) or float(spec["weight"]) <= 0.0:
				problems.append("rareza %s: weight debe ser > 0" % id)
			if not _is_number(spec.get("value_mult")) or float(spec["value_mult"]) <= 0.0:
				problems.append("rareza %s: value_mult debe ser > 0" % id)
	var slot_ids: Array = []
	for entry: Variant in data.get("slots", []):
		if entry is Dictionary:
			slot_ids.append(String((entry as Dictionary).get("id", "")))
	if slot_ids.is_empty():
		problems.append("falta la lista 'slots'")
	var item_ids: Array = []
	var slots_with_items: Array = []
	for entry: Variant in data.get("items", []):
		if not (entry is Dictionary):
			problems.append("un item no es un objeto")
			continue
		var spec: Dictionary = entry
		var id := String(spec.get("id", ""))
		if id.is_empty() or item_ids.has(id):
			problems.append("item sin id o duplicado: '%s'" % id)
		item_ids.append(id)
		if not slot_ids.has(String(spec.get("slot", ""))):
			problems.append("item %s: ranura desconocida" % id)
		else:
			slots_with_items.append(String(spec["slot"]))
		if not _is_number(spec.get("value")) or float(spec["value"]) <= 0.0:
			problems.append("item %s: value debe ser > 0" % id)
		if String(spec.get("slot", "")) == "weapon" and not [1, 2].has(int(spec.get("hands", 0))):
			problems.append("item %s: un arma necesita hands 1 o 2" % id)
		if String(spec.get("slot", "")) != "weapon" and spec.has("hands"):
			problems.append("item %s: solo las armas llevan hands" % id)
		if not (spec.get("stats") is Dictionary) or (spec["stats"] as Dictionary).is_empty():
			problems.append("item %s: necesita stats" % id)
		else:
			for stat: Variant in (spec["stats"] as Dictionary):
				if not STATS.has(String(stat)) or not _is_number((spec["stats"] as Dictionary)[stat]) or float((spec["stats"] as Dictionary)[stat]) <= 0.0:
					problems.append("item %s: stat invalido '%s'" % [id, str(stat)])
		if spec.has("look") and (spec["look"] as Dictionary).has("ladder"):
			for step: Variant in (spec["look"] as Dictionary)["ladder"]:
				if not (step is Dictionary) or not _is_number((step as Dictionary).get("tier")) or String((step as Dictionary).get("piece", "")).is_empty() or not ((step as Dictionary).get("variants") is Array) or ((step as Dictionary)["variants"] as Array).is_empty():
					problems.append("item %s: peldano de look invalido" % id)
		if spec.has("look"):
			var look: Variant = spec["look"]
			if not (look is Dictionary) or not ["main_hand", "off_hand", "head", "chest", "legs", "feet", "bag", "shoulders"].has(String((look as Dictionary).get("slot", ""))) or String((look as Dictionary).get("piece", "")).is_empty() or not ((look as Dictionary).get("variants") is Array) or ((look as Dictionary)["variants"] as Array).is_empty():
				problems.append("item %s: look necesita slot, piece y variants" % id)
		if spec.has("tier_names") and (not (spec["tier_names"] is Array) or (spec["tier_names"] as Array).size() != 10):
			problems.append("item %s: tier_names necesita 10 nombres" % id)
		if spec.has("tier_max") and not _is_number(spec["tier_max"]):
			problems.append("item %s: tier_max debe ser numero" % id)
		if spec.has("classes") and (not (spec["classes"] is Array) or (spec["classes"] as Array).is_empty()):
			problems.append("item %s: classes debe ser una lista no vacia" % id)
		if spec.has("tint") and (not (spec["tint"] is Array) or (spec["tint"] as Array).size() < 3):
			problems.append("item %s: tint debe ser [r, g, b]" % id)
	for slot_id: String in slot_ids:
		if not slots_with_items.has(slot_id):
			problems.append("la ranura %s no tiene ningun item" % slot_id)
	if not (data.get("affixes") is Array) or (data["affixes"] as Array).is_empty():
		problems.append("falta la lista 'affixes'")
	else:
		for entry: Variant in data["affixes"]:
			if not (entry is Dictionary) or not STATS.has(String((entry as Dictionary).get("stat", ""))) or not _is_number((entry as Dictionary).get("min")) or not _is_number((entry as Dictionary).get("max")) or float(entry["min"]) <= 0.0 or float(entry["max"]) < float(entry["min"]):
				problems.append("afijo invalido: %s" % str(entry))
	var effect_ids: Array = []
	for entry: Variant in data.get("effects", []):
		if not (entry is Dictionary) or String((entry as Dictionary).get("id", "")).is_empty() or effect_ids.has(String((entry as Dictionary)["id"])):
			problems.append("efecto sin id o duplicado: %s" % str(entry))
			continue
		var fx_spec: Dictionary = entry
		effect_ids.append(String(fx_spec["id"]))
		if String(fx_spec.get("stat", "")).is_empty() or String(fx_spec.get("name", "")).is_empty() or not String(fx_spec.get("text", "")).contains("{v}"):
			problems.append("efecto %s: necesita stat, name y text con {v}" % String(fx_spec["id"]))
		if not _is_number(fx_spec.get("min")) or not _is_number(fx_spec.get("max")) or float(fx_spec["min"]) > float(fx_spec["max"]) or (float(fx_spec["min"]) <= 0.0 and float(fx_spec["max"]) >= 0.0):
			problems.append("efecto %s: min y max deben ir del mismo signo y min <= max" % String(fx_spec["id"]))
		if not (fx_spec.get("slots") is Array) or (fx_spec["slots"] as Array).is_empty():
			problems.append("efecto %s: slots debe ser una lista" % String(fx_spec["id"]))
		else:
			for slot_name: Variant in (fx_spec["slots"] as Array):
				if not slot_ids.has(String(slot_name)):
					problems.append("efecto %s: ranura desconocida '%s'" % [String(fx_spec["id"]), str(slot_name)])
	var loot_data: Variant = data.get("loot")
	if not (loot_data is Dictionary) or not _is_number((loot_data as Dictionary).get("normal_chance")) or not _is_number((loot_data as Dictionary).get("boss_chance")) or not ((loot_data as Dictionary).get("rarity_bonus") is Dictionary):
		problems.append("loot necesita normal_chance, boss_chance y rarity_bonus")
	return problems


static func _is_number(value: Variant) -> bool:
	return value is float or value is int
