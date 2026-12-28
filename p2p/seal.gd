extends RefCounted
# Encrypts and authenticates setup messages with keys derived from the private room code.
# Same construction as room_relay.gd: AES-256-CBC, then HMAC-SHA256, separate keys per direction.
# This also authenticates the DTLS fingerprints, so the broker cannot sit in the middle.
const LIMIT=3900
var crypto=Crypto.new()
var enc=[]
var mac=[]
var topics=[]
func _init(app,code,host):
	for direction in (["host","guest"] if host else ["guest","host"]):
		var secret="nightshift-p2p-1/"+app+"/"+direction+"/"+code
		enc.append(("cipher/"+secret).sha256_buffer())
		mac.append(("auth/"+secret).sha256_buffer())
		topics.append("nightshift/p2p/1/"+("path/"+secret).sha256_text().left(32))
func close(item):
	var text=JSON.stringify(item).to_utf8_buffer()
	var body=PackedByteArray()
	body.resize(4)
	body.encode_u32(0,text.size())
	body.append_array(text)
	body.resize((body.size()+15)&~15)
	var iv=crypto.generate_random_bytes(16)
	var aes=AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT,enc[0],iv)
	var sealed=iv+aes.update(body)
	aes.finish()
	return sealed+crypto.hmac_digest(HashingContext.HASH_SHA256,mac[0],sealed)
func open(data):
	if data.size()<64 or data.size()>LIMIT or data.size()%16: return null
	var sealed=data.slice(0,data.size()-32)
	if not crypto.constant_time_compare(crypto.hmac_digest(HashingContext.HASH_SHA256,mac[1],sealed),data.slice(data.size()-32)): return null
	var aes=AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT,enc[1],sealed.slice(0,16))
	var body=aes.update(sealed.slice(16))
	aes.finish()
	var size=body.decode_u32(0)
	if size>body.size()-4: return null
	var json=JSON.new()
	if json.parse(body.slice(4,4+size).get_string_from_utf8())!=OK or not json.data is Dictionary: return null
	return json.data
