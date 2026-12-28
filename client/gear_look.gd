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


## Las placas son las piezas 3D de armadura; tela, cuero y malla tienen forma propia (client/garments.gd).
## `head` = false deja la cabeza sin tocar (el mago de la arena ya lleva su sombrero). `class_id` distingue el cuero del
## pícaro del del arquero y la malla del guerrero; si no llega, se deduce del equipo.
static func dress(character: LowpolyCharacter, equipment: Dictionary, head := true, class_id := "") -> void:
	var worn := pieces(equipment)
	var hat: Dictionary = equipment.get("head", {})
	var kind := headwear_of(String(hat.get("id", "")))
	if not kind.is_empty() or not head:
		worn.erase("head")
	var plate := {}
	var soft := {}
	for slot: String in worn:
		if _is_plate(equipment, slot, String(worn[slot][0])):
			plate[slot] = worn[slot][0]
		else:
			soft[slot] = worn[slot][0]
	Wearables.clear(character, Wearables.HEAD)
	Garments.clear(character)
	for slot: String in LowpolyCharacter.SLOTS:
		character.equip(slot, String(data()["set"]) if plate.has(slot) else "")
		if not plate.has(slot):
			continue
		for mi: MeshInstance3D in character._armor[slot]:
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, _material(mi.mesh.surface_get_material(i), plate[slot]))
	if not soft.is_empty():
		var paints := {}
		for material: String in soft.values():
			paints[material] = data()["materials"][material]["paint"]
		Garments.dress(character, _style(equipment, soft, class_id), soft, paints)
	var back := material_of(String((equipment.get("back", {}) as Dictionary).get("id", "")))
	if not back.is_empty():
		var spec: Dictionary = data()["materials"][back]["paint"]
		Garments.cape(character, Color(String(spec["rojo"])), soft.has("chest") and String(data()["materials"][soft["chest"]]["finish"]) == "cloth")
	if head and not kind.is_empty():
		var paint: Dictionary = data()["materials"][material_of(String(hat["id"]))]["paint"]
		var rarity := String(hat.get("rarity", "common"))
		var color := Color(String(paint["acero" if kind in ["cap", "feather", "hat"] else "tela"]))
		var dark := Color(String(paint["acero_osc"]))
		# El gorro sencillo cambia de forma según quién lo lleva (data/gear_looks.json > cap_by_class).
		if kind in ["cap", "feather"]:
			var wearer := class_id if not class_id.is_empty() else _wearer(equipment)
			var shape: Dictionary = data()["cap_by_class"].get(wearer, {})
			if not shape.is_empty():
				kind = shape["kind"]
				color = Color(String(shape.get("color", color.to_html())))
				dark = Color(String(shape.get("dark", dark.to_html())))
		Wearables.headwear(character, kind, color, dark, null if rarity == "common" else ItemCatalog.rarity_color(rarity))


## Placas: lo de metal, salvo la cota y las calzas de malla.
static func _is_plate(equipment: Dictionary, slot: String, material: String) -> bool:
	if String(data()["materials"][material]["finish"]) != "metal":
		return false
	var slots: Dictionary = data()["slots"]
	for worn_slot: String in equipment:
		if slots.get(worn_slot, "") == slot:
			return not String((equipment[worn_slot] as Dictionary).get("id", "")) in data()["mail"]
	return true


static func _style(equipment: Dictionary, soft: Dictionary, class_id: String) -> String:
	var finish := String(data()["materials"][soft.get("chest", soft.values()[0])]["finish"])
	if finish == "cloth":
		return "robe"
	if finish == "metal":
		return "mail"
	var wearer := class_id if not class_id.is_empty() else _wearer(equipment)
	return "archer" if wearer == "archer" else ("rogue" if wearer in ["rogue", "mage"] else "mail")


## La clase que se deduce del arma, para quien viste sin decirla.
static func _wearer(equipment: Dictionary) -> String:
	var weapon := String((equipment.get("weapon", {}) as Dictionary).get("id", ""))
	var shape := String((ItemCatalog.item(weapon).get("look", {}) as Dictionary).get("piece", "")) if not weapon.is_empty() else ""
	return "rogue" if shape.begins_with("weapon_dagger") else ("archer" if shape in ["weapon_bow", "weapon_crossbow"] else "warrior")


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
