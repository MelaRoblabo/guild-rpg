import numpy as np, os
from PIL import Image
from scipy.ndimage import gaussian_filter as G
D=os.path.dirname(os.path.abspath(__file__)); r=np.random.default_rng(3); n=512; y,x=(np.mgrid[0:n,0:n]+.5)/n*2-1; R=np.hypot(x,y); A=np.arctan2(y,x)
# 光彩：中心から外へ走る筋を何重にも。円い絵（ひとみは別の絵）
def fib(k,s): 
    p=r.random(k)*2-1; a=(A/(2*np.pi)+.5+.012*np.sin(R*14+s)+.02*G(r.standard_normal((n,n)),18)*18/2)*k; i=np.floor(a).astype(int); f=a-i; f=f*f*(3-2*f); return p[i%k]*(1-f)+p[(i+1)%k]*f
q=.5*fib(70,0)+.35*fib(150,2)+.25*fib(320,4); q*=np.clip(R*2.2,0,1); web=G(r.standard_normal((n,n)),7); web/=web.std(); 
v=np.clip(.62+.3*q+.1*web-.35*np.abs(R-.5)**1.2+.32*np.exp(-((R-.3)/.13)**2),0,1.2)*(1-np.clip((R-.72)/.27,0,1)**1.5*.86)
st=[0,.25,.5,.75,1,1.2]; C=np.array([[.12,.02,0],[.52,.15,.01],[.92,.45,.04],[1,.74,.14],[1,.92,.5],[1,1,.85]]); col=np.stack([np.interp(v,st,C[:,i]) for i in range(3)],-1); al=np.clip((1-R)/.025,0,1)
# まぶたの形（目頭が低く、目じりが上がる）。ふちは暗く落とす
xx=np.clip(x/.98,-1,1); mid=.10*xx; top=mid+.74*(1-np.abs(xx)**2.1)**.8; bot=mid-.60*(1-np.abs(xx)**2.0)**.9; lid=np.minimum(-y-bot,top+y); al=np.clip(lid/.03,0,1)*(np.abs(x)<.98); q0=np.hypot(x,y/1.0); col=col*np.clip(.18+lid/.30,0,1)[...,None]
iris=Image.fromarray((np.dstack([np.clip(col,0,1),al])*255).astype(np.uint8),'RGBA').resize((256,256),Image.LANCZOS)
# ひとみ：とがった縦長。ふちだけ赤黒くにじむ
w=.5*np.clip(1-np.abs(y/.96)**1.7,0,1); d=np.abs(x)-w; a=np.clip(-d/.06,0,1)*(np.abs(y)<.96); a=G(a,1.5); pu=np.dstack([np.full((n,n),.03),np.full((n,n),.008),np.zeros((n,n)),a]); pup=Image.fromarray((pu*255).astype(np.uint8),'RGBA').resize((256,256),Image.LANCZOS)
s=Image.new('RGBA',(512,256)); s.paste(iris,(0,0)); s.paste(pup,(256,0)); s.save(D+'/fx_dragon_eye.png')
b=Image.new('RGB',(768,256),(10,8,8)); b.paste(iris,(0,0),iris); p2=pup.resize((110,240)); b.paste(p2,(73,8),p2); b.paste(iris,(256,0),iris); p3=pup.resize((26,236)); b.paste(p3,(371,10),p3); b.paste((60,60,60),(512,0,768,256)); b.paste(pup,(512,0),pup); b.save(D+'/eye.jpg')
