class_name AiBatter
extends RefCounted
## Computer batter: reads length and line (imperfectly), picks a shot that suits the ball, then times it.


static func length_class(style: String, z: float) -> String:
	if style == "pace":
		if z < 1.8:
			return "yorker"
		if z < 4.0:
			return "full"
		if z < 7.0:
			return "good"
		if z < 10.0:
			return "short"
		return "bouncer"
	if z < 1.8:
		return "yorker"
	if z < 3.4:
		return "full"
	if z < 5.5:
		return "good"
	return "short"


static func decide(d: Delivery, flight: Dictionary, skill: float, aggression: float, rng: RandomNumberGenerator) -> Dictionary:
	var samples: Array = flight["samples"]
	var landing = flight["landing"]
	var land_z := 0.0 if landing == null else (landing as Vector3).z
	var seen_z := land_z + rng.randfn(0.0, 0.5 * (1.15 - skill))
	var misread := false
	if d.kind in ["Googly", "Arm ball", "Slider"]:
		misread = rng.randf() < 0.45 * (1.1 - skill)

	var foot := "front"
	if seen_z >= (5.0 if d.style == "pace" else 4.2):
		foot = "back"
	var length := length_class(d.style, seen_z)
	var cz := BallResolver.contact_z(foot)
	var at := BallSim.state_at_z(samples, cz)
	var crease := BallSim.state_at_z(samples, Dims.POPPING_CREASE)
	var stumps := BallSim.state_at_z(samples, 0.0)
	var cpos: Vector3 = at["pos"]
	var h_crease: float = (crease["pos"] as Vector3).y
	var movement := BallResolver.movement(d, flight, cz, 0.45 + 0.4 * skill)
	if misread:
		movement += 0.25
	var x := cpos.x + rng.randfn(0.0, 0.04)
	var hitting := false
	if not stumps.is_empty():
		var sp: Vector3 = stumps["pos"]
		hitting = absf(sp.x) < 0.16 and sp.y < 0.8

	var shot := {"leave": false, "foot": foot, "type": "defend", "angle": 0.0, "movement": movement, "skill": skill}
	var attack := rng.randf() < aggression

	if d.style == "pace" and h_crease > 1.35:
		# Bouncer: hook it or sway out of the way.
		if attack and rng.randf() < 0.6:
			shot.merge({"foot": "back", "type": "loft", "angle": rng.randf_range(95.0, 140.0)}, true)
		else:
			return {"leave": true, "foot": "stance"}
	elif length == "short":
		# Only hit it in the air when it sits up at chest height; a low short ball is pulled or cut along the ground.
		var back := BallSim.state_at_z(samples, BallResolver.contact_z("back"))
		var high := not back.is_empty() and (back["pos"] as Vector3).y > 0.85
		if x < -0.15:
			shot.merge({"foot": "back", "type": "loft" if attack and high and rng.randf() < 0.4 else "ground", "angle": rng.randf_range(-105.0, -80.0)}, true)
		else:
			shot.merge({"foot": "back", "type": "loft" if attack and high else "ground", "angle": rng.randf_range(60.0, 100.0)}, true)
	elif length == "good":
		if not hitting and x < -0.15 and not attack:
			return {"leave": true, "foot": "stance"}
		if d.style == "spin" and x > -0.12 and rng.randf() < 0.3:
			shot.merge({"foot": "front", "type": "sweep", "angle": rng.randf_range(70.0, 110.0)}, true)
		elif attack:
			shot.merge({"type": "ground", "angle": -50.0 if x < -0.15 else rng.randf_range(-10.0, 30.0)}, true)
		else:
			shot.merge({"type": "defend", "angle": 0.0}, true)
	elif length == "full":
		if d.style == "spin" and attack and rng.randf() < 0.4:
			shot.merge({"foot": "advance", "type": "loft", "angle": rng.randf_range(-15.0, 30.0)}, true)
		elif x < -0.15:
			shot.merge({"type": "loft" if attack and rng.randf() < 0.35 else "ground", "angle": rng.randf_range(-60.0, -30.0)}, true)
		elif x > 0.1:
			shot.merge({"type": "ground", "angle": rng.randf_range(50.0, 80.0)}, true)
		else:
			shot.merge({"type": "loft" if attack and rng.randf() < 0.3 else "ground", "angle": rng.randf_range(-12.0, 20.0)}, true)
	else:
		# Yorker: dig it out on the stumps, flick it off the toes when it is on the legs.
		if x > 0.08:
			shot.merge({"foot": "front", "type": "ground", "angle": rng.randf_range(55.0, 85.0)}, true)
		elif x < -0.25 and not hitting:
			return {"leave": true, "foot": "stance"}
		else:
			shot.merge({"foot": "front", "type": "defend" if not attack else "ground", "angle": rng.randf_range(-10.0, 15.0)}, true)

	var sigma := 0.034 - 0.022 * skill
	if length == "yorker":
		sigma += 0.012
	if d.speed_kmh > 140.0:
		sigma += 0.006
	if misread:
		sigma += 0.02
	shot["timing_error"] = rng.randfn(-0.004 * aggression, sigma)
	return shot
