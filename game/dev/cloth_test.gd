extends Node
## `-- demo clothtest seed=N` (or `-- clothtest` without the bot, standing still): stretch, leg penetration and idle shiver of the skirt while the bot fights, plus its cost per frame.
var g: Game; var st: Array[float] = []; var pen: Array[float] = []; var bad := 0; var fr := 0; var idle: Array[float] = []; var where := {}; var a1 := PackedVector3Array(); var a2 := PackedVector3Array()
func _ready() -> void:
	g = get_parent()
	if not g.demo: g.set_process(false)
	g.prince.skel.skeleton_updated.connect(_on)
var last := -1
func _on() -> void:
	if last == Engine.get_process_frames(): return
	last = Engine.get_process_frames(); fr += 1
	var p := g.prince; var c := p.cloth; var ms := 0.0; var mp := 0.0; var J := []
	for b in c._j: J.append((p.skel.global_transform * p.skel.get_bone_global_pose(b)).origin)
	var hi: Transform3D = (p.skel.global_transform * p.skel.get_bone_global_pose(c._hips)).affine_inverse(); var q0 := hi * c._x; var jit := 0.0
	for i in c._x.size():
		if a2.size(): jit = maxf(jit, (q0[i] - a1[i] * 2.0 + a2[i]).length() * 1000.0)
		if not c._x[i].is_finite(): bad += 1
		if i % c.rows == 0: continue
		ms = maxf(ms, c._x[i].distance_to(c._x[i - 1]) / c._down[i])
		for s in [0, 3]:
			var q := Geometry3D.get_closest_point_to_segment(c._x[i], J[s], J[s + 1]); mp = maxf(mp, c.legs.y * c._fit[i * 4 + (0 if s == 0 else 2)] - c._x[i].distance_to(q))
	a2 = a1 if a1.size() else q0; a1 = q0
	st.append(ms); pen.append(mp)
	if ms > 1.35 or mp > .05: where[p.act.get("name", "-")] = where.get(p.act.get("name", "-"), 0) + 1
	if p.act.is_empty() and p.planar_speed() < .05 and fr > 120: idle.append(jit)
	if fr == int(3000):
		var xf := p.skel.global_transform; var t := Time.get_ticks_usec(); var P := PackedVector3Array(J)
		for k in 300: c.step = 1 / 60.0; c._process_modification()
		var us := (Time.get_ticks_usec() - t) / 300.0
		for a in [st, pen, idle]: a.sort()
		print("CLOTH bad=%d stretch p50=%.2f p99=%.2f max=%.2f | leg penetration p50=%.3f p99=%.3f max=%.3f m | idle shiver p50=%.3f mm n=%d | %.0f us per frame | worst in %s" % [bad, st[1500], st[2970], st[-1], pen[1500], pen[2970], pen[-1], idle[idle.size() / 2] if idle.size() else -1.0, idle.size(), us, where])
		get_tree().quit()
