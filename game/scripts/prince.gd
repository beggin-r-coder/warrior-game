class_name Prince extends Fighter
## Player controller. All moves are data driven, see MOVES.

const MOVES := {
	"L1": {clip = "AtkA", to = .43, spd = 1.2, blend = .07, hits = [[.17, .33, 10, "light"]], cancel = .34, rec = "AtkARec"},
	"L2": {clip = "AtkB", to = .53, spd = 1.2, blend = .05, hits = [[.18, .33, 11, "light"]], cancel = .42, rec = "AtkBRec"},
	"L3": {clip = "AtkC", to = 1.75, spd = 1.2, blend = .06, hits = [[.08, .25, 6, "light"], [.55, .75, 20, "knock"]], cancel = 1.0, free = 1.15, out = .3},
	"H1": {clip = "Heavy", from = .1, to = .8, spd = 1.15, blend = .09, hits = [[.33, .56, 16, "light"]], cancel = .64, out = .3},
	"H2": {clip = "Heavy", from = .78, to = 1.52, spd = 1.15, blend = .06, hits = [[1.04, 1.27, 17, "light"]], cancel = 1.33, out = .3},
	"H3": {clip = "Heavy", from = 1.5, to = 2.2, spd = 1.15, blend = .06, hits = [[1.66, 1.96, 20, "heavy"]], cancel = 2.05, out = .3},
	"H4": {clip = "Heavy", from = 2.15, to = 3.5, spd = 1.15, blend = .06, hits = [[2.46, 2.7, 30, "knock"]], slam = 2.62, cancel = 2.95, free = 3.0, out = .35},
	"DASH": {clip = "Dash", from = .06, to = 1.4, spd = 1.15, blend = .08, hits = [[.25, .42, 20, "knock"]], cancel = .55, free = .75, out = .35, reach = 7.0, warp = 4.0},
	"COUNTER": {clip = "Heavy", from = 1.52, to = 2.2, spd = 1.35, blend = .05, hits = [[1.66, 1.96, 38, "knock"]], cancel = 2.05, out = .3, reach = 6.0, warp = 4.0},
	"ROLL": {clip = "Roll", from = .08, to = 1.3, spd = 1.45, blend = .06, iframe = [.08, .85], cancel = .95, free = 1.05, out = .22},
	"SLIDE": {clip = "SlideStart", from = .05, to = .74, spd = 1.15, blend = .08, iframe = [.1, .7], hits = [[.25, .7, 8, "knock", 1.25]], reach = 0.0, name = "SLIDE"},
	"SLIDEX": {clip = "SlideExit", to = .48, spd = 1.15, blend = .06, cancel = .2, free = .3, out = .2},
	"PLUNGE": {clip = "Thrust", from = .22, to = 1.3, spd = 1.3, blend = .08, hold = .36, hits = [[.37, .5, 26, "knock", 2.5]], reach = 0.0, cancel = .62, free = .75, out = .3},
	"VAULT": {clip = "Roll", from = .1, to = 1.02, spd = 1.25, blend = .07, root = 0.0, iframe = [0.0, 9.0], cancel = .98, out = .2},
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
	if nm == "knock" and act_t >= .81:
		down_t += dt
		if down_t > .3 or buffer != "":
			down_t = 0.0
			get_up()
		return
	if nm == "VAULT":
		var u := clampf((act_t - .1) / .92, 0, 1)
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
			stop_act(.1); guarding = true
		elif grounded and buffer == "dodge" and early: _start(w, m)
		elif can_cancel() and buffer != "" and grounded: _start(w, m)
		elif m > .3 and act_t >= act.get("free", 1e9): stop_act(act.get("out", .2))
		return
	guarding = game.block_held and grounded
	if buffer != "" and _start(w, m): return
	if not grounded:
		vel = vel.lerp(w * 5.0, 1.0 - exp(-2.0 * dt))
		if m > .2: turn_to(atan2(w.x, w.z), 5.0, dt)
		return
	# locomotion
	var goal := 0.0
	if guarding: goal = 1.7 * m
	elif m > .1: goal = lerpf(1.2, 5.2, clampf((m - .15) / .65, 0, 1))
	run_t = run_t + dt if m > .9 and not guarding else 0.0
	if run_t > .8: goal = 7.7
	var cur := vel.length()
	var dir := w / m if m > .05 else (vel / cur if cur > .1 else Vector3.ZERO)
	var steady := 1.0 - exp(-(9.0 if goal > cur else 11.0) * dt)
	vel = vel.lerp(dir * goal, steady)
	var lock: bool = target != null and position.distance_to(target.position) < 6.0 and (guarding or m < .62)
	if lock: turn_to(yaw_to(target.position), 11.0, dt)
	elif m > .1: turn_to(atan2(w.x, w.z), 13.0, dt)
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
			if run_t > .8 and vel.length() > 6.0: _do("SLIDE"); game.sfx("roll", position, 1.0); return true
			if m > .2: yaw = wy
			elif target: yaw = yaw_to(target.position) + PI   # neutral dodge leaps away from danger
			run_t = 0.0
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
			play({clip = "JumpStart", from = .06, to = .95, spd = 1.1, blend = .06, cancel = 0.0, name = "JUMP"})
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
	if a.has("rec"):
		play({clip = a.rec, to = .8, spd = 1.1, blend = .07, cancel = .02, free = .12, out = .28, name = "rec"})
		return
	match a.get("name", ""):
		"knock": act_t = a.to; return
		"SLIDE": _do("SLIDEX"); return
		"JUMP":
			if not grounded: act_t = a.to - .001; return
		"VAULT":
			position = vault_to; position.y = 0
			yaw = yaw_to(vault_from)
			stop_act(.18); game.dust(position, 8)
			counter_t = .9
			return
	stop_act(a.get("out", .22))

func on_land() -> void:
	game.dust(position, 8)
	if act.get("name", "") == "PLUNGE":
		act.erase("hold"); act = act.duplicate(); act_t = .37
		tree.set("parameters/ts%s/scale" % "AB"[_slot], 1.3)
		game.shockwave(position + Vector3(sin(yaw), 0, cos(yaw)) * .9, 1.2)
	elif not dead:
		if vel.length() > 2.0: stop_act(.16)
		else: play({clip = "JumpLand", from = .1, to = .9, spd = 1.5, blend = .05, cancel = .12, free = .2, out = .2, name = "land"})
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
	play({clip = "JumpStart", from = .06, to = .95, spd = 1.1, blend = .06, cancel = 0.0, name = "JUMP"})
	await get_tree().create_timer(.3).timeout
	if not grounded: _do("PLUNGE"); vy = -2.0
