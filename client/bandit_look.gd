class_name BanditLook
extends RefCounted
## Aspecto de los bandidos del Cuervo (solo presentación). Cada uno se reconoce por tamaño, silueta y color; el granate
## es el de la banda. Lo usan la arena y puede usarlo el cliente del piso: `dress` sobre un Fighter recién creado, y
## `telegraph`/`strike` para sus avisos (el arquero tensa y suelta, los demás arman el golpe).

const PX := 1.0 / 40.0
const GRANATE := "#a42a40"
const KINDS := ["bandit_swordsman", "bandit_thug", "bandit_archer", "crow_captain"]


## Viste a `fighter` y devuelve las prendas sueltas que cuelgan de sus huesos (para ocultarlas si cambia de aspecto).
static func dress(fighter: Fighter, kind: String) -> Array[Node3D]:
	var wear: Array[Node3D] = []
	var cloth := ArtKit.material("accent", Color(0.7, 0.9, 1.5), true)
	if kind in CreatureLook.KINDS:  # los bichos del bosque: cuerpo propio en vez de persona
		wear.append(CreatureLook.mount(fighter, kind))
		return wear
	match kind:
		"bandit_thug":
			_thug(fighter, wear, cloth)
		"bandit_archer":
			_archer(fighter, wear, cloth)
		"crow_captain":
			_captain(fighter, wear, cloth)
		_:
			_swordsman(fighter, wear, cloth)
	return wear


## El aviso de un ataque: la pose que lo anuncia y la marca en el suelo. Devuelve la marca para `CombatFx.stop`.
## `attack` y `at` como los manda el servidor (en px); `at` es el punto de caída si salta.
static func telegraph(fighter: Fighter, fx: CombatFx, attack: Dictionary, at: Vector3, seconds: float) -> int:
	var creature := CreatureLook.of(fighter)
	if creature != null:
		creature.wind_up(seconds, String(attack["id"]))
		if String(attack["shape"]) == "projectile":
			var aim := Vector3(attack["dir"][0], 0, attack["dir"][1])
			return fx.art.telegraph_line(at, aim, float(attack["range"]) * PX, float(attack["width"]) * PX, seconds)
		return fx.warn(attack, at, seconds)
	if String(attack["shape"]) != "projectile":
		fighter.telegraph(attack["clip"], seconds)
		return fx.warn(attack, at, seconds)
	# El tirador tensa (los demás arman el brazo) y la línea, o el abanico, apunta hasta que suelta.
	if fighter.class_id == "archer":
		fighter.start_clip("arc_draw_hold")
	else:
		fighter.telegraph(attack["clip"], seconds)
	var dir := Vector3(attack["dir"][0], 0, attack["dir"][1])
	var reach: float = attack["range"] * PX
	var spread := float(attack.get("arc", 0.0))
	if spread > 0.0 and spread < 180.0:
		return fx.art.telegraph_cone(at, dir, reach, spread, seconds)
	return fx.art.telegraph_line(at, dir, reach, float(attack["width"]) * PX, seconds, "danger")


## El golpe sale.
static func strike(fighter: Fighter, fx: CombatFx, attack: Dictionary) -> void:
	var creature := CreatureLook.of(fighter)
	if creature != null:
		creature.strike()
		return
	if String(attack["shape"]) == "projectile" and fighter.class_id == "archer":
		fighter.start_clip("arc_release")
	elif not attack["leap"]:
		fx.trail(fighter, "hurt", 0.14)


static func _swordsman(fighter: Fighter, wear: Array[Node3D], cloth: Material) -> void:
	_gear(fighter, ["chest", "hands", "legs", "boots"])
	fighter.repaint({"tela": GRANATE, "acero": "#8a5c44", "acero_osc": "#543a30", "cuero": "#764c38", "oro": "#b98a4a",
			"rojo": GRANATE, "legs.tela": "#6c544a"})
	var cap := SphereMesh.new()
	cap.is_hemisphere = true
	cap.radius = 0.134
	cap.height = 0.14
	_wear(fighter, wear, ["Head", "head"], cap, Vector3(0, 1.755, -0.005), cloth)
	_wear(fighter, wear, ["Head", "head"], _tube(0.137, 0.135, 0.045), Vector3(0, 1.762, -0.005), cloth)
	var tail := _box(0.05, 0.2, 0.025)
	for side: float in [-1.0, 1.0]:
		_wear(fighter, wear, ["Head", "head"], tail, Vector3(side * 0.04, 1.66, -0.15), cloth, Vector3(0.45, 0, side * 0.3))
	_sash(fighter, wear, cloth)


