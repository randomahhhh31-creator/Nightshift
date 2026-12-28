extends SceneTree
# Live measurement of the real room codec through the public broker. Synthetic
# random room, no game or profile. Both ends share one clock, so one-way age is exact.
# Uses the live public broker, so keep runs short and at game rates.
# Args: -- routes=ie,ie hz=15 floats=180 ihz=10 phz=2 guests=1 secs=45
# routes: dns, or node addresses recorded 2026-12-28: ie (Ireland), or (Oregon).
const Bus=preload("res://room_relay.gd")
const NODES={"ie":"34.243.217.54","or":"44.232.241.40"}
var opt={"routes":"dns,dns","hz":"15","floats":"180","secs":"45","ihz":"10","phz":"2","guests":"1"}
func _initialize(): call_deferred("run")
func pct(a,q): return snappedf(a[clampi(ceili(a.size()*q)-1,0,a.size()-1)],.1) if a else -1.
func run():
	for a in OS.get_cmdline_user_args():
		var p=a.split("=")
		if p.size()==2: opt[p[0]]=p[1]
	var routes=opt.routes.split(",")
	var hz=float(opt.hz)
	var secs=float(opt.secs)
	var secret="FA12"+Crypto.new().generate_random_bytes(10).hex_encode().to_upper()
	var buses=[]
	for i in 1+int(opt.guests): buses.append(Bus.new())
	var t0=Time.get_ticks_usec()
	for i in buses.size():
		var b=buses[i]
		b.shared=true
		b.configure(secret,i==0)
		if NODES.has(routes[mini(i,1)]):
			b.socket.supported_protocols=PackedStringArray(["mqtt"])
			b.socket.inbound_buffer_size=65536
			b.socket.outbound_buffer_size=32768
			b.socket.connect_to_url("wss://"+NODES[routes[mini(i,1)]]+":8084/mqtt",TLSOptions.client(null,"broker.emqx.io"))
		else: b.open_socket()
	var prev=t0
	while not buses.all(func(b): return b.online):
		var n=Time.get_ticks_usec()
		for b in buses: b.poll((n-prev)*1e-6)
		prev=n
		if buses.any(func(b): return b.error!="") or n-t0>15000000:
			print("SETUP FAIL ",buses.map(func(b): return b.error))
			quit(1)
			return
		await process_frame
	var setup=(Time.get_ticks_usec()-t0)*.001
	var start=Time.get_ticks_usec()
	var pad=PackedFloat32Array()
	pad.resize(int(opt.floats))
	var ns=0
	var ni=0
	var np=0
	var probes={}
	var rtts=[]
	var ages=[]
	var in_ages=[]
	var gap=0.
	var last=0.
	var expired=0
	var late=0
	var frame_max=0.
	var queue=0
	while true:
		var now=Time.get_ticks_usec()
		frame_max=maxf(frame_max,(now-prev)*.001)
		var el=(now-start)*1e-6
		if el<secs:
			if el*hz>=ns:
				buses[0].send(34,[0,ns,fmod(el,1000.)]+Array(pad),true)
				ns+=1
			if el*float(opt.ihz)>=ni:
				for g in range(1,buses.size()): buses[g].send(35,[g,ni,fmod(el,1000.),0,0],true)
				ni+=1
			if el*float(opt.phz)>=np:
				if buses[1].send(41,[1,np]): probes[np]=[el,false]
				np+=1
		elif el>secs+8.: break
		for i in buses.size(): buses[i].poll((now-prev)*1e-6)
		prev=now
		queue=maxi(queue,buses[0].socket.get_current_outbound_buffered_amount())
		el=(Time.get_ticks_usec()-start)*1e-6
		for i in buses.size():
			for p in buses[i].packets:
				var v=p[1]
				match int(p[0]):
					34 when i==1:
						ages.append((el-v[2])*1000.)
						if last>0.: gap=maxf(gap,(el-last)*1000.)
						last=el
					35: in_ages.append((el-v[2])*1000.)
					41: buses[0].send(42,[0,v[1]])
					42:
						var q=probes.get(int(v[1]))
						if q:
							rtts.append((el-q[0])*1000.)
							if q[1]: late+=1
							q[1]=true
							probes.erase(int(v[1]))
			buses[i].packets.clear()
		for q in probes.values():
			if not q[1] and el-q[0]>1.8:
				q[1]=true
				expired+=1
		if buses.any(func(b): return b.error!=""): break
		await process_frame
	for a in [ages,in_ages,rtts]: a.sort()
	print("ROUTE ",opt.routes," guests=",opt.guests," ihz=",opt.ihz," phz=",opt.phz," hz=",hz," floats=",opt.floats," setup_ms=",snappedf(setup,1)," err=",buses[0].error,buses[1].error)
	print("  snapshots ",ages.size(),"/",ns," one-way ms p50/p95/p99/max ",pct(ages,.5)," ",pct(ages,.95)," ",pct(ages,.99)," ",pct(ages,1.)," max gap ",snappedf(gap,1.))
	print("  inputs ",in_ages.size(),"/",ni*(buses.size()-1)," one-way p50/p95/max ",pct(in_ages,.5)," ",pct(in_ages,.95)," ",pct(in_ages,1.))
	print("  probes ",rtts.size(),"/",np," rtt p50/p95/p99/max ",pct(rtts,.5)," ",pct(rtts,.95)," ",pct(rtts,.99)," ",pct(rtts,1.)," HUD-style timeouts ",expired," of which arrived later ",late," never ",probes.size())
	print("  local rejects ",buses[0].rejected,"/",buses[1].rejected," skips ",buses[0].dropped,"/",buses[1].dropped," max local queue B ",queue," max frame ms ",snappedf(frame_max,1.))
	for b in buses: b.close()
	quit()
