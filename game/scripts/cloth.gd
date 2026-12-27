class_name Cloth extends SkeletonModifier3D
## Real cloth for the skirt: a ring of particles (columns x rows) hangs from the belt and is simulated in
## world space every frame. Gravity, inertia, air drag, stretch limits in both directions, collision with
## thighs, shins and floor. Runs after everything else, so it always sees the final legs.
## The mesh is skinned to the grid (tools/pipeline/build.py, skirt()).

const GRAVITY := Vector3(0, -13.0, 0)
const SHAPE := [0.0, 20.0, 9.0, 4.5, 2.5]    # how strongly each row remembers its cut (thick leather at the belt, loose hem)

var step := 0.0
var sub := 1.0 / 110.0                 # longest simulation step; the enemies use a coarser one
var legs := Vector3.ZERO
var cols := 0
var rows := 0
var _id := PackedInt32Array()
var _rest := PackedVector3Array()     # relative to the hips
var _x := PackedVector3Array()        # world
var _v := PackedVector3Array()
var _t := PackedVector3Array()        # rigid target, now and last frame
var _t0 := PackedVector3Array()
var _down := PackedFloat32Array()     # rest length to the particle above
var _ring := PackedFloat32Array()     # rest length to the next column
var _fr: Array[Basis] = []            # inverse rest frames
var _fit := PackedFloat32Array()      # leg collision never wider than the cut of the skirt: scale per particle and leg
var _hit := PackedByteArray()
var _hips := 0
var _j := PackedInt32Array()
var _fresh := true

