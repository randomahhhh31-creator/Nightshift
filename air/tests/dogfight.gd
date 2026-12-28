extends SceneTree
# How the AI fights. Two parts, both repeatable: AI against AI, and AI against scripted human
# styles. Every number is printed. dogfight.gd -- part=ai|cruise|weave|fight|flee skill=1..3 runs=4 secs=70
#   cruise  flies straight and level, never looks back
#   weave   hard turns in changing directions, no attack
#   fight   turns after the AI with a human delay and aiming error, fires, drops a decoy when warned
#   hunt    the real match start and respawns against a good pilot who stays behind the AI and manages speed
#   idle    the real match start, then straight on without defending
#   tail    like hunt, but starts 1 km behind the AI
#   flee    runs flat out and turns only when shot at
var ok=true
var g
var a
var o={"part":"","skill":"3","runs":"4","secs":"60"}
const ATTACK=["APPROACHING","PURSUING","GUN ATTACK","MISSILE ATTACK"]
const TURN=["REPOSITIONING","ENERGY RECOVERY"]
const AWAY=["DISENGAGING","RETURNING"]
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	ok=ok and value
func _initialize(): call_deferred("run")
func run():
	for x in OS.get_cmdline_user_args():
		var p=x.split("=")
		if p.size()==2: o[p[0]]=p[1]
	seed(7)
	g=preload("res://main.tscn").instantiate()
	root.add_child(g)
	if g.panel.visible: g.toggle()
	g.sams=o.has("sams")
	g.duration=100000.
	a=g.arena
	a.seekers.dice.seed=7
	g.set_physics_process(false)
	if o.part=="ai" or o.part=="": await crowd()
	for style in (["hunt","weave"] if o.part=="" else ([o.part] if o.part!="ai" else [])): await human(style)
	quit(0 if ok else 1)
func tally(t,j,foe):
	var s=t.states
	var name=a.tactics.label(j)
	s[name]=s.get(name,0)+1
	t.ticks+=1
	if j.stalled: t.stalled+=1
	if name!=t.last.get(j,""): t.changes+=1
	t.last[j]=name
	if not foe: return
	var gap=foe.position-j.position
	var dist=gap.length()
	var off=(-j.basis.z).angle_to(gap)
	t.dist+=dist
	if off<.6 and dist<2500.: t.on+=1
	if off>1.9 and (foe.linear_velocity-j.linear_velocity).dot(gap)>0. and dist>900.: t.fled+=1
	if off<.12 and dist<1250.: t.aimed+=1
	# Who holds the advantage: nose toward the other from behind its wing line
	if off<.9 and (-foe.basis.z).dot(gap)>0. and dist<2500.: t.up+=1
	if (-foe.basis.z).angle_to(-gap)<.9 and (-j.basis.z).dot(gap)<0. and dist<2500.: t.down+=1
func share(t,names):
	var n=0
	for k in names: n+=t.states.get(k,0)
	return 100.*n/maxi(1,t.ticks)
func blank(): return {"states":{},"ticks":0,"stalled":0,"changes":0,"last":{},"dist":0.,"on":0,"fled":0,"aimed":0,"up":0,"down":0}
func percent(t):
	var d={}
	for k in t.states: d[k]=snappedf(100.*t.states[k]/t.ticks,.1)
	return d
