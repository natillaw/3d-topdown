extends SceneTree
## Hornea tools/anim/warrior_clips.gd en una AnimationLibrary por sexo y escribe los metadatos que comparten reglas y dibujo.
## Uso: tools/build_warrior_anims.sh   (con -- check no escribe nada, solo el diagnóstico)
## Con `-- <clase>` hornea tools/anim/<clase>_clips.gd en los archivos de esa clase. Un clip puede pedir además
## `reverse_l` (arma izquierda en agarre inverso: `bl` es hacia donde apunta la hoja) y el canal `flip` [grados] que
## voltea el cuerpo entero alrededor de su centro (voltereta, caída).

const Solver := preload("res://tools/anim/pose_solver.gd")
const FPS := 60.0
const OUT := "res://assets/models/anims/%s_%%s.res"  # clase
const META := "res://data/anims/%s.json"


var _ends := {}  # clip -> giros de antebrazo donde enlaza el siguiente


func _init() -> void:
	var dry := "check" in OS.get_cmdline_user_args()
	var kind := "warrior"  # "rogue" o "class=mage" hornean tools/anim/<clase>_clips.gd
	for arg: String in OS.get_cmdline_user_args():
		if arg.trim_prefix("class=") in WarriorAnims.CLASSES:
			kind = arg.trim_prefix("class=")
	var clips: Dictionary = load("res://tools/anim/%s_clips.gd" % kind).all()
	var meta := {}
	for sex: String in ["female", "male"]:
		var body := LowpolyCharacter.new()
		body.sex = sex
		root.add_child(body)
		body.build()
		var solver := Solver.new()
		solver.setup(body)
		_ends = {}
		var library := AnimationLibrary.new()
		for id: String in clips:
			var info := {}
			library.add_animation(id, _bake(solver, id, clips[id], info))
			if sex == "male":
				meta[id] = info
		if not dry:
			assert(ResourceSaver.save(library, (OUT % kind) % sex, ResourceSaver.FLAG_COMPRESS) == OK)
		body.free()
	if not dry:
		DirAccess.make_dir_recursive_absolute("res://data/anims")
		var file := FileAccess.open(META % kind, FileAccess.WRITE)
		file.store_string(JSON.stringify({"_doc": "GENERADO por tools/build_warrior_anims.sh; no editar a mano. Formato en docs/GUERRERO_KIT.md.",
				"library": OUT % kind, "clips": meta}, "\t", false))
	print("BAKE OK ", clips.size())
	quit()


func _channels(solver: RefCounted, clip: Dictionary, t: float) -> Dictionary:
	var c: Dictionary = solver.channels(clip, t)
	if clip.get("reverse_l", false):  # el pulgar va al revés que la hoja
		c["bl"] = [c["bl"][0] + 180.0, -c["bl"][1]]
	return c


## Voltea la cadera (y con ella todo el cuerpo) `degrees` hacia delante alrededor de un punto a media altura.
func _flip(solver: RefCounted, degrees: float) -> void:
	var i: int = solver.skeleton.find_bone("pelvis")
	var turn := Basis(Vector3.RIGHT, deg_to_rad(degrees))
	var old: Transform3D = solver.global[i]
	var center := Vector3(old.origin.x, old.origin.y * 0.9, old.origin.z)
	var moved := Transform3D(turn * old.basis, center + turn * (old.origin - center))
	solver.global[i] = moved
	var parent: int = solver.skeleton.get_bone_parent(i)
	solver.pose[i] = (solver.global[parent].basis.inverse() * moved.basis).get_rotation_quaternion()


