extends Resource
## AI opponents. Every array is per level, in this order: Passive, Cadet, Regular, Ace.
@export_group("Difficulty")
@export_enum("Passive","Cadet","Regular","Ace") var default_level:=2
@export var think_seconds:Array[float]=[1.,.5,.25,.12] ## Time between decisions.
@export var reaction_seconds:Array[float]=[9.,1.4,.7,.3] ## Before a new threat is noticed.
@export var aim_wobble:Array[float]=[0.,.026,.010,.0045] ## Radians.
@export var aim_help:Array[float]=[0.,.2,.42,.7]
@export var sight_range:Array[float]=[0.,7000.,10000.,15000.]
@export_group("Aggression")
@export var attack_weight:Array[float]=[0.,.8,1.,1.15] ## Higher attacks more.
@export var trigger_angle:Array[float]=[0.,.034,.040,.046]
@export var gun_range:Array[float]=[0.,750.,1000.,1250.]
@export var burst_seconds:Array[float]=[0.,.45,.8,1.2]
@export var pause_seconds:Array[float]=[9.,1.9,.8,.35]
@export var missile_reload_seconds:Array[float]=[99.,17.,10.,6.5]
@export var reload_scale:=1. ## Below 1 launches more missiles.
@export var lock_time_scale:Array[float]=[9.,1.7,1.25,1.] ## 1 locks as fast as a player.
@export var retreat_hull:Array[float]=[0.,38.,26.,16.] ## Hull at which it breaks off.
@export_group("Defence")
@export var tailed_seconds:Array[float]=[99.,6.,4.,3.] ## Enemy behind this long before shaking.
@export var break_seconds:=5.5
@export var decoy_haste:Array[float]=[0.,1.6,.3,-.25] ## Seconds before the missile's window opens that it starts dropping decoys.
@export var decoy_error:Array[float]=[0.,1.4,.9,.35] ## Spread of that timing.
@export_group("Long Range")
@export var crank_degrees:=48. ## Turn off the target while its radar missile flies. An older missile needs under 60.
@export var crank_min_range:=2500. ## Closer than this it keeps its nose on the target.
@export var early_defence_seconds:Array[float]=[0.,0.,8.,11.] ## Flies across a radar missile this long before impact.
@export var height_advantage:Array[float]=[0.,300.,600.,900.] ## Metres above the enemy it tries to arrive.
@export var sort_penalty:=.4 ## Makes a target a team mate is already fighting seem this much further.
@export_group("Ground Launchers")
@export var launcher_interval:=13.
