extends SceneTree
## godot --headless --path . -s res://tests/sim_enemies.gd -- [semillas] [grupos, separados por comas] [clases]
## Los enemigos humanos del piso 1 con los números del piso (no es una prueba): grupos y el capitán, con los mismos bots de
## los otros simuladores, personaje de nivel 2 con las piezas de inicio (data/starter_gear.json). Imprime victorias, tiempo, vida perdida, cuánto tarda en caer
## el espadachín desde su primer golpe y cuántos enemigos llegan a atacar a la vez.

const Warrior := preload("res://tests/sim_combat.gd")
const ArcherSim := preload("res://tests/sim_archer.gd")
const MageSim := preload("res://tools/sim_mage.gd")
const RogueSim := preload("res://tests/sim_rogue.gd")

const LEVEL := 2
var fired := 0  # veces que ha saltado un talento
var talents: Array = []  # los que lleva puestos (tests/sim_talents.gd)
const LIMIT := 150.0
const DT := 1.0 / 60.0
const GROUPS := {
	"trio": ["bandit_swordsman", "bandit_thug", "bandit_archer"],
	"matones": ["bandit_thug", "bandit_thug"],
	"pareja": ["bandit_swordsman", "bandit_archer"],
	"solo": ["bandit_swordsman"],
	"capitan": ["crow_captain"],
	"limos": ["slime", "slime"],
	"aranas": ["spider", "spider", "spider"],
	"bosque": ["slime", "spider", "spider"],
}
const CLASSES := {"guerrero": "warrior", "arquero": "archer", "mago": "mage", "picaro": "rogue"}


## Un piso de la torre sobre el mapa de la arena: así los enemigos cogen sus números de piso.
static func stage(seed_value: int, kinds: Array, hero := "warrior", level := LEVEL) -> LocalServer:
	var server := LocalServer.new(seed_value)
	server.world.enemies.clear()
	server._set_class(0, hero)
	var me := server.world.player
	me.set_level(level)
	ProgressStore._give_starter(me)  # con las piezas de inicio puestas, como llega el jugador
	me.last_combat_tick = -100000  # recién llegado: puede cambiarse
	while not me.bag.is_empty() and me.equip_from_bag(0) == "":
		pass
	assert(me.bag.is_empty(), "no se pudo vestir: %s" % me.equip_reason(0))
	me.reset(Vector2(480, 660))
	var layout := FloorLayout.new()
	layout.kind = FloorLayout.KIND_FLOOR
	layout.floor_number = 1
	server.world.layout = layout
	for i in kinds.size():
		var at := Vector2(480, 380) + Vector2((i - (kinds.size() - 1) * 0.5) * 90.0, 0.0 if i != 2 else -40.0)
		var enemy := server.world.add_enemy(StringName(kinds[i]), at)
		enemy.respawns = false
		enemy._aggro(false)
	return server


func _bot(hero: String, seed_value: int, skilled: bool) -> Object:
	var bot: Object
	match hero:
		"warrior":
			bot = Warrior.Bot.new()
			bot.kit = {"S1": "charge", "S2": "war_cry", "S3": "piercing_thrust"}
			bot.skilled = skilled
		"archer":
			bot = ArcherSim.Archer.new()
			bot.kit = {"S1": "arc_grapple", "S2": "arc_mark", "S3": "arc_pierce"}
			bot.mash = not skilled
		"mage":
			bot = MageSim.Mage.new()
			bot.kit = MageSim.SETS["a"]
		"rogue":
			bot = RogueSim.RogueBot.new()
			bot.kit = RogueSim.RA
			bot.skilled = skilled
	bot.rng.seed = seed_value
	if "rhythm" in bot:
		bot.rhythm = bot.rng.randi_range(8, 12)
	return bot


## Lo que ve el bot de un enemigo.
func _view(enemy: EnemySim, me: PlayerSim) -> Dictionary:
	var view := {"pos": enemy.position, "windup_left": -1.0, "shape": "", "dir": enemy.attack_direction, "at": enemy.position,
		"threatens": false, "open": enemy.state == EnemySim.State.RECOVER or enemy.state == EnemySim.State.STUN,
		"opened": enemy.opening.left, "guard": 0.0}
	if enemy.state != EnemySim.State.TELEGRAPH:
		return view
	view["windup_left"] = float(enemy.current_attack["windup"]) - enemy.state_time
	view["shape"] = enemy.current_attack["shape"]
	view["threatens"] = enemy.threatens(me.position)
	if enemy.current_attack.has("leap"):
		view["at"] = enemy.leap_target
		view["shape"] = "circle"
		view["windup_left"] = float(view["windup_left"]) + float(enemy.current_attack["active"])
	elif enemy.current_attack["shape"] == "projectile":
		view["shape"] = "line"
		view["windup_left"] = float(view["windup_left"]) + me.position.distance_to(enemy.position) / float(enemy.current_attack["projectile"]["speed"])
	Warrior.human(view, enemy)
	return view


## Atiende a quien amenaza antes; si nadie, a su blanco. También ve las flechas que ya vuelan.
func _look(server: LocalServer, target: EnemySim, missed: Dictionary) -> Dictionary:
	var me := server.world.player
	var best := {}
	for enemy: EnemySim in server.world.enemies:
		if not enemy.alive or missed.get(enemy, false):
			continue
		var view := _view(enemy, me)
		if view["threatens"] and (best.is_empty() or float(view["windup_left"]) < float(best["windup_left"])):
			best = view
	for arrow: ProjectileSim in server.world.projectiles:
		var to := me.position - arrow.position
		if not arrow.hostile or not best.is_empty() or to.dot(arrow.direction) <= 0.0 or to.length() > 110.0 \
				or absf(to.cross(arrow.direction)) > arrow.radius + PlayerSim.RADIUS + 4.0:
			continue
		best = _view(target, me)
		best.merge({"pos": arrow.position, "windup_left": to.length() / arrow.speed, "shape": "line", "dir": arrow.direction,
				"threatens": true}, true)
	return best if not best.is_empty() else _view(target, me)


