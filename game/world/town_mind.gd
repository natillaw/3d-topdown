class_name TownMind
extends RefCounted
## El pueblo que recuerda: quién sabe qué de ti, cómo se lo cuentan, qué persigue cada uno y qué dice.
## Todo sale de data/npc_minds.json. Sin reloj ni azar global: la misma partida da siempre lo mismo.
##
## Se guarda dentro de TowerState.to_dict() ("town"). Las marcas del pueblo son banderas de la torre
## (TowerState.flags). La ciudad solo llama a sync(), talk(), choose() y view(); un piso solo tiene que
## apuntar sus actos (tower.memory.record) y completarse (tower.complete).

const PATH := "res://data/npc_minds.json"
const SOFT := -1
const HARSH := 1
## Marca del piso 1: sin ella no están ni los cuatro maestros ni sus talleres.
const RESCUE_FLAG := "artisans_rescued"
const CHRONICLE_MAX := 200
## Talleres a los que afectan las herramientas del piso 1: sin ellas cobran más hasta completar ese piso; con ellas, el
## primer encargo sale a mitad de precio.
const TOOL_SHOPS := ["blacksmith", "tailor", "carpenter"]
const TOOLS_UNTIL_FLOOR := 2
const TOOLS_FIRST_PRICE := 0.5
## Formas de contar en la crónica que algo ha pasado de boca en boca.
const GOSSIP := ["{a} le cuenta a {b} que {que}.", "Por {a}, {b} ya sabe que {que}.", "{b} se entera por {a}: {que}."]

static var _data: Dictionary = {}

var minds: Dictionary = {}  # id -> NpcMind
## Clase del héroe: decide cuál de los cuatro es tu maestro.
var hero_class := "warrior"
## Pasos que ha dado el mundo y último piso completado que ya se ha contado.
var step := 0
var done := 0
## Último día del juego que se ha contado (-1: ninguno) y pasos que han sido solo días: esos no hacen olvidar.
var day := -1
var rested := 0
## Encargos y sucesos (los maneja TownJobs): id -> {at, end, wait}; suceso en curso; id -> cómo acabó; día en que se resolvió el último.
var jobs: Dictionary = {}
var event := ""
var events_done: Dictionary = {}
var event_day := -1
## Actos que solo llegan más tarde: {to, deed, floor, due}.
var pending: Array = []
## id de acto -> veces ya atendidas de la memoria de la torre.
var seen: Dictionary = {}
## [{floor, text}]: lo que ha pasado en el pueblo, para contarlo.
var chronicle: Array = []


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data


static func people() -> Dictionary:
	return data()["npcs"]


static func who(id: String) -> Dictionary:
	return people().get(id, {})


func mind(id: String) -> NpcMind:
	if not minds.has(id):
		minds[id] = NpcMind.new()
	return minds[id]


# ---------------------------------------------------------------- actos y rumores

## Alguien ve (o se entera) de un acto. Los testigos directos lo saben ya; los lejanos, pasos después.
func witness(tower: TowerState, deed: String, floor_number: int) -> void:
	var info: Dictionary = data()["deeds"].get(deed, {})
	for entry: Variant in info.get("who", []):
		var id: String = entry if entry is String else entry[0]
		if id == "master":
			id = master()
		if entry is String:
			_learn(tower, id, deed, floor_number, "", 0)
		else:
			pending.append({"to": id, "deed": deed, "floor": floor_number, "due": step + int(entry[1])})


func _learn(tower: TowerState, id: String, deed: String, floor_number: int, from: String, slant: int) -> bool:
	var info: Dictionary = data()["deeds"].get(deed, {})
	if info.is_empty() or not who(id).has("traits") or tower.has_flag("absent_" + id):
		return false
	var head := mind(id)
	var old := head.remembers(deed)
	if not old.is_empty() and int(old["floor"]) == floor_number:
		return false
	var imp := int(info.get("imp", 1)) - (0 if from.is_empty() else 1)
	head.memories.append({"deed": deed, "floor": floor_number, "step": step, "born": step - rested, "imp": maxi(imp, 1), "from": from, "slant": slant})
	head.feel(_reaction(id, deed, info, from, slant))
	return true


