# dumps low meshes + rigged source into npz (Y-up, +Z forward, model units)
import bpy,sys,numpy as np
from scipy.spatial import cKDTree
def yup(p): return np.stack([p[:,0],p[:,2],-p[:,1]],1)
def mesh(o):
    m=o.data; m.calc_loop_triangles(); n=len(m.vertices)
    c=np.empty(n*3,np.float32); m.vertices.foreach_get('co',c); M=np.array(o.matrix_world); c=c.reshape(-1,3)@M[:3,:3].T+M[:3,3]
    no=np.empty(n*3,np.float32); m.vertices.foreach_get('normal',no); no=no.reshape(-1,3)@M[:3,:3].T
    t=np.empty(len(m.loop_triangles)*3,np.int32); m.loop_triangles.foreach_get('loops',t)
    lv=np.empty(len(m.loops),np.int32); m.loops.foreach_get('vertex_index',lv)
    uv=np.empty(len(m.loops)*2,np.float32); m.uv_layers[0].data.foreach_get('uv',uv); uv=uv.reshape(-1,2)
    return yup(c),yup(no),t,lv,uv
W=sys.argv[1]
for n in('warrior','enemy1'):
    bpy.ops.wm.open_mainfile(filepath=f'{W}/{n}_high.blend')
    o=[o for o in bpy.data.objects if o.type=='MESH' and len(o.data.vertices)>1000][0]; hc,hn,*_=mesh(o)
    T=cKDTree(hc)
    bpy.ops.wm.open_mainfile(filepath=f'{W}/{n}_low.blend')
    o=[o for o in bpy.data.objects if o.type=='MESH' and len(o.data.vertices)>1000][0]; c,no,t,lv,uv=mesh(o)
    _,i=T.query(c,k=12); nn=hn[i]; w=np.clip((nn*no[:,None]).sum(-1),0,None)[...,None]; nn=(nn*w).sum(1)+no*.05; nn/=np.linalg.norm(nn,axis=1,keepdims=True)
    np.savez(f'{W}/{n}.npz',co=c,no=nn,tri=t,lv=lv,uv=uv); print(n,c.shape,len(t)//3)
bpy.ops.wm.open_mainfile(filepath=f'{W}/warrior_rigged_low.blend')
o=[o for o in bpy.data.objects if o.type=='MESH' and len(o.data.vertices)>1000][0]; c,no,t,lv,uv=mesh(o)
a=[a for a in bpy.data.objects if a.type=='ARMATURE'][0]; names=[b.name for b in a.data.bones]
J=yup(np.array([a.matrix_world@b.head_local for b in a.data.bones])); par=[names.index(b.parent.name) if b.parent else -1 for b in a.data.bones]
g={v.index:names.index(v.name) for v in o.vertex_groups if v.name in names}; Wt=np.zeros((len(c),len(names)),np.float32)
for v in o.data.vertices:
    for e in v.groups:
        if e.group in g: Wt[v.index,g[e.group]]=e.weight
np.savez(f'{W}/src.npz',co=c,no=no,W=Wt,names=[x.replace('mixamorig:','') for x in names],J=J,par=par,tri=lv[t]); print(Wt.sum(1).min(),(Wt>0).sum(1).max())
