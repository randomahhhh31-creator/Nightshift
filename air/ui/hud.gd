extends Control
var game
const GREEN=Color("cbffd5")
const AMBER=Color("ffb058")
func txt(s,x,y,n=17,c=GREEN):
	var f=ThemeDB.fallback_font
	draw_string_outline(f,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,n,4,Color("182326cc"))
	draw_string(f,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,n,c)
func cue(v):
	if game.cam.is_position_behind(v): return Vector2(-500,-500)
	return game.cam.unproject_position(v)*Vector2(1280,720)/Vector2(game.view.size)
func _draw():
	var g=game
	if not g or not g.player or g.panel.visible: return
	var j=g.player
	var p=g.pilot
	txt("≡   SYS" if p.touch else "Esc   /   SYS",22,41)
	txt("N S    /    A I R",155,41)
	if p.edit: txt("DRAG BUTTONS    /    TAP SYS TO FLY",435,91,18,AMBER)
	txt("%04d   KPH"%int(j.speed*3.6),62,328,24)
	txt("THR    %03d%%"%int(j.throttle*100.),62,357,18,AMBER if j.boost else GREEN)
	txt("%05d   M"%int(j.position.y),1072,282,24)
	txt("%+.1f   G"%j.gs,1072,311)
	var target=cue(j.position+j.aim*2000.)
	if not p.manual_mode and not p.free:
		if target==Vector2(-500,-500):
			var relative=g.cam.global_basis.transposed()*j.aim
			var bearing=Vector2(relative.x,-relative.y)
			target=Vector2(640,360)+(bearing.normalized() if bearing.length_squared()>.00001 else Vector2.DOWN)*900.
		var ring=target.clamp(Vector2(24,24),Vector2(1256,696))
		draw_circle(ring,17,Color("10222ab0"),false,4.,true)
		draw_circle(ring,17,GREEN,false,2.,true)
		draw_circle(ring,2.3,GREEN)
		if p.locked:
			if target!=ring:
				var arrow=(target-ring).normalized()
				draw_polyline(PackedVector2Array([ring+arrow.rotated(-.55)*10.,ring+arrow*21.,ring+arrow.rotated(.55)*10.]),AMBER,3.,true)
			txt("AIM",clampf(ring.x+23,10,1225),clampf(ring.y-12,20,698),14,GREEN)
	if p.locked and is_instance_valid(p.tracked): txt("TRACKING    /    "+g.arena.tag(p.tracked),535,76,18,AMBER)
	if p.view_notice>0.: txt("VIEW    /    "+p.view_name(),566,550,17)
	if p.using_pad: txt("PAD    /    "+("MANUAL" if p.pad_manual else "CURSOR"),34,84,16)
	var gun=cue(j.position-j.basis.z*1100.)
	draw_line(gun-Vector2(9,0),gun+Vector2(9,0),GREEN,2)
	draw_line(gun-Vector2(0,9),gun+Vector2(0,9),GREEN,2)
	combat(g,j)
	txt("M %.2f     TURN %.1f°/s"%[j.mach,j.turn_rate],62,302,15)
	txt("AOA  %.1f°"%rad_to_deg(j.aoa),1072,254,16,AMBER if j.buffet else GREEN)
	if g.debug:
		txt("V/S %+.1f    AOA %.1f    L %.0f   D %.0f"%[j.linear_velocity.y,rad_to_deg(j.aoa),j.lift,j.drag],24,108)
		txt("RATE "+str(j.angular_velocity.snapped(Vector3.ONE*.01))+"   CMD "+str(j.controls.snapped(Vector3.ONE*.01)),24,133)
		txt("BODY %d us     PHYS %.2f ms     FPS %d"%[j.elapsed_us,Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.,Engine.get_frames_per_second()],24,157)
	if p.touch:
		for r in [p.MODE_RECT,p.LOCK_RECT,p.VIEW_RECT,p.ZOOM_RECT]:
			draw_rect(r,Color("0b212ccc"))
			draw_rect(r,Color(GREEN,.65),false,1.)
		txt("STICK   /   "+("MANUAL" if p.touch_manual else "CURSOR"),57,401,18)
		txt("1×" if p.zoom else "ZOOM",1182,103,17)
		txt("VIEW    /    "+p.view_name(),951,103,17)
		txt("RELEASE CAM" if p.locked else "TRACK TARGET",951,165,17,AMBER if p.locked else GREEN)
		txt("◀   YAW                 YAW   ▶",47,699,18)
		draw_circle(Vector2(165,550),105,GREEN,false,2)
		draw_circle(Vector2(165,550)+p.stick*105.,30,Color(GREEN,.4))
		draw_line(Vector2(365,653),Vector2(365,390),GREEN,6)
		draw_circle(Vector2(365,653-j.throttle*205.),14,AMBER)
		for i in p.spots.size():
			var a=p.spots[i]
			draw_circle(a,44*p.size,Color("13202780"))
			draw_circle(a,44*p.size,GREEN,false,1.5)
			txt(p.actions[i].to_upper(),a.x-28,a.y+5,14)
	elif p.using_pad:
		txt("%s  Mode     %s  Track     %s  Look     %s  Camera     %s  Target     %s  Weapon     %s  Fire"%["mode","track","look","view","target","weapon","fire"].map(p.controls.pad_hint),260,681,16)
	elif g.scenario<12.: txt("Mouse  Aim     %s / %s  Thrust     %s  Boost     %s  Look     %s  Track     %s  View     Esc  Menu"%["throttle_up","throttle_down","boost","look","track","view"].map(p.controls.hint),247,681)


