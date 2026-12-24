from collections import defaultdict
# 開くことを前提にした宝箱。x=横, y=奥行き（手前が -y）, z=高さ。底の中心が原点
import bpy, math, random, sys, os
from mathutils import Vector
OUT=os.path.dirname(os.path.abspath(__file__))
random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
parts=defaultdict(list)
mats={}
def mat(n):
    if n not in mats: mats[n]=bpy.data.materials.new(n)
    return mats[n]
NM=('wood','iron','brass','gold','stone','block','cloth','glow')
for n in NM: mat(n)
KK=.42
def add(who,name,verts,faces,m,axis=0,bevel=.02,smooth=False,segs=1):
    me=bpy.data.meshes.new(name); me.from_pydata([Vector(v) for v in verts],[],faces); me.update()
    o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active=o; o.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
    if bevel:
        b=o.modifiers.new('b','BEVEL'); b.width=bevel; b.segments=segs; b.limit_method='ANGLE'; b.angle_limit=math.radians(40)
        bpy.ops.object.modifier_apply(modifier='b')
    me=o.data
    off=Vector((random.random()*50,random.random()*50,random.random()*50)); r=random.random()
    a=me.attributes.new('gp','FLOAT_VECTOR','POINT'); c=me.attributes.new('rnd','FLOAT','POINT')
    for i,v in enumerate(me.vertices):
        p=v.co; q=(p.x,p.y,p.z) if axis==0 else ((p.y,p.x,p.z) if axis==1 else (p.z,p.x,p.y))
        a.data[i].vector=(Vector(q)*KK+off); c.data[i].value=r
    me.materials.append(mat(m))
    for f in me.polygons: f.use_smooth=smooth
    o.select_set(False); parts[who].append(o); return o
def box(who,n,x0,x1,y0,y1,z0,z1,m,axis=0,bevel=.02,skip=()):
    v=[(x,y,z) for x in(x0,x1) for y in(y0,y1) for z in(z0,z1)]
    f={'-x':(0,1,3,2),'+x':(4,6,7,5),'-y':(0,4,5,1),'+y':(2,3,7,6),'-z':(0,2,6,4),'+z':(1,5,7,3)}
    return add(who,n,v,[g for k,g in f.items() if k not in skip],m,axis,bevel)
def prism(who,n,poly,x0,x1,m,axis=0,bevel=.015,smooth=False):  # poly: (y,z) の輪
    k=len(poly); v=[(x0,y,z) for y,z in poly]+[(x1,y,z) for y,z in poly]
    f=[tuple(range(k)),tuple(range(2*k-1,k-1,-1))]+[(i,(i+1)%k,(i+1)%k+k,i+k) for i in range(k)]
    return add(who,n,v,f,m,axis,bevel,smooth)
def soft(o):
    for p in o.data.polygons: p.use_smooth=True
    o.data.set_sharp_from_angle(angle=math.radians(30))
def rivet(who,p,nrm,r=.062,m='brass'):
    nrm=Vector(nrm).normalized(); a=nrm.orthogonal().normalized(); b=nrm.cross(a); p=Vector(p); v=[];k=8
    for rr,h in((1,0),(.72,.6)):
        for i in range(k):
            t=2*math.pi*i/k; v.append(p+(a*math.cos(t)+b*math.sin(t))*r*rr+nrm*r*h)
    v.append(p+nrm*r*.85)
    f=[(i,(i+1)%k,(i+1)%k+k,i+k) for i in range(k)]+[(i+k,(i+1)%k+k,2*k) for i in range(k)]
    add(who,'rivet',v,f,m,0,0,True)
def tube(who,n,pts,r,m,k=8,closed=False):
    v=[];f=[];N=len(pts)
    for i,p in enumerate(pts):
        p=Vector(p); q=Vector(pts[(i+1)%N] if closed or i<N-1 else pts[i]); o=Vector(pts[i-1] if closed or i else pts[i]); d=(q-o).normalized()
        a=d.cross(Vector((0,0,1)) if abs(d.z)<.9 else Vector((0,1,0))).normalized(); b=d.cross(a)
        v+=[p+(a*math.cos(2*math.pi*j/k)+b*math.sin(2*math.pi*j/k))*r for j in range(k)]
    for i in range(N if closed else N-1):
        for j in range(k): f.append((i*k+j,i*k+(j+1)%k,((i+1)%N)*k+(j+1)%k,((i+1)%N)*k+j))
    if not closed: f+=[tuple(range(k)),tuple(range(N*k-1,(N-1)*k-1,-1))]
    add(who,n,v,f,m,0,0,True)

