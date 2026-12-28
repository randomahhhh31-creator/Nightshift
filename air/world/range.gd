extends Node3D
# The map: terrain, sea, the airbase, the power plant and the radar array. Buildings come from
# tools/build_base.gd as one mesh per site.
const N=512
const STEP=62.5
const DECK=149.08
# Level ground for the sites: center, radii, height above the natural ground at the center
const PADS=[[Vector2(1700,-1500),Vector2(420,330)],[Vector2(-3900,-2100),Vector2(330,170)]]
var heights=PackedFloat32Array()
var chunks=[]
var groves=[]
var structures=[]
var surface=ShaderMaterial.new()
var concrete=ShaderMaterial.new()
var glows=ShaderMaterial.new()
var sea
var dish
var plant
var field=Vector2(-1250,1800)
var smoke_wait=0.
func sample_at(x,z):
	return heights[clampi(z,0,N)*(N+1)+clampi(x,0,N)]
func ground(x,z):
	var a=clampf(x/STEP+256,0,511.999)
	var b=clampf(z/STEP+256,0,511.999)
	var i=floori(a)
	var k=floori(b)
	return maxf(0.,lerpf(lerpf(sample_at(i,k),sample_at(i+1,k),a-i),lerpf(sample_at(i,k+1),sample_at(i+1,k+1),a-i),b-k))
func natural(noise,x,z):
	var hill=noise.get_noise_2d(x,z)
	var ridge=pow(1.-absf(hill),3.)
	var coast=smoothstep(-8700.,-3400.,x+sin(z*.0006)*1050.+hill*1350.)
	var mountain=smoothstep(1000.,6500.,absf(x+sin(z*.00052)*2200.)+maxf(0.,-z*.66))
	return lerpf(-240.,172.+hill*250.+mountain*(520.+ridge*1700.),coast)
func _ready():
	var noise=FastNoiseLite.new()
	noise.seed=311
	noise.frequency=.00032
	noise.fractal_octaves=5
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var levels=[]
	for pad in PADS: levels.append(maxf(30.,natural(noise,pad[0].x,pad[0].y)))
	for k in N+1:
		for i in N+1:
			var x=(i-256)*STEP
			var z=(k-256)*STEP
			var h=natural(noise,x,z)
			h=lerpf(149.,h,smoothstep(1.,1.8,((Vector2(x,z)-field)/Vector2(650,1860)).length()))
			for p in PADS.size(): h=lerpf(levels[p],h,smoothstep(1.,1.7,((Vector2(x,z)-PADS[p][0])/PADS[p][1]).length()))
			heights.append(h)
	var body=StaticBody3D.new()
	var col=CollisionShape3D.new()
	var hm=HeightMapShape3D.new()
	hm.map_width=N+1
	hm.map_depth=N+1
	hm.map_data=heights
	col.shape=hm
	body.scale=Vector3(STEP,1,STEP)
	body.add_child(col)
	add_child(body)
	surface.shader=preload("res://world/ground.gdshader")
	surface.set_shader_parameter("rock",preload("res://assets/rock.jpg"))
	for z in 8:
		for x in 8: chunk(x*64,z*64)
	sea=MeshInstance3D.new()
	sea.mesh=PlaneMesh.new()
	sea.mesh.size=Vector2(95000,95000)
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://world/sea.gdshader")
	sea.material_override=mat
	add_child(sea)
	concrete.shader=preload("res://world/structure.gdshader")
	concrete.set_shader_parameter("surfaces",layers())
	glows.shader=preload("res://world/lamps.gdshader")
	glows.render_priority=94
	site(preload("res://assets/world/airbase.res"),Vector3(field.x,149.,field.y),0.,15000.)
	var deck=CollisionShape3D.new()
	deck.shape=BoxShape3D.new()
	deck.shape.size=Vector3(74,2,2770)
	deck.position=Vector3(field.x,DECK-1.,field.y)
	var slab=StaticBody3D.new()
	slab.add_child(deck)
	add_child(slab)
	plant=site(preload("res://assets/world/plant.res"),Vector3(PADS[0][0].x,levels[0],PADS[0][0].y),.4,19000.)
	site(preload("res://assets/world/array.res"),Vector3(PADS[1][0].x,levels[1],PADS[1][0].y),1.05,19000.)
	dish=MeshInstance3D.new()
	dish.mesh=preload("res://assets/world/dish.res")
	dish.material_override=concrete
	dish.position=Vector3(field.x-490.,167.,field.y+360.)
	dish.visibility_range_end=4500.
	add_child(dish)
	forest()
	parked()
