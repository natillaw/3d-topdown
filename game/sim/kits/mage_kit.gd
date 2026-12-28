extends ClassKit
## Reglas del mago (docs/CLASES_KITS.md, "Mago"): orbes, rayo, muro, vórtice, escudo, meteoro, cadena y la copia de hielo
## del destello. Los números salen de data/skills/mage.json. Simulación pura y determinista, en px.
##
## Todo lo que se queda en el suelo (muro, vórtice, meteoro, copia) lo lleva este kit y no el motor de zonas, porque las
## zonas de jugador no alcanzan a un rival.

const MAX_ORBS := 3
const ORB_SECONDS := 12.0
const GHOST_WINDOW := 0.15     # el golpe tiene que caer así de justo para que la copia estalle
const GHOST_SECONDS := 1.0     # lo que se ve la copia
const ARRIVE_MARGIN := 0.2     # aparecer junto a alguien deja este margen antes de poder pegar
const ARRIVE_NEAR := 60.0
const RETREAT_DOT := -0.3     # andando más que esto en contra de donde apunta, el dardo sale flojo
const WALL_TOUCH := 10.0
const WALL_CRASH_SPEED := 100.0  # px/s hacia el muro para quedar abierto
const DEFAULT_REACH := 160.0   # sin cursor (bots, pruebas) se lanza a esta distancia
const FX_SECONDS := 0.4
const EMBERS := {"id": "meteor_embers", "slot": "S", "kind": "skill", "damage_type": "magic", "resource_gain": 0,
		"resource_cap": 0, "ramp": "fire"}


## Lo que miran los golpes de un rival para saber si le habrían dado a la copia.
class Probe:
	var position := Vector2.ZERO
	var radius := PlayerSim.RADIUS


var orbs: Array[float] = []    # segundos que le quedan a cada uno
var walls: Array = []
var vortices: Array = []
var meteors: Array = []
var shield := {}
var ghost := {}
var effects: Array = []        # destellos de un solo uso para el cliente
var _chill := {}               # blanco -> tick a partir del cual se le puede volver a ralentizar
var _serial := 0
var _darts_hit := 0
var _last_position := Vector2.ZERO


func reset() -> void:
	for wall: Dictionary in walls:
		_remove_wall(wall)
	walls = []
	vortices = []
	meteors = []
	effects = []
	orbs = []
	shield = {}
	ghost = {}
	_chill = {}
	_darts_hit = 0
	_last_position = me.position


func started(skill: Dictionary) -> void:
	if skill.has("cast_range"):
		var point := _cast_point(float(skill["cast_range"]))
		skill["at"] = [point.x, point.y]


func enter_active(skill: Dictionary) -> bool:
	var id := String(skill["id"])
	if id == "arcane_darts" and me.move_input.dot(me.attack_aim) < RETREAT_DOT:
		# Lanzado mientras retrocede: el dardo sale flojo (y se ve flojo).
		var spec: Dictionary = (skill["projectile"] as Dictionary).duplicate()
		spec["visual"] = String(spec["visual"]) + "_weak"
		skill["projectile"] = spec
		skill["weak"] = true
	if String(skill["kind"]) == "skill":
		_gain_orb()
	match id:
		"arcane_ray":
			_fire_ray(skill)
		"rime_nova":
			_effect("nova", me.position, {"radius": float(skill["range"])})
		"ice_wall":
			_raise_wall(skill)
			return true
		"arcane_vortex":
			var spec: Dictionary = skill["vortex"]
			vortices.append({"id": _next(), "at": _marked(skill), "radius": float(spec["radius"]), "age": 0.0,
					"duration": float(spec["duration"]), "pull": float(spec["pull"]), "escaped": {}, "skill": skill,
					"mult": me._attack_damage_mult})
			return true
		"arcane_shield":
			_raise_shield(skill)
			return true
		"sky_meteor":
			var meteor: Dictionary = skill["meteor"]
			meteors.append({"id": _next(), "at": _marked(skill), "radius": float(meteor["radius"]), "age": 0.0,
					"delay": float(meteor["delay"]), "skill": skill, "mult": me._attack_damage_mult, "landed": false,
					"ember_in": float(meteor["ember_tick"])})
			return true
		"chain_lightning":
			_chain(skill)
			return true
	return false


