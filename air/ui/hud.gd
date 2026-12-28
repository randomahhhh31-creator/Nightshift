extends Control
# Flight instruments in one drawing pass. Phosphor green for flight, amber for the target and
# weapons, red for trouble. Everything is laid out on a 1280 by 720 grid.
var game
const GREEN=Color("b9f5c4")
const DIM=Color(.70,.92,.75,.68)
const AMBER=Color("ffb058")
const RED=Color("ff5f45")
const PAPER=Color("f4f7ec") # Where the pilot asks to go
const SKY=Color("86cdf2") # Where the aircraft is really going
const PLATE=Color(.02,.045,.05,.62)
const FONT=preload("res://assets/hud.ttf")
const OFF=Vector2(-500,-500)
const PARTS=[
	[[0,-46],[5,-34],[6,-6],[7,30],[-7,30],[-6,-6],[-5,-34]],
	[[-7,-10],[-44,14],[-44,22],[-7,18]],[[7,-10],[44,14],[44,22],[7,18]],
	[[-7,28],[-24,38],[-24,44],[-7,40]],[[7,28],[24,38],[24,44],[7,40]],
	[[-1.6,16],[1.6,16],[1.6,44],[-1.6,44]],[[-5,30],[5,30],[4,42],[-4,42]],[[-4,-4],[4,-4],[4,10],[-4,10]]]
func txt(s,x,y,n=17,c=GREEN):
	draw_string_outline(FONT,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,n,4,Color("0a1416c8"))
	draw_string(FONT,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,n,c)
func mid(s,x,y,n=17,c=GREEN): txt(s,x-FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x*.5,y,n,c)
func right(s,x,y,n=17,c=GREEN): txt(s,x-FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x,y,n,c)
# Godot builds a new GPU buffer every frame for each polygon, circle, arc, polyline and outlined
# rectangle. On Android that took the game from over 50 frames a second to 6 on the test device.
# Lines and shapes of up to four points need no buffer, so everything is drawn with those.
func strip(points,c,w=1.,smooth=false):
	for i in points.size()-1: draw_line(points[i],points[i+1],c,w,smooth)
func fan(points,c): # Convex shapes only
	var colors=PackedColorArray([c])
	for i in range(1,points.size()-1,2):
		var part=PackedVector2Array([points[0],points[i],points[i+1]])
		if i+2<points.size(): part.append(points[i+2])
		draw_primitive(part,colors,PackedVector2Array())
func curve(at,r,from,to,steps):
	var points=PackedVector2Array()
	for i in steps+1: points.append(at+Vector2.from_angle(lerpf(from,to,float(i)/steps))*r)
	return points
func arc(at,r,from,to,steps,c,w=1.,smooth=false): strip(curve(at,r,from,to,steps),c,w,smooth)
func ring(at,r,c,w=1.,smooth=false): strip(curve(at,r,0.,TAU,clampi(int(r),12,48)),c,w,smooth)
func disc(at,r,c): fan(curve(at,r,0.,TAU,clampi(int(r),8,40)).slice(0,-1),c)
func frame(box,c,w=1.): strip(PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y),box.position]),c,w)
func cue(v):
	if game.cam.is_position_behind(v): return OFF
	return game.cam.unproject_position(v)*Vector2(1280,720)/Vector2(game.view.size)
func corners(at,r,c,w=2.):
	for s in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p=at+s*r
		strip(PackedVector2Array([p-Vector2(s.x*r*.55,0),p,p-Vector2(0,s.y*r*.55)]),c,w)
