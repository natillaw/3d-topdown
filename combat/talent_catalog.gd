## TalentCatalog — arbol de talentos en grafo (estilo Path of Exile) y subclases por clase (data/talents.json).
##
## Reglas (datos, no codigo): el arbol se abre al nivel `unlock_level`; cada nivel desde `first_point_level` da 1
## punto; un nodo se puede coger si esta unido por una arista a la raiz o a un nodo ya cogido. Las subclases se eligen
## una vez, con el arbol abierto y tras vencer al jefe del piso 10 (`subclass_flag`); no dan stats: sustituyen skills.
## Los datos los genera tools/gen_talent_tree.py.
class_name TalentCatalog
extends RefCounted

const PATH := "res://data/talents.json"
const BONUS_KEYS: Array[String] = ["strength", "agility", "intellect", "stamina", "armor", "crit_chance", "crit_damage_pct", "max_health_pct", "damage_pct", "damage_taken_pct", "mobility_cooldown_pct", "cooldown_pct", "kill_heal_pct", "low_health_damage_pct", "execute_damage_pct", "ult_charge_pct", "gather_time_pct", "craft_time_pct", "craft_quality_pct"]
const KINDS: Array[String] = ["root", "minor", "notable", "keystone"]

## Valor ("puntos de poder") de una unidad de cada efecto (el mismo que usa tools/gen_talent_tree.py): un nodo menor vale 1,
## un notable 5 y un nodo clave deja +5 netos. Sirve para comprobar que el arbol esta equilibrado entre ramas y clases.
const POWER := {"damage_pct": 166.667, "crit_chance": 250.0, "crit_damage_pct": 50.0, "execute_damage_pct": 83.333, "low_health_damage_pct": 83.333, "armor": 0.5, "max_health_pct": 125.0, "damage_taken_pct": -200.0, "kill_heal_pct": 500.0, "stamina": 1.0, "mobility_cooldown_pct": -100.0, "cooldown_pct": -125.0, "ult_charge_pct": 50.0, "gather_time_pct": -25.0, "craft_time_pct": -25.0, "craft_quality_pct": 33.333, "strength": 1.0, "agility": 1.0, "intellect": 1.0}

static var _data: Dictionary = {}
## data/traits.json por id, con su clase, su nivel y "kind": "trait" (no son nodos del árbol).
static var _traits: Dictionary = {}
## Por clase: {"nodes": {id: nodo}, "adjacent": {id: [ids]}}
static var _graphs: Dictionary = {}


static func _ensure_loaded() -> void:
	if not _data.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		_data = parsed
	var traits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/traits.json"))
	for class_id: String in traits:
		if class_id == "_doc":
			continue
		for tier: String in traits[class_id]:
			for entry: Dictionary in traits[class_id][tier]:
				_traits[entry["id"]] = entry.merged({"class": class_id, "tier": int(tier), "kind": "trait", "effects": {}})


## Un talento de nivel 2 o 4, o {} si `id` no lo es.
static func trait_of(id: String) -> Dictionary:
	_ensure_loaded()
	return _traits.get(id, {})


## Los talentos de la clase que se eligen en ese nivel.
static func trait_ids(class_id: String, tier: int) -> Array:
	_ensure_loaded()
	return _traits.keys().filter(func(id: String) -> bool: return _traits[id]["class"] == class_id and _traits[id]["tier"] == tier)


static func _graph(class_id: String) -> Dictionary:
	_ensure_loaded()
	if _graphs.has(class_id):
		return _graphs[class_id]
	var nodes: Dictionary = {}
	var adjacent: Dictionary = {}
	var tree: Dictionary = (((_data.get("classes", {}) as Dictionary).get(class_id, {}) as Dictionary).get("tree", {}) as Dictionary)
	for entry: Variant in tree.get("nodes", []):
		var node: Dictionary = entry
		nodes[String(node["id"])] = node
		adjacent[String(node["id"])] = []
	for edge: Variant in tree.get("edges", []):
		var pair: Array = edge
		if adjacent.has(String(pair[0])) and adjacent.has(String(pair[1])):
			(adjacent[String(pair[0])] as Array).append(String(pair[1]))
			(adjacent[String(pair[1])] as Array).append(String(pair[0]))
	_graphs[class_id] = {"nodes": nodes, "adjacent": adjacent, "root": "%s_root" % class_id}
	return _graphs[class_id]


