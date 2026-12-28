extends RefCounted
# Token bucket. Rates are per second.
var credit=0.
var stamp=-1
func allow(rate,burst,cost=1,now=Time.get_ticks_msec()):
	credit=float(burst) if stamp<0 else minf(burst,credit+maxi(0,now-stamp)*rate*.001)
	stamp=now
	if credit<cost: return false
	credit-=cost
	return true
