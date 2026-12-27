"""Bakes motion capture onto the game skeleton: rest alignment, canonical heading, root motion,
floor + foot-contact clean-up (pin the ball of the foot, 2-bone IK), loop extraction and closing."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np,pickle,functools
from mocap import bvh,px
from scipy.spatial.transform import Rotation as Rot
from scipy.ndimage import gaussian_filter1d as G1
S=os.environ.get('MOCAP',os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','mocap'))
def al(a,b):
    a=a/np.linalg.norm(a);b=b/np.linalg.norm(b);v=np.cross(a,b);c=a@b
    if c<-.9999: return np.diag([-1,-1,1.])
    K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]);return np.eye(3)+K+K@K/(1+c)
def alv(a,b): # batched
    a=a/np.linalg.norm(a,axis=-1,keepdims=True);b=b/np.linalg.norm(b,axis=-1,keepdims=True);v=np.cross(a,b);c=(a*b).sum(-1);K=np.zeros(a.shape[:-1]+(3,3))
    K[...,0,1]=-v[...,2];K[...,0,2]=v[...,1];K[...,1,0]=v[...,2];K[...,1,2]=-v[...,0];K[...,2,0]=-v[...,1];K[...,2,1]=v[...,0]
    return np.eye(3)+K+K@K/np.maximum(1+c,1e-6)[...,None,None]
CM={'Hips':'Hips','Spine':'LowerBack','Spine1':'Spine','Spine2':'Spine1','Neck':'Neck','Head':'Head'}
PM={'Hips':'Hips','Spine':'Spine','Spine1':'Chest','Spine2':'UpperChest','Neck':'Neck','Head':'Head'}
for s in('Left','Right'):
    CM.update({s+x:s+x for x in('Shoulder','Arm','ForeArm','Hand','UpLeg','Leg','Foot','ToeBase')})
    PM.update({s+'Shoulder':s+'Shoulder',s+'Arm':s+'UpperArm',s+'ForeArm':s+'LowerArm',s+'Hand':s+'Hand',s+'UpLeg':s+'UpperLeg',s+'Leg':s+'LowerLeg',s+'Foot':s+'Foot',s+'ToeBase':s+'Toes'})
KID={'Arm':'ForeArm','ForeArm':'Hand','Hand':'HandMiddle1','UpLeg':'Leg','Leg':'Foot','Foot':'ToeBase'}
MAIN=list(CM)
class Rig:
    def __init__(r,pkl,H):
        J,r.names,base,r.par,r.rest=pickle.load(open(pkl,'rb'))[:5]; r.ni={n:i for i,n in enumerate(r.names)}; r.H=H
        p=lambda n:r.rest[r.ni[n]]; r.p=p; r.leg=np.linalg.norm(p('LeftLeg')-p('LeftUpLeg'))+np.linalg.norm(p('LeftFoot')-p('LeftLeg')); r.pxC=None
    def fk(r,Rw,hips):
        P=np.zeros(Rw.shape[:2]+(3,)); h=r.ni['Hips']; P[:,h]=hips
        for i in range(h+1,len(r.names)):
            u=r.par[i]
            if u>0: P[:,i]=P[:,u]+Rw[:,u]@(r.rest[i]-r.rest[u])
        return P
    def world_cmu(r,d):
        I=d['names'].index; Rw={}
        for n,m in CM.items():
            A=np.eye(3)
            for k,v in KID.items():
                for sd in('Left','Right'):
                    if n==sd+k:
                        a=r.p(sd+v)-r.p(n); b=d['rest'][I(sd+{'HandMiddle1':'HandIndex1'}.get(v,v))]-d['rest'][I(m)]
                        if k=='Foot': a=a*[1,0,1]; b=b*[1,0,1]
                        A=al(a,b)
            Rw[n]=d['G'][:,I(m)]@A
        for sd in('Left','Right'): Rw[sd+'ToeBase']=d['G'][:,I(sd+'ToeBase')]@al((r.p(sd+'ToeBase')-r.p(sd+'Foot'))*[1,0,1],(d['rest'][I(sd+'ToeBase')]-d['rest'][I(sd+'Foot')])*[1,0,1])
        sl=np.linalg.norm(d['rest'][I('LeftLeg')]-d['rest'][I('LeftUpLeg')])+np.linalg.norm(d['rest'][I('LeftFoot')]-d['rest'][I('LeftLeg')]); s=r.leg/sl
        mid=(d['P'][:,I('LeftUpLeg')]+d['P'][:,I('RightUpLeg')])/2*s; off=(r.p('LeftUpLeg')+r.p('RightUpLeg'))/2-r.p('Hips')
        return Rw,mid-Rw['Hips']@off
    def calib(r):
        if r.pxC is None:
            acc={n:np.zeros((3,3)) for n in MAIN}; r.resid={}; st=[]
            for t in('02_01','02_07','02_08','127_03','135_02','141_14'):
                a,_=r.world_cmu(load_cmu(t)); d=px(f'{S}/pxcmu/{t}.json.gz'); n=min(len(d['G']),len(a['Hips'])); st.append((a,d,n))
                yaw=lambda R:np.arctan2(R[:,0,2],R[:,2,2])
                # the other bake turned takes to a common heading: align by mean hip yaw difference
                dy=yaw(a['Hips'][:n])-yaw(d['G'][:n,0]); q=np.angle(np.exp(1j*dy).mean()); Y=Rot.from_euler('y',q).as_matrix(); d['G']=Y@d['G']
                for m in MAIN: acc[m]+=(d['G'][:n,d['names'].index(PM[m])].transpose(0,2,1)@a[m][:n]).sum(0)
            r.pxC={}
            for m in MAIN:
                u,_,v=np.linalg.svd(acc[m]); r.pxC[m]=u@np.diag([1,1,np.linalg.det(u@v)])@v
                r.resid[m]=[round(float(np.degrees(np.median(Rot.from_matrix((d['G'][:n,d['names'].index(PM[m])]@r.pxC[m]).transpose(0,2,1)@a[m][:n]).magnitude())))) for a,d,n in st]
        return r.pxC
    def world_px(r,d):
        C=r.calib(); Rw={n:d['G'][:,d['names'].index(PM[n])]@C[n] for n in MAIN}
        # this source rests its collar bones ~34 deg lower than our skeleton: centre them on the rest pose, keep the motion
        for sd in('Left','Right'):
            c=Rw['Spine2']; rel=c.transpose(0,2,1)@Rw[sd+'Shoulder']; m=Rot.from_matrix(rel).mean().as_matrix(); Rw[sd+'Shoulder']=c@rel@m.T
        return Rw,d['hips']*(r.p('Hips')[1]/.945)
@functools.lru_cache(None)
def load_cmu(t): return bvh(f'{S}/cmuB/{t}.bvh')
def path_px(t): return f'{S}/accad/{t}.json.gz' if t.startswith('Male') else f'{S}/style100/{t.split("_")[0]}/{t}.json.gz'
@functools.lru_cache(None)
def load_px(t): return px(path_px(t))
def world(r,t):
    a,b=t.split(':'); R,h=(r.world_cmu(load_cmu(b)) if a=='cmu' else r.world_px(load_px(b)))
    Rw=np.zeros((len(h),len(r.names),3,3)); Rw[:]=np.eye(3)
    for i,n in enumerate(r.names):
        if n in R: Rw[:,i]=R[n]
        elif r.par[i]>=0 and i>0: Rw[:,i]=Rw[:,r.par[i]]
    return clear_arms(r,Rw),h.copy()
def clear_arms(r,Rw,lo=17.,soft=7.):
    """Actors in thin suits let the arms hang against the ribs; an armoured chest is wider. Hanging upper arms keep a minimum angle."""
    C=Rw[:,r.ni['Spine2']]
    for sd,s in(('Left',1),('Right',-1)):
        a=r.ni[sd+'Arm']; d=np.einsum('kji,kj->ki',C,Rw[:,a]@(r.rest[r.ni[sd+'ForeArm']]-r.rest[a])); d/=np.linalg.norm(d,axis=1,keepdims=True)
        th=np.degrees(np.arctan2(d[:,0]*s,-d[:,1])); w=np.clip((-d[:,1]-.35)/.35,0,1); w=w*w*(3-2*w)
        add=G1(soft*np.log1p(np.exp(np.clip((lo-th)/soft,-30,30)))*w,2,mode='nearest')
        R=C@Rot.from_euler('z',(add*s)[:,None],degrees=True).as_matrix()@C.transpose(0,2,1)
        for i in range(len(r.names)):
            j=i
            while j>0 and j!=a: j=r.par[j]
            if j==a: Rw[:,i]=R@Rw[:,i]
    return Rw
def mirror(r,Rw,h):
    M=np.diag([-1,1,1.]); sw=lambda n:n.replace('Left','#').replace('Right','Left').replace('#','Right') if n[0] in'LR' and n!='Root' else n
    return (M@Rw@M)[:,[r.ni.get(sw(n),i) for i,n in enumerate(r.names)]],h*[-1,1,1]
def heading(Rw,r): # facing from hips+chest
    f=Rw[:,r.ni['Hips'],:,2]+Rw[:,r.ni['Spine2'],:,2]; return np.arctan2(f[:,0],f[:,2])
def ik(r,Rw,hips,sd,T):
    a,b,f=(r.ni[sd+x] for x in('UpLeg','Leg','Foot')); h=r.ni['Hips']; Hj=hips+Rw[:,h]@(r.rest[a]-r.rest[h]); u=r.rest[b]-r.rest[a]; v=r.rest[f]-r.rest[b]; l1,l2=np.linalg.norm(u),np.linalg.norm(v)
    d=T-Hj; L=np.linalg.norm(d,axis=1); m=(l1+l2); k=.96*m # soft limit so the knee never pops straight
    Ls=np.where(L>k,k+(m*.995-k)*(1-np.exp(-(L-k)/(m*.995-k))),L); Ls=np.maximum(Ls,abs(l1-l2)+.02); e=d/L[:,None]
    kn=Rw[:,a]@u; pole=kn-e*(kn*e).sum(1,keepdims=True); fw=Rw[:,h,:,2]; fw=fw-e*(fw*e).sum(1,keepdims=True); pl=np.linalg.norm(pole,axis=1,keepdims=True); pole=pole+fw*np.clip((.06-pl)/.06,0,1)*.06
    pole/=np.linalg.norm(pole,axis=1,keepdims=True); ca=np.clip((l1*l1+Ls**2-l2*l2)/(2*l1*Ls),-1,1); sa=np.sqrt(1-ca*ca); kp=e*(ca*l1)[:,None]+pole*(sa*l1)[:,None]
    Ra=alv(kn,kp)@Rw[:,a]; Rb=alv(Rw[:,b]@v,e*Ls[:,None]-kp)@Rw[:,b]; Rw[:,a]=Ra; Rw[:,b]=Rb
def ground(r,P,sd): return np.minimum(P[:,r.ni[sd+'Foot'],1]-r.p(sd+'Foot')[1],P[:,r.ni[sd+'ToeBase'],1]-r.p(sd+'ToeBase')[1])
def lock(r,Rw,h,vmax=.45,hmax=.06,blend=7,fps=60):
    """pin the ball of the foot while it is planted; clamp penetration; IK"""
    P=r.fk(Rw,h); con={}; tg={}
    for sd in('Left','Right'):
        toe=P[:,r.ni[sd+'ToeBase']]; ank=P[:,r.ni[sd+'Foot']]; g=ground(r,P,sd); v=np.linalg.norm(np.gradient(G1(toe,1.5,axis=0),axis=0),axis=1)*fps
        c=(v<vmax)&(g<hmax); c=np.convolve(c,np.ones(5),'same')>2.5; off=np.zeros_like(toe); w=np.zeros(len(c)); i=0; segs=[]
        while i<len(c):
            if not c[i]: i+=1; continue
            j=i
            while j<len(c) and c[j]: j+=1
            if j-i>=4: segs.append((i,j))
            i=j
        for i,j in segs:
            m=np.median(toe[i:j],axis=0); m=m.copy(); m[1]=r.p(sd+'ToeBase')[1]
            off[i:j]=m-toe[i:j]
        # interpolate offsets smoothly through swing phases
        idx=[k for i,j in segs for k in range(i,j)]
        if idx:
            idx=np.array(idx); full=np.stack([np.interp(np.arange(len(c)),idx,off[idx,k]) for k in range(3)],1); d=np.abs(np.arange(len(c))[:,None]-idx[None]).min(1); w=np.clip(1-d/ (blend*2.5),0,1); w=w*w*(3-2*w)
            full=np.where((d>0)[:,None],full,off); full=G1(full,1.2,axis=0); T=ank+full*w[:,None]
        else: T=ank.copy()
        pen=np.minimum(np.minimum(T[:,1]-r.p(sd+'Foot')[1],T[:,1]+(toe-ank)[:,1]-r.p(sd+'ToeBase')[1]),0); T[:,1]-=G1(pen,1.) if len(pen)>8 else pen
        tg[sd]=T; con[sd]=c
    for sd in tg: ik(r,Rw,h,sd,tg[sd])
    return con
def smooth(Rw,s):
    if s<=0: return Rw
    q=Rot.from_matrix(Rw.reshape(-1,3,3)).as_quat().reshape(Rw.shape[0],-1,4)
    for k in range(1,len(q)): f=(q[k]*q[k-1]).sum(-1)<0; q[k][f]*=-1
    q=G1(q,s,axis=0,mode='nearest'); q/=np.linalg.norm(q,axis=-1,keepdims=True); return Rot.from_quat(q.reshape(-1,4)).as_matrix().reshape(Rw.shape)
def bake(r,src,t0=0,t1=None,mir=False,face='start',turn=0,lk=True,sm=.8,floor=None,rs=8,vmax=.45,pad=12):
    Rw,h=world(r,src); a=max(0,int(t0*60)); b=min(len(h),int((t1 or 1e9)*60)+1); A=max(0,a-pad); B=min(len(h),b+pad); Rw=Rw[A:B]; h=h[A:B]; a-=A; b-=A
    if mir: Rw,h=mirror(r,Rw,h)
    Rw=smooth(Rw,sm); h=G1(h,sm,axis=0,mode='nearest') if sm else h; hd=np.unwrap(heading(Rw,r))
    y={'start':lambda:hd[a],'end':lambda:hd[b-1],'mean':lambda:hd[a:b].mean(),'path':lambda:np.arctan2(*(h[b-1]-h[a])[[0,2]]),'raw':lambda:0}[face]() if isinstance(face,str) else hd[a+int(face*60)]
    Y=Rot.from_euler('y',-y+np.radians(turn)).as_matrix(); Rw=Y@Rw; h=h@Y.T; h=h-h[a]*[1,0,1]
    P=r.fk(Rw,h); g=np.minimum(ground(r,P,'Left'),ground(r,P,'Right')); h[:,1]-=np.percentile(g[a:b],15) if floor is None else floor
    con=lock(r,Rw,h,vmax=vmax) if lk else {}
    root=G1(h,rs,axis=0,mode='nearest')*[1,0,1] if rs else h*[1,0,1]
    return dict(R=Rw[a:b],h=h[a:b],root=root[a:b]-root[a],con={k:v[a:b] for k,v in con.items()},off=root[a])
HL=['Hips','Spine','Spine2','Neck','Head']
def view(r,clips,out,step=.1,cols=16,yaw=.6,cell=110,maxr=3):
    from PIL import Image,ImageDraw
    c,s=np.cos(yaw),np.sin(yaw); V=np.array([[c,0,s],[0,1,0],[-s,0,c]]); rows=[]; 
    for nm,b in clips:
        P=r.fk(b['R'],b['h']); ts=range(0,len(P),max(1,int(step*60))); ts=list(ts)[:cols*maxr]; R=-(-len(ts)//cols); im=Image.new('RGB',(cols*cell,R*cell+14),'#fff'); d=ImageDraw.Draw(im); d.rectangle([0,0,cols*cell,13],fill='#ddd'); d.text((3,1),nm,fill='#000')
        for k,f in enumerate(ts):
            p=P[f]; o=((k%cols+.5)*cell,(k//cols+.93)*cell+14); hip=p[r.ni['Hips']]@V.T; z=cell*.42; q=lambda v:(o[0]+((v@V.T)[0]-hip[0])*z,o[1]-((v@V.T)[1])*z)
            d.line([o[0]-40,o[1],o[0]+40,o[1]],fill='#ccc'); N=lambda n:q(p[r.ni[n]])
            for sd,co in(('Left','#1b7'),('Right','#d22')):
                d.line([N('Hips'),N(sd+'UpLeg'),N(sd+'Leg'),N(sd+'Foot'),N(sd+'ToeBase')],fill=co,width=3); d.line([N('Spine2'),N(sd+'Arm'),N(sd+'ForeArm'),N(sd+'Hand')],fill=co,width=3)
                if b['con'] and b['con'][sd][f]: e=N(sd+'ToeBase'); d.ellipse([e[0]-3,e[1]-3,e[0]+3,e[1]+3],fill='#00f')
            d.line([N(n) for n in HL],fill='#222',width=3); H=r.ni['RightHand']; g=p[H]+b['R'][f,H]@np.array([-.085,-.035,0]); d.line([q(g),q(g+b['R'][f,H]@np.array([0,0,.95]))],fill='#80f',width=2)
            d.text((k%cols*cell+2,k//cols*cell+16),f'{f/60:.2f}',fill='#06c')
        rows.append(im)
    o=Image.new('RGB',(cols*cell,sum(i.height for i in rows)));y=0
    for i in rows: o.paste(i,(0,y));y+=i.height
    o.save(out)
