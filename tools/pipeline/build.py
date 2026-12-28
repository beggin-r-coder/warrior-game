from scipy.spatial.transform import Slerp
from scipy.ndimage import gaussian_filter1d as G1
"""Rig + retarget + GLB writer.  build.py WORKDIR OUTDIR
 - moves the Tripo skeleton onto the clean prince / the unrigged enemy (joint fitting by limb slices)
 - transfers skin weights through a joint-space warp, adds skirt chains
 - retargets the CC0 Quaternius UAL clips (rest-pose aligned, foot IK, root motion on 'Root')"""
import sys,json,struct,os,pickle; W,OUT=sys.argv[1:3]; sys.path.insert(0,W)
import numpy as np
from glb import Glb
import clips,anatomy
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation as Rot
FPS=60
S=np.load(W+'/src.npz',allow_pickle=True); sn=[str(x) for x in S['names']]; sJ=S['J']*1.0214; sP=S['par']; sC=S['co']*1.0214; sW=S['W']
keep=[i for i,n in enumerate(sn) if not(n.endswith('_End') or n=='neutral_bone' or n.endswith('4'))]
ix={n:i for i,n in enumerate(sn)}
def align(a,b):
    a=a/np.linalg.norm(a); b=b/np.linalg.norm(b); v=np.cross(a,b); c=a@b
    if c<-.9999: return np.diag([-1,-1,1.])
    K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
def fit(C,name):
    J=sJ.copy()
    if name=='warrior': return J
    def cen(P,m): 
        q=P[m]; return (q.min(0)+q.max(0))/2
    for sd,g in(('Left',1),('Right',-1)):
        # arms: stretch in x from shoulder to finger tip, follow limb slice centres in y,z
        x0=abs(J[ix[sd+'Arm'],0]); tip_s=(sC[:,0]*g).max(); tip_t=(C[:,0]*g).max(); k=(tip_t-x0)/(tip_s-x0)
        def sl(P,x): 
            m=np.abs(P[:,0]*g-x)<.012; return cen(P,m)
        for n in ('ForeArm','Hand'):
            j=sJ[ix[sd+n]]; x=abs(j[0]); xt=x0+(x-x0)*k; J[ix[sd+n]]=j+sl(C,xt)-sl(sC,x); J[ix[sd+n],0]=g*xt
        dh=J[ix[sd+'Hand']]-sJ[ix[sd+'Hand']]
        tipc=lambda P,t:P[P[:,0]*g>t-.03].mean(0)
        e=tipc(C,tip_t)-tipc(sC,tip_s)
        for n in sn:
            if n.startswith(sd+'Hand') and n!=sd+'Hand':
                f=np.clip((abs(sJ[ix[n],0])-abs(sJ[ix[sd+'Hand'],0]))/(tip_s-abs(sJ[ix[sd+'Hand'],0])),0,1); J[ix[n]]=sJ[ix[n]]+dh*(1-f)+e*f
        def ls(P,y): return cen(P,(np.abs(P[:,1]-y)<.01)&(P[:,0]*g>0.01))
        for n,y in((sd+'Leg',.29),(sd+'Foot',.085)):
            d=ls(C,y)-ls(sC,y); d[1]=0; J[ix[n]]=sJ[ix[n]]+d
        d=ls(C,.02)-ls(sC,.02); d[1]=0
        for n in(sd+'ToeBase',sd+'Toe_End'): J[ix[n]]=sJ[ix[n]]+d
    hd=lambda P:cen(P,(P[:,1]>.9)&(P[:,1]<.95)); d=hd(C)-hd(sC); d[1]=0; J[ix['Head']]+=d*.5; J[ix['HeadTop_End']]+=d
    return J
def children(i): return [k for k in range(len(sn)) if sP[k]==i]
MAIN={'Hips':'Spine','Spine2':'Neck','LeftHand':'LeftHandMiddle1','RightHand':'RightHandMiddle1'}
def bdir(J,n):
    c=children(ix[n]); c=[ix[MAIN[n]]] if n in MAIN else c
    return J[c[0]]-J[ix[n]] if c else None
def warp(J):
    V=np.zeros_like(sC)
    for i,n in enumerate(sn):
        w=sW[:,i]
        if w.max()==0: continue
        a,b=bdir(sJ,n),bdir(J,n); R=np.eye(3); 
        if a is not None:
            R=align(a,b); u=a/np.linalg.norm(a); R=R@(np.eye(3)+(np.linalg.norm(b)/np.linalg.norm(a)-1)*np.outer(u,u))
        V+=w[:,None]*(J[i]+(sC-sJ[i])@R.T)
    return V
def transfer(C,N,J):
    V=warp(J); d,i=cKDTree(V).query(C,k=10); nn=S['no'][i]; f=np.clip((nn*N[:,None]).sum(-1),.05,1)**2/(d+1e-3)**2; f/=f.sum(1,keepdims=True)
    print(' transfer dist mean/max',d[:,0].mean().round(4),d[:,0].max().round(4)); return (sW[i]*f[...,None]).sum(1)
def adj(nv,tv):
    import scipy.sparse as sp
    e=np.concatenate([tv[:,[0,1]],tv[:,[1,2]],tv[:,[2,0]]]); A=sp.coo_matrix((np.ones(len(e)*2),(np.r_[e[:,0],e[:,1]],np.r_[e[:,1],e[:,0]])),shape=(nv,nv)).tocsr(); A.data[:]=1
    D=sp.diags(1/np.maximum(np.asarray(A.sum(1)).ravel(),1)); return D@A
def ray_hits(O,D,L,tris):  # any hit t in (eps,L) ; chunked moller-trumbore
    out=np.zeros(len(O),int); a=tris[:,0]; e1=tris[:,1]-a; e2=tris[:,2]-a
    for s in range(0,len(O),64):
        o=O[s:s+64,None]; d=D[s:s+64,None]; h=np.cross(d,e2[None]); det=(e1*h).sum(-1); inv=1/np.where(np.abs(det)<1e-12,1e-12,det)
        q=o-a; u=(q*h).sum(-1)*inv; r=np.cross(q,e1[None]); v=(d*r).sum(-1)*inv; t=(e2*r).sum(-1)*inv
        out[s:s+64]=((u>=0)&(v>=0)&(u+v<=1)&(t>.004)&(t<L[s:s+64,None])).sum(1)
    return out
