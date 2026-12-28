extends RefCounted
# Compact race state. A driver's own car keeps full precision, because the guest replays its
# recent inputs from it. Other cars need only what is drawn, heard and extrapolated.
const HEADER=11
const CAR=27
const OWN_BODY=["d","x","v","lateral","drift","tow","braking","jolt","hit","lap","place","finish","split","lap_time"]
const OWN_ENGINE=["speed","rate","yaw","gear","rpm","pitch","roll","height","beta","rack","wheel_input","breakaway","hand","pedal","slide_best","sliding_distance","heave","pitch_speed","roll_speed","counter_time","restoring","shift_time","hand_time","pull","slide_grace","brake_pressure","slide_release","shift_hold","lift_time","reverse_wait","automatic"]
const OWN_WHEELS=["travel","stroke_rate","tire_force","axle_load","spin","wheel_angle"]
const INPUT_HEADER=7
const INPUTS=10
static func i16(b,at,value,scale): b.encode_s16(at,clampi(roundi(value*scale),-32767,32767))
static func pack_car(c):
	var b=PackedByteArray()
	b.resize(CAR)
	var human=c.motor!=null
	b.encode_float(0,c.d)
	i16(b,4,c.x,4000.)
	i16(b,6,c.v,300.)
	i16(b,8,c.lateral,900.)
	i16(b,10,wrapf(c.motor.yaw,-PI,PI) if human else c.twist,10000.)
	i16(b,12,c.motor.rate if human else c.residual,8000.)
	b.encode_u16(14,clampi(roundi(c.motor.rpm if human else 0.),0,65535))
	b.encode_s8(16,clampi(roundi((c.motor.wheel_input if human else c.steering)*127.),-127,127))
	b[17]=clampi(roundi(c.drift*255.),0,255)
	b[18]=clampi(roundi(c.tow*255.),0,255)
	b[19]=int(c.braking)|(int(human)<<1)|((c.motor.gear+1 if human else 0)<<2)
	b[20]=clampi(c.lap,0,255)
	b[21]=clampi(c.place,0,255)
	b[22]=clampi(roundi(c.jolt*255.),0,255)
	b.encode_float(23,c.finish)
	return b
static func unpack_car(b,at,c):
	c.d=b.decode_float(at)
	c.x=b.decode_s16(at+4)/4000.
	c.v=b.decode_s16(at+6)/300.
	c.lateral=b.decode_s16(at+8)/900.
	var turn=b.decode_s16(at+10)/10000.
	var steering=b.decode_s8(at+16)/127.
	if c.motor:
		c.motor.yaw=turn
		c.motor.rate=b.decode_s16(at+12)/8000.
		c.motor.rpm=float(b.decode_u16(at+14))
		c.motor.gear=clampi((b[at+19]>>2)-1,-1,6)
		c.motor.wheel_input=steering
	else:
		c.twist=turn
		c.residual=b.decode_s16(at+12)/8000.
	c.steering=steering
	c.drift=b[at+17]/255.
	c.tow=b[at+18]/255.
	c.braking=bool(b[at+19]&1)
	c.lap=b[at+20]
	c.place=b[at+21]
	c.jolt=b[at+22]/255.
	c.finish=b.decode_float(at+23)
static func pack_own(c):
	var data=PackedFloat32Array()
	for k in OWN_BODY: data.append(float(c.get(k)))
	for k in OWN_ENGINE: data.append(float(c.motor.get(k)))
	for k in OWN_WHEELS: data.append_array(PackedFloat32Array(c.motor.get(k)))
	return data.to_byte_array()
static func own_size(): return 4*(OWN_BODY.size()+OWN_ENGINE.size()+20)
static func unpack_own(b,c):
	var data=b.to_float32_array()
	var i=0
	for k in OWN_BODY:
		c.set(k,type_convert(data[i],typeof(c.get(k))))
		i+=1
	for k in OWN_ENGINE:
		c.motor.set(k,type_convert(data[i],typeof(c.motor.get(k))))
		i+=1
	for k in OWN_WHEELS:
		var series=c.motor.get(k)
		for j in series.size():
			series[j]=data[i]
			i+=1
static func sane(b,at,size):
	for i in range(at,at+size,4):
		var x=b.decode_float(i)
		if not is_finite(x) or absf(x)>10000000.: return false
	return true
# One input per simulation tick, newest last. Each packet repeats recent ticks, so a few lost
# packets change nothing.
static func quantize(keys): return Vector3(roundf(clampf(keys.x,-1.,1.)*127.)/127.,roundf(clampf(keys.y,-1.,1.)*127.)/127.,roundf(clampf(keys.z,0.,1.)*127.)/127.)
static func pack_inputs(round_id,list):
	var b=PackedByteArray()
	b.resize(INPUT_HEADER+4*list.size())
	b.encode_u16(0,round_id&65535)
	b.encode_u32(2,list[0][0])
	b[6]=list.size()
	for i in list.size():
		var keys=list[i][1]
		b.encode_s8(7+4*i,roundi(keys.x*127.))
		b.encode_s8(8+4*i,roundi(keys.y*127.))
		b.encode_s8(9+4*i,roundi(keys.z*127.))
		b[10+4*i]=list[i][2]
	return b
static func unpack_inputs(b):
	if b.size()<INPUT_HEADER+4 or b[6]<1 or b[6]>INPUTS or b.size()!=INPUT_HEADER+4*b[6]: return []
	var first=b.decode_u32(2)
	var result=[]
	for i in b[6]:
		var keys=Vector3(b.decode_s8(7+4*i),b.decode_s8(8+4*i),b.decode_s8(9+4*i))/127.
		result.append([first+i,keys.clamp(Vector3(-1.,-1.,0.),Vector3.ONE),b[10+4*i]])
	return result
