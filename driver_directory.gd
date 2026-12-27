extends RefCounted
# Device-local identity. The private key never appears in a network message.
var crypto=Crypto.new()
var key=CryptoKey.new()
var pub=""
var uid=""
var path=""
var records={}
var signed_scores={}
var versions={}
var resend={}
var next_share=0
var contacts={}
var dirty=false
var last_sync={}
var seen={}
var last_publish=""
var save_at=0
func start(prefix):
	path=prefix+".cfg"
	var secret=prefix+".key"
	if FileAccess.file_exists(secret):
		if key.load(secret)!=OK: return false
	else:
		key=crypto.generate_rsa(2048)
		if key.save(secret)!=OK: return false
	pub=key.save_to_string(true)
	uid=pub.sha256_text().left(20)
	var cfg=ConfigFile.new()
	if cfg.load(path)==OK:
		records=cfg.get_value("board","records",{})
		signed_scores=cfg.get_value("board","signed",{})
		versions=cfg.get_value("board","versions",{})
		contacts=cfg.get_value(uid,"friends",{})
	return true
func save():
	if path.is_empty(): return
	var cfg=ConfigFile.new()
	cfg.set_value("board","records",records)
	cfg.set_value("board","signed",signed_scores)
	cfg.set_value("board","versions",versions)
	cfg.set_value(uid,"friends",contacts)
	if cfg.save(path)==OK: dirty=false
func seal(item):
	var text=JSON.stringify(item)
	var sig=crypto.sign(HashingContext.HASH_SHA256,text.sha256_buffer(),key)
	return {"payload":text,"sig":Marshalls.raw_to_base64(sig),"pub":pub}
func unpack(msg):
	var text=msg.get("payload")
	var pem=msg.get("pub")
	var sig=msg.get("sig")
	if not text is String or text.length()>1150 or not pem is String or pem.length()>500 or not sig is String or sig.length()!=344: return {}
	if not pem.begins_with("-----BEGIN PUBLIC KEY-----"): return {}
	var row=JSON.parse_string(text)
	if not row is Dictionary: return {}
	var id=pem.sha256_text().left(20)
	if id==uid or (row.has("to") and row.to!=uid): return {}
	var k=CryptoKey.new()
	if k.load_from_string(pem,true)!=OK: return {}
	if not crypto.verify(HashingContext.HASH_SHA256,text.sha256_buffer(),Marshalls.base64_to_raw(sig),k): return {}
	if row.get("kind")!="record":
		var stamp=row.get("ts")
		if not stamp is float or absf(Time.get_unix_time_from_system()-stamp)>90.: return {}
		if seen.has(sig): return {}
		seen[sig]=true
		if seen.size()>1024: seen.erase(seen.keys()[0])
	row.id=id
	row.key=pem
	return row
func remember(row):
	var id=row.id
	if id!=uid and not records.has(id) and records.size()>=2048: return
	var best=row.laps.duplicate()
	if records.has(id):
		for i in best.size():
			var old=records[id].laps[i]
			if old>0 and (best[i]==0 or old<best[i]): best[i]=old
	var entry={"nick":row.nick,"id":id,"laps":best,"free":false}
	if records.get(id)!=entry:
		records[id]=entry
		dirty=true
	if contacts.has(id) and contacts[id].nick!=row.nick:
		contacts[id].nick=row.nick
		dirty=true
func keep_score(row,msg):
	var stamp=row.get("ts",0.)
	if not stamp is float or stamp>Time.get_unix_time_from_system()+120.: return
	if not records.has(row.id) or stamp<versions.get(row.id,-1.): return
	if row.laps!=records[row.id].laps: return
	resend.erase(row.id)
	if versions.get(row.id,-1.)==stamp: return
	versions[row.id]=stamp
	signed_scores[row.id]=msg
	dirty=true
func share_missing(people,now):
	# Stagger peer repairs. Receiving another copy cancels our scheduled send.
	for id in signed_scores:
		if id!=uid and not people.has(id) and not resend.has(id):
			resend[id]=now+randi_range(900,4500)
func state(id):
	return contacts.get(id,{}).get("state","")
func change(row,action):
	var id=row.id
	if id==uid: return
	var token=crypto.generate_random_bytes(8).hex_encode()
	if action=="accept":
		if state(id)!="incoming": return
		token=contacts[id].token
	elif action=="remove":
		if not contacts.has(id): return
		token=contacts[id].token
	contacts[id]={"state":{"request":"sent","accept":"friend","remove":"removed"}[action],"token":token,"nick":row.nick}
	last_sync.erase(id)
	save()
func handle(item,nick):
	var id=item.id
	var token=item.get("token")
	if not token is String or token.length()!=16 or not token.is_valid_hex_number(): return
	var current=state(id)
	var same=contacts.get(id,{}).get("token")==token
	match item.get("relation"):
		"sent":
			if current=="friend" or (current=="removed" and same): return
			if current=="sent":
				token=token if token<contacts[id].token else contacts[id].token
				contacts[id]={"state":"friend","token":token,"nick":nick}
			elif current!="incoming":
				if contacts.size()>=512: return
				contacts[id]={"state":"incoming","token":token,"nick":nick}
			else: return
		"friend":
			if current!="sent" or not same: return
			contacts[id].state="friend"
		"removed":
			if not same or current=="removed": return
			contacts[id].state="removed"
		_: return
	last_sync.erase(id)
	save()
func sync(feed,people,now):
	if now>=next_share:
		for id in resend.keys():
			if now<resend[id]: continue
			resend.erase(id)
			if people.has(id): continue
			feed.publish(signed_scores[id])
			next_share=now+350
			break
	if dirty and now>save_at:
		save()
		save_at=now+3000
	for id in contacts:
		var c=contacts[id]
		if not people.has(id) or c.state=="incoming" or now<last_sync.get(id,0): continue
		var recipient=CryptoKey.new()
		if recipient.load_from_string(people[id].key,true)!=OK: continue
		var body=JSON.stringify({"relation":c.state,"token":c.token}).to_utf8_buffer()
		var encrypted=crypto.encrypt(recipient,body)
		feed.publish(seal({"to":id,"kind":"friend","message":Marshalls.raw_to_base64(encrypted),"ts":Time.get_unix_time_from_system()}))
		last_sync[id]=now+(6000 if c.state=="sent" else 18000)
		break
