extends SceneTree
# Builds the static world pieces offline: godot --headless --path air --script tools/build_base.gd
# Output: assets/world/*.res. Sources: generated shapes plus CC0 kits in tools/kit (see
# ASSET_MANIFEST.md). Vertex color holds the tint, alpha holds the surface layer / 16.
const KIT="res://tools/kit/"
const LAYERS=["asphalt_02","concrete_floor_worn_001","corrugated_iron_02","rusty_metal_02","metal_plate","factory_wall"]
enum {ASPHALT,CONCRETE,TIN,RUST,PLATE,WALL,PLAIN,GLOW}
var verts=PackedVector3Array()
var norms=PackedVector3Array()
var cols=PackedColorArray()
var idx=PackedInt32Array()
var solids=[] # [position, size, yaw]
var lamps=[] # [position, color, radius, blink]
var rng=RandomNumberGenerator.new()
var kits={}
func tint(c,layer): return Color(c.r,c.g,c.b,(layer+.5)/16.)
func quad(a,b,c,d,layer,col,up=null):
	var n=(b-a).cross(d-a).normalized()*-1.
	if up!=null: n=up
	var s=verts.size()
	verts.append_array([a,b,c,d])
	for i in 4:
		norms.append(n)
		cols.append(tint(col,layer))
	idx.append_array([s,s+1,s+2,s,s+2,s+3])
func flat(x0,z0,x1,z1,y,layer,col): quad(Vector3(x0,y,z0),Vector3(x1,y,z0),Vector3(x1,y,z1),Vector3(x0,y,z1),layer,col,Vector3.UP)
func box(at,size,layer,col,basis=Basis.IDENTITY,solid=false,bottom=false):
	var h=size*.5
	var p=[]
	for i in 8: p.append(at+basis*Vector3(h.x if i&1 else -h.x,h.y if i&2 else -h.y,h.z if i&4 else -h.z))
	for f in [[2,3,7,6],[4,5,1,0],[1,5,7,3],[4,0,2,6],[0,1,3,2],[5,4,6,7]]:
		if f==[4,5,1,0] and not bottom: continue
		quad(p[f[0]],p[f[1]],p[f[2]],p[f[3]],layer,col)
	if solid: solids.append([at,size,basis.get_euler().y])
# Outward normals whatever the winding: checked against the center.
func ring(at,r1,r2,y1,y2,n,layer,col,inside=false):
	for i in n:
		var a=TAU*i/n
		var b=TAU*(i+1)/n
		var d1=Vector3(cos(a),0,sin(a))
		var d2=Vector3(cos(b),0,sin(b))
		var s=verts.size()
		verts.append_array([at+d1*r1+Vector3.UP*y1,at+d2*r1+Vector3.UP*y1,at+d2*r2+Vector3.UP*y2,at+d1*r2+Vector3.UP*y2])
		var lean=(r1-r2)/maxf(.01,y2-y1)
		for d in [d1,d2,d2,d1]:
			norms.append((d+Vector3.UP*lean).normalized()*(-1. if inside else 1.))
			cols.append(tint(col,layer))
		idx.append_array([s,s+2,s+1,s,s+3,s+2] if not inside else [s,s+1,s+2,s,s+2,s+3])
func disc(at,r,n,layer,col):
	var s=verts.size()
	verts.append(at)
	norms.append(Vector3.UP)
	cols.append(tint(col,layer))
	for i in n+1:
		verts.append(at+Vector3(cos(TAU*i/n),0,sin(TAU*i/n))*r)
		norms.append(Vector3.UP)
		cols.append(tint(col,layer))
	for i in n: idx.append_array([s,s+i+1,s+i+2])
func tank(at,r,h,layer,col,n=16,solid=true):
	ring(at,r,r,0.,h,n,layer,col)
	ring(at,r,r*.35,h,h+r*.22,n,layer,col*Color(.9,.9,.9))
	disc(at+Vector3.UP*(h+r*.22),r*.35,n,layer,col)
	if solid: solids.append([at+Vector3.UP*h*.5,Vector3(r*1.7,h,r*1.7),0.])
func beam(a,b,w,layer,col):
	var d=(b-a).normalized()
	var up=Vector3.UP if absf(d.y)<.95 else Vector3.RIGHT
	var bs=Basis.looking_at(d,up)
	box((a+b)*.5,Vector3(w,w,a.distance_to(b)),layer,col,bs,false,true)
