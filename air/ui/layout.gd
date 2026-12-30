extends RefCounted
# Any window from 640 by 360 up to 2K, any shape. Everything drawn over the picture is placed on a
# 1280 by 720 grid. The grid is scaled to fit the window, and whatever a wider or taller window has
# left over goes between the groups: each group sticks to its own edge or to the middle.
const GRID=Vector2(1280,720)
const SIZES=[Vector2i(960,540),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1280,800),Vector2i(1366,768),Vector2i(1440,900),Vector2i(1600,900),Vector2i(1680,1050),Vector2i(1920,1080),Vector2i(1920,1200),Vector2i(2560,1080),Vector2i(2560,1440)]
const MOST=2560*1440 # Pixels the 3D view may have. Bigger screens get this many, stretched.
const PHONE=1280*720
const MODES=["WINDOW","FULL SCREEN","EXCLUSIVE FULL SCREEN"]
var mode=0 # MODES index
var chosen=[Vector2i.ZERO,Vector2i.ZERO] # For the window and for full screen. Zero leaves the window alone, or uses all of the screen.
var size:
	get: return chosen[mini(mode,1)]
	set(v): chosen[mini(mode,1)]=v
var canvas=GRID # The window in grid units
var area=Rect2(Vector2.ZERO,GRID) # The canvas without a phone's camera notch
var pixels=GRID # The window in real pixels
var middle:
	get: return canvas*.5
# Move something from the grid to where it belongs. 0 is the left or top edge, 1 the right or bottom.
func off(x,y): return area.position+(area.size-GRID)*Vector2(x,y)
static func ours(): return not (OS.has_feature("mobile") or OS.has_feature("web") or DisplayServer.get_name()=="headless" or Engine.is_embedded_in_editor())
func prepare(node):
	var w=node.get_window()
	w.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_size=Vector2i(GRID)
	if ours(): w.min_size=Vector2i(640,360)
	measure(node)
func measure(node):
	pixels=Vector2(node.get_window().size).max(Vector2(64,36))
	canvas=node.get_viewport().get_visible_rect().size.max(GRID)
	area=Rect2(Vector2.ZERO,canvas)
	if OS.has_feature("mobile"):
		var safe=Rect2(DisplayServer.get_display_safe_area())
		if safe.size.x>pixels.x*.5 and safe.end.x<=pixels.x+1.:
			var unit=canvas.x/pixels.x
			area.position.x=safe.position.x*unit
			area.size.x=safe.size.x*unit
# Pixels of the 3D view for a sharpness from 0 to 1. It always has the shape of the window.
func drawn(share):
	var most=PHONE if OS.has_feature("mobile") else (size.x*size.y if mode>0 and size!=Vector2i.ZERO else MOST)
	var fit=minf(1.,sqrt(float(mini(most,MOST))/(pixels.x*pixels.y)))
	return Vector2i((pixels*fit*share).round()).max(Vector2i(64,36))
func room(w): # The largest window that fits on this screen with its title bar
	return DisplayServer.screen_get_usable_rect(w.current_screen).size-(w.get_size_with_decorations()-w.size if w.mode==Window.MODE_WINDOWED else Vector2i(16,40))
# Sizes worth offering: windows that fit, or in full screen anything up to the screen itself.
func offers(w):
	var most=room(w) if mode==0 else DisplayServer.screen_get_size(w.current_screen)
	return SIZES.filter(func(s): return s.x<=most.x and s.y<=most.y)
func apply(w):
	if not ours(): return
	mode=clampi(mode,0,2)
	if mode>0:
		w.mode=[0,Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN][mode]
		return
	if w.mode!=Window.MODE_WINDOWED: w.mode=Window.MODE_WINDOWED
	if size==Vector2i.ZERO: return
	var most=room(w)
	w.size=size.clamp(Vector2i(640,360),Vector2i(maxi(640,most.x),maxi(360,most.y)))
	w.move_to_center()
