extends SceneTree
## godot --headless --path . -s res://tests/test_town.gd

const CityServer := preload("res://net/city_server.gd")
const Sim := preload("res://tools/sim_town.gd")
const MAIN := ["blacksmith", "alchemist", "tailor", "carpenter", "tavern", "child", "gate_guard_a", "ilaria"]
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


## Juega diez pisos con un estilo, hablando con todos; devuelve la torre y todo lo que se ha oído.
func play(style: String, floors := 10) -> Array:
	var tower := TowerState.new()
	var town := tower.town
	town.hero_class = Sim.CLASSES[style]
	var heard: Array = []
	var repeats: Array = []
	var last := {}
	for n: int in range(1, floors + 1):
		for deed: String in Sim.DEEDS[style][n - 1]:
			tower.memory.record(deed, n, TownMind.data()["deeds"][deed]["tags"])
		tower.complete(n)
		town.sync(tower)
		for round_number in 3:
			for id: String in TownMind.people():
				if town.is_absent(id, tower):
					continue
				var said := town.talk(id, tower, {"gear": "bare", "night": round_number == 2})
				heard.append(said["line"])
				if last.get(id, "") == said["line"]:
					repeats.append([id, said["line"]])
				last[id] = said["line"]
				var prompt: String = said["prompt"]
				if prompt.is_empty():
					continue
				heard.append_array(said["options"])
				var key := "gift_back" if prompt.ends_with("_gift_back") else ("gift" if prompt.ends_with("_gift") else prompt)
				heard.append(town.choose(id, prompt, int(Sim.ANSWERS[style].get(key, 0)), tower))
	return [tower, heard, repeats]


func _initialize() -> void:
	GameClock.test_unix = 3600.0
	var errors := TownMind.validate()
	check(errors.is_empty(), "data/npc_minds.json es coherente: %s" % [errors])
	_test_texts()
	_test_flags()
	_test_runs()
	_test_rumors()
	_test_memory()
	_test_workshops()
	_test_opinions()
	_test_days()
	_test_jobs()
	_test_events()
	_test_follow()
	_test_city()
	_test_floor_one_acts()
	_test_panel.call_deferred()


## Las respuestas se eligen con las teclas 1-3 y con el ratón, y solo una vez.
func _test_panel() -> void:
	var panel: PanelContainer = load("res://client/dialog_panel.gd").new()
	root.add_child(panel)
	var picked: Array = []
	panel.chosen.connect(func(index: int) -> void: picked.append(index))
	await process_frame
	panel.show_talk("Brann", "¿Sí o no?", ["Sí", "No"])
	for i in 2:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_2
		key.pressed = true
		root.push_input(key)
	check(picked == [1], "la tecla 2 elige la segunda respuesta, una sola vez: %s" % [picked])
	panel.show_talk("Brann", "¿Otra?", ["Sí", "No"])
	await process_frame
	await process_frame
	var button: Button = panel.find_children("*", "Button", true, false)[0]
	var at := button.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		root.push_input(click, true)
	check(picked == [1, 0], "y con un clic: %s" % [picked])
	panel.free()
	# Dentro de la ciudad de verdad, el cuadro tiene que caber en la pantalla.
	var city: Node = (load("res://client/city.tscn") as PackedScene).instantiate()
	city.scripted_input = func() -> Dictionary: return {}
	root.add_child(city)
	await process_frame
	city._dialog.show_talk("Brann", "Una pregunta larga, de las que ocupan lo suyo en el cuadro.", ["Uno", "Dos", "Tres"])
	await process_frame
	await process_frame
	var area: Rect2 = city._dialog.get_global_rect()
	var screen: Rect2 = city.get_viewport().get_visible_rect()
	check(screen.encloses(area) and area.position.y > screen.size.y * 0.4, "el diálogo sale abajo y entero: %s en %s" % [area, screen.size])
	quit(1 if failures else 0)


