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
	if not row is Dictionary or row.get("kind") not in ["live","invite"]: return {}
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
