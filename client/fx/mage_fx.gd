extends ClassFx
## Efectos del mago: los orbes que giran a su alrededor, el muro de hielo, el vórtice, el meteoro, el rayo y la cadena.
## Azul arcano y hielo; el fuego, solo en el meteoro. Solo dibuja lo que cuenta el servidor (view["kit"]).
## Pocas piezas y materiales compartidos: nada de nubes de partículas.

const PX := 1.0 / 40.0
const DRY_BELOW := 20.0
const ORB_HEIGHT := 1.35
const ORB_RADIUS := 0.62
const ARCANE := [Color("f2fdff"), Color("63c8ff"), Color("2b4fc4")]  # núcleo, medio, borde
const FROST := [Color("ffffff"), Color("a9dcff"), Color("4b86c9")]

static var _materials := {}
static var _meshes := {}

var _orbs: Array[Node3D] = []
var _nodes := {}   # "muro:3" -> Node3D vivo mientras el servidor lo cuente
var _seen := {}    # destellos ya dibujados
var _time := 0.0
var _shield: Node3D
var _orb_count := 0
var _dry: Label3D


func _ready() -> void:
	for i in 3:
		var orb := Node3D.new()
		orb.add_child(_mesh("orb_core", _material("core", Color("e8fbff"))))
		orb.add_child(_mesh("orb_halo", _material("halo", Color(0.25, 0.65, 1.0, 0.45), true)))
		orb.visible = false
		add_child(orb)
		_orbs.append(orb)
	_dry = Label3D.new()
	_dry.text = "SIN MANÁ"
	_dry.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_dry.no_depth_test = true
	_dry.pixel_size = 0.005
	_dry.font_size = 44
	_dry.outline_size = 14
	_dry.modulate = Color("8fc4ff")
	_dry.outline_modulate = Color("0d1433")
	_dry.visible = false
	add_child(_dry)
	if fighter != null:
		_dress()


## Lo que lo distingue de lejos: sombrero de pico, esclavina y faldón. Cuelgan de sus huesos.
func _dress() -> void:
	var blue := ArtKit.material("holy_deep", Color(0.75, 0.75, 0.95), true)
	var dark := ArtKit.material("holy_deep", Color(0.45, 0.45, 0.68), true)
	var gold := ArtKit.material("gold", Color.WHITE, true)
	_hang("Head", [[_tube(0.3, 0.3, 0.025), dark, Vector3(0, 0.17, 0), 0.0], [_tube(0.125, 0.165, 0.06), gold, Vector3(0, 0.2, 0), 0.0],
			[_tube(0.055, 0.14, 0.24), blue, Vector3(0, 0.34, -0.01), -0.12], [_tube(0.0, 0.058, 0.2), blue, Vector3(0, 0.53, -0.08), -0.6]])
	_hang("spine_03", [[_tube(0.11, 0.3, 0.19), dark, Vector3(0, 0.13, -0.01), 0.0]])
	_hang("pelvis", [[_tube(0.165, 0.3, 0.5), blue, Vector3(0, -0.19, 0), 0.0], [_tube(0.297, 0.31, 0.05), gold, Vector3(0, -0.43, 0), 0.0],
			[_tube(0.18, 0.185, 0.07), gold, Vector3(0, 0.07, 0), 0.0]])


## `pieces`: [malla, material, sitio desde el hueso en reposo, inclinación].
func _hang(bone: String, pieces: Array) -> void:
	var skeleton := fighter.skeleton
	var id := skeleton.find_bone(bone)
	if id < 0:
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	skeleton.add_child(holder)
	var rest := skeleton.get_bone_global_rest(id)
	for piece: Array in pieces:
		var node := MeshInstance3D.new()
		node.mesh = piece[0]
		node.material_override = piece[1]
		node.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, piece[3]), rest.origin + piece[2])
		holder.add_child(node)


static func _tube(top: float, bottom: float, height: float) -> Mesh:
	var key := "tube %.3f %.3f %.3f" % [top, bottom, height]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 9
		mesh.rings = 0
		mesh.cap_top = top > 0.01 and height < 0.08
		mesh.cap_bottom = height < 0.08
		_meshes[key] = mesh
	return _meshes[key]


