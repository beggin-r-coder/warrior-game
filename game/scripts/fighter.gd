class_name Fighter extends Node3D
## Shared character controller: animation graph, root motion, hit windows, reactions.
## Everything runs in _process with a per-character time scale, so it is smooth at any
## refresh rate and supports hit-stop / slow motion per fighter.

const UPPER := ["Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]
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
var mat: ShaderMaterial
var visual: Node3D

var yaw := 0.0
var vel := Vector3.ZERO          # locomotion velocity
var push := Vector3.ZERO         # decaying knock-back velocity
var vy := 0.0
var grounded := true
var tscale := 1.0
var hitstop := 0.0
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

var _slot := 0
var _w := [0.0, 0.0]
var _wrate := [8.0, 8.0]
var _wgoal := [0.0, 0.0]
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
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/character.gdshader")
	mat.set_shader_parameter("albedo_tex", load("res://characters/%s_albedo.jpg" % model))
	mat.set_shader_parameter("normal_tex", load("res://characters/%s_normal.png" % model))
	mat.set_shader_parameter("orm_tex", load("res://characters/%s_orm.jpg" % model))
	mat.set_shader_parameter("noise_tex", load("res://env/noise.png"))
	for mi in visual.find_children("*", "MeshInstance3D"):
		mi.material_override = mat
		mi.extra_cull_margin = 1.0
	_build_tree()
	fx = BodyFX.new()
	skel.add_child(fx)
	fx.setup(skel)
	var ba := BoneAttachment3D.new()
	ba.bone_name = "RightHand"
	skel.add_child(ba)
	weapon = load(weapon_scene).instantiate()
	ba.add_child(weapon)
	weapon.position = Vector3(-.085, -.035, 0)
	weapon.setup(game)

# ---------------------------------------------------------------- animation graph
func _build_tree() -> void:
	var t := AnimationNodeBlendTree.new()
	_anim = t
	var a := func(n: String, clip: String):
		var x := AnimationNodeAnimation.new()
		x.animation = clip
		t.add_node(n, x)
	a.call("idle_n", "Idle"); a.call("idle_c", "CombatIdle"); a.call("carry_a", "CombatIdle"); a.call("guard_a", "BlockHold")
	t.add_node("idle", AnimationNodeBlend2.new())
	t.connect_node("idle", 0, "idle_n"); t.connect_node("idle", 1, "idle_c")
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0; bs.max_space = 8.0; bs.sync = true
	for p in [["Walk", .92], ["Jog", 5.05], ["Sprint", 7.77]]:
		var x := AnimationNodeAnimation.new(); x.animation = p[0]
		bs.add_blend_point(x, p[1])
	t.add_node("move", bs)
	t.add_node("move_ts", AnimationNodeTimeScale.new()); t.connect_node("move_ts", 0, "move")
	t.add_node("loco", AnimationNodeBlend2.new()); t.connect_node("loco", 0, "idle"); t.connect_node("loco", 1, "move_ts")
	t.add_node("carry", _upper_blend()); t.connect_node("carry", 0, "loco"); t.connect_node("carry", 1, "carry_a")
	t.add_node("guard", _upper_blend()); t.connect_node("guard", 0, "carry"); t.connect_node("guard", 1, "guard_a")
	var prev := "guard"
	for s in ["A", "B"]:
		a.call("clip" + s, "Idle")
		t.add_node("seek" + s, AnimationNodeTimeSeek.new()); t.connect_node("seek" + s, 0, "clip" + s)
		t.add_node("ts" + s, AnimationNodeTimeScale.new()); t.connect_node("ts" + s, 0, "seek" + s)
		t.add_node("mix" + s, AnimationNodeBlend2.new()); t.connect_node("mix" + s, 0, prev); t.connect_node("mix" + s, 1, "ts" + s)
		prev = "mix" + s
	t.connect_node("output", 0, prev)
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

func _upper_blend() -> AnimationNodeBlend2:
	var b := AnimationNodeBlend2.new()
	b.filter_enabled = true
	var base := ""
	for an in player.get_animation_list():
		base = String(player.get_animation(an).track_get_path(0)).split(":")[0]
		break
	var names := UPPER.duplicate()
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
## a: {clip, from, to, spd, blend, out, hits:[[t0,t1,dmg,kind]], cancel, free, iframe:[a,b], hold, name}
func play(a: Dictionary, target: Fighter = null) -> void:
	act = a
	act_t = a.get("from", 0.0)
	act_age = 0.0
	act_target = target
	act_hit = {}
	face_to = null
	warp_vel = Vector3.ZERO
	weapon.trail_on = false
	var n := 1 - _slot
	if _w[_slot] < .15 and _w[n] > .5:   # reuse the quieter slot
		n = _slot
	var s := "AB"[n]
	(_anim.get_node("clip" + s) as AnimationNodeAnimation).animation = a.clip
	tree.set("parameters/seek%s/seek_request" % s, act_t)
	tree.set("parameters/ts%s/scale" % s, a.get("spd", 1.0))
	var bl: float = maxf(a.get("blend", .1), .01)
	if n == 1:
		_w[1] = 0.0; _wgoal[1] = 1.0; _wrate[1] = 1.0 / bl
		_wrate[0] = 0.0  # keep the outgoing clip underneath until we fully cover it
	else:
		# B is on top and fades away to reveal A
		_wgoal[0] = 1.0; _wrate[0] = 1000.0 if _w[1] > .5 else 1.0 / bl
		_wgoal[1] = 0.0; _wrate[1] = 1.0 / bl
	_slot = n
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
	var need: float = d - a.get("dist", 1.25)
	var tm: float = maxf((th - act_t) / a.get("spd", 1.0), .05)
	warp_vel = to / d * (clampf(need - r, -r - .6, a.get("warp", 2.6)) / tm)
	warp_vel = warp_vel.limit_length(15.0)

func stop_act(out := .2) -> void:
	act = {}
	weapon.trail_on = false
	for i in 2:
		_wgoal[i] = 0.0; _wrate[i] = 1.0 / maxf(out, .01)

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
	mat.set_shader_parameter("flash", flash)
	think(dt)
	_run_action(dt)
	_integrate(dt)
	_animate(dt)

func think(_dt: float) -> void:
	pass

func on_act_end(_a: Dictionary) -> void:
	stop_act(_a.get("out", .22))

func _run_action(dt: float) -> void:
	if act.is_empty(): return
	var a := act
	var t0 := act_t
	act_age += dt
	act_t = minf(act_t + dt * a.get("spd", 1.0), a.to)
	if a.has("hold") and act_t > a.hold:   # frozen pose until released (plunge, knock-down)
		act_t = a.hold
		tree.set("parameters/ts%s/scale" % "AB"[_slot], 0.0)
	var d: Vector3 = (root_at(a.clip, act_t) - root_at(a.clip, t0)) * a.get("root", 1.0)
	position += Basis(Vector3.UP, yaw) * d
	if warp_vel != Vector3.ZERO:
		if a.has("hits") and act_t < a.hits[0][0] + .04: position += warp_vel * dt
		else: warp_vel = Vector3.ZERO
	if face_to != null:
		yaw = lerp_angle(yaw, face_to, 1.0 - exp(-18.0 * dt))
	if a.has("hits"):
		var on := false
		for i in a.hits.size():
			var h: Array = a.hits[i]
			if act_t >= h[0] - .06 and act_t <= h[1] + .03: on = true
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
	pass

func planar_speed() -> float:
	return Vector2(vel.x, vel.z).length()

func _animate(dt: float) -> void:
	var sp := planar_speed()
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var loc := vel.rotated(Vector3.UP, -yaw)
	var ang := atan2(loc.x, loc.z) if sp > .15 else 0.0
	var rev := 1.0
	if absf(ang) > deg_to_rad(100):        # back-pedal: play the cycle in reverse with legs turned
		ang = wrapf(ang + PI, -PI, PI); rev = -1.0
	fx.warp = ang if act.is_empty() else 0.0
	fx.local_vel = (vel + push).rotated(Vector3.UP, -yaw)
	fx.step = dt
	var s := sp / gait
	var stride: float
	if s < 5.05: stride = lerpf(1.225, 4.71, clampf((s - .92) / 4.13, 0, 1))
	else: stride = lerpf(4.71, 5.18, clampf((s - 5.05) / 2.72, 0, 1))
	var freq := s / stride
	tree.set("parameters/move/blend_position", s)
	tree.set("parameters/move_ts/scale", freq * rev)
	tree.set("parameters/loco/blend_amount", smoothstep(.05, .75, s))
	tree.set("parameters/idle/blend_amount", combat)
	tree.set("parameters/carry/blend_amount", combat * (1.0 - smoothstep(2.4, 4.2, s)) * smoothstep(.05, .75, s) * .85)
	guard = move_toward(guard, 1.0 if guarding else 0.0, dt * 9.0)
	tree.set("parameters/guard/blend_amount", smoothstep(0, 1, guard))
	for i in 2:
		_w[i] = move_toward(_w[i], _wgoal[i], _wrate[i] * dt)
	if _w[1] >= 1.0 and _slot == 1:
		_w[0] = 0.0; _wgoal[0] = 0.0
	tree.set("parameters/mixA/blend_amount", smoothstep(0, 1, _w[0]))
	tree.set("parameters/mixB/blend_amount", smoothstep(0, 1, _w[1]))
	# lean into acceleration and turns
	var acc := (vel - _pv) / maxf(dt, .001); _pv = vel
	accel_s = accel_s.lerp(acc.rotated(Vector3.UP, -yaw).limit_length(30), 1.0 - exp(-7.0 * dt))
	var fr := 1.0 if act.is_empty() else 0.0
	fx.lean = fx.lean.lerp(Vector2(accel_s.z * .009, -accel_s.x * .012) * fr, 1.0 - exp(-10.0 * dt))
	tree.advance(dt)
	# footsteps from the phase locked cycle
	if act.is_empty() and grounded and s > .6:
		_phase = fposmod(_phase + freq * dt, 1.0)
		var foot := int(_phase * 2.0)
		if foot != _last_foot:
			_last_foot = foot
			game.footstep(position + fwd * .1, s)
var _pv := Vector3.ZERO

# ---------------------------------------------------------------- reactions
func turn_to(goal: float, rate: float, dt: float) -> void:
	yaw = lerp_angle(yaw, goal, 1.0 - exp(-rate * dt))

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
			push = away * 2.4 * power
			play({clip = ["HitChest", "HitHead"][randi() % 2], to = .32, spd = .85, blend = .05, out = .2, name = "hurt", cancel = .28})
		"heavy":
			push = away * 4.0
			yaw = yaw_to(from)
			play({clip = "Stagger", to = .95, spd = 1.05, blend = .05, out = .25, name = "stagger"})
		"knock":
			yaw = yaw_to(from)
			push = away * 2.0
			play({clip = "Knockback", from = .03, to = .82, spd = 1.05, blend = .05, name = "knock", iframe = [.12, 9.0]})

func get_up() -> void:
	play({clip = "GetUp", from = .1, to = 1.45, spd = 1.45, blend = .12, name = "getup", iframe = [0.0, .9], cancel = 1.0, out = .25})

func on_vaulted(_by: Fighter) -> void:
	pass

func defend(_by: Fighter, _h: Array) -> String:
	return "hit"
