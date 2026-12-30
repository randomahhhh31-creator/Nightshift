extends Node3D
const Course=preload("res://course.gd")
const Drive=preload("res://drive.gd")
const Auto=preload("res://cars.gd")
var pad=preload("res://gamepad.gd").new()
func pad_changed(id,connected):
	pad.connection(id,connected,self)
var social=preload("res://social.gd").new()
var front=preload("res://garage_ui.gd").new()
var touch=preload("res://touch.gd").new()
var link=preload("res://duel.gd").new()
var world=preload("res://world.gd").new()
var sound=preload("res://sound.gd").new()
var road=Course.new()
var cam=Camera3D.new()
var wake=preload("res://wake.gd").new()
var ui=Control.new()
var rush=ColorRect.new()
var surge=0.
var sway=0.
var speed_fx=true
var tracing=true
var font=SystemFont.new()
var bold=SystemFont.new()
var garage
var sim
var mode="menu"
var choice=3
var rivals=12
var laps=1
var row=0
var time=0.
var countdown=0.
var camera_controls=preload("res://camera_controls.gd").new()
var gear=1
var automatic=true
var camera_pitch=0.
var camera_roll=0.
var chase_heading=0.
var best=0.
var store=ConfigFile.new()
var demo=false
var hudless=false
var telemetry=false
var map=PackedVector2Array()
var preview=PackedVector2Array()
var track_id=0
func record_key():
	return "course_%d"%track_id
func switch_track(step):
	track_id=posmod(track_id+step,Course.NAMES.size())
	sound.station(track_id==5)
	road=Course.new(track_id)
	remove_child(world)
	world.queue_free()
	world=preload("res://world.gd").new()
	add_child(world)
	world.tracing=tracing
	world.build(road)
	build_map()
	select_car()
func build_map():
	map.clear()
	preview.clear()
	best=store.get_value("time",record_key(),0.)
	for i in range(0,road.COUNT+1,3):
		var spot=map_pos(i*road.LENGTH/road.COUNT)
		map.append(spot)
		preview.append(Vector2(665,120)+(spot-Vector2(124,557))*.79)
const Y=Color("ffc51c")
const DARK=Color("111226")
const SMOKE=Color("bcc0d1")
const ICE=Color("6cf1e7")
func _ready():
	if preload("res://p2p/check.gd").wanted(): add_child(preload("res://p2p/check.gd").new())
	Input.joy_connection_changed.connect(pad_changed)
	touch.restore()
	if touch.enabled:
		tracing=false
		speed_fx=false
		get_viewport().msaa_3d=Viewport.MSAA_DISABLED
		get_viewport().scaling_3d_scale=.78
		get_tree().quit_on_go_back=false
	link.name="Duel"
	add_child(link)
	store.load("user://touring.cfg")
	camera_controls.view=clampi(store.get_value("camera","view",0),0,3)
	build_map()
	add_child(world)
	world.tracing=tracing
	world.build(road)
	add_child(cam)
	add_child(wake)
	cam.far=1650.
	cam.near=.09
	add_child(sound)
	var layer=CanvasLayer.new()
	add_child(layer)
	layer.add_child(rush)
	rush.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rush.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rush.material=ShaderMaterial.new()
	rush.material.shader=preload("res://rush.gdshader")
	rush.hide()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.draw.connect(draw)
	ui.draw.connect(touch.draw.bind(self))
	social.attach(self)
	ui.draw.connect(social.draw)
	ui.draw.connect(pad.collect.bind(self))
	font.font_names=["Arial"]
	font.font_weight=700
	bold.font_names=["Arial Black","Arial"]
	bold.font_weight=900
	bold.font_italic=true
	select_car()
func map_pos(d):
	var p=road.point(d)
	return Vector2(124,557)+(Vector2(p.x,p.z)-road.center)*road.scale_map
func select_car():
	if is_instance_valid(garage): garage.queue_free()
	garage=Auto.new()
	add_child(garage)
	garage.make(choice,Color(Drive.PAINT[choice]))
	world.prepare_car(garage)
	garage.transform=road.frame(49.,0.)
