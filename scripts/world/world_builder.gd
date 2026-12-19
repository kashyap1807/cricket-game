class_name WorldBuilder
extends RefCounted
## Builds the stadium, outfield, pitch and stumps from primitives and shaders (no imported art).

const GROUND_SHADER := """
shader_type spatial;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.66, 0.93, 0.56);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float r = length(p - vec2(0.0, 10.06));
	// Real grass texture at two scales (breaks up tiling), tinted to a well-kept outfield.
	vec2 uv = p * 0.33;
	vec3 g = texture(grass_albedo, uv).rgb;
	vec3 g2 = texture(grass_albedo, p * 0.041 + vec2(0.37, 0.11)).rgb;
	vec3 col = mix(g, g2, 0.35) * tint;
	// Mowing stripes: blades laid in alternate directions catch the light differently.
	float stripe = step(0.5, fract((p.y - 10.06) / 7.0));
	float cross_s = step(0.5, fract(p.x / 7.0));
	float z = clamp(p.y, 0.0, 20.12);
	float d = length(vec2(p.x, p.y - z));
	float pattern = d < 27.43 ? stripe : mix(stripe, cross_s, 0.35);
	col *= mix(0.86, 1.1, pattern);
	// The 30-yard circle (white dots) and a darker band beyond the rope.
	float along = (p.y >= 0.0 && p.y <= 20.12) ? p.y : atan(p.x, p.y - z) * 27.43;
	float dots = step(0.55, fract(along / 4.57));
	col = mix(col, vec3(0.9), (1.0 - smoothstep(0.10, 0.22, abs(d - 27.43))) * dots);
	if (r > 65.2) { col *= 0.78; }
	ALBEDO = col;
	NORMAL_MAP = texture(grass_normal, uv).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = clamp(texture(grass_rough, uv).r * 1.05, 0.55, 1.0);
}
"""

const PITCH_SHADER := """
shader_type spatial;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.18, 1.0, 0.74);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	vec2 uv = p * vec2(0.55, 0.42);
	vec3 soil = texture(soil_albedo, uv).rgb * tint;
	// A light covering of grass down the pitch, worn away on a length and at the creases.
	float wear = smoothstep(0.75, 0.0, abs(p.x)) * (smoothstep(2.5, 6.5, p.y) * smoothstep(17.5, 13.5, p.y));
	float ends = smoothstep(1.6, 0.0, abs(p.y - 0.8)) + smoothstep(1.6, 0.0, abs(p.y - 19.3));
	vec3 grass = texture(grass_albedo, p * 0.9).rgb * vec3(0.8, 0.9, 0.65);
	float cover = clamp(0.3 - wear * 0.25 - ends * 0.3, 0.0, 0.3) * smoothstep(1.52, 1.2, abs(p.x));
	vec3 col = mix(soil, grass, cover);
	// Scuffed footmarks where batters take guard and bowlers land.
	float fm = smoothstep(1.2, 0.0, length(vec2((abs(p.x) - 0.45) * 1.5, p.y - 19.6))) + smoothstep(1.0, 0.0, length(vec2((p.x - 0.2) * 1.6, p.y - 0.9)));
	col *= 1.0 - clamp(fm, 0.0, 1.0) * 0.18;
	ALBEDO = col;
	NORMAL_MAP = texture(soil_normal, uv).rgb;
	ROUGHNESS = clamp(texture(soil_rough, uv).r, 0.7, 1.0);
}
"""


