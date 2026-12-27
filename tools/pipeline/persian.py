"""persian.py MODEL.glb WORKDIR CHARDIR -- segmented + rigged hero -> persian.npz (own skin weights, own joints, part ids)
and one texture atlas instead of 36 images, so that he draws in a single call on a phone."""
import sys,json,struct,io,numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation,distance_transform_edt
F,W,CH=sys.argv[1:4]; d=open(F,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n]); b=d[28+n:]
CT={5121:np.uint8,5123:np.uint16,5125:np.uint32,5126:np.float32}; NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def acc(i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; o=v.get('byteOffset',0)+a.get('byteOffset',0); k=NC[a['type']]; t=CT[a['componentType']]; st=v.get('byteStride',0)
    if st and st!=k*np.dtype(t).itemsize: return np.lib.stride_tricks.as_strided(np.frombuffer(b,np.uint8,offset=o)[:st*a['count']],(a['count'],st))[:,:k*np.dtype(t).itemsize].copy().view(t).reshape(-1,k)
    return np.frombuffer(b,t,a['count']*k,o).reshape(-1,k)
def img(t):
    v=j['bufferViews'][j['images'][j['textures'][t]['source']]['bufferView']]; o=v.get('byteOffset',0); return Image.open(io.BytesIO(b[o:o+v['byteLength']])).convert('RGB')
sk=j['skins'][0]; names=[j['nodes'][i]['name'].replace('mixamorig:','') for i in sk['joints']]; ibm=acc(sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1).astype(float)
J=np.linalg.inv(ibm)[:,:3,3]
# atlas slots x,y,size: every part keeps its native resolution
SLOT={2:(0,0,1024),1:(1024,0,1024),3:(0,1024,1024),0:(1024,1024,512),6:(1536,1024,512),7:(1024,1536,512),4:(1536,1536,512),9:(0,2048,512),8:(512,2048,256),5:(768,2048,256),10:(512,2304,256),11:(768,2304,256)}
N,M=2048,2560; at=[Image.new('RGB',(N,M),c) for c in((90,70,60),(128,128,255),(255,200,0))]
def bleed(ims):
    """fill the empty space between uv islands with the nearest texel, or mipmaps pull black into the seams"""
    e=binary_dilation(np.asarray(ims[0]).max(-1)<6,iterations=1)&(np.asarray(ims[1]).astype(int).max(-1)<40); e=binary_dilation(e,iterations=1) if e.any() else e
    if not e.any(): return ims
    ix=distance_transform_edt(e,return_distances=False,return_indices=True); return [Image.fromarray(np.asarray(m)[tuple(ix)]) for m in ims]
P=[];Nn=[];U=[];Wt=[];T=[];Q=[];o=0
for nd in j['nodes']:
    if 'mesh' not in nd: continue
    k=int(nd['name'].split('_')[-1]); p=j['meshes'][nd['mesh']]['primitives'][0]; a=p['attributes']; c=acc(a['POSITION']).astype(float); uv=acc(a['TEXCOORD_0']).astype(float); x,y,s=SLOT[k]; pad=2
    ji=acc(a['JOINTS_0']); jw=acc(a['WEIGHTS_0']).astype(float); w=np.zeros((len(c),len(names))); [np.add.at(w,(np.arange(len(c)),ji[:,q]),jw[:,q]) for q in range(4)]
    m=j['materials'][p['material']]; pb=m['pbrMetallicRoughness']; ims=[img(t['index']) for t in(pb['baseColorTexture'],m['normalTexture'],pb['metallicRoughnessTexture'])]
    print(k,'tex',ims[0].size,'uv',uv.min(0).round(3),uv.max(0).round(3),'weight sum',w.sum(1).min().round(3),'main bones',[names[q] for q in np.argsort(-w.sum(0))[:5]])
    ims=bleed(ims)
    for A,im in zip(at,ims): A.paste(im if im.size==(s,s) else im.resize((s,s),Image.LANCZOS),(x,y))
    P.append(c); Nn.append(acc(a['NORMAL'])); U.append((uv*(s-2*pad)+pad+[x,y])/[N,M]); Wt.append(w/w.sum(1,keepdims=True)); T.append(acc(p['indices']).ravel().astype(int)+o); Q.append(np.full(len(c),k)); o+=len(c)
C=np.concatenate(P); uv=np.concatenate(U); uv[:,1]=1-uv[:,1]
for A,nm in zip(at,('albedo.jpg','normal.png','orm.jpg')): A.save(f'{CH}/prince_{nm}',**({'quality':93} if nm.endswith('jpg') else {}))
np.savez(f'{W}/persian.npz',co=C,no=np.concatenate(Nn),tri=np.concatenate(T),lv=np.arange(len(C)),uv=uv,W=np.concatenate(Wt),part=np.concatenate(Q),J=J,names=names)
