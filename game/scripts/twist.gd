class_name Twist extends SkeletonModifier3D
## Arms do not wring like a towel: the roll of upper arm and forearm fades in along the limb.
## Tw0 follows the bone without its roll, Tw1 with half of it (weights: tools/pipeline/build.py).

var _l := []

func setup(sk: Skeleton3D) -> void:
	for n in ["LeftArm", "RightArm", "LeftForeArm", "RightForeArm"]:
		var kid: String = n.replace("ForeArm", "Hand") if n.ends_with("ForeArm") else n.replace("Arm", "ForeArm")
		var b := sk.find_bone(n)
		if sk.find_bone(n + "Tw0") >= 0:
			_l.append([b, sk.find_bone(n + "Tw0"), sk.find_bone(n + "Tw1"), sk.get_bone_rest(sk.find_bone(kid)).origin.normalized()])

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null: return
	for l in _l:
		var q := sk.get_bone_pose_rotation(l[0])
		var ax: Vector3 = l[3]
		var a := 2.0 * atan2(q.x * ax.x + q.y * ax.y + q.z * ax.z, q.w)
		a = wrapf(a, -PI, PI)
		sk.set_bone_pose_rotation(l[1], Quaternion(ax, -a))
		sk.set_bone_pose_rotation(l[2], Quaternion(ax, -a * .5))
