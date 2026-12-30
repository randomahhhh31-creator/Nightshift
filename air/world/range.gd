extends Node3D
# The map: terrain, sea, the airbase, the power plant and the radar array. Buildings come from
# tools/build_base.gd as one mesh per site.
const N=768 # Cells across. With STEP that is 96 km.
const STEP=125.
const HALF=N*STEP*.5
const EDGE=HALF-2000. # Further out than this the flight is over
const SEA=160000. # The surrounding sea reaches this far from the middle
const DECK=149.08
# Level ground for the sites: center, radii, height above the natural ground at the center
const PADS=[[Vector2(1700,-1500),Vector2(420,330)],[Vector2(-3900,-2100),Vector2(330,170)]]
var heights=PackedFloat32Array()
var chunks=[]
var land=FastNoiseLite.new() # Where the mountain ranges stand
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
	var a=clampf(x/STEP+N/2,0,N-.001)
	var b=clampf(z/STEP+N/2,0,N-.001)
	var i=floori(a)
	var k=floori(b)
	return maxf(0.,lerpf(lerpf(sample_at(i,k),sample_at(i+1,k),a-i),lerpf(sample_at(i,k+1),sample_at(i+1,k+1),a-i),b-k))
# Sea in the west, farmed plains around the airbase, hills, and ranges of bare mountains further out.
# The mountains use smoother noise than the hills: the 125 m grid cannot hold fine detail.
func natural(noise,x,z):
	var hill=noise.get_noise_2d(x,z)
	var ridge=pow(1.-minf(1.,absf(land.get_noise_2d(x*4.-50000.,z*4.))*1.8),2.)
	var coast=smoothstep(-17000.,-11000.,x+sin(z*.00021)*3600.+hill*1600.+land.get_noise_2d(z,x)*3000.)
	var out=Vector2(x+sin(z*.00052)*2200.,z).length()
	var mountain=smoothstep(4500.,15000.,out)*smoothstep(-.18,.30,land.get_noise_2d(x,z))
	var rough=1.-minf(1.,absf(land.get_noise_2d(x*9.+91000.,z*9.))*2.)
	var rolling=smoothstep(2000.,9000.,out)
	var high=60.+hill*(120.+170.*rolling)+mountain*(620.+ridge*1400.+rough*rough*330.)
	return lerpf(-240.,maxf(14.,high+110.*(1.-rolling*.5)),coast)
