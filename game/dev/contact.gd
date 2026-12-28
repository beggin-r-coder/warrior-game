extends Node
## Runs the prince straight ahead and prints, per frame, ball-of-foot height (cm) and its ground speed (m/s), left | right.
## godot --headless --path game --fixed-fps 60 res://dev/contact.tscn
func _ready() -> void:
	var g: Game = load("res://main.tscn").instantiate(); add_child(g)
	await get_tree().process_frame
	g.set_process(false); g.demo = true
	for r in g.raiders: r.queue_free()
	g.raiders.clear()
	var p := g.prince; p.position = Vector3(0, 0, 8); var last := {}; var row := {n = 0}
	p.skel.skeleton_updated.connect(func():
		if row.get("fr", -1) == Engine.get_process_frames(): return
		row.fr = Engine.get_process_frames(); row.n += 1
		var o := "%3d v=%.2f" % [row.n, p.planar_speed()]
		for sd in ["Left", "Right"]:
			var t: Vector3 = p.skel.global_transform * p.skel.get_bone_global_pose(p.skel.find_bone(sd + "ToeBase")).origin; var f: Vector3 = p.skel.global_transform * p.skel.get_bone_global_pose(p.skel.find_bone(sd + "Foot")).origin
			var q: Vector3 = last.get(sd, t); last[sd] = t
			o += " | toe %5.1f ankle %5.1f v %.2f" % [t.y * 100, f.y * 100, Vector2(t.x - q.x, t.z - q.z).length() * 60]
		if row.n > 40 and row.n < 135: print(o))
	p.stick = Vector2(0, -1)
	for i in 140: await get_tree().process_frame
	print("rest toe %.1f ankle %.1f" % [p.skel.get_bone_global_rest(p.skel.find_bone("LeftToeBase")).origin.y * 100 * p.skel.global_transform.basis.get_scale().y, p.skel.get_bone_global_rest(p.skel.find_bone("LeftFoot")).origin.y * 100 * p.skel.global_transform.basis.get_scale().y])
	get_tree().quit()
