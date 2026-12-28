class_name ArcherGear
extends Node3D
## Equipo del arquero: arco en la mano izquierda (las palas se doblan), cuerda de dos tramos que sigue a la mano
## derecha, flecha en la cuerda o en la mano y carcaj a la espalda.
## Si el personaje es un Fighter se actualiza solo con el clip que esté sonando ("draw" y "arrow" en
## data/anims/archer.json dicen en qué segundos la mano lleva la cuerda y la flecha); si no, se llama a `update`.

const DIR := "res://assets/models/lowpoly/%s.glb"
## Puntos de la cuerda en el espacio del arco (+Y por la pala de arriba, -Z hacia el arquero).
const TIP := Vector3(0, 0.652, -0.092)
const ROOT := 0.095
const BRACE := 0.115          # de la empuñadura a la cuerda en reposo
const PULL := 0.50            # recorrido de la cuerda a arco abierto
const BEND := deg_to_rad(17.0)
const MAX_TWIST := deg_to_rad(50.0)
const ARROW_REST := Vector3(0.025, 0.0, 0.02)  # dónde descansa la flecha en la empuñadura
const STRING_COLOR := Color(0.93, 0.89, 0.76)

var character: LowpolyCharacter
## 0..1: cuánto está abierto el arco ahora mismo.
var drawn := 0.0
## 0..1: sin pulso, el arco le tiembla en la mano.
var tremble := 0.0

var _bow := Node3D.new()
var _limbs: Array[Node3D] = []
var _strings: Array[MeshInstance3D] = []
var _nocked: Node3D
var _held: Node3D
var _left: BoneAttachment3D
var _right: BoneAttachment3D
var _grip_left := Transform3D.IDENTITY
var _twist := 0.0      # giro del arco en el puño: la cuerda mira siempre a la mano que tira
var _twin: Node3D      # segunda flecha en la cuerda
var _grip_right := Transform3D.IDENTITY
var _snap := 1.0       # segundos desde que se soltó la cuerda (vibración)
var _pulling := false
var _shake := 0.0
var _aim_fix := 0.0    # giro del torso (rad) que pone la flecha cargada hacia donde mira el cuerpo
var _spine := -1
var _spine_rest := Quaternion.IDENTITY     # la del clip, antes de corregir
var _spine_written := Quaternion.IDENTITY  # lo que dejó la corrección

static var _string_mesh: BoxMesh


static func arm(p_character: LowpolyCharacter) -> ArcherGear:
	var gear := ArcherGear.new()
	gear.name = "ArcherGear"
	gear.character = p_character
	p_character.skeleton.add_child(gear)
	gear._build()
	return gear


func _build() -> void:
	process_priority = 500  # después de posar y antes de pintar
	var model := (load(DIR % "bow") as PackedScene).instantiate() as Node3D
	for part: String in ["BowGrip", "BowTop", "BowBottom"]:
		var mesh := model.find_child(part, true, false) as MeshInstance3D
		var at := mesh.transform
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		_bow.add_child(mesh)
		mesh.transform = at
		if part != "BowGrip":
			_limbs.append(mesh)
	model.free()
	_left = character.attach_to_hand(_bow, "l")
	_grip_left = _bow.transform

	_nocked = _arrow()
	_bow.add_child(_nocked)
	_twin = _arrow()
	_nocked.add_child(_twin)
	_twin.rotation.x = deg_to_rad(5.0)
	_held = _arrow()
	_right = character.attach_to_hand(_held, "r")
	_grip_right = _held.transform
	# En la mano va cogida por la mitad, apuntando hacia atrás como recién sacada del carcaj.
	_held.transform = _grip_right * Transform3D(Basis.IDENTITY, Vector3(0, -0.30, 0))
	_nocked.visible = false
	_held.visible = false

	if _string_mesh == null:
		_string_mesh = BoxMesh.new()
		_string_mesh.size = Vector3(0.009, 1.0, 0.009)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = STRING_COLOR
		_string_mesh.material = material
	for i in 2:
		var piece := MeshInstance3D.new()
		piece.mesh = _string_mesh
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.top_level = true
		add_child(piece)
		_strings.append(piece)
	_quiver()
	update(false, false)


func _arrow() -> Node3D:
	return (load(DIR % "arrow") as PackedScene).instantiate() as Node3D


## El carcaj cuelga del pecho, inclinado para que las plumas asomen por el hombro derecho.
func _quiver() -> void:
	var skeleton := character.skeleton
	var bone := skeleton.find_bone("spine_03")
	var to_character := Transform3D.IDENTITY
	var node: Node3D = skeleton
	while node != character:
		to_character = node.transform * to_character
		node = node.get_parent() as Node3D
	var height := (to_character * skeleton.get_bone_global_rest(bone)).origin.y / 1.28
	var wanted := Transform3D(Basis(Vector3.BACK, deg_to_rad(30.0)) * Basis(Vector3.RIGHT, deg_to_rad(-8.0)),
			Vector3(-0.05, 1.27 * height, -0.19))
	var attach := BoneAttachment3D.new()
	attach.name = "Quiver"
	attach.bone_name = "spine_03"
	skeleton.add_child(attach)
	var quiver := (load(DIR % "quiver") as PackedScene).instantiate() as Node3D
	quiver.transform = skeleton.get_bone_global_rest(bone).affine_inverse() * to_character.affine_inverse() * wanted
	attach.add_child(quiver)


