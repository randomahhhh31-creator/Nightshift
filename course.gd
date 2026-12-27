extends RefCounted
# Distances in metres. Equal spacing keeps the race clock independent of tessellation.
const NAMES=["Port Azure","Koi Heights","Copper Pass","Luna Speedway","Orbit Park","Eventide","Halcyon"]
const SECTORS=[["East Quay","Underpass","Skyline"],["Serpent","Uphill S","Temple Bend"],["Summit","The Drop","Canyon Run"],["Moon Arc","Four Apex","Runway"],["North Bowl","Back Straight","South Bowl"],["Lightfall","Photon Ring","Escape Arc"],["Sun Gate","Rainfall","Celestial Rise"]]
const STYLE=["Harbor run","Linked esses","Downhill switchback","Long sweepers","Drift oval","Black hole circuit","Sky sanctuary"]
var layout=0
var LENGTH=3240.
var COUNT=1620
var center=Vector2.ZERO
var scale_map=.18
var tunnel_start=1660.
var tunnel_end=2010.
var line=PackedVector3Array()
var bends=PackedFloat32Array()
var left=PackedVector3Array()
var right_edge=PackedVector3Array()
var grid=[
	Vector3(0,0,0),Vector3(0,4,-235),Vector3(0,4,-415),Vector3(44,0,-538),
	Vector3(195,-5,-586),Vector3(335,0,-560),Vector3(444,6,-624),Vector3(570,10,-620),
	Vector3(675,5,-485),Vector3(648,2,-330),Vector3(522,-3,-254),Vector3(398,-5,-276),
	Vector3(319,-5,-208),Vector3(380,-2,-98),Vector3(572,6,-40),Vector3(721,13,80),
	Vector3(700,16,209),Vector3(532,10,270),Vector3(300,4,239),Vector3(180,0,297),
	Vector3(50,-2,262),Vector3(0,0,173)]
