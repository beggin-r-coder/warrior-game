class_name Hud extends Control
## Touch controls (floating stick, drag camera, action buttons) + keyboard / mouse fallback.
var game: Game
var stick_id := -1; var stick_o := Vector2.ZERO; var stick_p := Vector2.ZERO
var look_id := -1
var btn := {}            # name -> [center, radius, touch id]
var hurt := 0.0
var hp_s := 1.0
var _call := ""; var _call_t := 0.0
var _ban := ""; var _ban_t := 0.0
var _touch := false
var _font: Font
const LABEL := {"light": "ATTACK", "heavy": "HEAVY", "dodge": "DODGE", "jump": "VAULT", "block": "PARRY", "sands": "SANDS"}
const KEYS := {KEY_J: "light", KEY_K: "heavy", KEY_SPACE: "jump", KEY_SHIFT: "dodge", KEY_L: "dodge", KEY_F: "block", KEY_Q: "sands"}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_touch = DisplayServer.is_touchscreen_available() or game.demo

func callout(s: String) -> void: _call = s; _call_t = 1.0
func banner(s: String) -> void: _ban = s; _ban_t = 2.2

func _layout() -> void:
	var s := size
	var L := {"light": [Vector2(-150, -150), 78], "heavy": [Vector2(-318, -96), 56], "dodge": [Vector2(-300, -232), 52], "jump": [Vector2(-190, -318), 52], "block": [Vector2(-62, -300), 52], "sands": [Vector2(-70, -432), 40]}
	for k in L:
		if not btn.has(k): btn[k] = [Vector2.ZERO, 0.0, -1]
		btn[k][0] = s + L[k][0]; btn[k][1] = float(L[k][1])

func _press(k: String) -> void:
	if game.over:
		if game.over_t > 1.6: game.restart()
		return
	match k:
		"sands": game.use_sands()
		"block": game.block_held = true; game.prince.press("block")
		_: game.prince.press(k)
	if OS.has_feature("mobile"): Input.vibrate_handheld(12)

func _release(k: String) -> void:
	if k == "block": game.block_held = false

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_touch = true
		var p: Vector2 = e.position
		if e.pressed:
			if game.over: _press("light"); return
			var best := ""; var bd := 1e9
			for k in btn:
				var d: float = p.distance_to(btn[k][0]) / btn[k][1]
				if d < 1.25 and d < bd: bd = d; best = k
			if best != "": btn[best][2] = e.index; _press(best)
			elif p.x < size.x * .45 and stick_id < 0: stick_id = e.index; stick_o = p; stick_p = p
			elif look_id < 0: look_id = e.index
		else:
			if e.index == stick_id: stick_id = -1; game.prince.stick = Vector2.ZERO
			if e.index == look_id: look_id = -1
			for k in btn:
				if btn[k][2] == e.index: btn[k][2] = -1; _release(k)
	elif e is InputEventScreenDrag:
		if e.index == stick_id:
			stick_p = e.position
			var d := stick_p - stick_o
			if d.length() > 95.0: stick_o = stick_p - d.normalized() * 95.0; d = stick_p - stick_o
			var m := clampf((d.length() - 10.0) / 75.0, 0, 1)
			game.prince.stick = d.normalized() * m
		elif e.index == look_id: game.look_input(e.relative * .0052)
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: game.look_input(e.relative * .003)
	elif e is InputEventMouseButton and not _touch:
		if e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif e.button_index == MOUSE_BUTTON_LEFT and e.pressed: _press("light")
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if e.pressed: _press("block")
			else: _release("block")
		elif e.button_index == MOUSE_BUTTON_MIDDLE and e.pressed: _press("heavy")
	elif e is InputEventKey and not e.echo:
		if KEYS.has(e.keycode):
			if e.pressed: _press(KEYS[e.keycode])
			else: _release(KEYS[e.keycode])
		if e.keycode == KEY_ESCAPE and e.pressed: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(dt: float) -> void:
	dt /= maxf(Engine.time_scale, .01)
	_layout()
	if stick_id < 0 and not game.demo:
		var v := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
		var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		game.prince.stick = v.normalized() if v != Vector2.ZERO else (pad if pad.length() > .2 else Vector2.ZERO)
	hurt = maxf(hurt - dt * 1.8, 0); _call_t -= dt; _ban_t -= dt
	hp_s = lerpf(hp_s, game.prince.hp / game.prince.max_hp, 1.0 - exp(-5.0 * dt))
	queue_redraw()