func crowd():
	while g.actors.size()<6: a.bot()
	g.restart()
	g.player.set_meta("ai",true)
	for level in [2,3]:
		a.tactics.skill=level
		g.scenario=20.
		for i in g.actors.size():
			var j=g.actors[i]
			j.set_meta("home",Vector3(2600.*cos(i*TAU/6.),1900.+i*90.,2600.*sin(i*TAU/6.)))
			a.revive(j)
			j.deaths=0
			j.kills=0
		var t=blank()
		var shots=a.shot_count
		var missiles=0
		var seen={}
		var cost=0
		for i in 60*int(o.secs):
			g.scenario+=1./60.
			var now=Time.get_ticks_usec()
			a.tick(1./60.)
			cost+=Time.get_ticks_usec()-now
			await physics_frame
			for s in a.shots:
				if s.kind in [1,2] and not seen.has(s.id):
					seen[s.id]=true
					missiles+=1
			for j in g.actors:
				if j.visible: tally(t,j,j.get_meta("mind").foe if is_instance_valid(j.get_meta("mind").foe) else null)
		var kills=0
		var deaths=0
		for j in g.actors:
			kills+=j.kills
			deaths+=j.deaths
		print("INFO AI v AI %s: rounds %d missiles %d kills %d losses %d stalled %.1f%% attack %.0f%% defend %.0f%% away %.0f%% changes/min %.0f arena %d us %s"%[a.tactics.LEVELS[level],a.shot_count-shots-missiles,missiles,kills,deaths,100.*t.stalled/t.ticks,share(t,ATTACK),share(t,["DEFENSIVE"]),share(t,AWAY),t.changes*3600./t.ticks,cost/(60*int(o.secs)),percent(t)])
		check(kills>=2,"kills at level %d"%level)
		check(deaths-kills<=2,"few unforced crashes, %d"%(deaths-kills))
		check(100.*t.stalled/t.ticks<4.,"rarely stalled")
		check(share(t,ATTACK)>45. and share(t,AWAY)<15.,"mostly attacking")
	g.player.set_meta("ai",false)
	while g.actors.size()>2:
		var j=g.actors.pop_back()
		a.selected=null
		for x in g.actors: x.get_meta("mind").foe=null
		j.free()
	for s in a.shots: s.node.queue_free()
	a.shots.clear()
