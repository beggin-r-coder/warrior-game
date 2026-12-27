class_name Weapon extends Node3D
## Socketed in the right hand. The blade points along +Z, the edge along -X.
## To swap in a real sword: open weapons/*_weapon.tscn, replace the "Mesh" child and move
## the "Base" / "Tip" markers. Trails and hit detection follow the markers.

@export var trail_color := Color(1.0, .78, .4)
@export var trail_time := .17
var trail_on := false
var glow := 0.0
var vel := Vector3.ZERO       # smoothed tip velocity, decides how the victim reacts
var _last := Vector3.ZERO
var _hist: Array = []
var _mi: MeshInstance3D
var _im := ImmediateMesh.new()

func base_pos() -> Vector3: return $Base.global_position
func tip_pos() -> Vector3: return $Tip.global_position

func setup(_g) -> void:
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_mi.top_level = true
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 5.0
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/trail.gdshader")
	m.set_shader_parameter("tint", trail_color)
	_mi.material_override = m
	add_child(_mi)
	_mi.global_transform = Transform3D.IDENTITY

func _process(dt: float) -> void:
	var now := 0.0
	if dt > .0001:
		vel = vel.lerp((tip_pos() - _last) / dt, .6); _last = tip_pos()
	for h in _hist: h[2] += dt
	while not _hist.is_empty() and _hist[-1][2] > trail_time: _hist.pop_back()
	if trail_on: _hist.push_front([base_pos(), tip_pos(), now])
	elif not _hist.is_empty() and _hist[0][2] > trail_time: _hist.clear()
	glow = maxf(glow - dt * 2.2, 0.0)
	if has_node("Mesh") and $Mesh.has_method("set_glow"): $Mesh.set_glow(glow)
	_im.clear_surfaces()
	var n := _hist.size()
	if n < 2: return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n - 1:
		var a: Array = _hist[maxi(i - 1, 0)]; var b: Array = _hist[i]; var c: Array = _hist[i + 1]; var d: Array = _hist[mini(i + 2, n - 1)]
		# round arcs: the blade direction is swung, not cut straight from sample to sample
		var db: Vector3 = b[1] - b[0]; var dc: Vector3 = c[1] - c[0]
		for k in 10:
			var u := k / 10.0
			var base: Vector3 = b[0].cubic_interpolate(c[0], a[0], d[0], u)
			var tip: Vector3 = base + db.normalized().slerp(dc.normalized(), u) * db.length()
			var age := lerpf(b[2], c[2], u) / trail_time
			for e in 2:
				var p: Vector3 = tip if e == 1 else base.lerp(tip, .45)
				_im.surface_set_uv(Vector2(age, float(e)))
				_im.surface_add_vertex(p)
	_im.surface_end()