func _bake(solver: RefCounted, id: String, clip: Dictionary, info: Dictionary) -> Animation:
	var length: float = clip["length"]
	var frames := roundi(length * FPS)
	var skeleton: Skeleton3D = solver.skeleton
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if clip.get("loop", false) else Animation.LOOP_NONE
	var values: Array = []
	var hips: Array[Vector3] = []
	var travel: Array = []
	var near := [9.0, "", 0.0]
	var floor_at := [9.0, 0.0]
	var fastest := [0.0, 0.0]
	var reach := 0.0
	var last_tip := Vector3.ZERO
	var last_elbow := {}
	solver.tip = float(clip.get("tip", Solver.SHORT_TIP if id.get_slice("_", 0) in ["ber", "muro", "cab"] else Solver.LONG_TIP))
	if id.begins_with("mag_"):
		solver.empty_wrist = deg_to_rad(20.0)  # la mano libre del mago va abierta y recta
	var grip: Array = []
	solver.restart(_ends.get(clip.get("after", ""), {}))
	if clip.get("loop", false):  # unas vueltas en vacío para que el final enlace con el principio
		for f in frames * 4:
			solver.solve(_channels(solver, clip, (f % frames) / FPS))
	for f in frames + 1:
		var t := minf(f / FPS, length)
		var c := _channels(solver, clip, t)
		solver.solve(c, t)
		if clip["tracks"].has("flip"):
			_flip(solver, Solver.sample(clip["tracks"]["flip"], t, clip.get("loop", false))[0])
		values.append((solver.pose as Array).duplicate())
		hips.append(solver.pelvis_position())
		if absf(t - float(clip.get("chain", length))) < 0.5 / FPS:
			_ends[id] = solver.rolls()
		travel.append(c["root"][1])
		grip.append(float(c["two"][0]))
		for side: String in (["r", "l"] if id.begins_with("ber_") else ["r"]):
			var elbow: Vector3 = solver.at("lowerarm_" + side)
			solver._note("salto_codo_" + side, elbow.distance_to(last_elbow.get(side, elbow)), t)
			last_elbow[side] = elbow
			var gap: Array = solver.clearance(side)
			if gap[0] < near[0]:
				near = [gap[0], gap[1] + "/" + side, t]
			var tip: Vector3 = solver.weapon(side) * Vector3(0, solver.tip, 0)
			if tip.y < floor_at[0]:
				floor_at = [tip.y, t]
			if side == "r":
				if f > 0 and tip.distance_to(last_tip) * FPS > fastest[0]:
					fastest = [tip.distance_to(last_tip) * FPS, t]
				last_tip = tip
				if clip.has("contact") and t >= clip["contact"][0] - 0.001 and t <= clip["contact"][1] + 0.001:
					reach = maxf(reach, Vector2(tip.x, tip.z).length())
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if bone == "root" or bone.contains("leaf"):
			continue
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, "Armature/Skeleton3D:" + bone)
		var still := true
		for f in frames + 1:
			still = still and (values[f][i] as Quaternion).angle_to(values[0][i]) < 0.001
		for f in (1 if still else frames + 1):
			# Un fotograma que cae en la recta entre sus vecinos sobra.
			if f > 0 and f < frames and (values[f - 1][i] as Quaternion).slerp(values[f + 1][i], 0.5).angle_to(values[f][i]) < 0.0004 \
					and f % 4 != 0:
				continue
			anim.rotation_track_insert_key(track, minf(f / FPS, length), values[f][i])
	var move := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(move, "Armature/Skeleton3D:pelvis")
	for f in frames + 1:
		anim.position_track_insert_key(move, minf(f / FPS, length), hips[f])

	info["length"] = length
	info["loop"] = clip.get("loop", false)
	if clip.has("contact"):
		info["contact"] = clip["contact"]
		info["reach"] = snappedf(reach, 0.01)
	info["chain"] = clip.get("chain", length)
	info["upper"] = clip.get("upper", false)
	for extra: String in ["stop", "speed"]:
		if clip.has(extra):
			info[extra] = clip[extra]
	# Cuánto agarra la izquierda la espada: un número si no cambia, o muestras [segundo, 0-1].
	if grip.max() == grip.min():
		info["grip"] = grip[0]
	else:
		info["grip"] = []
		for f in range(0, frames + 1, 2):
			info["grip"].append([snappedf(f / FPS, 0.001), snappedf(grip[f], 0.01)])
	if absf(travel[-1]) > 0.001:
		info["travel"] = []
		for f in range(0, frames + 1, 2):
			info["travel"].append([snappedf(f / FPS, 0.001), snappedf(travel[f], 0.001)])
	var line := "%-16s hoja-cuerpo %.2f %s @%.2f | punta-suelo %.2f @%.2f | vel %.0f @%.2f | alcance %.2f" % [
			id, near[0], near[1], near[2], floor_at[0], floor_at[1], fastest[0], fastest[1], reach]
	for key: String in solver.stats:
		var limit: float = {"muneca_r": 57.0, "muneca_l": 87.0, "mano_izq_cm": 1.0, "salto_codo_r": 0.17, "salto_codo_l": 0.17}.get(key, 1.0)
		if solver.stats[key][0] > limit:
			line += " | %s %.2f @%.2f" % [key, solver.stats[key][0], solver.stats[key][1]]
	print(line)
	return anim
