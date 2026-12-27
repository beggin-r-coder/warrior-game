class_name BodyFX extends SkeletonModifier3D
## Procedural layer that runs after the AnimationTree, before skinning:
##  - orientation warping (strafe / back-pedal from one forward run cycle)
##  - lean from acceleration, spring based flinch from hit impulses, head look-at
##  - skirt / tabard cloth: thigh driven, damped springs
## All bones have world aligned rest poses, so global bases can be reasoned about directly.

var warp := 0.0            # yaw between travel direction and facing (radians, -PI/2..PI/2)
var lean := Vector2.ZERO   # x: pitch, y: roll
var look := 0.0            # head yaw towards the target
var look_pitch := 0.0
var step := 0.0            # delta handed over by the fighter (already time scaled)
var local_vel := Vector3.ZERO
var flinch := Vector3.ZERO
var flinch_vel := Vector3.ZERO
var shake := 0.0

var _b := {}
var _panels := ["SkirtF", "SkirtB", "SkirtL", "SkirtR"]
var _ang := {}
var _av := {}
var _warp_s := 0.0
var _look_s := 0.0

func setup(sk: Skeleton3D) -> void:
	for n in ["Root", "Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftUpLeg", "RightUpLeg"]:
		_b[n] = sk.find_bone(n)
	for p in _panels:
		for k in ["1", "2"]:
			_b[p + k] = sk.find_bone(p + k)
			_ang[p + k] = Vector2.ZERO
			_av[p + k] = Vector2.ZERO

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
		sk.set_bone_global_pose(_b[n], cur)
	_skirt(sk, dt)

func _leg(sk: Skeleton3D, bone: String, hips_inv: Basis) -> Vector2:
	var d := hips_inv * (sk.get_bone_global_pose(_b[bone]).basis * Vector3.DOWN)
	return Vector2(atan2(d.z, maxf(-d.y, .15)), atan2(d.x, maxf(-d.y, .25)))

func _skirt(sk: Skeleton3D, dt: float) -> void:
	var hips := sk.get_bone_global_pose(_b.Hips)
	var inv := hips.basis.inverse()
	var L := _leg(sk, "LeftUpLeg", inv)
	var R := _leg(sk, "RightUpLeg", inv)
	# direction in which cloth wants to hang, in hips space
	var down := inv * Vector3.DOWN
	var g_pitch := clampf(atan2(down.z, maxf(-down.y, .3)), -.6, .6)
	var g_roll := clampf(atan2(down.x, maxf(-down.y, .3)), -.5, .5)
	var drag := inv * (-local_vel) * .05
	var fmax := maxf(L.x, R.x)
	var bmin := minf(L.x, R.x)
	var t := {
		"SkirtF": [Vector2(maxf(maxf(fmax * .92, g_pitch * .7 + drag.z), -.04), (L.y + R.y) * .4), maxf(fmax * .85, -.05)],
		"SkirtB": [Vector2(minf(minf(bmin * .92, g_pitch * .7 + drag.z), .04), (L.y + R.y) * .4), minf(bmin * .85, .05)],
		"SkirtL": [Vector2(L.x * .75 + drag.z * .5, maxf(L.y * .95, g_roll * .6 + drag.x)), 0.0],
		"SkirtR": [Vector2(R.x * .75 + drag.z * .5, minf(R.y * .95, g_roll * .6 + drag.x)), 0.0]}
	for p in _panels:
		var k1: String = p + "1"
		var k2: String = p + "2"
		_spring(k1, t[p][0], 260.0, 17.0, dt)
		# lower half trails behind the upper half
		var hang: Vector2 = Vector2(clampf(-_ang[k1].x * .35, -.35, .35), -_ang[k1].y * .3) + Vector2(drag.z, drag.x) * .8
		_spring(k2, hang, 120.0, 9.0, dt)
		var a: Vector2 = _ang[k1]
		if p == "SkirtF":
			a.x = maxf(a.x, t[p][1])
		elif p == "SkirtB":
			a.x = minf(a.x, t[p][1])
		sk.set_bone_pose_rotation(_b[k1], Quaternion(Vector3.RIGHT, -a.x) * Quaternion(Vector3.BACK, a.y))
		var c: Vector2 = _ang[k2]
		sk.set_bone_pose_rotation(_b[k2], Quaternion(Vector3.RIGHT, -c.x) * Quaternion(Vector3.BACK, c.y))

func _spring(k: String, target: Vector2, stiff: float, damp: float, dt: float) -> void:
	_av[k] += ((target - _ang[k]) * stiff - _av[k] * damp) * dt
	_ang[k] = (_ang[k] + _av[k] * dt).clamp(Vector2(-2, -1.2), Vector2(2, 1.2))
