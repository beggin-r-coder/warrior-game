class_name Fighter extends Node3D
## Shared character controller: animation graph, root motion, hit windows, reactions.
## Everything runs in _process with a per-character time scale, so it is smooth at any
## refresh rate and supports hit-stop / slow motion per fighter.

const UPPER := ["Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]
const ARMS := ["LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]
## Captured gaits: (metres per stride, natural speed), printed by tools/pipeline/build.py for the prince.
const GAIT := {"Walk": Vector2(1.448, 1.143), "Stride": Vector2(1.682, 1.668), "Run": Vector2(3.329, 4.7), "Sprint": Vector2(4.241, 6.3), "Back": Vector2(1.062, .867), "Side": Vector2(.79, 1.231)}
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const GRAVITY := 18.0

var game: Game
var model := "prince"
var weapon_scene := "res://weapons/prince_weapon.tscn"
var gait := 1.0                  # stride scale relative to the prince
var max_hp := 100.0
var hp := 100.0
var dead := false
var radius := 0.42

var tree: AnimationTree
var player: AnimationPlayer
var skel: Skeleton3D
var fx: BodyFX
var weapon: Weapon
var mats: Array[ShaderMaterial] = []   # body, head
var visual: Node3D

var yaw := 0.0
var vel := Vector3.ZERO          # locomotion velocity
var push := Vector3.ZERO         # decaying knock-back velocity
var vy := 0.0
var grounded := true
var tscale := 1.0
var hitstop := 0.0
var effort := 0.0                # out of breath: grows with fighting and running
var poise := 0.0                 # share of the fighting stance kept while idle
var combat := 0.0                # relaxed idle <-> fighting stance
var guard := 0.0
var guarding := false
var flash := 0.0
var accel_s := Vector3.ZERO

# current action
var act := {}
var act_t := 0.0
var act_age := 0.0
var act_target: Fighter
var act_hit := {}
var warp_vel := Vector3.ZERO
var face_to = null               # yaw goal used while an action runs

var inertia: Inertia
var feet: Feet
var cloth: Cloth
var leg_r := Vector3(.132, .112, .09)   # thigh, knee and shin radius for the cloth
var yaw_v := 0.0
var _hl := 0.0                   # transition half-life to hand to Inertia with the next frame
var _side := 0.0                 # smoothed travel direction, relative to facing
var _dir := Vector2(0, 1)
var _moving := false
var _back := 0.0
var _fam := 0
var _anim: AnimationNodeBlendTree
var _root_path := NodePath()
var _root_tracks := {}
var _phase := 0.0
var _last_foot := 0

func _ready() -> void:
	visual = load("res://characters/%s.glb" % model).instantiate()
	add_child(visual)
	player = visual.find_children("*", "AnimationPlayer")[0]
	skel = visual.find_children("*", "Skeleton3D")[0]
	mats = [_material("", "jpg")]
	for mi in visual.find_children("*", "MeshInstance3D"):
		if mi.mesh.get_surface_count() > 1 and mats.size() < 2: mats.append(_material("_head", "png"))
		for i in mi.mesh.get_surface_count(): mi.set_surface_override_material(i, mats[i])
		mi.extra_cull_margin = 1.0
	_build_tree()
	inertia = Inertia.new(); skel.add_child(inertia); inertia.setup(skel)
	fx = BodyFX.new(); skel.add_child(fx); fx.setup(skel)
	feet = Feet.new(); skel.add_child(feet); feet.setup(skel)
	cloth = Cloth.new(); skel.add_child(cloth); cloth.setup(skel, leg_r)
	var tw := Twist.new(); skel.add_child(tw); tw.setup(skel)
	var ba := BoneAttachment3D.new()
	ba.bone_name = "RightHand"
	skel.add_child(ba)
	weapon = load(weapon_scene).instantiate()
	ba.add_child(weapon)
	weapon.position = Vector3(-.085, -.035, 0)
	weapon.setup(game)

func _material(part: String, ext: String) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/character.gdshader")
	m.set_shader_parameter("albedo_tex", load("res://characters/%s%s_albedo.%s" % [model, part, ext]))
	m.set_shader_parameter("normal_tex", load("res://characters/%s%s_normal.png" % [model, part]))
	m.set_shader_parameter("orm_tex", load("res://characters/%s%s_orm.jpg" % [model, part]))
	m.set_shader_parameter("noise_tex", load("res://env/noise.png"))
	return m

func tint(what: String, v: float) -> void:
	for m in mats: m.set_shader_parameter(what, v)

# ---------------------------------------------------------------- animation graph
## Idle / 8-way locomotion -> guard overlay -> one action slot. There are no cross-fades between
## actions: clips are switched instantly and Inertia smooths the change.
func _build_tree() -> void:
	var t := AnimationNodeBlendTree.new()
	_anim = t
	var a := func(n: String, clip: String):
		var x := AnimationNodeAnimation.new()
		x.animation = clip
		t.add_node(n, x)
	var mix := func(n: String, x: String, y: String, sync: bool):
		var b := AnimationNodeBlend2.new()
		b.sync = sync
		t.add_node(n, b); t.connect_node(n, 0, x); t.connect_node(n, 1, y)
	a.call("idle_n", "Idle"); a.call("idle_c", "Guard"); a.call("carry_a", "Guard"); a.call("guard_a", "BlockHold")
	mix.call("idle", "idle_n", "idle_c", false)
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0; bs.max_space = 8.0; bs.sync = true
	for p in ["Walk", "Stride", "Run", "Sprint"]:
		var x := AnimationNodeAnimation.new(); x.animation = p
		bs.add_blend_point(x, GAIT[p].y)
	t.add_node("fwd", bs)
	a.call("back", "Back"); a.call("side_l", "SideL"); a.call("side_r", "SideR")
	mix.call("fb", "fwd", "back", true); mix.call("lr", "side_l", "side_r", true); mix.call("move", "fb", "lr", true)
	t.add_node("move_ts", AnimationNodeTimeScale.new()); t.connect_node("move_ts", 0, "move")
	t.add_node("move_seek", AnimationNodeTimeSeek.new()); t.connect_node("move_seek", 0, "move_ts")
	mix.call("loco", "idle", "move_seek", false)
	t.add_node("carry", _upper_blend(ARMS)); t.connect_node("carry", 0, "loco"); t.connect_node("carry", 1, "carry_a")
	t.add_node("guard", _upper_blend(UPPER)); t.connect_node("guard", 0, "carry"); t.connect_node("guard", 1, "guard_a")
	a.call("clip", "Idle")
	t.add_node("seek", AnimationNodeTimeSeek.new()); t.connect_node("seek", 0, "clip")
	t.add_node("ts", AnimationNodeTimeScale.new()); t.connect_node("ts", 0, "seek")
	mix.call("act", "guard", "ts", false)
	t.connect_node("output", 0, "act")
	for n in player.get_animation_list():
		var an := player.get_animation(n)
		for i in an.get_track_count():
			if an.track_get_type(i) == Animation.TYPE_POSITION_3D and String(an.track_get_path(i)).ends_with(":Root"):
				_root_path = an.track_get_path(i); _root_tracks[n] = i
	tree = AnimationTree.new()
	tree.tree_root = t
	visual.add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.root_motion_track = _root_path
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true

func _upper_blend(list: Array) -> AnimationNodeBlend2:
	var b := AnimationNodeBlend2.new()
	b.filter_enabled = true
	var base := ""
	for an in player.get_animation_list():
		base = String(player.get_animation(an).track_get_path(0)).split(":")[0]
		break
	var names := list.duplicate()
	for s in ["LeftHand", "RightHand"]:
		for f in FINGERS:
			for k in ["1", "2", "3"]:
				names.append(s + f + k)
	for n in names:
		b.set_filter_path(NodePath(base + ":" + n), true)
	return b

func root_at(clip: String, t: float) -> Vector3:
	if not _root_tracks.has(clip):
		return Vector3.ZERO
	return player.get_animation(clip).position_track_interpolate(_root_tracks[clip], t)

# ---------------------------------------------------------------- actions
## a: {clip, from, to, spd, hl (transition half-life), out, hits:[[t0,t1,dmg,kind]], cancel, free, iframe:[a,b], hold, name}
func play(a: Dictionary, target: Fighter = null) -> void:
	act = a
	act_t = a.get("from", 0.0)
	act_age = 0.0
	act_target = target
	act_hit = {}
	face_to = null
	warp_vel = Vector3.ZERO
	weapon.trail_on = false
	(_anim.get_node("clip") as AnimationNodeAnimation).animation = a.clip
	tree.set("parameters/seek/seek_request", act_t)
	tree.set("parameters/ts/scale", rate_at(a, act_t))
	tree.set("parameters/act/blend_amount", 1.0)
	_hl = a.get("hl", .065)
	_switch = a.get("coast", true)
	if target and a.has("hits"):
		_setup_warp(a, target)

## Motion warping: stretch / shrink the root motion so the first strike connects.
func _setup_warp(a: Dictionary, target: Fighter) -> void:
	var to := target.position - position
	to.y = 0
	var d := to.length()
	if d > a.get("reach", 5.5) or d < .01:
		return
	face_to = atan2(to.x, to.z)
	var th: float = a.hits[0][0] + .04
	var r := (root_at(a.clip, th) - root_at(a.clip, act_t)).length()
	var need: float = d - a.get("dist", 1.5)
	var tm: float = maxf((th - act_t) / rate_at(a, (act_t + th) * .5), .05)
	warp_t0 = act_t; warp_t1 = th; warp_tm = tm
	warp_vel = to / d * (clampf(need - r - maxf(_body_v.dot(to / d), 0.0) * .066, -r - .6, a.get("warp", 2.6)) / tm)
	warp_vel = warp_vel.limit_length(15.0)

## Playback speed: constant `spd`, or a `rate` curve [[clip time, speed], ...] for slow wind-ups and fast cuts.
static func rate_at(a: Dictionary, t: float) -> float:
	if not a.has("rate"): return a.get("spd", 1.0)
	var c: Array = a.rate
	for i in range(1, c.size()):
		if t < c[i][0]: return lerpf(c[i - 1][1], c[i][1], clampf((t - c[i - 1][0]) / (c[i][0] - c[i - 1][0]), 0, 1))
	return c[-1][1]

func stop_act(out := .1) -> void:
	act = {}
	weapon.trail_on = false
	yaw_v = 0.0
	_switch = true
	tree.set("parameters/act/blend_amount", 0.0)
	_hl = out

func busy() -> bool:
	return not act.is_empty()

func can_cancel() -> bool:
	return act.is_empty() or act_t >= act.get("cancel", 1e9)

func invulnerable() -> bool:
	if dead: return true
	if act.is_empty() or not act.has("iframe"): return false
	return act_t >= act.iframe[0] and act_t <= act.iframe[1]

# ---------------------------------------------------------------- frame
func _process(delta: float) -> void:
	delta = minf(delta, .05)
	var real := delta / maxf(Engine.time_scale, .01)
	var dt := delta * tscale
	fx.shake = 0.0
	if hitstop > 0.0:
		hitstop -= real
		dt *= .04
		fx.shake = .02
	flash = maxf(flash - real * 9.0, 0.0)
	tint("flash", flash)
	var p0 := position
	think(dt)
	_run_action(dt)
	if dt > .001:
		# whatever speed the body had before a transition bleeds off instead of vanishing
		var v := (position - p0) / dt + vel
		v.y = 0.0
		if _switch and grounded and _was_ground: coast = (_body_v - v).limit_length(6.0)
		_switch = false; _was_ground = grounded
		position += coast * dt
		_body_v = v + coast
		coast *= exp(-15.0 * dt)
	_integrate(dt)
	_animate(dt)

var warp_t0 := 0.0
var warp_t1 := 0.0
var warp_tm := 0.1
var hit_dir := Vector3.ZERO      # travel of the blade that struck us
var coast := Vector3.ZERO
var _body_v := Vector3.ZERO
var _switch := false
var _was_ground := true

func think(_dt: float) -> void:
	pass

func on_act_end(_a: Dictionary) -> void:
	stop_act(_a.get("out", .11))

func _run_action(dt: float) -> void:
	if act.is_empty(): return
	var a := act
	var t0 := act_t
	act_age += dt
	var sp := rate_at(a, act_t)
	act_t = minf(act_t + dt * sp, a.to)
	tree.set("parameters/ts/scale", sp)
	if a.has("hold") and act_t > a.hold:   # frozen pose until released (plunge, knock-down)
		act_t = a.hold
		tree.set("parameters/ts/scale", 0.0)
	var d: Vector3 = (root_at(a.clip, act_t) - root_at(a.clip, t0)) * a.get("root", 1.0)
	position += Basis(Vector3.UP, yaw) * d
	if warp_vel != Vector3.ZERO:
		if a.has("hits") and act_t < warp_t1:
			var u0 := clampf((t0 - warp_t0) / (warp_t1 - warp_t0), 0, 1)
			var u1 := clampf((act_t - warp_t0) / (warp_t1 - warp_t0), 0, 1)
			position += warp_vel * ((smoothstep(0, 1, u1) - smoothstep(0, 1, u0)) * warp_tm)
		else: warp_vel = Vector3.ZERO
	if face_to != null:
		yaw = lerp_angle(yaw, face_to, 1.0 - exp(-18.0 * dt))
	if a.has("hits"):
		var on := false
		for i in a.hits.size():
			var h: Array = a.hits[i]
			if act_t >= h[0] - .06 and act_t <= h[1] + .03: on = true
			if act_t >= h[0] and t0 < h[0]:
				fx.sink(.75 if h[3] == "light" else 1.25)          # the strike is driven from the legs
				effort = minf(effort + (.07 if h[3] == "light" else .14), 1.0)
			if act_t >= h[0] and t0 < h[1]: _strike(i, h)
			if act_t >= h[0] - .05 and t0 < h[0] - .05 or (t0 == a.get("from", 0.0) and h[0] - .05 <= t0 and act_age <= dt):
				game.sfx("swing%d" % (2 if h[3] != "light" else randi() % 2), position, .9)
		weapon.trail_on = on
	if act_t >= a.to - .0001 and not a.has("hold"):
		on_act_end(a)

func _strike(i: int, h: Array) -> void:
	for f: Fighter in game.opponents(self):
		var key := "%d_%d" % [i, f.get_instance_id()]
		if act_hit.has(key) or f.dead: continue
		var to := f.position - position
		var dy := absf(to.y); to.y = 0
		var d := to.length()
		var ok := false
		if h.size() > 4:                        # radial (slam / slide)
			ok = d < h[4] and dy < 1.4
		else:
			# blade segment vs. body capsule, with a forgiving frontal arc as backup
			var c := f.position + Vector3.UP * 1.0
			var p := Geometry3D.get_closest_points_between_segments(weapon.base_pos(), weapon.tip_pos(), c - Vector3.UP * .8, c + Vector3.UP * .7)
			ok = p[0].distance_to(p[1]) < .5 and dy < 1.5
			if not ok and d < 1.95 and dy < 1.2 and act_t > (h[0] + h[1]) * .5:
				ok = absf(angle_difference(yaw, atan2(to.x, to.z))) < .75
		if ok:
			act_hit[key] = true
			game.resolve_hit(self, f, h)

func _integrate(dt: float) -> void:
	position += (vel + push) * dt
	push = push.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * dt))
	if not grounded:
		vy -= GRAVITY * dt
		position.y += vy * dt
		if position.y <= 0.0 and vy < 0.0:
			position.y = 0.0; vy = 0.0; grounded = true
			on_land()
	game.confine(self)
	rotation.y = yaw

