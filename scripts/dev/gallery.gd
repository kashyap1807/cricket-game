extends Node3D
## Developer scene: shows the cricketer rig in its main poses side by side.
## godot --path . res://scenes/gallery.tscn

var rigs: Array = []
var t := 0.0


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.7, 0.85)
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	ground.material_override = WorldBuilder.mat(Color(0.3, 0.55, 0.25))
	add_child(ground)

	var kits := [
		{"shirt": Color(0.1, 0.25, 0.6), "headgear": "helmet", "pads": true, "gloves": true},
		{"shirt": Color(0.85, 0.5, 0.1), "headgear": "cap", "cap": Color(0.6, 0.3, 0.05)},
		{"shirt": Color(0.85, 0.5, 0.1), "headgear": "helmet", "pads": true, "keeper": true, "cap": Color(0.5, 0.25, 0.05)},
		{"shirt": Color(0.96, 0.96, 0.96), "trousers": Color(0.12, 0.12, 0.15), "headgear": "hat", "cap": Color(0.95, 0.95, 0.9), "shoes": Color(0.1, 0.1, 0.1)},
		{"shirt": Color(0.85, 0.5, 0.1), "headgear": "cap", "cap": Color(0.6, 0.3, 0.05)},
	]
	for i in kits.size():
		var r := Rig.new()
		add_child(r)
		r.build(kits[i])
		r.position = Vector3(-4.0 + i * 2.0, 0, 0)
		rigs.append(r)
	rigs[0].snap_pose({"pelvis": Vector3(0, 0.86, 0.02), "chest_rot": Vector3(-0.35, 0.0, 0.0),
		"foot_l": Vector3(-0.22, 0, 0), "foot_r": Vector3(0.22, 0, 0)})
	rigs[0].rotation.y = PI / 2.0
	rigs[0].hand_target = {"l": Vector3(-0.02, 0.85, -0.3), "r": Vector3(-0.02, 0.76, -0.3)}
	rigs[1].snap_pose(Poses.READY)
	rigs[2].snap_pose(Poses.KEEPER)
	rigs[2].hand_target = {"l": Vector3(-0.07, 0.45, -0.38), "r": Vector3(0.07, 0.45, -0.38)}
	rigs[3].snap_pose(Poses.SIGNAL_OUT)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.6, -7.5), Vector3(0, 0.9, 0))
	cam.fov = 50


func _process(delta: float) -> void:
	t += delta
	# The last rig runs in a circle so the automatic gait is visible.
	var r: Rig = rigs[4]
	var a := t * 1.2
	r.position = Vector3(4.0 + cos(a) * 1.2, 0, sin(a) * 1.2)
	r.look_at(r.position + Vector3(-sin(a), 0, cos(a)), Vector3.UP)
