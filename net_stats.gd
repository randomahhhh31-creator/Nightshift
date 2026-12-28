extends RefCounted
const HEADER="ms,path,rtt_ms,jitter_ms,probe_timeout_pct,max_update_gap_ms,max_frame_ms,max_correction_m,coalesced_snapshots,send_skips,assessment,median_ms,p95_ms,age_since_update_ms,role,max_poll_us,interruptions,stale_snapshots,nat,endpoint,region,tx_pps,rx_pps,up_payload_Bps,down_payload_Bps,ws_queue_B,udp_missing_after64,udp_observed_window_total,late,duplicates,stale_datagrams,max_payload_B,pending_probes,wss_unconfirmed,enet_loss_pct,stun_attempts,mapped4,local6,remote4,remote6,p99_ms,setup_ms,rejected"
var setup_ms=-1
var acked=0
var frame_at=0
var cpu=0
var stale=0
var interruptions=0
var role=""
var times=[]
var prev=[0,0,0,0]
var stamp=Time.get_ticks_msec()
var extra=""
var stalled=false
var ping=-1.
var jitter=0.
var loss=0.
var pending={}
var samples=[]
var token=0
var next=Time.get_ticks_msec()+500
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
	role="host" if host else "guest"
	log_file=FileAccess.open("user://network-"+role+"-"+str(int(Time.get_unix_time_from_system()))+"-"+str(Time.get_ticks_msec())+".csv",FileAccess.WRITE)
	if log_file:
		log_file.store_line(HEADER)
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
	times.append(rtt)
	if times.size()>60: times.pop_front()
	if ping<0.: ping=rtt
	jitter=lerpf(jitter,absf(rtt-ping),.22)
	ping=lerpf(ping,rtt,.26)
	sample(true)
func tick(link,dt):
	var now=Time.get_ticks_msec()
	frame=maxf(frame,now-frame_at if frame_at else dt*1000.)
	frame_at=now
	var path="LAN"
	if link.relay: path="P2P" if link.relay.direct.ready else ("WSS" if link.grid else "SIGNAL")
	if setup_ms<0 and (not link.relay or path=="P2P" or (link.grid and link.grid.ids.size()>1)):
		setup_ms=now-link.connect_ms
	if path!=route:
		if route=="P2P": interruptions+=1
		route=path
		times.clear()
		pending.clear()
		samples.clear()
		ping=-1.
		jitter=0.
		loss=0.
		next=now+500
	for id in pending.keys():
		if now-pending[id]>1800:
			pending.erase(id)
			sample(false)
	if link.grid and link.grid.ids.size()<2:
		pending.clear()
		next=now+500
	if now>=next:
		next=now+(3500 if link.grid else 500)
		token=(token+1)%65536
		if link.probe(20,token): pending[token]=now
	var age=now-last_state if last_state and link.game.mode=="race" else -1
	if age>1000 and not stalled: interruptions+=1
	stalled=age>1000
	if now<report: return
	report=now+1000
	if link.game.mode!="race": last_state=0
	elif last_state: gap=maxi(gap,now-last_state)
	diagnosis="Stable"
	if ping<0: diagnosis="Measuring"
	elif ping>200: diagnosis="High RTT"
	if jitter>40.: diagnosis="Variable RTT"
	if gap>260: diagnosis="Late updates"
	if loss>5.: diagnosis="Probe timeout"
	if frame>80.: diagnosis="Frame stall"
	var sorted=times.duplicate()
	sorted.sort()
	var median=sorted[sorted.size()/2] if sorted else -1
	var tail=sorted[ceili(sorted.size()*.95)-1] if sorted else -1
	var fields=[median,tail,age,role,cpu,interruptions,stale]
	var bus=link.relay
	var enet_loss="NA"
	var sec=maxf(.001,(now-stamp)*.001)
	stamp=now
	if bus:
		var d=bus.direct
		fields.append_array(["GRID WSS" if link.grid else d.describe(),"broker.emqx.io:8084","unknown"])
		var totals=[bus.tx,bus.rx,bus.tx_bytes,bus.rx_bytes]
		for i in 4: fields.append(roundi((totals[i]-prev[i])/sec))
		prev=totals
		fields.append_array([bus.socket.get_current_outbound_buffered_amount(),d.missing,d.confirmed,d.reordered,d.duplicates,d.stale,bus.max_payload])
		extra="%s   med/p95 %d/%d   age %d   tx/rx %d/%d   queue %d B   gaps %d/%d   late %d dup %d"%[fields[7],median,tail,age,fields[10],fields[11],fields[14],d.missing,d.confirmed,d.reordered,d.duplicates]
	else:
		fields.append_array(["LAN","ENet","local"])
		var h=link.peer.host
		for metric in [ENetConnection.HOST_TOTAL_SENT_PACKETS,ENetConnection.HOST_TOTAL_RECEIVED_PACKETS,ENetConnection.HOST_TOTAL_SENT_DATA,ENetConnection.HOST_TOTAL_RECEIVED_DATA]:
			fields.append(roundi(h.pop_statistic(metric)/sec))
		for i in 7: fields.append("NA")
		for peer in h.get_peers():
			enet_loss=str(snappedf(peer.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS)*100./ENetPacketPeer.PACKET_LOSS_SCALE,.001))
		extra="ENet UDP   med/p95 %d/%d   update age %d   max poll %d us"%[median,tail,age,cpu]
	fields.append_array([pending.size(),str(bus.seq-acked) if bus and not link.grid else "NA",enet_loss])
	if bus:
		var d=bus.direct
		fields.append_array([d.attempts,int(not d.local.is_empty()),int(not d.local6.is_empty()),int(d.remote!=""),int(not d.remote6.is_empty())])
		if not link.grid: bus.send(25,[bus.last])
	else:
		fields.append_array(["NA","NA","NA","NA","NA"])
	fields.append_array([sorted[ceili(sorted.size()*.99)-1] if sorted else -1,setup_ms,bus.rejected if bus else 0])
	cpu=0
	if log_file:
		var row=PackedStringArray([str(now),route,str(roundi(ping)),str(roundi(jitter)),str(roundi(loss)),str(gap),str(roundi(frame)),str(snappedf(peak,.01)),str(skipped),str(link.relay.dropped if link.relay else 0),diagnosis])
		row.append_array(PackedStringArray(fields))
		log_file.store_csv_line(row)
		recent.append(",".join(row))
		if recent.size()>60: recent.pop_front()
		log_file.flush()
	skipped=0
	peak=0.
	gap=0
	frame=0.
func copy_report():
	DisplayServer.clipboard_set(HEADER+"\n"+"\n".join(recent))
func summary():
	return "%s    %s ms    TIMEOUT %d%%"%[route,str(roundi(ping)) if ping>=0 else "—",roundi(loss)]
