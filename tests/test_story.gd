extends SceneTree
## Historia del piso 1 (data/floors/floor_01_story.json): que esté entera, que se lea de un vistazo, que sus pistas
## tengan quien las explique en el pueblo y que al volver se note lo que hiciste.

const MASTERS := ["blacksmith", "tailor", "carpenter", "alchemist"]
const CLASSES := ["warrior", "rogue", "archer", "mage"]
## Dos líneas de la caja de diálogo; una nota se lee en cinco segundos.
const LINE_MAX := 130
const NOTE_MAX := 100

var _fails := 0
var _long: Array[String] = []


func _init() -> void:
	var story := FloorStory.data(1)
	_check(story.has_all(["arrival", "crossroads", "twist", "trial", "notes", "return"]), "la historia tiene sus cuatro actos, notas y vuelta")
	_check_shape(story)
	_check_length(story)
	_check(_long.is_empty(), "ninguna frase pasa de dos líneas: %s" % str(_long))
	_check_knows(story)
	_check_return()
	_check_commission()
	print("test_story: %d fallos" % _fails)
	quit(1 if _fails > 0 else 0)


func _check_shape(story: Dictionary) -> void:
	var artisans: Dictionary = story["crossroads"]["north"]["artisans"]
	for i in CLASSES.size():
		_check(FloorStory.first_speaker(CLASSES[i]) == TownMind.data()["npcs"].keys().filter(func(id: String) -> bool:
			return TownMind.who(id).get("teaches_class", "") == CLASSES[i])[0], "habla primero el maestro de " + CLASSES[i])
	for id: String in MASTERS:
		_check(artisans.get(id, {}).has_all(["waiting", "as_master", "as_other", "loud", "freed"]), "frases de " + id)
		_check(story["return"]["masters"].get(id, {}).has_all(["own", "other", "spared_captain", "delivered_captain"]), "vuelta de " + id)
	_check(story["trial"]["captain"].has_all(["before", "half", "defeated"]), "el capitán habla antes, a medias y vencido")
	var options: Array = story["trial"]["decision"]["options"]
	_check(options.map(func(o: Dictionary) -> String: return o["deed"]) == ["spared_captain", "delivered_captain"], "la decisión apunta actos que el pueblo conoce")
	for option: Dictionary in options:
		_check(TownMind.data()["deeds"].has(option["deed"]) and option.has_all(["text", "reply", "after"]), "opción " + String(option["id"]))
	var ids: Array = story["notes"].map(func(n: Dictionary) -> String: return n["id"])
	var traces: Array = story["arrival"]["traces"] + story["crossroads"]["south"]["traces"]
	_check(traces.all(func(t: String) -> bool: return ids.has(t)), "cada rastro tiene su texto")


func _check_length(value: Variant) -> void:
	if value is Dictionary:
		for key: String in value:
			if key == "notes":
				for spec: Dictionary in value[key]:
					for text: String in [spec["text"], spec.get("knows", {}).get("text", "")]:
						if text.length() > NOTE_MAX:
							_long.append(text)
			elif key != "_doc":
				_check_length(value[key])
	elif value is Array:
		for item: Variant in value:
			_check_length(item)
	elif value is String and value.length() > LINE_MAX:
		_long.append(value)


## Las dos notas que solo entiende quien habló antes: la marca la deja una frase del pueblo.
func _check_knows(story: Dictionary) -> void:
	var seen := 0
	for spec: Dictionary in story["notes"]:
		if not spec.has("knows"):
			continue
		seen += 1
		var knows: Dictionary = spec["knows"]
		var tower := TowerState.new()
		var town := TownMind.new()
		var plain := FloorStory.note(spec["id"], tower.flags)
		var said := town.talk(knows["from"], tower)
		var after := FloorStory.note(spec["id"], tower.flags)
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
