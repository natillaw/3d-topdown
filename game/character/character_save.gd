class_name CharacterSave
extends RefCounted
## El personaje creado por el jugador, guardado en user://character.json.

const PATH := "user://character.json"
const DEFAULT := {
	"name": "Aventurero", "sex": "male", "face": "joven", "hair": "corto", "beard": "sin",
	"skin": "cfa182", "hair_color": "4d331f", "eye_color": "40608c",
	"gear": [],  # se empieza en ropa interior; el equipo se consigue jugando
}


## PATH, o la de la variable PIXELCOMBAT_CHARACTER (pruebas: la partida del dueño no se toca).
static func path() -> String:
	var other := OS.get_environment("PIXELCOMBAT_CHARACTER")
	return PATH if other.is_empty() else other


static func exists() -> bool:
	return FileAccess.file_exists(path())


static func load_character() -> Dictionary:
	var data := DEFAULT.duplicate(true)
	if exists():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path()))
		if parsed is Dictionary:
			data.merge(parsed, true)
	return data


static func save_character(data: Dictionary) -> void:
	var file := FileAccess.open(path(), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))


## Viste un personaje ya construido (`build()` hecho, con `sex` puesto antes).
static func apply(character: LowpolyCharacter, data: Dictionary) -> void:
	character.face = data["face"]
	character.hair = data["hair"]
	character.beard = data["beard"]
	character.skin = Color(String(data["skin"]))
	character.hair_color = Color(String(data["hair_color"]))
	character.eye_color = Color(String(data["eye_color"]))
	for slot: String in LowpolyCharacter.SLOTS:
		character.equip(slot, "knight" if slot in data["gear"] else "")
	character.refresh()
