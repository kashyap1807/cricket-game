class_name Poses
extends RefCounted
## Pose library for Rig. Arm rotations (x forward/up, z sideways: + to the right) are radians.

const STAND := {
	"pelvis": Vector3(0.0, 0.93, 0.0), "pelvis_rot": Vector3.ZERO, "chest_rot": Vector3.ZERO,
	"foot_l": Vector3(-0.12, 0.0, 0.0), "foot_r": Vector3(0.12, 0.0, 0.0), "foot_yaw_l": 0.0, "foot_yaw_r": 0.0,
	"arm_l": Vector3(0.05, 0.0, -0.12), "arm_r": Vector3(0.05, 0.0, 0.12), "elbow_l": 0.15, "elbow_r": 0.15,
}

## Fielder crouched and ready as the ball is bowled.
const READY := {
	"pelvis": Vector3(0.0, 0.8, 0.02), "pelvis_rot": Vector3.ZERO, "chest_rot": Vector3(-0.5, 0.0, 0.0),
	"foot_l": Vector3(-0.27, 0.0, 0.05), "foot_r": Vector3(0.27, 0.0, 0.05), "foot_yaw_l": -0.2, "foot_yaw_r": 0.2,
	"arm_l": Vector3(0.95, 0.0, -0.25), "arm_r": Vector3(0.95, 0.0, 0.25), "elbow_l": 0.5, "elbow_r": 0.5,
}

## Wicket-keeper squatting behind the stumps.
const KEEPER := {
	"pelvis": Vector3(0.0, 0.52, 0.06), "pelvis_rot": Vector3.ZERO, "chest_rot": Vector3(-0.3, 0.0, 0.0),
	"foot_l": Vector3(-0.3, 0.0, 0.0), "foot_r": Vector3(0.3, 0.0, 0.0), "foot_yaw_l": 0.35, "foot_yaw_r": -0.35,
	"arm_l": Vector3(0.9, 0.0, -0.1), "arm_r": Vector3(0.9, 0.0, 0.1), "elbow_l": 0.6, "elbow_r": 0.6,
}

## Batter's stance (rig turned side-on; the bowler is towards the rig's -x).
const BAT_STANCE := {
	"pelvis": Vector3(0.0, 0.87, 0.03), "pelvis_rot": Vector3(0.0, 0.1, 0.0), "chest_rot": Vector3(-0.33, 0.12, 0.0),
	"foot_l": Vector3(-0.23, 0.0, 0.0), "foot_r": Vector3(0.21, 0.0, 0.02), "foot_yaw_l": 0.15, "foot_yaw_r": 0.0,
}

const BAT_FRONT_FOOT := {
	"pelvis": Vector3(-0.32, 0.78, 0.0), "pelvis_rot": Vector3(0.0, 0.2, 0.0), "chest_rot": Vector3(-0.5, 0.15, 0.0),
	"foot_l": Vector3(-0.78, 0.0, -0.08), "foot_r": Vector3(0.22, 0.0, 0.02), "foot_yaw_l": 0.5, "foot_yaw_r": 0.0,
}

const BAT_BACK_FOOT := {
	"pelvis": Vector3(0.12, 0.88, -0.06), "pelvis_rot": Vector3(0.0, 0.25, 0.0), "chest_rot": Vector3(-0.2, 0.25, 0.0),
	"foot_l": Vector3(-0.16, 0.0, -0.08), "foot_r": Vector3(0.3, 0.0, -0.16), "foot_yaw_l": 0.3, "foot_yaw_r": 0.0,
}

const BAT_SWEEP := {
	"pelvis": Vector3(-0.3, 0.5, 0.05), "pelvis_rot": Vector3(0.0, 0.3, 0.0), "chest_rot": Vector3(-0.55, 0.3, 0.0),
	"foot_l": Vector3(-0.8, 0.0, -0.1), "foot_r": Vector3(0.25, 0.0, 0.15), "foot_yaw_l": 0.6, "foot_yaw_r": 0.0,
}

const BAT_LEAVE := {
	"pelvis": Vector3(-0.08, 0.88, 0.04), "pelvis_rot": Vector3.ZERO, "chest_rot": Vector3(-0.2, 0.2, 0.0),
	"foot_l": Vector3(-0.3, 0.0, -0.02), "foot_r": Vector3(0.22, 0.0, 0.02),
}

const SIGNAL_OUT := {"arm_r": Vector3(2.85, 0.0, 0.0), "elbow_r": 0.0}
const SIGNAL_SIX := {"arm_l": Vector3(2.95, 0.0, -0.15), "arm_r": Vector3(2.95, 0.0, 0.15), "elbow_l": 0.0, "elbow_r": 0.0}
const SIGNAL_FOUR := {"arm_r": Vector3(1.5, 0.0, 0.3), "elbow_r": 0.05}
const SIGNAL_WIDE := {"arm_l": Vector3(0.0, 0.0, -1.55), "arm_r": Vector3(0.0, 0.0, 1.55), "elbow_l": 0.0, "elbow_r": 0.0}
const SIGNAL_NO_BALL := {"arm_r": Vector3(0.0, 0.0, 1.55), "elbow_r": 0.0}
const SIGNAL_NONE := {"arm_l": Vector3(0.25, 0.0, -0.1), "arm_r": Vector3(0.25, 0.0, 0.1), "elbow_l": 0.9, "elbow_r": 0.9}

const THROW_WINDUP := {"arm_r": Vector3(-1.3, 0.0, 0.9), "elbow_r": 1.3, "arm_l": Vector3(1.45, 0.0, -0.15),
	"elbow_l": 0.1, "chest_rot": Vector3(0.0, -0.7, 0.0)}
const THROW_RELEASE := {"arm_r": Vector3(1.7, 0.0, 0.15), "elbow_r": 0.15, "arm_l": Vector3(-0.3, 0.0, -0.3),
	"elbow_l": 0.4, "chest_rot": Vector3(-0.35, 0.45, 0.0)}

const PICKUP := {"pelvis": Vector3(0.0, 0.62, 0.0), "chest_rot": Vector3(-1.0, 0.0, 0.0), "arm_r": Vector3(1.4, 0.0, 0.1),
	"elbow_r": 0.1, "foot_l": Vector3(-0.2, 0.0, -0.25), "foot_r": Vector3(0.2, 0.0, 0.2)}

const BOWL_GATHER := {"chest_rot": Vector3(0.2, -0.9, 0.0), "pelvis_rot": Vector3(0.0, -0.6, 0.0),
	"arm_l": Vector3(2.7, 0.0, -0.15), "elbow_l": 0.15, "elbow_r": 0.3}
const BOWL_FOLLOW := {"chest_rot": Vector3(-0.75, 0.5, 0.0), "pelvis_rot": Vector3(0.0, 0.3, 0.0),
	"arm_l": Vector3(-0.7, 0.0, -0.35), "elbow_l": 0.5}

const CELEBRATE := {"arm_l": Vector3(2.6, 0.0, -0.5), "arm_r": Vector3(2.6, 0.0, 0.5), "elbow_l": 0.2, "elbow_r": 0.2,
	"chest_rot": Vector3(0.15, 0.0, 0.0)}
