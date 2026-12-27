extends Node
# headless check of real multi-touch events: stick + attack at once, block hold, camera drag
func ev(i, p, down): var e = InputEventScreenTouch.new(); e.index = i; e.position = p; e.pressed = down; Input.parse_input_event(e)
func drag(i, p, r): var e = InputEventScreenDrag.new(); e.index = i; e.position = p; e.relative = r; Input.parse_input_event(e)
func wait(n): for k in n: await get_tree().process_frame
func ck(n, ok): print("PASS " if ok else "FAIL ", n)
func _ready():
	RenderingServer.render_loop_enabled = false   # logic-only test, no screenshots (run with --fixed-fps 60)
	var g = load("res://main.tscn").instantiate(); add_child(g); await wait(20)
	print("hud ", g.hud.size, " win ", get_window().size)
	var h = g.hud; var p = g.prince; var z = p.position
	ev(0, Vector2(200, 500), true); drag(0, Vector2(200, 410), Vector2(0, -90)); await wait(30)
	ck("stick moves forward", p.stick.y < -.9 and p.position.distance_to(z) > 1.0)
	ev(1, h.btn.light[0], true); await wait(4); ck("attack while moving", p.act.get("name", "") in ["L1", "DASH"] and p.stick.y < -.9); ev(1, h.btn.light[0], false)
	ev(0, Vector2(200, 410), false); await wait(90); ck("stick releases", p.stick == Vector2.ZERO)
	ev(2, h.btn.block[0], true); await wait(8); ck("block holds", p.guarding); ev(2, h.btn.block[0], false); await wait(3); ck("block releases", not p.guarding)
	var y = g.cam_yaw; ev(3, Vector2(900, 300), true); drag(3, Vector2(1000, 300), Vector2(100, 0)); await wait(2); ck("camera drag", absf(g.cam_yaw - y) > .3); ev(3, Vector2(1000, 300), false)
	for r in g.raiders: r.process_mode = Node.PROCESS_MODE_DISABLED   # or he may knock the prince down just before the jump
	ev(4, h.btn.dodge[0], true); await wait(3); ck("dodge", p.act.get("name", "") == "ROLL"); ev(4, h.btn.dodge[0], false)
	await wait(90); ev(5, h.btn.jump[0], true); await wait(12); ck("jump", p.position.y > .4 or p.act.get("name", "") == "VAULT"); ev(5, h.btn.jump[0], false)
	await wait(90); ev(6, h.btn.sands[0], true); await wait(20); ck("sands slows world, not prince", Engine.time_scale < .5 and p.tscale > 1.5)
	get_tree().quit()
