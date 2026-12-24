import bpy,os,json,sys
from mathutils import Vector
D=os.path.dirname(os.path.abspath(__file__)); info={}
def ex(f,names,rig):
    bpy.ops.wm.open_mainfile(filepath=f'{D}/{f}.blend')
    for n in names:
        o=bpy.data.objects[n]; r=o.parent if rig else None; bpy.ops.object.select_all(action='DESELECT'); o.hide_set(False); o.select_set(True); o.data.materials.clear()
        if r: r.select_set(True)
        bpy.context.view_layer.objects.active=o
        for q in list(o.data.attributes):
            if q.name=='bone': o.data.attributes.remove(q)
        bb=[Vector(c) for c in o.bound_box]; l=[min(c[i] for c in bb) for i in range(3)]; h=[max(c[i] for c in bb) for i in range(3)]; o.data.calc_loop_triangles()
        info[n]=dict(size=[round(h[0]-l[0],3),round(h[2]-l[2],3),round(h[1]-l[1],3)],center=[round((l[0]+h[0])/2,3),round((l[2]+h[2])/2,3),round((l[1]+h[1])/2,3)],tris=len(o.data.loop_triangles),verts=len(o.data.vertices),bones={b.name:[list(map(lambda x:round(x,3),b.head_local)),list(map(lambda x:round(x,3),b.tail_local)),b.parent.name if b.parent else None] for b in r.data.bones} if r else None)
        kw=dict(use_selection=True,axis_forward='-Z',axis_up='Y',add_leaf_bones=False,bake_anim=False)
        if r: kw.update(object_types={'MESH','ARMATURE'},use_armature_deform_only=True)
        else: kw.update(object_types={'MESH'},apply_unit_scale=True,bake_space_transform=True)
        bpy.ops.export_scene.fbx(filepath=f'{D}/{n}.fbx',**kw)
ex('dragon',['fx_dragon'],True); ex('props',['fx_dragon_wings'],True); ex('props',['fx_dragon_coin','fx_dragon_hoard','fx_dragon_mound'],False)
json.dump(info,open(D+'/info.json','w'),indent=1)
