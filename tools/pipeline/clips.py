"""Clip list: which take, which part, and how it is cleaned up.  Times are seconds in the source take."""
from bake import *
# name: (source, t0, t1, options)   hit = blade window, th = thrust, air = airborne span (ballistic height removed, the game adds its own)
CUT={
'Crescent':('px:Male2_G20_ReverseSpinCrescentRight',.2,1.7,{}),
'PushKick':('px:Male2_G17_PushKickLeft',2.05,3.6,{}),
'DiveRoll':('cmu:127_23',.28,2.15,dict(face='path',wr=70)),
'Aerial':('cmu:90_08',1.3,2.5,dict(face='path',air=(1.62,2.03))),
'Leap':('cmu:127_25',.3,1.5,dict(face='path',air=(.52,1.12))),
'StepL':('px:Male1_C24_QuickSideStepLeft',1.0,2.3,dict(face='start')),
'StepR':('px:Male1_C24_QuickSideStepLeft',1.0,2.3,dict(face='start',mir=True)),
'StopRun':('px:Male2_C2_RunToStand',1.05,2.15,dict(face='path')),
'StopSprint':('cmu:127_05',.42,2.2,dict(face='path')),
'Pivot':('px:Male1_C17_RunTurnAround',1.25,2.62,{}),
'Start':('cmu:127_03',1.22,2.66,dict(face='path',rs=0)),
'Launch':('px:Male1_C27_CrouchToRun',1.0,2.45,dict(face='path',rs=0)),
'Fall':('cmu:90_18',.62,1.9,{}),
'Taunt':('px:Male2_D11_ReadyToTaunt1ToReady',1.3,3.9,{}),
}
LOOP={ # candidates for loop start / end windows
'Idle':('px:Neutral_ID',(1,3),(8,11),dict(face='mean')),
}
GAIT={ # direction of travel (deg from facing), wanted strides
'Walk':('px:Proud_FW',0,2),'Stride':(['px:Rushed_FW','px:Angry_FW','px:Rushed_FR','px:Angry_FR','px:Neutral_FR','px:Male2_B3_Walk'],0,2),'Back':(['px:%s_%s'%(a,b) for a in('Rushed','Angry','Neutral','BentKnees','Heavyset') for b in('BW','BR')]+['px:Male1_C07_RunBack','px:Male1_B6_WalkBackwards'],180,2),
'SideL':(['px:%s_%s'%(a,b) for a in('Rushed','Angry','Neutral','BentKnees','Heavyset','Cat','Proud','StartStop') for b in('SW','SR')],90,2),
}
def blade(r,Rw,h,o,t0,wr):
    H,F=r.ni['RightHand'],r.ni['RightForeArm']; P=r.fk(Rw,h); n=len(h); fa=P[:,H]-P[:,F]; fa/=np.linalg.norm(fa,axis=1,keepdims=True); Z=Rw[:,H,:,2]
    a=np.radians(wr); N=np.cos(a)*Z+np.sin(a)*fa; N/=np.linalg.norm(N,axis=1,keepdims=True); D=N; w=np.zeros(n); u=np.zeros((n,3))
    if 'hit' in o:
        ia,ib=[int(round((x-t0)*60)) for x in o['hit']]; t=np.arange(n); hv=np.gradient(G1(P[:,H],2.5,axis=0),axis=0)
        v=hv.copy(); v[:ia]=hv[ia]; v[ib:]=hv[ib-1]; v=G1(v,2,axis=0); v-=fa*(v*fa).sum(1,keepdims=True); u=v/np.maximum(np.linalg.norm(v,axis=1,keepdims=True),1e-6)
        if o.get('th'): S=fa
        else:
            ph=np.radians(np.interp(t,[ia-6,ia+2,(ia+ib)/2,ib,ib+10],[-62,-62,8,58,50])); ph=G1(ph,2); S=np.cos(ph)[:,None]*fa+np.sin(ph)[:,None]*u
        w=np.interp(t,[ia-14,ia-3,ib+4,ib+26],[0,1,1,0]); w=w*w*(3-2*w); D=N*(1-w)[:,None]+S*w[:,None]; D/=np.linalg.norm(D,axis=1,keepdims=True)
    # keep the wrist anatomical: blade never folds back over the forearm
    c=(D*fa).sum(1); lo=np.cos(np.radians(105)); bad=np.maximum(lo-c,0); D=D+fa*bad[:,None]; D/=np.linalg.norm(D,axis=1,keepdims=True)
    # never through the floor
    tip=P[:,H,1]+.98*D[:,1]; need=tip<.04
    if need.any():
        y=np.clip((.04-P[:,H,1])/.98,-.98,.98); hz=D*[1,0,1]; hz=hz/np.maximum(np.linalg.norm(hz,axis=1,keepdims=True),1e-3); hz=np.where((np.linalg.norm(D*[1,0,1],axis=1)<.15)[:,None],G1(hz,6,axis=0),hz); hz/=np.maximum(np.linalg.norm(hz,axis=1,keepdims=True),1e-3)
        E=hz*np.sqrt(1-y*y)[:,None]; E[:,1]=y; D=np.where(need[:,None],E,D); D=G1(D,1.5,axis=0); D/=np.linalg.norm(D,axis=1,keepdims=True)
    R=alv(Z,D)@Rw[:,H]
    if 'hit' in o and not o.get('th'): # turn the edge into the cut
        e=-R[:,:,0]; q=u-D*(u*D).sum(1,keepdims=True); q/=np.maximum(np.linalg.norm(q,axis=1,keepdims=True),1e-6); an=np.arctan2((np.cross(e,q)*D).sum(1),(e*q).sum(1)); an=np.where(np.abs(an)>np.pi/2,an-np.sign(an)*np.pi,an); an=np.clip(G1(an,3),-.8,.8)*w*.8
        R=Rot.from_rotvec(D*an[:,None]).as_matrix()@R
    d=Rot.from_matrix(R@Rw[:,H].transpose(0,2,1)); Rw[:,H]=R
    for i,m in enumerate(r.names):
        if m.startswith('RightHand') and i!=H: Rw[:,i]=R