static var picture
# The six surface textures ship as one strip and become one array texture.
static func layers():
	if picture: return picture
	var strip=preload("res://assets/world/surfaces.jpg").get_image()
	if strip.is_compressed(): strip.decompress()
	strip.convert(Image.FORMAT_RGB8)
	var list=[]
	for i in strip.get_height()/256:
		var part=strip.get_region(Rect2i(0,256*i,256,256))
		part.generate_mipmaps()
		list.append(part)
	picture=Texture2DArray.new()
	picture.create_from_images(list)
	return picture
func site(mesh,at,yaw,reach):
	var holder=Node3D.new()
	holder.position=at
	holder.rotation.y=yaw
	add_child(holder)
	var m=MeshInstance3D.new()
	m.mesh=mesh
	m.material_override=concrete
	m.visibility_range_end=reach
	holder.add_child(m)
	structures.append(m)
	var body=StaticBody3D.new()
	for s in mesh.get_meta("solids"):
		var c=CollisionShape3D.new()
		c.shape=BoxShape3D.new()
		c.shape.size=s[1]
		c.position=s[0]
		c.rotation.y=s[2]
		body.add_child(c)
	holder.add_child(body)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in mesh.get_meta("lamps"):
		for uv in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
			st.set_uv(uv)
			st.set_uv2(Vector2(l[2],l[3]))
			st.set_color(l[1])
			st.add_vertex(l[0])
	var shine=MeshInstance3D.new()
	shine.mesh=st.commit()
	shine.material_override=glows
	shine.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shine.extra_cull_margin=60.
	holder.add_child(shine)
	return holder
func lamps(strength): glows.set_shader_parameter("strength",strength)
# Conifers on gentle slopes, in clumps, thinning out with height.
func forest():
	var rng=RandomNumberGenerator.new()
	rng.seed=40
	var wood=FastNoiseLite.new()
	wood.seed=9
	wood.frequency=.0009
	var tiles={}
	for i in 15000:
		var x=rng.randf_range(-12500,12500)
		var z=rng.randf_range(-12500,12500)
		var spin=rng.randf()*TAU
		var size=rng.randf_range(.8,1.7)
		if wood.get_noise_2d(x,z)<.02+rng.randf()*.12: continue
		if ((Vector2(x,z)-field)/Vector2(700,2000)).length()<1.: continue
		var clear=true
		for p in PADS: clear=clear and ((Vector2(x,z)-p[0])/p[1]).length()>1.1
		if not clear: continue
		var h=ground(x,z)
		if h<12. or h>1250.: continue
		var fall=Vector2(ground(x+30,z)-ground(x-30,z),ground(x,z+30)-ground(x,z-30)).length()/60.
		if fall>.62: continue
		var key=Vector2i(floori(x/2500.),floori(z/2500.))
		if not tiles.has(key): tiles[key]=[]
		tiles[key].append(Transform3D(Basis(Vector3.UP,spin).scaled(Vector3(size,size*rng.randf_range(.9,1.2),size)),Vector3(x,h,z)))
	for key in tiles:
		var mid=Vector3((key.x+.5)*2500.,0,(key.y+.5)*2500.)
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=preload("res://assets/world/grove.res")
		mm.instance_count=tiles[key].size()
		for i in tiles[key].size():
			var t=tiles[key][i]
			t.origin-=mid
			mm.set_instance_transform(i,t)
		var node=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.position=mid
		node.material_override=concrete
		node.visibility_range_end=6500.
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		groves.append(node)
# Aircraft standing in the shelters. Scenery only.
func parked():
	var paint=ShaderMaterial.new()
	paint.shader=preload("res://vendor/aircraft.gdshader")
	paint.set_shader_parameter("wear",PackedFloat32Array([.0,0,0,0,0,0,0,0]))
	paint.set_shader_parameter("textured",false)
	paint.set_shader_parameter("paint",Color(.33,.35,.31))
	var noise=FastNoiseLite.new()
	noise.frequency=.03
	paint.set_shader_parameter("grain",ImageTexture.create_from_image(noise.get_seamless_image(128,128)))
	for spot in [[0,"warden",2.02],[2,"gnat",1.8],[3,"warden",2.02],[5,"gnat",1.8]]:
		var node=load("res://assets/%s_far.glb"%spot[1]).instantiate()
		for m in node.find_children("*","MeshInstance3D"):
			m.material_override=paint
			m.visibility_range_end=2600.
		node.position=Vector3(field.x-383.,149.+spot[2],field.y-400.+spot[0]*78.)
		node.rotation.y=-PI*.5
		add_child(node)
