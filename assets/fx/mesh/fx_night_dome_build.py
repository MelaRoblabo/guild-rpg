# 夜の天球：内側の面だけ。U は3周、V は天頂→地平より20度下（それより下は一番下の色）
import bpy,math,os,sys
OUT=os.path.dirname(os.path.abspath(__file__)); bpy.ops.wm.read_factory_settings(use_empty=True)
SEG,LAT=36,22; me=bpy.data.meshes.new('dome'); v=[];f=[];uv=[]
def P(i,j):
    a=2*math.pi*i/SEG; b=math.pi*j/LAT; return (math.sin(b)*math.cos(a),math.sin(b)*math.sin(a),math.cos(b))
idx={}
def V(i,j):
    k=('n',) if j==0 else ('s',) if j==LAT else (i%SEG,j)
    if k not in idx: idx[k]=len(v); v.append(P(i,j))
    return idx[k]
def T(i,j): return (i/SEG*3, 1-min(.995,max(.005,(math.pi*j/LAT)/math.radians(110))))
for j in range(LAT):
    for i in range(SEG):
        q=[(i,j),(i+1,j),(i+1,j+1),(i,j+1)]            # 内向き
        if j==0: q=[(i+.5,0),(i+1,1),(i,1)]
        elif j==LAT-1: q=[(i,j),(i+1,j),(i+.5,LAT)]
        f.append([V(int(a) if b not in(0,LAT) else 0,b) for a,b in q]); uv.append([T(a,b) for a,b in q])
me.from_pydata(v,[],f); l=me.uv_layers.new(name='UVMap'); k=0
for p,u in zip(me.polygons,uv):
    for c in u: l.data[k].uv=c; k+=1
me.update()
c=me.polygons[100]; d=c.center.dot(c.normal); print('inward' if d<0 else 'OUTWARD',len(v),sum(len(x)-2 for x in f))
if d>0: me.flip_normals()
for p in me.polygons: p.use_smooth=True
o=bpy.data.objects.new('NightDome',me); bpy.context.scene.collection.objects.link(o)
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT,'dome.fbx'),object_types={'MESH'},axis_forward='-Z',axis_up='Y',apply_unit_scale=True,bake_space_transform=True,add_leaf_bones=False)
print(os.path.getsize(os.path.join(OUT,'dome.fbx')))
