class_name Game extends Node3D
## Director: waves, hit resolution, camera, time control, audio and effects.
const ARENA := 10.4
var prince: Prince
var raiders: Array[Raider] = []
var tokens: Array = []
var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := .28
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var cam_dist := 4.6
var cam_idle := 9.0
var trauma := 0.0
var slow := 1.0
var slow_t := 0.0
var sands_t := 0.0
var sands_k := 0.0
var block_held := false
var wave := 0
var wave_t := 1.2
var kills := 0
var hits := 0
var hits_t := 0.0
var over := false
var over_t := 0.0
var hud: Hud
var env: Environment
var demo := false
var stats := {parry = 0, dodge = 0, block = 0, taken = 0, dealt = 0, vault = 0}
var _snd := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _vi := 0
var _pools := {}
var _t := 0.0

## Crisp first: 1080 lines of 3D, the HUD is always native. Phones that cannot hold 50 fps step down by themselves.
const LINES := [1080.0, 960.0, 864.0, 720.0]
var _q := 0
var _slow := 0.0
func _quality(q: int) -> void:
	_q = q; _slow = 0.0
	get_viewport().scaling_3d_scale = clampf(LINES[q] / minf(get_window().size.x, get_window().size.y), .4, 1.0)

func _watch_fps(dt: float) -> void:
	if _t < 4.0 or dt > .25: return                    # loading, or back from the background
	_slow = clampf(_slow + (dt if dt > 1.0 / 50.0 else -dt), 0.0, 3.0)
	if _slow >= 2.5 and _q < LINES.size() - 1: _quality(_q + 1)

func _ready() -> void:
	randomize()
	if OS.has_feature("mobile"): _quality(0)
	demo = "demo" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="): seed(int(a.substr(5)))
	var ar := Arena.new(); add_child(ar); env = ar.env
	for f in ["swing0", "swing1", "swing2", "hit0", "hit1", "hit2", "clang0", "clang1", "clang2", "parry", "step0", "step1", "step2", "slam", "roll", "slowmo", "sand", "wave", "grunt0", "grunt1"]:
		_snd[f] = load("res://audio/%s.wav" % f)
	for i in 14:
		var v := AudioStreamPlayer3D.new(); v.unit_size = 9.0; v.max_db = 3.0; add_child(v); _voices.append(v)
	var mu := AudioStreamPlayer.new(); var ms: AudioStreamWAV = load("res://audio/music.wav")
	ms.loop_mode = AudioStreamWAV.LOOP_FORWARD; ms.loop_end = int(ms.get_length() * ms.mix_rate); mu.stream = ms; mu.volume_db = -11; add_child(mu); mu.play()
	_build_fx()
	prince = Prince.new(); prince.game = self; prince.position = Vector3(0, 0, 4); prince.yaw = PI; add_child(prince)
	cam = Camera3D.new(); cam.fov = 48; cam.far = 260; add_child(cam)
	cam_pos = Vector3(0, 2.4, 9); cam_look = prince.position + Vector3.UP * 1.3
	var cl := CanvasLayer.new(); add_child(cl); hud = Hud.new(); hud.game = self; cl.add_child(hud)
	if "nohud" in OS.get_cmdline_user_args(): hud.visible = false
	if demo: add_child(load("res://dev/bot.gd").new())
	if "jerk" in OS.get_cmdline_user_args(): add_child(load("res://dev/jerk.gd").new())
	if "edge" in OS.get_cmdline_user_args(): add_child(load("res://dev/edge.gd").new())
	if "joints" in OS.get_cmdline_user_args(): add_child(load("res://dev/joints.gd").new())
	if "clothtest" in OS.get_cmdline_user_args(): add_child(load("res://dev/cloth_test.gd").new())
	if "gait" in OS.get_cmdline_user_args(): add_child(load("res://dev/gait.gd").new())

func opponents(f: Fighter) -> Array:
	return raiders if f == prince else [prince]

