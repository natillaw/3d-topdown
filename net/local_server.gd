class_name LocalServer
extends RefCounted
## Servidor autoritativo dentro del mismo proceso. El cliente solo envía entradas (Dictionary) y
## recibe estado (Dictionary): para jugar en red basta con transportar esos dos diccionarios.

const ARENA := Rect2(0, 0, 960, 960)
## Cobertura simétrica: para cuerpos y proyectiles. Columnas (centro) y muros bajos [de, a], en px.
const COLUMNS := [Vector2(250, 250), Vector2(710, 250), Vector2(250, 790), Vector2(710, 790)]
const COLUMN_RADIUS := 22.0
const WALLS := [[Vector2(130, 480), Vector2(250, 480)], [Vector2(710, 480), Vector2(830, 480)]]
const WALL_RADIUS := 12.0
const SPAWN := Vector2(480, 700)
const ENEMY_SPAWN := Vector2(480, 330)
const RESPAWN_SECONDS := 3.0
## El espadachín de la arena persigue más deprisa que en el pixel art: el jugador corre a 5 m/s.
const ARENA_FOE_SPEED := 130.0
## El espadachín de práctica: aguanta y pega bastante más que el de la torre.
const ARENA_FOE_HEALTH := 9.0
const ARENA_FOE_DAMAGE := 5.2

## Sitio del muñeco de práctica.
const DUMMY_SPAWN := Vector2(480, 520)

const DUEL_SPAWNS := [Vector2(300, 650), Vector2(660, 650)]

var world: CombatWorld
var pvp := false
var players: Array[PlayerSim] = []
var score := [0, 0]
var _events: Array = []
var _dead_for := 0.0
var _practice := "bandit"
var _kits: Array = [{}, {}]
var _committed := [false, false]  # ya ha atacado en esta ronda: el kit no se cambia hasta la siguiente


## `arena` = false: solo el mundo y el jugador, para servidores que cargan su propio escenario (net/floor_server.gd).
func _init(seed_value := 1337, duel := false, arena := true) -> void:
	pvp = duel
	world = CombatWorld.new(seed_value)
	var player := world.player
	player.safe_zone = false
	players = [player]
	if not arena:
		_watch(player, 0)
		return
	world.setup_arena(ARENA, cover())
	if pvp:
		player.enter_rules("pvp")  # nivel fijo y sin equipo: decide la habilidad
		player.choose_kit({})
		player.reset(DUEL_SPAWNS[0])
		_watch(player, 0)
		return
	player.set_level(10)
	player.choose_kit({})
	player.reset(SPAWN)
	_watch(player, 0)
	_place_bandit()


## Los obstáculos de la arena. Un muro es una fila de círculos juntos: se resbala por él sin tropezar.
static func cover() -> Array:
	var out: Array = []
	for at: Vector2 in COLUMNS:
		out.append({"position": at, "radius": COLUMN_RADIUS})
	for wall: Array in WALLS:
		var steps := ceili((wall[0] as Vector2).distance_to(wall[1]) / WALL_RADIUS)
		for i in steps + 1:
			out.append({"position": (wall[0] as Vector2).lerp(wall[1], float(i) / steps), "radius": WALL_RADIUS})
	return out


func _place_bandit() -> void:
	var player := world.player
	var enemy := world.add_enemy(&"bandit_swordsman", ENEMY_SPAWN, 1.0)
	# En la arena el enemigo te ve desde cualquier punto.
	enemy.data = enemy.data.duplicate(true)
	enemy.data["ai"]["aggro_range"] = 2000.0
	enemy.data["stats"]["speed"] = ARENA_FOE_SPEED
	enemy.data["stats"]["damage"] = float(enemy.data["stats"]["damage"]) * ARENA_FOE_DAMAGE
	enemy.max_health *= ARENA_FOE_HEALTH
	enemy.health = enemy.max_health
	enemy.deflected.connect(func(at: Vector2, from: Vector2) -> void:
		_events.append({"t": "deflect", "at": [at.x, at.y], "from": [from.x, from.y]}))
	enemy.died.connect(func() -> void:
		_events.append({"t": "enemy_died", "from": [player.position.x, player.position.y]}))


## Cambia de rival de práctica: el muñeco (no muere ni pega) o el bandido.
func set_practice(kind: String) -> void:
	if pvp or kind == _practice or kind not in ["dummy", "bandit"]:
		return
	_practice = kind
	world.enemies.clear()
	world.dummies.clear()
	world.player.reset(SPAWN)
	if kind == "bandit":
		_place_bandit()
	else:
		var dummy := world.add_dummy(DUMMY_SPAWN, false)
		dummy.undying = true
		dummy.facing = Vector2.DOWN  # hacia donde aparece el jugador


