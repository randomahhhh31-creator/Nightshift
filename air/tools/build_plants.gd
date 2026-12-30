extends SceneTree
# Builds trees, bushes, rocks and the ground textures: godot --headless --path air --script tools/build_plants.gd
# Trees come in three levels that stand on the same spots: single detailed trees close up, plain clumps
# further out and very plain ones far away. Models are Kenney's Nature Kit, ground pictures Poly Haven,
# both CC0, see ASSET_MANIFEST.md.
const KIT="res://tools/kit/nature/"
const GROUND=["aerial_grass_rock","forrest_ground_01","dirt_aerial_02","aerial_beach_01","snow_02"]
const PLAIN=6.5/16. # Surface layer of structure.gdshader without a texture
const BARK=Color(.16,.12,.08)
var verts=PackedVector3Array()
var norms=PackedVector3Array()
var cols=PackedColorArray()
var idx=PackedInt32Array()
var kits={}
func ring(at,r1,r2,y1,y2,n,col):
	for i in n:
		var a=TAU*i/n
		var b=TAU*(i+1)/n
		var s=verts.size()
		var p=[at+Vector3(cos(a)*r1,y1,sin(a)*r1),at+Vector3(cos(b)*r1,y1,sin(b)*r1),at+Vector3(cos(b)*r2,y2,sin(b)*r2),at+Vector3(cos(a)*r2,y2,sin(a)*r2)]
		var out=Vector3(cos((a+b)*.5),(r1-r2)/maxf(.01,y2-y1),sin((a+b)*.5)).normalized()
		for v in p:
			verts.append(v)
			norms.append(out)
			cols.append(Color(col.r,col.g,col.b,PLAIN))
		idx.append_array([s,s+1,s+2] if r2==0. else [s,s+1,s+2,s,s+2,s+3])
# Triangles of a kit model, each part marked as leaf or bark by its own colour.
func load_kit(name):
	if kits.has(name): return kits[name]
	var doc=GLTFDocument.new()
	var state=GLTFState.new()
	var err=doc.append_from_file(ProjectSettings.globalize_path(KIT+name+".glb"),state)
	assert(err==OK,name)
	var node=doc.generate_scene(state)
	var parts=[]
	var bounds=AABB()
	var first=true
	var found=node.find_children("*","MeshInstance3D")
	if node is MeshInstance3D: found.append(node)
	for m in found:
		var pose=Transform3D.IDENTITY
		var up=m
		while up and up!=node:
			pose=up.transform*pose
			up=up.get_parent()
		for s in m.mesh.get_surface_count():
			var a=m.mesh.surface_get_arrays(s)
			var mat=m.mesh.surface_get_material(s)
			var base=mat.albedo_color if mat is BaseMaterial3D else Color.WHITE
			var ids=a[12] if a[12] else PackedInt32Array(range(a[0].size()))
			for i in a[0].size():
				a[0][i]=pose*a[0][i]
				a[1][i]=(pose.basis*a[1][i]).normalized()
				if first:
					bounds=AABB(a[0][i],Vector3.ZERO)
					first=false
				else: bounds=bounds.expand(a[0][i])
			parts.append([a[0],a[1],ids,base.g>base.r*1.05]) # The kit's leaves are greener than red
	node.free()
	kits[name]=[parts,bounds]
	return kits[name]
func plant(name,at,height,spin,leaf,wide=1.):
	var k=load_kit(name)
	var size=height/k[1].size.y
	var turn=Basis(Vector3.UP,spin)
	for p in k[0]:
		var s=verts.size()
		for i in p[0].size():
			var v=p[0][i]-Vector3(0,k[1].position.y,0)
			verts.append(at+turn*(v*Vector3(size*wide,size,size*wide)))
			norms.append(turn*p[1][i])
			# Darker low in the crown.
			var shade=lerpf(.72,1.18,clampf(v.y/k[1].size.y,0.,1.))
			var c=leaf*shade if p[3] else (BARK if name.begins_with("tree") else leaf*shade)
			cols.append(Color(c.r,c.g,c.b,PLAIN))
		for i in p[2]: idx.append(s+i)
func save(name):
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_NORMAL]=norms
	arr[Mesh.ARRAY_COLOR]=cols
	arr[Mesh.ARRAY_INDEX]=idx
	var m=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	print(name," triangles ",idx.size()/3)
	ResourceSaver.save(m,"res://assets/world/"+name+".res",ResourceSaver.FLAG_COMPRESS)
	verts=PackedVector3Array()
	norms=PackedVector3Array()
	cols=PackedColorArray()
	idx=PackedInt32Array()
