extends ClassKit
## Reglas del pícaro (docs/kits/PICARO.md). Regla propia, la Espalda: pegar desde el arco trasero es crítico y
## devuelve energía. Además: voltereta que atraviesa y abre al esquivar en el último instante, Cruce, Paso sombrío,
## Daga ancla, veneno por cargas, humo y los saltos de la Danza.

const PERFECT := 0.15          # s desde el inicio de la voltereta en los que esquivar abre al atacante
const BACK_GAP := 16.0         # px de hueco además de los radios al aparecer junto a alguien
const CROSS_REACH := 140.0     # px hasta donde el Cruce busca a quien atravesar
const CROSS_MISS := 96.0       # px que avanza si no hay nadie
const AIM_CONE := 55.0         # grados a cada lado para elegir blanco
const VENOM_HITS := 4
const VENOM_TIME := 8.0        # s para gastar las cargas
const STACK_TIME := 5.0        # s que duran las cargas en el blanco
const VENOM_DPS := 3.0         # por carga
const VENOM_POP := 0.35        # daño extra por carga al reventarlas la Danza
const ANCHOR_TIME := 2.5
const EXIT_TIME := 3.0         # s tras salir del humo en los que el primer golpe abre
const HOP := Vector2(0.06, 0.2)  # dentro de cada corte de la Danza, cuándo salta
const DANCE_REACH := 170.0
const DANCE_GAP := 30.0        # px de hueco al cortar en la Danza: a distancia de brazo, sin meterse en el otro

var venom_left := 0
var venom_time := 0.0
var stacks := {}               # id de instancia -> {target, count, left}
var anchor_time := 0.0
var anchor_at := Vector2.ZERO
var anchor_target: Object = null
var smoke_left := 0.0
var smoke_at := Vector2.ZERO
var smoke_radius := 0.0
var hidden := false
var exit_time := 0.0
var perfect_count := 0         # contadores para los efectos del cliente
var rear_count := 0
var _recast := {}
var _step_target: Object = null
var _dash := {}                # {from, to, face}
var _hop := {}                 # {k, from, to}
var _last_hit: Object = null


func reset() -> void:
	venom_left = 0
	venom_time = 0.0
	stacks = {}
	anchor_time = 0.0
	anchor_target = null
	smoke_left = 0.0
	hidden = false
	exit_time = 0.0
	_step_target = null
	_dash = {}
	_hop = {}


func step(delta: float) -> void:
	venom_time = maxf(0.0, venom_time - delta)
	if venom_time <= 0.0:
		venom_left = 0
	for id: int in stacks.keys():
		stacks[id]["left"] -= delta
		if stacks[id]["left"] <= 0.0 or not stacks[id]["target"].alive:
			stacks.erase(id)
	if anchor_time > 0.0:
		anchor_time = maxf(0.0, anchor_time - delta)
		if anchor_target != null:
			if anchor_target.alive:
				anchor_at = anchor_target.position
			else:
				anchor_target = null
	exit_time = maxf(0.0, exit_time - delta)
	smoke_left = maxf(0.0, smoke_left - delta)
	var inside := me.alive and smoke_left > 0.0 and me.position.distance_to(smoke_at) <= smoke_radius
	if inside:
		me.statuses.apply("concealed", 0.1)
	elif hidden:
		me.statuses.remove("concealed")
		exit_time = EXIT_TIME
	hidden = inside


func aimable() -> bool:
	return not hidden


func recast(slot: String) -> Dictionary:
	if anchor_time <= 0.0 or String((me.loadout.get(slot, {}) as Dictionary).get("id", "")) != "rog_anchor":
		return {}
	if _recast.is_empty():
		_recast = SkillForm.resolve(SkillCatalog.skill(&"rog_anchor_dash"), me.evolution)
	_recast["slot"] = slot
	return _recast


func deny(slot: String) -> String:
	if String(me.loadout[slot]["id"]) == "rog_shadow_step" and _aimed(float(me.loadout[slot]["range"])) == null:
		return "target"
	return ""


func started(skill: Dictionary) -> void:
	_dash = {}
	_hop = {}
	_last_hit = null
	match String(skill["id"]):
		"rog_shadow_step":
			_step_target = _aimed(float(skill["range"]))
		"rog_anchor":
			anchor_time = 0.0
			anchor_target = null


