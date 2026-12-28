const utf=new TextEncoder()
const hex=b=>Array.from(new Uint8Array(b),n=>n.toString(16).padStart(2,"0")).join("")
const hash=async s=>hex(await crypto.subtle.digest("SHA-256",utf.encode(s)))
const bytes=s=>Uint8Array.from(atob(s),c=>c.charCodeAt(0))
const reply=(body,status=200)=>Response.json(body,{status,headers:{"cache-control":"no-store"}})
const valid=id=>typeof id==="string" && /^[a-f0-9]{20}$/.test(id)
async function serve(request,db){
 const url=new URL(request.url)
 if(request.method==="GET" && url.pathname==="/")return reply({service:"Nightshift",version:1})
 if(request.method!=="POST" || url.pathname!=="/v1")return reply({error:"Unknown route"},404)
 if(Number(request.headers.get("Content-Length"))>8192)return reply({error:"Size"},413)
 if(!request.body)return reply({error:"Missing body"},400)
 const reader=request.body.getReader()
 const buffer=new Uint8Array(8192)
 let length=0
 try{
  while(true){
   const {done,value}=await reader.read()
   if(done)break
   if(value.byteLength>buffer.length-length){
    await reader.cancel()
    return reply({error:"Size"},413)
   }
   buffer.set(value,length)
   length+=value.byteLength
  }
 }finally{reader.releaseLock()}
 const raw=new TextDecoder().decode(buffer.subarray(0,length))
 let device,q
 const now=Math.floor(Date.now()/1000)
 try{
  const {payload,pub,sig}=JSON.parse(raw)
  if(typeof payload!=="string"||typeof sig!=="string"||typeof pub!=="string")throw Error()
  q=JSON.parse(payload)
  if(q.scope!=="nightshift-account-v1"||!Number.isInteger(q.ts)||Math.abs(q.ts-now)>300||typeof q.nonce!=="string"||!/^[a-f0-9]{32}$/.test(q.nonce))throw Error()
  const key=await crypto.subtle.importKey("spki",bytes(pub.replace(/-----[^-]+-----|\s/g,"")),{name:"RSASSA-PKCS1-v1_5",hash:"SHA-256"},false,["verify"])
  if(key.algorithm.modulusLength!==2048||!await crypto.subtle.verify("RSASSA-PKCS1-v1_5",key,bytes(sig),utf.encode(payload)))throw Error()
  device=(await hash(pub)).slice(0,20)
 }catch{return reply({error:"Check device time and identity"},401)}
 const sql=(s,...args)=>args.length?db.prepare(s).bind(...args):db.prepare(s)
 const nick=String(q.nick||"Driver").replace(/[\u0000-\u001f\u007f-\u009f\u202a-\u202e]/g,"").trim().slice(0,12)||"Driver"
 const laps=Array.from({length:7},(_,i)=>{const t=q.laps?.[i];return Number.isInteger(t)&&t>=10000&&t<=3600000?t:0})
 const receipt=await sql("INSERT OR IGNORE INTO receipts VALUES(?,?)",device+q.nonce,now+620).run()
 if(!receipt.meta.changes)return reply({error:"Expired request"},409)
 if(Math.random()<.05)await sql("DELETE FROM receipts WHERE expires<?",now).run()
 await sql("INSERT OR IGNORE INTO devices VALUES(?,?)",device,device).run()
 const current=async()=> (await sql("SELECT owner FROM devices WHERE id=?",device).first()).owner
 let owner=await current(),code=""
 if(q.op==="link"){
  if(!/^[a-f0-9]{16}$/.test(q.code))return reply({error:"Enter 16 characters"},400)
  const digest=await hash(q.code)
  const [result]=await db.batch([
   sql("UPDATE devices SET owner=(SELECT owner FROM pairs WHERE hash=?) WHERE id=? AND EXISTS(SELECT 1 FROM pairs WHERE hash=? AND expires>?)",digest,device,digest,now),
   sql("DELETE FROM pairs WHERE hash=?",digest)])
  if(!result.meta.changes)return reply({error:"Invalid or expired code"},400)
  owner=await current()
 }
 if(q.air===true){
  const score=Number.isSafeInteger(q.best)&&q.best>=0&&q.best<=1000000?q.best:0
  const driver=await sql("SELECT nick FROM drivers WHERE id=?",owner).first()
  const callsign=driver && !q.rename?driver.nick:nick
  const prior=q.op==="link"?await sql("SELECT best FROM pilots WHERE id=?",device).first():null
  await sql("INSERT INTO pilots VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET nick=CASE WHEN ? THEN excluded.nick ELSE pilots.nick END,best=MAX(best,excluded.best),seen=excluded.seen",owner,callsign,Math.max(score,prior?.best||0),now,q.rename===true?1:0).run()
  if(q.op==="pair"){
   code=hex(crypto.getRandomValues(new Uint8Array(8)))
   await sql("INSERT OR REPLACE INTO pairs VALUES(?,?,?)",await hash(code),owner,now+300).run()
  }
  const me=await sql("SELECT nick,best FROM pilots WHERE id=?",owner).first()
  const rows=await sql("SELECT nick,best,seen>=? AS online,id FROM pilots WHERE EXISTS(SELECT 1 FROM devices WHERE owner=pilots.id) AND (seen>=? OR best>0) ORDER BY best DESC,nick,id",now-55,now-55).all()
  return reply({owner,code,...me,pilots:rows.results})
 }
 const updates=Array.from({length:7},(_,i)=>"CASE WHEN ? > 0 AND (json_extract(laps,'$["+i+"]')=0 OR ? < json_extract(laps,'$["+i+"]')) THEN ? ELSE json_extract(laps,'$["+i+"]') END")
 await sql("INSERT INTO drivers VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET laps=json_array("+updates.join(",")+"), nick=CASE WHEN ? THEN excluded.nick ELSE drivers.nick END,updated=excluded.updated",owner,nick,JSON.stringify(laps),now,...laps.flatMap(t=>[t,t,t]),q.rename===true?1:0).run()
 if(q.op==="pair"){
  code=hex(crypto.getRandomValues(new Uint8Array(8)))
  await sql("INSERT OR REPLACE INTO pairs VALUES(?,?,?)",await hash(code),owner,now+300).run()
 }
 const lookup=async id=>(await sql("SELECT owner FROM devices WHERE id=?",id).first())?.owner||id
 if(valid(q.target)){
  const other=await lookup(q.target)
  if(other!==owner){
   if(q.op==="add")await sql("INSERT OR IGNORE INTO relations VALUES(?,?)",owner,other).run()
   if(q.op==="remove")await sql("DELETE FROM relations WHERE (src=? AND dst=?) OR (src=? AND dst=?)",owner,other,other,owner).run()
  }
 }
 if(q.op==="import"&&Array.isArray(q.friends)){
  const rows=q.friends.filter(valid).filter(id=>id!==owner).slice(0,60)
  if(rows.length)await db.batch(rows.map(id=>sql("INSERT OR IGNORE INTO relations VALUES(?,COALESCE((SELECT owner FROM devices WHERE id=?),?))",owner,id,id)))
 }
 const [drivers,contacts,aliases]=await db.batch([
  sql("SELECT id,nick,laps FROM drivers WHERE EXISTS(SELECT 1 FROM devices WHERE owner=drivers.id) ORDER BY updated DESC LIMIT 2000"),
  sql("SELECT src,dst FROM relations WHERE src=? OR dst=?",owner,owner),
  sql("SELECT id,owner FROM devices WHERE id!=owner LIMIT 4000")])
 const me=await sql("SELECT nick,laps FROM drivers WHERE id=?",owner).first()
 return reply({owner,code,nick:me.nick,laps:JSON.parse(me.laps),drivers:drivers.results.map(d=>({...d,laps:JSON.parse(d.laps)})),contacts:contacts.results,aliases:aliases.results})
}
export default {async fetch(req,env){try{return await serve(req,env.DB)}catch{return reply({error:"Database unavailable"},503)}}}
