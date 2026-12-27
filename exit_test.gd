extends SceneTree
const Drive=preload("res://drive.gd")
func _initialize():
 var road=preload("res://course.gd").new(4)
 for model in 4:
  for method in ["lift","counter"]:
   var g=Drive.new(road,model,0,1)
   var c=g.player
   var a=g.chassis
   c.d=230.
   c.v=41.
   a.gear=3
   var peak=0.
   var hit=false
   var recovered=0.
   for i in 132:
    var steer=1. if i<25 else 0.
    var gas=1.
    if i>57:
     if method=="lift": gas=0.
     elif a.beta>.045: steer=-1.
    g.tick(1./60,Vector3(steer,gas,float(i>=11 and i<19)))
    if c.hit>0.:
     hit=true
     break
    peak=maxf(peak,absf(rad_to_deg(a.beta)))
    if i>57 and absf(a.beta)<.045 and a.breakaway<.05:
     recovered=(i-57)/60.
     break
   print(model," ",method," peak %.1f exit %.2f hit "%[peak,recovered],hit)
 quit()
