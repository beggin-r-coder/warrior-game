"""Rig + retarget + GLB writer.  build.py WORKDIR OUTDIR
 - moves the Tripo skeleton onto the clean prince / the unrigged enemy (joint fitting by limb slices)
 - transfers skin weights through a joint-space warp, adds skirt chains
 - retargets the CC0 Quaternius UAL clips (rest-pose aligned, foot IK, root motion on 'Root')"""
import sys,json,struct,os; W,OUT=sys.argv[1:3]; sys.path.insert(0,W)
import numpy as np
from glb import Glb
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation as Rot
FPS=30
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
PAN={'SkirtF':0,'SkirtL':90,'SkirtB':180,'SkirtR':-90}
def skirt(C,tv,wt,J,A,ytop,ybot):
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
    f=np.clip((ytop-C[:,1])/.05,0,1); f=f*f*(3-2*f); sk*=f
    ang=np.degrees(np.arctan2(C[:,0]-c[0],C[:,2]-c[2])*1.0)
    ex=[]
    for n,a0 in PAN.items():
        d=np.abs((ang-a0+180)%360-180); ex.append(np.clip(1-(d-18)/54,0,1) if n in('SkirtF','SkirtB') else np.clip(1-(d-18)/54,0,1))
    P=np.stack(ex,1); P/=np.maximum(P.sum(1,keepdims=True),1e-6)
    ymid=(ytop+ybot)/2-.0; lo=np.clip((ymid+.03-C[:,1])/.06,0,1)[:,None]
    W2=np.empty((len(C),8)); W2[:,0::2]=P*(1-lo); W2[:,1::2]=P*lo
    print(' skirt verts',int((sk>.5).sum()),'of',len(cand))
    # joint positions
    pos=[]
    R=.085
    for n,a0 in PAN.items():
        v=np.array([np.sin(np.radians(a0)),0,np.cos(np.radians(a0))]); m=(sk>.5)&(np.abs((ang-a0+180)%360-180)<20)
        r=np.median(((C[m]-c)*v).sum(1)) if m.sum()>5 else R
        pos+= [np.array([c[0],ytop,c[2]])+v*r*.9, np.array([c[0],ymid,c[2]])+v*r]
    return sk,W2,pos
