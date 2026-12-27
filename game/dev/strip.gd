extends Node3D
# dev film strips: godot --path game res://dev/strip.tscn -- model "clip:t0:t1,clip:t0:t1" out.png yaw cols
func _ready():
	var a=OS.get_cmdline_user_args(); var rows=a[1].split(","); var yaw=float(a[3]); var cols=int(a[4])
	var env=WorldEnvironment.new(); var e=Environment.new(); e.background_mode=Environment.BG_COLOR; e.background_color=Color(.45,.47,.5); e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color=Color(.8,.85,.9); e.ambient_light_energy=1.0; env.environment=e; add_child(env)
	var l=DirectionalLight3D.new(); l.rotation_degrees=Vector3(-45,30,0); add_child(l)
	var m=StandardMaterial3D.new(); m.albedo_texture=load("res://characters/%s_albedo.jpg"%a[0])
	var bm=StandardMaterial3D.new(); bm.albedo_color=Color(1,.9,.2); bm.shading_mode=0
	for r in rows.size():
		var p=rows[r].split(":")
		for c in cols:
			var s=load("res://characters/%s.glb"%a[0]).instantiate(); add_child(s); s.position=Vector3(c*2.0,-r*2.3,0); s.rotation_degrees.y=yaw
			var ap:AnimationPlayer=s.find_children("*","AnimationPlayer")[0]
			for mi in s.find_children("*","MeshInstance3D"): mi.material_override=m
			ap.play(p[0]); ap.seek(lerpf(float(p[1]),float(p[2]),c/float(cols-1)),true); ap.pause()
			var sk:Skeleton3D=s.find_children("*","Skeleton3D")[0]; sk.set_bone_pose_position(0,Vector3.ZERO)
			var w=MeshInstance3D.new(); var b=BoxMesh.new(); b.size=Vector3(.03,.03,.95); w.mesh=b; w.material_override=bm
			var ba=BoneAttachment3D.new(); ba.bone_name="RightHand"; sk.add_child(ba); ba.add_child(w); w.position=Vector3(-.08,-.03,.45)
	var cam=Camera3D.new(); cam.projection=1; cam.size=rows.size()*2.3; add_child(cam); cam.position=Vector3((cols-1)*1.0,-(rows.size()-1)*1.15+1.0,20); cam.current=true
	get_window().size=Vector2i(cols*200,rows.size()*230)
	for k in 6: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(a[2]); get_tree().quit()
