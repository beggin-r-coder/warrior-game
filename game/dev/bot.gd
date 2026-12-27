extends Node
## Plays the game by itself (`-- demo`): used for trailer capture and as a smoke test.
var g: Game; var t := 0.0; var next := 0.0; var log_t := 0.0; var hold := 0.0; var seq := 0; var used := {}; var run := 0.0; var circle := 0.0
var plan := ["run", "L", "L", "L", "V", "L", "H", "H", "D", "L", "H", "H", "J", "run", "L", "L", "H"]
func _ready() -> void: g = get_parent()
func _exit_tree() -> void: print("USED ", used)
func _process(dt: float) -> void:
	if not (g.prince.position.is_finite()) or g.prince.position.length() > 14.0: print("ERROR bad position ", g.prince.position)
	dt /= maxf(Engine.time_scale, .01); t += dt; next -= dt; log_t -= dt; hold -= dt; run -= dt
	var p := g.prince
	if p.act.has("name"): used[p.act.name] = used.get(p.act.name, 0) + 1
	if log_t <= 0.0:
		log_t = 5.0; print("t=%.0f wave=%d kills=%d hp=%.0f act=%s stats=%s fps=%d" % [t, g.wave, g.kills, p.hp, p.act.get("name", "-"), g.stats, Engine.get_frames_per_second()])
	if g.over and g.over_t > 3.0: print("DIED wave ", g.wave, " used ", used); g.restart(); return
	if hold <= 0.0: g.block_held = false
	var b := Basis(Vector3.UP, -g.cam_yaw)
	var e := p.target
	if e == null: 
		circle += dt * .8; var d0 := b * (Vector3(sin(circle), 0, cos(circle)) * 5.0 - p.position); p.stick = Vector2(d0.x, d0.z).limit_length(.95); return
	var to := e.position - p.position; to.y = 0; var d := to.length(); var l := b * (to / maxf(d, .01))
	# defend against incoming strikes
	for r in g.raiders:
		if r.act.has("hits") and not r.dead and hold <= 0.0:
			var eta: float = (r.act.hits[0][0] - r.act_t) / Fighter.rate_at(r.act, r.act_t)
			if eta > .03 and eta < .16 and r.position.distance_to(p.position) < 3.2 and p.can_cancel():
				if randf() < .5: g.block_held = true; hold = .35; p.guarding = true; p.snap_yaw(p.yaw_to(r.position)); p.press("block"); p.stick = Vector2.ZERO
				elif randf() < .35: p.stick = Vector2(l.z, -l.x); p.press("dodge")
	if hold > 0.0: return
	if p.sands >= 99.0 and g.raiders.size() >= 3: g.use_sands()
	if run > 0.0:
		circle += dt; var q := b * (Vector3(sin(circle * 1.1), 0, cos(circle * 1.1)) * 7.0 - p.position); p.stick = Vector2(q.x, q.z).normalized()
		if run < .1: p.press("dodge" if seq % 2 else "light"); run = 0
		return
	p.stick = Vector2(l.x, l.z) * (1.0 if d > 3.0 else (.45 if d > 1.8 else 0.0))
	if next <= 0.0 and (d < 3.4) and p.can_cancel():
		var a: String = plan[seq % plan.size()]; seq += 1; next = .1
		match a:
			"L": p.press("light")
			"H": p.press("heavy")
			"V": p.stick = Vector2(l.x, l.z); p.press("jump"); next = .3
			"D": p.stick = Vector2(-l.z, l.x); p.press("dodge")
			"J": p.stick = Vector2(-l.x, -l.z); p.position += Vector3.ZERO; p.target = null; g.prince._jump_attack()
			"run": run = 1.7
