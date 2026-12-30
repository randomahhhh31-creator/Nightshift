extends Resource
## Clouds, lighting and atmosphere. Expand "Skies" to edit each weather preset.
## Online players must use the same values: seekers and turbulence read the clouds.
@export_group("Clouds (all weathers)")
@export_range(.25,4.,.05) var cloud_size:=1. ## Horizontal size of cloud banks.
@export_range(.25,3.,.05) var cloud_thickness:=1.
@export_range(.1,4.,.05) var cloud_density:=1.
@export var altitude_offset:=0. ## Metres added to every cloud base.
@export_group("Lighting And Atmosphere (all weathers)")
@export_range(0.,3.,.05) var sun_brightness:=1.
@export_range(0.,3.,.05) var ambient_brightness:=1.
@export var haze_distance:=27000.
@export_range(0.,5.,.05) var mist_density:=1.
@export_group("Weather Presets")
@export var default_sky:=0 ## Index into Skies.
@export var skies:Array[Resource]=[]
