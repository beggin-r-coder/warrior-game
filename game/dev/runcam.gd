extends Node
## Films a start, sprint, curve towards the camera and stop: godot --path game --write-movie out.avi --fixed-fps 60 res://dev/runcam.tscn
func _ready() -> void:
	var g: Game = load("res://main.tscn").instantiate(); add_child(g)
	await get_tree().process_frame
	g.set_process(false); g.hud.visible = false; g.demo = true
	for r in g.raiders: r.queue_free()
	g.raiders.clear()
	var p := g.prince; p.position = Vector3(-6, 0, 8); p.yaw = PI
	var c := Camera3D.new(); c.fov = 30; add_child(c); c.current = true; var at := p.position
	for f in 270:
		p.stick = Vector2.ZERO if f < 25 or f > 215 else (Vector2(0, -1) if f < 150 else Vector2(minf((f - 150) / 25.0, 1), -maxf(1 - (f - 150) / 25.0, 0)).normalized())
		at = at.lerp(p.position, .25); c.position = at + Vector3(4.6, 1.25, -.5); c.look_at(at + Vector3(0, .95, -.3))
		await get_tree().process_frame
	get_tree().quit()
