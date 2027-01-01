extends RefCounted
## Lo que hacen en el mundo los pasos de un piso hecho a mano (net/floor_acts.gd lleva la cuenta; net/floor_server.gd
## tiene el mundo, los objetos y el guardado). Tipos: talk, collect (con guard y quiet), search, sequence, reach, defend,
## boss, choice y escort. Aquí están también los grupos que entran tarde, los acompañantes y la alarma.
## Todo determinista: sin reloj ni azar propio.

const TILE := 32.0
## El jefe con frases propias y que se ablanda tras cada derrota.
const CAPTAIN := &"crow_captain"
## Acompañantes: paso (px/s), distancia a la que se paran tras el héroe, hueco entre ellos, y a partir de cuánta se
## ponen a su lado (se han atascado o los ha dejado atrás).
const FOLLOW_SPEED := 240.0
const FOLLOW_GAP := 56.0
const FOLLOW_SPACING := 26.0
const FOLLOW_LOST := 480.0
## Se agachan si alguien pelea así de cerca (px).
const CROUCH_RANGE := 260.0
## Distancia (px) a la que se unen a ti.
const JOIN_RANGE := 96.0

var followers: Array = []   # {who, step, at, trail, crouch}
var joined := {}            # id de escolta -> true (ya van contigo)
var alarmed := {}           # id de paso -> true (saltó su alarma)
var fell_at := Vector2.INF  # dónde cayó el jefe
var wave := -1              # oleada del puente en curso (-1: sin empezar)
var wave_foes: Array = []
var keys := {}              # uid de enemigo -> "grupo:i" (los que se recuerdan al guardar)
var dead := {}              # "grupo:i" -> true, leídos de la partida
var base_health := {}       # uid del capitán -> vida entera
var dueling := false        # se estaba peleando con él (mientras el héroe vivía)
var choice_step := ""       # paso de la pregunta que está en pantalla

var _server: WeakRef        # el servidor nos tiene a nosotros: referencia débil para no hacer un ciclo
var _groups: Array = []     # todos los grupos de la misión
var _specs := {}            # id de grupo -> ficha
var _spawned := {}          # id de grupo -> true
var _started := {}          # id de paso -> true (ya activado en esta sesión)
var _sprung := {}           # "paso:n" -> true (emboscada ya saltada)
var _said := {}

var s: Object:
	get:
		return _server.get_ref()


func _init(server: Object, groups: Array) -> void:
	_server = weakref(server)
	_groups = groups
	for group: Dictionary in groups:
		_specs[String(group["id"])] = group


func _all_steps() -> Array:
	var out: Array = []
	for act: Dictionary in s.acts.acts:
		out.append_array(act["steps"])
	for side: Dictionary in s.acts.sides:
		out.append_array(side["steps"])
	return out


func step_of(id: String) -> Dictionary:
	for step: Dictionary in _all_steps():
		if step["id"] == id:
			return step
	return {}


static func placement(grid: TileGrid, center: Vector2, i: int, count: int) -> Vector2:
	var offset := Vector2.from_angle(TAU * i / count + 0.7) * (34.0 if count > 1 else 0.0)
	return center + offset if grid.is_walkable_point(center + offset) else center


static func kinds_of(group: Dictionary) -> Array:
	return (group["kinds"] as Array).filter(func(k: String) -> bool: return EnemyCatalog.has_enemy(StringName(k)))


static func kill(enemy: EnemySim) -> void:
	enemy.alive = false
	enemy.health = 0.0
	enemy.state = EnemySim.State.DEAD
	enemy.state_time = 100.0


# ── Grupos ───────────────────────────────────────────────────────────────

## Los que ya están al cargar el mapa: se les pone su clave y sus rasgos (en el mismo orden que en el layout).
func adopt_initial() -> void:
	var uid := 0
	for group: Dictionary in _groups:
		if group.has("spawn_on"):
			continue
		var id := String(group["id"])
		_spawned[id] = true
		for i in kinds_of(group).size():
			_register(uid, "%s:%d" % [id, i], group)
			uid += 1