func _draw():
	var g=game
	if not g or not g.player or g.panel.visible: return
	var j=g.player
	var p=g.pilot
	txt("≡ SYS" if p.touch else "ESC  SYS",22,38,15,DIM)
	if p.edit: mid("DRAG BUTTONS   /   TAP SYS TO FLY",640,91,18,AMBER)
	if j.visible:
		tapes(g,j)
		sights(g,j,p)
	combat(g,j)
	if p.locked and is_instance_valid(p.tracked): mid("TRACKING  "+g.arena.tag(p.tracked),640,98,15,AMBER)
	if p.view_notice>0.: mid("VIEW  "+p.view_name(),640,540,16)
	if g.debug: telemetry(g,j)
	if g.minds: minds(g)
	if p.touch: touch_pad(j,p)
	elif p.using_pad:
		if g.scenario<14.: mid("Right stick pitch and roll   %s/%s yaw   %s/%s throttle   %s afterburner   %s flare   %s chaff"%["yaw_left","yaw_right","throttle_up","throttle_down","boost","flare","chaff"].map(p.controls.pad_hint),640,706,14,DIM)
		else: mid("%s Mode   %s Track   %s Look   %s Camera   %s Target   %s Weapon   %s Fire"%["mode","track","look","view","target","weapon","fire"].map(p.controls.pad_hint),640,706,14,DIM)
	elif g.scenario<14.: mid("Mouse aim    %s/%s pitch    %s/%s roll    %s/%s yaw    %s/%s throttle    %s again at 100%% for afterburner"%["pitch_up","pitch_down","roll_left","roll_right","yaw_left","yaw_right","throttle_up","throttle_down","throttle_up"].map(p.controls.hint),640,706,14,DIM)
	elif g.scenario<42. and g.scenario>=28.: mid("%s look    %s track    %s gear    %s brake    %s zoom    %s view    Esc menu"%["look","track","gear","brake","zoom","view"].map(p.controls.hint),640,706,14,DIM)
	elif g.scenario<28.: mid("%s fire    %s target    %s weapon    %s flare    %s chaff    %s zoom    %s scores"%["fire","target","weapon","flare","chaff","zoom","scores"].map(p.controls.hint),640,706,14,DIM)
# Speed on the left, height on the right, heading along the top.
func tapes(g,j):
	# On a touch screen the thumbs own both edges, so the tapes move in beside the jet.
	var inward=g.pilot.touch
	if inward: draw_set_transform(Vector2(330,0))
	var kph=j.speed*3.6
	var slow=j.tune.stall and j.stalled
	tape(150,kph,50,2.2,true,RED if slow else (AMBER if j.buffet else GREEN))
	txt("%04d"%int(kph),84,367,26,RED if slow else GREEN)
	txt("KPH",84,385,12,DIM)
	txt("MACH %.2f"%j.mach,64,262,14)
	txt("G %+.1f"%j.gs,64,470,14,AMBER if absf(j.gs)>j.tune.max_g*.92 else GREEN)
	txt("AOA %4.1f"%rad_to_deg(j.aoa),64,487,14,AMBER if j.buffet else GREEN)
	# Throttle with its afterburner range and the real spool speed behind it
	var x=176.
	draw_rect(Rect2(x,262,9,196),PLATE)
	draw_line(Vector2(x-3,262+196*(1.-1./1.3)),Vector2(x+12,262+196*(1.-1./1.3)),DIM,1.)
	var demand=clampf(j.throttle/1.3,0.,1.)
	draw_rect(Rect2(x+1,458-196*demand,7,196*demand),Color(AMBER if j.boost else GREEN,.75))
	txt("%d%%"%int(j.throttle*100),x-4,476,13,AMBER if j.boost else GREEN)
	burner(j,x)
	var states=[]
	if j.gear or j.gear_out>.02: states.append(["GEAR" if j.gear_out>.98 else "GEAR ···",GREEN if j.gear_out>.98 else AMBER])
	if j.hull.gear_broken(): states.append(["GEAR LOST",RED])
	if j.brake: states.append(["BRAKE",AMBER])
	if not j.limiter: states.append(["LIMITER OFF",AMBER])
	if j.get_meta("serviced",false) and (j.hp<100. or g.arena.ammo!=g.arena.loadout(j)): states.append(["GROUND CREW WORKING",GREEN])
	for i in states.size(): txt(states[i][0],64,508+i*18,14,states[i][1])
	if inward: draw_set_transform(Vector2(-262,0))
	tape(1130,j.position.y,100,1.1,false,GREEN)
	right("%05d"%int(j.position.y),1200,367,26)
	right("M",1200,385,12,DIM)
	right("V/S %+.0f"%j.linear_velocity.y,1216,262,14,RED if g.arena.alerts.has("PULL UP") else GREEN)
	if j.clearance<900.: right("GND %d"%int(j.clearance),1216,470,14,AMBER if j.clearance<150. and not j.gear else GREEN)
	draw_set_transform(Vector2.ZERO)
	var heading=fposmod(rad_to_deg(atan2(-j.basis.z.x,j.basis.z.z)),360.)
	for i in range(-6,7):
		var mark=roundf(heading/10.)*10.+i*10.
		var px=640.+(mark-heading)*5.2
		if absf(px-640.)>170.: continue
		var whole=int(fposmod(mark,360.))
		draw_line(Vector2(px,50),Vector2(px,57 if whole%30 else 61),DIM,1.)
		if whole%30==0: mid({0:"N",90:"E",180:"S",270:"W"}.get(whole,"%02d"%(whole/10)),px,46,13,DIM)
	fan(PackedVector2Array([Vector2(640,63),Vector2(635,70),Vector2(645,70)]),GREEN)
