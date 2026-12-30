extends SceneTree
# Makes the two heat seeker tones: godot --headless --path air --script tools/growl.gd
# The growl recording has four fifths of its sound below 150 Hz, where small speakers play nothing and
# the engine covers the rest. This moves it up to where the radar tones already are. Both source
# recordings are in tools/kit, see ASSET_MANIFEST.md.
const RATE=44100.
func read(name):
	var p=AudioStreamOggVorbis.load_from_file("res://tools/kit/%s.ogg"%name).instantiate_playback()
	p.start(0.)
	var x=PackedFloat32Array()
	while p.is_playing():
		for v in p.mix_audio(1.,2048): x.append((v.x+v.y)*.5)
	return x
# Faster and higher. Reads round the end, so a loop stays a loop.
func faster(x,by,count):
	var y=PackedFloat32Array()
	y.resize(count)
	for i in count:
		var at=fposmod(i*by,x.size())
		var k=int(at)
		y[i]=lerpf(x[k],x[(k+1)%x.size()],at-k)
	return y
# One second-order filter, run twice round the loop so that it has settled before the part we keep.
func filter(x,cut,high):
	var w=TAU*cut/RATE
	var a=sin(w)/1.414
	var c=cos(w)
	var b1=(-(1.+c) if high else 1.-c)/(1.+a)
	var b0=absf(b1)*.5
	var a1=-2.*c/(1.+a)
	var a2=(1.-a)/(1.+a)
	var y=PackedFloat32Array()
	y.resize(x.size())
	var x1=0.
	var x2=0.
	var y1=0.
	var y2=0.
	for i in x.size()*2:
		var k=i%x.size()
		var v=x[k]
		var o=b0*v+b1*x1+b0*x2-a1*y1-a2*y2
		x2=x1
		x1=v
		y2=y1
		y1=o
		y[k]=o
	return y
func level(x,rms):
	var sum=0.
	for v in x: sum+=v*v
	var gain=rms/sqrt(sum/x.size())
	for i in x.size(): x[i]=tanh(x[i]*gain)
	return x
# Up in pitch, then driven hard: the overtones are what makes it rasp.
func rasp(x,by,count):
	var y=level(filter(faster(x,by,count),240.,true),1.1)
	return level(filter(filter(y,420.,true),3400.,false),.27)
func save(name,x):
	var s=AudioStreamWAV.new()
	var b=PackedByteArray()
	b.resize(x.size()*2)
	for i in x.size(): b.encode_s16(i*2,int(clampf(x[i],-1.,1.)*32000.))
	s.format=AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate=int(RATE)
	s.data=b
	print(name," ",error_string(s.save_to_wav("res://assets/warn/%s.wav"%name)),"  %.2f s"%(x.size()/RATE))
func _initialize():
	var growl=read("growl")
	save("growl",rasp(growl,2.4,int(growl.size()/2.4)))
	# Theirs: a higher growl in short bites, with the old warning beep under it.
	var beep=read("heat_on_you")
	var y=rasp(growl,3.3,beep.size())
	var bites=8
	for i in y.size():
		var at=fmod(i*float(bites)/y.size(),1.)
		y[i]=y[i]*smoothstep(0.,.05,at)*(1.-smoothstep(.55,.65,at))+beep[i]*.5
	save("heat_on_you",level(y,.24))
	quit()
