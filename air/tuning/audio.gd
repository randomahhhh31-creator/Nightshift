extends Resource
## Volumes, 0 to 1.
@export_group("Mix")
@export_range(0.,1.,.05) var music:=.28
@export_range(0.,1.,.05) var engine:=.6
@export_range(0.,1.,.05) var effects:=.75
@export_range(0.,.8,.05) var engine_under_tones:=.35 ## How much quieter engine and wind get while a lock or missile tone sounds.
@export_group("Individual Effects")
@export var levels:Dictionary={"warning":.6,"pull_up":.95,"switch":.17,"lock":.17,"gun":.16,"mg":.34,"cannon":.55,"rotary":.3,"spin":.62,"rotary_end":.5,"shell":.6,"launch":.75,"launch_big":.8,"rocket":.6,"growl":.42,"heat_on_you":.46,"radar_on_you":.3,"radar_launch":.36,"radar_ping":.22,"radar_lock":.32,"radar_hold":.2,"tick":.5,"tick_big":.75,"impact":.8,"snap":1.,"creak":.12,"kill":1.25,"ground":1.1,"burst":1.,"far":1.1,"hit":.7,"tear":1.,"flare":.6,"chaff":.55,"pop":.5,"cough":.5,"decoyed":.3,"overheat":.4,"gun_30":.52,"gun_23":.55,"gun_mg":.5,"gun_light":.34,"gun_30_end":.6,"gun_23_end":.55,"gun_mg_end":.45,"gun_light_end":.3,"gun_30_burst":.7,"gun_23_burst":.65,"gun_mg_burst":.55,"gun_light_burst":.4,"gun_37":.75,"burner_light":.55,"sonic":1.}