func _text(p: Vector2, s: String, sz: int, c: Color, mid := true) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	if mid: p.x -= w / 2
	draw_string(_font, p + Vector2(2, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, c.a * .6)); draw_string(_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, c)

func _bar(r: Rect2, v: float, back: float, c: Color) -> void:
	draw_rect(r.grow(3), Color(.05, .03, .02, .65)); draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(back, 0, 1), r.size.y)), Color(1, .85, .6, .7)); draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(v, 0, 1), r.size.y)), c)
	draw_rect(r.grow(3), Color(.8, .6, .28, .8), false, 1.5)

func _draw() -> void:
	var p := game.prince; var s := size; var gold := Color(1, .82, .48)
	if game.sands_k > 0.0: _vig(Color(.15, .45, .8), game.sands_k * .3)
	if hurt > 0.0 or p.hp < p.max_hp * .25: _vig(Color(.7, .03, .02), maxf(hurt, .45 if p.hp < p.max_hp * .25 else 0.0) * .5)
	_bar(Rect2(56, 40, 330, 15), p.hp / p.max_hp, hp_s, Color(.78, .13, .09)); _bar(Rect2(56, 66, 230, 8), p.sands / 100.0, 0, Color(1, .74, .28) if p.sands >= 35 else Color(.55, .42, .25))
	_text(Vector2(s.x / 2, 50), "WAVE %d    ·    %d SLAIN" % [maxi(game.wave, 1), game.kills], 20, Color(1, .9, .7, .8))
	for r in game.raiders:
		if r.dead or r.intro > .3: continue
		var w: Vector3 = r.position + Vector3.UP * 2.15
		if game.cam.is_position_behind(w): continue
		var q := game.cam.unproject_position(w)
		if r.hp < r.max_hp or r == p.target: _bar(Rect2(q.x - 34, q.y, 68, 5), r.hp / r.max_hp, 0, Color(.85, .2, .1))
		if r == p.target: draw_colored_polygon([q + Vector2(-7, -16), q + Vector2(7, -16), q + Vector2(0, -7)], gold)
	if game.hits > 1: _text(Vector2(s.x - 170, 90), str(game.hits), 54, gold); _text(Vector2(s.x - 170, 116), "HITS", 18, Color(1, .9, .7, .8))
	if _call_t > 0.0: _text(Vector2(s.x / 2, s.y * .27), _call, int(38 + _call_t * 10), Color(1, .9, .65, clampf(_call_t * 2, 0, 1)))
	if _ban_t > 0.0: _text(Vector2(s.x / 2, s.y * .4), _ban, 64, Color(1, .84, .5, clampf(minf(_ban_t, (2.2 - _ban_t) * 4), 0, 1)))
	if game.over:
		draw_rect(Rect2(Vector2.ZERO, s), Color(.05, .02, .01, clampf(game.over_t * .5 - .3, 0, .6)))
		if game.over_t > 1.0: _text(s / 2, "THAT IS NOT HOW IT HAPPENED", 44, gold); _text(s / 2 + Vector2(0, 48), "tap to rewind the sands", 22, Color(1, .9, .7, .6 + .3 * sin(game.over_t * 4))); _text(Vector2(s.x / 2, s.y - 20), "Motion capture: mocap.cs.cmu.edu (NSF EIA-0196217) · ACCAD, Ohio State University (CC BY 3.0) · 100STYLE, Ian Mason (CC BY 4.0) · modified", 13, Color(1, .9, .7, .55))
		return
	if not _touch:
		_text(Vector2(s.x / 2, s.y - 22), "WASD move   LMB/J attack   K heavy   RMB/F parry   SHIFT dodge   SPACE vault   Q sands", 16, Color(1, .9, .7, .5)); return
	var o := stick_o if stick_id >= 0 else Vector2(190, s.y - 180)
	var kn := stick_p if stick_id >= 0 else o + p.stick * 70.0
	draw_circle(o, 95, Color(0, 0, 0, .18)); draw_arc(o, 95, 0, TAU, 48, Color(1, .85, .55, .4), 2.5, true); draw_circle(kn, 40, Color(1, .85, .55, .38))
	for k in btn:
		var b: Array = btn[k]; var on: bool = b[2] >= 0 or (game.demo and p.buffer == k) or (k == "block" and game.block_held)
		var c := gold if k != "sands" or p.sands >= 35 else Color(.6, .55, .45)
		draw_circle(b[0], b[1], Color(1, .7, .3, .45) if on else Color(.06, .03, .02, .38)); draw_arc(b[0], b[1], 0, TAU, 48, Color(c.r, c.g, c.b, .75), 2.5, true)
		_icon(k, b[0] - Vector2(0, 7), b[1] * .42, Color(1, .93, .8, .95)); _text(b[0] + Vector2(0, b[1] * .72), LABEL[k], 12 if b[1] < 60 else 15, Color(1, .9, .7, .8))

