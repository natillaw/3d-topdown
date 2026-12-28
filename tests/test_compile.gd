extends SceneTree
## godot --headless --path . -s res://tests/test_compile.gd
## Todos los .gd del proyecto compilan y la torre genera sus pisos (un script que no compila solo se nota al cargarlo).

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func scripts(folder: String) -> Array:
	var out: Array = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			out.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		if not sub.begins_with("."):
			out.append_array(scripts(folder.path_join(sub)))
	return out


func _initialize() -> void:
	var all := scripts("res://")
	var broken := all.filter(func(path: String) -> bool:
		var script := load(path) as GDScript
		return script == null or not script.can_instantiate())
	for path: String in broken:
		print("     no compila: ", path)
	check(broken.is_empty() and all.size() > 50, "los %d scripts compilan" % all.size())

	var generator: Object = load("res://game/world/tower_generator.gd")
	for number: int in [1, 5, 10]:
		var layout: Object = generator.generate(number, TowerState.new().world_seed) if generator.can_instantiate() else null
		check(layout != null and String(layout.title).begins_with("Piso %d · " % number) and not layout.enemies.is_empty(),
				"genera el piso %d (%s)" % [number, layout.title if layout != null else "nada"])
	print("FALLOS: %d" % failures)
	quit(1 if failures > 0 else 0)
