extends RefCounted
# Compact flight state and inputs for direct rooms.
const HEADER=36
const OWN=54
const JET=37
const SHOT=15
const INPUT_HEADER=11
const INPUT=12
const INPUTS=10
static func put24(b,at,value):
	var x=clampi(roundi(value*256.),-8388607,8388607)
	b.encode_u16(at,x&65535)
	b[at+2]=(x>>16)&255
static func get24(b,at):
	var x=b.decode_u16(at)|(b[at+2]<<16)
	return (x-16777216 if x&8388608 else x)/256.
static func put3(b,at,v,scale):
	for i in 3: b.encode_s16(at+2*i,clampi(roundi(v[i]*scale),-32767,32767))
static func get3(b,at,scale): return Vector3(b.decode_s16(at),b.decode_s16(at+2),b.decode_s16(at+4))/scale
static func put_turn(b,at,q):
	for i in 4: b.encode_s16(at+2*i,roundi(clampf(q[i],-1.,1.)*32767.))
static func get_turn(b,at):
	var q=Quaternion(b.decode_s16(at),b.decode_s16(at+2),b.decode_s16(at+4),b.decode_s16(at+6))
	return q.normalized() if q.length_squared()>1. else Quaternion.IDENTITY
static func put_jet(b,at,j,cooldown):
	for i in 3: put24(b,at+3*i,j.position[i])
	put_turn(b,at+9,j.quaternion)
	put3(b,at+17,j.linear_velocity,30.)
	b[at+23]=clampi(ceili(j.hp),0,255)
	b[at+24]=clampi(j.kills,0,255)
	b[at+25]=clampi(j.deaths,0,255)
	b[at+26]=int(j.visible)|(int(j.get_meta("ai",false))<<1)|(int(j.gear)<<2)|(int(j.brake)<<3)|(j.frame_id<<4)
	b[at+27]=clampi(roundi(j.demand()*180.),0,255)
	b[at+28]=clampi(ceili(cooldown*10.),0,255)
	var parts=j.hull.pack()
	for i in 5: b[at+29+i]=parts[i]
	b.encode_s8(at+34,roundi(j.surfaces.x*127.))
	b.encode_s8(at+35,roundi(j.surfaces.z*127.))
	b[at+36]=mind(j)
# AI state in the low half, then how many flares and chaff were dropped, both modulo four.
static func mind(j):
	var spent=j.get_meta("spent",[0,0])
	return (int(j.get_meta("state",0))&15)|((spent[0]&3)<<4)|((spent[1]&3)<<6)
# The same numbers per jet that a LAN snapshot carries. See session.gd for the last seven.
static func get_jet(b,at):
	var q=get_turn(b,at+9)
	var u=get3(b,at+17,30.)
	return PackedFloat32Array([get24(b,at),get24(b,at+3),get24(b,at+6),q.x,q.y,q.z,q.w,u.x,u.y,u.z,b[at+23],b[at+24],b[at+25],float(b[at+26]&1),b[at+27]/180.,b[at+28]*.1,float((b[at+26]>>1)&1),b[at+26]>>2,b[at+29]|(b[at+30]<<8),b[at+31]|(b[at+32]<<8),b[at+33]|((b.decode_s8(at+34)+128)<<8),b.decode_s8(at+35),0.,b[at+36]])
static func put_own(b,at,j):
	for i in 3:
		b.encode_float(at+4*i,j.position[i])
		b.encode_float(at+12+4*i,j.linear_velocity[i])
		b.encode_float(at+24+4*i,j.angular_velocity[i])
	put_turn(b,at+36,j.quaternion)
	b.encode_float(at+44,j.spool)
	for i in 3: b.encode_s8(at+48+i,roundi(clampf(j.surfaces[i],-1.,1.)*127.))
	b[at+51]=clampi(roundi(j.gear_out*255.),0,255)
	b.encode_u16(at+52,roundi(j.heat*32767.)|(int(j.cooked)<<15))
static func get_own(b,at):
	var v=[]
	for i in 9:
		var x=b.decode_float(at+4*i)
		if not is_finite(x) or absf(x)>1000000.: return []
		v.append(x)
	var spool=b.decode_float(at+44)
	if not is_finite(spool): return []
	return [Vector3(v[0],v[1],v[2]),get_turn(b,at+36),Vector3(v[3],v[4],v[5]),Vector3(v[6],v[7],v[8]),clampf(spool,-1.,2.),Vector3(b.decode_s8(at+48),b.decode_s8(at+49),b.decode_s8(at+50))/127.,b[at+51]/255.,(b.decode_u16(at+52)&32767)/32767.,b[at+53]>127]
static func put_shot(b,at,s,owner):
	b.encode_u16(at,s.id&65535)
	b[at+2]=(s.kind&3)|(mini(owner,63)<<2)
	put3(b,at+3,s.node.position,2.)
	put3(b,at+9,s.v,20.)
static func get_shot(b,at): return [b.decode_u16(at),b[at+2]&3,b[at+2]>>2,get3(b,at+3,2.),get3(b,at+9,20.)]
# One entry per guest tick: aim, stick, throttle, weapon, target and trigger flags. counts holds
# running totals of shots by weapon and decoys by type, so a command survives any lost packet.
static func pack_inputs(list,counts):
	var b=PackedByteArray()
	b.resize(INPUT_HEADER+INPUT*list.size())
	b.encode_u32(0,list[0].tick)
	b[4]=list.size()
	for i in 6: b[5+i]=counts[i]&255
	var at=INPUT_HEADER
	for e in list:
		put3(b,at,e.aim,32767.)
		for i in 3: b.encode_s8(at+6+i,roundi(e.manual[i]*127.))
		b[at+9]=clampi(roundi(e.throttle*180.),0,234)
		b[at+10]=e.weapon|(int(e.fire)<<2)|(int(e.flare)<<3)|(int(e.chaff)<<4)|(int(e.limiter)<<5)|(int(e.gear)<<6)|(int(e.brake)<<7)
		b[at+11]=e.target+1
		at+=INPUT
	return b
static func unpack_inputs(b):
	if b.size()<INPUT_HEADER+INPUT or b[4]<1 or b[4]>INPUTS or b.size()!=INPUT_HEADER+INPUT*b[4]: return {}
	var list=[]
	for i in b[4]:
		var at=INPUT_HEADER+INPUT*i
		var flags=b[at+10]
		list.append({"tick":b.decode_u32(0)+i,"aim":get3(b,at,32767.),"manual":(Vector3(b.decode_s8(at+6),b.decode_s8(at+7),b.decode_s8(at+8))/127.).clamp(-Vector3.ONE,Vector3.ONE),"throttle":minf(1.3,b[at+9]/180.),"weapon":flags&3,"fire":bool(flags&4),"flare":bool(flags&8),"chaff":bool(flags&16),"limiter":bool(flags&32),"gear":bool(flags&64),"brake":bool(flags&128),"target":b[at+11]-1})
	return {"list":list,"counts":b.slice(5,11)}
