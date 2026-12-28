extends SceneTree
# netlab only. Args: expect=easy|strict|blocked
func _initialize(): call_deferred("run")
func run():
	var expect=""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("expect="): expect=a.trim_prefix("expect=")
	var c=preload("res://p2p/check.gd").new()
	c.quiet=true
	root.add_child(c)
	await c.finished
	print("CHECK ","PASS " if c.verdict==expect or expect=="" else "FAIL ",c.verdict)
	quit(0 if c.verdict==expect or expect=="" else 1)