func start():
	camera_controls.reset()
	wake.reset()
	if sim:
		for c in sim.cars: c.node.queue_free()
	garage.hide()
	if link.grid:
		sim=Drive.new(road,link.grid.models[0],link.grid.ids.size()-1+link.bots,laps)
		sim.grid(link.grid.models,link.grid.autos,link.grid.slot)
	elif link.active:
		sim=Drive.new(road,link.host_model,1+link.bots,laps)
		sim.duel(link.remote_model,not link.server)
	else:
		sim=Drive.new(road,choice,rivals,laps,randi())
	sim.chassis.automatic=automatic
	camera_roll=0.
	chase_heading=0.
	surge=0.
	sway=0.
	camera_pitch=0.
	var colors=["ff492e","4cd9dd","f5f3dd","437bea","ffbf12","bc69ee","91dd48","fc6595"]
	for c in sim.cars:
		c.node=Auto.new()
		add_child(c.node)
		c.node.make(c.model,Color(Drive.PAINT[c.model] if link.active and c.id<link.names.size() else (colors[(c.id-1)%colors.size()] if c.id else Drive.PAINT[choice])))
		world.prepare_car(c.node)
		if link.active:
			var tag=Label3D.new()
			tag.name="DriverTag"
			tag.text=link.driver(c.id)
			tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			tag.modulate=social.tint(c.id)
			tag.font=font
			tag.font_size=40
			tag.outline_size=12
			tag.position.y=1.68 if c==sim.player else 1.97
			tag.pixel_size=.006 if c==sim.player else (.009 if c.id<link.names.size() else .007)
			tag.visibility_range_end=95. if c.id<link.names.size() else 31.
			c.node.add_child(tag)
	sim.player.node.tire_marks()
	mode="count"
	countdown=3.
	cam.fov=59.
	sound.beep(false)
	position_cars(0.)
func menu():
	wake.reset()
	if sim:
		for c in sim.cars: c.node.queue_free()
	sim=null
	garage.show()
	mode="menu"
	hudless=false
func change(step):
	match row:
		0:
			choice=posmod(choice+step,4)
			select_car()
		1: rivals=posmod(rivals+step,13)
		2: laps=posmod(laps-1+step,5)+1
		3: switch_track(step)
func practice():
	choice=1
	rivals=0
	laps=3
	row=0
	switch_track(4-track_id)
var credits:TextEdit
func toggle_credits():
	if credits:
		credits.visible=not credits.visible
		return
	credits=TextEdit.new()
	credits.position=Vector2(116,70)
	credits.size=Vector2(1048,580)
	credits.editable=false
	credits.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	credits.add_theme_font_size_override("font_size",18)
	credits.text="NIGHTSHIFT   /   CREDITS                                          ESC    Back\n\n"+FileAccess.get_file_as_string("res://music/CREDITS.txt")
	credits.text+="\n\nGodot Engine\n"+Engine.get_license_text()
	for component in Engine.get_copyright_info():
		credits.text+="\n\n"+component.name+"\n"
		for part in component.parts:
			for author in part.copyright: credits.text+=author+"\n"
			credits.text+=part.license+"\n"
	var licenses=Engine.get_license_info()
	for key in licenses: credits.text+="\n\n"+key+"\n"+licenses[key]
	ui.add_child(credits)
func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and pad: pad.clear()
	if not touch or not touch.enabled or not is_inside_tree(): return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		camera_controls.reset()
		touch.clear()
		if mode=="race" and not link.active: mode="paused"
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		if link.asking(): link.dismiss()
		elif social.board.cloud.panel or social.board.shown or front.settings or touch.editing or link.panel or link.active or (credits and credits.visible): touch.key(self,KEY_ESCAPE)
		elif mode in ["paused","race"]: touch.key(self,KEY_P)
		elif mode!="menu": menu()
		else: get_tree().quit()
