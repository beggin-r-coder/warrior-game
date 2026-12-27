class_name BodyFX extends SkeletonModifier3D
## Procedural layer that runs after the AnimationTree, before skinning:
##  - orientation warping (strafe / back-pedal from one forward run cycle)
##  - lean from acceleration, spring based flinch from hit impulses, head look-at
## All bones have world aligned rest poses, so global bases can be reasoned about directly.

var warp := 0.0            # yaw between travel direction and facing (radians, -PI/2..PI/2)
var lean := Vector2.ZERO   # x: pitch, y: roll
var look := 0.0            # head yaw towards the target
var look_pitch := 0.0
var level := 0.0           # 0..1: keep the eyes on the horizon instead of the floor
var _level_s := 0.0
var step := 0.0            # delta handed over by the fighter (already time scaled)
var local_vel := Vector3.ZERO
var flinch := Vector3.ZERO
var flinch_vel := Vector3.ZERO
var shake := 0.0

var _b := {}
var _warp_s := 0.0
var _look_s := 0.0

func setup(sk: Skeleton3D) -> void:
	for n in ["Root", "Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftUpLeg", "RightUpLeg"]:
		_b[n] = sk.find_bone(n)

func hit(dir_local: Vector3, power: float) -> void:
	# torque = up x dir, plus a bit of twist
	flinch_vel += Vector3(dir_local.z, randf_range(-.6, .6), -dir_local.x) * power

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _b.is_empty():
		return
	var dt := clampf(step, 0.0, 0.05)
	step = 0.0
	# flinch spring
	flinch_vel += (-flinch * 190.0 - flinch_vel * 15.0) * dt
	flinch += flinch_vel * dt
	flinch = flinch.limit_length(0.75)
	_warp_s = lerp_angle(_warp_s, warp, 1.0 - exp(-12.0 * dt))
	_level_s = lerpf(_level_s, level, 1.0 - exp(-6.0 * dt))
	_look_s = lerpf(_look_s, look, 1.0 - exp(-8.0 * dt))
	# lean pivots around the feet
	sk.set_bone_pose_rotation(_b.Root, Quaternion.from_euler(Vector3(lean.x, 0, lean.y)))
	# torso chain, read first then write top-down
	var g := {}
	for n in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]:
		g[n] = sk.get_bone_global_pose(_b[n])
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake
	var f := {"Hips": [_warp_s, .12], "Spine": [_warp_s * .55, .3], "Spine1": [_warp_s * .25, .55], "Spine2": [0.0, .8], "Neck": [_look_s * .4, 1.0], "Head": [_look_s * .85, 1.35]}
	for n in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]:
		var fl: Vector3 = (flinch + sh) * f[n][1]
		var b := Basis.from_euler(fl) * Basis(Vector3.UP, f[n][0])
		if n == "Head" and look_pitch != 0.0:
			b = b * Basis(Vector3.RIGHT, look_pitch)
		var cur := sk.get_bone_global_pose(_b[n])
		cur.basis = b * g[n].basis
		if _level_s > .01 and (n == "Neck" or n == "Head"):
			var down := asin(clampf(-g.Head.basis.z.y, -1.0, 1.0)) - .06
			if down > 0.0: cur.basis = Basis(cur.basis.x.normalized(), -down * _level_s * (.4 if n == "Neck" else .92)) * cur.basis
		sk.set_bone_global_pose(_b[n], cur)