func _test_texts() -> void:
	var short_of: Array = []
	var chains: Array = []
	for id: String in TownMind.people():
		var person := TownMind.who(id)
		var lines: int = (person["lines"] as Array).size()
		if lines < (25 if id in MAIN else 6) or lines > (40 if id in MAIN else 10):
			short_of.append([id, lines])
		var steps: int = (person.get("desire", {}).get("steps", []) as Array).size() + (person.get("pupil", {}).get("steps", []) as Array).size()
		if id in MAIN and steps < 3:
			chains.append(id)
	check(short_of.is_empty(), "25-40 frases los ocho y 6-10 el resto: %s" % [short_of])
	check(chains.is_empty(), "los ocho tienen una cadena de tres pasos: %s" % [chains])
	var masters := {}
	for id: String in TownMind.people():
		var cls := String(TownMind.who(id).get("teaches_class", ""))
		if not cls.is_empty():
			masters[cls] = [id, (TownMind.who(id)["pupil"]["prompts"] as Array).size(), (TownMind.who(id)["pupil"]["steps"] as Array).size()]
	check(masters.size() == 4 and masters.values().all(func(m: Array) -> bool: return m[1] == 2 and m[2] == 3),
		"cuatro maestros de clase con el mismo peso: %s" % [masters])


## Toda marca que se pregunta la pone alguien (una errata dejaría una frase muerta).
func _test_flags() -> void:
	var data := TownMind.data()
	# Las que ponen los pisos y la historia.
	var made := {"artisans_rescued": true, "hero_kaito_found": true, "hero_lysa_found": true, "hero_tob_found": true,
		"hero_sunna_found": true, "hero_grix_found": true, "hero_nadir_found": true, "hero_veyd_found": true}
	var asked: Array = []
	var read := func(when: Dictionary) -> void:
		if when.has("flag"):
			asked.append(when["flag"])
		asked.append_array(when.get("flags", []))
		asked.append_array(when.get("not", []))
	for deed: Dictionary in data["deeds"].values():
		made[deed.get("sets", "")] = true
	for person: Dictionary in data["npcs"].values():
		for line: Array in person["lines"]:
			read.call(line[0])
			for flag: String in (line[2] if line.size() > 2 else []):
				made[flag] = true
		var pupil: Dictionary = person.get("pupil", {})
		var effects: Array = []
		for prompt: Dictionary in person.get("prompts", []) + pupil.get("prompts", []):
			read.call(prompt.get("when", {}))
			effects.append_array(prompt["options"])
		for outcomes: Array in person.get("desire", {}).get("steps", []) + pupil.get("steps", []):
			effects.append_array(outcomes)
		for effect: Dictionary in effects:
			read.call(effect.get("when", {}))
			for flag: String in effect.get("flags", []):
				made[flag] = true
	var lost := asked.filter(func(f: String) -> bool: return not made.has(f))
	check(lost.is_empty(), "ninguna condición pregunta por una marca que nadie pone: %s" % [lost])


func _test_runs() -> void:
	var holes: Array = []
	var repeats: Array = []
	var stories := {}
	for style: String in Sim.DEEDS:
		var run := play(style)
		var tower: TowerState = run[0]
		for line: String in run[1]:
			if line.strip_edges().is_empty() or line.contains("{") or line.contains("}"):
				holes.append([style, line])
		repeats.append_array(run[2])
		stories[style] = tower.town.chronicle.map(func(e: Dictionary) -> String: return e["text"])
		check(JSON.stringify(tower.to_dict()) == JSON.stringify((play(style)[0] as TowerState).to_dict()), "%s: determinista" % style)
		var saved: Variant = JSON.parse_string(JSON.stringify(tower.to_dict()))
		var back := TowerState.from_dict(saved)
		check(JSON.stringify(back.to_dict()) == JSON.stringify(tower.to_dict()), "%s: guarda y carga sin perder nada" % style)
	check(holes.is_empty(), "no hay textos vacíos ni huecos sin rellenar: %s" % [holes.slice(0, 5)])
	check(repeats.is_empty(), "nunca el mismo saludo dos visitas seguidas: %s" % [repeats.slice(0, 5)])
	check(stories["bondadoso"] != stories["cruel"] and stories["cruel"] != stories["indiferente"], "tres estilos, tres crónicas")
	var broken := TownMind.from_dict({"minds": {"tailor": {"opinion": "x", "memories": [3, {"deed": "nada"}]}, "nadie": {}},
		"step": "a", "pending": [7], "chronicle": "no"})
	check(broken.step == 0 and broken.mind("tailor").memories.is_empty() and TownMind.from_dict(null).done == 0, "un guardado roto no rompe nada")


