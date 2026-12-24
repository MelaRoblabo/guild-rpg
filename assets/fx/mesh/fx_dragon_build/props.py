# 竜の宝の小物：翼（左右1つの模型・骨つき）・金貨・金貨の床と山・金貨のくり返し絵・回る金貨の絵
import bpy,bmesh,math,os,random
from mathutils import Vector,noise
D=os.path.dirname(os.path.abspath(__file__)); random.seed(7); tau=2*math.pi
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
def act(*l):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in l]; bpy.context.view_layer.objects.active=l[0]
def rgb(h): return tuple((lambda x:x/12.92 if x<.04 else((x+.055)/1.055)**2.4)(int(h[i:i+2],16)/255) for i in(0,2,4))
def mk(n,v,f,uv=None):
    me=bpy.data.meshes.new(n); me.from_pydata(v,[],f); o=bpy.data.objects.new(n,me); sc.collection.objects.link(o)
    if uv:
        L=me.uv_layers.new(name='UVMap').data
        for l in me.loops: L[l.index].uv=uv(l.vertex_index)
    for p in me.polygons: p.use_smooth=True
    return o
# ---- 翼（x+ 側を作って写す。z=上、手前 -y）
S,E,W=Vector((.6,0,0)),Vector((4.2,0,3.9)),Vector((9,0,8.2))
def spoke(a,b,bend): 
    m=(a+b)/2+Vector((-(b-a).z,0,(b-a).x)).normalized()*bend
    return lambda u:a*(1-u)**2+m*2*u*(1-u)+b*u*u
F=[spoke(W,Vector((21.5,.6,9.2)),3.2),spoke(W,Vector((20.6,.9,.2)),2.6),spoke(W,Vector((15.6,.9,-6)),1.7),spoke(W,Vector((9.6,.6,-8.6)),.7)]
P5=spoke(E,Vector((4.4,.3,-7.4)),.2); P6=spoke(S,Vector((.5,0,-5.4)),0)
V=[];FA=[];WT=[];KD=[]
def patch(A,B,wa,wb,nu,nv,sag,bul,root=None):
    i0=len(V)
    for i in range(nu+1):
        for j in range(nv+1):
            u,v=i/nu,j/nv; k=u*(1-sag*4*v*(1-v)*u); p=A(k).lerp(B(k),v)
            if root: p=p.lerp(p,1)
            p.y+=bul*math.sin(math.pi*v)*min(1,k*1.6); V.append(p); w={}
            for q,s in((wa,1-v),(wb,v)):
                for n,x in q.items(): w[n]=w.get(n,0)+x*s
            WT.append(w); KD.append(0)
    for i in range(nu):
        for j in range(nv): a=i0+i*(nv+1)+j; FA.append((a,a+1,a+nv+2,a+nv+1))
patch(F[0],F[1],{'F1':1},{'F2':1},8,7,.2,1.1); patch(F[1],F[2],{'F2':1},{'F3':1},8,7,.2,1.1); patch(F[2],F[3],{'F3':1},{'F4':1},8,7,.18,1)
patch(F[3],P5,{'F4':.6,'Fore':.4},{'Arm':.7,'Fore':.3},7,6,.2,.9); patch(P5,P6,{'Arm':.7,'Fore':.3},{},7,4,.16,.5)
nm=len(FA)
def tube(fn,r0,r1,n,w,k=6,tip=False):
    i0=len(V)
    for i in range(n+1):
        u=i/n; c=fn(u); d=(fn(min(1,u+.02))-fn(max(0,u-.02))).normalized(); s=Vector((-d.z,0,d.x)); r=r0+(r1-r0)*u; r*=1+.18*math.cos(u*tau*2)*(1-u)
        for j in range(k): a=tau*j/k; V.append(c+s*math.cos(a)*r+Vector((0,1,0))*math.sin(a)*r); WT.append(w(u)); KD.append(1)
    for i in range(n):
        for j in range(k): FA.append((i0+i*k+j,i0+(i+1)*k+j,i0+(i+1)*k+(j+1)%k,i0+i*k+(j+1)%k))