func enter_active(skill: Dictionary) -> bool:
	match String(skill["id"]):
		"rog_shadow_step":
			if _step_target != null and _step_target.alive:
				me.position = _landing(_behind(_step_target))
				_face(_step_target.position)
			return true
		"rog_venom":
			venom_left = VENOM_HITS
			venom_time = VENOM_TIME
			return true
		"rog_smoke":
			smoke_at = me.position
			smoke_radius = float(skill["range"])
			smoke_left = 2.5
			var zone := GroundZone.new({"radius": smoke_radius, "duration": smoke_left, "tick": 10.0, "damage_mult": 0.0,
					"owner": "player", "visual": "rog_smoke"}, smoke_at, 0.0)
			zone.owner = me
			me.world.spawn_zone(zone)
			return true
		"rog_m2":
			var target := _in_front(CROSS_REACH, 36.0)
			var to: Vector2 = me.position + me.attack_aim * CROSS_MISS
			if target != null:
				_face(target.position)
				to = _behind(target)
				skill["range"] = me.position.distance_to(target.position)
			else:
				skill["range"] = CROSS_MISS
			_dash = {"from": me.position, "to": _landing(_run_line(me.position, to)), "face": target}
		"rog_anchor_dash":
			anchor_time = 0.0
			var to := anchor_at
			var target := anchor_target
			if me.position.distance_to(to) > 4.0:
				_face(to)
			if target != null and target.alive:
				to += me.attack_aim * (float(target.radius) + PlayerSim.RADIUS + BACK_GAP)
			anchor_target = null
			skill["range"] = me.position.distance_to(to)
			_dash = {"from": me.position, "to": _landing(_run_line(me.position, to)), "face": target}
	return false


func move(delta: float) -> bool:
	if me.dodging:
		_roll(delta)
		return true
	var id := String(me.current_skill.get("id", ""))
	if not _dash.is_empty():
		me.velocity = Vector2.ZERO
		if me.state == PlayerSim.AttackState.ACTIVE:
			var done := clampf(me.state_time / float(me.current_skill["active"]), 0.0, 1.0)
			me.position = (_dash["from"] as Vector2).lerp(_dash["to"], done)
		else:
			me.position = _dash["to"]
			var face: Object = _dash["face"]
			if face != null and face.alive and me.state != PlayerSim.AttackState.IDLE:
				_face(face.position)
			_dash = {}
		return true
	if id == "rog_dance" and me.state in [PlayerSim.AttackState.WINDUP, PlayerSim.AttackState.ACTIVE]:
		_dance(delta)
		return true
	return false


func untouchable() -> bool:
	if _hop.is_empty() or me.state != PlayerSim.AttackState.ACTIVE or String(me.current_skill.get("id", "")) != "rog_dance":
		return false
	var p := _phase()
	return int(_hop["k"]) == me._strike_index and p >= HOP.x and p <= HOP.y


## Sin cuerpo para los demás: se atraviesa.
func bodiless() -> bool:
	return me.dodging or not _dash.is_empty() or untouchable()


func dodged() -> void:
	_dash = {}
	me.clip_started.emit("rog_roll", 0.0)


func evaded(source: Vector2) -> void:
	if not me.dodging or me.dodge_time > PERFECT:
		return
	var best: Object = null
	var near := 110.0
	for target: Object in me.world.get_living_targets(me):
		var distance: float = target.position.distance_to(source)
		if distance < near:
			near = distance
			best = target
	if best != null:
		me._open_target(best)
		perfect_count += 1


func roll_hit(target: Object, skill: Dictionary, hit: Dictionary) -> void:
	var rear := is_rear(target)
	skill["rear"] = rear
	if rear:
		hit["critical"] = true
		if String(skill["id"]) == "rog_throat":
			hit["mult"] *= 1.3
	if String(skill["id"]) == "rog_dance":
		var id := target.get_instance_id()
		if stacks.has(id):
			hit["mult"] += VENOM_POP * int(stacks[id]["count"])
			stacks.erase(id)


func after_hit(target: Object, skill: Dictionary, _dealt: float, _critical: bool) -> void:
	_last_hit = target
	var id := String(skill["id"])
	if bool(skill.get("rear", false)):
		rear_count += 1
		me._gain_resource(float(me.class_def.get("rear_energy", 6)))
	if id == "rog_anchor":
		anchor_target = target
	if not target.alive:
		if id == "rog_throat":
			me.cooldowns.erase("rog_throat")
		return
	if venom_left > 0:
		venom_left -= 1
		var key := target.get_instance_id()
		var entry: Dictionary = stacks.get(key, {"target": target, "count": 0, "left": 0.0})
		entry["count"] = mini(VENOM_HITS, int(entry["count"]) + 1)
		entry["left"] = STACK_TIME
		stacks[key] = entry
		if target.has_method("apply_status"):
			target.apply_status("poison", STACK_TIME, VENOM_DPS * int(entry["count"]) * me.pvp_tuning("damage") * (me.versus_mult(target) if target is PlayerSim else 1.0), me.position)
		if int(entry["count"]) >= VENOM_HITS:
			me._open_target(target)
			stacks.erase(key)
	if exit_time > 0.0 and not bool(skill.get("guarded", false)):
		exit_time = 0.0
		me._open_target(target)