def carry(names,par,rest,Rw,k=1.,swing=1.15,loop=False):
    """Nobody pumps a drawn sword in front of his face. The sword is carried ready: elbow by the ribs, forearm ahead, the blade
    pointing forward and a little up, edge down. The arm pumps with the stride (swing: share of the free pump), the wrist follows a beat later so the blade dips and lifts. World rotations in, facing +Z. k: weight, scalar or per frame."""
    ni={n:i for i,n in enumerate(names)}; n=len(Rw); k=np.broadcast_to(np.asarray(k,float),(n,)); un=lambda v:v/np.linalg.norm(v,axis=-1,keepdims=True)
    A,F,H=ni['RightArm'],ni['RightForeArm'],ni['RightHand']; C=Rw[:,ni['Spine2']]; hp=Rw[:,ni['Hips'],:,2]; hd=np.arctan2(C[:,0,2]+hp[:,0],C[:,2,2]+hp[:,2]); hd=np.unwrap(hd); hd=np.full(n,hd.mean()) if loop else G1(hd,6,mode='nearest')
    y0=np.arctan2(C[:,0,2],C[:,2,2]); y=hd+.6*np.angle(np.exp(1j*(y0-hd))); Y=Rot.from_euler('y',y[:,None]).as_matrix(); Yh=Rot.from_euler('y',(hd+.3*np.angle(np.exp(1j*(y0-hd))))[:,None]).as_matrix()
    ra,rf=rest[F]-rest[A],rest[H]-rest[F]; ua=un(np.einsum('kji,kj->ki',Y,Rw[:,A]@ra)); fa=un(np.einsum('kji,kj->ki',Y,Rw[:,F]@rf)); d=lambda t,o:un(np.array(t)/np.linalg.norm(t)+swing*(o-o.mean(0)))
    U=np.einsum('kij,kj->ki',Y,d((-.36,-.86,-.30),ua)); V=np.einsum('kij,kj->ki',Y,d((-.14,-.48,.86),fa)); b=np.arcsin(np.clip(V[:,1],-1,1)); b=b-b.mean(); a=np.einsum('kji,kj->ki',Y,V)[:,0]; a=a-a.mean(); lag=4
    late=(lambda x:np.append(G1(np.roll(x[:-1],lag),2,mode='wrap'),0)) if loop else (lambda x:G1(np.r_[np.full(lag,x[0]),x[:-lag]],2,mode='nearest'))
    b,a=late(b),late(a)
    if loop: b[-1],a[-1]=b[0],a[0]
    D=Yh@Rot.from_euler('YX',np.stack([.4*a,-.6*b],1)).as_matrix()@un(np.array((-.20,.30,.93)))
    hx=un(np.cross(U,V)); fr=lambda a,b:(lambda b:np.stack([a,b,np.cross(a,b)],-1))(un(b-a*(a*b).sum(-1,keepdims=True))); up=np.array([[0,1.,0]])   # hinge of the elbow sets the roll
    Ra=fr(U,hx)@fr(un(ra)[None],up)[0].T; Rf=fr(V,hx)@fr(un(rf)[None],up)[0].T; X=-un(V-D*(V*D).sum(1,keepdims=True)); Rh=np.stack([X,np.cross(D,X),D],-1)
    def mix(a,b): return Rot.from_rotvec(Rot.from_matrix(b@a.transpose(0,2,1)).as_rotvec()*k[:,None]).as_matrix()@a
    old=Rw[:,H].copy(); Rw[:,A]=mix(Rw[:,A],Ra); Rw[:,F]=mix(Rw[:,F],Rf); Rw[:,H]=mix(old,Rh)
    for i,m in enumerate(names):
        if m.startswith('RightHand') and i!=H: Rw[:,i]=Rw[:,H]
