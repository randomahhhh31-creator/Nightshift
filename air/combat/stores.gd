extends RefCounted
# What one aircraft carries. The kit is the pilot's choice packed in 15 bits: the mix, then one
# weapon of each kind. Kit and airframe together decide what hangs on every station, so the
# network only needs the kit and one bit per station.
const Arsenal=preload("res://combat/arsenal.gd")
const TUNE=preload("res://tuning/weapons.tres")
enum {MIXED,GUNS,HEAT,RADAR,STRIKE}
const MIXES=["MIXED","CANNON ONLY","HEAT ONLY","RADAR ONLY","STRIKE"]
var frame
var hull
var kit=0
var rack=PackedByteArray() # Weapon number on each station
var loaded=0 # One bit per station
var rounds=[0,0] # Machine guns and cannon
var gun_cool=[0.,0.] # Until the next shell of each
var turns=[0,0] # Shells fired by each kind. Decides whose barrel is next
var gun_mode=0 # GUN_MODES index
var shown=0. # Seconds a stealth aircraft can still be found after its bay was open
var decoys=[10,10]
var wait=0. # Until the next station is reloaded
var decoy_wait=0.
var gun_wait=[0.,0.]
var bay=0. # Doors, 0 closed to 1 open
var bay_open=0. # Seconds they still have to stay open
var release=null # Weapon waiting for the doors: [slot, target]
const GUN_MODES=["ALL GUNS","FIRST","SECOND"]
func gun(i): return frame.cannon if i else frame.gun
func barrels(i): return frame.cannon_at if i else frame.gun_at
func magazine(i): return (frame.cannon_rounds if i else frame.gun_rounds) if gun(i) else 0
# Which of the two fire. With one kind on board there is nothing to choose.
func picks():
	if not frame.gun: return [1]
	if not frame.cannon: return [0]
	return [[0,1],[0],[1]][gun_mode]
# The gun the aiming marks are drawn for: the heavier one that still has shells.
func main_gun():
	var list=picks()
	return gun(1 if list.has(1) and (rounds[1]>0 or not list.has(0)) else list[0])
func gun_name():
	var list=picks()
	return gun(list[0]).title if list.size()<2 else gun(0).title+" + "+gun(1).title
# Each kind goes round its own barrels. A shared count sent both kinds to the same side.
func barrel(i): return barrels(i)[posmod(turns[i]-1,barrels(i).size())]
func glows(i): return posmod(turns[i]-1,gun(i).tracer_every)==0
func gun_pause(i): return gun(i).delay/barrels(i).size()
static func pack(mix,heat,radar,bomb): return mix|heat<<3|radar<<7|bomb<<11
static func part(k,i): return k&7 if i==0 else (k>>(i*4-1))&15
# Replaces anything this aircraft cannot carry, whoever asked for it.
static func clean(f,k):
	var picks=[clampi(part(k,0),0,MIXES.size()-1),0,0,0]
	for i in [1,2,3]:
		var fits=f.choices(i)
		picks[i]=part(k,i) if part(k,i) in fits else (fits[0] if fits else 0)
	return pack(picks[0],picks[1],picks[2],picks[3])
static func fill(f,k):
	var mix=part(k,0)
	var out=PackedByteArray()
	for s in f.stations:
		var order=[[s.usual,1,3],[],[1],[2],[3,1]][mix]
		var id=0
		for slot in order:
			if s.takes(slot) and part(k,slot)>0:
				id=part(k,slot)
				break
		out.append(id)
	return out
func fit(f,h,k=0):
	frame=f
	hull=h
	kit=clean(f,k)
	rack=fill(f,kit)
	refill()
func refill():
	loaded=0
	for i in rack.size():
		if rack[i] and usable(i): loaded|=1<<i
	rounds=[magazine(0),magazine(1)]
	gun_cool=[0.,0.]
	shown=0.
	decoys=[frame.flares,frame.chaff]
	wait=0.
	release=null
func usable(i): return not hull or not hull.lost(frame.stations[i].part())
func has(i): return bool(loaded&(1<<i)) and usable(i)
func kind(slot): return part(kit,slot)
func missile(slot): return Arsenal.get_one(part(kit,slot)) if slot else null
func count(slot):
	if slot==0: return picks().reduce(func(sum,i): return sum+rounds[i],0)
	var n=0
	for i in rack.size():
		if has(i) and Arsenal.slot(rack[i])==slot: n+=1
	return n