for i,f in enumerate(F): tube(f,.42,.07,9,lambda u,i=i:{f'F{i+1}':1})
tube(lambda u:S.lerp(E,u),1.0,.62,4,lambda u:{'Arm':1-u*.5*(u>.9),'Fore':u*.5*(u>.9)}); tube(lambda u:E.lerp(W,u),.68,.5,5,lambda u:{'Fore':1})
tube(lambda u:W+Vector((-.2-1.1*u,-.3-.5*u,.3+2.6*u-.9*u*u)),.42,.02,3,lambda u:{'Fore':1})
nv=len(V); X=21.8; Z0,Z1=-9.2,11.4
uvp=lambda p:(abs(p.x)/X*.98+.01,(p.z-Z0)/(Z1-Z0)*.98+.01)
VV=[];FF=[];WW=[];K=[]
for s,sd in((1,'L'),(-1,'R')):
    b=len(VV); VV+=[Vector((p.x*s,p.y,p.z)) for p in V]; WW+=[{n+sd:x for n,x in w.items()} for w in WT]; K+=KD
    FF+=[tuple(b+i for i in(f if s<0 else f[::-1])) for f in FA]
    b2=len(VV); VV+=[Vector((p.x*s,p.y+.05,p.z)) for p in V]; WW+=[{n+sd:x for n,x in w.items()} for w in WT]; K+=KD
    FF+=[tuple(b2+i for i in(f[::-1] if s<0 else f)) for f in FA[:nm]]
wing=mk('fx_dragon_wings',VV,FF,lambda i:uvp(VV[i])); 
A=bpy.data.armatures.new('Rig'); rg=bpy.data.objects.new('Rig',A); sc.collection.objects.link(rg); act(rg); bpy.ops.object.mode_set(mode='EDIT')
rt=A.edit_bones.new('Root'); rt.head=(0,0,-2); rt.tail=(0,0,0)
for s,sd in((1,'L'),(-1,'R')):
    m=lambda p:(p.x*s,p.y,p.z); eb={}
    for n,h,t,p in(('Arm',S,E,None),('Fore',E,W,'Arm'),*[(f'F{i+1}',W,F[i](1),'Fore') for i in range(4)]):
        e=A.edit_bones.new(n+sd); e.head=m(h); e.tail=m(t); e.parent=eb[p] if p else rt; eb[n]=e
bpy.ops.object.mode_set(mode='OBJECT'); g={b.name:wing.vertex_groups.new(name=b.name) for b in A.bones}
for i,w in enumerate(WW):
    r=1-sum(w.values())
    if r>.01: g['Root'].add([i],r,'REPLACE')
    for n,x in w.items():
        if x>.003: g[n].add([i],x,'REPLACE')
wing.parent=rg; wing.modifiers.new('A','ARMATURE').object=rg
at=wing.data.attributes.new('bone','FLOAT','POINT'); at.data.foreach_set('value',[float(k) for k in K])
# ---- 金貨
def coin(n,seg=16):
    prof=[(0,.105),(.74,.105),(.8,.15),(.95,.15),(1,.1),(1,-.1),(.95,-.15),(.8,-.15),(.74,-.105),(0,-.105)]
    v=[];f=[]
    for r,z in prof:
        for j in range(seg if r else 1): a=tau*j/seg; v.append(Vector((r*math.cos(a),r*math.sin(a),z)))
    st=[0]
    for r,z in prof: st.append(st[-1]+(seg if r else 1))
    for i in range(len(prof)-1):
        for j in range(seg):
            a,b=st[i]+(j if prof[i][0] else 0),st[i]+((j+1)%seg if prof[i][0] else 0); c,d=st[i+1]+(j if prof[i+1][0] else 0),st[i+1]+((j+1)%seg if prof[i+1][0] else 0)
            f.append(tuple(dict.fromkeys((a,c,d,b))))
    return mk(n,v,f,lambda i:(.5+v[i].x*.485,.5+v[i].y*.485))
c=coin('fx_dragon_coin',12)
# 刻印：竜の目（アーモンド形と縦のひとみ）を高さで描く
def relief(x,y):
    r=math.hypot(x,y); e=abs(y)-.36*(1-(abs(x)/.62)**1.7) if abs(x)<.62 else 1
    h=max(0,1-abs(e)/.05)*.8; 
    if e<-.03: h=max(h,.25+.35*max(0,1-abs(r-.24)/.05)); h=max(h,(1 if abs(x)<.055*(1-(y/.3)**2) else 0)) if abs(y)<.3 else h
    a=math.atan2(y,x); 
    if .64<r<.72 and math.cos(a*20)>.1: h=.7
    return h
