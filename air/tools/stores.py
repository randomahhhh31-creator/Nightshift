# Turns downloaded missiles, a bomb and a rocket into single small meshes, nose toward -Z in Godot, centred on
# the body axis, with a 256 pixel atlas.
# blender --background --factory-startup --python tools/stores.py -- <source folder> <output folder>
import bpy,bmesh,sys,re,math,json
import numpy as np
from mathutils import Matrix,Vector
src,out=sys.argv[sys.argv.index('--')+1:][:2]
log=open(out+'/stores.txt','w',encoding='utf8',buffering=1)
PACK='4c231dda'
# name: file, objects to keep, axis of the nose in the source, length in metres, faces, colour multiplier
LIST={'ember':(PACK,'Object_[45]$','-y',2.9,480,.8),'adder':('caaf15b4',None,'-y',2.95,420,1.),'scorpion':(PACK,'Object_2[01]$','-y',2.9,420,1.),
'dragonfly':(PACK,'Object_2[345]$','-y',3.0,380,.9),'beagle':('1f9108d5',None,'x',3.6,460,.9),'lance':('e52d37a1',None,'-y',3.75,460,1.),'pike':('62b79b0f',None,'x',3.7,460,1.),
'heron':(PACK,'Object_2[789]$','-y',4.1,2000,1.),'anvil':(PACK,'Object_1[678]$','-y',2.9,300,1.),'hornet':('e52d37a1',None,'-y',1.9,300,.5)}
try:
    for name,(file,keep,axis,length,faces,gain) in LIST.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=f'{src}/{file}.glb');bpy.context.view_layer.update()
        bm=bmesh.new();uvl=bm.loops.layers.uv.new('UVMap');mats=[]
        for o in list(bpy.context.scene.objects):
            if o.type!='MESH' or (keep and not re.search(keep,o.name)):continue
            t=bmesh.new();t.from_mesh(o.data);t.transform(o.matrix_world);tu=t.loops.layers.uv.active
            vm={v:bm.verts.new(v.co) for v in t.verts};m=o.data.materials[0] if o.data.materials else None
            if m not in mats:mats.append(m)
            for f in t.faces:
                try:n=bm.faces.new([vm[v] for v in f.verts])
                except ValueError:continue
                n.material_index=mats.index(m)
                for a,b in zip(f.loops,n.loops):b[uvl].uv=a[tu].uv if tu else (0,0)
            t.free()
        turn={'y':0,'-y':180,'x':90,'-x':-90}[axis]
        bm.transform(Matrix.Rotation(math.radians(turn),4,'Z'))
        A=np.array([v.co[:] for v in bm.verts]);lo,hi=A.min(0),A.max(0);k=length/(hi[1]-lo[1])
        # Body axis: the middle of the front tenth, so uneven fins do not shift it
        nose=A[A[:,1]>hi[1]-.12*(hi[1]-lo[1])];cx=(nose[:,0].min()+nose[:,0].max())/2;cz=(nose[:,2].min()+nose[:,2].max())/2
        bm.transform(Matrix.Scale(k,4)@Matrix.Translation((-cx,-(lo[1]+hi[1])/2,-cz)))
        bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.0008)
        N=256;atlas=np.full((N,N,4),1.,np.float32);x=0;cols=max(1,math.ceil(math.sqrt(len(mats))));cell=N//cols
        for i,m in enumerate(mats):
            img=None;tint=(.6,.6,.6)
            if m and m.node_tree:
                for n in m.node_tree.nodes:
                    if n.type=='BSDF_PRINCIPLED':
                        s=n.inputs['Base Color'];tint=tuple(s.default_value[:3]);todo=[l.from_node for l in s.links]
                        while todo:
                            q=todo.pop()
                            if q.type=='TEX_IMAGE':img=q.image;break
                            for a in q.inputs:todo+=[l.from_node for l in a.links]
            cx,cy=(i%cols)*cell,(i//cols)*cell;us=[l[uvl].uv.copy() for f in bm.faces if f.material_index==i for l in f.loops]
            if not us:continue
            if img and img.size[0]:
                iw,ih=img.size;P=np.empty(iw*ih*4,np.float32);img.pixels.foreach_get(P);P=P.reshape(ih,iw,4);n=max(1,min(6,round(iw/cell)))
                yy=((np.arange(cell*n)+.5)/(cell*n)*ih).astype(int);xx=((np.arange(cell*n)+.5)/(cell*n)*iw).astype(int)
                atlas[cy:cy+cell,cx:cx+cell,:3]=np.clip(P[yy][:,xx][...,:3].reshape(cell,n,cell,n,3).mean((1,3))*gain,0,1)
            else:atlas[cy:cy+cell,cx:cx+cell,:3]=np.clip(np.array(tint)**(1/2.2)*gain,0,1)
            for f in bm.faces:
                if f.material_index!=i:continue
                for l in f.loops:
                    u=l[uvl].uv;l[uvl].uv=((cx+1+(u.x%1.0001)*(cell-2))/N,(cy+1+(u.y%1.0001)*(cell-2))/N)
        for f in bm.faces:f.material_index=0;f.smooth=False
        pic=bpy.data.images.new(name,N,N);pic.pixels.foreach_set(atlas.ravel());pic.update();pic.filepath_raw=f'{out}/{name}_store.png';pic.file_format='PNG';pic.save();pic.pack()
        mat=bpy.data.materials.new(name);mat.use_nodes=True;tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=pic
        b=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED');mat.node_tree.links.new(tex.outputs['Color'],b.inputs['Base Color']);b.inputs['Roughness'].default_value=.6
        for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
        me=bpy.data.meshes.new(name);bm.to_mesh(me);me.materials.append(mat);o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o)
        tris=sum(len(p.vertices)-2 for p in me.polygons)
        if tris>faces:q=o.modifiers.new('d','DECIMATE');q.ratio=faces/tris
        bpy.ops.export_scene.gltf(filepath=f'{out}/store_{name}.glb',export_format='GLB',export_yup=True,export_apply=True,export_image_format='JPEG',export_jpeg_quality=85)
        A=np.array([v.co[:] for v in bm.verts]);print(name,'tris',tris,'lo',A.min(0).round(2),'hi',A.max(0).round(2),'mats',len(mats),file=log)
        sc=bpy.context.scene;cam=bpy.data.cameras.new('c');co=bpy.data.objects.new('c',cam);sc.collection.objects.link(co);sc.camera=co;cam.type='ORTHO';cam.ortho_scale=4.4
        co.location=(-30,12,14);co.rotation_euler=Vector((-30,12,14)).to_track_quat('Z','Y').to_euler()
        sc.render.engine='BLENDER_WORKBENCH';sc.display.shading.color_type='TEXTURE';sc.view_settings.view_transform='Standard';sc.render.resolution_x=500;sc.render.resolution_y=220
        sc.render.filepath=f'{out}/{name}_store_view.png';bpy.ops.render.render(write_still=True)
except Exception:
    import traceback;traceback.print_exc(file=log)
print('ALLDONE',file=log);log.close()
