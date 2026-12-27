@tool
extends MeshInstance3D
## Procedural stand-in blade. Delete this node and drop in the real weapon mesh.
@export var length := .86
@export var width := .05
@export var curve := .13
@export var flare := .35
@export var steel := Color(.78, .8, .84)
@export var hilt := Color(.75, .55, .22)
var _m: StandardMaterial3D

func _ready() -> void: build()

func build() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N := 14
	var ring := func(i: int) -> Array:
		var u := i / float(N)
		var x := curve * u * u
		var w := width * (1.0 + flare * sin(u * PI * .8)) * (1.0 if u < .82 else sqrt(maxf(1.0 - pow((u - .82) / .18, 2.0), .0)))
		var z := .1 + length * u
		return [Vector3(x - w * .6, 0, z), Vector3(x + w * .1, .007, z), Vector3(x + w * .4, 0, z), Vector3(x + w * .1, -.007, z)]
	for i in N:
		var a: Array = ring.call(i); var b: Array = ring.call(i + 1)
		for k in 4:
			var k2 := (k + 1) % 4
			for v in [a[k], b[k], b[k2], a[k], b[k2], a[k2]]: st.add_vertex(v)
	st.generate_normals()
	mesh = st.commit()
	_m = StandardMaterial3D.new()
	_m.albedo_color = steel; _m.metallic = .85; _m.roughness = .28; _m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m.emission_enabled = true; _m.emission = Color(1, .35, .08); _m.emission_energy_multiplier = 0.0
	material_override = _m
	var hm := StandardMaterial3D.new(); hm.albedo_color = hilt; hm.metallic = .7; hm.roughness = .4
	var lm := StandardMaterial3D.new(); lm.albedo_color = Color(.16, .08, .05); lm.roughness = .9
	for c in get_children(): c.queue_free()
	for p in [[Vector3(.14, .03, .025), Vector3(0, 0, .09), hm], [Vector3(.03, .026, .2), Vector3(0, 0, -.01), lm], [Vector3(.045, .04, .04), Vector3(0, 0, -.12), hm]]:
		var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = p[0]; mi.mesh = b; mi.position = p[1]; mi.material_override = p[2]; add_child(mi)

func set_glow(g: float) -> void:
	if _m: _m.emission_energy_multiplier = g * 5.0