# Steam, stack smoke and the flare, near the camera only.
func ambient(fx,eye,dt):
	dish.rotation.y+=dt*.55
	smoke_wait-=dt
	if smoke_wait>0. or eye.distance_squared_to(plant.position)>6.4e7: return
	smoke_wait=.16
	for at in [Vector3(-170,122,-120),Vector3(-60,122,-190)]:
		fx.puff(0,plant.to_global(at+Vector3(randf_range(-22,22),0,randf_range(-22,22))),Vector3(5,8,3),13.,34.,78.,Color(.72,.72,.70,.34),2.)
	var stack=randi()%3
	fx.puff(0,plant.to_global(Vector3(60.+stack*46.,114.-stack*14.,-150.+stack*12.)),Vector3(6,7,3),11.,7.,46.,Color(.16,.15,.15,.55),1.5)
	fx.puff(1,plant.to_global(Vector3(270,97,120)),Vector3(2,16,1),.7,8.,3.,Color(1.,.55,.2),6.)
func chunk(x,z):
	var verts=PackedVector3Array()
	var normals=PackedVector3Array()
	var colors=PackedColorArray()
	for k in range(z,z+65):
		for i in range(x,x+65):
			var h=sample_at(i,k)
			var n=Vector3(sample_at(i-1,k)-sample_at(i+1,k),2*STEP,sample_at(i,k-1)-sample_at(i,k+1)).normalized()
			verts.append(Vector3((i-256)*STEP,h,(k-256)*STEP))
			normals.append(n)
			# Sand by the water and snow on top. Alpha says how much of it shows.
			var sand=1.-smoothstep(4.,46.,h)
			var snow=smoothstep(1500.,2050.,h)*smoothstep(.55,.8,n.y)
			var c=Color(.36,.31,.22).lerp(Color(.62,.64,.66),snow)
			colors.append(Color(c.r,c.g,c.b,maxf(sand,snow)))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_COLOR]=colors
	arr[Mesh.ARRAY_INDEX]=indices(1)
	var tile=MeshInstance3D.new()
	tile.mesh=ArrayMesh.new()
	tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{55.:indices(2),135.:indices(4)})
	tile.material_override=surface
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.visibility_range_end=19500.
	add_child(tile)
	chunks.append(tile)
func indices(step):
	var ids=PackedInt32Array()
	for k in range(0,64,step):
		for i in range(0,64,step):
			var a=k*65+i
			var b=a+step
			var c=a+step*65
			ids.append_array(PackedInt32Array([a,b,c,b,c+step,c]))
	return ids
func quality(distance,detail):
	for m in chunks: m.visibility_range_end=distance+3100.
	for m in groves: m.visibility_range_end=6500. if detail else 2600.
func runway_start(): return Vector3(field.x,DECK,field.y+1250.)
func on_runway(p): return absf(p.x-field.x)<75. and absf(p.z-field.y)<1420. and p.y<160.