func _input(e):
	if link.asking(): return # The notice comes first. Nothing behind it may react.
	if pad.event(self,e):
		get_viewport().set_input_as_handled()
		return
	if social.event(e): return
	if camera_controls.event(self,e): return
	if touch.event(self,e): return
	if credits and credits.visible:
		if e is InputEventKey and e.pressed and e.keycode in [KEY_ESCAPE,KEY_I]: credits.hide()
		return
	if front.settings and e is InputEventKey and e.pressed:
		if e.keycode==KEY_ESCAPE: front.settings=false
		if e.keycode not in [KEY_G,KEY_N,KEY_B,KEY_M,KEY_I,KEY_L,KEY_V]: return
	if link.key(e): return
	if not e is InputEventKey or not e.pressed or e.echo: return
	match e.keycode:
		KEY_M: sound.mute=not sound.mute
		KEY_B: sound.radio=not sound.radio
		KEY_N:
			sound.radio=true
			sound.next_song()
		KEY_V: speed_fx=not speed_fx
		KEY_L:
			tracing=not tracing
			world.tracing=tracing
		KEY_C:
			if mode in ["count","race","paused"]: camera_controls.cycle(self)
		KEY_G:
			automatic=not automatic
			if sim: sim.chassis.automatic=automatic
		KEY_T: telemetry=not telemetry
		KEY_H: hudless=not hudless
	if mode=="menu":
		match e.keycode:
			KEY_UP,KEY_W: row=posmod(row-1,4)
			KEY_DOWN,KEY_S: row=(row+1)%4
			KEY_Y: switch_track(6-track_id)
			KEY_X:
				switch_track(5-track_id)
			KEY_O: practice()
			KEY_U: link.panel=true
			KEY_I: toggle_credits()
			KEY_BRACKETLEFT: switch_track(-1)
			KEY_BRACKETRIGHT: switch_track(1)
			KEY_LEFT,KEY_A: change(-1)
			KEY_RIGHT,KEY_D: change(1)
			KEY_ENTER,KEY_SPACE: start()
			KEY_1,KEY_2,KEY_3,KEY_4:
				choice=e.keycode-KEY_1
				row=0
				select_car()
	elif mode=="race" and not automatic and e.keycode in [KEY_Q,KEY_E]:
		sim.chassis.shift(1 if e.keycode==KEY_E else -1)
	elif mode=="race" and e.keycode==KEY_F:
		sim.recover()
		sim.chassis.automatic=automatic
	elif e.keycode==KEY_R: start()
	elif e.keycode==KEY_ESCAPE: menu()
	elif e.keycode==KEY_P:
		if mode=="race": mode="paused"
		elif mode=="paused": mode="race"
	elif mode=="finish" and e.keycode==KEY_ENTER: start()
func gas():
	if social.blocked(): return 0.
	if touch.throttle()>0.: return touch.throttle()
	return (.65 if Input.is_key_pressed(KEY_SHIFT) else 1.) if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) else 0.
func _physics_process(dt):
	if demo: return
	if mode=="count":
		if link.active: link.prelaunch()
		var old=ceil(countdown)
		countdown-=dt
		if ceil(countdown)!=old: sound.beep(countdown<=0)
		if countdown<=0.: mode="race"
	elif mode=="race":
		var steer=float(touch.down("right") or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D))-float(touch.down("left") or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A))
		var brake=touch.down("brake") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
		var last_lap=sim.player.lap
		var keys=Vector3(steer,-1. if brake else gas(),float(touch.down("slide") or Input.is_key_pressed(KEY_SPACE)))
		keys=pad.drive(keys)
		if link.active:
			link.tick(dt,keys if not social.blocked() and not sim.player.place else Vector3.ZERO)
			return
		sim.tick(dt,keys)
		if sim.player.lap>last_lap:
			if not best or sim.player.split<best:
				best=sim.player.split
				store.set_value("time",record_key(),best)
				store.save("user://touring.cfg")
			if sim.player.place: mode="finish"
			sound.beep(true)
