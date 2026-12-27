extends Node
## `-- gait`: drives the prince at constant velocities and reports foot slide and pops per gait.
var g: Game; var c := 0; var fr := 0; var lp := []; var lv := []; var sl: Array[float] = []; var pop: Array[float] = []; var raw := false
const T := [[0, 1.1], [0, 1.6], [0, 3.0], [0, 4.4], [0, 5.8], [90, 1.2], [90, 1.7], [-90, 1.2], [180, .9], [180, 1.4], [45, 1.3], [135, 1.3], [-60, 1.5]]
func _ready() -> void:
	g = get_parent(); raw = "raw" in OS.get_cmdline_user_args(); g.prince.set_process(false); g.set_process(false); g.prince.skel.skeleton_updated.connect(_on)
	if raw: g.prince.feet.active = false
func _process(_d: float) -> void:
	var p := g.prince; fr += 1
	if fr > 240:
		sl.sort(); pop.sort(); print("GAIT dir=%d v=%.1f  slide med=%.2f p90=%.2f | pop p95=%.2f max=%.2f  n=%d" % [T[c][0], T[c][1], sl[sl.size() / 2], sl[int(sl.size() * .9)], pop[int(pop.size() * .95)], pop[-1], sl.size()])
		sl.clear(); pop.clear(); fr = 0; c += 1
		if c >= T.size(): get_tree().quit(); set_process(false); return
	var a := deg_to_rad(T[c][0]); p.combat = 1.0; p.yaw = 0; p.vel = Vector3(sin(a), 0, cos(a)) * T[c][1]; p.position += p.vel / 60.0; p._animate(1 / 60.0)
var last := -1
func _on() -> void:
	if last == Engine.get_process_frames(): return
	last = Engine.get_process_frames()
	var p := g.prince; var q := []; var v := []
	for n in ["LeftToeBase", "RightToeBase", "LeftHand", "Head"]:
		q.append(p.skel.global_transform * p.skel.get_bone_global_pose(p.skel.find_bone(n)).origin)
	for i in lp.size(): v.append((q[i] - lp[i]) * 60)
	if fr > 60 and lv.size():
		for i in 4: pop.append((v[i] - lv[i]).length())
		var lo := 0 if q[0].y < q[1].y else 1
		if q[lo].y < .06: sl.append(Vector2(v[lo].x, v[lo].z).length())
	lp = q; lv = v
