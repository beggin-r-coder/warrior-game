extends Node
## `-- demo edge seed=N`: does the cutting edge (-X of the weapon) lead while a blow is live? 1 = perfect, -1 = back of the blade
var g: Game; var by := {}; var last := {}
func _ready() -> void:
	g = get_parent()
func _process(_d: float) -> void:
	for f in g.raiders + [g.prince]:
		var w: Weapon = f.weapon; var m: Vector3 = w.base_pos().lerp(w.tip_pos(), .7); var l = last.get(f); last[f] = m
		if l == null or not w.trail_on: continue
		var z := w.global_basis.z.normalized(); var v: Vector3 = m - l; v -= z * v.dot(z)
		if v.length() < .05: continue
		var k: String = "%s:%s" % [f.model, f.act.get("name", "-")]
		if not by.has(k): by[k] = []
		by[k].append(-w.global_basis.x.normalized().dot(v.normalized()))
func _exit_tree() -> void:
	for k in by: by[k].sort(); print("EDGE %-18s n=%3d median %.2f" % [k, by[k].size(), by[k][by[k].size() / 2]])