func _icon(k: String, c: Vector2, r: float, col: Color) -> void:
	match k:
		"light": draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, 5, true); draw_line(c + Vector2(-r * .75, r * .15), c + Vector2(-r * .15, r * .75), col, 5, true)
		"heavy":
			for a in [-.5, .5]: draw_arc(c + Vector2(0, r * .4), r * (1.1 + a * .5), PI * 1.1, PI * 1.9, 18, col, 5 if a > 0 else 3, true)
		"dodge": draw_arc(c, r * .8, -PI * .1, PI * 1.45, 24, col, 4, true); draw_colored_polygon([c + Vector2(r * .35, -r * .5), c + Vector2(r * 1.2, -r * .4), c + Vector2(r * .8, r * .2)], col)
		"jump": draw_arc(c + Vector2(0, r * .5), r, PI, TAU, 24, col, 4, true); draw_colored_polygon([c + Vector2(r * .65, r * .4), c + Vector2(r * 1.35, r * .4), c + Vector2(r, r)], col)
		"block": draw_polyline([c + Vector2(-r * .8, -r * .7), c + Vector2(0, -r), c + Vector2(r * .8, -r * .7), c + Vector2(r * .6, r * .3), c + Vector2(0, r), c + Vector2(-r * .6, r * .3), c + Vector2(-r * .8, -r * .7)], col, 4, true)
		"sands": draw_colored_polygon([c + Vector2(-r, -r), c + Vector2(r, -r), c], col); draw_colored_polygon([c + Vector2(-r, r), c, c + Vector2(r, r)], col)

func _vig(c: Color, a: float) -> void:
	var s := size; var o := Color(c.r, c.g, c.b, a); var z := Color(c.r, c.g, c.b, 0); var e := minf(s.x, s.y) * .4
	draw_polygon([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x - e, e), Vector2(e, e)], [o, o, z, z]); draw_polygon([Vector2(0, s.y), Vector2(s.x, s.y), Vector2(s.x - e, s.y - e), Vector2(e, s.y - e)], [o, o, z, z])
	draw_polygon([Vector2.ZERO, Vector2(e, e), Vector2(e, s.y - e), Vector2(0, s.y)], [o, z, z, o]); draw_polygon([Vector2(s.x, 0), Vector2(s.x - e, e), Vector2(s.x - e, s.y - e), Vector2(s.x, s.y)], [o, z, z, o])