static func unlock_level() -> int:
	_ensure_loaded()
	return int(_data.get("unlock_level", 10))


static func first_point_level() -> int:
	_ensure_loaded()
	return int(_data.get("first_point_level", 2))


static func respec_gold_per_point() -> int:
	_ensure_loaded()
	return int(_data.get("respec_gold_per_point", 40))


static func refund_gold() -> int:
	_ensure_loaded()
	return int(_data.get("refund_gold", 25))


static func subclass_flag() -> String:
	_ensure_loaded()
	return String(_data.get("subclass_flag", "garrick_defeated"))


## Niveles en los que se elige un talento (data/talents.json > pick_levels).
static func pick_levels() -> Array:
	_ensure_loaded()
	return (_data.get("pick_levels", []) as Array).map(func(v: Variant) -> int: return int(v))


## Puntos ganados por llegar a `level`: uno en cada nivel señalado y, pasado el último, uno por nivel.
static func points_for_level(level: int) -> int:
	var levels := pick_levels()
	if levels.is_empty():
		return 0
	return levels.filter(func(v: int) -> bool: return v <= level).size() + maxi(level - int(levels[-1]), 0)


## Lo que se ofrece ahora: los talentos de combate del nivel 2 o del 4 y, ya cogidos, de cada rama de la clase (las de las subclases), su primer notable sin coger.
static func offer(class_id: String, ranks: Dictionary) -> Array:
	for tier: int in pick_levels().slice(0, 2):  # niveles 2 y 4: talentos de combate; después, notables del árbol
		var ids_of_tier := trait_ids(class_id, tier)
		if not ids_of_tier.is_empty() and not ids_of_tier.any(func(id: String) -> bool: return ranks.has(id)):
			return ids_of_tier
	var ids := (_graph(class_id)["nodes"] as Dictionary).keys()
	ids.sort()
	var out: Array = []
	for sub: Dictionary in subclasses(class_id):
		var prefix := "%s_%s_" % [class_id, sub["id"]]
		for id: String in ids:
			if id.begins_with(prefix) and String(node(class_id, id)["kind"]) == "notable" and not ranks.has(id):
				out.append(id)
				break
	return out


## Nombre visible de la rama de un nodo ("" si no es de una subclase).
static func branch_name(class_id: String, node_id: String) -> String:
	for sub: Dictionary in subclasses(class_id):
		if node_id.begins_with("%s_%s_" % [class_id, sub["id"]]):
			return String(sub["name"])
	return ""


static func root_id(class_id: String) -> String:
	return String(_graph(class_id)["root"])


## Todos los nodos del arbol de la clase (copias).
static func nodes(class_id: String) -> Array:
	var out: Array = []
	for id: String in (_graph(class_id)["nodes"] as Dictionary):
		out.append(((_graph(class_id)["nodes"] as Dictionary)[id] as Dictionary).duplicate(true))
	return out


## Los nodos del arbol sin copiarlos (solo lectura): para dibujar el lienzo cada fotograma sin duplicar 289 diccionarios.
static func nodes_view(class_id: String) -> Array:
	return (_graph(class_id)["nodes"] as Dictionary).values()


## Puntos de poder de un conjunto de efectos ({clave: valor}).
static func power_of(effects: Dictionary) -> float:
	var total := 0.0
	for key: String in effects:
		total += float(effects[key]) * float(POWER.get(key, 0.0))
	return total


static func node(class_id: String, node_id: String) -> Dictionary:
	var found: Dictionary = (_graph(class_id)["nodes"] as Dictionary).get(node_id, {})
	if found.is_empty() and trait_of(node_id).get("class", "") == class_id:
		return trait_of(node_id)
	return found


static func neighbors(class_id: String, node_id: String) -> Array:
	return ((_graph(class_id)["adjacent"] as Dictionary).get(node_id, []) as Array)


