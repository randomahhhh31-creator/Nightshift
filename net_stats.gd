extends RefCounted
var ping=-1.
var jitter=0.
var loss=0.
var pending={}
var samples=[]
var token=0
var next=0
var report=0
var gap=0
var last_state=0
var frame=0.
var log_file
var recent=[]
var diagnosis="Measuring"
var route="LAN"
var skipped=0
var peak=0.
func start(host):
	var role="host" if host else "guest"
	log_file=FileAccess.open("user://network-"+role+".csv",FileAccess.WRITE)
	if log_file:
		log_file.store_line("ms,path,rtt_ms,jitter_ms,probe_loss_pct,max_update_gap_ms,max_frame_ms,max_correction_m,coalesced_snapshots,send_skips,assessment")
func mark():
	var now=Time.get_ticks_msec()
	if last_state: gap=maxi(gap,now-last_state)
	last_state=now
func sample(ok):
	samples.append(0 if ok else 1)
	if samples.size()>40: samples.pop_front()
	loss=100.*samples.reduce(func(a,b): return a+b,0)/samples.size()
func pong(id):
	if not pending.has(id): return
	var rtt=Time.get_ticks_msec()-pending[id]
	pending.erase(id)
	if ping<0.: ping=rtt
	jitter=lerpf(jitter,absf(rtt-ping),.22)
	ping=lerpf(ping,rtt,.26)
	sample(true)
func tick(link,dt):
	var now=Time.get_ticks_msec()
	frame=maxf(frame,dt*1000.)
	var path="LAN"
	if link.relay: path="P2P" if link.relay.direct.ready else "RELAY"
	if path!=route:
		route=path
		pending.clear()
		samples.clear()
		ping=-1.
		jitter=0.
		loss=0.
		next=0
	for id in pending.keys():
		if now-pending[id]>1800:
			pending.erase(id)
			sample(false)
	if now>=next:
		next=now+(3500 if link.grid else 500)
		token=(token+1)%65536
		pending[token]=now
		link.probe(20,token)
	if now<report: return
	report=now+1000
	if link.game.mode!="race": last_state=0
	elif last_state: gap=maxi(gap,now-last_state)
	diagnosis="Stable"
	if ping<0: diagnosis="Measuring"
	elif ping>200: diagnosis="High RTT"
	if jitter>40.: diagnosis="Variable RTT"
	if gap>260: diagnosis="Late updates"
	if loss>5.: diagnosis="Lost probes"
	if frame>80.: diagnosis="Frame stall"
	if log_file:
		var row=PackedStringArray([str(now),route,str(roundi(ping)),str(roundi(jitter)),str(roundi(loss)),str(gap),str(roundi(frame)),str(snappedf(peak,.01)),str(skipped),str(link.relay.dropped if link.relay else 0),diagnosis])
		log_file.store_csv_line(row)
		recent.append(",".join(row))
		if recent.size()>60: recent.pop_front()
		log_file.flush()
	skipped=0
	peak=0.
	gap=0
	frame=0.
func copy_report():
	DisplayServer.clipboard_set("ms,path,rtt_ms,jitter_ms,probe_loss_pct,max_update_gap_ms,max_frame_ms,max_correction_m,coalesced_snapshots,send_skips,assessment\n"+"\n".join(recent))
func summary():
	return "%s    %s ms    LOSS %d%%"%[route,str(roundi(ping)) if ping>=0 else "—",roundi(loss)]