func on_land() -> void:
	fx.sink(2.2)

## Whoever the head should follow.
func watched() -> Fighter:
	return act_target if busy() and is_instance_valid(act_target) else null

## Drop into the run cycle with the left foot forward, where the captured starts end.
func sync_stride() -> void:
	tree.set("parameters/move_seek/seek_request", 0.0)
	_phase = 0.0; _last_foot = 0

func planar_speed() -> float:
	return Vector2(vel.x, vel.z).length()

func _animate(dt: float) -> void:
	var sp := planar_speed()
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var s := sp / gait
	# travel direction relative to facing, turned gradually so strafes flow into each other
	var loc := vel.rotated(Vector3.UP, -yaw)
	if sp > .2:
		var want := atan2(loc.x, loc.z)
		var cur := atan2(_dir.x, _dir.y)
		cur = want if not _moving else lerp_angle(cur, want, 1.0 - exp(-9.0 * dt))
		_dir = Vector2(sin(cur), cos(cur))
	var ang := atan2(_dir.x, _dir.y)
	var side := absf(ang) / (PI * .5)
	side = side if side <= 1.0 else 2.0 - side
	var back := 1.0 if _dir.y < 0.0 else 0.0
	if s > 2.6 and back < .5: side *= 1.0 - smoothstep(2.6, 3.6, s)       # fast travel is a forward run
	var fs: float                                            # forward stride for this speed
	var ga := [GAIT.Walk, GAIT.Stride, GAIT.Run, GAIT.Sprint]
	var gi := 0 if s < ga[1].y else (1 if s < ga[2].y else 2)
	fs = lerpf(ga[gi].x, ga[gi + 1].x, clampf((s - ga[gi].y) / (ga[gi + 1].y - ga[gi].y), 0, 1))
	var step_v := Vector2(GAIT.Side.x * side * signf(_dir.x), (fs if back < .5 else -GAIT.Back.x) * (1.0 - side))
	fx.warp = clampf(angle_difference(atan2(step_v.x, step_v.y), ang), -1.2, 1.2) if act.is_empty() and sp > .3 else 0.0
	fx.velocity = _body_v + push; fx.facing = yaw
	fx.step = dt
	var firm: bool = not dead and (act.is_empty() or act.get("plant", true))      # on his feet, not tumbling
	fx.drive = (.8 if act.is_empty() else 1.0) if firm else .2
	fx.level = (.9 if act.is_empty() or act.get("run", false) else .5) if firm else 0.0
	fx.look = 0.0; fx.look_w = 0.0
	var foe := watched()
	if foe and firm and position.distance_to(foe.position) < 8.0:
		fx.look = angle_difference(yaw, yaw_to(foe.position))
		fx.look_w = (1.0 - smoothstep(1.7, 2.3, absf(fx.look))) * (.85 if act.is_empty() else .6)
	effort = clampf(effort + ((.09 if sp > 3.0 else -.10) if act.is_empty() or act.get("run", false) else 0.0) * dt, 0.0, 1.0)
	fx.effort = effort
	fx.calm = 1.0 if act.is_empty() and not _moving and not guarding else 0.0
	var freq := minf(s / maxf(step_v.length(), .5), 2.3)
	# setting off and coming to rest are switches too, smoothed by Inertia
	var fam := 0 if side < .02 else (1 if _dir.x > 0.0 else 2)
	if act.is_empty() and _moving and ((back != _back and side < .95) or (fam != _fam and fam > 0 and _fam > 0 and side > .1)): _hl = maxf(_hl, .09)
	_back = back; _fam = fam
	var mv := s > (.12 if _moving else .22)
	if mv != _moving:
		_moving = mv
		if act.is_empty(): _hl = maxf(_hl, .1 if mv else .13)
	tree.set("parameters/fwd/blend_position", s)
	tree.set("parameters/fb/blend_amount", back)
	tree.set("parameters/lr/blend_amount", 0.0 if _dir.x > 0.0 else 1.0)
	tree.set("parameters/move/blend_amount", side)
	tree.set("parameters/move_ts/scale", freq)
	tree.set("parameters/loco/blend_amount", 1.0 if _moving else 0.0)
	tree.set("parameters/idle/blend_amount", lerpf(poise, 1.0, smoothstep(0, 1, combat)))
	tree.set("parameters/carry/blend_amount", combat * (1.0 - smoothstep(1.9, 3.2, s)) * (.8 if _moving else 0.0))
	guard = move_toward(guard, 1.0 if guarding else 0.0, dt * 8.0)
	tree.set("parameters/guard/blend_amount", smoothstep(0, 1, guard) * .92)
	if _hl > 0.0:
		inertia.request(_hl); _hl = 0.0
	inertia.yaw = yaw; inertia.step = dt
	feet.step = dt; cloth.step = dt
	feet.enabled = grounded and not dead and (act.is_empty() or act.get("plant", true)) and position.y < .01
	# lean into acceleration and turns
	var acc := (vel - _pv) / maxf(dt, .001); _pv = vel
	accel_s = accel_s.lerp(acc.rotated(Vector3.UP, -yaw).limit_length(22), 1.0 - exp(-6.0 * dt))
	var fr := 1.0 if act.is_empty() else 0.0
	fx.lean = fx.lean.lerp(Vector2(accel_s.z * .008 + smoothstep(4.8, 6.3, s) * .03, -accel_s.x * .011) * fr, 1.0 - exp(-8.0 * dt))
	tree.advance(dt)
	# footsteps from the phase locked cycle
	if act.is_empty() and grounded and s > .6:
		_phase = fposmod(_phase + freq * dt, 1.0)
		var foot := int(_phase * 2.0)
		if foot != _last_foot:
			_last_foot = foot
			game.footstep(position + fwd * .1, s)
			fx.sink(minf(s * .06, .32))
