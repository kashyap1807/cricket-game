class_name WorldBuilder
extends RefCounted
## Builds the stadium, pitch, stumps and placeholder players from primitive meshes (no imported art yet).

const GROUND_SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform vec3 grass_a : source_color = vec3(0.20, 0.42, 0.15);
uniform vec3 grass_b : source_color = vec3(0.25, 0.50, 0.19);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float stripe = step(0.5, fract((p.y - 10.06) / 7.0));
	vec3 col = mix(grass_a, grass_b, stripe);
	float z = clamp(p.y, 0.0, 20.12);
	float d = length(vec2(p.x, p.y - z));
	float along = (p.y >= 0.0 && p.y <= 20.12) ? p.y : atan(p.x, p.y - z) * 27.43;
	float dots = step(0.55, fract(along / 4.57));
	col = mix(col, vec3(0.93), (1.0 - smoothstep(0.10, 0.22, abs(d - 27.43))) * dots);
	float r = length(p - vec2(0.0, 10.06));
	col = mix(col, vec3(0.96, 0.96, 0.92), 1.0 - smoothstep(0.18, 0.34, abs(r - 65.0)));
	col *= (r > 65.3) ? 0.72 : 1.0;
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""


static func mat(c: Color, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func box(size: Vector3, m: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func capsule(r: float, h: float, m: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func sphere(r: float, m: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func cylinder(r: float, h: float, m: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


## Returns a Dictionary of the nodes the game needs to drive.
static func build(root: Node3D) -> Dictionary:
	var w := {}
	_environment(root)
	_ground(root)
	_pitch(root)
	_stadium(root)
	w["stumps_striker"] = _wicket(root, 0.0)
	w["stumps_bowler"] = _wicket(root, Dims.PITCH_LENGTH)

	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 13.0
	cam.far = 600.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.6, 9.0, 52.0), Vector3(0.0, 0.7, 1.5))
	w["camera"] = cam

	var ball_m := StandardMaterial3D.new()
	ball_m.albedo_color = Color(0.75, 0.05, 0.05)
	ball_m.roughness = 0.35
	ball_m.emission_enabled = true
	ball_m.emission = Color(0.45, 0.0, 0.0)
	var ball := sphere(0.055, ball_m, Vector3(0, -5, 0), root)   # drawn a little larger than life so it is easy to follow
	w["ball"] = ball

	var trail := MeshInstance3D.new()
	trail.mesh = ImmediateMesh.new()
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.0, 0.9, 0.6, 0.7)
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail.material_override = tm
	root.add_child(trail)
	w["trail"] = trail

	var batter := make_person(Color(0.1, 0.25, 0.6), Color(0.95, 0.95, 0.95), true, true)
	batter.rotation.y = PI / 2.0          # right-hander: faces the off side, left shoulder to the bowler
	batter.position = Vector3(0.18, 0.0, 1.0)
	root.add_child(batter)
	var bat_pivot := Node3D.new()
	bat_pivot.name = "BatPivot"
	bat_pivot.position = Vector3(0.0, 1.0, -0.22)
	batter.add_child(bat_pivot)
	var wood := mat(Color(0.86, 0.74, 0.5), 0.6)
	box(Vector3(0.108, 0.56, 0.045), wood, Vector3(0.0, -0.58, 0.0), bat_pivot)
	cylinder(0.017, 0.3, mat(Color(0.1, 0.1, 0.1)), Vector3(0.0, -0.15, 0.0), bat_pivot)
	w["batter"] = batter
	w["bat"] = bat_pivot

	var non_striker := make_person(Color(0.1, 0.25, 0.6), Color(0.95, 0.95, 0.95), true, true)
	non_striker.position = Vector3(1.0, 0.0, 19.3)
	non_striker.rotation.y = 0.0
	root.add_child(non_striker)
	w["non_striker"] = non_striker

	var bowler := make_person(Color(0.75, 0.45, 0.05), Color(0.95, 0.95, 0.95), false, false)
	root.add_child(bowler)
	var arm := Node3D.new()
	arm.name = "Arm"
	arm.position = Vector3(0.24, 1.42, 0.0)
	bowler.add_child(arm)
	capsule(0.05, 0.65, mat(Color(0.75, 0.45, 0.05)), Vector3(0.0, 0.3, 0.0), arm)
	w["bowler"] = bowler
	w["bowler_arm"] = arm

	var umpire := make_person(Color(0.97, 0.97, 0.97), Color(0.12, 0.12, 0.15), false, false)
	cylinder(0.16, 0.08, mat(Color(0.95, 0.95, 0.9)), Vector3(0, 1.82, 0), umpire)
	umpire.position = Vector3(0.35, 0.0, 22.2)
	root.add_child(umpire)
	w["umpire"] = umpire

	var fielders: Array = []
	for i in 11:
		var f := make_person(Color(0.75, 0.45, 0.05), Color(0.95, 0.95, 0.95), false, false)
		root.add_child(f)
		fielders.append(f)
	w["fielders"] = fielders

	var marker := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.13
	tor.outer_radius = 0.2
	marker.mesh = tor
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.85, 0.1)
	marker.material_override = mm
	marker.scale = Vector3(1.0, 0.15, 1.0)
	marker.position = Vector3(0, 0.03, 6.0)
	root.add_child(marker)
	w["marker"] = marker

	var tracking := Node3D.new()
	root.add_child(tracking)
	w["tracking"] = tracking
	return w


static func make_person(shirt: Color, trousers: Color, helmet: bool, pads: bool) -> Node3D:
	var p := Node3D.new()
	var shirt_m := mat(shirt)
	var pants_m := mat(trousers)
	var skin_m := mat(Color(0.62, 0.45, 0.33))
	for side in [-1.0, 1.0]:
		capsule(0.075, 0.9, pants_m, Vector3(side * 0.1, 0.45, 0.0), p)
		if pads:
			box(Vector3(0.17, 0.62, 0.12), mat(Color(0.97, 0.97, 0.97)), Vector3(side * 0.1, 0.36, -0.07), p)
	capsule(0.17, 0.72, shirt_m, Vector3(0.0, 1.22, 0.0), p)
	capsule(0.05, 0.6, shirt_m, Vector3(-0.24, 1.2, -0.05), p)
	if not helmet:
		capsule(0.05, 0.6, shirt_m, Vector3(0.24, 1.2, -0.05), p)
	sphere(0.105, skin_m, Vector3(0.0, 1.68, 0.0), p)
	if helmet:
		sphere(0.125, mat(Color(0.08, 0.12, 0.3), 0.4), Vector3(0.0, 1.71, 0.01), p)
		box(Vector3(0.18, 0.1, 0.02), mat(Color(0.7, 0.7, 0.7)), Vector3(0.0, 1.64, -0.12), p)
	return p


static func _environment(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.25, 0.47, 0.8)
	sm.sky_horizon_color = Color(0.72, 0.8, 0.9)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 35.0, 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	root.add_child(sun)


static func _ground(root: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(220.0, 220.0)
	mi.mesh = pm
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.position = Dims.PITCH_CENTRE
	root.add_child(mi)


static func _pitch(root: Node3D) -> void:
	var soil := mat(Color(0.78, 0.7, 0.52), 0.95)
	box(Vector3(Dims.PITCH_WIDTH, 0.02, Dims.PITCH_LENGTH + 2.6), soil, Vector3(0.0, 0.005, Dims.PITCH_CENTRE.z), root)
	var white := mat(Color(0.98, 0.98, 0.98), 0.9)
	var lw := 0.05
	for z0 in [0.0, Dims.PITCH_LENGTH]:
		var toward := 1.0 if z0 == 0.0 else -1.0
		box(Vector3(2.64, 0.004, lw), white, Vector3(0.0, 0.017, z0), root)                                   # bowling crease
		box(Vector3(3.66, 0.004, lw), white, Vector3(0.0, 0.017, z0 + toward * Dims.POPPING_CREASE), root)    # popping crease
		for sx in [-1.0, 1.0]:
			# Return creases run from the popping crease back past the bowling crease.
			box(Vector3(lw, 0.004, 2.44), white, Vector3(sx * Dims.RETURN_CREASE_X, 0.017, z0), root)
		if z0 == 0.0:
			# Off-side wide guideline for a right-hander.
			box(Vector3(lw * 0.6, 0.004, 0.6), white, Vector3(Dims.OFF_WIDE_X, 0.017, Dims.POPPING_CREASE + 0.3), root)


static func _wicket(root: Node3D, z: float) -> Node3D:
	var w := Node3D.new()
	w.position = Vector3(0.0, 0.0, z)
	root.add_child(w)
	var m := mat(Color(0.93, 0.9, 0.82), 0.5)
	var xs := [-Dims.WICKET_HALF_WIDTH + Dims.STUMP_RADIUS, 0.0, Dims.WICKET_HALF_WIDTH - Dims.STUMP_RADIUS]
	for x in xs:
		cylinder(Dims.STUMP_RADIUS, Dims.STUMP_HEIGHT, m, Vector3(x, Dims.STUMP_HEIGHT / 2.0, 0.0), w)
	for i in 2:
		box(Vector3(0.11, 0.013, 0.013), m, Vector3(-0.055 + i * 0.11, Dims.STUMP_HEIGHT + 0.007, 0.0), w)
	return w


static func _stadium(root: Node3D) -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.12
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 512
	tex.height = 128
	tex.seamless = true
	var grad := Gradient.new()
	grad.set_color(0, Color(0.15, 0.17, 0.25))
	grad.set_color(1, Color(0.62, 0.6, 0.58))
	grad.add_point(0.4, Color(0.3, 0.22, 0.2))
	grad.add_point(0.7, Color(0.28, 0.33, 0.45))
	tex.color_ramp = grad
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_scale = Vector3(6.0, 1.5, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	var stands := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 105.0
	cm.bottom_radius = 74.0
	cm.height = 20.0
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 96
	stands.mesh = cm
	stands.material_override = m
	stands.position = Dims.PITCH_CENTRE + Vector3(0.0, 10.0, 0.0)
	root.add_child(stands)
	# Advertising boards just outside the rope.
	var board := mat(Color(0.1, 0.32, 0.55), 0.6)
	for i in 48:
		var a := TAU * i / 48.0
		var p := Dims.PITCH_CENTRE + Vector3(sin(a), 0.0, cos(a)) * 67.5
		var b := box(Vector3(8.6, 0.9, 0.15), board if i % 2 == 0 else mat(Color(0.85, 0.85, 0.85), 0.6), p + Vector3(0, 0.45, 0), root)
		b.rotation.y = a
