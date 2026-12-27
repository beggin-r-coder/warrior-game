import numpy as np,wave,sys
from scipy.signal import butter,sosfilt
O=sys.argv[1]; SR=32000; r=np.random.default_rng(4)
def bp(x,a,b): return sosfilt(butter(2,[a,b],'band',fs=SR,output='sos'),x)
def lp(x,a): return sosfilt(butter(2,a,'low',fs=SR,output='sos'),x)
def T(d): return np.arange(int(d*SR))/SR
def sv(n,x,g=.9):
    x=x/np.abs(x).max()*g; x[-200:]*=np.linspace(1,0,200); w=wave.open(f'{O}/{n}.wav','wb'); w.setparams((1,2,SR,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def noise(t): return r.standard_normal(len(t))
def sweep(t,f0,f1,k): return np.sin(2*np.pi*np.cumsum(f1+(f0-f1)*np.exp(-t*k))/SR)
for i,(a,d) in enumerate([(700,.26),(950,.22),(520,.36)]):
    t=T(d); e=np.sin(np.pi*(t/d)**.7)**3; sv(f'swing{i}',(bp(noise(t),a*.6,a*1.6)+.5*bp(noise(t),a*2,a*4)*e)*e,.5)
for i in range(3):
    t=T(.38); sv(f'hit{i}',1.2*sweep(t,190-20*i,48,28)*np.exp(-t*13)+.9*bp(noise(t),900+300*i,5200)*np.exp(-t*42)+.5*lp(noise(t),700)*np.exp(-t*20),.95)
for i in range(3):
    t=T(.9); x=sum(np.sin(2*np.pi*f*(1+.02*i)*t+r.random()*6)*np.exp(-t*k)*a for f,k,a in((1830,9,1),(2710,11,.8),(3970,14,.7),(5230,18,.6),(7120,25,.5),(1210,8,.4))); sv(f'clang{i}',x+1.5*bp(noise(t),2500,9000)*np.exp(-t*60),.7)
t=T(1.6); x=sum(np.sin(2*np.pi*f*t)*np.exp(-t*k) for f,k in((1320,3),(1980,3.5),(2641,4),(3960,6))); sv('parry',x+2*bp(noise(t),3000,11000)*np.exp(-t*40)+1.5*sweep(t,300,50,20)*np.exp(-t*9),.9)
for i in range(3):
    t=T(.14); sv(f'step{i}',lp(noise(t),500+130*i)*np.exp(-t*38)+.25*bp(noise(t),1500,5000)*np.exp(-t*55),.35)
t=T(.6); sv('slam',sweep(t,130,32,11)*np.exp(-t*6)*1.6+lp(noise(t),900)*np.exp(-t*12)+.3*bp(noise(t),1500,6000)*np.exp(-t*25),.95)
t=T(.45); sv('roll',lp(noise(t),900)*np.sin(np.pi*t/.45)**2,.35)
t=T(1.6); sv('slowmo',(sweep(t,420,40,3)*.7+bp(noise(t),200,900)*.5)*np.exp(-t*2)*np.minimum(1,t*20),.7)
t=T(1.6); sv('sand',bp(noise(t),1800,8000)*np.sin(np.pi*(t/1.6)**.5)**2*(.7+.3*np.sin(t*40)),.45)
t=T(1.8); f=110; sv('wave',(sum(np.sin(2*np.pi*f*k*(1+.002*np.sin(5*t))*t)/k for k in range(1,9))*np.minimum(1,t*5)*np.exp(-t*1.3)),.6)
for i in range(2):
    t=T(.4); p=95-15*i; s=np.sign(np.sin(2*np.pi*np.cumsum(p*(1-.35*t/.4))/SR)); sv(f'grunt{i}',(bp(s,450,900)+.7*bp(s,1000,1500)+.15*noise(t))*np.sin(np.pi*(t/.4)**.6)**2,.45)
# music: 8-bar frame-drum loop in 6/8 over a D phrygian-dominant drone, oud-like plucks
B=.21; n=6*2*8; L=int(n*B*SR); M=np.zeros(L+SR*2)
def put(x,s,g): i=int(s*B*SR); M[i:i+len(x)]+=x*g
def dum(): t=T(.5); return sweep(t,120,56,18)*np.exp(-t*8)
def tek(): t=T(.12); return bp(noise(t),1800,5200)*np.exp(-t*45)
def pluck(f,d=1.1):
    N=int(SR/f); b=r.uniform(-1,1,N); o=np.empty(int(d*SR))
    for k in range(0,len(o),N):
        m=min(N,len(o)-k); o[k:k+m]=b[:m]; b=.496*(b+np.roll(b,1))
    return o
D=146.83; sc=[1,16/15,5/4,4/3,3/2,8/5,16/9,2]
for b in range(16):
    s=b*6; put(dum(),s,1); put(tek(),s+2,.5); put(tek(),s+3,.3); put(dum(),s+3.5 if b%4==3 else s+4,.7); put(tek(),s+5,.6)
    if b%2: put(tek(),s+4.5,.35); 
ph=[0,1,2,1,3,2,4,3,2,1,5,4,3,2,1,0]
for b in range(16):
    for k in range(3):
        if (b+k)%4!=2: put(pluck(D*sc[(ph[b]+k*(1 if b%4<2 else -1))%8]),b*6+k*2,.22)
t=np.arange(L+SR*2)/SR; dr=sum(np.sin(2*np.pi*D/2*k*t+k)*(.5/k) for k in(1,2,3,4,6)); M+=.10*dr*(1+.3*np.sin(2*np.pi*t/(L/SR)*4))
M[:SR*2]+=M[L:]*1; M=M[:L]; # wrap tail
x=np.tanh(M*.9); x=x/np.abs(x).max()*.6; w=wave.open(f'{O}/music.wav','wb'); w.setparams((1,2,SR,0,'NONE','')); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