## [cariño, respeto, miedo] que le provoca el acto: según sus etiquetas, su carácter y, si se lo han contado,
## según cómo se lo han contado.
func _reaction(id: String, deed: String, info: Dictionary, from: String, slant: int) -> Array:
	var total := [0.0, 0.0, 0.0]
	var own: Array = who(id).get("views", {}).get(deed, [])  # lo suyo manda sobre lo que opina cualquiera
	for i in own.size():
		total[i] = float(own[i])
	for tag: String in info.get("tags", []) if own.is_empty() else []:
		var tables: Array = [data()["tags"].get(tag, [0, 0, 0])]
		for trait_name: String in who(id).get("traits", []):
			var extra: Dictionary = data()["traits"].get(trait_name, {})
			if extra.has(tag):
				tables.append(extra[tag])
		for row: Array in tables:
			for i in 3:
				total[i] += float(row[i])
	if not from.is_empty():
		for i in 3:
			var good: bool = total[i] > 0.0 and i != NpcMind.FEAR
			var factor := 0.5
			if slant == SOFT:
				factor = 0.75 if good else 0.25
			elif slant == HARSH:
				factor = 0.25 if good else 1.0
			total[i] *= factor
	return [roundi(total[0]), roundi(total[1]), roundi(total[2])]


## Cada uno cuenta lo que sabe desde antes a quien tiene un lazo con él. Lo reciente viaja un paso después.
func _spread(tower: TowerState) -> void:
	var told: Array = []
	var logged := 0
	for id: String in people():
		if not minds.has(id):
			continue
		var teller: NpcMind = minds[id]
		for memory: Dictionary in teller.memories:
			if int(memory["imp"]) < 2 or int(memory["step"]) > step - 2 or tower.has_flag("absent_" + id):
				continue
			var affection := int(teller.opinion[NpcMind.AFFECTION])
			var slant := SOFT if affection >= 3 else (HARSH if affection <= -2 else 0)
			# Nadie va contando por ahí su propia historia en tercera persona.
			if gist(memory["deed"], 0).contains(short(id)):
				continue
			for other: String in who(id).get("bonds", []):
				told.append([other, memory, id, slant])
	for item: Array in told:
		var memory: Dictionary = item[1]
		var news := _learn(tower, item[0], memory["deed"], int(memory["floor"]), item[2], item[3])
		# A la crónica, cada acto una sola vez y como mucho dos habladurías por paso.
		var mark := "rumor:" + String(memory["deed"])
		if news and logged < 2 and not seen.has(mark):
			seen[mark] = 1
			logged += 1
			var frame: String = GOSSIP[(seen.size() + step) % GOSSIP.size()]
			note(frame.format({"a": short(item[2]), "b": short(item[0]), "que": gist(memory["deed"], item[3])}))


static func gist(deed: String, slant: int) -> String:
	return String(data()["deeds"][deed]["gist"][slant + 1])


# ---------------------------------------------------------------- el mundo avanza

## Pone el pueblo al día con la torre: actos nuevos y pisos completados desde la última vez.
func sync(tower: TowerState) -> void:
	if tower.is_completed(1):
		tower.set_flag(RESCUE_FLAG)  # rescatarlos es el objetivo del piso: completarlo basta
	if tower.has_flag(RESCUE_FLAG) and not seen.has("rescued_artisans"):
		seen["rescued_artisans"] = 1  # sin apuntarlo en la memoria de la torre: basta con que el pueblo lo sepa
		witness(tower, "rescued_artisans", 1)
	var top := done
	for key: Variant in tower.floors:
		if tower.is_completed(int(key)):
			top = maxi(top, int(key))
	while done < top:
		_hear(tower, done + 1)
		done += 1
		advance(tower)
	_hear(tower, 1000)
	TownJobs.update(self, tower)


## Ha pasado al menos un día del juego (`today` = número de día; lo cuenta quien tiene reloj). Pasa poco y nada
## malo: los rumores dan un paso y queda una estampa del pueblo. Da igual haber faltado un día o cien.
func pass_day(tower: TowerState, today: int) -> void:
	var first := day < 0
	if today <= day:
		return
	day = today
	if first:
		return
	step += 1
	rested += 1
	_deliver(tower)
	_spread(tower)
	var scenes: Array = data().get("daily", [])
	if not scenes.is_empty():
		note(scenes[posmod(tower.world_seed + today, scenes.size())])
	TownJobs.update(self, tower)