CLIPS=[ # out, file, src, loop, inplace, [t0,t1], opts
('Idle',1,'Idle_Loop',1,1),('CombatIdle',1,'Sword_Idle',1,1),('Walk',1,'Walk_Loop',1,1),('Jog',1,'Jog_Fwd_Loop',1,1),('Sprint',1,'Sprint_Loop',1,1),
('Roll',1,'Roll',0,0),('AtkA',2,'Sword_Regular_A',0,0),('AtkARec',2,'Sword_Regular_A_Rec',0,0),('AtkB',2,'Sword_Regular_B',0,0),('AtkBRec',2,'Sword_Regular_B_Rec',0,0),('AtkC',2,'Sword_Regular_C',0,0),
('Heavy',2,'Sword_Heavy_Combo',0,0),('Dash',2,'Sword_Dash',0,0),('Thrust',1,'Sword_Attack',0,0),('Block',2,'Sword_Block',0,0),
('HitChest',1,'Hit_Chest',0,0),('HitHead',1,'Hit_Head',0,0),('Knockback',2,'Hit_Knockback',0,0),('GetUp',2,'LayToIdle',0,0),('Stagger',2,'Idle_Shield_Break',0,0),('Death',1,'Death01',0,0),
('SlideStart',2,'Slide_Start',0,0),('SlideExit',2,'Slide_Exit',0,0),('JumpStart',2,'NinjaJump_Start',0,0),('JumpAir',2,'NinjaJump_Idle_Loop',1,1),('JumpLand',2,'NinjaJump_Land',0,0),
('Hook',2,'Melee_Hook',0,0),('HookRec',2,'Melee_Hook_Rec',0,0),('ShieldBash',2,'Shield_OneShot',0,0),('Vault',2,'ClimbUp_1m',0,0),('Taunt',2,'Chest_Open',0,0),('Scratch',2,'Zombie_Scratch',0,0),('ZWalk',2,'Zombie_Walk_Fwd_Loop',1,1),('Chop',2,'TreeChopping_Loop',0,0)]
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
def retarget(J,H,names,par,rest,only=None):
    out={}; g1=UAL[1]; A=restalign(g1,J)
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
    for c in CLIPS:
        nm,gk,cl,loop,inpl=c; g=UAL[gk]; gi=g.names.index; R,P,t=g.sample(cl,FPS); K=len(t)
        root=P[:,gi('root')].copy(); vel=(root[-1]-root[0])/t[-1]; rr=root-root[0]
        P=P-root[:,None]*[1,0,1] if nm!='Vault' else P-root[:,None]
        Rw=np.zeros((K,len(names),3,3)); Rw[:]=np.eye(3)
        for n in names:
            if n in MAP: Rw[:,ni[n]]=R[:,gi(MAP[n])]@g.rest_rot[gi(MAP[n])].T@A[n]
        for n in names:
            if n in grip: Rw[:,ni[n]]=Rw[:,par[ni[n]]]@grip[n]
        mid=(P[:,gi('thigh_l')]+P[:,gi('thigh_r')])/2*s+[0,dy,0]
        offm=(rest[ni['LeftUpLeg']]+rest[ni['RightUpLeg']])/2-rest[ni['Hips']]
        hips=mid-(Rw[:,ni['Hips']]@offm)
        for sd,q in(('Left','l'),('Right','r')):
            a,b,f=ni[sd+'UpLeg'],ni[sd+'Leg'],ni[sd+'Foot']
            Hj=hips+Rw[:,ni['Hips']]@(rest[a]-rest[ni['Hips']]); T=P[:,gi('foot_'+q)]*s+[0,dy,0]
            u=rest[b]-rest[a]; v=rest[f]-rest[b]; l1,l2=np.linalg.norm(u),np.linalg.norm(v)
            for k in range(K):
                d=T[k]-Hj[k]; L=np.linalg.norm(d); L2=min(L,(l1+l2)*.998); L2=max(L2,abs(l1-l2)+.01); e=d/L
                kn=Rw[k,a]@u; pole=kn-e*(kn@e)
                if np.linalg.norm(pole)<.02:  # nearly straight: bend towards hip-forward
                    fw=Rw[k,ni['Hips']]@np.array([0,0,1.]); pole=pole+(fw-e*(fw@e))*.1
                pole/=np.linalg.norm(pole); ca=(l1*l1+L2*L2-l2*l2)/(2*l1*L2); sa=np.sqrt(max(0,1-ca*ca))
                kp=e*ca*l1+pole*sa*l1; an=e*L2
                Rw[k,a]=align(Rw[k,a]@u,kp)@Rw[k,a]; Rw[k,b]=align(Rw[k,b]@v,an-kp)@Rw[k,b]
        for i,n in enumerate(names):
            if n.startswith('Skirt'): Rw[:,i]=Rw[:,ni['Hips']]
        Rl=np.empty_like(Rw)
        for i in range(len(names)): Rl[:,i]=Rw[:,i] if par[i]<0 else Rw[:,par[i]].transpose(0,2,1)@Rw[:,i]
        q=Rot.from_matrix(Rl.reshape(-1,3,3)).as_quat().reshape(K,-1,4)
        for k in range(1,K):
            fl=(q[k]*q[k-1]).sum(-1)<0; q[k][fl]*=-1
        if nm in('Walk','Jog','Sprint'):
            # normalise to a 1 s cycle that starts with the left foot furthest forward -> phase-locked blends
            n=K-1; d=[(Rw[k,ni['Hips']].T@(hips[k]+Rw[k,ni['LeftUpLeg']]@(rest[ni['LeftLeg']]-rest[ni['LeftUpLeg']])+Rw[k,ni['LeftLeg']]@(rest[ni['LeftFoot']]-rest[ni['LeftLeg']])-hips[k]))[2] for k in range(n)]
            k0=int(np.argmax(d)); o=[(k0+k)%n for k in range(n)]+[k0]; q=q[o]; hips=hips[o]
            for k in range(1,K): 
                fl=(q[k]*q[k-1]).sum(-1)<0; q[k][fl]*=-1
            stride=np.linalg.norm(vel)*s*t[-1]; print('  stride',nm,round(float(stride),3),'len',t[-1].round(3)); t=t/t[-1]
        if nm=='Block':
            h=9; out['BlockHold']=dict(t=np.array([0,1.]),q=q[[h,h]],hips=hips[[h,h]],root=np.zeros((2,3)),loop=1,speed=0)
        out[nm]=dict(t=t,q=q,hips=hips,root=np.zeros((K,3)) if inpl else rr*s*[1,0,1],loop=loop,speed=float(np.linalg.norm(vel)*s) if inpl else 0)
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
for name,out,H,yt,yb in(('warrior','prince',1.80,.505,.345),('enemy1','raider',1.92,.50,.30)):
    M=np.load(f'{W}/{name}.npz'); C=M['co'].astype(float); N=M['no'].astype(float); tv=M['lv'][M['tri']].reshape(-1,3); print(name)
    J=fit(C,name)
    for n in('LeftArm','LeftForeArm','LeftHand','LeftLeg','LeftFoot','RightHand','RightFoot','Head'): print('  ',n,sJ[ix[n]].round(3),J[ix[n]].round(3))
    wt=transfer(C,N,J); A=adj(len(C),tv)
    for _ in range(2): wt=.5*wt+.5*(A@wt)
    sk,skw,skp=skirt(C,tv,wt,J,A,yt,yb)
    names=['Root']+[sn[i] for i in keep]; order=['Root']; 
    def go(n):
        order.append(n); [go(m) for m in names if m!='Root' and sP[ix[m]]==ix[n]]
    go('Hips'); base=order[:]; names=base+[f'{p}{k}' for p in PAN for k in(1,2)]
    par=[-1]+[names.index(sn[sP[ix[n]]]) if sP[ix[n]]>=0 and sn[sP[ix[n]]] in names else 0 for n in base[1:]]
    for p in PAN: par+= [names.index('Hips'),names.index(p+'1')]
    rest=np.array([[0,0,0.]]+[J[ix[n]] for n in base[1:]]+skp)*H
    full=np.zeros((len(C),len(names)))
    for i,n in enumerate(sn):
        m=n
        while m not in names: m=sn[sP[ix[m]]] if sP[ix[m]]>=0 else 'Hips'
        full[:,names.index(m)]+=wt[:,i]
    full*=(1-sk)[:,None]; full[:,len(base):]+=skw*sk[:,None]
    ji=np.argsort(-full,1)[:,:4]; jw=np.take_along_axis(full,ji,1); jw/=jw.sum(1,keepdims=True)
    # unify corners by (vertex,uv)
    lv=M['lv'][M['tri']]; uv=M['uv'][M['tri']]; key=np.concatenate([lv[:,None].astype(np.float64),np.round(uv.astype(np.float64),5)],1)
    _,fi,inv=np.unique(key,axis=0,return_index=True,return_inverse=True); vv=lv[fi]; inv=inv.ravel()
    w=Writer(); att={'POSITION':w.add((C[vv]*H).astype('<f4'),'VEC3',5126,34962,True),'NORMAL':w.add(N[vv].astype('<f4'),'VEC3',5126,34962),'TEXCOORD_0':w.add(np.stack([uv[fi][:,0],1-uv[fi][:,1]],1).astype('<f4'),'VEC2',5126,34962),
      'JOINTS_0':w.add(ji[vv].astype('<u2'),'VEC4',5123,34962),'WEIGHTS_0':w.add(jw[vv].astype('<f4'),'VEC4',5126,34962)}
    idx=w.add(inv.astype('<u4'),'SCALAR',5125,34963); print(' verts',len(vv),'tris',len(inv)//3,'bones',len(names))
    ibm=np.tile(np.eye(4),(len(names),1,1)); ibm[:,:3,3]=-rest; sk_ibm=w.add(ibm.transpose(0,2,1).reshape(-1,16).astype('<f4'),'MAT4',5126)
    nodes=[{'name':n,'translation':(rest[i]-(rest[par[i]] if par[i]>=0 else 0)).tolist()} for i,n in enumerate(names)]
    for i,p in enumerate(par):
        if p>=0: nodes[p].setdefault('children',[]).append(i)
    nb=len(nodes); nodes+=[{'name':'Body','mesh':0,'skin':0},{'name':'Armature','children':[0,nb]}]
    an=retarget(J,H,names,par,rest); anims=[]; tip={}
    for nm,a in an.items():
        ti=w.add(a['t'].astype('<f4'),'SCALAR',5126,None,True); smp=[];ch=[]
        def tr(node,path,val,ty):
            smp.append({'input':ti,'output':w.add(val.astype('<f4'),ty,5126),'interpolation':'LINEAR'}); ch.append({'sampler':len(smp)-1,'target':{'node':node,'path':path}})
        tr(0,'translation',a['root'],'VEC3'); tr(names.index('Hips'),'translation',a['hips']-rest[0],'VEC3')
        for i,n in enumerate(names):
            if n!='Root' and not n.startswith('Skirt'): tr(i,'rotation',a['q'][:,i],'VEC4')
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
    j={'asset':{'version':'2.0','generator':'warrior pipeline'},'scene':0,'scenes':[{'nodes':[nb+1]}],'nodes':nodes,'meshes':[{'name':out,'primitives':[{'attributes':att,'indices':idx,'material':0}]}],
      'materials':[{'name':out,'pbrMetallicRoughness':{'roughnessFactor':.8,'metallicFactor':0}}],'skins':[{'joints':list(range(len(names))),'inverseBindMatrices':sk_ibm,'skeleton':0}],'animations':anims,'accessors':w.a,'bufferViews':w.v,'buffers':[{'byteLength':len(w.b)}]}
    js=json.dumps(j,separators=(',',':')).encode(); js+=b' '*(-len(js)%4); w.b+=b'\0'*(-len(w.b)%4)
    open(f'{OUT}/{out}.glb','wb').write(struct.pack('<III',0x46546C67,2,28+len(js)+len(w.b))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(w.b),0x004E4942)+bytes(w.b))
    if out=='prince':
        for n in('AtkA','AtkB','AtkC','Heavy','Dash','Thrust','Hook','Chop','Scratch'): print(n,tip[n])
json.dump(meta,open(OUT+'/clips.json','w'),indent=1); print({k:v for k,v in meta['prince'].items() if v['speed']})
