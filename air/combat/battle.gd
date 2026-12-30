extends RefCounted
# A fight built by the player: who flies what, on which side, from which position. Solo only.
# Teams: 1 is the player and allies, 2 the enemies.
const Stores=preload("res://combat/stores.gd")
const FILE="user://battle.cfg"
enum {MERGE,ADVANTAGE,DISADVANTAGE,PARALLEL,RUNWAY}
const STARTS=["HEAD ON","BEHIND THEM","THEY ARE BEHIND YOU","SIDE BY SIDE","FROM THE RUNWAY"]
const RULES=["ANYTHING","CANNON ONLY","HEAT ONLY","RADAR ONLY"]
const KEYS=["frame","kit","foe","foe_kit","ally","ally_kit","foes","allies","skill","rule","start","height","gap","respawn","sams","rearm","seconds","sky","idle"]
# Frame -1 mixes aircraft. Kit -1 takes the usual one.
var frame=0
var kit=0
var foe=1
var foe_kit=-1
var ally=0
var ally_kit=-1
var foes=1
var allies=0
var skill=2
var rule=0
var start=MERGE
var height=2000.
var gap=4000.
var respawn=true
var sams=false
var rearm=true
var seconds=0. # 0 has no limit
var sky=-1
var idle=false # Targets fly along and defend, but do not attack
var won=0 # 1 won, 2 lost
# Name, note, then what differs from the values above.
const PRESETS=[
	["PROPELLER DUEL","Two classic fighters, guns only.",{"frame":12,"foe":14,"rule":1,"height":1800.,"gap":2200.}],
	["TURN FIGHT","A light turner against an energy fighter.",{"frame":15,"foe":12,"rule":1,"height":1500.,"gap":2000.}],
	["PROPELLER MELEE","Four against four, guns only.",{"frame":13,"foe":14,"ally":-2,"allies":3,"foes":4,"rule":1,"height":2000.,"gap":2600.}],
	["EARLY JETS","Straight wings and swept wings, cannon only.",{"frame":11,"foe":2,"rule":1,"height":2600.,"gap":3000.}],
	["MISSILE AGE","The first missiles. Get behind them.",{"frame":10,"foe":9,"height":2600.,"gap":4500.}],
	["MODERN DUEL","Two dogfighters with everything on board.",{"frame":0,"foe":8,"height":2600.,"gap":5000.}],
	["AGAINST STEALTH","They see you first. Close in.",{"frame":8,"foe":3,"height":3200.,"gap":7500.}],
	["STEALTH HUNT","You see them first. Four of them.",{"frame":3,"foe":1,"foes":4,"height":3500.,"gap":8500.}],
	["ONE AGAINST FIVE","Survive.",{"frame":5,"foe":10,"foes":5,"height":2600.,"gap":5000.}],
	["ALL GENERATIONS","Everyone at once, mixed aircraft.",{"frame":0,"foe":-1,"ally":-1,"allies":4,"foes":5,"height":2400.,"gap":4500.}],
	["DECOY PRACTICE","They keep firing heat missiles from behind. Practice the window.",{"frame":0,"foe":1,"foes":1,"rule":2,"start":DISADVANTAGE,"gap":2400.,"height":2600.,"skill":2}],
	["MISSILE RANGE","Targets that fly along and defend. Try every weapon.",{"frame":7,"foe":1,"foes":3,"idle":true,"start":ADVANTAGE,"gap":3000.,"height":2600.,"skill":3}]]
func preset(i):
	var fresh=get_script().new()
	for k in KEYS: set(k,PRESETS[i][2].get(k,fresh.get(k)))
	kit=0
func read():
	var cfg=ConfigFile.new()
	if cfg.load(FILE)!=OK: return
	var plain=get_script().new()
	for k in KEYS:
		var v=cfg.get_value("battle",k,get(k))
		if typeof(v)==typeof(get(k)) or (v is int and get(k) is float): set(k,v)
	tidy(plain)
func tidy(_plain=null):
	var top=load("res://flight/jet.gd").FRAMES.size()-1
	frame=clampi(frame,0,top)
	foe=clampi(foe,-1,top)
	ally=clampi(ally,-2,top)
	foes=clampi(foes,1,11)
	allies=clampi(allies,0,11-foes)
	skill=clampi(skill,1,3)
	rule=clampi(rule,0,3)
	start=clampi(start,0,4)
	height=clampf(height,600.,6000.)
	gap=clampf(gap,800.,9000.)
	seconds=clampf(seconds,0.,3600.)
	sky=clampi(sky,-1,4)
