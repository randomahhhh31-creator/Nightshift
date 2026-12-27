extends SceneTree
const Drive=preload("res://drive.gd")
var road=preload("res://course.gd").new()
func _initialize():
 
 for throttle in [0.,.65,1.]:
  for duration in [5,9,15]:
   var g=Drive.new(road,3,0,1)
   var a=g.chassis
   g.player.d=455.
   a.height=road.point(455.).y
   g.player.v=37.
   a.gear=3
   var peak=0.
   var hit=false
   var samples=""
   for i in 180:
    var steer=1. if i<23 else (-1. if a.beta>.27 or (i>88 and i<121) else 0.)
    var gas=throttle if i>=15 else 1.
    if i>98: gas=0.
    g.tick(1./60,Vector3(steer,gas,float(i>=10 and i<10+duration)))
    if g.player.hit>0.:
     hit=true
     break
    peak=maxf(peak,absf(rad_to_deg(a.beta)))
    if i%15==14: samples+=" %d/%d/%d"%[rad_to_deg(a.beta),g.player.x,a.speed]
    if g.player.hit>0.:
     hit=true
     break
   print("gas ",throttle," tap ",duration," peak %.1f slide %.0f "%[peak,a.slide_best],hit,samples)
 quit()