func _register(uid: int, key: String, group: Dictionary) -> void:
	var enemy: EnemySim = s.world.enemies[uid]
	keys[uid] = key
	if group.has("watch"):
		var watch: Dictionary = group["watch"]
		var to: Vector2 = s._cell(s.layout.grid, watch["to"])
		enemy.watch = {"notice": float(watch.get("notice", 1.0)), "to": to}
		if enemy.position != to:
			enemy.facing = (to - enemy.position).normalized()
	enemy.calm = _calm_now(group)
	if enemy.def_id == CAPTAIN:
		base_health[uid] = enemy.max_health
		_ease_one(uid)
	if dead.has(key):
		kill(enemy)


func spawn_group(group: Dictionary, attacking := false) -> void:
	var id := String(group["id"])
	if _spawned.has(id):
		return
	_spawned[id] = true
	_specs[id] = group
	var kinds := kinds_of(group)
	var center: Vector2 = s._cell(s.layout.grid, group["at"])
	for i in kinds.size():
		var enemy := _add_enemy(kinds[i], placement(s.layout.grid, center, i, kinds.size()), id)
		_register(s.world.enemies.size() - 1, "%s:%d" % [id, i], group)
		if attacking and enemy.alive:
			enemy._aggro(false)


func _add_enemy(kind: String, at: Vector2, group: String) -> EnemySim:
	var enemy: EnemySim = s.world.spawn_from_spec({"id": StringName(kind), "position": at, "group": group,
			"boost": [float(s.data.get("enemy_health", 1.0)), float(s.data.get("enemy_damage", 1.0))]}, 1.0)
	s._watch_enemies(s._known)
	return enemy


## Grupos que entran con un paso ("spawns" del paso o de su alarma): ya atacando.
func _spawn_extra(prefix: String, list: Array) -> void:
	for n in list.size():
		var spec: Dictionary = list[n]
		spawn_group({"id": "%s:%d" % [prefix, n], "at": spec["at"], "kinds": spec["kinds"]}, true)


## `wrong_spawns` de una búsqueda: entran alrededor del sitio malo, a 3-5 casillas. No se guardan: si sales, no vuelven.
func _ambush_around(at: Vector2, kinds: Array, turn: int) -> void:
	var known := kinds_of({"kinds": kinds})
	var grid: TileGrid = s.layout.grid
	for i in known.size():
		var spot := at
		for attempt in 24:
			var angle := TAU * i / known.size() + 0.9 * turn + TAU * attempt / 8.0
			var point := at + Vector2.from_angle(angle) * (TILE * (3 + (i + int(attempt / 8.0)) % 3))
			if grid.is_walkable_point(point) and grid.push_out(point, 16.0).distance_to(point) < 0.5:
				spot = point
				break
		_add_enemy(known[i], s.world.resolve_position(spot, 16.0), "mal_sitio")._aggro(false)


func _calm_now(group: Dictionary) -> bool:
	var calm: Variant = group.get("calm", false)
	if calm is Dictionary:
		return s.acts.flags.has(String((calm as Dictionary).get("flag", "")))
	return bool(calm)


func refresh_calm() -> void:
	for enemy: EnemySim in s.world.enemies:
		var group: Dictionary = _specs.get(enemy.group, {})
		if group.has("calm"):
			enemy.calm = _calm_now(group) and not enemy.provoked


## Claves de los caídos: los de ahora y los guardados de grupos que aún no han vuelto a salir.
func dead_keys() -> Array:
	var out := dead.duplicate()
	for uid: int in keys:
		if not s.world.enemies[uid].alive:
			out[keys[uid]] = true
	return out.keys()


## Tras leer la partida: lo caído y los grupos de los pasos ya pasados.
func loaded() -> void:
	for uid: int in keys:
		if dead.has(keys[uid]):
			kill(s.world.enemies[uid])
	for step: Dictionary in _all_steps():
		if s.acts.done.has(step["id"]) and not s.acts.skipped.has(step["id"]):
			for group: Dictionary in _groups:
				if String(group.get("spawn_on", "")) == step["id"]:
					spawn_group(group)


