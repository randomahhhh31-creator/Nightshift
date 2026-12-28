extends RefCounted
# How missiles follow, lose and find a target again. Host and solo only. Every number here is
# made up for play and says nothing about real equipment.
#
# A decoy never guarantees an escape. Each one gives a chance, from the kind of missile, the
# distance, the direction it comes from and what the pilot is doing at that moment. A fooled
# missile follows the decoy for a moment, then looks for the aircraft again.
const HEAT={"title":"ADDER","fool":[.46,.02],"again":.34,"cone":1.05,"nerve":[1.2,2.]}
const RADAR={"title":"PIKE","fool":[.02,.36],"again":.42,"cone":.85,"nerve":[1.3,2.2]}
const GROUND={"title":"MANTIS","fool":[.02,.43],"again":.30,"cone":.95,"nerve":[1.5,2.4]}
const WAIT=.6 # Seconds between two decoys of one kind
enum {FOOLED,LOST,FOUND,THEIRS_FOOLED,THEIRS_LOST,THEIRS_FOUND}
const TEXT=["MISSILE DECOYED","MISSILE LOST TRACK","MISSILE TRACKING AGAIN","YOUR MISSILE   /   DECOYED","YOUR MISSILE   /   LOST TARGET","YOUR MISSILE   /   TRACKING AGAIN"]
var a
var dice=RandomNumberGenerator.new()
func profile(s): return GROUND if s.owner in a.sites else (HEAT if s.kind==1 else RADAR)
# Chance that one decoy (0 flare, 1 chaff) fools this missile right now.
func chance(s,j,what):
	var p=profile(s).fool[what]
	var gap=s.node.position-j.position
	var far=gap.length()
	var from=gap/maxf(far,1.)
	p*=lerpf(.45,1.,smoothstep(150.,600.,far))*lerpf(1.,.6,smoothstep(2200.,4200.,far))
	if s.kind==1:
		# A hot engine drowns the flares. Seen from the front there is less of it to see.
		p*=.26 if j.spool>1.06 else lerpf(1.3,1.,smoothstep(.35,.8,j.spool))
		p*=lerpf(.85,1.2,smoothstep(-.4,.6,from.dot(-j.basis.z)))
	else:
		# Crossing the beam hides the aircraft in its own chaff.
		p*=lerpf(1.45,.7,smoothstep(.25,.8,absf(from.dot(j.linear_velocity.normalized()))))
	if absf(j.gs)>5.: p*=1.2
	return clampf(p*pow(.85,s.fooled),0.,.85)
func pop(j,what):
	var spent=j.get_meta("spent",[0,0])
	spent[what]+=1
	j.set_meta("spent",spent)
	a.spill(j,what)
	for s in a.shots:
		if s.kind not in [1,2]: continue
		if s.lure and s.mark==j and s.lure.what==what: s.lure.until+=.35
		elif s.target==j and s.node.position.distance_to(j.position)<4500. and dice.randf()<chance(s,j,what):
			s.mark=j
			s.target=null
			s.fooled+=1
			var nerve=profile(s).nerve
			s.lure={"what":what,"p":j.position,"v":j.linear_velocity*.75+Vector3.DOWN*18.,"until":s.life+dice.randf_range(nerve[0],nerve[1])}
			tell(s,FOOLED)
# Decides what a missile is looking at this tick and returns the point to fly at, or null.
func guide(s,dt):
	var at=s.node.position
	if s.lure:
		var l=s.lure
		l.v=l.v*(1.-dt*1.1)+Vector3.DOWN*14.*dt
		l.p+=l.v*dt
		if s.life<l.until and at.distance_to(l.p)>45.: return l.p
		s.lure=null
		if is_instance_valid(s.mark) and s.mark.visible and sees(s,s.mark,.8) and dice.randf()<clampf(profile(s).again*(1.9 if s.kind==1 and s.mark.spool>1.06 else 1.),0.,.8):
			s.target=s.mark
			tell(s,FOUND)
		else: tell(s,LOST)
	if not is_instance_valid(s.target) or not s.target.visible:
		s.target=null
		return null
	if s.life>.5 and not sees(s,s.target,1.):
		s.mark=s.target
		s.target=null
		tell(s,LOST)
		return null
	return s.target.position+s.target.linear_velocity*minf(3.,at.distance_to(s.target.position)/maxf(200.,s.v.length()))
func sees(s,j,share): return s.v.angle_to(j.position-s.node.position)<profile(s).cone*share
func tell(s,what):
	if s.mark is RigidBody3D: say(s.mark,what)
	if s.owner is RigidBody3D: say(s.owner,what+3)
func say(j,what):
	if j==a.g.player: heard(what)
	elif a.g.net.started: a.g.net.tell_seeker(j,what)
# Also called on a guest when the host reports one of these.
func heard(what):
	if what<0 or what>=TEXT.size(): return
	a.say(TEXT[what])
	a.g.audio.play_fx("decoyed" if what in [FOOLED,LOST] else ("incoming_heat" if what==FOUND else "switch"))
