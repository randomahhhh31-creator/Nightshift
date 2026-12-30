extends Resource
## What all weapons share. Each gun has a file in combat/guns, each missile, bomb and rocket one in
## combat/missiles. Which aircraft carries what is in flight/airframes.
@export_group("Guns")
@export var shell_drop:=32. ## Downward acceleration of every shell.
@export var gun_damage:=1. ## Multiplies the damage of every gun.
@export_group("Stealth")
@export var stealth_exposed:=5. ## Seconds a stealth aircraft stays visible after its bay was open or it fired a missile.
@export_group("Bomb")
@export var bomb_gravity:=28.
@export_group("Launch")
@export var drop_seconds:=.34 ## A dropped missile falls this long before its motor lights.
@export var drop_speed:=11.
@export var bay_seconds:=.26 ## Time for the bay doors to open.
@export var store_drag:=.0002 ## Added drag of each weapon outside.
@export_group("Rearming In Flight")
@export var rearm_seconds:=14. ## For one missile or bomb. 0 is off.
@export var cannon_rearm_seconds:=18.
@export var decoy_rearm_seconds:=16. ## For one flare and one chaff.
@export_group("Decoys")
@export var decoy_cooldown:=.6
@export var decoy_early:=.35 ## Worth of a decoy dropped before the window.
@export var decoy_late:=.4 ## Worth of one dropped after it.
@export var decoy_burner:=.3 ## Flares with the afterburner lit.
@export var decoy_cool:=1.3 ## Flares with the throttle back.
@export var decoy_beam:=1.3 ## Chaff while flying across the missile's path.
@export var decoy_nose_on:=.55 ## Chaff while flying toward or away from it.
@export var decoy_fade:=.22 ## Worth lost each second.
@export var sun_worth:=1.1 ## Heat seekers: worth of each second flown in front of the sun.
@export var cloud_seconds:=.8 ## Heat seekers lose a target after this long in thick cloud.
@export var break_seconds:=1.4 ## A hard turn counts this long before impact.
@export var break_worth:=.75 ## Worth of a full break turn each second.
@export var break_pull:=.62 ## Share of the aircraft's g limit it takes.