func _ready():
	var noise=FastNoiseLite.new()
	noise.seed=311
	noise.frequency=.00032
	noise.fractal_octaves=5
	noise.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	land.seed=77
	land.frequency=.000052
	land.fractal_octaves=3
	land.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var levels=[]
	for pad in PADS: levels.append(maxf(30.,natural(noise,pad[0].x,pad[0].y)))
	# Every row is independent, so they are shared out among the processor's cores.
	heights.resize((N+1)*(N+1))
	var row=func(k):
		for i in N+1:
			var x=(i-N/2)*STEP
			var z=(k-N/2)*STEP
			var h=natural(noise,x,z)
			h=lerpf(149.,h,smoothstep(1.,1.8,((Vector2(x,z)-field)/Vector2(760,1960)).length()))
			for p in PADS.size(): h=lerpf(levels[p],h,smoothstep(1.,1.7,((Vector2(x,z)-PADS[p][0])/(PADS[p][1]+Vector2(150,150))).length()))
			# The land sinks into the sea before the edge of the map, so there is no cut face to see.
			heights[k*(N+1)+i]=lerpf(h,-240.,smoothstep(HALF-7000.,HALF-600.,maxf(absf(x),absf(z))))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(row,N+1))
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
	surface.set_shader_parameter("soils",layers(preload("res://assets/world/ground.jpg"),512))
	for z in N/64:
		for x in N/64: chunk(x*64,z*64)
	# Inside the map the terrain shader paints the water. This sea only surrounds it.
	var mat=ShaderMaterial.new()
	mat.shader=preload("res://world/sea.gdshader")
	for side in [Vector2(0,-1),Vector2(0,1),Vector2(-1,0),Vector2(1,0)]:
		sea=MeshInstance3D.new()
		sea.mesh=PlaneMesh.new()
		sea.mesh.size=Vector2(SEA*2. if side.x==0. else SEA-HALF,SEA-HALF if side.x==0. else HALF*2.)
		sea.position=Vector3(side.x,0,side.y)*(HALF+SEA)*.5
		sea.material_override=mat
		add_child(sea)
	concrete.shader=preload("res://world/structure.gdshader")
	concrete.set_shader_parameter("surfaces",layers())
	glows.shader=preload("res://world/lamps.gdshader")
	glows.render_priority=94
	site(preload("res://assets/world/airbase.res"),Vector3(field.x,149.,field.y),0.,30000.)
	var deck=CollisionShape3D.new()
	deck.shape=BoxShape3D.new()
	deck.shape.size=Vector3(74,2,2770)
	deck.position=Vector3(field.x,DECK-1.,field.y)
	var slab=StaticBody3D.new()
	slab.add_child(deck)
	add_child(slab)
	plant=site(preload("res://assets/world/plant.res"),Vector3(PADS[0][0].x,levels[0],PADS[0][0].y),.4,30000.)
	site(preload("res://assets/world/array.res"),Vector3(PADS[1][0].x,levels[1],PADS[1][0].y),1.05,30000.)
	dish=MeshInstance3D.new()
	dish.mesh=preload("res://assets/world/dish.res")
	dish.material_override=concrete
	dish.position=Vector3(field.x-490.,167.,field.y+360.)
	dish.visibility_range_end=4500.
	add_child(dish)
	forest()
	parked()
static var pictures={}
# Surface textures ship as one strip and become one array texture.
static func layers(source=preload("res://assets/world/surfaces.jpg"),side=256):
	if pictures.has(source): return pictures[source]
	var strip=source.get_image()
	if strip.is_compressed(): strip.decompress()
	strip.convert(Image.FORMAT_RGB8)
	var list=[]
	for i in strip.get_height()/side:
		var part=strip.get_region(Rect2i(0,side*i,side,side))
		part.generate_mipmaps()
		list.append(part)
	var array=Texture2DArray.new()
	array.create_from_images(list)
	pictures[source]=array
	return array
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
# Conifers up the slopes and broadleaf copses in the lowlands. The map is far too big to plant at once,
# so squares of woodland are planted around the camera, one per frame, and pulled up again behind it.
# Each square grows from its own seed, so it is the same every time.
# Three levels of detail stand on the same spots. Close to the camera single trees are planted in small
# squares, with bushes and rocks between them. Further out each clump is one plain shape, and far away a
# plainer one still.
const TILE=2000.
const PATCH=500.
const SPROUTS=420
const MIDDLE=2800. # Squares further off than this use the plainest trees
const SCRUB=420. # Bushes and rocks
var wood=FastNoiseLite.new()
var tiles={} # square: [its nodes, conifer spots, copse spots]
var patches={} # small square: its nodes
var sight=9000.
var near=750. # Single trees inside this distance
var looks=[ShaderMaterial.new(),ShaderMaterial.new(),ShaderMaterial.new()] # clumps, single trees, scrub
func forest():
	wood.seed=9
	wood.frequency=.0007
	for m in looks: m.shader=preload("res://world/foliage.gdshader")
	rings()
	# The squares around the airbase are there from the first frame.
	for i in 90: grow(Vector3(field.x,DECK,field.y))
func rings():
	looks[0].set_shader_parameter("ring",Vector2(near,1.e9))
	looks[1].set_shader_parameter("ring",Vector2(0,near))
	looks[2].set_shader_parameter("ring",Vector2(0,SCRUB))
