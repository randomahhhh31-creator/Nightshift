extends Node3D
const Batch=preload("res://batch.gd")
const STONE=Color("35294f")
const GOLD=Color("ffb861")
const LIGHT=Color("ffdda5")
const RED=Color("e74428")
var rng=RandomNumberGenerator.new()
var b=Batch.new()
var mat=ShaderMaterial.new()
func flush():
	b.build(self,mat)
	b=Batch.new()
func build(road):
	rng.seed=86412
	mat.shader=preload("res://sanctuary.gdshader")
	for d in range(0,int(road.LENGTH),4):
		var t=road.frame(d)
		var u=road.frame(d+4.)
		for side in [-1.,1.]:
			for y in [-.25,.34,.84]:
				var p=Vector3(side*8.38,y,0)
				b.beam(t*p,u*p,.14 if y>0. else .59,GOLD if y>.5 else STONE)
			if d%12==0:
				var x=side*8.39
				b.box(t,Vector3(x,.31,0),Vector3(.32,2.,.34),RED)
				b.box(t,Vector3(x,1.47,0),Vector3(.28,.51,.28),LIGHT,false)
				b.box(t,Vector3(x,1.75,0),Vector3(.51,.12,.51),STONE)
				if abs(road.bend(d))>.005 and signf(road.bend(d))==-side:
					for sign_y in [-1,1]:
						b.beam(t*Vector3(x,2.6,0),t*Vector3(x+side*.94,2.6+sign_y*.53,0),.23,LIGHT)
			if d%48==0:
				b.beam(t*Vector3(8.*side,-.35,0),t*Vector3(0,-11,0),1.,RED)
		if d in [92,264,276,288,300,984,1472,1492,1512,1852,2436,2720,2960,2972,2984,2996,3008,3360]: gate(t)
		if d%360==0: flush()
	for i in 168:
		var center=Vector3(rng.randf_range(-580.,1360.),rng.randf_range(-58.,166.),rng.randf_range(-1190.,815.))
		var size=rng.randf_range(23.,115.)
		var gap=INF
		for k in range(0,road.COUNT,7):
			var a=road.line[k]-center
			gap=minf(gap,a.x*a.x+a.z*a.z)
		if gap<pow(size*1.36+22.,2.): continue
		island(center,size,i%3==1)
		if i%12==0: flush()
	for j in [125.,194.,503.,895.,1244.,1730.,2200.,2660.,3110.]:
		for side in [-1,1]:
			var t=road.frame(j,side*rng.randf_range(49.,77.))
			island(t.origin-Vector3.UP*rng.randf_range(6.,19.),rng.randf_range(17.,24.),side==1)
	flush()
func gate(t):
	for s in [-1.,1.]:
		var x=s*9.8
		b.box(t,Vector3(x,5,0),Vector3(.96,19,.98),RED)
		for y in [1.,9.5,13.1]:
			b.box(t,Vector3(x,y,0),Vector3(1.18,.42,1.18),GOLD)
		b.beam(t*Vector3(9.*s,14.,0),t*Vector3(15.*s,14.95,0),1.,STONE)
		b.beam(t*Vector3(9.*s,13.4,0),t*Vector3(15.*s,14.35,0),.22,LIGHT)
		b.box(t,Vector3(s*7.,9.,0),Vector3(.57,1.45,.57),LIGHT,false)
	b.box(t,Vector3(0,10.,0),Vector3(25,.77,.73),RED)
	b.box(t,Vector3(0,13.,0),Vector3(23.,.64,.92),RED)
	b.box(t,Vector3(0,14.,0),Vector3(19.,1.,1.42),STONE)
	b.box(t,Vector3(0,11.65,0),Vector3(1.89,3.5,.95),GOLD)
func island(p,r,shrine):
	var rim=[]
	for i in 18:
		var a=i*TAU/18.
		rim.append(Vector3(cos(a),0,sin(a))*r*rng.randf_range(.8,1.09))
	for i in 18:
		var a=rim[i]
		var c=rim[(i+1)%18]
		var layer=(a+c)*.38-Vector3.UP*r*rng.randf_range(.5,1.05)
		var point=p-Vector3.UP*r*1.84
		b.tri(p+a,p+c,p,Color("537477"))
		var tone=STONE.lerp(Color("7c5072"),rng.randf())
		b.tri(p+a,p+c,p+layer,tone)
		b.tri(p+a,p+layer,point,tone*.83)
		b.tri(p+c,p+layer,point,tone*.61)
		if i%7==1:
			var o=p+a*1.02
			var q=p+c*1.02
			b.q(o,q,q*1.+Vector3.DOWN*285.,o+Vector3.DOWN*285.,Color("54d8ff"))
		if i%3==0: tree(p+a*.7,r*.18)
	if shrine:
		for i in 4:
			var sz=r*(.39-.058*i)
			var mid=p+Vector3.UP*r*(.085+.17*i)
			b.box(Transform3D.IDENTITY,mid,Vector3(sz,.17*r,sz),RED)
			b.box(Transform3D.IDENTITY,mid+Vector3.UP*r*.055,Vector3(sz*1.02,.042*r,sz*1.02),LIGHT,false)
			for k in 4:
				var a=Vector3(1,0,1).rotated(Vector3.UP,k*PI*.5)*sz*.89
				var c=a.rotated(Vector3.UP,PI*.5)
				b.tri(mid+a+Vector3.UP*.08*r,mid+c+Vector3.UP*.08*r,mid+Vector3.UP*.23*r,STONE)
		b.beam(p,p+Vector3.UP*r*.99,r*.023,GOLD)
func tree(p,r):
	var trunk=p+Vector3.UP*r
	b.beam(p,trunk,r*.115,STONE)
	for k in 6:
		var q=trunk+Vector3(rng.randf_range(-.7,.7),rng.randf_range(-.1,.52),rng.randf_range(-.55,.55))*r
		b.beam(trunk-Vector3.UP*.32*r,q,r*.075,STONE)
		var col=Color("e85380").lerp(Color("ffb2a3"),rng.randf())
		for j in 6:
			var a=Vector3(.69*r,0,0).rotated(Vector3.UP,j*PI/3.)
			var c=a.rotated(Vector3.UP,PI/3.)
			b.tri(q+a,q+c,q+Vector3.UP*r*.48,col)
			b.tri(q+c,q+a,q-Vector3.UP*r*.33,col*.79)