N=128; coinimg=bpy.data.images.new('cr',N,N,float_buffer=True); coinimg.colorspace_settings.name='Non-Color'; px=[]
for j in range(N):
    for i in range(N): q=relief((i+.5)/N/.485-.5/.485,(j+.5)/N/.485-.5/.485); px+=[q,q,q,1]
coinimg.pixels=px
def gold(n):
    m=bpy.data.materials.new(n); m.use_nodes=True; t=m.node_tree; B=[x for x in t.nodes if x.type=='BSDF_PRINCIPLED'][0]; L=t.links.new
    im=t.nodes.new('ShaderNodeTexImage'); im.image=coinimg; bp=t.nodes.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=1; bp.inputs['Distance'].default_value=.06; L(im.outputs[0],bp.inputs['Height']); L(bp.outputs[0],B.inputs['Normal'])
    oi=t.nodes.new('ShaderNodeObjectInfo'); cr=t.nodes.new('ShaderNodeValToRGB'); cr.color_ramp.elements[0].color=(*rgb('c98a24'),1); cr.color_ramp.elements[1].color=(*rgb('ffd468'),1); L(oi.outputs['Random'],cr.inputs[0]); L(cr.outputs[0],B.inputs['Base Color'])
    B.inputs['Metallic'].default_value=1; B.inputs['Roughness'].default_value=.32; return m,t,B,cr,bp
gm,gt,gB,gcr,gbp=gold('gold'); c.data.materials.append(gm)
# ---- 床と山（高さの場）
TILE=9.0
def field(n,R,nr,ns,h):
    v=[Vector((0,0,h(0,0)))];f=[]
    for i in range(1,nr+1):
        r=R*(i/nr)**1.25
        for j in range(ns): a=tau*(j+.5*(i%2))/ns; x,y=r*math.cos(a),r*math.sin(a); v.append(Vector((x,y,h(x,y))))
    for j in range(ns): f.append((0,1+j,1+(j+1)%ns))
    for i in range(nr-1):
        a,b=1+i*ns,1+(i+1)*ns; o=i%2
        for j in range(ns):
            k=(j+1)%ns
            if o==0: f+=[(a+j,b+j,b+k),(a+j,b+k,a+k)] if 0 else [(a+j,b+j,a+k),(b+j,b+k,a+k)]
            else: f+=[(a+j,b+j,b+k),(a+j,b+k,a+k)]
    return mk(n,v,f,lambda i:(v[i].x/TILE,v[i].y/TILE))
st=lambda a,b,x:(lambda u:u*u*(3-2*u))(min(1,max(0,(x-a)/(b-a))))
def hf(x,y):
    r=math.hypot(x,y); n=noise.fractal(Vector((x*.045,y*.045,1.3)),1,2,3); d=abs(noise.noise(Vector((x*.06+4,y*.06,7))))
    return st(7,34,r)*(3.2+n*3.4+(1-d*2.2)*3.6)*(1 if y>-6 else .55+.45*st(-30,-6,y))+.25*noise.noise(Vector((x*.3,y*.3,0)))*st(3,8,r)
floor=field('fx_dragon_hoard',60,26,48,hf)
def hm(x,y):
    r=math.hypot(x,y)/12; a=math.atan2(y,x); e=1+.16*math.sin(a*3+1)+.09*math.sin(a*5); q=max(0,1-r/e*1.0)
    return 9.5*q**1.12+.7*noise.noise(Vector((x*.16,y*.16,3)))*st(0,.25,q)*st(1,.85,q)-.25
