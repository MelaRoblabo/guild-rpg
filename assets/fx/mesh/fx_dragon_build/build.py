# 竜の頭と首：Meshy の細かい模型の片側を軽くして左右に写し、色・凹凸・ざらつき・目の光を焼きつけ、首・頭・あごの骨を入れる
import bpy,bmesh,math,os
from mathutils import Vector
D=os.path.dirname(os.path.abspath(__file__)); K=10.0; TRI=7200
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=D+'/dragon.glb'); sc=bpy.context.scene
hi=[x for x in sc.objects if x.type=='MESH'][0]
def act(*l):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in l]; bpy.context.view_layer.objects.active=l[0]
act(hi); hi.parent=None; bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
for v in hi.data.vertices: v.co*=K
CX=-.05
bm=bmesh.new(); bm.from_mesh(hi.data); bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(CX,0,0),plane_no=(1,0,0),clear_inner=True); bm.to_mesh(hi.data); bm.free()
for v in hi.data.vertices: v.co.x-=CX
act(hi); bpy.ops.object.duplicate(); lo=bpy.context.object
# つながっていない点を合わせてから減らす。頭は細かく残す
bm=bmesh.new(); bm.from_mesh(lo.data); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-4); bm.to_mesh(lo.data); bm.free(); lo.data.materials.clear()
g=lo.vertex_groups.new(name='keep')
for v in lo.data.vertices:
    y,z=v.co.y,v.co.z; h=1 if(y<.5 and z>-1.2) else 0; g.add([v.index],.12 if h else .75,'REPLACE')
def dec(r,grp):
    m=lo.modifiers.new('d','DECIMATE'); m.ratio=r
    if grp: m.vertex_group='keep'; m.vertex_group_factor=1.2
    bpy.ops.object.modifier_apply(modifier='d'); lo.data.calc_loop_triangles(); return len(lo.data.loop_triangles)
act(lo); lo.data.calc_loop_triangles(); n=len(lo.data.loop_triangles); n=dec(60000/n,False); n=dec(TRI/n,True)
if n>TRI*1.1: n=dec(TRI/n,False)
bm=bmesh.new(); bm.from_mesh(lo.data)
for v in bm.verts:
    if v.co.x<.045: v.co.x=0
bmesh.ops.dissolve_degenerate(bm,edges=bm.edges,dist=1e-4)
bmesh.ops.delete(bm,geom=[f for f in bm.faces if all(abs(v.co.x)<1e-5 for v in f.verts) or f.calc_center_median().z<-9.45 and abs(f.normal.z)>.9],context='FACES')
bmesh.ops.triangulate(bm,faces=bm.faces); bm.to_mesh(lo.data); bm.free(); lo.vertex_groups.clear()
for p in lo.data.polygons: p.use_smooth=True
act(lo); [lo.data.uv_layers.remove(l) for l in list(lo.data.uv_layers)]; lo.data.uv_layers.new(name='UVMap')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(70),island_margin=.002); bpy.ops.uv.average_islands_scale(); bpy.ops.object.mode_set(mode='OBJECT')
uv=lo.data.uv_layers.active.data
# 島ごとに倍率を決める（頭 1.9 倍）
bm=bmesh.new(); bm.from_mesh(lo.data); L=bm.loops.layers.uv.active; seen=set(); bm.faces.ensure_lookup_table()
for f in bm.faces:
    if f.index in seen: continue
    st=[f]; seen.add(f.index); isl=[]
    while st:
        a=st.pop(); isl.append(a)
        for l in a.loops:
            for b in l.edge.link_faces:
                if b.index in seen: continue
                q=[k for k in b.loops if k.edge==l.edge][0]
                e={(round(l[L].uv.x,5),round(l[L].uv.y,5)),(round(l.link_loop_next[L].uv.x,5),round(l.link_loop_next[L].uv.y,5))}; w={(round(q[L].uv.x,5),round(q[L].uv.y,5)),(round(q.link_loop_next[L].uv.x,5),round(q.link_loop_next[L].uv.y,5))}
                if e==w: seen.add(b.index); st.append(b)
    c=sum((a.calc_center_median() for a in isl),Vector())/len(isl); s=1.9 if(c.y<.8 and c.z>1) else 1
    for a in isl:
        for l in a.loops: l[L].uv*=s