def cut(r,nm):
    src,t0,t1,o=CUT[nm]; o=dict(o); hit={k:o.pop(k) for k in('hit','th') if k in o}; wr=o.pop('wr',28); air=o.pop('air',None)
    b=bake(r,src,t0,t1,**o)
    if air:
        t=t0+np.arange(len(b['h']))/60; y=np.where((t>air[0])&(t<air[1]),.5*9.81*(t-air[0])*(air[1]-t),0); y=G1(y,2); b['h'][:,1]-=y; print('  air peak',nm,y.max().round(2))
    blade(r,b['R'],b['h'],hit,t0,wr)
    if nm in('Start','Launch','StopRun','StopSprint','Pivot'): carry(r.names,r.par,r.rest,b['R'],swing=.55 if nm.startswith('Stop') else .8)
    return b
def feat(r,Rw,h): # pose feature for matching: joint positions relative to hips + velocities
    P=r.fk(Rw,h)[:,[r.ni[n] for n in('LeftFoot','RightFoot','LeftHand','RightHand','Head','LeftLeg','RightLeg')]]-h[:,None]*[1,0,1]; V=np.gradient(P,axis=0)*60*.15; return np.concatenate([P,V],1).reshape(len(h),-1)
def close(r,Rw,h,k0,k1): # distribute the seam error over the whole loop
    n=k1-k0; R=Rw[k0:k1+1].copy(); H=h[k0:k1+1].copy(); w=(np.arange(n+1)/n); w=w*w*(3-2*w)
    e=Rot.from_matrix((R[0]@R[-1].transpose(0,2,1))).as_rotvec(); 
    for k in range(n+1): R[k]=Rot.from_rotvec(e*(w[k]-.5)).as_matrix()@R[k]
    d=H[0]-H[-1]; H+=d*(w-.5)[:,None]*[0,1,0]; return R,H