ss=lambda x:(lambda u:u*u*(3-2*u))(np.clip(x,0,1))
BUILD={'warrior':dict(chest=.13,arm=.14,neck=.07,leg=.955,pivot=.114,pad=.6),'enemy1':dict(chest=.04,arm=.05,neck=.0,leg=.98,pivot=.114,pad=.5)}
def physique(name,C,J,wt,skp):
    """Shoulders. The transferred pivot sits on top of the arm, so a lowered arm swings into the ribs and drags the
    shoulder plate down with it. Put it on the arm's axis, further out, and let the plate ride on the collar bone.
    Then a sturdier build: broader chest and arms, slightly shorter legs."""
    b=BUILD[name]; wt=wt.copy(); xs=np.arange(.13,.40,.01); cy={}
    for sd,g in(('Left',1),('Right',-1)):
        c=[]
        for x in xs:
            m=(np.abs(C[:,0]*g-x)<.008)&(C[:,1]>.68); q=C[m]; q=q[np.abs(q[:,1]-np.median(q[:,1]))<.06]; c.append((q[:,1:].min(0)+q[:,1:].max(0))/2)
        c=np.array(c); bare=c[(xs>.17)&(xs<.2)].mean(0); c[xs<.17]=bare; cy[g]=c
        a,cl=ix[sd+'Arm'],ix[sd+'Shoulder']; print('  pivot',sd,J[a].round(3),'->',np.r_[g*b['pivot'],bare].round(3))
        J[a]=[g*b['pivot'],bare[0]+.004,bare[1]]
        up=C[:,1]-bare[0]; k=b['pad']*ss((up-.012)/.02)*ss((.195-C[:,0]*g)/.02)*(C[:,0]*g>0)
        mv=wt[:,a]*k; wt[:,a]-=mv; wt[:,cl]+=mv
    def shape(P):
        P=np.array(P,float); g=np.where(P[:,0]>=0,1,-1); x=np.abs(P[:,0]); y=P[:,1].copy()
        k=b['chest']*ss((y-.58)/.13)*(1-ss((y-.80)/.055))+b['neck']*ss((y-.80)/.055)*(1-ss((y-.87)/.03))
        f=b['arm']*ss((x-.12)/.04)*(1-ss((x-.33)/.05))*(y>.66)
        for i,sg in((1,1),(2,1)):
            ctr=np.where(g>0,np.interp(x,xs,cy[1][:,i-1]),np.interp(x,xs,cy[-1][:,i-1])); P[:,i]+=(P[:,i]-ctr)*f
        arm=ss((x-.10)/.03); k=k*(1-arm)+b['chest']*arm*(y>.66)
        P[:,0]=g*(x+k*np.minimum(x,.115)); P[:,2]*=1+.5*k*(1-arm)
        l=b['leg']; P[:,1]=np.where(P[:,1]<.48,P[:,1]*l,P[:,1]-.48*(1-l)); return P
    return shape(C),shape(J),wt,list(shape(np.array(skp)))
def hero(C,J,wt,part,tv):
    """The auto-rig puts the shoulder pivots on top of the arms; move them onto the arm axis. Rigid gear stays rigid:
    shoulder plates ride on the collar bone, the breastplate ignores the arms, boots ignore the other leg."""
    wt=wt.copy()
    for sd,g,arm in(('Left',1,9),('Right',-1,4)):
        q=C[(part==arm)&(np.abs(C[:,0]*g-.18)<.015)][:,1:]; m=(q.min(0)+q.max(0))/2; a,f,c=ix[sd+'Arm'],ix[sd+'ForeArm'],ix[sd+'Shoulder']
        print('  pivot',sd,J[a].round(3),'->',[g*.110,*m.round(3)]); J[a]=[g*.110,m[0]+.004,m[1]]
        t=part==2; mv=wt[t][:,a]*.7+wt[t][:,f]; wt[t,a]*=.3; wt[t,f]=0; wt[t,c]+=mv
    for p,o in((6,'Right'),(7,'Left')):
        t=part==p
        for b in('UpLeg','Leg','Foot','ToeBase','Toe_End'): wt[t,ix[('Left' if o=='Right' else 'Right')+b]]+=wt[t,ix[o+b]]; wt[t,ix[o+b]]=0
    # parts are separate shells: along every seam both sides must move as one, or the body gapes when it bends
    old=wt.copy()
    for a,b,R in((2,1,.030),(0,2,.022),(4,8,.022),(9,5,.022),(8,10,.016),(5,11,.016),(3,7,.025),(3,6,.025),(4,2,.014),(9,2,.014)):
        for x,y in((a,b),(b,a)):
            vx,vy=np.where(part==x)[0],np.where(part==y)[0]; d,i=cKDTree(C[vy]).query(C[vx],k=6); t=.5*ss(1-d[:,0]/R)
            if y==2 or x==2 and y in(4,9): t=np.where((C[vx,1]>.80)&(np.abs(C[vx,0])>.05),0,t)   # shoulder plates float over the arm
            f=1/(d+1e-3); f/=f.sum(1,keepdims=True); wt[vx]=(1-t)[:,None]*wt[vx]+t[:,None]*(old[vy[i]]*f[...,None]).sum(1)
    # the trousers are cut open under the skirt: keep that rim tucked to the pelvis when a thigh comes up
    _,u=np.unique(C.round(6),axis=0,return_inverse=True); u=u.ravel(); q=u[tv[part[tv[:,0]]==3]]; e,n=np.unique(np.sort(np.concatenate([q[:,[0,1]],q[:,[1,2]],q[:,[2,0]]]),1),axis=0,return_counts=True)
    rim=np.isin(u,e[n==1])&(C[:,1]>.33); v=np.where(part==3)[0]; d,_=cKDTree(C[rim]).query(C[v]); t=ss(1.15-d/.075)[:,None]; h=np.zeros(wt.shape[1]); h[ix['Hips']]=1
    wt[v]=wt[v]*(1-t)+h*t
    # baggy trousers would poke through the moving skirt: slim them a little where it covers them
    for sd,g in(('Left',1),('Right',-1)):
        a,b=J[ix[sd+'UpLeg']],J[ix[sd+'Leg']]; q=v[C[v,0]*g>0]; ax=a+((C[q]-a)@(b-a)/((b-a)@(b-a)))[:,None]*(b-a); C[q]+=(ax-C[q])*(.13*ss((C[q,1]-.29)/.06)*ss((np.abs(C[q,0])-.005)/.03))[:,None]
    return J,wt/wt.sum(1,keepdims=True)