## Nivel con el que se juega cualquier clase en la arena.
const ARENA_LEVEL := 10


## Una clase se puede jugar cuando tiene sus animaciones y sus variantes.
static func class_ready(id: String) -> bool:
	return ClassCatalog.has_class(id) and FileAccess.file_exists(WarriorAnims.META % id) and not (ClassCatalog.class_def(id).get("variants", {}) as Dictionary).is_empty()


## Cambia de clase con las mismas reglas que el kit: en reposo y, en un duelo, antes de haber atacado o recibido.
func _set_class(who: int, id: String) -> void:
	var player := players[who]
	if id == player.class_id or not class_ready(id) or player.state != PlayerSim.AttackState.IDLE or player.dodging:
		return
	if pvp and (_committed[who] or player.health < player.max_health or player.helpless()):
		return
	var safe := player.safe_zone
	player.safe_zone = true
	player.progress[id] = {"level": ARENA_LEVEL, "xp": 0, "equipment": {}}
	player.switch_class(id)
	player.safe_zone = safe
	_kits[who] = {}
	player.choose_kit({})


## Aplica la clase y el kit pedidos si cambian. En un duelo solo hasta el primer golpe de la ronda.
func _set_kit(who: int, kit: Dictionary, class_id := "") -> void:
	_set_class(who, class_id)
	if kit.is_empty() or kit == _kits[who] or players[who].state != PlayerSim.AttackState.IDLE or (pvp and _committed[who]):
		return
	_kits[who] = kit.duplicate()
	players[who].choose_kit(kit)


## Entra el segundo jugador del duelo.
func join_rival() -> void:
	if players.size() > 1:
		return
	var rival := world.add_opponent("warrior", DUEL_SPAWNS[1])
	players.append(rival)
	rival.choose_kit({})
	_kits[1] = {}
	_watch(rival, 1)
	score = [0, 0]
	_new_round()


func leave_rival() -> void:
	if players.size() < 2:
		return
	players.back().class_kit.reset()
	world.remove_opponent(players.pop_back())
	score = [0, 0]
	_new_round()


func _new_round() -> void:
	_dead_for = 0.0
	_committed = [false, false]
	world.zones.clear()
	world.projectiles.clear()
	for i in players.size():
		players[i].reset(DUEL_SPAWNS[i])
		players[i].ultimate_charge = 0.0
	_events.append({"t": "round"})


