extends Resource
## One weapon. All values are invented for play and describe no real equipment.
enum {HEAT,SEMI,ACTIVE,NONE}
@export var title:="ADDER"
@export var era:="" ## Shown in the hangar.
@export_multiline var brief:=""
@export var good:=""
@export var bad:=""
@export var model:PackedScene
@export_enum("Heat:1","Radar:2","Bomb And Rocket:3") var slot:=1
@export_enum("Heat Seeking","Needs Your Radar","Own Radar","Unguided") var guidance:=0
@export_enum("Rail","Drop") var launch:=0 ## Bays always drop, wing tips always use a rail.
@export_group("Motor")
@export var acceleration:=430.
@export var top_speed:=760.
@export var burn:=2.1 ## Seconds of thrust and flame.
@export var life:=10. ## Seconds until it gives up.
@export var smoke:=1.
@export var drag:=.075 ## Share of its speed lost each second once the motor is out.
@export_group("Guidance")
@export var turn:=1.25 ## Radians per second at full speed.
@export var reach:=4500. ## Longest launch distance against an ordinary aircraft.
@export var nearest:=200.
@export var lock:=.66 ## Seconds to lock.
@export var cone:=29.5 ## Degrees off the nose in which it can lock.
@export var view:=60. ## Degrees the seeker sees once in flight.
@export var rear:=180. ## Heat only: degrees around the target's tail it can lock from. 180 is all round.
@export_range(.3,1.,.05) var front:=.55 ## Heat only: share of its range against a cold nose. A hot tailpipe gives all of it.
@export var sun:=0. ## Heat only: degrees around the sun in which it is blinded. 0 is never.
@export_group("Defence Against It")
@export var grip:=1. ## Good decoys needed to beat it. See combat/seekers.gd.
@export var window:=Vector2(.9,2.6) ## Seconds before impact in which a decoy counts in full.
@export_group("Effect")
@export var damage:=92.
@export var delay:=.68 ## Seconds before the next one can be fired.
@export var blast:=0. ## Radius of splash damage.
func seeks(): return guidance!=NONE
