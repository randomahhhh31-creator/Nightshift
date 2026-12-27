extends SceneTree
const Drive=preload("res://drive.gd")
func _initialize():
 var r=preload("res://course.gd").new(5)
 print(r.center)
 for i in range(0,4320,360): print(i," ",r.point(i))
 for offset in [0.,.88]:
  var g=Drive.new(r,3,1,1)
  var a=g.player
  var b=g.cars[1]
  a.v=48.
  b.v=22.
  var momentum=1240.*a.v+1010.*b.v
  g.resolve_pair(a,b,Vector2(offset,-4.))
  print("speeds ",a.v," ",b.v," yaw ",g.chassis.rate," dents ",a.dents," ",b.dents)
  assert(absf(momentum-1240.*a.v-1010.*b.v)<.02 and a.dents.size()>0 and b.dents.size()>0 and a.v<b.v)
  if offset: assert(absf(g.chassis.rate)>.01)
 quit()