func _test_rumors() -> void:
	var tower := TowerState.new()
	var town := tower.town
	tower.set_flag("artisans_rescued")
	town.sync(tower)
	town.witness(tower, "sold_relic", 1)  # Ilaria lo ve; Orla y Perrin, un piso después
	check(town.mind("merchant").remembers("sold_relic").is_empty(), "quien no lo vio no lo sabe")
	town.advance(tower)
	check(not town.mind("merchant").remembers("sold_relic").is_empty(), "un testigo lejano se entera un paso después")
	town.witness(tower, "opened_bridge", 2)
	town.mind("carpenter").feel([8, 0, 0])
	town.advance(tower)
	check(town.mind("blacksmith").remembers("opened_bridge").is_empty(), "el rumor va con un paso de retraso")
	town.advance(tower)
	var rumor := town.mind("blacksmith").remembers("opened_bridge")
	check(not rumor.is_empty() and rumor["from"] == "carpenter" and int(rumor["slant"]) == TownMind.SOFT,
		"después lo cuenta quien lo vio, suavizado si te quiere: %s" % [rumor])
	check(int(town.mind("gate_guard_a").remembers("opened_bridge")["imp"]) == 3 and int(rumor["imp"]) == 2, "de oídas pesa menos")

	var cruel := TowerState.new()
	cruel.town.witness(cruel, "burned_hives", 2)
	var head := cruel.town.mind("alchemist")
	check(head.opinion[0] < 0 and head.opinion[1] > 0 and head.opinion[2] > 0,
		"cariño, respeto y miedo van por separado: %s" % [head.opinion])


func _test_memory() -> void:
	var tower := TowerState.new()
	var town := tower.town
	town.witness(tower, "prayed", 1)  # pequeño
	town.witness(tower, "burned_hives", 1)  # importante
	town.witness(tower, "ignored_scout", 1)
	for i in 6:
		town.advance(tower)
	check(town.mind("seer").remembers("prayed").is_empty(), "lo pequeño se olvida")
	check(not town.mind("alchemist").remembers("burned_hives").is_empty(), "lo importante, no")
	check(town.mind("lookout").remembers("ignored_scout").is_empty(), "lo mediano acaba olvidándose")
	town.witness(tower, "robbed_merchant", 3)
	town.advance(tower)
	check(town.price("merchant", tower) > 1.0, "robar encarece a quien se entera (x%.2f)" % town.price("merchant", tower))


func _test_workshops() -> void:
	var tower := TowerState.new()
	tower.town.sync(tower)
	var shops := ["blacksmith", "tailor", "carpenter", "alchemist"]
	check(shops.all(func(s: String) -> bool: return tower.town.is_closed(s, tower) and tower.town.is_absent(s, tower)),
		"antes del piso 1 faltan los cuatro maestros y sus talleres están cerrados")
	tower.set_flag("artisans_rescued")
	tower.town.sync(tower)
	check(shops.all(func(s: String) -> bool: return not tower.town.is_closed(s, tower) and not tower.town.is_absent(s, tower)),
		"con artisans_rescued vuelven y abren")
	check(tower.town.is_closed("merchant", tower) and tower.town.is_absent("ilaria", tower), "Orla sin género e Ilaria sin llegar")
	var other := TowerState.new()
	other.complete(1)
	other.town.sync(other)
	check(other.has_flag("artisans_rescued"), "completar el piso 1 basta para rescatarlos")


## Caer bien a todos es difícil: jugando con bondad, dos o tres de los ocho quedan tibios o en contra.
func _test_opinions() -> void:
	var tower: TowerState = play("bondadoso")[0]
	var cold := MAIN.filter(func(id: String) -> bool: return int(tower.town.mind(id).opinion[0]) <= 2)
	check(cold.size() >= 2 and cold.size() <= 3, "jugando con bondad quedan tibios o en contra: %s" % [cold])
	var best := TowerState.new()
	best.town.mind("tavern").feel([20, 0, 0])
	check(is_equal_approx(best.town.price("tavern", best), 0.85), "el descuento no pasa del 15 %")
	var frames := {}
	for id: String in TownMind.people():
		for deed: String in ["opened_bridge", "returned_relic"]:
			var line := TownMind.rumor_line(id, {"deed": deed, "floor": 2, "from": "tavern", "slant": 0})
			if line.is_empty() or line.contains("{") or line.contains("Me dice"):
				check(false, "%s cuenta un rumor a su manera: %s" % [id, line])
			frames[line] = true
	check(frames.size() >= 24, "los rumores suenan distintos según quién los cuente (%d formas)" % frames.size())


