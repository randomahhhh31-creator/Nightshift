# Turns downloaded aircraft into the game's layout, driven by roster.json: turned nose first, scaled,
# landing gear, pilots and stores removed, textures joined into one atlas, cut into Body, WingL, WingR,
# StabL, StabR, Fin, Engine and the moving AilL, AilR, Rudder and Prop. Same vertex colours as jets.py:
# R part number / 16, G paint tone, B glass.
# blender --background --factory-startup --python tools/roster.py -- <list|build> <name> <source folder> <output folder>
import bpy,bmesh,sys,json,math,re,os
from mathutils import Matrix,Vector,kdtree
import numpy as np
mode,name,src,out=sys.argv[sys.argv.index('--')+1:][:4]
log=open(out+'/'+name+'.txt','w',encoding='utf8',buffering=1)
def say(*a):print(*a,file=log)
try:
    C=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'roster.json'),encoding='utf8'))[name]
    PARTS={'Body':0,'WingL':1,'WingR':2,'StabL':3,'StabR':4,'Fin':5,'AilL':1,'AilR':2,'Rudder':5,'RudderR':5,'Engine':6,'Prop':6}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src+'/'+C['file']+'.glb')
    bpy.context.view_layer.update()
    # One bmesh with a material index per face and the object's name kept in a face layer.
    bm=bmesh.new();mats=[];names=[]
    fo=bm.faces.layers.int.new('obj');uvl=bm.loops.layers.uv.new('UVMap')
    drop=re.compile(C['drop']) if C.get('drop') else None
    for o in list(bpy.context.scene.objects):
        if o.type!='MESH':continue
        me=o.data;ms=[m for m in me.materials] or [None]
        label=o.name+'|'+(ms[0].name if ms[0] else '-')
        if drop and drop.search(label):continue
        t=bmesh.new();t.from_mesh(me);t.transform(o.matrix_world)
        if o.matrix_world.determinant()<0:bmesh.ops.reverse_faces(t,faces=t.faces[:])
        tu=t.loops.layers.uv.active;vm={v:bm.verts.new(v.co) for v in t.verts}
        for f in t.faces:
            try:n=bm.faces.new([vm[v] for v in f.verts])
            except ValueError:continue
            m=ms[min(f.material_index,len(ms)-1)]
            if m not in mats:mats.append(m)
            n.material_index=mats.index(m);n[fo]=len(names)
            for a,b in zip(f.loops,n.loops):b[uvl].uv=a[tu].uv if tu else (0,0)
        names.append(label);t.free()
    if C.get('region'):
        lo,hi=C['region'];bad=[f for f in bm.faces if not all(lo[i]<=f.calc_center_median()[i]<=hi[i] for i in range(3))]
        bmesh.ops.delete(bm,geom=bad,context='FACES')
    # Turn. "auto" finds the vertical plane the model mirrors in.
    yaw=C.get('yaw',0)
    if C.get('auto'):
        P=[];W=[]
        for f in bm.faces:P.append(f.calc_center_median());W.append(f.calc_area())
        W=np.array(W);A=np.array(P);c=(A*W[:,None]).sum(0)/W.sum()
        pick=np.random.default_rng(3).choice(len(A),min(2500,len(A)),replace=False,p=W/W.sum())
        Q=A[pick]-c
        kd=kdtree.KDTree(len(Q))
        for i,q in enumerate(Q):kd.insert((q[0],q[1],q[2]),i)
        kd.balance()
        def miss(deg):
            a=math.radians(deg);n=np.array([math.cos(a),math.sin(a),0]);M=Q[::4]-2*np.outer(Q[::4]@n,n)
            return sum(min(.6,kd.find(m)[2]) for m in M)
        best=min(range(0,180,2),key=miss);best=min([best+k*.1 for k in range(-20,21)],key=miss)
        yaw=-best+C.get('yaw',0);say('AUTO yaw',best,'miss',round(miss(best)/len(Q[::4]),3))
        bm.transform(Matrix.Translation(-Vector(c)))
    bm.transform(Matrix.Rotation(math.radians(yaw),4,'Z'))
    if C.get('pitch'):bm.transform(Matrix.Rotation(math.radians(C['pitch']),4,'X'))
    def box(vs):
        A=np.array([v.co[:] for v in vs]);return A.min(0),A.max(0)
    lo,hi=box(bm.verts)
    k=C['span']/(hi[0]-lo[0])
    bm.transform(Matrix.Scale(k,4)@Matrix.Translation((-(lo[0]+hi[0])/2,-(lo[1]+hi[1])/2,-(lo[2]+hi[2])/2)))
    # Loose islands, for dropping gear, pylons and small clutter by place.
    def islands():
        seen=set();r=[]
        for f in bm.faces:
            if f in seen:continue
            stack=[f];seen.add(f);g=[]
            while stack:
                x=stack.pop();g.append(x)
                for e in x.edges:
                    for y in e.link_faces:
                        if y not in seen:seen.add(y);stack.append(y)
            r.append(g)
        return r
    if C.get('weld',1):bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.002)
    if mode=='list':
        d={}
        for f in bm.faces:
            q=d.setdefault(f[fo],[0,[1e9]*3,[-1e9]*3]);q[0]+=1
            for v in f.verts:
                for i in range(3):q[1][i]=min(q[1][i],v.co[i]);q[2][i]=max(q[2][i],v.co[i])
        for i,q in sorted(d.items(),key=lambda x:-x[1][0]):say(' ',names[i][:44],q[0],[round(x,2) for x in q[1]],[round(x,2) for x in q[2]])
    gone=[]
    for g in islands():
        a,b=box({v for f in g for v in f.verts});small=C.get('small',.18)
        if max(b-a)<small:gone+=g;continue
        for z in C.get('cut_boxes',[]):
            if all(z[0][i]<=a[i] and b[i]<=z[1][i] for i in range(3)):gone+=g;break
    bmesh.ops.delete(bm,geom=gone,context='FACES')
    # Faces inside these boxes go as well, for gear that is welded to the airframe.
    for z in C.get('carve',[]):
        bmesh.ops.delete(bm,geom=[f for f in bm.faces if all(z[0][i]<=f.calc_center_median()[i]<=z[1][i] for i in range(3))],context='FACES')
    lo,hi=box([v for v in bm.verts if v.link_faces])
    say('SIZE',name,'faces',len(bm.faces),'lo',[round(float(x),2) for x in lo],'hi',[round(float(x),2) for x in hi])
    # Atlas
    SIZE=C.get('atlas',1024);use={}
    for f in bm.faces:
        q=use.setdefault(f.material_index,[0.,1e9,1e9,-1e9,-1e9]);q[0]+=f.calc_area()
        us=[l[uvl].uv for l in f.loops];sx=math.floor(min(u.x for u in us)+1e-4);sy=math.floor(min(u.y for u in us)+1e-4)
        if max(u.x for u in us)-min(u.x for u in us)>2 or max(u.y for u in us)-min(u.y for u in us)>2: # A rim that repeats the picture many times
            for l in f.loops:l[uvl].uv=(.5+sx,.5+sy)
        for l in f.loops:l[uvl].uv=(l[uvl].uv.x-sx,l[uvl].uv.y-sy)
        for l in f.loops:
            u=l[uvl].uv;q[1]=min(q[1],u.x);q[2]=min(q[2],u.y);q[3]=max(q[3],u.x);q[4]=max(q[4],u.y)
    def source(m):
        tint=(.55,.55,.55)
        if m and m.node_tree:
            for n in m.node_tree.nodes:
                if n.type=='BSDF_PRINCIPLED':
                    s=n.inputs['Base Color'];tint=tuple(s.default_value[:3])
                    todo=[l.from_node for l in s.links];seen=[]
                    while todo:
                        x=todo.pop();
                        if x in seen:continue
                        seen.append(x)
                        if x.type=='TEX_IMAGE' and x.image:return x.image,(1,1,1)
                        for i in x.inputs:todo+=[l.from_node for l in i.links]
                    e=n.inputs.get('Emission Color') or n.inputs.get('Emission')
                    if e and e.links and e.links[0].from_node.type=='TEX_IMAGE' and max(tint)<.02:return e.links[0].from_node.image,(1,1,1)
        return None,tint
    glass_re=re.compile(C.get('glass','glass|steclo|steklo|vidro|canopy'),re.I)
    tiles=[]
    for mi,q in use.items():
        m=mats[mi];img,tint=source(m)
        if C.get('tint'):
            for pat,col in C['tint'].items():
                if re.search(pat,m.name if m else '-'):img=None;tint=col
        area=q[0];g=bool(m and glass_re.search(m.name))
        want=8 if (img is None or g) else 0
        if img and max(q[3],q[4])>6:want=8;px=np.empty(img.size[0]*img.size[1]*4,np.float32);img.pixels.foreach_get(px);tint=tuple(px.reshape(-1,4)[:,:3].mean(0)**2.2) # Tiled fine pattern: its mean color
        tiles.append([area,mi,img,tint,want,q,g])
    total=sum(t[0] for t in tiles if not t[4]) or 1
    def pick(scale):
        r=[]
        for t in tiles:
            if t[4]:w=h=8
            else:
                img=t[2];q=t[5];du=min(1.,q[3]-q[1]) if q[3]<=1.001 else q[3];dv=min(1.,q[4]-q[2]) if q[4]<=1.001 else q[4]
                w=img.size[0]*du;h=img.size[1]*dv
                f=min(1.,scale*SIZE*math.sqrt(t[0]/total)/max(1,math.sqrt(w*h)));w=max(8,int(w*f));h=max(8,int(h*f))
            r.append((h,w,t))
        r.sort(key=lambda x:-x[0]);x=y=row=0;place=[]
        for h,w,t in r:
            if x+w+2>SIZE:x=0;y+=row+2;row=0
            if y+h+2>SIZE or w+2>SIZE:return None
            place.append((x+1,y+1,w,h,t));x+=w+2;row=max(row,h)
        return place
    s=1.3;place=None
    while not place:place=pick(s);s*=.95
    atlas=np.zeros((SIZE,SIZE,4),np.float32);atlas[...,:3]=.12;atlas[...,3]=1
    remap={}
    for x,y,w,h,t in place:
        img=t[2];q=t[5]
        if t[4]:
            col=(.05,.07,.08) if t[6] else t[3]
            col=tuple(max(0,c)**(1/2.2) for c in col)
            atlas[y-1:y+h+1,x-1:x+w+1,:3]=col;remap[t[1]]=(x,y,w,h,None,t[6]);continue
        iw,ih=img.size;A=np.empty(iw*ih*4,np.float32);img.pixels.foreach_get(A);A=A.reshape(ih,iw,4)
        u0,v0=(q[1],q[2]);u1,v1=q[3],q[4]
        if u1>1.001:u0=0.
        if v1>1.001:v0=0.
        # Area average, repeated where the model repeats its texture.
        n=max(1,int(math.ceil(max((u1-u0)*iw/w,(v1-v0)*ih/h))));n=min(n,6)
        ys=(v0+(np.arange((h+2)*n)+.5-n)/(h*n)*(v1-v0))*ih;xs=(u0+(np.arange((w+2)*n)+.5-n)/(w*n)*(u1-u0))*iw
        S=A[np.mod(ys.astype(int),ih)][:,np.mod(xs.astype(int),iw)][...,:3].reshape(h+2,n,w+2,n,3).mean((1,3))
        if img.colorspace_settings.name!='sRGB' and img.is_float:S=np.clip(S,0,1)**(1/2.2)
        atlas[y-1:y+h+1,x-1:x+w+1,:3]=S;remap[t[1]]=(x,y,w,h,(u0,v0,u1,v1),t[6])
    if C.get('gain'):atlas[...,:3]=np.clip(atlas[...,:3]*C['gain'],0,1)
    if C.get('atlas_paint'):
        for x0,y0,x1,y1,sx,sy in C['atlas_paint']: # Copy a clean patch over a marking
            atlas[y0:y1,x0:x1]=atlas[sy:sy+y1-y0,sx:sx+x1-x0]
    pic=bpy.data.images.new(name,SIZE,SIZE);pic.pixels.foreach_set(atlas.ravel());pic.update()
    pic.filepath_raw=out+'/'+name+'_atlas.png';pic.file_format='PNG';pic.save();pic.pack()
    for f in bm.faces:
        x,y,w,h,r,_=remap[f.material_index]
        for l in f.loops:
            u=l[uvl].uv
            l[uvl].uv=((x+w/2)/SIZE,(y+h/2)/SIZE) if r is None else ((x+(u.x-r[0])/max(1e-6,r[2]-r[0])*w)/SIZE,(y+(u.y-r[1])/max(1e-6,r[3]-r[1])*h)/SIZE)
    glass_mats={mi for mi,r in remap.items() if r[5]}
    # Parts
    def cut(co,no,where=None):
        g=[f for f in bm.faces if not where or where(f.calc_center_median())]
        geo=list({v for f in g for v in f.verts})+list({e for f in g for e in f.edges})+g
        bmesh.ops.bisect_plane(bm,geom=geo,plane_co=co,plane_no=no,dist=.0005)
    w=C['wing'];s=C['stab'];fin=C['fin'];e=C['engine'];ail=C.get('ail');rud=C.get('rudder');prop=C.get('prop')
    def inwing(c):return abs(c.x)>w['x'] and line(w['y0'],c)<c.y<w['y1'] and w.get('z0',-9)<c.z<w.get('z1',9)
    def line(v,c):return v if not isinstance(v,list) else v[0]+v[1]*abs(c.x) # A straight edge: y at the centre, slope outward
    def instab(c):return abs(c.x)>s['x'] and c.y<line(s['y1'],c) and c.y>s.get('y0',-99) and s.get('z0',-9)<c.z<s.get('z1',9)
    def infin(c):return c.z>fin['z'] and c.y<fin['y'] and abs(c.x)<fin.get('x',.5) and abs(c.x)>=fin.get('x0',0)
    for sg in (-1,1):
        cut((sg*w['x'],0,0),(1,0,0),lambda c:c.x*sg>0 and w.get('z0',-9)<c.z<w.get('z1',9))
        cut((sg*s['x'],0,0),(1,0,0),lambda c:c.x*sg>0 and c.y<line(s['y1'],c)+1)
        if ail:
            for x in ail['x']:cut((sg*x,0,0),(1,0,0),lambda c:c.x*sg>0 and inwing(c))
            cut((0,ail['y'][0],0),(-sg*ail['y'][1],1,0),lambda c:c.x*sg>0 and inwing(c))
    cut((0,0,fin['z']),(0,0,1),lambda c:c.y<fin['y']+.5 and abs(c.x)<fin.get('x',.5)+.2)
    cut((0,e['y'],0),(0,1,0),lambda c:abs(c.y-e['y'])<4 and not inwing(c) and not instab(c) and not infin(c))
    if rud:cut((0,rud['y'],fin['z']),(0,1,rud.get('slope',0)),infin)
    count={}
    fp=bm.faces.layers.int.new('part');keys=list(PARTS)
    force=[(re.compile(p),part) for p,part in C.get('objects',{}).items()]
    for f in bm.faces:
        c=f.calc_center_median();side='L' if c.x<0 else 'R'
        part='Prop' if prop and c.y>prop['y'] and math.hypot(c.x,c.z-prop['z'])<3 else 'Fin' if infin(c) else 'Stab' if instab(c) else 'Wing' if inwing(c) else 'Body'
        for r,q in force:
            if r.search(names[f[fo]]):part=q
        if part=='Wing' and abs(c.x)<w['x'] or part=='Stab' and abs(c.x)<s['x']:part='Body'
        if part=='Wing' and ail and ail['x'][0]<abs(c.x)<ail['x'][1] and c.y<ail['y'][0]+ail['y'][1]*abs(c.x):part='Ail'
        if part=='Fin' and rud and c.z>fin['z'] and (c.y-rud['y'])+rud.get('slope',0)*(c.z-fin['z'])<0:part='Rudder'
        if part=='Body' and ((c.y>e['y']) if e.get('front') else (c.y<e['y'])):part='Engine'
        if part in ('Wing','Stab','Ail'):part+=side
        if part=='Rudder' and fin.get('x0') and side=='R':part='RudderR'
        f[fp]=keys.index(part);count[part]=count.get(part,0)+1
    if prop and prop.get('blades'): # Plain blades where the source only has a blurred disc
        img=(2/SIZE,2/SIZE)
        n,r=prop['blades']
        for i in range(n):
            t=Matrix.Translation((0,prop['y']+.16,prop['z']))@Matrix.Rotation(i*math.tau/n,4,'Y')
            q=[bm.verts.new(t@Vector(v)) for v in ((-.07,-.05,.12),(.07,.05,.12),(.13,.07,r*.45),(-.13,-.07,r*.45),(.09,.02,r*.93),(-.09,-.02,r*.93),(0,0,r))]
            for k in ((0,1,2,3),(3,2,4,5),(5,4,6),(3,2,1,0),(5,4,2,3),(6,4,5)):
                try:f=bm.faces.new([q[j] for j in k])
                except ValueError:
                    g=[bm.verts.new(q[j].co) for j in k];f=bm.faces.new(g)
                f[fp]=keys.index('Prop')
                for l in f.loops:l[uvl].uv=img
    if C.get('shift'):
        bm.transform(Matrix.Translation(C['shift']))
        if prop:prop['z']+=C['shift'][2]
    say('PARTS',count)
    mat=bpy.data.materials.new(name);mat.use_nodes=True
    tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=pic
    mat.node_tree.links.new(tex.outputs['Color'],next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED').inputs['Base Color'])
    for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
    def build(target,path):
        root=bpy.data.objects.new(name,None);bpy.context.scene.collection.objects.link(root)
        objs={};info={};whole=len(bm.faces);share=min(1.,target/max(1,sum(len(f.verts)-2 for f in bm.faces)))
        for key in keys:
            fs=[f for f in bm.faces if keys[f[fp]]==key]
            if not fs:continue
            c=bmesh.new();cu=c.loops.layers.uv.new('UVMap');cc=c.loops.layers.color.new('Col');vm={}
            for f in fs:
                try:n=c.faces.new([vm.get(v) or vm.setdefault(v,c.verts.new(v.co)) for v in f.verts])
                except ValueError:continue
                n.smooth=False;g=1. if f.material_index in glass_mats else 0.
                for a,b in zip(f.loops,n.loops):b[cu].uv=a[uvl].uv;b[cc]=(PARTS[key]/16.,1.,g,1.)
            lo,hi=box(c.verts);info[key]=[[float(x) for x in lo],[float(x) for x in hi]]
            pivot=Vector((0,0,0))
            if key.startswith('Ail'):pivot=Vector(((lo[0]+hi[0])/2,hi[1],(lo[2]+hi[2])/2))
            if key.startswith('Stab'):pivot=Vector((lo[0] if key[-1]=='R' else hi[0],(lo[1]+hi[1])/2,(lo[2]+hi[2])/2))
            if key.startswith('Rudder'):pivot=Vector(((lo[0]+hi[0])/2,hi[1]-(hi[1]-lo[1])*rud.get('axis',.15),(lo[2]+hi[2])/2))
            if key=='Prop':pivot=Vector((0,(lo[1]+hi[1])/2,prop.get('z',0)))
            bmesh.ops.translate(c,verts=c.verts[:],vec=-pivot)
            me=bpy.data.meshes.new(key);c.to_mesh(me);c.free();me.materials.append(mat)
            me.color_attributes.active_color_index=0;me.color_attributes.render_color_index=0
            o=bpy.data.objects.new(key,me);bpy.context.scene.collection.objects.link(o);o.location=pivot;objs[key]=o
            if share<1. and len(me.polygons)>40:
                m=o.modifiers.new('LOD','DECIMATE');m.ratio=share
        for key,o in objs.items():
            parent=objs.get({'AilL':'WingL','AilR':'WingR','Rudder':'Fin','RudderR':'Fin'}.get(key)) or root
            o.parent=parent
            if parent is not root:o.location=o.location-parent.location
        bpy.context.view_layer.update()
        rna=bpy.ops.export_scene.gltf.get_rna_type().properties
        modes=[x.identifier for x in rna['export_vertex_color'].enum_items]
        opt={'export_vertex_color':'NAME' if 'NAME' in modes else 'ACTIVE','export_vertex_color_name':'Col','export_all_vertex_colors':False,'export_active_vertex_color_when_no_material':True}
        bpy.ops.export_scene.gltf(filepath=path,export_format='GLB',export_yup=True,export_apply=True,export_image_format='JPEG',export_jpeg_quality=86,export_materials='EXPORT',**{k:v for k,v in opt.items() if k in rna.keys()})
        deps=bpy.context.evaluated_depsgraph_get();n=0
        for o in objs.values():
            x=o.evaluated_get(deps).to_mesh();x.calc_loop_triangles();n+=len(x.loop_triangles)
        for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
        return info,n
    if mode=='build':
        info,a=build(C.get('faces',6500),out+'/'+name+'.glb')
        _,b=build(C.get('far',1300),out+'/'+name+'_far.glb')
        godot={k:[[round(v[0][0],2),round(v[0][2],2),round(-v[1][1],2)],[round(v[1][0],2),round(v[1][2],2),round(-v[0][1],2)]] for k,v in info.items()}
        json.dump({'triangles':[a,b],'boxes':godot},open(out+'/'+name+'.json','w'))
        say('BUILT',a,b);[say('  ',k,v) for k,v in godot.items()]
    # Reference pictures with a one metre grid.
    if mode=='list' or C.get('preview',1):
        objs=[]
        if mode=='build':bpy.ops.import_scene.gltf(filepath=out+'/'+name+'.glb')
        else:
            me=bpy.data.meshes.new('all');
            for f in bm.faces:f.material_index=0
            bm.to_mesh(me);me.materials.append(mat);o=bpy.data.objects.new('all',me);bpy.context.scene.collection.objects.link(o)
        sc=bpy.context.scene;cam=bpy.data.cameras.new('c');co=bpy.data.objects.new('c',cam);sc.collection.objects.link(co);sc.camera=co;cam.type='ORTHO'
        L=max(hi[1]-lo[1],hi[0]-lo[0])+1.;cam.ortho_scale=L;cam.clip_end=200
        sc.render.engine='BLENDER_WORKBENCH';sh=sc.display.shading;sh.light='FLAT' if mode=='list' else 'STUDIO';sh.color_type='TEXTURE';sh.show_object_outline=True
        sc.view_settings.view_transform='Standard'
        sc.render.resolution_x=sc.render.resolution_y=900
        for v,d,up in (('top',(0,0,1),0),('bot',(0,0,-1),0),('side',(-1,0,0),0),('per',(-.8,.9,.6),0)):
            d=Vector(d).normalized();co.location=d*60+Vector((0,(lo[1]+hi[1])/2,(lo[2]+hi[2])/2));q=d.to_track_quat('Z','Y');co.rotation_euler=q.to_euler()
            sc.render.filepath=f'{out}/{name}_{v}.png';bpy.ops.render.render(write_still=True)
        json.dump({'L':L,'cy':float((lo[1]+hi[1])/2),'cz':float((lo[2]+hi[2])/2)},open(f'{out}/{name}_view.json','w'))
except Exception:
    import traceback;say(traceback.format_exc())
say('ALLDONE');log.close()