def loop(r,nm):
    src,A,B,o=LOOP[nm]; b=bake(r,src,A[0],B[1],**o); f=feat(r,b['R'],b['h']); a=range(0,int((A[1]-A[0])*60)); e=range(int((B[0]-A[0])*60),len(f)); D=np.linalg.norm(f[a][:,None]-f[e][None],axis=2); i,j=np.unravel_index(D.argmin(),D.shape); k0,k1=a[i],e[j]
    R,H=close(r,b['R'],b['h'],k0,k1); w=(np.arange(len(H))/(len(H)-1)); H+=((H[0]-H[-1])*[1,0,1])*w[:,None]; H-=H.mean(0)*[1,0,1]
    blade(r,R,H,{},0,28); print('  loop',nm,'seam',D.min().round(3),'len',(k1-k0)/60); return dict(R=R,h=H,root=np.zeros_like(H),con=None)
PICK={}
def gait(r,nm):
    src,ang,ns=GAIT[nm]
    if nm in PICK: return gait1(r,nm,*PICK[nm],ang,ns)
    if isinstance(src,list):
        c=[(x,m) for x in src for m in((False,True) if abs(ang)==90 else (False,))]; b=[(gait1(r,nm,x,m,ang,ns,True),x,m) for x,m in c]; b=[x for x in b if x[0]]; b.sort(key=lambda x:x[0][0])
        for q,x,m in b[:3]: print('    cand',x,m,np.round(q[0],2),'v',round(q[4]/q[5],2),'err',round(q[6]),'turn',round(q[7]))
        PICK[nm]=b[0][1:]
        return gait1(r,nm,b[0][1],b[0][2],ang,ns)
    return gait1(r,nm,src,False,ang,ns)
def gait1(r,nm,src,mir,ang,ns,probe=False):
    Rw,h=world(r,src)
    if mir: Rw,h=mirror(r,Rw,h)
    h=h.copy(); Rw=smooth(Rw,.8); h=G1(h,.8,axis=0); n=len(h); hd=np.unwrap(heading(Rw,r)); best=None
    v=np.gradient(G1(h,25 if ns>1 else 8,axis=0),axis=0)*60; tr=np.arctan2(v[:,0],v[:,2]); P=r.fk(Rw,h); dirv=np.stack([np.sin(tr),0*tr,np.cos(tr)],1); lf=((P[:,r.ni['LeftFoot']]-h)*dirv).sum(1); lf=G1(lf,2)
    pk=[i for i in range(6,n-6) if lf[i]==lf[max(0,i-12):i+13].max() and lf[i]>.08]; f=feat(r,Rw,h)
    for a,k0 in enumerate(pk):
        if a+ns>=len(pk): break
        k1=pk[a+ns]; d=h[k1]-h[k0]; D=np.hypot(d[0],d[2]); T=(k1-k0)/60; 
        if T/ns>1.6 or T/ns<.4 or D/T<.35: continue
        td=np.arctan2(d[0],d[2]); rel=np.degrees(np.angle(np.exp(1j*(td-hd[k0:k1].mean()-np.radians(ang))))); turn=np.degrees(np.ptp(hd[k0:k1+1])); path=np.abs(np.angle(np.exp(1j*(tr[k0:k1]-td)))).max()
        Y=Rot.from_euler('y',-td).as_matrix(); g=lambda k:feat(r,Y@Rw[max(0,k-1):k+2],h[max(0,k-1):k+2]@Y.T)[1]
        c=np.linalg.norm(g(k0)-g(k1))+abs(rel)*.03+turn*.012+path*.25+(abs(D/T-{'Back':1.5,'SideL':1.35,'Walk':1.2,'Stride':2.0}.get(nm,5))*.6)
        if abs(rel)<55 and (best is None or c<best[0]): best=(c,k0,k1,td,D,T,rel,turn)
    if probe: return best
    c,k0,k1,td,D,T,rel,turn=best; print(f'  gait {nm}: score {c:.2f} facing err {rel:.0f} turn {turn:.0f} speed {D/T:.2f} stride {D/ns:.2f} cadence {ns/T:.2f}')
    p=14; a,b=max(0,k0-p),min(n,k1+p+1); Y=Rot.from_euler('y',np.radians(ang)-td).as_matrix(); R=Y@Rw[a:b]; H=h[a:b]@Y.T; H-=H[k0-a]*[1,0,1]
    Q=r.fk(R,H); g=np.minimum(ground(r,Q,'Left'),ground(r,Q,'Right')); H[:,1]-=np.percentile(g,12); lock(r,R,H,vmax=.8 if D/T<3 else 1.6,blend=5)
    k1-=a;k0-=a; R,H=close(r,R,H,k0,k1); m=len(H)-1; lin=(H[-1]-H[0])*(np.arange(m+1)/m)[:,None]; H=H-lin*[1,0,1]; H-=H[:-1].mean(0)*[1,0,1]
    blade(r,R,H,{},0,48)
    if nm=='Stride': carry(r.names,r.par,r.rest,R,loop=True)
    return dict(R=R,h=H,root=np.zeros_like(H),con=None,stride=D/ns,cad=ns/T,ns=ns)