# Afterburner left, beside the throttle: amber while lit, red and climbing back while it cools.
func burner(j,x):
	var left=1.-j.heat
	var c=RED if j.cooked else (AMBER if j.boost or left<.35 else GREEN)
	draw_rect(Rect2(x+13,262,6,196),PLATE)
	draw_rect(Rect2(x+14,458-196*left,4,196*left),Color(c,.8))
	if j.cooked: draw_line(Vector2(x+11,458-196*(1.-j.REARM)),Vector2(x+21,458-196*(1.-j.REARM)),PAPER,1.)
	if j.cooked and Time.get_ticks_msec()%700<180: return
	txt(("AB HOT %ds" if j.cooked else ("AB ON %ds" if j.boost else "AB %ds"))%ceili(j.burner_left()),x-10,254,13,c)
func tape(x,value,step,scale,left,color):
	var side=-1. if left else 1.
	draw_line(Vector2(x,272),Vector2(x,448),DIM,1.)
	var base=floorf(value/step)*step
	for i in range(-5,6):
		var mark=base+i*step
		var y=360.-(mark-value)*88./(step*2.*scale)
		if y<274. or y>446. or mark<0.: continue
		var big=int(mark/step)%2==0
		draw_line(Vector2(x,y),Vector2(x+side*(9. if big else 5.),y),DIM,1.)
		if big and absf(y-360.)>24.:
			if left: right(str(int(mark)),x-13,y+4,11,DIM)
			else: txt(str(int(mark)),x+13,y+4,11,DIM)
	fan(PackedVector2Array([Vector2(x,360),Vector2(x-side*8.,355),Vector2(x-side*8.,365)]),color)
