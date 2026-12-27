class_name Arena extends Node3D
## Procedural palace courtyard. No physics bodies: Game.confine() keeps fighters inside.
const N := 16
const R := 11.6
var env: Environment
static var _dot: Texture2D

static func soft_dot() -> Texture2D:
	if _dot == null:
		var g := GradientTexture2D.new(); g.width = 64; g.height = 64; g.fill = GradientTexture2D.FILL_RADIAL; g.fill_from = Vector2(.5, .5); g.fill_to = Vector2(.5, 0)
		var gr := Gradient.new(); gr.set_color(0, Color.WHITE); gr.set_color(1, Color(1, 1, 1, 0)); gr.add_point(.5, Color(1, 1, 1, .5)); g.gradient = gr; _dot = g
	return _dot

class B:
	var st := SurfaceTool.new()
	var uvs := .42
	func _init() -> void: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, x := Transform3D.IDENTITY, k := [1.0, 1.0, 1.0, 1.0]) -> void:
		var n := (c - a).cross(b - a).normalized()
		var t := Vector3.RIGHT if absf(n.x) < .8 else Vector3.BACK
		if absf(n.y) < .8: t = Vector3.UP.cross(n).normalized()
		var bt := n.cross(t)
		var v := [a, b, c, d]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(k[i], k[i], k[i])); st.set_normal(x.basis * n); st.set_tangent(Plane(x.basis * t, -1.0)); st.set_uv(Vector2(v[i].dot(t), -v[i].dot(bt)) * uvs); st.add_vertex(x * v[i])
	func box(c: Vector3, s: Vector3, x := Transform3D.IDENTITY, lo := 1.0, hi := 1.0) -> void:
		var h := s / 2
		var p := func(i, j, k): return c + Vector3(h.x * i, h.y * j, h.z * k)
		var kk := [lo, hi, hi, lo]
		quad(p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, -1, 1), x, kk)
		quad(p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), p.call(-1, -1, -1), x, kk)
		quad(p.call(1, -1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(1, -1, -1), x, kk)
		quad(p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(-1, -1, 1), x, kk)
		quad(p.call(-1, 1, 1), p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), x, [hi, hi, hi, hi])
	func lathe(pr: Array, seg: int, x := Transform3D.IDENTITY, us := 1.0) -> void:
		var L := 0.0
		for i in pr.size() - 1:
			var a: Vector2 = pr[i]; var b: Vector2 = pr[i + 1]; var l := a.distance_to(b)
			var nn := Vector2(b.y - a.y, a.x - b.x).normalized()
			for s in seg:
				var q := []
				for e in [[s, a, L], [s, b, L + l], [s + 1, b, L + l], [s + 1, a, L]]:
					var an: float = TAU * e[0] / seg; var d := Vector3(sin(an), 0, cos(an))
					q.append([d * e[1].x + Vector3.UP * e[1].y, (d * nn.x + Vector3.UP * nn.y).normalized(), Vector2(float(e[0]) / seg * 2.0 * us, -e[2] * .42), Vector3(cos(an), 0, -sin(an))])
				for i2 in [0, 1, 2, 0, 2, 3]:
					st.set_color(Color.WHITE); st.set_normal(x.basis * q[i2][1]); st.set_tangent(Plane(x.basis * q[i2][3], -1.0)); st.set_uv(q[i2][2]); st.add_vertex(x * q[i2][0])
			L += l
	func node(m: Material, shadow := true) -> MeshInstance3D:
		var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = m
		if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi

func _arch_y(x: float, hw: float, spring: float, rise: float) -> float:
	var u := clampf(absf(x) / hw, 0, 1)          # pointed persian arch
	return spring + rise * (pow(1.0 - pow(u, 2.3), .62) * .86 + .14 * (1.0 - u))

