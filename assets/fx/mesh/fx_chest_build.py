# 開くことを前提にした宝箱。x=横, y=奥行き（手前が -y）, z=高さ。底の中心が原点
import bpy, math, random, sys, os
from mathutils import Vector
OUT=os.path.dirname(os.path.abspath(__file__))
random.seed(7)
bpy.ops.wm.read_factory_settings(use_empty=True)
W,D,H=5.6,3.5,2.1      # 外側
LH=1.2                 # ふたの丸みの高さ（枠の上から）
RIM=.26; T=.2
AX=(D/2+.045,H)        # 蝶番の軸 (y,z)
parts={'Body':[], 'Lid':[]}
mats={}
def mat(n):
    if n not in mats: mats[n]=bpy.data.materials.new(n)
    return mats[n]
for n in('wood','iron','brass','velvet'): mat(n)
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
        a.data[i].vector=Vector(q)+off; c.data[i].value=r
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

hw,hd=W/2,D/2; IN=.06   # 板は金具より IN 引っこむ
SX=1.5; SW=.17          # 帯の位置・半幅
# ---- 身 ----
rows=[(.24,.84),(.84,1.44),(1.44,H-RIM+.02)]
for a,b in rows:
    g=.012
    box('Body','plank',-hw+.1,hw-.1,-hd+IN,-hd+T,a+g,b-g,'wood',0,.03)
    box('Body','plank',-hw+.1,hw-.1,hd-T,hd-IN,a+g,b-g,'wood',0,.03)
    box('Body','plank',-hw+IN,-hw+T,-hd+.1,hd-.1,a+g,b-g,'wood',1,.03)
    box('Body','plank',hw-T,hw-IN,-hd+.1,hd-.1,a+g,b-g,'wood',1,.03)
def frame(who,z0,z1,o,t,m='iron',bev=.03):  # 角をぴたりと合わせた枠（継ぎ目なし）
    X,Y=hw+o,hd+o; x,y=X-t,Y-t
    v=[(sx*X,sy*Y,z) for z in(z0,z1) for sx,sy in((-1,-1),(1,-1),(1,1),(-1,1))]+[(sx*x,sy*y,z) for z in(z0,z1) for sx,sy in((-1,-1),(1,-1),(1,1),(-1,1))]
    f=[]
    for i in range(4):
        j=(i+1)%4; f+=[(i,j,j+4,i+4),(i+8,i+12,j+12,j+8),(i+4,j+4,j+12,i+12),(i,i+8,j+8,j)]
    return add(who,'frame',v,f,m,0,bev)
frame('Body',H-RIM,H,0,T+.06); frame('Body',0,.26,.03,T+.06)
box('Body','bottom',-hw+.1,hw-.1,-hd+.1,hd-.1,.04,.12,'wood',0,0)
for sx in(-1,1):
    for sy in(-1,1):                                  # 角の L 金具
        x,y=sx*hw,sy*hd; a,t=.34,.075
        P=[(x,y),(x-sx*a,y),(x-sx*a,y-sy*t),(x-sx*t,y-sy*t),(x-sx*t,y-sy*a),(x,y-sy*a)]
        v=[(p,q,z) for z in(.2,H-RIM+.04) for p,q in P]
        add('Body','corner',v,[tuple(range(6)),tuple(range(11,5,-1))]+[(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)],'iron',2,.018)
        for z in(.55,1.55):
            rivet('Body',(x-sx*.2,y,z),(0,sy,0)); rivet('Body',(x,y-sy*.2,z),(sx,0,0))
    for sy in(-1,1):                                  # 前後の帯
        y=sy*hd; ys=sorted((y,y-sy*.09)); box('Body','strap',sx*SX-SW,sx*SX+SW,ys[0],ys[1],.2,H-RIM+.04,'iron',2,.018)
        for z in(.55,1.55): rivet('Body',(sx*SX,y,z),(0,sy,0))
    # 取っ手
    x=sx*(hw+.0)
    xs=sorted((x-sx*.08,x+sx*.02)); box('Body','plate',xs[0],xs[1],-.62,.62,1.2,1.5,'iron',1,.03)
    for y in(-.46,.46): tube('Body','ear',[(x-sx*.02,y,1.35),(x+sx*.2,y,1.35)],.1,'brass')
    tube('Body','handle',[(x+sx*.13,y,z) for y,z in((.46,1.35),(.46,.98),(.4,.9),(-.4,.9),(-.46,.98),(-.46,1.35))],.06,'brass')
    # 縁の鋲
    for sy in(-1,1):
        for px in(.55,2.45): rivet('Body',(sx*px,sy*hd,H-.13),(0,sy,0),.055)
        rivet('Body',(sx*hw,sy*.85,H-.13),(sx,0,0),.055)
