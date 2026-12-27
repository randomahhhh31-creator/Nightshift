extends SceneTree
const Drive=preload("res://drive.gd")
var road=preload("res://course.gd").new()
func _initialize():
 for speed in [25.,45.,65.]:
  for hold in [6,12,21]:
   var g=Drive.new(road,3,0,1)
   var a=g.chassis
   g.player.v=speed
   a.gear=2 if speed<30 else (4 if speed<50 else 6)
   var peak=0.
   var hit=false
   for i in 60:
    g.tick(1./60,Vector3(float(i<hold),1.,0.))
    peak=maxf(peak,absf(rad_to_deg(a.beta)))
    hit=hit or g.player.hit>0.
   print("%3dkph %2d frames: offset %.2f yaw %.1f peak slip %.1f wall "%[speed*3.6,hold,g.player.x,rad_to_deg(a.yaw),peak],hit)
 for hold in [0,12,18,24,32]:
  var g=Drive.new(road,3,0,1)
  g.player.v=33.
  g.chassis.gear=2
  var peak=0.
  for i in 55:
   var turn=1. if i<19 else (-1. if i<40 else 0.)
   g.tick(1./60,Vector3(turn,0.,float(i<hold)))
   peak=maxf(peak,absf(rad_to_deg(g.chassis.beta)))
  print("hand ",hold," peak %.1f end %.1f wall "%[peak,rad_to_deg(g.chassis.beta)],g.player.hit>0.)
 for model in [3,0,1,2,4]:
  var g=Drive.new(road,mini(3,model),12 if model==4 else 0,1)
  var keys=Vector3.ZERO
  var hits=0
  var peak=0.
  for i in 5400:
   if i%6==0:
    var wanted=preload("res://bench.gd").test_input(g)
    var delta=wanted.x-g.chassis.wheel_input
    keys.x=signf(wanted.x) if delta*signf(wanted.x)>-.06 and absf(wanted.x)>.085 else 0.
    keys.y=signf(wanted.y) if absf(wanted.y)>.24 else 0.
   g.tick(1./60,keys)
   if g.player.hit>.27: hits+=1
   peak=maxf(peak,absf(g.player.x))
   if g.player.place or absf(g.chassis.yaw)>1.: break
  print("KEYS ",model," time %.2f walls %d x %.2f distance %.2f"%[g.player.finish,hits,peak,g.player.d])
 var rev=Drive.new(road,3,0,1)
 for i in 120: rev.tick(1./60,Vector3(0,-1,0))
 assert(rev.player.v< -4. and rev.chassis.gear==-1)
 for i in 230: rev.tick(1./60,Vector3(0,1,0))
 assert(rev.player.v>10. and rev.chassis.gear>0)
 print("Reverse and drive passed")
 quit()




