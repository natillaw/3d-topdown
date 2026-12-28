class_name CreatureLook
extends Node3D
## Bichos del bosque hechos por código (limo y araña), solo presentación. El cuerpo cuelga de un Fighter con el esqueleto
## oculto, así la arena y el piso lo mueven, lo encaran y lo matan como a cualquier enemigo. Se anima solo: respira en
## reposo, avisa con `wind_up` y golpea con `strike`. Se monta desde `BanditLook.dress`.

const KINDS := ["slime", "slime_small", "spider"]
const GEL := preload("res://client/creature_gel.gdshader")

var fighter: Fighter
var kind := "slime"
var body := Node3D.new()
var parts: Array[MeshInstance3D] = []
var _legs: Array = []  # [muslo, pata, cadera, pie en reposo, grupo de paso]
var _time := 0.0
var _stride := 0.0
var _last := Vector3.INF
var _speed := 0.0
var _wind := 0.0
var _wind_left := 0.0
var _attack := ""
var _hit_left := 0.0
var _dead := 0.0


static func mount(of: Fighter, what: String) -> CreatureLook:
	var look := CreatureLook.new()
	look.fighter = of
	look.kind = what
	of.skeleton.visible = false
	of.add_child(look)
	look._build()
	return look


static func of(who: Fighter) -> CreatureLook:
	for child in who.get_children():
		if child is CreatureLook:
			return child
	return null


## Aviso: `seconds` hasta que sale el golpe.
func wind_up(seconds: float, attack: String) -> void:
	_wind = maxf(seconds, 0.05)
	_wind_left = _wind
	_attack = attack


func strike() -> void:
	_wind_left = 0.0
	_hit_left = 0.35


static func _paint(role: String, tint: Color) -> Material:
	return ArtKit._material(role, ArtKit.PALETTE[role] * tint, false, 2, true)


