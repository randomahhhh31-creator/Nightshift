extends "res://guest_motion.gd"
# Prediction for direct rooms. History holds one entry per simulation tick, including gear and
# recovery commands, so a replay from the host's state repeats exactly what the driver did.
func _init():
	max_replay=26
	max_age=.44
func advance(sim,entry,correct):
	var keys=entry
	if entry is Vector4:
		keys=Vector3(entry.x,entry.y,entry.z)
		if entry.w>0.: command(sim,sim.player,int(entry.w))
	super.advance(sim,keys,correct)
const COMMANDS=[0,KEY_F,KEY_G,KEY_E,KEY_Q]
static func command(sim,c,index):
	if index<1 or index>=COMMANDS.size() or c.place: return
	match COMMANDS[index]:
		KEY_F: sim.recover(c)
		KEY_G: c.motor.automatic=not c.motor.automatic
		KEY_E,KEY_Q:
			if not c.motor.automatic: c.motor.shift(1 if index==3 else -1)
# Moves the guest's clock by whole ticks. The next correction absorbs the step visually.
func slip(sim,ticks):
	if not history: return
	sim.clock+=ticks*DT
	for i in absi(ticks):
		if ticks>0: history.append(Vector4(history[-1].x,history[-1].y,history[-1].z,0.))
		elif history.size()>1: history.pop_back()
	while history.size()>max_replay: history.pop_front()
var own_error=0. # How far the last snapshot moved the driver's own car, in metres.
func reconcile(sim,stamp,final):
	super.reconcile(sim,stamp,final)
	if not final: own_error=errors[sim.player.id].length()
