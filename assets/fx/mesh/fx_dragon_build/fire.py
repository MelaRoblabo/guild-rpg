# 炎のかたまりを立体の流体計算で作り、4x4 のコマにする
import numpy as np, scipy.fft as F, scipy.ndimage as N, time, os
from PIL import Image
n=112; rng=np.random.default_rng(5); t0=time.time(); D=os.path.dirname(os.path.abspath(__file__))
g=np.arange(n,dtype=np.float32); Z,Y,X=np.meshgrid(g,g,g,indexing='ij'); c=n/2
k=np.fft.fftfreq(n).astype(np.float32)*2*np.pi; kz=k[:,None,None]; ky=k[None,:,None]; kx=k[None,None,:n//2+1].copy(); kx=np.abs(kx); K2=kz**2+ky**2+kx**2; K2[0,0,0]=1
rf=lambda a:F.rfftn(a,workers=8); ir=lambda a:F.irfftn(a,s=(n,n,n),workers=8).astype(np.float32)
def noise(p,lo,hi):
    a=rf(rng.standard_normal((n,n,n),dtype=np.float32)); q=np.sqrt(K2)*n/(2*np.pi); a*=(q>lo)&(q<hi); a/=np.maximum(q,1)**p; r=ir(a); return r/r.std()
r=np.sqrt((X-c)**2+(Y-c)**2+((Z-c*.92))**2)
blob=np.clip((n*.115*(1+.3*noise(1.6,2,12))-r)/3,0,1); T=blob*(1+.25*noise(1.2,4,30)); T=np.clip(T,0,1.6).astype(np.float32); S=blob*.6
u=[noise(1.7,2,26)*1.0 for _ in range(3)]   # z,y,x
def project(u):
    a=[rf(q) for q in u]; d=(kz*a[0]+ky*a[1]+kx*a[2])/K2; return [ir(a[0]-kz*d),ir(a[1]-ky*d),ir(a[2]-kx*d)]
def adv(q,u,o=1): return N.map_coordinates(q,[Z-u[0],Y-u[1],X-u[2]],order=o,mode='constant')
u=project(u); fr=[]; steps=54
for s in range(steps):
    ex=max(0,1-s/15)
    if ex: # 爆ぜる：外へ押す
        rr=r+1e-3; w=blob if s==0 else np.clip(T,0,1); v=2.3*ex*w; u=[u[0]+v*(Z-c*.92)/rr*.6,u[1]+v*(Y-c)/rr*.6,u[2]+v*(X-c)/rr*.6]
        T=T+w*.03*ex
    u[0]=u[0]+T*.085
    if s%2==0:
        # 渦を強める
        gr=lambda a,ax:np.gradient(a,axis=ax); wz=gr(u[2],1)-gr(u[1],2); wy=gr(u[0],2)-gr(u[2],0); wx=gr(u[1],0)-gr(u[0],1); m=np.sqrt(wx*wx+wy*wy+wz*wz); a=[gr(m,i) for i in range(3)]; l=np.sqrt(sum(q*q for q in a))+1e-4; a=[q/l for q in a]; e=.55
        # 並びは z,y,x
        W=[wz,wy,wx]; u=[u[0]+e*(a[1]*wx-a[2]*wy)*1,u[1]+e*(a[2]*wz-a[0]*wx),u[2]+e*(a[0]*wy-a[1]*wz)]
    if ex<=0: u=project(u)
    u=[adv(q,u)*.985 for q in u]; T=adv(T,u); S=adv(S,u); S=S*.985+np.clip(T-.15,0,1)*.02; T=np.clip(T-.0055-.012*np.clip(T,0,1)**2-(.004 if s>34 else 0),0,None)*.99
    if s>=5 and (s-5)%3==0: fr.append((T.copy(),S.copy()))
print(len(fr),'sim',time.time()-t0)
cell=256; sheet=np.zeros((1024,1024,4),np.float32)
for i,(T,S) in enumerate(fr[:16]):
    # 手前から積む（y=奥行き）
    em=np.clip(T,0,1.5); de=np.clip(em*.16+S*.035,0,None); A=1-np.exp(-de*1.5); tr=np.cumprod(1-A,axis=1); tr=np.concatenate([np.ones((n,1,n),np.float32),tr[:,:-1]],1); w=A*tr
    al=w.sum(1); t=(w*em).sum(1)/np.maximum(al,1e-4); lit=(w*np.gradient(em,axis=0)).sum(1)
    big=lambda q:np.clip(N.zoom(q,cell/n,order=3),0,None); al,t=big(al),big(t); al=al[::-1]; t=t[::-1]
    al=np.clip((al-.05)/.8,0,1); h=np.clip(t/max(.62,np.percentile(t[al>.3],88) if (al>.3).any() else .62),0,1.25); st=np.array([0,.18,.4,.68,.95,1.25]); C=np.array([[.05,.03,.03],[.32,.06,.02],[.86,.22,.03],[1,.52,.08],[1,.82,.36],[1,.96,.78]]); col=np.stack([np.interp(h,st,C[:,q]) for q in range(3)],-1)
    e=np.minimum.reduce([np.arange(cell),np.arange(cell)[::-1]]); m=np.clip((e-3)/12,0,1); al=al*m[:,None]*m[None,:]*np.clip(h*4.5+.1,0,1)
    y,x=divmod(i,4); sheet[y*cell:(y+1)*cell,x*cell:(x+1)*cell]=np.dstack([col,al])
im=Image.fromarray((np.clip(sheet,0,1)*255).astype(np.uint8),'RGBA'); im.save(D+'/fx_fire_burst.png'); b=Image.new('RGB',(1024,1024),(18,14,16)); b.paste(im,(0,0),im); b.save(D+'/fire.jpg'); print('all',time.time()-t0)