func fight(seed_value: int, group: String, hero: String, skilled: bool, stats: Dictionary) -> Dictionary:
	var server := stage(seed_value, GROUPS[group], hero)
	var me := server.world.player
	for id: String in talents:
		me.talents[id] = 1
	me._rebuild_keeping_health()
	me.trait_fired.connect(func(_data: Dictionary) -> void: fired += 1)
	var bot := _bot(hero, seed_value, skilled)
	if hero == "mage":
		me.choose_kit(bot.kit)
	for enemy: EnemySim in server.world.enemies:
		enemy.position += Vector2.from_angle(bot.rng.randf() * TAU) * bot.rng.randf_range(0.0, 40.0)
	var target: EnemySim = null
	var taken := 0.0
	var health := me.health
	var swings := {}
	var missed := {}
	var at_once := 0
	var focus := 0.0
	for tick in int(LIMIT * 60.0):
		var near: EnemySim = null
		var busy := 0
		for enemy: EnemySim in server.world.enemies:
			if not enemy.alive:
				continue
			if near == null or enemy.position.distance_squared_to(me.position) < near.position.distance_squared_to(me.position):
				near = enemy
			var winding := enemy.state == EnemySim.State.TELEGRAPH and enemy.state_time < DT * 1.5
			if winding:  # uno de cada seis avisos no lo ve (el duelista ya lo cuenta en `human`)
				swings[enemy] = int(swings.get(enemy, 0)) + 1
				missed[enemy] = enemy.duel == null and (swings[enemy] + seed_value) % 6 == 4
			busy += 1 if enemy.state in [EnemySim.State.TELEGRAPH, EnemySim.State.ACTIVE] and enemy.current_attack.get("shape", "buff") != "buff" else 0
		at_once = maxi(at_once, busy)
		if near == null:
			return {"win": true, "time": tick / 60.0, "taken": taken / me.max_health, "at_once": at_once}
		if target == null or not target.alive or near.position.distance_to(me.position) < target.position.distance_to(me.position) * 0.55:
			target = near
		if target.def_id == &"bandit_swordsman":
			focus += DT
		var view := _look(server, target, missed)
		var data: Dictionary = bot.act(me, view) if hero == "archer" else bot.act(me, view, DT)
		data["class"] = hero
		var alive_before := server.world.enemies.filter(func(e: EnemySim) -> bool: return e.alive)
		var hitting: Array = []
		for enemy: EnemySim in alive_before:
			if enemy.state == EnemySim.State.ACTIVE or (enemy.state == EnemySim.State.TELEGRAPH
					and float(enemy.current_attack["windup"]) - enemy.state_time < DT * 1.5):
				if enemy.current_attack.get("shape", "buff") != "projectile":
					hitting.append(String(enemy.current_attack.get("id", "?")))
		server.tick(data)
		for enemy: EnemySim in alive_before:
			if not enemy.alive and enemy.def_id == &"bandit_swordsman":
				stats["ttk"] = stats.get("ttk", []) + [focus]
		var hurt := maxf(0.0, health - me.health)
		taken += hurt
		if hurt > 0.0:
			var by: String = hitting[0] if hitting else "disparo u otro"
			stats["by"][by] = stats["by"].get(by, 0.0) + hurt / me.max_health
		health = me.health
		if not me.alive:
			var left := 0.0
			for enemy: EnemySim in server.world.enemies:
				if enemy.def_id == &"crow_captain":
					left = enemy.health / enemy.max_health
			stats["left"] = stats.get("left", []) + [left]
			return {"win": false, "time": tick / 60.0, "taken": 1.0, "at_once": at_once}
	return {"win": false, "time": LIMIT, "taken": taken / me.max_health, "at_once": at_once}


func _median(values: Array) -> float:
	values.sort()
	return values[values.size() / 2] if values else -1.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args else 4  # 40 por grupo y clase caben en un minuto, menos el capitán
	var groups: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(GROUPS.keys())
	var classes: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray(CLASSES.keys())
	var skilled := not (args.size() > 3 and args[3] == "clic")
	for group in groups:
		for name in classes:
			var stats := {"by": {}}
			var results: Array = []
			for i in seeds:
				results.append(fight(100 + i, group, CLASSES[name], skilled, stats))
			var wins := results.filter(func(r: Dictionary) -> bool: return r["win"])
			var taken := 0.0
			var at_once := 0
			for r: Dictionary in results:
				taken += r["taken"]
				at_once = maxi(at_once, r["at_once"])
			var times := wins.map(func(r: Dictionary) -> float: return r["time"])
			var line := "E %s %s: gana %d/%d · %.1f s · vida perdida %d %% · a la vez %d" % [group, name, wins.size(), seeds,
					_median(times), roundi(100.0 * taken / seeds), at_once]
			if stats.has("ttk"):
				line += " · espadachín cae en %.1f s" % _median(stats["ttk"])
			if stats.has("left") and group == "capitan":
				line += " · al morir le quedaba %d %% en %.0f s" % [roundi(100.0 * _median(stats["left"])),
						_median(results.filter(func(r: Dictionary) -> bool: return not r["win"]).map(func(r: Dictionary) -> float: return r["time"]))]
			if OS.has_environment("BY"):
				for id: String in stats["by"]:
					stats["by"][id] = roundi(100.0 * stats["by"][id] / seeds)
				line += " · daño %s" % str(stats["by"])
			print(line)
	quit()
