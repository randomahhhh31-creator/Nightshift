extends RefCounted
# Shared by the pilot, guests, the host and the AI, so everyone agrees where to aim.
# Shells fall at three times normal gravity. That makes the drop visible at arcade gun range.
# Speed, range and spread belong to the gun, see combat/guns.
const TUNE=preload("res://tuning/weapons.tres")
static var FALL=TUNE.shell_drop
# Where to point the gun so that a shell meets the target. Accounts for both velocities, the
# target's turn and shell drop.
static func lead(gun,from,velocity,target,target_velocity,target_accel=Vector3.ZERO):
	var gap=target-from
	var drift=target_velocity-velocity
	var bend=target_accel.limit_length(90.)*.5+Vector3.UP*FALL*.5
	var t=gap.length()/gun.muzzle_speed
	for i in 3: t=(gap+drift*t+bend*t*t).length()/gun.muzzle_speed
	t=minf(t,gun.life)
	return from+gap+drift*t+bend*t*t
static func aim_point(shooter,target,gun=null):
	var u=target.linear_velocity if target is RigidBody3D else Vector3.ZERO
	var a=target.accel if target is RigidBody3D else Vector3.ZERO
	return lead(gun if gun else shooter.stores.main_gun(),shooter.position,shooter.linear_velocity,target.position,u,a)
# A small pull toward the lead point once the pilot is nearly on it. It never does the whole job.
static func assist(shooter,target,gun=null):
	var dir=-shooter.basis.z
	if not is_instance_valid(target) or not target.visible: return dir
	var ideal=shooter.position.direction_to(aim_point(shooter,target,gun))
	return dir.slerp(ideal,.7*(1.-smoothstep(.022,.045,dir.angle_to(ideal))))
# Repeatable spread from the shot number, in thousandths of a radian.
static func scatter(dir,index,spread):
	var a=fmod(index*2.39996,TAU)
	var r=spread*.001*sqrt(fmod(index*.618034,1.))
	var side=dir.cross(Vector3.UP).normalized() if absf(dir.y)<.99 else Vector3.RIGHT
	return (dir+(side*cos(a)+side.cross(dir)*sin(a))*r).normalized()
# Which part a path from a to b strikes, or -1. Both points are in the target's own frame, so
# the target's motion during the tick must already be removed. Margin is arcade generosity.
static func strike(boxes,a,b,margin):
	var best=-1
	var score=1.
	for i in boxes.size():
		var box=boxes[i]
		var c=box.get_center()
		var half=box.size*.5+Vector3.ONE*margin
		var d=(Geometry3D.get_closest_point_to_segment(c,a,b)-c).abs()/half
		var far=maxf(d.x,maxf(d.y,d.z))
		if far<score:
			score=far
			best=i
	return best