func roll_hit(target: Object, skill: Dictionary, hit: Dictionary) -> void:
	match String(skill["id"]):
		"arcane_darts":
			if bool(skill.get("weak", false)):
				hit["mult"] = float(hit["mult"]) * float(skill["retreat_mult"])
		"arcane_ray":
			hit["mult"] = float(hit["mult"]) + float(skill["per_orb"]) * float(skill.get("orbs_spent", 0))
		"rime_nova":
			# A quemarropa se congela en el sitio y queda abierto; más lejos, sale empujado.
			var frozen: bool = target.position.distance_to(me.position) <= float(skill["freeze_range"])
			skill["opens"] = frozen
			skill["push"] = 0.0 if frozen else 48.0


func after_hit(target: Object, skill: Dictionary, _dealt: float, _critical: bool) -> void:
	# Jugar bien da maná: cada dardo que acierta (sin salir flojo), el combo entero y cada remate sobre un abierto.
	if bool(skill.get("finished", false)):
		me._gain_resource(float(skill.get("finisher_mana", 0.0)))
	match String(skill["id"]):
		"arcane_darts":
			if not bool(skill.get("weak", false)):
				me._gain_resource(float(skill.get("hit_mana", 0.0)))
			var step := int(skill.get("combo_step", 0))
			if step == 0:
				_darts_hit = 1
			elif step == 1 and _darts_hit == 1:
				_darts_hit = 2
			elif step == 2 and _darts_hit == 2:
				_darts_hit = 0
				_gain_orb()
				me._gain_resource(float(skill.get("combo_mana", 0.0)))
		"rime_nova":
			var key := target.get_instance_id()
			if target.alive and target.has_method("apply_status") and me.tick >= int(_chill.get(key, 0)):
				var chill: Dictionary = skill["chill"]
				target.apply_status("slow", float(chill["duration"]), float(chill["strength"]), me.position)
				_chill[key] = me.tick + int((float(chill["duration"]) + float(chill["rest"])) * 60.0)


func dodged() -> void:
	ghost = {"id": _next(), "at": _last_position, "age": 0.0, "burst": -1.0}
	me.clip_started.emit(String(me.mobility().get("clip", "")), 0.0)
	for foe: Object in _foes():
		if foe.position.distance_to(me.position) <= ARRIVE_NEAR:
			for slot: String in me.loadout:
				var id := String(me.loadout[slot]["id"])
				me.cooldowns[id] = maxf(float(me.cooldowns.get(id, 0.0)), ARRIVE_MARGIN)
			return


func evaded(source: Vector2) -> void:
	if ghost.is_empty() or ghost["burst"] >= 0.0 or ghost["age"] > GHOST_WINDOW:
		return
	var nearest: Object = null
	for foe: Object in _foes():
		if nearest == null or foe.position.distance_squared_to(source) < nearest.position.distance_squared_to(source):
			nearest = foe
	if nearest != null:
		_burst_ghost(nearest)


func step(delta: float) -> void:
	_step_orbs(delta)
	_step_ghost(delta)
	_step_walls(delta)
	_step_vortices(delta)
	_step_meteors(delta)
	_step_shield(delta)
	for effect: Dictionary in effects:
		effect["age"] += delta
	effects = effects.filter(func(effect: Dictionary) -> bool: return effect["age"] < FX_SECONDS)
	_last_position = me.position