# 内張り（布）：床と4面
i=T+.03; X,Y=hw-i,hd-i; z0,z1=.34,H-.05
def quad(who,n,v,m,axis=0): 
    o=add(who,n,v,[(0,1,2,3)],m,axis,0); return o
def inward(o,c):
    me=o.data
    p=me.polygons[0]
    if p.normal.dot(Vector(c)-p.center)<0: me.flip_normals()
c=(0,0,1.2)
for v,ax in(([(-X,-Y,z0),(X,-Y,z0),(X,Y,z0),(-X,Y,z0)],0),([(-X,-Y,z0),(X,-Y,z0),(X,-Y,z1),(-X,-Y,z1)],0),([(-X,Y,z0),(X,Y,z0),(X,Y,z1),(-X,Y,z1)],0),([(-X,-Y,z0),(-X,Y,z0),(-X,Y,z1),(-X,-Y,z1)],1),([(X,-Y,z0),(X,Y,z0),(X,Y,z1),(X,-Y,z1)],1)):
    inward(quad('Body','lining',v,'velvet',ax),c)
# 錠：盾形の板
P=[(-.5,H-.02),(.5,H-.02),(.5,1.42),(.3,1.12),(0,.98),(-.3,1.12),(-.5,1.42)]
def plate(who,P,y0,y1,m,bev):
    k=len(P); v=[(x,y0,z) for x,z in P]+[(x,y1,z) for x,z in P]
    add(who,'lock',v,[tuple(range(k)),tuple(range(2*k-1,k-1,-1))]+[(i,(i+1)%k,(i+1)%k+k,i+k) for i in range(k)],m,2,bev)
plate('Body',P,-hd-.07,-hd+.05,'brass',.03)
plate('Body',[(x*.72,1.5+(z-1.5)*.72-.03) for x,z in P],-hd-.1,-hd-.04,'iron',.015)
k=10; plate('Body',[(.085*math.cos(2*math.pi*i/k),1.42+.085*math.sin(2*math.pi*i/k)) for i in range(k)],-hd-.125,-hd-.08,'brass',.012)
plate('Body',[(-.035,1.45),(.035,1.45),(.05,1.2),(-.05,1.2)],-hd-.125,-hd-.08,'brass',.01)
# 蝶番：端から端まで1本（開いてもすき間が見えない）
k=10; prism('Body','hinge',[(AX[0]+0.105*math.cos(2*math.pi*i/k),AX[1]+0.105*math.sin(2*math.pi*i/k)) for i in range(k)],-hw+.12,hw-.12,'iron',0,0,True)
for x in(-SX,SX): prism('Body','knuckle',[(AX[0]+0.14*math.cos(2*math.pi*i/k),AX[1]+0.14*math.sin(2*math.pi*i/k)) for i in range(k)],x-SW,x+SW,'brass',0,.012,True)

# ---- ふた ----
G=.006; Z=H+G
frame('Lid',Z,Z+RIM,0,T+.06)
zb=Z+RIM-.03; A=hd-IN
def arc(t,o): # 楕円を法線の向きに o だけずらす
    y,z=A*math.cos(t),LH*math.sin(t); n=Vector((math.cos(t)/A,math.sin(t)/LH)).normalized(); return (y+n.x*o,zb+z+n.y*o)
# 弧の長さで等分
S=[0];M=400
for i in range(M): p,q=arc(math.pi*i/M,0),arc(math.pi*(i+1)/M,0); S.append(S[-1]+math.dist(p,q))
def at(u):
    s=u*S[-1]
    for i in range(M):
        if S[i+1]>=s: return math.pi*(i+(s-S[i])/(S[i+1]-S[i]))/M
    return math.pi