static func edges(class_id: String) -> Array:
	_ensure_loaded()
	return ((((_data.get("classes", {}) as Dictionary).get(class_id, {}) as Dictionary).get("tree", {}) as Dictionary).get("edges", []) as Array)


static func subclasses(class_id: String) -> Array:
	_ensure_loaded()
	return (((_data.get("classes", {}) as Dictionary).get(class_id, {}) as Dictionary).get("subclasses", []) as Array).duplicate(true)


static func subclass(class_id: String, subclass_id: String) -> Dictionary:
	for entry: Dictionary in subclasses(class_id):
		if String(entry["id"]) == subclass_id:
			return entry
	return {}


## Puntos gastados: cuantos nodos del arbol de la clase hay cogidos en `ranks` ({node_id: 1}).
static func spent(class_id: String, ranks: Dictionary) -> int:
	var total := 0
	for id: String in ranks:
		if int(ranks[id]) > 0 and not node(class_id, id).is_empty() and String(node(class_id, id)["kind"]) != "root":
			total += 1
	return total


## ¿Se puede coger `node_id`? Debe estar junto a la raiz o a un nodo cogido y no estar cogido ya.
static func reachable(class_id: String, ranks: Dictionary, node_id: String) -> bool:
	for other: String in neighbors(class_id, node_id):
		if other == root_id(class_id) or int(ranks.get(other, 0)) > 0:
			return true
	return false


## Camino mas corto hasta `node_id` desde el origen o desde cualquier nodo cogido: los nodos que faltan por coger, en orden,
## con `node_id` el ultimo. Vacio si ya esta cogido o no existe. Sirve para el tooltip ("faltan N nodos") y para resaltarlo.
static func path_to(class_id: String, ranks: Dictionary, node_id: String) -> Array:
	if node(class_id, node_id).is_empty() or int(ranks.get(node_id, 0)) > 0 or node_id == root_id(class_id):
		return []
	var parent: Dictionary = {}
	var queue: Array = [root_id(class_id)]
	parent[root_id(class_id)] = ""
	for id: String in ranks:
		if int(ranks[id]) > 0 and not parent.has(id):
			parent[id] = ""
			queue.append(id)
	var head := 0
	while head < queue.size():
		var current: String = queue[head]
		head += 1
		if current == node_id:
			break
		for other: String in neighbors(class_id, current):
			if not parent.has(other):
				parent[other] = current
				queue.append(other)
	if not parent.has(node_id):
		return []
	var path: Array = []
	var step := node_id
	while step != "" and int(ranks.get(step, 0)) <= 0 and step != root_id(class_id):
		path.push_front(step)
		step = String(parent[step])
	return path


## ¿Seguirian todos los nodos cogidos conectados a la raiz si se quitase `node_id`? (para poder devolverlo)
static func can_refund(class_id: String, ranks: Dictionary, node_id: String) -> bool:
	if int(ranks.get(node_id, 0)) <= 0:
		return false
	var left: Dictionary = {}
	for id: String in ranks:
		if int(ranks[id]) > 0 and id != node_id:
			left[id] = true
	var seen: Dictionary = {}
	var queue: Array = [root_id(class_id)]
	seen[root_id(class_id)] = true
	while not queue.is_empty():
		var current: String = queue.pop_back()
		for other: String in neighbors(class_id, current):
			if left.has(other) and not seen.has(other):
				seen[other] = true
				queue.append(other)
	return seen.size() - 1 == left.size()


