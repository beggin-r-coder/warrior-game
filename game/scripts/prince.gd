class_name Prince extends Fighter
## Player controller. All moves are data driven, see MOVES.

const MOVES := {
	"L1": {clip = "Slash1", to = 1.3, rate = [[0, 1.15], [.13, 1.3], [.17, .8], [.31, 1.0], [.36, 1.9], [.56, 1.9], [.66, 1.2]], hl = .06, hits = [[.17, .33, 10, "light"]], cancel = .35, free = .72, out = .14},
	"L2": {clip = "Slash2", from = .02, to = 1.4, rate = [[0, 1.05], [.15, 1.1], [.18, .9], [.3, 1.0], [.36, 2.6], [.86, 2.6], [.98, 1.25]], hl = .06, hits = [[.18, .34, 11, "light"]], cancel = .4, free = .85, out = .14},
	"L3": {clip = "Slash3", to = 1.7, rate = [[0, .95], [.4, 1.1], [.55, .95], [.76, 1.0], [.82, 2.1], [1.06, 2.1], [1.16, 1.25]], hl = .055, hits = [[.08, .25, 7, "light"], [.55, .77, 20, "knock"]], cancel = .95, free = 1.2, out = .15},
	"H1": {clip = "Heavy", from = .1, to = .92, spd = 1.05, hl = .07, hits = [[.33, .56, 16, "light"]], cancel = .66, free = .85, out = .17},
	"H2": {clip = "Heavy", from = .8, to = 1.55, spd = 1.05, hl = .055, hits = [[1.04, 1.27, 17, "light"]], cancel = 1.36, free = 1.5, out = .17},
	"H3": {clip = "Heavy", from = 1.45, to = 2.25, spd = 1.05, hl = .055, hits = [[1.66, 1.96, 20, "heavy"]], cancel = 2.08, free = 2.15, out = .17},
	"H4": {clip = "Heavy", from = 2.1, to = 3.95, rate = [[2.1, 1.05], [2.66, 1.0], [2.74, 2.2], [3.14, 2.2], [3.26, 1.2]], hl = .06, hits = [[2.46, 2.7, 30, "knock"]], slam = 2.62, cancel = 3.0, free = 3.3, out = .16},
	"FINISH": {clip = "Heavy", from = 2.12, to = 3.95, rate = [[2.1, 1.05], [2.66, 1.0], [2.76, 1.7], [3.14, 2.2], [3.26, 1.2]], hl = .07, hits = [[2.46, 2.72, 30, "knock"]], slam = 2.62, cancel = 3.0, free = 3.3, out = .16, dist = 1.1, warp = 3.2},
	"DASH": {clip = "Dash", from = .06, to = 1.5, rate = [[0, 1.15], [.25, .9], [.48, 1.0], [.6, 2.3], [1.0, 2.3], [1.1, 1.25]], hl = .06, hits = [[.25, .42, 20, "knock"]], cancel = .6, free = .95, out = .15, reach = 7.0, warp = 4.0},
	"COUNTER": {clip = "Heavy", from = 1.5, to = 2.3, spd = 1.2, hl = .05, hits = [[1.66, 1.96, 38, "knock"]], cancel = 2.05, free = 2.15, out = .17, reach = 6.0, warp = 4.0},
	"ROLL": {clip = "DiveRoll", from = .04, to = 1.78, spd = 1.6, hl = .055, iframe = [.04, 1.25], cancel = 1.32, free = 1.42, out = .1, plant = false},
	"STEPL": {clip = "StepL", from = .1, to = 1.15, spd = 1.45, hl = .05, iframe = [.1, .7], cancel = .74, free = .85, out = .12, plant = false},
	"STEPR": {clip = "StepR", from = .1, to = 1.15, spd = 1.45, hl = .05, iframe = [.1, .7], cancel = .74, free = .85, out = .12, plant = false},
	"SLIDE": {clip = "SlideStart", from = .05, to = .74, spd = 1.1, hl = .07, iframe = [.1, .7], hits = [[.25, .7, 8, "knock", 1.25]], reach = 0.0, plant = false},
	"SLIDEX": {clip = "SlideExit", to = .48, spd = 1.1, hl = .06, cancel = .2, free = .3, out = .1, plant = false},
	"PLUNGE": {clip = "Stab", from = .2, to = 1.4, spd = 1.15, hl = .06, hold = .35, hits = [[.36, .5, 26, "knock", 2.5]], reach = 0.0, cancel = .7, free = .85, out = .15, plant = false},
	"VAULT": {clip = "Aerial", coast = false, from = .1, to = 1.0, spd = 1.05, hl = .06, root = 0.0, iframe = [0.0, 9.0], cancel = .98, out = .1, plant = false},
	"PIVOT": {clip = "Pivot", from = .0, to = 1.05, spd = 1.35, hl = .07, cancel = .3, out = .09, plant = false},
	"START": {clip = "Start", from = .28, to = 1.28, rate = [[.28, 1.45], [.6, 1.3], [1.28, 1.25]], hl = .075, cancel = 0.0, out = .07, plant = false, run = true},
	"LAUNCH": {clip = "Launch", from = .5, to = .98, spd = 1.25, hl = .085, cancel = 0.0, out = .07, plant = false, run = true},
	"STOP": {clip = "StopRun", from = .0, to = 1.05, spd = 1.15, hl = .08, cancel = 0.0, free = 0.0, out = .16},
	"SKID": {clip = "StopSprint", from = .12, to = 1.7, spd = 1.25, hl = .08, cancel = 0.0, free = .3, out = .16},
}