N=9
for i in range(N):
    a,b=(i+.012)/N,(i+1-.012)/N; ts=[at(a),at((a+b)/2),at(b)]
    ts=[at(a+(b-a)*j/3) for j in range(4)]
    soft(prism('Lid','stave',[arc(t,0) for t in ts]+[arc(t,-.13) for t in reversed(ts)],-hw+.12,hw-.12,'wood',0,.02))
def band(x0,x1,o0,o1,m,n=20,bev=.018):
    ts=[at(j/n) for j in range(n+1)]
    v=[];f=[]
    for t in ts:
        for x in(x0,x1):
            for o in(o0,o1): y,z=arc(t,o); v.append((x,y,z))
    for j in range(n):
        q=j*4; r=q+4
        f+=[(q+1,q+3,r+3,r+1),(q,r,r+2,q+2),(q,q+1,r+1,r),(q+2,r+2,r+3,q+3)]
    f+=[(0,2,3,1),(n*4,n*4+1,n*4+3,n*4+2)]
    o=add('Lid','band',v,f,m,1,bev)
    soft(o)
for s in(-1,1):
    band(s*SX-SW,s*SX+SW,-.02,IN,'iron')
    x=sorted((s*hw,s*(hw-.3))); band(x[0],x[1],-.16,IN,'iron')
    for u in(.14,.32,.5,.68,.86):
        t=at(u); y,z=arc(t,IN); n=Vector(arc(t,1))-Vector(arc(t,0))
        rivet('Lid',(s*SX,y,z),(0,n.x,n.y)); rivet('Lid',(s*(hw-.15),y,z),(0,n.x,n.y))
    # 横の板（3段）
    zs=[Z+RIM-.03,Z+RIM+.36,Z+RIM+.76,zb+LH-.1]
    for a,b in zip(zs,zs[1:]):
        def yy(z): return (A-.1)*math.sqrt(max(0,1-((z-zb)/(LH-.1+1e-4))**2))
        n=5; L=[(yy(a+.01+(b-a-.02)*j/n),a+.01+(b-a-.02)*j/n) for j in range(n+1)]
        poly=L+[(-y,z) for y,z in reversed(L)]
        poly=[p for j,p in enumerate(poly) if math.dist(p,poly[j-1])>.004]
        x=sorted((s*(hw-.05),s*(hw-.16))); prism('Lid','end',poly,x[0],x[1],'wood',1,.02)
