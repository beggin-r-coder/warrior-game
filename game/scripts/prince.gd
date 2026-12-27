class_name Prince extends Fighter
## Player controller. All moves are data driven, see MOVES.

const MOVES := {
	"L1": {clip = "Slash1", from = .06, to = 1.05, spd = 1.55, hl = .05, hits = [[.3, .6, 10, "light"]], cancel = .66, free = .8, out = .13},
	"L2": {clip = "Slash2", from = .2, to = 1.2, spd = 1.55, hl = .055, hits = [[.45, .78, 11, "light"]], cancel = .84, free = .98, out = .13},
	"L3": {clip = "SpinKick", from = .06, to = 1.25, spd = 1.3, hl = .055, hits = [[.42, .62, 22, "knock"]], cancel = .88, free = 1.0, out = .13},
	"H1": {clip = "Rise1", from = .16, to = 1.35, spd = 1.45, hl = .06, hits = [[.48, .86, 16, "light"]], cancel = .96, free = 1.1, out = .14},
	"H2": {clip = "Rise2", from = .08, to = 1.2, spd = 1.45, hl = .06, hits = [[.4, .74, 17, "light"]], cancel = .84, free = 1.0, out = .14},
	"H3": {clip = "SpinSlash", from = .0, to = 1.3, spd = 1.2, hl = .055, hits = [[.24, .62, 20, "heavy"]], cancel = .84, free = 1.0, out = .14},
	"H4": {clip = "Slam", from = .1, to = 1.65, spd = 1.35, hl = .06, hits = [[.54, .86, 30, "knock"]], slam = .84, cancel = 1.15, free = 1.25, out = .15},
	"DASH": {clip = "Lunge", from = .1, to = 1.4, spd = 1.2, hl = .06, hits = [[.44, .76, 20, "knock"]], cancel = .86, free = 1.0, out = .14, reach = 7.0, warp = 4.0},
	"COUNTER": {clip = "Counter", from = .02, to = 1.1, spd = 1.15, hl = .045, hits = [[.17, .42, 38, "knock"]], cancel = .7, free = .85, out = .14, reach = 6.0, warp = 4.0},
	"ROLL": {clip = "DiveRoll", from = .04, to = 1.78, spd = 1.6, hl = .055, iframe = [.04, 1.25], cancel = 1.32, free = 1.42, out = .1, plant = false},
	"STEPL": {clip = "StepL", from = .1, to = 1.15, spd = 1.45, hl = .05, iframe = [.1, .7], cancel = .74, free = .85, out = .12, plant = false},
	"STEPR": {clip = "StepR", from = .1, to = 1.15, spd = 1.45, hl = .05, iframe = [.1, .7], cancel = .74, free = .85, out = .12, plant = false},
	"SLIDE": {clip = "SlideStart", from = .05, to = .74, spd = 1.1, hl = .07, iframe = [.1, .7], hits = [[.25, .7, 8, "knock", 1.25]], reach = 0.0, plant = false},
	"SLIDEX": {clip = "SlideExit", to = .48, spd = 1.1, hl = .06, cancel = .2, free = .3, out = .1, plant = false},
	"PLUNGE": {clip = "Chop", from = .1, to = 1.5, spd = 1.3, hl = .06, hold = .5, hits = [[.51, .8, 26, "knock", 2.5]], reach = 0.0, cancel = .95, free = 1.05, out = .14, plant = false},
	"VAULT": {clip = "Aerial", coast = false, from = .1, to = 1.0, spd = 1.05, hl = .06, root = 0.0, iframe = [0.0, 9.0], cancel = .98, out = .1, plant = false},
	"PIVOT": {clip = "Pivot", from = .0, to = 1.05, spd = 1.35, hl = .07, cancel = .3, out = .09, plant = false},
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
	model = "prince"; weapon_scene = "res://weapons/prince_weapon.tscn"; max_hp = 120.0; hp = 120.0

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
		if down_t > .3 or buffer != "":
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
		elif m > .3 and act_t >= act.get("free", 1e9): stop_act(act.get("out", .11))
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
	elif m > .1: goal = lerpf(1.1, 4.4, clampf((m - .15) / .65, 0, 1))
	run_t = run_t + dt if m > .9 and not guarding else run_t - dt * 4.0
	run_t = clampf(run_t, 0.0, 3.0)
	if run_t > .9: goal = 5.9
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
	move_to(dir * goal, 11.0 if goal > cur else (18.0 if guarding else 13.0), dt)
	if lock: turn_to(yaw_to(target.position), 9.0, dt)
	elif m > .1: turn_to(atan2(w.x, w.z), 9.5, dt)
	else: yaw_v = 0.0
	fx.look = 0.0
	if target and position.distance_to(target.position) < 8.0:
		var a := angle_difference(yaw, yaw_to(target.position))
		if absf(a) < 1.9: fx.look = clampf(a, -1.0, 1.0)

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
			if run_t > .55 or (act.get("name", "") == "SLIDEX"): run_t = 0; _aim(w, m); _do("DASH"); combo = 0; return true
			if combo_t <= 0.0 or combo >= 3: combo = 0
			combo += 1; combo_t = 1.1; _aim(w, m); _do("L%d" % combo)
			return true
		"heavy":
			if counter_t > 0.0 and target: _counter(); return true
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
			play({clip = "Leap", from = .2, to = .86, spd = .85, hl = .07, root = 0.0, cancel = 0.0, name = "JUMP", plant = false})
			stop_soft = true
			game.dust(position, 5)
			return true
	return false
var stop_soft := false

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
	game.dust(position, 8)
	if act.get("name", "") == "PLUNGE":
		act.erase("hold"); act = act.duplicate(); act_t = .51
		tree.set("parameters/ts/scale", 1.3)
		game.shockwave(position + Vector3(sin(yaw), 0, cos(yaw)) * .9, 1.2)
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
	play({clip = "Leap", from = .2, to = .86, spd = .85, hl = .07, root = 0.0, cancel = 0.0, name = "JUMP", plant = false})
	await get_tree().create_timer(.3).timeout
	if not grounded: _do("PLUNGE"); vy = -2.0