func position_cars(dt):
	for c in sim.cars:
		var t=road.frame(c.d,c.x)
		if c!=sim.player:
			var heading=-sim.heading(c)-link.visual_yaw(c)
			c.node.transform=t*Transform3D(Basis(Vector3.UP,heading)*Basis(Vector3.BACK,c.steering*.023),Vector3.ZERO)
			c.node.roll(c.v*dt)
		else:
			var a=sim.chassis
			var forward=(-t.basis.z).slide(Vector3.UP).normalized().rotated(Vector3.UP,-a.yaw-link.visual_yaw(c))
			var body=Basis.looking_at(forward)*Basis(Vector3.RIGHT,a.pitch)*Basis(Vector3.BACK,-a.roll)
			t.origin.y=a.height
			c.node.transform=Transform3D(body,t.origin)
			for puff in c.node.haze:
				puff.emitting=mode=="race" and a.breakaway>.26 and c.drift>.06
			for wheel in c.node.wheels:
				var i=(0 if wheel.position.z<0. else 2)+(1 if wheel.position.x>0. else 0)
				var trail=c.node.trails[i]
				trail.position=Vector3(wheel.position.x,a.travel[i]+.024,wheel.position.z)
				trail.rotation.y=clampf(a.beta,-1.57,1.57)
				trail.emitting=mode=="race" and a.skid_amount[i]>.12 and (i>=2 or a.brake_pressure>.55)
				wheel.position.y=.355+a.travel[i]
				wheel.basis=Basis(Vector3.UP,-a.rack if i<2 else 0.)*Basis(Vector3.RIGHT,-a.wheel_angle[i])
		c.node.visible=not c.place or c==sim.player
		c.node.update_body(c)
		if c!=sim.player:
			var gap=wrapf(c.d-sim.player.d,-road.LENGTH*.5,road.LENGTH*.5)
			sound.nearby(c,mode=="race",absf(gap))
		if c.crash>0.:
			if c==sim.player: sound.crash(c.crash)
			c.crash=0.
		var flare=(c.braking and c.v>27.) or (c.drift>.3 and c.v>15.) or (c.tow>.72 and c.v>46.)
		c.node.streak(dt,c.v if mode=="race" else 0.,c.braking,c==sim.player,flare)
	world.lighting(sim,garage)
	var p=sim.player
	var a=sim.chassis
	gear=a.gear
	var base=road.frame(p.d,p.x)
	# Look farther along the velocity vector in a slide, so the driver
	# can see the exit when the body rotates under the chase camera.
	var follow=lerpf(.68,.86,smoothstep(.1,.48,absf(a.beta))*a.breakaway)
	var angle=a.yaw+link.visual_yaw(p)-clampf(a.beta,-.85,.85)*follow*smoothstep(5.,18.,p.v)
	var heading=atan2(-base.basis.z.x,base.basis.z.z)
	var target=heading+angle
	chase_heading=lerp_angle(chase_heading,target,1.-exp(-dt*(7.8+2.2*a.breakaway))) if dt>0. and mode=="race" else target
	var direction=(-base.basis.z).rotated(base.basis.y,heading-chase_heading)
	var up=base.basis.y
	var pace=smoothstep(1.,60.,a.speed)
	surge=lerpf(surge,clampf(a.forward_accel/18.,-1.,1.),1.-exp(-dt*7.))
	sway=lerpf(sway,clampf(a.corner_accel/32.,-1.,1.),1.-exp(-dt*6.))
	var look=base.origin+direction*13.-up*pace*.5
	var right=direction.cross(up)
	cam.position=base.origin-direction*(6.55-1.36*pace+.39*surge)+up*(2.49-1.02*pace)
	cam.position-=right*sway*.52
	look+=right*sway*1.7
	var gravity=world.hole.proximity if track_id==5 else 0.
	rush.material.set_shader_parameter("proximity",gravity)
	rush.material.set_shader_parameter("amount",smoothstep(13.,65.,a.speed)*(1.52+gravity*.58+p.tow*.27))
	rush.visible=speed_fx and mode=="race" and a.speed>16.
	var stroke=a.travel
	var pitch_delta=(stroke[2]+stroke[3]-stroke[0]-stroke[1])/(4.*a.axle)
	var roll_delta=(stroke[1]+stroke[3]-stroke[0]-stroke[2])/(4.*a.track)
	camera_pitch=lerpf(camera_pitch,pitch_delta,1.-exp(-10.*dt))
	camera_roll=lerpf(camera_roll,roll_delta,1.-exp(-9.*dt))
	cam.position-=up*camera_pitch*6.8
	cam.position+=direction.cross(up)*camera_roll*2.4
	look=camera_controls.apply(self,dt,base,direction,up,look)
	cam.look_at(look+up*.13,up)
	cam.rotate_object_local(Vector3.BACK,camera_roll*.24)
	cam.fov=lerpf(cam.fov,54.+pace*31.+surge*4.+p.tow*2.+gravity*4.,1.-exp(-6.*dt))
	cam.position+=up*p.jolt*.075*sin(time*103.)+right*p.jolt*.065*cos(time*74.)
	if speed_fx and mode=="race":
		var flutter=smoothstep(34.,76.,a.speed)
		cam.position+=flutter*(up*.012*sin(time*61.)+right*.009*sin(time*49.))
	if mode=="race": wake.update_wake(sim,dt,cam.position)
	else: wake.reset()
	sound.mix_car(p,gear,mode in ["count","race"],a.pedal,a.rpm)
	if mode=="race": sound.wind.volume_db+=gravity*5.