W,D,H=5.6,3.5,2.1
K=.42   # 質感の細かさ（宝箱より大きい模型なので、模様を引きのばす）
tau=2*math.pi
def lathe(who,prof,n,m,cx=0,cy=0,smooth=False,a0=0):
    v=[(cx+r*math.cos(a0+tau*i/n),cy+r*math.sin(a0+tau*i/n),z) for r,z in prof for i in range(n)]; f=[]
    for j in range(len(prof)-1):
        for i in range(n): f.append((j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i))
    f+=[tuple(range(n)),tuple(range(len(prof)*n-1,(len(prof)-1)*n-1,-1))]
    o=add(who,'lathe',v,f,m,2,0,smooth)
    if smooth: soft(o)
    return o
def ringY(who,outer,inner,y0,y1,m):      # 手前を向いた輪（outer・inner は同じ数の (x,z)）
    k=len(outer); v=[(x,y,z) for y in(y0,y1) for p in(outer,inner) for x,z in p]; f=[]
    for i in range(k):
        j=(i+1)%k; f+=[(i,j,k+j,k+i),(2*k+i,3*k+i,3*k+j,2*k+j),(i,2*k+i,2*k+j,j),(k+i,k+j,3*k+j,3*k+i)]
    return add(who,'ring',v,f,m,0,0)
def slab(who,P,y0,y1,m,ax=0):
    k=len(P); v=[(x,y,z) for y in(y0,y1) for x,z in P]
    return add(who,'slab',v,[tuple(range(k)),tuple(range(2*k-1,k-1,-1))]+[(i,(i+1)%k,(i+1)%k+k,i+k) for i in range(k)],m,ax,0)
def circ(r,k,a0=0,cx=0,cz=0): return [(cx+r*math.cos(a0+tau*i/k),cz+r*math.sin(a0+tau*i/k)) for i in range(k)]
def B(who,x0,x1,y0,y1,z0,z1,m,ax=0): return box(who,'b',x0,x1,y0,y1,z0,z1,m,ax,0)

# ---- 歯車（手前を向く。中心が原点）----
def gear(who,R,n,t,spokes,rich):
    out=[]; inn=[]; r0=R*.86; ri=R*.68
    for i in range(n):
        for u,r in((.02,r0),(.30,r0),(.39,R),(.93-.0,R)) if False else ((.0,r0),(.42,r0),(.54,R),(.88,R)):
            a=tau*(i+u)/n; out.append((r*math.cos(a),r*math.sin(a))); inn.append((ri*math.cos(a),ri*math.sin(a)))
    ringY(who,out,inn,-t/2,t/2,'brass')
    if rich:
        k=28; ringY(who,circ(R*.80,k),circ(R*.73,k),-t/2-.09*R/3,t/2+.09*R/3,'gold')
    for i in range(spokes):
        a=tau*(i+.5)/spokes; c,s=math.cos(a),math.sin(a); w0,w1=R*.115,R*.07
        P=[(c*r-s*w,s*r+c*w) for r,w in((R*.2,-w0),(R*.70,-w1),(R*.70,w1),(R*.2,w0))]; slab(who,P,-t*.32,t*.32,'brass')
    k=16 if rich else 12
    slab(who,circ(R*.27,k),-t*.62,t*.62,'iron'); slab(who,circ(R*.17,k),-t*.8,t*.8,'gold')
    if rich: slab(who,circ(R*.07,8),-t*.95,t*.95,'iron')
gear('gearL',3,14,.72,6,True); gear('gearS',2,10,.6,5,False)

# ---- 壁 12×11 ----
def wall(who):
    h=.8
    B(who,-6,6,-h-.3,h+.3,0,.9,'stone'); B(who,-6,6,-h-.12,h+.12,.9,1.7,'stone')
    for i in range(8):
        a=-6+1.5*i; B(who,a+.03,a+1.47,-h+.12,h-.12,1.6,8.5,'wood',2)
    for x in(-5.65,-3,3,5.65):
        w=.35; B(who,x-w,x+w,-h,h,1.6,8.4,'iron',2)
        for z in(2.6,4.9,7.2):
            for s in(-1,1): rivet(who,(x,s*h,z),(0,s,0),.17)
    B(who,-6,6,-h-.08,h+.08,8.2,8.9,'iron')
    for s in(-1,1):   # 歯車がはまる丸い座
        k=20; ringY(who,circ(2.35,k,0,0,4.95),circ(1.95,k,0,0,4.95),*sorted((s*h*.8,s*(h+.18))),'gold')
        for x in(-4.3,-1.5,1.5,4.3): rivet(who,(x,s*(h+.08),8.55),(0,s,0),.17)
    B(who,-6,6,-h-.38,h+.38,8.9,9.3,'gold'); B(who,-6,6,-h-.16,h+.16,9.3,9.75,'stone')
    for x in(-4.95,-1.65,1.65,4.95):
        B(who,x-1.02,x+1.02,-h-.16,h+.16,9.7,10.75,'stone'); B(who,x-1.12,x+1.12,-h-.26,h+.26,10.75,11,'gold')