# ── Avance ───────────────────────────────────────────────────────────────

## Cierra lo terminado y activa lo que empieza. Se llama al principio y al final de cada tick.
func sync() -> void:
	if _settle():
		s.save_progress()
	for step: Dictionary in s.acts.every_active():
		if not _started.has(step["id"]):
			_start(step)
	refresh_calm()


func _settle() -> bool:
	var closed: Dictionary = s.acts.settle()
	for i in int(closed["acts"]):
		s.world.player.grant_floor_xp(s.floor_number, 1.0 / s.acts.acts.size())
		s._events.append({"t": "notice", "text": s.acts.text("notices", "act_done")})
	for side: Dictionary in closed["sides"]:
		if side.has("deed"):
			_deeds([{"deed": side["deed"], "tags": side.get("tags", [])}])
		if side["id"] == "secret":
			s._events.append({"t": "notice", "text": s.acts.text("notices", "secret_found")})
	return int(closed["acts"]) > 0 or not (closed["sides"] as Array).is_empty()


func _start(step: Dictionary) -> void:
	var id: String = step["id"]
	_started[id] = true
	for group: Dictionary in _groups:
		if String(group.get("spawn_on", "")) == id:
			spawn_group(group)
	_spawn_extra("s:" + id, step.get("spawns", []))
	if alarmed.has(id):
		_spawn_extra("q:" + id, (step.get("quiet", {}) as Dictionary).get("spawns", []))
	s._say(String(step.get("dialog_start", "")))
	if step["type"] == "escort" and _of_step(id).is_empty():
		_make_followers(step, s._cell(s.layout.grid, step["from"]))
		if joined.has(id):
			_gather(id)  # a medias: se vuelven a reunir contigo (en la hoguera)


## Da un paso por hecho, con todo lo que trae. `save` = false si quien llama guarda después.
func finish(step: Dictionary, save := true) -> void:
	if s.acts.done.has(step["id"]):
		return
	s.acts.complete(step["id"])
	if step.has("flag"):
		s.acts.flags[String(step["flag"])] = true
	_deeds(step.get("deeds", []))
	_reward(step)
	if step.has("xp") and not s.repeat:
		s.world.player.grant_floor_xp(s.floor_number, float(step["xp"]))
	if bool(step.get("mends", step["type"] == "defend")):
		s._mend()
		s._events.append({"t": "bridge"})
	if step["type"] == "escort":
		_part(step)
	_settle()
	if save:
		s.save_progress()


## Al acabar una escolta los acompañantes se van, salvo que lo siguiente sea otra con los mismos: siguen sin saltos.
func _part(step: Dictionary) -> void:
	var next := _next_step(step["id"])
	var same: bool = next.get("type", "") == "escort" and (next["who"] as Array).size() == (step["who"] as Array).size() \
			and (next["who"] as Array).all(func(w: String) -> bool: return w in step["who"])
	if not same:
		followers = followers.filter(func(f: Dictionary) -> bool: return f["step"] != step["id"])
		return
	joined[next["id"]] = true
	for follower: Dictionary in _of_step(step["id"]):
		follower["step"] = next["id"]


func _next_step(id: String) -> Dictionary:
	var past := false
	for act: Dictionary in s.acts.acts:
		for step: Dictionary in act["steps"]:
			if step["id"] == id:
				past = true
			elif past and not s.acts.done.has(step["id"]) and s.acts._allowed(step):
				return step
	return {}


## Premio de un paso, un objeto o un extra. Al repetir el piso no hay premios.
func _reward(spec: Dictionary) -> void:
	var reward: Dictionary = spec.get("reward", {})
	if s.repeat:
		return
	var materials: Dictionary = reward.get("materials", {})
	for id: String in materials:
		s.world.player.add_material(id, int(materials[id]))
	s.world.player.add_gold(int(reward.get("gold", 0)))