def all_clips(r):
    o={}
    for n in LOOP: o[n]=loop(r,n)
    for n in GAIT: o[n]=gait(r,n)
    # right strafe = mirrored left strafe (half a cycle later so the left foot still leads the phase)
    b=o['SideL']; R,H=mirror(r,b['R'],b['h']); m=len(H)-1; s=m//(2*b['ns']); ix=[(k+s)%m for k in range(m)]; ix+=ix[:1]; R=R[ix]; H=H[ix]; blade(r,R,H,{},0,48); o['SideR']=dict(b,R=R,h=H)
    for n in CUT: o[n]=cut(r,n)
    return o
def for_build(rigfile,H,grip):
    """-> {name: dict(t,q,hips,root,loop,speed)} as build.py writes them; grip: local finger rotations"""
    r=Rig(rigfile,H); out={}; info={}
    for nm,b in all_clips(r).items():
        R=b['R'].copy(); R[:,0]=np.eye(3); h=b['h']; m=len(h)   # root bone stays unrotated
        for i,n in enumerate(r.names):
            if n in grip: R[:,i]=R[:,r.par[i]]@grip[n]
            elif n.startswith('Skirt'): R[:,i]=R[:,r.ni['Hips']]
        L=np.empty_like(R)
        for i in range(len(r.names)): L[:,i]=R[:,i] if r.par[i]<0 else R[:,r.par[i]].transpose(0,2,1)@R[:,i]
        L[:,0]=np.eye(3); q=Rot.from_matrix(L.reshape(-1,3,3)).as_quat().reshape(m,-1,4); t=np.arange(m)/60; hp=h-b['root']
        if 'ns' in b:
            t=np.linspace(0,b['ns'],m)
            if b['ns']==1: q=np.concatenate([q[:-1],q]); hp=np.concatenate([hp[:-1],hp]); t=np.linspace(0,2,len(q)); b=dict(b,root=np.zeros_like(hp))
            info[nm]=(round(float(b['stride']),3),round(float(b['stride']*b['cad']),3))
        for k in range(1,len(q)): f=(q[k]*q[k-1]).sum(-1)<0; q[k][f]*=-1
        out[nm]=dict(t=t,q=q,hips=hp,root=b['root'],loop=int('ns' in b or nm in LOOP),speed=0)
    print('GAIT',info); return out
if __name__=='__main__':
    r=Rig('work/rig_prince.pkl',1.8); C=all_clips(r); L=[(f"{k} root {b['root'][-1].round(2)}",b) for k,b in C.items()]
    for b in C.values(): b['con']=None
    view(r,L[:8],'mc/c1.png',.1,maxr=2); view(r,L[8:20],'mc/c2.png',.08,maxr=2); view(r,L[20:],'mc/c3.png',.1,maxr=2)