func mast(at,h,w,layer,col,steps=6):
	for i in 4:
		var c=Vector3(w if i&1 else -w,0,w if i&2 else -w)
		beam(at+c,at+c*.35+Vector3.UP*h,w*.16+.06,layer,col)
	for s in steps:
		var y=h*(s+.5)/steps
		var k=lerpf(1.,.35,(s+.5)/steps)*w
		var sign=1. if s%2 else -1.
		beam(at+Vector3(-k*sign,y-h*.4/steps,-k),at+Vector3(k*sign,y+h*.4/steps,-k),.12+w*.04,layer,col)
		beam(at+Vector3(k*sign,y-h*.4/steps,k),at+Vector3(-k*sign,y+h*.4/steps,k),.12+w*.04,layer,col)
		beam(at+Vector3(-k,y-h*.4/steps,k*sign),at+Vector3(-k,y+h*.4/steps,-k*sign),.12+w*.04,layer,col)
		beam(at+Vector3(k,y-h*.4/steps,-k*sign),at+Vector3(k,y+h*.4/steps,k*sign),.12+w*.04,layer,col)
# Kit pieces: colors come from the piece's own texture, surface from a layer here.
func load_kit(name):
	if kits.has(name): return kits[name]
	var doc=GLTFDocument.new()
	var state=GLTFState.new()
	var err=doc.append_from_file(ProjectSettings.globalize_path(KIT+name+".glb"),state)
	assert(err==OK,name)
	var node=doc.generate_scene(state)
	var parts=[]
	var bounds=AABB()
	for m in node.find_children("*","MeshInstance3D"):
		var pose=Transform3D.IDENTITY
		var up=m
		while up and up!=node:
			pose=up.transform*pose
			up=up.get_parent()
		for s in m.mesh.get_surface_count():
			var a=m.mesh.surface_get_arrays(s)
			var mat=m.mesh.surface_get_material(s)
			var img=mat.albedo_texture.get_image() if mat is BaseMaterial3D and mat.albedo_texture else null
			if img:
				img.decompress()
				img.convert(Image.FORMAT_RGB8)
			var c=PackedColorArray()
			for i in a[0].size():
				var uv=a[4][i] if a[4] else Vector2.ZERO
				var pixel=Color.WHITE
				if img: pixel=img.get_pixel(clampi(int(fposmod(uv.x,1.)*img.get_width()),0,img.get_width()-1),clampi(int(fposmod(uv.y,1.)*img.get_height()),0,img.get_height()-1))
				c.append(pixel)
				a[0][i]=pose*a[0][i]
				a[1][i]=(pose.basis*a[1][i]).normalized()
			parts.append([a[0],a[1],c,a[12]])
			for v in a[0]: bounds=bounds.expand(v) if bounds.size!=Vector3.ZERO else AABB(v,Vector3.ONE*.001)
	kits[name]=[parts,bounds]
	node.free()
	return kits[name]
func kit(name,at,yaw,size,layer,wash,mute=.75,solid=true):
	var k=load_kit(name)
	var bs=Basis(Vector3.UP,yaw)
	var low=Vector3.UP*k[1].position.y*size
	for p in k[0]:
		var s=verts.size()
		for i in p[0].size():
			verts.append(at+bs*(p[0][i]*size-low))
			norms.append(bs*p[1][i])
			var c=p[2][i]
			var l=c.get_luminance()
			c=c.lerp(Color(l,l,l),mute)
			cols.append(tint(Color(c.r*wash.r,c.g*wash.g,c.b*wash.b),layer))
		for i in p[3]: idx.append(s+i)
	if solid: solids.append([at+bs*((k[1].get_center()*size)-low),k[1].size*size,yaw])
func light(at,col,r=1.2,blink=0.): lamps.append([at,col,r,blink])
func pole(at,h,head,col,yaw=0.):
	beam(at,at+Vector3.UP*h,.35,PLATE,Color(.34,.34,.32))
	var bs=Basis(Vector3.UP,yaw)
	box(at+Vector3.UP*h,Vector3(head,.5,.9),PLATE,Color(.25,.25,.24),bs,false,true)
	for i in 3:
		var p=at+Vector3.UP*(h-.3)+bs*Vector3((i-1)*head*.33,0,0)
		box(p,Vector3(head*.24,.16,.6),GLOW,col,bs,false,true)
	light(at+Vector3.UP*(h-.4),col*.8,2.6)
func save(name):
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_NORMAL]=norms
	arr[Mesh.ARRAY_COLOR]=cols
	arr[Mesh.ARRAY_INDEX]=idx
	var m=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	print(name," vertices ",verts.size()," triangles ",idx.size()/3," solids ",solids.size()," lamps ",lamps.size())
	m.set_meta("solids",solids.duplicate())
	m.set_meta("lamps",lamps.duplicate())
	ResourceSaver.save(m,"res://assets/world/"+name+".res",ResourceSaver.FLAG_COMPRESS)
	verts=PackedVector3Array()
	norms=PackedVector3Array()
	cols=PackedColorArray()
	idx=PackedInt32Array()
	solids=[]
	lamps=[]