## Los actos de la memoria: se anotan para la próxima escritura, una sola vez por piso.
func _deeds(list: Variant) -> void:
	var floor_number: int = s.floor_number
	for raw: Variant in (list if list is Array else [list]):
		var entry: Dictionary = raw if raw is Dictionary else {"deed": raw}
		var id := String(entry.get("deed", ""))
		if id.is_empty():
			continue
		if id in ["spared_captain", "delivered_captain"]:
			s.deed = id
		var tags: Array = entry.get("tags", [])
		s._pending.append(func(tower: TowerState) -> void:
			if not tower.memory.deeds.any(func(d: Dictionary) -> bool: return d["id"] == id and int(d["floor"]) == floor_number):
				tower.memory.record(id, floor_number, tags))


# ── Usar objetos ─────────────────────────────────────────────────────────

func items_of(id: String) -> Array:
	return s._objects.filter(func(o: Dictionary) -> bool: return o.get("step", "") == id)


## Los ya usados de un paso.
func _used(id: String) -> int:
	return items_of(id).filter(func(o: Dictionary) -> bool: return s._is_done(o)).size()


## ¿Queda alguien a quien vencer antes? (`guard`, y los de `quiet` cuando ya ha saltado la alarma)
func guarded(step: Dictionary) -> bool:
	return not blockers(step).is_empty()


func blockers(step: Dictionary) -> Array:
	var groups: Array = step.get("guard", [])
	if alarmed.has(step.get("id", "")):
		groups = groups + (step["quiet"] as Dictionary)["groups"]
	return s.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive and e.group in groups)


## El héroe ha terminado de usar un objeto de un paso o un extra.
func use(object: Dictionary, used: Interactable) -> void:
	if object.has("extra"):
		_item(object)
		s.save_progress()
		return
	var step := step_of(object["step"])
	match String(step["type"]):
		"choice":
			used.done = false
			_ask(step)
		"talk":
			used.done = false
			if s.acts.done.has(step["id"]):
				s._say(String(step.get("again", "")))
				return
			s._say(String(step.get("dialog", "")))
			finish(step)
		"search":
			_item(object)
			if bool(object["spec"].get("good", false)):
				s._say(String(step.get("dialog", "")))
				finish(step)
				return
			var fails := _used(step["id"])
			s._say(String((step.get("dialog_wrong", {}) as Dictionary).get(str(fails), "")))
			if fails == 2:
				s._say(String(step.get("dialog_hint", "")))
			_ambush_around(object["pos"], step.get("wrong_spawns", []), fails)
			s.save_progress()
		"sequence":
			_item(object)
			var order := order_of(step)
			var pressed := _used(step["id"])
			if pressed > order.size() or String(object["spec"].get("id", "")) != String(order[pressed - 1]):
				for other: Dictionary in items_of(step["id"]):
					other["use"].done = false  # otra vez desde el principio
				s._say(String(step.get("dialog_wrong", "")))
			elif pressed == order.size():
				s._say(String(step.get("dialog", "")))
				finish(step)
		_:
			_item(object)
			if step.has("quiet") and not alarmed.has(step["id"]):
				var needs := String((step["quiet"] as Dictionary).get("needs", ""))
				if not needs.is_empty() and not s.acts.flags.has(needs):
					_alarm(step)
			if _used(step["id"]) == items_of(step["id"]).size():
				if step.has("alerted") and s.acts.done.has(String(step["alerted"]["after"])):
					s._say(String(step["alerted"]["dialog"]))  # el otro campamento cayó antes: aquí ya esperaban
				s._say(String(step.get("dialog", "")))
				finish(step)


## La nota, la marca y el premio de un objeto.
func _item(object: Dictionary) -> void:
	var spec: Dictionary = object["spec"]
	var clue: Dictionary = s.acts.entry("clues", String(spec.get("clue", "")))
	if not String(clue.get("text", "")).is_empty():
		s._events.append({"t": "note", "title": clue.get("name", ""), "text": clue["text"]})
	if spec.has("flag"):
		s.acts.flags[String(spec["flag"])] = true
	_reward(spec)