wall('wall')

# ---- 塔 高さ 24 ----
n=12; a0=tau/24
lathe('tower',[(3.5,0),(3.5,.9),(3.15,1.1),(3.15,1.9)],n,'stone',a0=a0)
lathe('tower',[(2.75,1.9),(2.7,6.2)],n,'stone',a0=a0)
lathe('tower',[(3.0,6.2),(3.0,6.9)],n,'gold',a0=a0)
for i in range(n):         # 縦板の胴
    a=a0+tau*(i+.5)/n; c,s=math.cos(a),math.sin(a); r=2.58; w=.66
    P=[(r*c+s*w,r*s-c*w),(r*c-s*w,r*s+c*w),(1.9*c-s*w*.8,1.9*s+c*w*.8),(1.9*c+s*w*.8,1.9*s-c*w*.8)]
    v=[(x,y,z) for z in(6.9,13.2) for x,y in P]
    add('tower','plank',v,[(0,1,2,3),(7,6,5,4)]+[(q,(q+1)%4,(q+1)%4+4,q+4) for q in range(4)],'wood',2,0)
lathe('tower',[(2.78,9.6),(2.78,10.2)],n,'iron',a0=a0)
lathe('tower',[(2.7,13.0),(3.0,13.2),(3.55,14.2),(3.55,14.7)],n,'gold',a0=a0)
lathe('tower',[(3.45,14.7),(3.45,15.3),(2.9,15.3)],n,'stone',a0=a0)
for i in range(8):
    a=tau*i/8; c,s=math.cos(a),math.sin(a); w=.72; ro,ri=3.62,2.95
    P=[(ro*c+s*w,ro*s-c*w),(ro*c-s*w,ro*s+c*w),(ri*c-s*w*.85,ri*s+c*w*.85),(ri*c+s*w*.85,ri*s-c*w*.85)]
    v=[(x,y,z) for z in(15.2,16.5) for x,y in P]
    add('tower','merlon',v,[(0,1,2,3),(7,6,5,4)]+[(q,(q+1)%4,(q+1)%4+4,q+4) for q in range(4)],'stone',2,0)
lathe('tower',[(2.1,15.0),(2.1,18.2)],n,'stone',a0=a0)
def window(who,cx,cz,w,h,ang,r):
    # 塔の胴に付ける明るい窓。ang＝向き
    c,s=math.cos(ang),math.sin(ang); P=[(-w,-h),(w,-h),(w,h*.45)]+[(w*math.cos(t*math.pi/6),h*.45+w*math.sin(t*math.pi/6)) for t in range(1,6)]+[(-w,h*.45)]
    for q,o,m in((1.45,.07,'gold'),(1,.11,'glow')):
        k=len(P); v=[((r+oo)*c-s*x*q,(r+oo)*s+c*x*q,cz+z*(1+(q-1)*.55)) for oo in(-.25,o) for x,z in P]
        add(who,'win',v,[tuple(range(k,2*k))]+[(i,(i+1)%k,(i+1)%k+k,i+k) for i in range(k)],m,2,0)
for i in range(4): window('tower',0,16.9,.34,.62,-math.pi/2+i*math.pi/2,2.1*math.cos(math.pi/n))
for i in(0,1,3): window('tower',0,11.7,.36,.7,-math.pi/2+i*math.pi/2,2.6)
lathe('tower',[(2.75,18.0),(2.75,18.35),(1.5,20.6),(.55,22.9),(.12,23.4)],n,'gold',a0=a0)
lathe('tower',[(.02,23.2),(.3,23.45),(.36,23.7),(.2,23.95),(.03,24.2)],8,'brass',smooth=True)

# ---- 門 14×17。開口は幅7・起拱 6.5・頂 10 ----
G='gate'; d=1.5; R=3.5; zs=6.5; N=12
for s in(-1,1):
    x=sorted((s*5.1,s*7)); B(G,x[0],x[1],-d-.35,d+.35,0,13,'stone',2)
    x=sorted((s*4.95,s*7.12)); B(G,x[0],x[1],-d-.55,d+.55,0,1.2,'stone')
    x=sorted((s*4.95,s*7.12)); B(G,x[0],x[1],-d-.5,d+.5,6.1,6.8,'gold')
    x=sorted((s*4.5,s*5.2)); B(G,x[0],x[1],-d,d,0,12.2,'iron',2)