# Three different marks. The large pale ring is the mouse: where the pilot wants to fly. The green
# cross is the nose, and so the guns. The small blue circle with wings is the flight path: where
# the aircraft is moving right now, a little below the nose in a turn.
func sights(g,j,p):
	var named=g.marker_names==2 or (g.marker_names==1 and g.scenario<45.)
	var gun=cue(j.position-j.basis.z*1100.)
	var path=cue(j.position+j.linear_velocity.normalized()*1100.) if j.speed>30. else OFF
	if not p.manual_mode and not p.free:
		var target=cue(j.position+p.aim*2000.)
		if target==OFF: target=edge(g,p.aim)*900.+Vector2(640,360)
		var ring=target.clamp(Vector2(24,24),Vector2(1256,696))
		# A faint thread from nose to ring shows the turn still to come.
		if gun!=OFF and gun.distance_to(ring)>34.: draw_line(gun+gun.direction_to(ring)*14.,ring-gun.direction_to(ring)*18.,Color(PAPER,.22),1.,true)
		ring(ring,18,Color("10222a90"),4.,true)
		ring(ring,18,PAPER,2.,true)
		disc(ring,2.,PAPER)
		if named: mid("AIM",ring.x,ring.y-25,12,PAPER)
		if p.locked and target!=ring:
			var arrow=(target-ring).normalized()
			strip(PackedVector2Array([ring+arrow.rotated(-.55)*10.,ring+arrow*21.,ring+arrow.rotated(.55)*10.]),AMBER,3.,true)
	if gun==OFF or not Rect2(16,16,1248,688).has_point(gun):
		# The nose is out of view: point to it from the side it is on.
		var way=edge(g,-j.basis.z)
		var at=Vector2(640,360)+way*300.
		fan(PackedVector2Array([at+way*13.,at+way.rotated(2.5)*9.,at+way.rotated(-2.5)*9.]),GREEN)
		mid("NOSE",at.x-way.x*30.,at.y-way.y*24.+5.,12)
	else:
		for d in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP]: draw_line(gun+d*4.,gun+d*12.,GREEN,2.)
		if g.arena.weapon==0:
			# Fall of shot at 450 and 900 metres
			var Shot=g.arena.Shot
			var last=gun+Vector2.DOWN*4.
			for far in [450.,900.]:
				var t=far/Shot.MUZZLE
				var fall=cue(j.position-j.basis.z*far+Vector3.DOWN*Shot.FALL*.5*t*t)
				if fall==OFF: break
				if fall.distance_to(gun)>4.: draw_line(last,fall,Color(GREEN,.55),1.)
				var side=(fall-gun).normalized().orthogonal() if fall.distance_to(gun)>1. else Vector2.RIGHT
				draw_line(fall-side*(5. if far<500. else 8.),fall+side*(5. if far<500. else 8.),GREEN,1.6)
				last=fall
		else: draw_line(gun+Vector2.DOWN*4.,gun+Vector2.DOWN*12.,GREEN,2.)
		if named and (p.manual_mode or gun.distance_to(cue(j.position+p.aim*2000.))>34.): right("GUNS",gun.x-16,gun.y+4,12)
	if path!=OFF:
		ring(path,4.5,Color(SKY,.85),1.5,true)
		for d in [Vector2(-1,0),Vector2(1,0),Vector2(0,-1)]: draw_line(path+d*4.5,path+d*10.,Color(SKY,.85),1.5)
		if named and path.distance_to(gun)>13.: txt("PATH",path.x+14,path.y+12,12,SKY)
	# Hit marks around the nose
	for m in g.arena.marks:
		var big=m[2]
		var r=8. if not big else 13.
		var c=Color(RED if big else Color.WHITE,clampf(m[0]*5.,0.,1.))
		for d in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]: draw_line(gun+d*r,gun+d*(r+(9. if big else 6.)),c,3. if big else 2.)
	# Attitude ball
	var at=Vector2(224,642) if not p.touch else Vector2(255,177)
	disc(at,34,PLATE)
	var roll=atan2(j.basis.x.y,j.basis.y.y)
	var pitch=asin(clampf(-j.basis.z.y,-1.,1.))
	var along=Vector2.RIGHT.rotated(roll)
	var off=Vector2.DOWN.rotated(roll)*clampf(pitch*34.,-30.,30.)
	var half=sqrt(maxf(0.,33.*33.-off.length_squared()))
	draw_line(at+off-along*half,at+off+along*half,AMBER,2.)
	for i in 3: draw_line(at+off+Vector2.DOWN.rotated(roll)*(7.+i*7.)-along*half*(.5-i*.12),at+off+Vector2.DOWN.rotated(roll)*(7.+i*7.)+along*half*(.5-i*.12),Color(AMBER,.35),1.)
	ring(at,34,DIM,1.4)
	draw_line(at-Vector2(14,0),at-Vector2(5,0),GREEN,2.)
	draw_line(at+Vector2(5,0),at+Vector2(14,0),GREEN,2.)
	disc(at,1.6,GREEN)
	# Slip
	disc(at+Vector2(clampf(j.slip*120.,-20.,20.),41),3,AMBER if absf(j.slip)>.08 else GREEN)
# Screen direction toward something that is out of view.
func edge(g,direction):
	var side=g.cam.global_basis.transposed()*direction
	var way=Vector2(side.x,-side.y)
	return way.normalized() if way.length_squared()>.00001 else Vector2.DOWN
