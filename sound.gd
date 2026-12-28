extends Node
# Skip playback on the headless dummy driver to avoid leaked streams at exit.
var playback_enabled=DisplayServer.get_name()!="headless" or not Engine.get_write_movie_path().is_empty()
var motor=AudioStreamPlayer.new()
var tires=AudioStreamPlayer.new()
var ping=AudioStreamPlayer.new()
var music=AudioStreamPlayer.new()
var wind=AudioStreamPlayer.new()
var impact=AudioStreamPlayer.new()
var orbit=false
var auto_station=true
var SONGS=["Apex Signal","Photon Tide","Neonscapes","Afterglow Love","Magenta Metropolis","Parallel Synthesis","Ouroboros"]
var GAIN=[2.,.3,1.6,-1.,-1.,3.5,0.]
var stations=[[2,6,3,4,5,0],[1]]
var cues={}
var tracks=[]
var index=-1
var banner=0.
var mute=false
var radio=true
func make(p,data,rate,loops,db):
	var clip=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=rate
	clip.data=data
	if loops:
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_end=data.size()/2
	p.stream=clip
	p.volume_db=db
	add_child(p)
	if loops and playback_enabled: p.play()
const ENGINES=["six","rotor","v8","v12"]
var intake=AudioStreamPlayer.new()
var scrape=AudioStreamPlayer.new()
var exhausts=[]
var intakes=[]
var slip=0.
var model=-1
var lockout=0.
var peak=0.
func effect(name,loop=true):
	var path="res://effects/"+name+".wav"
	var stream=load(path) if ResourceLoader.exists(path) else AudioStreamWAV.load_from_file(path)
	if loop:
		stream.loop_end=int(stream.get_length()*stream.mix_rate)
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	return stream
func _ready():
	for n in ENGINES:
		exhausts.append(effect(n))
		intakes.append(effect(n+"-intake"))
	for source in [motor,intake,tires,scrape,impact]:
		add_child(source)
		source.volume_db=-80.
	tires.stream=effect("tyre")
	scrape.stream=effect("scrub")
	impact.stream=effect("hit",false)
	impact.max_polyphony=3
	if playback_enabled:
		tires.play()
		scrape.play()
	var limiter=AudioEffectLimiter.new()
	limiter.ceiling_db=-.6
	limiter.threshold_db=-.6
	AudioServer.add_bus_effect(0,limiter)
	var ding=PackedByteArray()
	ding.resize(32000)
	for i in 16000:
		var t=i/16000.
		ding.encode_s16(i*2,int(sin(t*TAU*640.)*exp(-10.*t)*25000))
	make(ping,ding,16000,false,-9)
	# Low, broadband wind rush under the tyres, driven by road speed.
	var gust=PackedByteArray()
	gust.resize(96000)
	var low=0.
	var mid=0.
	for i in 48000:
		var n=randf_range(-1.,1.)
		low=lerpf(low,n,.069)
		mid=lerpf(mid,n,.28)
		gust.encode_s16(i*2,int(26000.*(.68*low+.32*mid)))
	make(wind,gust,16000,true,-80)
	for title in SONGS:
		var path="res://music/"+title.to_lower().replace(" ","-")+".mp3"
		if title=="Ouroboros": path="res://music/Ouroboros.mp3"
		var track=load(path) if ResourceLoader.exists(path) else AudioStreamMP3.load_from_file(path)
		track.loop=false
		tracks.append(track)
	add_child(music)
	music.finished.connect(advance_radio)
	var folder="res://Radio" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join("Radio")
	read_folder(folder,0)
	read_folder(folder.path_join("Eventide"),1)
	play_index(stations[0][0])

func read_folder(folder,slot):
	if not DirAccess.dir_exists_absolute(folder): return
	var custom=[]
	for file in DirAccess.get_files_at(folder):
		var path=folder.path_join(file)
		var stream
		match file.get_extension().to_lower():
			"mp3": stream=AudioStreamMP3.load_from_file(path)
			"ogg": stream=AudioStreamOggVorbis.load_from_file(path)
			"wav": stream=AudioStreamWAV.load_from_file(path)
			_: continue
		if not stream or stream.get_length()<1.: continue
		if stream is AudioStreamWAV: stream.loop_mode=AudioStreamWAV.LOOP_DISABLED
		else: stream.loop=false
		var cuts=path.get_basename()+".txt"
		var spans=[]
		if FileAccess.file_exists(cuts):
			for line in FileAccess.get_file_as_string(cuts).split("\n"):
				var parts=line.strip_edges().split(" ",false)
				if parts.size()!=2 or not parts[0].is_valid_float() or not parts[1].is_valid_float(): continue
				var begin=float(parts[0])
				var end=minf(float(parts[1]),stream.get_length())
				if begin>=0. and end-begin>=1.: spans.append(Vector2(begin,end))
		if spans.is_empty(): spans.append(Vector2(0.,stream.get_length()))
		for span in spans:
			custom.append(tracks.size())
			cues[tracks.size()]=span
			SONGS.append(file.get_basename().left(19))
			GAIN.append(0.)
			tracks.append(stream)
	if custom.size(): stations[slot]=custom