func combat(g,j):
	var a=g.arena
	var s=a.selected
	if g.net.started:
		txt(g.net.status,345,42,16,AMBER)
		txt(g.net.metrics(),345,66,16)
		if g.net.joined: txt("SYS   /   CHAT",755,41,14)
		if Time.get_ticks_msec()<g.pilots.visible_until and g.pilots.history:
			txt(g.pilots.history.back().left(62),345,658,16,AMBER)
	var sec=maxi(0,int(g.duration-g.scenario))
	txt("FREE FLIGHT" if g.free_flight else ("WAITING FOR START" if g.net.waiting else "FFA     %02d:%02d     %02d K   %02d D"%[sec/60,sec%60,j.kills,j.deaths]),913,41)
	if a.weapon in [1,2]:
		var fraction=clampf(a.lock/a.LOCK[a.weapon],0.,1.)
		var reason=a.seeker_reason()
		var ready=fraction>=.9999 and reason==""
		var color=GREEN if ready else AMBER
		var info=reason if reason else ("READY   /   FIRE" if ready else "ACQUIRING   %d%%"%int(100*fraction))
		draw_rect(Rect2(472,517,336,50),Color("081624e6"))
		txt(a.LABEL[a.weapon]+"   "+info,484,545,16,color)
		draw_rect(Rect2(482,553,316,5),Color("475563"))
		draw_rect(Rect2(482,553,316*fraction,5),color)
		if s and fraction>0.:
			draw_arc(cue(s.position),25,-PI*.5,TAU*fraction-PI*.5,48,color,3.,true)
	txt(a.LABEL[a.weapon]+"    "+str(a.ammo[a.weapon]),560,593,21)
	txt("FLR  %02d    CHF  %02d    HULL  %03d"%[a.decoys[0],a.decoys[1],maxi(0,j.hp)],500,621,15)
	for i in mini(4,a.alerts.size()):
		var color=Color("ff775a") if i==0 else AMBER
		var y=116+i*28
		draw_rect(Rect2(465,y,350,26),Color("160f16bc"))
		txt(a.alerts[i],485,y+20,18,color)
	if a.notice_left>0: txt(a.notice,536,102,19,AMBER)
	if not j.visible: txt("REDEPLOY    %.1f"%a.cooldown.get(j,0.),521,410,23,AMBER)
	if maxf(absf(j.position.x),absf(j.position.z))>14200.: txt("TURN BACK   /   RANGE LIMIT",498,277,19,AMBER)
	var center=Vector2(120,177 if g.pilot.touch else 555)
	draw_circle(center,85,Color("071a22cd"))
	draw_circle(center,85,GREEN,false,1.5)
	draw_circle(center,42,Color(GREEN,.42),false,1.)
	draw_line(center-Vector2(83,0),center+Vector2(83,0),Color(GREEN,.4))
	draw_line(center-Vector2(0,83),center+Vector2(0,83),Color(GREEN,.4))
	draw_colored_polygon(PackedVector2Array([center+Vector2(0,-7),center+Vector2(-4,5),center+Vector2(4,5)]),GREEN)
	txt("RADAR    /    9 KM",center.x-55,center.y+104,14)
	for c in a.contacts():
		var dot=center+c.dir*79.
		var tint=AMBER if c.node==s else (Color("ff9c91") if c.air else GREEN)
		if c.air:
			draw_colored_polygon(PackedVector2Array([dot+Vector2(0,-5),dot+Vector2(-5,4),dot+Vector2(5,4)]),tint)
		else: draw_rect(Rect2(dot-Vector2.ONE*3.5,Vector2.ONE*7.),tint)
		if c.node==s:
			draw_circle(dot,10,tint,false,2.)
			draw_line(center,dot,Color(tint,.65),1.)
			txt(("LOCK  " if c.locked else "")+"%.1f km"%(c.distance/1000.),center.x+94,center.y,15,tint)
	for t in a.targets():
		var u=j.basis.transposed()*(t.position-j.position)
		var color=AMBER if t==s else (Color("ff9c91") if t is RigidBody3D else GREEN)
		var pos=cue(t.position)
		if t==s and not Rect2(20,20,1240,680).has_point(pos):
			var dir=Vector2(u.x,-u.y).normalized()
			if u.z>0: dir=Vector2(signf(u.x),.6).normalized()
			pos=Vector2(640,360)+dir*298.
			txt("◆",pos.x,pos.y,21,AMBER)
		elif a.vis<.74 or a.weapon==2:
			draw_rect(Rect2(pos-Vector2.ONE*14,Vector2.ONE*28),color,false,2.)
			if t==s and a.weapon==0: draw_circle(cue(a.lead_point()),6,AMBER,false,2.)
		if t==s:
			var msg=a.tag(t)+"   %04d m"%u.length()
			if a.weapon in [1,2]: msg+=("    LOCK" if a.lock>=a.LOCK[a.weapon] else "    %02d%%"%int(a.lock*100./a.LOCK[a.weapon]))
			txt(msg,clampf(pos.x-54,15,1040),clampf(pos.y+39,55,675),16,AMBER)
		elif pos.x>0 and (a.vis<.74 or a.weapon==2 or (t is RigidBody3D and not t.get_meta("ai",false))): txt(a.tag(t),pos.x+18,pos.y+5,17,color)
	if a.weapon==3:
		var t=0.
		var pos=j.position
		while t<23 and pos.y>g.terrain.ground(pos.x,pos.z):
			t+=.12
			pos=j.position+j.linear_velocity*t-Vector3.UP*(15.*t+14.*t*t)
		draw_circle(cue(pos),21,AMBER,false,2.)
	if not g.pilot.touch and not g.pilot.using_pad and g.scenario>=12.: txt("%s   Fire     %s   Target     %s   Weapon     %s   Flare     %s   Chaff     %s   Scores"%["fire","target","weapon","flare","chaff","scores"].map(g.pilot.controls.hint),305,683,16)
	if a.ended or g.pilot.controls.strength("scores")>.4:
		draw_rect(Rect2(385,154,510,405),Color("101e26ee"))
		txt("RANGE FFA      /      K     D     PTS",426,202,21)
		var sorted=g.actors.filter(func(t):return not t.get_meta("parked",false))
		sorted.sort_custom(func(l,r):return l.kills>r.kills)
		for i in mini(12,sorted.size()):
			var t=sorted[i]
			txt("%-15s %02d    %02d     %04d"%[t.callsign,t.kills,t.deaths,t.kills*100],428,231+i*24)
		if a.ended: txt("MATCH OVER      /      %s   RESTART"%g.pilot.controls.hint("reset"),430,539,20,AMBER)