var stick := Vector2.ZERO          # screen space, y down
var run_t := 0.0
var buffer := ""
var buffer_t := 0.0
var combo := 0
var combo_t := 0.0
var target: Fighter
var parry_t := 9.0
var counter_t := 0.0
var sands := 100.0
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
var down_t := 0.0

func _init() -> void:
	model = "prince"; weapon_scene = "res://weapons/prince_weapon.tscn"; poise = .5; max_hp = 120.0; hp = 120.0

func press(a: String) -> void:
	buffer = a; buffer_t = .32
	if a == "block" : parry_t = 0.0

func wish() -> Vector3:
	var b := Basis(Vector3.UP, game.cam_yaw)
	return b * Vector3(stick.x, 0, stick.y).limit_length(1.0)

func think(dt: float) -> void:
	buffer_t -= dt; combo_t -= dt; counter_t -= dt; parry_t += dt
	if buffer_t <= 0.0: buffer = ""
	var w := wish()
	var m := w.length()
	target = game.pick_target(self, w)
	combat = move_toward(combat, 1.0 if target and position.distance_to(target.position) < 9.0 else 0.0, dt * 3.0)
	if dead: 
		vel = Vector3.ZERO
		return
	var nm: String = act.get("name", "")
	if nm == "knock" and act_t >= act.to - .001:
		down_t += dt
		if down_t > .1 or buffer != "":
			down_t = 0.0
			get_up()
		return
	if nm == "VAULT":
		var u := clampf((act_t - .18) / .68, 0, 1)
		var e := lerpf(u, smoothstep(0, 1, u), .5)
		position = vault_from.lerp(vault_to, e)
		position.y = 4.0 * 1.55 * u * (1.0 - u)
	if nm == "PLUNGE" and not grounded:
		vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-3.0 * dt))
	if act.get("run", false):                    # captured push-off: steer, and let go at any moment
		if m < .5 or game.block_held or (target and position.distance_to(target.position) < 1.6):
			vel = Vector3(sin(yaw), 0, cos(yaw)) * minf(_body_v.length(), 4.6); vel_a = Vector3.ZERO
			coast = Vector3.ZERO; stop_act(.1); _switch = false
		else:
			turn_to(atan2(w.x, w.z), 7.0, dt); vel = Vector3.ZERO
			if buffer != "": run_t = 0.0; _start(w, m)
			return
	# steer while committed
	if busy():
		if not grounded: pass
		elif nm == "SLIDE": turn_to(atan2(w.x, w.z) if m > .3 else yaw, 2.0, dt); vel = Vector3.ZERO
		else: vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * dt))
		if act.has("slam") and act_t >= act.slam and not act_hit.has("slam"):
			act_hit["slam"] = true
			game.shockwave(position + Vector3(sin(yaw), 0, cos(yaw)) * 1.2, 1.0)
		var early: bool = act.has("hits") and act_t < act.hits[0][0] - .06 and nm != "SLIDE"
		if grounded and game.block_held and nm != "stagger" and (can_cancel() or early):
			stop_act(.07); guarding = true
		elif grounded and buffer == "dodge" and early: _start(w, m)
		elif can_cancel() and buffer != "" and grounded: _start(w, m)
		elif m > .3 and act_t >= act.get("free", 1e9):
			_low = nm in ["ROLL", "SLIDEX", "land"]; stop_act(act.get("out", .11))
		return
	guarding = game.block_held and grounded
	if buffer != "" and _start(w, m): return
	if not grounded:
		vel = vel.lerp(w * 5.0, 1.0 - exp(-2.0 * dt))
		if m > .2: turn_to(atan2(w.x, w.z), 5.0, dt)
		return
	# locomotion
	var near: bool = target != null and position.distance_to(target.position) < 6.0
	var lock: bool = near and (guarding or m < .62) and vel.length() < 3.0       # shed speed before squaring up
	var goal := 0.0
	if lock: goal = lerpf(.9, 1.75, clampf((m - .15) / .45, 0, 1)) * (.85 if guarding else 1.0) if m > .1 else 0.0
	elif guarding: goal = 1.5 * m
	elif m > .1: goal = lerpf(1.1, 4.8, clampf((m - .15) / .65, 0, 1))
	run_t = run_t + dt if m > .9 and not guarding else run_t - dt * 4.0
	run_t = clampf(run_t, 0.0, 3.0)
	if run_t > .9: goal = 6.4
	var cur := vel.length()
	var dir := w / m if m > .05 else (vel / cur if cur > .1 else Vector3.ZERO)
	if not lock and not guarding and cur > 3.4:
		var facing := Vector3(sin(yaw), 0, cos(yaw))
		if m > .6 and dir.dot(facing) < -.5 and vel.dot(facing) > 3.0:      # plant and turn
			yaw_v = 0.0; vel = Vector3.ZERO; vel_a = Vector3.ZERO
			_do("PIVOT"); game.dust(position + facing * .5, 5); game.sfx("roll", position, .5)
			return
		if m < .1:                                                         # brake
			var fast := cur > 5.0
			_do("SKID" if fast else "STOP")
			if fast: vel = Vector3.ZERO; vel_a = Vector3.ZERO; game.dust(position + facing * .5, 5)
			return
	if not lock and not guarding and m > .72 and cur < 1.0 and _body_v.length() < 3.0 and act.is_empty():
		yaw = lerp_angle(yaw, atan2(w.x, w.z), .85); yaw_v = 0.0; vel = Vector3.ZERO; vel_a = Vector3.ZERO
		_do("LAUNCH" if _low else "START"); _low = false; act_target = null
		game.dust(position, 3)
		return
	move_to(dir * goal, 11.0 if goal > cur else (18.0 if guarding else 13.0), dt)
	if lock: turn_to(yaw_to(target.position), 9.0, dt)
	elif m > .1: turn_to(atan2(w.x, w.z), 9.5, dt)
	else: yaw_v = 0.0
	_low = false

