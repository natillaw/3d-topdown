extends Node
## Revisión del kit: todas las caras, peinados, barbas y armaduras con contorno, en varias poses,
## y comprobación de que la pintura sobrevive a refresh(), equip(), dye() y flash().

const Diorama := preload("res://tools/styles/diorama.gd")
const ANIMS := ["ual1/Idle", "ual1/Jog_Fwd", "ual1/Sword_Attack", "ual1/Jump", "ual2/Idle_Shield",
		"ual2/Sword_Regular_A", "ual1/Sword_Idle", "ual1/Walk"]
const SKINS := [Color(0.81, 0.63, 0.51), Color(0.93, 0.76, 0.65), Color(0.55, 0.38, 0.27), Color(0.36, 0.23, 0.16)]

var dir := OS.get_environment("CAPTURE_DIR")
var fails := 0


func _ready() -> void:
	await _robustness()
	await _effects()
	for sex: String in ["male", "female"]:
		await _grid("piezas_" + sex, sex, false, 1.0)
		await _grid("armaduras_" + sex, sex, true, 1.0)
	await _grid("oscuras_noche", "male", true, 0.0)
	print("INFO fallos de pintura: %d" % fails)
	get_tree().quit()


func _unpainted(c: LowpolyCharacter) -> int:
	var count := 0
	for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
		if mi.visible:
			for s in mi.mesh.get_surface_count():
				if not mi.get_surface_override_material(s) is ShaderMaterial:
					count += 1
	return count


func _expect(c: LowpolyCharacter, step: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var count := _unpainted(c)
	fails += count
	print("INFO %s: %d superficies sin pintar" % [step, count])


func _robustness() -> void:
	var c := Fighter.new()
	add_child(c)
	c.build()
	ArtKit.apply_character(c)
	await _expect(c, "build")
	for slot: String in LowpolyCharacter.SLOTS:
		c.equip(slot, "knight")
	c.arm()
	await _expect(c, "equip + arm")
	c.skin = SKINS[2]
	c.hair = "largo"
	c.refresh()
	c.equip("head", "")
	await _expect(c, "refresh + quitar casco")
	var before := (c._armor.chest[0] as MeshInstance3D).get_surface_override_material(0)
	c.dye(Color(0.55, 0.3, 0.22))
	await _expect(c, "dye")
	var after := (c._armor.chest[0] as MeshInstance3D).get_surface_override_material(0)
	print("INFO dye cambia el color: %s" % (before != after))
	fails += int(before == after)
	c.flash()
	await get_tree().create_timer(0.3).timeout
	await _expect(c, "flash")
	ArtKit.apply_character(c)
	await _expect(c, "apply dos veces")
	c.queue_free()


## Cientos de golpes seguidos no deben crear más nodos que la reserva.
func _effects() -> void:
	var fx := ArtFx.new()
	add_child(fx)
	var most := 0
	for i in 120:
		fx.impact(Vector3.ZERO)
		fx.blood(Vector3.ZERO)
		fx.shockwave(Vector3.ZERO, 2.0)
		fx.advance(1.0 / 30.0)
		most = maxi(most, fx.get_child_count())
	print("INFO efectos tras 120 golpes: %d nodos (tope %d)" % [most, ArtFx.MAX_PIECES])
	fails += int(most > ArtFx.MAX_PIECES + ArtFx.MAX_TRAILS)
	fx.queue_free()


func _grid(file: String, sex: String, armored: bool, day: float) -> void:
	var view := Diorama.viewport(Vector2i(1600, 900))
	add_child(view)
	var world := Node3D.new()
	view.add_child(world)
	var art := ArtKit.environment(day)
	world.add_child(art)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	floor_mesh.mesh = plane
	floor_mesh.material_override = ArtKit.material("grass_flat" if day > 0.5 else "foliage", Color.WHITE if day > 0.5 else Color(0.5, 0.5, 0.5))
	world.add_child(floor_mesh)
	var right := Vector3(1, 0, -1).normalized()
	var toward := Vector3(1, 0, 1).normalized()
	for i in 8:
		var c := Fighter.new()
		c.sex = sex
		c.face = LowpolyCharacter.FACES[i % 4]
		c.hair = LowpolyCharacter.HAIRS[i]
		c.beard = "sin" if sex == "female" else LowpolyCharacter.BEARDS[(i + i / 4) % 4]
		c.skin = SKINS[i % 4]
		world.add_child(c)
		c.build()
		if armored:
			for slot: String in LowpolyCharacter.SLOTS:
				if slot != "head" or i % 2 == 0:
					c.equip(slot, "knight")
			c.arm()
		ArtKit.apply_character(c)
		if day < 0.5:
			c.dye(Color(0.3, 0.2, 0.2))
		c.position = right * ((i % 4) - 1.5) * 1.5 + toward * ((i / 4) - 0.5) * 2.4
		c.rotation.y = deg_to_rad(45.0 + [0, 40, -40, 150][(i + i / 4) % 4])
		var anim: String = ANIMS[i] if armored else "ual1/Idle"
		c.set_process(false)
		c.player.play(anim)
		c.player.seek(c.player.get_animation(anim).length * 0.4, true)
		c.player.speed_scale = 0.0
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.6
	var basis := Basis.from_euler(Vector3(deg_to_rad(-20.0 if not armored else -35.264), deg_to_rad(45.0), 0))
	cam.transform = Transform3D(basis, Vector3(0, 0.85, 0) + basis.z * 25.0)
	world.add_child(cam)
	cam.make_current()
	for i in 8:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s.png" % [dir, file])
	view.queue_free()
	await get_tree().process_frame