func event(e: Dictionary) -> bool:
	# Sus golpes no dejan estela ni tajo: los dibuja este guion.
	if e["t"] == "clip":
		return true
	if e["t"] == "charged":
		fx.art.impact(fighter.sword.global_position, ARCANE, 0.8)
		return true
	return e["t"] == "strike"


func tick(view: Dictionary, _foe: Dictionary, delta: float) -> void:
	_time += delta
	if fighter == null or fx == null:
		return
	var kit: Dictionary = view.get("kit", {})
	_draw_orbs(int(kit.get("orbs", 0)), delta)
	# Por debajo de lo que cuesta el hechizo más barato: se lee sin mirar la barra, también en el rival.
	_dry.visible = float(view.get("resource", 100.0)) < DRY_BELOW
	_dry.global_position = fighter.global_position + Vector3.UP * (2.75 + 0.04 * sin(_time * 5.0))
	var alive := {}
	for wall: Dictionary in kit.get("walls", []):
		_draw_wall(wall, alive)
	for vortex: Dictionary in kit.get("vortices", []):
		_draw_vortex(vortex, alive)
	for meteor: Dictionary in kit.get("meteors", []):
		_draw_meteor(meteor, alive)
	_draw_casting(kit.get("casting", {}), alive)
	_draw_ghost(kit.get("ghost", {}), alive)
	_draw_shield(float(kit.get("shield", 0.0)))
	for effect: Dictionary in kit.get("effects", []):
		if not _seen.has(int(effect["id"])):
			_seen[int(effect["id"])] = true
			_burst(effect)
	for key: String in _nodes.keys():
		if not alive.has(key):
			var node: Node3D = _nodes[key]
			_nodes.erase(key)
			if key.begins_with("wall:"):
				_shatter(node)
			else:
				node.queue_free()


func make_projectile(data: Dictionary) -> Node3D:
	if not String(data["visual"]).begins_with("arcane"):
		return null
	var big := String(data["visual"]) == "arcane_dart_big"
	var node := Node3D.new()
	var head := _mesh("dart", _material("dart", Color("eafcff")))
	head.scale = Vector3.ONE * (1.7 if big else 1.0)
	node.add_child(head)
	var tail := _mesh("tail", _material("tail", Color(0.3, 0.68, 1.0, 0.55), true))
	tail.scale = Vector3(1.7, 1.7, 1.4) if big else Vector3.ONE
	node.add_child(tail)
	if big:
		node.tree_exiting.connect(func() -> void:
			if is_instance_valid(fx) and is_inside_tree():
				fx.art.shockwave(Vector3(node.position.x, 0.0, node.position.z), 0.8, ARCANE, 0.3, false))
	return node


# --- Lo que sigue vivo -----------------------------------------------------------

func _draw_orbs(count: int, delta: float) -> void:
	var centre := fighter.position + Vector3.UP * ORB_HEIGHT
	for i in 3:
		var orb := _orbs[i]
		orb.visible = i < count
		if not orb.visible:
			continue
		var angle := _time * 2.6 + TAU * float(i) / float(maxi(count, 1))
		var target := centre + Vector3(cos(angle) * ORB_RADIUS, sin(_time * 3.0 + i * 2.0) * 0.09, sin(angle) * ORB_RADIUS)
		orb.position = target if orb.position.distance_to(target) > 1.5 else orb.position.lerp(target, minf(delta * 22.0, 1.0))
		orb.scale = Vector3.ONE * (1.0 + sin(_time * 6.0 + i * 2.1) * 0.08 + (0.18 if count == 3 else 0.0))
	if count > _orb_count:
		fx.art.impact(_orbs[count - 1].position if _orbs[count - 1].position != Vector3.ZERO else centre, ARCANE, 0.45)
	_orb_count = count


func _keep(key: String, alive: Dictionary, build: Callable) -> Node3D:
	alive[key] = true
	if not _nodes.has(key):
		var node: Node3D = build.call()
		add_child(node)
		_nodes[key] = node
	return _nodes[key]


