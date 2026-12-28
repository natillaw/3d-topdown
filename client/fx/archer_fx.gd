extends ClassFx
## Efectos del arquero (verde bosque y oro pálido): arco que se tensa, flechas con estela fina, las que se quedan
## clavadas 3 s, el anillo del punto perfecto en el cursor, marca, cepos, lluvia y cuerda del gancho.

const PX := 1.0 / 40.0
const DIR := "res://assets/models/lowpoly/arrow.glb"
const STUCK := 28       # flechas clavadas como mucho
const STUCK_TIME := 3.0
const GOLD := Color("ffe6a3")
const GREEN := Color("8eca37")
const DEEP := Color("3c8a37")
const PALE := Color("fff6d7")
const GREY := Color("8a919c")
const RAMP := ["fx_core", "grass_light", "foliage"]
const LIFT := 0.3       # las flechas se dibujan a la altura del pecho (1,3 m) aunque el servidor las lleve a 1 m
const DARK := Color("2e141c")
const WARN := Color("e0624a")
const STEEL := Color("a9b5c8")
const RUST := Color("5c6780")
const ACCENT := Color("c22b26")
const TRAP_R := 0.5      # radio de las mandíbulas abiertas
const PREY := 16.0       # medio cuerpo (px): la zona pintada es donde de verdad salta
const RAIN_SIZE := Vector3(2.6, 1.5, 2.6)  # las de la lluvia, gruesas: a tamaño de juego se las ve caer
const HELD := 1.6        # segundos que se ve la trampa cerrada en las piernas del preso
const TRAILS := {  # visual -> [color, ancho, largo, corazón]
	"arc_quick": [Color("e8b136"), 0.07, 0.9, Color("fff0c0")], "arc_weak": [Color("c4995b"), 0.055, 0.5, Color("e6d2a6")],
	"arc_normal": [Color("e8b136"), 0.09, 1.2, PALE], "arc_perfect": [Color("ffaf35"), 0.2, 2.8, Color.WHITE],
	"arc_pierce": [Color("e8b136"), 0.18, 2.4, PALE], "arc_grapple": [DEEP, 0.05, 0.3, GREEN],
}

static var _materials := {}
static var _meshes := {}

var _gear: ArcherGear
var _ring: Node3D
var _ring_in: MeshInstance3D
var _ring_out: MeshInstance3D
var _mark: Node3D
var _pips: Array[MeshInstance3D] = []
var _rope: MeshInstance3D
var _anchor := Vector3.ZERO
var _roped := false
var _stuck: Array[Dictionary] = []  # {node, age, from, to, fall}
var _next := 0
var _traps := {}                    # id -> Node3D
var _rains := {}                    # id -> impactos ya dibujados
var _rims := {}                     # id -> aro de la lluvia
var _seen := {}                     # id de flecha terminada ya dibujada
var _was_perfect := false
var _star: Node3D                   # destello del tensado perfecto, en la punta de la flecha
var _star_age := 0.0
var _held: Node3D                   # cepo cerrado sobre quien lo pisó
var _held_left := 0.0
var _prey: Node3D                    # a quién atrapó, según el servidor
var _rng := RandomNumberGenerator.new()  # solo presentación
var _total := 0.0                   # daño que lleva la lluvia, en un solo número
var _total_left := 0.0
var _total_label: Label3D
var _flash_wait := 0.0              # hasta el siguiente destello grande de la lluvia
var _mute: Fighter                  # a quien hay que quitarle el destello de este tic
var _broken: Node3D                 # anillo roto del cursor cuando no queda pulso
var _warn: Label3D
var _warned := false                # el aviso escrito sale solo la primera vez
var _refunds := 0
var _winded := false
var _clock := 0.0


