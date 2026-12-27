extends SkeletonModifier3D
## Cambia las proporciones sin escalar huesos: mueve las articulaciones, deforma los vértices en
## reposo según sus pesos y recalcula las poses de enlace. Así no se despega ni se cizalla nada.

const PRESETS := {
	# tamaño de cabeza, manos, pies y hombros; grosor de brazos, piernas y torso
	"Realista": {},
	"Heroico": {"head": 1.17, "hand": 1.22, "foot": 1.17, "shoulder": 1.17, "girth": 1.08},
}

var _rest_local: Array[Vector3] = []
var _new_local: Array[Vector3] = []
var _factor: Array[float] = []


## Aplica `preset` a un personaje ya construido y equipado (antes de poner armas).
static func apply(character: Node, preset: String) -> void:
	var p: Dictionary = PRESETS[preset]
	if p.is_empty():
		return
	var modifier: SkeletonModifier3D = load("res://tools/styles/proportions.gd").new()
	var skeleton: Skeleton3D = character.skeleton
	modifier._reshape(skeleton, character.meshes, p)
	skeleton.add_child(modifier)


func _reshape(skeleton: Skeleton3D, meshes: Array, p: Dictionary) -> void:
	var count := skeleton.get_bone_count()
	var rest: Array[Transform3D] = []
	for i in count:
		rest.append(skeleton.get_bone_global_rest(i))
	var moved: Array[Vector3] = []
	var shape: Array = []  # deformación alrededor de cada articulación
	for i in count:
		var name := skeleton.get_bone_name(i)
		var parent := skeleton.get_bone_parent(i)
		var kind := _kind(name)
		var girth: float = p.get("girth", 1.0)
		var basis := Basis.IDENTITY
		if kind in ["head", "hand", "foot"]:
			basis = Basis.from_scale(Vector3.ONE * float(p.get(kind, 1.0)))
		elif kind == "shoulder":
			basis = Basis.from_scale(Vector3.ONE * float(p.get("shoulder", 1.0)))
		elif kind in ["leg", "arm"]:
			# Engorda en perpendicular sin cambiar de largo.
			var axis := Vector3.UP if kind == "leg" else Vector3.RIGHT
			basis = Basis.from_scale(Vector3.ONE * girth + axis * (1.0 - girth))
		elif kind == "torso":
			basis = Basis.from_scale(Vector3(girth, 1.0, girth))
		shape.append(basis)
		if parent < 0:
			moved.append(rest[i].origin)
			continue
		var offset := rest[i].origin - rest[parent].origin
		var parent_name := skeleton.get_bone_name(parent)
		if name.begins_with("upperarm"):
			offset *= float(p.get("shoulder", 1.0))
		elif parent_name == "pelvis" and name.begins_with("thigh"):
			offset.x *= girth
		else:
			offset = shape[parent] * offset
		moved.append(moved[parent] + offset)
	# Que los pies sigan en el suelo.
	var foot := skeleton.find_bone("foot_l")
	var ground: float = moved[foot].y - rest[foot].origin.y * float(p.get("foot", 1.0))
	for i in count:
		if skeleton.get_bone_name(i) != "root":
			moved[i].y -= ground
	for mi: MeshInstance3D in meshes:
		if not mi.visible:
			continue
		var own := shape
		if String(mi.name) == "Armor_shoulders":
			# Las hombreras van pesadas al brazo: se agrandan alrededor de esa articulación.
			own = shape.duplicate()
			for bone in ["upperarm_l", "upperarm_r"]:
				own[skeleton.find_bone(bone)] = Basis.from_scale(Vector3.ONE * float(p.get("shoulder", 1.0)))
		_deform(mi, skeleton, rest, moved, own)
	for i in count:
		var parent := skeleton.get_bone_parent(i)
		var local := skeleton.get_bone_rest(i)
		_rest_local.append(local.origin)
		if parent >= 0:
			local.origin = rest[parent].basis.inverse() * (moved[i] - moved[parent])
		else:
			local.origin = moved[i]
		_new_local.append(local.origin)
		var old_length := _rest_local[i].length()
		_factor.append(local.origin.length() / old_length if old_length > 0.001 else 1.0)
		skeleton.set_bone_rest(i, local)
		skeleton.set_bone_pose_position(i, local.origin)


func _kind(bone: String) -> String:
	if bone == "Head":
		return "head"
	for pair: Array in [["hand", "hand"], ["thumb", "hand"], ["index", "hand"], ["middle", "hand"], ["ring", "hand"],
			["pinky", "hand"], ["foot", "foot"], ["ball", "foot"], ["clavicle", "shoulder"], ["upperarm", "arm"],
			["lowerarm", "arm"], ["thigh", "leg"], ["calf", "leg"], ["pelvis", "torso"], ["spine", "torso"]]:
		if bone.begins_with(pair[0]):
			return pair[1]
	return ""


func _deform(mi: MeshInstance3D, skeleton: Skeleton3D, rest: Array[Transform3D], moved: Array[Vector3],
		shape: Array) -> void:
	var skin := mi.skin.duplicate() as Skin
	var bone_of: Array[int] = []
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(b))
		bone_of.append(bone)
		skin.set_bind_pose(b, skin.get_bind_pose(b) * Transform3D(Basis.IDENTITY, rest[bone].origin - moved[bone]))
	var source := mi.mesh as ArrayMesh
	var out := ArrayMesh.new()
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / verts.size()
		for i in verts.size():
			var sum := Vector3.ZERO
			var total := 0.0
			for k in per:
				var w := weights[i * per + k]
				if w > 0.0:
					var bone := bone_of[bones[i * per + k]]
					sum += w * (moved[bone] + (shape[bone] as Basis) * (verts[i] - rest[bone].origin))
					total += w
			verts[i] = sum / total
		arrays[Mesh.ARRAY_VERTEX] = verts
		var format := source.surface_get_format(s)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		out.surface_set_material(s, source.surface_get_material(s))
	mi.mesh = out
	mi.skin = skin


## Las animaciones solo mueven la pelvis y la raíz: se escala ese desplazamiento.
func _process_modification() -> void:
	var skeleton := get_skeleton()
	for i in _new_local.size():
		var animated := skeleton.get_bone_pose_position(i)
		if animated.distance_squared_to(_new_local[i]) < 1e-8:
			continue
		skeleton.set_bone_pose_position(i, _new_local[i] + (animated - _rest_local[i]) * _factor[i])