func human(style):
	var level=int(o.skill)
	a.tactics.skill=level
	var p=g.player
	var ai=g.actors[1]
	p.set_meta("ai",false)
	ai.set_meta("ai",true)
	g.free_flight=false
	var start=[p.get_meta("home"),ai.get_meta("home")]
	var t=blank()
	var out={"kills":0,"deaths":0,"missiles":0,"rounds":0,"hits":0.,"first":[],"passes":0,"crash":0,"best":[],"decoyed":0}
	for s in a.sites: s.visible=g.sams
	for r in range(int(o.get("from","0")),int(o.runs)):
		g.scenario=20.
		for s in a.shots: s.node.queue_free()
		a.shots.clear()
		a.cooldown.clear()
		# Four openings: head on, AI behind, player behind, side by side
		var side=[Vector3(0,0,-4200),Vector3(400,150,1700),Vector3(-300,-100,-1500),Vector3(2600,300,0)][r%4]
		p.set_meta("home",Vector3(0,2100,3000))
		ai.set_meta("home",Vector3(0,2100,3000)+side)
		ai.set_meta("frame",r%3)
		if style in ["hunt","tail","idle"]:
			p.set_meta("home",start[0])
			ai.set_meta("home",start[1])
		a.revive(p)
		a.revive(ai)
		if style in ["hunt","idle"]: a.arrive(ai)
		if r%4==0 and style not in ["hunt","tail"]:
			ai.rotation.y=PI
			ai.linear_velocity=Vector3.BACK*205.
		p.kills=0
		p.deaths=0
		ai.kills=0
		ai.deaths=0
		ai.set_meta("next",g.scenario+2.)
		var view=[]
		var goal=Vector3.FORWARD
		var turn_at=0.
		var first=-1.
		var hp=100.
		var wait=0.
		var seen={}
		var aiming=false
		var way=Vector3.ZERO
		for i in 60*int(o.secs):
			g.scenario+=1./60.
			a.tick(1./60.)
			# The pilot. Sees the enemy a third of a second late and never aims perfectly.
			view.append([ai.position,ai.linear_velocity])
			if view.size()>20: view.pop_front()
			var old=view[0]
			var gap=old[0]+old[1]*(20./60.)-p.position
			p.throttle=1.3 if p.heat<.85 and not p.cooked and (style=="flee" or i%900<420) else 1.
			var safe=p.clearance>420.
			match style:
				"idle": goal=Vector3(0,0,-1)
				"cruise": goal=Vector3(sin(i*.0004),0,-cos(i*.0004)).normalized()
				"weave":
					if g.scenario>turn_at:
						turn_at=g.scenario+randf_range(1.2,3.6)
						goal=(-p.basis.z).rotated(Vector3.UP,randf_range(.9,2.2)*(1. if randf()<.5 else -1.))
						goal=(goal*Vector3(1,.3,1)+Vector3.UP*randf_range(-.35,.45)).normalized()
				"fight","hunt","tail":
					var lead=a.Shot.lead(p.position,p.linear_velocity,old[0]+old[1]*.33,old[1])
					goal=p.position.direction_to(lead)
					goal=(goal+Vector3(sin(i*.031),cos(i*.043),sin(i*.027))*.022).normalized()
					if (-p.basis.z).angle_to(goal)<.05 and gap.length()<1000. and a.delay<=0. and a.ammo[0]>0:
						a.weapon=0
						a.selected=ai
						a.handle("fire")
				"flee":
					goal=((p.position-ai.position)*Vector3(1,0,1)).normalized()
					if maxf(absf(p.position.x),absf(p.position.z))>9000.: goal=p.position.direction_to(Vector3(0,2000,0))
					if p.hp<60.: goal=goal.rotated(Vector3.UP,1.1*signf(sin(g.scenario*.8)))
			if style in ["hunt","tail"]:
				# Keeps the best turning speed and does not run past the target.
				var near=gap.length()
				p.brake=near<450. and p.speed>old[1].length()+25.
				if near<700. and (-p.basis.z).angle_to(gap)<.6: p.throttle=clampf(.7+(old[1].length()+(near-300.)*.12-p.speed)*.03,.1,p.throttle)
			if not safe: goal=(goal*Vector3(1,.2,1)+Vector3.UP*.5).normalized()
			elif p.position.y>4500.: goal=(goal+Vector3.DOWN*.4).normalized()
			wait-=1./60.
			if a.danger and wait<=0. and style not in ["cruise","idle"]:
				wait=1.3
				a.handle("flare" if a.missile_type==1 else "chaff")
			var plan=p.plan(goal,way)
			way=plan[1]
			p.aim=plan[0]
			p.instructor=true
			p.manual=Vector3.ZERO
			await physics_frame
			for s in a.shots:
				if s.owner==ai and not seen.has(s.id):
					seen[s.id]=true
					if s.kind==0: out.rounds+=1
					else:
						out.missiles+=1
						if first<0.: first=g.scenario-20.
			if p.visible and p.hp<hp-.01:
				out.hits+=hp-p.hp
			hp=p.hp
			if ai.visible and p.visible: tally(t,ai,p)
			if o.has("trace") and i%30==0 and ai.visible and p.visible: print("T %4.1f %-16s d %4d off %3d tail %+.1f close %+4d pace %.2f heat %.2f foe %.2f alt %d g %.1f %s"%[i/60.,a.tactics.label(ai),ai.position.distance_to(p.position),rad_to_deg((-ai.basis.z).angle_to(p.position-ai.position)),(-p.basis.z).dot(ai.position.direction_to(p.position)),(ai.linear_velocity-p.linear_velocity).dot(ai.position.direction_to(p.position)),ai.speed/a.tactics.corner(ai),ai.heat,p.speed/a.tactics.corner(p),ai.position.y,ai.gs,ai.get_meta("mind").why])
			var now=ai.visible and p.visible and (-ai.basis.z).angle_to(p.position-ai.position)<.12 and ai.position.distance_to(p.position)<1250.
			if now and not aiming:
				out.passes+=1
				if first<0.: first=g.scenario-20.
			aiming=now
		out.kills+=ai.kills
		out.deaths+=ai.deaths
		out.first.append(snappedf(first,.1))
	var minutes=t.ticks/3600.
	print("INFO %s v %s: AI kills %d losses %d in %.1f min | per min: gun passes %.1f rounds %.0f missiles %.1f damage dealt %.0f | first threat s %s | nose on target %.0f%% guns aimed %.0f%% chasing %.0f%% chased %.0f%% fled %.0f%% attack %.0f%% turn %.0f%% defend %.0f%% away %.0f%% changes %.0f mean range %.0f m\n     %s"%[a.tactics.LEVELS[level],style,out.kills,out.deaths,minutes,out.passes/minutes,out.rounds/minutes,out.missiles/minutes,out.hits/minutes,out.first,100.*t.on/t.ticks,100.*t.aimed/t.ticks,100.*t.up/t.ticks,100.*t.down/t.ticks,100.*t.fled/t.ticks,share(t,ATTACK),share(t,TURN),share(t,["DEFENSIVE"]),share(t,AWAY),t.changes/minutes,t.dist/t.ticks,percent(t)])
	if level==3:
		check((out.passes+out.missiles)/minutes>=1.5,"%s: %.1f attacks a minute"%[style,(out.passes+out.missiles)/minutes])
		if style!="tail": check(out.kills>out.deaths,"%s: wins more than it loses"%style)
		check(100.*t.fled/t.ticks<20. and share(t,AWAY)<12. and share(t,["DEFENSIVE"])<35.,"%s: does not run away"%style)
