class_name LowpolyCharacter
extends HumanoidRig
## Personaje low poly modular: género, cara, pelo, barba, colores y una pieza de armadura por ranura.

const BODY := "res://assets/models/lowpoly/lowpoly_%s.glb"
const ARMOR := "res://assets/models/lowpoly/armor/%s/%s_%s.glb"
const SLOTS := ["head", "shoulders", "chest", "hands", "legs", "boots"]
const FACES := ["joven", "duro", "veterano", "fino"]
const HAIRS := ["calvo", "corto", "peinado", "media", "largo", "coleta", "mono", "cresta"]
const BEARDS := ["sin", "bigote", "corta", "larga"]

## "male" o "female"; se elige antes de build().
var sex := "male"
var face := "joven"
var hair := "corto"
var beard := "sin"
var skin := Color(0.81, 0.63, 0.51)
var hair_color := Color(0.30, 0.20, 0.12)
var eye_color := Color(0.25, 0.37, 0.45)
## ranura -> nombre del set ("knight"); sin clave = sin pieza.
var gear: Dictionary = {}

var _armor: Dictionary = {}  # ranura -> [MeshInstance3D]
var _tinted: Dictionary = {}  # "material:color" -> material, compartido entre piezas


func build() -> void:
	setup(BODY % sex)
	refresh()


## Pone la pieza de `set_name` en `slot`; con "" la quita. Cada ranura es independiente.
func equip(slot: String, set_name: String) -> void:
	assert(slot in SLOTS)
	for mi: MeshInstance3D in _armor.get(slot, []):
		meshes.erase(mi)
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	_armor.erase(slot)
	gear.erase(slot)
	if not set_name.is_empty():
		var scene := (load(ARMOR % [sex, set_name, slot]) as PackedScene).instantiate()
		var added: Array = []
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			mi.owner = null
			mi.get_parent().remove_child(mi)
			skeleton.add_child(mi)
			mi.skeleton = NodePath("..")
			meshes.append(mi)
			added.append(mi)
		scene.free()
		_armor[slot] = added
		gear[slot] = set_name
	refresh()


## Aplica apariencia y oculta lo que la armadura tapa por completo.
func refresh() -> void:
	var helmet := gear.has("head")
	for mi in meshes:
		var id := String(mi.name)
		if id.begins_with("Face_"):
			mi.visible = not helmet and id == "Face_" + face
		elif id.begins_with("Hair_"):
			mi.visible = not helmet and id == "Hair_" + hair
		elif id.begins_with("Beard_"):
			mi.visible = not helmet and id == "Beard_" + beard
		elif id == "Body_hands":
			mi.visible = not gear.has("hands")
		elif id == "Body_feet":
			mi.visible = not gear.has("boots")
		_tint(mi)


func _tint(mi: MeshInstance3D) -> void:
	var colors := {
		"piel": skin, "sombra": skin.darkened(0.22), "labio": skin.lerp(Color(0.55, 0.22, 0.2), 0.45),
		"pelo": hair_color, "iris": eye_color,
	}
	for i in mi.mesh.get_surface_count():
		var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if base == null or not colors.has(base.resource_name):
			continue
		var color: Color = colors[base.resource_name]
		var key := "%s:%s" % [base.resource_name, color.to_html()]
		if not _tinted.has(key):
			var copy := base.duplicate() as StandardMaterial3D
			copy.albedo_color = color
			_tinted[key] = copy
		mi.set_surface_override_material(i, _tinted[key])
