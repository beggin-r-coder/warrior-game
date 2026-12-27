class_name BodyFX extends SkeletonModifier3D
## Physical layer that runs after the AnimationTree, before the foot and cloth passes. It gives the whole body weight:
##  - momentum: the torso is a loose spring on top of the hips, driven by the body's real speed changes
##  - blade drive: the sword arm drags hips, spine and shoulders along and they swing past and settle after it stops
##  - free arm lags behind and counterbalances; knees take up landings, strikes and steps
##  - breathing (deeper after effort), weight shifting, flinches from hits
##  - neck: one natural curve with human limits, whatever the clips and the aiming ask for
## All bones have world aligned rest poses, so global bases can be reasoned about directly.

const CHAIN := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]
const SHARE := {"Hips": .22, "Spine": .46, "Spine1": .74, "Spine2": 1.0, "Neck": 1.0, "Head": 1.0}   # how much of the torso motion has built up at each joint
const HIT := {"Hips": .12, "Spine": .3, "Spine1": .55, "Spine2": .8, "Neck": 1.0, "Head": 1.35}

# set by the fighter every frame
var step := 0.0            # delta, already time scaled
var warp := 0.0            # yaw between travel direction and facing (radians, -PI/2..PI/2)
var lean := Vector2.ZERO   # whole body tilt around the feet, x: pitch, y: roll
var velocity := Vector3.ZERO   # real velocity in the world, root motion included
var facing := 0.0
var drive := 1.0           # strength of momentum and blade drive (0 while tumbling)
var look := 0.0            # yaw of the thing worth looking at, relative to the facing
var look_w := 0.0          # how much the head cares
var level := 0.0           # 0..1: keep the eyes on the horizon instead of the floor
var effort := 0.0          # 0..1 out of breath
var calm := 0.0            # 0..1 standing still
var flinch := Vector3.ZERO
var flinch_vel := Vector3.ZERO
var shake := 0.0

var _b := {}
var _warp_s := 0.0
var _look_s := 0.0
var _lw := 0.0
var _level_s := 0.0
var _drive_s := 1.0
var _calm_s := 0.0
var _vlag := Vector3.ZERO
var _t := Vector3.ZERO         # torso spring: pitch, twist, roll
var _tv := Vector3.ZERO
var _arm := Vector3.ZERO       # free arm spring
var _armv := Vector3.ZERO
var _drop := 0.0               # hips spring
var _dropv := 0.0
var _hand := Vector3.ZERO
var _hv := Vector3.ZERO
var _chest := Basis.IDENTITY
var _breath := 0.0
var _sway := 0.0
var _fresh := true

func setup(sk: Skeleton3D) -> void:
	for n in CHAIN + ["Root", "LeftShoulder", "LeftArm", "LeftForeArm", "RightShoulder", "RightArm", "RightHand"]:
		_b[n] = sk.find_bone(n)
	_sway = randf() * 20.0; _breath = randf() * TAU

func hit(dir_local: Vector3, power: float) -> void:
	# torque = up x dir, plus a bit of twist
	flinch_vel += Vector3(dir_local.z, randf_range(-.6, .6), -dir_local.x) * power

## The knees take up a load: landing, planting a strike, a step at speed. Metres per second of hip drop.
func sink(v: float) -> void:
	_dropv += v

static func _swing_twist(q: Quaternion) -> Array:      # around the vertical axis: q = swing * twist
	var t := Quaternion(0, q.y, 0, q.w)
	t = t.normalized() if t.length_squared() > 1e-8 else Quaternion.IDENTITY
	return [q * t.inverse(), t]

static func _soft(x: float, lim: float) -> float:      # linear up to 60 % of the limit, then never beyond it
	var a := absf(x)
	var k := lim * .6
	return x if a < k else signf(x) * (k + (lim - k) * (1.0 - exp(-(a - k) / (lim - k))))

