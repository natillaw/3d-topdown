extends SceneTree
## Misiones al azar: sorteo, montador, guardado y revisión de datos. Solo usa user://test_missions.json.
##   bash tools/godot.sh 300 --headless --path . -s res://tests/test_missions.gd
## Autores de datos: para ver SOLO los errores de los datos reales del piso 1 (data/floors/floor_01_missions.json y
## data/floors/floor_01/*.json), sin las pruebas:
##   bash tools/godot.sh 120 --headless --path . -s res://tests/test_missions.gd -- check

const PATH := "user://test_missions.json"
const PLACES := ["brasas", "sur", "boca_puente"]

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func wipe() -> void:
	for extra: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(PATH + extra):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH + extra))


func write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("check"):
		var notices: Array = []
		var errors := FloorMissions.check(1, notices)
		for notice: String in notices:
			print("AVISO " + notice)
		for error: String in errors:
			print("ERROR " + error)
		print("%d errores en los datos de misiones del piso 1" % errors.size())
		quit(1 if not errors.is_empty() else 0)
		return
	wipe()
	_test_roll()
	_test_assemble()
	_test_save()
	_test_check()
	_test_real()
	wipe()
	print("%d fallos" % failures)
	quit(1 if failures else 0)


# ------------------------------------------------------------------ Datos de prueba

func talk(id: String, at: Variant, objective := "a1_guide") -> Dictionary:
	return {"id": id, "type": "talk", "objective": objective, "who": "guide", "at": at, "dialog": "guide_intro"}


func mission(id: String) -> Dictionary:
	var items: Array = []
	for at: String in ["@answer", "@wrong_1", "@wrong_2"]:
		items.append({"at": at, "look": "keys"})
	items[0]["good"] = true
	return {"id": id, "weight": 1, "family": "x", "places": PLACES.duplicate(), "twists": ["puente", "paso"],
		"base_groups": ["capitan", "norte_a"], "groups": [{"id": "guardia", "at": "@wrong_1+2,0", "kinds": ["bandit_thug"]}],
		"acts": [
			{"id": "a1", "steps": [talk("guide", "@linde+4,-1")]},
			{"id": "a2", "parallel": true, "objective": "a2_choose", "steps": [
				{"id": "keys", "type": "search", "objective": "a2_prisoners", "items": items, "dialog": "overlook",
					"dialog_wrong": {"1": "guide_again", "2": "guide_again"}, "dialog_hint": "guide_again",
					"wrong_spawns": ["bandit_thug"]},
				{"id": "prisoners", "type": "collect", "objective": "a2_prisoners", "guard": ["norte_a"], "dialog": "prisoners_free",
					"items": [{"at": [53, 18], "look": "cage", "clue": "hint_{answer}"}, {"at": [55, 17], "look": "cage"}]}]},
			"@twist",
			{"id": "a4", "steps": [
				{"id": "duel", "type": "boss", "objective": "a4_captain", "group": "capitan", "dialog": "captain_intro"},
				{"id": "decide", "type": "choice", "objective": "a4_decide", "choice": "captain", "who": "captain", "dialog": "captain_beaten",
					"outcomes": {"spare": {"deeds": [{"deed": "spared_captain", "tags": ["mercy"]}]},
						"deliver": {"deeds": [{"deed": "delivered_captain", "tags": ["justice"]}]}}},
				{"id": "leave", "type": "reach", "objective": "a4_exit", "at": [151, 11], "radius": 3, "dialog": "exit_open", "complete": true}]}],
		"extras": [{"id": "brujula", "at": "@cueva", "look": "compass", "flag": "has_compass"}]}


