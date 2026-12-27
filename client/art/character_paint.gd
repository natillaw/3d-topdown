extends Node
## Lo crea ArtKit.apply_character. Funde las piezas visibles del personaje en una sola malla pintada
## (más su contorno) y la rehace cuando equip(), refresh(), dye() o _paint() cambian algo. Las piezas
## originales siguen ahí, con sus materiales, pero no se dibujan (layers = 0). Corre al final del cuadro.

var character: LowpolyCharacter
var detail := true  # false: sin subdividir (habitantes y figuras secundarias)
var merged := MeshInstance3D.new()
var _signature: Array = []


func _ready() -> void:
	process_priority = 1000
	merged.name = "ArtMerged"
	# Las animaciones sacan vértices de la caja de reposo; con margen no se recorta en los bordes.
	merged.custom_aabb = AABB(Vector3(-1.6, -0.4, -1.6), Vector3(3.2, 3.2, 3.2))
	character.skeleton.add_child(merged)
	merged.skeleton = NodePath("..")
	update()


func _process(_delta: float) -> void:
	update()


func update() -> void:
	if not merged.is_inside_tree():
		return
	var signature: Array = []
	var shown: Array[MeshInstance3D] = []
	for mi in character.meshes:
		mi.layers = 0
		if mi.visible:
			shown.append(mi)
			signature.append(mi.get_instance_id())
			for s in mi.mesh.get_surface_count():
				var override := mi.get_surface_override_material(s)
				signature.append(override.get_instance_id() if override != null else 0)
	if signature != _signature:
		_signature = signature
		ArtKit.merge_body(character, shown, merged, detail)
	if not shown.is_empty():
		merged.material_overlay = shown[0].material_overlay  # el destello de flash()
		merged.cast_shadow = shown[0].cast_shadow
	for child in character.skeleton.get_children():
		if child is BoneAttachment3D:  # armas y escudos en la mano
			_paint_held(child)


func _paint_held(node: Node) -> void:
	for child in node.get_children():
		if child.name != &"ArtMerged":
			_paint_held(child)
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	var copy := mi.get_node_or_null("ArtMerged") as MeshInstance3D
	if copy == null:
		copy = MeshInstance3D.new()
		copy.name = "ArtMerged"
		if not ArtKit.merge_held(mi, copy):
			copy.free()
			return
		mi.add_child(copy)
		mi.layers = 0
	copy.material_overlay = mi.material_overlay
