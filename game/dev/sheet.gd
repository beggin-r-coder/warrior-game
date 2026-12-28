extends Node3D
# dev: godot --path game res://dev/sheet.tscn -- model clip:t,clip:t,... out.png yaw
func _ready():
	var a=OS.get_cmdline_user_args(); var mdl=a[0]; var Z:=float(a[5]) if a.size()>5 else 1.0; var items=a[1].split(","); var yaw=float(a[3])
	var env=WorldEnvironment.new(); var e=Environment.new(); e.background_mode=Environment.BG_COLOR; e.background_color=Color(.45,.47,.5); e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color=Color(.7,.75,.8); e.ambient_light_energy=.7; env.environment=e; add_child(env)
	var l=DirectionalLight3D.new(); l.rotation_degrees=Vector3(-45,40,0); l.shadow_enabled=true; add_child(l)
	var m=StandardMaterial3D.new(); m.albedo_texture=load("res://characters/%s_albedo.jpg"%mdl); m.normal_enabled=true; m.normal_texture=load("res://characters/%s_normal.png"%mdl)
	m.orm_texture=null; m.roughness_texture=load("res://characters/%s_orm.jpg"%mdl); m.roughness_texture_channel=1; m.metallic=1; m.metallic_texture=m.roughness_texture; m.metallic_texture_channel=2
	var n=items.size(); var cols=int(a[4]) if a.size()>4 else 6; var i=0
	for it in items:
		var s=load("res://characters/%s.glb"%mdl).instantiate(); add_child(s); s.position=Vector3((i%cols)*2.2,-(i/cols)*2.4,0); s.rotation_degrees.y=yaw
		var ap:AnimationPlayer=s.find_children("*","AnimationPlayer")[0]; var p=it.split(":"); var an=p[0]
		for mi in s.find_children("*","MeshInstance3D"):
			mi.set_surface_override_material(0,m)
			if mi.mesh.get_surface_count()>1:
				var hm=StandardMaterial3D.new(); hm.albedo_texture=load("res://characters/%s_head_albedo.png"%mdl); mi.set_surface_override_material(1,hm)
		if ap.has_animation(an): ap.play(an); ap.seek(float(p[1]),true); ap.pause()
		else: print("missing ",an, ap.get_animation_list())
		var sk:Skeleton3D=s.find_children("*","Skeleton3D")[0]
		sk.set_bone_pose_position(0,Vector3.ZERO)
		var w=MeshInstance3D.new(); var b=BoxMesh.new(); b.size=Vector3(.03,.03,.95); w.mesh=b
		var ba=BoneAttachment3D.new(); ba.bone_name="RightHand"; sk.add_child(ba); ba.add_child(w); w.position=Vector3(-.08,-.03,.45)
		i+=1
	var rows=ceil(n/float(cols)); var c=Camera3D.new(); c.projection=1; c.size=rows*2.4; add_child(c); c.position=Vector3((min(n,cols)-1)*1.1,-(rows-1)*1.2+1.0,20); c.current=true
	get_window().size=Vector2i(int(min(n,cols)*2.2*170*Z),int(rows*2.4*170*Z))
	for k in 6: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(a[2]); get_tree().quit()
