extends RefCounted
# How missiles follow a target and how a pilot beats them. Host and solo only. Every number here is
# made up for play and says nothing about real equipment.
#
# Nothing is random. Each missile has a meter. When it is full, the missile is beaten for good.
#   A decoy of the right kind adds to it. Full worth inside the missile's window (seconds before
#   impact), less when early or late.
#   What the pilot does changes that worth: a lit afterburner drowns flares, a throttled engine
#   helps them. Chaff works best while flying across the missile's path.
#   A hard turn in the last moment adds the rest.
#   Heat seekers also lose a target that stays in thick cloud, and all but the newest are drawn away
#   by the sun when the target flies in front of it.
# The same situation always ends the same way, and the AI plays by the same rules.
const TUNE=preload("res://tuning/weapons.tres")
static var WAIT=TUNE.decoy_cooldown # Seconds between two decoys of one kind
enum {GOOD,EARLY,LATE,HOT,NOSE_ON,WRONG,NOTHING,DECOYED,BROKEN,UNLIT,LOST,SUNNED,CLOUDED}
const TEXT=["GOOD DECOY","TOO EARLY   /   WAIT FOR THE WINDOW","TOO LATE   /   HALF WORTH","AFTERBURNER ON   /   FLARE WASTED","TURN ACROSS ITS PATH   /   CHAFF WEAK","WRONG DECOY","NO MISSILE   /   DECOY WASTED","MISSILE DECOYED","MISSILE OUT-TURNED","MISSILE LOST ITS RADAR","MISSILE LOST TRACK","MISSILE CHASES THE SUN","MISSILE LOST IN CLOUD"]
const THEIRS={DECOYED:"YOUR MISSILE   /   DECOYED",BROKEN:"YOUR MISSILE   /   OUT-TURNED",UNLIT:"YOUR MISSILE   /   KEEP YOUR NOSE ON THE TARGET",LOST:"YOUR MISSILE   /   LOST TARGET",SUNNED:"YOUR MISSILE   /   WENT FOR THE SUN",CLOUDED:"YOUR MISSILE   /   LOST IT IN CLOUD"}
const OWNER=32 # Added to a message for the pilot who fired
var a
# Seconds to impact, allowing for the thrust still to come.
func tti(s,j):
	var gap=j.position-s.node.position
	var far=gap.length()
	var way=gap/maxf(far,1.)
	var v=s.v.length()
	v=minf(s.m.top_speed,v+s.m.acceleration*.5*maxf(0.,s.m.burn-s.life))
	return far/maxf(70.,v-j.linear_velocity.dot(way))
# True when the target sits so close to the sun that this seeker cannot tell them apart.
func glare(m,from,to):
	if m.sun<=0.: return false
	var way=a.g.weather.sunlight()
	return way!=Vector3.ZERO and from.direction_to(to).angle_to(way)<deg_to_rad(m.sun) and a.g.weather.bank(from,a.g.scenario)<.3
# What one decoy is worth right now: [worth, message].
func rate(s,j):
	var t=tti(s,j)
	var worth=1.
	var word=GOOD
	if t>s.m.window.y:
		worth=TUNE.decoy_early if t<s.m.window.y*2. else 0.
		word=EARLY
	elif t<s.m.window.x:
		worth=TUNE.decoy_late
		word=LATE
	if s.kind==1:
		if j.spool>1.06 and not j.frame.propeller:
			worth*=TUNE.decoy_burner
			word=HOT
		elif j.spool<.6: worth*=TUNE.decoy_cool
		worth*=clampf(1./sqrt(j.frame.heat_sign),.8,1.5)
	else:
		var along=absf(s.node.position.direction_to(j.position).dot(j.linear_velocity.normalized()))
		var side=smoothstep(.75,.35,along)
		worth*=lerpf(TUNE.decoy_nose_on,TUNE.decoy_beam,side)
		if side<.25 and word==GOOD: word=NOSE_ON
		worth*=clampf(1./sqrt(j.frame.radar_sign),.8,1.5)
	return [worth,word]
func pop(j,what):
	var spent=j.get_meta("spent",[0,0])
	spent[what]+=1
	j.set_meta("spent",spent)
	a.spill(j,what)
	var word=NOTHING
	var first=INF
	for s in a.shots:
		if s.target!=j or not s.m or not s.m.seeks(): continue
		if int(s.kind==2)!=what:
			if first==INF: word=WRONG
			continue
		var r=rate(s,j)
		s.press+=r[0]
		var t=tti(s,j)
		if t<first:
			first=t
			word=r[1]
		if s.press>=s.m.grip-.001:
			beat(s,DECOYED,j.position)
			word=-1
	if word>=0: say(j,word)