mound=field('fx_dragon_mound',13.4,16,40,hm)
for o in(floor,mound,wing,c): o.data.calc_loop_triangles(); print('INFO',o.name,len(o.data.loop_triangles),[round(x,1) for x in o.dimensions])
# ---- くり返す金貨の絵：コインを敷きつめ、真上から色・向き・高さを写す
hidden=[o for o in(wing,rg,floor,mound,c)]; 
sc.render.engine='CYCLES'; sc.view_settings.view_transform='Standard'; pr=bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type='OPTIX'; pr.get_devices(); sc.cycles.device='GPU'
for d in pr.devices: d.use=d.type=='OPTIX'
hi=coin('coinhi',40); hi.data.materials.append(gm); hi.hide_render=True
for o in hidden: o.hide_render=True
T=9.0; inst=[]
for layer in range(3):
    k=17
    for i in range(k):
        for j in range(k):
            x,y=((i+.5*(j%2)+random.uniform(-.42,.42))/k*T)%T,((j+random.uniform(-.42,.42))/k*T)%T; ti=random.gauss(0,.2) if random.random()<.8 else random.uniform(-.8,.8); rot=(ti,random.gauss(0,.2),random.uniform(0,tau)); z=layer*.22+random.uniform(0,.3); s=random.uniform(.44,.52)
            for dx in(-T,0,T):
                for dy in(-T,0,T):
                    if -1<x+dx<T+1 and -1<y+dy<T+1: o=bpy.data.objects.new('i',hi.data); o.location=(x+dx,y+dy,z); o.rotation_euler=rot; o.scale=(s,)*3; o['r']=random.random(); sc.collection.objects.link(o); inst.append(o)
# 同じ物の写しは色もそろえる
print('INFO coins',len(inst))
at2=gt.nodes.new('ShaderNodeAttribute'); at2.attribute_type='OBJECT'; at2.attribute_name='r'; gt.links.new(at2.outputs['Fac'],gcr.inputs[0]); n=0
for i in range(0,len(inst)):
    if i and tuple(inst[i].rotation_euler)==tuple(inst[i-1].rotation_euler): inst[i]['r']=inst[i-1]['r']