func _deliver(tower: TowerState) -> void:
	for entry: Dictionary in pending.duplicate():
		if int(entry["due"]) <= step:
			pending.erase(entry)
			_learn(tower, entry["to"], entry["deed"], int(entry["floor"]), "", 0)


## Reparte los actos de la memoria de la torre hasta ese piso que aún no se habían visto.
func _hear(tower: TowerState, up_to: int) -> void:
	var index := {}
	for deed: Dictionary in tower.memory.deeds:
		var id := String(deed["id"])
		index[id] = int(index.get(id, 0)) + 1
		if index[id] > int(seen.get(id, 0)) and int(deed["floor"]) <= up_to:
			seen[id] = index[id]
			_mark(tower, id)
			witness(tower, id, int(deed["floor"]))


## Algunas decisiones dejan además una marca ("sets"), que es lo que miran las condiciones.
static func _mark(tower: TowerState, deed: String) -> void:
	var flag := String(data()["deeds"].get(deed, {}).get("sets", ""))
	if not flag.is_empty():
		tower.set_flag(flag)


## El maestro del héroe.
func master() -> String:
	for id: String in people():
		if who(id).get("teaches_class", "") == hero_class:
			return id
	return ""


## Un paso del mundo: viajan los rumores, se olvida lo pequeño y cada uno avanza hacia su deseo.
func advance(tower: TowerState) -> void:
	step += 1
	_deliver(tower)
	_spread(tower)
	for id: String in minds:
		var keeps: Array = []
		if who(id).get("traits", []).has("rencoroso"):
			keeps.append(-1)
		if who(id).get("traits", []).has("agradecido"):
			keeps.append(1)
		(minds[id] as NpcMind).forget(step - rested, keeps, _sign.bind(id))
	for id: String in people():
		_pursue(tower, id)


## Si a ese habitante el acto le parece bueno (1), malo (-1) o ni una cosa ni otra.
static func _sign(deed: String, id := "") -> int:
	var own: Array = who(id).get("views", {}).get(deed, [])
	if not own.is_empty():
		return signi(int(own[0]))
	var total := 0
	for tag: String in data()["deeds"].get(deed, {}).get("tags", []):
		total += int(data()["tags"].get(tag, [0])[0])
	return signi(total)


## Cada uno avanza hacia su deseo; tu maestro, además, en lo que lleváis entre los dos.
func _pursue(tower: TowerState, id: String) -> void:
	var person := who(id)
	var head := mind(id)
	head.desire = _take(tower, id, person.get("desire", {}).get("steps", []), head.desire, "d")
	if id == master():
		head.craft = _take(tower, id, person.get("pupil", {}).get("steps", []), head.craft, "c")


