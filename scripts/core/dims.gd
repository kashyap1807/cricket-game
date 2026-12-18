class_name Dims
extends RefCounted
## Real cricket dimensions in metres.
## Coordinates: striker's stumps at z = 0, bowler's stumps at z = 20.12, y is up.
## For a right-handed batter the off side is negative x and the leg side positive x.

const PITCH_LENGTH := 20.12
const PITCH_WIDTH := 3.05
const POPPING_CREASE := 1.22
const RETURN_CREASE_X := 1.32
const STUMP_HEIGHT := 0.711
const WICKET_TOP := 0.724           # top of the bails
const WICKET_HALF_WIDTH := 0.1143   # wicket is 22.86 cm wide
const STUMP_RADIUS := 0.018
const BALL_RADIUS := 0.036
const GRAVITY := 9.81
const PITCH_CENTRE := Vector3(0.0, 0.0, 10.06)
const BOUNDARY_RADIUS := 65.0
const CIRCLE_RADIUS := 27.43        # 30-yard fielding restriction area (clause 28.7)
const SHOULDER_HEIGHT := 1.45       # striker standing upright (clause 41.6: fast short ball)
const HEAD_HEIGHT := 1.80           # above this after pitching = Wide (clause 22.1.3)
const OFF_WIDE_X := -0.894          # off-side wide guideline for a right-hander
const LEG_WIDE_X := 0.50            # passing down leg, clear of the batter


## The fielding restriction area: two 30-yard semicircles centred on the middle stumps, joined by straight lines.
static func is_outside_circle(p: Vector3) -> bool:
	var z := clampf(p.z, 0.0, PITCH_LENGTH)
	return Vector2(p.x, p.z - z).length() > CIRCLE_RADIUS


static func dist_from_centre(p: Vector3) -> float:
	return Vector2(p.x - PITCH_CENTRE.x, p.z - PITCH_CENTRE.z).length()
