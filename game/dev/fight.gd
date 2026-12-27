extends Node
## Contact sheet of a self-played fight through the game camera; only the frames that are saved get drawn.
## godot --path game --fixed-fps 60 --resolution 1280x720 res://dev/fight.tscn -- demo nohud seed=1 out.png first step count cols
func _ready() -> void:
	var a := Array(OS.get_cmdline_user_args()); a = a.slice(a.find("nohud") + 2)
	var first := int(a[1]); var step := int(a[2]); var count := int(a[3]); var cols := int(a[4])
	add_child(load("res://main.tscn").instantiate())
	var R := Rect2i(300, 90, 680, 540); var out: Image
	# needs --fixed-fps: undrawn frames are very short
	for f in first + step * count:
		var k := f - first; var left := (step - k % step) % step if k >= 0 else -k
		RenderingServer.render_loop_enabled = left <= 1
		await get_tree().process_frame
		if k < 0 or k % step != 0: continue
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image(); im.convert(Image.FORMAT_RGB8)
		if out == null: out = Image.create(R.size.x * cols, R.size.y * ceili(float(count) / cols), false, Image.FORMAT_RGB8)
		out.blit_rect(im, R, Vector2i((k / step) % cols * R.size.x, (k / step) / cols * R.size.y))
	out.save_png(a[0]); get_tree().quit()