func silhouette(g,j):
	var at=Vector2(1112,628) if not g.pilot.touch else Vector2(352,177)
	var h=j.hull
	draw_rect(Rect2(at-Vector2(58,56),Vector2(116,112)),PLATE)
	frame(Rect2(at-Vector2(58,56),Vector2(116,112)),Color(DIM,.25),1.)
	var blink=Time.get_ticks_msec()%500<250
	for i in 8:
		var state=clampf(j.hp*.01,0.,1.) if i==0 else (0. if h.lost(i) else h.part[i])
		var shape=PackedVector2Array()
		for q in PARTS[i]: shape.append(at+Vector2(q[0],q[1]))
		shape.append(shape[0])
		if h.lost(i):
			strip(shape,Color(RED,.8 if blink else .25),1.)
			continue
		var c=GREEN.lerp(AMBER,smoothstep(1.,.6,state)).lerp(RED,smoothstep(.6,.2,state))
		if i<6 or state<.75: fan(shape.slice(0,-1),Color(c,.16 if state>.98 else .5))
		if i<6 or state<.75: strip(shape,c,1.3)
	txt("%d"%maxi(0,ceili(j.hp)),at.x-53,at.y-41,14,GREEN if j.hp>60. else (AMBER if j.hp>30. else RED))
	if h.fire(): right("FIRE",at.x+53,at.y-41,14,RED if blink else AMBER)
	elif h.leaking(): right("LEAK %d%%"%int(h.fuel*100.),at.x+53,at.y-41,13,AMBER)
