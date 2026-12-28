extends RefCounted
# Endpoints for direct multiplayer. Nothing here is required to play.
# Later sources win: these defaults, user://network.cfg [network], then --net-<key>=<value>.
# TURN credentials belong in the local file only. Never commit or ship them.
const DEFAULTS={
	"transport":"p2p", # "legacy" keeps the 1.8.0 broker grid and custom UDP duel for comparison.
	"broker":"wss://broker.emqx.io:8084/mqtt",
	"broker_user":"","broker_password":"",
	"stun":"stun:stun.cloudflare.com:3478,stun:stun.l.google.com:19302",
	"turn":"","turn_user":"","turn_password":"",
	"rate":"0" # State updates per second. 0 picks 60 for small rooms and 30 for large ones.
}
static var cache={}
static func all():
	if cache: return cache
	cache=DEFAULTS.duplicate()
	var file=ConfigFile.new()
	if file.load("user://network.cfg")==OK:
		for key in DEFAULTS: cache[key]=str(file.get_value("network",key,cache[key]))
	for arg in OS.get_cmdline_user_args():
		for key in DEFAULTS:
			if arg.begins_with("--net-"+key+"="): cache[key]=arg.trim_prefix("--net-"+key+"=")
	return cache
static func value(key): return all()[key]
static func legacy(): return value("transport")=="legacy"
static func list(text): return Array(text.split(",",false)).map(func(x): return x.strip_edges())
static func ice_servers():
	var result=[]
	if value("stun"): result.append({"urls":list(value("stun"))})
	if value("turn"): result.append({"urls":list(value("turn")),"username":value("turn_user"),"credential":value("turn_password")})
	return result
# One notice per profile, the first time a room would share addresses.
static func notice_seen():
	var file=ConfigFile.new()
	return file.load("user://network.cfg")==OK and bool(file.get_value("privacy","direct_notice",false))
static func mark_notice():
	var file=ConfigFile.new()
	file.load("user://network.cfg")
	file.set_value("privacy","direct_notice",true)
	file.save("user://network.cfg")
const NOTICE="Online rooms connect players directly for the lowest delay. Everyone who joins your room can see your public IP address, and you can see theirs.\n\nOnly share room codes with people you are comfortable with. Your address is never shown in the online list. LAN play does not use the internet."