## Suma de bonos de los nodos cogidos. Devuelve {clave: valor}. La subclase no suma stats (cambia skills).
static func bonuses(class_id: String, ranks: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in ranks:
		if int(ranks[id]) <= 0:
			continue
		var entry := node(class_id, id)
		for key: String in entry.get("effects", {}):
			out[key] = float(out.get(key, 0.0)) + float(entry["effects"][key])
	return out


## Texto corto de un efecto para el tooltip ("+0.6 % de dano", "-12 % de vida maxima").
static func effect_text(key: String, value: float) -> String:
	var names := {"strength": "Fuerza", "agility": "Agilidad", "intellect": "Intelecto", "stamina": "Aguante", "armor": "Armadura", "crit_chance": "probabilidad de crítico", "crit_damage_pct": "daño crítico", "max_health_pct": "vida máxima", "damage_pct": "daño", "damage_taken_pct": "daño recibido", "mobility_cooldown_pct": "recarga de movilidad", "cooldown_pct": "recarga de habilidades", "kill_heal_pct": "vida al matar", "low_health_damage_pct": "daño con menos del 40 % de vida", "execute_damage_pct": "daño a enemigos por debajo del 30 %", "ult_charge_pct": "carga de la ultimate", "gather_time_pct": "tiempo de recolección", "craft_time_pct": "tiempo de fabricación", "craft_quality_pct": "calidad al fabricar"}
	var label := String(names.get(key, key))
	if key in ["strength", "agility", "intellect", "stamina", "armor"]:
		return "%s %s" % [_signed(value), label]
	var percent := value * 100.0
	return "%s %% %s" % [_signed(percent), label]


## "+2", "+2,4", "-1,5": con signo y coma, sin decimales de sobra.
static func _signed(value: float) -> String:
	var text := "%+.2f" % value
	return text.rstrip("0").rstrip(".").replace(".", ",")


## Errores de forma de los datos (vacio = bien).
static func errors() -> Array[String]:
	_ensure_loaded()
	var out: Array[String] = []
	if _data.is_empty():
		out.append("talents.json no se puede leer")
		return out
	for class_id: String in ClassCatalog.all_ids():
		var graph := _graph(class_id)
		var all_nodes: Dictionary = graph["nodes"]
		if all_nodes.size() < 200:
			out.append("%s: el arbol necesita al menos 200 nodos para llegar al nivel 100 con decisiones (%d)" % [class_id, all_nodes.size()])
		if not all_nodes.has(graph["root"]):
			out.append("%s: sin nodo raiz" % class_id)
			continue
		for id: String in all_nodes:
			var entry: Dictionary = all_nodes[id]
			if not KINDS.has(String(entry.get("kind", ""))):
				out.append("%s: tipo desconocido en %s" % [class_id, id])
			if false:  # los iconos son de la interfaz 2D, que aqui no existe
				out.append("%s: icono desconocido '%s' en %s" % [class_id, entry.get("icon", ""), id])
			for key: String in entry.get("effects", {}):
				if not BONUS_KEYS.has(key):
					out.append("%s: bono desconocido '%s' en %s" % [class_id, key, id])
			if String(entry["kind"]) == "keystone":
				var good := false
				var bad := false
				for key: String in entry["effects"]:
					var value := float(entry["effects"][key])
					var lower_is_better := key == "damage_taken_pct" or key == "mobility_cooldown_pct" or key == "cooldown_pct" or key == "gather_time_pct" or key == "craft_time_pct"
					if (value < 0.0) == lower_is_better:
						good = true
					else:
						bad = true
				if not (good and bad):
					out.append("%s: el nodo clave %s debe tener una ventaja y un coste" % [class_id, id])
		# conectividad: todo nodo se alcanza desde la raiz
		var seen: Dictionary = {graph["root"]: true}
		var queue: Array = [graph["root"]]
		while not queue.is_empty():
			var current: String = queue.pop_back()
			for other: String in neighbors(class_id, current):
				if not seen.has(other):
					seen[other] = true
					queue.append(other)
		if seen.size() != all_nodes.size():
			out.append("%s: hay %d nodos sin camino desde la raiz" % [class_id, all_nodes.size() - seen.size()])
		var subs := subclasses(class_id)
		if subs.size() != 3:
			out.append("%s: debe tener 3 subclases (%d)" % [class_id, subs.size()])
		var skill_counts: Dictionary = {}
		for sub: Dictionary in subs:
			var ids := SkillCatalog.ids_for_subclass(class_id, String(sub["id"]))
			if ids.size() != 3:
				out.append("%s/%s: la subclase necesita 3 skills (%d)" % [class_id, sub["id"], ids.size()])
			skill_counts[String(sub["id"])] = ids.size()
	return out