func _ready() -> void:
	var wall := StandardMaterial3D.new()
	wall.albedo_texture = load("res://env/wall_albedo.jpg"); wall.normal_enabled = true; wall.normal_texture = load("res://env/wall_normal.png"); wall.roughness = .92; wall.albedo_color = Color(.86, .8, .78); wall.vertex_color_use_as_albedo = true
	var dark := wall.duplicate(); dark.albedo_color = Color(.34, .27, .26)
	var trim := StandardMaterial3D.new(); trim.albedo_color = Color(.12, .32, .34); trim.roughness = .45; trim.metallic = .1
	var gold := StandardMaterial3D.new(); gold.albedo_color = Color(.8, .55, .22); gold.metallic = .55; gold.roughness = .38
	var w := B.new(); var bk := B.new(); var tr := B.new(); var go := B.new()
	var cw := 2.0 * R * tan(PI / N); var H := 5.0; var hw := 1.25; var sp := 2.1; var rise := 1.55; var dep := .8
	for i in N:
		var x := Transform3D(Basis(Vector3.UP, TAU * i / N + PI), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -R))
		# panel (faces +Z towards the centre) with an arched opening
		w.quad(Vector3(-cw / 2, 0, 0), Vector3(-cw / 2, H, 0), Vector3(-hw, H, 0), Vector3(-hw, 0, 0), x, [.55, 1, 1, .55])
		w.quad(Vector3(hw, 0, 0), Vector3(hw, H, 0), Vector3(cw / 2, H, 0), Vector3(cw / 2, 0, 0), x, [.55, 1, 1, .55])
		var S := 18
		for k in S:
			var a := lerpf(-hw, hw, float(k) / S); var b := lerpf(-hw, hw, float(k + 1) / S)
			var ya := _arch_y(a, hw, sp, rise); var yb := _arch_y(b, hw, sp, rise)
			w.quad(Vector3(a, ya, 0), Vector3(a, H, 0), Vector3(b, H, 0), Vector3(b, yb, 0), x)
			w.quad(Vector3(a, ya, -dep), Vector3(a, ya, 0), Vector3(b, yb, 0), Vector3(b, yb, -dep), x, [.35, .7, .7, .35])
			# glazed band following the arch
			var o := func(px, py): return Vector3(px * 1.13, sp + (py - sp) * 1.13, .05)
			var i2 := func(px, py): return Vector3(px * 1.02, sp + (py - sp) * 1.03, .05)
			tr.quad(i2.call(a, ya), o.call(a, ya), o.call(b, yb), i2.call(b, yb), x)
		for sgn in [-1, 1]:
			var p := [Vector3(sgn * hw, 0, 0), Vector3(sgn * hw, sp, 0), Vector3(sgn * hw, sp, -dep), Vector3(sgn * hw, 0, -dep)]
			if sgn == 1: p = [p[3], p[2], p[1], p[0]]
			w.quad(p[0], p[1], p[2], p[3], x, [.45, .6, .6, .45])
		if i % 4 != 0: bk.quad(Vector3(-hw, 0, -dep), Vector3(-hw, 4, -dep), Vector3(hw, 4, -dep), Vector3(hw, 0, -dep), x, [.35, .6, .6, .35])
		# plinth, cornice, frieze, stepped merlons
		for sgn in [-1, 1]: w.box(Vector3(sgn * (cw / 2 + hw) / 2, .22, .08), Vector3(cw / 2 - hw, .44, .2), x, .5, .95)
		w.box(Vector3(0, H + .1, .05), Vector3(cw + .1, .32, .5), x)
		tr.box(Vector3(0, H - .28, .02), Vector3(cw, .2, .08), x)
		for m in 4:
			var mx := lerpf(-cw / 2, cw / 2, (m + .5) / 4)
			w.box(Vector3(mx, H + .46, 0), Vector3(.72, .42, .34), x); w.box(Vector3(mx, H + .82, 0), Vector3(.4, .32, .34), x)
		# engaged column between bays
		var c := Transform3D(Basis(Vector3.UP, TAU * (i + .5) / N), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, R / cos(PI / N) - .12))
		w.lathe([Vector2(.52, 0), Vector2(.52, .3), Vector2(.42, .42), Vector2(.33, .55), Vector2(.29, 3.9), Vector2(.4, 4.1), Vector2(.52, 4.45), Vector2(.52, 4.95)], 12, c)
		go.lathe([Vector2(.36, .56), Vector2(.37, .62), Vector2(.33, .68)], 12, c); go.lathe([Vector2(.3, 3.75), Vector2(.35, 3.82), Vector2(.3, 3.9)], 12, c)
		if i % 4 == 2: _banner(x, H)
	add_child(w.node(wall)); add_child(bk.node(dark)); add_child(tr.node(trim, false)); add_child(go.node(gold, false))
	# floor
	var fm := StandardMaterial3D.new(); fm.albedo_texture = load("res://env/floor_albedo.jpg"); fm.normal_enabled = true; fm.normal_texture = load("res://env/floor_normal.png"); fm.roughness_texture = load("res://env/floor_rough.jpg"); fm.roughness = 1.0; fm.albedo_color = Color(.72, .68, .68); fm.metallic_specular = .18; fm.vertex_color_use_as_albedo = true; fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var fl := B.new(); fl.uvs = .19
	var rr := [0.02, 4.0, 8.0, 10.2, 12.4]; var kk := [1.0, 1.0, .95, .85, .5]
	for j in 4:
		for s in 48:
			var d0 := Vector3(sin(TAU * s / 48), 0, cos(TAU * s / 48)); var d1 := Vector3(sin(TAU * (s + 1) / 48), 0, cos(TAU * (s + 1) / 48))
			fl.quad(d0 * rr[j], d1 * rr[j] + Vector3(0, 0, .00001), d1 * rr[j + 1], d0 * rr[j + 1], Transform3D.IDENTITY, [kk[j], kk[j], kk[j + 1], kk[j + 1]])
	var fn := fl.node(fm, false); add_child(fn)
	var g2 := B.new()
	for r in [[3.9, 4.02], [4.3, 4.36], [9.3, 9.45]]:
		for s in 64:
			var d0 := Vector3(sin(TAU * s / 64), 0, cos(TAU * s / 64)); var d1 := Vector3(sin(TAU * (s + 1) / 64), 0, cos(TAU * (s + 1) / 64)); var u := Vector3.UP * .008
			g2.quad(d0 * r[0] + u, d1 * r[0] + u, d1 * r[1] + u, d0 * r[1] + u)
	add_child(g2.node(gold, false))
	# braziers
	var br := B.new()
	for i in 4:
		var a := TAU * (i + .5) / 4 + TAU / 32; var p := Vector3(sin(a), 0, cos(a)) * 10.75
		br.lathe([Vector2(.32, 0), Vector2(.12, .12), Vector2(.08, .7), Vector2(.14, .86), Vector2(.42, 1.12), Vector2(.46, 1.2), Vector2(.38, 1.18), Vector2(.05, 1.05)], 14, Transform3D(Basis.IDENTITY, p))
		_fire(p + Vector3.UP * 1.15)
	add_child(br.node(gold))
	_skyline()
	_light()

