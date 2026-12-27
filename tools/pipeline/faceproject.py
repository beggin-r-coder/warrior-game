"""faceproject.py HERO.glb TEXDIR GFPGAN.onnx -- the face is cut into dozens of tiny uv islands, so it cannot be restored in the texture.
Render it from three sides, restore the pictures, and paint them back on the texture by 3D position. -> head2k.png, headpos.npz"""
import sys; S=sys.argv[2]
import numpy as np,json,struct
from PIL import Image
def head():
    d=open(sys.argv[1],'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n]); b=d[28+n:]
    def acc(i,t,k):
        a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; return np.frombuffer(b,t,a['count']*k,v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,k)
    for nd in j['nodes']:
        if nd.get('name','').endswith('part_0') and 'mesh' in nd:
            p=j['meshes'][nd['mesh']]['primitives'][0]; a=p['attributes']; ct=j['accessors'][p['indices']]['componentType']
            return acc(a['POSITION'],'<f4',3).astype(float),acc(a['NORMAL'],'<f4',3).astype(float),acc(a['TEXCOORD_0'],'<f4',2).astype(float),acc(p['indices'],{5123:'<u2',5125:'<u4'}[ct],1).reshape(-1,3).astype(int)
C,N,UV,TR=head(); print('head',len(C),len(TR),C.min(0),C.max(0),UV.min(0),UV.max(0))
K=3500.
def cam(yaw):
    c,s=np.cos(yaw),np.sin(yaw); r=np.array([c,0,-s]); f=np.array([s,0,c])     # right in image, towards the viewer
    return r,f
E0=np.array([-.001,.9006,0.])
def view(yaw,tex,k=1):
    r,f=cam(yaw); q=C-E0; P=np.stack([256*k+q@r*K*k,240*k-q[:,1]*K*k],1); T,B,Z=raster(P[TR],512*k,512*k,(q@f)[TR]); m=T>=0
    uv=(UV[TR[T]]*B[...,None]).sum(2); im=sample(tex,uv[...,0],uv[...,1]); im[~m]=[.42,.43,.46]; return im,Z,m

def raster(P,W,H,z=None):
    """P: (T,3,2) pixel positions; z: (T,3) larger = nearer. -> tri id (-1 empty), bary"""
    T=np.full((H,W),-1,np.int32); B=np.zeros((H,W,3),np.float32); Z=np.full((H,W),-1e9,np.float32)
    lo=np.floor(P.min(1)).astype(int); hi=np.ceil(P.max(1)).astype(int); a,b,c=P[:,0],P[:,1],P[:,2]; ar=(b[:,0]-a[:,0])*(c[:,1]-a[:,1])-(c[:,0]-a[:,0])*(b[:,1]-a[:,1])
    for t in np.flatnonzero((np.abs(ar)>1e-9)&(hi[:,0]>=0)&(hi[:,1]>=0)&(lo[:,0]<W)&(lo[:,1]<H)):
        x0,y0=max(lo[t,0],0),max(lo[t,1],0); x1,y1=min(hi[t,0]+1,W),min(hi[t,1]+1,H)
        X=np.arange(x0,x1)+.5; Y=(np.arange(y0,y1)+.5)[:,None]; A,Bv,C=P[t]
        w1=((X-A[0])*(C[1]-A[1])-(C[0]-A[0])*(Y-A[1]))/ar[t]; w2=((Bv[0]-A[0])*(Y-A[1])-(X-A[0])*(Bv[1]-A[1]))/ar[t]; w0=1-w1-w2; m=(w0>=-1e-4)&(w1>=-1e-4)&(w2>=-1e-4)
        if not m.any(): continue
        s=np.s_[y0:y1,x0:x1]
        if z is not None: zz=w0*z[t,0]+w1*z[t,1]+w2*z[t,2]; m&=zz>Z[s]; Z[s][m]=zz[m]
        T[s][m]=t; B[s][m]=np.stack([w0,w1,w2],-1)[m]
    return T,B,Z
def sample(im,u,v):
    H,W=im.shape[:2]; x=np.clip(u*W-.5,0,W-1.001); y=np.clip(v*H-.5,0,H-1.001); i=x.astype(int); j=y.astype(int); f=(x-i)[...,None]; g=(y-j)[...,None]
    return (im[j,i]*(1-f)+im[j,i+1]*f)*(1-g)+(im[j+1,i]*(1-f)+im[j+1,i+1]*f)*g
import onnxruntime as ort
src=np.asarray(Image.open(S+'/p0_a.png').convert('RGB')).astype(np.float32)/255; so=ort.SessionOptions(); so.intra_op_num_threads=3; se=ort.InferenceSession(sys.argv[3],so); print([(i.name,i.shape) for i in se.get_inputs()])
out=[]
for d in(0,-40,40):
    im,Z,m=view(np.radians(d),src); x=(im**(1/1.)*2-1).transpose(2,0,1)[None].astype(np.float32); y=se.run(None,{se.get_inputs()[0].name:x})[0][0].transpose(1,2,0).clip(-1,1)*.5+.5
    np.savez(S+f'/view{d}.npz',src=im.astype(np.float32),out=y.astype(np.float32),z=Z,m=m); out+=[im,y]
Image.fromarray((np.concatenate([np.concatenate(out[::2],1),np.concatenate(out[1::2],1)],0)*255).astype(np.uint8)).save(S+'/face.png')

from scipy.ndimage import gaussian_filter as GF, binary_erosion, distance_transform_edt as EDT
import os,time; EYES=((198,239),(317,240)); t0=time.time(); R=2048
UVp=UV*R; T,B,_=raster(UVp[TR],R,R); m=T>=0; ti=TR[T[m]]; b=B[m][...,None]; X=(C[ti]*b).sum(1); n=(N[ti]*b).sum(1); n/=np.linalg.norm(n,axis=1,keepdims=True)
A=np.linalg.norm(np.cross(C[TR[:,1]]-C[TR[:,0]],C[TR[:,2]]-C[TR[:,0]]),axis=1); e=UVp[TR]; a2=np.abs((e[:,1,0]-e[:,0,0])*(e[:,2,1]-e[:,0,1])-(e[:,2,0]-e[:,0,0])*(e[:,1,1]-e[:,0,1])); print('texel/m median',np.median(np.sqrt(a2/np.maximum(A,1e-12))),'fill',m.mean())
base=np.asarray(Image.open(S+'/p0_a4.png').convert('RGB').resize((R,R),Image.LANCZOS)).astype(np.float32)/255
acc=np.zeros((len(X),3)); ws=np.zeros(len(X))
for d,g in((0,1.0),(-40,.55),(40,.55)):
    v=np.load(S+f'/view{d}.npz'); src,out,Z,vm=v['src'],v['out'],v['z'],v['m']
    w=GF(vm.astype(np.float32),9)[...,None]+1e-3; lo=lambda im:GF(im*vm[...,None],(9,9,0))/w
    o=(out+(lo(src)-lo(out))*.8).clip(0,1); inn=np.minimum(EDT(vm)/6,1)
    # depth steps: keep away from strands' edges
    from scipy.ndimage import maximum_filter,minimum_filter
    st=(maximum_filter(Z,5)-np.where(vm,Z,1e9)); good=inn*np.clip(1-(st-.004)/.006,0,1)*vm
    r,f=cam(np.radians(d)); q=X-E0; px=(256+q@r*K)/512; py=(240-q[:,1]*K)/512; ok=(px>.01)&(px<.99)&(py>.01)&(py<.99)
    z=sample(np.where(vm,Z,-1)[...,None],px,py)[:,0]; vis=np.clip(1-(z-q@f-.0015)/.0025,0,1)*(z>-.5); face=np.clip((n@f-.25)/.5,0,1)**2
    wt=g*ok*vis*face*sample(good[...,None],px,py)[:,0]
    if d: wt*=1-np.clip((n[:,2]-.55)/.3,0,1)*(np.abs(X[:,0])<.045)                  # the front view owns eyes, nose, mouth
    acc+=sample(o,px,py)*wt[:,None]; ws+=wt
k=np.clip(ws/.25,0,1)[:,None]; res=base.copy(); res[m]=base[m]*(1-k)+acc/np.maximum(ws,1e-6)[:,None]*k
print('restored share',(k>.5).mean())
# bleed
i=EDT(~m,return_distances=False,return_indices=True); res=res[i[0],i[1]]
Image.fromarray((res*255).clip(0,255).astype(np.uint8)).save(S+'/head2k.png'); 
# wet eyes: the two irises and whites seen from the front
ev=np.zeros(len(X)); q=X-E0; px=256+q[:,0]*K; py=240-q[:,1]*K
for cx,cy in EYES: ev=np.maximum(ev,np.clip(1.6-1.6*np.hypot((px-cx)/19,(py-cy)/6.5),0,1)*(n[:,2]>.1)*(np.abs(q@np.array([0,0,1.])-np.median((q@np.array([0,0,1.]))[np.hypot((px-cx)/12,(py-cy)/5)<1]))<.012))
E=np.zeros((R,R),np.float32); E[m]=ev; np.savez_compressed(S+'/headpos.npz',eye=GF(E,1)); print('eye texels',int((E>.3).sum()))
o=[]
for t in(np.asarray(Image.open(S+'/p0_a.png').convert('RGB')).astype(np.float32)/255,res):
    o.append(np.concatenate([view(np.radians(d),t)[0] for d in(0,-55,60,150)],1))
Image.fromarray((np.concatenate(o,0)*255).clip(0,255).astype(np.uint8)).save(S+'/face2.png'); print(time.time()-t0)
