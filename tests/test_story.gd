extends SceneTree
## Historia del piso 1 (data/floors/floor_01_story.json): que esté entera, que se lea de un vistazo, que sus pistas
## tengan quien las explique en el pueblo y que al volver se note lo que hiciste.

const MASTERS := ["blacksmith", "tailor", "carpenter", "alchemist"]
const CLASSES := ["warrior", "rogue", "archer", "mage"]
## Quién habla primero según la clase (ids de "who" en la historia).
const FIRST := ["brann", "lena", "tomas", "mira"]
## Los actos nuevos del piso 1 y lo que cada uno deja a la vista (docs/pisos/PISO_01_MISIONES.md).
const NEW_DEEDS := {"shared_remedy": "empty_bowls", "kept_remedy": "remedy_shelf", "kept_deal": "white_rag",
	"broke_deal": "bounty_paid", "saved_tools": "tool_cart", "left_tools": "bare_bench", "freed_deserter": "well",
	"left_deserter": "crow_cape", "found_orla_pouch": "samples", "buried_beno": "grave_flowers", "freed_animal": "roe",
	"sang_to_forest": "chimes"}
## Topes que pone la propia historia ("_doc").
const LIMITS := {"dialogs": 140, "objectives": 60, "notices": 90, "return": 140}

var _fails := 0


func _init() -> void:
	var story := FloorStory.data(1)
	_check(story.has_all(["who", "acts", "objectives", "dialogs", "clues", "notes", "choices", "notices", "return"]), "la historia tiene todas sus partes")
	_check_shape(story)
	_check_knows(story)
	_check_return()
	for n in [2, 3]:
		_check_floor(n)
	_check_town_changes()
	_check_commission()
	_check_new_deeds()
	print("test_story: %d fallos" % _fails)
	quit(1 if _fails > 0 else 0)


func _check_shape(story: Dictionary) -> void:
	var raw := FileAccess.get_file_as_string("res://data/floors/floor_01_story.json")
	var holes := RegEx.create_from_string("\"\\[[^\"\\[\\]]+\\]").search_all(raw)
	_check(holes.is_empty(), "no queda ningún hueco entre corchetes: %s" % str(holes.map(func(m: RegExMatch) -> String: return m.get_string())))
	for section: String in LIMITS:
		var long: Array[String] = []
		_long(story[section], LIMITS[section], long)
		_check(long.is_empty(), "%s cabe: %s" % [section, str(long)])
	for key: String in story["dialogs"]:
		var talk: Variant = story["dialogs"][key]
		for list: Array in (talk.values() if talk is Dictionary else [talk]):
			_check(list.size() >= 1 and list.size() <= 6 and list.all(func(l: Array) -> bool: return story["who"].has(l[0])), "diálogo " + key)
	for i in CLASSES.size():
		for key: String in ["prisoners_free", "tools_found", "exit_open"]:
			_check(story["dialogs"][key][CLASSES[i]][0][0] == FIRST[i], "en %s habla primero el maestro de %s" % [key, CLASSES[i]])
		var voices: Array = story["dialogs"]["prisoners_free"][CLASSES[i]].map(func(l: Array) -> String: return l[0])
		_check(FIRST.all(func(who: String) -> bool: return voices.has(who)), "al soltarlos se oye a los cuatro (%s)" % CLASSES[i])
	for key: String in story["objectives"]:
		_check(not (key in ["a1_tracks", "a2_prisoners", "a2_tools", "a3_planks", "a3_defend"]) or "{n}/{total}" in story["objectives"][key], "cuenta en " + key)
	for side: String in ["spare", "deliver"]:
		var option: Dictionary = story["choices"]["captain"][side]
		_check(String(option["label"]).length() <= 30 and String(option["reply"]).length() <= 140, "opción " + side)
	for deed: String in ["spared_captain", "delivered_captain"]:
		_check(TownMind.data()["deeds"].has(deed), "el pueblo conoce " + deed)
	for spec: Dictionary in story["notes"].values():
		_check(String(spec["text"]).length() <= 140 and String(spec.get("knows", {}).get("text", "")).length() <= 100, "nota que se lee en cinco segundos: " + String(spec["title"]))


func _long(value: Variant, limit: int, out: Array[String]) -> void:
	if value is Dictionary:
		for item: Variant in value.values():
			_long(item, limit, out)
	elif value is Array:
		for item: Variant in value:
			_long(item, limit, out)
	elif value is String and value.length() > limit:
		out.append(value)