func _banner(x: Transform3D, H: float) -> void:
	var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(.95, 2.5); q.subdivide_depth = 12; q.subdivide_width = 4; m.mesh = q
	var s := ShaderMaterial.new(); s.shader = load("res://shaders/banner.gdshader"); m.material_override = s
	m.transform = x * Transform3D(Basis.IDENTITY, Vector3(0, H - 1.55, .42)); add_child(m)

func _fire(p: Vector3) -> void:
	var g := GPUParticles3D.new(); g.amount = 26; g.lifetime = .8; g.position = p; g.preprocess = 1.0
	var pm := ParticleProcessMaterial.new(); pm.direction = Vector3.UP; pm.spread = 12; pm.initial_velocity_min = .7; pm.initial_velocity_max = 1.7; pm.gravity = Vector3(0, 1.2, 0); pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; pm.emission_sphere_radius = .2; pm.scale_min = .6; pm.scale_max = 1.2
	var cv := Curve.new(); cv.add_point(Vector2(0, .6)); cv.add_point(Vector2(.25, 1)); cv.add_point(Vector2(1, .05)); var ct := CurveTexture.new(); ct.curve = cv; pm.scale_curve = ct
	var gr := Gradient.new(); gr.set_color(0, Color(1, .75, .3, .7)); gr.set_color(1, Color(.8, .1, .02, 0)); gr.add_point(.4, Color(1, .4, .08, .55)); var gt := GradientTexture1D.new(); gt.gradient = gr; pm.color_ramp = gt
	g.process_material = pm; var q := QuadMesh.new(); q.size = Vector2(.55, .7); var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.albedo_texture = soft_dot(); q.material = m; g.draw_pass_1 = q; add_child(g)
	var l := OmniLight3D.new(); l.light_color = Color(1, .55, .22); l.light_specular = .3; l.light_energy = 1.8; l.omni_range = 7.5; l.position = p + Vector3.UP * .7 - p.normalized() * .5; l.set_meta("f", randf() * 9); add_child(l); _fl.append(l)