func _part(parent: Node3D, mesh: Mesh, material: Material, at := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.scale = size
	parent.add_child(part)
	parts.append(part)
	return part


static func _ball(radius: float, segments := 10) -> SphereMesh:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = segments
	ball.rings = segments / 2
	return ball


func _build() -> void:
	add_child(body)
	var dark := _paint("metal_dark", Color(0.25, 0.22, 0.3))
	if kind == "spider":
		var hide := _paint("metal_dark", Color(0.62, 0.42, 0.66))
		var red := _paint("accent", Color(1.2, 0.9, 0.9))
		_part(body, _ball(0.3), hide, Vector3(0, 0.06, -0.3), Vector3(1.0, 0.85, 1.25))
		_part(body, _ball(0.19), hide, Vector3(0, 0.0, 0.14))
		_part(body, _ball(0.09, 6), red, Vector3(0, 0.3, -0.33), Vector3(0.7, 0.3, 1.5))
		for side: float in [-1.0, 1.0]:
			_part(body, _ball(0.045, 6), red, Vector3(side * 0.07, 0.08, 0.3))
			_part(body, _ball(0.028, 6), red, Vector3(side * 0.14, 0.06, 0.25))
			var fang := CylinderMesh.new()
			fang.top_radius = 0.035
			fang.bottom_radius = 0.0
			fang.height = 0.13
			fang.radial_segments = 5
			_part(body, fang, dark, Vector3(side * 0.06, -0.11, 0.3))
			for i in 4:
				var reach := 0.62 if i in [0, 3] else 0.68
				var yaw := deg_to_rad(38.0 + i * 34.0) * side
				var foot := Vector3(sin(yaw), 0, cos(yaw)) * reach
				var thigh := _part(self, _limb(0.045, 0.035), hide)
				var shin := _part(self, _limb(0.034, 0.008), dark)
				_legs.append([thigh, shin, Vector3(side * 0.12, 0.33, 0.18 - i * 0.08), foot, (i + int(side > 0.0)) % 2])
		return
	var small := kind == "slime_small"
	# El material "water" de ArtKit es la superficie de un lago (espuma según el color de vértice): aquí no vale.
	var gel := ShaderMaterial.new()
	gel.shader = GEL
	gel.render_priority = 1  # por encima del aviso del suelo, para que no le cambie el color
	gel.set_shader_parameter("tint", Color("4fc3ee") if small else Color("2a8fe0"))
	gel.set_shader_parameter("deep", Color("1668b0") if small else Color("12489c"))
	gel.set_shader_parameter("edge", Color("0b2a55"))
	_part(body, _ball(0.19), _paint("water_deep", Color(0.2, 0.2, 0.55)), Vector3(0, 0.22, -0.05), Vector3(1.0, 0.8, 1.0))
	_part(body, _dome(), gel)
	for side: float in [-1.0, 1.0]:
		_part(body, _ball(0.08, 8), _paint("eye_white", Color.WHITE), Vector3(side * 0.13, 0.34, 0.36))
		_part(body, _ball(0.048, 6), dark, Vector3(side * 0.13, 0.34, 0.43))
	scale = Vector3.ONE * (0.68 if small else 1.15)


## Cuerpo del limo: una gota de una sola piel, con la base plana y desparramada en el suelo.
static func _dome() -> ArrayMesh:
	var profile := [Vector2(0, 0.66), Vector2(0.13, 0.64), Vector2(0.25, 0.57), Vector2(0.35, 0.46), Vector2(0.42, 0.32),
			Vector2(0.46, 0.18), Vector2(0.54, 0.07), Vector2(0.56, 0.025), Vector2(0.48, 0.004)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const AROUND := 18
	for ring in profile.size():
		var point: Vector2 = profile[ring]
		var along: Vector2 = profile[mini(ring + 1, profile.size() - 1)] - profile[maxi(ring - 1, 0)]
		var normal := Vector2(-along.y, along.x).normalized()
		for i in AROUND:
			var turn := Basis(Vector3.UP, TAU * i / AROUND)
			# El borde del suelo ondula un poco: un charco, no un plato.
			var wide := point.x * (1.0 + (0.07 * sin(i * TAU / 6.0) if point.y < 0.1 else 0.0))
			tool.set_normal(turn * (Vector3.UP if ring == 0 else Vector3(normal.x, normal.y, 0)))
			tool.add_vertex(turn * Vector3(wide, point.y, 0))
	for ring in profile.size() - 1:
		for i in AROUND:
			var a := ring * AROUND + i
			var b := ring * AROUND + (i + 1) % AROUND
			for index: int in [a, b, a + AROUND, b, b + AROUND, a + AROUND]:
				tool.add_index(index)
	return tool.commit()


static func _limb(from: float, to: float) -> CylinderMesh:
	var limb := CylinderMesh.new()
	limb.bottom_radius = from
	limb.top_radius = to
	limb.height = 1.0
	limb.radial_segments = 5
	limb.rings = 0
	return limb


## Estira un segmento de `a` a `b`.
static func _span(part: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var along := b - a
	var basis := Basis(Quaternion(Vector3.UP, along.normalized()))
	part.transform = Transform3D(basis.scaled_local(Vector3(1, along.length(), 1)), (a + b) * 0.5)


func _process(delta: float) -> void:
	if delta <= 0.0 or not is_inside_tree():
		return
	_time += delta
	var at := global_position
	var moved := Vector2(at.x - _last.x, at.z - _last.z).length() / delta if _last != Vector3.INF else 0.0
	_last = at
	_speed = lerpf(_speed, minf(moved, 6.0), minf(1.0, 10.0 * delta))
	_stride += delta * (2.0 + _speed * 7.0)
	_wind_left = maxf(0.0, _wind_left - delta)
	_hit_left = maxf(0.0, _hit_left - delta)
	_dead = _dead + delta if fighter.is_dead() else 0.0
	var loading := 1.0 - _wind_left / _wind if _wind_left > 0.0 else 0.0
	# El destello al recibir un golpe (y al avisar) cae sobre el bicho. No va en `meshes`: ArtKit las fundiría.
	var lit: Material = fighter._flash_material if fighter._flash > 0.0 else null
	for part in parts:
		part.material_overlay = lit
	visible = _dead < 1.4
	if kind == "spider":
		_pose_spider(loading)
	else:
		_pose_slime(loading)


func _pose_slime(loading: float) -> void:
	var breathe := sin(_time * 3.2)
	var squash := 1.0 + 0.09 * breathe
	var lift := 0.0
	if _speed > 0.3:  # avanza a botes
		var hop := absf(sin(_stride * 0.8))
		lift = hop * 0.16
		squash = 0.82 + 0.34 * hop
	var wide := 1.0 / sqrt(squash)
	var size := Vector3(wide, squash, wide)
	var shake := 0.0
	if loading > 0.0:  # se hincha antes de saltar o reventar
		size = size.lerp(Vector3(1.5, 1.45, 1.5), loading)
		shake = sin(_time * 55.0) * 0.035 * loading
	elif _hit_left > 0.0:
		var flat := _hit_left / 0.35
		size = Vector3(1.0 + 0.5 * flat, 1.0 - 0.45 * flat, 1.0 + 0.5 * flat)
	if _dead > 0.0:  # se derrama y se consume
		var spread := minf(_dead * 5.0, 1.0)
		var left := 1.0 - clampf((_dead - 0.7) / 0.7, 0.0, 1.0)
		size = Vector3(1.0 + 0.9 * spread, maxf(1.0 - 0.9 * spread, 0.1), 1.0 + 0.9 * spread) * maxf(left, 0.01)
		lift = 0.0
	body.scale = size
	body.position = Vector3(shake, lift, 0)


func _pose_spider(loading: float) -> void:
	var rearing := loading if _attack == "web" else 0.0
	var crouch := loading if _attack == "pounce" else 0.0
	var fold := minf(_dead * 4.0, 1.0)
	var height := 0.36 + 0.025 * sin(_time * 3.6) - 0.16 * crouch + 0.1 * rearing - 0.2 * fold
	body.position = Vector3(sin(_time * 50.0) * 0.02 * loading, height, 0)
	body.rotation = Vector3(-0.6 * rearing + 0.12 * crouch + (0.3 * _hit_left if _attack == "pounce" else 0.0), 0, PI * fold)
	body.position.y += 0.12 * fold
	var pulse := 1.0 + 0.04 * sin(_time * 5.0) + 0.25 * rearing
	parts[0].scale = Vector3(pulse, 0.85 * pulse, 1.25)
	for i in _legs.size():
		var leg: Array = _legs[i]
		var hip: Vector3 = leg[2] + Vector3(0, height - 0.33, 0)
		var foot: Vector3 = leg[3]
		var phase := _stride + PI * float(leg[4])
		var walking := minf(_speed, 1.0)
		foot += Vector3(0, maxf(0.0, sin(phase)) * 0.14, cos(phase) * 0.12) * walking
		# En reposo, alguna pata tantea el suelo.
		foot.y += maxf(0.0, sin(_time * 2.3 + i * 2.1) - 0.85) * 0.7 * (1.0 - walking)
		if i % 4 == 0:  # las delanteras se alzan al escupir
			foot += Vector3(0, 0.7, 0.05) * rearing
		foot = foot.lerp(Vector3(foot.x, 0.0, foot.z) * (1.0 + 0.25 * crouch), crouch)
		var knee := hip.lerp(foot, 0.45) + Vector3(0, 0.34 - 0.1 * crouch, 0)
		if fold > 0.0:  # muerta: patas arriba y encogidas
			foot = foot.lerp(Vector3(foot.x * 0.3, 0.55, foot.z * 0.3), fold)
			knee = knee.lerp(Vector3(leg[3].x * 0.6, 0.45, leg[3].z * 0.6), fold)
		_span(leg[0], hip, knee)
		_span(leg[1], knee, foot)
