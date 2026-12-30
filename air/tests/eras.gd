extends SceneTree
# AI behaviour with every kind of aircraft, and whether difficulty makes a difference.
# Args: part=<name below> secs=60 seed=1. Without part all run one after another.
# Name, player side frame, enemy frame, aircraft each side, rule, level of each side
const FIGHTS={
	"props":[12,14,3,1,3,3],"turners":[15,13,3,1,3,3],"early":[11,10,3,1,3,3],"first_missiles":[9,10,3,0,3,3],
	"modern":[0,8,3,0,3,3],"stealth":[3,5,3,0,3,3],"mixed_age":[3,9,3,0,3,3],"heavy":[7,1,3,0,3,3],
	"level_guns":[12,12,3,1,3,1],"level_missiles":[0,0,3,0,3,1]}
const ATTACK=["APPROACHING","PURSUING","GUN ATTACK","MISSILE ATTACK"]
const AWAY=["DISENGAGING","RETURNING"]
var ok=true
var variant=1
var fixed=0.
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	var o={"part":"","secs":"60","seed":"1","gap":"0"}
	for x in OS.get_cmdline_user_args():
		var p=x.split("=")
		if p.size()==2: o[p[0]]=p[1]
	variant=int(o.seed)
	fixed=float(o.gap)
	seed(variant)
	var g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	for name in FIGHTS:
		if o.part=="" or o.part==name: await fight(g,name,FIGHTS[name],int(o.secs))
	quit(0 if ok else 1)
func fight(g,name,set_up,secs):
	var a=g.arena
	var plan=g.plan
	g.solo(true)
	plan.preset(5)
	plan.frame=set_up[0]
	plan.foe=set_up[1]
	plan.ally=-2
	plan.allies=set_up[2]-1
	plan.foes=set_up[2]
	plan.rule=set_up[3]
	plan.gap=fixed if fixed>0. else 2600.+137.*variant
	plan.respawn=true
	plan.begin(g)
	g.set_physics_process(false)
	g.player.set_meta("ai",true)
	for j in g.actors: j.set_meta("skill",set_up[4] if j.team==1 else set_up[5])
	var n=0
	var states={}
	var stalled=0
	var seen={}
	var missiles={}
	var low=0
	var stuck={}
	for i in 60*secs:
		g.scenario+=1./60.
		a.tick(1./60.)
		await physics_frame
		for s in a.shots:
			if s.kind in [1,2] and not seen.has(s.id):
				seen[s.id]=true
				missiles[s.m.title]=missiles.get(s.m.title,0)+1
		for j in g.actors:
			if not j.visible or j.get_meta("spare",false): continue
			n+=1
			var word=a.tactics.label(j)
			states[word]=states.get(word,0)+1
			if j.stalled:
				if range(1,7).all(func(k): return j.hull.part[k]>.5): stalled+=1 # A broken one may tumble
				stuck[j]=stuck.get(j,0)+1
				if stuck[j]==240: print("INFO %s stalled for 4 s at %.0f m/s, aoa %.0f, sink %.0f, height %.0f, throttle %.2f, spool %.2f, parts %s, flags %d, state %s"%[j.frame.title,j.speed,rad_to_deg(j.aoa),j.linear_velocity.y,j.position.y-g.terrain.ground(j.position.x,j.position.z),j.throttle,j.spool,Array(j.hull.part).map(func(x): return snappedf(x,.1)),j.hull.flags,word])
			else: stuck.erase(j)
			if j.speed<j.frame.stall_speed()*.9: low+=1
	var kills=[0,0,0]
	var deaths=[0,0,0]
	for j in g.actors:
		kills[j.team]+=j.kills
		deaths[j.team]+=j.deaths
	var share=func(names):
		var c=0
		for k in names: c+=states.get(k,0)
		return 100.*c/maxi(1,n)
	var crashed=deaths[1]+deaths[2]-kills[1]-kills[2]
	print("INFO %s: %s %d kills, %s %d kills, own crashes %d, missiles %s, attack %.0f%% defend %.0f%% away %.0f%% stalled %.1f%% slow %.1f%%"%[name,g.Jet.FRAMES[set_up[0]].title,kills[1],g.Jet.FRAMES[set_up[1]].title,kills[2],crashed,missiles,share.call(ATTACK),share.call(["DEFENSIVE"]),share.call(AWAY),100.*stalled/maxi(1,n),100.*low/maxi(1,n)])
	check(kills[1]+kills[2]>=2,"%s: %d kills"%[name,kills[1]+kills[2]])
	check(share.call(ATTACK)>45. and share.call(AWAY)<15.,"%s: mostly attacking"%name)
	check(crashed<=2 and 100.*stalled/maxi(1,n)<5.,"%s: stays in control"%name)
	if set_up[4]!=set_up[5]: check(kills[1]>kills[2],"%s: aces beat cadets %d to %d"%[name,kills[1],kills[2]])
	g.set_physics_process(true)
	g.player.set_meta("ai",false)
