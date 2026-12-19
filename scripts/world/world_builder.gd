class_name WorldBuilder
extends RefCounted
## Builds the stadium, outfield, pitch and stumps from primitives and shaders (no imported art).

const GROUND_SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform vec3 grass_a : source_color = vec3(0.2, 0.43, 0.15);
uniform vec3 grass_b : source_color = vec3(0.235, 0.485, 0.175);
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float r = length(p - vec2(0.0, 10.06));
	// Mowing: stripes along the pitch inside the 30-yard area, a chequerboard outside it.
	float stripe = step(0.5, fract((p.y - 10.06) / 7.0));
	float cross_s = step(0.5, fract(p.x / 7.0));
	float z = clamp(p.y, 0.0, 20.12);
	float d = length(vec2(p.x, p.y - z));
	float pattern = d < 27.43 ? stripe : mix(stripe, cross_s, 0.35);
	vec3 col = mix(grass_a, grass_b, pattern);
	float n = noise(p * 0.6) * 0.6 + noise(p * 3.1) * 0.4;
	col *= 0.9 + 0.18 * n;
	float along = (p.y >= 0.0 && p.y <= 20.12) ? p.y : atan(p.x, p.y - z) * 27.43;
	float dots = step(0.55, fract(along / 4.57));
	col = mix(col, vec3(0.93), (1.0 - smoothstep(0.10, 0.22, abs(d - 27.43))) * dots);
	if (r > 65.2) { col = mix(col, vec3(0.16, 0.33, 0.13), 0.5); }
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""