# ------------------------------------------------------------------ waves
func _spawn(n: int) -> void:
	var a0 := randf() * TAU
	for i in n:
		var r := Raider.new(); r.game = self; r.foe = prince
		var p := Vector3.ZERO
		for k in 12:
			var a := a0 + TAU * i / n + k * .6
			p = Vector3(sin(a), 0, cos(a)) * 7.6
			if p.distance_to(prince.position) > 5.0: break
		r.position = p; r.yaw = atan2(prince.position.x - p.x, prince.position.z - p.z)
		r.max_hp = 60 + wave * 6; r.hp = r.max_hp; r.skill = minf(.2 + wave * .07, .7)
		raiders.append(r); add_child(r); sand_burst(p)
	sfx("wave", prince.position, .9)

func remove_fighter(r: Raider) -> void:
	raiders.erase(r); r.queue_free()

func request_token(r: Raider) -> bool:
	if tokens.size() >= (1 if wave < 4 else 2) or over: return false
	tokens.append(r); return true
func release_token(r: Raider) -> void: tokens.erase(r)

func crowd(r: Raider) -> Vector3:
	var v := Vector3.ZERO
	for o in raiders:
		if o != r and not o.dead:
			var d := r.position - o.position; d.y = 0
			if d.length() < 2.4 and d.length() > .01: v += d.normalized() * (2.4 - d.length())
	return v

func pick_target(p: Prince, w: Vector3) -> Fighter:
	var best: Fighter = null; var bs := 1e9
	for r in raiders:
		if r.dead: continue
		var to := r.position - p.position; to.y = 0
		var d := to.length(); var s := d
		if w.length() > .2: s -= 2.6 * w.normalized().dot(to / maxf(d, .01))
		else: s -= 1.2 * Vector3(sin(p.yaw), 0, cos(p.yaw)).dot(to / maxf(d, .01))
		if r == p.target: s -= .7
		if r.act.get("name", "") == "knock": s += 1.5
		if s < bs: bs = s; best = r
	return best

func confine(f: Fighter) -> void:
	var h := Vector2(f.position.x, f.position.z)
	if h.length() > ARENA:
		h = h.normalized() * ARENA; f.position.x = h.x; f.position.z = h.y
	if f.dead or f.act.get("name", "") in ["VAULT", "SLIDE"]: return
	for o in [prince] + raiders:
		if o == f or o == null or o.dead or absf(o.position.y - f.position.y) > 1.3: continue
		var d: Vector3 = f.position - o.position; d.y = 0
		var m: float = f.radius + o.radius
		if d.length() < m and d.length() > .001: f.position += d.normalized() * minf((m - d.length()) * .5, .035)     # ease apart, never teleport

# ------------------------------------------------------------------ combat
func resolve_hit(by: Fighter, f: Fighter, h: Array) -> void:
	var at := f.position + Vector3.UP * randf_range(1.0, 1.35) + (by.position - f.position).normalized() * .28
	if f.act.get("name", "") == "knock": at.y = .35
	var side := (by.weapon.tip_pos() - at).normalized()
	match f.defend(by, h):
		"dodge":
			if f == prince and by is Raider and sands_t <= 0.0 and slow_t <= 0.0:
				stats.dodge += 1; prince.sands = minf(prince.sands + 14, 100); prince.counter_t = .9
				slowmo(.3, .5); flash_text("EVADE")
		"parry":
			stats.parry += 1
			spark(at, side, 40); ring(at, .9); sfx("parry", at, 1.0); slowmo(.18, .42); shake(.45)
			by.react("parried", f.position, 1.0); by.act_hit["x"] = 1
			if by is Raider: by.drop_token(); by.wait = 1.6
			prince.sands = minf(prince.sands + 22, 100); prince.counter_t = 1.1; flash_text("PARRY")
		"block":
			stats.block += 1
			spark(at, side, 18); sfx("clang%d" % (randi() % 3), at, 1.0); shake(.22)
			f.push = (f.position - by.position).normalized() * (4.0 if h[3] == "light" else 7.5)
			f.fx.hit((f.position - by.position).normalized().rotated(Vector3.UP, -f.yaw), 3.5)
			f.hitstop = .05; by.hitstop = .07
			if f == prince: _hurt(f, by, h[2] * .15, "none")
			else: by.fx.hit(Vector3.BACK * -1.0, 4.0)
		"hit":
			var dmg: float = h[2]
			var back: bool = absf(angle_difference(f.yaw, atan2(by.position.x - f.position.x, by.position.z - f.position.z))) > 2.0
			if by == prince and back: dmg *= 1.5
			var stop: float = {"light": .065, "heavy": .1, "knock": .13}[h[3]]
			by.hitstop = stop; f.hitstop = stop
			sfx("hit%d" % (randi() % 3), at, 1.0); blood(at, (f.position - by.position).normalized() * .6 + side * -.3); spark(at, side, 6)
			shake(.28 if h[3] == "light" else .55)
			f.hit_dir = by.weapon.vel
			_hurt(f, by, dmg, h[3])
			if by == prince:
				hits += 1; hits_t = 2.2; stats.dealt += dmg; prince.sands = minf(prince.sands + 4, 100)