func projectile_ended(projectile: ProjectileSim) -> void:
	if String(projectile.skill.get("id", "")) != "rog_anchor" or not me.alive:
		return
	anchor_time = ANCHOR_TIME
	anchor_at = anchor_target.position if anchor_target != null else _solid(projectile.position.clamp(
			me.world.bounds.position + Vector2.ONE * PlayerSim.RADIUS, me.world.bounds.end - Vector2.ONE * PlayerSim.RADIUS))


## Está en el arco trasero del blanco.
func is_rear(target: Object) -> bool:
	var facing: Variant = target.get("facing")
	if facing == null or me.position.distance_squared_to(target.position) < 1.0:
		return false
	var half := deg_to_rad(float(me.class_def.get("rear_arc", 140.0)) * 0.5)
	return (facing as Vector2).angle_to(target.position - me.position) <= half \
			and (facing as Vector2).angle_to(target.position - me.position) >= -half


func view(out: Dictionary) -> void:
	var backs: Array = []
	var marks: Array = []
	if me.world != null:
		for target: Object in me.world.get_living_targets(me):
			var distance: float = me.position.distance_to(target.position)
			if distance <= 140.0 and target.get("facing") != null:
				var height: Variant = target.get("z")
				backs.append({"position": [target.position.x, target.position.y], "z": float(height) if height != null else 0.0,
						"facing": [target.facing.x, target.facing.y], "radius": float(target.radius),
						"inside": is_rear(target) and distance <= 60.0 + float(target.radius)})
			var key := target.get_instance_id()
			if stacks.has(key):
				marks.append({"position": [target.position.x, target.position.y], "count": int(stacks[key]["count"])})
	out["kit"] = {"backs": backs, "stacks": marks, "venom": venom_left, "hidden": hidden, "perfect": perfect_count,
			"rear": rear_count, "anchor": [anchor_at.x, anchor_at.y] if anchor_time > 0.0 else [], "anchor_time": anchor_time,
			"anchor_stuck": anchor_target != null}
	if _step_target != null and me.state == PlayerSim.AttackState.WINDUP and String(me.current_skill.get("id", "")) == "rog_shadow_step":
		var spot := _behind(_step_target)
		out["kit"]["step"] = [spot.x, spot.y]
	if anchor_time > 0.0:
		for slot: String in out["skills"]:
			if String(me.loadout[slot]["id"]) == "rog_anchor":
				out["skills"][slot]["name"] = "VOLAR"
				out["skills"][slot]["cooldown"] = 0.0


# --- Interior ----------------------------------------------------------------

## Voltereta: como la esquiva de siempre, pero atravesando cuerpos (no columnas ni muros).
func _roll(delta: float) -> void:
	var mob := me.mobility()
	me.velocity = me.dodge_dir * float(mob["distance"]) / float(mob["duration"])
	var bounds: Rect2 = me.world.bounds.grow(-PlayerSim.RADIUS)
	me.position = (me.position + me.velocity * delta).clamp(bounds.position, bounds.end)
	me.position = _solid(me.position)
	if me.dodge_time >= float(mob["duration"]) - 0.0001:
		me.dodging = false
		me.position = me.world.resolve_position(me.position, PlayerSim.RADIUS)
		me.velocity = me.dodge_dir * PlayerSim.MOVE_SPEED if me.move_input.length_squared() > 0.0001 else Vector2.ZERO
		me.dodge_ended.emit()


func _phase() -> float:
	var interval := float(me.current_skill["strikes"]["interval"])
	return me.state_time - float(me._strike_index - 1) * interval


## Antes del primer corte salta a por el blanco; después, entre corte y corte, al siguiente (o rodea al mismo).
func _dance(delta: float) -> void:
	me.velocity = Vector2.ZERO
	if me.state == PlayerSim.AttackState.WINDUP:
		var first := _near(DANCE_REACH, null)
		if first != null:
			_face(first.position)
			var left := maxf(delta, float(me.current_skill["windup"]) - me.state_time + delta)
			var dest := _landing(_beside(first, 0))
			me.position = me.position.lerp(dest, clampf(delta / left, 0.0, 1.0))
		return
	var p := _phase()
	var k := me._strike_index
	if p < HOP.x or k >= int(me.current_skill["strikes"]["count"]):
		return
	if _hop.is_empty() or int(_hop["k"]) != k:
		var next := _near(DANCE_REACH, _last_hit)
		if next == null:
			return
		_hop = {"k": k, "from": me.position, "to": _landing(_beside(next, k)), "target": next}
	if p <= HOP.y:
		me.position = _solid(_around(_hop["from"], _hop["to"], (_hop["target"] as Object).position, clampf((p - HOP.x) / (HOP.y - HOP.x), 0.0, 1.0)))
	else:
		me.position = _hop["to"]
	_face((_hop["target"] as Object).position)


