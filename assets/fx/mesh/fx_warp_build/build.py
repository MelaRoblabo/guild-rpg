# 異空間ワープの模型：割れる空間（面と縁。破片ごとに骨1本）・岩・本・紙。ひびの線の位置は cracks.json に書く
import bpy,bmesh,os,math,json,random
import numpy as np
from mathutils import Vector,noise,Matrix
D=os.path.dirname(os.path.abspath(__file__)); BOOKS=os.path.join(D,'../../props/glb/books.glb')
bpy.ops.wm.read_factory_settings(use_empty=True); C=bpy.context.scene.collection; R=random.Random(11)
W,H=68,34 # 面の大きさ（中心が割れの始まり）
# 割れ方：中心から長く伸びる線（わずかに折れる）と、線の間を別々の高さでつなぐ短い線。輪にそろえない（クモの巣に見えるため）
N=11; tau=2*math.pi; FAR=46
ray=[]
for i in range(N):
    a=.3+tau*(i+R.uniform(-.36,.36))/N; P=[(0,0)]; r=0; h=a
    for step in (R.uniform(2.5,4),R.uniform(4,7),R.uniform(6,10),R.uniform(8,12),FAR):
        h+=R.uniform(-.13,.13); P.append((P[-1][0]+math.cos(h)*step,P[-1][1]+math.sin(h)*step))
    ray.append(P)
def at(i,r): # 線 i の上の、中心から道のり r の点
    P=ray[i%N]
    for a,b in zip(P,P[1:]):
        l=math.dist(a,b)
        if r<=l: return (a[0]+(b[0]-a[0])*r/l,a[1]+(b[1]-a[1])*r/l)
        r-=l
    return P[-1]
def part(i,r0,r1): # 折れ目も入れて、線 i の r0〜r1
    P=ray[i%N]; o=[at(i,r0)]; r=0
    for a,b in zip(P,P[1:]):
        r+=math.dist(a,b)
        if r0+.05<r<r1-.05: o.append(b)
    return o+[at(i,r1)]
polys0=[]; lines=[]; mainr=[R.uniform(26,40) for _ in range(N)]
for i in range(N): lines.append((0,part(i,0,mainr[i]+6)))
for i in range(N):
    a=[0]; b=[0]; r=R.uniform(1.1,2.6)
    while r<36: a.append(r*R.uniform(.72,1.3)); b.append(r*R.uniform(.72,1.3)); r*=R.uniform(1.75,2.9)
    a.append(FAR); b.append(FAR); a.sort(); b.sort()
    for k in range(len(a)-1):
        L=part(i,a[k],a[k+1]); Q=part(i+1,b[k],b[k+1]); last=k==len(a)-2
        if not last: lines.append((max(a[k+1],b[k+1]),[L[-1],Q[-1]]))
        lo=(at(i,a[k]),at(i+1,b[k])); w=math.dist(at(i,a[k+1]),at(i+1,b[k+1]))
        if k>0 and w>7.5 and R.random()<.85: # 広い所は、手前の線の途中からもう1本伸びる
            t=R.uniform(.3,.7); u=R.uniform(.3,.7); m0=(lo[0][0]+(lo[1][0]-lo[0][0])*t,lo[0][1]+(lo[1][1]-lo[0][1])*t); e0,e1=L[-1],Q[-1]; m1=(e0[0]+(e1[0]-e0[0])*u,e0[1]+(e1[1]-e0[1])*u)
            polys0+=[L+[m1,m0],[m0,m1]+Q[::-1]]; lines.append((max(a[k],b[k])+1,[m0,m1]))
        else: polys0.append(L+Q[::-1])
def tidy(P):
    o=[]
    for p in P:
        if not o or math.dist(o[-1],p)>.02: o.append(p)
    if math.dist(o[0],o[-1])<=.02: o.pop()
    return o
polys0=[tidy(P) for P in polys0]
def clip(P): # 面の四角に切る
    for ax,s,l in((0,1,W/2),(0,-1,W/2),(1,1,H/2),(1,-1,H/2)):
        o=[]
        for i in range(len(P)):
            p,q=P[i],P[(i+1)%len(P)]; a,b=l-s*p[ax],l-s*q[ax]
            if a>=0: o.append(p)
            if a*b<0: t=a/(a-b); o.append((p[0]+(q[0]-p[0])*t,p[1]+(q[1]-p[1])*t))
        P=o
        if not P: return P
    return P
polys=[]
for P in polys0:
    if len(P)<3: continue
    if sum(P[i][0]*P[(i+1)%len(P)][1]-P[(i+1)%len(P)][0]*P[i][1] for i in range(len(P)))<0: P=P[::-1]
    P=clip(P)
    if len(P)>2: polys.append(P)
