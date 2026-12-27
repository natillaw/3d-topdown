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
				node = _zone(data) if zone else _shot()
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


func _shot() -> Node3D:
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
