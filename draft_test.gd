extends SceneTree
func _initialize():
 var road=preload("res://course.gd").new()
 var times=[]
 for offset in [6.,0.]:
  var g=preload("res://drive.gd").new(road,3,1,1)
  g.player.v=51.
  g.player.x=0.
  g.chassis.gear=5
  for i in 180:
   var leader=g.cars[1]
   leader.d=g.player.d+10.
   leader.v=g.player.v
   leader.x=offset
   g.tick(1./60,Vector3(0,1,0))
  times.append(g.player.v*3.6)
  print("lateral ",offset," speed ",times.back()," draft ",g.player.tow)
  g.cars[1].x=6.
  for i in 24:
   g.cars[1].x=6.
   g.tick(1./60,Vector3.ZERO)
  assert(g.player.tow<.01)
 assert(times[1]>times[0])
 quit()


