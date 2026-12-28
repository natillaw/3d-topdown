extends SceneTree
func _initialize() -> void:
	var l: Object = load("res://game/world/tower_generator.gd").generate(1, 20261110)
	for p in l.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = l.get(p["name"])
			print(p["name"], " = ", str(v).left(1500))
	quit()
