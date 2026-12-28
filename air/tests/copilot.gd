extends "res://flight/pilot.gd"
# The normal pilot and camera with the AI's hands on the controls. For demos and timing only.
func tick(g,dt):
	var j=g.player
	j.instructor=true
	j.manual=Vector3.ZERO
	manual_mode=false
	free=false
	var a=g.arena
	a.tactics.step(a,j,dt)
	align_to(j.aim)
	dry=clampf(j.throttle,0.,1.)
	jolt=maxf(jolt,0.)