func view(out: Dictionary) -> void:
	var kit: Dictionary = out["kit"]
	kit["orbs"] = orbs.size()
	kit["walls"] = walls.map(func(w: Dictionary) -> Dictionary:
		return {"id": w["id"], "a": _pair(w["a"]), "b": _pair(w["b"]), "age": w["age"], "duration": w["duration"],
				"blocks": (w["circles"] as Array).map(func(c: Dictionary) -> Array: return _pair(c["position"]))})
	kit["vortices"] = vortices.map(func(v: Dictionary) -> Dictionary:
		return {"id": v["id"], "at": _pair(v["at"]), "radius": v["radius"], "age": v["age"], "duration": v["duration"]})
	kit["meteors"] = meteors.map(func(m: Dictionary) -> Dictionary:
		return {"id": m["id"], "at": _pair(m["at"]), "radius": m["radius"], "age": m["age"], "delay": m["delay"],
				"duration": m["delay"] + float(m["skill"]["meteor"]["embers"])})
	kit["shield"] = 0.0 if shield.is_empty() else clampf(me.statuses.strength("shield") / float(shield["cap"]), 0.0, 1.0)
	kit["ghost"] = {} if ghost.is_empty() else {"id": ghost["id"], "at": _pair(ghost["at"]), "age": ghost["age"],
			"burst": ghost["burst"]}
	kit["effects"] = effects.map(func(e: Dictionary) -> Dictionary:
		var copy := e.duplicate()
		copy["at"] = _pair(e["at"])
		return copy)
	# Marca del hechizo que se está lanzando: se ve dónde va a caer antes de que salga.
	var casting: Dictionary = me.current_skill if me.state == PlayerSim.AttackState.WINDUP else {}
	kit["casting"] = {}
	if casting.has("at"):
		var radius := 0.0
		for field: String in ["meteor", "vortex"]:
			if casting.has(field):
				radius = float(casting[field]["radius"])
		kit["casting"] = {"id": String(casting["id"]), "at": casting["at"], "radius": radius,
				"length": float(casting.get("wall", {}).get("length", 0.0)), "aim": _pair(me.attack_aim),
				"progress": clampf(me.state_time / maxf(float(casting["windup"]), 0.01), 0.0, 1.0)}


# --- Orbes ---------------------------------------------------------------------

func _gain_orb() -> void:
	if orbs.size() >= MAX_ORBS:
		orbs.remove_at(0)
	orbs.append(ORB_SECONDS)


func _step_orbs(delta: float) -> void:
	for i in range(orbs.size() - 1, -1, -1):
		orbs[i] -= delta
		if orbs[i] <= 0.0:
			orbs.remove_at(i)


## El rayo gasta los orbes solo a carga completa y se corta en el primer obstáculo (el muro de hielo lo es).
func _fire_ray(skill: Dictionary) -> void:
	var full: bool = me.hold_time >= float(skill["hold"]["max"]) * 0.99
	var spent := orbs.size() if full else 0
	if full:
		orbs.clear()
	skill["orbs_spent"] = spent
	if spent >= MAX_ORBS:
		skill["opens"] = true
		skill["max_targets"] = 0
	var reach := float(skill["range"])
	var length := 24.0
	while length < reach and me.world != null and not me.world.blocked_by_obstacle(me.position + me.attack_aim * length, 4.0):
		length += 8.0
	skill["range"] = minf(length, reach)
	# Si no atraviesa, el dibujo acaba en el primero que toque.
	var seen := float(skill["range"])
	if spent < MAX_ORBS:
		for target: Object in me._targets_in_shape(_foes(), skill, 1.0, me.position, me.attack_aim):
			seen = minf(seen, me.position.distance_to(target.position))
	_effect("ray", me.position, {"to": _pair(me.position + me.attack_aim * seen), "orbs": spent, "full": full})


# --- Muro de hielo -------------------------------------------------------------

