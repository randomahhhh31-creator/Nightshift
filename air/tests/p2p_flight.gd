extends SceneTree
# A cannon chase between separate processes. netlab/lab.sh runs both ends behind simulated
# routers. The host weaves, a guest follows and shoots, and the two records are compared.
# Args: role=host|guest guests=1 secs=20 path=p2p|legacy share=<file> stun=<address, legacy only>
const Config=preload("res://p2p/config.gd")
class OldRelay extends "res://network/room_relay.gd":
	func open_socket():
		socket.supported_protocols=PackedStringArray(["mqtt"])
		socket.inbound_buffer_size=65536
		socket.outbound_buffer_size=32768
		if socket.connect_to_url(Config.value("broker"))!=OK: error="connect"
class Session extends "res://network/p2p_session.gd":
	var log={}
	var errors=[]
	var gaps=[]
	var heard=0
	var stun=""
	func opened(game,host,given):
		# The 1.8.0 duel, unchanged except for where the lab keeps its servers.
		g=game
		server=host
		online=true
		expires=Time.get_ticks_msec()+600000
		code=given
		relay=OldRelay.new()
		relay.direct_allowed=true
		relay.start(code,host)
		enter(host)
	func close(): pass
	func network(dt):
		super.network(dt)
		if relay and relay.direct.started and relay.direct.query!=-1:
			IP.erase_resolve_item(relay.direct.query)
			relay.direct.query=-1
			relay.direct.stun=stun
	func apply_snapshot(v):
		var t=incoming
		super.apply_snapshot(v)
		if incoming==t: return
		var now=Time.get_ticks_usec()*.001
		if heard and g.scenario>3.: gaps.append(now-heard)
		heard=now
		if not room and g.scenario>3.: errors.append(g.player.sync_error.length())
	func correct(j,p,u):
		super.correct(j,p,u)
		if room and g.scenario>3.: errors.append(own_error)
	func tick(dt):
		super.tick(dt)
		if not joined or waiting: return
		# Key each picture by the guest tick whose input the host is running.
		var key=frames
		if server: key=slots.values()[0].feed.next if room else int(slots.values()[0].seq)
		if not log.has(key): log[key]=[g.player.position if server else g.actors[0].position,slots.values()[0].jet.position if server else g.player.position,g.scenario]
var opt={"role":"host","guests":"1","secs":"20","path":"p2p","share":"/tmp/nightshift_race","stun":"203.0.113.10","index":"1"}
var g
var hits=0.
func pct(list,q):
	if not list: return -1.
	var s=list.duplicate()
	s.sort()
	return snappedf(s[clampi(ceili(s.size()*q)-1,0,s.size()-1)],.001)
func spread(list): return [pct(list,.5),pct(list,.95),pct(list,.99),pct(list,1.)]
func _initialize(): call_deferred("run")
func fail(what):
	print("FLIGHT FAIL ",what," ",g.net.status)
	quit(1)
func run():
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2 and opt.has(p[0]): opt[p[0]]=p[1]
	var host=opt.role=="host"
	var legacy=opt.path=="legacy"
	g=preload("res://main.tscn").instantiate()
	var n=Session.new()
	n.stun=opt.stun
	g.net=n
	root.add_child(g)
	var code=""
	if host:
		if not g.panel.visible: g.toggle()
		if legacy: n.opened(g,true,Crypto.new().generate_random_bytes(12).hex_encode().to_upper())
		else: n.open(g,true,true)
		var f=FileAccess.open(opt.share,FileAccess.WRITE)
		f.store_string(n.code)
		f.close()
	else:
		for i in 300:
			await create_timer(.1).timeout
			if FileAccess.file_exists(opt.share) and FileAccess.get_file_as_string(opt.share).length()==24: break
		code=FileAccess.get_file_as_string(opt.share)
		if legacy: n.opened(g,false,code)
		else: n.open(g,false,true,code)
	var t0=Time.get_ticks_msec()
	while not n.joined or (host and n.slots.size()<int(opt.guests)):
		await physics_frame
		if Time.get_ticks_msec()-t0>40000: return fail("join")
	var setup=Time.get_ticks_msec()-t0
	if host:
		await create_timer(1.5).timeout
		n.begin_match()
		var first=n.slots.values()[0].jet
		g.player.position=Vector3(0,2600,3000)
		first.position=Vector3(0,2600,3600)
	while n.waiting: await physics_frame
	var rounds=0
	var a=g.arena
	var cpu=[]
	while g.scenario<float(opt.secs) and n.joined:
		await physics_frame
		cpu.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)
		if host:
			# Steady weaving turns, about 4 g.
			g.pilot.heading=sin(g.scenario*.55)*.9
			g.pilot.tilt=sin(g.scenario*.4)*.12
			g.pilot.dry=.7
			hits+=maxf(0.,100.-g.player.hp)/18.
			g.player.hp=100.
		elif opt.index=="1" and g.actors[0]!=g.player and g.actors[0].visible:
			a.selected=g.actors[0]
			var lead=a.selected.position+a.selected.linear_velocity*a.selected.position.distance_to(g.player.position)/1060.
			if legacy and n.state.has(a.selected): lead=a.selected.position+n.state[a.selected][2]*a.selected.position.distance_to(g.player.position)/1060.
			g.pilot.align_to(g.player.position.direction_to(lead))
			g.pilot.dry=clampf(.7+(g.player.position.distance_to(a.selected.position)-450.)*.002,.3,1.)
			if g.scenario>4. and (-g.player.basis.z).dot(g.player.position.direction_to(lead))>.9985:
				var before=a.delay
				g.action("fire")
				if a.delay>before: rounds+=1
	if not n.joined: return fail("lost")
	var result={"role":opt.role,"path":opt.path,"join_ms":setup,"hud":n.metrics(),"physics_ms":spread(cpu)}
	if host:
		var out={}
		for k in n.log: out[str(k)]=[n.log[k][0].x,n.log[k][0].y,n.log[k][0].z,n.log[k][1].x,n.log[k][1].y,n.log[k][1].z,n.log[k][2]]
		var f=FileAccess.open(opt.share+".tmp",FileAccess.WRITE)
		f.store_string(JSON.stringify(out))
		f.close()
		DirAccess.rename_absolute(opt.share+".tmp",opt.share+".truth")
		result.hits=snappedf(hits,.1)
		result.rounds=640-n.slots.values()[0].ammo[0]
		result.late_inputs=n.underruns
		await create_timer(3.).timeout
	else:
		for i in 100:
			if FileAccess.file_exists(opt.share+".truth"): break
			await create_timer(.1).timeout
		var truth=JSON.parse_string(FileAccess.get_file_as_string(opt.share+".truth"))
		var aimed=[]
		var mine=[]
		for k in n.log:
			if not truth or not truth.has(str(k)) or n.log[k][2]<3.: continue
			var t=truth[str(k)]
			aimed.append(n.log[k][0].distance_to(Vector3(t[0],t[1],t[2])))
			mine.append(n.log[k][1].distance_to(Vector3(t[3],t[4],t[5])))
		# Same guest tick on two computers: the target as aimed at against the target as tested.
		result.target_error_m=spread(aimed)
		if opt.index=="1": result.own_error_m=spread(mine)
		result.own_correction_m=spread(n.errors)
		result.update_gap_ms=spread(n.gaps)
		result.compared=aimed.size()
		result.fired=rounds
	print("FLIGHT RESULT ",JSON.stringify(result))
	print("FLIGHT PASS")
	if n.room: n.room.close()
	if n.relay: n.relay.close()
	for p in g.audio.get_children(): p.stop()
	await create_timer(.2).timeout
	quit(0)