## El orden de una secuencia: el que trae la secreta ya resuelto, o el del propio paso.
func order_of(step: Dictionary) -> Array:
	if step.get("order") is Array:
		return step["order"]
	for side: Dictionary in s.acts.sides:
		if side["id"] == "secret" and side.get("order") is Array:
			return side["order"]
	return items_of(step["id"]).map(func(o: Dictionary) -> String: return String(o["spec"].get("id", "")))


func _ask(step: Dictionary) -> void:
	s.choosing = true
	choice_step = step["id"]
	var choice: Dictionary = s.acts.entry("choices", String(step["choice"]))
	var options: Array = (step["outcomes"] as Dictionary).keys().map(func(key: String) -> String:
		return String((choice.get(key, {}) as Dictionary).get("label", key)))
	s._events.append({"t": "choice", "prompt": String(choice.get("prompt", "")), "options": options})


func decide(option: int) -> void:
	var step := step_of(choice_step)
	if step.is_empty() or not s.acts.is_active(choice_step) or option < 0 or option >= (step["outcomes"] as Dictionary).size():
		return
	s.choosing = false
	var key: String = (step["outcomes"] as Dictionary).keys()[option]
	var outcome: Dictionary = step["outcomes"][key]
	_deeds(outcome.get("deeds", []))
	if outcome.has("deed"):
		_deeds(outcome)
	if outcome.has("flag"):
		s.acts.flags[String(outcome["flag"])] = true
	var reply := String((s.acts.entry("choices", String(step["choice"])).get(key, {}) as Dictionary).get("reply", ""))
	if not reply.is_empty():
		s._events.append({"t": "dialog", "lines": [[s.acts.text("who", String(step.get("who", "captain"))), reply]]})
	if not s.classic:  # en clasico, `dialog` de la pregunta se dice al caer el capitán
		s._say(String(step.get("dialog", "")))
	finish(step)


# ── Cada tick ────────────────────────────────────────────────────────────

func run(delta: float) -> void:
	_captain_talks()
	for step: Dictionary in s.acts.every_active():
		match String(step["type"]):
			"defend":
				_defend(step)
			"boss":
				_boss(step)
			"escort":
				_escort(step)
			"collect":
				_listen(step)
	_follow(delta)


func reach() -> void:
	var player: PlayerSim = s.world.player
	for step: Dictionary in s.acts.every_active():
		if step["type"] == "reach" and player.alive and not guarded(step) \
				and player.position.distance_to(s._cell(s.layout.grid, step["at"])) <= float(step.get("radius", 4)) * TILE:
			s._say(String(step.get("dialog", "")))
			if step.get("complete", false):
				finish(step, false)
				s._complete_floor()  # escribe el paso, el piso completado y la partida de una vez
			else:
				finish(step)


## Sigilo: mientras nadie de esos grupos te ataque, se coge sin vencerlos.
func _listen(step: Dictionary) -> void:
	if not step.has("quiet") or alarmed.has(step["id"]):
		return
	var groups: Array = step["quiet"]["groups"]
	if s.world.enemies.any(func(e: EnemySim) -> bool: return e.alive and e.group in groups and e.state != EnemySim.State.IDLE):
		_alarm(step)


func _alarm(step: Dictionary) -> void:
	alarmed[step["id"]] = true
	s.acts.flags["alarm"] = true
	var quiet: Dictionary = step["quiet"]
	s._say(String(quiet.get("dialog_alarm", "")))
	_spawn_extra("q:" + String(step["id"]), quiet.get("spawns", []))
	s.save_progress()


## El capitán habla al empezar la pelea y a media vida (una vez cada cosa).
func _captain_talks() -> void:
	if s.finished():
		return
	var captains: Array = base_health.keys().map(func(uid: int) -> EnemySim: return s.world.enemies[uid])
	if s.world.player.alive:
		dueling = captains.any(func(e: EnemySim) -> bool: return e.alive and e.state != EnemySim.State.IDLE)
	for enemy: EnemySim in captains:
		if not enemy.alive:
			continue
		if enemy.state != EnemySim.State.IDLE and not _said.has("captain_intro"):
			_said["captain_intro"] = true
			s._say("captain_intro")
		elif enemy.health < enemy.max_health * 0.5 and not _said.has("captain_half"):
			_said["captain_half"] = true
			s._say("captain_half")