func write():
	var cfg=ConfigFile.new()
	for k in KEYS: cfg.set_value("battle",k,get(k))
	cfg.save(FILE)
# A kit that follows the rule, for this aircraft.
func fitting(f,k):
	if k<0: k=Stores.GUNS if f.propeller else 0
	if rule>0: k=(k&~7)|[0,Stores.GUNS,Stores.HEAT,Stores.RADAR][rule]
	return Stores.clean(f,k)
# Aircraft of about the same age as the player's, so mixed fights stay a contest.
func pick(g,i,choice):
	if choice>=0: return choice
	if choice==-2: return frame
	return (i*7+3)%g.Jet.FRAMES.size()
func begin(g):
	won=0
	g.battle=self
	g.respawns=respawn
	g.rearm=rearm
	g.sams=sams
	g.duration=seconds if seconds>0. else 1e9
	g.arena.active_ai=true
	g.arena.tactics.skill=skill
	if sky>=0: g.weather.sky=sky
	while g.actors.size()<1+foes+allies: g.arena.bot()
	for i in g.actors.size():
		var j=g.actors[i]
		var friend=i<=allies
		j.team=1 if friend else 2
		var used=i<1+foes+allies
		j.set_meta("spare",not used)
		if i==0:
			g.airframe=frame
			equip(g,j,frame,kit)
		elif used:
			equip(g,j,pick(g,i,ally if friend else foe),ally_kit if friend else foe_kit)
			j.callsign=("ESCORT " if friend else "VIPER ")+str(i if friend else i-allies)
			if idle and not friend: j.set_meta("skill",0)
			elif j.has_meta("skill"): j.remove_meta("skill")
	g.free_flight=false
	g.restart()
	if g.panel.visible: g.toggle()
func equip(g,j,id,k):
	j.set_meta("frame",id)
	if j.frame_id!=id: g.refit(j,id)
	j.set_meta("kit",fitting(j.frame,k))
# Where an aircraft starts, and starts again after it was lost.
func place(g,j):
	var i=g.actors.find(j)
	if start==RUNWAY and i==0: return
	var friend=j.team==1
	var row=i if friend else i-allies-1
	var side=(row+1)/2*(1 if row%2 else -1)*180.
	var ahead=Vector3(side,row*35.,row*60.)
	var face=0.
	if not friend:
		ahead=Vector3(side,0,-gap-row*60.)
		if start==MERGE: face=PI
		elif start==DISADVANTAGE: ahead.z=gap+row*60.
		elif start==PARALLEL: ahead=Vector3(gap*.5+absf(side),0,0)
	var from=g.player.position if g.scenario>1. and g.player.visible and not j==g.player else Vector3(0,height,5200)
	if g.scenario>1. and not friend and g.player.visible:
		# Later arrivals come in ahead of the player and facing them.
		var way=(-g.player.basis.z*Vector3(1,0,1)).normalized() if absf(g.player.basis.z.y)<.95 else Vector3.FORWARD
		if maxf(absf(from.x+way.x*gap),absf(from.z+way.z*gap))>10500.: way=(-from*Vector3(1,0,1)).normalized()
		ahead=way*gap+way.cross(Vector3.UP)*side
		face=atan2(way.x,way.z)
	j.position=from+ahead
	j.position.y=maxf(clampf(from.y,900.,5200.)+(ahead.y if friend else row*40.),g.terrain.ground(j.position.x,j.position.z)+500.)
	j.rotation=Vector3(0,face,0)
	j.linear_velocity=-j.basis.z*g.arena.cruise(j)
	j.speed=j.linear_velocity.length()
	j.aim=-j.basis.z
	j.reset_physics_interpolation()
	if j==g.player: g.pilot.spawn_reset(j)
# Without respawns the last side flying wins.
func judge(g):
	if respawn or won or g.arena.ended: return
	var left=[0,0,0]
	for j in g.actors:
		if j.visible and not j.get_meta("spare",false): left[j.team]+=1
	if left[2] and g.player.visible: return
	won=1 if not left[2] else 2
	g.arena.ended=true
	g.arena.say("ENEMIES DOWN   /   YOU WIN" if won==1 else "SHOT DOWN   /   ROUND LOST")