## Una fila de obstáculos redondos. Donde ya hay alguien no se levanta: nadie queda dentro.
func _raise_wall(skill: Dictionary) -> void:
	var spec: Dictionary = skill["wall"]
	var world: CombatWorld = me.world
	if world == null:
		return
	var centre := _marked(skill)
	var side := me.attack_aim.orthogonal()
	var length := float(spec["length"])
	var radius := float(spec["radius"])
	var count := int(length / float(spec["spacing"])) + 1
	var serial := _next()
	var circles: Array = []
	var bodies: Array = world.get_living_targets(me) + [me]
	for i in count:
		var point := centre + side * (length * (float(i) / float(count - 1) - 0.5))
		if not world.bounds.grow(-radius).has_point(point) or (world.grid != null and world.grid.shot_blocked(point, radius)):
			continue
		if bodies.any(func(body: Object) -> bool: return body.position.distance_to(point) < radius + float(body.radius) + 1.0):
			continue
		var circle := {"position": point, "radius": radius, "wall": serial, "slot": i, "owner": me.get_instance_id()}
		world.obstacles.append(circle)
		circles.append(circle)
	# Las púas salen de golpe: hieren y dejan abierto a quien pille la pared al levantarse.
	var from := centre - side * length * 0.5
	var to := centre + side * length * 0.5
	for target: Object in _foes():
		var near := Geometry2D.get_closest_point_to_segment(target.position, from, to)
		if target.position.distance_to(near) <= float(spec["burst_reach"]) + float(target.radius):
			_open_hit(target, skill, me._attack_damage_mult)
			_effect("spikes", target.position, {"from": _pair(near), "side": _pair(side)})
	walls.append({"id": serial, "a": centre - side * length * 0.5, "b": centre + side * length * 0.5, "age": 0.0,
			"duration": float(spec["duration"]), "circles": circles, "gaps": {}, "crashed": {}})


func _remove_wall(wall: Dictionary) -> void:
	if me.world != null:
		for circle: Dictionary in wall["circles"]:
			me.world.obstacles.erase(circle)


func _step_walls(delta: float) -> void:
	for wall: Dictionary in walls.duplicate():
		wall["age"] += delta
		if wall["age"] >= wall["duration"]:
			_remove_wall(wall)
			walls.erase(wall)
			continue
		for target: Object in _foes():
			var key := target.get_instance_id()
			var gap := INF
			for circle: Dictionary in wall["circles"]:
				gap = minf(gap, target.position.distance_to(circle["position"]) - float(circle["radius"]) - float(target.radius))
			var before: float = wall["gaps"].get(key, gap)
			wall["gaps"][key] = gap
			# Llegó lanzado (empujado o corriendo), no arrimándose.
			if gap <= WALL_TOUCH and before > gap and (before - gap) / delta >= WALL_CRASH_SPEED and not wall["crashed"].has(key):
				wall["crashed"][key] = true
				me._open_target(target)
				_effect("crash", target.position, {})


# --- Vórtice -------------------------------------------------------------------

func _step_vortices(delta: float) -> void:
	for vortex: Dictionary in vortices.duplicate():
		vortex["age"] += delta
		var centre: Vector2 = vortex["at"]
		var closing: bool = vortex["age"] >= vortex["duration"]
		for target: Object in _foes():
			var key := target.get_instance_id()
			# Se sale andando a tiempo; usar la movilidad lo saca del remolino para siempre.
			if target.get("dodging") == true:
				vortex["escaped"][key] = true
			var distance: float = target.position.distance_to(centre)
			if vortex["escaped"].has(key) or distance > float(vortex["radius"]):
				continue
			if closing:
				var blow: Dictionary = (vortex["skill"] as Dictionary).duplicate()
				blow["opens"] = true
				_hit(target, blow, vortex["mult"])
			elif distance > 4.0:
				var from: Vector2 = target.position
				var next: Vector2 = from.move_toward(centre, float(vortex["pull"]) * delta)
				target.position = me.world.swept_position(from, next, float(target.radius))
				if not from.is_equal_approx(target.position):
					target.drag.pull(target.position - from, delta, _pull_force(distance, vortex), centre - from)
			else:  # retenido en el centro
				target.drag.pull(Vector2.ZERO, delta, 1.0)
		if closing:
			_effect("implosion", centre, {"radius": vortex["radius"]})
			vortices.erase(vortex)


## Para la pose: más fuerte cuanto más cerca del centro.
func _pull_force(distance: float, vortex: Dictionary) -> float:
	return lerpf(1.0, 0.65, clampf(distance / float(vortex["radius"]), 0.0, 1.0))


# --- Meteoro -------------------------------------------------------------------