func _boss(step: Dictionary) -> void:
	var leader := StringName(step.get("leader", CAPTAIN))
	var leaders: Array = s.world.enemies.filter(func(e: EnemySim) -> bool: return e.def_id == leader and e.group == String(step["group"]))
	if leaders.is_empty() or leaders.any(func(e: EnemySim) -> bool: return e.alive):
		return
	for enemy: EnemySim in s.world.enemies:  # caído el jefe, los suyos no siguen
		if enemy.alive and (enemy.summoned or enemy.group == String(step["group"])):
			enemy.alive = false
			enemy.state = EnemySim.State.DEAD
			enemy.died.emit()
	s.world.projectiles.clear()
	s.world.zones.clear()
	fell_at = s.world.resolve_position(leaders[0].position, 16.0)
	place_fallen()
	if String(step.get("dialog", "")) != "captain_intro":  # en clasico es la frase del principio, ya dicha
		s._say(String(step.get("dialog", "")))
	finish(step)
	if s.classic:
		for other: Dictionary in s.acts.active():
			s._say(String(other.get("dialog", "")))


## Las preguntas sin sitio propio van donde cayó el jefe.
func place_fallen() -> void:
	if fell_at == Vector2.INF:
		return
	for object: Dictionary in s._objects:
		if object.get("fallen", false):
			s._move_object(object, fell_at)


## Red de seguridad: tras cada derrota, el capitán vuelve con menos vida (hasta la mitad como mucho).
func ease() -> void:
	for uid: int in base_health:
		_ease_one(uid)


func _ease_one(uid: int) -> void:
	var spec: Dictionary = s.data.get("captain_mercy", {})
	var share := maxf(float(spec.get("min", 1.0)), 1.0 - float(spec.get("per_defeat", 0.0)) * s.captain_defeats)
	var enemy: EnemySim = s.world.enemies[uid]
	if enemy.alive:
		enemy.max_health = float(base_health[uid]) * share
		enemy.health = enemy.max_health


## Versión sencilla: al llegar al puente entran las oleadas de una en una; vencida la última, está arreglado.
func _defend(step: Dictionary) -> void:
	var world: CombatWorld = s.world
	if not world.player.alive:
		return
	if wave < 0 and world.player.position.distance_to(s._cell(s.layout.grid, step["at"])) > 6.0 * TILE:
		return
	var left := wave_foes.filter(func(e: EnemySim) -> bool: return e.alive)
	for enemy: EnemySim in left:
		if enemy.state == EnemySim.State.IDLE:
			enemy._aggro(false)  # el asalto no se vuelve a casa: si alguno pierde de vista, regresa a por ti
	if not left.is_empty():
		return
	var waves: Array = step["waves"]
	if wave + 1 >= waves.size():
		wave_foes = []
		s._say(String(step.get("dialog", "")))
		finish(step)
		wave = -1
		return
	wave += 1
	wave_foes = []
	var spots: Array = step["spawn"]
	var kinds: Array = waves[wave]
	for i in kinds.size():
		var enemy := world.add_enemy(StringName(kinds[i]), world.resolve_position(s._cell(s.layout.grid, spots[i % spots.size()]), 16.0))
		enemy.group = "oleada"
		enemy._aggro(false)
		wave_foes.append(enemy)
	s._events.append({"t": "notice", "text": s.acts.text("notices", "ambush" if wave == 0 else "wave")})


# ── Acompañantes ─────────────────────────────────────────────────────────

func _make_followers(step: Dictionary, at: Vector2) -> void:
	var who: Array = step["who"]
	followers = followers.filter(func(f: Dictionary) -> bool: return not f["who"] in who)
	for i in who.size():
		var spot: Vector2 = s.world.resolve_position(at + Vector2.from_angle(TAU * i / who.size()) * 24.0, 12.0)
		followers.append({"who": who[i], "step": step["id"], "at": spot, "trail": [], "crouch": false})


