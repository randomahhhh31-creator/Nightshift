extends Resource
## Control sensitivity and flight assistance.
@export_group("Sensitivity")
@export_range(.3,2.5,.05) var sensitivity:=1. ## Aim speed, mouse and touch.
@export_range(.25,2.5,.05) var mouse_gain:=1.
@export_group("Controller Sticks")
@export_range(0.,.4,.01) var dead_zone:=.1
@export_range(1.,3.,.05) var response_curve:=1.7 ## 1 is linear.
@export_range(.5,1.5,.05) var stick_gain:=1.
@export_range(0.,.3,.01) var stick_smoothing:=.05 ## Seconds.
@export_range(0.,.4,.01) var axis_separation:=.12
@export_group("Assistance")
@export var limiter:=true ## Keeps angle of attack and g inside safe limits.
@export var auto_gear:=true
@export_group("Flight Instructor")
@export var chase_gain:=3.4 ## How hard it swings the nose at the aim.
@export var approach_gain:=1.15 ## How late it brakes before reaching the aim.
@export var roll_gain:=4.2 ## How quickly it rolls to point the lift.
@export_range(0.,.5,.01) var lead_seconds:=0. ## Steers by where the nose will be this much later, so it settles without bouncing.
@export_range(0.,1.5,.05) var roll_damping:=0. ## Holds the roll back as it speeds up, so the wings do not rock.
@export_range(.03,.3,.005) var bank_reach:=.075 ## Radians off the mark from which it banks fully.
@export_range(.5,1.,.01) var limiter_aoa:=.89 ## Share of the stall angle it allows.
@export_range(.05,2.,.05) var takeover_time:=.45 ## Seconds to hand back after manual input.
@export_range(2.,30.,.5) var carry_rate:=14. ## How tightly the aim ring travels with the nose while you fly by hand.
@export_group("Target Key")
@export_range(.5,6.,.1) var next_target_seconds:=2.2 ## Pressing again within this time steps to the next one near the pointer.
@export_group("Afterburner")
@export_range(0.,.95,.01) var burner_rearm_heat:=.45 ## Overheated burner relights below this heat.
