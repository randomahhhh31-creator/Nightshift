extends Resource
## One weather preset: sky colours, sunlight, clouds and fog. Both players online must match.
@export var title:=""
@export_group("Sun And Ambient Light")
@export var sun:=Vector2(24.,-141.) ## Elevation, heading in degrees.
@export var light:=Color.WHITE
@export var power:=1.
@export var ambient:=Color.GRAY
@export var fill:=.5
@export_group("Sky Colors")
@export var zenith:=Color.BLUE
@export var horizon:=Color.GRAY
@export var glow:=Color.WHITE
@export var shade:=Color.GRAY
@export var sat:=.86 ## Saturation.
@export_group("Clouds")
@export_range(0.,1.,.005) var cover:=.5 ## Amount of cloud.
@export_range(.2,2.,.02) var size:=1. ## Width of the clouds. Small gives many puffs with gaps between.
@export_range(0.,1.,.05) var tower:=0. ## Storm towers.
@export_range(0.,1.,.05) var veil:=0. ## High thin layer.
@export var base:=1700. ## Cloud base altitude in metres.
@export var cirrus:=.5
@export_range(0.,1.,.01) var upper:=.4 ## Amount of the middle cloud layer, 0 for none.
@export var upper_base:=5200. ## Its altitude in metres.
@export_group("Fog")
@export var mist:=Vector3(.0002,150.,80.) ## Density, floor height, falloff height.
@export var haze:=1. ## Visibility multiplier; higher sees further.
@export var lamps:=1. ## Brightness of ground lamps.