func _process(dt):
	if demo: return
	social.board.tick()
	time+=dt
	if mode!="race": rush.hide()
	if mode=="menu":
		world.lighting(null,garage)
		var t=garage.transform
		cam.fov=41.
		cam.position=t*Vector3(-5.85+sin(time*.4)*.45,2.08,5.35)
		cam.look_at(t*Vector3(-1.43,.40,-1.11))
		sound.mix_car(Drive.Car.new(),1,false,0.)
	elif mode!="paused": position_cars(dt)
	else:
		sound.mix_car(sim.player,gear,false,0.)
		for car in sim.cars:
			if car.node.engine: car.node.engine.volume_db=-80.
	world.update(cam)
	ui.queue_redraw()

func fmt(v):
	return "%d:%02d.%03d"%[int(v/60),int(v)%60,int(v*1000)%1000]
func rect(x,y,w,h,col):
	ui.draw_rect(Rect2(x,y,w,h),col)
func label(s,x,y,size,col=Color.WHITE,style=false,align=0):
	var face=bold if style else font
	var p=Vector2(x,y)
	if align: p.x-=face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*align*.5
	ui.draw_string(face,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,col)
func slant(x,y,w,h,col):
	ui.draw_colored_polygon(PackedVector2Array([Vector2(x+14,y),Vector2(x+w+14,y),Vector2(x+w,y+h),Vector2(x,y+h)]),col)
