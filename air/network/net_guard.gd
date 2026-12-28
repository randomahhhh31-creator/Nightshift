extends RefCounted
# Local monotonic token bucket. One instance per channel or admitted peer.
var credit=0.
var stamp=-1
func allow(rate:int,burst:int,cost=1,now=Time.get_ticks_msec()):
	if stamp<0: credit=burst
	else: credit=minf(burst,credit+maxi(0,now-stamp)*rate*.001)
	stamp=now
	if credit<cost: return false
	credit-=cost
	return true

static func local_ip(ip:String):
	if not ip.is_valid_ip_address() or ip.contains(":"): return false
	var p=ip.split(".")
	if p.size()!=4: return false
	for part in p:
		if str(int(part))!=part: return false
	return ip=="127.0.0.1" or p[0]=="10" or (p[0]=="172" and int(p[1]) in range(16,32)) or (p[0]=="192" and p[1]=="168")

static func interfaces():
	var result=[]
	if DisplayServer.get_name()!="headless":
		for ip in IP.get_local_addresses():
			if ip!="127.0.0.1" and local_ip(ip): result.append(ip)
	if not result: result.append("127.0.0.1")
	return result
