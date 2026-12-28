class_name WorldFx
extends Node3D
## Proyectiles y zonas en el suelo que llegan en el estado: crea, mueve y retira un nodo por cada uno. El dibujo lo
## pone el ClassFx de quien los lanzó o, si no, una forma pintada genérica.

const PX := 1.0 / 40.0
const HEIGHT := 1.0  # a qué altura vuela un proyectil sobre su suelo (m)

var _projectiles := {}  # id -> Node3D
var _zones := {}


## `owners`: índice del jugador -> ClassFx (o null).
func apply(state: Dictionary, owners: Dictionary) -> void:
	_sync(_projectiles, state.get("projectiles", []), owners, false)
	_sync(_zones, state.get("zones", []), owners, true)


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