COL,ROW=14,5
def skirt(C,tv,wt,J,A,ytop,ybot,cloth=None):
    hipl=['LeftUpLeg','RightUpLeg']; c=(J[ix[hipl[0]]]+J[ix[hipl[1]]])/2
    cand=np.where((C[:,1]<ytop)&(C[:,1]>ybot)&(np.abs(C[:,0])<.2))[0]
    axp=[]; 
    for s in('Left','Right'):
        a,b=J[ix[s+'UpLeg']],J[ix[s+'Leg']]; t=np.clip((a[1]-C[cand,1])/(a[1]-b[1]),-.3,1.1)[:,None]; axp.append(a+(b-a)*t)
    dl=np.linalg.norm(C[cand]-axp[0],axis=1); dr=np.linalg.norm(C[cand]-axp[1],axis=1); tgt=np.where((dl<dr)[:,None],axp[0],axp[1])
    D=tgt-C[cand]; L=np.linalg.norm(D,axis=1); D/=L[:,None]
    T=C[tv]; T=T[(T[:,:,1].min(1)<ytop+.02)&(T[:,:,1].max(1)>ybot-.02)]
    hit=ray_hits(C[cand],D,L,T)
    sk=np.zeros(len(C)); sk[cand]=(hit>=1)
    # strictly between the legs in front/behind is always cloth
    for _ in range(6): sk=(A@sk)*.7+sk*.3
    sk=np.clip((sk-.35)/.3,0,1); sk[(C[:,1]<ybot)]=0
    if cloth is not None: sk=cloth.astype(float)   # segmented model: no guessing
    f=np.clip((ytop-C[:,1])/.05,0,1); f=f*f*(3-2*f); sk*=f
    # cloth grid: COL columns around the body, ROW rows from belt to hem; every vertex follows its four nearest grid points
    v=C-c; ang=np.arctan2(v[:,0],v[:,2]); rad=np.hypot(v[:,0],v[:,2]); u=(ang/(2*np.pi)%1)*COL; h=np.clip((ytop-C[:,1])/(ytop-ybot),0,1)*(ROW-1)
    c0=np.floor(u).astype(int)%COL; fu=u-np.floor(u); r0=np.minimum(np.floor(h).astype(int),ROW-2); fr=h-r0; W2=np.zeros((len(C),COL*ROW)); k=np.arange(len(C))
    for a,wa in((c0,1-fu),((c0+1)%COL,fu)):
        for b,wb in((r0,1-fr),(r0+1,fr)): np.add.at(W2,(k,a*ROW+b),wa*wb)
    m=sk>.5; R=np.full((COL,ROW),np.nan)
    for a in range(COL):
        for b in range(ROW):
            q=m&(np.abs((u-a+COL/2)%COL-COL/2)<.6)&(np.abs(h-b)<.5)
            if q.sum()>4: R[a,b]=np.median(rad[q])
    for b in range(ROW-2,-1,-1):   # rows without any cloth copy the row below
        if np.isnan(R[:,b]).all(): R[:,b]=R[:,b+1]
    for b in range(ROW):
        g=~np.isnan(R[:,b]); R[:,b]=np.interp(np.arange(COL),np.flatnonzero(g),R[g,b],period=COL) if g.any() else R[:,b-1]
    pos=[np.array([c[0]+np.sin(2*np.pi*a/COL)*R[a,b],ytop-(ytop-ybot)*b/(ROW-1),c[2]+np.cos(2*np.pi*a/COL)*R[a,b]]) for a in range(COL) for b in range(ROW)]
    print(' skirt verts',int(m.sum()),'grid radius top/hem',np.round(R[:,0].mean(),3),np.round(R[:,-1].mean(),3))
    return sk,W2,pos
EDGE={'Slash3':(0,.2,.46,-175)}   # cuts drawn with the back of the blade: turn the wrist until t1, back to normal at t2, degrees about the blade
RUN={'Run':(.62,4.7,14.),'Sprint':(.79,6.3,9.)}   # the sprint is animated for 8 m/s: stride scale, speed it is meant for, degrees more upright
CLIPS=[('Run',1,'Sprint_Loop',1,1),('Sprint',1,'Sprint_Loop',1,1), # sword work is artist-made (no free capture of a trained swordsman exists); everything else is motion capture, see clips.py
('Guard',1,'Sword_Idle',1,0),('Slash1',2,'Sword_Regular_A+Sword_Regular_A_Rec',0,0),('Slash2',2,'Sword_Regular_B+Sword_Regular_B_Rec',0,0),('Slash3',2,'Sword_Regular_C',0,0),
('Heavy',2,'Sword_Heavy_Combo',0,0),('Dash',2,'Sword_Dash',0,0),('Stab',1,'Sword_Attack',0,0),('Hook',2,'Melee_Hook+Melee_Hook_Rec',0,0),('KnockBack',2,'Hit_Knockback',0,0),('GetUp',2,'LayToIdle',0,0),
('Block',2,'Sword_Block',0,0),('GuardBreak',2,'Idle_Shield_Break',0,0),('SlideStart',2,'Slide_Start',0,0),('SlideExit',2,'Slide_Exit',0,0)]
UAL={1:Glb(W+'/ual1.glb'),2:Glb(W+'/ual2.glb')}
MAP={'Hips':'pelvis','Spine':'spine_01','Spine1':'spine_02','Spine2':'spine_03','Neck':'neck_01','Head':'Head'}
for s,q in(('Left','l'),('Right','r')):
    MAP.update({s+'Shoulder':'clavicle_'+q,s+'Arm':'upperarm_'+q,s+'ForeArm':'lowerarm_'+q,s+'Hand':'hand_'+q,s+'UpLeg':'thigh_'+q,s+'Leg':'calf_'+q,s+'Foot':'foot_'+q,s+'ToeBase':'ball_'+q})
    for f in('Thumb','Index','Middle','Ring','Pinky'):
        for k in'123': MAP[s+'Hand'+f+k]=f.lower()+'_0'+k+'_'+q
def frame(d,up):
    d=d/np.linalg.norm(d); s=np.cross(up,d); s/=np.linalg.norm(s); return np.stack([s,np.cross(d,s),d],1)