lines=[[[round(v,2) for v in p] for p in L] for _,L in sorted(lines,key=lambda q:q[0]) if min(abs(L[0][0])-W/2,abs(L[0][1])-H/2)<0]
cen=[]
def mesh(name,V,F,U,mat=None,grp=None):
    me=bpy.data.meshes.new(name); me.from_pydata(V,[],F); l=me.uv_layers.new(name='UVMap'); k=0
    for u in U:
        for c in u: l.data[k].uv=c; k+=1
    me.update(); o=bpy.data.objects.new(name,me); C.objects.link(o)
    if grp is not None:
        for g in range(len(polys)): vg=o.vertex_groups.new(name='S%02d'%(g+1)); vg.add([i for i,q in enumerate(grp) if q==g],1,'REPLACE')
    return o
T=.15; V1=[];F1=[];U1=[];G1=[];V2=[];F2=[];U2=[];G2=[]
def uv(p,g): return ((p[0]/76+.5+cen[g][2])%1 if False else p[0]/76+.5+cen[g][2],p[1]/76+.56+cen[g][3])
from mathutils.geometry import tessellate_polygon as tess
for g,P in enumerate(polys):
    ar=0;cx=cy=0
    for i in range(len(P)):
        p,q=P[i],P[(i+1)%len(P)]; w=p[0]*q[1]-q[0]*p[1]; ar+=w; cx+=(p[0]+q[0])*w; cy+=(p[1]+q[1])*w
    cen.append((cx/3/ar,cy/3/ar,R.uniform(-.03,.03),R.uniform(-.03,.03))); c=cen[g]
    n=len(P); sz=math.sqrt(abs(ar)/2); b=min(.06,.035*sz)
    I=[]
    for p in P: # 縁の面取り
        dx,dy=c[0]-p[0],c[1]-p[1]; l=math.hypot(dx,dy); I.append((p[0]+dx/l*b,p[1]+dy/l*b))
    # 面：手前（-Y 側＝カメラ側）と裏
    for y,s in((-T/2,1),(T/2,-1)):
        o=len(V1); V1+=[(p[0],y,p[1]) for p in I]; G1+=[g]*n
        for t in tess([[Vector((p[0],p[1],0)) for p in I]]):
            a,e,f=t; A=(I[e][0]-I[a][0])*(I[f][1]-I[a][1])-(I[f][0]-I[a][0])*(I[e][1]-I[a][1])
            if A<0: e,f=f,e
            if s<0: e,f=f,e
            F1.append((o+a,o+e,o+f)); U1.append([uv(I[a],g),uv(I[e],g),uv(I[f],g)])
    o=len(V2); V2+=[(p[0],-T/2,p[1]) for p in I]+[(p[0],0,p[1]) for p in P]+[(p[0],T/2,p[1]) for p in I]; G2+=[g]*3*n
    for i in range(n):
        j=(i+1)%n
        for r in(0,1): F2.append((o+r*n+i,o+r*n+n+i,o+r*n+n+j,o+r*n+j)); U2.append([(.5,.5)]*4)
pane=mesh('fx_warp_pane',V1,F1,U1,grp=G1); edge=mesh('fx_warp_edge',V2,F2,U2,grp=G2)
for o in(pane,edge):
    bm=bmesh.new(); bm.from_mesh(o.data); 
    if o is edge: bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(o.data); bm.free()
def rig(o):
    A=bpy.data.armatures.new(o.name+'_rig'); r=bpy.data.objects.new(o.name+'_rig',A); C.objects.link(r); bpy.context.view_layer.objects.active=r; bpy.ops.object.mode_set(mode='EDIT')
    root=A.edit_bones.new('Root'); root.head=(0,0,0); root.tail=(0,0,1)
    for g,c in enumerate(cen): b=A.edit_bones.new('S%02d'%(g+1)); b.head=(c[0],0,c[1]); b.tail=(c[0],0,c[1]+1); b.parent=root
    bpy.ops.object.mode_set(mode='OBJECT'); o.parent=r; o.modifiers.new('A','ARMATURE').object=r; return r
rg=[rig(pane),rig(edge)]
# 岩：とがった多面の岩。素材は Roblox の標準の岩肌を使う
bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=3,radius=1)
for v in bm.verts:
    p=v.co.copy(); q=Vector((p.x*1.25,p.y*.92,p.z*.8)); f=1
    for i in range(16):
        n=Vector((math.sin(i*2.4)*math.cos(i*1.7),math.cos(i*2.4),math.sin(i*1.7)*.9)).normalized(); h=.62+.3*((i*7)%5)/5; t=p.dot(n)
        if t>h: p-=n*(t-h)
    q=Vector((p.x*1.3,p.y*.95,p.z*.82)); v.co=q*(1+.09*noise.noise(q*2.1)+.05*noise.noise(q*5))
