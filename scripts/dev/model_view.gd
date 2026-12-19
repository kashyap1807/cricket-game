extends Node3D
## Developer scene: renders the imported human model from the front and side.

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.6, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	add_child(sun)
	for i in 2:
		var m: Node3D = load("res://assets/characters/man_base_rigged.glb").instantiate()
		add_child(m)
		m.position = Vector3(-0.8 + i * 1.6, 0, 0)
		m.rotation.y = 0.0 if i == 0 else PI / 2.0
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.0, 4.2), Vector3(0, 0.9, 0))
	cam.fov = 45