bm.to_mesh(lo.data); bm.free()
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.pack_islands(margin=.003,rotate=True,scale=True); bpy.ops.object.mode_set(mode='OBJECT')
# 焼きつけ
tm=bpy.data.materials.new('t'); tm.use_nodes=True; ti=tm.node_tree.nodes.new('ShaderNodeTexImage'); tm.node_tree.nodes.active=ti; lo.data.materials.append(tm)
sc.render.engine='CYCLES'; sc.cycles.samples=8; sc.view_settings.view_transform='Standard'
pr=bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type='OPTIX'; pr.get_devices(); sc.cycles.device='GPU'
for d in pr.devices: d.use=d.type=='OPTIX'
b=sc.render.bake; b.use_selected_to_active=True; b.cage_extrusion=.35; b.max_ray_distance=.9; b.margin=10
m=hi.data.materials[0]; t=m.node_tree; P=[n for n in t.nodes if n.type=='BSDF_PRINCIPLED'][0]; O=[n for n in t.nodes if n.type=='OUTPUT_MATERIAL'][0]; E=t.nodes.new('ShaderNodeEmission')
act(hi,lo); bpy.context.view_layer.objects.active=lo
def bake(n,ty,src=None):
    im=bpy.data.images.new(n,2048,2048); im.colorspace_settings.name='sRGB' if n=='color' else 'Non-Color'; ti.image=im
    if src: t.links.new(src,E.inputs[0]); t.links.new(E.outputs[0],O.inputs[0])
    else: t.links.new(P.outputs[0],O.inputs[0])
    bpy.ops.object.bake(type=ty); im.filepath_raw=f'{D}/d_{n}.png'; im.file_format='PNG'; im.save()
bake('normal','NORMAL'); bake('color','EMIT',P.inputs['Base Color'].links[0].from_socket); bake('rough','EMIT',P.inputs['Roughness'].links[0].from_socket)
# 左右に写す
act(lo); q=lo.modifiers.new('m','MIRROR'); q.use_clip=True; q.merge_threshold=.02; bpy.ops.object.modifier_apply(modifier='m')
bpy.data.objects.remove(hi)
# 骨。横から見た点（y,z）
px=lambda x,y:((x-320)*.0321,(320-y)*.0321)
path=[px(350,640),px(365,520),px(400,400),px(408,290),px(375,190),px(300,150),px(80,195)]
names=['Neck1','Neck2','Neck3','Neck4','Head']
A=bpy.data.armatures.new('Rig'); r=bpy.data.objects.new('Rig',A); sc.collection.objects.link(r); act(r); bpy.ops.object.mode_set(mode='EDIT'); eb={}
J=[path[0],path[1],path[2],path[3],path[5],path[6]]
for i,nm in enumerate(names):
    e=A.edit_bones.new(nm); e.head=(0,*J[i]); e.tail=(0,*J[i+1]); e.parent=eb.get(names[i-1]) if i else None; eb[nm]=e
e=A.edit_bones.new('Jaw'); HJ=px(246,205); e.head=(0,*HJ); e.tail=(0,*px(105,340)); e.parent=eb['Head']
bpy.ops.object.mode_set(mode='OBJECT'); G={n:lo.vertex_groups.new(name=n) for n in names+['Jaw']}
S=[Vector(p) for p in path]; cum=[0]
for a,c in zip(S,S[1:]): cum.append(cum[-1]+(c-a).length)
def st(a,c,x): u=min(1,max(0,(x-a)/(c-a))); return u*u*(3-2*u)
lip=[(300,196),(250,198),(190,204),(150,232),(107,257),(40,285)]
jy=[cum[1],cum[2],cum[3],cum[5]]   # 関節の道のり
for v in lo.data.vertices:
    p=Vector((v.co.y,v.co.z)); best=(1e9,0)
    for i in range(len(S)-1):
        d=S[i+1]-S[i]; u=min(1,max(0,(p-S[i]).dot(d)/d.length_squared)); q=(p-S[i]-d*u).length
        if q<best[0]: best=(q,cum[i]+u*d.length)
    s=best[1]
    # 顔より前は全部 Head
    x,y=v.co.y/.0321+320,320-v.co.z/.0321
    if x<268 and y<350: s=max(s,cum[5]+1.6)
    k=[1]+[st(j-1.3,j+1.3,s) for j in jy]; w={names[i]:k[i]*(1-(k[i+1] if i<4 else 0)) for i in range(5)}
    for i in range(1,5):
        pr_=1
        for j in range(1,i+1): pr_*=k[j]
        w[names[i]]=pr_*(1-(k[i+1] if i<4 else 0))
    ly=next((b[1]+(x-b[0])/(a[0]-b[0])*(a[1]-b[1]) for a,b in zip(lip,lip[1:]) if b[0]<=x<=a[0]),285 if x<40 else 1e9)
    jw=st(-2,4,y-ly)*st(278,240,x)*(1 if y<360 else 0)
    if x>200: jw*=st(330,285,y)
    for n in w: w[n]*=1-jw
    w['Jaw']=jw
    for n,q in w.items():
        if q>.003: G[n].add([v.index],q,'REPLACE')
lo.parent=r; md=lo.modifiers.new('A','ARMATURE'); md.object=r; lo.name=lo.data.name='fx_dragon'
for p in lo.data.polygons: p.use_smooth=True
bm=bmesh.new(); bm.from_mesh(lo.data); be=[e for e in bm.edges if e.is_boundary]; print('INFO boundary',len(be),[tuple(round(c,2) for c in e.verts[0].co) for e in be if e.verts[0].co.z>-9][:12]); bm.free()
lo.data.calc_loop_triangles(); print('INFO tris',len(lo.data.loop_triangles),'verts',len(lo.data.vertices),'jaw',HJ,[tuple(round(c,3) for c in p) for p in J])
bpy.ops.wm.save_as_mainfile(filepath=D+'/dragon.blend')