# One clump of dark conifers, placed many times over the hills. The same seed gives the same trees at
# every level.
func grove():
	var trees=[]
	var rng=RandomNumberGenerator.new()
	rng.seed=311
	for i in 14:
		var a=i*2.39996
		var r=5.*sqrt(i)+rng.randf_range(-1.,1.)
		trees.append([Vector3(cos(a)*r,-.6,sin(a)*r),rng.randf_range(9.,17.),Color(.19,.25,.14)*rng.randf_range(.8,1.35),rng.randf()*TAU,rng.randi()%3])
	for t in trees: plant(["tree_pineDefaultA","tree_pineRoundA","tree_pineTallA_detailed"][t[4]],t[0],t[1],t[3],t[2])
	save("grove_near")
	for t in trees:
		var h=t[1]
		ring(t[0],h*.24,h*.13,h*.12,h*.55,5,t[2]*.8)
		ring(t[0],h*.19,0.,h*.45,h,5,t[2])
	save("grove")
	for i in 14:
		if i%2: continue
		var t=trees[i]
		ring(t[0],t[1]*.36,0.,0.,t[1],4,t[2]*.92)
	save("grove_far")
# Round-crowned broadleaf trees and bushes for the lowlands.
func copse():
	var trees=[]
	var rng=RandomNumberGenerator.new()
	rng.seed=1907
	for i in 16:
		var a=i*2.39996
		var r=6.*sqrt(i)+rng.randf_range(-2.,2.)
		var bush=i%4==3
		var h=rng.randf_range(2.5,4.) if bush else rng.randf_range(7.,13.)
		trees.append([Vector3(cos(a)*r,-.4,sin(a)*r),h,h*(.75 if bush else .42)*rng.randf_range(.85,1.2),Color(.22,.27,.11)*rng.randf_range(.75,1.4),bush,rng.randf()*TAU,rng.randi()%4])
	for t in trees: plant(("plant_bushDetailed" if t[4] else ["tree_default","tree_oak","tree_fat","tree_simple"][t[6]]),t[0],t[1],t[5],t[3])
	save("copse_near")
	for t in trees:
		var at=t[0]
		var h=t[1]
		var w=t[2]
		var c=t[3]
		var foot=0. if t[4] else h*.3
		if not t[4]: ring(at,w*.14,w*.10,0.,foot+1.,4,BARK)
		ring(at,w*.55,w,foot,foot+(h-foot)*.35,6,c*.65)
		ring(at,w,w*.82,foot+(h-foot)*.35,foot+(h-foot)*.7,6,c)
		ring(at,w*.82,0.,foot+(h-foot)*.7,h,6,c*1.2)
	save("copse")
	for i in 16:
		var t=trees[i]
		if t[4] or i%2: continue
		ring(t[0],t[2]*.9,t[2]*1.1,t[1]*.2,t[1]*.62,4,t[3]*.85)
		ring(t[0],t[2]*1.1,0.,t[1]*.62,t[1],4,t[3]*1.1)
	save("copse_far")
func scrub():
	plant("plant_bush",Vector3(0,-.15,0),1.5,0.,Color(.20,.26,.10),1.3)
	plant("plant_bush",Vector3(1.7,-.2,.8),1.,2.,Color(.27,.28,.12),1.3)
	save("bush")
	plant("rock_largeA",Vector3(0,-.4,0),1.5,0.,Color(.34,.32,.28))
	plant("rock_largeC",Vector3(2.4,-.2,1.1),.7,1.3,Color(.30,.29,.26))
	save("rock")
# The ground pictures, one above the other, each brought to the same average brightness so that the
# painted colours of the terrain stay what they were.
func ground():
	var strip=Image.create_empty(512,512*GROUND.size(),false,Image.FORMAT_RGB8)
	for i in GROUND.size():
		var img=Image.load_from_file(ProjectSettings.globalize_path("res://tools/kit/ground/"+GROUND[i]+".jpg"))
		img.resize(512,512,Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		var sum=Vector3.ZERO
		for y in range(0,512,4):
			for x in range(0,512,4):
				var c=img.get_pixel(x,y)
				sum+=Vector3(c.r,c.g,c.b)
		var mean=sum/16384.
		for y in 512:
			for x in 512:
				var c=img.get_pixel(x,y)
				# Half brightness is "as painted". Some of the picture's own hue is kept.
				var v=Vector3(c.r/maxf(.05,mean.x),c.g/maxf(.05,mean.y),c.b/maxf(.05,mean.z))
				var l=v.dot(Vector3(.3,.59,.11))
				v=Vector3(l,l,l).lerp(v,.65)*.5
				img.set_pixel(x,y,Color(v.x,v.y,v.z).clamp())
		strip.blit_rect(img,Rect2i(0,0,512,512),Vector2i(0,512*i))
	strip.save_jpg(ProjectSettings.globalize_path("res://assets/world/ground.jpg"),.9)
func _initialize():
	grove()
	copse()
	scrub()
	ground()
	quit()
