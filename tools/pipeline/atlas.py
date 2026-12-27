"""atlas.py SRC CHARDIR -- final textures. SRC holds p{part}_{a,n,o}.png (bled source maps), p{part}_a4.png (4x, upscale.py),
head2k.png + headpos.npz (faceproject.py) and enemy1_{0,1,2}.png.
Fine relief, wear and shine are derived from the paint itself, so stitches, plates and strands catch the light."""
import sys,os,numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter as GF
from concurrent.futures import ThreadPoolExecutor
Image.MAX_IMAGE_PIXELS=None
SLOT={2:(0,0,2048),1:(2048,0,2048),3:(0,2048,1024),4:(1024,2048,1024),9:(2048,2048,1024),6:(3072,2048,1024),7:(0,3072,1024),8:(1024,3072,1024),5:(2048,3072,1024),10:(3072,3072,512),11:(3584,3072,512)}   # head (0) has its own texture
N,PAD=4096,4
def rd(f,s): im=Image.open(f).convert('RGB'); return (np.asarray(im if im.size==(s,s) else im.resize((s,s),Image.LANCZOS)).astype(np.float32)/255)
def luma(a): return a@np.array([.3,.59,.11],np.float32)
def grain(s,seed):
    r=np.random.default_rng(seed); g=lambda q:(lambda x:x/x.std())(GF(r.standard_normal((s,s)).astype(np.float32),q,mode='wrap')); return g(.8),g(1.8),g(4.5)
def detail(a,n,o,k=1.,skin_rough=.6):
    """a,n,o: same size float maps -> crisper albedo, normal with relief, orm (r = cavity)"""
    s=len(a); L=luma(a); g1,g2,g3=grain(s,s); metal=np.clip(o[...,2]*1.4-.2,0,1)
    skin=np.clip((a[...,0]-a[...,2]-.12)/.12,0,1)*np.clip((L-.28)/.12,0,1)*np.clip((.45-o[...,2])/.2,0,1)*np.clip((a[...,1]-a[...,2])/.03+.5,0,1); skin=GF(skin,1.5*k)
    d1=L-GF(L,1.1*k); d2=L-GF(L,4*k); d3=L-GF(L,18*k); hard=1-skin
    f=(d1*1.0+d2*.45+d3*.3)*(1-.55*skin); micro=(g1*.012+g2*.012)*hard*(1-metal)+(g1*.02+g3*.012)*metal+(g2*.010+g3*.008)*skin
    b=np.clip(a*np.clip(1+f/(L+.12)+micro,.55,1.6)[...,None],0,1); g=luma(b)[...,None]; b=np.clip(g+(b-g)*1.06,0,1)
    h=(d1*1.6+d2*1.0)*(hard*.9+.35*skin+metal*.35)*k+(g2*.010+g1*.004)*hard*(1-metal)*k+g2*.007*skin*k
    gy,gx=np.gradient(GF(h,.5)); m=n*2-1; m[...,0]-=np.clip(gx*7,-.55,.55); m[...,1]+=np.clip(gy*7,-.55,.55); m[...,2]=np.maximum(m[...,2],.3); m/=np.linalg.norm(m,axis=-1,keepdims=True)
    r=o[...,1]*(1-skin)+skin_rough*skin; r=np.clip(r-np.clip(d2,-.12,.12)*1.3*hard+g3*.03*metal+g2*.02*skin,.2,1); c=np.clip(1+d3*1.6+d2*1.6,.35,1)
    return b,m*.5+.5,np.stack([c,r,o[...,2]],-1),skin
def half(x): return x.reshape(len(x)//2,2,len(x)//2,2,-1).mean((1,3))
def u8(x): return Image.fromarray((np.clip(x,0,1)*255+.5).astype(np.uint8))
def save(x,f): u8(x).save(f,**({'quality':93,'subsampling':0} if f.endswith('jpg') else {})); print(os.path.basename(f),x.shape,round(os.path.getsize(f)/1e6,1),'MB')
def nrm(x): x=half(x)*2-1; return x/np.linalg.norm(x,axis=-1,keepdims=True)*.5+.5
def body(S,CH):
    at=[np.zeros((N,N,3),np.float32) for _ in range(3)]
    def one(k):
        x,y,s=SLOT[k]; q=s-2*PAD; f=f'{S}/p{k}_a4.png'
        if not os.path.exists(f): print('no upscaled part',k)
        r=detail(rd(f if os.path.exists(f) else f'{S}/p{k}_a.png',q),rd(f'{S}/p{k}_n.png',q),rd(f'{S}/p{k}_o.png',q),s/1024 if s>=1024 else 1.)
        for A,m in zip(at,r): A[y:y+s,x:x+s]=np.pad(m,((PAD,PAD),(PAD,PAD),(0,0)),'edge')
    with ThreadPoolExecutor(2) as ex: list(ex.map(one,SLOT))
    save(at[0],f'{CH}/prince_albedo.jpg'); save(nrm(at[1]),f'{CH}/prince_normal.png'); save(half(at[2]),f'{CH}/prince_orm.jpg')
def head(S,CH):
    s=2048; z=np.load(f'{S}/headpos.npz'); eye=z['eye'].astype(np.float32); a,n,o,skin=detail(rd(f'{S}/head2k.png',s),rd(f'{S}/p0_n.png',s),rd(f'{S}/p0_o.png',s),1.6,.62)
    L=luma(a); hair=(1-skin)*(1-np.clip((L-.35)/.1,0,1)); o[...,1]=np.clip(o[...,1]*(1-hair)+hair*(.74-(L-GF(L,5))*1.6),.5,1); o[...,2]*=1-np.maximum(hair,skin)
    o[...,1]=o[...,1]*(1-eye)+.12*eye; n=n*(1-eye[...,None])+np.array([.5,.5,1],np.float32)*eye[...,None]            # wet eyes
    save(a,f'{CH}/prince_head_albedo.png'); save(n,f'{CH}/prince_head_normal.png'); save(half(o),f'{CH}/prince_head_orm.jpg')
def raider(S,CH):
    a,n,o,_=detail(rd(f'{S}/enemy1_0.png',N),rd(f'{S}/enemy1_2.png',N),rd(f'{S}/enemy1_1.png',N),2.)
    save(a,f'{CH}/raider_albedo.jpg'); save(nrm(n),f'{CH}/raider_normal.png'); save(half(o),f'{CH}/raider_orm.jpg')
if __name__=='__main__':
    for f in (sys.argv[3].split(',') if len(sys.argv)>3 else ('body','head','raider')): globals()[f](*sys.argv[1:3])