rk=bpy.data.meshes.new('fx_warp_rock'); bm.to_mesh(rk); bm.free(); rock=bpy.data.objects.new('fx_warp_rock',rk); C.objects.link(rock); rk.uv_layers.new(name='UVMap')
m=rock.modifiers.new('d','DECIMATE'); m.ratio=.42; bpy.context.view_layer.objects.active=rock; rock.select_set(True); bpy.ops.object.modifier_apply(modifier='d'); rock.select_set(False)
# 本：机の上の3冊の模型から、一番上の1冊だけ
old=set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=BOOKS); nw=[o for o in bpy.data.objects if o not in old]; b=[o for o in nw if o.type=='MESH'][0]
b.data=b.data.copy(); b.data.transform(b.matrix_world); b.parent=None; b.matrix_world=Matrix(); z=[v.co.z for v in b.data.vertices]; print('INFO book z',min(z),max(z))
bm=bmesh.new(); bm.from_mesh(b.data); cut=min(z)+(max(z)-min(z))*.735
r=bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,0,cut),plane_no=(0,0,1),clear_inner=True)
be=[e for e in bm.edges if e.is_boundary]; f=bmesh.ops.holes_fill(bm,edges=be,sides=0)['faces']; ul=bm.loops.layers.uv.verify()
tops=max((q for q in bm.faces if q.normal.z>.9),key=lambda q:q.calc_area()); u0=tops.loops[0][ul].uv.copy(); p0=tops.loops[0].vert.co.copy()
bmesh.ops.triangulate(bm,faces=f)
# 裏表紙：上の面の絵を真下へ写す
from mathutils.bvhtree import BVHTree
bm.faces.ensure_lookup_table(); tr=BVHTree.FromBMesh(bm); from mathutils.interpolate import poly_3d_calc
for q in bm.faces:
    if q.normal.z<-.9 or all(abs(v.co.z-cut)<1e-4 for v in q.verts):
        for l in q.loops:
            h=tr.ray_cast(Vector((l.vert.co.x*.93,l.vert.co.y*.93,max(z)+1)),Vector((0,0,-1)))
            if h[2] is not None:
                g=bm.faces[h[2]]; w=poly_3d_calc([v.co for v in g.verts],h[0]); l[ul].uv=sum((lp[ul].uv*k for lp,k in zip(g.loops,w)),Vector((0,0)))
bmesh.ops.recalc_face_normals(bm,faces=bm.faces); bm.to_mesh(b.data); bm.free(); b.name='fx_warp_book'; b.data.name='fx_warp_book'
for a in list(b.data.attributes):
    if a.name.startswith('Col'): b.data.attributes.remove(a)
book=b
# 紙：丸まりのある1枚。両面
V=[];F=[];U=[]; n,mm=6,8
for s in(1,-1):
    o=len(V)
    for j in range(mm+1):
        for i in range(n+1):
            x,y=i/n-.5,j/mm-.5; V.append((x*.72,y,.11*math.sin(y*4.2+.6)+.07*math.sin(x*4+y*3)+s*.003)); 
    for j in range(mm):
        for i in range(n):
            q=[o+j*(n+1)+i,o+j*(n+1)+i+1,o+(j+1)*(n+1)+i+1,o+(j+1)*(n+1)+i]; q=q if s>0 else q[::-1]; F.append(q); U.append([(.5,.5)]*4)
paper=mesh('fx_warp_paper',V,F,U); 
for p in paper.data.polygons: p.use_smooth=True
# 出力
info={}
def ex(o,rigged=None):
    o.data.materials.clear(); m=bpy.data.materials.new(o.name); o.data.materials.append(m)
    vs=np.array([v.co for v in o.data.vertices]); lo,hi=vs.min(0),vs.max(0); o.data.calc_loop_triangles()
    info[o.name]=dict(size=[round(float(hi[i]-lo[i]),3) for i in(0,2,1)],center=[round(float(hi[i]+lo[i])/2,3) for i in(0,2,1)],tris=len(o.data.loop_triangles))
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); kw={}
    if rigged: rigged.select_set(True)
    bpy.context.view_layer.objects.active=rigged or o
    bpy.ops.export_scene.fbx(filepath=f'{D}/{o.name}.fbx',use_selection=True,object_types={'MESH','ARMATURE'} if rigged else {'MESH'},axis_forward='-Z',axis_up='Y',add_leaf_bones=False,bake_anim=False)
    info[o.name]['bytes']=os.path.getsize(f'{D}/{o.name}.fbx')
ex(pane,rg[0]); ex(edge,rg[1])
for o in(rock,book,paper): ex(o)
json.dump(dict(lines=lines,shards=[[round(c[0],2),round(c[1],2)] for c in cen]),open(D+'/cracks.json','w')); json.dump(info,open(D+'/info.json','w'),indent=1)
print('INFO shards',len(polys),'lines',len(lines),'segs',sum(len(l)-1 for l in lines),'max',max(abs(c[0]) for c in cen))
for k,v in info.items(): print('INFO',k,v)
bpy.ops.wm.save_as_mainfile(filepath=D+'/warp.blend')