func watched() -> Fighter:
	return target if is_instance_valid(target) else null
var _low := false                  # coming out of a roll or slide, close to the ground

func _start(w: Vector3, m: float) -> bool:
	var b := buffer
	if b == "block": return false
	buffer = ""
	var wy := atan2(w.x, w.z)
	if not grounded:
		if b == "light" or b == "heavy":
			_do("PLUNGE"); vy = minf(vy, 1.5) - 3.0
			return true
		return false
	match b:
		"light":
			if counter_t > 0.0 and target: _counter(); return true
			if _finish(): return true
			if run_t > .55 or (act.get("name", "") == "SLIDEX"): run_t = 0; _aim(w, m); _do("DASH"); combo = 0; return true
			if combo_t <= 0.0 or combo >= 3: combo = 0
			combo += 1; combo_t = 1.1; _aim(w, m); _do("L%d" % combo)
			return true
		"heavy":
			if counter_t > 0.0 and target: _counter(); return true
			if _finish(): return true
			if combo_t <= 0.0 or combo >= 4: combo = 0
			combo = clampi(combo + 1, 1, 4); 
			combo_t = 1.4; _aim(w, m); _do("H%d" % combo)
			return true
		"dodge":
			combo = 0
			if run_t > .8 and vel.length() > 5.0: _do("SLIDE"); game.sfx("roll", position, 1.0); return true
			run_t = 0.0
			var side := 0.0
			if target and position.distance_to(target.position) < 5.0:
				var ty := yaw_to(target.position)
				var off := angle_difference(ty, wy)
				if m <= .2: side = [-1.0, 1.0][randi() % 2]             # no direction: hop aside, stay facing the enemy
				elif m < .8 and absf(absf(off) - PI * .5) < .6: side = signf(off)
				if side != 0.0:
					yaw = ty
					_do("STEPL" if side > 0.0 else "STEPR"); game.sfx("roll", position, .7); game.dust(position, 4)
					return true
			if m > .2: yaw = wy
			_do("ROLL"); game.sfx("roll", position, 1.0); game.dust(position, 6)
			return true
		"jump":
			combo = 0
			if target:
				var to := target.position - position; to.y = 0
				var d := to.length()
				var facing := w.dot(to / maxf(d, .01)) > .35 if m > .2 else absf(angle_difference(yaw, yaw_to(target.position))) < 1.0
				if d < 3.2 and facing and target.grounded and not (target.act.get("name", "") in ["knock", "getup"]):
					_vault(to / maxf(d, .01)); return true
			grounded = false; vy = 6.6; position.y = .01
			if m > .2: vel = w * maxf(vel.length(), 4.0); yaw = wy
			play({clip = "Leap", from = .08, to = .86, rate = [[.08, 1.5], [.2, 1.0], [.86, .95]], hl = .06, root = 0.0, cancel = 0.0, name = "JUMP", plant = false})
			stop_soft = true
			game.dust(position, 5)
			return true
	return false