var _fl := []
func _process(_d: float) -> void:
	var t := Time.get_ticks_msec() * .001
	for l in _fl: l.light_energy = 1.8 + sin(t * 11.0 + l.get_meta("f")) * .35 + sin(t * 23.0 + l.get_meta("f") * 2.0) * .3

func _skyline() -> void:
	var m := StandardMaterial3D.new(); m.albedo_color = Color(.42, .29, .25); m.roughness = 1.0
	var b := B.new(); var rng := RandomNumberGenerator.new(); rng.seed = 11
	var dome := func(p: Vector3, r: float, h: float):
		var pr := [Vector2(r, 0), Vector2(r, h), Vector2(r * 1.06, h + .2)]
		for k in 11: var u := k / 10.0; pr.append(Vector2(r * 1.12 * sqrt(maxf(1.0 - pow(u, 1.7), 0.0)) * (1.0 - .12 * u) + .02, h + .3 + r * 1.65 * u))
		pr.append(Vector2(.05, h + r * 1.65 + r * .5)); b.lathe(pr, 18, Transform3D(Basis.IDENTITY, p))
	var tower := func(p: Vector3, r: float, h: float):
		b.lathe([Vector2(r, 0), Vector2(r * .8, h * .72), Vector2(r * 1.25, h * .75), Vector2(r * 1.25, h * .79), Vector2(r * .7, h * .79), Vector2(r * .65, h * .9), Vector2(r * .8, h * .93), Vector2(.03, h * 1.06)], 12, Transform3D(Basis.IDENTITY, p))
	for i in 15:
		var a := TAU * i / 15 + rng.randf_range(-.1, .1); var d := rng.randf_range(26, 62); var p := Vector3(sin(a), 0, cos(a)) * d
		if i % 3 == 0: dome.call(p, rng.randf_range(4, 7.5), rng.randf_range(6, 11))
		elif i % 3 == 1: tower.call(p, rng.randf_range(1.2, 1.8), rng.randf_range(17, 27))
		else: b.box(p + Vector3.UP * 4, Vector3(rng.randf_range(9, 16), rng.randf_range(12, 20), 8), Transform3D.IDENTITY)
	add_child(b.node(m, false))
	var g := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(400, 400); g.mesh = pl; g.position.y = -.05; var gm := StandardMaterial3D.new(); gm.albedo_color = Color(.42, .28, .2); g.material_override = gm; add_child(g)

func _light() -> void:
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-42, 38, 0); s.light_color = Color(1, .78, .54); s.light_energy = 1.5; s.shadow_enabled = true
	s.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL; s.directional_shadow_max_distance = 26; s.shadow_bias = .04; s.shadow_normal_bias = 1.4; s.shadow_blur = 1.2; add_child(s)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-24, -140, 0); rim.light_color = Color(.45, .6, 1); rim.light_energy = .5; rim.light_specular = .25; add_child(rim)
	env = Environment.new(); env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/sky.gdshader"); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_128; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.55, .55, .72); env.ambient_light_energy = .6; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_exposure = 1.08; env.tonemap_white = 1.6
	env.glow_enabled = true; env.glow_intensity = .55; env.glow_bloom = .04; env.glow_hdr_threshold = 1.0; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true; env.fog_light_color = Color(.62, .4, .36); env.fog_density = .007; env.fog_sky_affect = .0
	env.adjustment_enabled = true; env.adjustment_contrast = 1.06; env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	# drifting motes
	var g := GPUParticles3D.new(); g.amount = 70; g.lifetime = 7; g.preprocess = 7; g.position.y = 2.2; g.visibility_aabb = AABB(Vector3(-14, -4, -14), Vector3(28, 9, 28))
	var pm := ParticleProcessMaterial.new(); pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; pm.emission_box_extents = Vector3(10, 2.2, 10); pm.direction = Vector3(1, .1, .3); pm.initial_velocity_min = .2; pm.initial_velocity_max = .7; pm.gravity = Vector3.ZERO
	g.process_material = pm; var q := QuadMesh.new(); q.size = Vector2(.03, .03); var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_texture = soft_dot(); m.albedo_color = Color(1, .75, .4, .7); m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; q.material = m; g.draw_pass_1 = q; add_child(g)