func fake() -> Dictionary:
	var side := func(id: String, at: Variant) -> Dictionary:
		return {"from_act": 0, "steps": [{"id": id, "type": "reach", "at": at}], "groups": [], "deed": id, "tags": []}
	var stones: Array = []
	for i in 4:
		stones.append({"id": "s%d" % i, "at": [145 + i * 2, 99], "look": "marker"})
	var files := {}
	var ids: Array = []
	for i in 5:
		var id := "m%d" % i
		ids.append(id)
		var clues := {}
		for place: String in PLACES:
			clues["hint_" + place] = {"name": "Mirar", "text": "Pista de " + place}
		files[id] = {"mission": mission(id), "clues": clues}
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/floors/floor_01_story.json"))
	return {"floor": AuthoredFloor.meta(1), "story": base, "shared": {}, "files": files, "errors": [],
		"missions": {"version": 1, "pool": ids,
			"anchors": {"linde": [16, 104], "brasas": [47, 72], "sur": [68, 98], "boca_puente": [79, 60], "cueva": [92, 9]},
			"twists": {
				"puente": {"groups": [], "acts": [{"id": "a3", "steps": [
					{"id": "planks", "type": "collect", "objective": "a3_planks", "dialog": "bridge_start", "items": [{"at": [72, 54], "look": "planks"}]},
					{"id": "defend", "type": "defend", "objective": "a3_defend", "at": [83, 56], "waves": [["bandit_thug"]],
						"spawn": [[73, 55]], "dialog": "bridge_done"}]}]},
				"paso": {"groups": [{"id": "paso_1", "at": [77, 61], "kinds": ["bandit_archer"]}], "acts": [{"id": "a3", "steps": [
					{"id": "cross", "type": "reach", "objective": "a3_defend", "at": [79, 57], "mends": true, "guard": ["paso_1"]}]}]}},
			"sides": {"orla": side.call("orla", [30, 85]), "beno": side.call("beno", [36, 93]), "cepos": side.call("cepos", [112, 61])},
			"secret": {"from_act": 1, "orders": [["s0", "s1", "s2", "s3"], ["s3", "s2", "s1", "s0"], ["s1", "s0", "s3", "s2"]],
				"steps": [{"id": "stones", "type": "sequence", "order": "{order}", "items": stones}],
				"chest": [152, 102], "deed": "sang_to_forest", "tags": []}}}


# ------------------------------------------------------------------ Pruebas

func _test_roll() -> void:
	var data := fake()
	var count := {}
	var seen := {}
	for i in 10000:
		var rolled := FloorMissions._roll(data, 1, i * 7919 + 1)
		count[rolled["id"]] = int(count.get(rolled["id"], 0)) + 1
		var picks: Dictionary = rolled["picks"]
		seen["%s %s %s %d" % [picks["twist"], picks["answer"], picks["sides"], picks["order"]]] = true
	check(count.size() == 5 and count.values().min() >= 1500, "10.000 semillas: ninguna misión por debajo del 15 %% %s" % count)
	check(seen.size() == 2 * 3 * 3 * 3, "salen todas las variantes de giro, sitio, secundarias y orden (%d)" % seen.size())
	var a := FloorMissions._roll(data, 1, 1234)
	check(var_to_str(a) == var_to_str(FloorMissions._roll(data, 1, 1234)), "misma semilla, misma misión")
	check(a["picks"]["wrong"].size() == 2 and not a["picks"]["wrong"].has(a["picks"]["answer"]) and a["picks"]["sides"].size() == 2, "dos sitios malos y dos secundarias")
	check(FloorMissions._roll(data, 1, 5, "m3")["id"] == "m3", "se puede forzar una misión")
	check(FloorMissions._roll(data, 1, 5, "clasico")["id"] == "clasico" and FloorMissions._roll(data, 1, 5, "nada")["id"] == "clasico", "clasico forzado, o una que no existe")
	data["missions"]["pool"] = ["clasico"]
	check(FloorMissions._roll(data, 1, 5) == {"id": "clasico", "version": 1, "picks": {}, "flags": {}}, "pool solo con clasico")
	check(FloorMissions.roll(7, 5)["id"] == "clasico", "piso sin archivo de misiones: clasico")
	var tower := TowerState.new()
	check(FloorMissions.ensure(tower, 7, {})["id"] == "clasico" and FloorMissions.ensure(tower, 7, {"act": 1})["id"] == "clasico" and tower.missions.is_empty(),
			"y ensure no lo deja guardado")