## El pueblo se mueve un poco cada día del juego, sin castigar a quien no vuelve en una semana.
func _test_days() -> void:
	var tower := TowerState.new()
	var town := tower.town
	tower.set_flag("artisans_rescued")
	town.sync(tower)
	town.pass_day(tower, 100)
	town.witness(tower, "ignored_scout", 1)
	town.witness(tower, "opened_bridge", 1)
	var feelings := func() -> Array: return town.minds.keys().map(func(id: String) -> int: return int(town.mind(id).opinion[0]))
	var chronicle := town.chronicle.size()
	town.pass_day(tower, 100)
	check(town.chronicle.size() == chronicle, "el mismo día no pasa nada")
	for today: int in range(101, 111):
		town.pass_day(tower, today)
	check(not town.mind("blacksmith").remembers("opened_bridge").is_empty(), "con los días, los rumores llegan")
	check(town.chronicle.size() > chronicle, "y queda alguna estampa del pueblo")
	town.advance(tower)
	check(not town.mind("lookout").remembers("ignored_scout").is_empty(), "descansar no hace que olviden antes")
	var before: Array = feelings.call()
	town.pass_day(tower, 500)
	check(feelings.call().size() >= before.size() and town.day == 500 and town.done == 0, "faltar mucho vale como un día")
	var back := TownMind.from_dict(JSON.parse_string(JSON.stringify(town.to_dict())))
	check(back.day == 500 and back.rested == town.rested, "los días se guardan")


## Un pueblo con los maestros en casa y, si se pide, pisos hechos.
func _town_at(floors := 0, flags: Array = []) -> TowerState:
	var tower := TowerState.new()
	for n: int in range(1, floors + 1):
		tower.complete(n)
	for flag: String in flags:
		tower.set_flag(flag)
	tower.town.sync(tower)
	return tower


func _open_jobs(tower: TowerState) -> Array:
	return tower.town.jobs.keys().filter(func(id: String) -> bool: return TownJobs._open(tower.town, id))


## Recorre todos los finales de todos los encargos, pasando por sus pasos.
func _ends_of(job: Dictionary, tower_flags: Array) -> Dictionary:
	var found := {}
	var queue: Array = [[]]  # caminos de respuestas
	while not queue.is_empty():
		var path: Array = queue.pop_back()
		var tower := _town_at(10, tower_flags)
		var town := tower.town
		town.jobs = {job["id"]: {"at": "offer"}}
		var reply := town.choose(job["giver"], "job:" + String(job["id"]), 0, tower)
		for index: int in path:
			var at: String = town.jobs[job["id"]]["at"]
			reply = town.choose(job["giver"], "job:%s:%s" % [job["id"], at], index, tower)
		var state: Dictionary = town.jobs[job["id"]]
		if state.has("end"):
			found[state["end"]] = [reply, tower]
		elif not reply.is_empty() and path.size() < 8:
			for index: int in (job["stages"][state["at"]]["options"] as Array).size():
				queue.append(path + [index])
	return found


