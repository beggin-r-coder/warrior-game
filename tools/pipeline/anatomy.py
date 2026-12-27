"""Anatomical clean-up of every baked clip. Retargeting between rigs leaves turns in the wrong joints: knees that twist,
elbows that wring, a back that folds at one vertebra. The world direction of all limbs is kept, only the roll of the bones
and the split between neighbouring joints change:
  spine  one even curve from hips to chest        neck  shared by neck and head, limited
  knee   pure hinge, its plane sets the thigh's roll    elbow  hinge plane sets the upper arm's roll
  wrist  its twist is forearm pronation           ankle, wrist, neck  soft limits
Forearm and upper arm roll is spread along the limb by the *Tw helper bones (weights in build.py, driven by game/scripts/twist.gd)."""
import numpy as np
from scipy.spatial.transform import Rotation as Rot
from scipy.ndimage import gaussian_filter1d as G1
TW=[s+b+k for s in('Left','Right') for b in('Arm','ForeArm') for k in('Tw0','Tw1')]
def ss(x): x=np.clip(x,0,1); return x*x*(3-2*x)
def unit(v): return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-9)
def rotv(ax,a): return Rot.from_rotvec(ax*a[:,None]).as_matrix()
def signed(a,b,ax): return np.arctan2((np.cross(a,b)*ax).sum(1),(a*b).sum(1))
def soft(x,l): k=.65*l; a=np.abs(x); return np.where(a<k,x,np.sign(x)*(k+(l-k)*(1-np.exp(-(a-k)/(l-k)))))
def split(R,ax):
    """R = swing * twist about the (rest) limb axis"""
    q=Rot.from_matrix(R).as_quat(); d=q[:,:3]@ax; t=2*np.arctan2(d,q[:,3]); t=(t+np.pi)%(2*np.pi)-np.pi; T=Rot.from_rotvec(ax*t[:,None]).as_matrix(); return R@T.transpose(0,2,1),t
def join(S,ax,t): return S@Rot.from_rotvec(ax*t[:,None]).as_matrix()
def cap(S,l): v=Rot.from_matrix(S).as_rotvec(); a=np.linalg.norm(v,axis=1); return Rot.from_rotvec(v*(soft(a,l)/np.maximum(a,1e-6))[:,None]).as_matrix()
def hinge(R,a,b,ax,loop):
    """roll angles that turn the hinge axis `ax` of both bones into the plane normal of the bend (a, b: limb directions)"""
    n=np.cross(a,b); s=np.linalg.norm(n,axis=1); w=ss((s-.17)/.33); cur=R[0]@ax; mode='wrap' if loop else 'nearest'
    p=unit(cur-a*(cur*a).sum(1,keepdims=True)); f=signed(p,unit(n),a); f=np.where(np.abs(f)>2.2,0,f); w=np.where(np.abs(f)>2.2,0,w); f=np.unwrap(np.where(w>.01,f,0))
    if len(f)<4: return f*w
    g=G1(w,3,mode=mode); f=G1(f*w,3,mode=mode)/np.maximum(g,.12); return soft(f,1.75)
def fix(a,names,par,rest):
    ni={n:i for i,n in enumerate(names)}; q=a['q']; K=len(q); N=len(names); L=Rot.from_quat(q.reshape(-1,4)).as_matrix().reshape(K,N,3,3); W=np.empty_like(L)
    for i,n in enumerate(names):
        if n in TW or n.startswith('Skirt'): L[:,i]=np.eye(3)
        W[:,i]=L[:,i] if par[i]<0 else W[:,par[i]]@L[:,i]
    I=lambda n:ni[n]; d=lambda a_,b_:unit(rest[I(b_)]-rest[I(a_)]); T=lambda M:M.transpose(0,2,1); lp=bool(a['loop'])
    h,s0,s1,s2=(I(x) for x in('Hips','Spine','Spine1','Spine2')); v=Rot.from_matrix(T(W[:,h])@W[:,s2]).as_rotvec()
    for i,f in((s0,.32),(s1,.66)): W[:,i]=W[:,h]@Rot.from_rotvec(v*f).as_matrix()
    for sd in('Left','Right'):
        u,l,f=I(sd+'UpLeg'),I(sd+'Leg'),I(sd+'Foot'); X=np.array([1.,0,0]); ru,rl=d(sd+'UpLeg',sd+'Leg'),d(sd+'Leg',sd+'Foot'); toe=I(sd+'ToeBase'); tl=T(W[:,f])@W[:,toe]
        du,dl=W[:,u]@ru,W[:,l]@rl; W[:,u]=rotv(du,hinge([W[:,u]],du,dl,X,lp))@W[:,u]
        S,t=split(T(W[:,h])@W[:,u],ru); W[:,u]=W[:,h]@join(S,ru,soft(t,1.0))                # hips turn out about 55 deg, no more
        S,t=split(T(W[:,u])@W[:,l],rl); W[:,l]=W[:,u]@join(S,rl,soft(t,.16))
        S,t=split(T(W[:,l])@W[:,f],rl); W[:,f]=W[:,l]@join(cap(S,.98),rl,soft(t,.62)); W[:,toe]=W[:,f]@tl
        u,l,f=I(sd+'Arm'),I(sd+'ForeArm'),I(sd+'Hand'); X=np.array([0,-1. if sd=='Left' else 1.,0]); ru,rl=d(sd+'Arm',sd+'ForeArm'),d(sd+'ForeArm',sd+'Hand')
        fing={i:T(W[:,f])@W[:,i] for i,n in enumerate(names) if n.startswith(sd+'Hand') and i!=f}
        du,dl=W[:,u]@ru,W[:,l]@rl; W[:,u]=rotv(du,hinge([W[:,u]],du,dl,X,lp))@W[:,u]
        S,t=split(T(W[:,l])@W[:,f],rl); W[:,l]=join(W[:,l],rl,t*.9)                          # wrist twist is pronation
        W[:,f]=W[:,l]@join(cap(S if 0 else split(T(W[:,l])@W[:,f],rl)[0],1.25),rl,soft(t*.1,.4))
        S,t=split(T(W[:,u])@W[:,l],rl); a['pron'+sd]=np.degrees(np.abs(t).max())
        for i,M in fing.items(): W[:,i]=W[:,f]@M
    c,n,hd=I('Spine2'),I('Neck'),I('Head'); Y=np.array([0,1.,0]); S,t=split(T(W[:,c])@W[:,hd],Y); R=join(cap(S,.75),Y,soft(t,1.05)); v=Rot.from_matrix(R).as_rotvec(); W[:,n]=W[:,c]@Rot.from_rotvec(v*.46).as_matrix(); W[:,hd]=W[:,c]@R
    for i in range(N): L[:,i]=W[:,i] if par[i]<0 else (np.eye(3) if names[i] in TW else T(W[:,par[i]])@W[:,i])
    q=Rot.from_matrix(L.reshape(-1,3,3)).as_quat().reshape(K,N,4)
    for k in range(1,K): e=(q[k]*q[k-1]).sum(-1)<0; q[k][e]*=-1
    a['q']=q; return a
