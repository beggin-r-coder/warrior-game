extends Node
## `-- demo jerk`: measures animation smoothness on the final (post-modifier) pose.
##   pop  = change of a joint's world velocity between two frames (m/s); real bodies stay low
##   skid = horizontal speed of the ball of a foot that is on the floor (m/s), locomotion only
const J := ["LeftHand", "RightHand", "Head", "LeftFoot", "RightFoot"]
var g: Game
var st := {}
var pops: Array[float] = []
var skid: Array[float] = []
var by := {}          # the same, by travel speed (m/s)
var worst := {}
var hist := []; var tr := 0
func _ready() -> void: g = get_parent()
func _process(_d: float) -> void:
	for f in g.raiders + [g.prince]:
		if not st.has(f):
			st[f] = {p = [], v = [], q = 0}
			f.skel.skeleton_updated.connect(_on.bind(f))
func _on(f: Fighter) -> void:
	if not is_instance_valid(f) or not f.is_inside_tree(): return
	var s: Dictionary = st[f]
	var fr := Engine.get_process_frames()
	if s.get("fr", -1) == fr: return
	s.fr = fr
	var dt: float = 1.0 / 60.0 * Engine.time_scale * f.tscale
	if f.hitstop > 0.0: s.q = 4
	var p := []; var v := []
	for i in J.size():
		var w: Vector3 = f.skel.global_transform * f.skel.get_bone_global_pose(f.skel.find_bone(J[i])).origin
		p.append(w)
		if s.p.size(): v.append((w - s.p[i]) / dt)
	if s.v.size() and s.q <= 0:
		var m := 0.0
		for i in J.size(): m = maxf(m, (v[i] - s.v[i]).length())
		pops.append(m)
		if m > 5.0:
			var k: String = "%s:%s" % [f.model, f.act.get("name", "move")]
			worst[k] = worst.get(k, 0) + 1
			if m > 6.0 and "trace" in OS.get_cmdline_user_args():
				var bi := 0
				for i in J.size():
					if (v[i] - s.v[i]).length() > m - .01: bi = i
				if m > 15.0 and "trace" in OS.get_cmdline_user_args(): tr = 3; print("TR ", hist)
				print("EV %s %s m=%.1f %s sp=%.1f dir=%.0f side=%.2f guard=%.2f combat=%.2f life=%.2f age=%.2f yv=%.1f dtr=%.2f" % [f.model, k, m, J[bi], f.vel.length(), rad_to_deg(atan2(f._dir.x, f._dir.y)), f.tree.get("parameters/move/blend_amount"), f.guard, f.combat, f.inertia._life, f.act_t, f.yaw_v, dt * 60.0])
		if f.act.is_empty() and f.grounded:
			for i in [3, 4]:
				var tw: Vector3 = f.skel.global_transform * f.skel.get_bone_global_pose(f.skel.find_bone("LeftToeBase" if i == 3 else "RightToeBase")).origin
				var on: bool = tw.y < .055 and p[i].y < .13; var tk := "t%d" % i; var tp = s.get(tk); s[tk] = tw if on else null
				if on and tp != null:      # the ball of the foot (the ankle travels while the heel lifts)
					skid.append(Vector2(tw.x - tp.x, tw.z - tp.z).length() / dt); var bk: int = int(f.planar_speed())
					if not by.has(bk): by[bk] = []
					by[bk].append(skid[-1])
	if f == g.prince and "trace" in OS.get_cmdline_user_args():
		var o := []
		for b in [0, 14, 15, 16, 18, 19, 20]: o.append(snappedf(f.inertia._off[b].length(), .01))
		hist.append("\n%s s=%.2f side=%.2f lr=%s fb=%s pos=%s yaw=%.2f L=%s R=%s lk=%s/%s off=%s/%s ioff=%s warp=%.2f" % [f.act.get("name", "-"), f.planar_speed(), f.tree.get("parameters/move/blend_amount"), f.tree.get("parameters/lr/blend_amount"), f.tree.get("parameters/fb/blend_amount"), f.position.snappedf(.01), f.yaw, p[3].snappedf(.01), p[4].snappedf(.01), f.feet._s[0].locked, f.feet._s[1].locked, f.feet._s[0].off.snappedf(.01), f.feet._s[1].off.snappedf(.01), o, f.fx._warp_s])
		if hist.size() > 6: hist.pop_front()
		if tr > 0: tr -= 1; print("  after ", hist[-1])
	s.q -= 1; s.p = p; s.v = v
func _exit_tree() -> void:
	pops.sort(); skid.sort()
	var c := func(t: float) -> float: return pops.filter(func(x): return x > t).size() * 6000.0 / pops.size()
	print("JERK frames=%d pop median=%.2f p95=%.2f p99=%.2f | per 100 s: >3:%.0f >5:%.0f >10:%.0f | skid median=%.2f mean=%.2f p90=%.2f" % [pops.size(), pops[pops.size() / 2], pops[int(pops.size() * .95)], pops[int(pops.size() * .99)], c.call(3.0), c.call(5.0), c.call(10.0), skid[skid.size() / 2], skid.reduce(func(a, b): return a + b) / skid.size(), skid[int(skid.size() * .9)]])
	var ks := by.keys(); ks.sort()
	for k in ks: by[k].sort(); print("SKID at %d m/s: n=%d median=%.2f p90=%.2f" % [k, by[k].size(), by[k][by[k].size() / 2], by[k][int(by[k].size() * .9)]])
	print("WORST ", worst)
