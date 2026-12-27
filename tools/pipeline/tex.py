# tiling sandstone wall + arabesque floor textures (albedo / normal / rough packed), noise + ring ground
import numpy as np,sys
from PIL import Image,ImageDraw,ImageFilter
O=sys.argv[1]; N=1024; r=np.random.default_rng(2)
def fbm(n,f0,oct=6):
    o=np.zeros((n,n)); a=1
    for k in range(oct):
        f=f0*2**k
        if f*2>n: break
        g=r.random((f,f)); im=Image.fromarray((np.tile(g,(3,3))*255).astype('uint8')).resize((3*n,3*n),Image.BICUBIC); o+=a*np.asarray(im,float)[n:2*n,n:2*n]/255; a*=.55
    return (o-o.min())/(o.max()-o.min())
def normal(h,s):
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*s; dy=(np.roll(h,-1,0)-np.roll(h,1,0))*s; n=np.stack([-dx,dy,np.ones_like(h)],-1); n/=np.linalg.norm(n,axis=-1,keepdims=True); return Image.fromarray(((n*.5+.5)*255).astype('uint8'))
def blur(a,k): 
    im=Image.fromarray((np.tile(np.clip(a,0,1),(3,3))*255).astype('uint8')).filter(ImageFilter.GaussianBlur(k)); return np.asarray(im,float)[N:2*N,N:2*N]/255
n1,n2,n3=fbm(N,4),fbm(N,16),fbm(N,64)
# wall
h=np.ones((N,N)); tone=np.zeros((N,N)); rows=8; H=N//rows
for i in range(rows):
    k=4; w=N//k; off=(i%2)*w//2
    for j in range(k):
        x=np.arange(j*w+off+4,(j+1)*w+off-4)%N; y=np.arange(i*H+4,(i+1)*H-4); tone[np.ix_(y,x)]=r.uniform(-.12,.12); 
    h[i*H:i*H+4]=0; h[(i+1)*H-4:(i+1)*H]=0
    for j in range(k): h[i*H:(i+1)*H,np.arange(j*w+off-4,j*w+off+4)%N]=0
h=blur(h,3); hh=h*.7+n2*.22+n3*.18+n1*.1
c=np.array([.80,.62,.42])*(.62+.42*(n1*.4+n2*.35+n3*.25)+tone)[...,None]*(.45+.55*h)[...,None]; c[...,0]*=1+.06*n1
Image.fromarray((np.clip(c,0,1)*255).astype('uint8')).save(O+'/wall_albedo.jpg',quality=92); normal(hh,9).save(O+'/wall_normal.png')
# floor: 8-fold star & cross tile, 4x4 repeats supersampled
S=2; im=Image.new('L',(N*S,N*S),90); d=ImageDraw.Draw(im); q=N*S//4
def star(cx,cy,R,f):
    for a in(0,np.pi/4): d.polygon([(cx+R*np.cos(a+k*np.pi/2),cy+R*np.sin(a+k*np.pi/2)) for k in range(4)],fill=f)
for i in range(-1,5):
    for j in range(-1,5):
        cx,cy=(j+.5)*q,(i+.5)*q; R=q*.5
        star(cx,cy,R*.985,0); star(cx,cy,R*.94,200); star(cx,cy,R*.62,0); star(cx,cy,R*.57,140); star(cx,cy,R*.24,0); star(cx,cy,R*.2,255)
t=np.asarray(im.resize((N,N),Image.LANCZOS),float); gr=np.clip(t/60,0,1); g2=blur(gr,1.5)
P=[(0,(.20,.15,.11)),(90,(.46,.33,.22)),(140,(.20,.38,.40)),(200,(.72,.56,.38)),(255,(.70,.42,.18))]
xs=[p[0] for p in P]; c=np.stack([np.interp(t,xs,[p[1][k] for p in P]) for k in range(3)],-1); wear=np.clip((n1*.6+n2*.4-.45)*2.2,0,1)[...,None]
c=c*(.65+.5*(n2*.5+n3*.5))[...,None]; sand=np.array([.74,.57,.38])*(.75+.3*n3)[...,None]; c=c*(1-.65*wear)+sand*.65*wear
Image.fromarray((np.clip(c,0,1)*255).astype('uint8')).save(O+'/floor_albedo.jpg',quality=92); normal(g2*.5+n3*.15+n2*.1,7).save(O+'/floor_normal.png')
Image.fromarray(((.35+.5*wear[...,0]+.15*n3)*255).clip(0,255).astype('uint8')).save(O+'/floor_rough.jpg',quality=90)
Image.fromarray((np.stack([fbm(256,8,5),fbm(256,16,4),fbm(256,4,6)],-1)*255).astype('uint8')).save(O+'/noise.png')