# アーチの上の板
T=[math.pi*(1-i/N) for i in range(N+1)]; ro=4.55
for i in range(N):
    a,b=T[i],T[i+1]; P=[(ro*math.cos(a),zs+ro*math.sin(a)),(ro*math.cos(b),zs+ro*math.sin(b))]
    P=[(max(-4.5,min(4.5,x)),z) for x,z in P]
    if P[1][0]-P[0][0]<.02: continue
    slab(G,[P[0],P[1],(P[1][0],12.2),(P[0][0],12.2)],-d+.25,d-.25,'wood',2)
for i in range(N+1-1):   # くさび石
    a,b=T[i],T[i+1]; e=.003; m='gold' if i%2 else 'block'; q=.12 if i%2 else 0
    slab(G,[(R*math.cos(a-e),zs+R*math.sin(a-e)),((ro+.1+q)*math.cos(a-e),zs+(ro+.1+q)*math.sin(a-e)),((ro+.1+q)*math.cos(b+e),zs+(ro+.1+q)*math.sin(b+e)),(R*math.cos(b+e),zs+R*math.sin(b+e))],-d-.15-q,d+.15+q,m)
slab(G,[(-.5,9.85),(-.8,11.7),(.8,11.7),(.5,9.85)],-d-.5,d+.5,'gold')
for s in(-1,1):          # 迫り柱
    for j in range(5):
        z0=1.3*j; q=.12 if j%2 else 0; x=sorted((s*R,s*(ro+q))); B(G,x[0],x[1],-d-.15-q,d+.15+q,z0+.005,z0+1.295,'block' if j%2 else 'gold')
B(G,-7,7,-d-.7,d+.7,12.2,12.75,'gold'); B(G,-7,7,-d-.3,d+.3,12.75,13.2,'iron')
for i in range(8): B(G,-6.9+i*1.725+.03,-6.9+(i+1)*1.725-.03,-d+.05,d-.05,13.1,15,'wood',2)
B(G,-7,7,-d-.5,d+.5,14.9,15.35,'gold'); B(G,-7,7,-d-.25,d+.25,15.35,15.8,'stone')
for x in(-5.9,-2.95,0,2.95,5.9): B(G,x-.95,x+.95,-d-.25,d+.25,15.75,16.75,'stone'); B(G,x-1.05,x+1.05,-d-.35,d+.35,16.75,17,'gold')
for s in(-1,1):          # 宝箱と同じ錠の盾
    P=[(-1.2,15.1),(1.2,15.1),(1.2,13.1),(.75,12.3),(0,11.95),(-.75,12.3),(-1.2,13.1)]
    slab(G,P,*sorted((s*(d+.1),s*(d+.95))),'gold'); slab(G,[(x*.74,13.75+(z-13.75)*.74) for x,z in P],*sorted((s*(d+.5),s*(d+1.08))),'iron')
    slab(G,circ(.3,10,0,0,13.85),*sorted((s*(d+.6),s*(d+1.2))),'glow'); slab(G,[(-.13,13.8),(.13,13.8),(.22,12.95),(-.22,12.95)],*sorted((s*(d+.6),s*(d+1.2))),'glow')

# ---- 扉の片側。蝶番が x=0、反対は 180度回して使う ----
Dd='door'; t=.28
def top(x): return zs+math.sqrt(max(0,(R-.06)**2-(R-.03-x)**2))
for i in range(4):
    a,b=.03+i*.86,.03+(i+1)*.86; M=4; P=[(a+.015,.05),(b-.015,.05)]+[(b-.015-(b-a-.03)*j/M,top(b-.015-(b-a-.03)*j/M)) for j in range(M+1)]
    slab(Dd,P,-t,t,'wood',2)
for z in(1.3,4.1,6.9):
    B(Dd,.03,3.3,-t-.1,t+.1,z-.3,z+.3,'iron')
    for x in(.5,1.3,2.1,2.9):
        for s in(-1,1): rivet(Dd,(x,s*(t+.1),z),(0,s,0),.13)
B(Dd,3.2,3.47,-t-.06,t+.06,.05,9.85,'iron',2); B(Dd,.02,.25,-t-.06,t+.06,.05,6.4,'iron',2)
for s in(-1,1):
    slab(Dd,circ(.34,10,0,2.6,5.3),*sorted((s*t,s*(t+.2))),'gold')
    tube(Dd,'ringh',[(2.6+.52*math.sin(tau*i/14),s*(t+.26),4.78+.52*math.cos(tau*i/14)) for i in range(14)],.1,'brass',6,True)

