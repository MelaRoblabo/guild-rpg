# 亜空間の空・裂け目・流れる線（すべて計算で作る）
import numpy as np, scipy.ndimage as N, os
from PIL import Image
D=os.path.dirname(os.path.abspath(__file__)); rg=np.random.default_rng(21)
def fb(n,m,p,lo=1,hi=400,ay=1): # 端がつながる雲
    f=np.fft.rfft2(rg.standard_normal((n,m))); y=np.fft.fftfreq(n)[:,None]*n*ay; x=np.fft.rfftfreq(m)[None]*m; q=np.hypot(x,y); f*=(q>=lo)&(q<=hi); f/=np.maximum(q,1)**p; a=np.fft.irfft2(f,s=(n,m)); return a/a.std()
def warp(a,dx,dy):
    n,m=a.shape; y,x=np.mgrid[0:n,0:m]; return N.map_coordinates(a,[y+dy,x+dx],order=1,mode='grid-wrap')
S=1024
sm=lambda x,l,h:(lambda t:t*t*(3-2*t))(np.clip((x-l)/(h-l),0,1))
C=lambda h:np.array([int(h[i:i+2],16)/255 for i in(0,2,4)])**2.2
# ガスを12枚の層で重ねる：奥ほど青く、手前ほど暗いちりが隠す
big=fb(S,S,2.1,1,9); hue=fb(S,S,2.2,1,7); wx=fb(S,S,1.9,1,40); wy=fb(S,S,1.9,1,40); fila=fb(S,S,1.75,2,400)
img=C('07071c')[None,None]*np.ones((S,S,1))+C('1a1a5e')[None,None]*np.exp(big*.55)[...,None]*.35; Lr=12
for i in range(Lr):
    z=i/(Lr-1); f=warp(.6*fb(S,S,1.8,2,420)+.45*fila,wx*(16+22*z)+i*9,wy*(16+22*z)-i*7); den=np.exp(1.25*f+1.0*big-1.05)*.105; den=np.minimum(den,.8)
    t=sm(hue+.35*f,-.9,1.3)[...,None]; c=C('2b3fb0')*(1-t)+C('7a2fc4')*t; c=c*(1-.25*z)+C('b79cff')*.22*sm(big+.4*f,1.1,2.6)[...,None]
    img=img*np.exp(-den*(.55+.7*z))[...,None]+c*(den*1.15)[...,None]
    du=np.exp(1.5*warp(fb(S,S,1.7,3,420),wy*20,wx*20)-.9*big-2.5)*.09; img*=np.exp(-np.minimum(du,.7))[...,None]
st=np.zeros((S,S))
for q,l,h,r in((3000,.04,.2,.5),(360,.25,.7,.6),(34,1.1,2.4,.9)):
    t=np.zeros((S,S)); t[rg.integers(0,S,q),rg.integers(0,S,q)]=rg.uniform(l,h,q); t=N.gaussian_filter(t,r,mode='wrap'); st+=t*2*np.pi*r*r*.8
gl=N.gaussian_filter(np.where(st>1,st,0),5,mode='wrap')*6; img+=st[...,None]*np.array([.9,.92,1])+gl[...,None]*np.array([.4,.35,1])*.25
img=1-np.exp(-(img**1.18)*1.05); img=np.clip(img,0,1)**(1/2.2)
Image.fromarray((img*255+rg.random((S,S,1))-.5).clip(0,255).astype('uint8')).save(D+'/fx_warp_space.jpg',quality=90)
# 裂け目：縦。中央が太く、両端は点。白金の芯・金・紫のふち・枝
H,W=1024,512; y,x=np.mgrid[0:H,0:W].astype(float); t=y[:,0]/(H-1)*2-1
def path(p,am,top=42): f=np.fft.rfft(rg.standard_normal(H)); q=np.arange(len(f)); f*=((q>1)&(q<top))/np.maximum(q,1)**p; z=np.fft.irfft(f,H); return z/np.abs(z).max()*am
cx=W/2+(path(1.15,30))*(1-t**2)**.5; w=(1-np.abs(t)**1.7)**1.1*17*(1+.35*path(.8,1,12)); w=np.clip(w,0,None)
sl=np.gradient(cx)[:,None]; dist=np.abs(x-cx[:,None])/np.sqrt(1+np.clip(N.gaussian_filter1d(sl,3,axis=0),-3,3)**2); cs=N.gaussian_filter1d(cx,16)[:,None]; ws=N.gaussian_filter1d(w,16)[:,None]; inside=np.clip((w[:,None]-dist)/2.2,0,1); e=np.clip(dist-w[:,None],0,None); env=((1-t**2)**.8)[:,None]
g1=np.exp(-e/5)*env; es=np.clip(np.abs(x-cs)-ws*.6,0,None); g2=np.exp(-es/24)*env; g3=np.exp(-es/62)*env
br=np.zeros((H,W))
for i in range(15): # 枝のひび
    y0=int(rg.uniform(.14,.86)*H); sd=rg.choice([-1,1]); X,Y=cx[y0],float(y0); an=(0 if sd>0 else np.pi)+rg.uniform(-.9,.9); L=int(rg.uniform(60,165)*(1-abs(t[y0])*.6)); wd=2.4
    for s in range(L):
        if s%14==0: an+=rg.uniform(-.55,.55)
        X+=np.cos(an); Y+=np.sin(an); k=wd*(1-s/L)
        if 3<X<W-4 and 3<Y<H-4:
            yy,xx=np.mgrid[int(Y)-3:int(Y)+4,int(X)-3:int(X)+4]; q=np.clip(k-np.hypot(xx-X,yy-Y)+.5,0,1); s_=br[int(Y)-3:int(Y)+4,int(X)-3:int(X)+4]; np.maximum(s_,q,out=s_)
