extends SceneTree
# Plays the real game as one of two or more separate processes and measures synchronization.
# netlab/lab.sh runs a host and guests behind simulated routers. Both ends drive themselves.
# Args: role=host|guest guests=1 secs=20 path=p2p|mqtt cap=10 share=<file>
const Config=preload("res://p2p/config.gd")
class OldBus extends "res://room_relay.gd":
	# The 1.8.0 path against the lab broker. "cap" copies the public broker, which passes about
	# ten messages from one client each second and discards the rest.
	static var cap=0.
	var window=0
	var used=0
	func open_socket():
		socket.supported_protocols=PackedStringArray(["mqtt"])
		socket.inbound_buffer_size=65536
		socket.outbound_buffer_size=32768
		if socket.connect_to_url(Config.value("broker"))!=OK: error="connect"
	func write(kind,body):
		if kind==48 and cap>0.:
			if Time.get_ticks_msec()-window>=1000:
				window=Time.get_ticks_msec()
				used=0
			used+=1
			if used>cap: return
		super.write(kind,body)
class Link extends "res://duel.gd":
	var track={}
	var own=[]
	var pack_errors=[]
	var steps=[]
	var gaps=[]
	var seen_stamp=-1.
	var seen_ms=0
	var before=0.
	var clock={}
	var ages=[]
	func create_bus(): return OldBus.new()
	func tick(dt,_keys):
		var c=game.sim.player
		var goal=sin(game.sim.clock*.9+c.id*2.)*3.
		super.tick(dt,Vector3(clampf(game.road.bend(c.d+c.v*.25)*c.v*c.v*.02+(goal-c.x)*.09-c.motor.yaw*2.2,-1.,1.),1. if c.v<45. else .4,0.))
		if game.mode!="race" or not game.sim: return
		var row=[]
		for car in game.sim.cars.slice(0,names.size()): row.append_array([snappedf(car.d,.001),snappedf(car.x,.001)])
		track[roundi(game.sim.clock*60.)]=row
		if server: clock[roundi(game.sim.clock*60.)]=Time.get_unix_time_from_system()
		elif game.sim.clock>3.: ages.append([motion.last_stamp,Time.get_unix_time_from_system()])
		if game.sim.clock>3.: steps.append(absf(c.d-before-c.v*dt))
		before=c.d
	func _process(dt):
		super._process(dt)
		if server or game.mode!="race" or not game.sim or motion.last_stamp==seen_stamp or motion.last_stamp<3.: return
		var now=Time.get_ticks_msec()
		if seen_ms: gaps.append(now-seen_ms)
		seen_ms=now
		seen_stamp=motion.last_stamp
		own.append(motion.errors[game.sim.player.id].length())
		pack_errors.append(motion.correction)
var opt={"role":"host","guests":"1","secs":"20","path":"p2p","cap":"0","share":"/tmp/nightshift_race","bots":"2"}
func pct(list,q):
	if not list: return -1.
	var s=list.duplicate()
	s.sort()
	return snappedf(s[clampi(ceili(s.size()*q)-1,0,s.size()-1)],.001)
func spread(list): return [pct(list,.5),pct(list,.95),pct(list,.99),pct(list,1.)]
func _initialize(): call_deferred("run")
func finish(code):
	quit(code)
func run():
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2 and opt.has(p[0]): opt[p[0]]=p[1]
	Config.all().transport="legacy" if opt.path=="mqtt" else "p2p"
	OldBus.cap=float(opt.cap)
	var host=opt.role=="host"
	var me="host" if host else "guest"+str(OS.get_process_id())
	var game=preload("res://main.tscn").instantiate()
	var link=Link.new()
	game.link=link
	root.add_child(game)
	link.username=me.left(12)
	game.choice=1 if host else 3
	if host:
		DirAccess.remove_absolute(opt.share+".truth")
		game.laps=5
		link.connect_room(true,true)
		var f=FileAccess.open(opt.share,FileAccess.WRITE)
		f.store_string(link.code)
		f.close()
	else:
		for i in 300:
			await create_timer(.1).timeout
			if FileAccess.file_exists(opt.share) and FileAccess.get_file_as_string(opt.share).length()==24: break
		link.code=FileAccess.get_file_as_string(opt.share)
		link.join()
	var t0=Time.get_ticks_msec()
	while not link.active or link.names.size()<int(opt.guests)+1:
		await process_frame
		if not link.relay or Time.get_ticks_msec()-t0>40000:
			print("RACE FAIL join ",link.message)
			return finish(1)
	var setup=Time.get_ticks_msec()-t0
	if host:
		await create_timer(2.).timeout
		link.bots=int(opt.bots)
		link.launch()
	var cpu=Time.get_ticks_usec()
	while link.relay and not (game.mode=="race" and game.sim.clock>float(opt.secs)):
		await process_frame
		if Time.get_ticks_msec()-t0>(float(opt.secs)+60.)*1000.: break
	if not link.relay or game.mode!="race":
		print("RACE FAIL ",game.mode," ",link.message)
		return finish(1)
	var result={"role":opt.role,"path":opt.path,"join_ms":setup,"hud":link.stats.summary(),"state":link.stats.extra}
	if host:
		var f=FileAccess.open(opt.share+".tmp",FileAccess.WRITE)
		f.store_string(JSON.stringify([link.track,link.clock]))
		f.close()
		DirAccess.rename_absolute(opt.share+".tmp",opt.share+".truth")
		result.late_commands=link.grid.get("late_inputs")
		await create_timer(4.).timeout
	else:
		result.updates=link.own.size()
		result.update_gap_ms=spread(link.gaps)
		result.own_correction_m=spread(link.own)
		result.pack_correction_m=spread(link.pack_errors)
		result.lead=link.grid.get("ahead")
		for i in 100:
			if FileAccess.file_exists(opt.share+".truth"): break
			await create_timer(.1).timeout
		var truth=JSON.parse_string(FileAccess.get_file_as_string(opt.share+".truth"))
		var wall=truth[1] if truth else {}
		truth=truth[0] if truth else null
		var old=[]
		for item in link.ages:
			var made=wall.get(str(roundi(item[0]*60.)))
			if made: old.append((item[1]-made)*1000.)
		result.state_age_ms=spread(old)
		var mine=[]
		var theirs=[]
		var seat=link.grid.slot
		for n in link.track:
			if n<180 or not truth or not truth.has(str(n)): continue
			for i in link.names.size():
				var a=link.track[n]
				var b=truth[str(n)]
				if b.size()!=a.size(): continue
				(mine if i==seat else theirs).append(Vector2(a[2*i]-b[2*i],a[2*i+1]-b[2*i+1]).length())
		# Same race clock, two computers: how far apart are the two pictures of each car?
		result.disagree_own_m=spread(mine)
		result.disagree_others_m=spread(theirs)
	result.step_error_m=spread(link.steps)
	print("RACE RESULT ",JSON.stringify(result))
	print("RACE PASS")
	link.shutdown()
	for p in game.sound.get_children(): p.stop()
	await create_timer(.2).timeout
	finish(0)