def restalign(g,J):
    P=g.rest_pos; gi=lambda n:g.names.index(n); A={}
    for n,m in MAP.items():
        kids=[k for k in range(len(sn)) if sP[k]==ix[n] and sn[k] in MAP]
        if n in('LeftHand','RightHand'):
            s=n; a=lambda X,Y:frame(X,Y)
            td=J[ix[s+'Middle1']]-J[ix[s]]; tu=J[ix[s+'Index1']]-J[ix[s+'Pinky1']]
            sd=P[gi(MAP[s+'Middle1'])]-P[gi(MAP[s])]; su=P[gi(MAP[s+'Index1'])]-P[gi(MAP[s+'Pinky1'])]
            A[n]=frame(sd,su)@frame(td,tu).T
        elif n in('Hips','Spine','Spine1','Spine2','Neck','Head','LeftShoulder','RightShoulder'): A[n]=np.eye(3)
        elif n.endswith('Foot') or n.endswith('ToeBase'):
            # keep sole flat: yaw only
            f=n.replace('ToeBase','Foot'); t=f.replace('Foot','ToeBase'); a=J[ix[t]]-J[ix[f]]; b=P[gi(MAP[t])]-P[gi(MAP[f])]; a=a*[1,0,1]; b=b*[1,0,1]; A[n]=align(a,b)
        elif kids: A[n]=align(J[kids[0]]-J[ix[n]],P[gi(MAP[sn[kids[0]]])]-P[gi(m)])
        else: A[n]=A[sn[sP[ix[n]]]]
    return A
def ual_pose(g,c):
    return g.sample(c,FPS)
def legik(Rw,hips,T,ni,rest):
    """two-bone IK: feet to the ankle targets T[side], knees keep their direction"""
    for sd in T:
        a,b,f=ni[sd+'UpLeg'],ni[sd+'Leg'],ni[sd+'Foot']; Hj=hips+Rw[:,ni['Hips']]@(rest[a]-rest[ni['Hips']])
        u=rest[b]-rest[a]; v=rest[f]-rest[b]; l1,l2=np.linalg.norm(u),np.linalg.norm(v)
        for k in range(len(Rw)):
            d=T[sd][k]-Hj[k]; L=np.linalg.norm(d); L2=min(L,(l1+l2)*.998); L2=max(L2,abs(l1-l2)+.01); e=d/L
            kn=Rw[k,a]@u; pole=kn-e*(kn@e)
            if np.linalg.norm(pole)<.02:  # nearly straight: bend towards hip-forward
                fw=Rw[k,ni['Hips']]@np.array([0,0,1.]); pole=pole+(fw-e*(fw@e))*.1
            pole/=np.linalg.norm(pole); ca=(l1*l1+L2*L2-l2*l2)/(2*l1*L2); sa=np.sqrt(max(0,1-ca*ca))
            kp=e*ca*l1+pole*sa*l1; an=e*L2
            Rw[k,a]=align(Rw[k,a]@u,kp)@Rw[k,a]; Rw[k,b]=align(Rw[k,b]@v,an-kp)@Rw[k,b]
# Hit reactions, built on the guard stance: torso (pitch, twist, roll), head extra, arm fling (deg), hips shift (m), backward travel, steps
REACT={ # + pitch folds forward, + twist turns to the character's left
'HitA':((-10,46,-16),(-6,26,-8),30,(.07,-.07,-.12),.34,2,.72),'HitB':((-10,-46,16),(-6,-26,8),30,(-.07,-.07,-.12),.34,2,.72),
'HitGut':((44,8,0),(16,0,0),-14,(0,-.13,-.24),.38,2,.8),'HitUp':((-34,14,-5),(-26,0,0),46,(0,-.03,-.04),.4,2,.78),
'Stagger':((-30,30,-12),(-18,14,0),52,(0,-.1,-.12),1.15,4,1.3)}
def reactions(out,names,par,rest,ni):
    g=out['Guard']; L0=Rot.from_quat(g['q'][0]).as_matrix(); h0=g['hips'][0]; B=np.empty((len(names),3,3)); P0=np.empty((len(names),3))
    for i in range(len(names)):
        B[i]=L0[i] if par[i]<0 else B[par[i]]@L0[i]; P0[i]=0 if par[i]<0 else (h0 if names[i]=='Hips' else P0[par[i]]+B[par[i]]@(rest[i]-rest[par[i]]))
    ss=lambda x:(lambda u:u*u*(3-2*u))(np.clip(x,0,1))
    for nm,(tor,hd,arm,hp,back,ns,T) in REACT.items():
        n=int(T*FPS)+1; t=np.arange(n)/FPS; big=nm=='Stagger'
        e=np.interp(t,[0,.05,.2 if not big else .45,T*.92],[0,1,.88,0]); e=G1(e,1.5,mode='nearest'); e[0]=0; Rw=np.tile(B,(n,1,1,1)); eu=lambda a,w:Rot.from_euler('yxz',np.outer(w,[a[1],a[0],a[2]]),degrees=True).as_matrix()
        wob=e if not big else e*(1+.35*np.sin(t*13))
        for i,m in enumerate(names):
            w={'Hips':.18,'Spine':.42,'Spine1':.7}.get(m); up=par[i]
            chain=m; 
            while w is None:
                if chain in('Spine2','LeftUpLeg','RightUpLeg','Root') or chain.startswith('Skirt'): w=1. if chain=='Spine2' else 0.
                else: chain=names[par[names.index(chain)]]
            A=eu(tor,wob*w); Rw[:,i]=A@Rw[:,i]
            c=m; head=False; side=0
            while c!='Root':
                if c in('Neck','Head'): head=True
                if c=='LeftArm': side=1
                if c=='RightArm': side=-1
                c=names[par[names.index(c)]]
            if head: Rw[:,i]=eu(hd,wob*(.4 if m=='Neck' else 1))@Rw[:,i]
            if side: Rw[:,i]=eu((-arm*.35,0,arm*side),np.roll(wob,2)*(np.arange(n)>1))@Rw[:,i]
        Rw=follow(Rw,names,par,False)
        root=np.zeros((n,3)); root[:,2]=-back*ss(t/(T*.62)); root[:,2]=G1(root[:,2],1,mode='nearest'); root-=root[0]
        hips=h0+np.outer(G1(e,2,mode='nearest')-G1(e,2,mode='nearest')[0],hp); F={}
        first='Left' if tor[1]>0 else 'Right'; other='Right' if first=='Left' else 'Left'; seg=T*.62/ns
        for sd in('Left','Right'):
            z=np.zeros(n); y=np.zeros(n); cur=0.
            for k in range(ns):
                if (first if k%2==0 else other)!=sd: continue
                goal=-back if k>=ns-2 else -back*min(1,(k+1.6)/ns); a=.02+k*seg*.92; u=(t-a)/(seg*1.15); m=(u>0)&(u<1); z=np.where(u>0,cur+(goal-cur)*ss(u),z); y=np.where(m,.09*np.sin(np.pi*np.clip(u,0,1)),y); cur=goal
            f=P0[ni[sd+'Foot']]+0*t[:,None]; f=f+np.stack([0*t,y,z],1)-root; F[sd]=f
        legik(Rw,hips,F,ni,rest)
        Rl=np.stack([Rw[:,i] if par[i]<0 else Rw[:,par[i]].transpose(0,2,1)@Rw[:,i] for i in range(len(names))],1); q=Rot.from_matrix(Rl.reshape(-1,3,3)).as_quat().reshape(n,-1,4)
        for k in range(1,n): fl=(q[k]*q[k-1]).sum(-1)<0; q[k][fl]*=-1
        out[nm]=dict(t=t,q=q,hips=hips,root=root,loop=0,speed=0)