func _watch(player: PlayerSim, who: int) -> void:
	var log_event := func(event: Dictionary) -> void:
		event["who"] = who
		_events.append(event)
	player.attack_started.connect(func(skill: Dictionary, direction: Vector2) -> void:
		_committed[who] = true
		log_event.call({"t": "skill", "id": String(skill.get("id", "")), "slot": String(skill.get("slot", "")),
			"shape": String(skill.get("shape", "")), "range": float(skill.get("range", 0.0)),
			"arc": float(skill.get("arc", 360.0)), "width": float(skill.get("width", 30.0)),
			"windup": float(skill.get("windup", 0.1)), "active": float(skill.get("active", 0.1)),
			"recovery": float(skill.get("recovery", 0.1)), "combo": int(skill.get("combo_step", 0)),
			"ramp": String(skill.get("ramp", "steel")), "dir": [direction.x, direction.y]}))
	player.clip_started.connect(func(clip: String, at: float) -> void: log_event.call({"t": "clip", "clip": clip, "at": at,
			"ramp": String(player.current_skill.get("ramp", "steel"))}))
	# "strike": el instante en que cae el golpe, con lo que el cliente necesita para dibujarlo.
	var origin := {"pos": Vector2.ZERO}
	player.attack_started.connect(func(_skill: Dictionary, _direction: Vector2) -> void: origin["pos"] = player.position)
	player.attack_state_changed.connect(func(state: int) -> void:
		if state != PlayerSim.AttackState.ACTIVE:
			return
		var skill := player.current_skill
		log_event.call({"t": "strike", "id": String(skill.get("id", "")), "slot": String(skill.get("slot", "")),
			"shape": String(skill.get("shape", "")), "range": player.attack_range_now(),
			"arc": float(skill.get("arc", 360.0)), "width": float(skill.get("width", 30.0)),
			"combo": int(skill.get("combo_step", 0)), "ramp": String(skill.get("ramp", "steel")),
			"spin_time": float(skill.get("strikes", {}).get("interval", 0.0)), "charged": bool(skill.get("opens", false)),
			"style": _style(skill), "buff_time": float((skill.get("self_status", {}) as Dictionary).get("duration", 0.0)), "pos": [player.position.x, player.position.y], "z": player.z,
			"from": [origin["pos"].x, origin["pos"].y], "dir": [player.attack_aim.x, player.attack_aim.y]}))
	player.attack_hit.connect(func(skill: Dictionary, target: Object, damage: float, critical: bool, at: Vector2) -> void:
		var height: Variant = target.get("z")
		log_event.call({"t": "hit", "damage": damage, "critical": critical, "slot": String(skill.get("slot", "")),
			"pos": [at.x, at.y], "z": float(height) if height != null else 0.0,
			"from": [player.position.x, player.position.y], "reaction": String(skill.get("last_reaction", "")), "id": String(skill.get("id", "")),
			"finisher": bool(skill.get("finished", false)), "ramp": String(skill.get("ramp", "steel")),
			"combo": int(skill.get("combo_step", 0))}))
	player.damage_taken.connect(func(amount: float, source: Vector2, _dot: bool) -> void:
		log_event.call({"t": "hurt", "amount": amount, "from": [source.x, source.y]}))
	player.attack_blocked.connect(func(source: Vector2) -> void: log_event.call({"t": "blocked", "from": [source.x, source.y]}))
	player.attack_parried.connect(func(source: Vector2) -> void: log_event.call({"t": "parry", "from": [source.x, source.y]}))
	player.attack_countered.connect(func(source: Vector2) -> void: log_event.call({"t": "counter", "from": [source.x, source.y]}))
	player.was_opened.connect(func(seconds: float) -> void: log_event.call({"t": "opened", "seconds": seconds}))
	player.trait_fired.connect(func(data: Dictionary) -> void: log_event.call(data.merged({"t": "trait"})))
	player.attack_evaded.connect(func(_source: Vector2) -> void: log_event.call({"t": "evaded"}))
	player.skill_denied.connect(func(_slot: String, reason: String) -> void:
		log_event.call({"t": "denied", "reason": reason}))


## Qué clase de golpe es, para que el cliente elija el efecto. Sale de los datos: una evolución no añade casos.
static func _style(skill: Dictionary) -> String:
	if skill.has("spins"):
		return "spin"
	if skill.has("run"):
		return "rush"
	if String(skill.get("shape", "")) == "circle":
		return "cry" if skill.get("harmless", false) else "slam"
	return "thrust" if String(skill.get("shape", "")) == "line" else "cut"


## Avanza un tick con la entrada del cliente y devuelve el estado.
func tick(input: Dictionary, delta := 1.0 / 60.0) -> Dictionary:
	world.pending_input = InputMessage.from_dict(input)
	set_practice(world.pending_input.practice)
	_set_kit(0, world.pending_input.kit, world.pending_input.hero)
	world.step(delta * world.pace)
	var player := world.player
	if not player.alive:
		_dead_for += delta
		if _dead_for >= RESPAWN_SECONDS:
			_dead_for = 0.0
			player.reset(SPAWN)
			for enemy: EnemySim in world.enemies:
				enemy.revive()  # práctica nueva: el rival también empieza entero
			_events.append({"t": "respawn"})
	var state := snapshot()
	_events = []
	return state


## Un tick de duelo: `inputs` lleva la entrada de cada jugador presente.
func tick_duel(inputs: Array, delta := 1.0 / 60.0) -> Dictionary:
	world.pending_input = _message(inputs[0])
	_set_kit(0, world.pending_input.kit, world.pending_input.hero)
	if players.size() > 1:
		var other := _message(inputs[1])
		_set_kit(1, other.kit, other.hero)
		world.submit_opponent_input(players[1], other)
	world.step(delta * world.pace)
	if players.size() > 1:
		var dead := players.filter(func(p: PlayerSim) -> bool: return not p.alive)
		if not dead.is_empty():
			if _dead_for == 0.0:
				var winner := -1
				if dead.size() == 1:
					winner = 1 - players.find(dead[0])
					score[winner] += 1
				_events.append({"t": "round_over", "winner": winner})
			_dead_for += delta
			if _dead_for >= RESPAWN_SECONDS:
				_new_round()
	var state := duel_snapshot()
	_events = []
	return state


func duel_snapshot() -> Dictionary:
	return {"tick": world.tick, "players": players.map(_view), "score": score.duplicate(), "events": _events.duplicate(),
		"projectiles": _projectile_views(), "zones": _zone_views()}