## Una fila de cristales que brotan del suelo; cada uno donde el servidor puso un obstáculo.
func _draw_wall(wall: Dictionary, alive: Dictionary) -> void:
	var key := "wall:%d" % int(wall["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		var i := 0
		for block: Array in wall["blocks"]:
			var at := _at(block)
			var shard := _mesh("shard", _material("ice", Color(0.66, 0.86, 1.0, 0.9), false, true))
			shard.position = at + Vector3(0, -1.4, 0)
			shard.rotation = Vector3(sin(i * 2.3) * 0.12, i * 1.7, cos(i * 1.9) * 0.12)
			var tall := 1.0 + 0.28 * absf(sin(i * 1.37))
			shard.scale = Vector3(1.15, tall, 1.15)
			holder.add_child(shard)
			var rise := shard.create_tween()
			rise.tween_property(shard, "position:y", 0.0, 0.14).set_delay(i * 0.012).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if i % 3 == 1:
				fx.art.dust(at, 0.8, FROST, 2)
			i += 1
		var a := _at(wall["a"])
		var b := _at(wall["b"])
		var frost := _mesh("strip", _material("frost_floor", Color(0.75, 0.93, 1.0, 0.5), true))
		frost.position = (a + b) * 0.5 + Vector3.UP * 0.035
		frost.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
		frost.scale = Vector3(a.distance_to(b) + 0.3, 1.0, 0.75)
		holder.add_child(frost)
		return holder)
	# Avisa de que se va a romper.
	var left: float = float(wall["duration"]) - float(wall["age"])
	node.position.x = sin(_time * 55.0) * 0.015 if left < 0.45 else 0.0


func _shatter(node: Node3D) -> void:
	var i := 0
	for shard in node.get_children():
		var sink := create_tween().set_parallel()
		sink.tween_property(shard, "scale", Vector3(0.05, 0.05, 0.05), 0.22).set_delay(i * 0.008)
		sink.tween_property(shard, "position:y", -0.3, 0.22).set_delay(i * 0.008)
		if i % 2 == 0:
			fx.art.impact((shard as Node3D).position + Vector3.UP * 0.7, FROST, 0.45)
		i += 1
	get_tree().create_timer(0.45).timeout.connect(node.queue_free)


func _draw_vortex(vortex: Dictionary, alive: Dictionary) -> void:
	var at := _at(vortex["at"])
	var radius: float = float(vortex["radius"]) * PX
	var node := _keep("vortex:%d" % int(vortex["id"]), alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = at
		var ring := _mesh("ring", _material("mark", Color(0.45, 0.75, 1.0, 0.95), true))
		ring.scale = Vector3(radius, 1.0, radius)
		ring.position.y = 0.045
		holder.add_child(ring)
		var swirl := _mesh("spiral", _material("swirl", Color(0.3, 0.55, 1.0, 0.75), true))
		swirl.name = "swirl"
		swirl.position.y = 0.06
		holder.add_child(swirl)
		var inner := _mesh("spiral", _material("swirl_light", Color(0.75, 0.95, 1.0, 0.7), true))
		inner.name = "inner"
		inner.position.y = 0.09
		holder.add_child(inner)
		return holder)
	var t: float = clampf(float(vortex["age"]) / float(vortex["duration"]), 0.0, 1.0)
	var swirl: Node3D = node.get_node("swirl")
	var inner: Node3D = node.get_node("inner")
	swirl.rotation.y = _time * 7.0
	inner.rotation.y = _time * 11.0 + 1.0
	# Se cierra: el remolino se aprieta, y eso es el reloj que se lee.
	var size := radius * (1.0 - 0.45 * t)
	swirl.scale = Vector3(size, 1.0, size)
	inner.scale = Vector3(size * 0.6, 1.0, size * 0.6)


func _draw_meteor(meteor: Dictionary, alive: Dictionary) -> void:
	var at := _at(meteor["at"])
	var radius: float = float(meteor["radius"]) * PX
	var age: float = meteor["age"]
	var delay: float = meteor["delay"]
	var key := "meteor:%d" % int(meteor["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = at
		var mark := _mesh("ring", _material("fire_mark", Color(1.0, 0.45, 0.15, 0.95), true))
		mark.name = "mark"
		mark.scale = Vector3(radius, 1.0, radius)
		mark.position.y = 0.05
		holder.add_child(mark)
		var fill := _mesh("disc", _material("fire_fill", Color(1.0, 0.35, 0.1, 0.3), true))
		fill.name = "fill"
		fill.position.y = 0.04
		holder.add_child(fill)
		var rock := Node3D.new()
		rock.name = "rock"
		var stone := _mesh("rock", _material("rock", Color("5a2a1c")))
		rock.add_child(stone)
		var glow := _mesh("rock", _material("rock_fire", Color(1.0, 0.55, 0.12, 0.55), true))
		glow.scale = Vector3.ONE * 1.3
		rock.add_child(glow)
		var flame := _mesh("tail", _material("flame", Color(1.0, 0.65, 0.2, 0.7), true))
		flame.scale = Vector3(5.0, 5.0, 2.6)
		flame.rotation.x = PI / 2.0  # la cola apunta hacia arriba
		rock.add_child(flame)
		holder.add_child(rock)
		return holder)
	var rock: Node3D = node.get_node_or_null("rock")
	var fill: Node3D = node.get_node("fill")
	var mark: Node3D = node.get_node("mark")
	if age < delay:
		var t := age / delay
		fill.scale = Vector3(radius * t, 1.0, radius * t)
		rock.visible = age > delay - 0.5
		var fall := clampf((age - (delay - 0.5)) / 0.5, 0.0, 1.0)
		rock.position = Vector3(-2.2, 7.0, -0.6).lerp(Vector3(0, 0.3, 0), fall * fall)
		rock.rotation = Vector3(0, _time * 5.0, -0.3)
		return
	if rock.visible:
		rock.visible = false
		mark.visible = false
		fill.visible = false
		fx.art.shockwave(at, radius * 1.15, "fire", 0.45)
		fx.art.cracks(at, radius, "ground", float(meteor["duration"]) - delay + 0.4)
		fx.art.impact(at + Vector3.UP * 0.5, "fire", 2.4)
		for i in 6:
			fx.art.impact(at + Vector3(cos(i * TAU / 6.0), 0.3, sin(i * TAU / 6.0)) * radius * 0.65, "fire", 0.8)
		fx.shake(0.14)
		# Brasas: unas pocas llamas quietas, sin tapar a nadie.
		for i in 7:
			var ember := _mesh("flame", _material("ember", Color(1.0, 0.55, 0.12, 0.85), true))
			var angle := i * 2.4
			ember.position = Vector3(cos(angle), 0.0, sin(angle)) * radius * (0.25 + 0.6 * fmod(i * 0.37, 1.0))
			ember.name = "ember%d" % i
			node.add_child(ember)
	var out: float = clampf((float(meteor["duration"]) - age) / 0.6, 0.0, 1.0)
	for i in 7:
		var ember: Node3D = node.get_node_or_null("ember%d" % i)
		if ember != null:
			var beat := 0.8 + 0.35 * sin(_time * 13.0 + i * 2.0)
			ember.scale = Vector3(1.0, beat, 1.0) * out


## Dónde va a caer lo que está lanzando (para él y para el rival).
func _draw_casting(casting: Dictionary, alive: Dictionary) -> void:
	if casting.is_empty():
		return
	var id := String(casting["id"])
	var at := _at(casting["at"])
	var fire := id == "sky_meteor"
	var material := _material("fire_mark", Color(1.0, 0.45, 0.15, 0.95), true) if fire else _material("mark", Color(0.45, 0.75, 1.0, 0.95), true)
	var radius: float = float(casting["radius"]) * PX
	var length: float = float(casting["length"]) * PX
	var node := _keep("cast:" + id, alive, func() -> Node3D:
		var mesh := _mesh("strip" if length > 0.0 else "ring",
				_material("wall_mark", Color(0.45, 0.75, 1.0, 0.5), true) if length > 0.0 else material)
		return mesh)
	node.position = at + Vector3.UP * 0.045
	if length > 0.0:
		var aim: Array = casting["aim"]
		node.rotation.y = atan2(-aim[0], -aim[1])
		node.scale = Vector3(length, 1.0, 0.18 + 0.25 * float(casting["progress"]))
	else:
		var size := maxf(radius, 0.45)
		node.scale = Vector3(size, 1.0, size)


## Copia de hielo donde estaba al destellar.
func _draw_ghost(ghost: Dictionary, alive: Dictionary) -> void:
	if ghost.is_empty():
		return
	var key := "ghost:%d" % int(ghost["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = _at(ghost["at"])
		var copy := fighter.skeleton.duplicate() as Node3D
		copy.transform = Transform3D(fighter.global_basis, Vector3.ZERO) * fighter.global_transform.affine_inverse() * fighter.skeleton.global_transform
		copy.position = fighter.skeleton.global_position - fighter.global_position
		var ice := _material("ghost", Color(0.62, 0.85, 1.0, 0.6), false, true)
		for mesh: MeshInstance3D in copy.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = ice
		holder.add_child(copy)
		fx.art.dust(holder.position, 1.1, FROST, 5)
		return holder)
	var age: float = ghost["age"]
	node.visible = float(ghost["burst"]) < 0.0 and (age < 0.7 or fmod(age, 0.1) < 0.06)


func _draw_shield(left: float) -> void:
	if left <= 0.0:
		if _shield != null:
			_shield.visible = false
		return
	if _shield == null:
		_shield = Node3D.new()
		for i in 6:
			var plate := _mesh("plate", _material("plate", Color(0.55, 0.82, 1.0, 0.55), true))
			var angle := TAU * i / 6.0
			plate.position = Vector3(cos(angle), 0.0, sin(angle)) * 0.68
			plate.rotation.y = -angle + PI / 2.0
			_shield.add_child(plate)
		var ring := _mesh("ring", _material("mark", Color(0.45, 0.75, 1.0, 0.95), true))
		ring.scale = Vector3(0.72, 1.0, 0.72)
		ring.position.y = -0.95
		_shield.add_child(ring)
		add_child(_shield)
	_shield.visible = true
	_shield.position = fighter.position + Vector3.UP * 1.0
	_shield.rotation.y = _time * 2.2
	# Cada placa que falta es escudo gastado.
	for i in 6:
		(_shield.get_child(i) as Node3D).visible = float(i) < left * 6.0


# --- Destellos de un solo uso ----------------------------------------------------

func _burst(effect: Dictionary) -> void:
	var at := _at(effect["at"])
	match String(effect["kind"]):
		"nova":
			var radius: float = float(effect["radius"]) * PX
			fx.art.shockwave(at, radius, FROST, 0.45, false)
			fx.art.shockwave(at, radius * 0.6, ARCANE, 0.35, false)
			_crown(at, radius * 0.8, 14, 0.55)
			fx.shake(0.06)
		"ray":
			_ray(at, _at(effect["to"]), int(effect["orbs"]), bool(effect["full"]))
		"chain":
			_chain(effect["points"])
		"implosion":
			var size: float = float(effect["radius"]) * PX
			fx.art.shockwave(at, size * 0.7, ARCANE, 0.3, false)
			fx.art.impact(at + Vector3.UP * 0.6, ARCANE, 1.7)
			_crown(at, size * 0.35, 7, 0.4)
			fx.shake(0.06)
		"burst":
			fx.art.shockwave(at, float(effect["radius"]) * PX, ARCANE, 0.35)
			fx.art.impact(at + Vector3.UP, ARCANE, 1.3)
		"shatter":
			for i in 5:
				fx.art.impact(at + Vector3(sin(i * 2.1) * 0.35, 0.3 + i * 0.3, cos(i * 2.1) * 0.35), FROST, 0.9)
			fx.art.shockwave(at, 1.2, FROST, 0.35, false)
		"crash":
			fx.art.impact(at + Vector3.UP * 1.0, FROST, 1.4)


## Anillo de puntas de hielo que brotan y se hunden.
func _crown(at: Vector3, radius: float, count: int, size: float) -> void:
	for i in count:
		var angle := TAU * i / count
		var shard := _mesh("shard", _material("ice", Color(0.66, 0.86, 1.0, 0.9), false, true))
		var out := Vector3(cos(angle), 0.0, sin(angle))
		shard.position = at + out * radius
		shard.rotation = Vector3(out.z, 0.0, -out.x) * 0.55  # inclinadas hacia fuera
		shard.scale = Vector3(size, 0.02, size)
		add_child(shard)
		var grow := shard.create_tween()
		grow.tween_property(shard, "scale:y", size * (0.8 + 0.3 * (i % 2)), 0.09)
		grow.tween_interval(0.22)
		grow.tween_property(shard, "scale", Vector3(0.02, 0.02, 0.02), 0.2)
		grow.tween_callback(shard.queue_free)


func _ray(from: Vector3, to: Vector3, orbs: int, full: bool) -> void:
	var start := from + (to - from).normalized() * 0.6 + Vector3.UP * 1.15
	var end := to + Vector3.UP * 1.15
	var width := (0.12 if full else 0.07) + 0.07 * orbs
	_beam([start, end], width * 2.4, Color(0.25, 0.55, 1.0, 0.55), 0.34, 0.0)
	_beam([start, end], width, Color(0.92, 0.99, 1.0, 0.95), 0.26, 0.0)
	if orbs > 0:
		# Dos hilos que se enroscan en el rayo: se ve cuántos orbes llevaba.
		_beam([start, end], 0.05, Color(0.55, 0.9, 1.0, 0.9), 0.3, 0.22 + 0.04 * orbs)
		fx.shake(0.04 + 0.03 * orbs)
	fx.art.impact(end, ARCANE, 0.9 + 0.4 * orbs)
	fx.art.impact(start, FROST, 0.6)


func _chain(points: Array) -> void:
	for i in range(1, points.size()):
		var a := _at(points[i - 1]) + Vector3.UP * (1.3 if i == 1 else 1.0)
		var b := _at(points[i]) + Vector3.UP * 1.0
		_beam([a, b], 0.2, Color(0.3, 0.6, 1.0, 0.6), 0.32, 0.3)
		_beam([a, b], 0.07, Color(0.95, 1.0, 1.0, 1.0), 0.28, 0.3)
		fx.art.impact(b, ARCANE, 1.1)
	if points.size() > 1:
		# El rayo cae del cielo sobre el primero.
		var first := _at(points[1])
		_beam([first + Vector3(-0.3, 4.5, 0.2), first + Vector3.UP * 1.0], 0.11, Color(0.9, 0.98, 1.0, 0.95), 0.2, 0.45)
		fx.shake(0.06)


## Cinta entre dos puntos, de cara a la cámara; con `jitter` hace quiebros de rayo. Se apaga en `seconds`.
func _beam(ends: Array, width: float, color: Color, seconds: float, jitter: float) -> void:
	var a: Vector3 = ends[0]
	var b: Vector3 = ends[1]
	var toward := Basis(Vector3.UP, deg_to_rad(45.0)) * Basis(Vector3.RIGHT, deg_to_rad(-35.264))
	var side := (b - a).cross(toward.z).normalized()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := maxi(2, int(a.distance_to(b) / 0.4))
	for i in steps + 1:
		var t := float(i) / steps
		var bend := 0.0
		if jitter > 0.0 and i > 0 and i < steps:
			# Quiebros secos, no una onda: es un rayo.
			bend = (fposmod(sin(i * 12.9898 + _time * 7.0 + width * 3.0) * 43758.5453, 1.0) - 0.5) * 2.0 * jitter
		var point := a.lerp(b, t) + side * bend
		var half := width * 0.5 * (0.45 + 0.55 * sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)))
		mesh.surface_add_vertex(point + side * half)
		mesh.surface_add_vertex(point - side * half)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := _material("beam" + color.to_html(), color, true).duplicate() as StandardMaterial3D
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var fade := node.create_tween()
	fade.tween_interval(seconds * 0.35)
	fade.tween_property(material, "albedo_color:a", 0.0, seconds * 0.65)
	fade.tween_callback(node.queue_free)


# --- Mallas y materiales compartidos ---------------------------------------------

func _at(pair: Array) -> Vector3:
	return Vector3(float(pair[0]) * PX, 0.0, float(pair[1]) * PX)


static func _material(name: String, color: Color, clear := false, lit := false) -> StandardMaterial3D:
	if not _materials.has(name):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if not lit:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			material.roughness = 0.25
			material.emission_enabled = true
			material.emission = Color(color.r, color.g, color.b) * 0.35
		if clear or color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[name] = material
	return _materials[name]


static func _mesh(name: String, material: Material) -> MeshInstance3D:
	if not _meshes.has(name):
		_meshes[name] = _build(name)
	var node := MeshInstance3D.new()
	node.mesh = _meshes[name]
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Formas pequeñas hechas a mano. Las planas miran arriba con radio o lado 1, para escalarlas.
static func _build(name: String) -> Mesh:
	match name:
		"orb_core", "orb_halo":
			var sphere := SphereMesh.new()
			sphere.radius = 0.085 if name == "orb_core" else 0.16
			sphere.height = sphere.radius * 2.0
			sphere.radial_segments = 8
			sphere.rings = 4
			return sphere
		"rock":
			var rock := SphereMesh.new()
			rock.radius = 0.42
			rock.height = 0.74
			rock.radial_segments = 7
			rock.rings = 3
			return rock
		"plate":
			var plate := CylinderMesh.new()
			plate.top_radius = 0.23
			plate.bottom_radius = 0.23
			plate.height = 0.035
			plate.radial_segments = 6
			plate.rings = 0
			var turned := SurfaceTool.new()
			turned.append_from(plate, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
			turned.generate_normals()
			return turned.commit()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match name:
		"dart":  # punta alargada hacia +Z
			_spike(tool, Vector3(0, 0, 0.3), Vector3(0, 0, -0.14), 0.085, 4)
		"tail":  # estela hacia -Z
			_spike(tool, Vector3(0, 0, -0.75), Vector3(0, 0, -0.02), 0.075, 5)
		"flame":
			_spike(tool, Vector3(0, 0.55, 0), Vector3(0, 0.02, 0), 0.15, 5)
		"shard":  # cristal: cuerpo de seis caras y punta
			for i in 6:
				var a := TAU * i / 6.0
				var b := TAU * (i + 1) / 6.0
				var low_a := Vector3(cos(a) * 0.2, 0.0, sin(a) * 0.2)
				var low_b := Vector3(cos(b) * 0.2, 0.0, sin(b) * 0.2)
				var high_a := Vector3(cos(a) * 0.15, 0.82, sin(a) * 0.15)
				var high_b := Vector3(cos(b) * 0.15, 0.82, sin(b) * 0.15)
				for point: Vector3 in [low_a, low_b, high_b, low_a, high_b, high_a, high_a, high_b, Vector3(0.03, 1.28, 0.02)]:
					tool.add_vertex(point)
		"strip":
			for point: Vector3 in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5),
					Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
				tool.add_vertex(point)
		"disc", "ring":
			var inner := 0.0 if name == "disc" else 0.9
			for i in 40:
				var a := Vector3(cos(TAU * i / 40.0), 0, sin(TAU * i / 40.0))
				var b := Vector3(cos(TAU * (i + 1) / 40.0), 0, sin(TAU * (i + 1) / 40.0))
				for point: Vector3 in [a * inner, a, b, a * inner, b, b * inner]:
					tool.add_vertex(point)
		"spiral":  # tres brazos que se enroscan hacia el centro
			for arm in 3:
				for i in 16:
					var quad: Array[Vector3] = []
					for j in [i, i + 1]:
						var t: float = j / 16.0
						var angle := TAU * arm / 3.0 + t * 3.4
						var out := Vector3(cos(angle), 0, sin(angle))
						var width := 0.16 * t + 0.01
						quad.append(out * (0.08 + 0.92 * t))
						quad.append(out * maxf(0.08 + 0.92 * t - width, 0.0))
					for point: int in [0, 1, 2, 1, 3, 2]:
						tool.add_vertex(quad[point])
	tool.generate_normals()
	return tool.commit()


## Pirámide de `sides` caras desde una base de radio `radius` en `base` hasta `tip`.
static func _spike(tool: SurfaceTool, tip: Vector3, base: Vector3, radius: float, sides: int) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for i in sides:
		var a := base + (u * cos(TAU * i / sides) + v * sin(TAU * i / sides)) * radius
		var b := base + (u * cos(TAU * (i + 1) / sides) + v * sin(TAU * (i + 1) / sides)) * radius
		for point: Vector3 in [a, b, tip]:
			tool.add_vertex(point)