func _ready() -> void:
	_ring = Node3D.new()
	_ring_out = _part(_torus(0.20, 0.25), GOLD, true)
	_ring_in = _part(_torus(0.93, 1.0), PALE, true)
	_ring.add_child(_ring_out)
	_ring.add_child(_ring_in)
	_ring.visible = false
	add_child(_ring)

	_mark = Node3D.new()
	_mark.add_child(_part(_torus(0.55, 0.62), GOLD))
	for i in 4:
		var tick := _part(_box(Vector3(0.07, 0.02, 0.34)), GOLD)
		var turn := Basis(Vector3.UP, TAU * i / 4.0 + PI / 4.0)
		tick.transform = Transform3D(turn, turn * Vector3(0, 0, 0.66))
		_mark.add_child(tick)
	for i in 5:
		var pip := _part(_box(Vector3(0.16, 0.16, 0.16)), GREY, true)
		_mark.add_child(pip)
		_pips.append(pip)
	_mark.visible = false
	add_child(_mark)

	_broken = Node3D.new()
	for spec: Array in [[0.2, 0.2], [1.5, 0.12], [2.7, 0.24], [4.1, 0.1], [5.1, 0.17]]:  # trozos desiguales
		var piece := _part(_box(Vector3(spec[1], 0.02, 0.075)), WARN, true)
		var turn := Basis(Vector3.UP, spec[0])
		piece.transform = Transform3D(turn, turn * Vector3(0, 0, 0.3 + 0.05 * sin(spec[0] * 3.0)))
		_broken.add_child(piece)
	_broken.visible = false
	add_child(_broken)

	# Destello del perfecto: estrella de cuatro puntas, que no se parece a ningún impacto.
	_star = Node3D.new()
	for layer: Array in [[DARK, 0.11, 0.66, -0.02], [PALE, 0.065, 0.56, 0.0]]:
		for i in 4:
			var ray := _part(_cone(layer[1], layer[2]), layer[0])
			var turn := Basis(Vector3.BACK, TAU * i / 4.0)
			var length: float = layer[2] * (1.0 if i % 2 == 0 else 0.7)
			ray.transform = Transform3D(turn * Basis.from_scale(Vector3(1, length / float(layer[2]), 0.3)),
					turn * Vector3(0, length / 2.0, 0) + Vector3(0, 0, layer[3]))
			_star.add_child(ray)
	var core := _part(_box(Vector3(0.17, 0.17, 0.05)), Color.WHITE)
	core.position.z = 0.03
	core.rotation.z = PI / 4.0
	_star.add_child(core)
	_star.visible = false
	add_child(_star)

	_rope = _part(_box(Vector3(0.022, 0.022, 1.0)), Color("c4995b"))
	_rope.visible = false
	add_child(_rope)


func _exit_tree() -> void:
	if is_instance_valid(_total_label):
		_total_label.queue_free()
	if is_instance_valid(_warn):
		_warn.queue_free()
	if is_instance_valid(_gear):
		_gear.queue_free()


# --- Eventos --------------------------------------------------------------------

func event(e: Dictionary) -> bool:
	match String(e["t"]):
		"clip":
			return true  # sin estela de espada
		"hit":
			if e["id"] == "arc_rain":
				_rain_hit(e)
				if e["finisher"]:
					_payoff(e, false)
				return true
			if e["id"] == "arc_pierce" and e["finisher"]:
				_payoff(e, true)
				return true  # su número es el grande
			return false
		"strike":
			var feet := Vector3(e["pos"][0] * PX, e["z"] * PX, e["pos"][1] * PX)
			var dir := Vector3(e["dir"][0], 0, e["dir"][1])
			match String(e["id"]):
				"arc_blast":
					fx.art.shockwave(feet + dir * 0.9, 1.8, RAMP, 0.35)
					fx.art.impact(feet + dir * 0.6 + Vector3.UP * 0.2, "gold", 1.2)
					fx.shake(0.07)
					_stick(feet + dir * 0.7, (dir * 0.5 + Vector3.DOWN).normalized(), 0.6, _bow_at())
				"arc_pierce":
					fx.art.thrust(_bow_at(), dir, 2.4, RAMP, 0.30, 0.18)
					fx.art.dust(feet, 0.9)
					fx.shake(0.05)
				"arc_rain":
					_stick(_bow_at() + Vector3.UP * 3.5, Vector3.UP, 0.16, _bow_at())  # la que sube al cielo
					fx.art.impact(_bow_at(), RAMP, 0.45)
				"arc_mark", "arc_snare":
					fx.art.impact(feet + Vector3.UP * 1.3 + dir * 0.4, RAMP, 0.45)
			return true
	return false


# --- Cada tick ------------------------------------------------------------------

