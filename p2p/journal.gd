extends RefCounted
# One CSV row per second and connection, kept on this device for field tests. It never
# contains names, addresses, room codes or chat.
const COLUMNS="ms,role,seat,rtt_ms,p50_ms,p95_ms,p99_ms,jitter_ms,loss_in_pct,loss_out_pct,tx_Bps,rx_Bps,tx_pps,rx_pps,skipped_stale_sends,out_of_order,stale,setup_attempts"
var extras=[]
var file
var role=""
var recent=[]
var totals={}
var stamp=Time.get_ticks_msec()
var up=0.
var down=0.
func begin(as_host,extra_columns=[]):
	role="host" if as_host else "guest"
	extras=extra_columns
	var old=Array(DirAccess.get_files_at("user://")).filter(func(f): return f.begins_with("p2p-") and f.ends_with(".csv"))
	old.sort_custom(func(a,b): return FileAccess.get_modified_time("user://"+a)<FileAccess.get_modified_time("user://"+b))
	while old.size()>=12: DirAccess.remove_absolute("user://"+old.pop_front())
	file=FileAccess.open("user://p2p-%s-%d-%d.csv"%[role,int(Time.get_unix_time_from_system()),Time.get_ticks_msec()],FileAccess.WRITE)
	if file: file.store_line(header())
func header(): return ",".join([COLUMNS]+extras)
# Returns the slowest connection's numbers, which is the one worth showing.
func sample(room,values=[]):
	var now=Time.get_ticks_msec()
	var sec=maxf(.001,(now-stamp)*.001)
	stamp=now
	up=0.
	down=0.
	var worst={}
	var seats=room.ids()
	for id in seats:
		var s=room.stats(id)
		if not s: continue
		if not worst or s.p50>worst.p50: worst=s
		var before=totals.get(id,{})
		var flow=[]
		for k in ["tx_bytes","rx_bytes","tx_packets","rx_packets"]: flow.append(roundi(maxf(0.,s[k]-before.get(k,0))/sec))
		totals[id]=s
		up+=flow[0]
		down+=flow[1]
		var row=PackedStringArray()
		for x in [now,role,seats.find(id)+1,snappedf(s.rtt,.1),snappedf(s.p50,.1),snappedf(s.p95,.1),snappedf(s.p99,.1),snappedf(s.jitter,.1),snappedf(s.loss_in,.1),snappedf(s.loss_out,.1)]+flow+[s.skipped,s.reordered,s.stale,room.attempts]+values: row.append(str(x))
		recent.append(",".join(row))
		if recent.size()>120: recent.pop_front()
		if file: file.store_csv_line(row)
	if file: file.flush()
	return worst
func report(): return header()+"\n"+"\n".join(recent)
