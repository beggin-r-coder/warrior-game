"""Mocap readers -> dict(names,par,rest(J,3),G(T,J,3,3),P(T,J,3),fps) in metres-ish units, 60 fps."""
import numpy as np,gzip,json
from scipy.spatial.transform import Rotation as Rot
def bvh(path,fps=60):
    L=open(path).read().split('MOTION'); tok=L[0].split(); names=[];par=[];off=[];ch=[];st=[];i=0;end=False
    while i<len(tok):
        t=tok[i]
        if t in('ROOT','JOINT'): names.append(tok[i+1]);par.append(st[-1] if st else -1);off.append(None);ch.append([]);i+=2;end=False;continue
        if t=='End': end=True;names.append(names[-1]+'_End');par.append(st[-1]);off.append(None);ch.append([]);i+=2;continue
        if t=='{': st.append(len(names)-1)
        if t=='}': st.pop()
        if t=='OFFSET': off[len(names)-1]=[float(x) for x in tok[i+1:i+4]];i+=4;continue
        if t=='CHANNELS': n=int(tok[i+1]);ch[len(names)-1]=tok[i+2:i+2+n];i+=2+n;continue
        i+=1
    m=L[1].strip().split('\n'); ft=float(m[1].split(':')[1]); D=np.array([r.split() for r in m[2:] if r.strip()],float)
    st=max(1,int(round(1/ft/fps))); D=D[1::st]; T=len(D);J=len(names);G=np.empty((T,J,3,3));P=np.empty((T,J,3)); c=0; off=np.array(off)*.05644
    for j in range(J):
        q=ch[j]; v=D[:,c:c+len(q)]; c+=len(q); r=[k for k in range(len(q)) if 'rot' in q[k]]; p=[k for k in range(len(q)) if 'pos' in q[k]]
        R=Rot.from_euler(''.join(q[k][0] for k in r),v[:,r],degrees=True).as_matrix() if r else np.tile(np.eye(3),(T,1,1))
        if par[j]<0: G[:,j]=R;P[:,j]=v[:,p]*.05644
        else: G[:,j]=G[:,par[j]]@R;P[:,j]=P[:,par[j]]+(G[:,par[j]]@off[j])
    rest=np.zeros((J,3))
    for j in range(J): rest[j]=off[j]+(rest[par[j]] if par[j]>=0 else 0)
    return dict(names=names,par=par,rest=rest,G=G,P=P,fps=fps)
PXT=[('Hips',None),('Spine','Hips'),('Chest','Spine'),('UpperChest','Chest'),('Neck','UpperChest'),('Head','Neck')]
for s in('Left','Right'): PXT+=[(s+'Shoulder','UpperChest'),(s+'UpperArm',s+'Shoulder'),(s+'LowerArm',s+'UpperArm'),(s+'Hand',s+'LowerArm'),(s+'UpperLeg','Hips'),(s+'LowerLeg',s+'UpperLeg'),(s+'Foot',s+'LowerLeg'),(s+'Toes',s+'Foot')]
def px(path):
    d=json.load(gzip.open(path)); F=d['frames']; names=[a for a,_ in PXT]; G=np.empty((len(F),len(names),3,3))
    for j,(n,p) in enumerate(PXT):
        R=Rot.from_quat([f['q'].get(n,[0,0,0,1]) for f in F]).as_matrix(); G[:,j]=R if p is None else G[:,names.index(p)]@R
    return dict(names=names,G=G,hips=np.array([f['hips'] for f in F]),fps=60)
# stick figure from joint positions of the CMU skeleton
CH=[['Hips','Spine','Spine1','Neck1','Head','Head_End'],['Spine1','LeftArm','LeftForeArm','LeftHand'],['Spine1','RightArm','RightForeArm','RightHand','RightHandIndex1'],['Hips','LeftUpLeg','LeftLeg','LeftFoot','LeftToeBase'],['Hips','RightUpLeg','RightLeg','RightFoot','RightToeBase']]
COL=['#222','#1b7','#d22','#1b7','#d22']
def sheet(d,out,t0=0,t1=None,step=.25,cols=12,yaw=0,cell=120,follow=True,blade=False):
    from PIL import Image,ImageDraw
    t1=t1 or len(d['P'])/60; ts=np.arange(t0,min(t1,(len(d['P'])-1)/60),step); rows=-(-len(ts)//cols)
    im=Image.new('RGB',(cols*cell,rows*cell),'#fff'); dr=ImageDraw.Draw(im); I=d['names'].index; c,s=np.cos(yaw),np.sin(yaw); R=np.array([[c,0,s],[0,1,0],[-s,0,c]])
    for k,t in enumerate(ts):
        p=d['P'][int(t*60)]@R.T; h=p[I('Hips')]; o=np.array([(k%cols+.5)*cell,(k//cols+.95)*cell]); q=lambda v:(o[0]+(v[0]-h[0])*cell*.5,o[1]-v[1]*cell*.5)
        dr.line([o[0]-cell*.4,o[1],o[0]+cell*.4,o[1]],fill='#ccc')
        for ch,co in zip(CH,COL): dr.line([q(p[I(n)]) for n in ch],fill=co,width=3)
        dr.text((k%cols*cell+3,k//cols*cell+2),f'{t:.2f}',fill='#06c')
    im.save(out)