## Sitio de corte junto a `target`: por su espalda, alternando lados.
func _beside(target: Object, k: int) -> Vector2:
	var facing: Vector2 = target.facing
	var side := 0.0 if k == 0 else (0.75 if k % 2 == 1 else -0.75)
	return target.position - facing.rotated(side) * (float(target.radius) + PlayerSim.RADIUS + DANCE_GAP)


## El salto de un lado a otro del mismo blanco lo rodea; en línea recta lo atravesaba. A otro blanco va directo.
func _around(from: Vector2, to: Vector2, center: Vector2, t: float) -> Vector2:
	var a := from - center
	var b := to - center
	var near := float(DANCE_GAP) + PlayerSim.RADIUS * 3.0
	if a.length() > near or b.length() > near:
		return from.lerp(to, t)
	return center + Vector2.from_angle(lerp_angle(a.angle(), b.angle(), t)) * lerpf(a.length(), b.length(), t)


func _behind(target: Object) -> Vector2:
	return target.position - (target.facing as Vector2) * (float(target.radius) + PlayerSim.RADIUS + BACK_GAP)


## Un sitio donde se puede estar, sin muros ni cuerpos (aparecer detrás de alguien pegado a una columna incluido).
func _landing(point: Vector2) -> Vector2:
	return _solid(me.world.resolve_position(point, PlayerSim.RADIUS)) if me.world != null else point


## El punto, fuera de columnas y muros.
func _solid(point: Vector2) -> Vector2:
	if me.world.grid != null:
		point = me.world.grid.push_out(point, PlayerSim.RADIUS)
	for i in 3:  # un muro son varios círculos pegados
		for obstacle: Dictionary in me.world.obstacles:
			var away: Vector2 = point - (obstacle["position"] as Vector2)
			var room := PlayerSim.RADIUS + float(obstacle["radius"])
			if away.length_squared() < room * room - 0.01:
				point = obstacle["position"] + (away.normalized() if away.length_squared() > 0.0001 else Vector2.RIGHT) * room
	return point


## Hasta dónde se llega en línea recta antes de chocar con una columna o un muro: las embestidas no los atraviesan.
func _run_line(from: Vector2, to: Vector2) -> Vector2:
	var steps := ceili(from.distance_to(to) / 4.0)
	var last := from
	for i in range(1, steps + 1):
		var point := from.lerp(to, float(i) / steps)
		if not _solid(point).is_equal_approx(point):
			return last
		last = point
	return to


func _face(point: Vector2) -> void:
	var to := point - me.position
	if to.length_squared() > 0.01:
		me.attack_aim = to.normalized()


func _targets() -> Array:
	return me.world.get_living_targets(me).filter(func(t: Object) -> bool:
		return (not t.has_method("aimable") or t.aimable()) and me._same_height(t))


## El blanco más centrado en la mira dentro de `reach`.
func _aimed(reach: float) -> Object:
	var best: Object = null
	var narrow := deg_to_rad(AIM_CONE)
	for target: Object in _targets():
		var to: Vector2 = target.position - me.position
		var angle := absf(me.aim_dir.angle_to(to))
		if to.length() <= reach + float(target.radius) and angle <= narrow:
			narrow = angle
			best = target
	return best


## El primero que hay en la línea de la mira.
func _in_front(reach: float, width: float) -> Object:
	var best: Object = null
	var near := reach
	for target: Object in _targets():
		var to: Vector2 = target.position - me.position
		var along := to.dot(me.attack_aim)
		if along > 0.0 and along - float(target.radius) <= near and absf(to.cross(me.attack_aim)) <= width + float(target.radius):
			near = along - float(target.radius)
			best = target
	return best


## El más cercano dentro de `reach`, evitando `skip` si hay otro.
func _near(reach: float, skip: Object) -> Object:
	var best: Object = null
	var near := reach
	var fallback: Object = null
	for target: Object in _targets():
		var distance: float = me.position.distance_to(target.position)
		if distance > reach:
			continue
		if target == skip:
			fallback = target
		elif distance < near:
			near = distance
			best = target
	return best if best != null else fallback