func _hurt(f: Fighter, by: Fighter, dmg: float, kind: String) -> void:
	f.hp -= dmg
	if f == prince: stats.taken += dmg; hits = 0; hud.hurt = 1.0
	if f is Raider: f.drop_token()
	if f.hp <= 0.0 and not f.dead:
		f.hp = 0
		if f is Raider:
			kills += 1; f.die(by.position, kind == "knock")
			if raiders.all(func(r): return r.dead): slowmo(.22, .9); shake(.5)
		else:
			f.dead = true; f.guarding = false
			f.play({clip = "Fall", from = .02, to = 1.25, spd = .8, hl = .08, name = "pdeath", hold = 1.24, plant = false}); slowmo(.25, 1.2); over = true; over_t = 0.0
	elif f is Raider and f.act.get("name", "") == "knock":
		f.flash = 1.0; f.fx.hit(Vector3.UP + Vector3.BACK, 5.0)      # already on the floor: jolt, no new reaction
	elif kind != "none" and not f.dead:
		# every third light hit breaks the raider's balance
		if f is Raider and kind == "light":
			f.hurt_n += 1
			if f.hurt_n % 3 == 0: kind = "heavy"
		f.react(kind, by.position, 1.0 if kind == "light" else 1.5)

# ------------------------------------------------------------------ time
func slowmo(s: float, t: float) -> void:
	slow = s; slow_t = t
	if s < .3: sfx("slowmo", prince.position, .7)

func use_sands() -> void:
	if prince.sands >= 35.0 and sands_t <= 0.0 and not over:
		sands_t = 4.0; sfx("slowmo", prince.position, 1.0); ring(prince.position + Vector3.UP * .1, 4.0)

func flash_text(s: String) -> void: hud.callout(s)
func shake(a: float) -> void: trauma = minf(trauma + a, 1.0)

func restart() -> void:
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()

func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, .01)
	_t += real
	slow_t -= real; hits_t -= real
	if OS.has_feature("mobile"): _watch_fps(real)
	if hits_t <= 0.0: hits = 0
	var goal := slow if slow_t > 0.0 else 1.0
	if sands_t > 0.0:
		sands_t -= real; prince.sands = maxf(prince.sands - real * 14.0, 0)
		if prince.sands <= 0.0: sands_t = 0.0
		goal = minf(goal, .28)
	else: prince.sands = minf(prince.sands + real * 1.5, 100)
	sands_k = move_toward(sands_k, 1.0 if sands_t > 0.0 else 0.0, real * 4.0)
	Engine.time_scale = lerpf(Engine.time_scale, goal, 1.0 - exp(-22.0 * real))
	prince.tscale = lerpf(1.0, .85 / maxf(Engine.time_scale, .1), sands_k) if sands_t > 0.0 and slow_t <= 0.0 else 1.0
	prince.tint("sands", sands_k)
	env.adjustment_saturation = lerpf(1.08, .45, sands_k)
	if over:
		over_t += real
	elif raiders.is_empty():
		wave_t -= real
		if wave_t <= 0.0:
			wave += 1; wave_t = 2.0
			prince.hp = minf(prince.hp + 35, prince.max_hp)
			hud.banner("WAVE %d" % wave); _spawn(mini(wave, 4))
	_camera(real)

