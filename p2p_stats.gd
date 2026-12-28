extends "res://net_stats.gd"
# Quality of direct connections. Measured by the transport itself, so loss here is real
# datagram loss. No names, addresses, codes or chat are recorded.
const COLUMNS="ms,role,seat,rtt_ms,p50_ms,p95_ms,p99_ms,jitter_ms,loss_in_pct,loss_out_pct,tx_Bps,rx_Bps,tx_pps,rx_pps,state_hz,max_state_gap_ms,max_correction_m,lead_ticks,late_commands,skipped_stale_sends,out_of_order,stale,max_frame_ms,max_poll_us,interruptions,setup_ms,assessment"
var totals={}
var states=0
var state_hz=0.
var rates=[0.,0.]
var resumed=0
func start(host):
	role="host" if host else "guest"
	route="P2P"
	var old=Array(DirAccess.get_files_at("user://")).filter(func(f): return f.begins_with("p2p-") and f.ends_with(".csv"))
	old.sort_custom(func(a,b): return FileAccess.get_modified_time("user://"+a)<FileAccess.get_modified_time("user://"+b))
	while old.size()>=12: DirAccess.remove_absolute("user://"+old.pop_front())
	log_file=FileAccess.open("user://p2p-%s-%d-%d.csv"%[role,int(Time.get_unix_time_from_system()),Time.get_ticks_msec()],FileAccess.WRITE)
	if log_file: log_file.store_line(COLUMNS)
func mark():
	super.mark()
	states+=1
func tick(link,dt):
	var now=Time.get_ticks_msec()
	frame=maxf(frame,now-frame_at if frame_at else dt*1000.)
	frame_at=now
	if now<report: return
	var sec=maxf(.001,(now-stamp)*.001)
	stamp=now
	report=now+1000
	var bus=link.relay
	var racing=link.game.mode=="race"
	if not racing: last_state=0
	elif last_state: gap=maxi(gap,now-last_state)
	if racing and gap>1000 and not stalled: interruptions+=1
	stalled=racing and gap>1000
	var seats=bus.ids()
	if setup_ms<0 and seats: setup_ms=now-link.connect_ms
	state_hz=(states/sec if link.server==false else link.grid.updates/sec) if racing else 0.
	var worst={}
	rates=[0.,0.]
	for id in seats:
		var s=bus.stats(id)
		if not s: continue
		if not worst or s.p50>worst.p50: worst=s
		var before=totals.get(id,{"tx_bytes":0,"rx_bytes":0,"tx_packets":0,"rx_packets":0})
		var flow=[]
		for k in ["tx_bytes","rx_bytes","tx_packets","rx_packets"]: flow.append(roundi(maxf(0.,s[k]-before[k])/sec))
		totals[id]=s
		rates[0]+=flow[0]
		rates[1]+=flow[1]
		diagnosis=assess(s)
		var row=PackedStringArray()
		for x in [now,role,seats.find(id)+1,snappedf(s.rtt,.1),snappedf(s.p50,.1),snappedf(s.p95,.1),snappedf(s.p99,.1),snappedf(s.jitter,.1),snappedf(s.loss_in,.1),snappedf(s.loss_out,.1)]+flow+[snappedf(state_hz,.1),gap,snappedf(peak,.01),link.grid.lead,link.grid.late_inputs,s.skipped,s.reordered,s.stale,roundi(frame),cpu,interruptions,setup_ms,diagnosis]: row.append(str(x))
		recent.append(",".join(row))
		if recent.size()>120: recent.pop_front()
		if log_file: log_file.store_csv_line(row)
	if log_file: log_file.flush()
	if worst:
		ping=worst.p50
		jitter=worst.jitter
		loss=maxf(worst.loss_in,worst.loss_out)
		diagnosis=assess(worst)
		extra="med/p95/p99 %d/%d/%d   jitter %d   loss in/out %.1f/%.1f%%   %d Hz   up/down %.0f/%.0f kB/s"%[worst.p50,worst.p95,worst.p99,jitter,worst.loss_in,worst.loss_out,roundi(state_hz),rates[0]*.001,rates[1]*.001]
	states=0
	link.grid.updates=0
	cpu=0
	gap=0
	frame=0.
	peak=0.
	skipped=0
func assess(s):
	if stalled: return "Interrupted"
	if frame>80.: return "Frame stall"
	if maxf(s.loss_in,s.loss_out)>5.: return "Packet loss"
	if s.p50>200.: return "Long route"
	if s.jitter>25.: return "Unstable delay"
	return "Stable"
func copy_report():
	DisplayServer.clipboard_set(COLUMNS+"\n"+"\n".join(recent))
func summary():
	return "DIRECT    %s ms    LOSS %.1f%%    %d Hz"%[str(roundi(ping)) if ping>=0 else "—",loss,roundi(state_hz)]
