extends RefCounted
# Condition of one aircraft, part by part. Only the host changes it. Flight uses sixteenth steps,
# the same steps that cross the network, so a damaged jet flies the same on both computers.
enum {FUSELAGE,LEFT_WING,RIGHT_WING,LEFT_STAB,RIGHT_STAB,FIN,ENGINE,FUEL}
const NAMES=["FUSELAGE","LEFT WING","RIGHT WING","LEFT STAB","RIGHT STAB","FIN","ENGINE","FUEL"]
# Damage each part absorbs before it fails, and the share of every hit the fuselage also takes.
const STRENGTH=[100.,78.,78.,52.,52.,58.,72.,62.]
const SHARE=[1.,.34,.34,.24,.24,.24,.36,.42]
const GEAR=1 # Flag bits. Bits 1 to 5 are the detached parts above.
const FIRE=64
const LEAK=128
var part=PackedFloat32Array([1,1,1,1,1,1,1,1])
var flags=0
var fuel=1.
var burn=0. # Seconds of fire so far
var doomed=0. # Seconds since the aircraft became unflyable
var by=null # Last attacker, credited when the aircraft goes down
var by_at=-100.
func reset():
	part.fill(1.)
	flags=0
	fuel=1.
	burn=0.
	doomed=0.
	by=null
func lost(i): return bool(flags&(1<<i)) if i>=LEFT_WING and i<=FIN else false
func fire(): return bool(flags&FIRE)
func leaking(): return bool(flags&LEAK)
func gear_broken(): return bool(flags&GEAR)
func level(i): return 0. if lost(i) or part[i]<=0. else maxf(1.,roundf(part[i]*15.))/15.
# What each part still does. Zero condition is a shredded part, not a missing one.
func wing(i): return .06 if lost(i) else .62+.38*level(i)
func aileron(i): return 0. if lost(i) else .25+.75*level(i)
func tail(i): return .0 if lost(i) else .3+.7*level(i)
func power():
	if fuel<=0.: return 0.
	var e=level(ENGINE)
	return 0. if e<=0. else .38+.62*e
func rough(): # Added drag from torn skin and missing parts
	var sum=0.
	for i in 6: sum+=(1.-level(i))*[.006,.007,.007,.003,.003,.004][i]
	return sum
func crippled():
	return lost(LEFT_WING) or lost(RIGHT_WING) or (lost(LEFT_STAB) and lost(RIGHT_STAB))
# Returns the parts that failed because of this hit.
func hit(i,amount):
	var gone=[]
	if lost(i): i=FUSELAGE
	var before=part[i]
	part[i]=maxf(0.,before-amount/STRENGTH[i])
	if i==FUEL and part[i]<.72: flags|=LEAK
	if (i==FUEL and part[i]<.4) or (i==ENGINE and part[i]<.34): flags|=FIRE
	if part[i]<=0. and i>=LEFT_WING and i<=FIN:
		flags|=1<<i
		gone.append(i)
		# A lost wing takes part of the tail's airflow and structure with it.
	return gone
# Seven part levels and fuel in four bytes, then the flags.
func pack():
	var b=PackedByteArray([0,0,0,0,flags])
	for i in 8:
		var v=clampi(roundi((part[i+1] if i<7 else fuel)*15.),0,15)
		if v==0 and (part[i+1] if i<7 else fuel)>0.: v=1
		b[i>>1]|=v<<(4*(i&1))
	return b
func unpack(b,at):
	for i in 8:
		var v=((b[at+(i>>1)]>>(4*(i&1)))&15)/15.
		if i<7: part[i+1]=v
		else: fuel=v
	flags=b[at+4]
