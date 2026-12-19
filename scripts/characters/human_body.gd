class_name HumanBody
extends RefCounted
## A realistic skinned human (CC0 "Man Base Mesh", assets/characters) dressed in cricket kit and posed every frame
## from a Rig. The Rig stays the animation "driver" (poses, run cycle, IK targets); this class copies its pose onto
## the human's 24-bone skeleton, solving its own two-bone IK so hands and feet land where the Rig wants them.
##
## Kit is painted by a shader: every vertex is tagged once as skin, shirt, trousers or shoe from its rest position,
## and each player gets its own shirt / trouser / shoe colours and skin tone through instance uniforms.

const MODEL := "res://assets/characters/man_base_rigged.glb"
const HIP_LIFT := 0.054          # model hips stand 5.4 cm higher than the Rig's pelvis
const ANKLE_LIFT := 0.043        # and its ankle joints are 4.3 cm higher than the Rig's

const KIT_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
instance uniform vec3 shirt_color : source_color = vec3(0.1, 0.3, 0.75);
instance uniform vec3 trouser_color : source_color = vec3(0.92, 0.92, 0.9);
instance uniform vec3 shoe_color : source_color = vec3(0.95, 0.95, 0.95);
instance uniform vec3 skin_tint : source_color = vec3(1.0, 1.0, 1.0);
varying flat float region;
void vertex() { region = COLOR.r * 3.0 + 0.01; }
void fragment() {
	vec3 tex = texture(albedo_tex, UV).rgb;
	float lum = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 col = tex * skin_tint;
	float rough = texture(rough_tex, UV).r;
	if (region > 2.5) {
		col = shoe_color * (0.55 + 0.7 * lum);
		rough = 0.5;
	} else if (region > 1.5) {
		col = trouser_color * (0.72 + 0.5 * clamp(lum * 1.5, 0.0, 1.0));
		rough = 0.9;
	} else if (region > 0.5) {
		col = shirt_color * (0.45 + 0.95 * lum);
		rough = 0.8;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	if (region < 0.5) {
		SSS_STRENGTH = 0.25;
	}
}
"""

static var _mesh: Mesh = null
static var _material: ShaderMaterial = null
static var _skin_tones := [Color(1, 1, 1), Color(0.86, 0.75, 0.68), Color(0.7, 0.56, 0.48), Color(0.55, 0.42, 0.36)]

var rig: Rig
var model: Node3D
var skel: Skeleton3D
var mesh_inst: MeshInstance3D
var parent := PackedInt32Array()
var rest_local: Array[Transform3D] = []
var rest_global: Array[Transform3D] = []
var idx := {}
var _g: Array[Transform3D] = []


## kit keys as for Rig.build: shirt, trousers, shoes, skin (index 0-3), headgear, cap, pads, gloves, keeper.
static func dress(r: Rig, kit: Dictionary) -> HumanBody:
	var h := HumanBody.new()
	h.rig = r
	h.model = (load(MODEL) as PackedScene).instantiate()
	h.model.rotation.y = PI            # the model faces +z, the Rig faces -z
	r.add_child(h.model)
	h.skel = h.model.get_node("Armature/Skeleton3D")
	h.mesh_inst = h.skel.get_node("char1")
	if h.model.has_node("AnimationPlayer"):
		h.model.get_node("AnimationPlayer").queue_free()
	h._prepare_mesh()
	h.mesh_inst.set_instance_shader_parameter("shirt_color", kit.get("shirt", Color(0.2, 0.3, 0.7)))
	h.mesh_inst.set_instance_shader_parameter("trouser_color", kit.get("trousers", Color(0.92, 0.92, 0.9)))
	h.mesh_inst.set_instance_shader_parameter("shoe_color", kit.get("shoes", Color(0.95, 0.95, 0.95)))
	h.mesh_inst.set_instance_shader_parameter("skin_tint", _skin_tones[int(kit.get("skin_tone", 0)) % _skin_tones.size()])
	for i in h.skel.get_bone_count():
		h.idx[h.skel.get_bone_name(i)] = i
		h.parent.append(h.skel.get_bone_parent(i))
		h.rest_local.append(h.skel.get_bone_rest(i))
		h.rest_global.append(h.skel.get_bone_global_rest(i))
		h._g.append(h.skel.get_bone_global_rest(i))
	h._equipment(kit)
	return h


# ------------------------------------------------------------------ kit

func _prepare_mesh() -> void:
	if _mesh == null:
		var src: ArrayMesh = mesh_inst.mesh
		var src_mat: StandardMaterial3D = src.surface_get_material(0)
		var arrays := src.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		cols.resize(verts.size())
		for i in verts.size():
			cols[i] = Color(_region(verts[i]) / 3.0, 0, 0, 1)
		arrays[Mesh.ARRAY_COLOR] = cols
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		im.generate_lods(25.0, 60.0, [])
		_mesh = im.get_mesh()
		var sh := Shader.new()
		sh.code = KIT_SHADER
		_material = ShaderMaterial.new()
		_material.shader = sh
		_material.set_shader_parameter("albedo_tex", src_mat.albedo_texture)
		_material.set_shader_parameter("normal_tex", src_mat.normal_texture)
		_material.set_shader_parameter("rough_tex", src_mat.roughness_texture)
	mesh_inst.mesh = _mesh
	mesh_inst.material_override = _material


## Which part of the kit a vertex belongs to, from its rest (A-pose) position in metres: 0 skin, 1 shirt, 2 trousers, 3 shoe.
static func _region(v: Vector3) -> float:
	var ax := absf(v.x)
	if v.y < 0.12 and ax < 0.3:
		return 3.0
	if v.y < 0.965 and ax < 0.28:
		return 2.0
	if ax > 0.19 and v.y > 0.8:
		# Arm: half sleeve from the shoulder to just above the elbow.
		var shoulder := Vector3(0.21 * signf(v.x), 1.393, -0.05)
		var elbow := Vector3(0.32 * signf(v.x), 1.168, -0.06)
		var along := (v - shoulder).dot((elbow - shoulder).normalized())
		return 1.0 if along < 0.17 else 0.0
	if v.y >= 0.965 and v.y < 1.455:
		return 1.0
	return 0.0


## Helmet / cap / hat, pads and gloves fixed to the head, shins and hands.
func _equipment(kit: Dictionary) -> void:
	var cap_col: Color = kit.get("cap", Color(0.1, 0.15, 0.35))
	var head_c := Vector3(0.0, 1.655, 0.012)
	match String(kit.get("headgear", "")):
		"helmet":
			var hn := _holder("Head")
			var shell := WorldBuilder.sphere(0.128, WorldBuilder.mat(cap_col, 0.3), head_c + Vector3(0, 0.025, -0.012), hn)
			shell.scale = Vector3(1.0, 0.92, 1.12)
			var peak := WorldBuilder.box(Vector3(0.2, 0.014, 0.09), WorldBuilder.mat(cap_col, 0.3), head_c + Vector3(0, 0.07, 0.13), hn)
			peak.rotation.x = 0.25
			var grille := WorldBuilder.mat(Color(0.7, 0.7, 0.72), 0.25)
			for i in 4:
				WorldBuilder.box(Vector3(0.17, 0.007, 0.007), grille, head_c + Vector3(0, 0.02 - i * 0.035, 0.135 - i * 0.004), hn)
			for sx in [-1.0, 1.0]:
				WorldBuilder.box(Vector3(0.007, 0.13, 0.05), grille, head_c + Vector3(sx * 0.085, -0.03, 0.12), hn)
		"cap":
			var hn2 := _holder("Head")
			var crown := WorldBuilder.sphere(0.112, WorldBuilder.mat(cap_col, 0.85), head_c + Vector3(0, 0.05, -0.005), hn2)
			crown.scale = Vector3(1.0, 0.62, 1.08)
			var brim := WorldBuilder.box(Vector3(0.17, 0.01, 0.1), WorldBuilder.mat(cap_col, 0.85), head_c + Vector3(0, 0.05, 0.125), hn2)
			brim.rotation.x = 0.12
		"hat":
			var hn3 := _holder("Head")
			WorldBuilder.cylinder(0.105, 0.085, WorldBuilder.mat(cap_col, 0.9), head_c + Vector3(0, 0.08, 0), hn3)
			WorldBuilder.cylinder(0.2, 0.012, WorldBuilder.mat(cap_col, 0.9), head_c + Vector3(0, 0.04, 0), hn3)
	if kit.get("pads", false):
		var pad_m := WorldBuilder.mat(Color(0.96, 0.96, 0.94), 0.7)
		for side in ["Left", "Right"]:
			var sx := 1.0 if side == "Left" else -1.0
			var hn4 := _holder(side + "Leg")
			WorldBuilder.box(Vector3(0.15, 0.5, 0.085), pad_m, Vector3(sx * 0.145, 0.31, 0.055), hn4)
			var roll := WorldBuilder.capsule(0.032, 0.17, pad_m, Vector3(sx * 0.14, 0.55, 0.06), hn4)
			roll.rotation.z = PI / 2.0
	if kit.get("gloves", false) or kit.get("keeper", false):
		var glove_m := WorldBuilder.mat(Color(0.95, 0.95, 0.95) if not kit.get("keeper", false) else Color(0.9, 0.88, 0.8), 0.7)
		for side in ["Left", "Right"]:
			var sx := 1.0 if side == "Left" else -1.0
			var hn5 := _holder(side + "Hand")
			var g := WorldBuilder.box(Vector3(0.1, 0.14, 0.07) * (1.3 if kit.get("keeper", false) else 1.0), glove_m,
				Vector3(sx * 0.5, 0.92, 0.03), hn5)
			g.rotation.z = sx * 0.5


## A node fixed to a bone, in which children can be placed using rest-pose model coordinates in metres.
func _holder(bone: String) -> Node3D:
	var bi := skel.find_bone(bone)
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skel.add_child(att)
	var holder := Node3D.new()
	att.add_child(holder)
	# metres -> skeleton cm, then into the bone's rest frame.
	holder.transform = skel.get_bone_global_rest(bi).affine_inverse() * Transform3D(Basis.from_scale(Vector3.ONE * 100.0), Vector3.ZERO)
	return holder


# ------------------------------------------------------------------ posing

## Copies the Rig's pose onto the skeleton. Called by the Rig after it has posed itself.
func retarget() -> void:
	# rig-local space -> skeleton space (cm). Both share the mirror for a left-hander, so it cancels out.
	var k := skel.global_transform.affine_inverse() * rig.global_transform
	var kb := k.basis.orthonormalized()
	var kb_inv := kb.inverse()
	var rig_inv := rig.global_basis.inverse()

	var q_pelvis := _rig_rot(rig.pelvis, rig_inv)
	var q_chest := _rig_rot(rig.chest, rig_inv)
	var q_head := _rig_rot(rig.head, rig_inv)

	_set_rot(idx["Hips"], kb * Basis(q_pelvis) * kb_inv, k * (rig.to_local(rig.pelvis.global_position) + Vector3(0, HIP_LIFT, 0)))
	_set_chain(idx["Spine02"], kb * Basis(q_pelvis.slerp(q_chest, 0.33)) * kb_inv)
	_set_chain(idx["Spine01"], kb * Basis(q_pelvis.slerp(q_chest, 0.66)) * kb_inv)
	_set_chain(idx["Spine"], kb * Basis(q_chest) * kb_inv)
	_set_chain(idx["neck"], kb * Basis(q_chest.slerp(q_head, 0.5)) * kb_inv)
	_set_chain(idx["Head"], kb * Basis(q_head) * kb_inv)
	for n in ["head_end", "headfront"]:
		_follow(idx[n])

	for side in ["l", "r"]:
		var s := "Left" if side == "l" else "Right"
		_set_chain(idx[s + "Shoulder"], kb * Basis(q_chest) * kb_inv)
		var wrist := k * rig.to_local((rig.wrist[side] as Node3D).global_position)
		var elbow := k * rig.to_local((rig.elbow[side] as Node3D).global_position)
		_two_bone(idx[s + "Arm"], idx[s + "ForeArm"], idx[s + "Hand"], wrist, elbow)
		_follow(idx[s + "Hand"])
		var ankle := k * (rig.to_local((rig.ankle[side] as Node3D).global_position) + Vector3(0, ANKLE_LIFT, 0))
		var knee := k * rig.to_local((rig.knee[side] as Node3D).global_position)
		_two_bone(idx[s + "UpLeg"], idx[s + "Leg"], idx[s + "Foot"], ankle, knee + (knee - ankle) * 0.0)
		var q_ankle := _rig_rot(rig.ankle[side], rig_inv)
		_set_chain(idx[s + "Foot"], kb * Basis(q_ankle) * kb_inv)
		_follow(idx[s + "ToeBase"])

	for i in _g.size():
		var local := _g[i] if parent[i] < 0 else _g[parent[i]].affine_inverse() * _g[i]
		skel.set_bone_pose_position(i, local.origin)
		skel.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())


func _rig_rot(n: Node3D, rig_inv: Basis) -> Quaternion:
	return (rig_inv * n.global_basis).orthonormalized().get_rotation_quaternion()


## Bone global = rotation r applied to its rest orientation, placed at `origin`.
func _set_rot(i: int, r: Basis, origin: Vector3) -> void:
	_g[i] = Transform3D(r * rest_global[i].basis, origin)


## Same, positioned at the end of its (already posed) parent.
func _set_chain(i: int, r: Basis) -> void:
	_g[i] = Transform3D(r * rest_global[i].basis, (_g[parent[i]] * rest_local[i]).origin)


## Keeps its rest pose relative to the (posed) parent.
func _follow(i: int) -> void:
	_g[i] = _g[parent[i]] * rest_local[i]


## Two-bone IK on the human's own limb lengths: upper bone a, lower bone b, end effector c.
func _two_bone(a: int, b: int, c: int, target: Vector3, pole: Vector3) -> void:
	var upper := _g[parent[a]] * rest_local[a]
	var s := upper.origin
	var la := rest_local[b].origin.length()
	var lb := rest_local[c].origin.length()
	var to_t := target - s
	var dist := to_t.length()
	var dir := to_t / dist if dist > 0.0001 else Vector3.DOWN
	var d := clampf(dist, 1.0, la + lb - 0.05)
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var pd := pole - s
	var perp := pd - dir * pd.dot(dir)
	perp = perp.normalized() if perp.length() > 0.0001 else dir.cross(Vector3.RIGHT).normalized()
	var e := s + (dir * cos_a + perp * sqrt(1.0 - cos_a * cos_a)) * la
	var reach := s + dir * d
	# Upper bone: rotate its current direction onto the elbow/knee direction (shortest arc keeps the twist natural).
	var cur := (upper.basis * rest_local[b].origin).normalized()
	upper.basis = Basis(_arc(cur, (e - s).normalized())) * upper.basis
	_g[a] = upper
	var lower := _g[a] * rest_local[b]
	var cur2 := (lower.basis * rest_local[c].origin).normalized()
	lower.basis = Basis(_arc(cur2, (reach - e).normalized())) * lower.basis
	_g[b] = lower


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	var dt := from.dot(to)
	if dt > 0.99999:
		return Quaternion.IDENTITY
	if dt < -0.9999:
		var axis := from.cross(Vector3.UP)
		if axis.length() < 0.01:
			axis = from.cross(Vector3.RIGHT)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(from, to)