## Matón: el doble de ancho, hombreras de hierro con pinchos, calvo y barbudo, y una maza.
static func _thug(fighter: Fighter, wear: Array[Node3D], cloth: Material) -> void:
	fighter.scale = Vector3(1.34, 1.18, 1.28)
	_head(fighter, "veterano", "calvo", "larga")
	_gear(fighter, ["shoulders", "hands", "legs", "boots"])  # sin pechera: a torso descubierto se le ve el bulto
	fighter.repaint({"tela": "#5a2430", "acero": "#4e5262", "acero_osc": "#2e2f3a", "cuero": "#4a3026", "oro": "#6a6e7c",
			"rojo": GRANATE, "legs.tela": "#4a3a38"})
	var iron := ArtKit.material("metal_dark", Color(0.75, 0.75, 0.8), true)
	for side: float in [-1.0, 1.0]:
		var spike := _cone(0.055, 0.17)
		for i in 2:
			_wear(fighter, wear, ["spine_03"], spike, Vector3(side * (0.25 + i * 0.08), 1.65 - i * 0.04, -0.02), iron,
					Vector3(0, 0, -side * (0.35 + i * 0.45)))
	var strap := _box(0.11, 0.66, 0.05)
	for turn: float in [-0.65, 0.65]:
		_wear(fighter, wear, ["spine_02"], strap, Vector3(0, 1.32, 0.135), ArtKit.material("leather", Color(0.6, 0.55, 0.5), true),
				Vector3(0, 0, turn))
	_sash(fighter, wear, cloth)
	_mace(fighter)


## Arquero: menudo, capucha y capa corta granates, carcaj a la espalda y arco.
static func _archer(fighter: Fighter, wear: Array[Node3D], cloth: Material) -> void:
	fighter.set_class("archer")
	fighter.scale = Vector3(0.9, 0.95, 0.9)
	_head(fighter, "fino", "corto", "sin")
	_gear(fighter, ["hands", "legs", "boots", "chest"])
	fighter.repaint({"tela": "#b08a58", "acero": "#c2a374", "acero_osc": "#8a6a46", "cuero": "#8a5f3c", "oro": "#8a5f3c",
			"rojo": GRANATE, "legs.tela": "#6e5642"})
	var hood := SphereMesh.new()
	hood.radius = 0.165
	hood.height = 0.33
	hood.is_hemisphere = true
	_wear(fighter, wear, ["Head", "head"], hood, Vector3(0, 1.73, -0.035), cloth, Vector3(-0.3, 0, 0))
	_wear(fighter, wear, ["Head", "head"], _cone(0.085, 0.24), Vector3(0, 1.82, -0.19), cloth, Vector3(-1.9, 0, 0))
	_wear(fighter, wear, ["Head", "head"], _tube(0.155, 0.2, 0.17, false), Vector3(0, 1.66, -0.055), cloth)
	_cape(fighter, wear, cloth, 0.5, 0.56, 1.55, 1.16)
	var quiver := (load("res://assets/models/lowpoly/quiver.glb") as PackedScene).instantiate() as Node3D
	quiver.scale = Vector3.ONE * 1.15
	_hang(fighter, wear, ["spine_03"], quiver, Vector3(-0.08, 1.33, -0.23), Vector3(0, 0, 0.55))


## Capitán: más alto, capa granate hasta los tobillos, plumas de cuervo en los hombros, insignia de oro y espada grande.
static func _captain(fighter: Fighter, wear: Array[Node3D], cloth: Material) -> void:
	fighter.scale = Vector3.ONE * 1.26
	_head(fighter, "duro", "media", "corta")
	_gear(fighter, ["shoulders", "chest", "hands", "legs", "boots"])
	fighter.repaint({"tela": "#8a1e36", "acero": "#3a3644", "acero_osc": "#262330", "cuero": "#3a2830", "oro": "#e8b136",
			"rojo": GRANATE, "legs.tela": "#33262e"})
	_cape(fighter, wear, cloth, 0.56, 0.92, 1.56, 0.2)
	var feather := _cone(0.06, 0.4)
	var black := ArtKit.material("metal_dark", Color(0.3, 0.24, 0.34), true)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var piece := _wear(fighter, wear, ["spine_03"], feather, Vector3(side * (0.22 + i * 0.05), 1.55 - i * 0.05, -0.1 - i * 0.015),
					black, Vector3(-0.35, 0, -side * (1.9 + i * 0.22)))  # caídas: plumas, no pinchos
			piece.scale.x *= 1.3
			piece.scale.z *= 0.3
	var gold := ArtKit.material("gold", Color.WHITE, true)
	var badge := _wear(fighter, wear, ["spine_03"], _tube(0.075, 0.075, 0.025, true), Vector3(0, 1.45, 0.19), gold, Vector3(PI / 2.0, 0, 0))
	badge.scale.y = 1.0
	_wear(fighter, wear, ["spine_03"], _box(0.1, 0.022, 0.015), Vector3(0, 1.45, 0.21), black, Vector3(0, 0, 0.6))
	# Cresta de plumas rojas: se le distingue por encima de los demás.
	for i in 3:
		var plume := _wear(fighter, wear, ["Head", "head"], _cone(0.045, 0.24), Vector3(0, 1.92 - i * 0.025, -0.02 - i * 0.075),
				cloth, Vector3(-0.5 - i * 0.35, 0, 0))
		plume.scale.x *= 0.45
	_sash(fighter, wear, cloth)
	if fighter.sword != null:
		fighter.sword.scale = Vector3(1.25, 1.18, 1.25)


