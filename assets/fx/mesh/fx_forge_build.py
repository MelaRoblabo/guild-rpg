# 星の鍛冶場：金床・土台の岩・岩山2種・星の槌。細かい模型を彫り、軽い模型に焼きつける。x=横 y=奥行き(手前-y) z=高さ
import bpy,math,random,os,json
from mathutils import Vector,noise
OUT=os.path.dirname(os.path.abspath(__file__)); random.seed(4)
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene; tau=2*math.pi
def mesh(n,v,f):
    me=bpy.data.meshes.new(n); me.from_pydata(v,[],f); o=bpy.data.objects.new(n,me); sc.collection.objects.link(o); act(o)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT'); return o
def act(*l):
    bpy.ops.object.select_all(action='DESELECT')
    for o in l: o.select_set(True)
    bpy.context.view_layer.objects.active=l[0]
def loft(secs):
    k=len(secs[0]); v=[p for s in secs for p in s]; f=[tuple(range(k)),tuple(range(len(v)-1,len(v)-k-1,-1))]
    for j in range(len(secs)-1):
        for i in range(k): f.append((j*k+i,j*k+(i+1)%k,(j+1)*k+(i+1)%k,(j+1)*k+i))
    return mesh('l',v,f)
def rrect(a,b,c,n=5):   # 角を落とした四角
    P=[]
    for sx,sy,t0 in((1,1,0),(-1,1,1),(-1,-1,2),(1,-1,3)):
        for i in range(n+1): t=(t0+i/n)*math.pi/2; P.append((sx*(a-c)+c*math.cos(t),sy*(b-c)+c*math.sin(t)))
    return P
def spire(x,y,z0,z1,r,lean=(0,0),k=6):   # とがった岩。段ごとに細くなり、少しずつねじれる
    a0=random.random()*tau; S=[]; n=5; R=[random.uniform(.7,1.25) for _ in range(k)]; cut=random.uniform(.12,.3)
    for j in range(n+1):
        u=j/n; w=r*((1-u)**.75*(1-cut)+cut)*random.uniform(.9,1.08); a=a0+u*random.uniform(-.25,.25)
        S.append([(x+lean[0]*u+w*R[i]*random.uniform(.88,1.1)*math.cos(a+tau*i/k),y+lean[1]*u+w*R[i]*random.uniform(.88,1.1)*math.sin(a+tau*i/k),z0+(z1-z0)*u+(random.uniform(-.9,.9)*w if j==n else 0)) for i in range(k)])
    return loft(S)
def column(x,y,z0,z1,r,lean=(0,0),k=6):
    a0=random.random()*tau; R=[r*random.uniform(.82,1.12) for _ in range(k)]; tz=[random.uniform(-.35,.35)*r for _ in range(k)]
    lo=[(x+R[i]*1.05*math.cos(a0+tau*i/k),y+R[i]*1.05*math.sin(a0+tau*i/k),z0) for i in range(k)]
    hi=[(x+lean[0]+R[i]*.86*math.cos(a0+tau*i/k),y+lean[1]+R[i]*.86*math.sin(a0+tau*i/k),z1+tz[i]) for i in range(k)]
    return loft([lo,hi])
def fuse(l,name,vox,disp,scale,smooth=2):
    act(*l); bpy.ops.object.join(); o=bpy.context.object; o.name=name
    m=o.modifiers.new('r','REMESH'); m.mode='VOXEL'; m.voxel_size=vox; bpy.ops.object.modifier_apply(modifier='r')
    if smooth: m=o.modifiers.new('s','SMOOTH'); m.iterations=smooth; m.factor=.5; bpy.ops.object.modifier_apply(modifier='s')
    me=o.data; N=[v.normal.copy() for v in me.vertices]
    for v,n in zip(me.vertices,N):
        p=v.co*scale; d=noise.fractal(p,1.0,2.1,5)*.6
        c=noise.voronoi(p*1.4)[0]; d-=max(0,.16-(c[1]-c[0]))*1.6; v.co+=n*d*disp
    for p in me.polygons: p.use_smooth=True
    return o