static func _limit(q: Quaternion, lim: float) -> Quaternion:
	if q.w < 0.0: q = -q
	var a := q.get_angle()
	return q if a < lim * .6 or a < .001 else Quaternion(q.get_axis(), _soft(a, lim))

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _b.is_empty():
		return
	var dt := clampf(step, 0.0, 0.05)
	step = 0.0
	var g := {}
	for n in CHAIN: g[n] = sk.get_bone_global_pose(_b[n])
	var hand: Vector3 = sk.get_bone_global_pose(_b.RightHand).origin - g.Spine2.origin
	if _fresh: _fresh = false; _vlag = velocity; _hand = hand; _chest = g.Spine2.basis
	if dt > .0005:
		var e := func(r: float) -> float: return 1.0 - exp(-r * dt)
		_warp_s = lerp_angle(_warp_s, warp, e.call(12.0))
		_level_s = lerpf(_level_s, level, e.call(6.0)); _calm_s = lerpf(_calm_s, calm, e.call(3.0))
		_look_s = lerp_angle(_look_s, look, e.call(9.0)); _lw = lerpf(_lw, look_w, e.call(7.0))
		_drive_s = lerpf(_drive_s, drive, e.call(10.0))
		_vlag = _vlag.lerp(velocity, e.call(6.5))
		# speed the body gained or lost during the last ~0.15 s
		var dv := (velocity - _vlag).rotated(Vector3.UP, -facing).limit_length(4.0)
		# the blade: angular speed of the sword hand around the spine, and how hard it goes up or down
		var hv: Vector3 = ((hand - _hand) / dt).limit_length(16.0)
		_hand = hand
		_hv = _hv.lerp(hv, e.call(28.0))
		var turn: float = (hand.z * _hv.x - hand.x * _hv.z) / maxf(hand.x * hand.x + hand.z * hand.z, .09)
		var goal := Vector3(dv.z * .085 - _hv.y * .022, clampf(turn * .02, -.34, .34), -dv.x * .075) * _drive_s
		goal = goal.limit_length(.5)
		var sub := ceili(dt / .009)
		var h := dt / sub
		for i in sub:
			_tv += ((goal - _t) * 230.0 - _tv * 12.5) * h; _t += _tv * h          # 2.4 Hz, swings past and settles
			flinch_vel += (-flinch * 190.0 - flinch_vel * 15.0) * h; flinch += flinch_vel * h
			_dropv += (-_drop * 260.0 - _dropv * 17.0) * h; _drop += _dropv * h
		flinch = flinch.limit_length(.75); _drop = clampf(_drop, -.03, .16)
		_breath = fmod(_breath + dt * TAU * (.24 + .42 * effort), TAU * 8.0); _sway += dt
		# the free arm trails the turning chest and the moving body
		var w: Quaternion = Quaternion((g.Spine2.basis * _chest.inverse()).orthonormalized())
		if w.w < 0.0: w = -w
		_chest = g.Spine2.basis
		var om := (Vector3(w.x, w.y, w.z) * 2.0 / dt + _tv).limit_length(12.0)
		var ag := (Vector3(-om.x * .045 + dv.z * .06, -om.y * .05, -om.z * .045 - dv.x * .05) * _drive_s).limit_length(.55)
		for i in sub: _armv += ((ag - _arm) * 150.0 - _armv * 8.5) * h; _arm += _armv * h
	sk.set_bone_pose_rotation(_b.Root, Quaternion.from_euler(Vector3(lean.x, 0, lean.y)))
	# breathing opens the chest and lifts the shoulders; weight wanders from foot to foot while standing
	var br := sin(_breath) * (.012 + .03 * effort)
	var sway := (sin(_sway * .83) * .6 + sin(_sway * .37 + 1.3) * .4) * _calm_s
	var sh := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake
	var arms := {}
	for s in ["LeftArm", "LeftForeArm"]: arms[s] = sk.get_bone_global_pose(_b[s]).basis
	var hips := sk.get_bone_pose_position(_b.Hips)
	sk.set_bone_pose_position(_b.Hips, hips + Vector3(sway * .016, -_drop - absf(sway) * .004, -_t.x * .06))
	var yaw_f := {"Hips": _warp_s, "Spine": _warp_s * .55, "Spine1": _warp_s * .25, "Spine2": 0.0, "Neck": 0.0, "Head": 0.0}
	for n in CHAIN:
		var fl: Vector3 = (flinch + sh) * HIT[n] + _t * SHARE[n]
		fl.z += sway * (.022 if n == "Hips" else -.012)
		if n == "Spine1": fl.x -= br
		elif n == "Spine2": fl.x -= br * 1.6
		var cur := sk.get_bone_global_pose(_b[n])
		cur.basis = Basis.from_euler(fl) * Basis(Vector3.UP, yaw_f[n]) * g[n].basis
		sk.set_bone_global_pose(_b[n], cur)
		if n == "Spine2":
			for s in ["LeftShoulder", "RightShoulder"]:
				var sg := 1.0 if s == "LeftShoulder" else -1.0
				sk.set_bone_pose_rotation(_b[s], Quaternion(Vector3.BACK, sg * (br * 1.5 + .01 * _t.x)) * sk.get_bone_pose_rotation(_b[s]))
	_back(sk)
	if _arm.length_squared() > 1e-7:
		var torso := Basis.from_euler(_t)
		for s in ["LeftArm", "LeftForeArm"]:
			var c := sk.get_bone_global_pose(_b[s])
			c.basis = Basis.from_euler(_arm * (1.0 if s == "LeftArm" else 1.7)) * torso * arms[s]
			sk.set_bone_global_pose(_b[s], c)
	_neck(sk)