func nearby(car,live,dist):
	if not car.node.engine:
		if not live or dist>31.: return
		var speaker=AudioStreamPlayer3D.new()
		speaker.stream=exhausts[car.model]
		speaker.max_distance=38.
		speaker.unit_size=6.
		speaker.max_db=-13.
		speaker.volume_db=-80.
		speaker.position=Vector3(0,.4,1.6)
		car.node.add_child(speaker)
		if playback_enabled: speaker.play(randf()*speaker.stream.get_length())
		car.node.engine=speaker
	var voice=car.node.engine
	if not live or mute or car.place or dist>=38.:
		voice.volume_db=-80.
		return
	var rev=car.motor.rpm/8300. if car.motor else clampf(car.v*.028,.14,.93)-.18*float(car.braking)
	if not car.motor and car.v>32.: rev=.7+.22*fmod(car.v-32.,12.)/12.
	var ratio=[.26,.28,.45,.24][car.model]+rev*[.96,1.22,1.56,1.03][car.model]
	voice.pitch_scale=lerpf(voice.pitch_scale,maxf(.21,ratio),1.-exp(-14.*get_process_delta_time()))
	voice.volume_db=-19.-(5. if car.braking else 0.)
func crash(strength):
	if mute or strength<2. or (lockout>0. and strength<peak*1.35): return
	lockout=.135
	peak=strength
	var weight=smoothstep(1.,21.,strength)
	impact.volume_db=lerpf(-18.,-.9,sqrt(weight))
	impact.pitch_scale=lerpf(1.38,.79,weight)*randf_range(.965,1.035)
	if playback_enabled: impact.play()
func station(space,force=false):
	if space==orbit and not force: return
	orbit=space
	auto_station=true
	play_index(stations[int(orbit)][0])
func advance_radio():
	if auto_station:
		var pool=stations[int(orbit)]
		play_index(pool[(pool.find(index)+1)%pool.size()])
	else: next_song()
func next_song():
	auto_station=false
	play_index((index+1)%tracks.size())
func artist():
	if index>=7: return "LOCAL"
	if index==6: return "K. MACLEOD"
	return "NIGHTSHIFT FM" if index<2 else "< E S C P >"
func play_index(id):
	index=id
	music.stream=tracks[index]
	music.volume_db=-80. if mute or not radio else -12.+GAIN[index]
	if playback_enabled: music.play(cues[index].x if index in cues else 0.)
	banner=3.6

func _process(dt):
	lockout=maxf(0.,lockout-dt)
	if index in cues and music.playing and music.get_playback_position()>=cues[index].y: advance_radio()
	banner=maxf(0.,banner-dt)

func beep(go):
	if mute: return
	ping.pitch_scale=1.65 if go else 1.
	if playback_enabled: ping.play()
func mix_car(car,gear,active,gas,rpm=1100.):
	music.volume_db=(-10.5 if active else -12.)+GAIN[index] if radio and not mute else -80.
	var live=active and not mute
	var rush=clampf(absf(car.v)/73.,0.,1.)
	wind.pitch_scale=.62+1.07*rush
	wind.volume_db=-48.+31.*sqrt(rush)+4.*smoothstep(.57,1.,rush) if live and rush>.06 else -80.
	if active and model!=car.model:
		model=car.model
		motor.stream=exhausts[model]
		intake.stream=intakes[model]
		if playback_enabled:
			motor.play()
			intake.play()
	if not live:
		for voice in [motor,intake,tires,scrape,impact]: voice.volume_db=-80.
		slip=0.
		return
	var a=car.motor
	var rev=clampf(rpm/8300.,0.,1.)
	var high=smoothstep(.62,.99,rev)
	var load_amount=gas*(.18 if a and a.shift_time>.01 else 1.)
	var response=1.-exp(-get_process_delta_time()*31.)
	motor.pitch_scale=lerpf(motor.pitch_scale,[.26,.28,.45,.24][model]+rev*[.96,1.22,1.56,1.03][model],response)
	intake.pitch_scale=lerpf(intake.pitch_scale,maxf(.15,rpm/6000.),response)
	motor.volume_db=-19.+rev*5.+load_amount*5.5+high*1.5+(1.5 if model==2 else 0.)
	intake.volume_db=[-18.,-18.,-14.5,-21.][model]+load_amount*4.+high*4.
	var skid=0.
	if a:
		skid=maxf(a.skid_amount.max(),smoothstep(.089,.235,maxf(absf(a.front_slip),absf(a.rear_slip))))
		skid*=smoothstep(3.,13.,a.speed)*float(a.contacts>0)
	slip=lerpf(slip,skid,1.-exp(-get_process_delta_time()*(26. if skid>slip else 11.)))
	tires.volume_db=linear_to_db(maxf(.0001,slip*.31))
	tires.pitch_scale=.72+.28*rush+.1*slip
	scrape.volume_db=-15.+6.*rush if car.hit>.13 and rush>.14 else -80.
	scrape.pitch_scale=.63+.64*rush





