extends SceneTree
const Course=preload("res://course.gd")
const Drive=preload("res://drive.gd")
const Bench=preload("res://bench.gd")
func _initialize():
 for track in range(Course.NAMES.size()):
  for model in 4:
   var r=preload("res://course.gd").new(track)
   var g=Drive.new(r,model,12,1)
   var hits=0
   var peak=0.
   var maxv=0.
   var last=false
   var keys=Vector3.ZERO
   var hundred=0.
   var two=0.
   for i in 8400:
    if i%6==0:
     var wanted=Bench.test_input(g,1.18)
     var delta=wanted.x-g.chassis.wheel_input
     keys.x=signf(wanted.x) if delta*signf(wanted.x)>-.06 and absf(wanted.x)>.085 else 0.
     keys.y=signf(wanted.y) if absf(wanted.y)>.24 else 0.
    g.tick(1./60,keys)
    if g.player.hit>.26 and not last: hits+=1
    last=g.player.hit>0.
    if g.chassis.speed*3.6>=100 and not hundred: hundred=g.clock
    if g.chassis.speed*3.6>=200 and not two: two=g.clock
    maxv=maxf(maxv,g.chassis.speed)
    peak=maxf(peak,absf(g.player.x))
    if g.finished==13: break
   print(model," ",r.NAMES[track]," time %.2f walls %d max x %.2f dist %.1f 100 %.2f 200 %.2f peak %.1f finished %d rank %d"%[g.player.finish,hits,peak,g.player.d,hundred,two,maxv*3.6,g.finished,g.player.place])
 quit()