# ------------------------------------------------------------------ camera
func look_input(d: Vector2) -> void:
	cam_yaw -= d.x; cam_pitch = clampf(cam_pitch + d.y, -.05, .95); cam_idle = 0.0

func _camera(dt: float) -> void:
	cam_idle += dt
	var p := prince.position
	var mid := p
	var t := prince.target
	var dist := 4.25
	if t:
		var to := t.position - p; to.y = 0
		var d := to.length()
		if d < 8.0:
			mid = p.lerp(t.position, .22 * clampf(1.6 - d / 8.0, 0, 1)); dist = 3.95 + d * .24 + .22 * raiders.size()
		if cam_idle > 1.2 and d > .8 and d < 9.0:
			# drift so that the enemy sits ahead of the player, slightly off axis
			var want := atan2(-to.x, -to.z)
			var diff := angle_difference(cam_yaw, want)
			if absf(diff) > .45: cam_yaw += (diff - signf(diff) * .45) * (1.0 - exp(-2.0 * dt))
	elif cam_idle > 1.2 and prince.planar_speed() > 2.0:
		cam_yaw += angle_difference(cam_yaw, atan2(-prince.vel.x, -prince.vel.z)) * (1.0 - exp(-.7 * dt))
	mid.y = maxf(p.y * .5, 0.0)
	cam_dist = lerpf(cam_dist, dist, 1.0 - exp(-3.0 * dt))
	cam_look = cam_look.lerp(mid + Vector3.UP * 1.0, 1.0 - exp(-11.0 * dt))
	var b := Basis(Vector3.UP, cam_yaw) * Basis(Vector3.RIGHT, -cam_pitch)
	var c := cam_look + b * Vector3(.25, 0, cam_dist)
	var h := Vector2(c.x, c.z)
	if h.length() > ARENA + .4: h = h.normalized() * (ARENA + .4); c.x = h.x; c.z = h.y; c.y += .25
	c.y = maxf(c.y, .5)
	cam_pos = cam_pos.lerp(c, 1.0 - exp(-14.0 * dt))
	cam.position = cam_pos
	cam.look_at(cam_look)
	trauma = maxf(trauma - dt * 1.7, 0.0)
	var s := trauma * trauma
	cam.rotation += Vector3(sin(_t * 71.0) * .03, sin(_t * 83.0 + 1.0) * .03, sin(_t * 59.0 + 2.0) * .045) * s
	var sp := prince.planar_speed()
	cam.fov = lerpf(cam.fov, 48.0 + clampf(sp - 5.0, 0, 3) * 3.0 - (7.0 if slow_t > 0.0 else 0.0) + sands_k * 6.0, 1.0 - exp(-7.0 * dt))

# ------------------------------------------------------------------ audio + fx
func sfx(n: String, at: Vector3, vol := 1.0) -> void:
	var v := _voices[_vi]; _vi = (_vi + 1) % _voices.size()
	v.stream = _snd[n]; v.position = at; v.volume_db = linear_to_db(vol); v.pitch_scale = randf_range(.93, 1.07) * lerpf(1.0, .75, sands_k); v.play()

func footstep(at: Vector3, s: float) -> void:
	sfx("step%d" % (randi() % 3), at, clampf(s * .12, .15, .8))
	if s > 4.0: dust(at, 3)

func _emitter(count: int, life: float, tex: Color, size: float, grav: float, vel: Vector2, spread: float, add: bool, streak: bool, grow := false) -> GPUParticles3D:
	var g := GPUParticles3D.new(); g.amount = count; g.lifetime = life; g.one_shot = true; g.explosiveness = .95; g.emitting = false
	g.visibility_aabb = AABB(Vector3(-5, -3, -5), Vector3(10, 9, 10))
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, 0, 1); p.spread = spread; p.initial_velocity_min = vel.x; p.initial_velocity_max = vel.y; p.gravity = Vector3(0, grav, 0)
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = .06 if not grow else .3
	p.scale_min = .5; p.scale_max = 1.3; p.damping_min = 1.0; p.damping_max = 3.0
	var c := CurveTexture.new(); var cv := Curve.new(); cv.add_point(Vector2(0, .4 if grow else 1)); cv.add_point(Vector2(1, 1 if grow else 0)); c.curve = cv; p.scale_curve = c
	var gr := Gradient.new(); gr.set_color(0, tex); gr.set_color(1, Color(tex.r, tex.g, tex.b, 0)); var gt := GradientTexture1D.new(); gt.gradient = gr; p.color_ramp = gt
	if streak: p.particle_flag_align_y = true
	g.process_material = p
	var q := QuadMesh.new(); q.size = Vector2(size * (.16 if streak else 1.0), size)
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if streak else BaseMaterial3D.BILLBOARD_PARTICLES; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if streak: m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	if add: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.albedo_color = Color(2.2, 2.2, 2.2)
	m.albedo_texture = Arena.soft_dot(); q.material = m; g.draw_pass_1 = q
	return g