func tick(view: Dictionary, _foe: Dictionary, delta: float) -> void:
	_equip()
	_tick_stuck(delta)
	_tick_total(delta)
	var kit: Dictionary = view.get("kit", {})
	if kit.is_empty():
		return
	_tick_ring(kit)
	_tick_pulse(kit, delta)
	_tick_mark(kit)
	_tick_rope(kit)
	_tick_traps(kit)
	_tick_held(delta)
	_tick_rains(kit)
	for gone: Dictionary in kit["ended"]:
		if not _seen.has(gone["id"]):
			_seen[gone["id"]] = true
			_ended(gone)
	if _seen.size() > 200:
		_seen.clear()


## Cambia el arco quieto que puso el Fighter por el equipo completo (palas, cuerda, flecha y carcaj).
func _equip() -> void:
	if is_instance_valid(_gear) or fighter.class_id != "archer" or not fighter.is_inside_tree():
		return
	for child in fighter.skeleton.get_children():
		if child is BoneAttachment3D:
			fighter.skeleton.remove_child(child)
			child.queue_free()
	fighter.sword = null
	_gear = ArcherGear.arm(fighter)


func _bow_at() -> Vector3:
	if is_instance_valid(_gear):
		return _gear._bone_world(_gear._left).origin
	return fighter.position + Vector3.UP * 1.1


## El anillo se cierra sobre el cursor: cuando toca el de dentro, se suelta.
func _tick_ring(kit: Dictionary) -> void:
	var arena := get_parent()
	var reticle: Node3D = arena.get("_reticle") if arena != null else null
	_ring.visible = bool(kit["drawing"]) and float(kit["held"]) >= 0.17 and reticle != null
	if not _ring.visible:
		_was_perfect = false
		_star.visible = false
		return
	var held := float(kit["held"])
	var window: Array = kit["window"]
	var perfect := held >= float(window[0]) - 0.001 and held <= float(window[1]) + 0.001
	var u := clampf(held / maxf(float(window[0]), 0.01), 0.0, 1.0)
	_ring.position = reticle.position + Vector3.UP * 0.06
	var size := lerpf(1.25, 0.25, u)
	_ring_in.scale = Vector3(size, 1.0, size)
	_ring_in.material_override = _material(PALE if u < 1.0 else (GOLD if perfect else GREY), true)
	_ring_in.visible = held <= float(window[1]) + 0.001
	var pulse := 1.45 + sin(held * 40.0) * 0.12 if perfect else 1.0
	_ring_out.scale = Vector3(pulse, 1.0, pulse)
	_ring_out.material_override = _material(PALE if perfect else (GREEN if u < 1.0 else GREY), true)
	if perfect and not _was_perfect:
		_star_age = 0.0
		fighter.flash(GOLD, 0.1)
		fx.art.shockwave(fighter.position, 1.1, "gold", 0.25, false)
	_was_perfect = perfect
	_star.visible = perfect
	if perfect:
		_star_age += get_process_delta_time()
		var tip := _bow_at() + Vector3.UP * 0.3
		if is_instance_valid(_gear) and _gear._nocked.visible:
			tip = _gear._nocked.global_transform * Vector3(0, 0.66, 0)
		var pop := 1.0 + 0.7 * maxf(0.0, 1.0 - _star_age / 0.07)  # entra de golpe y se asienta
		_star.transform = Transform3D(fx.art.view_basis * Basis(Vector3.BACK, _star_age * 2.5) * Basis.from_scale(Vector3.ONE * pop),
				tip + fx.art.view_basis.z * 0.7)


