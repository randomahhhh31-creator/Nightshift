extends Resource
const Station=preload("res://flight/station.gd")
const Gun=preload("res://combat/gun.gd")
# Everything that makes one aircraft fly differently from another. SI units, angles in degrees.
# Edit the .tres files in flight/airframes, or use Settings > flight tuning for live changes.
# The ## comments below show as Inspector tooltips.
@export var title="RAVEN"
@export var role=""
@export_multiline var brief=""
@export var model:PackedScene
@export var far_model:PackedScene
@export var tint=Color.WHITE
@export_enum("Propeller","Early Jet","Third Generation","Fourth Generation","Stealth") var era:=3
@export var engine_name="" ## Shown in the hangar.
@export var voice:=false ## Has a voice that says PULL UP, like the real aircraft. Others get a horn, propellers nothing.
@export var canard:=false ## The "stabilizers" sit ahead of the wing and move the other way.
@export_group("Mass")
@export var mass=11500.
@export var inertia=Vector3(91000,110000,24000) # pitch, yaw, roll
@export_group("Wing")
@export var area=32.
@export var span=9.45
@export var chord=3.45
@export var lift=4.7 # Lift coefficient per radian
@export var lift_zero=.085
@export var lift_max=1.7
@export var stall=22.
@export_group("Drag")
@export var drag=.023
@export var induced=.092
@export var wave=1. # Transonic drag rise. Above 1 for airframes that should stay subsonic.
@export var brake=.075
@export_group("Engine")
@export var thrust=80000.
@export var spool_up=2.6
@export var spool_down=4.
@export var nozzles:Array[Vector3]=[Vector3(0,0,7.2)]
@export_group("Thrust vectoring")
## Degrees the nozzles swing up and down. 0 means they are fixed.
@export_range(0.,30.,.5) var vector_pitch:=0.
## Degrees they swing sideways. Nozzles that do both also roll the aircraft, one up and one down.
@export_range(0.,30.,.5) var vector_yaw:=0.
@export var vector_speed:=90. ## Degrees per second.
@export_range(0.,90.,1.) var post_stall:=65. ## Highest angle of attack while the vectoring control is held, and when very slow.
@export var post_stall_rate:=1.45 ## Fastest pitch then, radians per second.
@export var vector_hinge:=0. ## Where the moving part of the engine begins, metres behind the centre.
@export_group("Top Speed")
## Mach number reached with afterburner above 9 km. 0 leaves it to thrust and drag, for subsonic aircraft.
## The published figures of the real aircraft.
@export_range(0.,3.,.01) var dash:=0.
@export_range(0.,3.,.01) var dash_low:=1.15 ## The same near the sea.
@export_range(0.,3.,.01) var cruise:=1. ## Without afterburner above 9 km.
@export var surge:=10.5 ## How hard it accelerates past the speed of sound, metres per second squared.
@export_group("Propeller")
@export var propeller:=false ## Uses the two values below instead of jet thrust.
@export var power:=1.5e6 ## Watts at full throttle.
@export var pull:=19000. ## Newtons when standing still.
@export var disc:=Vector3(0,0,-3) ## Middle of the propeller.
@export var disc_radius:=1.6
@export_group("Afterburner")
@export var afterburner=1.65 ## Extra thrust per unit of throttle above 100 percent.
@export var tank=7. ## Jets: minutes of full afterburner at sea level that the fuel lasts.
@export var burner_time=16. ## Propeller aircraft: seconds of emergency power before the engine overheats.
@export var burner_cool=24. ## Cooldown: seconds to cool from overheated to cold.
@export_group("Maneuverability")
@export var max_g=9.
@export var response=5. # How hard the flight computer chases a commanded rate
@export var roll_rate=3.1
@export var pitch_power=.27
@export var roll_power=.056
@export var yaw_power=.055
@export var pitch_stability=.16
@export var yaw_stability=.2
@export_group("Ground")
@export var wheels:Array[Vector3]=[Vector3(0,-2.1,-3.5),Vector3(-1.3,-2.1,1.3),Vector3(1.3,-2.1,1.3)]
@export_group("Toughness")
@export var armor=1. # Divides incoming damage
# Hit volumes for fuselage, left and right wing, left and right stabilizer, fin, engine, fuel.
@export var boxes:Array[AABB]=[]
@export_group("Arms")
@export var gun:Gun ## Machine guns, or the lighter of two kinds. Empty if there is only a cannon.
@export var gun_at:Array[Vector3]=[] ## One barrel each. More barrels fire faster.
@export var gun_rounds:=0
@export var cannon:Gun
@export var cannon_at:Array[Vector3]=[]
@export var cannon_rounds:=0
## Pitch of the engine recording. Below 1 sounds bigger.
@export_range(.6,1.5,.01) var engine_pitch:=1.
@export var stations:Array[Station]=[] ## Up to 16.
@export var weapons:PackedInt32Array=[1,2,3] ## Numbers from combat/arsenal.gd. The first of each kind is the usual one.
@export var flares:=10
@export var chaff:=10
@export_group("Signature")
@export_range(.1,2.,.05) var radar_sign:=1. ## Lower is noticed and locked from closer. Never invisible.
@export_range(.1,2.,.05) var heat_sign:=1.
## Stealth: nobody can see it on radar, mark it or lock it from further away than this, in metres, until it
## opens a weapon bay or fires a missile. 0 is an ordinary aircraft.
@export var stealth_range:=0.
const TUNABLE=["thrust","area","lift","drag","induced","stall","response","max_g"]
func numbers():
	var d={}
	for k in TUNABLE: d[k]=float(self[k])
	return d