func surfaces():
	var list=[]
	for name in LAYERS:
		var img=Image.load_from_file(ProjectSettings.globalize_path(KIT+"surfaces/"+name+".jpg"))
		img.resize(256,256,Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		# Same average brightness everywhere, so tints mean what they say.
		var sum=0.
		for y in range(0,256,8):
			for x in range(0,256,8): sum+=img.get_pixel(x,y).get_luminance()/1024.
		var gain=.46/sum
		for y in 256:
			for x in 256:
				var c=img.get_pixel(x,y)
				var l=c.get_luminance()
				c=c.lerp(Color(l,l,l),.55)*gain
				img.set_pixel(x,y,Color(minf(1.,(c.r-.46)*1.25+.46),minf(1.,(c.g-.46)*1.25+.46),minf(1.,(c.b-.46)*1.25+.46)).clamp())
		img.generate_mipmaps()
		list.append(img)
	var strip=Image.create_empty(256,256*list.size(),false,Image.FORMAT_RGB8)
	for i in list.size(): strip.blit_rect(list[i],Rect2i(0,0,256,256),Vector2i(0,256*i))
	strip.save_jpg(ProjectSettings.globalize_path("res://assets/world/surfaces.jpg"),.92)
const GREY=Color(.42,.42,.40)
const PALE=Color(.62,.61,.57)
const DARK=Color(.20,.205,.20)
const PAINT=Color(.82,.80,.72)
const YELLOW=Color(.78,.58,.16)
const AMBER=Color(1.,.66,.28)
const COLD=Color(.72,.88,1.)
const RED=Color(1.,.13,.08)
const GREEN=Color(.25,1.,.45)
const DIGITS={"1":["010","110","010","010","111"],"8":["111","101","111","101","111"],"3":["111","001","011","001","111"],"6":["111","100","111","101","111"]}
func number(text,x,z,flip,y):
	var step=2.1
	for n in text.length():
		var rows=DIGITS[text[n]]
		for r in 5:
			for c in 3:
				if rows[r][c]=="0": continue
				var px=(n*4+c-(text.length()*4-1)*.5)*step
				var pz=(r-2.)*step*2.
				if flip:
					px=-px-step
					pz=-pz-step*2.
				flat(x+px,z+pz,x+px+step,z+pz+step*2.,y,PLAIN,PAINT)
func airbase():
	# Runway: worn slabs, darker where tyres land.
	for k in 92:
		var z=-1385.+k*30.11
		for i in 4:
			var shade=rng.randf_range(.24,.31)
			var rubber=maxf(exp(-pow((absf(z)-1010.)/170.,2.)),.0)*(1. if i in [1,2] else .3)
			shade*=1.-.45*rubber
			flat(-31.+i*15.5,z,-31.+(i+1)*15.5,z+30.11,.08,ASPHALT,Color(shade*1.02,shade,shade*.97))
	for side in [-1.,1.]:
		flat(minf(side*31.,side*37.),-1385,maxf(side*31.,side*37.),1385,.07,CONCRETE,Color(.33,.32,.29))
		flat(minf(side*28.4,side*29.3),-1370,maxf(side*28.4,side*29.3),1370,.11,PLAIN,PAINT*.85)
		for i in 6: flat(-24.+i*8.+1.5,side*1345.-15.,-24.+i*8.+6.,side*1345.+15.,.11,PLAIN,PAINT*.9)
		for i in 2:
			for z in [1010.,890.]:
				var x=-13. if i==0 else 6.
				flat(x,side*z-22.,x+7.,side*z+22.,.11,PLAIN,PAINT*.7)
	for i in range(-20,21): flat(-.55,i*60.-15.,.55,i*60.+15.,.11,PLAIN,PAINT*.85)
	number("36",0,1300,false,.11)
	number("18",0,-1300,true,.11)
	for i in range(-23,24):
		for side in [-1.,1.]:
			box(Vector3(side*33.5,.35,i*60.),Vector3(.4,.5,.4),GLOW,Color(.9,.86,.7))
			light(Vector3(side*33.5,.6,i*60.),Color(1.,.9,.66),.8)
	for i in 13:
		light(Vector3(-27.+i*4.5,.5,1388),GREEN,1.)
		light(Vector3(-27.+i*4.5,.5,-1388),RED,1.)
		for k in 5: light(Vector3(-6.+(i%4)*4.,1.2+k*.5,1420.+k*45.),Color(1.,.95,.85),1.) if i<4 else null
	for i in 4: light(Vector3(-46.+i*4.,1.,1060.),RED if i<2 else Color(1,1,.95),1.3)
	# Taxiway and its links
	for k in 84:
		var z=-1260.+k*30.
		var s=rng.randf_range(.27,.33)
		flat(-142,z,-118,z+30,.07,ASPHALT,Color(s,s*.99,s*.96))
	flat(-130.3,-1255,-129.7,1255,.10,PLAIN,YELLOW)
	for z in [-1235.,-430.,430.,1235.]:
		flat(-118,z-12,-31,z+12,.065,ASPHALT,Color(.29,.29,.28))
		flat(-130,z-.3,-31,z+.3,.10,PLAIN,YELLOW)
		for i in 4: flat(-46.-i*1.2,z-11,-45.4-i*1.2,z+11,.10,PLAIN,YELLOW)
	for i in 42: light(Vector3(-143.5 if i%2 else -116.5,.5,-1240.+i*60.),Color(.2,.45,1.),.7)
	# Apron: concrete slabs, stained
	for i in 14:
		for k in 62:
			var s=rng.randf_range(.36,.47)*(.82 if rng.randf()<.12 else 1.)
			var x=-142.-i*15.
			var z=-465.+k*15.
			flat(x-15.,z,x-.12,z+14.88,.06,CONCRETE,Color(s,s*.985,s*.94))
	flat(-352,-465,-142,465,.03,PLAIN,Color(.13,.13,.12))
	# Hardened shelters
	for i in 6:
		shelter(Vector3(-385,0,-400.+i*78.),i)
		flat(-352,-400.3+i*78.,-130,-399.7+i*78.,.10,PLAIN,YELLOW*.8)
	for at in [Vector3(-392,0,160),Vector3(-392,0,300)]: hangar(at)
	tower(Vector3(-262,0,535))
	# Barracks and workshops
	kit("building-l",Vector3(-440,0,430),0.,22.,WALL,Color(.62,.60,.55))
	kit("building-c",Vector3(-440,0,560),PI*.5,20.,WALL,Color(.55,.56,.52))
	kit("building-g",Vector3(-350,0,640),PI,20.,TIN,Color(.55,.55,.52))
	kit("building-p",Vector3(-450,0,680),0.,20.,WALL,Color(.58,.55,.50))
	# Fuel farm behind a wall
	for i in 6:
		var at=Vector3(-330.-(i%3)*34.,0,-590.-floorf(i/3.)*36.)
		tank(at,13.,12.+(i%2)*3.,PLATE,[PALE,Color(.52,.47,.38)][i%2],18)
		box(at+Vector3(13.4,6.,0),Vector3(1.,12.,2.2),RUST,Color(.5,.42,.34))
	for i in 4: beam(Vector3(-300,1.6,-560.-i*28.),Vector3(-420,1.6,-560.-i*28.),.8,RUST,Color(.5,.4,.3))
	for s in [[Vector3(-364,1.2,-540),Vector3(130,2.4,1)],[Vector3(-364,1.2,-665),Vector3(130,2.4,1)],[Vector3(-429,1.2,-602),Vector3(1,2.4,124)]]: box(s[0],s[1],CONCRETE,GREY,Basis.IDENTITY,true)
	kit("water-tower",Vector3(-470,0,-470),0.,26.,RUST,Color(.62,.52,.44))
	light(Vector3(-470,34,-470),RED,2.,1.)
	# Yard clutter
	for i in 16:
		kit("shipping-container-a",Vector3(-430.-(i%4)*13.,(i/8)*6.2,-250.+(i%8)*8.),PI*.5*(0 if i%5 else 1),9.,TIN,[Color(.5,.3,.2),Color(.3,.36,.36),Color(.45,.42,.3),Color(.26,.3,.24)][i%4],.5)
	for i in 5: truck(Vector3(-300.,.05,350.+i*13.),PI*.5,Color(.25,.27,.18),true)
	for i in 3: truck(Vector3(-200.+i*4.,.05,-440.+i*24.),.4*i,Color(.45,.40,.28),false)
	for i in 26: kit("detail-barrier-strong-type-a",Vector3(-349.,.05,-440.+i*36.),PI*.5,4.4,CONCRETE,Color(.8,.78,.7),.6,false)
	for i in 6: kit("scaffolding-structure",Vector3(-350.,0,205.+i*4.4),0.,4.4,RUST,Color(.7,.6,.5),.6,false)
	for i in 9: pole(Vector3(-346.,0,-440.+i*110.),24.,7.,AMBER if i%3 else COLD,PI*.5)
	for i in 5: pole(Vector3(-151.,0,-420.+i*210.),18.,5.,AMBER,PI*.5)
	# Perimeter: panels and watch posts
	for i in 60:
		box(Vector3(-520,1.6,-900.+i*30.),Vector3(.6,3.2,28.4),CONCRETE,Color(.36,.35,.32)*rng.randf_range(.85,1.1))
		if i%12==6:
			mast(Vector3(-514,0,-900.+i*30.),11.,2.4,RUST,Color(.45,.38,.32),3)
			box(Vector3(-514,12.4,-900.+i*30.),Vector3(4.4,3.,4.4),TIN,Color(.33,.34,.3),Basis.IDENTITY,true,true)
			light(Vector3(-514,13.,-900.+i*30.),AMBER,1.6)
	mast(Vector3(-480,0,820),74.,5.,RUST,Color(.62,.24,.17),12)
	for y in [38.,75.]: light(Vector3(-480,y,820),RED,2.6,1.)
	save("airbase")
func shelter(at,i):
	var n=10
	var r=15.5
	var length=44.
	var shade=Color(.40,.41,.36)*(1.+.12*sin(i*2.))
	for pass_i in 2:
		var rr=r+(1.6 if pass_i==0 else 0.)
		for k in n:
			var a=PI*k/n
			var b=PI*(k+1)/n
			var p=func(t,x): return at+Vector3(x,sin(t)*rr*.86,cos(t)*rr)
			var mid=(a+b)*.5
			var out=Vector3(0,sin(mid),cos(mid))
			if pass_i==0: quad(p.call(a,-length*.5),p.call(b,-length*.5),p.call(b,length*.5),p.call(a,length*.5),CONCRETE,shade,out)
			else: quad(p.call(a,length*.5),p.call(b,length*.5),p.call(b,-length*.5),p.call(a,-length*.5),TIN,Color(.34,.34,.31),-out)
			if pass_i==0:
				var q=func(t,rad): return at+Vector3(length*.5,sin(t)*rad*.86,cos(t)*rad)
				quad(q.call(a,r),q.call(a,rr),q.call(b,rr),q.call(b,r),CONCRETE,Color(.5,.49,.44),Vector3.RIGHT)
	# Back wall, floor stripe and lights
	box(at+Vector3(-length*.5+.6,6.4,0),Vector3(1.2,12.8,r*1.9),CONCRETE,Color(.30,.30,.28))
	flat(at.x-length*.5,at.z-r,at.x+length*.5,at.z+r,.05,CONCRETE,Color(.34,.33,.31))
	for k in 4:
		for side in [-1.,1.]: box(at+Vector3(-16.+k*10.,10.4,side*7.),Vector3(5.,.25,.5),GLOW,AMBER if i%2 else COLD,Basis.IDENTITY,false,true)
	light(at+Vector3(length*.5+.4,14.2,0),RED,1.2,.5)
	light(at+Vector3(4,9.,0),AMBER*.7 if i%2 else COLD*.6,4.)
	for side in [-1.,1.]:
		box(at+Vector3(length*.5+7.,2.,side*(r+1.)),Vector3(14.,4.,1.4),CONCRETE,Color(.38,.37,.34),Basis.IDENTITY,true)
		solids.append([at+Vector3(0,5.,side*(r+.6)),Vector3(length,10.,3.),0.])
	solids.append([at+Vector3(0,13.6,0),Vector3(length,2.,18.),0.])
	solids.append([at+Vector3(-length*.5,6.,0),Vector3(1.5,12.,r*2.),0.])
	# Fighters parked in two of them are drawn by the game, not here.
func hangar(at):
	var w=62.
	var d=74.
	var h=17.
	var skin=Color(.36,.38,.36)
	for side in [-1.,1.]:
		box(at+Vector3(0,h*.5,side*d*.5),Vector3(w,h,1.2),TIN,skin,Basis.IDENTITY,true)
		# Roof slopes
		quad(at+Vector3(-w*.5,h,side*d*.5),at+Vector3(w*.5,h,side*d*.5),at+Vector3(w*.5,h+9.,0),at+Vector3(-w*.5,h+9.,0),TIN,Color(.30,.27,.24),Vector3(0,.95,side*.3))
		quad(at+Vector3(-w*.5,h-.4,side*d*.5),at+Vector3(w*.5,h-.4,side*d*.5),at+Vector3(w*.5,h+8.6,0),at+Vector3(-w*.5,h+8.6,0),TIN,Color(.22,.22,.21),Vector3(0,-.95,-side*.3))
		for x in [-w*.5,w*.5]:
			quad(at+Vector3(x,h-.4,side*d*.5),at+Vector3(x,h-.4,0),at+Vector3(x,h+8.9,0),at+Vector3(x,h-.3,side*d*.5),TIN,skin*.85,Vector3(signf(x),0,0))
		# Sliding doors stand half open
		for k in 3: box(at+Vector3(w*.5+.5+k*.7,h*.47,side*(d*.5-6.-k*1.5)),Vector3(.5,h*.94,11.),TIN,Color(.42,.30,.18) if k==1 else skin*1.1,Basis.IDENTITY,k==0)
	box(at+Vector3(-w*.5,h*.5,0),Vector3(1.2,h,d),TIN,skin,Basis.IDENTITY,true)
	solids.append([at+Vector3(0,h+4.5,0),Vector3(w,5.,d*.7),0.])
	flat(at.x-w*.5,at.z-d*.5,at.x+w*.5+8.,at.z+d*.5,.05,CONCRETE,Color(.38,.37,.34))
	for k in 6:
		var x=-w*.5+6.+k*10.
		beam(at+Vector3(x,h-.6,-d*.5),at+Vector3(x,h-.6,d*.5),.5,RUST,Color(.42,.33,.27))
		for side in [-1.,1.]:
			beam(at+Vector3(x,h-.6,side*d*.5),at+Vector3(x,h+8.4,0),.4,RUST,Color(.42,.33,.27))
			box(at+Vector3(x,h-1.2,side*18.),Vector3(.7,.3,7.),GLOW,Color(1.,.86,.6),Basis.IDENTITY,false,true)
	box(at+Vector3(w*.5+.8,h+2.6,0),Vector3(.6,2.4,20.),PLAIN,Color(.09,.09,.09),Basis.IDENTITY,false,true)
	for k in 7: if k!=3: box(at+Vector3(w*.5+1.2,h+2.6,-8.4+k*2.8),Vector3(.2,1.3,1.5),GLOW,AMBER,Basis.IDENTITY,false,true)
	light(at+Vector3(w*.5-14.,9.,0),AMBER*.8,9.)
	for i in 4: kit("pallet",at+Vector3(-20.+i*7.,.05,24.),i*.7,3.,RUST,Color(.7,.62,.5),.4,false)
func tower(at):
	box(at+Vector3(0,4.5,0),Vector3(34,9,24),CONCRETE,Color(.50,.49,.45),Basis.IDENTITY,true)
	box(at+Vector3(0,9.3,0),Vector3(35,.8,25),CONCRETE,GREY)
	box(at+Vector3(6,20,0),Vector3(9,26,9),CONCRETE,Color(.56,.55,.50),Basis.IDENTITY,true)
	for i in 5: box(at+Vector3(10.6,12.+i*4.,0),Vector3(.3,1.2,3.),GLOW,AMBER*.7)
	for i in 7: box(at+Vector3(-12.+i*4.,5.4,12.1),Vector3(2.4,1.8,.3),GLOW,AMBER*(.55 if i%3 else .1))
	box(at+Vector3(6,33.6,0),Vector3(15,1.4,15),CONCRETE,GREY,Basis.IDENTITY,true,true)
	ring(at+Vector3(6,34.3,0),6.4,7.6,0.,4.2,8,GLOW,Color(.16,.42,.34))
	for i in 8:
		var a=TAU*i/8.
		beam(at+Vector3(6.+cos(a)*6.5,34.3,sin(a)*6.5),at+Vector3(6.+cos(a)*7.7,38.5,sin(a)*7.7),.35,PLATE,DARK)
	ring(at+Vector3(6,38.5,0),8.2,8.2,0.,.9,8,PLATE,Color(.3,.31,.3))
	disc(at+Vector3(6,39.4,0),8.2,8,PLATE,Color(.36,.36,.34))
	mast(at+Vector3(6,39.4,0),14.,1.,RUST,Color(.62,.24,.17),5)
	light(at+Vector3(6,54,0),RED,2.4,1.)
	light(at+Vector3(6,36.5,0),Color(.3,.8,.62),5.)
	# Radar head stand. The turning dish is a separate mesh.
	mast(Vector3(-430,0,300)+Vector3(-60,0,60),16.,4.,PLATE,GREY,4)
func dish():
	for i in 12:
		for k in 5:
			var x0=(i-6)*1.5
			var y0=k*1.3
			var f=func(x,y): return Vector3(x,y,.035*x*x+.05*pow(y-3.2,2.))
			quad(f.call(x0,y0),f.call(x0+1.4,y0),f.call(x0+1.4,y0+1.2),f.call(x0,y0+1.2),RUST,Color(.55,.5,.44),Vector3.FORWARD)
			quad(f.call(x0,y0)+Vector3.BACK*.1,f.call(x0+1.4,y0)+Vector3.BACK*.1,f.call(x0+1.4,y0+1.2)+Vector3.BACK*.1,f.call(x0,y0+1.2)+Vector3.BACK*.1,RUST,Color(.38,.35,.31),Vector3.BACK)
	beam(Vector3(0,-1.5,.5),Vector3(0,5.5,.8),.8,PLATE,DARK)
	beam(Vector3(0,.2,.4),Vector3(0,2.6,-6.),.35,PLATE,DARK)
	box(Vector3(0,2.8,-6.),Vector3(1.4,1.,1.),PLATE,YELLOW,Basis.IDENTITY,false,true)
	save("dish")
func plant():
	# Cooling towers
	for at in [Vector3(-170,0,-120),Vector3(-60,0,-190)]:
		var last=54.
		for i in 9:
			var t=(i+1)/9.
			var r=34.+20.*pow(1.-t/.78,2.)
			ring(at,last,r,i*14.,(i+1)*14.,20,CONCRETE,Color(.52,.50,.46)*(1.-.18*t))
			ring(at,last-2.,r-2.,i*14.,(i+1)*14.,20,CONCRETE,Color(.2,.2,.19),true)
			last=r
		ring(at,last,last-2.,126.,126.4,20,CONCRETE,Color(.6,.32,.26))
		solids.append([at+Vector3.UP*63.,Vector3(74,126,74),0.])
		solids.append([at+Vector3.UP*63.,Vector3(74,126,74),PI*.25])
		for i in 4: light(at+Vector3(cos(i*PI*.5)*37.,126,sin(i*PI*.5)*37.),RED,3.,1.)
	# Stacks with warning bands
	for i in 3:
		var at=Vector3(60.+i*46.,0,-150.+i*12.)
		var h=112.-i*14.
		for k in 8: ring(at,6.6-k*.35,6.25-k*.35,h*k/8.,h*(k+1)/8.,12,CONCRETE,Color(.58,.20,.15) if k>4 and k%2 else Color(.5,.48,.44))
		solids.append([at+Vector3.UP*h*.5,Vector3(12,h,12),0.])
		light(at+Vector3.UP*(h+1.),RED,3.2,1.)
		light(at+Vector3.UP*h*.6,RED,2.,1.)
	# Process hall, frames and tanks
	box(Vector3(40,15,-20),Vector3(150,30,60),TIN,Color(.34,.32,.29),Basis.IDENTITY,true)
	box(Vector3(20,38,-20),Vector3(60,16,40),TIN,Color(.40,.30,.22),Basis.IDENTITY,true)
	for i in 14: box(Vector3(-28.+i*10.,20.,10.2),Vector3(4.,3.,.4),GLOW,AMBER*([.8,.25,.05][i%3]))
	for i in 7:
		var x=-150.+i*22.
		for z in [40.,64.]: beam(Vector3(x,0,z),Vector3(x,34,z),1.1,RUST,Color(.46,.34,.27))
		beam(Vector3(x,34,40),Vector3(x,34,64),1.,RUST,Color(.46,.34,.27))
		beam(Vector3(x,17,40),Vector3(x,17,64),1.,RUST,Color(.46,.34,.27))
	for y in [17.,25.,34.]:
		for z in [42.,50.,60.]: beam(Vector3(-155,y,z),Vector3(60,y,z),1.9,PLATE if z<55. else RUST,Color(.5,.47,.42))
	solids.append([Vector3(-84,24,52),Vector3(136,22,24),0.])
	for i in 8: tank(Vector3(100.+(i%4)*42.,0,50.+floorf(i/4.)*44.),17.,15.+(i%3)*4.,PLATE,[PALE*.9,Color(.5,.42,.34),Color(.4,.42,.4)][i%3],18)
	for i in 3:
		ring(Vector3(-130.+i*36.,0,110),10.,10.,0.,3.,14,RUST,Color(.4,.36,.3))
		ring(Vector3(-130.+i*36.,3.,110),12.,12.,0.,16.,14,PLATE,PALE*.8)
		ring(Vector3(-130.+i*36.,19.,110),12.,2.,0.,8.,14,PLATE,PALE*.7)
		solids.append([Vector3(-130.+i*36.,12,110),Vector3(20,24,20),0.])
	kit("building-a",Vector3(190,0,-60),0.,30.,WALL,Color(.5,.47,.43))
	kit("building-t",Vector3(230,0,-140),PI*.5,32.,WALL,Color(.45,.43,.4))
	kit("building-p",Vector3(-210,0,60),PI,28.,TIN,Color(.45,.4,.34))
	# Conveyor
	for i in 5: beam(Vector3(-20.+i*24.,0,4.+i*0.),Vector3(-20.+i*24.,38.-i*6.,4.),1.,RUST,Color(.42,.32,.26))
	beam(Vector3(-40,42,4),Vector3(110,4,4),4.,TIN,Color(.36,.31,.26))
	# Flare stack
	mast(Vector3(270,0,120),92.,6.,RUST,Color(.4,.32,.27),12)
	light(Vector3(270,99,120),Color(1.,.5,.16),16.)
	for i in 12: pole(Vector3(-190.+i*38.,0,150.),20.,6.,AMBER)
	# Yard
	flat(-260,-240,320,190,.4,CONCRETE,Color(.27,.26,.23))
	save("plant")
func array_wall():
	# Over-the-horizon radar: a lattice curtain on tall masts.
	for i in 9:
		var at=Vector3((i-4)*44.,0,0)
		mast(at,118. if i%2==0 else 104.,5.,RUST,Color(.44,.37,.32),9)
		solids.append([at+Vector3.UP*56.,Vector3(9,112,9),0.])
		if i%2==0: light(at+Vector3.UP*120.,RED,3.6,1.)
	for k in 8: beam(Vector3(-180,14.+k*13.,0),Vector3(180,14.+k*13.,0),.9,RUST,Color(.42,.35,.3))
	for i in 57:
		var x=-176.+i*6.3
		beam(Vector3(x,14,1.),Vector3(x,106,1.),.35,PLATE,Color(.5,.49,.45))
		for k in 7: ring(Vector3(x,18.+k*13.,3.5),1.4,1.4,0.,4.,5,PLATE,Color(.55,.53,.48))
	for i in 5: beam(Vector3((i-2)*88.,96,0),Vector3((i-2)*88.,0,-70),.6,RUST,Color(.4,.34,.3))
	kit("building-l",Vector3(0,0,-60),0.,20.,WALL,Color(.5,.48,.44))
	save("array")
func truck(at,yaw,col,covered):
	var bs=Basis(Vector3.UP,yaw)
	var p=func(x,y,z): return at+bs*Vector3(x,y,z)
	box(p.call(0,1.05,0),Vector3(2.1,.35,7.4),PLATE,DARK,bs,false,true)
	box(p.call(0,2.05,-2.5),Vector3(2.3,1.7,1.7),PLATE,col,bs)
	box(p.call(0,1.6,-3.7),Vector3(1.8,.9,1.1),PLATE,col*.9,bs)
	box(p.call(0,2.45,-3.37),Vector3(1.9,.6,.06),PLAIN,Color(.03,.04,.05),bs)
	for s in [-1.,1.]:
		box(p.call(s*.7,1.55,-4.27),Vector3(.3,.3,.06),GLOW,AMBER*.5,bs)
		for z in [-3.,1.1,2.6]: box(p.call(s*1.,.55,z),Vector3(.45,1.1,1.1),PLAIN,Color(.025,.025,.025),bs)
	if covered: box(p.call(0,2.5,1.3),Vector3(2.4,2.5,4.9),RUST,col*1.15,bs)
	else: box(p.call(0,1.6,1.3),Vector3(2.4,.7,4.9),RUST,col*.8,bs)
	solids.append([p.call(0,1.8,-.3),Vector3(2.4,3.6,8.),yaw])
func practice():
	truck(Vector3.ZERO,0.,Color(.42,.38,.26),true)
	solids.clear()
	save("truck")
	for i in 2: beam(Vector3(-5.+i*10.,0,0),Vector3(-5.+i*10.,12,0),.5,RUST,Color(.5,.4,.3))
	for r in 6:
		for c in 6:
			var edge=maxf(absf(c-2.5),absf(r-2.5))
			box(Vector3((c-2.5)*2.,2.+r*2.,0),Vector3(1.96,1.96,.3),TIN,Color(.62,.16,.10) if int(edge)%2==0 else PAINT*.8,Basis.IDENTITY,false,true)
	save("board")
func grove():
	# One clump of dark conifers. Placed many times over the hills.
	for i in 14:
		var a=i*2.39996
		var r=5.*sqrt(i)+rng.randf_range(-1.,1.)
		var at=Vector3(cos(a)*r,-1.5,sin(a)*r)
		var h=rng.randf_range(9.,17.)
		var c=Color(.20,.25,.14)*rng.randf_range(.8,1.35)
		ring(at,h*.24,h*.13,h*.12,h*.55,5,PLAIN,c*.8)
		ring(at,h*.19,0.,h*.45,h,5,PLAIN,c)
	save("grove")
func _initialize():
	rng.seed=1907
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/world"))
	surfaces()
	airbase()
	dish()
	plant()
	array_wall()
	grove()
	practice()
	quit()
