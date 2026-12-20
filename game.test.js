import {test} from 'node:test'
import assert from 'node:assert/strict'
import {createRound, seat, step, nearby, GOALS, DURATION} from './game.js'

function match(){
  const g=createRound(), players=['you','pal','friend','guest']
  seat(g,players)
  const input=new Map(players.map(id=>[id,{e:0}]))
  const advance=(ticks=1)=>{ for(let i=0;i<ticks;i++) step(g,input,1/60) }
  function tap(i=0){input.get(players[i]).e++;advance(5)}
  return {g,p:g.p[0],advance,tap,input}
}
function place(p,x,z){
  Object.assign(p,{x,z:z+1.13,cx:x,cz:z,vx:0,vz:0})
}

test('taking a cart consumes one press and rotates the three queue columns',()=>{
  const {g,p,tap,advance,input}=match()
  input.set(p.id,{x:1,bag:[0],score:10000,e:0})
  advance(30)
  assert.equal(nearby(p).kind,'take')
  assert.deepEqual(p.bag,[])
  assert.equal(p.score,0)
  for(let i=0;i<4;i++) tap(i)
  advance(15)
  assert.deepEqual(g.events.map(e=>[e.kind,e.val]),[['take',0],['take',1],['take',2],['take',0]])
  assert(g.p.every(p=>p.phase==='shop'))
})

test('ten-slot cart, item-by-item scans, returns, carryover and fresh list after completion',()=>{
  const {g,p,tap,advance}=match()
  tap()
  place(p,-18,1)
  for(let i=0;i<4;i++) tap()
  place(p,-9,5.6)
  for(let i=0;i<8;i++) tap()
  assert.equal(p.bag.length,10)
  assert.equal(nearby(p).kind,'full')
  assert.deepEqual(p.left,GOALS)
  place(p,-.5,11.5)
  tap()
  advance(15)
  assert.equal(p.bag.length,9)
  assert.equal(p.score,100)
  advance(180)
  assert(g.events.some(e=>e.kind==='return'))
  assert.equal(p.score,200)
  assert.equal(p.phase,'wait')
  tap()
  for(const [x,z] of [[-9.95,-4.1],[11.3,-13.4],[-.05,-4.1],[-5.7,5.6],[.9,5.6]]){
    place(p,x,z)
    tap(); tap()
  }
  place(p,7.1,11.5)
  tap()
  advance(180)
  assert.equal(p.score,1700)
  assert.deepEqual(p.left,GOALS)
  assert(g.events.some(e=>e.kind==='complete'))
})

test('shelves block motion, dash steals a needed item only once',()=>{
  const {g,p,input,tap,advance}=match()
  tap();tap(1)
  place(p,-9,6)
  input.get('you').z=-1
  advance(100)
  assert(p.cz>4.9 && Math.abs(p.z-p.cz-1.13)<.06)
  place(p,-12.4,1)
  const q=g.p[1]
  place(q,-12.4,-.3)
  q.bag=[6,0,0]
  input.get('you').d=1
  advance(10)
  assert.deepEqual(p.bag,[0])
  assert.deepEqual(q.bag,[6,0])
  assert(g.events.some(e=>e.kind==='steal'))
})

test('CPU carts finish a list each and the round has a hard stop',()=>{
  const g=createRound(), inputs=new Map()
  for(let i=0;i<DURATION*60;i++) step(g,inputs,1/60)
  assert.equal(g.t,DURATION)
  assert(g.p.every(p=>p.score>=1700 && p.bag.length<=10))
  const result=JSON.stringify(g)
  step(g,inputs,1/60)
  assert.equal(JSON.stringify(g),result)
  seat(g,['friend'])
  assert.equal(g.p[0].score,0)
  assert.equal(g.p[0].phase,'wait')
})