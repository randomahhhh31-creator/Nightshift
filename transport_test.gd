extends SceneTree
const Direct=preload("res://direct_path.gd")
func _initialize():
	var check=Direct.new()
	assert(check.words("2001:db8::1")==[8193,3512,0,0,0,0,0,1])
	assert(check.accept(2,23) and check.accept(1,7) and not check.accept(2,23))
	assert(check.accept(4,7) and not check.accept(3,7))
	assert(check.stale==1 and check.reordered==2 and check.duplicates==1)
	print("rtt_ms,drop_pct,cap_kBps,old_fifo_peak_ms,new_peak_ms,new_p95_ms,coalesced,stale,duplicates,missing64")
	for rtt in [30,60,100,150,250]:
		for loss in [0,2,8]:
			for cap in [18,64]: trial(rtt,loss,cap)
	quit()
func trial(rtt,loss,cap):
	# Virtual packets, 30 s, 20 Hz baseline FIFO vs 30 Hz latest-only UDP.
	var rng=RandomNumberGenerator.new()
	rng.seed=482+rtt+loss
	var fifo=0.
	var worst=0.
	for i in 600:
		var now=i*50.
		fifo=maxf(fifo,now)+1872./cap
		worst=maxf(worst,fifo-now+rtt*.5)
	var d=Direct.new()
	var packets=[]
	var seq=0
	var busy=0.
	var skip=0
	for i in 900:
		var now=i*1000./30.
		if busy>now:
			skip+=1
			continue
		busy=now+1200./cap
		seq+=1
		if rng.randf()*100.<loss: continue
		var at=busy+maxf(1.,rtt*.5+rng.randf_range(-22.,22.))
		packets.append([at,seq,now])
		if i%41==0: packets.append([at+3.,seq,now])
	packets.sort()
	var delay=[]
	for p in packets:
		if d.accept(p[1],7): delay.append(p[0]-p[2])
	delay.sort()
	assert(delay[-1]<220. and (loss or d.missing==0))
	print("%d,%d,%d,%.1f,%.1f,%.1f,%d,%d,%d,%d"%[rtt,loss,cap,worst,delay[-1],delay[ceili(delay.size()*.95)-1],skip,d.stale,d.duplicates,d.missing])
