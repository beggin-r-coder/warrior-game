"""upscale.py IN OUT [model] [threads] [OLD]: 4x Real-ESRGAN on the CPU (ncnn), tiled. ESRGAN = folder of the ncnn models.
Every result is compared with its source; tiles of OLD that already match are kept."""
import ncnn,sys,os,numpy as np,time
from PIL import Image
f,o=sys.argv[1:3]; m=sys.argv[3] if len(sys.argv)>3 else 'realesrgan-x4plus'; D=os.environ.get('ESRGAN','models')+'/'
n=ncnn.Net(); n.opt.num_threads=int(sys.argv[4]) if len(sys.argv)>4 else 4; n.opt.use_vulkan_compute=False; n.load_param(D+m+'.param'); n.load_model(D+m+'.bin')
im=np.asarray(Image.open(f).convert('RGB')).astype(np.float32)/255; H,W=im.shape[:2]; T,P=176,12; old=sys.argv[5] if len(sys.argv)>5 else ''; out=np.zeros((H*4,W*4,3),np.float32); prev=np.asarray(Image.open(old).convert('RGB')).astype(np.float32)/255 if old else None; pad=np.pad(im,((P,P),(P,P),(0,0)),'reflect'); t=time.time()
for y in range(0,H,T):
    for x in range(0,W,T):
        h,w=min(T,H-y),min(T,W-x)
        if prev is not None:
            c=prev[y*4:(y+h)*4,x*4:(x+w)*4]; e=np.abs(c.reshape(h,4,w,4,3).mean((1,3))-im[y:y+h,x:x+w]).max(2)
            if (e>.2).mean()<.02: out[y*4:(y+h)*4,x*4:(x+w)*4]=c; continue
        q=pad[y:y+h+2*P,x:x+w+2*P]; src=np.ascontiguousarray(q.transpose(2,0,1)); mat=ncnn.Mat(src).clone(); ex=n.create_extractor(); ex.input('data',mat);   # clone: ncnn does not own numpy memory
        _,r=ex.extract('output'); r=np.array(r).transpose(1,2,0); out[y*4:(y+h)*4,x*4:(x+w)*4]=r[P*4:(P+h)*4,P*4:(P+w)*4]
Image.fromarray((out.clip(0,1)*255+.5).astype(np.uint8)).save(o); e=np.abs(out.clip(0,1).reshape(H,4,W,4,3).mean((1,3))-im).max(2); print('off by >.2:',round(float((e>.2).mean()),5),'mean',round(float(e.mean()),4),o,round(time.time()-t,1),'s')
