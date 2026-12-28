# Builds the three aircraft with one layout: Body, WingL, WingR, StabL, StabR, Fin and the moving
# AilL, AilR, Rudder. Vertex color R holds the part number / 16, G the paint tone, B glass.
# blender --background --factory-startup --python tools/jets.py -- <raven|warden|gnat> <source model> <output folder>
import bpy,bmesh,sys,json,math
from mathutils import Matrix,Vector
kind,src,out=sys.argv[sys.argv.index('--')+1:][:3]
PARTS={'Body':0,'WingL':1,'WingR':2,'StabL':3,'StabR':4,'Fin':5,'AilL':1,'AilR':2,'Rudder':5,'Engine':6}
bpy.ops.wm.read_factory_settings(use_empty=True)
if src.endswith('.fbx'):bpy.ops.import_scene.fbx(filepath=src)
elif src.endswith('.glb'):bpy.ops.import_scene.gltf(filepath=src)
else:bpy.ops.wm.open_mainfile(filepath=src,use_scripts=False)
bpy.context.view_layer.update()
deps=bpy.context.evaluated_depsgraph_get()
place={'raven':Matrix.Identity(4),'warden':Matrix.Translation((0,-.2,.1)),
 'gnat':Matrix.Scale(3.3,4)@Matrix.Rotation(math.pi,4,'Z')@Matrix.Translation((-.28,.35,-.53))}[kind]
tone={'Nose':.34,'Engines':.42,'Canopy':.1,'Cockpit':.72,'Fuselage':.8,'UpperFuselage':.74,'Airbrake':.62,'Sphere':.12,'Muendung':.25}
pieces=[]
image=None
for o in list(bpy.context.scene.objects):
    if o.type!='MESH' or o.name.startswith(('F-15_Sch',)):continue
    me=bpy.data.meshes.new_from_object(o.evaluated_get(deps))
    me.transform(place@o.matrix_world)
    if (place@o.matrix_world).determinant()<0:me.flip_normals()
    for m in me.materials:
        if m and m.node_tree:
            for n in m.node_tree.nodes:
                if n.type=='TEX_IMAGE' and n.image and not image:image=n.image
    bm=bmesh.new();bm.from_mesh(me)
    glass=[bool(m and 'glass' in m.name.lower()) for m in me.materials]
    pieces.append((o.name,bm,glass))
def cut(bm,co,no):
    bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=co,plane_no=no,dist=.0005)
groups={k:bmesh.new() for k in PARTS}
layers={}
for k,b in groups.items():layers[k]=(b.loops.layers.color.new('Col'),b.loops.layers.uv.new('UVMap'))
def put(name,bm,face,shade,glass,uv):
    b=groups[name];col,uvl=layers[name]
    vs=[b.verts.new(v.co) for v in face.verts]
    try:f=b.faces.new(vs)
    except ValueError:return
    f.smooth=False
    for a,c in zip(face.loops,f.loops):
        c[col]=(PARTS[name]/16.,shade,1. if glass else 0.,1.)
        if uv:c[uvl].uv=a[uv].uv
        else:c[uvl].uv=(a.vert.co.x*.11+a.vert.co.z*.07,a.vert.co.y*.11)
def edge(bm,a,lo,hi):
    # Trailing edge of a swept surface, as a line through its rearmost points near both ends.
    p=[]
    for m in (lo,hi):
        w=(hi-lo)*.12
        near=[e for e in ([v.co for v in bm.verts]+[(e.verts[0].co+(e.verts[1].co-e.verts[0].co)*t) for e in bm.edges for t in (.2,.4,.6,.8)]) if abs(abs(e[a])-m)<w]
        q=min(near,key=lambda v:v.y);p.append((abs(q[a]),q.y))
    k=(p[1][1]-p[0][1])/(p[1][0]-p[0][0])
    return lambda c:c.y-(p[0][1]+k*(abs(c[a])-p[0][0])),k
