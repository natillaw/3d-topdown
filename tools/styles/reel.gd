extends Node
## Muestra en movimiento con la cámara del juego, fotograma a fotograma (con --fixed-fps 30), y
## prueba de "hervor": la misma imagen con la cámara desplazada debe coincidir píxel a píxel.
## CAPTURE_DIR=... godot --path . --fixed-fps 30 ... res://tools/styles/reel.tscn   (CRAWL=1: la prueba)

const Diorama := preload("res://tools/styles/diorama.gd")
const Scenery := preload("res://tools/styles/scenery.gd")
const FPS := 30
const FRAMES := 276
const PX := 1.0 / 40.0

var dir := OS.get_environment("CAPTURE_DIR")
var view: SubViewport
var diorama: Node3D
var cam: Camera3D
var fx: ArtFx
var hero: Fighter
var female: Fighter
var enemy: Fighter
var combo_done := {}


func _ready() -> void:
	view = Diorama.viewport(Vector2i(1280, 720))
	add_child(view)
	diorama = Diorama.new()
	view.add_child(diorama)
	diorama.build(false)
	hero = diorama.hero
	female = diorama.female
	enemy = diorama.enemy
	for fighter: Fighter in [hero, female, enemy]:
		for anim: String in ["ual1/Idle", "ual1/Jog_Fwd", "ual1/Sword_Idle", "ual1/Jump"]:
			fighter.player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	cam = diorama.camera(false)
	cam.make_current()
	if OS.get_environment("CRAWL") == "1":
		await _crawl()
	else:
		await _reel()
	get_tree().quit()


func _at(x: float, y: float) -> Vector3:
	return Scenery.at(x, y)


func _follow(target: Vector3, snap := true) -> void:
	var basis := Basis.from_euler(Vector3(deg_to_rad(Diorama.PITCH), deg_to_rad(Diorama.YAW), 0))
	cam.transform = Transform3D(basis, target + Vector3.UP * 0.8 + basis.z * 25.0)
	if snap:
		ArtKit.snap_camera(cam, view.size.y)


## Lleva a un personaje hacia `goal`; devuelve su velocidad.
func _walk(fighter: Fighter, goal: Vector3, speed: float, delta: float) -> float:
	var flat := Vector3(fighter.position.x, 0, fighter.position.z)
	var next := flat.move_toward(goal, speed * delta)
	var step := next - flat
	fighter.position = Vector3(next.x, fighter.position.y, next.z)
	if step.length() > 0.001:
		fighter.face_to(Vector2(step.x, step.z), delta)
		return speed
	return 0.0


func _strike(combo: int) -> void:
	var direction := ((enemy.position - hero.position) * Vector3(1, 0, 1)).normalized()
	var contact := enemy.position + Vector3.UP * 1.15 - direction * 0.3
	var finisher := combo == 2
	fx.slash(hero.position + Vector3.UP * 1.05, direction, 1.75, 120.0, "gold" if finisher else "steel", combo == 1,
			[0.22, -0.22, 0.0][combo])
	fx.impact(contact, "gold", 1.6 if finisher else 1.0)
	fx.dust(hero.position, 0.8)
	if finisher:
		fx.shockwave(enemy.position, 1.5, "gold")
		fx.cracks(enemy.position, 0.9)
		fx.vulnerable(enemy, 1.3)
	hero.hitstop(0.07 if finisher else 0.035)
	enemy.flash()


func _reel() -> void:
	fx = ArtFx.new()
	diorama.add_child(fx)
	hero.position = _at(0.2, 4.8)
	female.position = _at(-3.0, -0.4)
	enemy.position = _at(1.7, 0.45)
	hero.face_to(Vector2(1, 0), 1.0, 100.0)
	female.face_to(Vector2(0.7, 0.7), 1.0, 100.0)
	var delta := 1.0 / FPS
	var front := enemy.position + (_at(-1.0, 0.2) - _at(0, 0)) * 1.25  # donde se planta el héroe
	var starts := [2.3, 2.75, 3.2]  # los tres golpes
	for frame in FRAMES:
		var t := frame * delta
		var speed := 0.0
		if t < 2.3:
			speed = _walk(hero, front, 4.0, delta)
		elif t >= 6.0:
			speed = _walk(hero, _at(1.8, 4.2), 3.4, delta)
		if speed == 0.0 and t > 1.0 and t < 6.0:
			var to := enemy.position - hero.position
			hero.face_to(Vector2(to.x, to.z), delta)
		var to_hero := hero.position - enemy.position
		enemy.face_to(Vector2(to_hero.x, to_hero.z), delta, 6.0)
		for i in 3:
			if t >= starts[i] and not combo_done.has(i):
				combo_done[i] = 0.0
				hero.attack(["ual2/Sword_Regular_A", "ual2/Sword_Regular_B", "ual2/Sword_Regular_C"][i],
						0.5, 0.14, 0.3, 0.0, 0.6 if i == 2 else 1.0)
				fx.sword_trail(hero, "gold" if i == 2 else "steel", 0.24)
			if combo_done.has(i) and combo_done[i] >= 0.0:
				combo_done[i] += delta
				if combo_done[i] >= 0.14:
					combo_done[i] = -1.0
					_strike(i)
		# Salto.
		var jump := (t - 4.4) / 0.8
		var airborne := jump > 0.0 and jump < 1.0
		if frame == int(5.2 * FPS):
			fx.dust(Vector3(hero.position.x, 0, hero.position.z), 1.3, "dust", 7)
		hero.position.y = 4.0 * jump * (1.0 - jump) * 1.3 if airborne else 0.0
		if speed > 0.0 and not airborne and frame % 7 == 0:
			fx.dust(hero.position, 0.5, "dust", 1)
		hero.pose(delta, speed, airborne, false, true)
		enemy.pose(delta, 0.0, false, false, true)
		# El personaje femenino espera y después corre detrás del héroe.
		var run := _walk(female, _at(-1.8, 1.6), 3.0, delta) if t >= 5.2 and t < 7.0 else 0.0
		if t >= 7.0:
			run = _walk(female, _at(0.2, 3.4), 3.0, delta)
		female.play("ual1/Jog_Fwd" if run > 0.0 else "ual1/Idle", 0.12, run / 3.6 if run > 0.0 else 1.0)
		_follow(Vector3(hero.position.x, hero.position.y * 0.5, hero.position.z))
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png("%s/f%04d.png" % [dir, frame])
	print("GRABADO %d fotogramas" % FRAMES)


## Cámara quieta frente a desplazada en píxeles enteros y fraccionarios; personajes parados.
func _crawl() -> void:
	ArtKit.material("water").set_shader_parameter("water_speed", 0.0)
	diorama.art.grade.visible = false
	for fighter: Fighter in [hero, female, enemy]:
		fighter.player.speed_scale = 0.0
		fighter.set_process(false)
	var base := Vector3(-0.5, 0, 0.5)
	var pixel := cam.size / 720.0
	for shot: Array in [["a", 0.0, true], ["b", 40.0, true], ["c", 40.4, true], ["d", 40.4, false]]:
		var right := Basis(Vector3.UP, deg_to_rad(Diorama.YAW)).x
		_follow(base, true)
		cam.global_position += right * float(shot[1]) * pixel
		if shot[2]:
			ArtKit.snap_camera(cam, 720.0)
		for i in 6:
			await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png("%s/crawl_%s.png" % [dir, shot[0]])
	print("GRABADO prueba de hervor")
