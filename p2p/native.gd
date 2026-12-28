extends RefCounted
# Finds the official Godot WebRTC extension (addons/webrtc_native, see p2p/README.md).
# The editor and Android load it through its .gdextension file. Windows exports are one
# executable, because the launcher installs one file per game, so the library travels
# inside the pack and is unpacked and verified before it is loaded.
const VERSION="1.2.2"
const LIB="libwebrtc_native.windows.template_release.x86_64.dll"
const SOURCE="res://addons/webrtc_native/lib/"+LIB
const DIGEST="3a8053d325a874493f596630b0f165f3a83e265c61d9fd87d82da6cb4c2a81fd"
static var problem=""
static func ready():
	if OS.has_feature("web") or ClassDB.class_exists("WebRTCLibPeerConnection"): return true
	if problem!="": return false
	problem=unpack()
	if problem!="": push_error("P2P library: "+problem)
	return problem==""
static func digest(bytes):
	var h=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()
static func unpack():
	if OS.get_name()!="Windows" or not OS.has_feature("x86_64"): return "Not included for this platform."
	if not FileAccess.file_exists(SOURCE): return "Missing from this build."
	var dir="user://native/webrtc-"+VERSION
	var target=dir+"/"+LIB
	# A second running copy keeps the file locked, so only replace it when it differs.
	if not FileAccess.file_exists(target) or FileAccess.get_sha256(target)!=DIGEST:
		var bytes=FileAccess.get_file_as_bytes(SOURCE)
		if digest(bytes)!=DIGEST: return "Failed its integrity check."
		DirAccess.make_dir_recursive_absolute(dir)
		var out=FileAccess.open(target,FileAccess.WRITE)
		if not out: return "Cannot write to the profile folder."
		out.store_buffer(bytes)
		out.close()
		if FileAccess.get_sha256(target)!=DIGEST: return "Blocked or changed after unpacking. Check antivirus history."
	var manifest=dir+"/webrtc.gdextension"
	var file=FileAccess.open(manifest,FileAccess.WRITE)
	if not file: return "Cannot write to the profile folder."
	file.store_string('[configuration]\nentry_symbol="webrtc_extension_init"\ncompatibility_minimum=4.3\n[libraries]\nwindows.x86_64="'+LIB+'"\n')
	file.close()
	if GDExtensionManager.load_extension(manifest)!=GDExtensionManager.LOAD_STATUS_OK: return "Could not be loaded."
	return "" if ClassDB.class_exists("WebRTCLibPeerConnection") else "Loaded without its classes."