func _test_assemble() -> void:
	var data := fake()
	var before := var_to_str(data)
	var saved := FloorMissions._roll(data, 1, 42, "m1")
	saved["picks"] = {"twist": "paso", "answer": "sur", "wrong": ["brasas", "boca_puente"], "sides": ["beno", "orla"], "order": 1}
	var built := FloorMissions._assemble(data, saved)
	check(built.keys().all(func(k: String) -> bool: return k in ["id", "acts", "groups", "sides", "secret", "extras", "story"]) and built.size() == 7, "monta con sus siete partes")
	check(var_to_str(data) == before, "sin tocar los datos leídos")
	var items: Array = built["acts"][1]["steps"][0]["items"]
	check(items[0]["at"] == [68, 98] and items[1]["at"] == [47, 72] and items[2]["at"] == [79, 60], "@answer y @wrong salen como [col, fila]")
	check(built["groups"].any(func(g: Dictionary) -> bool: return g["id"] == "guardia" and g["at"] == [49, 72]), "@wrong_1 con desplazamiento")
	check(built["groups"].map(func(g: Dictionary) -> String: return g["id"]) == ["norte_a", "capitan", "guardia", "paso_1"], "grupos del piso, de la misión y del giro")
	check(built["acts"][2]["steps"][0]["id"] == "cross", "el giro entra en @twist")
	check(built["acts"][1]["steps"][1]["items"][0]["clue"] == "hint_sur" and built["story"]["clues"].has("hint_sur"), "{answer} en los textos")
	check(built["sides"].map(func(s: Dictionary) -> String: return s["id"]) == ["beno", "orla"] and not built["sides"][0].has("groups"), "dos secundarias con su id")
	check(built["secret"]["order"] == ["s3", "s2", "s1", "s0"] and built["secret"]["steps"][0]["order"] == "1", "la secreta con su orden")
	check(built["story"]["objectives"].has("a1_guide") and not built["story"].has("mission"), "textos fundidos")
	data["shared"] = {"objectives": {"a1_guide": "De shared"}}
	data["files"]["m1"]["objectives"] = {"a1_guide": "De la misión"}
	check(FloorMissions._assemble(data, saved)["story"]["objectives"]["a1_guide"] == "De la misión", "gana el archivo de la misión")
	check(FloorMissions._assemble(data, {"id": "clasico"}).is_empty() and FloorMissions._assemble(data, {"id": "zz"}).is_empty(), "clasico o desconocida: {}")
	saved["picks"]["answer"] = "nada"
	check(FloorMissions._assemble(data, saved).is_empty(), "un sitio que no existe: {}")