## Pisos 2 y 3: la misma forma que el 1, y todo lo que piden sus actos (docs/pisos/) está escrito.
func _check_floor(n: int) -> void:
	var story := FloorStory.data(n)
	var tag := "piso %d: " % n
	var first := FloorStory.data(1)
	for section: String in first:
		_check(story.has(section), tag + "tiene " + section)
	var raw := FileAccess.get_file_as_string("res://data/floors/floor_%02d_story.json" % n)
	_check(RegEx.create_from_string("\"\\[[^\"\\[\\]]+\\]").search(raw) == null, tag + "sin huecos")
	for section: String in LIMITS:
		var long: Array[String] = []
		_long(story[section], LIMITS[section], long)
		_check(long.is_empty(), "%s%s cabe: %s" % [tag, section, str(long)])
	for key: String in story["dialogs"]:
		var talk: Variant = story["dialogs"][key]
		if talk is Dictionary:
			_check(CLASSES.all(func(c: String) -> bool: return talk.has(c)), tag + "las cuatro clases en " + key)
		for list: Array in (talk.values() if talk is Dictionary else [talk]):
			_check(list.size() >= 1 and list.size() <= 6 and list.all(func(l: Array) -> bool: return story["who"].has(l[0])), tag + "diálogo " + key)
	var doc := FileAccess.get_file_as_string("res://docs/pisos/PISO_%02d.md" % n)
	var block := doc.get_slice("```json", 1).get_slice("```", 0)
	var parsed: Variant = JSON.parse_string(block)
	_check(parsed is Array and parsed.size() == 4, tag + "el documento trae los cuatro actos como datos")
	if not parsed is Array:
		return
	var old_types := ["talk", "collect", "reach", "defend", "boss", "choice"]
	for act: Dictionary in parsed:
		_check(story["acts"].has(act["id"]), tag + "título del acto " + act["id"])
		_check(not act.has("objective") or story["objectives"].has(act["objective"]), tag + "objetivo del acto " + act["id"])
		_check(act["steps"].any(func(s: Dictionary) -> bool: return not s["type"] in old_types), tag + "el acto %s se juega distinto que en el piso 1" % act["id"])
		for step: Dictionary in act["steps"]:
			var where: String = tag + String(step["id"])
			_check(story["objectives"].has(step["objective"]), where + ": objetivo")
			for key: String in [step.get("dialog", ""), step.get("again", "")]:
				_check(key.is_empty() or story["dialogs"].has(key), where + ": diálogo " + key)
			_check(not step.has("who") or story["who"].has(step["who"]), where + ": quién")
			for item: Dictionary in step.get("items", []):
				_check(not item.has("clue") or story["clues"].has(item["clue"]), where + ": pista")
			if step.has("choice"):
				var choice: Dictionary = story["choices"].get(step["choice"], {})
				for side: String in step["outcomes"]:
					_check(TownMind.data()["deeds"].has(step["outcomes"][side]["deed"]) and choice.has(side)
							and String(choice[side]["label"]).length() <= 30 and String(choice[side]["reply"]).length() <= 140, where + ": salida " + side)
	for key: String in story["dialogs"]:
		if key.ends_with("_spared"):
			_check(story["dialogs"].has(key.trim_suffix("_spared") + "_delivered"), tag + "Ivo cambia %s en los dos sentidos" % key)
	_check(story["dialogs"].keys().any(func(k: String) -> bool: return k.ends_with("_spared")), tag + "lo de Ivo se oye dentro")


## Al volver de cada piso, con cualquier decisión, hay al menos tres cosas nuevas que ver u oír en Albor.
func _check_town_changes() -> void:
	var runs := [[["spared_captain"], ["smoked_hives", "paid_merchant", "helped_scout"], ["freed_children_first", "freed_prisoner"]],
			[["delivered_captain"], ["burned_hives", "robbed_merchant", "ignored_scout"], ["freed_apothecary_first", "left_prisoner"]]]
	for run: Array in runs:
		var tower := TowerState.new()
		var town := tower.town
		town.sync(tower)
		for n in [1, 2, 3]:
			for deed: String in run[n - 1]:
				tower.memory.record(deed, n, TownMind.data()["deeds"][deed]["tags"])
			var before := FloorStory.return_props(tower).size()
			tower.complete(n)
			town.sync(tower)
			var things := FloorStory.return_props(tower).size() - before
			var heard := 0
			for id: String in TownMind.people():
				if town.is_absent(id, tower):
					continue
				for pair: Array in FloorStory.return_lines(town, id, tower):
					if pair[2] == n:
						heard += 1
			_check(things + heard >= 3 and heard >= 3, "piso %d: se ven %d cosas y se oyen %d" % [n, things, heard])
			if n > 1:
				_check(things >= 2, "piso %d: algo cambia a la vista (%d)" % [n, things])
				var view: Dictionary = town.view(tower)
				_check(FloorStory.return_props(tower).all(func(p: Dictionary) -> bool: return view["props"].any(func(q: Dictionary) -> bool: return q["kind"] == p["kind"])), "piso %d: llega a la ciudad" % n)