SPRING={'Spine':7.5,'Spine1':7,'Spine2':6.5,'Neck':5,'Head':4.5,'Shoulder':6.5,'Arm':6.5,'ForeArm':6,'Hand':5}   # Hz
def follow(Rw,names,par,loop):
    """Overlapping action: each upper-body joint chases its key pose on a slightly under-damped spring, looser towards
    the hand. Swings whip, stops overshoot and settle, held poses stay alive. Input is read ahead so hits keep their time."""
    n=len(Rw); o=Rw.copy(); sub=4; dt=1/(FPS*sub); L={}
    for i,m in enumerate(names):
        if par[i]>=0: L[i]=Rw[:,par[i]].transpose(0,2,1)@Rw[:,i]
    for i,m in enumerate(names):
        f=SPRING.get(m.replace('Left','').replace('Right',''))
        if f:
            w=2*np.pi*f; z=.68; ahead=.034; sl=Slerp(np.arange(n)/FPS,Rot.from_matrix(L[i])); T=(n-1)/FPS
            u=np.arange((n-1)*sub+1)*dt+ahead; Q=sl(u%T if loop else np.clip(u,0,T))
            x=Q[0] if loop else sl(0.); v=np.zeros(3); res=[]
            for lap in range(2 if loop else 1):
                res=[]
                for k in range(n):
                    if k or lap:
                        for j in range(sub):
                            e=(Q[max(k-1,0)*sub+j+1]*x.inv()).as_rotvec(); v=v+(w*w*e-2*z*w*v)*dt; x=Rot.from_rotvec(v*dt)*x
                    res.append(x.as_matrix())
            L[i]=np.array(res)
            if loop: # close
                d=Rot.from_matrix(L[i][0]@L[i][-1].T).as_rotvec(); L[i]=np.array([Rot.from_rotvec(d*k/(n-1)).as_matrix()@L[i][k] for k in range(n)])
    for i in range(len(names)):
        if par[i]>=0: o[:,i]=o[:,par[i]]@L[i]
    return o
def sample2(g,cl):
    """'A+B' plays B after A, root motion continued"""
    out=None
    for c in cl.split('+'):
        R,P,t=g.sample(c,FPS); ri=g.names.index('root')
        if out is None: out=[R,P,t]; continue
        P=P+(out[1][-1:,ri:ri+1]-P[:1,ri:ri+1])*[1,0,1]; out=[np.concatenate([out[0],R[1:]]),np.concatenate([out[1],P[1:]]),np.concatenate([out[2],out[2][-1]+t[1:]])]
    return out
DUTY={'Run':.26,'Sprint':.22}      # share of the stride a foot spends on the ground
def plant(a,nm,stride,names,par,rest):
    """The drawn feet glide with the body when they touch down. Lock the ball of each foot to the floor at exactly the travel speed
    for its stance, roll over it, and bend the swing so that it leaves and lands with matching speed."""
    ni={x:i for i,x in enumerate(names)}; K=len(a['q']); n=(K-1)//2; Rl=Rot.from_quat(a['q'][:n].reshape(-1,4)).as_matrix().reshape(n,len(names),3,3); Rw=np.empty_like(Rl); Pw=np.zeros((n,len(names),3)); hips=a['hips'][:n].copy()
    for i in range(len(names)):
        Rw[:,i]=Rl[:,i] if par[i]<0 else Rw[:,par[i]]@Rl[:,i]
        if par[i]>=0: Pw[:,i]=hips if names[i]=='Hips' else Pw[:,par[i]]+Rw[:,par[i]]@(rest[i]-rest[par[i]])
    F={}
    for sd in('Left','Right'):
        f,b=ni[sd+'Foot'],ni[sd+'ToeBase']; T=Pw[:,b].copy(); er=np.minimum(T[:,1]-rest[b][1],Pw[:,f][:,1]-rest[f][1]); low=np.where(er<er.min()+.045)[0]; ph=np.angle(np.exp(2j*np.pi*low/n).mean())%(2*np.pi)*n/(2*np.pi)
        w=int(round(DUTY[nm]*n)); k0=int(round(ph-w/2)); k=np.arange(k0,k0+w+1); m=k%n; z=T[m,2]; v=stride/n; line=(np.arange(w+1)-w/2)*-v; line-=.05                 # lands just ahead of the body, pushes off far behind it
        new=T.copy(); new[m,2]=line; new[m,1]=T[m,1]-er[m]; new[m,0]=T[m,0].mean()
        # swing: the drawn path, bent only near lift-off and landing so that position and speed match there
        s=np.arange(1,n-w); u=(s/(n-w))[:,None]; j=(k0+w+s)%n; i0,i1=(k0+w)%n,k0%n; g=lambda i:(T[(i+1)%n]-T[(i-1)%n])/2; h=.45*(n-w)
        def fade(x,d,sl): x=np.clip(x,0,1)[:,None]; return (2*x**3-3*x**2+1)*d+(x**3-2*x**2+x)*sl*h
        s0,s1=np.array([0,0,-v])-g(i0),-(np.array([0,0,-v])-g(i1)); s0[1]=s1[1]=0
        new[j]=T[j]+fade(s/h,new[i0]-T[i0],s0)+fade((n-w-s)/h,new[i1]-T[i1],s1); top=line[0]+.07; new[j,2]=np.where(new[j,2]>top-.05,top-.05*np.exp(-(new[j,2]-top+.05)/.05),new[j,2])
        lift=np.sin(np.pi*u[:,0])*.03; new[j,1]=np.maximum(new[j,1],rest[b][1]+lift)
        F[sd]=new-Rw[:,f]@(rest[b]-rest[f]); F[sd][:,1]+=np.maximum(rest[f][1]-F[sd][:,1],0)
        reach=np.linalg.norm(F[sd]-hips-Rw[:,ni['Hips']]@(rest[ni[sd+'UpLeg']]-rest[ni['Hips']]),axis=1); print('   plant',nm,sd,'frames',k0,w,'z %.2f..%.2f'%(line[0],line[-1]),'reach %.2f of %.2f'%(reach.max(),np.linalg.norm(rest[ni[sd+'Leg']]-rest[ni[sd+'UpLeg']])+np.linalg.norm(rest[f]-rest[ni[sd+'Leg']])))
    legik(Rw,hips,F,ni,rest)
    for i in range(len(names)): Rl[:,i]=Rw[:,i] if par[i]<0 else Rw[:,par[i]].transpose(0,2,1)@Rw[:,i]
    q=Rot.from_matrix(Rl.reshape(-1,3,3)).as_quat().reshape(n,-1,4); q=np.concatenate([q,q,q[:1]])
    for k in range(1,K): e=(q[k]*q[k-1]).sum(-1)<0; q[k][e]*=-1
    a['q']=q