func _pool(n: String, k: int, make: Callable) -> void:
	var a := []
	for i in k: var e = make.call(); add_child(e); a.append(e)
	_pools[n] = [a, 0]

func _emit(n: String, at: Vector3, dir := Vector3.UP, ratio := 1.0) -> void:
	var p: Array = _pools[n]; var g: GPUParticles3D = p[0][p[1]]; p[1] = (p[1] + 1) % p[0].size()
	g.position = at
	if dir.length() > .01:
		dir = dir.normalized(); g.basis = Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < .95 else Vector3.RIGHT)
	g.amount_ratio = clampf(ratio, .05, 1.0); g.restart()

var _rings := []
func _build_fx() -> void:
	_pool("spark", 5, func(): return _emitter(40, .45, Color(1, .72, .3), .16, -11, Vector2(3, 9), 55, true, true))
	_pool("blood", 6, func(): return _emitter(26, .55, Color(.42, .02, .015, .95), .13, -13, Vector2(1.5, 5.5), 32, false, false))
	_pool("dust", 8, func(): return _emitter(10, .8, Color(.62, .47, .32, .13), .7, .3, Vector2(.4, 1.6), 80, false, false, true))
	_pool("sand", 4, func(): 
		var g := _emitter(110, 1.9, Color(1, .74, .34, .9), .07, 1.1, Vector2(.2, 1.7), 180, true, false); g.explosiveness = .3
		(g.process_material as ParticleProcessMaterial).emission_sphere_radius = .7; return g)
	for i in 4:
		var m := MeshInstance3D.new(); var q := PlaneMesh.new(); q.size = Vector2(2, 2); m.mesh = q
		var s := ShaderMaterial.new(); s.shader = load("res://shaders/ring.gdshader"); s.set_shader_parameter("noise_tex", load("res://env/noise.png")); m.material_override = s
		m.visible = false; add_child(m); _rings.append(m)

func spark(at: Vector3, dir: Vector3, n: int) -> void: _emit("spark", at, dir + Vector3.UP * .4, n / 40.0)
func blood(at: Vector3, dir: Vector3) -> void: _emit("blood", at, dir + Vector3.UP * .25)
func dust(at: Vector3, n: int) -> void: _emit("dust", at + Vector3.UP * .12, Vector3.UP, n / 10.0)
func sand_burst(at: Vector3) -> void: _emit("sand", at + Vector3.UP * .8, Vector3.UP); sfx("sand", at, .8)
func ring(at: Vector3, size: float) -> void:
	var m: MeshInstance3D = _rings.pop_front(); _rings.push_back(m)
	m.visible = true; m.position = at; m.scale = Vector3.ONE * size; m.rotation = Vector3.ZERO
	if at.y > .5: m.look_at_from_position(at, cam.position); m.rotate_object_local(Vector3.RIGHT, PI / 2)
	var tw := create_tween(); tw.tween_method(func(v): m.material_override.set_shader_parameter("t", v), 0.0, 1.0, .5); tw.tween_callback(func(): m.visible = false)
func shockwave(at: Vector3, k: float) -> void:
	at.y = .06; ring(at, 2.6 * k); dust(at, 10); dust(at + Vector3(.6, 0, .4), 10); spark(at, Vector3.UP, 20); sfx("slam", at, 1.0); shake(.6)