func _test_jobs() -> void:
	var errors := TownJobs.validate()
	check(errors.is_empty(), "data/town_jobs.json es coherente: %s" % [errors])
	var jobs: Array = TownJobs.data()["jobs"]
	check(jobs.size() >= 8 and jobs.size() <= 10, "de 8 a 10 encargos (dos nacen de los actos del piso 1) (%d)" % jobs.size())
	var missing: Array = []
	for job: Dictionary in jobs:
		var flags: Array = ["artisans_rescued", "vado_water", "vigia_whistle", "animal_freed", "deserter_freed"]
		var ends := _ends_of(job, flags)
		if ends.size() != (job["ends"] as Dictionary).size() or ends.size() < 2:
			missing.append([job["id"], ends.keys()])
		for how: String in ends:
			var tower: TowerState = ends[how][1]
			var data: Dictionary = job["ends"][how]
			var told := tower.town.chronicle.any(func(e: Dictionary) -> bool: return e["text"] == data["text"])
			if not tower.has_flag("job_%s_%s" % [job["id"], how]) or not told or String(ends[how][0]).is_empty():
				missing.append([job["id"], how, "sin huella"])
			for id: String in data.get("after", {}):
				var lines: Array = TownJobs.after_lines(tower.town, id).map(func(l: Array) -> String: return l[1])
				if not lines.has(data["after"][id]):
					missing.append([job["id"], how, "sin frase después"])
	check(missing.is_empty(), "todos los finales se alcanzan y dejan huella: %s" % [missing])

	var tower := _town_at(10, ["artisans_rescued", "vado_water", "vigia_whistle"])
	check(_open_jobs(tower).size() == 2, "como mucho dos encargos a la vez: %s" % [_open_jobs(tower)])
	var fresh := _town_at()
	check(_open_jobs(fresh) == ["pip_stone", "remedy"], "antes del piso 1 ya hay quien pide algo: %s" % [_open_jobs(fresh)])
	var locked := _town_at(1, ["artisans_rescued"])
	for id: String in ["pip_stone", "remedy", "bread", "walk", "coins", "bronze"]:
		locked.town.jobs[id] = {"at": "offer", "end": "x"}
	TownJobs.update(locked.town, locked)
	check(_open_jobs(locked).is_empty(), "sin su marca, los de pisos que no existen siguen bloqueados")
	locked.set_flag("vado_water")
	TownJobs.update(locked.town, locked)
	check(_open_jobs(locked) == ["ford_water"], "con la marca, se abren")

	var said := fresh.town.talk("child", fresh)
	check(said["options"].size() == 2 and fresh.town.view(fresh)["jobs"].size() == 2, "el encargo se ofrece hablando: %s" % [said])
	fresh.town.choose("child", said["prompt"], 1, fresh)
	check(not _open_jobs(fresh).has("pip_stone") and fresh.town.jobs["pip_stone"]["at"] == "", "se puede decir que no")
	fresh.town.step += 2
	fresh.town.jobs.erase("remedy")
	TownJobs.update(fresh.town, fresh)
	check(_open_jobs(fresh).has("pip_stone"), "y lo vuelve a pedir más adelante")
	var back := TownMind.from_dict(JSON.parse_string(JSON.stringify(fresh.town.to_dict())))
	check(JSON.stringify(back.to_dict()) == JSON.stringify(fresh.town.to_dict()), "los encargos se guardan")
	var broken := TownMind.from_dict({"jobs": {"nada": {}, "walk": {"at": "luna"}, "bread": 3}, "event": "nada"})
	check(broken.jobs.is_empty() and broken.event.is_empty(), "un guardado con encargos rotos se ignora")

	var opinion := TownMind.master_opinion(_town_at(), "mage")
	check(opinion["id"] == "alchemist" and not opinion["present"] and opinion["trust"] == "normal", "se puede preguntar por el maestro: %s" % [opinion])
	var warm := _town_at(1, ["artisans_rescued"])
	warm.town.mind("tailor").feel([6, 2, 0])
	opinion = TownMind.master_opinion(warm, "rogue")
	check(opinion["present"] and opinion["trust"] == "confianza" and opinion["price"] < 1.0, "y por su confianza: %s" % [opinion])


func _test_events() -> void:
	var events: Array = TownJobs.data()["events"]
	check(events.size() == 4, "cuatro sucesos del pueblo")
	var tower := _town_at()
	check(tower.town.event.is_empty(), "el primer día, antes del rescate, no pasa nada")
	tower.town.pass_day(tower, 10)
	tower.town.pass_day(tower, 11)
	check(tower.town.event == "robbery", "pasan los días y alguien roba: %s" % tower.town.event)
	var view := tower.town.view(tower)
	check(not view["spot"].is_empty() and view["props"].any(func(p: Dictionary) -> bool: return p["kind"] == "crates"),
		"se ve en la plaza")
	tower.town.pass_day(tower, 40)
	check(tower.town.event == "robbery", "no caduca: espera tu decisión")
	var before: int = tower.town.mind("merchant").opinion[0]
	check(not tower.town.choose("", "event:robbery", 0, tower).is_empty() and tower.town.mind("merchant").opinion[0] < before,
		"la decisión sienta mal a alguien")
	check(tower.town.event.is_empty() and tower.has_flag("job_robbery_child"), "y el mismo día no salta otro")
	tower.town.pass_day(tower, 41)
	check(tower.town.event == "fever", "al día siguiente sí: %s" % tower.town.event)
	check(_town_at(1).town.event == "festival", "al volver los maestros hay fiesta")
	check(_town_at(3, ["hives_smoked"]).town.event == "festival", "cada cosa a su tiempo")
	var crowded := _town_at(3)
	crowded.town.events_done = {"festival": "music"}
	crowded.town.event = ""
	crowded.town.day = 1
	TownJobs.update(crowded.town, crowded)
	check(crowded.town.event == "refugees", "con la colina hecha llegan refugiados: %s" % crowded.town.event)