## Spectators sway gently; `excite` (0..1) makes them jump up and down after a big moment.
const CROWD_SHADER := """
shader_type spatial;
uniform float excite = 0.0;
varying vec3 col;
void vertex() {
	float h = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	bool is_head = VERTEX.y > 0.95;
	float sway = sin(TIME * (1.2 + h * 1.6) + h * 30.0) * 0.012;
	float jump = excite * max(0.0, sin(TIME * (7.0 + h * 5.0) + h * 20.0)) * (0.15 + 0.25 * h);
	VERTEX.y += sway + jump;
	VERTEX.x += sin(TIME * 0.7 + h * 9.0) * 0.01 * VERTEX.y;
	// Arms go up when the crowd is on its feet.
	if (excite > 0.05 && abs(VERTEX.x) > 0.2 && VERTEX.y > 0.4 && VERTEX.y < 0.95) {
		VERTEX.y += excite * 0.45 * h;
	}
	float tone = INSTANCE_CUSTOM.r;
	vec3 skin = mix(vec3(0.95, 0.78, 0.65), vec3(0.4, 0.27, 0.19), tone);
	col = is_head ? skin : COLOR.rgb;
}
void fragment() {
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""

static var crowd_material: ShaderMaterial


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
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 110.0
	attrs.dof_blur_far_transition = 60.0
	attrs.dof_blur_amount = 0.05
	cam.attributes = attrs
	w["camera"] = cam

	# White ball for limited-overs cricket in coloured clothing.
	var ball_m := StandardMaterial3D.new()
	ball_m.albedo_color = Color(0.97, 0.97, 0.95)
	ball_m.roughness = 0.3
	ball_m.emission_enabled = true
	ball_m.emission = Color(0.25, 0.25, 0.25)
	var ball := sphere(0.045, ball_m, Vector3(0, -5, 0), root)   # a touch larger than life so it is easy to follow
	WorldBuilder.box(Vector3(0.092, 0.006, 0.006), WorldBuilder.mat(Color(0.2, 0.3, 0.6)), Vector3.ZERO, ball)  # seam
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

	# Batting guides: where the ball will pitch, and the direction you are aiming.
	var ring := MeshInstance3D.new()
	var rt := TorusMesh.new()
	rt.inner_radius = 0.11
	rt.outer_radius = 0.17
	ring.mesh = rt
	ring.material_override = glow(Color(0.35, 0.9, 1.0), 1.4)
	ring.scale = Vector3(1.0, 0.12, 1.0)
	ring.visible = false
	root.add_child(ring)
	w["pitch_ring"] = ring

	var aim := Node3D.new()
	var aim_mat := glow(Color(1.0, 0.95, 0.4), 1.0)
	var shaft := box(Vector3(0.09, 0.01, 5.0), aim_mat, Vector3(0.0, 0.0, 3.2), aim)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		# Arrow head: each barb runs from the tip (0, 5.7) back to (+-0.4, 5.2).
		var barb := box(Vector3(0.09, 0.01, 0.66), aim_mat, Vector3(sx * 0.2, 0.0, 5.45), aim)
		barb.rotation.y = -sx * 0.67
		barb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim.visible = false
	root.add_child(aim)
	w["aim_arrow"] = aim

	var tracking := Node3D.new()
	root.add_child(tracking)
	w["tracking"] = tracking
	return w


static func _environment(root: Node3D, w: Dictionary) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/hdri/day_partly_cloudy_4k.hdr")
	sm.energy_multiplier = 1.0
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.4
	env.ssil_enabled = true
	env.ssil_intensity = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_hdr_threshold = 2.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.97, 0.92)
	sun.light_angular_distance = 0.6          # soft shadow edges, like the real sun
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.05
	sun.directional_shadow_split_2 = 0.15
	sun.directional_shadow_split_3 = 0.4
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
	m.set_shader_parameter("grass_albedo", load("res://assets/textures/grass/Grass005_2K-JPG_Color.jpg"))
	m.set_shader_parameter("grass_normal", load("res://assets/textures/grass/Grass005_2K-JPG_NormalGL.jpg"))
	m.set_shader_parameter("grass_rough", load("res://assets/textures/grass/Grass005_2K-JPG_Roughness.jpg"))
	mi.material_override = m
	mi.position = Dims.PITCH_CENTRE
	root.add_child(mi)


static func _pitch(root: Node3D) -> void:
	var sh := Shader.new()
	sh.code = PITCH_SHADER
	var soil := ShaderMaterial.new()
	soil.shader = sh
	soil.set_shader_parameter("soil_albedo", load("res://assets/textures/pitch/dry_ground_01_Diffuse_2k.jpg"))
	soil.set_shader_parameter("soil_normal", load("res://assets/textures/pitch/dry_ground_01_nor_gl_2k.jpg"))
	soil.set_shader_parameter("soil_rough", load("res://assets/textures/pitch/dry_ground_01_Rough_2k.jpg"))
	soil.set_shader_parameter("grass_albedo", load("res://assets/textures/grass/Grass005_2K-JPG_Color.jpg"))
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
	var concrete := mat(Color(0.25, 0.27, 0.32), 1.0)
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
		var s := box(Vector3(22.0, 9.0, 0.6), mat(Color(0.05, 0.05, 0.07), 0.95), Vector3(0.0, 4.5, z_end), root)   # black: white ball, coloured kit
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


## Spectators: one MultiMesh of seated figures on the stand's slope, with aisles and empty seats.
static func _crowd(root: Node3D, home: Color, away: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var c := Dims.PITCH_CENTRE
	var palette := [home, home.lightened(0.3), home.darkened(0.3), away, Color(0.95, 0.95, 0.95), Color(0.12, 0.12, 0.14),
		Color(0.85, 0.75, 0.2), Color(0.55, 0.15, 0.15), Color(0.25, 0.45, 0.7), Color(0.9, 0.55, 0.6), Color(0.35, 0.5, 0.3)]
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	var skins: Array[float] = []
	for row in 22:
		var r := 75.2 + row * 1.35
		var y := (r - 74.0) * (21.0 / 32.0) + 0.05
		var n := int(TAU * r / 0.58)
		for k in n:
			if k % 30 < 2 or rng.randf() < 0.12:
				continue     # aisle or empty seat
			var a := TAU * k / n + rng.randf_range(-0.002, 0.002)
			var p := c + Vector3(sin(a) * r, y, cos(a) * r)
			var basis := Basis(Vector3.UP, a + PI + rng.randf_range(-0.25, 0.25)).scaled(Vector3.ONE * rng.randf_range(0.92, 1.08))
			xforms.append(Transform3D(basis, p))
			var col: Color = palette[rng.randi_range(0, palette.size() - 1)]
			cols.append(col.darkened(rng.randf_range(0.0, 0.3)))
			skins.append(rng.randf())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _spectator_mesh()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
		mm.set_instance_custom_data(i, Color(skins[i], 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var sh := Shader.new()
	sh.code = CROWD_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	crowd_material = m
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = not OS.get_cmdline_user_args().has("--no-crowd")
	root.add_child(mmi)


## A seated spectator, about 100 triangles (they are only ever seen from 70+ m away).
static func _spectator_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var torso := CylinderMesh.new()
	torso.top_radius = 0.21
	torso.bottom_radius = 0.17
	torso.height = 0.6
	torso.radial_segments = 6
	torso.rings = 1
	st.append_from(torso, 0, Transform3D(Basis.from_scale(Vector3(1.15, 1.0, 0.7)), Vector3(0, 0.62, 0)))
	var thighs := BoxMesh.new()
	thighs.size = Vector3(0.36, 0.16, 0.45)
	st.append_from(thighs, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.36, -0.18)))
	for sx in [-1.0, 1.0]:
		var arm := BoxMesh.new()
		arm.size = Vector3(0.1, 0.5, 0.1)
		st.append_from(arm, 0, Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(sx * 0.25, 0.64, -0.08)))
	var head := SphereMesh.new()
	head.radius = 0.11
	head.height = 0.25
	head.radial_segments = 6
	head.rings = 3
	st.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.08, 0)))
	return st.commit()




## Day or a floodlit night.
static func set_night(w: Dictionary, night: bool) -> void:
	var sky: PanoramaSkyMaterial = w["sky"]
	var env: Environment = w["env"]
	var sun: DirectionalLight3D = w["sun"]
	if night:
		sky.panorama = load("res://assets/hdri/night_clear_2k.hdr")
		env.ambient_light_energy = 0.35
		env.glow_intensity = 0.8
		sun.light_energy = 0.1
		sun.light_color = Color(0.6, 0.7, 1.0)
		(w["flood_mat"] as StandardMaterial3D).emission_energy_multiplier = 7.0
	else:
		sky.panorama = load("res://assets/hdri/day_partly_cloudy_4k.hdr")
		env.ambient_light_energy = 0.75
		env.glow_intensity = 0.25
		sun.light_energy = 1.6
		sun.light_color = Color(1.0, 0.97, 0.92)
		(w["flood_mat"] as StandardMaterial3D).emission_energy_multiplier = 2.2
	for l in w["floodlights"]:
		(l as SpotLight3D).visible = night
		(l as SpotLight3D).light_energy = 7.0 if night else 0.0



## Graphics presets: 0 High, 1 Balanced, 2 Performance.
static func set_quality(w: Dictionary, level: int) -> void:
	var env: Environment = w["env"]
	var sun: DirectionalLight3D = w["sun"]
	var cam: Camera3D = w["camera"]
	env.ssil_enabled = level == 0
	env.ssao_enabled = level < 2
	RenderingServer.environment_set_ssao_quality([RenderingServer.ENV_SSAO_QUALITY_HIGH, RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		RenderingServer.ENV_SSAO_QUALITY_LOW][level], true, 0.5, 2, 50.0, 300.0)
	RenderingServer.directional_shadow_atlas_set_size([8192, 4096, 2048][level], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_HARD][level])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if level == 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var attrs := cam.attributes as CameraAttributesPractical
	if attrs != null:
		attrs.dof_blur_far_enabled = level < 2
	for l in w["floodlights"]:
		(l as SpotLight3D).shadow_enabled = level == 0 and (w["floodlights"] as Array).find(l) < 2
	var vp := cam.get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if level == 0 else Viewport.MSAA_DISABLED
	vp.use_taa = true
