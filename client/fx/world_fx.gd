class_name WorldFx
extends Node3D
## Proyectiles y zonas en el suelo que llegan en el estado: crea, mueve y retira un nodo por cada uno. El dibujo lo
## pone el ClassFx de quien los lanzó o, si no, una forma pintada genérica.

const PX := 1.0 / 40.0
const HEIGHT := 1.0  # a qué altura vuela un proyectil sobre su suelo (m)

var _projectiles := {}  # id -> Node3D
var _zones := {}
var _labels: Array = []
var _named := {}  # nombre del talento -> cuándo se escribió (ms)
const NAME_EVERY := 3000  # el nombre sale como mucho una vez cada 3 s; el efecto, siempre


## `owners`: índice del jugador -> ClassFx (o null).
func apply(state: Dictionary, owners: Dictionary) -> void:
	_sync(_projectiles, state.get("projectiles", []), owners, false)
	_sync(_zones, state.get("zones", []), owners, true)
	for event: Dictionary in state.get("events", []):
		if event["t"] == "trait":
			_trait(event)


func _sync(nodes: Dictionary, list: Array, owners: Dictionary, zone: bool) -> void:
	var seen := {}
	for data: Dictionary in list:
		var id: int = data["id"]
		seen[id] = true
		var node: Node3D = nodes.get(id)
		if node == null:
			var fx: ClassFx = owners.get(data["owner"])
			if fx != null:
				node = fx.make_zone(data) if zone else fx.make_projectile(data)
			if node == null:
				node = _zone(data) if zone else _shot(String(data["visual"]))
			nodes[id] = node
			add_child(node)
		var at: Array = data["position"]
		node.position = Vector3(at[0] * PX, data["z"] * PX + (0.0 if zone else HEIGHT), at[1] * PX)
		if not zone:
			node.rotation.y = atan2(data["direction"][0], data["direction"][1])
	for id: int in nodes.keys():
		if not seen.has(id):
			(nodes[id] as Node3D).queue_free()
			nodes.erase(id)


## Flechas y cuchillos de los bandidos: la flecha del arquero, oscurecida (el cuchillo, más corto y de hierro).
func _bandit_shot(knife: bool) -> Node3D:
	var arrow := (load("res://assets/models/lowpoly/arrow.glb") as PackedScene).instantiate() as Node3D
	var dark := ArtKit.material("metal_dark" if knife else "wood", Color(0.75, 0.7, 0.75) if knife else Color(0.55, 0.45, 0.42), true)
	for mesh: MeshInstance3D in arrow.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = dark
	arrow.position.z = -0.45
	arrow.rotation.x = PI / 2.0  # la punta (+Y) al frente
	arrow.scale = Vector3(3.2, 0.7, 3.2) if knife else Vector3(1.8, 1.2, 1.8)
	var holder := Node3D.new()
	holder.add_child(arrow)
	return holder


## La tela de araña: un ovillo blanco con hebras que lo cruzan.
func _web() -> Node3D:
	var holder := Node3D.new()
	var white := ArtKit.material("eye_white", Color.WHITE, true)
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.26
	ball.radial_segments = 8
	ball.rings = 4
	var strand := BoxMesh.new()
	strand.size = Vector3(0.62, 0.025, 0.025)
	for i in 4:
		var node := MeshInstance3D.new()
		node.mesh = ball if i == 0 else strand
		node.material_override = white
		node.rotation = Vector3(0, i * 1.05, (i - 2) * 0.6) if i > 0 else Vector3.ZERO
		holder.add_child(node)
	return holder


func _shot(visual := "") -> Node3D:
	if visual == "web":
		return _web()
	if visual.begins_with("bandit_"):
		return _bandit_shot(visual == "bandit_dagger")
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.07
	mesh.height = 0.5
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = ArtKit.material("metal", Color.WHITE, true)
	var holder := Node3D.new()
	node.rotation.x = PI / 2.0  # tumbada, apuntando al frente
	holder.add_child(node)
	return holder


func _zone(data: Dictionary) -> Node3D:
	var radius: float = data["radius"] * PX
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.09
	mesh.outer_radius = radius
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.scale.y = 0.15
	node.material_override = ArtKit.material("stone")
	var holder := Node3D.new()
	holder.add_child(node)
	return holder


# --- Talentos de combate --------------------------------------------------------

const TRAIT_COLORS := {"wave": "ffd47a", "jump": "ffe9b0", "mark": "ff5a5a", "heal": "7ee08a", "shield": "8fd0ff", "empower": "ff9a3c",
		"slow": "9fe4ff", "bleed": "d8404a"}


## Un talento ha saltado: se dibuja lo que hace y su nombre encima, un momento.
func _trait(event: Dictionary) -> void:
	var color := Color(String(TRAIT_COLORS[event["kind"]]))
	var from := Vector3(event["from"][0] * PX, 0.08, event["from"][1] * PX)
	var to := Vector3(event["to"][0] * PX, 0.08, event["to"][1] * PX)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = color
	var node := MeshInstance3D.new()
	node.material_override = paint
	add_child(node)
	var time := 0.45
	var tween := create_tween().set_parallel()
	if event["kind"] == "jump":
		var beam := BoxMesh.new()
		beam.size = Vector3(0.09, 0.09, maxf(from.distance_to(to), 0.1))
		node.mesh = beam
		node.position = from.lerp(to, 0.5) + Vector3.UP * 0.8
		if from.distance_to(to) > 0.01:
			node.basis = Basis.looking_at(to - from)
		tween.tween_property(node, "scale", Vector3(0.2, 0.2, 1.0), time)
	else:
		var ring := TorusMesh.new()
		var radius: float = maxf(float(event["radius"]) * PX, 0.2)
		ring.inner_radius = radius - 0.16
		ring.outer_radius = radius
		node.mesh = ring
		node.position = to
		node.scale = Vector3(0.25, 0.2, 0.25)
		if event["kind"] == "mark":  # la marca se queda mientras dura
			time = minf(float(event["duration"]), 2.0)
			node.scale = Vector3(1.6, 0.2, 1.6)
			tween.tween_property(node, "scale", Vector3(1.0, 0.2, 1.0), 0.3)
		else:
			tween.tween_property(node, "scale", Vector3(1.0, 0.2, 1.0), 0.22).set_ease(Tween.EASE_OUT)
			if event["kind"] in ["heal", "shield", "empower"]:
				tween.tween_property(node, "position:y", 1.6, time)
	tween.tween_property(paint, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	_name(event, to, color)
	tween.chain().tween_callback(node.queue_free)



## El nombre, por encima de donde salen los números de daño.
func _name(event: Dictionary, at: Vector3, color: Color) -> void:
	var talent := String(event["name"])
	var now := Time.get_ticks_msec()
	if now - int(_named.get(talent, -NAME_EVERY)) < NAME_EVERY:
		return
	_named[talent] = now
	var label := Label3D.new()
	label.text = talent
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	label.font_size = 58
	label.outline_size = 14
	label.pixel_size = 0.006
	# Los avisos que saltan a la vez se apilan en vez de pisarse.
	_labels = _labels.filter(func(other) -> bool: return is_instance_valid(other) and not other.is_queued_for_deletion())
	label.position = at + Vector3.UP * (3.1 + 0.45 * _labels.size())
	add_child(label)
	_labels.append(label)
	var rise := label.create_tween()
	rise.tween_property(label, "position:y", label.position.y + 0.4, 0.9)
	rise.tween_callback(label.queue_free)
