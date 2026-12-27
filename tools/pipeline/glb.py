import json,struct,numpy as np
from scipy.spatial.transform import Rotation as Rot, Slerp
CT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}; NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
class Glb:
    def __init__(s,f):
        d=open(f,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; s.j=json.loads(d[20:20+n]); s.b=d[28+n:]
        N=s.j['nodes']; par=[-1]*len(N)
        for i,x in enumerate(N):
            for c in x.get('children',[]): par[c]=i
        order=[]; 
        def go(i):
            order.append(i); [go(c) for c in N[i].get('children',[])]
        [go(i) for i in range(len(N)) if par[i]<0]
        s.order=order; s.par=par; s.names=[x.get('name') for x in N]
        s.T0=np.array([x.get('translation',[0,0,0]) for x in N],float); s.R0=np.array([x.get('rotation',[0,0,0,1]) for x in N],float)
        # rest from inverse binds
        sk=s.j['skins'][0]; ibm=s.acc(sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
        s.rest_pos=np.zeros((len(N),3)); s.rest_rot=np.tile(np.eye(3),(len(N),1,1))
        for k,jn in enumerate(sk['joints']):
            m=np.linalg.inv(ibm[k]); s.rest_pos[jn]=m[:3,3]; r=m[:3,:3]; s.rest_rot[jn]=r/np.linalg.norm(r,axis=0)
        s.anims={a['name']:a for a in s.j['animations']}
    def acc(s,i):
        a=s.j['accessors'][i]; v=s.j['bufferViews'][a['bufferView']]; o=v.get('byteOffset',0)+a.get('byteOffset',0); n=NC[a['type']]
        return np.frombuffer(s.b,CT[a['componentType']],a['count']*n,o).reshape(a['count'],n)
    def sample(s,name,fps):
        a=s.anims[name]; dur=max(s.acc(x['input'])[-1,0] for x in a['samplers']); K=int(round(dur*fps))+1; t=np.arange(K)/fps
        N=len(s.names); q=np.tile(s.R0,(K,1,1)); p=np.tile(s.T0,(K,1,1))
        for c in a['channels']:
            S=a['samplers'][c['sampler']]; ti=s.acc(S['input'])[:,0].astype(float); v=s.acc(S['output']).astype(float); n=c['target']['node']; tt=np.clip(t,ti[0],ti[-1])
            if S.get('interpolation')=='CUBICSPLINE': v=v[1::3]
            if c['target']['path']=='rotation': q[:,n]=Slerp(ti,Rot.from_quat(v))(tt).as_quat() if len(ti)>1 else v[0]
            elif c['target']['path']=='translation': p[:,n]=np.stack([np.interp(tt,ti,v[:,k]) for k in range(3)],1)
        R=np.zeros((K,N,3,3)); P=np.zeros((K,N,3))
        L=Rot.from_quat(q.reshape(-1,4)).as_matrix().reshape(K,N,3,3)
        for i in s.order:
            u=s.par[i]
            if u<0: R[:,i]=L[:,i]; P[:,i]=p[:,i]
            else: R[:,i]=R[:,u]@L[:,i]; P[:,i]=P[:,u]+(R[:,u]@p[:,i,:,None])[...,0]
        return R,P,t