def retarget(J,H,names,par,rest,only=None):
    out_name=globals()['out']; out={}; g1=UAL[1]; A=restalign(g1,J)
    th=lambda P,a:np.linalg.norm
    src_leg=g1.rest_pos[g1.names.index('thigh_l')][1]-g1.rest_pos[g1.names.index('foot_l')][1]
    tl=(J[ix['LeftUpLeg']][1]-J[ix['LeftFoot']][1])*H; s=tl/src_leg; dy=J[ix['LeftFoot']][1]*H-s*g1.rest_pos[g1.names.index('foot_l')][1]
    ni={n:i for i,n in enumerate(names)}
    # sword grip pose (local) from Sword_Idle for the right hand
    R0,_,_=g1.sample('Sword_Idle',FPS); gi1=g1.names.index
    grip={}
    for n in names:
        if n.startswith('RightHand') and n!='RightHand':
            pn=names[par[ni[n]]]; w=lambda m:R0[0,gi1(MAP[m])]@g1.rest_rot[gi1(MAP[m])].T@A[m]
            grip[n]=w(pn).T@w(n)
    RL,_,_=g1.sample('Idle_Loop',FPS); left={}   # relaxed left hand
    for n in names:
        if n.startswith('LeftHand') and n!='LeftHand':
            pn=names[par[ni[n]]]; w=lambda m:RL[0,gi1(MAP[m])]@g1.rest_rot[gi1(MAP[m])].T@A[m]
            left[n]=w(pn).T@w(n)
    pickle.dump((J,names,None,par,rest),open(f'{W}/rig_{out_name}.pkl','wb')); out.update(clips.for_build(f'{W}/rig_{out_name}.pkl',H,{**grip,**left}))
    for c in CLIPS:
        nm,gk,cl,loop,inpl=c; g=UAL[gk]; gi=g.names.index; R,P,t=sample2(g,cl); K=len(t)
        root=P[:,gi('root')].copy(); vel=(root[-1]-root[0])/t[-1]; rr=root-root[0]
        P=P-root[:,None]*[1,0,1] if nm!='Vault' else P-root[:,None]
        Rw=np.zeros((K,len(names),3,3)); Rw[:]=np.eye(3)
        for n in names:
            if n in MAP: Rw[:,ni[n]]=R[:,gi(MAP[n])]@g.rest_rot[gi(MAP[n])].T@A[n]
        for n in names:
            if n in grip: Rw[:,ni[n]]=Rw[:,par[ni[n]]]@grip[n]
        mid=(P[:,gi('thigh_l')]+P[:,gi('thigh_r')])/2*s+[0,dy,0]
        if nm not in('Block','BlockHold'):
            Rw=follow(Rw,names,par,loop); mid=mid if loop else G1(mid,2.4,axis=0,mode='nearest')
        if nm in RUN:
            stp,_,upr=RUN[nm]; P=P.copy(); P[:,gi('foot_l'),2]*=stp; P[:,gi('foot_r'),2]*=stp; B=Rot.from_euler('x',-upr,degrees=True).as_matrix()
            for n in names:
                if not any(x in n for x in('Root','Leg','Foot','Toe')): Rw[:,ni[n]]=B@Rw[:,ni[n]]
            mid[:,1]=mid[:,1].mean()+(mid[:,1]-mid[:,1].mean())*.7+.03     # shorter strides: taller, less bounce
        if nm in EDGE:
            t0,t1,t2,deg=EDGE[nm]; w=1-np.clip((t-t1)/(t2-t1),0,1); w=w*w*(3-2*w); z=Rw[:,ni['RightHand'],:,2]; B=Rot.from_rotvec(z*(np.radians(deg)*w)[:,None]).as_matrix()
            for n in names:
                if n.startswith('RightHand'): Rw[:,ni[n]]=B@Rw[:,ni[n]]
        offm=(rest[ni['LeftUpLeg']]+rest[ni['RightUpLeg']])/2-rest[ni['Hips']]
        hips=mid-(Rw[:,ni['Hips']]@offm)
        legik(Rw,hips,{sd:G1(P[:,gi('foot_'+q)]*s+[0,dy,0],1.5,axis=0,mode='nearest') if not loop else P[:,gi('foot_'+q)]*s+[0,dy,0] for sd,q in(('Left','l'),('Right','r'))},ni,rest)
        if nm in RUN:
            clips.carry(names,par,rest,Rw,loop=True)
            for n in names:
                if n in grip: Rw[:,ni[n]]=Rw[:,par[ni[n]]]@grip[n]
        for i,n in enumerate(names):
            if n.startswith('Skirt'): Rw[:,i]=Rw[:,ni['Hips']]
        Rl=np.empty_like(Rw)
        for i in range(len(names)): Rl[:,i]=Rw[:,i] if par[i]<0 else Rw[:,par[i]].transpose(0,2,1)@Rw[:,i]
        q=Rot.from_matrix(Rl.reshape(-1,3,3)).as_quat().reshape(K,-1,4)
        for k in range(1,K):
            fl=(q[k]*q[k-1]).sum(-1)<0; q[k][fl]*=-1
        if nm in RUN:
            # normalise to 1 s per cycle, two cycles like the captured gaits, that starts with the left foot furthest forward -> phase-locked blends
            n=K-1; d=[(Rw[k,ni['Hips']].T@(hips[k]+Rw[k,ni['LeftUpLeg']]@(rest[ni['LeftLeg']]-rest[ni['LeftUpLeg']])+Rw[k,ni['LeftLeg']]@(rest[ni['LeftFoot']]-rest[ni['LeftLeg']])-hips[k]))[2] for k in range(n)]
            k0=int(np.argmax(d)); o=[(k0+k)%n for k in range(n)]+[k0]; q=q[o]; hips=hips[o]
            for k in range(1,K): 
                fl=(q[k]*q[k-1]).sum(-1)<0; q[k][fl]*=-1
            stride=np.linalg.norm(vel)*s*t[-1]*RUN[nm][0]; print('  GAIT',nm,(round(float(stride),3),RUN[nm][1])); q=np.concatenate([q[:-1],q]); hips=np.concatenate([hips[:-1],hips]); K=len(q); t=np.linspace(0,2,K)
        if nm=='Block':
            h=9; out['BlockHold']=dict(t=np.array([0,1.]),q=q[[h,h]],hips=hips[[h,h]],root=np.zeros((2,3)),loop=1,speed=0)
        out[nm]=dict(t=t,q=q,hips=hips,root=np.zeros((K,3)) if inpl else rr*s*[1,0,1],loop=loop,speed=float(np.linalg.norm(vel)*s) if inpl else 0)
        if nm in RUN: out[nm]['stride']=float(stride)
    reactions(out,names,par,rest,ni)
    for k in out: anatomy.fix(out[k],names,par,rest)
    for k in RUN: plant(out[k],k,out[k]['stride'],names,par,rest)
    print('  worst pronation',sorted(((round(a['pron'+s]),k,s) for k,a in out.items() for s in('Left','Right')),reverse=True)[:6])
    return out