## El pulso se nota sin mirar la barra: sin él tiembla el arco y el cursor sale roto; un perfecto lo devuelve con
## un latido en el arco y en la barra.
func _tick_pulse(kit: Dictionary, delta: float) -> void:
	_clock += delta
	var winded := bool(kit["winded"])
	var arena := get_parent()
	var reticle: Node3D = arena.get("_reticle")
	var bar: Control = arena.get("hud")._bars["rage"] if arena.get("hud") != null else null
	_broken.visible = winded and reticle != null
	if _broken.visible:
		_broken.position = reticle.position + Vector3.UP * 0.08
		_broken.rotation.y = sin(_clock * 23.0) * 0.12
		_ring.visible = false
	if is_instance_valid(_gear):
		_gear.tremble = 1.0 if winded else 0.0
	if winded and not _winded and not _warned:
		_warned = true
		_warn = fx._label(56, 24)
		_warn.text = "Sin pulso: respira"
		_warn.modulate = WARN
		var tween := create_tween()
		tween.tween_interval(1.4)
		tween.tween_property(_warn, "modulate:a", 0.0, 0.3)
		tween.parallel().tween_property(_warn, "outline_modulate:a", 0.0, 0.3)
		tween.tween_callback(_warn.queue_free)
	if is_instance_valid(_warn):
		_warn.position = fighter.position + Vector3.UP * 2.4
	if bar != null and winded:
		bar.modulate = Color.WHITE.lerp(Color(1.9, 0.6, 0.5), 0.5 + 0.5 * sin(_clock * 11.0))
	elif bar != null and _winded:
		bar.modulate = Color.WHITE
	_winded = winded
	if int(kit["refunds"]) > _refunds:
		fx.art.impact(_bow_at(), "gold", 0.8)
		if bar != null:
			bar.pivot_offset = bar.size / 2.0
			bar.modulate = Color(2.4, 2.2, 1.3)
			bar.scale = Vector2(1.06, 1.5)
			var pop := create_tween()
			pop.tween_property(bar, "modulate", Color.WHITE, 0.4)
			pop.parallel().tween_property(bar, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_refunds = int(kit["refunds"])


func _tick_mark(kit: Dictionary) -> void:
	var mark: Dictionary = kit["mark"]
	_mark.visible = not mark.is_empty()
	if not _mark.visible:
		return
	var at: Array = mark["position"]
	_mark.position = Vector3(at[0] * PX, 0.06, at[1] * PX)
	var right := Basis(Vector3.UP, deg_to_rad(45.0)).x
	for i in _pips.size():
		_pips[i].position = Vector3.UP * 2.35 + right * (i - 2) * 0.28
		_pips[i].rotation = Vector3(PI / 4.0, PI / 4.0, 0)
		_pips[i].material_override = _material(GOLD if i < int(mark["stacks"]) else GREY, true)


func _tick_rope(kit: Dictionary) -> void:
	var live := false
	for node: Node in get_parent().get("world_fx").get_children():
		if node.has_meta("grapple") and not node.is_queued_for_deletion():
			live = true
			_anchor = (node.get_child(0) as Node3D).global_position
	_roped = live or (_roped and bool(kit["gliding"]))  # el rebufo también desliza, pero sin cuerda
	_rope.visible = _roped
	if not _rope.visible:
		return
	var from := _bow_at()
	var along := _anchor - from
	if along.length() < 0.2:
		_rope.visible = false
		return
	_rope.transform = Transform3D(Basis.looking_at(along.normalized(), Vector3.UP) * Basis.from_scale(Vector3(1, 1, along.length())),
			from + along * 0.5)


func _tick_traps(kit: Dictionary) -> void:
	var seen := {}
	for trap: Dictionary in kit["traps"]:
		var id: int = trap["id"]
		seen[id] = true
		var node: Node3D = _traps.get(id)
		if node == null:
			node = _trap_node()
			(node.get_node("Zone") as Node3D).scale = Vector3.ONE * (float(trap["radius"]) + PREY) * PX
			_traps[id] = node
			add_child(node)
			var from := _bow_at()
			var to := Vector3(trap["position"][0] * PX, trap["z"] * PX + 0.04, trap["position"][1] * PX)
			node.position = from
			create_tween().tween_method(func(u: float) -> void:
					if is_instance_valid(node):
						node.position = from.lerp(to, u) + Vector3.UP * sin(u * PI) * 1.2, 0.0, 1.0, 0.25)
		# Armándose va en gris y sin zona; armado se abre del todo, con la placa roja y la zona pintada.
		var armed := bool(trap["armed"])
		(node.get_node("Zone") as Node3D).visible = armed
		(node.get_node("Plate") as MeshInstance3D).material_override = _material(ACCENT if armed else RUST)
		for jaw: String in ["JawA", "JawB"]:
			var half := node.get_node(jaw) as Node3D
			half.rotation.x = lerpf(half.rotation.x, 0.0 if armed else (-1.0 if jaw == "JawA" else 1.0), 0.3)
	for id: int in _traps.keys():
		if not seen.has(id):
			(_traps[id] as Node3D).queue_free()
			_traps.erase(id)


## Una mandíbula dentada: medio aro en el suelo, hacia +Z (`side` 1) o -Z, que gira sobre el eje X para cerrarse.
func _jaw(side: float) -> Node3D:
	var jaw := Node3D.new()
	for i in 6:
		var angle := PI * (i + 0.5) / 6.0
		var at := Vector3(cos(angle), 0.0, sin(angle) * side) * TRAP_R
		var turn := Basis(Vector3.UP, -atan2(at.z, at.x) - PI / 2.0)
		for layer: Array in [[DARK, Vector3(0.31, 0.06, 0.17), 0.0], [STEEL, Vector3(0.27, 0.07, 0.11), 0.02]]:
			var bar := _part(_box(layer[1]), layer[0])
			bar.transform = Transform3D(turn, at + Vector3.UP * float(layer[2]))
			jaw.add_child(bar)
	for i in 5:
		var angle := PI * (i + 1.0) / 6.0
		var at := Vector3(cos(angle), 0.0, sin(angle) * side) * TRAP_R
		for layer: Array in [[DARK, 0.095, 0.31], [PALE, 0.065, 0.28]]:
			var tooth := _part(_cone(layer[1], layer[2]), layer[0])
			var lean := Basis(Vector3.UP.cross(-at.normalized()).normalized(), 0.35)  # hacia el centro
			tooth.transform = Transform3D(lean, at + lean * Vector3(0, float(layer[2]) / 2.0, 0))
			jaw.add_child(tooth)
	return jaw


func _trap_node() -> Node3D:
	var node := Node3D.new()
	var a := _jaw(1.0)
	a.name = "JawA"
	node.add_child(a)
	var b := _jaw(-1.0)
	b.name = "JawB"
	node.add_child(b)
	var bed := _part(_box(Vector3(TRAP_R * 2.5, 0.04, 0.12)), DARK)  # el muelle, con las orejas fuera del aro
	node.add_child(bed)
	var plate := _part(_cone(0.2, 0.08), ACCENT)
	plate.name = "Plate"
	plate.position.y = 0.05
	node.add_child(plate)
	var zone := Node3D.new()
	zone.name = "Zone"
	for i in 12:
		var turn := Basis(Vector3.UP, TAU * i / 12.0)
		for layer: Array in [[DARK, Vector3(0.34, 0.01, 0.13), 0.0], [GOLD, Vector3(0.3, 0.012, 0.08), 0.008]]:
			var dash := _part(_box(layer[1]), layer[0])
			dash.transform = Transform3D(turn, turn * Vector3(0, layer[2], 1.0))  # radio 1: se escala al de la zona
			zone.add_child(dash)
	node.add_child(zone)
	return node


## Salta: las mandíbulas se cierran en las piernas de quien lo pisó y se quedan con él mientras sigue abierto.
func _spring(at: Vector3, who: Dictionary) -> void:
	_prey = get_parent().call("_fighter_of", who)
	if is_instance_valid(_held):
		_held.queue_free()
	_held = _trap_node()
	_held.get_node("Zone").free()
	_held.position = at
	add_child(_held)
	_held_left = HELD
	var tween := _held.create_tween().set_parallel()
	tween.tween_property(_held.get_node("JawA"), "rotation:x", -1.25, 0.07)
	tween.tween_property(_held.get_node("JawB"), "rotation:x", 1.25, 0.07)
	var shout: Label3D = fx._label(72, 30)
	shout.text = "¡Preso!"
	shout.modulate = GOLD
	shout.position = at + Vector3.UP * 2.6
	var fade := create_tween()
	fade.tween_interval(0.9)
	fade.tween_property(shout, "modulate:a", 0.0, 0.3)
	fade.parallel().tween_property(shout, "outline_modulate:a", 0.0, 0.3)
	fade.tween_callback(shout.queue_free)


func _tick_held(delta: float) -> void:
	if not is_instance_valid(_held):
		return
	if _prey != null and _held.position.distance_to(_prey.position) < 1.6:  # si se arrastra, la trampa va con él
		_held.position = Vector3(_prey.position.x, _prey.position.y + 0.12, _prey.position.z)
	_held_left -= delta
	if _held_left <= 0.0:
		_held.queue_free()


func _tick_rains(kit: Dictionary) -> void:
	var seen := {}
	for rain: Dictionary in kit["rains"]:
		var id: int = rain["id"]
		seen[id] = true
		var center := Vector3(rain["position"][0] * PX, rain["z"] * PX, rain["position"][1] * PX)
		var radius: float = rain["radius"] * PX
		if not _rains.has(id):
			_rains[id] = 0
			_total = 0.0
			fx.art.telegraph_circle(center, radius, float(rain["delay"]) + 1.3, RAMP)
			var rim := Node3D.new()
			for spec: Array in [[0.935, 1.0, DARK], [0.9, 0.93, PALE]]:
				var band := _part(_torus(spec[0], spec[1]), spec[2])
				band.scale = Vector3(radius, radius * 0.25, radius)
				rim.add_child(band)
			rim.position = center + Vector3.UP * 0.05
			add_child(rim)
			_rims[id] = rim
		while _rains[id] < int(rain["done"]):
			_rains[id] += 1
			for i in 5:
				var spot := center + Vector3(radius, 0, 0).rotated(Vector3.UP, _rng.randf() * TAU) * sqrt(_rng.randf())
				_stick(spot, Vector3(0.12, -1.0, 0.05).normalized(), 1.1, spot + Vector3(-0.4, 3.4, -0.2), RAIN_SIZE, 0.22)
			fx.art.dust(center + Vector3(radius * 0.6, 0, 0).rotated(Vector3.UP, _rng.randf() * TAU), 0.45, "dust", 2)
	for id: int in _rains.keys():
		if not seen.has(id):
			_rains.erase(id)
			(_rims[id] as Node3D).queue_free()
			_rims.erase(id)


## Remate sobre un abierto: pausa larga, sacudida, estallido de oro con esquirlas y un rótulo enorme.
func _payoff(e: Dictionary, numbered: bool) -> void:
	var victim: Node3D = get_parent().call("_opponent_of", fighter)
	var chest := victim.position + Vector3.UP * 1.1
	fx.art.impact(chest, "gold", 2.4)
	fx.art.shockwave(victim.position, 2.8, "gold", 0.45, false)
	fx.art.shockwave(victim.position, 1.6, "gold", 0.3, false)
	fx.art.dust(victim.position, 1.4)
	fx.shake(0.18)
	fighter.hitstop(0.14)
	if victim is Fighter:
		(victim as Fighter).hitstop(0.14)
		(victim as Fighter).flash(GOLD, 0.16)
	# Esquirlas largas que salen en abanico, de cara a la cámara.
	var view := get_viewport().get_camera_3d().global_basis
	for i in 10:
		var way := view * Vector3(cos(TAU * i / 10.0), sin(TAU * i / 10.0), 0.0)
		var ray := Node3D.new()
		var length := 1.1 if i % 2 == 0 else 0.7
		ray.add_child(_part(_box(Vector3(0.16, 0.05, length)), DARK))
		var light := _part(_box(Vector3(0.09, 0.09, length * 0.9)), GOLD)
		light.position += view.z * 0.06
		ray.add_child(light)
		ray.basis = Basis.looking_at(way, view.z)
		ray.position = chest + way * 0.45 + view.z * 0.6
		add_child(ray)
		var tween := ray.create_tween()
		tween.tween_property(ray, "position", ray.position + way * 1.25, 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.parallel().tween_property(ray, "scale", Vector3(0.1, 0.1, 0.5), 0.34).set_ease(Tween.EASE_IN)
		tween.tween_callback(ray.queue_free)
	var shout: Label3D = fx._label(170, 48)
	shout.text = "¡%d!" % roundi(e["damage"]) if numbered else "¡REMATE!"
	shout.modulate = GOLD
	shout.outline_modulate = DARK
	shout.position = victim.position + Vector3.UP * (2.45 if numbered else 3.0)  # sobre el total de la lluvia
	shout.scale = Vector3.ONE * 1.7
	var grow := shout.create_tween()
	grow.tween_property(shout, "scale", Vector3.ONE, 0.16)
	grow.tween_interval(0.55)
	grow.tween_property(shout, "position", shout.position + Vector3.UP * 0.5, 0.25)
	grow.parallel().tween_property(shout, "modulate:a", 0.0, 0.25)
	grow.parallel().tween_property(shout, "outline_modulate:a", 0.0, 0.25)
	grow.tween_callback(shout.queue_free)
	if numbered:
		fx._count(victim, e["damage"])


## Cada impacto de la lluvia: una chispa pequeña, un destello grande cada 0,4 s como mucho y un solo total.
func _rain_hit(e: Dictionary) -> void:
	var target: Node3D = get_parent().call("_opponent_of", fighter)
	var chest := target.position + Vector3.UP * _rng.randf_range(0.8, 1.4)
	if _flash_wait <= 0.0:
		_flash_wait = 0.4
		fx.art.impact(chest, RAMP, 0.55)
	else:
		fx.art.impact(chest, RAMP, 0.28)
		_mute = target as Fighter
	if _total_label == null:
		_total_label = fx._label(88, 30)
	_total += float(e["damage"])
	_total_left = 1.0
	_total_label.text = "%d" % roundi(_total)


func _tick_total(delta: float) -> void:
	_flash_wait = maxf(0.0, _flash_wait - delta)
	if _mute != null:
		_mute.flash(Color.WHITE, 0.0001)  # se apaga en este mismo cuadro
		_mute = null
	if _total_label == null:
		return
	_total_left -= delta
	_total_label.visible = _total_left > 0.0
	if _total_label.visible:
		var target: Node3D = get_parent().call("_opponent_of", fighter)
		_total_label.position = target.position + Vector3.UP * 2.15
		_total_label.scale = Vector3.ONE * (0.95 + 0.5 * maxf(0.0, _total_left - 0.88) / 0.12)
		var alpha := clampf(_total_left / 0.3, 0.0, 1.0)
		_total_label.modulate = Color(1, 1, 1, alpha)
		_total_label.outline_modulate = Color(DARK, alpha)


## Una flecha que acabó: se queda clavada donde dio.
func _ended(gone: Dictionary) -> void:
	var at := Vector3(gone["position"][0] * PX, gone["z"] * PX, gone["position"][1] * PX)
	var dir := Vector3(gone["direction"][0], 0, gone["direction"][1])
	match String(gone["surface"]):
		"ground":
			var tip := at + dir * 0.35
			tip.y = 0.02
			var down := (dir * 0.8 + Vector3.DOWN * 0.6).normalized()
			_stick(tip, down, STUCK_TIME, at + Vector3.UP * (1.0 + LIFT) - dir * 0.4)  # cae desde donde volaba
			fx.art.dust(tip, 0.45, "dust", 2)
		"wall":
			var tip := at + Vector3.UP * (1.0 + LIFT) + dir * 0.12
			_stick(tip, (dir + Vector3.DOWN * 0.12).normalized(), STUCK_TIME)
			fx.art.impact(tip - dir * 0.2, "dust", 0.5)
		"trap":
			_spring(at, gone.get("prey", {}))
			fx.art.impact(at + Vector3.UP * 0.5, "gold", 1.3)
			fx.art.shockwave(at, 1.3, "gold", 0.3, false)
			fx.shake(0.06)


## Flecha clavada con la punta en `tip` mirando a `dir`. Con `from`, antes cae desde allí.
func _stick(tip: Vector3, dir: Vector3, seconds: float, from := Vector3.INF, size := Vector3.ONE, fall := 0.14) -> void:
	var item: Dictionary
	if _stuck.size() < STUCK:
		var node := _arrow()
		var streak := _part(_box(Vector3(0.022, 0.8, 0.022)), PALE)  # la estela solo se ve mientras cae
		streak.name = "Streak"
		streak.position.y = -0.4
		node.add_child(streak)
		add_child(node)
		item = {"node": node}
		_stuck.append(item)
	else:
		item = _stuck[_next % STUCK]
		_next += 1
	var across := dir.cross(Vector3.UP)
	across = across.normalized() if across.length_squared() > 0.001 else Vector3.RIGHT
	var basis := Basis(across, dir, across.cross(dir).normalized())  # la punta de la flecha es su +Y
	var node: Node3D = item["node"]
	var to := tip - dir * 0.68 * size.y
	node.transform = Transform3D(basis, to if from == Vector3.INF else from)
	node.scale = size
	item["size"] = size
	item["fall"] = fall
	node.visible = true
	item["age"] = 0.0
	item["life"] = seconds
	item["from"] = from
	item["to"] = to


func _tick_stuck(delta: float) -> void:
	for item: Dictionary in _stuck:
		var node: Node3D = item["node"]
		if not node.visible:
			continue
		item["age"] = float(item["age"]) + delta
		var age: float = item["age"]
		var falling: bool = item["from"] != Vector3.INF and age < float(item["fall"])
		(node.get_node("Streak") as Node3D).visible = falling
		if item["from"] != Vector3.INF:
			node.position = (item["from"] as Vector3).lerp(item["to"], minf(1.0, age / float(item["fall"])))
		if age > float(item["life"]):
			node.visible = false
		else:
			node.scale = (item["size"] as Vector3) * clampf((float(item["life"]) - age) / 0.3, 0.05, 1.0)


# --- Proyectiles ----------------------------------------------------------------

func make_projectile(data: Dictionary) -> Node3D:
	var visual := String(data["visual"])
	if not TRAILS.has(visual):
		return null
	var spec: Array = TRAILS[visual]
	var strong := visual in ["arc_perfect", "arc_pierce"]
	var dir := Vector3(data["direction"][0], 0, data["direction"][1])
	var holder := Node3D.new()
	var body := Node3D.new()
	holder.add_child(body)
	var arrow := _arrow()
	arrow.position.z = -0.45
	arrow.rotation.x = PI / 2.0  # la punta (+Y) al frente
	arrow.scale = Vector3(2.4, 1.35, 2.4) if strong else Vector3(1.8, 1.2, 1.8)
	body.add_child(arrow)
	var length: float = spec[2]
	var trails: Array[MeshInstance3D] = []
	for layer: Array in [[spec[0], spec[1], 0.03 if strong else 0.018], [spec[3], spec[1] * 0.45, 0.05 if strong else 0.03]]:
		var trail := _part(_box(Vector3.ONE), layer[0])
		trail.scale = Vector3(layer[1], layer[2], 0.1)
		trail.position.z = -0.45
		body.add_child(trail)
		trails.append(trail)
	# Sale de donde está de verdad el arco (dibujo) y en un momento coge su camino, a la altura del pecho.
	var server := Vector3(data["position"][0] * PX, data["z"] * PX + 1.0, data["position"][1] * PX)
	var bow := _bow_at()
	var off := bow - server
	off -= dir * off.dot(dir)  # solo de lado y en altura: la flecha nunca vuelve atrás
	var yaw := atan2(dir.x, dir.z)
	body.position = off.rotated(Vector3.UP, -yaw)
	# La estela crece desde el arco para no salir por la espalda.
	holder.tree_entered.connect(func() -> void:
			var tween := holder.create_tween().set_parallel()
			tween.tween_property(body, "position", Vector3(0, LIFT, 0), 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			for trail in trails:
				tween.tween_property(trail, "scale:z", length, length / 14.0)
				tween.tween_property(trail, "position:z", -0.45 - length / 2.0, length / 14.0), CONNECT_ONE_SHOT)
	if visual == "arc_grapple":
		holder.set_meta("grapple", true)
	var muzzle := bow + dir * 0.15
	if visual == "arc_perfect":
		# El disparo perfecto suena a la vista: fogonazo, lanza de luz y sacudida.
		fx.art.impact(muzzle, "gold", 0.7)
		fx.art.thrust(muzzle, dir, 2.2, "gold", 0.26, 0.2)
		fx.art.dust(fighter.position, 0.6)
		fx.shake(0.06)
	elif visual != "arc_grapple":
		fx.art.impact(muzzle, RAMP, 0.3)
	return holder


# --- Piezas ---------------------------------------------------------------------

func _arrow() -> Node3D:
	return (load(DIR) as PackedScene).instantiate() as Node3D


func _part(mesh: Mesh, color: Color, on_top := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(color, on_top)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _material(color: Color, on_top := false) -> StandardMaterial3D:
	var key := color.to_html() + str(on_top)
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		material.no_depth_test = on_top and color.a < 1.0
		_materials[key] = material
	return _materials[key]


static func _torus(inner: float, outer: float) -> Mesh:
	var key := "t%s/%s" % [inner, outer]
	if not _meshes.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = 48 if outer > 0.9 else 24
		mesh.ring_segments = 3
		_meshes[key] = mesh
	return _meshes[key]


static func _box(size: Vector3) -> Mesh:
	var key := "b%s" % size
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_meshes[key] = mesh
	return _meshes[key]


static func _cone(radius: float, height: float) -> Mesh:
	var key := "c%s/%s" % [radius, height]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 5
		mesh.rings = 1
		_meshes[key] = mesh
	return _meshes[key]
