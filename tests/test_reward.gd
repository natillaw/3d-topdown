extends SceneTree
## Al completar el piso 1 sin picar nada, cada clase puede fabricar una pieza en su taller. Solo la primera vez.

const FloorServer := preload("res://net/floor_server.gd")
const PATH := "user://test_reward.json"

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL ", what)


func _initialize() -> void:
	for class_id: String in ["warrior", "rogue", "mage", "archer"]:
		DirAccess.remove_absolute(PATH)
		var server := FloorServer.new(1, {"save_path": PATH, "mission": "clasico"})
		var me: PlayerSim = server.world.player
		me.safe_zone = true
		me.switch_class(class_id)
		me.safe_zone = false
		check(me.class_id == class_id, "clase " + class_id)
		me.materials.clear()
		me.gold = 0
		var recipe := CraftApi.starter_recipe(class_id)
		check(not recipe.is_empty(), "%s: hay pieza básica" % class_id)
		server._complete_floor()
		me.safe_zone = true
		var why := Crafting.reason(me, String(recipe.get("id", "")), 1, 1)
		check(why == "", "%s: se puede fabricar %s (%s)" % [class_id, recipe.get("id", "?"), why])
		var had := me.materials.duplicate()
		server._complete_floor()
		check(me.materials == had, "%s: la segunda vez no se repite" % class_id)
		print(class_id, ": ", recipe.get("id", "?"), " ", had)
	check(CraftApi.material_source("ore_t1") == "vetas (Bosque del Cuervo)", CraftApi.material_source("ore_t1"))
	DirAccess.remove_absolute(PATH)
	print("test_reward: ", fails, " fallos")
	quit(1 if fails else 0)
