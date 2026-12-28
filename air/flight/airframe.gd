extends Resource
# Everything that makes one aircraft fly differently from another. SI units, angles in degrees.
# Edit the .tres files in flight/airframes, or use Settings > flight tuning for live changes.
@export var title="RAVEN"
@export var role=""
@export_multiline var brief=""
@export var model:PackedScene
@export var far_model:PackedScene
@export var tint=Color.WHITE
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
@export var afterburner=1.65 # Extra thrust per unit of throttle above 100 percent
@export var burner_time=16. # Seconds of continuous afterburner before it overheats
@export var burner_cool=24. # Seconds to cool from overheated to cold
@export var spool_up=2.6
@export var spool_down=4.
@export var nozzles:Array[Vector3]=[Vector3(0,0,7.2)]
@export_group("Control")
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
@export var rounds=640
@export var gun_damage=1.
@export var guns:Array[Vector3]=[Vector3(-1.,.3,-3.)]
@export var heat=8
@export var radar=6
@export var bombs=8
const TUNABLE=["thrust","area","lift","drag","induced","stall","response","max_g"]
func numbers():
	var d={}
	for k in TUNABLE: d[k]=float(self[k])
	return d
