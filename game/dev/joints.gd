extends Node
## Worst joint angles while two characters really fight (all layers on): `-- demo joints seed=1`
## neck = head against chest, wring = roll between two limb bones, per move
var g: Game
var w := {}
func _ready() -> void: g = get_parent(); process_priority = 100
func _tw(q: Quaternion, ax: Vector3) -> float: return absf(rad_to_deg(wrapf(2.0 * atan2(q.x * ax.x + q.y * ax.y + q.z * ax.z, q.w), -PI, PI)))
func _put(k: String, v: float, who: String) -> void:
	var a: Array = w.get_or_add(k, [0.0, "", [], 0]); a[2].append(v)
	if v > a[0]: a[0] = v; a[1] = who
func _check(f: Fighter) -> void:
	var sk := f.skel; var nm := "%s:%s@%.2f" % [f.model, f.act.get("name", "move"), f.act_t]
	var gq := func(b: String) -> Quaternion: return sk.get_bone_global_pose(sk.find_bone(b)).basis.get_rotation_quaternion()
	var h: Quaternion = gq.call("Spine2").inverse() * gq.call("Head"); var t := _tw(h, Vector3.UP)
	_put("neck twist", t, nm); _put("neck bend", rad_to_deg((h * Vector3.UP).angle_to(Vector3.UP)), nm)
	_put("neck joint twist", _tw(sk.get_bone_pose_rotation(sk.find_bone("Neck")), Vector3.UP), nm)
	_put("back bend", rad_to_deg(((gq.call("Hips").inverse() * gq.call("Spine2")) * Vector3.UP).angle_to(Vector3.UP)), nm)
	for s in ["Left", "Right"]:
		for p in [["Leg", "Foot", "knee roll"], ["Hand", "HandMiddle1", "wrist roll"], ["ForeArm", "Hand", "forearm roll"], ["Foot", "ToeBase", "ankle roll"]]:
			var b := sk.find_bone(s + p[0]); var ax: Vector3 = sk.get_bone_rest(sk.find_bone(s + (p[1] if p[0] != "Foot" else "Foot"))).origin.normalized()
			_put(p[2], _tw(sk.get_bone_pose_rotation(b), ax), nm)
var seen := {}
func _process(_d: float) -> void:                  # poses with all layers exist only while the skeleton reports its update
	for f in [g.prince] + g.raiders:
		if is_instance_valid(f) and not seen.has(f.get_instance_id()):
			seen[f.get_instance_id()] = true; f.skel.skeleton_updated.connect(func(): _check(f))
func _exit_tree() -> void:
	for k in w: w[k][2].sort(); print("JOINT %-17s median %3.0f  p99 %3.0f  max %3.0f  %s" % [k, w[k][2][w[k][2].size() / 2], w[k][2][int(w[k][2].size() * .99)], w[k][0], w[k][1]])
