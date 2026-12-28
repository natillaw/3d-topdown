extends SceneTree
## Historia del piso 1 (data/floors/floor_01_story.json): que esté entera, que se lea de un vistazo, que sus pistas
## tengan quien las explique en el pueblo y que al volver se note lo que hiciste.

const MASTERS := ["blacksmith", "tailor", "carpenter", "alchemist"]
const CLASSES := ["warrior", "rogue", "archer", "mage"]
## Quién habla primero según la clase (ids de "who" en la historia).
const FIRST := ["brann", "lena", "tomas", "mira"]
## Topes que pone la propia historia ("_doc").
const LIMITS := {"dialogs": 140, "objectives": 60, "notices": 90, "return": 140}

var _fails := 0


func _init() -> void:
	var story := FloorStory.data(1)
	_check(story.has_all(["who", "acts", "objectives", "dialogs", "clues", "notes", "choices", "notices", "return"]), "la historia tiene todas sus partes")
	_check_shape(story)
	_check_knows(story)
	_check_return()
	_check_commission()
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