## Acompañar: quien lo pide te sigue y al llegar habla.
func _test_follow() -> void:
	var server := CityServer.new()
	var tower := server.tower
	tower.town.jobs = {"walk": {"at": "offer"}}
	tower.town.choose("wounded", "job:walk", 0, tower)
	server.set_tower(tower)
	var start: Array = server.tick({})["folk"].get("res_wounded", [])
	check(not start.is_empty(), "Sorel sale de su sitio")
	server.world.player.position = Vector2(start[0], start[1]) + Vector2(0, -80)
	var heard: Array = []
	var spot := CityServer._cell([42, 19])
	for i in 2400:
		var message := InputMessage.new()
		message.move_dir = (spot - server.world.player.position).normalized() if server.world.player.position.distance_to(spot) > 30.0 else Vector2.ZERO
		# Sin chocar con casas: aquí solo importa que te siga.
		server.world.obstacles.clear()
		server.world.player.position = server.world.player.position.move_toward(spot, 3.0)
		for event: Dictionary in server.tick({})["events"]:
			heard.append(event)
		if not heard.is_empty():
			break
	check(heard.size() == 1 and (heard[0]["options"] as Array).size() == 3, "al llegar a la Torre te habla: %s" % [heard])
	var message := InputMessage.new()
	message.actions = {"choose": 0}
	var events: Array = server.tick(message.to_dict())["events"]
	check(events.size() == 1 and tower.has_flag("job_walk_rest"), "y su respuesta cierra el encargo")
	var home := Vector2.ZERO
	for npc: Dictionary in server.layout.npcs:
		if npc["id"] == "res_wounded":
			home = npc["position"]
	var back: Array = server.tick({})["folk"].get("res_wounded", [])
	var far := Vector2(back[0], back[1]).distance_to(home) if not back.is_empty() else 0.0
	check(far > 100.0, "no vuelve de golpe: sigue lejos de su sitio (%d px)" % far)
	var walked: Array = []
	var ticks := 0
	while ticks < 6000 and server.tick({})["folk"].has("res_wounded"):
		var at: Array = server.tick({})["folk"].get("res_wounded", [])
		if not at.is_empty():
			walked.append(Vector2(at[0], at[1]))
		ticks += 1
	check(ticks < 6000 and not walked.is_empty() and (walked.back() as Vector2).distance_to(home) < 4.0, "vuelve andando a su sitio y se queda")
	tower.town.event = "robbery"
	server.set_tower(tower)
	server.world.player.position = CityServer._cell([44, 36]) + Vector2(0, 30)
	server.tick({})
	message = InputMessage.new()
	message.actions = {"interact": true}
	events = server.tick(message.to_dict())["events"]
	check(events.size() == 1 and (events[0]["options"] as Array).size() == 3, "en la plaza se decide el suceso: %s" % [events])
	message = InputMessage.new()
	message.actions = {"choose": 1}
	events = server.tick(message.to_dict())["events"]
	check(events.size() == 1 and events[0]["name"] == "Robo en el puesto" and tower.town.event.is_empty(), "y queda resuelto: %s" % [events])


func _test_city() -> void:
	var server := CityServer.new()
	check(server.tower.town.day == CityServer.today(), "la ciudad le dice al pueblo qué día es")
	var use := func(portal_id: String) -> Array:
		for portal: Dictionary in server.layout.portals:
			if portal["id"] == portal_id:
				server.world.player.position = (portal["position"] as Vector2) + Vector2(0, 20)
		server.tick({})
		var message := InputMessage.new()
		message.actions = {"interact": true}
		var events: Array = server.tick(message.to_dict())["events"]
		server.tick({})
		return events
	var events: Array = use.call("door_blacksmith")
	check(events.size() == 1 and String(events[0]["line"]).contains("Brann"), "puerta de la herrería cerrada: %s" % [events])
	var tower := TowerState.new()
	tower.set_flag("artisans_rescued")
	server.set_tower(tower)
	check(server.snapshot()["town"]["closed"] == ["merchant"], "al volver del piso 1 solo falta el género de Orla")
	var path := "user://test_town_progress.json"
	DirAccess.remove_absolute(path)
	server.save_path = path
	events = use.call("door_blacksmith")
	check((events[0]["options"] as Array).size() == 3, "tu maestro te ofrece el arma con tres respuestas: %s" % [events])
	var message := InputMessage.new()
	message.actions = {"choose": 0}
	events = server.tick(message.to_dict())["events"]
	check(events.size() == 1 and tower.has_flag("gift_kept"), "la respuesta deja huella")
	var reopened := CityServer.new()
	reopened.open_save(path)
	check(reopened.tower.has_flag("gift_kept") and reopened.tower.town.mind("blacksmith").opinion[0] > 0,
		"y al volver a abrir la partida el pueblo lo recuerda")
	DirAccess.remove_absolute(path)
	check(server.tick(message.to_dict())["events"].is_empty(), "no se responde dos veces")
	events = use.call("door_blacksmith")
	server.world.player.position += Vector2(200, 0)
	server.tick({})
	check(server.tick(message.to_dict())["events"].is_empty(), "lejos ya no se puede responder")
	check(bytes_to_var(var_to_bytes(server.tick({}))) is Dictionary, "el estado se puede enviar por red")