## A back folds about 60 degrees, spread over all its joints, however many layers push on it.
func _back(sk: Skeleton3D) -> void:
	var b := [_b.Spine, _b.Spine1, _b.Spine2]
	var r: Quaternion = sk.get_bone_pose_rotation(b[0]) * sk.get_bone_pose_rotation(b[1]) * sk.get_bone_pose_rotation(b[2])
	if r.w < 0.0: r = -r
	var st := _swing_twist(r)
	var sw := _limit(st[0], 1.08)
	if sw.angle_to(st[0]) < .01: return
	var k := Quaternion.IDENTITY.slerp(sw * st[1], .334)
	for i in b: sk.set_bone_pose_rotation(i, k)

func _neck(sk: Skeleton3D) -> void:
	var c := sk.get_bone_global_pose(_b.Spine2).basis.orthonormalized()
	var hb := sk.get_bone_global_pose(_b.Head).basis.orthonormalized()
	var up := smoothstep(.3, .8, c.y.y)              # aiming only makes sense while the body is upright
	var f := hb.z
	var a := atan2(f.x, f.z)
	var p := asin(clampf(f.y, -1.0, 1.0))
	var lw := _lw * up
	if lw > .01: hb = Basis(Vector3.UP, angle_difference(a, _look_s) * lw) * hb
	var lv := _level_s * up
	if lv > .01:
		f = hb.z
		if p < -.05: hb = Basis(Vector3(f.z, 0, -f.x).normalized(), (p + .05) * lv) * hb
		var roll := asin(clampf(hb.x.y, -1.0, 1.0))
		hb = Basis(hb.z, -roll * .6 * lv) * hb
	# relative to the chest: limited, then shared evenly by both joints
	var st := _swing_twist(Quaternion(c.inverse() * hb))
	var tw: Quaternion = st[1]
	if tw.w < 0.0: tw = -tw
	var ta := 2.0 * atan2(tw.y, tw.w)
	var q := _limit(st[0], .72) * Quaternion(Vector3.UP, _soft(ta, 1.05))
	var half := Quaternion.IDENTITY.slerp(q, .46)
	sk.set_bone_pose_rotation(_b.Neck, half)
	sk.set_bone_pose_rotation(_b.Head, half.inverse() * q)