func grow(eye):
	var here=Vector2i(floori(eye.x/TILE),floori(eye.z/TILE))
	var reach=ceili(sight/TILE)
	var want=null
	var close=INF
	for x in range(-reach,reach+1):
		for z in range(-reach,reach+1):
			var key=here+Vector2i(x,z)
			if tiles.has(key): continue
			var d=((Vector2(key)+Vector2(.5,.5))*TILE).distance_to(Vector2(eye.x,eye.z))
			if d<sight+TILE*.5 and d<close:
				close=d
				want=key
	for key in tiles.keys():
		if ((Vector2(key)+Vector2(.5,.5))*TILE).distance_to(Vector2(eye.x,eye.z))>sight+TILE*2.:
			for node in tiles[key][0]: node.queue_free()
			tiles.erase(key)
	if want!=null: tiles[want]=plant_square(want)
	grow_near(eye)
func grow_near(eye):
	# High up nothing is close enough to need single trees.
	var flat=Vector2(eye.x,eye.z)
	var height=maxf(0.,eye.y-ground(eye.x,eye.z)-60.)
	var reach=sqrt(maxf(0.,near*near-height*height))
	for key in patches.keys():
		if ((Vector2(key)+Vector2(.5,.5))*PATCH).distance_to(flat)>near+PATCH*2.:
			for node in patches[key]: node.queue_free()
			patches.erase(key)
	if reach<=0.: return
	var here=Vector2i((flat/PATCH).floor())
	var span=ceili(reach/PATCH)+1
	var want=null
	var close=INF
	for x in range(-span,span+1):
		for z in range(-span,span+1):
			var key=here+Vector2i(x,z)
			if patches.has(key) or not tiles.has(Vector2i(((Vector2(key)+Vector2(.5,.5))*PATCH/TILE).floor())): continue
			var d=((Vector2(key)+Vector2(.5,.5))*PATCH).distance_to(flat)
			if d<reach+PATCH*.72 and d<close:
				close=d
				want=key
	if want!=null: patches[want]=plant_patch(want)
# Whether anything may grow here, and how high the ground is. -1 for not.
func soil(x,z):
	if maxf(absf(x),absf(z))>HALF: return -1.
	if ((Vector2(x,z)-field)/Vector2(700,2000)).length()<1.: return -1.
	for p in PADS:
		if ((Vector2(x,z)-p[0])/p[1]).length()<=1.1: return -1.
	var h=ground(x,z)
	if h<8. or h>1500.: return -1.
	var fall=Vector2(ground(x+60,z)-ground(x-60,z),ground(x,z+60)-ground(x,z-60)).length()/120.
	return -1. if fall>.62 else h
func stand(mesh,spots,mid,look,from,to):
	if spots.is_empty(): return null
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=spots.size()
	for i in spots.size(): mm.set_instance_transform(i,spots[i])
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.position=mid
	node.material_override=look
	node.visibility_range_begin=from
	node.visibility_range_end=to
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
func plant_square(key):
	var mid=Vector3((key.x+.5)*TILE,0,(key.y+.5)*TILE)
	if maxf(absf(mid.x),absf(mid.z))>HALF: return [[],[],[]]
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(key)+40
	var spots=[[],[]] # conifers, copses
	for i in SPROUTS:
		var x=mid.x+rng.randf_range(-TILE*.5,TILE*.5)
		var z=mid.z+rng.randf_range(-TILE*.5,TILE*.5)
		var spin=rng.randf()*TAU
		var size=rng.randf_range(.8,1.6)
		var thick=wood.get_noise_2d(x,z)
		# Woods in clumps, and a few lone copses along the fields.
		if thick<.0+rng.randf()*.14 and rng.randf()>.07: continue
		var h=soil(x,z)
		if h<0.: continue
		var leafy=1 if h+rng.randf_range(-90.,90.)<430. else 0
		spots[leafy].append(Transform3D(Basis(Vector3.UP,spin).scaled(Vector3(size,size*rng.randf_range(.9,1.2),size)),Vector3(x,h,z)-mid))
	var nodes=[]
	for level in [[preload("res://assets/world/grove.res"),preload("res://assets/world/copse.res"),0.,MIDDLE],[preload("res://assets/world/grove_far.res"),preload("res://assets/world/copse_far.res"),MIDDLE,sight+TILE*.7]]:
		for kind in 2:
			var node=stand(level[kind],spots[kind],mid,looks[0],level[2],level[3])
			if node: nodes.append(node)
	return [nodes,spots[0],spots[1]]
