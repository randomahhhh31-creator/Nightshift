extends Resource
## HUD appearance.
@export_group("Colors")
@export var flight:=Color("b9f5c4")
@export var dim:=Color(.70,.92,.75,.68)
@export var target:=Color("ffb058")
@export var danger:=Color("ff5f45")
@export var aim_mark:=Color("f4f7ec")
@export var flight_path:=Color("86cdf2")
@export var panel_back:=Color(.02,.045,.05,.62)
@export_group("Overall")
@export_range(.2,1.,.05) var opacity:=1.
@export_range(0.,1.,.05) var screen_tube_effect:=.35
@export_group("Chat")
@export_range(3.,60.,1.) var chat_seconds:=14. ## How long a message stays on the screen.
@export_range(2,9,1) var chat_lines:=7