## Albor al volver del piso 1 con esos actos.
func _after(deeds: Array) -> TowerState:
	var tower := TowerState.new()
	for deed: String in deeds:
		tower.memory.record(deed, 1, TownMind.data()["deeds"][deed]["tags"])
	tower.complete(1)
	tower.town.sync(tower)
	return tower


## Guardar y cargar, como lo haría el juego.
func _reload(tower: TowerState) -> TowerState:
	var back := TowerState.from_dict(JSON.parse_string(JSON.stringify(tower.to_dict())))
	back.town.sync(back)
	return back


## Una ciudad con esa torre; devuelve lo que se oye al hablar con `id`.
func _hear(server: CityServer, id: String) -> String:
	server._events = []
	server._talk(id)
	return String(server._events[0]["line"])


## Lo que cada acto del piso 1 cambia en el juego (docs/pisos/PISO_01_MISIONES.md, «Consecuencias en Albor»).
func _test_floor_one_acts() -> void:
	var plain := _after([])
	var shops := ["blacksmith", "tailor", "carpenter"]
	var price := func(tower: TowerState, id: String) -> float: return tower.town.price(id, tower)
	check(plain.town.is_absent("deserter", plain) and shops.all(func(s: String) -> bool: return plain.town.gift(s, plain).is_empty())
			and plain.town.gift("tavern", plain).is_empty() and plain.town.gift("guild", plain).is_empty(), "sin actos no hay vecino nuevo ni regalos")

	var shared := _after(["shared_remedy"])
	check(shared.has_flag("price_up_alchemist") and price.call(shared, "alchemist") > 1.15, "compartir el remedio: Mira cobra más (x%.2f)" % price.call(shared, "alchemist"))
	check(shared.town.mind("alchemist").opinion[0] > 0 and price.call(_reload(shared), "alchemist") == price.call(shared, "alchemist"), "y te aprecia")
	var kept := _after(["kept_remedy"])
	check(not kept.has_flag("price_up_alchemist") and kept.town.mind("alchemist").opinion[0] < 0, "traerlo: sin recargo, pero Mira te lo reprocha")

	var left := _after(["left_tools"])
	check(shops.all(func(s: String) -> bool: return price.call(left, s) > 1.15) and price.call(left, "alchemist") <= 1.0,
		"sin herramientas, Brann, Lena y Tomás cobran más: %s" % [shops.map(func(s: String) -> float: return price.call(left, s))])
	check(FloorStory.return_props(left).any(func(p: Dictionary) -> bool: return p["kind"] == "bare_bench"), "bancos vacíos")
	left = _reload(left)
	check(price.call(left, "tailor") > 1.15, "el recargo se guarda")
	left.complete(2)
	left.town.sync(left)
	check(shops.all(func(s: String) -> bool: return price.call(left, s) <= 1.0), "al completar el piso 2 se quita el recargo")
	check(not FloorStory.return_props(left).any(func(p: Dictionary) -> bool: return p["kind"] == "bare_bench"), "y los bancos vacíos")
	left.set_flag("price_up_tailor")
	check(price.call(left, "tailor") > 1.15, "un recargo por otra cosa sigue en su sitio")

	var deal := _after(["kept_deal"])
	check(deal.has_flag("deal_kept") and deal.town.mind("guild").opinion[0] < 0 and deal.town.gift("guild", deal).is_empty(),
		"cumplir el trato: marca y el gremio desconfía")
	var broke := _after(["broke_deal"])
	check(broke.has_flag("deal_broken") and broke.town.mind("guild").opinion[0] > 0 and broke.town.mood("guild", broke) == "!",
		"romperlo: marca y Dara te espera")
	var server := CityServer.new()
	server.set_tower(broke)
	var gold: int = server.world.player.gold
	var line := _hear(server, "guild")
	check(server.world.player.gold == gold + 150 and "oro" in line and broke.has_flag("gift_deal_bounty"),
		"el gremio paga la recompensa: %s" % line)
	server.set_tower(_reload(broke))
	var again := _hear(server, "guild")
	check(server.world.player.gold == gold + 150 and again != line, "una sola vez, también tras guardar y cargar: %s" % again)

	var beno := _after(["buried_beno"])
	server = CityServer.new()
	server.set_tower(beno)
	var meals: int = server.world.player.consumable_count("roast_meal")
	server.world.player.consumables["roast_meal"] = ConsumableCatalog.stack_limit("roast_meal")
	_hear(server, "tavern")
	check(not beno.has_flag("gift_beno_meal"), "con la mochila llena, la comida espera")
	server.world.player.consumables["roast_meal"] = meals
	_hear(server, "tavern")
	server.set_tower(_reload(beno))
	_hear(server, "tavern")
	check(server.world.player.consumable_count("roast_meal") == meals + 1, "Ottis invita a una comida, una sola vez")

	var tools := _after(["saved_tools"])
	check(shops.all(func(s: String) -> bool: return price.call(tools, s) <= 0.5), "con las herramientas, el primer encargo sale a mitad")
	server = CityServer.new()
	server.set_tower(tools)
	server.world.player.gold = 100000
	var smith := server.world.player.class_id == "warrior"
	var shop_id := "tailor" if smith else "blacksmith"
	var recipe := {}
	for entry: Dictionary in RecipeCatalog.recipes_for(shop_id):
		if Crafting.commissionable(entry) and int(entry.get("trust", 0)) <= 1:
			recipe = entry
			break
	for material: String in RecipeCatalog.cost_at(recipe, 1):
		server.world.player.add_material(material, 100)
	for order: Dictionary in [{"op": "open", "station": shop_id}, {"op": "craft", "recipe": recipe["id"]}]:
		var message := InputMessage.new()
		message.actions = {"craft": order}
		server.tick(message.to_dict())
	var paid: int = 100000 - server.world.player.gold
	check(paid > 0 and paid < Crafting.commission_price(recipe, 1) and tools.has_flag("tools_gift_used"),
		"se paga rebajado (%d de %d)" % [paid, Crafting.commission_price(recipe, 1)])
	tools = _reload(tools)
	check(shops.all(func(s: String) -> bool: return price.call(tools, s) > 0.8), "y el siguiente ya cuesta lo de siempre")

	var freed := _after(["freed_deserter"])
	check(not freed.town.is_absent("deserter", freed) and freed.town.jobs.get("papers", {}).get("at", "") == "offer",
		"el desertor libre vive en Albor y trae un encargo")
	server = CityServer.new()
	server.set_tower(freed)
	check(server._here("deserter"), "y se puede hablar con él")
	check(_after(["left_deserter"]).town.is_absent("deserter", _after(["left_deserter"])), "dejado en la jaula, no aparece")
	server.set_tower(plain)
	check(not server._here("deserter"), "ni en una partida sin ese acto")
	var roe := _after(["freed_animal"])
	check(roe.town.jobs.get("traps", {}).get("at", "") == "offer", "Jorik ofrece un encargo")
	var orla := _after(["found_orla_pouch"])
	check(price.call(orla, "merchant") < price.call(plain, "merchant"), "Orla hace precio de amigo (x%.2f)" % price.call(orla, "merchant"))

	var sang := _after(["sang_to_forest"])
	var hints := {}
	for id: String in ["old_man", "seer"]:
		for i in 3:
			var said := String(sang.town.talk(id, sang)["line"])
			if "colmenas" in said or "anda lento" in said:
				hints[id] = int(hints.get(id, 0)) + 1
	check(sang.has_flag("hint_hives") and sang.has_flag("hint_water") and hints == {"old_man": 1, "seer": 1}, "Perrin e Ysolde dan su pista del piso 2, una vez: %s" % [hints])
	var late := _after(["sang_to_forest"])
	late.complete(2)
	late.town.sync(late)
	late.town.talk("old_man", late)
	check(not late.has_flag("hint_hives"), "con el piso 2 hecho ya no hace falta")
