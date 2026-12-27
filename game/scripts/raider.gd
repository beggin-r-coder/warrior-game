class_name Raider extends Fighter
## Enemy brain: circles the player, asks the director for an attack token, telegraphs, strikes.

const ATK := {
	"SLASH": {clip = "AtkA", to = .43, spd = .82, blend = .16, hits = [[.17, .33, 10, "light"]], rec = "AtkARec", range = 2.7},
	"SLASH2": {clip = "AtkB", to = .53, spd = .9, blend = .08, hits = [[.18, .33, 12, "light"]], rec = "AtkBRec", range = 2.7},
	"CHOP": {clip = "Thrust", to = 1.25, spd = .82, blend = .18, hits = [[.36, .5, 13, "light"], [.76, .9, 13, "light"]], range = 3.0},
	"LUNGE": {clip = "Dash", to = 1.45, spd = .85, blend = .15, hits = [[.25, .42, 18, "knock"]], range = 5.5, reach = 7.0, warp = 4.0, heavy = true},
	"SPIN": {clip = "AtkC", to = 1.8, spd = .85, blend = .15, hits = [[.08, .25, 7, "light"], [.55, .75, 18, "knock"]], range = 3.2, heavy = true},
}
var foe: Fighter
var token := false
var think_t := 0.0
var strafe := 1.0
var ring := 3.4
var wait := 1.2
var down_t := 0.0
var guard_t := 0.0
var hurt_n := 0
var intro := 1.0
var dis := 0.0
var skill := .3

func _init() -> void:
	model = "raider"; weapon_scene = "res://weapons/raider_weapon.tscn"; gait = 1.067; max_hp = 70.0; hp = 70.0

func _ready() -> void:
	super()
	combat = 1.0
	mat.set_shader_parameter("dissolve", 1.0)
	play({clip = "Taunt", to = 1.3, spd = 1.0, blend = .01, out = .35, name = "intro", iframe = [0.0, .7]})
	strafe = [-1.0, 1.0][randi() % 2]; wait = randf_range(.3, 1.4); ring = randf_range(2.9, 4.3)

func on_vaulted(by: Fighter) -> void:
	var p := yaw_to(by.position)
	play({clip = "Stagger", from = .02, to = 1.0, spd = .8, blend = .12, out = .25, name = "stagger"})
	yaw = p; drop_token()

func drop_token() -> void:
	if token: token = false; game.release_token(self)

func think(dt: float) -> void:
	intro = move_toward(intro, 0.0, dt * 1.1)
	if dead:
		vel = Vector3.ZERO
		if act_t > 1.0 or act.get("name", "") != "death": dis += dt * .55
		mat.set_shader_parameter("dissolve", clampf(dis, 0, 1))
		if dis > .05 and not act_hit.has("sand"):
			act_hit["sand"] = true; game.sand_burst(position - Vector3(sin(yaw), 0, cos(yaw)) * .5)
		if dis > 1.05: game.remove_fighter(self)
		return
	mat.set_shader_parameter("dissolve", intro)
	var to := foe.position - position; to.y = 0
	var d := to.length()
	var dir := to / maxf(d, .01)
	guard_t -= dt
	var nm: String = act.get("name", "")
	if busy():
		vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-12.0 * dt))
		if nm == "knock" and act_t >= .81:
			down_t += dt
			if down_t > .55: down_t = 0.0; get_up()
		elif act.has("hits") and act_t < act.hits[0][0] - .06 and face_to != null:
			face_to = yaw_to(foe.position)     # track until the blade commits
		return
	guarding = guard_t > 0.0
	think_t -= dt; wait -= dt
	if think_t <= 0.0:
		think_t = randf_range(.5, 1.3)
		if randf() < .4: strafe = -strafe
		ring = randf_range(2.8, 4.4)
	if foe.dead:
		drop_token(); vel = vel.lerp(Vector3.ZERO, dt * 5.0); return
	# react to the player's swing
	if foe.act.has("hits") and d < 2.8 and foe.act_t < foe.act.hits[0][0] and guard_t <= -.5 and randf() < skill * dt * 9.0:
		guard_t = .75
	if not token and wait <= 0.0 and guard_t <= 0.0:
		token = game.request_token(self)
		if not token: wait = .3
	var want := Vector3.ZERO
	if token:
		var pick := _choose(d)
		if pick != "":
			_attack(pick); return
		want = dir * (5.0 if d > 5.0 else 3.0)
	else:
		var side := dir.cross(Vector3.UP) * strafe
		want = side * 1.35 + dir * clampf((d - ring) * 1.6, -1.9, 3.8 if d > 6.0 else 1.8)
		want += game.crowd(self) * 2.0
	if guarding: want *= .4
	vel = vel.lerp(want, 1.0 - exp(-6.0 * dt))
	turn_to(yaw_to(foe.position), 8.0, dt)

func _choose(d: float) -> String:
	if d < 3.0: return ["SLASH", "SLASH", "CHOP", "SPIN"][randi() % 4]
	if d > 3.8 and d < 5.4 and randf() < .04: return "LUNGE"
	return ""

func _attack(n: String) -> void:
	var a: Dictionary = ATK[n].duplicate(); a.name = n
	play(a, foe)
	weapon.glow = 1.0 if a.has("heavy") else .55
	if a.has("heavy"): game.spark(weapon.tip_pos(), Vector3.UP, 5)
	if randf() < .5: game.sfx("grunt%d" % (randi() % 2), position, .8)

func on_act_end(a: Dictionary) -> void:
	match a.get("name", ""):
		"knock": act_t = a.to; return
		"death": act_t = a.to; return
	if a.get("name", "") == "SLASH" and position.distance_to(foe.position) < 3.0 and randf() < .55 and not foe.dead:
		_attack("SLASH2"); return
	if a.has("rec"):
		drop_token(); wait = randf_range(1.0, 2.4)
		play({clip = a.rec, to = .95, spd = .95, blend = .08, out = .3, name = "rec"}); return
	if a.has("hits"): drop_token(); wait = randf_range(1.2, 2.6)
	stop_act(a.get("out", .3))

func defend(by: Fighter, h: Array) -> String:
	if not dead and act.get("name", "") == "knock" and act_t > .45: return "hit"   # can be struck while down
	if invulnerable(): return "dodge"
	if guarding and h[3] == "light" and absf(angle_difference(yaw, yaw_to(by.position))) < 1.2: return "block"
	return "hit"

func die(from: Vector3, knock: bool) -> void:
	dead = true; drop_token(); weapon.trail_on = false; guarding = false
	yaw = yaw_to(from)
	if knock:
		react("knock", from, 1.0); act.name = "kdeath"; push *= 1.8
		act.erase("iframe")
	else:
		push = (position - from).normalized() * 2.0
		play({clip = "Death", from = .5, to = 2.35, spd = 1.15, blend = .1, name = "death"})
