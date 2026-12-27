import bpy,sys,os
D=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for n,dec in (('warrior',45000),('enemy1',38000),('warrior_rigged',0)):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f'{D}/dl/{n}.glb')
    o=[o for o in bpy.data.objects if o.type=='MESH' and len(o.data.vertices)>1000][0]
    bpy.context.view_layer.objects.active=o; o.select_set(True)
    print(n,len(o.data.vertices),len(o.data.polygons),flush=True)
    for i in bpy.data.images:
        print(i.name,i.size[:]); 
        i.filepath_raw=f'{D}/work/{n}_{i.name}.png'; i.file_format='PNG'; i.save()
    if dec:
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-6); bpy.ops.object.mode_set(mode='OBJECT')
        print('welded',len(o.data.vertices),flush=True)
        bpy.ops.wm.save_as_mainfile(filepath=f'{D}/work/{n}_high.blend')
        m=o.modifiers.new('d','DECIMATE'); m.ratio=dec/len(o.data.polygons)
        bpy.ops.object.modifier_apply(modifier='d')
        print('dec',len(o.data.vertices),len(o.data.polygons),flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=f'{D}/work/{n}_low.blend')