func _of_step(id: String) -> Array:
	return followers.filter(func(f: Dictionary) -> bool: return f["step"] == id)


## Los pone junto al héroe.
func _gather(id: String) -> void:
	var list := _of_step(id)
	for i in list.size():
		_warp(list[i], i)


func _warp(follower: Dictionary, i: int) -> void:
	var me: Vector2 = s.world.player.position
	follower["at"] = s.world.resolve_position(me + Vector2.from_angle(TAU * i / 5.0 + 0.5) * 30.0, 12.0)
	follower["trail"] = []


func _escort(step: Dictionary) -> void:
	var player: PlayerSim = s.world.player
	var id: String = step["id"]
	var list := _of_step(id)
	if not player.alive or list.is_empty():
		return
	if not joined.has(id):
		if list.any(func(f: Dictionary) -> bool: return (f["at"] as Vector2).distance_to(player.position) <= JOIN_RANGE):
			joined[id] = true
			s.save_progress()
		return
	var ambushes: Array = step.get("ambushes", [])
	for n in ambushes.size():
		var ambush: Dictionary = ambushes[n]
		var key := "%s:%d" % [id, n]
		if not _sprung.has(key) and player.position.distance_to(s._cell(s.layout.grid, ambush["at"])) <= float(ambush.get("radius", 5)) * TILE:
			_sprung[key] = true
			_spawned.erase("a:" + key)
			spawn_group({"id": "a:" + key, "at": ambush["at"], "kinds": ambush["kinds"]}, true)
	var to: Vector2 = s._cell(s.layout.grid, step["to"])
	var radius := float(step.get("radius", 4)) * TILE
	if player.position.distance_to(to) > radius or guarded(step) \
			or list.any(func(f: Dictionary) -> bool: return (f["at"] as Vector2).distance_to(to) > radius) \
			or s.world.enemies.any(func(e: EnemySim) -> bool: return e.alive and e.state != EnemySim.State.IDLE and e.position.distance_to(player.position) < FOLLOW_LOST):
		return
	s._say(String(step.get("dialog", "")))
	finish(step)


## Siguen el rastro del héroe, en fila. No chocan con nada ni mueren.
func _follow(delta: float) -> void:
	var player: PlayerSim = s.world.player
	var place := {}
	for follower: Dictionary in followers:
		var id: String = follower["step"]
		var i := int(place.get(id, 0))
		place[id] = i + 1
		if not joined.has(id) or not s.acts.is_active(id):
			follower["crouch"] = false
			continue
		var at: Vector2 = follower["at"]
		var trail: Array = follower["trail"]
		if player.alive and (trail.is_empty() or (trail.back() as Vector2).distance_to(player.position) > 12.0):
			for j in trail.size():  # si el héroe vuelve sobre sus pasos, el bucle sobra
				if (trail[j] as Vector2).distance_to(player.position) < 16.0:
					trail.resize(j)
					break
			trail.append(player.position)
		follower["crouch"] = s.world.enemies.any(func(e: EnemySim) -> bool: return e.alive and e.state != EnemySim.State.IDLE and e.position.distance_to(at) < CROUCH_RANGE)
		if follower["crouch"] or not player.alive:
			continue
		var step := step_of(id)
		var to: Vector2 = s._cell(s.layout.grid, step["to"])
		var arriving := player.position.distance_to(to) <= float(step.get("radius", 4)) * TILE
		if at.distance_to(player.position) > FOLLOW_LOST and not arriving:
			_warp(follower, i)
			continue
		var left := FOLLOW_SPEED * delta
		if arriving:
			trail.clear()
			at = at.move_toward(to + Vector2.from_angle(TAU * i / 5.0) * 20.0, left)
		elif at.distance_to(player.position) > FOLLOW_GAP + FOLLOW_SPACING * i:
			while left > 0.0 and not trail.is_empty():
				var next: Vector2 = trail[0]
				var moved := minf(left, at.distance_to(next))
				at = at.move_toward(next, moved)
				left -= moved
				if at.is_equal_approx(next):
					trail.pop_front()
		follower["at"] = at


