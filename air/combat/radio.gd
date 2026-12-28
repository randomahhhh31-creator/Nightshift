extends Node
var music=.28
var engine=.6
var effects=.75
var loops=[]
const FX={"incoming_heat":preload("res://assets/beep-06.wav"),"incoming_radar":preload("res://assets/beep-12.wav"),"heat_seek":preload("res://assets/beep-02.wav"),"heat_ready":preload("res://assets/beep-04.wav"),"radar_seek":preload("res://assets/beep-09.wav"),"radar_ready":preload("res://assets/beep-13.wav"),"gun":preload("res://assets/gun.mp3"),"blast":preload("res://assets/blast.wav"),"launch":preload("res://assets/launch.wav"),"lock":preload("res://assets/lock.wav"),"switch":preload("res://assets/switch.wav"),"warning":preload("res://assets/warning.wav"),"pull_up":preload("res://assets/warning.wav"),"tick":preload("res://assets/tick.wav"),"tick_big":preload("res://assets/tick_big.wav"),"impact":preload("res://assets/impact.wav"),"snap":preload("res://assets/snap.wav")}
var g
var gun_until=0
func _ready():
	if DisplayServer.get_name()=="headless": return
	for stream in [preload("res://assets/engine.mp3"),preload("res://assets/wind.ogg"),preload("res://assets/burn.mp3"),preload("res://assets/otherworld.mp3")]:
		var p=AudioStreamPlayer.new()
		p.stream=stream
		p.stream.loop=true
		p.volume_db=-70.
		add_child(p)
		p.play()
		loops.append(p)
func play_fx(key,gain=1.):
	if loops.is_empty(): return
	var p=AudioStreamPlayer.new()
	p.stream=FX[key]
	p.volume_linear=effects*gain*(.75 if key=="warning" else (.17 if key in ["switch","lock","gun","heat_seek","radar_seek","heat_ready","radar_ready"] else .66))
	p.max_polyphony=1
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
# A sound somewhere in the world. Quieter with distance, cut off beyond four kilometres.
func at(key,where):
	if loops.is_empty(): return
	var d=g.cam.global_position.distance_to(where)
	if d>4000.: return
	play_fx(key,clampf(70./maxf(70.,d),.05,1.))
func gun(j):
	if j==g.player: play_fx("gun")
	elif Time.get_ticks_msec()>gun_until:
		gun_until=Time.get_ticks_msec()+110
		at("gun",j.position)
func tick(j):
	if loops.is_empty(): return
	loops[0].pitch_scale=.82+.31*j.throttle
	loops[0].volume_linear=engine*(.38+.32*j.throttle)
	loops[1].volume_linear=engine*minf(.64,j.speed*.0016)
	loops[2].volume_linear=move_toward(loops[2].volume_linear,engine*.88 if j.boost else 0.,.028)
	loops[3].volume_linear=music*.72
func _exit_tree():
	for p in get_children(): p.stop()
func thunder(_where): pass
