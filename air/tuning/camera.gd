extends Resource
## Chase camera. Open camera.tres and edit in the Inspector; applies on the next run.
@export_group("Default View")
@export_range(45.,92.,1.) var fov:=62.
@export_range(12.,40.,.5) var chase_distance:=16.
@export_range(1.,8.,.25) var camera_height:=3.25
@export_range(3.,22.,.5) var smoothing:=9. ## Higher follows the aim more tightly.
@export_range(1.,12.,.25) var track_turn_rate:=4.5 ## Radians per second the view turns at most onto a tracked target and back.
@export_range(1.,12.,.25) var look_return_rate:=5. ## Radians per second at most on the way back from free look.
@export_range(3.,20.,.5) var death_seconds:=8. ## Time a player watches the wreck before the next aircraft.
@export_range(0.,1.,.01) var look_hold_seconds:=.18 ## Fire held this long turns the camera to the tracked target. A tap does not.
@export_group("View Button Presets")
@export var view_distances:Array[float]=[13.,16.,24.,34.]
@export var view_heights:Array[float]=[2.6,3.25,4.4,6.]
@export_group("Speed And Zoom")
@export var speed_fov_boost:=7. ## Degrees added at high speed.
@export var burner_fov_boost:=3. ## Degrees added with afterburner.
@export var zoom_fov_scale:=.38
@export_group("Shake")
@export var shake_enabled:=true
@export_range(0.,3.,.05) var shake_strength:=1.