func choices(slot): return Array(weapons).filter(func(id): return load("res://combat/arsenal.gd").slot(id)==slot)
func length(): return tail()-minf(boxes[0].position.z,boxes[6].position.z)
func tail(): return maxf(boxes[0].end.z,boxes[6].end.z)
# Level flight at this speed needs all the lift there is.
func stall_speed(): return sqrt(2.*mass*9.81/(1.225*area*lift_max))
# Slow speeds compared with a jet's. Landing, warnings and the AI scale with it.
func pace(): return stall_speed()/58. if propeller else 1.
# Bars for the hangar, 0 to 1. Worked out from the numbers above, so they follow every change.
const ERAS=["PROPELLER","EARLY JET","THIRD GENERATION","FOURTH GENERATION","STEALTH"]
func push(v,full=true):
	var m=v/340.
	var spool=1.+(.3*afterburner if full else 0.)
	if propeller: return minf(thrust,power*.84/maxf(v,20.))*spool*(1.-.75*smoothstep(.55,.78,m))
	return thrust*ram(spool,m)
# Jet thrust at a speed, as a share of the published thrust. That is measured on a test stand: the intake
# costs an eighth of the basic engine and a quarter of the afterburner standing still. The basic engine
# stays level with speed. The afterburner burns the air that speed rams in and doubles by the speed of sound.
static func ram(spool,m): return minf(spool,1.)*(.87-.03*minf(m,1.))+maxf(0.,spool-1.)*(.75+.88*clampf(m,0.,1.))
# Thrust to weight as published, at sea level, without and with afterburner. Propellers at 250 km/h.
func thrust_to_weight():
	var dry=(minf(thrust,power*.84/70.) if propeller else thrust)/(mass*9.81)
	return Vector2(dry,dry*(1.+.3*afterburner))
func slow_down(v):
	var m=v/340.
	return .6125*v*v*area*(drag+.010*smoothstep(.82,1.12,m)-.007*smoothstep(1.15,1.95,m)+(wave-1.)*.05*smoothstep(.8,1.05,m))+induced*pow(mass*9.81,2.)/(.6125*v*v*area)
func fastest():
	if dash>0.: return dash*303.
	var v=stall_speed()*1.6
	while v<800. and push(v)>slow_down(v): v+=4.
	return v
func ratings():
	var top=fastest()
	var brisk=stall_speed()*2.6
	var corner=sqrt(max_g*mass*9.81/(.6125*lift_max*area))
	return [["Speed",(top-100.)/540.],["Acceleration",(push(brisk)-slow_down(brisk))/mass/13.],["Tight turn",38./corner*1.75-.05],["Holding a turn",1.3-induced*pow(mass/area,1.)/47.],["Roll",roll_rate/3.6],["Durability",armor/1.6],["Hard to see",1.15-radar_sign*.75]]