var _pv := Vector3.ZERO

# ---------------------------------------------------------------- reactions
## Critically damped turn: eases in as well as out.
func turn_to(goal: float, rate: float, dt: float) -> void:
	var x := angle_difference(goal, yaw)
	var y := rate * 1.25
	var j := yaw_v + x * y
	var e := exp(-y * dt)
	yaw = wrapf(goal + (x + j * dt) * e, -PI, PI)
	yaw_v = (yaw_v - j * y * dt) * e

## Instant change of facing (aiming a strike, blocking); the body follows through Inertia.
func snap_yaw(y: float) -> void:
	yaw = y; yaw_v = 0.0; _hl = maxf(_hl, .07)

var vel_a := Vector3.ZERO
## Same spring for the velocity, so starts and stops ramp instead of jumping.
func move_to(goal: Vector3, rate: float, dt: float) -> void:
	var x := vel - goal
	var j := vel_a + x * rate
	var e := exp(-rate * dt)
	vel = goal + (x + j * dt) * e
	vel_a = (vel_a - j * rate * dt) * e

func yaw_to(p: Vector3) -> float:
	return atan2(p.x - position.x, p.z - position.z)

func react(kind: String, from: Vector3, power: float) -> void:
	var away := position - from
	away.y = 0
	away = away.normalized()
	fx.hit(away.rotated(Vector3.UP, -yaw), 6.0 * power)
	flash = 1.0
	guarding = false
	vel = Vector3.ZERO
	match kind:
		"light":
			push = away * .7 * power
			# the body goes where the blade goes
			var l := hit_dir.rotated(Vector3.UP, -yaw)
			var clip := "HitA" if l.x > 0.0 else "HitB"
			if absf(l.y) > absf(l.x) * 1.1: clip = "HitUp" if l.y > 0.0 else "HitGut"
			play({clip = clip, to = .7, rate = [[0, 1.3], [.12, 1.0], [.3, 1.05]], hl = .03, out = .12, name = "hurt", cancel = .3})
		"heavy":
			push = away * .8
			yaw = yaw_to(from)
			play({clip = "Stagger", to = 1.28, spd = 1.05, hl = .035, out = .13, name = "stagger"})
		"parried":
			push = away * 1.6
			yaw = yaw_to(from)
			play({clip = "GuardBreak", to = 1.0, rate = [[0, 1.2], [.2, .7], [.6, .8]], hl = .04, out = .14, name = "stagger"})
		"knock":
			yaw = yaw_to(from)
			push = away * .8
			play({clip = "KnockBack", from = .04, to = .83, spd = .82, hl = .04, name = "knock", iframe = [.12, 9.0], plant = false})

func get_up() -> void:
	play({clip = "GetUp", from = .2, to = 1.5, spd = 1.15, hl = .1, name = "getup", iframe = [0.0, 1.1], cancel = 1.2, out = .13, plant = false})

func on_vaulted(_by: Fighter) -> void:
	pass

func defend(_by: Fighter, _h: Array) -> String:
	return "hit"