func _step_meteors(delta: float) -> void:
	for meteor: Dictionary in meteors.duplicate():
		meteor["age"] += delta
		if meteor["age"] < meteor["delay"]:
			continue
		var spec: Dictionary = meteor["skill"]["meteor"]
		if not meteor["landed"]:
			meteor["landed"] = true
			for target: Object in _inside(meteor["at"], meteor["radius"]):
				_hit(target, (meteor["skill"] as Dictionary).duplicate(), meteor["mult"])
		meteor["ember_in"] -= delta
		if meteor["ember_in"] <= 0.0:
			meteor["ember_in"] += float(spec["ember_tick"])
			for target: Object in _inside(meteor["at"], meteor["radius"]):
				_hit(target, EMBERS.duplicate(), float(spec["ember_mult"]))
		if meteor["age"] >= float(meteor["delay"]) + float(spec["embers"]):
			meteors.erase(meteor)


# --- Escudo --------------------------------------------------------------------

func _raise_shield(skill: Dictionary) -> void:
	var spec: Dictionary = skill["shield"]
	var cap := me.max_health * float(spec["fraction"])
	me.statuses.apply("shield", float(spec["duration"]), cap)
	shield = {"cap": me.statuses.strength("shield"), "left": me.statuses.strength("shield"), "age": 0.0, "spec": spec,
			"skill": skill, "mult": me._attack_damage_mult}


func _step_shield(delta: float) -> void:
	if shield.is_empty():
		return
	shield["age"] += delta
	if me.statuses.has("shield"):
		shield["left"] = me.statuses.strength("shield")
		return
	var spec: Dictionary = shield["spec"]
	var cap: float = shield["cap"]
	var expired: bool = shield["age"] >= float(spec["duration"]) - 0.05
	var absorbed: float = cap - float(shield["left"]) if expired else cap
	var blow: Dictionary = shield["skill"]
	var mult: float = shield["mult"]
	shield = {}
	if not me.alive or cap <= 0.0:
		return
	for i in int(absorbed / cap * 3.0 + 0.001):
		_gain_orb()
	for target: Object in _inside(me.position, float(spec["radius"])):
		_open_hit(target, blow, mult)
		if target.has_method("push_from"):
			target.push_from(me.position, float(spec["push"]))
	_effect("burst", me.position, {"radius": float(spec["radius"]), "power": clampf(absorbed / cap, 0.0, 1.0)})


# --- Cadena de rayos -----------------------------------------------------------

## Cae sobre el que esté bajo el cursor (o delante) y salta al más cercano que no haya tocado.
func _chain(skill: Dictionary) -> void:
	var point := _marked(skill)
	var spec: Dictionary = skill["chain"]
	var first: Object = null
	var best := INF
	for target: Object in _foes():
		if not _aimable(target) or target.position.distance_to(me.position) > float(skill["cast_range"]) + float(target.radius):
			continue
		var off := absf(me.attack_aim.angle_to(target.position - me.position))
		var near: float = target.position.distance_to(point)
		if (off <= deg_to_rad(30.0) or near <= 80.0) and near < best:
			best = near
			first = target
	var points: Array = [_pair(me.position)]
	var opened: Array = []  # cuáles estaban abiertos, para que el rayo lo enseñe
	if first == null:
		points.append(_pair(point))
		_effect("chain", me.position, {"points": points, "open": opened})
		return
	var jumps := int(spec["jumps"])
	var done := {}
	var current: Object = first
	var power := 1.0  # cada salto pega una fracción del anterior
	while current != null:
		done[current.get_instance_id()] = true
		points.append(_pair(current.position))
		opened.append(current.opening.left > 0.0)
		if current.opening.left > 0.0:
			jumps += int(spec["extra_jumps"])
		var from: Vector2 = current.position
		_hit(current, skill.duplicate(), me._attack_damage_mult * power)
		power *= float(spec["falloff"])
		current = null
		if jumps <= 0:
			break
		var closest := float(spec["jump_range"])
		for target: Object in _foes():
			if not done.has(target.get_instance_id()) and _aimable(target) and target.position.distance_to(from) <= closest:
				closest = target.position.distance_to(from)
				current = target
		jumps -= 1
	_effect("chain", me.position, {"points": points, "open": opened})


# --- Copia de hielo ------------------------------------------------------------