func combat(g,j):
	var a=g.arena
	var s=a.selected
	if g.net.started:
		txt(g.net.status,112,38,13,DIM)
		txt(g.net.metrics(),112,55,12,DIM)
		if Time.get_ticks_msec()<g.pilots.visible_until and g.pilots.history:
			mid(g.pilots.history.back().left(70),640,672,15,AMBER)
	var sec=maxi(0,int(g.duration-g.scenario))
	right("TEST FLIGHT" if g.free_flight else ("WAITING FOR START" if g.net.waiting else "%02d:%02d   %02d K  %02d D"%[sec/60,sec%60,j.kills,j.deaths]),1258,38,16)
	for i in a.feed.size(): right(a.feed[-1-i][1],1258,60+i*17,13,Color(AMBER,clampf(a.feed[-1-i][0],0.,1.)))
	if j.visible:
		silhouette(g,j)
		stations(g,j,a,s)
	for i in mini(4,a.alerts.size()):
		var top=i==0
		var urgent=top and (a.danger or a.alerts[0]=="PULL UP" or j.stalled or j.hull.crippled())
		if urgent and Time.get_ticks_msec()%360<110: continue
		var size=21 if urgent else 15
		var width=FONT.get_string_size(a.alerts[i],HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
		draw_rect(Rect2(640-width*.5-10,112+i*25+(0 if top else 6),width+20,size+7),Color("1c0a08c0") if urgent else PLATE)
		mid(a.alerts[i],640,112+i*25+size+(0 if top else 6),size,RED if urgent else AMBER)
	if a.notice_left>0: mid(a.notice,640,512,17,AMBER)
	if not j.visible:
		draw_rect(Rect2(470,300,340,118),PLATE)
		mid("AIRCRAFT LOST",640,338,24,RED)
		mid("NEXT  "+g.Jet.FRAMES[g.airframe].title+"  IN  %.1f"%maxf(0.,a.cooldown.get(j,0.)),640,370,18,AMBER)
		mid("ESC  HANGAR  to change aircraft",640,398,13,DIM)
	if maxf(absf(j.position.x),absf(j.position.z))>14200.: mid("TURN BACK   /   RANGE LIMIT",640,277,19,AMBER)
	scope(g,j,a,s)
	for t in a.targets():
		var u=j.basis.transposed()*(t.position-j.position)
		var air=t is RigidBody3D
		var color=AMBER if t==s else (Color("ff9c91") if air else DIM)
		var pos=cue(t.position)
		var far=u.length()
		if t==s and not Rect2(20,20,1240,680).has_point(pos):
			var dir=Vector2(u.x,-u.y).normalized()
			if u.z>0: dir=Vector2(signf(u.x),.6).normalized()
			pos=Vector2(640,360)+dir*290.
			fan(PackedVector2Array([pos+dir*12.,pos+dir.rotated(2.4)*9.,pos+dir.rotated(-2.4)*9.]),AMBER)
		elif pos!=OFF and (a.vis<.74 or a.weapon==2) and (t==s or far<(9000. if air or t in a.sites else 2600.)):
			corners(pos,clampf(9000./maxf(far,1.),9.,30.),color,2. if t==s else 1.2)
			if t==s and a.weapon==0 and air and far<a.REACH[0]:
				# Where to put the nose. The arc shows range and turns solid inside 900 m.
				var mark=cue(a.lead_point())
				var close=far<900.
				ring(mark,8,Color(AMBER,1. if close else .6),2.,true)
				disc(mark,2,AMBER)
				if g.marker_names==2 or (g.marker_names==1 and g.scenario<45.): txt("SHOOT HERE",mark.x+19,mark.y-8,12,AMBER)
				arc(mark,13,-PI*.5,-PI*.5+TAU*clampf(1.-far/a.REACH[0],.02,1.),32,Color(AMBER,.8),2.)
				if far<1500.: draw_line(pos,mark,Color(AMBER,.25),1.)
		if t==s:
			var msg="%s  %.1f km"%[a.tag(t),far/1000.]
			if air:
				msg+="  "+t.frame.title
				if t.hp<100.: msg+="  %d%%"%maxi(1,ceili(t.hp))
			txt(msg,clampf(pos.x-54,15,1040),clampf(pos.y+44,55,675),14,AMBER)
			# What the AI has decided to do, straight from its own state.
			if air and g.tactics_tags and t.get_meta("ai",false):
				var word=a.tactics.label(t)
				var wide=FONT.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
				var top=Vector2(clampf(pos.x,wide*.5+20.,1260.-wide*.5),clampf(pos.y-clampf(9000./maxf(far,1.),9.,30.)-52.,92.,650.))
				var hot=t.get_meta("state",0) in [a.tactics.GUNS,a.tactics.MISSILE]
				draw_rect(Rect2(top.x-wide*.5-6.,top.y,wide+12.,18),PLATE)
				frame(Rect2(top.x-wide*.5-6.,top.y,wide+12.,18),Color(RED if hot else AMBER,.6),1.)
				mid(word,top.x,top.y+14,13,RED if hot else AMBER)
		elif pos!=OFF and (a.vis<.74 or a.weapon==2) and (air and far<9000. or far<(9000. if t in a.sites else 2600.)): txt(a.tag(t),pos.x+18,pos.y+4,12,color)
	if a.weapon==3 and j.visible:
		var t=0.
		var pos=j.position
		while t<23 and pos.y>g.terrain.ground(pos.x,pos.z):
			t+=.12
			pos=j.position+j.linear_velocity*t-Vector3.UP*(15.*t+14.*t*t)
		var fall=cue(pos)
		ring(fall,21,AMBER,2.)
		draw_line(fall-Vector2(7,0),fall+Vector2(7,0),AMBER,1.5)
		draw_line(cue(j.position-j.basis.z*1100.),fall,Color(AMBER,.3),1.)
	if a.ended or g.pilot.controls.strength("scores")>.4: scores(g,a)
# Four weapon stations with the seeker state on the one in use
func stations(g,j,a,s):
	var full=a.loadout(j)
	var x=420.
	var y=640.
	if g.pilot.touch:
		x=400.
		y=684.
	for i in 4:
		var box=Rect2(x+i*84,y,80,30)
		if g.pilot.touch: box=Rect2(x+i*78,y,74,30)
		var on=i==a.weapon
		draw_rect(box,PLATE if not on else Color("3a2208c8"))
		frame(box,AMBER if on else Color(DIM,.25),1.3)
		var c=AMBER if on else DIM
		if full[i]==0: c=Color(DIM,.25)
		elif a.ammo[i]<=0: c=RED
		txt(["GUN","HEAT","RDR","BOMB"][i],box.position.x+6,box.position.y+20,13,c)
		right(str(a.ammo[i]) if full[i] else "—",box.end.x-6,box.position.y+20,15,c)
	var foot=Vector2(x+344,y+13) if not g.pilot.touch else Vector2(x,y-9)
	txt("FLR %02d  CHF %02d"%[a.decoys[0],a.decoys[1]],foot.x,foot.y,13,GREEN if a.decoys[0]>2 and a.decoys[1]>2 else AMBER)
	if a.weapon in [1,2]:
		var fraction=clampf(a.lock/a.LOCK[a.weapon],0.,1.)
		var reason=a.seeker_reason()
		var ready=fraction>=.9999 and reason==""
		var color=GREEN if ready else AMBER
		mid(reason if reason else ("LOCKED   /   FIRE" if ready else "ACQUIRING"),640,588,15,color)
		draw_rect(Rect2(540,595,200,3),Color(DIM,.25))
		draw_rect(Rect2(540,595,200*fraction,3),color)
		if s and fraction>0.: arc(cue(s.position),27,-PI*.5,TAU*fraction-PI*.5,48,color,2.4,true)
func scope(g,j,a,s):
	var center=Vector2(104,177) if g.pilot.touch else Vector2(104,622)
	var r=72.
	disc(center,r,Color("04140dd8"))
	var sweep=fmod(Time.get_ticks_msec()*.0011,TAU)
	for i in 12: draw_line(center,center+Vector2.UP.rotated(sweep-i*.045)*r,Color(.5,1.,.62,.20*(1.-i/12.)),2.)
	for q in [.34,.68]: ring(center,r*q,Color(DIM,.22),1.)
	draw_line(center-Vector2(r,0),center+Vector2(r,0),Color(DIM,.2))
	draw_line(center-Vector2(0,r),center+Vector2(0,r),Color(DIM,.2))
	ring(center,r,DIM,1.4)
	fan(PackedVector2Array([center+Vector2(0,-6),center+Vector2(-4,4),center+Vector2(4,4)]),GREEN)
	txt("9 KM",center.x+44,center.y+r+4,11,DIM)
	for c in a.contacts():
		var dot=center+c.dir*(r-5.)
		var tint=AMBER if c.node==s else (Color("ff9c91") if c.air else DIM)
		if c.air: fan(PackedVector2Array([dot+Vector2(0,-4),dot+Vector2(-4,3),dot+Vector2(4,3)]),tint)
		else: draw_rect(Rect2(dot-Vector2.ONE*2.5,Vector2.ONE*5.),tint)
		if c.node==s: ring(dot,8,tint,1.6)
func scores(g,a):
	draw_rect(Rect2(385,154,510,405),Color("071012ee"))
	frame(Rect2(385,154,510,405),DIM,1.)
	txt("RANGE FFA",410,188,21,AMBER)
	right("K     D     PTS",870,188,15,DIM)
	var sorted=g.actors.filter(func(t):return not t.get_meta("parked",false))
	sorted.sort_custom(func(l,r):return l.kills>r.kills)
	for i in mini(12,sorted.size()):
		var t=sorted[i]
		var c=GREEN if t!=g.player else AMBER
		txt(t.callsign,410,222+i*25,17,c)
		txt(t.frame.title,570,222+i*25,13,DIM)
		right("%02d    %02d    %04d"%[t.kills,t.deaths,t.kills*100],870,222+i*25,17,c)
	if a.ended: mid("MATCH OVER   /   %s  RESTART"%g.pilot.controls.hint("reset"),640,540,18,AMBER)
func telemetry(g,j):
	var f=j.frame
	var weight=j.mass*9.81
	var lines=["%s  %.0f kg  hull %.0f"%[f.title,j.mass,j.hp],
		"LIFT %6.0f kN   %4.1f g"%[j.lift*.001,j.gs],
		"DRAG %6.0f kN   THRUST %4.0f kN   T-D/W %+.2f"%[j.drag*.001,j.thrust*.001,(j.thrust-j.drag)/weight],
		"Ps %+5.0f m/s    TURN %4.1f deg/s"%[(j.thrust-j.drag)*j.speed/weight,j.turn_rate],
		"AOA %4.1f / %.0f   SLIP %+4.1f"%[rad_to_deg(j.aoa),j.tune.stall,rad_to_deg(j.slip)],
		"ELEV %+.2f  RUD %+.2f  AIL %+.2f   SPOOL %.2f"%[j.surfaces.x,j.surfaces.y,j.surfaces.z,j.spool],
		"RATE %s"%str((j.basis.transposed()*j.angular_velocity).snapped(Vector3.ONE*.01)),
		"CLOUD %.2f   %s"%[g.arena.vis,g.weather.SKIES[g.weather.sky].title],
		"JET %d us   PHYS %.2f ms   FPS %d   DRAWS %d"%[j.elapsed_us,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.,Engine.get_frames_per_second(),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]]
	draw_rect(Rect2(852,86,392,lines.size()*17+12),PLATE)
	for i in lines.size(): txt(lines[i],862,105+i*17,13)
# Why the selected AI does what it does. The scores live on the host only.
func minds(g):
	var a=g.arena
	var t=a.selected if a.selected is RigidBody3D and a.selected.get_meta("ai",false) else null
	for x in g.actors:
		if not t and x.visible and x.get_meta("ai",false): t=x
	if not t: return
	var lines=["%s   %s   %s"%[a.tag(t),t.frame.title,a.tactics.LEVELS[a.tactics.level(t)]],"STATE  "+a.tactics.label(t)]
	var m=t.get_meta("mind",{})
	var known=not g.net.started or g.net.server
	if known and m:
		var foe=m.foe if is_instance_valid(m.foe) else null
		lines.append("FOR  %.1f s    BECAUSE  %s"%[g.scenario-m.since,m.why])
		lines.append("AGAINST  %s"%(a.tag(foe)+"  %.1f km"%(t.position.distance_to(foe.position)*.001) if foe else "NOBODY"))
		var arms=t.get_meta("arms")
		var track=a.tactics.tracking.get(t)
		var wait=maxf(0.,maxf(m.launch,t.get_meta("next",0.))-g.scenario)
		lines.append("GUN %d   HEAT %d   RDR %d   %s"%[arms[0],arms[1],arms[2],"LOCK %.1f s"%track[1] if track else ("NEXT MISSILE %.0f s"%wait if wait>0. else "MISSILE READY")])
		lines.append("FLR %d   CHF %d   AB %s"%(t.get_meta("decoys")+["HOT" if t.cooked else "%d%%"%int(100.-t.heat*100.)]))
		lines.append("SPEED %d%% of best turning speed"%int(100.*t.speed/a.tactics.corner(t)))
	else: lines.append("Reasons are only known to the host")
	var order=range(m.scores.size()) if known and m else []
	order=order.filter(func(i): return m.scores[i]>.01)
	order.sort_custom(func(x,y): return m.scores[x]>m.scores[y])
	order=order.slice(0,4)
	var top=46. if not g.debug else 262.
	draw_rect(Rect2(852,top,392,(lines.size()+order.size())*17+14),PLATE)
	for i in lines.size(): txt(lines[i],862,top+19+i*17,13,AMBER if i==1 else GREEN)
	for i in order.size():
		var y=top+19+(lines.size()+i)*17
		draw_rect(Rect2(1040,y-9,clampf(m.scores[order[i]]/1.6,0.,1.)*150.,8),Color(AMBER if order[i]==m.state else DIM,.5))
		txt(a.tactics.LABEL[order[i]],862,y,12,AMBER if order[i]==m.state else DIM)
		right("%.2f"%m.scores[order[i]],1234,y,12,DIM)
func touch_pad(j,p):
	for r in [p.MODE_RECT,p.LOCK_RECT,p.VIEW_RECT,p.ZOOM_RECT]:
		draw_rect(r,PLATE)
		frame(r,Color(GREEN,.4),1.)
	txt("STICK / "+("MANUAL" if p.touch_manual else "CURSOR"),57,400,16)
	txt("1×" if p.zoom else "ZOOM",1186,102,16)
	txt("VIEW / "+p.view_name(),951,102,16)
	txt("RELEASE CAM" if p.locked else "TRACK TARGET",951,164,16,AMBER if p.locked else GREEN)
	txt("◀  YAW            YAW  ▶",47,699,16)
	ring(Vector2(165,550),105,Color(GREEN,.5),2)
	disc(Vector2(165,550)+p.stick*105.,30,Color(GREEN,.35))
	draw_line(Vector2(365,653),Vector2(365,390),Color(GREEN,.5),6)
	disc(Vector2(365,653-minf(1.,j.throttle)*205.),14,AMBER)
	for i in p.spots.size():
		var a=p.spots[i]
		disc(a,44*p.size,PLATE)
		ring(a,44*p.size,RED if i==0 else Color(GREEN,.6),1.8)
		mid(p.actions[i].to_upper(),a.x,a.y+5,14)
