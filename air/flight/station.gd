extends Resource
## One place that holds a weapon. A lost wing takes its pylons and rails with it.
enum {PYLON,TIP,BELLY,BAY}
@export var at:=Vector3.ZERO ## Middle of the weapon, in metres from the centre of gravity.
@export_enum("Pylon","Wing Tip","Belly","Internal Bay") var mount:=0
@export_flags("Heat","Radar","Bomb And Rocket") var holds:=7
@export_enum("Heat:1","Radar:2","Bomb And Rocket:3") var usual:=1 ## What it carries in a mixed load.
@export var drop:=.36 ## Height of the pylon above the weapon.
func part(): return 0 if mount>=BELLY else (1 if at.x<0. else 2)
func takes(slot): return bool(holds&(1<<(slot-1)))