func _init(index=0):
	layout=index
	LENGTH=[3240.,2880.,3060.,3780.,1500.,4320.,3480.][index]
	COUNT=int(LENGTH*.5)
	tunnel_start=[1660.,1940.,2200.,1050.,-200.,-200.,-200.][index]
	tunnel_end=tunnel_start+[350.,190.,290.,540.,0.,0.,0.][index]
	# Original routes. The references describe corner rhythm, not circuit maps.
	match index:
		1: # Suzuka-style linked direction changes and an uphill exit.
			grid=[Vector3(0,0,0),Vector3(0,3,-145),Vector3(0,5,-280),Vector3(54,9,-382),
				Vector3(166,13,-403),Vector3(286,18,-332),Vector3(395,24,-341),
				Vector3(513,29,-425),Vector3(609,30,-400),Vector3(695,22,-290),
				Vector3(790,16,-269),Vector3(915,8,-293),Vector3(987,5,-208),
				Vector3(956,2,-98),Vector3(837,0,-33),Vector3(682,0,3),Vector3(530,2,3),
				Vector3(390,7,-38),Vector3(310,10,16),Vector3(303,10,143),
				Vector3(221,6,244),Vector3(92,2,247),Vector3(12,0,162)]
		2: # A Laguna Seca-inspired left-right descent over a crest.
			grid=[Vector3(0,0,0),Vector3(0,6,-176),Vector3(0,16,-333),
				Vector3(54,26,-484),Vector3(180,37,-536),Vector3(327,46,-494),
				Vector3(446,54,-425),Vector3(552,55,-434),Vector3(651,40,-525),
				Vector3(749,24,-532),Vector3(831,10,-432),Vector3(849,1,-275),
				Vector3(798,0,-131),Vector3(668,5,-66),Vector3(510,9,-68),
				Vector3(411,10,5),Vector3(423,7,141),Vector3(432,4,259),
				Vector3(343,0,346),Vector3(180,-2,352),Vector3(61,-2,306),Vector3(0,0,167)]
		3: # A long multi-apex left in the spirit of Istanbul's Turn 8.
			grid=[Vector3(0,0,0),Vector3(0,0,-205),Vector3(0,0,-420),
				Vector3(-33,2,-539),Vector3(-146,5,-660),Vector3(-300,8,-719),
				Vector3(-458,10,-707),Vector3(-615,12,-598),Vector3(-667,12,-455),
				Vector3(-654,11,-255),Vector3(-579,8,-141),Vector3(-425,5,-112),
				Vector3(-281,2,-169),Vector3(-177,1,-113),Vector3(-167,0,8),
				Vector3(-272,1,92),Vector3(-475,4,112),Vector3(-681,7,125),
				Vector3(-795,8,193),Vector3(-800,7,335),Vector3(-677,4,433),
				Vector3(-470,1,441),Vector3(-261,0,435),Vector3(-87,0,369),Vector3(0,0,226)]

		4: # Short-track oval with continuous-radius ends for throttle practice.
			grid=[]
			for j in 5: grid.append(Vector3(0,0,-48.*j))
			for j in 9:
				var a=PI*j/8.
				grid.append(Vector3(90.-90.*cos(a),0,-240.-90.*sin(a)))
			for j in range(1,10): grid.append(Vector3(180,0,-240.+48.*j))
			for j in 9:
				var a=PI*j/8.
				grid.append(Vector3(90.+90.*cos(a),0,240.+90.*sin(a)))
			for j in range(1,5): grid.append(Vector3(0,0,240.-48.*j))
		5:
			grid=[Vector3(0,0,0),Vector3(0,7,-205),Vector3(-18,17,-405),
				Vector3(-152,24,-537),Vector3(-241,14,-670),Vector3(-187,4,-836),
				Vector3(-38,-4,-958),Vector3(149,14,-989),Vector3(362,28,-970),
				Vector3(519,31,-880),Vector3(614,21,-702),Vector3(578,0,-528),
				Vector3(428,-12,-409),Vector3(362,-7,-266),Vector3(456,4,-153),
				Vector3(631,19,-90),Vector3(724,24,55),Vector3(650,13,197),
				Vector3(443,0,252),Vector3(239,-6,344),Vector3(77,-5,318),Vector3(0,0,179)]
		6:
			grid=[Vector3(0,0,0),Vector3(0,5,-165),Vector3(0,14,-318),
				Vector3(52,22,-448),Vector3(184,30,-510),Vector3(323,27,-474),
				Vector3(427,17,-515),Vector3(510,6,-658),Vector3(661,-8,-702),
				Vector3(820,-23,-603),Vector3(860,-35,-398),Vector3(786,-40,-254),
				Vector3(635,-31,-192),Vector3(537,-21,-123),Vector3(562,-12,-5),
				Vector3(713,2,104),Vector3(743,14,236),Vector3(616,24,330),
				Vector3(427,27,295),Vector3(274,18,226),Vector3(120,6,245),Vector3(20,0,154)]
	var raw=PackedVector3Array()
	var lengths=PackedFloat32Array([0.])
	var n=grid.size()
	for i in n:
		for j in 80:
			var a=grid[i].cubic_interpolate(grid[(i+1)%n],grid[(i-1+n)%n],grid[(i+2)%n],j/80.)
			if not raw.is_empty(): lengths.append(lengths[-1]+a.distance_to(raw[-1]))
			raw.append(a)
	lengths.append(lengths[-1]+raw[-1].distance_to(raw[0]))
	raw.append(raw[0])
	var k=0
	for i in COUNT:
		var d=lengths[-1]*i/COUNT
		while lengths[k+1]<d: k+=1
		line.append(raw[k].lerp(raw[k+1],inverse_lerp(lengths[k],lengths[k+1],d))*LENGTH/lengths[-1])
	var bounds=Rect2(Vector2.ZERO,Vector2.ZERO)
	for p in line: bounds=bounds.expand(Vector2(p.x,p.z))
	center=bounds.get_center()
	scale_map=minf(172./bounds.size.x,202./bounds.size.y)
	for i in COUNT:
		var d=i*LENGTH/COUNT
		var a=point(d)-point(d-12.)
		var b=point(d+12.)-point(d)
		bends.append(-a.signed_angle_to(b,Vector3.UP)/12.)
	# Same triangle diagonal and vertices as World.pave.
	for i in COUNT:
		var t=frame(i*LENGTH/COUNT)
		left.append(t*Vector3(-8.4,0,0))
		right_edge.append(t*Vector3(8.4,0,0))

func cast(d,origin):
	var center=floori(d*COUNT/LENGTH)
	for offset in [0,1,-1,2,-2]:
		var i=posmod(center+offset,COUNT)
		var j=(i+1)%COUNT
		var hit=Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,left[i],right_edge[i],right_edge[j])
		if hit==null: hit=Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,right_edge[j],left[j],left[i])
		if hit!=null: return hit.y
	return -INF

func point(d):
	var u=fposmod(d,LENGTH)*COUNT/LENGTH
	var i=int(u)%COUNT
	return line[i].lerp(line[(i+1)%COUNT],u-floor(u))
func bend(d):
	return bends[int(fposmod(d,LENGTH)*COUNT/LENGTH)%COUNT]
func frame(d,x=0.):
	var dir=(point(d+2.)-point(d-2.)).normalized()
	var right=dir.cross(Vector3.UP).normalized()
	var b=Basis(right,right.cross(dir),-dir).rotated(dir,clampf(-bend(d)*6.,-.085,.085))
	return Transform3D(b,point(d)+b.x*x)











