extends SceneTree
## godot --headless --path . -s res://tools/sim_town.gd [-- estilo]
## Juega diez pisos con tres estilos (bondadoso, cruel, indiferente) e imprime la crónica del pueblo.

## Actos de cada piso según el estilo.
const DEEDS := {
	"bondadoso": [["spared_captain"], ["smoked_hives", "helped_scout", "paid_merchant"], ["freed_children_first", "freed_prisoner"],
		["protected_culprit"], ["allied_veyra"], ["returned_relic"], ["told_lookouts_truth"], ["opened_bridge"], ["lit_beacons"], ["named_garrick"]],
	"cruel": [["delivered_captain"], ["burned_hives"], ["freed_apothecary_first", "left_prisoner"], ["accused_culprit", "robbed_merchant"],
		["allied_rask"], ["sold_relic"], ["told_lookouts_truth"], ["closed_bridge"], ["sent_friend_danger"], ["killed_garrick"]],
	"indiferente": [["delivered_captain"], ["ignored_scout"], ["freed_apothecary_first"], ["hushed_culprit", "gambled"],
		["fought_both"], ["sold_relic"], ["kept_lookouts_blind"], ["closed_bridge"], ["sent_friend_danger"], ["exiled_garrick"]],
}
## Marcas que se ganan explorando (no son actos): el manantial del piso 2 y el silbato de la Vigía en el 7.
const FOUND := {"bondadoso": {2: "vado_water", 7: "vigia_whistle"}, "cruel": {2: "vado_water"}, "indiferente": {}}
## Qué respuesta da cada estilo a cada decisión.
const ANSWERS := {
	"bondadoso": {"gift": 0, "gift_back": 0, "brann_bell": 0, "mira_relic": 0, "lena_dye": 0, "lena_informer": 1, "tomas_wood": 0,
		"ottis_secret": 0, "pip_sword": 0, "bram_garrick": 0, "ilaria_buy": 1},
	"cruel": {"gift": 1, "gift_back": 1, "brann_bell": 1, "mira_relic": 1, "lena_dye": 1, "lena_informer": 0, "tomas_wood": 1,
		"ottis_secret": 2, "pip_sword": 2, "bram_garrick": 1, "ilaria_buy": 0},
	"indiferente": {"gift": 2, "gift_back": 1, "brann_bell": 1, "mira_relic": 1, "lena_dye": 1, "lena_informer": 2, "tomas_wood": 1,
		"ottis_secret": 1, "pip_sword": 1, "bram_garrick": 2, "ilaria_buy": 2},
}
const CLASSES := {"bondadoso": "warrior", "cruel": "rogue", "indiferente": "archer"}
const VISITS := ["blacksmith", "alchemist", "tailor", "carpenter", "tavern", "child", "gate_guard_a", "ilaria",
	"merchant", "old_man", "lookout"]


func _initialize() -> void:
	var wanted := OS.get_cmdline_user_args()
	for style: String in DEEDS:
		if wanted.is_empty() or style in wanted:
			_play(style)
	quit()


func _play(style: String) -> void:
	var tower := TowerState.new()
	var town := tower.town
	town.hero_class = CLASSES[style]
	print("\n================ %s (%s) ================" % [style.to_upper(), CLASSES[style]])
	var told := 0
	town.sync(tower)
	for n: int in range(1, 11):
		for deed: String in DEEDS[style][n - 1]:
			tower.memory.record(deed, n, TownMind.data()["deeds"][deed]["tags"])
		if FOUND[style].has(n):
			tower.set_flag(FOUND[style][n])
		var seen_props := FloorStory.return_props(tower).map(func(o: Dictionary) -> String: return o["kind"])
		tower.complete(n)
		town.sync(tower)
		print("\n--- Tras el piso %d ---" % n)
		for entry: Dictionary in town.chronicle.slice(told):
			print("  · " + String(entry["text"]))
		told = town.chronicle.size()
		if n <= FloorStory.WRITTEN:
			var fresh := FloorStory.return_props(tower).map(func(o: Dictionary) -> String: return o["kind"]) \
					.filter(func(k: String) -> bool: return not k in seen_props)
			print("  [se ve] %s" % [", ".join(fresh)])
			for id: String in TownMind.people():
				if town.is_absent(id, tower):
					continue
				for pair: Array in FloorStory.return_lines(town, id, tower):
					if pair[2] == n:
						print("  [se oye] %s: «%s»" % [TownMind.short(id), pair[1]])
		var waiting: Array = town.jobs.keys().filter(func(k: String) -> bool: return String(town.jobs[k].get("at", "")) == "offer")
		if not waiting.is_empty():
			print("  [encargos a la espera] %s" % ", ".join(waiting))
		# El indiferente solo pasa por el pueblo de vez en cuando.
		if style == "indiferente" and not n in [1, 3, 5, 8, 10]:
			continue
		var quoted := 0
		for i: int in VISITS.size():
			var id: String = VISITS[(i + n * 3) % VISITS.size()]
			if town.is_absent(id, tower):
				continue
			var said := town.talk(id, tower, {"gear": "bare" if style == "indiferente" else "", "night": false})
			var prompt: String = said["prompt"]
			if not prompt.is_empty():
				var key := prompt.get_slice("_", 1) if prompt.get_slice("_", 1) == "gift" else prompt
				if prompt.ends_with("_gift_back"):
					key = "gift_back"
				var pick: int = int(ANSWERS[style].get(key, 0))
				print("  %s: «%s»" % [TownMind.short(id), said["line"]])
				print("     → %s" % said["options"][pick])
				print("  %s: «%s»" % [TownMind.short(id), town.choose(id, prompt, pick, tower)])
			elif quoted < 4:
				quoted += 1
				print("  %s [%s]: «%s»" % ["Rufo" if tower.has_flag("sub_" + id) else TownMind.short(id), town.mood(id, tower), said["line"]])
		told = town.chronicle.size()
	print("\n--- Al final ---")
	for id: String in VISITS:
		var head := town.mind(id)
		print("  %-8s cariño %3d · respeto %3d · miedo %2d · precio x%.2f%s" % [TownMind.short(id), head.opinion[0], head.opinion[1],
			head.opinion[2], town.price(id, tower), " · (ya no está)" if town.is_absent(id, tower) else ""])