hi={};lo={}
# 金床（上の面 z=9.6）
L=[loft([[(x,y,z) for x,y in rrect(a,b,c)] for z,a,b,c in((0,5.6,3.9,.5),(1.1,5.6,3.9,.5),(1.25,5.2,3.6,.6),(2.0,4.4,3.0,.8),(3.0,3.5,2.35,.9),(4.2,3.1,2.05,.9),(5.2,3.6,2.3,.9),(6.1,4.9,2.8,.8),(6.9,6.1,3.1,.6))]),
   loft([[(x-.0,y,z) for x,y in rrect(a,b,c)] for z,a,b,c in((6.7,6.3,3.2,.35),(6.9,6.6,3.35,.3),(9.35,6.7,3.4,.28),(9.6,6.55,3.25,.25))])]
sec=[]
for x,w,h in((-6.2,3.0,2.3),(-7.4,2.7,2.1),(-9,2.15,1.75),(-10.8,1.4,1.2),(-12.3,.65,.6),(-13,.18,.2)):
    sec.append([(x,w*math.cos(tau*i/24),9.5-h*(1-math.sin(tau*i/24)) if math.sin(tau*i/24)<0 else 9.5-h*(1-math.sin(tau*i/24)**.6)+0) for i in range(24)])
L.append(loft(sec))
L.append(loft([[(x,y,z) for y,z in((-2.7,7.3),(2.7,7.3),(2.7,9.6),(-2.7,9.6))] for x in(6.3,9.0)]))
hi['anvil']=fuse(L,'anvil',.075,.075,.55,3)
# 岩
def cluster(name,items,vox,disp,scale,mk=None): hi[name]=fuse([(mk or column)(*i) for i in items],name,vox,disp,scale,1)
it=[(0,0,-9,.0,5.2,(0,0),8)]
for ring,(r,n,top,cr) in enumerate(((5.8,8,-.1,3.3),(9.6,12,-1.6,3.2),(13.2,16,-4.0,3.3))):
    for i in range(n):
        a=tau*(i+.5*(ring%2)+random.uniform(-.15,.15))/n; it.append((r*math.cos(a),r*math.sin(a),-9.5,top-random.uniform(0,1.1+.5*ring),cr*random.uniform(.85,1.1)))
cluster('base',it,.24,.5,.22)
def crag(name,h,w,n,seed,lean):
    random.seed(seed); it=[]
    for i in range(n):
        a=random.random()*tau; r=w*math.sqrt(random.random()); u=r/w; z=h*(1-u**1.1*.82)*random.uniform(.8,1.05)
        it.append((r*math.cos(a)*1.35,r*math.sin(a)*.8,-3,z,random.uniform(.24,.38)*w*(1.25-u*.4),(lean*z/h*3+random.uniform(-1.5,1.5),random.uniform(-1,1)),random.choice((5,6,6))))
    it.append((0,0,-3,h,w*.55,(lean*3,0),6)); it.append((w*.7,0,-3,h*.66,w*.42,(lean*2,0),5)); cluster(name,it,h/150,h*.022,6/h,spire)
crag('crag_a',40,9.5,30,3,1.2); crag('crag_b',24,11,34,8,-.8)
T={'anvil':1500,'base':1500,'crag_a':1300,'crag_b':1200}
for n,h in hi.items():
    act(h); bpy.ops.object.duplicate(); o=bpy.context.object; o.name=n+'_lo'
    m=o.modifiers.new('d','DECIMATE'); o.data.calc_loop_triangles(); m.ratio=T[n]/len(o.data.loop_triangles); bpy.ops.object.modifier_apply(modifier='d')
    # 見えない底を切る
    o.data.calc_loop_triangles(); print(n,'hi',len(h.data.polygons),'lo',len(o.data.loop_triangles)); lo[n]=o
    for p in o.data.polygons: p.use_smooth=True