# ---- ばね（底が z=0、高さ 8）----
S='spring'; turns=10; seg=16; Rr=2.7
pts=[]
for i in range(turns*seg+1):
    a=tau*i/seg; u=i/(turns*seg); z=.3+(8-.6)*min(1,max(0,(u-.06)/.88)); pts.append((Rr*math.cos(a),Rr*math.sin(a),z))
tube(S,'coil',pts,.3,'gold',6)

# ---- 旗と垂れ幕 ----
F='flag'; lathe(F,[(.13,0),(.1,6)],6,'iron',smooth=True); lathe(F,[(.02,5.9),(.28,6.15),(.28,6.35),(.02,6.6)],8,'gold',smooth=True)
M=6; v=[]
for i in range(M+1):
    u=i/M; y=.28*math.sin(u*5.2)*u**.5; hgt=1.0*(1-u*.93); v+=[(.1+3.4*u,y,4.75+hgt),(.1+3.4*u,y,4.75-hgt)]
fs=[(2*i,2*i+2,2*i+3,2*i+1) for i in range(M)]
add(F,'cloth',v,fs,'cloth',0,0,True); o=add(F,'cloth',[(x,y+.03,z) for x,y,z in v],fs,'cloth',0,0,True)
for p in o.data.polygons: pass
def orient(o,yy):
    if sum(p.normal.y for p in o.data.polygons)*yy<0: o.data.flip_normals()
orient(parts[F][-2],-1); orient(parts[F][-1],1)
Q='banner'
for w,m,y in((1.25,'gold',.0),(1.05,'cloth',.05)):
    e=1.25-w; P=[(-w,0-e),(w,0-e),(w,-5.4+e),(0,-6.6+e*1.6),(-w,-5.4+e)]
    slab(Q,P,-.08-y,.08+y,m)
tube(Q,'bar',[(-1.55,0,.02),(1.55,0,.02)],.14,'gold',6)
gk=[]
for i in range(8):
    for u,r in((0,.5),(.45,.5),(.55,.68),(.95,.68)):
        a=tau*(i+u)/8; gk.append((r*math.cos(a),-2.7+r*math.sin(a)))
ringY(Q,gk,[(x*.42,-2.7+(z+2.7)*.42) for x,z in gk],-.17,.17,'gold')
res={}
for who,l in parts.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in l: o.select_set(True)
    bpy.context.view_layer.objects.active=l[0]; bpy.ops.object.join(); o=bpy.context.object; o.name=who; o.data.name=who
    res[who]=o; o.data.calc_loop_triangles(); print(who,'tris',len(o.data.loop_triangles),'dims',tuple(round(x,3) for x in o.dimensions))
# UV：2つを1枚に
bpy.ops.object.select_all(action='DESELECT')
for o in res.values(): o.select_set(True); o.data.uv_layers.new(name='UVMap')
bpy.context.view_layer.objects.active=res['gate']; bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(60),island_margin=.0025,area_weight=0,scale_to_bounds=False)
bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.0025,rotate=True)
bpy.ops.object.mode_set(mode='OBJECT')
# ---- 質感 ----
def nodes(m):
    m.use_nodes=True; t=m.node_tree; t.nodes.clear(); return t
def N_(t,k,**kw):
    n=t.nodes.new(k)
    for a,b in kw.items(): setattr(n,a,b)
    return n
def math_(t,op,a,b=None,c=False):
    n=N_(t,'ShaderNodeMath',operation=op,use_clamp=c)
    for i,x in enumerate((a,b)):
        if x is None: continue
        if isinstance(x,(int,float)): n.inputs[i].default_value=x
        else: t.links.new(x,n.inputs[i])
    return n.outputs[0]
def mix(t,f,a,b,mode='MIX'):
    n=N_(t,'ShaderNodeMix',data_type='RGBA',blend_type=mode)
    for s,x in((n.inputs[0],f),(n.inputs[6],a),(n.inputs[7],b)):
        if isinstance(x,(int,float)): s.default_value=x
        elif isinstance(x,tuple): s.default_value=(*x,1)
        else: t.links.new(x,s)
    return n.outputs[2]
def ramp(t,f,a,b):
    n=N_(t,'ShaderNodeMapRange',interpolation_type='SMOOTHSTEP'); t.links.new(f,n.inputs[0]); n.inputs[1].default_value=a; n.inputs[2].default_value=b; return n.outputs[0]
