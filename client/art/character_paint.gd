extends Node
## Lo crea ArtKit.apply_character. Repinta lo que equip(), refresh(), dye(), _paint() o arm() cambien
## después: corre al final del cuadro, así que nunca se llega a ver una pieza sin pintar.

var character: LowpolyCharacter


func _ready() -> void:
	process_priority = 1000
	update()


func _process(_delta: float) -> void:
	update()


func update() -> void:
	for mi in character.meshes:
		if mi.visible:  # las ocultas se pintan al mostrarse
			ArtKit.paint_mesh(character, mi)
	for child in character.skeleton.get_children():
		if child is BoneAttachment3D:  # el arma en la mano
			for mi: MeshInstance3D in child.find_children("*", "MeshInstance3D", true, false):
				ArtKit.paint_mesh(character, mi)