class Writer:
    def __init__(s): s.b=bytearray(); s.v=[]; s.a=[]
    def add(s,x,ty,ct,target=None,mm=False):
        while len(s.b)%4: s.b.append(0)
        x=np.ascontiguousarray(x); v={'buffer':0,'byteOffset':len(s.b),'byteLength':x.nbytes}
        if target: v['target']=target
        s.v.append(v); s.b+=x.tobytes(); a={'bufferView':len(s.v)-1,'componentType':ct,'count':len(x),'type':ty}
        if mm: a['min']=np.atleast_1d(x.min(0)).tolist(); a['max']=np.atleast_1d(x.max(0)).tolist()
        s.a.append(a); return len(s.a)-1
meta={}
def finish():
    an=retarget(J,H,names,par,rest); anims=[]; tip={}
    for nm,a in an.items():
        ti=w.add(a['t'].astype('<f4'),'SCALAR',5126,None,True); smp=[];ch=[]; t1=w.add(np.zeros(1,'<f4'),'SCALAR',5126,None,True)
        def tr(node,path,val,ty):
            if np.abs(val-val[0]).max()<2e-4:   # constant track: one key
                smp.append({'input':t1,'output':w.add(val[:1].astype('<f4'),ty,5126),'interpolation':'STEP'}); ch.append({'sampler':len(smp)-1,'target':{'node':node,'path':path}}); return
            smp.append({'input':ti,'output':w.add(val.astype('<f4'),ty,5126),'interpolation':'LINEAR'}); ch.append({'sampler':len(smp)-1,'target':{'node':node,'path':path}})
        tr(0,'translation',a['root'],'VEC3'); tr(names.index('Hips'),'translation',a['hips']-rest[0],'VEC3')
        for i,n in enumerate(names):
            if n!='Root' and not n.startswith('Skirt') and n not in anatomy.TW: tr(i,'rotation',a['q'][:,i],'VEC4')
        anims.append({'name':nm+('-loop' if a['loop'] else ''),'samplers':smp,'channels':ch})
        # weapon tip speed profile for hit windows
        K=len(a['t']); Rw=[None]*len(names); Pw=[None]*len(names)
        for i in range(len(names)):
            L=Rot.from_quat(a['q'][:,i]).as_matrix(); o=nodes[i]['translation']
            if par[i]<0: Rw[i]=L; Pw[i]=a['root']
            else: Rw[i]=Rw[par[i]]@L; Pw[i]=Pw[par[i]]+(Rw[par[i]]@np.array(o) if i!=names.index('Hips') else a['hips'])
        r=names.index('RightHand'); 
        up=(rest[names.index('RightHandIndex1')]-rest[names.index('RightHandPinky1')]); up/=np.linalg.norm(up)
        tp=Pw[r]+Rw[r]@(up*.95); sp=np.linalg.norm(np.diff(tp,axis=0),axis=1)*FPS
        tip[nm]=[int(x) for x in sp]; meta.setdefault(out,{})[nm]={'len':round(float(a['t'][-1]),3),'speed':round(a['speed'],3),'root':a['root'][-1].round(3).tolist()}
    j={'asset':{'version':'2.0','generator':'warrior pipeline'},'scene':0,'scenes':[{'nodes':[nb+1]}],'nodes':nodes,'meshes':[{'name':out,'primitives':[{'attributes':att,'indices':q,'material':m} for m,q in enumerate(idx)]}],
      'materials':[{'name':out+x,'pbrMetallicRoughness':{'roughnessFactor':.8,'metallicFactor':0}} for x in('','_head')[:len(idx)]],'skins':[{'joints':list(range(len(names))),'inverseBindMatrices':sk_ibm,'skeleton':0}],'animations':anims,'accessors':w.a,'bufferViews':w.v,'buffers':[{'byteLength':len(w.b)}]}
    js=json.dumps(j,separators=(',',':')).encode(); js+=b' '*(-len(js)%4); w.b+=b'\0'*(-len(w.b)%4)
    open(f'{OUT}/{out}.glb','wb').write(struct.pack('<III',0x46546C67,2,28+len(js)+len(w.b))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(w.b),0x004E4942)+bytes(w.b))