func draw():
	if touch.editing or (hudless and mode=="race"): return
	if link.active and mode in ["menu","finish"]: return
	if mode=="menu":
		front.draw(self)
		return
	var p=sim.player
	if Time.get_ticks_msec()<camera_controls.label_until: label(camera_controls.VIEWS[camera_controls.view],640,178,20,Y,true,1)
	if not touch.enabled and sound.banner>0. and sound.radio and not sound.mute and mode=="race":
		slant(419,20,419,44,DARK)
		label("N   /   "+sound.SONGS[sound.index].to_upper()+"     ·     "+sound.artist(),637,49,16,ICE,true,1)
	for i in 50: rect(0,i*2,1280,2,Color(.02,.025,.09,.66*(1.-i/50.)))
	slant(22,28,193,67,DARK)
	label("%02d"%sim.rank(p),49,81,49,Y,true)
	label("/ %02d"%sim.cars.size(),136,77,26,Color.WHITE,true)
	label("LAP    %d / %d"%[mini(laps,p.lap+1),laps],45,124,20,Color.WHITE,true)
	label(fmt(p.finish if p.place else sim.clock),1234,73,37,Color.WHITE,true,2)
	label("BEST   "+(fmt(best) if best else "--:--.---"),1230,100,15,Y,false,2)
	if touch.enabled: ui.draw_set_transform(Vector2(22,-110),0.,Vector2(.78,.78))
	ui.draw_polyline(map,Color(.04,.04,.12,.78),9.,true)
	ui.draw_polyline(map,Color(1.,1.,1.,.8),3.,true)
	for c in sim.cars:
		if c!=p and not c.place: ui.draw_circle(map_pos(c.d),4.,Color("ff6649"))
	ui.draw_circle(map_pos(p.d),8.,DARK)
	ui.draw_circle(map_pos(p.d),6.,Y)
	if touch.enabled:
		ui.draw_set_transform(Vector2.ZERO)
		if mode in ["paused","finish"]:
			rect(0,0,1280,720,Color(.025,.028,.08,.83))
			label("FINISH    /    %02d"%p.place if mode=="finish" else "PAUSED",640,302,66,Y,true,1)
			label(Course.NAMES[track_id].to_upper()+"    /    "+fmt(p.finish if p.place else sim.clock),640,372,28,Color.WHITE,true,1)
		return
	slant(901,575,329,103,Color(.045,.05,.13,.89))
	var a=sim.chassis
	label("%03d"%int(a.speed*3.6),1148,644,63,Color.WHITE,true,2)
	label("KM/H",1162,641,16,SMOKE)
	label("R" if gear<0 else ("D" if automatic else "M")+str(gear),1190,617,25,Y,true,1)
	var rev=a.rpm/a.REDLINE
	for i in 28: slant(925+i*10,656,8,9,(Y if i<24 else Color("ff4c3c")) if rev*28>i else Color("484459"))
	slant(911,522,316,47,DARK)
	label("%04d RPM"%int(a.rpm),932,554,20,Y)
	label("SHIFT UP" if not automatic and rev>.945 and gear>0 and gear<6 else "%03d kW"%int(a.power),1212,554,20,Color("ff614e") if rev>.945 else ICE,true,2)
	if a.breakaway>.12:
		slant(934,685,290,23,DARK)
		rect(950,693,122*a.pedal,6,Y)
		rect(1155,688,2,15,SMOKE)
		rect(1155+minf(0.,a.wheel_input*64.),693,absf(a.wheel_input)*64.,6,ICE)
	if p.wear.length()>.02:
		slant(28,370,210,75,DARK)
		label("POWER   %d%%"%roundi(p.engine_scale*100),49,399,17,Y)
		label("GRIP   F %d   R %d"%[roundi(p.suspension.x*100),roundi(p.suspension.y*100)],49,427,16,ICE)
	if telemetry:
		rect(35,155,262,204,Color(.04,.04,.1,.87))
		label("WHEEL LOAD    /    kN",49,184,18,Y)
		for i in 4:
			var x=50+119*(i%2)
			var y=212+38*(i/2)
			label("%.1f"%(a.load[i]/1000.),x,y,17)
			rect(x,y+6,101,6,Color("444356"))
			rect(x,y+6,minf(101.,a.load[i]/92.),6,ICE if a.skid_amount[i]<.1 else Y)
		label("DOWNFORCE    %d N"%int(a.aero),49,293,17)
		label("STEER  %+.1f°     SLIP  %+.1f°"%[rad_to_deg(a.rack),rad_to_deg(a.beta)],49,326,16)
	if a.slide_grace>0. or p.drift>.12:
		slant(922,474,305,42,DARK)
		label("DRIFT   %02d°    /    %d m"%[int(absf(rad_to_deg(a.beta))),int(a.sliding_distance)],1082,504,21,ICE,true,1)
	if mode=="count" or (mode=="race" and sim.clock<.8):
		var s="GO!" if mode=="race" else ("..." if countdown>3. else str(int(ceil(countdown))))
		slant(559,215,155,99,DARK)
		label(s,645,293,73,Y,true,1)
		slant(350,633,566,45,DARK)
		label("RT / LT   Pedals    LS   Steer    A   Slide    Y   Camera" if pad.active else "W   Gas     S   Brake    A / D   Steer    Space   Slide    Shift   Feather" if automatic else "W / S   Pedals    A / D   Steer    Q / E   Shift    Space   Handbrake",640,663,16,Color.WHITE,false,1)
	if mode=="finish" or mode=="paused":
		rect(0,0,1280,720,Color(.025,.028,.08,.72))
		label("FINISH    /    %02d"%p.place if mode=="finish" else "PAUSED",640,310,76,Y,true,1)
		if mode=="finish": label("LONGEST DRIFT    %d m"%int(a.slide_best),640,410,18,ICE,true,1)
		if mode=="paused": label("RT / LT   Pedals      A   Slide      LB / RB   Shift      D-pad up   Gearbox" if pad.active else "Tap Space while turning. Tap opposite steering to hold the slide. Lift or hold opposite steering to exit.",640,600,19,ICE,false,1)
		if mode=="paused": label("X   Look back      Y   Camera      Right stick   Orbit      B   Recover" if pad.active else ("Hold S    Brake / reverse" if automatic else "Q / E    Shift gears")+"        Space    Handbrake        F    Recover        C    Camera     T    Telemetry     V    Blur",640,540,19,Y,false,1)
		label(Course.NAMES[track_id].to_upper()+"    /    "+fmt(p.finish if p.place else sim.clock),640,370,28,Color.WHITE,true,1)
		label(("A   Race again          B   Garage" if mode=="finish" else "A   Resume          X   Restart          B   Garage") if pad.active else "ESC   Leave room" if link.active else "ENTER   Race again          ESC   Garage" if mode=="finish" else "P   Resume          R   Restart          ESC   Garage",640,462,22,Color.WHITE,false,1)