## Las dos notas que solo entiende quien habló antes: la marca la deja una frase del pueblo.
func _check_knows(story: Dictionary) -> void:
	var seen := 0
	for id: String in story["notes"]:
		var spec: Dictionary = story["notes"][id]
		if not spec.has("knows"):
			continue
		seen += 1
		var knows: Dictionary = spec["knows"]
		var tower := TowerState.new()
		var town := TownMind.new()
		var plain := FloorStory.note(id, tower.flags)
		var said := town.talk(knows["from"], tower)
		var after := FloorStory.note(id, tower.flags)
		_check(not plain["known"] and after["known"] and String(after["text"]).length() > String(plain["text"]).length(),
			"«%s» se entiende tras hablar con %s (dijo: %s)" % [spec["title"], knows["from"], said["line"]])
	_check(seen == 2, "hay dos cosas que solo entiende quien habló antes")


func _check_return() -> void:
	for deed: String in ["spared_captain", "delivered_captain"]:
		for hero: int in CLASSES.size():
			var tower := TowerState.new()
			var town := TownMind.new()
			town.hero_class = CLASSES[hero]
			tower.memory.record(deed, 1, TownMind.data()["deeds"][deed]["tags"])
			tower.complete(1)
			town.sync(tower)
			var heard := {}
			for id: String in MASTERS + ["gate_guard_a", "guild", "tavern"]:
				for i in 6:
					var said := town.talk(id, tower)
					heard[String(said["line"])] = true
			var back: Dictionary = FloorStory.data()["return"]
			for id: String in MASTERS:
				var side := "own" if id == town.master() else "other"
				_check(heard.has(back["masters"][id][side]), "%s recibe a %s (%s)" % [id, CLASSES[hero], side])
				_check(heard.has(back["masters"][id][deed]), "%s comenta %s" % [id, deed])
			for id: String in ["gate_guard_a", "guild", "tavern"]:
				_check(heard.has(back["notice"][id][deed]), "%s nota %s" % [id, deed])


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("FALLO: " + what)


## El precio del pueblo llega a los encargos: quien te quiere cobra menos; con rencor, más; al cancelar se devuelve
## lo que se pagó.
func _check_commission() -> void:
	var recipe := RecipeCatalog.recipe("forge_bone_dagger")
	var list := Crafting.commission_price(recipe, 1)
	var tower := TowerState.new()
	tower.town.mind("tailor").feel([10, 0, 0])
	var view := TownMind.master_opinion(tower, "rogue")
	var cheap := Crafting.commission_price(recipe, 1, float(view["price"]))
	_check(cheap < list and cheap >= roundi(list * 0.85), "quien te quiere cobra menos (%d de %d)" % [cheap, list])
	tower.set_flag("price_up_tailor")
	var dear := Crafting.commission_price(recipe, 1, float(TownMind.master_opinion(tower, "rogue")["price"]))
	_check(dear > list, "con rencor, más (%d de %d)" % [dear, list])
	_check(CraftApi.master_trust("tailor", tower) == 3, "la confianza sale de la opinión del maestro")


## Cada acto nuevo: al menos tres frases de vecinos distintos y una cosa en la plaza; sin el acto, nada de eso.
func _check_new_deeds() -> void:
	var plain := TowerState.new()
	plain.complete(1)
	plain.town.sync(plain)
	_check(FloorStory.return_props(plain).is_empty(), "sin actos nuevos, la plaza está como siempre")
	var props: Node = load("res://client/town_props.gd").new()
	root.add_child(props)
	for deed: String in NEW_DEEDS:
		var tower := TowerState.new()
		tower.memory.record(deed, 1, TownMind.data()["deeds"][deed]["tags"])
		tower.complete(1)
		tower.town.sync(tower)
		var voices := {}
		for id: String in TownMind.people():
			if tower.town.is_absent(id, tower):
				continue
			for pair: Array in FloorStory.return_lines(tower.town, id, tower):
				if String(pair[0]).ends_with(":" + deed):
					_check(String(pair[1]).length() <= 140, deed + ": cabe")
					voices[id] = pair[1]
		_check(voices.size() >= 3, "%s: lo comentan tres vecinos (%s)" % [deed, voices.keys()])
		var things := FloorStory.return_props(tower)
		_check(things.any(func(q: Dictionary) -> bool: return q["kind"] == NEW_DEEDS[deed]), deed + ": se ve en la plaza")
		props.apply({"props": things})
		_check(props._built.values().all(func(n: MeshInstance3D) -> bool: return n.mesh.get_surface_count() == 1 and n.mesh.get_aabb().size.y > 0.1),
			deed + ": tiene su modelo")
	props.free()
	# Con el remedio en Albor, el cazador ya no habla de toses tras el risco.
	var quiet := TowerState.new()
	for deed: String in ["delivered_captain", "kept_remedy"]:
		quiet.memory.record(deed, 1, TownMind.data()["deeds"][deed]["tags"])
	quiet.complete(1)
	quiet.town.sync(quiet)
	var said := FloorStory.return_lines(quiet.town, "hunter", quiet).map(func(l: Array) -> String: return String(l[0]))
	_check(said == ["s1:hunter:kept_remedy"], "el cazador ya no oye toses: %s" % [said])