const PITCH_SHADER := """
shader_type spatial;
render_mode specular_disabled;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float cracks(vec2 p) {
	vec2 g = floor(p); vec2 f = fract(p); float md = 8.0; float md2 = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 o = vec2(float(x), float(y));
		vec2 c = o + vec2(hash(g + o), hash(g + o + 17.0)) - f;
		float dd = dot(c, c);
		if (dd < md) { md2 = md; md = dd; } else if (dd < md2) { md2 = dd; }
	}
	return smoothstep(0.0, 0.06, sqrt(md2) - sqrt(md));
}
void fragment() {
	vec2 p = wp.xz;
	vec3 base = vec3(0.47, 0.39, 0.26);
	float n = noise(p * 2.0) * 0.5 + noise(p * 9.0) * 0.5;
	vec3 col = base * (0.88 + 0.2 * n);
	// A strip of grass cover down the middle, bare and darker on a good length.
	col = mix(col, vec3(0.55, 0.6, 0.38), smoothstep(0.9, 0.2, abs(p.x)) * 0.25 * noise(p * 4.0));
	col *= mix(1.0, 0.86, smoothstep(0.6, 0.0, abs(p.x)) * (smoothstep(3.0, 7.0, p.y) * smoothstep(17.0, 13.0, p.y)));
	col *= mix(0.82, 1.0, cracks(p * vec2(4.0, 2.2)));
	// Footmarks and scuffs at both creases.
	float fm = smoothstep(1.4, 0.0, length(vec2((abs(p.x) - 0.45) * 1.5, p.y - 19.7))) + smoothstep(1.2, 0.0, length(vec2((p.x - 0.2) * 1.5, p.y - 0.9)));
	col = mix(col, vec3(0.55, 0.47, 0.33), clamp(fm * (0.4 + 0.5 * n), 0.0, 0.7));
	ALBEDO = col;
	ROUGHNESS = 0.97;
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


static func glow(c: Color, energy: float = 1.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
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
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 16
	cm.rings = 6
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
	sm.radial_segments = 16
	sm.rings = 8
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
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


## Returns a Dictionary of the nodes the game needs to drive (players are built by Actors).
static func build(root: Node3D, home: Color, away: Color) -> Dictionary:
	var w := {}
	_environment(root, w)
	_ground(root)
	_pitch(root)
	w["screen"] = _stadium(root, home, away, w)
	w["stumps_striker"] = _wicket(root, 0.0)
	w["stumps_bowler"] = _wicket(root, Dims.PITCH_LENGTH)

	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 13.0
	cam.far = 700.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.6, 9.0, 52.0), Vector3(0.0, 0.7, 1.5))
	w["camera"] = cam

	var ball_m := StandardMaterial3D.new()
	ball_m.albedo_color = Color(0.75, 0.05, 0.05)
	ball_m.roughness = 0.35
	ball_m.emission_enabled = true
	ball_m.emission = Color(0.45, 0.0, 0.0)
	var ball := sphere(0.05, ball_m, Vector3(0, -5, 0), root)   # a touch larger than life so it is easy to follow
	WorldBuilder.box(Vector3(0.102, 0.006, 0.006), WorldBuilder.mat(Color(0.95, 0.92, 0.85)), Vector3.ZERO, ball)  # seam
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

	var marker := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.13
	tor.outer_radius = 0.2
	marker.mesh = tor
	marker.material_override = glow(Color(1.0, 0.85, 0.1), 1.2)
	marker.scale = Vector3(1.0, 0.15, 1.0)
	marker.position = Vector3(0, 0.03, 6.0)
	root.add_child(marker)
	w["marker"] = marker

	var tracking := Node3D.new()
	root.add_child(tracking)
	w["tracking"] = tracking
	return w


static func _environment(root: Node3D, w: Dictionary) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.45, 0.82)
	sm.sky_horizon_color = Color(0.7, 0.8, 0.92)
	sm.ground_horizon_color = Color(0.7, 0.8, 0.92)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 2.2
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	root.add_child(sun)
	w["env"] = env
	w["sky"] = sm
	w["sun"] = sun


static func _ground(root: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240.0, 240.0)
	mi.mesh = pm
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.position = Dims.PITCH_CENTRE
	root.add_child(mi)


static func _pitch(root: Node3D) -> void:
	var sh := Shader.new()
	sh.code = PITCH_SHADER
	var soil := ShaderMaterial.new()
	soil.shader = sh
	box(Vector3(Dims.PITCH_WIDTH, 0.02, Dims.PITCH_LENGTH + 2.6), soil, Vector3(0.0, 0.005, Dims.PITCH_CENTRE.z), root)
	var white := mat(Color(0.98, 0.98, 0.98), 0.9)
	var lw := 0.05
	for z0 in [0.0, Dims.PITCH_LENGTH]:
		var toward := 1.0 if z0 == 0.0 else -1.0
		box(Vector3(2.64, 0.004, lw), white, Vector3(0.0, 0.017, z0), root)                                   # bowling crease
		box(Vector3(3.66, 0.004, lw), white, Vector3(0.0, 0.017, z0 + toward * Dims.POPPING_CREASE), root)    # popping crease
		for sx in [-1.0, 1.0]:
			box(Vector3(lw, 0.004, 2.44), white, Vector3(sx * Dims.RETURN_CREASE_X, 0.017, z0), root)        # return creases
		if z0 == 0.0:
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
		var bail := box(Vector3(0.11, 0.013, 0.013), m, Vector3(-0.055 + i * 0.11, Dims.STUMP_HEIGHT + 0.007, 0.0), w)
		bail.name = "Bail%d" % i
	return w


## Tiered stands full of spectators, a roof, floodlights, sightscreens, the rope, boards and a big screen.
static func _stadium(root: Node3D, home: Color, away: Color, w: Dictionary) -> Label3D:
	var c := Dims.PITCH_CENTRE
	var concrete := mat(Color(0.55, 0.56, 0.6), 1.0)
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED
	var stands := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 106.0
	cm.bottom_radius = 74.0
	cm.height = 21.0
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 128
	stands.mesh = cm
	stands.material_override = concrete
	stands.position = c + Vector3(0.0, 10.5, 0.0)
	root.add_child(stands)
	# Perimeter wall below the front row.
	var wall := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 73.8
	wm.bottom_radius = 73.8
	wm.height = 2.2
	wm.cap_top = false
	wm.cap_bottom = false
	wm.radial_segments = 128
	wall.mesh = wm
	var wall_m := mat(Color(0.12, 0.2, 0.35), 0.7)
	wall_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	wall.material_override = wall_m
	wall.position = c + Vector3(0, 1.1, 0)
	root.add_child(wall)

	_crowd(root, home, away)

	# Roof canopy leaning in over the top rows.
	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 112.0
	rm.bottom_radius = 92.0
	rm.height = 5.0
	rm.cap_top = false
	rm.cap_bottom = false
	rm.radial_segments = 96
	roof.mesh = rm
	var roof_m := mat(Color(0.85, 0.87, 0.9), 0.5)
	roof_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	roof.material_override = roof_m
	roof.position = c + Vector3(0, 27.0, 0)
	root.add_child(roof)

	# Floodlight towers.
	var pole_m := mat(Color(0.7, 0.72, 0.75), 0.4)
	var head_m := glow(Color(1.0, 0.98, 0.9), 2.2)
	var lights: Array = []
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var p := c + Vector3(sin(a), 0, cos(a)) * 118.0
		cylinder(0.9, 58.0, pole_m, p + Vector3(0, 29.0, 0), root)
		var head := box(Vector3(12.0, 7.0, 1.2), head_m, p + Vector3(0, 58.0, 0), root)
		head.look_at(c + Vector3(0, 10, 0), Vector3.UP)
		# The floodlight itself: off by day.
		var spot := SpotLight3D.new()
		spot.spot_range = 260.0
		spot.spot_angle = 52.0
		spot.spot_angle_attenuation = 0.35
		spot.spot_attenuation = 0.4
		spot.light_color = Color(1.0, 0.97, 0.9)
		spot.light_energy = 0.0
		spot.shadow_enabled = i < 2
		spot.visible = false
		root.add_child(spot)
		spot.look_at_from_position(p + Vector3(0, 56.0, 0), c + Vector3(0, 0, 0), Vector3.UP)
		lights.append(spot)
	w["floodlights"] = lights
	w["flood_mat"] = head_m

	# Sightscreens behind both ends.
	for z_end in [-57.5, 77.6]:
		var s := box(Vector3(22.0, 9.0, 0.6), mat(Color(0.82, 0.83, 0.85), 0.95), Vector3(0.0, 4.5, z_end), root)
		s.rotation.y = 0.0

	# The rope.
	var rope := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = Dims.BOUNDARY_RADIUS - 0.07
	tor.outer_radius = Dims.BOUNDARY_RADIUS + 0.07
	tor.rings = 256
	rope.mesh = tor
	rope.material_override = mat(Color(0.95, 0.95, 0.95), 0.6)
	rope.position = c + Vector3(0, 0.05, 0)
	root.add_child(rope)

	# LED boards with team and tournament names.
	for i in 40:
		var a := TAU * i / 40.0
		var p := c + Vector3(sin(a), 0.0, cos(a)) * 68.0
		var col := home if i % 3 == 0 else (away if i % 3 == 1 else Color(0.08, 0.1, 0.2))
		var b := box(Vector3(10.0, 0.95, 0.2), glow(col.darkened(0.25), 0.6), p + Vector3(0, 0.48, 0), root)
		b.look_at(c + Vector3(0, 0.48, 0), Vector3.UP)
		var l := Label3D.new()
		l.text = "SPIRIT OF CRICKET" if i % 3 == 2 else ("CRICKET LEAGUE 2026" if i % 2 == 0 else "PLAY FAIR")
		l.font_size = 64
		l.pixel_size = 0.008
		l.modulate = Color(1, 1, 1)
		l.outline_size = 0
		l.position = Vector3(0, 0, -0.11)
		l.rotation.y = PI
		b.add_child(l)

	# Giant screen above the stands at the bowler's end.
	var screen_pos := c + Vector3(-38.0, 26.0, 96.0)
	var frame := box(Vector3(26.0, 12.0, 1.0), mat(Color(0.05, 0.05, 0.07), 0.6), screen_pos, root)
	frame.look_at(c, Vector3.UP)
	var label := Label3D.new()
	label.text = ""
	label.font_size = 160
	label.pixel_size = 0.03
	label.modulate = Color(1.0, 0.95, 0.6)
	label.position = Vector3(0, 0, -0.6)
	label.rotation.y = PI
	frame.add_child(label)
	return label


## Spectators: one MultiMesh of small figures on the stand's slope, with aisles and empty seats.
static func _crowd(root: Node3D, home: Color, away: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var c := Dims.PITCH_CENTRE
	var palette := [home, home.lightened(0.3), away, Color(0.95, 0.95, 0.95), Color(0.15, 0.15, 0.18),
		Color(0.85, 0.75, 0.2), Color(0.55, 0.15, 0.15), Color(0.25, 0.45, 0.7), Color(0.9, 0.55, 0.6)]
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	for row in 22:
		var r := 75.2 + row * 1.35
		var y := (r - 74.0) * (21.0 / 32.0) + 0.35
		var n := int(TAU * r / 0.62)
		for k in n:
			if k % 30 < 2 or rng.randf() < 0.14:
				continue     # aisle or empty seat
			var a := TAU * k / n + rng.randf_range(-0.002, 0.002)
			var p := c + Vector3(sin(a) * r, y, cos(a) * r)
			var basis := Basis(Vector3.UP, a + PI).scaled(Vector3.ONE * rng.randf_range(0.9, 1.1))
			xforms.append(Transform3D(basis, p))
			cols.append((palette[rng.randi_range(0, palette.size() - 1)] as Color).darkened(rng.randf_range(0.0, 0.25)))
	var body := BoxMesh.new()
	body.size = Vector3(0.44, 0.75, 0.3)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = body
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	# Heads.
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.26
	head.radial_segments = 8
	head.rings = 4
	var hm := MultiMesh.new()
	hm.transform_format = MultiMesh.TRANSFORM_3D
	hm.use_colors = true
	hm.mesh = head
	hm.instance_count = xforms.size()
	var skins := [Color(0.85, 0.68, 0.55), Color(0.6, 0.43, 0.32), Color(0.4, 0.28, 0.2), Color(0.95, 0.8, 0.7)]
	for i in xforms.size():
		hm.set_instance_transform(i, Transform3D(Basis.IDENTITY, xforms[i].origin + Vector3(0, 0.52, 0)))
		hm.set_instance_color(i, skins[i % skins.size()])
	var hmi := MultiMeshInstance3D.new()
	hmi.multimesh = hm
	hmi.material_override = m
	hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hmi)


## Day or a floodlit night.
static func set_night(w: Dictionary, night: bool) -> void:
	var sky: ProceduralSkyMaterial = w["sky"]
	var env: Environment = w["env"]
	var sun: DirectionalLight3D = w["sun"]
	if night:
		sky.sky_top_color = Color(0.01, 0.015, 0.05)
		sky.sky_horizon_color = Color(0.05, 0.06, 0.12)
		sky.ground_horizon_color = Color(0.05, 0.06, 0.12)
		env.ambient_light_energy = 0.25
		env.glow_intensity = 0.9
		sun.light_energy = 0.12
		sun.light_color = Color(0.6, 0.7, 1.0)
		(w["flood_mat"] as StandardMaterial3D).emission_energy_multiplier = 7.0
	else:
		sky.sky_top_color = Color(0.22, 0.45, 0.82)
		sky.sky_horizon_color = Color(0.7, 0.8, 0.92)
		sky.ground_horizon_color = Color(0.7, 0.8, 0.92)
		env.ambient_light_energy = 0.85
		env.glow_intensity = 0.35
		sun.light_energy = 1.3
		sun.light_color = Color(1, 1, 1)
		(w["flood_mat"] as StandardMaterial3D).emission_energy_multiplier = 2.2
	for l in w["floodlights"]:
		(l as SpotLight3D).visible = night
		(l as SpotLight3D).light_energy = 7.0 if night else 0.0
