extends Resource
## One kind of gun and what it fires. Ranges and speeds follow the real calibres, rounded for play.
## Damage is made up. An aircraft names its guns and where they sit in flight/airframes.
@export var title:="20 MM"
@export_multiline var brief:=""
@export_enum("Machine Gun","Cannon") var kind:=1 ## Cannon shells burst when they hit.
@export_group("Shell")
@export var muzzle_speed:=1000. ## Metres per second.
@export var reach:=1500. ## Useful range. The aiming circle turns solid inside it.
@export var life:=2.2 ## Seconds until the shell is gone.
@export var damage:=17.
@export_range(0.,1.,.05) var far_damage:=1. ## Share of the damage left at the end of its life. Bullets slow down, explosive shells do not care.
@export var spread:=1.6 ## Thousandths of a radian.
@export var delay:=.1 ## Seconds between two shells of one barrel.
@export_group("Look And Sound")
@export_range(.4,3.,.05) var size:=1. ## Tracer, muzzle flash and burst.
@export var tracer:=Color("ffd98a") ## Colour of the streak.
@export_range(1,6) var tracer_every:=1 ## One round in this many glows. The others are only faint.
@export_enum("Light Machine Gun","Heavy Machine Gun","Cannon","Rotary Cannon") var sound:=2
@export_range(.4,1.6,.01) var pitch:=1. ## Lower sounds bigger.
