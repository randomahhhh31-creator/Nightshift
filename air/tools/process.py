import bpy,pathlib,math
from mathutils import Vector
root=pathlib.Path(__file__).resolve().parents[1]
def reset():bpy.ops.wm.read_factory_settings(use_empty=True)
def report(name):
    with (root/'logs'/'mesh.txt').open('a') as out:
        for o in bpy.context.scene.objects:
            if o.type=='MESH':
                pts=[o.matrix_world@Vector(x) for x in o.bound_box]
                print(name,o.name,len(o.data.polygons),[tuple(round(f(p[j] for p in pts),3) for j in range(3)) for f in [min,max]], [m.name if m else '-' for m in o.data.materials],file=out)
(root/'logs'/'mesh.txt').write_text('')
from mathutils import Matrix
import bmesh
def material(img):
    mat=bpy.data.materials.new(img.stem)
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    tex=nodes.new("ShaderNodeTexImage")
    tex.image=bpy.data.images.load(str(img))
    if tex.image.size[0]>512:tex.image.scale(512,512)
    tex.image.pack()
    mat.node_tree.links.new(tex.outputs['Color'],nodes.get('Principled BSDF').inputs['Base Color'])
    return mat
def prepare(name,transform,width,img=None):
    objects=[]
    for o in list(bpy.context.scene.objects):
        if o.type!='MESH':continue
        mat=transform@o.matrix_world.copy()
        o.parent=None
        o.matrix_world=Matrix.Identity(4)
        o.data=o.data.copy()
        o.data.transform(mat)
        pts=[v.co for v in o.data.vertices]
        if name=="f16" and (not pts or max(v.length for v in pts)>2):
            bpy.data.objects.remove(o,do_unlink=True)
            continue
        if name=="sam" and o.name.startswith("rocket") and not o.name.startswith("rockethead"):
            bpy.data.objects.remove(o,do_unlink=True)
            continue
        if name=="f16" and 'glass' in o.name:
            pass
        else:
            o.data.materials.clear()
            o.data.materials.append(img if img else material(root/'external/tank'/(o.name+'_skin.png')))
        objects.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.object.join()
    o=bpy.context.object
    o.name=name
    xyz=[v.co.copy() for v in o.data.vertices]
    lo,hi=[Vector([fn(v[j] for v in xyz) for j in range(3)]) for fn in [min,max]]
    center=(lo+hi)/2
    if name=='f16':center.z=.15
    else:center.z=lo.z
    o.data.transform(Matrix.Scale(width/max((hi-lo).x,(hi-lo).y),4)@Matrix.Translation(-center))
    o.data.update()
    report(name)
    def export(n):
        bpy.ops.export_scene.gltf(filepath=str(root/'assets'/(n+'.glb')),use_selection=True,export_format='GLB',export_yup=True,export_image_format='JPEG',export_jpeg_quality=87)
    export(name)
    if name=='f16':
        bm=bmesh.new()
        bm.from_mesh(o.data)
        hull=bmesh.ops.convex_hull(bm,input=list(bm.verts))
        points={tuple(round(k,3) for k in v.co) for v in hull['geom'] if isinstance(v,bmesh.types.BMVert)}
        import json
        (root/'assets/hull.json').write_text(json.dumps([[x,z,-y] for x,y,z in sorted(points)]))
        bm.free()
        dec=o.modifiers.new('Flight LOD','DECIMATE')
        dec.ratio=.32
        bpy.ops.object.modifier_apply(modifier=dec.name)
        export('f16_lod')
reset()
src=root/'external/Flight-sim/ProjectFiles/Player/Plane examples/f16/model'
bpy.ops.import_scene.fbx(filepath=str(next(src.rglob('*.fbx'))))
prepare('f16',Matrix.Rotation(math.pi*.5,4,'Z'),15.,material(next(src.rglob('*Albedo*.jpeg'))))
reset()
for f in (root/'external/tank').glob('*.obj'):bpy.ops.wm.obj_import(filepath=str(f))
prepare('sam',Matrix.Rotation(-math.pi*.5,4,'X'),38.)
reset()
bpy.ops.wm.obj_import(filepath=str(next((root/'external/base').rglob('Airport.obj'))))
prepare('airport',Matrix.Identity(4),380.,material(root/'external/base/textures/Airfield_diffuse.png'))
