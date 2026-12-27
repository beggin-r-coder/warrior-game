class_name Feet extends SkeletonModifier3D
## Runs last: keeps planted feet glued to the spot they landed on and out of the floor.

var step := 0.0
var enabled := true
var _s := []
var _sk: Skeleton3D

class Leg:
	var hip: int
	var knee: int
	var ank: int
	var toe: int
	var rest_toe := 0.0
	var rest_ank := 0.0
	var locked := false
	var pin := Vector3.ZERO
	var off := Vector3.ZERO
	var last := Vector3.ZERO
	var fresh := true

func setup(sk: Skeleton3D) -> void:
	for s in ["Left", "Right"]:
		var l := Leg.new()
		l.hip = sk.find_bone(s + "UpLeg"); l.knee = sk.find_bone(s + "Leg"); l.ank = sk.find_bone(s + "Foot"); l.toe = sk.find_bone(s + "ToeBase")
		l.rest_toe = sk.get_bone_global_rest(l.toe).origin.y; l.rest_ank = sk.get_bone_global_rest(l.ank).origin.y
		_s.append(l)

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null: return
	var dt := step
	step = 0.0
	var xf := sk.global_transform
	var inv := xf.affine_inverse()
	for l: Leg in _s:
		var ankp := sk.get_bone_global_pose(l.ank)
		var toe := sk.get_bone_global_pose(l.toe).origin
		var w := xf * toe
		if l.fresh: l.last = w; l.fresh = false
		var h := w.y - l.rest_toe
		if dt > .001:
			var sp := Vector2(w.x - l.last.x, w.z - l.last.z).length() / dt
			if not enabled or h > .075 or sp > 1.1: l.locked = false
			elif not l.locked and sp < .55 and h < .05:
				l.locked = true; l.pin = w + l.off
			if l.locked and Vector2(l.pin.x - w.x, l.pin.z - w.z).length() > .13: l.locked = false
			l.last = w
			if l.locked: l.off = Vector3(l.pin.x - w.x, 0, l.pin.z - w.z)
			else: l.off *= exp(-10.0 * dt)
		var o := l.off
		var low := minf(h, (xf * ankp.origin).y - l.rest_ank)
		if enabled and low < 0.0: o.y = -low
		if o.length_squared() < 1e-6: continue
		_ik(sk, l, ankp, inv.basis * o)

func _ik(sk: Skeleton3D, l: Leg, ankp: Transform3D, o: Vector3) -> void:
	var a := sk.get_bone_global_pose(l.hip)
	var b := sk.get_bone_global_pose(l.knee)
	var u := b.origin - a.origin
	var v := ankp.origin - b.origin
	var l1 := u.length()
	var l2 := v.length()
	var d := ankp.origin + o - a.origin
	var L := clampf(d.length(), absf(l1 - l2) + .02, (l1 + l2) * .997)
	var e := d.normalized()
	var pole := u - e * u.dot(e)
	if pole.length() < .015: pole += sk.get_bone_global_pose(sk.get_bone_parent(l.hip)).basis.z * .05; pole -= e * pole.dot(e)
	pole = pole.normalized()
	var c := clampf((l1 * l1 + L * L - l2 * l2) / (2.0 * l1 * L), -1.0, 1.0)
	var k := e * (c * l1) + pole * (sqrt(1.0 - c * c) * l1)
	a.basis = Basis(Quaternion(u.normalized(), k.normalized())) * a.basis
	b.basis = Basis(Quaternion(v.normalized(), (e * L - k).normalized())) * b.basis
	b.origin = a.origin + k
	ankp.origin = a.origin + e * L
	sk.set_bone_global_pose(l.hip, a)
	sk.set_bone_global_pose(l.knee, b)
	sk.set_bone_global_pose(l.ank, ankp)
