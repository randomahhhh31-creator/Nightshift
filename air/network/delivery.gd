extends RefCounted
# Retire gameplay datagrams after allowing eight subsequent packets for reordering.
var high=0
var floor_seq=0
var seen={}
var missing=0
var confirmed=0
func record(index):
	if index<=floor_seq or seen.has(index): return
	if high==0: floor_seq=index-1
	high=maxi(index,high)
	seen[index]=true
	var cutoff=high-8
	if cutoff<=floor_seq: return
	var received=0
	for n in seen.keys():
		if n<=cutoff:
			received+=1
			seen.erase(n)
	confirmed+=cutoff-floor_seq
	missing+=cutoff-floor_seq-received
	floor_seq=cutoff