act(*lo.values())
for o in lo.values(): o.data.uv_layers.new(name='UVMap')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(78),island_margin=.003); bpy.ops.uv.average_islands_scale(); bpy.ops.object.mode_set(mode='OBJECT')
K={'anvil':2.6,'base':1.15,'crag_a':.62,'crag_b':.75}   # 近くで見る物ほど細かく
for n,o in lo.items():
    for l in o.data.uv_layers.active.data: l.uv*=K[n]
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.pack_islands(margin=.004,rotate=True,scale=True); bpy.ops.object.mode_set(mode='OBJECT')
# --- 質感
def rgb(h): return tuple((lambda x:x/12.92 if x<.04 else((x+.055)/1.055)**2.4)(int(h[i:i+2],16)/255) for i in(0,2,4))
def build(n,iron):
    m=bpy.data.materials.new(n); m.use_nodes=True; t=m.node_tree; t.nodes.clear(); L=t.links.new
    def N(k,**kw):
        q=t.nodes.new(k); [setattr(q,a,b) for a,b in kw.items()]; return q
    def M(op,a,b=None,c=True):
        q=N('ShaderNodeMath',operation=op,use_clamp=c)
        for i,x in enumerate((a,b)):
            if x is None: continue
            if isinstance(x,(int,float)): q.inputs[i].default_value=x
            else: L(x,q.inputs[i])
        return q.outputs[0]
    def R(f,a,b,c=0,d=1): q=N('ShaderNodeMapRange',interpolation_type='SMOOTHSTEP'); L(f,q.inputs[0]); [setattr(q.inputs[i+1],'default_value',v) for i,v in enumerate((a,b,c,d))]; return q.outputs[0]
    def X(f,a,b,mode='MIX'):
        q=N('ShaderNodeMix',data_type='RGBA',blend_type=mode)
        for s,x in((q.inputs[0],f),(q.inputs[6],a),(q.inputs[7],b)):
            if isinstance(x,(int,float)): s.default_value=x
            elif isinstance(x,tuple): s.default_value=(*x,1)
            else: L(x,s)
        return q.outputs[2]
    P=N('ShaderNodeTexCoord').outputs['Object']
    s={'anvil':1,'base':.36,'crag_a':.2,'crag_b':.26}[n]
    def F(sc_,det=6,dist=.3,st=(1,1,1)):
        mp=N('ShaderNodeMapping'); mp.inputs['Scale'].default_value=st; L(P,mp.inputs[0]); q=N('ShaderNodeTexNoise'); L(mp.outputs[0],q.inputs[0]); q.inputs['Scale'].default_value=sc_*s; q.inputs['Detail'].default_value=det; q.inputs['Distortion'].default_value=dist; return q.outputs[0]
    geo=N('ShaderNodeNewGeometry'); pt=geo.outputs['Pointiness']; ao=N('ShaderNodeAmbientOcclusion',samples=24,only_local=True); ao.inputs['Distance'].default_value=1.6/s; A=ao.outputs['AO']
    big,mid,fine=F(.45,3),F(1.6),F(7,8)
    edge=R(pt,.508,.545); cav=R(pt,.495,.462)
    if iron:
        c=X(R(big,.35,.65),rgb('23262f'),rgb('3d424e')); c=X(M('MULTIPLY',R(mid,.56,.75),.4),c,rgb('5a3a2a'))   # ところどころ錆
        c=X(M('MULTIPLY',R(fine,.45,.75),.35),c,rgb('7a7f8c')); c=X(M('MULTIPLY',edge,.9),c,rgb('b9bcc4'))
        nz=N('ShaderNodeSeparateXYZ'); L(geo.outputs['Normal'],nz.inputs[0]); top=R(nz.outputs[2],.8,.97); c=X(M('MULTIPLY',top,M('MULTIPLY',R(fine,.3,.6),.6)),c,rgb('9aa0ac'))
        ro=R(M('ADD',M('MULTIPLY',fine,.5),M('MULTIPLY',mid,.5)),.3,.7,.38,.72)
        v=N('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); v.inputs['Scale'].default_value=.42; wp=N('ShaderNodeVectorMath',operation='ADD'); q=N('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=.9; q.inputs['Detail'].default_value=5; L(P,q.inputs[0]); L(P,wp.inputs[0]); L(q.outputs[1],wp.inputs[1]); L(wp.outputs[0],v.inputs[0])
        sp=N('ShaderNodeSeparateXYZ'); L(P,sp.inputs[0]); g=M('MULTIPLY',R(v.outputs[0],.022,.004),M('MULTIPLY',R(sp.outputs[2],5.5,.5),R(big,.44,.56)))
    else:
        c=X(R(big,.3,.7),rgb('1f2026'),rgb('43434c')); c=X(M('MULTIPLY',R(mid,.45,.7),.6),c,rgb('5b5a62')); c=X(M('MULTIPLY',R(F(2.2,8,.2,(1,1,.18)),.5,.75),.4),c,rgb('141419'))
        c=X(M('MULTIPLY',edge,.75),c,rgb('8d8f9c')); ro=R(fine,.3,.7,.72,.95)
        v=N('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); v.inputs['Scale'].default_value=.34*s*1.4; wp=N('ShaderNodeVectorMath',operation='ADD'); q=N('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=1.1*s; q.inputs['Detail'].default_value=6; vs=N('ShaderNodeVectorMath',operation='SCALE'); vs.inputs[3].default_value=1.3/s; L(P,q.inputs[0]); L(q.outputs[1],vs.inputs[0]); L(P,wp.inputs[0]); L(vs.outputs[0],wp.inputs[1]); L(wp.outputs[0],v.inputs[0])
        sp=N('ShaderNodeSeparateXYZ'); L(P,sp.inputs[0]); H={'base':(-1,-8),'crag_a':(15,-1),'crag_b':(9,-1)}[n]
        g=M('MULTIPLY',R(v.outputs[0],.022,.004),M('MULTIPLY',R(sp.outputs[2],*H),R(mid,.36,.56)))
    c=X(M('MULTIPLY',M('SUBTRACT',1,R(A,.25,.95)),.8),c,(.004,.003,.004)); c=X(M('MULTIPLY',cav,.6),c,(.006,.005,.006))
    c=X(M('MULTIPLY',g,.9),c,rgb('ff8a2a'))
    halo=g
    bp=N('ShaderNodeBump'); bp.inputs['Strength'].default_value=.55 if iron else .8; bp.inputs['Distance'].default_value=.1/s if not iron else .07; L(M('ADD',M('MULTIPLY',mid,.55),M('MULTIPLY',fine,.45),False),bp.inputs['Height'])
    B=N('ShaderNodeBsdfPrincipled'); L(bp.outputs[0],B.inputs['Normal']); E=N('ShaderNodeEmission'); O=N('ShaderNodeOutputMaterial')
    hi[n].data.materials.clear(); hi[n].data.materials.append(m); return t,dict(color=c,rough=ro,glow=g),B,E,O
S={n:build(n,n=='anvil') for n in hi}
tm=bpy.data.materials.new('t'); tm.use_nodes=True; ti=tm.node_tree.nodes.new('ShaderNodeTexImage'); tm.node_tree.nodes.active=ti
for o in lo.values(): o.data.materials.clear(); o.data.materials.append(tm)
sc.render.engine='CYCLES'; sc.cycles.samples=16; sc.view_settings.view_transform='Standard'
pr=bpy.context.preferences.addons['cycles'].preferences
for ty in('OPTIX','CUDA','HIP','ONEAPI'):
    try: pr.compute_device_type=ty; pr.get_devices()
    except Exception: continue
    if any(d.type==ty for d in pr.devices):
        for d in pr.devices: d.use=d.type==ty
        sc.cycles.device='GPU'; print('GPU',ty); break
sc.render.bake.use_selected_to_active=True
for kind,cs in(('color','sRGB'),('normal','Non-Color'),('rough','Non-Color'),('glow','Non-Color')):
    img=bpy.data.images.new(kind,2048,2048); img.colorspace_settings.name=cs; ti.image=img
    for i,n in enumerate(hi):
        t,d,B,E,O=S[n]
        if kind=='normal': t.links.new(B.outputs[0],O.inputs[0])
        else: t.links.new(d[kind],E.inputs[0]); t.links.new(E.outputs[0],O.inputs[0])
        for q in list(hi.values())+list(lo.values()): q.hide_render=q not in(hi[n],lo[n])
        act(lo[n],hi[n]); D=max(lo[n].dimensions)*.02
        bpy.ops.object.bake(type='NORMAL' if kind=='normal' else 'EMIT',margin=10,use_clear=i==0,use_selected_to_active=True,cage_extrusion=D,max_ray_distance=D*2.5)
    img.filepath_raw=os.path.join(OUT,'forge_%s.png'%kind); img.file_format='PNG'; img.save()
# --- 槌：打つ面が -z、柄は +x。絵は夜空を箱の向きで貼る
def ngon(z,a,b,c): return [(x,y,z) for x,y in rrect(a,b,c,1)]
H=[loft([ngon(-5.2,3.0,3.0,.8),ngon(-4.7,3.5,3.5,.9),ngon(-2.6,3.5,3.5,.9),ngon(-2.1,2.9,2.9,.8),ngon(2.1,2.9,2.9,.8),ngon(2.6,3.5,3.5,.9),ngon(4.7,3.5,3.5,.9),ngon(5.2,3.0,3.0,.8)]),
   loft([[(x,r*math.cos(tau*i/8),r*math.sin(tau*i/8)) for i in range(8)] for x,r in((2.6,.95),(3.4,.8),(17,.72),(17.05,1.05),(18.4,1.05),(18.6,.7))])]
act(*H); bpy.ops.object.join(); o=bpy.context.object; o.name='hammer'; uv=o.data.uv_layers.new(name='UVMap')
for p in o.data.polygons:
    n=[abs(q) for q in p.normal]; k=n.index(max(n))
    for li in p.loop_indices:
        c=o.data.vertices[o.data.loops[li].vertex_index].co; a,b=[(c.y,c.z),(c.x,c.z),(c.x,c.y)][k]; uv.data[li].uv=(a/22+.31,b/22+.62)
lo['hammer']=o; info={}
for n,o in lo.items():
    o.data.calc_loop_triangles(); bb=[Vector(c) for c in o.bound_box]; l=[min(c[i] for c in bb) for i in range(3)]; h=[max(c[i] for c in bb) for i in range(3)]
    info[n]=dict(size=[round(h[0]-l[0],3),round(h[2]-l[2],3),round(h[1]-l[1],3)],center=[round((l[0]+h[0])/2,3),round((l[2]+h[2])/2,3),round((l[1]+h[1])/2,3)],tris=len(o.data.loop_triangles))
    o.hide_render=False; act(o); bpy.ops.export_scene.fbx(filepath=os.path.join(OUT,'fx_forge_%s.fbx'%n),use_selection=True,object_types={'MESH'},axis_forward='-Z',axis_up='Y',apply_unit_scale=True,bake_space_transform=True,add_leaf_bones=False)
json.dump(info,open(os.path.join(OUT,'info.json'),'w'),indent=1); print(info)
for h in hi.values(): bpy.data.objects.remove(h)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT,'forge.blend'))