bg=N.gaussian_filter(br,5)*3
col=np.zeros((H,W,3)); al=np.zeros((H,W))
for m,c in((g3*.5,'5a24d6'),(g2*.8+bg*.8,'8a4dff'),(g1,'ffcf7a'),(np.maximum(inside,br),'fffaf0')):
    m=np.clip(m,0,1); q=C(c)**(1/2.2); col=col*(1-m[...,None])+q*m[...,None]; al=1-(1-al)*(1-m)
ed=np.clip(np.minimum(x,W-1-x)/60,0,1); ed=ed*ed*(3-2*ed); al*=ed; col=np.where(al[...,None]>.004,col/np.maximum(1-np.prod([1]),1) if False else col/np.maximum(al/np.maximum(ed,1e-3),1e-3)[...,None],0.6)
Image.fromarray((np.dstack([np.clip(col,0,1),np.clip(al,0,1)])*255).astype('uint8'),'RGBA').save(D+'/fx_warp_rift.png',optimize=True)
# 流れる線：横がつながる帯。細い線ほど明るい
H,W=256,1024; im=np.zeros((H,W,4)); lum=np.zeros((H,W)); hue=np.zeros((H,W))
for i in range(330):
    y0=rg.uniform(5,H-6); L=int(rg.uniform(120,720)); x0=rg.integers(0,W); r=rg.choice([.55,.8,1.3,2.2],p=[.45,.3,.17,.08]); b=rg.uniform(.15,1)/(r**.4); u=np.arange(L)/L; pr=(np.sin(np.pi*u**.6))**1.4*b; xs=(x0+np.arange(L))%W
    ys=np.arange(max(0,int(y0-6)),min(H,int(y0+7))); lum[np.ix_(ys,xs)]+=np.exp(-((ys-y0)/r)**2)[:,None]*pr
soft=N.gaussian_filter(lum,(7,30),mode=('constant','wrap')); neb=np.clip(fb(H,W,1.2,1,60,5)*.5+.5,0,1); L=np.clip(lum,0,1.4); a=np.clip(L*.95+soft*.9+neb*.1,0,1); e=np.clip(np.minimum(np.arange(H),H-1-np.arange(H))/44,0,1); e=e*e*(3-2*e); a*=e[:,None]
q=np.clip(L,0,1)[...,None]; c=np.array([.42,.2,.95])*(1-q)+np.array([1,.95,1])*q; bl=np.clip(fb(H,W,1.3,1,8,6),0,1)[...,None]*(1-q); c=c*(1-.6*bl)+np.array([.2,.42,1])*.6*bl
Image.fromarray((np.dstack([np.clip(c,0,1),a])*255).astype('uint8'),'RGBA').save(D+'/fx_warp_flow.png',optimize=True)
s=Image.new('RGB',(1560,1024),(16,12,26)); s.paste(Image.open(D+'/fx_warp_space.jpg').resize((1024,1024)),(0,0)); r=Image.open(D+'/fx_warp_rift.png').resize((380,760)); s.paste(r,(1100,0),r); f=Image.open(D+'/fx_warp_flow.png').resize((536,240)); s.paste(f,(1024,775),f); s.save(D+'/tex.jpg')