func beat(s,why,at):
	var j=s.target
	s.target=null
	s.lure={"p":at,"v":(j.linear_velocity*.7 if j is RigidBody3D else Vector3.ZERO)+Vector3.DOWN*18.,"until":s.life+1.5}
	s.end=minf(s.end,s.life+4.)
	if j is RigidBody3D: say(j,why)
	if s.owner is RigidBody3D and THEIRS.has(why): say(s.owner,why+OWNER)
# Decides what a missile flies at this tick. Returns that point, or null to fly straight on.
func guide(s,dt):
	var at=s.node.position
	if s.lure:
		var l=s.lure
		l.v=l.v*(1.-dt*1.1)+Vector3.DOWN*14.*dt
		l.p+=l.v*dt
		if s.life<l.until and at.distance_to(l.p)>45.: return l.p
		s.lure=null
	var j=s.target
	if not is_instance_valid(j) or not j.visible:
		s.target=null
		return null
	if j is RigidBody3D:
		var t=tti(s,j)
		# The last-moment break turn.
		if t<TUNE.break_seconds and absf(j.gs)>j.tune.max_g*TUNE.break_pull:
			s.press+=TUNE.break_worth*dt
			if s.press>=s.m.grip:
				beat(s,BROKEN,at+s.v*2.)
				return null
		else: s.press=maxf(0.,s.press-TUNE.decoy_fade*dt)
		if s.kind==1:
			if glare(s.m,at,j.position):
				s.press+=TUNE.sun_worth*dt
				if s.press>=s.m.grip:
					beat(s,SUNNED,at+s.v*2.)
					s.lure={"p":at+a.g.weather.sunlight()*9000.,"v":Vector3.ZERO,"until":s.life+4.}
					return s.lure.p
			s.dark=s.dark+dt if a.g.weather.bank(j.position,a.g.scenario)>=.7 else 0.
			if s.dark>TUNE.cloud_seconds:
				beat(s,CLOUDED,at+s.v*2.)
				return null
		# Older radar missiles follow the launching aircraft's own beam.
		if s.m.guidance==1:
			var lit=s.owner is RigidBody3D and is_instance_valid(s.owner) and s.owner.visible and (-s.owner.basis.z).dot(s.owner.position.direction_to(j.position))>.5
			s.dark=0. if lit else s.dark+dt
			if s.dark>1.1:
				beat(s,UNLIT,at+s.v*2.)
				return null
	if s.life>.6 and s.v.angle_to(j.position-at)>deg_to_rad(s.m.view):
		beat(s,LOST,at+s.v*2.)
		return null
	return j.position+(j.linear_velocity if j is RigidBody3D else Vector3.ZERO)*minf(3.,at.distance_to(j.position)/maxf(200.,s.v.length()))
# The most urgent missile at this aircraft, for the HUD, or null.
func threat(j,list):
	var best=null
	for s in list:
		if s.get("target")!=j or not s.get("m") or not s.m.seeks(): continue
		var t=tti(s,j)
		if not best or t<best.t: best={"t":t,"m":s.m,"kind":s.kind,"share":clampf(s.press/s.m.grip,0.,1.),"at":s.node.position,"dark":s.get("dark",0.)>0.}
	return best
func say(j,what):
	if j==a.g.player: heard(what)
	elif a.g.net.started: a.g.net.tell_seeker(j,what)
# Also called on a guest when the host reports one of these.
func heard(what):
	var word=what&(OWNER-1)
	if what<0 or word>=TEXT.size() or (what>=OWNER and not THEIRS.has(word)) or what>=OWNER*2: return
	a.say(THEIRS[word] if what>=OWNER else TEXT[word])
	a.judged=[1.6,word,what>=OWNER]
	if what>=OWNER: a.g.audio.play_fx("switch")
	elif word in [DECOYED,BROKEN,UNLIT,LOST,SUNNED,CLOUDED]: a.g.audio.play_fx("decoyed")
	elif word==GOOD: a.g.audio.play_fx("tick_big")
	else: a.g.audio.play_fx("overheat",.6)