func follower_views() -> Array:
	var out: Array = []
	for follower: Dictionary in followers:
		var at: Vector2 = follower["at"]
		out.append({"who": follower["who"], "pos": [at.x, at.y], "crouch": follower["crouch"]})
	return out


func is_follower(who: String) -> bool:
	return followers.any(func(f: Dictionary) -> bool: return f["who"] == who)


# ── Muerte ───────────────────────────────────────────────────────────────

## Antes de levantarse: las oleadas y las emboscadas se van (volverán a entrar).
func on_death() -> void:
	wave = -1
	for enemy: EnemySim in wave_foes:
		enemy.alive = false
		enemy.state = EnemySim.State.DEAD
	wave_foes = []
	for uid: int in keys.keys():
		var enemy: EnemySim = s.world.enemies[uid]
		if enemy.alive and enemy.group.begins_with("a:"):
			enemy.alive = false
			enemy.state = EnemySim.State.DEAD
			keys.erase(uid)  # no cuentan como caídos
			_sprung.erase(enemy.group.substr(2))


func after_respawn() -> void:
	for id: String in joined:
		if s.acts.is_active(id):
			_gather(id)
	refresh_calm()


# ── Objetivo ─────────────────────────────────────────────────────────────

## El punto al que hay que ir ahora, o Vector2.INF. Solo para los bots: el cliente no lo recibe.
func target() -> Vector2:
	var steps: Array = s.acts.active()
	var from: Vector2 = s.world.player.position
	var points: Array = []
	var enemies: Array = []
	for step: Dictionary in steps:
		var own: Array = items_of(step["id"]).filter(func(o: Dictionary) -> bool: return step["type"] == "talk" or not s._is_done(o))
		if step["type"] == "sequence":
			var order := order_of(step)
			var pressed := _used(step["id"])
			own = own.filter(func(o: Dictionary) -> bool: return pressed < order.size() and String(o["spec"].get("id", "")) == String(order[pressed]))
		var spots: Array = own.map(func(o: Dictionary) -> Vector2: return o["pos"])
		if step["type"] == "escort":
			spots = [s._cell(s.layout.grid, step["to"])] if joined.has(step["id"]) else _of_step(step["id"]).map(func(f: Dictionary) -> Vector2: return f["at"])
		elif spots.is_empty() and step.has("at"):
			spots = [s._cell(s.layout.grid, step["at"])]
		points.append_array(spots)
		match String(step["type"]):
			"defend":
				enemies = enemies + wave_foes.filter(func(e: EnemySim) -> bool: return e.alive)
			"boss":
				enemies = enemies + s.world.enemies.filter(func(e: EnemySim) -> bool:
					return e.alive and e.group == String(step["group"]) and e.def_id == StringName(step.get("leader", CAPTAIN)))
			_:
				enemies = enemies + blockers(step)
	var at := _nearest(points, from)
	# Si hay alguien a quien vencer antes, primero él.
	if not enemies.is_empty() and (steps.size() == 1 or at == Vector2.INF or at.distance_to(from) < 400.0):
		return _nearest(enemies.map(func(e: EnemySim) -> Vector2: return e.position), from)
	return at


## La brújula: el objeto más cercano del paso en curso (nunca en una búsqueda, ni los que la confunden).
func compass() -> Vector2:
	var points: Array = []
	for step: Dictionary in s.acts.active():
		if step["type"] == "search":
			continue
		for object: Dictionary in items_of(step["id"]):
			if not s._is_done(object) and not object["spec"].get("compass_skip", false):
				points.append(object["pos"])
	return _nearest(points, s.world.player.position)


static func _nearest(points: Array, from: Vector2) -> Vector2:
	var best := Vector2.INF
	for point: Vector2 in points:
		if best == Vector2.INF or point.distance_squared_to(from) < best.distance_squared_to(from):
			best = point
	return best
