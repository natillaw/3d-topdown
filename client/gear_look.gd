class_name GearLook
extends RefCounted
## Viste a un personaje con el equipo puesto según data/gear_looks.json: qué pieza 3D sale y de qué color.
## `equipment` es {ranura_del_objeto: {id, rarity}}, tal como llega del servidor.

const PATH := "res://data/gear_looks.json"

static var _data: Dictionary = {}
static var _materials := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data


## Material ("iron", "cloth"...) de un objeto, o "" si no se ve en el personaje.
static func material_of(item_id: String) -> String:
	var items: Dictionary = data()["items"]
	for material: String in items:
		if item_id in items[material]:
			return material
	return ""


## Piezas que se ven: {ranura_3d: [material, rareza]}. El peto pone también los guanteletes si su material los trae.
static func pieces(equipment: Dictionary) -> Dictionary:
	var out := {}
	var slots: Dictionary = data()["slots"]
	for slot: String in equipment:
		var piece: Dictionary = equipment[slot]
		var material := material_of(String(piece.get("id", "")))
		if not slots.has(slot) or material.is_empty():
			continue
		out[slots[slot]] = [material, String(piece.get("rarity", "common"))]
		if slot == "chest" and data()["materials"][material]["gloves"]:
			out["hands"] = out[slots[slot]]
	return out


## Qué prenda de cabeza es ("hood", "cap", "hat"...), o "" si es un yelmo (pieza 3D de armadura) o no se ve.
static func headwear_of(item_id: String) -> String:
	var kinds: Dictionary = data()["headwear"]
	for kind: String in kinds:
		if item_id in kinds[kind]:
			return kind
	return ""


## `head` = false deja la cabeza sin tocar (el mago de la arena ya lleva su sombrero).
static func dress(character: LowpolyCharacter, equipment: Dictionary, head := true) -> void:
	var worn := pieces(equipment)
	var hat: Dictionary = equipment.get("head", {})
	var kind := headwear_of(String(hat.get("id", "")))
	if not kind.is_empty() or not head:
		worn.erase("head")
	Wearables.clear(character, Wearables.HEAD)
	for slot: String in LowpolyCharacter.SLOTS:
		character.equip(slot, String(data()["set"]) if worn.has(slot) else "")
		if not worn.has(slot):
			continue
		for mi: MeshInstance3D in character._armor[slot]:
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, _material(mi.mesh.surface_get_material(i), worn[slot][0]))
	if head and not kind.is_empty():
		var paint: Dictionary = data()["materials"][material_of(String(hat["id"]))]["paint"]
		var rarity := String(hat.get("rarity", "common"))
		Wearables.headwear(character, kind, Color(String(paint["acero" if kind in ["cap", "feather", "hat"] else "tela"])),
				Color(String(paint["acero_osc"])), null if rarity == "common" else ItemCatalog.rarity_color(rarity))


## El color del material de la malla según de qué está hecho el objeto; null = el de fábrica (ojos del yelmo).
static func _material(base: Material, kind: String) -> Material:
	var spec: Dictionary = data()["materials"][kind]
	var part := base.resource_name
	if not (spec["paint"] as Dictionary).has(part):
		return null
	var color := Color(String(spec["paint"][part]))
	var finish := String(spec["finish"])
	# ArtKit entiende estos nombres: "" = color exacto con el acabado del original; "role:x" cambia el acabado.
	var name := "" if finish == "metal" else "role:" + finish
	var key := "%s|%s" % [name, color.to_html()]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.resource_name = name
		material.albedo_color = color
		material.roughness = 1.0
		_materials[key] = material
	return _materials[key]