func _process(delta: float) -> void:
	_snap += delta
	_shake += delta
	if not character is Fighter:
		return
	var fighter := character as Fighter
	var clip := String(fighter._clip).trim_prefix("war/")
	var info: Dictionary = WarriorAnims.clips().get(clip, {})
	_twin.visible = int(info.get("arrows", 1)) > 1
	update(_within(info.get("draw"), fighter._clip_time), _within(info.get("arrow"), fighter._clip_time))


static func _within(window: Variant, time: float) -> bool:
	return window is Array and time >= float(window[0]) and time < float(window[1])


func _bone_world(attach: BoneAttachment3D) -> Transform3D:
	var skeleton := character.skeleton
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(attach.bone_name))


## `pull`: la mano derecha lleva la cuerda. `arrow`: hay flecha a la vista (en la cuerda o en la mano).
func update(pull: bool, arrow: bool) -> void:
	if not is_inside_tree():
		return
	if _pulling and not pull:
		_snap = 0.0
	_pulling = pull
	_square(pull)
	var string := _bone_world(_right) * _grip_right.origin
	var wanted := 0.0
	if pull:
		var seen := (_bone_world(_left) * _grip_left).affine_inverse() * string
		wanted = clampf(atan2(-seen.x, -seen.z), -MAX_TWIST, MAX_TWIST)
	_twist = wanted if pull else _twist * 0.8
	var jitter := Vector3(sin(_shake * 47.0), sin(_shake * 61.0), sin(_shake * 53.0)) * tremble
	var grip := Transform3D(Basis.from_euler(jitter * 0.14) * _grip_left.basis, _grip_left.origin + jitter * 0.022)
	_bow.transform = grip * Transform3D(Basis(Vector3.UP, _twist), Vector3.ZERO)
	var bow := _bone_world(_left) * _bow.transform
	var nock := Vector3(0, 0, -BRACE)
	if pull:
		var hand := bow.affine_inverse() * string
		if hand.z < -BRACE:
			nock = hand
	drawn = clampf((-nock.z - BRACE) / PULL, 0.0, 1.0)
	if not pull and _snap < 0.18:
		nock.z += sin(_snap * 90.0) * 0.035 * (1.0 - _snap / 0.18)
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var root := Vector3(0, side * ROOT, 0)
		var bend := Basis(Vector3.RIGHT, -side * BEND * drawn)
		_limbs[i].transform = Transform3D(bend, root)
		var tip := root + bend * (Vector3(0, side * TIP.y, TIP.z) - root)
		_stretch(_strings[i], bow * tip, bow * nock)
		_strings[i].visible = is_visible_in_tree()
	_nocked.visible = arrow and pull
	_held.visible = arrow and not pull
	if _nocked.visible:
		var along := (ARROW_REST - nock).normalized()
		var across := along.cross(Vector3.BACK)
		if across.length_squared() < 0.001:
			across = along.cross(Vector3.RIGHT)
		across = across.normalized()
		_nocked.transform = Transform3D(Basis(across, along, across.cross(along)), nock)


## La flecha va de la mano de la cuerda a la empuñadura y los clips, muy de perfil, la dejan hasta 27° cruzada: se gira
## el torso lo que falte. Las piernas no se tocan, así que no patina.
func _square(pull: bool) -> void:
	var skeleton := character.skeleton
	if _spine < 0:
		_spine = skeleton.find_bone("spine_01")
	var pose := skeleton.get_bone_pose_rotation(_spine)
	if pose.is_equal_approx(_spine_written):  # nadie ha vuelto a posar (golpe en pausa): no se corrige dos veces
		skeleton.set_bone_pose_rotation(_spine, _spine_rest)
		pose = _spine_rest
	_spine_rest = pose
	_spine_written = pose
	if pull:
		var along := _bone_world(_left) * _grip_left * ARROW_REST - _bone_world(_right) * _grip_right.origin
		var ahead := character.global_basis.z
		var error := wrapf(atan2(ahead.x, ahead.z) - atan2(along.x, along.z), -PI, PI)
		# Con la mano aún junto al arco la línea no dice nada: entra según se abre.
		_aim_fix = clampf(error, -MAX_TWIST, MAX_TWIST) * smoothstep(0.15, 0.45, Vector2(along.x, along.z).length())
	else:
		_aim_fix *= exp(-get_process_delta_time() / 0.1)
	if absf(_aim_fix) < 0.002:
		return
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_spine)).basis.orthonormalized()
	var bone := skeleton.get_bone_global_pose(_spine).basis.orthonormalized()
	var up := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
	_spine_written = (parent.inverse() * Basis(up, _aim_fix) * bone).get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(_spine, _spine_written)


static func _stretch(piece: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var along := to - from
	var length := maxf(along.length(), 0.001)
	var up := along / length
	var across := up.cross(Vector3.RIGHT)
	if across.length_squared() < 0.001:
		across = up.cross(Vector3.BACK)
	across = across.normalized()
	piece.global_transform = Transform3D(Basis(across, up * length, across.cross(up)), (from + to) / 2.0)
