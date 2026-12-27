extends Node
## Close-up contact sheet of the real in-game prince (blends, cloth, foot placement) from several sides.
## godot --path game --fixed-fps 60 res://dev/view.tscn -- out.png "frame:command,..." "frames to shoot, comma separated" [yaws] [size] [height]
## commands: stick=x/y  press=light|heavy|dodge|jump|block  combat   (a target dummy is not spawned)
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var g: Game = load("res://main.tscn").instantiate(); add_child(g)
	await get_tree().process_frame
	g.set_process(false); g.hud.visible = false; g.demo = true
	for r in g.raiders: r.queue_free()
	g.raiders.clear()
	var p := g.prince; var cmd := {}
	for c in a[1].split(","):
		if ":" in c: cmd[int(c.split(":")[0])] = c.split(":")[1]
	var shots := Array(a[2].split(",")).map(func(x): return int(x)); var yaws := Array((a[3] if a.size() > 3 else "0,90,180").split(",")).map(func(x): return float(x))
	var size := float(a[4]) if a.size() > 4 else 2.1; var hgt := float(a[5]) if a.size() > 5 else .95
	var vps := []; var W := 420; var H := 560
	for y in yaws:
		var v := SubViewport.new(); v.size = Vector2i(W, H); v.world_3d = get_viewport().world_3d; v.msaa_3d = Viewport.MSAA_4X; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(v)
		var c := Camera3D.new(); c.fov = 24; v.add_child(c); c.current = true; vps.append([v, c, y])
	var out := Image.create(W * shots.size(), H * yaws.size(), false, Image.FORMAT_RGB8)
	var last: int = shots.max()
	get_window().size = Vector2i(64, 64)
	for f in last + 1:
		if cmd.has(f):
			var c: PackedStringArray = String(cmd[f]).split("=")
			match c[0]:
				"stick": p.stick = Vector2(float(c[1].split("/")[0]), float(c[1].split("/")[1]))
				"press": p.press(c[1])
				"react": p.react(c[1], p.position + Vector3(sin(p.yaw), 0, cos(p.yaw)), 1.0)
				"block": g.block_held = c[1] == "1"
		for v in vps:
			var k: float = p.yaw + deg_to_rad(v[2]); var m: Vector3 = p.position * Vector3(1, 1, 1) + Vector3.UP * hgt; var d := size / (2.0 * tan(deg_to_rad(12)))
			v[1].position = m + Vector3(sin(k), .12, cos(k)) * d; v[1].look_at(m)
		# needs --fixed-fps: frames that are never saved are not drawn
		RenderingServer.render_loop_enabled = shots.any(func(x): return f >= x - 2 and f <= x)
		await get_tree().process_frame
		if f in shots:
			await RenderingServer.frame_post_draw
			for i in vps.size():
				var im: Image = vps[i][0].get_texture().get_image(); im.convert(Image.FORMAT_RGB8); out.blit_rect(im, Rect2i(0, 0, W, H), Vector2i(W * shots.find(f), H * i))
	out.save_png(a[0]); get_tree().quit()
