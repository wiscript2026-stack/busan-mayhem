extends Node

# Local synthesized sounds. Generate PCM once, then reuse a small voice pool.
var samples := {}
var voices: Array[AudioStreamPlayer] = []
var index := 0
var wind := AudioStreamPlayer.new()
var rotors := AudioStreamPlayer.new()
var street_voices: Array[AudioStreamPlayer3D]=[]
var loudness := .55
var silent := false
var rng := RandomNumberGenerator.new()

func setup(mute: bool) -> void:
	silent=mute
	rng.seed = 927
	for i in 16:
		var v := AudioStreamPlayer.new()
		add_child(v)
		voices.append(v)
	add_child(wind)
	add_child(rotors)
	if not silent:
		for i in 8:
			var v := AudioStreamPlayer3D.new()
			v.process_mode=Node.PROCESS_MODE_PAUSABLE
			v.unit_size=1.85
			v.max_distance=11.
			add_child(v)
			street_voices.append(v)
	for a in [
		["ui",.108,570,240,.02,.055],
		["punch",.24,135,42,1.3,.22],
		["swing",.22,238,76,1.1,.41],
		["unlock",.71,392,784,.012,.15],
		["start",.43,180,770,.04,.06],
		["blast",.41,280,42,.71,.28],
		["laser",.175,620,91,.27,.27],
		["glass",.57,4150,1640,.87,.76],
		["boom",1.56,102,24,1.54,.084],
		["wave",.95,238,38,.7,.18],
		["meteor",1.26,580,40,.65,.41],
		["step",.18,113,53,1.26,.14],
		["slide",.48,181,77,.76,.32],
		["siren",2.24,525,1040,.017,.13],
		["shot",.245,394,68,1.96,.73],
		["cannon",1.28,124,28,2.14,.26],
		["engine",2.,54.,54.,.86,.058],
		["lock",.49,786,942,.016,.1],
		["hit",.43,149,27,1.55,.27],
		["defeat",1.92,222,37,.18,.07],
		["rotors",2.,89.,89.,.75,.08],
		["wind",2.8,0,0,1.6,.042]]:
		_generate(a[0],a[1],a[2],a[3],a[4],a[5])
	wind.stream=samples.wind
	wind.volume_db=-80
	rotors.stream=samples.rotors
	rotors.volume_db=-80
	if not silent:
		wind.play()
		rotors.play()

func _generate(key: String, seconds: float, start: float, end: float, noise: float, cutoff: float) -> void:
	var stream := AudioStreamWAV.new()
	stream.mix_rate=22050
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	var frames := int(seconds*22050)
	var bytes := PackedByteArray()
	bytes.resize(frames*2)
	var phase := 0.0
	var low := 0.0
	for i in frames:
		var t := float(i)/frames
		var sweep := .5-.5*cos(t*TAU*3.) if key=="siren" else 1.-pow(1.-t,4.)
		phase += TAU*lerpf(start,end,sweep)/22050.
		low = lerpf(low,rng.randf_range(-1.,1.),cutoff*(1.-.76*t))
		var envelope := 1.0 if key=="wind" else minf(1.,i/88.)*exp(-5.*t)*(1.-t)
		if key=="rotors": envelope=.12+.78*pow(.5+.5*sin(t*TAU*32.),3.)
		if key=="siren": envelope=.63*sin(t*PI)
		if key=="lock": envelope=.78*absf(sin(PI*3.*t))*(1.-t*.5)
		if key=="cannon": envelope=minf(1.,i/24.)*exp(-3.6*t)*(1.-t)
		if key=="defeat": envelope=.8*sin(pow(t,.47)*PI)
		var output := envelope*(low*noise+sin(phase)*.37+sin(phase*2.015)*.085)
		if key=="swing":output=low*.54*sin(PI*t)
		if key=="unlock":
			var beat := minf(2.,floorf(t*6.))
			var note := 392.*pow(2.,beat*.5)
			output=.46*sin(t*seconds*note*TAU)*exp(-5.*(t-beat/6.))*(1.-t)
		if key=="glass":
			# Brief crack followed by staggered, inharmonic tinkles.
			output=low*exp(-37.*t)
			for j in 6:
				var u := t-.024*j-.012*j*j
				if u>0.:
					output+=.23*exp(-11.*u)*sin((2170.+j*413.)*TAU*u*seconds)
		if key=="engine":
			var pump := .55+.45*sin(phase*.5)*sin(phase*.5)
			output=pump*(low*.67+.29*sin(phase)+.12*sin(phase*2.)+.09*sin(phase*3.))
		if key=="slide":
			var motor := sin(phase)*.032+sin(phase*4.)*.008
			var click := .32*exp(-absf(t-.86)*86.)*sin(phase*3.)
			output=sin(PI*t)*(.36*low+motor)+click
		bytes.encode_s16(i*2,int(clampf(output,-1.,1.)*31000))
	stream.data = bytes
	if key in ["wind","rotors","engine"]:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = frames
	samples[key] = stream

func air(speed: float) -> void:
	wind.volume_db=linear_to_db(maxf(.0001,loudness*speed))

func helicopter(gain: float) -> void:
	rotors.volume_db=linear_to_db(maxf(.0001,loudness*gain))

func play_at(key: String, at: Vector3, gain: float) -> void:
	if silent or loudness<=0.:return
	for v in street_voices:
		if v.playing:continue
		v.global_position=at
		v.volume_db=linear_to_db(gain*loudness)
		v.pitch_scale=rng.randf_range(.9,1.15)
		v.stream=samples[key]
		v.play()
		break

func play_fx(key: String, volume := .72) -> void:
	if silent or loudness<=0: return
	var v := voices[index]
	v.stream=samples[key]
	v.volume_db=linear_to_db(clampf(volume*loudness,.0001,1.))
	v.pitch_scale=rng.randf_range(.89,1.11)
	v.play()
	index=(index+1)%voices.size()