func _test_save() -> void:
	FloorMissions._cache[1] = fake()
	wipe()
	check(ProgressStore.load_tower(PATH).player_seed == 0 and not FileAccess.file_exists(PATH), "sin partida no se crea semilla ni archivo")
	ProgressStore.save_from(PlayerSim.new(), PATH)
	var tower := ProgressStore.load_tower(PATH)
	var seed_value := tower.player_seed
	check(seed_value > 0 and ProgressStore.load_tower(PATH).player_seed == seed_value, "la semilla se crea una vez y se conserva")
	check(not ProgressStore.read(PATH).is_empty(), "una partida vieja sigue cargando")
	var rolled := FloorMissions.ensure(tower, 1, {})
	check(rolled["id"] != "clasico" and tower.missions["1"] == rolled, "ensure la sortea y la deja en la torre")
	rolled["flags"]["alarm"] = true
	ProgressStore.save_tower(tower, PATH)
	var back := ProgressStore.load_tower(PATH)
	check(var_to_str(FloorMissions.ensure(back, 1, {"act": 2})) == var_to_str(rolled), "tras guardar y cargar, la misma misión")
	check(typeof(back.missions["1"]["picks"]["order"]) == TYPE_INT and not FloorMissions.assemble(1, back.missions["1"]).is_empty(), "y se vuelve a montar")
	var started := TowerState.new()
	check(FloorMissions.ensure(started, 1, {"act": 1})["id"] == "clasico", "piso empezado: clasico")
	var completed := TowerState.new()
	completed.complete(1)
	check(FloorMissions.ensure(completed, 1, {}) == {"id": "clasico", "version": 1, "picks": {}, "flags": {}}, "piso completado: clasico")
	FloorMissions._cache.erase(1)

	ProgressStore.save_tower(TowerState.new(), PATH)
	check(ProgressStore.load_tower(PATH).player_seed == seed_value, "guardar una torre sin semilla no la borra")
	ProgressStore.save_floor(2, {"act": 1}, PATH)
	var other := ProgressStore.load_tower(PATH)
	other.complete(1)
	ProgressStore.save_parts({"tower": other.to_dict(), "floor_1": {"v": 2}}, PATH)
	check(ProgressStore.load_tower(PATH).is_completed(1) and ProgressStore.load_floor(1, PATH).get("v") == 2.0, "save_parts escribe las partes")
	check(not ProgressStore.read(PATH).is_empty() and ProgressStore.load_floor(2, PATH).get("act") == 1.0 and not FileAccess.file_exists(PATH + ".tmp"), "y conserva lo demás")

	wipe()
	write(JSON.stringify({"version": 1, "tower": {"last_floor": 3}}))
	var old := ProgressStore.load_tower(PATH)
	check(old.last_floor == 3 and old.player_seed > 0 and old.missions.is_empty(), "una torre sin semilla ni misiones carga y la recibe")
	for junk: Variant in [null, 5, "x", [], {"1": 5, "x": {"id": "m1"}, "2": {"id": 7}, "3": {}}]:
		var state := TowerState.from_dict({"player_seed": junk, "missions": junk})
		check(state.missions.is_empty() and state.player_seed >= 0, "basura en el guardado: %s" % [junk])
	var odd := TowerState.from_dict({"player_seed": -4, "missions": {"1": {"id": "m1", "version": [], "picks": {"wrong": 3, "order": "z", "sides": [1, "orla"]}, "flags": {"a": [], "b": true}}}})
	check(odd.player_seed == 0 and odd.missions["1"] == {"id": "m1", "version": 1, "picks": {"sides": ["orla"], "order": 0}, "flags": {"b": true}}, "lo raro de una misión se descarta: %s" % odd.missions)
	check(FloorMissions._assemble(fake(), odd.missions["1"]).is_empty(), "y una misión a medias no se monta")


