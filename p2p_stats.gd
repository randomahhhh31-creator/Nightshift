extends "res://net_stats.gd"
# HUD and report for direct rooms. The transport measures these, so loss is real datagram loss.
var journal=preload("res://p2p/journal.gd").new()
var states=0
var state_hz=0.
func start(host):
	role="host" if host else "guest"
	route="P2P"
	journal.begin(host,["state_hz","max_state_gap_ms","max_correction_m","lead_ticks","late_commands","max_frame_ms","max_poll_us","interruptions","setup_ms"])
	log_file=journal.file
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
	if setup_ms<0 and bus.ids(): setup_ms=now-link.connect_ms
	state_hz=(link.grid.updates if link.server else states)/sec if racing else 0.
	var worst=journal.sample(bus,[snappedf(state_hz,.1),gap,snappedf(peak,.01),link.grid.ahead,link.grid.late_inputs,roundi(frame),cpu,interruptions,setup_ms])
	recent=journal.recent
	if worst:
		ping=worst.p50
		jitter=worst.jitter
		loss=maxf(worst.loss_in,worst.loss_out)
		diagnosis=assess(worst)
		extra="med/p95/p99 %d/%d/%d   jitter %d   loss in/out %.1f/%.1f%%   %d Hz   up/down %.0f/%.0f kB/s"%[worst.p50,worst.p95,worst.p99,jitter,worst.loss_in,worst.loss_out,roundi(state_hz),journal.up*.001,journal.down*.001]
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
func copy_report(): DisplayServer.clipboard_set(journal.report())
func summary():
	return "DIRECT    %s ms    LOSS %.1f%%    %d Hz"%[str(roundi(ping)) if ping>=0 else "—",loss,roundi(state_hz)]
