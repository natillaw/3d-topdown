extends SceneTree
## godot --headless --path . -s res://tests/test_warrior_anims.gd
## Comprueba que las animaciones propias del guerrero y sus metadatos dicen lo mismo, enlazan y no dan tirones.

const CHAINS := [["basic_1", "basic_2"], ["basic_2", "basic_3"], ["heavy_raise", "heavy_hold"], ["heavy_hold", "heavy_release"],
		["charge_start", "charge_run"], ["counter_hold", "counter_hit"], ["whirl_start", "whirl_loop"], ["whirl_loop", "whirl_end"],
		["block", "parry"], ["block", "block_hit"], ["stagger", "opened"],
		["ber_basic_1", "ber_basic_2"], ["ber_basic_2", "ber_basic_3"], ["muro_basic_1", "muro_basic_2"], ["muro_basic_2", "muro_basic_3"],
		["cab_basic_1", "cab_basic_2"], ["cab_basic_2", "cab_basic_3"], ["cab_counter_hold", "cab_counter_hit"], ["muro_block", "muro_block_hit"]]
const LIMBS := ["pelvis", "spine_03", "Head", "upperarm_r", "lowerarm_r", "hand_r", "upperarm_l", "thigh_l", "calf_l", "thigh_r", "calf_r"]

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var clips := WarriorAnims.clips()
	for sex: String in ["male", "female"]:
		var hero := LowpolyCharacter.new()
		hero.sex = sex
		root.add_child(hero)
		hero.build()
		WarriorAnims.install(hero)
		hero.set_process(false)
		var player := hero.player
		var wrong: Array[String] = []
		for id: String in clips:
			var info: Dictionary = clips[id]
			if not player.has_animation("war/" + id) or absf(player.get_animation("war/" + id).length - info["length"]) > 0.001:
				wrong.append(id)
			elif info.has("contact") and not (info["contact"][0] < info["contact"][1] and info["contact"][1] <= info["length"]):
				wrong.append(id + " (contacto)")
			elif not info["loop"] and info["chain"] > info["length"]:
				wrong.append(id + " (enlace)")
		check(wrong.is_empty(), "%s: clips y metadatos coinciden (%d) %s" % [sex, clips.size(), wrong])
		wrong.clear()
		for id: String in clips:
			if clips[id]["loop"]:
				var gap := _difference(_pose(hero, id, 0.0), _pose(hero, id, float(clips[id]["length"]) - 0.0001))
				if gap > 6.0:
					wrong.append("%s %.0f°" % [id, gap])
		check(wrong.is_empty(), "%s: los bucles cierran %s" % [sex, wrong])
		wrong.clear()
		for pair: Array in CHAINS:
			var info: Dictionary = clips[pair[0]]
			var gap := _difference(_pose(hero, pair[0], minf(info["chain"], float(info["length"]) - 0.0001) if not info["loop"] else 0.0), _pose(hero, pair[1], 0.0))
			if gap > 16.0:  # lo que queda es giro de muñeca y lo tapa la mezcla de 0,05 s
				wrong.append("%s>%s %.0f°" % [pair[0], pair[1], gap])
		check(wrong.is_empty(), "%s: cada golpe empieza donde acaba el anterior %s" % [sex, wrong])
		hero.free()
	check(absf(WarriorAnims.travel("thrust", 9.0) - 1.02) < 0.01 and WarriorAnims.travel("thrust", 0.0) == 0.0, "avance de la estocada")
	check(WarriorAnims.variant("basic_1", "ber") == "ber_basic_1" and WarriorAnims.variant("stomp", "ber") == "stomp", "variante por evolución")
	quit(1 if failures else 0)


func _pose(hero: LowpolyCharacter, id: String, time: float) -> Dictionary:
	hero.player.play("war/" + id)
	hero.player.pause()
	hero.player.seek(time, true)
	var out := {}
	for bone: String in LIMBS:
		out[bone] = hero.skeleton.get_bone_global_pose(hero.skeleton.find_bone(bone)).basis.get_rotation_quaternion()
	return out


func _difference(a: Dictionary, b: Dictionary) -> float:
	var worst := 0.0
	for bone: String in a:
		worst = maxf(worst, rad_to_deg((a[bone] as Quaternion).angle_to(b[bone])))
	return worst