func _test_check() -> void:
	var errors := FloorMissions._check(fake(), 1)
	check(errors.is_empty(), "los datos de prueba no dan errores: %s" % "\n".join(errors))
	var far := fake()
	far["missions"]["sides"]["orla"]["steps"][0]["at"] = [112, 59]
	var notices: Array = []
	check(FloorMissions._check(far, 1, notices).is_empty() and notices.any(func(n: String) -> bool: return n.contains("puente abierto")),
			"una secundaria al otro lado del puente es un aviso, no un error")
	var m := func(d: Dictionary) -> Dictionary: return d["files"]["m0"]["mission"]
	var step := func(d: Dictionary, act: int, n: int) -> Dictionary: return d["files"]["m0"]["mission"]["acts"][act]["steps"][n]
	var cases := [
		["repetido", func(d: Dictionary) -> void: step.call(d, 1, 0)["id"] = "guide"],
		["tipo no permitido", func(d: Dictionary) -> void: step.call(d, 0, 0)["type"] = "bailar"],
		["look no permitido", func(d: Dictionary) -> void: step.call(d, 1, 1)["items"][0]["look"] = "nave"],
		["no existe objectives.nada", func(d: Dictionary) -> void: step.call(d, 0, 0)["objective"] = "nada"],
		["no existe dialogs.nada", func(d: Dictionary) -> void: step.call(d, 0, 0)["dialog"] = "nada"],
		["no existe clues.hint_brasas", func(d: Dictionary) -> void: d["files"]["m0"]["clues"].erase("hint_brasas")],
		["sin sustituir", func(d: Dictionary) -> void: d["files"]["m0"]["dialogs"] = {"overlook": [["guide", "Hola {nada}"]]}],
		["who no permitido", func(d: Dictionary) -> void: step.call(d, 0, 0)["who"] = "nadie"],
		["choices.captain.huir", func(d: Dictionary) -> void: step.call(d, 3, 1)["outcomes"]["huir"] = {"deeds": [{"deed": "spared_captain", "tags": ["mercy"]}]}],
		["pasa de 140", func(d: Dictionary) -> void: d["files"]["m0"]["dialogs"] = {"x": [["guide", "a".repeat(141)]]}],
		["pasa de 60", func(d: Dictionary) -> void: d["files"]["m0"]["objectives"] = {"x": "a".repeat(61)}],
		["faltan clases", func(d: Dictionary) -> void: d["files"]["m0"]["dialogs"] = {"overlook": {"mage": [["guide", "ya"]]}}],
		["no es andable", func(d: Dictionary) -> void: step.call(d, 1, 1)["items"][0]["at"] = [0, 0]],
		["no se alcanza", func(d: Dictionary) -> void: step.call(d, 1, 1)["items"][0]["at"] = [136, 29]],
		["anchor que no existe", func(d: Dictionary) -> void: step.call(d, 0, 0)["at"] = "@luna"],
		["objetos a menos", func(d: Dictionary) -> void: step.call(d, 1, 1)["items"][1]["at"] = [53, 19]],
		["de floor_01.json", func(d: Dictionary) -> void: step.call(d, 0, 0)["at"] = [18, 102]],
		["que no existe", func(d: Dictionary) -> void: step.call(d, 1, 1)["guard"] = ["fantasma"]],
		["wrong_spawns: enemigo desconocido", func(d: Dictionary) -> void: step.call(d, 1, 0)["wrong_spawns"] = ["dragon"]],
		["de reward no existe", func(d: Dictionary) -> void: step.call(d, 0, 0)["reward"] = {"materials": {"mithril_t9": 1}}],
		["enemigo desconocido", func(d: Dictionary) -> void: m.call(d)["groups"][0]["kinds"] = ["dragon"]],
		["puente sin", func(d: Dictionary) -> void: d["missions"]["twists"]["paso"]["acts"][0]["steps"][0].erase("mends")],
		["único acto sobre Ivo", func(d: Dictionary) -> void: step.call(d, 3, 1)["outcomes"]["spare"] = {"deeds": []}],
		["único acto sobre Ivo", func(d: Dictionary) -> void: step.call(d, 0, 0)["deeds"] = [{"deed": "spared_captain", "tags": ["mercy"]}]],
		["que nadie pone", func(d: Dictionary) -> void: step.call(d, 0, 0)["only"] = {"flag": "fantasma"}],
		["el último paso", func(d: Dictionary) -> void: step.call(d, 3, 2).erase("complete")],
		["experiencia extra", func(d: Dictionary) -> void:
			for n in 3:
				step.call(d, 3, n)["xp"] = 0.11],
		["mismo look", func(d: Dictionary) -> void: step.call(d, 1, 0)["items"][1]["look"] = "stash"],
		["@answer y los otros", func(d: Dictionary) -> void: step.call(d, 1, 0)["items"][1]["good"] = true],
		["no existe el giro", func(d: Dictionary) -> void: m.call(d)["twists"] = ["puente", "nada"]],
		["no existe floor_01/m9.json", func(d: Dictionary) -> void: d["missions"]["pool"].append("m9")],
	]
	for case: Array in cases:
		var data := fake()
		(case[1] as Callable).call(data)
		var found := FloorMissions._check(data, 1)
		check(Array(found).any(func(e: String) -> bool: return e.contains(case[0])), "check detecta «%s» %s" % [case[0], "" if not found.is_empty() else "(nada)"])


func _test_real() -> void:
	if not FileAccess.file_exists("res://data/floors/floor_01_missions.json"):
		print("--   aún no hay data/floors/floor_01_missions.json: no se revisan los datos reales")
		return
	var errors := FloorMissions.check(1)
	check(errors.is_empty(), "datos reales del piso 1 sin errores (%d)\n%s" % [errors.size(), "\n".join(errors)])