def side(c):return 'L' if c.x<0 else 'R'
for name,bm,glass in pieces:
    uv=bm.loops.layers.uv.active if kind=='raven' else None
    if kind=='raven':
        for s in (-1,1):
            cut(bm,(s*1.22,0,0),(1,0,0));cut(bm,(s*3.55,0,0),(1,0,0));cut(bm,(s*.98,0,0),(1,0,0))
        cut(bm,(0,-3.08,0),(0,1,0));cut(bm,(0,-4.35,0),(0,1,0));cut(bm,(0,0,.98),(0,0,1))
        cut(bm,(0,-6.02,1.),(0,.93,.37))
    if kind=='warden' and name=='Wings':
        for s in (-1,1):cut(bm,(s*2.05,0,0),(1,0,0))
    trail=None
    if kind=="gnat" and name=="Cube.004":
        trail,k=edge(bm,2,.35,1.6);cut(bm,(0,-trail(Vector((0,0,0)))+.5,0),(0,1,-k))
    if kind=='gnat' and name in('Cube.000','Cube.001'):
        trail,k=edge(bm,0,2.4,4.8)
        for s in (-1,1):cut(bm,(s*2.4,0,0),(1,0,0));cut(bm,(s*4.8,0,0),(1,0,0));cut(bm,(0,-trail(Vector((0,0,0)))+.55,0),(-s*k,1,0))
    for f in bm.faces:
        c=f.calc_center_median();shade=1.;g=bool(glass and glass[min(f.material_index,len(glass)-1)])
        part='Body'
        if kind=='raven':
            if abs(c.x)>1.22 and c.y>-4.35 and c.y<1.2:
                part='Wing'+side(c)
                if c.y<-3.08 and abs(c.x)<3.55:part='Ail'+side(c)
            elif abs(c.x)>.98 and c.y<-4.35:part='Stab'+side(c)
            elif c.z>.98 and c.y<-2.9 and abs(c.x)<.4:
                part='Fin'
                if (c-Vector((0,-6.02,1.))).dot(Vector((0,.93,.37)))<0:part='Rudder'
            elif c.y<-5.7:part='Engine'
        elif kind=='warden':
            shade=tone.get(name,.78)
            if name=='Wings' and abs(c.x)>2.05:part='Wing'+side(c)
            elif 'Aileron' in name:part='Ail'+side(c);shade=.66
            elif 'Flap' in name:part='Wing'+side(c);shade=.7
            elif 'Elevator' in name:part='Stab'+side(c);shade=.7
            elif name=='Rudders':part='Fin';shade=.74
            elif 'Rudder' in name:part='Rudder';shade=.62
            elif name=='Engines':part='Engine'
            g=name=='Canopy'
        else:
            shade=.86
            if name in('Cube.000','Cube.001'):
                part='Wing'+side(c)
                if trail(c)<.55 and 2.4<abs(c.x)<4.8:part='Ail'+side(c);shade=.74
            elif name in('Sphere.001','Sphere.002'):part='Wing'+side(c);shade=.6
            elif name in('Cube.002','Cube.003'):part='Stab'+side(c);shade=.8
            elif name in('Cube.004','Cube'):
                part='Fin'
                if trail and c.z>.2 and trail(c)<.5:part='Rudder';shade=.74
            elif name=="Muendung":shade=.3
            elif name.startswith("Circle"):
                shade=.35
                if abs(c.x)>1.:part="Wing"+side(c)
            elif c.y<-3.9:part='Engine';shade=.5
            g=name=='Sphere'
            if g:shade=.1
        put(part,bm,f,shade,g,uv)
    bm.free()
mat=bpy.data.materials.new(kind);mat.use_nodes=True
if image:
    tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=image;image.pack()
    mat.node_tree.links.new(tex.outputs['Color'],mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'])
for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
def build(ratio,path):
    root=bpy.data.objects.new(kind,None);bpy.context.scene.collection.objects.link(root)
    objs={};info={}
    for k,b in groups.items():
        c=b.copy()
        bmesh.ops.remove_doubles(c,verts=c.verts[:],dist=.004)
        if not c.verts:c.free();continue
        lo=[min(v.co[i] for v in c.verts) for i in range(3)];hi=[max(v.co[i] for v in c.verts) for i in range(3)]
        info[k]=[lo,hi]
        # Hinges. Moving surfaces turn about their leading edge, stabilators about mid chord.
        pivot=Vector((0,0,0))
        if k.startswith('Ail'):pivot=Vector(((lo[0]+hi[0])/2,hi[1],(lo[2]+hi[2])/2))
        if k.startswith('Stab'):pivot=Vector((lo[0] if k[-1]=='R' else hi[0],(lo[1]+hi[1])/2,(lo[2]+hi[2])/2))
        if k=='Rudder':pivot=Vector((0,(lo[1]+hi[1])/2+.3,(lo[2]+hi[2])/2))
        bmesh.ops.translate(c,verts=c.verts[:],vec=-pivot)
        me=bpy.data.meshes.new(k);c.to_mesh(me);c.free()
        me.materials.append(mat)
        me.color_attributes.active_color_index=0;me.color_attributes.render_color_index=0
        o=bpy.data.objects.new(k,me);bpy.context.scene.collection.objects.link(o)
        o.location=pivot;objs[k]=o
        if ratio<1.:
            m=o.modifiers.new('LOD','DECIMATE');m.ratio=ratio if len(me.polygons)>60 else 1.
    for k,o in objs.items():
        parent=objs.get({'AilL':'WingL','AilR':'WingR','Rudder':'Fin'}.get(k)) or root
        o.parent=parent
        if parent is not root:o.location=o.location-parent.location
    bpy.context.view_layer.update()
    known=bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    modes=[e.identifier for e in bpy.ops.export_scene.gltf.get_rna_type().properties['export_vertex_color'].enum_items]
    opt={'export_vertex_color':'NAME' if 'NAME' in modes else 'ACTIVE','export_vertex_color_name':'Col','export_all_vertex_colors':False,'export_active_vertex_color_when_no_material':True}
    bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',export_yup=True,export_apply=True,export_image_format='JPEG',export_jpeg_quality=88,**{k:v for k,v in opt.items() if k in known})
    count=sum(len(o.data.polygons) for o in objs.values())
    for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
    return info,count
info,full=build(1.,out+'/'+kind+'.glb')
_,far=build(.4,out+'/'+kind+'_far.glb')
with open(out+'/'+kind+'.json','w') as f:
    # Godot axes: x right, y up, z back.
    json.dump({'faces':[full,far],'boxes':{k:[[round(v[0][0],2),round(v[0][2],2),round(-v[1][1],2)],[round(v[1][0],2),round(v[1][2],2),round(-v[0][1],2)]] for k,v in info.items()},'blender':bpy.app.version_string},f)