static func _head(fighter: Fighter, face: String, hair: String, beard: String) -> void:
	fighter.face = face
	fighter.hair = hair
	fighter.beard = beard
	fighter.hair_color = Color(0.17, 0.11, 0.09)
	fighter.refresh()


static func _gear(fighter: Fighter, slots: Array) -> void:
	for slot: String in LowpolyCharacter.SLOTS:
		fighter.equip(slot, "knight" if slot in slots else "")


static func _sash(fighter: Fighter, wear: Array[Node3D], cloth: Material) -> void:
	var waist := _wear(fighter, wear, ["spine_01"], _tube(0.205, 0.215, 0.13), Vector3(0, 1.055, 0.0), cloth)
	waist.scale.z *= 0.84
	_wear(fighter, wear, ["pelvis"], _box(0.09, 0.3, 0.03), Vector3(0.11, 0.87, 0.19), cloth, Vector3(-0.08, 0, 0.12))


## Capa en `Cape.SPANS` tramos colgada de los hombros: se abre hacia abajo, se dobla y sigue el movimiento.
static func _cape(fighter: Fighter, wear: Array[Node3D], cloth: Material, top: float, bottom: float, from: float, to: float) -> void:
	_hang(fighter, wear, ["spine_03"], Cape.new(fighter, cloth, top, bottom, from - to), Vector3(0, from, -0.17))


class Cape extends Node3D:
	const SPANS := 3

	var fighter: Node3D
	var span := 0.0  # largo de cada tramo, en metros del personaje en reposo
	var _parts: Array[MeshInstance3D] = []
	var _bend: Array[float] = []
	var _last := Vector3.INF
	var _velocity := Vector3.ZERO
	var _time := 0.0

	func _init(of: Node3D, cloth: Material, top: float, bottom: float, length: float) -> void:
		fighter = of
		span = length / SPANS
		process_priority = 100  # con la pose del cuadro ya puesta
		for i in SPANS:
			var part := MeshInstance3D.new()
			part.mesh = _panel(lerpf(top, bottom, i / float(SPANS)), lerpf(top, bottom, (i + 1.0) / SPANS))
			part.material_override = cloth
			part.top_level = true
			add_child(part)
			_parts.append(part)
			_bend.append(0.12)

	## Un tramo de dos caras, colgando desde su borde de arriba, con tres pliegues para que no parezca una tabla.
	func _panel(upper: float, lower: float) -> ArrayMesh:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)  # caras planas: cada pliegue coge la luz a su manera
		var folds := [[-0.5, 0.05], [-0.22, -0.035], [0.0, 0.025], [0.24, -0.04], [0.5, 0.05]]
		for f in folds.size() - 1:
			var left: Array = folds[f]
			var right: Array = folds[f + 1]
			var quad := [Vector3(left[0] * upper, 0.012, left[1] * upper), Vector3(right[0] * upper, 0.012, right[1] * upper),
					Vector3(right[0] * lower, -span, right[1] * lower), Vector3(left[0] * lower, -span, left[1] * lower)]
			for order: Array in [[0, 1, 2, 0, 2, 3], [2, 1, 0, 3, 2, 0]]:
				for i: int in order:
					tool.set_color(Color.WHITE)
					tool.set_uv(Vector2(quad[i].x, quad[i].y))
					tool.add_vertex(quad[i])
		tool.generate_normals()
		return tool.commit()

	func _process(delta: float) -> void:
		if delta <= 0.0 or not is_inside_tree():
			return
		var at := global_position
		var moved := (at - _last) / delta if _last != Vector3.INF else Vector3.ZERO
		if moved.length() > 25.0:  # reaparece en otro sitio
			moved = Vector3.ZERO
		_last = at
		_velocity = _velocity.lerp(moved, minf(1.0, 8.0 * delta))
		_time += delta
		var ahead := global_basis.z
		ahead.y = 0.0
		ahead = ahead.normalized() if ahead.length() > 0.01 else fighter.global_basis.z.normalized()
		var yaw := Basis.looking_at(-ahead)
		var grow := fighter.global_basis.get_scale()
		var speed := _velocity.dot(ahead)
		# Si lo que cuelga no cabe hasta el suelo (agachado), la capa se tiende hacia atrás.
		var room := clampf((at.y - fighter.global_position.y - 0.04) / (span * SPANS * grow.y), 0.0, 1.0)
		var floor_bend := acos(room)
		var joint := at
		for i in SPANS:
			var share := (i + 1.0) / SPANS
			var flutter := sin(_time * 7.0 - i * 1.4) * (0.02 + 0.03 * minf(absf(speed), 4.0)) * share
			var target := 0.05 + i * 0.13 + clampf(speed * 0.24, -0.1, 1.1) * share + clampf(-_velocity.y * 0.1, 0.0, 0.8) * share + flutter
			target = clampf(maxf(target, floor_bend * (0.75 + 0.25 * i)), 0.04, 1.5)
			# Cada tramo llega con retraso respecto al de arriba: así ondea.
			_bend[i] = lerpf(_bend[i], target, minf(1.0, (13.0 - i * 3.5) * delta))
			var turn := yaw * Basis(Vector3.RIGHT, _bend[i])
			_parts[i].global_transform = Transform3D(turn.scaled_local(grow), joint)
			joint += turn * Vector3(0, -span * grow.y, 0)