## Las entradas pueden venir de la red: se comprueba el tipo y no se admite ir más rápido.
func _message(data: Variant) -> InputMessage:
	var message: InputMessage = InputMessage.from_dict(data if data is Dictionary else {})
	message.move_dir = message.move_dir.limit_length(1.0)
	return message


func _view(player: PlayerSim) -> Dictionary:
	var view := player.snapshot()
	view["z"] = player.z
	view["airborne"] = player.airborne()
	view["blocking"] = player.blocking
	view["opened"] = player.opening.left
	view["reaction"] = "opened" if player.opening.helpless > 0.0 else ("stagger" if player.statuses.is_stunned() else "")
	view["defence"] = {"name": String(player.mobility()["name"]), "cooldown": player.cooldown_dodge,
		"note": String(player.mobility().get("note", "Gasta Furia" if player.mobility().get("hold", true) else "Parry")),
		"cost": float(player.mobility().get("cost", 0.0)), "wait": float(player.mobility().get("cooldown", 1.0))}
	view["pace"] = world.pace
	view["evolution"] = player.evolution
	view["charge"] = player.charge_fraction()
	view["attack_dir"] = [player.attack_aim.x, player.attack_aim.y]
	view["max_resource"] = player.resource.max_amount
	var skills := {}
	for slot: String in player.loadout:
		var skill: Dictionary = player.loadout[slot]
		skills[slot] = {"name": String(skill.get("hud_label_es", skill.get("name", slot))),
			"cooldown": player.attack_cooldown_left(slot), "wait": float(skill.get("cooldown", 0.0)), "cost": float(skill.get("cost", 0.0))}
	view["skills"] = skills
	view["kit"] = {}
	player.class_kit.view(view)
	return view


func snapshot() -> Dictionary:
	var me := _view(world.player)
	var foes: Array = []
	for enemy: EnemySim in world.enemies:
		var foe := _foe_view(enemy)
		foes.append(foe)
	for dummy: DummySim in world.dummies:
		var foe := dummy.snapshot()
		foe.merge({"kind": "dummy", "radius": dummy.radius, "z": 0.0, "facing": [dummy.facing.x, dummy.facing.y]})
		foes.append(foe)
	return {"tick": world.tick, "player": me, "enemies": foes, "events": _events.duplicate(),
		"projectiles": _projectile_views(), "zones": _zone_views()}


## Lo que el cliente necesita de un enemigo.
func _foe_view(enemy: EnemySim) -> Dictionary:
	var foe := enemy.snapshot()
	foe["kind"] = String(enemy.def_id)
	foe["radius"] = enemy.radius
	foe["z"] = enemy.z
	foe["facing"] = [enemy.facing.x, enemy.facing.y]
	if not enemy.current_attack.is_empty():
		var attack: Dictionary = enemy.current_attack
		foe["attack"] = {"id": String(attack.get("id", "")), "clip": String(attack.get("clip", "")), "shape": String(attack.get("shape", "cone")),
			"range": float(attack.get("range", 40.0)), "arc": float(attack.get("arc", 360.0)),
			"width": float(attack.get("width", 30.0)), "windup": float(attack.get("windup", 0.5)),
			"active": float(attack.get("active", 0.1)), "recovery": float(attack.get("recovery", 0.5)),
			"leap": attack.has("leap"), "feint_at": float(attack.get("feint_at", 0.0)), "at": [enemy.leap_target.x, enemy.leap_target.y],
			"dir": [enemy.attack_direction.x, enemy.attack_direction.y]}
	return foe


## Proyectiles y zonas en el suelo para dibujarlos. `owner`: índice del jugador que los puso o -1.
func _projectile_views() -> Array:
	return world.projectiles.map(func(p: ProjectileSim) -> Dictionary:
		return {"id": p.id, "visual": p.visual, "position": [p.position.x, p.position.y], "z": p.z,
			"direction": [p.direction.x, p.direction.y], "radius": p.radius, "owner": _player_index(p.owner)})


func _zone_views() -> Array:
	return world.zones.map(func(zone: GroundZone) -> Dictionary:
		return {"id": zone.id, "visual": zone.visual, "position": [zone.position.x, zone.position.y], "z": zone.z,
			"radius": zone.radius, "age": zone.age, "duration": zone.duration, "owner": _player_index(zone.owner)})


## -1 si no es de un jugador (una flecha de bandido).
func _player_index(who: Object) -> int:
	return players.find(who) if who is PlayerSim else -1