def noise(t,vec,scale,sc=(1,1,1),det=4,dist=0):
    m=N_(t,'ShaderNodeMapping'); m.inputs['Scale'].default_value=sc; t.links.new(vec,m.inputs[0])
    n=N_(t,'ShaderNodeTexNoise'); n.inputs['Scale'].default_value=scale; n.inputs['Detail'].default_value=det; n.inputs['Distortion'].default_value=dist; t.links.new(m.outputs[0],n.inputs[0]); return n.outputs[0]
sock={}
def rgb(h): 
    c=[int(h[i:i+2],16)/255 for i in(0,2,4)]; return tuple(x/12.92 if x<.04 else ((x+.055)/1.055)**2.4 for x in c)
for name in NM:
    t=nodes(mats[name]); gp=N_(t,'ShaderNodeAttribute',attribute_name='gp').outputs['Vector']; rnd=N_(t,'ShaderNodeAttribute',attribute_name='rnd').outputs['Fac']
    geo=N_(t,'ShaderNodeNewGeometry')
    bv=N_(t,'ShaderNodeBevel',samples=8); bv.inputs[0].default_value=.11
    dot=N_(t,'ShaderNodeVectorMath',operation='DOT_PRODUCT'); t.links.new(bv.outputs[0],dot.inputs[0]); t.links.new(geo.outputs['Normal'],dot.inputs[1])
    # 重なった部品の内側を拾って裏返る所は、面そのものの向きを使う
    okd=ramp(t,dot.outputs['Value'],.15,.5)
    vm=N_(t,'ShaderNodeMix',data_type='VECTOR'); t.links.new(okd,vm.inputs[0]); t.links.new(geo.outputs['Normal'],vm.inputs[4]); t.links.new(bv.outputs[0],vm.inputs[5])
    vn=N_(t,'ShaderNodeVectorMath',operation='NORMALIZE'); t.links.new(vm.outputs[1],vn.inputs[0]); bvn=vn.outputs[0]
    ao=N_(t,'ShaderNodeAmbientOcclusion',samples=16,only_local=True); ao.inputs['Distance'].default_value=1.0
    edge=math_(t,'MULTIPLY',okd,math_(t,'SUBTRACT',1,ramp(t,dot.outputs['Value'],.8,.995)))
    blot=noise(t,gp,1.1,det=3); wear=math_(t,'MULTIPLY',edge,ramp(t,noise(t,gp,3.5),.35,.6),True)
    dirt=ramp(t,ao.outputs['AO'],.35,.95)
    if name=='wood':
        grain=noise(t,gp,3.2,(.16,2.2,2.2),6,1.2); fine=noise(t,gp,14,(.05,2.5,2.5),3)
        base=mix(t,ramp(t,grain,.32,.68),rgb('70472a'),rgb('c08c54')); base=mix(t,math_(t,'MULTIPLY',ramp(t,fine,.5,.72),.45),base,rgb('5c3a20'))
        base=mix(t,.55,base,mix(t,rnd,rgb('8c8680'),rgb('b4aa9c')),'OVERLAY'); base=mix(t,math_(t,'MULTIPLY',wear,.55),base,rgb('ecc890'))
        h=math_(t,'ADD',math_(t,'MULTIPLY',grain,.6),math_(t,'MULTIPLY',fine,.35)); ro=math_(t,'ADD',.62,math_(t,'MULTIPLY',fine,.2)); me=0.0; bs=.35
    elif name=='iron':
        ham=N_(t,'ShaderNodeTexVoronoi',feature='SMOOTH_F1'); ham.inputs['Scale'].default_value=5; t.links.new(gp,ham.inputs[0])
        base=mix(t,blot,rgb('3e3f45'),rgb('636469')); base=mix(t,math_(t,'MULTIPLY',wear,.85),base,rgb('c0bcb2'))
        h=math_(t,'ADD',math_(t,'MULTIPLY',ham.outputs[0],.5),math_(t,'MULTIPLY',noise(t,gp,18),.12)); ro=math_(t,'SUBTRACT',.52,math_(t,'MULTIPLY',wear,.2)); me=.85; bs=.3
    elif name=='brass':

        sn=N_(t,'ShaderNodeSeparateXYZ'); t.links.new(bvn,sn.inputs[0]); st_=noise(t,gp,1.7,(1,1,3),2,.6)
        sh=math_(t,'ADD',math_(t,'MULTIPLY',sn.outputs[2],.42),math_(t,'ADD',math_(t,'MULTIPLY',sn.outputs[0],.12),math_(t,'MULTIPLY',st_,.95)))
        cr=N_(t,'ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].position=.12; e[0].color=(*rgb('542a07'),1); e[1].position=.95; e[1].color=(*rgb('ffe272'),1)
        for p,c in((.38,'b4740e'),(.62,'eaac24')): q=e.new(p); q.color=(*rgb(c),1)
        t.links.new(sh,cr.inputs[0])
        base=mix(t,math_(t,'MULTIPLY',wear,.9),cr.outputs[0],rgb('ffe99a'))
        h=noise(t,gp,9); ro=math_(t,'SUBTRACT',.4,math_(t,'MULTIPLY',wear,.14)); me=.9; bs=.12
    elif name=='gold':

        sn=N_(t,'ShaderNodeSeparateXYZ'); t.links.new(bvn,sn.inputs[0]); st_=noise(t,gp,1.7,(1,1,3),2,.6)
        sh=math_(t,'ADD',math_(t,'MULTIPLY',sn.outputs[2],.42),math_(t,'ADD',math_(t,'MULTIPLY',sn.outputs[0],.12),math_(t,'MULTIPLY',st_,.95)))
        cr=N_(t,'ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].position=.12; e[0].color=(*rgb('763f08'),1); e[1].position=.95; e[1].color=(*rgb('fff4a0'),1)
        for p,c in((.38,'d4900e'),(.62,'fcc82c')): q=e.new(p); q.color=(*rgb(c),1)
        t.links.new(sh,cr.inputs[0])
        base=mix(t,math_(t,'MULTIPLY',wear,.9),cr.outputs[0],rgb('fff4b8'))
        h=noise(t,gp,9); ro=math_(t,'SUBTRACT',.36,math_(t,'MULTIPLY',wear,.12)); me=.9; bs=.12
    elif name in('stone','block'):   # 金をかぶせた石積み
        br=N_(t,'ShaderNodeTexBrick'); br.inputs['Scale'].default_value=1.0; br.inputs['Mortar Size'].default_value=.022; br.inputs['Mortar Smooth'].default_value=.5
        br.inputs['Brick Width'].default_value=.95; br.inputs['Row Height'].default_value=.42
        for i,c in((1,(.35,.35,.35)),(2,(.75,.75,.75)),(3,(0,0,0))): br.inputs[i].default_value=(*c,1)
        sp=N_(t,'ShaderNodeSeparateXYZ'); t.links.new(N_(t,'ShaderNodeTexCoord').outputs['Object'],sp.inputs[0]); cb=N_(t,'ShaderNodeCombineXYZ')
        t.links.new(math_(t,'MULTIPLY',math_(t,'ADD',sp.outputs[0],sp.outputs[1]),KK),cb.inputs[0]); t.links.new(math_(t,'MULTIPLY',sp.outputs[2],KK),cb.inputs[1]); t.links.new(cb.outputs[0],br.inputs[0])
        fine=noise(t,gp,7); mo=math_(t,'SUBTRACT',1,br.outputs['Fac'])
        base=mix(t,blot,rgb('a2691a' if 1 else ''),rgb('dfa232')); base=mix(t,ramp(t,fine,.45,.75),base,rgb('f2c454'),'SOFT_LIGHT')
        if name=='stone': base=mix(t,.6,base,br.outputs['Color'],'OVERLAY'); base=mix(t,math_(t,'MULTIPLY',br.outputs['Fac'],.8),base,rgb('3a2008'))
        base=mix(t,math_(t,'MULTIPLY',wear,.7),base,rgb('fff0b0'))
        h=math_(t,'ADD',mo if name=='stone' else 0,math_(t,'MULTIPLY',fine,.45)); ro=math_(t,'ADD',.5,math_(t,'MULTIPLY',fine,.2)); me=.4; bs=.45
    elif name=='cloth':
        w=noise(t,gp,3); base=mix(t,w,rgb('8c1420'),rgb('cc2c30')); h=noise(t,gp,30); ro=math_(t,'ADD',.8,0); me=0.0; bs=.2
    else:
        base=mix(t,blot,rgb('ffd878'),rgb('fff2b8')); h=blot; ro=math_(t,'ADD',.6,0); me=0.0; bs=0.0
    base=mix(t,math_(t,'MULTIPLY',math_(t,'SUBTRACT',1,dirt),.65),base,(.006,.004,.003))
    bp=N_(t,'ShaderNodeBump'); bp.inputs['Strength'].default_value=bs; bp.inputs['Distance'].default_value=.14; t.links.new(h,bp.inputs['Height']); t.links.new(bvn,bp.inputs['Normal'])
    P=N_(t,'ShaderNodeBsdfPrincipled'); E=N_(t,'ShaderNodeEmission'); O=N_(t,'ShaderNodeOutputMaterial'); I=N_(t,'ShaderNodeTexImage'); I.name='TARGET'
    t.links.new(base,P.inputs['Base Color']); t.links.new(ro,P.inputs['Roughness']); P.inputs['Metallic'].default_value=me; t.links.new(bp.outputs[0],P.inputs['Normal']); t.links.new(P.outputs[0],O.inputs[0])
    sock[name]=(t,base,ro,me,P,E,O,I)
sc=bpy.context.scene; sc.render.engine='CYCLES'; sc.cycles.samples=12; sc.view_settings.view_transform='Standard'
try:
    pr=bpy.context.preferences.addons['cycles'].preferences
    for ty in('OPTIX','CUDA','HIP','ONEAPI'):
        try: pr.compute_device_type=ty; pr.get_devices()
        except Exception: continue
        if any(d.type==ty for d in pr.devices):
            for d in pr.devices: d.use=d.type==ty
            sc.cycles.device='GPU'; print('GPU',ty); break
except Exception as e: print(e)
def bake(kind,size,cs):
    img=bpy.data.images.new(kind,size,size); img.colorspace_settings.name=cs
    for n,(t,base,ro,me,P,E,O,I) in sock.items():
        I.image=img; t.nodes.active=I
        if kind=='normal': t.links.new(P.outputs[0],O.inputs[0])
        else:
            for l in list(E.inputs[0].links): t.links.remove(l)
            if kind=='color': t.links.new(base,E.inputs[0])
            elif kind=='rough': t.links.new(ro,E.inputs[0])
            else: E.inputs[0].default_value=(me,me,me,1)
            t.links.new(E.outputs[0],O.inputs[0])
    bpy.ops.object.select_all(action='DESELECT')
    for i,o in enumerate(res.values()):
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
        # 身とふたは別々に焼く（重なりの影を焼き込まない）
        for q in res.values(): q.hide_render=q is not o
        bpy.ops.object.bake(type='NORMAL' if kind=='normal' else 'EMIT',margin=6,use_clear=(i==0))
    for q in res.values(): q.hide_render=False
    img.filepath_raw=os.path.join(OUT,f'castle_{kind}.png'); img.file_format='PNG'; img.save(); return img
I={k:bake(k,s,c) for k,s,c in(('color',2048,'sRGB'),('normal',1024,'Non-Color'),('rough',1024,'Non-Color'))}
# 焼いた質感に張り替え（ゲームと同じ条件で確かめる）
m=bpy.data.materials.new('castle'); t=nodes(m); P=N_(t,'ShaderNodeBsdfPrincipled'); O=N_(t,'ShaderNodeOutputMaterial'); t.links.new(P.outputs[0],O.inputs[0])
for k,s in(('color','Base Color'),('rough','Roughness')):
    n=N_(t,'ShaderNodeTexImage',image=I[k]); t.links.new(n.outputs[0],P.inputs[s])
n=N_(t,'ShaderNodeTexImage',image=I['normal']); q=N_(t,'ShaderNodeNormalMap'); t.links.new(n.outputs[0],q.inputs[1]); t.links.new(q.outputs[0],P.inputs['Normal'])
for o in res.values():
    o.data.materials.clear(); o.data.materials.append(m)
    for p in o.data.polygons: p.material_index=0
    for a in('gp','rnd'): o.data.attributes.remove(o.data.attributes[a])
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT,'castle.blend'))


import json
info={}
for o in res.values():
    bb=[o.matrix_world@Vector(c) for c in o.bound_box]; lo=[min(c[i] for c in bb) for i in range(3)]; hi=[max(c[i] for c in bb) for i in range(3)]
    info[o.name]=dict(size=[round(hi[0]-lo[0],4),round(hi[2]-lo[2],4),round(hi[1]-lo[1],4)],center=[round((lo[0]+hi[0])/2,4),round((lo[2]+hi[2])/2,4),round((lo[1]+hi[1])/2,4)],tris=len(o.data.loop_triangles))
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    os.makedirs(os.path.join(OUT,'assets','meshes'),exist_ok=True)
    bpy.ops.wm.obj_export(filepath=os.path.join(OUT,'assets','meshes','fx_clock_'+o.name.lower()+'.obj'),export_selected_objects=True,export_materials=False,forward_axis='NEGATIVE_Z',up_axis='Y')
json.dump(info,open(os.path.join(OUT,'info.json'),'w'),indent=1)
