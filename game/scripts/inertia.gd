class_name Inertia extends SkeletonModifier3D
## Inertialised transitions. Clips are switched instantly; whatever difference there is between
## the pose on screen and the new clip (including its velocity) becomes an offset that is bled
## away by a critically damped spring. Momentum carries through every change, nothing ever pops,
## and only one clip has to be evaluated. The hips are handled in world space, so snapping the
## character's facing also turns into a smooth body turn.

const BONES := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
const MAX_V := 14.0
## Settling speed per bone: legs and hips arrive first, then the spine, the arms last.
const PACE := [1.0, .95, .9, .85, .8, .8, .78, .72, .68, .66, .78, .74, .7, .7, 1.1, 1.1, 1.1, 1.1, 1.1, 1.1, 1.1, 1.1]

var step := 0.0
var yaw := 0.0
var _hl := 0.0          # pending transition half-life
var _y := 20.0
var _life := 0.0
var _second := false
var _ready_ := false
var _id := PackedInt32Array()
var _out: Array[Quaternion] = []
var _vel := PackedVector3Array()
var _off := PackedVector3Array()
var _ov := PackedVector3Array()
var _tgt: Array[Quaternion] = []
var _p := Vector3.ZERO
var _pv := Vector3.ZERO
var _po := Vector3.ZERO
var _pov := Vector3.ZERO
var _pt := Vector3.ZERO

func setup(sk: Skeleton3D) -> void:
	for n in BONES:
		_id.append(sk.find_bone(n)); _out.append(Quaternion.IDENTITY); _tgt.append(Quaternion.IDENTITY)
		_vel.append(Vector3.ZERO); _off.append(Vector3.ZERO); _ov.append(Vector3.ZERO)

func request(half_life: float) -> void:
	_hl = maxf(half_life, .01)

static func _log(q: Quaternion) -> Vector3:
	if q.w < 0.0: q = -q
	var v := Vector3(q.x, q.y, q.z)
	var l := v.length()
	if l < 1e-6: return v * 2.0
	return v * (2.0 * atan2(l, q.w) / l)

static func _exp(v: Vector3) -> Quaternion:
	var a := v.length()
	if a < 1e-6: return Quaternion.IDENTITY
	return Quaternion(v / a, a)

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _id.is_empty(): return
	var dt := step
	step = 0.0
	var n := _id.size()
	var yq := Quaternion(Vector3.UP, yaw)
	if not _ready_: _hl = 0.0       # nothing on screen yet to blend from
	var start := _hl > 0.0 and _ready_ and dt > 0.0
	if start:
		_y = 2.7725887 / _hl * .5; _life = _hl * 13.0; _hl = 0.0
	var active := start or _life > 0.0
	_life -= dt
	var e := exp(-_y * dt)
	var inv := 1.0 / maxf(dt, .0001)
	for i in n:
		var t := sk.get_bone_pose_rotation(_id[i])
		if i == 0: t = yq * t
		var o := t
		if active:
			var y: float = _y * PACE[i]
			var eb := exp(-y * dt)
			if start:
				_off[i] = _log(_out[i] * t.inverse())
				_ov[i] = _vel[i]
			elif _second and dt > .001:      # now the new clip's own velocity is known
				_ov[i] = (_ov[i] - (_log(t * _tgt[i].inverse()) * inv).limit_length(MAX_V)).limit_length(MAX_V)
			var x := _off[i]
			var j := _ov[i] + x * y
			x = (x + j * dt) * eb
			_ov[i] = (_ov[i] - j * y * dt) * eb
			_off[i] = x
			o = _exp(x) * t
			sk.set_bone_pose_rotation(_id[i], (yq.inverse() * o) if i == 0 else o)
		if dt > .001:
			_vel[i] = (_log(o * _out[i].inverse()) * inv).limit_length(MAX_V)
		_out[i] = o
		if not _ready_: _vel[i] = Vector3.ZERO
		_tgt[i] = t
	# hips translation, relative to the character but in world axes
	var hp := yq * sk.get_bone_pose_position(_id[0])
	var ho := hp
	if active:
		if start:
			_po = _p - hp; _pov = _pv
		elif _second and dt > .001:
			_pov -= ((hp - _pt) * inv).limit_length(4.0)
		var jj := _pov + _po * _y
		_po = (_po + jj * dt) * e
		_pov = (_pov - jj * _y * dt) * e
		ho = hp + _po
		sk.set_bone_pose_position(_id[0], yq.inverse() * ho)
	if dt > .001: _pv = ((ho - _p) * inv).limit_length(4.0)
	if not _ready_: _pv = Vector3.ZERO
	_p = ho
	_pt = hp
	if start: _second = true
	elif dt > .001: _second = false
	_ready_ = true