for name,out,H,yt,yb in(('persian','prince',1.80/.98,.525,.31),('enemy1','raider',1.92,.50,.30)):
    if len(sys.argv)>3 and sys.argv[3]!=out: continue   # optional third argument: build one character only
    cache=f'{W}/geo_{out}.pkl'
    if os.path.exists(cache):
        J,names,base,par,rest,w,att,idx,sk_ibm,nodes,nb=pickle.load(open(cache,'rb')); finish(); continue
    M=np.load(f'{W}/{name}.npz'); C=M['co'].astype(float); N=M['no'].astype(float); tv=M['lv'][M['tri']].reshape(-1,3); print(name)
    own='W' in M.files   # segmented hero: his own joints and skin weights
    if own:
        mn=[str(x) for x in M['names']]; o=[mn.index(n) if n in mn else 0 for n in sn]; J=M['J'][o].astype(float); wt=M['W'][:,o]*np.array([n in mn for n in sn]); part=M['part']
    else: J=fit(C,name)
    for n in('LeftArm','LeftForeArm','LeftHand','LeftLeg','LeftFoot','RightHand','RightFoot','Head'): print('  ',n,sJ[ix[n]].round(3),J[ix[n]].round(3))
    A=adj(len(C),tv)
    if own:
        sk,skw,skp=skirt(C,tv,wt,J,A,yt,yb,part==1); J,wt=hero(C,J,wt,part,tv)
    else:
        wt=transfer(C,N,J)
        for _ in range(2): wt=.5*wt+.5*(A@wt)
        sk,skw,skp=skirt(C,tv,wt,J,A,yt,yb); C,J,wt,skp=physique(name,C,J,wt,skp)
    names=['Root']+[sn[i] for i in keep]; order=['Root']; 
    def go(n):
        order.append(n); [go(m) for m in names if m!='Root' and sP[ix[m]]==ix[n]]
    go('Hips'); base=order[:]; names=base+[f'Skirt{a}_{b}' for a in range(COL) for b in range(ROW)]+anatomy.TW
    par=[-1]+[names.index(sn[sP[ix[n]]]) if sP[ix[n]]>=0 and sn[sP[ix[n]]] in names else 0 for n in base[1:]]
    par+=[names.index('Hips')]*(COL*ROW)+[names.index(n[:-3]) for n in anatomy.TW]
    rest=np.array([[0,0,0.]]+[J[ix[n]] for n in base[1:]]+skp+[J[ix[n[:-3]]] for n in anatomy.TW])*H
    full=np.zeros((len(C),len(names)))
    for i,n in enumerate(sn):
        m=n
        while m not in names: m=sn[sP[ix[m]]] if sP[ix[m]]>=0 else 'Hips'
        full[:,names.index(m)]+=wt[:,i]
    full*=(1-sk)[:,None]; full[:,len(base):len(base)+COL*ROW]+=skw*sk[:,None]
    # roll of the arm bones fades in along the limb: Tw0 none, Tw1 half, the bone itself all of it
    for n,e in(('LeftArm','LeftForeArm'),('RightArm','RightForeArm'),('LeftForeArm','LeftHand'),('RightForeArm','RightHand')):
        a,b=J[ix[n]],J[ix[e]]; t=np.clip(((C-a)@(b-a)/((b-a)@(b-a))-.04)/.84,0,1)*2; i=names.index(n); W0=full[:,i].copy(); f=np.clip(t,0,1),np.clip(t-1,0,1)
        full[:,names.index(n+'Tw0')]=W0*(1-f[0]); full[:,names.index(n+'Tw1')]=W0*(f[0]-f[1]); full[:,i]=W0*f[1]
    ji=np.argsort(-full,1)[:,:4]; jw=np.take_along_axis(full,ji,1); jw/=jw.sum(1,keepdims=True)
    # unify corners by (vertex,uv)
    lv=M['lv'][M['tri']]; uv=M['uv'][M['tri']]; key=np.concatenate([lv[:,None].astype(np.float64),np.round(uv.astype(np.float64),5)],1)
    _,fi,inv=np.unique(key,axis=0,return_index=True,return_inverse=True); vv=lv[fi]; inv=inv.ravel()
    w=Writer(); att={'POSITION':w.add((C[vv]*H).astype('<f4'),'VEC3',5126,34962,True),'NORMAL':w.add(N[vv].astype('<f4'),'VEC3',5126,34962),'TEXCOORD_0':w.add(np.stack([uv[fi][:,0],1-uv[fi][:,1]],1).astype('<f4'),'VEC2',5126,34962),
      'JOINTS_0':w.add(ji[vv].astype('<u2'),'VEC4',5123,34962),'WEIGHTS_0':w.add(jw[vv].astype('<f4'),'VEC4',5126,34962)}
    hd=(part[M['lv'][M['tri']]].reshape(-1,3)[:,0]==0) if own else np.zeros(len(inv)//3,bool)      # surface 1: head, with its own texture
    idx=[w.add(inv.reshape(-1,3)[q].ravel().astype('<u4'),'SCALAR',5125,34963) for q in(~hd,hd) if q.any()]; print(' verts',len(vv),'tris',len(inv)//3,'bones',len(names))
    ibm=np.tile(np.eye(4),(len(names),1,1)); ibm[:,:3,3]=-rest; sk_ibm=w.add(ibm.transpose(0,2,1).reshape(-1,16).astype('<f4'),'MAT4',5126)
    nodes=[{'name':n,'translation':(rest[i]-(rest[par[i]] if par[i]>=0 else 0)).tolist()} for i,n in enumerate(names)]
    for i,p in enumerate(par):
        if p>=0: nodes[p].setdefault('children',[]).append(i)
    nb=len(nodes); nodes+=[{'name':'Body','mesh':0,'skin':0},{'name':'Armature','children':[0,nb]}]
    pickle.dump((J,names,base,par,rest,w,att,idx,sk_ibm,nodes,nb),open(cache,'wb')); finish()
for o in meta: print(o,{k:(v['len'],v['root'][0],v['root'][2]) for k,v in meta[o].items()})