func plant_patch(key):
	var mid=Vector3((key.x+.5)*PATCH,0,(key.y+.5)*PATCH)
	var home=Vector2i((Vector2(mid.x,mid.z)/TILE).floor())
	var tile=tiles[home]
	var shift=Vector3((home.x+.5)*TILE,0,(home.y+.5)*TILE)-mid
	var nodes=[]
	for kind in 2:
		var spots=[]
		if tile[0].size():
			for t in tile[kind+1]:
				var at=t.origin+shift
				if at.x>=-PATCH*.5 and at.x<PATCH*.5 and at.z>=-PATCH*.5 and at.z<PATCH*.5: spots.append(Transform3D(t.basis,at))
		var mesh=[preload("res://assets/world/grove_near.res"),preload("res://assets/world/copse_near.res")][kind]
		var node=stand(mesh,spots,mid,looks[1],0.,0.)
		if node: nodes.append(node)
	var rng=RandomNumberGenerator.new()
	rng.seed=hash(key)+7
	var litter=[[],[]] # bushes, rocks
	for i in 70:
		var x=mid.x+rng.randf_range(-PATCH*.5,PATCH*.5)
		var z=mid.z+rng.randf_range(-PATCH*.5,PATCH*.5)
		var spin=rng.randf()*TAU
		var size=rng.randf_range(.6,1.5)
		var kind=rng.randf()
		var h=soil(x,z)
		if h<0.: continue
		# Rocks higher up, bushes on the low ground.
		var stony=1 if kind<clampf((h-200.)/600.,.08,.85) else 0
		litter[stony].append(Transform3D(Basis(Vector3.UP,spin).scaled(Vector3.ONE*size),Vector3(x,h,z)-mid))
	for kind in 2:
		var node=stand([preload("res://assets/world/bush.res"),preload("res://assets/world/rock.res")][kind],litter[kind],mid,looks[2],0.,0.)
		if node: nodes.append(node)
	return nodes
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
	grow(eye)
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
			verts.append(Vector3((i-x-32)*STEP,h,(k-z-32)*STEP))
			normals.append(n)
			# Sand by the water and snow on top. Alpha says how much of it shows.
			var sand=1.-smoothstep(4.,46.,h)
			var snow=smoothstep(2100.,2750.,h)*smoothstep(.55,.8,n.y)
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
	tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr,[],{110.:indices(2),270.:indices(4)})
	tile.material_override=surface
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.position=Vector3((x+32-N/2)*STEP,0,(z+32-N/2)*STEP)
	add_child(tile)
	chunks.append(tile)
var index_lists={} # The same for every chunk
func indices(step):
	if index_lists.has(step): return index_lists[step]
	var ids=PackedInt32Array()
	for k in range(0,64,step):
		for i in range(0,64,step):
			var a=k*65+i
			var b=a+step
			var c=a+step*65
			ids.append_array(PackedInt32Array([a,b,c,b,c+step,c]))
	index_lists[step]=ids
	return ids
func quality(distance,detail):
	sight=9000. if detail else 4000.
	near=750. if detail else 420.
	rings()
	for key in tiles:
		for node in tiles[key][0]:
			if node.visibility_range_begin>0.: node.visibility_range_end=sight+TILE*.7
func runway_start(): return Vector3(field.x,DECK,field.y+1250.)
func on_runway(p): return absf(p.x-field.x)<75. and absf(p.z-field.y)<1420. and p.y<160.