func _step_ghost(delta: float) -> void:
	if ghost.is_empty():
		return
	ghost["age"] += delta
	if ghost["burst"] < 0.0 and ghost["age"] <= GHOST_WINDOW and me.world != null:
		var probe := Probe.new()
		probe.position = ghost["at"]
		for foe: Object in _foes():
			if _strikes(foe, probe, GHOST_WINDOW - float(ghost["age"])):
				_burst_ghost(foe)
				break
		for projectile: ProjectileSim in me.world.projectiles:
			if ghost["burst"] < 0.0 and projectile.owner != me and projectile.owner != null \
					and projectile.position.distance_to(probe.position) <= projectile.radius + probe.radius:
				_burst_ghost(projectile.owner)
	if ghost["age"] >= GHOST_SECONDS or (ghost["burst"] >= 0.0 and ghost["age"] - float(ghost["burst"]) > 0.25):
		ghost = {}


## true si el golpe que `foe` está dando le daría a `probe` en los próximos `window` segundos.
func _strikes(foe: Object, probe: Probe, window: float) -> bool:
	if foe is EnemySim:
		var enemy := foe as EnemySim
		var soon := enemy.state == EnemySim.State.TELEGRAPH and float(enemy.current_attack.get("windup", 9.0)) - enemy.state_time <= window
		return soon and enemy.threatens(probe.position)
	if foe is PlayerSim:
		var rival := foe as PlayerSim
		if rival.state != PlayerSim.AttackState.WINDUP or String(rival.current_skill.get("shape", "")) in ["", "projectile", "self"]:
			return false
		if float(rival.current_skill["windup"]) - rival.state_time > window:
			return false
		return not rival._targets_in_shape([probe], rival.current_skill, 1.0, rival.position, rival.attack_aim).is_empty()
	return false


func _burst_ghost(foe: Object) -> void:
	if ghost.is_empty() or ghost["burst"] >= 0.0:
		return
	ghost["burst"] = ghost["age"]
	if foe.has_method("open"):
		me._open_target(foe)
	_effect("shatter", ghost["at"], {})


# --- Interior ------------------------------------------------------------------

func _foes() -> Array:
	return [] if me.world == null else me.world.get_living_targets(me)


func _inside(at: Vector2, radius: float) -> Array:
	return _foes().filter(func(t: Object) -> bool: return t.position.distance_to(at) <= radius + float(t.radius) * 0.5)


func _aimable(target: Object) -> bool:
	return not target is PlayerSim or target.class_kit.aimable()


## Golpe que además deja abierto.
func _open_hit(target: Object, skill: Dictionary, mult: float) -> void:
	var blow := skill.duplicate()
	blow["opens"] = true
	_hit(target, blow, mult)


## `rival_mult` (datos): contra un jugador, lo instantáneo que no se puede leer cae con menos fuerza.
func _hit(target: Object, skill: Dictionary, mult: float) -> void:
	if target is PlayerSim:
		mult *= float(skill.get("rival_mult", 1.0))
	me._apply_skill_hit(target, skill, mult, {"resource": 0.0, "ult": 0.0})


## Donde cae un hechizo a distancia: bajo el cursor, sin pasarse de `reach`.
func _cast_point(reach: float) -> Vector2:
	var offset := cursor - me.position
	if cursor == Vector2.ZERO:
		offset = me.aim_dir * minf(DEFAULT_REACH, reach)
	var point := me.position + offset.limit_length(reach)
	if me.world != null:
		point = point.clamp(me.world.bounds.position, me.world.bounds.end)
	return point


func _marked(skill: Dictionary) -> Vector2:
	var at: Array = skill.get("at", [me.position.x, me.position.y])
	return Vector2(at[0], at[1])


func _effect(kind: String, at: Vector2, extra: Dictionary) -> void:
	var effect := {"id": _next(), "kind": kind, "at": at, "age": 0.0}
	effect.merge(extra)
	effects.append(effect)


func _next() -> int:
	_serial += 1
	return _serial


static func _pair(value: Vector2) -> Array:
	return [value.x, value.y]
