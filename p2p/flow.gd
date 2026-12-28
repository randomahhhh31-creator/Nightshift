extends RefCounted
# Measures one direction of numbered datagrams. Loss counts only packets that a later
# packet has overtaken by WINDOW, so reordering is not mistaken for loss.
const WINDOW=64
var high=0
var retired=0
var seen={}
var latest={}
var missing=0
var confirmed=0
var duplicates=0
var reordered=0
var stale=0
var marks=[]
# Returns whether the packet is new. "newest_only" also rejects state older than what was used.
func accept(number,op,newest_only):
	if number<=retired:
		stale+=1
		return false
	if seen.has(number):
		duplicates+=1
		return false
	if number>high+100000: return false
	if number<high: reordered+=1
	seen[number]=true
	high=maxi(high,number)
	var edge=high-WINDOW
	if edge>retired:
		var got=0
		for n in seen.keys():
			if n<=edge:
				got+=1
				seen.erase(n)
		missing+=edge-retired-got
		confirmed+=edge-retired
		retired=edge
	if newest_only and number<latest.get(op,0):
		stale+=1
		return false
	latest[op]=maxi(number,latest.get(op,0))
	return true
func percent(now):
	if not marks or now-marks[-1][0]>=500:
		marks.append([now,confirmed,missing])
		if marks.size()>21: marks.pop_front()
	var total=confirmed-marks[0][1]
	return 100.*(missing-marks[0][2])/total if total>0 else 0.