## Da el paso `at` con la primera salida cuyas condiciones se cumplan y que la suerte permita; devuelve el nuevo.
func _take(tower: TowerState, id: String, steps: Array, at: int, chain: String) -> int:
	if at >= steps.size():
		return at
	var head := mind(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d|%s|%s|%d|%d" % [tower.world_seed, id, chain, at, done]).hash()
	for outcome: Dictionary in steps[at]:
		if not matches(outcome.get("when", {}), id, tower):
			continue
		# Quien te quiere se atreve un poco más; quien te tiene miedo, menos.
		var chance := float(outcome.get("chance", 1.0)) + 0.03 * int(head.opinion[NpcMind.AFFECTION]) - 0.02 * int(head.opinion[NpcMind.FEAR])
		if outcome.has("chance") and rng.randf() > chance:
			continue
		_apply(tower, id, outcome)
		return at + 1
	return at


func _apply(tower: TowerState, id: String, effect: Dictionary) -> void:
	for flag: String in effect.get("flags", []):
		tower.set_flag(flag)
	for flag: String in effect.get("clear", []):
		tower.flags.erase(flag)
	if effect.has("feel"):
		mind(id).feel(effect["feel"])
	if effect.has("deed"):
		var floor_number := maxi(done, 1)
		tower.memory.record(effect["deed"], floor_number, data()["deeds"][effect["deed"]].get("tags", []))
		seen[effect["deed"]] = int(seen.get(effect["deed"], 0)) + 1
		_mark(tower, effect["deed"])
		witness(tower, effect["deed"], floor_number)
	if effect.has("text"):
		note(effect["text"])


func note(text: String) -> void:
	chronicle.append({"floor": done, "text": text})
	while chronicle.size() > CHRONICLE_MAX:
		chronicle.pop_front()


# ---------------------------------------------------------------- condiciones

## Si se cumple `when` para ese habitante. `ctx` es lo que se ve del héroe (gear, class, night).
func matches(when: Dictionary, id: String, tower: TowerState, ctx: Dictionary = {}) -> bool:
	var head := mind(id)
	for key: String in when:
		var value: Variant = when[key]
		var ok := false
		match key:
			"floor": ok = done >= int(value)
			"before": ok = done < int(value)
			"flag": ok = tower.has_flag(value)
			"flags": ok = (value as Array).all(func(f: String) -> bool: return tower.has_flag(f))
			"not": ok = not (value as Array).any(func(f: String) -> bool: return tower.has_flag(f))
			"mem": ok = not head.remembers(value).is_empty()
			"aff": ok = int(head.opinion[0]) >= int(value)
			"aff_max": ok = int(head.opinion[0]) <= int(value)
			"res": ok = int(head.opinion[1]) >= int(value)
			"res_max": ok = int(head.opinion[1]) <= int(value)
			"fear": ok = int(head.opinion[2]) >= int(value)
			"gear": ok = ctx.get("gear", "") == value
			"class": ok = hero_class == value
			"pupil": ok = (id == master()) == bool(value)
			"night": ok = bool(ctx.get("night", false)) == bool(value)
			"hurt": ok = not tower.soul.is_empty()
			"days": ok = rested >= int(value)
			"first": ok = head.last_talk < 0
			"away": ok = head.last_talk >= 0 and step - head.last_talk >= int(value)
		if not ok:
			return false
	return true


# ---------------------------------------------------------------- hablar

## Lo que dice ahora: {id, name, line, options: [textos], prompt: id}. Marca la frase como dicha.
func talk(id: String, tower: TowerState, ctx: Dictionary = {}) -> Dictionary:
	var head := mind(id)
	var said := _pending_prompt(id, tower, ctx)
	var options: Array = []
	var prompt := ""
	var key := ""
	var line := ""
	var flags: Array = []  # marcas que deja oír esa frase (una pista, por ejemplo)
	if not said.is_empty():
		prompt = said["id"]
		key = "p:" + prompt
		line = said["line"]
		for option: Dictionary in said["options"]:
			options.append(option["text"])
	else:
		var best := -INF
		for candidate: Array in _candidates(id, tower, ctx):
			var score: float = candidate[2] - 30.0 * int(head.said.get(candidate[0], 0))
			if candidate[0] != head.last_line and score > best:
				best = score
				key = candidate[0]
				line = candidate[1]
				flags = candidate[3] if candidate.size() > 3 else []
	head.said[key] = int(head.said.get(key, 0)) + 1
	head.last_line = key
	head.last_talk = step
	for flag: String in flags:
		tower.set_flag(flag)
	return {"id": id, "name": name_of(id, tower), "line": line, "options": options, "prompt": prompt}


## Lo primero que te quiere decir: el paso de un encargo, una decisión suya o algo que pedirte.
func _pending_prompt(id: String, tower: TowerState, ctx: Dictionary) -> Dictionary:
	var step_of_job := TownJobs.stage_prompt(self, id, tower)
	if not step_of_job.is_empty() and mind(id).last_line != "p:" + String(step_of_job["id"]):
		return step_of_job
	var own := _best_prompt(id, tower, ctx)
	if not own.is_empty() or tower.has_flag("sub_" + id):
		return own
	var offer := TownJobs.offer_prompt(self, id)
	return offer if not offer.is_empty() and mind(id).last_line != "p:" + String(offer["id"]) else {}


## La decisión que tiene pendiente, salvo que justo la acabe de preguntar (nunca dos veces seguidas lo mismo).
func _best_prompt(id: String, tower: TowerState, ctx: Dictionary) -> Dictionary:
	if tower.has_flag("sub_" + id):
		return {}
	for prompt: Dictionary in _prompts(id):
		if not tower.has_flag("asked_" + String(prompt["id"])) and mind(id).last_line != "p:" + String(prompt["id"]) \
				and matches(prompt.get("when", {}), id, tower, ctx):
			return prompt
	return {}


## Sus decisiones pendientes: las del aprendizaje primero, si es tu maestro.
func _prompts(id: String) -> Array:
	var person := who(id)
	var mine: Array = person.get("pupil", {}).get("prompts", []) if id == master() else []
	return mine + person.get("prompts", [])


## [[id de frase, texto, peso, marcas]] de todo lo que podría decir ahora. Manda lo reciente e importante.
func _candidates(id: String, tower: TowerState, ctx: Dictionary) -> Array:
	var person := who(id)
	if tower.has_flag("sub_" + id):
		person = data()["substitutes"][id]
	var out: Array = []
	var lines: Array = person.get("lines", [])
	for i in lines.size():
		var when: Dictionary = lines[i][0]
		if not matches(when, id, tower, ctx):
			continue
		var weight := 0.0 if when.is_empty() else 12.0 + 2.0 * when.size()
		if when.has("flag") or when.has("flags"):
			weight = 24.0 + 2.0 * when.size()
		if when.has("mem"):
			var memory := mind(id).remembers(when["mem"])
			weight = 30.0 + 6.0 * int(memory["imp"]) - 4.0 * (step - int(memory["step"])) + when.size()
		var flags: Array = lines[i][2] if (lines[i] as Array).size() > 2 else []
		if not flags.is_empty():
			weight = 100.0  # una confidencia va por delante de todo
		out.append(["%s#%d" % [id, i], lines[i][1], weight, flags])
	# Cómo acabó lo que hicisteis.
	for pair: Array in TownJobs.after_lines(self, id):
		out.append([pair[0], pair[1], 40.0, []])
	# Al volver de un piso: cada frase una vez, por delante de la charla corriente.
	for pair: Array in FloorStory.return_lines(self, id, tower):
		if not mind(id).said.has(pair[0]):
			out.append([pair[0], pair[1], 50.0 + pair[2], []])
	# Lo que le han contado, con sus palabras.
	for memory: Dictionary in mind(id).memories:
		if String(memory["from"]).is_empty() or tower.has_flag("sub_" + id):
			continue
		var key := "r:%s:%d" % [memory["deed"], memory["floor"]]
		out.append([key, rumor_line(id, memory, int(mind(id).said.get(key, 0))), 28.0 + 4.0 * int(memory["imp"]) - 4.0 * (step - int(memory["step"]))])
	return out


## Cómo suelta ese habitante algo que le han contado: según su forma de ser y sin repetir molde si se lo oyes otra vez.
static func rumor_line(id: String, memory: Dictionary, times: int = 0) -> String:
	var person := who(id)
	var pairs: Array = person.get("rumor", data()["voices"].get(person.get("voice", ""), []))
	var frames: Array = pairs[0 if _sign(memory["deed"], id) >= 0 else 1]
	var frame: String = frames[(String(memory["deed"]).hash() + int(memory["floor"]) + times) % frames.size()]
	return _cap(frame.replace("{from}", short(memory["from"])).replace("{gist}", gist(memory["deed"], int(memory["slant"]))))


## Respuesta elegida en una decisión. Devuelve lo que contesta, o "" si no vale.
func choose(id: String, prompt_id: String, index: int, tower: TowerState) -> String:
	if prompt_id.begins_with("job:") or prompt_id.begins_with("event:"):
		return TownJobs.choose(self, prompt_id, index, tower)
	if tower.has_flag("asked_" + prompt_id):
		return ""
	for prompt: Dictionary in _prompts(id):
		if prompt["id"] == prompt_id and index >= 0 and index < (prompt["options"] as Array).size():
			var option: Dictionary = prompt["options"][index]
			tower.set_flag("asked_" + prompt_id)
			_apply(tower, id, option)
			return option["reply"]
	return ""


# ---------------------------------------------------------------- lo que se ve

static func _cap(text: String) -> String:
	var at := 0
	while at < text.length() and text[at] in ["¿", "¡", "(", "."]:
		at += 1
	return text.substr(0, at) + text.substr(at, 1).to_upper() + text.substr(at + 1)


static func short(id: String) -> String:
	return String(who(id).get("short", id))


func name_of(id: String, tower: TowerState) -> String:
	if tower.has_flag("sub_" + id):
		return data()["substitutes"][id]["name"]
	return String(who(id).get("name", id))


## Falta del pueblo: aún no ha llegado o se ha ido (si alguien ocupa su sitio, ese sí está).
func is_absent(id: String, tower: TowerState) -> bool:
	if tower.has_flag("sub_" + id):
		return false
	var arrives := String(who(id).get("arrives", ""))
	return tower.has_flag("absent_" + id) or (not arrives.is_empty() and not tower.has_flag(arrives))


func is_closed(shop: String, tower: TowerState) -> bool:
	var info: Dictionary = data()["workshops"].get(shop, {})
	if info.is_empty():
		return false
	var open := String(info.get("open", ""))
	if is_absent(shop, tower):
		return true
	if not open.is_empty() and tower.has_flag(open):
		return false
	return done < int(info.get("floor", 0))


static func closed_line(shop: String) -> String:
	return String(data()["workshops"][shop]["closed"])


## Cuánto te cobra respecto al precio normal: como mucho un 15 % menos por caerle bien (aparte, el encargo de regalo).
func price(id: String, tower: TowerState) -> float:
	var head := mind(id)
	var no_tools := id in TOOL_SHOPS and tower.has_flag("tools_left") and not tower.is_completed(TOOLS_UNTIL_FLOOR)
	var surcharge := 0.25 if tower.has_flag("price_up_" + id) or no_tools else 0.0
	var factor := clampf(1.0 - 0.01 * int(head.opinion[NpcMind.AFFECTION]) + surcharge, 0.85, 1.5)
	if _first_is_cheap(id, tower):
		factor *= TOOLS_FIRST_PRICE
	return snappedf(factor, 0.01)


func _first_is_cheap(id: String, tower: TowerState) -> bool:
	return id in TOOL_SHOPS and tower.has_flag("tools_saved") and not tower.has_flag("tools_gift_used")


## Se ha pagado un encargo en ese taller: el de regalo, si lo había, ya está gastado. true si ha cambiado algo.
func commissioned(id: String, tower: TowerState) -> bool:
	if not _first_is_cheap(id, tower):
		return false
	tower.set_flag("tools_gift_used")
	return true


## Lo que `npc` tiene para darte en mano y aún no te ha dado (data/town_jobs.json > gifts). {} si nada.
func gift(npc: String, tower: TowerState) -> Dictionary:
	if is_absent(npc, tower) or tower.has_flag("sub_" + npc):
		return {}
	for entry: Dictionary in TownJobs.data().get("gifts", []):
		if entry["to"] == npc and not tower.has_flag("gift_" + String(entry["id"])) and matches(entry["when"], npc, tower):
			return entry
	return {}


## El ánimo que se le nota al acercarte: el signo que enseña.
func mood(id: String, tower: TowerState) -> String:
	var head := mind(id)
	if not _pending_prompt(id, tower, {}).is_empty() or not gift(id, tower).is_empty():
		return "!"
	if int(head.opinion[0]) <= -3:
		return "#"
	if int(head.opinion[2]) >= 4:
		return "…!"
	if int(head.opinion[0]) >= 3:
		return "♥"
	if int(head.opinion[1]) >= 3:
		return "★"
	if not head.memories.is_empty() and step - int(head.memories.back()["step"]) <= 1:
		return "?"
	return "♪" if int(head.opinion[0]) > 0 else "…"


## Todo lo que el cliente necesita para dibujar el pueblo.
func view(tower: TowerState) -> Dictionary:
	var out := {"absent": [], "closed": [], "moods": {}, "names": {}, "subs": []}
	for id: String in people():
		if tower.has_flag("sub_" + id):
			out["subs"].append(id)
		if is_absent(id, tower):
			out["absent"].append(id)
			continue
		out["moods"][id] = mood(id, tower)
		out["names"][id] = name_of(id, tower)
	for shop: String in data()["workshops"]:
		if is_closed(shop, tower):
			out["closed"].append(shop)
	out["jobs"] = TownJobs.journal(self, tower)
	out["props"] = TownJobs.props(self) + FloorStory.return_props(tower)
	out["gather"] = TownJobs.gather(self)
	out["spot"] = TownJobs.event_prompt(self)
	out["follow"] = TownJobs.following(self)
	return out


# ---------------------------------------------------------------- lo que pueden preguntar otros

## Lo que piensa de ti el maestro de una clase ("warrior", "rogue", "archer" o "mage"): la única consulta que
## necesitan oficios y clases. No cambia nada. Devuelve:
##   id, name            quién es
##   present             si está en Albor (faltan hasta completar el piso 1)
##   affection, respect  de -20 a 20;  fear de 0 a 20
##   price               multiplicador de lo que te cobra (0.85 a 1.5)
##   trust               "frio" (no enseña de más), "normal" o "confianza" (enseña lo bueno)
static func master_opinion(tower: TowerState, class_id: String) -> Dictionary:
	var town := tower.town
	for id: String in people():
		if who(id).get("teaches_class", "") != class_id:
			continue
		var feelings: Array = town.minds[id].opinion if town.minds.has(id) else [0, 0, 0]
		var trust := "normal"
		if (tower.has_flag("master_bitter") and class_id == town.hero_class) or int(feelings[NpcMind.AFFECTION]) <= -3:
			trust = "frio"
		elif tower.has_flag("secret_" + id) or int(feelings[NpcMind.AFFECTION]) >= 5:  # el mismo umbral que usan los talleres
			trust = "confianza"
		return {"id": id, "name": town.name_of(id, tower), "present": not town.is_absent(id, tower),
			"affection": int(feelings[0]), "respect": int(feelings[1]), "fear": int(feelings[2]),
			"price": town.price(id, tower) if town.minds.has(id) else 1.0, "trust": trust}
	return {}


# ---------------------------------------------------------------- guardado

func to_dict() -> Dictionary:
	var heads := {}
	for id: String in minds:
		heads[id] = (minds[id] as NpcMind).to_dict()
	return {"minds": heads, "class": hero_class, "step": step, "done": done, "day": day, "rested": rested, "jobs": jobs.duplicate(true), "event": event,
		"events_done": events_done.duplicate(), "event_day": event_day, "pending": pending.duplicate(true), "seen": seen.duplicate(),
		"chronicle": chronicle.duplicate(true)}


## Tolerante: un guardado viejo o roto arranca con el pueblo en blanco donde no se entienda.
static func from_dict(saved: Variant) -> TownMind:
	var town := TownMind.new()
	if not (saved is Dictionary):
		return town
	var d: Dictionary = saved
	town.hero_class = str(d.get("class", town.hero_class))
	town.step = NpcMind._num(d.get("step"))
	town.done = NpcMind._num(d.get("done"))
	town.day = NpcMind._num(d.get("day", -1))
	town.rested = NpcMind._num(d.get("rested"))
	town.event_day = NpcMind._num(d.get("event_day", -1))
	town.event = str(d.get("event", ""))
	if TownJobs.event(town.event).is_empty():
		town.event = ""
	if d.get("events_done") is Dictionary:
		for id: Variant in d["events_done"]:
			town.events_done[str(id)] = str(d["events_done"][id])
	if d.get("jobs") is Dictionary:
		for id: Variant in d["jobs"]:
			var saved_job: Variant = d["jobs"][id]
			var entry := TownJobs.job(str(id))
			if entry.is_empty() or not saved_job is Dictionary:
				continue
			var at := str(saved_job.get("at", ""))
			if not at in ["", "offer"] and not entry["stages"].has(at):
				continue
			town.jobs[str(id)] = {"at": at}
			if saved_job.has("wait"):
				town.jobs[str(id)]["wait"] = NpcMind._num(saved_job["wait"])
			if saved_job.has("end"):
				town.jobs[str(id)]["end"] = str(saved_job["end"])
	if d.get("minds") is Dictionary:
		for id: Variant in d["minds"]:
			if people().has(str(id)):
				town.minds[str(id)] = NpcMind.from_dict(d["minds"][id])
				var head: NpcMind = town.minds[str(id)]
				head.memories = head.memories.filter(func(m: Dictionary) -> bool: return data()["deeds"].has(m["deed"]))
	if d.get("pending") is Array:
		for entry: Variant in d["pending"]:
			if entry is Dictionary and data()["deeds"].has(entry.get("deed")) and people().has(entry.get("to")):
				town.pending.append({"to": entry["to"], "deed": entry["deed"], "floor": NpcMind._num(entry.get("floor")), "due": NpcMind._num(entry.get("due"))})
	if d.get("seen") is Dictionary:
		for id: Variant in d["seen"]:
			town.seen[str(id)] = NpcMind._num(d["seen"][id])
	if d.get("chronicle") is Array:
		for entry: Variant in d["chronicle"]:
			if entry is Dictionary and entry.get("text") is String:
				town.chronicle.append({"floor": NpcMind._num(entry.get("floor")), "text": entry["text"]})
	return town


## Errores de data/npc_minds.json (vacío = bien); lo usa la prueba.
static func validate() -> Array[String]:
	var errors: Array[String] = []
	var d := data()
	var whens := ["floor", "before", "flag", "flags", "not", "mem", "aff", "aff_max", "res", "res_max", "fear", "gear", "class", "night", "hurt", "first", "away", "pupil", "days"]
	var check_when := func(when: Dictionary, at: String) -> void:
		for key: String in when:
			if not whens.has(key):
				errors.append("%s: condición desconocida '%s'" % [at, key])
		if when.has("mem") and not d["deeds"].has(when["mem"]):
			errors.append("%s: acto desconocido '%s'" % [at, when["mem"]])
	var check_effect := func(effect: Dictionary, at: String) -> void:
		for key: String in effect:
			if not ["when", "chance", "text", "reply", "flags", "clear", "feel", "deed"].has(key):
				errors.append("%s: clave desconocida '%s'" % [at, key])
		if effect.has("deed") and not d["deeds"].has(effect["deed"]):
			errors.append("%s: acto desconocido '%s'" % [at, effect["deed"]])
	for deed: String in d["deeds"]:
		var info: Dictionary = d["deeds"][deed]
		if (info.get("gist", []) as Array).size() != 3:
			errors.append("%s: hacen falta tres versiones del rumor" % deed)
		for tag: String in info.get("tags", []):
			if not d["tags"].has(tag):
				errors.append("%s: etiqueta desconocida '%s'" % [deed, tag])
		for entry: Variant in info.get("who", []):
			var id: String = entry if entry is String else entry[0]
			if id != "master" and not d["npcs"].has(id):
				errors.append("%s: testigo desconocido %s" % [deed, entry])
	for id: String in d["npcs"]:
		var person: Dictionary = d["npcs"][id]
		if String(person.get("name", "")).is_empty() or String(person.get("short", "")).is_empty() or (person.get("rumor", d["voices"].get(person.get("voice", ""), [])) as Array).size() != 2:
			errors.append("%s: falta name, short o forma de contar" % id)
		for deed: String in person.get("views", {}):
			if not d["deeds"].has(deed):
				errors.append("%s: opina de un acto desconocido '%s'" % [id, deed])
		for trait_name: String in person.get("traits", []):
			if not d["traits"].has(trait_name):
				errors.append("%s: rasgo desconocido '%s'" % [id, trait_name])
		for other: String in person.get("bonds", []):
			if not d["npcs"].has(other):
				errors.append("%s: lazo con desconocido '%s'" % [id, other])
		if not (person.get("lines", []) as Array).any(func(l: Array) -> bool: return (l[0] as Dictionary).is_empty()):
			errors.append("%s: sin frase para cualquier momento" % id)
		for line: Array in person.get("lines", []):
			check_when.call(line[0], id)
			if String(line[1]).is_empty():
				errors.append("%s: frase vacía" % id)
		var pupil: Dictionary = person.get("pupil", {})
		for prompt: Dictionary in person.get("prompts", []) + pupil.get("prompts", []):
			check_when.call(prompt.get("when", {}), prompt["id"])
			var count := (prompt.get("options", []) as Array).size()
			if count < 2 or count > 3:
				errors.append("%s: una decisión lleva 2 o 3 respuestas" % prompt["id"])
			for option: Dictionary in prompt["options"]:
				check_effect.call(option, prompt["id"])
				if String(option.get("text", "")).is_empty() or String(option.get("reply", "")).is_empty():
					errors.append("%s: respuesta sin texto" % prompt["id"])
		for outcomes: Array in person.get("desire", {}).get("steps", []) + pupil.get("steps", []):
			for outcome: Dictionary in outcomes:
				check_when.call(outcome.get("when", {}), id)
				check_effect.call(outcome, id)
	return errors