func setup(sk: Skeleton3D, leg_radii: Vector3) -> void:
	legs = leg_radii
	while sk.find_bone("Skirt%d_0" % cols) >= 0: cols += 1
	while sk.find_bone("Skirt0_%d" % rows) >= 0: rows += 1
	_hips = sk.find_bone("Hips")
	for n in ["LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]: _j.append(sk.find_bone(n))
	var o := sk.get_bone_global_rest(_hips).origin
	for c in cols:
		for r in rows:
			var b := sk.find_bone("Skirt%d_%d" % [c, r])
			_id.append(b); _rest.append(sk.get_bone_global_rest(b).origin - o)
	_x = _rest.duplicate(); _t = _rest.duplicate(); _t0 = _rest.duplicate(); _v.resize(_rest.size())
	for c in cols:
		for r in rows:
			var i := c * rows + r
			_down.append(_rest[i].distance_to(_rest[i - 1]) if r > 0 else 0.0)
			_ring.append(_rest[i].distance_to(_rest[((c + 1) % cols) * rows + r]))
			_fr.append(_frame(_rest, c, r).transposed())

	for i in _rest.size():
		for s in [0, 1, 3, 4]:
			var a := sk.get_bone_global_rest(_j[s]).origin - o
			var ab := sk.get_bone_global_rest(_j[s + 1]).origin - o - a
			var t := clampf((_rest[i] - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			_fit.append(minf(1.0, _rest[i].distance_to(a + ab * t) * (.97 + .03 * (i % rows)) / (lerpf(legs.x, legs.y, t) if s % 3 == 0 else lerpf(legs.y, legs.z, t))))

func _frame(p: PackedVector3Array, c: int, r: int) -> Basis:
	var i := c * rows + r
	var d := p[i + 1 if r < rows - 1 else i] - p[i - 1 if r > 0 else i]
	var s := p[((c + 1) % cols) * rows + r] - p[((c + cols - 1) % cols) * rows + r]
	d = d.normalized()
	var n := s.cross(d).normalized()
	return Basis(d.cross(n), d, n)

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or cols == 0: return
	var dt := step
	step = 0.0
	var xf := sk.global_transform
	var hp := sk.get_bone_global_pose(_hips)
	var hw := xf * hp
	var n := _x.size()
	for i in n: _t[i] = hw * _rest[i]
	if _fresh or _t[0].distance_squared_to(_t0[0]) > 1.0:      # first frame or teleport
		_fresh = false
		_x = _t.duplicate(); _t0 = _t.duplicate(); _v.fill(Vector3.ZERO)
	# leg capsules in world space
	var J := PackedVector3Array()
	var L: Array[Basis] = []
	for b in _j:
		var w := xf * sk.get_bone_global_pose(b)
		J.append(w.origin); L.append(w.basis)
	L.append(hw.basis.orthonormalized())
	if dt > .0001:
		var ns := clampi(ceili(dt / sub), 1, 4)
		var h := dt / ns
		for s in ns: _simulate(h, 1.0 / ns, float(s + 1) / ns, L, J)
		_t0 = _t.duplicate()
	# grid -> bones
	var hi := hp.affine_inverse()
	var wi := xf.affine_inverse()
	var q := PackedVector3Array(); q.resize(n)
	var to := hi * wi
	for i in n: q[i] = to * _x[i]
	for c in cols:
		for r in range(1, rows):
			var i := c * rows + r
			sk.set_bone_pose_position(_id[i], q[i])
			sk.set_bone_pose_rotation(_id[i], (_frame(q, c, r) * _fr[i]).get_rotation_quaternion())

func _simulate(h: float, part: float, u: float, L: Array[Basis], J: PackedVector3Array) -> void:
	var n := _x.size()
	var drag := exp(-2.2 * h)
	var p0 := _x.duplicate()
	_hit.resize(n); _hit.fill(0)
	var g := GRAVITY * h
	for c in cols:
		_x[c * rows] = _t0[c * rows].lerp(_t[c * rows], u)
	for i in n:
		if i % rows == 0: continue
		# the wearer drags the cloth and the air around it along: half of the body's motion is inherited
		var carry := (_t[i] - _t0[i]) * part * .5
		p0[i] += carry
		_v[i] = (_v[i] + g) * drag
		_x[i] = p0[i] + _v[i] * h
	for it in 2:
		# along the drop: inextensible, resolved from the belt down
		for c in cols:
			var i := c * rows
			for r in range(1, rows):
				i += 1
				var d := _x[i] - _x[i - 1]
				var l := d.length()
				var k := d * (1.0 - _down[i] / maxf(l, .0001))
				if r == 1: _x[i] -= k
				else: _x[i] -= k * .75; _x[i - 1] += k * .25
		# around: gives a little, folds freely, never tears open
		for r in range(1, rows):
			for c in cols:
				var i := c * rows + r
				var j := ((c + 1) % cols) * rows + r
				var d := _x[j] - _x[i]
				var l := d.length()
				var m := clampf(l, _ring[i] * .72, _ring[i] * 1.16)
				if m != l:
					d *= .5 * (1.0 - m / maxf(l, .0001))
					_x[i] += d; _x[j] -= d
		if it == 0:
			for i in n:
				var r := i % rows
				if r > 0: _x[i] = _x[i].lerp(_t0[i].lerp(_t[i], u), 1.0 - exp(-SHAPE[mini(r, 4)] * h))
		_collide(L, J)
	# leather and heavy cloth do not stretch: whatever is left over is taken out from the belt down
	for c in cols:
		var i := c * rows
		for r in range(1, rows):
			i += 1
			var d := _x[i] - _x[i - 1]
			var l := d.length()
			if l > _down[i] * 1.04: _x[i] = _x[i - 1] + d * (_down[i] * 1.04 / l)
	var inv := 1.0 / h
	for i in n:
		if i % rows == 0: continue
		var v := ((_x[i] - p0[i]) * inv).limit_length(9.0)
		if _hit[i]: v *= .35                                  # friction, no bounce off the leg
		_v[i] = v * minf(1.0, .55 + v.length() * .9)         # comes to rest instead of shivering

func _collide(L: Array[Basis], J: PackedVector3Array) -> void:
	for k in 4:           # left thigh, left shin, right thigh, right shin
		var a := J[k + (k >> 1)]
		var ab := J[k + (k >> 1) + 1] - a
		var lb := L[6].slerp(L[k + (k >> 1)].orthonormalized(), .5)       # a raised thigh lifts the front flap on top of itself (all the way would roll it up)
		var il := 1.0 / ab.length_squared()
		var shin := k & 1
		var ra := legs.y if shin else legs.x
		var dr := (legs.z if shin else legs.y) - ra
		for c in cols:
			for r in range(rows - 2 if shin else 1, rows):
				var i := c * rows + r
				var d := _x[i] - a
				var t := clampf(d.dot(ab) * il, 0.0, 1.0)
				var rad := (ra + dr * t) * _fit[i * 4 + k]
				d -= ab * t
				if d.length_squared() >= rad * rad: continue
				# never leave through the inside of the skirt; a light touch only pushes straight out
				var deep := minf((rad - d.length()) / .03, 1.0)
				var ang := TAU * c / cols
				var out := lb * Vector3(sin(ang), 0, cos(ang))
				d += out * (.02 - minf(d.dot(out), 0.0)) * deep
				_x[i] = _x[i].lerp(a + ab * t + d.normalized() * rad, .7)
				_hit[i] = 1
	for i in _x.size():
		if _x[i].y < .03 and i % rows: _x[i].y = .03