cam=bpy.data.objects.new('c',bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera=cam; cam.data.type='ORTHO'; cam.data.ortho_scale=T; cam.location=(T/2,T/2,20)
sc.render.resolution_x=sc.render.resolution_y=1024; sc.cycles.samples=24; sc.render.film_transparent=False
OUT=[x for x in gt.nodes if x.type=='OUTPUT_MATERIAL'][0]; EM=gt.nodes.new('ShaderNodeEmission'); gt.links.new(EM.outputs[0],OUT.inputs[0])
ao=gt.nodes.new('ShaderNodeAmbientOcclusion'); ao.inputs['Distance'].default_value=.55; mx=gt.nodes.new('ShaderNodeMix'); mx.data_type='RGBA'; mx.blend_type='MULTIPLY'; mx.inputs[0].default_value=.92; pw=gt.nodes.new('ShaderNodeMath'); pw.operation='POWER'; pw.inputs[1].default_value=1.5
gt.links.new(ao.outputs['AO'],pw.inputs[0]); gt.links.new(gcr.outputs[0],mx.inputs[6]); gt.links.new(pw.outputs[0],mx.inputs[7]); gt.links.new(mx.outputs[2],EM.inputs[0])
def shot(n): sc.render.filepath=f'{D}/{n}.png'; bpy.ops.render.render(write_still=True)
shot('t_coins_color')
mp=gt.nodes.new('ShaderNodeVectorMath'); mp.operation='MULTIPLY_ADD'; mp.inputs[1].default_value=(.5,.5,.5); mp.inputs[2].default_value=(.5,.5,.5); gt.links.new(gbp.outputs[0],mp.inputs[0]); gt.links.new(mp.outputs[0],EM.inputs[0]); sc.view_settings.view_transform='Raw'; shot('t_coins_normal'); sc.view_settings.view_transform='Standard'
for o in inst: bpy.data.objects.remove(o)
# ---- 翼の色：正面から写した絵をそのまま貼る
wm=bpy.data.materials.new('w'); wm.use_nodes=True; t=wm.node_tree; t.nodes.clear(); L=t.links.new
def Nn(k,**kw):
    q=t.nodes.new(k); [setattr(q,a,b) for a,b in kw.items()]; return q
def ramp(src,*st_):
    q=Nn('ShaderNodeValToRGB'); e=q.color_ramp.elements
    while len(e)<len(st_): e.new(.5)
    for x,(p,col) in zip(e,st_): x.position=p; x.color=(*rgb(col),1)
    L(src,q.inputs[0]); return q.outputs[0]
def mix(f,a,b,mode='MIX'):
    q=Nn('ShaderNodeMix',data_type='RGBA',blend_type=mode)
    for s_,x in((q.inputs[0],f),(q.inputs[6],a),(q.inputs[7],b)):
        if isinstance(x,(int,float)): s_.default_value=x
        else: L(x,s_)
    return q.outputs[2]
P=Nn('ShaderNodeTexCoord').outputs['Object']; nz=Nn('ShaderNodeTexNoise'); nz.inputs['Scale'].default_value=.35; nz.inputs['Detail'].default_value=7; L(P,nz.inputs[0])
nf=Nn('ShaderNodeTexNoise'); nf.inputs['Scale'].default_value=2.4; nf.inputs['Detail'].default_value=8; L(P,nf.inputs[0])
wv=Nn('ShaderNodeVectorMath',operation='MULTIPLY_ADD'); wv.inputs[1].default_value=(1.6,)*3; L(nz.outputs['Color'],wv.inputs[0]); L(P,wv.inputs[2])
vo=Nn('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); vo.inputs['Scale'].default_value=.62; L(wv.outputs[0],vo.inputs[0]); v2=Nn('ShaderNodeTexVoronoi',feature='DISTANCE_TO_EDGE'); v2.inputs['Scale'].default_value=1.7; L(wv.outputs[0],v2.inputs[0])
mem=ramp(nz.outputs[0],(.3,'2a130f'),(.5,'5a2716'),(.72,'8a4420')); vein=ramp(vo.outputs[0],(0,'000000'),(.07,'ffffff')); vein2=ramp(v2.outputs[0],(0,'8a8a8a'),(.05,'ffffff'))
mem=mix(.6,mem,vein,'MULTIPLY'); mem=mix(.5,mem,vein2,'MULTIPLY'); mem=mix(.35,mem,ramp(nf.outputs[0],(.3,'555555'),(.7,'ffffff')),'MULTIPLY')
A2=Nn('ShaderNodeAmbientOcclusion',samples=32); A2.inputs['Distance'].default_value=1.6; mem=mix(.8,mem,ramp(A2.outputs['AO'],(.35,'1a0f0c'),(.95,'ffffff')),'MULTIPLY')
fr=Nn('ShaderNodeLayerWeight'); bn=mix(1,ramp(nf.outputs[0],(.3,'16171c'),(.6,'2c2d35'),(.75,'6b4a2a')),ramp(fr.outputs['Facing'],(.2,'ffffff'),(.9,'5a5a5a')),'MULTIPLY')
ba=Nn('ShaderNodeAttribute',attribute_name='bone'); col=mix(ba.outputs['Fac'],mem,bn); e=Nn('ShaderNodeEmission'); L(col,e.inputs[0]); o=Nn('ShaderNodeOutputMaterial'); L(e.outputs[0],o.inputs[0])
wing.data.materials.append(wm); wing.hide_render=False
sx=X/.98; sz=(Z1-Z0)/.98; cam.data.ortho_scale=sx; cam.location=(sx/2-.01*sx,-30,Z0-.01*sz+sz/2); cam.rotation_euler=(math.pi/2,0,0); sc.render.pixel_aspect_x=1; sc.render.pixel_aspect_y=sz/sx if sz>sx else 1
sc.render.resolution_x=1024; sc.render.resolution_y=int(round(1024*sz/sx)); sc.render.pixel_aspect_y=1; w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(*rgb('2a1610'),1); shot('t_wing'); wing.hide_render=True
# ---- 回る金貨の絵 4x4
gt.links.new(gB.outputs[0],OUT.inputs[0]); hi.hide_render=False; hi['r']=.8; w.node_tree.nodes['Background'].inputs[0].default_value=(.5,.38,.22,1); sc.render.film_transparent=True
for r_,en in(((40,20,0),5),((-50,-30,0),2.5)):
    l=bpy.data.objects.new('l',bpy.data.lights.new('l','SUN')); l.data.energy=en; l.rotation_euler=[math.radians(q) for q in r_]; sc.collection.objects.link(l)
cam.rotation_euler=(0,0,0); cam.location=(0,0,10); cam.data.ortho_scale=2.3; sc.render.resolution_x=sc.render.resolution_y=128; sc.render.image_settings.color_mode='RGBA'
for i in range(16): hi.rotation_euler=(math.pi*i/16+.05,.35,.4); shot(f's{i:02d}')
bpy.data.objects.remove(hi)
for o in(wing,c,floor,mound): o.hide_render=False
bpy.ops.wm.save_as_mainfile(filepath=D+'/props.blend')
