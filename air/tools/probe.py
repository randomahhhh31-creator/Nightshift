# Finds where a pylon or rail meets each airframe: for every wing station the leading and trailing edge and the
# underside height, for body stations the belly height. Writes stations.json in Godot coordinates.
# blender --background --factory-startup --python tools/probe.py -- <folder of glb files> <plan.json> <output json>
import bpy,sys,json,math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bmesh
folder,plan,out=sys.argv[sys.argv.index('--')+1:][:3];log=open(out+'.txt','w',buffering=1);res={}
try:
    for name,p in json.load(open(plan)).items():
        bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=f'{folder}/{name}.glb');bpy.context.view_layer.update()
        whole=bmesh.new();boxes={}
        for o in bpy.context.scene.objects:
            if o.type!='MESH' or o.name.startswith('Prop'):continue
            t=bmesh.new();t.from_mesh(o.data);t.transform(o.matrix_world);me=bpy.data.meshes.new('t');t.to_mesh(me);whole.from_mesh(me)
            c=[v.co for v in t.verts];boxes[o.name.split('.')[0]]=[[round(f(v[i] for v in c),2) for i in range(3)] for f in (min,max)]
        tree=BVHTree.FromBMesh(whole);up=Vector((0,0,1))
        def under(x,y):
            h=tree.ray_cast(Vector((x,y,-9)),up);return h[0].z if h[0] else None
        r={'wing':[],'body':[]}
        lo,hi=boxes['WingR']
        for x in p.get('wing',[]):
            ys=[y/20 for y in range(int(lo[1]*20)-30,int(hi[1]*20)+30)];hit=[(y,under(x,y)) for y in ys];hit=[(y,z) for y,z in hit if z is not None and y>lo[1]-.5]
            le=max(y for y,z in hit);te=min(y for y,z in hit);mid=le-(le-te)*.4;z=min(under(x,mid+d) or 9 for d in (-.4,0,.4))
            r['wing'].append([x,round(-le,2),round(-te,2),round(z,2)])
        for x,z in p.get('body',[]):
            h=min((under(x,-z+d) or 9) for d in (-1.,0.,1.));r['body'].append([x,z,round(h,2)])
        # Wing tip: middle of the outermost strip
        x=hi[0]-.08;ys=[y/20 for y in range(int(lo[1]*20)-10,int(hi[1]*20)+10)];h=[(y,under(x,y)) for y in ys if under(x,y) is not None]
        if h:r['tip']=[round(hi[0],2),round(-max(h)[0],2),round(-min(h)[0],2),round(sum(z for y,z in h)/len(h),2)]
        r['parts']={k:[[v[0][0],v[0][2],round(-v[1][1],2)],[v[1][0],v[1][2],round(-v[0][1],2)]] for k,v in boxes.items()}
        res[name]=r;print(name,json.dumps(r),file=log)
except Exception:
    import traceback;traceback.print_exc(file=log)
json.dump(res,open(out,'w'));print('ALLDONE',file=log);log.close()