func room(slot): # How many it can carry
	if slot==0: return picks().reduce(func(sum,i): return sum+magazine(i),0)
	var n=0
	for id in rack:
		if Arsenal.slot(id)==slot: n+=1
	return n
func counts(): return [count(0),count(1),count(2),count(3)]
func rooms(): return [room(0),room(1),room(2),room(3)]
func full(): return counts()==rooms() and rounds==[magazine(0),magazine(1)] and decoys==[frame.flares,frame.chaff]
# The station that fires next: outermost first, sides taking turns.
func next(slot):
	var best=-1
	var far=-1.
	var left=0
	for i in rack.size():
		if not has(i) or Arsenal.slot(rack[i])!=slot: continue
		var x=frame.stations[i].at.x
		left+=-1 if x<0. else 1
	for i in rack.size():
		if not has(i) or Arsenal.slot(rack[i])!=slot: continue
		var x=frame.stations[i].at.x
		var rank=absf(x)+(.5 if x*left>0. else 0.)+(20. if frame.stations[i].mount!=3 else 0.)
		if rank>far:
			far=rank
			best=i
	return best
func take(i): loaded&=~(1<<i)
func empty(slot):
	if slot==0: rounds=[0,0]
	for i in rack.size():
		if Arsenal.slot(rack[i])==slot: take(i)
# Distance beyond which nobody finds this aircraft. Ordinary aircraft have no such limit.
func veil(): return frame.stealth_range if frame.stealth_range>0. and shown<=0. else INF
func reveal(): shown=TUNE.stealth_exposed
# External weapons are easy to see on radar. A stealth aircraft keeps its advantage only with the bays shut.
func echo():
	var sign=frame.radar_sign
	if shown>0. and frame.stealth_range>0.: return 1.
	if sign>=.8: return sign
	for i in rack.size():
		if has(i) and frame.stations[i].mount!=3: sign+=.12
	return minf(1.,sign+.3*bay)
func burden():
	var n=0
	for i in rack.size(): n+=int(has(i) and frame.stations[i].mount!=3)
	return n*TUNE.store_drag
# Runs every tick on every computer: doors, how long the aircraft stays visible, and the guns' own rhythm.
func doors(dt):
	for i in 2: gun_cool[i]=maxf(gun_cool[i]-dt,-dt)
	shown=maxf(0.,shown-dt)
	bay_open=maxf(0.,bay_open-dt)
	bay=move_toward(bay,1. if bay_open>0. or release else 0.,dt/TUNE.bay_seconds)
	if bay>.05: reveal()
# True once the gun is ready again, and starts the next pause. Half a tick of slack keeps both ends in step.
func trigger(i):
	if rounds[i]<=0 or gun_cool[i]>.008: return false
	rounds[i]-=1
	turns[i]+=1
	gun_cool[i]+=gun_pause(i)
	return true
# Slow reloads in flight, so a fight can go on. Host only. Zero turns them off.
func tick(dt,rearm=true):
	for i in rack.size():
		if loaded&(1<<i) and not usable(i): take(i)
	if not rearm: return
	for i in 2:
		if rounds[i]>0 or not magazine(i) or TUNE.cannon_rearm_seconds<=0.: continue
		gun_wait[i]+=dt
		if gun_wait[i]>TUNE.cannon_rearm_seconds:
			rounds[i]=magazine(i)
			gun_wait[i]=0.
	if TUNE.rearm_seconds>0.:
		for i in rack.size():
			if rack[i] and not has(i) and usable(i):
				wait+=dt
				if wait>=TUNE.rearm_seconds:
					wait=0.
					loaded|=1<<i
				break
	if TUNE.decoy_rearm_seconds>0. and (decoys[0]<frame.flares or decoys[1]<frame.chaff):
		decoy_wait+=dt
		if decoy_wait>=TUNE.decoy_rearm_seconds:
			decoy_wait=0.
			decoys=[mini(frame.flares,decoys[0]+1),mini(frame.chaff,decoys[1]+1)]