var stop_soft := false

## Enemy on the floor within reach: drive the blade down into them.
func _finish() -> bool:
	if target == null or target.act.get("name", "") != "knock" or target.act.has("finished") or position.distance_to(target.position) > 3.4: return false
	combo = 0; combo_t = 0.0; target.act.finished = true; _do("FINISH")
	return true

func _counter() -> void:
	counter_t = 0.0; combo = 3; combo_t = 1.2
	_do("COUNTER"); game.flash_text("COUNTER")

func _vault(dir: Vector3) -> void:
	vault_from = position
	vault_to = target.position + dir * 1.45
	if Vector2(vault_to.x, vault_to.z).length() > Game.ARENA - .8:
		vault_to = target.position + dir.rotated(Vector3.UP, 1.2) * 1.35
	yaw = atan2(dir.x, dir.z)
	vel = Vector3.ZERO
	_do("VAULT")
	target.on_vaulted(self); game.stats.vault += 1
	game.slowmo(.45, .4); game.sfx("roll", position, 1.0); game.dust(position, 8)

func _aim(w: Vector3, m: float) -> void:
	if target == null and m > .2: yaw = atan2(w.x, w.z)

func _do(n: String) -> void:
	var a: Dictionary = MOVES[n].duplicate()
	a.name = n
	guarding = false
	play(a, target)

func on_act_end(a: Dictionary) -> void:
	match a.get("name", ""):
		"knock": act_t = a.to; return
		"SLIDE": _do("SLIDEX"); return
		"START", "LAUNCH":
			vel = Vector3(sin(yaw), 0, cos(yaw)) * 4.6; vel_a = Vector3.ZERO; sync_stride()
			stop_act(a.out); _switch = false; return
		"PIVOT":                          # the capture ends facing the other way, already running
			yaw = wrapf(yaw + PI, -PI, PI); vel = Vector3(sin(yaw), 0, cos(yaw)) * 4.2; vel_a = Vector3.ZERO
			stop_act(.09); return
		"JUMP":
			if not grounded: act_t = a.to - .001; return
		"VAULT":
			position = vault_to; position.y = 0
			yaw = yaw_to(vault_from)
			stop_act(.1); game.dust(position, 8)
			counter_t = .9
			return
	stop_act(a.get("out", .11))

func on_land() -> void:
	super()
	game.dust(position, 8)
	if act.get("name", "") == "PLUNGE":
		act.erase("hold"); act = act.duplicate(); act_t = .36
		tree.set("parameters/seek/seek_request", act_t)
		game.shockwave(position + Vector3(sin(yaw), 0, cos(yaw)) * .9, 1.2)
	elif not dead and wish().length() > .6 and planar_speed() > 2.5:      # run on, the knees soak it up
		vel_a = Vector3.ZERO; sync_stride(); stop_act(.08); _switch = false
		game.sfx("step1", position, 1.0)
	elif not dead:
		play({clip = "Leap", from = .84, to = 1.14, spd = 1.1, hl = .045, root = 0.0, cancel = .86, free = .98, out = .1, name = "land"})
		game.sfx("step1", position, 1.0)

## called by Game before damage is applied; returns "hit", "block", "parry" or "dodge"
func defend(by: Fighter, _h: Array) -> String:
	if invulnerable():
		return "dodge"
	if guarding and absf(angle_difference(yaw, yaw_to(by.position))) < 1.6:
		return "parry" if parry_t < .28 else "block"
	return "hit"

func _jump_attack() -> void:
	grounded = false; vy = 6.6; position.y = .01
	vel = Vector3(sin(yaw), 0, cos(yaw)) * 2.5
	play({clip = "Leap", from = .08, to = .86, rate = [[.08, 1.5], [.2, 1.0], [.86, .95]], hl = .06, root = 0.0, cancel = 0.0, name = "JUMP", plant = false})
	await get_tree().create_timer(.3).timeout
	if not grounded: _do("PLUNGE"); vy = -2.0
