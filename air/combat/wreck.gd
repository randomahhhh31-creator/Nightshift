extends Node3D
# Loose pieces of one aircraft: a whole breakup, or a single wing or tail that came off. Pieces
# fall, spin, smoke and lie on the ground for a few seconds. Each computer draws its own.
const LIMIT=30
static var alive=0
var debris=[] # [node, velocity, spin axis, spin rate, flutter]
var age=0.
var cloud
var next=0.
var arena
var life=11.
var main # The largest piece, for the camera
func _exit_tree(): alive-=debris.size()
func begin(a,j,pose,v,only=-1):
	arena=a
	var skin=j.skin
	var mat=skin.mat.duplicate()
	var torn=skin.wear.duplicate()
	for i in 8: torn[i]=maxf(torn[i],.45 if only<0 else torn[i])
	if only>0: torn[only]=.55
	mat.set_shader_parameter("wear",torn)
	mat.set_shader_parameter("heat",0.)
	for key in skin.PIECES:
		var owner_part=skin.OWNER.get(key,0)
		if only>0 and owner_part!=only: continue
		if only<0 and owner_part>0 and j.hull.lost(owner_part): continue
		var pair=skin.node.get(key)
		if not pair or alive>=LIMIT: continue
		var source=pair[0] if pair[0] else pair[1]
		var chunk=MeshInstance3D.new()
		chunk.mesh=source.mesh
		chunk.material_override=mat
		for sub in source.get_children():
			if sub is MeshInstance3D:
				var extra=MeshInstance3D.new()
				extra.mesh=sub.mesh
				extra.material_override=mat
				extra.position=sub.position
				chunk.add_child(extra)
		add_child(chunk)
		# Parts keep a pivot near their own middle so they tumble instead of orbiting the jet.
		var middle=source.mesh.get_aabb().get_center()
		var holder=Node3D.new()
		add_child(holder)
		chunk.reparent(holder,false)
		chunk.position=-middle
		var out=(source.position+middle)
		holder.basis=pose
		holder.position=pose*out
		var push=(pose*out).normalized() if out.length()>.5 else Vector3.UP
		push+=Vector3(randf_range(-.5,.5),randf_range(-.2,.7),randf_range(-.5,.5))
		var body=key=="Body"
		if body: main=holder
		debris.append([holder,v*(.92 if body or only>0 else .8)+push*(4. if body else randf_range(12.,30.)),Vector3(randf_range(-1,1),randf_range(-1,1),randf_range(-1,1)).normalized(),randf_range(.5,1.4) if body else randf_range(2.5,7.),randf()*TAU])
		alive+=1
	if only>0:
		life=9.
		return
	cloud=MeshInstance3D.new()
	cloud.mesh=SphereMesh.new()
	cloud.mesh.radial_segments=24
	cloud.mesh.rings=12
	var ball=ShaderMaterial.new()
	ball.shader=preload("res://vendor/bubble.gdshader")
	ball.set_shader_parameter("color1",Color("ffb646cc"))
	ball.set_shader_parameter("color2",Color("fc5820"))
	ball.set_shader_parameter("blur_enabled",false)
	ball.set_shader_parameter("noise_detail",2)
	cloud.material_override=ball
	add_child(cloud)
func _process(dt):
	age+=dt
	if age>life:
		queue_free()
		return
	if cloud:
		if age<1.2:
			cloud.scale=Vector3.ONE*lerpf(6.,44.,1.-exp(-age*3.6))
			cloud.material_override.set_shader_parameter("intensity",1.-smoothstep(.1,1.2,age))
			cloud.material_override.set_shader_parameter("ripple_time",age)
		else: cloud.hide()
	var smoke=age>next and age<life-3.
	if smoke: next=age+.07
	for i in debris.size():
		var d=debris[i]
		if d[1]==Vector3.ZERO: continue
		# Light plates slow down fast and flutter. The body keeps its speed and falls like a stone.
		var drag=.0006 if d[3]<1.5 else .0028
		d[1]-=d[1]*minf(.9,drag*d[1].length()*dt)
		d[1].y-=dt*9.81
		if d[3]>=1.5: d[1]+=d[0].basis.x*sin(age*5.+d[4])*dt*9.
		d[0].position+=d[1]*dt
		d[0].rotate(d[2],dt*d[3])
		var p=d[0].global_position
		var ground=arena.g.terrain.ground(p.x,p.z)
		if p.y<ground:
			d[0].global_position.y=ground+.4
			if d[3]<1.5 and d[1].length()>30.: arena.fx.explode(d[0].global_position,11.)
			else: arena.fx.dust(d[0].global_position,5.)
			d[1]=Vector3.ZERO
		elif smoke and i<3:
			arena.fx.puff(0,p,d[1]*.4,2.2,2.2,8.,Color(.1,.09,.085,.8),1.5)
			if age<3.5: arena.fx.puff(1,p,d[1]*.8,.35,3.,1.4,Color(1.,.5,.18))
