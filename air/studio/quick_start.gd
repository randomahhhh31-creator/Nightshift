extends "res://main.gd"
## Editor test scene. Select the root node, change these in the Inspector, then press F6.
@export_group("Test Setup")
@export_enum("Raven","Warden","Gnat","Spectre","Shrike","Boreal","Longbow","Orca","Falchion","Mule","Dart","Sable","Bronco","Kestrel","Wasp","Cicada") var test_aircraft:=0
@export_enum("Broken Cloud","Last Light","Overcast","Sea Of Cloud","Storm Front") var test_weather:=0
@export var start_on_runway:=false
@export var fight_ai:=false
@export_enum("Passive","Cadet","Regular","Ace") var ai_level:=2
@export var invulnerable:=false
func _ready():
	super()
	airframe=test_aircraft
	refit(player,test_aircraft)
	player.set_meta("frame",test_aircraft)
	weather.sky=test_weather
	arena.tactics.skill=ai_level
	safe=invulnerable
	from_runway=start_on_runway
	solo(not fight_ai)
