extends "res://tests/sim_enemies.gd"
## godot --headless --path . -s res://tests/sim_talents.gd -- [semillas] [clases]
## Cada talento de los niveles 2 y 4 contra el trío del piso 1, frente a no llevar ninguno, con las mismas semillas.
## «Ritmo»: cuánto antes cae el trío. «Daño»: cuánta vida se pierde de menos. Ninguno debe pasar de +15 %.
## No es una prueba: imprime la tabla.


func _measure(hero: String, ids: Array, seeds: int) -> Dictionary:
	talents = ids
	fired = 0
	var time := 0.0
	var taken := 0.0
	var wins := 0
	for i in seeds:
		var result := fight(100 + i, "trio", hero, true, {"by": {}})
		time += result["time"]
		taken += result["taken"]
		wins += int(result["win"])
	return {"time": time / seeds, "taken": taken / seeds, "wins": wins, "fired": float(fired) / seeds}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seeds := int(args[0]) if args else 40
	var classes: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(CLASSES.values())
	for hero in classes:
		var none := _measure(hero, [], seeds)
		print("T %s sin talentos: %.1f s · pierde %d %% · gana %d/%d" % [hero, none["time"], roundi(100.0 * none["taken"]), none["wins"], seeds])
		for tier: int in [2, 4]:
			for id: String in TalentCatalog.trait_ids(hero, tier):
				var with := _measure(hero, [id], seeds)
				print("T %s %d %s: ritmo %+d %% · daño evitado %+d puntos · gana %d/%d · salta %.1f veces" % [hero, tier, id,
						roundi(100.0 * (none["time"] / with["time"] - 1.0)), roundi(100.0 * (none["taken"] - with["taken"])), with["wins"], seeds, with["fired"]])
	quit()