## Maza a dos manos hecha a mano: mango de madera, cabeza de hierro y seis pinchos. Sustituye a la espada.
static func _mace(fighter: Fighter) -> void:
	var mace := Node3D.new()
	var iron := ArtKit.material("metal_dark", Color(0.8, 0.8, 0.85), true)
	var head := CylinderMesh.new()
	head.top_radius = 0.105
	head.bottom_radius = 0.105
	head.height = 0.24
	head.radial_segments = 6
	head.rings = 0
	_piece(mace, head, Vector3(0, 0.86, 0), iron)
	_piece(mace, _tube(0.028, 0.034, 1.1, true), Vector3(0, 0.3, 0), ArtKit.material("wood", Color(0.9, 0.85, 0.8), true))
	var spike := _cone(0.042, 0.11)
	var bright := ArtKit.material("metal", Color.WHITE, true)
	for i in 6:
		var angle := TAU * i / 6.0
		var out := Vector3(cos(angle), 0, sin(angle))
		_piece(mace, spike, Vector3(0, 0.86, 0) + out * 0.14, bright, Basis(Quaternion(Vector3.UP, out)))
	_piece(mace, spike, Vector3(0, 1.045, 0), bright)
	_piece(mace, _tube(0.13, 0.13, 0.05, true), Vector3(0, 0.73, 0), ArtKit.material("accent", Color(0.7, 0.9, 1.5), true))
	fighter.sword.get_parent().add_child(mace)
	mace.transform = fighter.sword.transform
	fighter.sword.visible = false
	fighter.sword = mace


static func _piece(parent: Node3D, mesh: Mesh, at: Vector3, material: Material, basis := Basis.IDENTITY) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.transform = Transform3D(basis, at)
	parent.add_child(piece)


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = Vector3(x, y, z)
	return box


static func _tube(top: float, bottom: float, height: float, capped := false) -> CylinderMesh:
	var tube := CylinderMesh.new()
	tube.top_radius = top
	tube.bottom_radius = bottom
	tube.height = height
	tube.cap_top = capped
	tube.cap_bottom = capped
	tube.radial_segments = 12
	tube.rings = 0
	return tube


static func _cone(radius: float, height: float) -> CylinderMesh:
	var cone := _tube(0.0, radius, height, true)
	cone.radial_segments = 6
	return cone


## Cuelga una prenda suelta de un hueso, colocada en coordenadas del personaje en reposo.
static func _wear(fighter: Fighter, wear: Array[Node3D], bones: Array, mesh: Mesh, at: Vector3, material: Material,
		turn := Vector3.ZERO) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	_hang(fighter, wear, bones, piece, at, turn)
	return piece


static func _hang(fighter: Fighter, wear: Array[Node3D], bones: Array, node: Node3D, at: Vector3, turn := Vector3.ZERO) -> void:
	var bone := -1
	for id: String in bones:
		bone = fighter.skeleton.find_bone(id) if bone < 0 else bone
	var holder := BoneAttachment3D.new()
	holder.bone_name = fighter.skeleton.get_bone_name(bone)
	fighter.skeleton.add_child(holder)
	var size := node.scale
	node.transform = fighter.skeleton.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.from_euler(turn), at)
	node.scale = size
	holder.add_child(node)
	wear.append(holder)