# 内張り：丸い天井と左右
n=16; ts=[at(j/n) for j in range(n+1)]; X=hw-.2
v=[(x,)+arc(t,-.17) for t in ts for x in(-X,X)]
o=add('Lid','lining',v,[(2*j,2*j+1,2*j+3,2*j+2) for j in range(n)],'velvet',0,0,True)
if o.data.polygons[n//2].normal.z>0: o.data.flip_normals()
for j in range(n+1):
    for q in(0,1): o.data.attributes['gp'].data[2*j+q].vector=((-X,X)[q],S[-1]*.9*j/n,0)
for s in(-1,1):
    q=[arc(t,-.17) for t in ts]; o=add('Lid','lining',[(s*X,y,z) for y,z in q],[tuple(range(n+1))],'velvet',1,0); inward(o,(0,0,Z+.5))
# 掛け金
plate('Lid',[(-.2,Z+RIM-.02),(.2,Z+RIM-.02),(.2,1.86),(.1,1.74),(-.1,1.74),(-.2,1.86)],-hd-.15,-hd-.0,'iron',.025)
rivet('Lid',(0,-hd-.15,Z+.11),(0,-1,0),.08)
for s in(-1,1):
    for px in(.55,2.45):
        for sy in(-1,1): rivet('Lid',(s*px,sy*hd,Z+.13),(0,sy,0),.055)
    for sy in(-1,1): rivet('Lid',(s*hw,sy*.85,Z+.13),(s,0,0),.055)

res={}
for who,l in parts.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in l: o.select_set(True)
    bpy.context.view_layer.objects.active=l[0]; bpy.ops.object.join(); o=bpy.context.object; o.name=who; o.data.name=who
    res[who]=o; o.data.calc_loop_triangles(); print(who,'tris',len(o.data.loop_triangles),'dims',tuple(round(x,3) for x in o.dimensions))
# UV：2つを1枚に
bpy.ops.object.select_all(action='DESELECT')
for o in res.values(): o.select_set(True); o.data.uv_layers.new(name='UVMap')
bpy.context.view_layer.objects.active=res['Body']; bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(60),island_margin=.0025,area_weight=0,scale_to_bounds=False)
bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.0025,rotate=True)
bpy.ops.object.mode_set(mode='OBJECT')
print('hinge',AX)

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
for name in('wood','iron','brass','velvet'):
    t=nodes(mats[name]); gp=N_(t,'ShaderNodeAttribute',attribute_name='gp').outputs['Vector']; rnd=N_(t,'ShaderNodeAttribute',attribute_name='rnd').outputs['Fac']
    geo=N_(t,'ShaderNodeNewGeometry')
    bv=N_(t,'ShaderNodeBevel',samples=8); bv.inputs[0].default_value=.045
    dot=N_(t,'ShaderNodeVectorMath',operation='DOT_PRODUCT'); t.links.new(bv.outputs[0],dot.inputs[0]); t.links.new(geo.outputs['Normal'],dot.inputs[1])
    ao=N_(t,'ShaderNodeAmbientOcclusion',samples=16,only_local=True); ao.inputs['Distance'].default_value=.3
    edge=math_(t,'SUBTRACT',1,ramp(t,dot.outputs['Value'],.8,.995))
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
        base=mix(t,blot,rgb('c08a34'),rgb('f0c05c')); base=mix(t,math_(t,'MULTIPLY',wear,.8),base,rgb('ffe39a'))
        h=noise(t,gp,9); ro=math_(t,'SUBTRACT',.4,math_(t,'MULTIPLY',wear,.14)); me=.9; bs=.12
    else:
        s=N_(t,'ShaderNodeSeparateXYZ'); t.links.new(gp,s.inputs[0]); yz=math_(t,'ADD',s.outputs[1],s.outputs[2])
        u=math_(t,'MULTIPLY',math_(t,'ADD',s.outputs[0],yz),5.2); w=math_(t,'MULTIPLY',math_(t,'SUBTRACT',s.outputs[0],yz),5.2)
        q=math_(t,'POWER',math_(t,'ABSOLUTE',math_(t,'MULTIPLY',math_(t,'SINE',u),math_(t,'SINE',w))),.45)
        base=mix(t,q,rgb('541018'),rgb('b02c38')); h=q; ro=math_(t,'ADD',.8,0); me=0.0; bs=.6
    base=mix(t,math_(t,'MULTIPLY',math_(t,'SUBTRACT',1,dirt),.65),base,(.006,.004,.003))
    bp=N_(t,'ShaderNodeBump'); bp.inputs['Strength'].default_value=bs; bp.inputs['Distance'].default_value=.06; t.links.new(h,bp.inputs['Height']); t.links.new(bv.outputs[0],bp.inputs['Normal'])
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
    img.filepath_raw=os.path.join(OUT,f'chest_{kind}.png'); img.file_format='PNG'; img.save(); return img
I={k:bake(k,s,c) for k,s,c in(('color',2048,'sRGB'),('normal',1024,'Non-Color'),('rough',1024,'Non-Color'))}
# 焼いた質感に張り替え（ゲームと同じ条件で確かめる）
m=bpy.data.materials.new('chest'); t=nodes(m); P=N_(t,'ShaderNodeBsdfPrincipled'); O=N_(t,'ShaderNodeOutputMaterial'); t.links.new(P.outputs[0],O.inputs[0])
for k,s in(('color','Base Color'),('rough','Roughness')):
    n=N_(t,'ShaderNodeTexImage',image=I[k]); t.links.new(n.outputs[0],P.inputs[s])
n=N_(t,'ShaderNodeTexImage',image=I['normal']); q=N_(t,'ShaderNodeNormalMap'); t.links.new(n.outputs[0],q.inputs[1]); t.links.new(q.outputs[0],P.inputs['Normal'])
for o in res.values():
    o.data.materials.clear(); o.data.materials.append(m)
    for p in o.data.polygons: p.material_index=0
    for a in('gp','rnd'): o.data.attributes.remove(o.data.attributes[a])
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT,'chest.blend'))

for o in res.values():
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o
    bpy.ops.wm.obj_export(filepath=os.path.join(OUT,'fx_chest_'+o.name.lower()+'.obj'),export_selected_objects=True,export_materials=False,forward_axis='NEGATIVE_Z',up_axis='Y')
