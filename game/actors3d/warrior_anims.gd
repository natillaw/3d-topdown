class_name WarriorAnims
extends RefCounted
## Animaciones propias de las clases: librería "war" (una por sexo) y sus metadatos, únicos para reglas y dibujo.
## Cada clase aporta sus archivos; los nombres de clip no se repiten (rog_*, mag_*, arc_*; el guerrero, sin prefijo).

const CLASSES := ["warrior", "rogue", "mage", "archer"]
const LIBRARY := "res://assets/models/anims/%s_%s.res"  # clase, sexo
const META := "res://data/anims/%s.json"
const LONGSWORD := "res://assets/models/lowpoly/longsword.glb"
const TIP := 1.02  # punta de la espada larga desde la mano derecha, en metros
const EVOLUTIONS := {"": "Base", "ber": "Berserker", "muro": "Muro", "cab": "Caballero"}

static var _meta := {}
static var _libraries := {}


## Añade la librería "war" al reproductor del personaje. Se comparte: solo se carga una vez por sexo.
static func install(character: LowpolyCharacter) -> void:
	if character.player.has_animation_library("war"):
		return
	if not _libraries.has(character.sex):
		var all := AnimationLibrary.new()
		for class_id: String in CLASSES:
			var path := LIBRARY % [class_id, character.sex]
			if ResourceLoader.exists(path):
				var own := load(path) as AnimationLibrary
				for clip in own.get_animation_list():
					all.add_animation(clip, own.get_animation(clip))
		_libraries[character.sex] = all
	character.player.add_animation_library("war", _libraries[character.sex])


## Metadatos de todos los clips: duración, contacto, enlace, avance... (formato en docs/GUERRERO_KIT.md).
static func clips() -> Dictionary:
	if _meta.is_empty():
		for class_id: String in CLASSES:
			if FileAccess.file_exists(META % class_id):
				_meta.merge(JSON.parse_string(FileAccess.get_file_as_string(META % class_id))["clips"])
	return _meta


## Nombre del clip para una evolución; si no tiene versión propia vale el de la clase base.
static func variant(clip: String, evolution := "") -> String:
	var own := "%s_%s" % [evolution, clip]
	return own if not evolution.is_empty() and clips().has(own) else clip


## Metros avanzados desde el inicio del clip en el segundo `t`.
static func travel(clip: String, t: float) -> float:
	var samples: Array = clips()[clip].get("travel", [])
	for i in range(1, samples.size()):
		if t <= samples[i][0]:
			return lerpf(samples[i - 1][1], samples[i][1], inverse_lerp(samples[i - 1][0], samples[i][0], maxf(t, 0.0)))
	return samples[-1][1] if not samples.is_empty() else 0.0


## Armas: espada larga a dos manos en la base; en las evoluciones, espada corta; segunda espada (Berserker) o escudo (Muro) en la izquierda.
static func arm(character: LowpolyCharacter, evolution := "") -> void:
	var sword := load(LONGSWORD if evolution.is_empty() else "res://assets/models/lowpoly/sword.glb") as PackedScene
	character.attach_to_hand(sword.instantiate() as Node3D, "r")
	if evolution == "ber":
		character.attach_to_hand(sword.instantiate() as Node3D, "l")
	elif evolution == "muro":
		character.attach_to_hand(shield(), "l")


## Escudo provisional; +X del agarre es el dorso de la mano, que es hacia donde mira la cara del escudo.
static func shield() -> Node3D:
	var holder := Node3D.new()
	for part: Array in [[0.38, 0.05, Color(0.33, 0.36, 0.42), 0.05], [0.31, 0.06, Color(0.42, 0.2, 0.16), 0.06], [0.08, 0.12, Color(0.72, 0.66, 0.5), 0.08]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0] * 0.9
		mesh.bottom_radius = part[0]
		mesh.height = part[1]
		mesh.radial_segments = 8
		mesh.rings = 1
		var material := StandardMaterial3D.new()
		material.albedo_color = part[2]
		mesh.material = material
		var plate := MeshInstance3D.new()
		plate.mesh = mesh
		plate.rotation_degrees.z = -90  # el eje del cilindro pasa a +X
		plate.position = Vector3(part[3], 0.0, -0.06)
		holder.add_child(plate)
	return holder
