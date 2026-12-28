extends RefCounted
## Ritmo del combate elegido por el jugador, guardado en user://settings.cfg. Sin elegir, el de data/rules.json.
## En un duelo en red no cuenta: manda el del anfitrión, que es el de los datos.

const PATH := "user://settings.cfg"
const CHOICES := [0.75, 0.85, 0.92, 1.0]


static func chosen() -> float:
	var config := ConfigFile.new()
	config.load(PATH)  # si no existe, se queda vacío
	var value := float(config.get_value("combat", "pace", CombatTuning.pace()))
	return value if CHOICES.has(value) else CombatTuning.pace()


static func choose(value: float) -> void:
	var config := ConfigFile.new()
	config.load(PATH)
	config.set_value("combat", "pace", value)
	config.save(PATH)
