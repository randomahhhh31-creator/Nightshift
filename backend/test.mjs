import worker from './index.js'
import {DatabaseSync} from 'node:sqlite'
import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const db=new DatabaseSync(':memory:')
db.exec(readFileSync(new URL('0000_drivers.sql',import.meta.url),'utf8'))
const DB={
 prepare(sql){
  const s=db.prepare(sql)
  let args=[]
  return {
   bind(...a){args=a;return this},
   first(){return s.get(...args)},
   run(){return {meta:s.run(...args)}},
   all(){return {results:s.all(...args)}},
   execute(){return sql.startsWith('SELECT')?this.all():this.run()}
  }
 },
 batch(list){return list.map(q=>q.execute())}
}
import {generateKeyPairSync,randomBytes,sign} from "node:crypto"
function device(){
 const {privateKey,publicKey}=generateKeyPairSync('rsa',{modulusLength:2048})
 const pub=publicKey.export({type:"spki",format:"pem"})
 return async (op="sync",rest={})=>{
 const payload=JSON.stringify({scope:"nightshift-account-v1",op,nick:"TestDriver",nonce:randomBytes(16).toString("hex"),ts: Math.floor(Date.now()/1000),...rest})
 const r=await worker.fetch(new Request("https://test.invalid/v1",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({pub,payload,sig:sign('sha256',Buffer.from(payload),privateKey).toString('base64')})}),{DB})
 const d=await r.json()
 if(!r.ok)throw Error(r.status+" "+d.error)
 return d
 }
}
const a=device(),b=device(),c=device()
const first=await a("pair",{laps:[50000,60000,70000,80000,90000,100000,110000]})
const guest=await b("link",{code:first.code})
if(first.owner!==guest.owner)throw Error("pair")
console.log("LINK PASS")
const friend=await c()
await a("add",{target:friend.owner})
await c("add",{target:first.owner})
if((await b()).contacts.length!==2)throw Error("friends")
await b("remove",{target:friend.owner})
if((await a()).contacts.length)throw Error("remove")
console.log("FRIENDS CLOUD PASS")


await assert.rejects(c("link",{code:first.code}),/expired/)
await b("sync",{laps:[51000,59000,0]})
const expected=[50000,59000,70000,80000,90000,100000,110000]
assert.deepEqual((await a()).laps,expected)
assert.deepEqual((await device()()).drivers.find(d=>d.id===first.owner).laps,expected)
console.log("OFFLINE LEADERBOARD AND LINKED LAP MERGE PASS")


db.exec(readFileSync(new URL('0001_pilots.sql',import.meta.url),'utf8'))
const pilot=device(), other=device(), linked=device()
const pilotOne=await pilot("pair",{air:true,nick:"Fox",best:500})
const merged=await linked("link",{air:true,code:pilotOne.code,best:200})
assert.equal(merged.nick,"Fox")
assert.equal(merged.best,500)
const board=await other("sync",{air:true,nick:"Sky",best:600})
assert.equal(board.pilots.length,2)
assert.equal(board.pilots[0].nick,"Sky")
db.exec('UPDATE pilots SET seen=0')
const snapshot=await linked("sync",{air:true,best:1})
assert.equal(snapshot.pilots[0].online,0)
assert.equal(snapshot.pilots[1].online,1)
assert.deepEqual((await a()).laps,expected)
console.log("AIR LINK, BEST, OFFLINE, PRESENCE, RACING ISOLATION PASS")
const testDevice=device()
const nonce=randomBytes(16).toString("hex")
await testDevice("sync",{nonce})
await assert.rejects(testDevice("sync",{nonce}),/^Error: 409/)
await assert.rejects(testDevice("sync",{ts:1}),/^Error: 401/)
for(const [body,status] of [["{}",401],["é".repeat(4097),413],["x".repeat(8193),413]]){
 const req=new Request("https://test.invalid/v1",{method:"POST",body})
 assert.equal(req.headers.get("content-length"),null)
 assert.equal((await worker.fetch(req,{DB})).status,status)
}
console.log("SIGNED REPLAY, EXPIRY AND STREAM SIZE PASS")
