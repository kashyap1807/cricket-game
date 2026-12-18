class_name AiBowler
extends RefCounted
## Computer bowler: a simple plan (mostly off-stump channel, with yorkers, short balls and variations).


static func choose(style: String, fast_short_allowed: bool, rng: RandomNumberGenerator) -> Dictionary:
	var r := rng.randf()
	var target := Vector3.ZERO
	if style == "pace":
		if r < 0.45:
			target = Vector3(rng.randf_range(-0.2, -0.05), 0.0, rng.randf_range(5.2, 7.0))
		elif r < 0.65:
			target = Vector3(rng.randf_range(-0.25, 0.0), 0.0, rng.randf_range(2.4, 3.8))
		elif r < 0.78:
			target = Vector3(rng.randf_range(-0.08, 0.2), 0.0, rng.randf_range(0.5, 1.3))
		elif r < 0.88:
			target = Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(8.0, 9.5))
		elif r < 0.94 and fast_short_allowed:
			target = Vector3(rng.randf_range(-0.1, 0.25), 0.0, rng.randf_range(10.5, 12.0))
		else:
			target = Vector3(rng.randf_range(-0.6, -0.4), 0.0, rng.randf_range(4.0, 6.5))
	else:
		if r < 0.55:
			target = Vector3(rng.randf_range(-0.25, 0.0), 0.0, rng.randf_range(3.8, 5.2))
		elif r < 0.8:
			target = Vector3(rng.randf_range(-0.2, 0.05), 0.0, rng.randf_range(2.4, 3.6))
		else:
			target = Vector3(rng.randf_range(-0.15, 0.1), 0.0, rng.randf_range(5.5, 6.8))
	target.x += rng.randfn(0.0, 0.07)
	target.z = maxf(0.4, target.z + rng.randfn(0.0, 0.25))

	var kinds: Array[String] = Delivery.PACE_TYPES if style == "pace" else Delivery.SPIN_TYPES
	var weights := [35, 20, 20, 8, 8, 9] if style == "pace" else [40, 10, 15, 15, 12, 8]
	var total := 0
	for w in weights:
		total += w
	var pick := rng.randi_range(0, total - 1)
	var kind := kinds[0]
	for i in weights.size():
		pick -= int(weights[i])
		if pick < 0:
			kind = kinds[i]
			break
	if style == "spin":
		# One spinner bowls off-breaks and its variations, so leg-breaks become off-breaks here.
		if kind == "Leg-break":
			kind = "Off-break"
	return {"kind": kind, "target": target, "speed": 139.0 if style == "pace" else 86.0}
