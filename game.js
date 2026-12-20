import {colliders} from './map.js'

export const DURATION = 90
const areas = [
  ['Fruit','水果区'], ['Bakery','烘焙区'], ['Dairy','乳品区'], ['Fresh','生鲜区'],
  ['Snacks','零食饮料区'], ['Home','日用品区'], ['Frozen','冷冻区'], ['Pantry','粮油区']
]
export const GOODS = [
  ['Strawberry','草莓','🍓',0], ['Toast','吐司','🍞',1], ['Milk','牛奶','🥛',2],
  ['Steak','鲜肉','🥩',3], ['Chips','薯片','🍟',4], ['Tissue','纸品','🧻',5],
  ['Green apple','青苹果','🍏',0], ['Pear','甜梨','🍐',0], ['Apple','红苹果','🍎',0],
  ['Orange','鲜橙','🍊',0], ['Dumplings','速冻水饺','🥟',6], ['Ice pop','冰棒','🍧',6],
  ['Mint ice cream','薄荷冰淇淋','🍨',6], ['Berry ice cream','草莓冰淇淋','🍦',6],
  ['Soda','饮料','🥤',4], ['Cookie','曲奇','🍪',4], ['Donut','甜甜圈','🍩',1],
  ['Baguette','法棍','🥖',1], ['Croissant','牛角包','🥐',1], ['Greens','蔬菜','🥬',3],
  ['Fish','水产','🐟',3], ['Shampoo','洗护','🧴',5], ['Soap','清洁','🧼',5],
  ['Bowl','家居','🥣',5], ['Canned food','罐头','🥫',7], ['Oil','食用油','🫗',7]
].map(([en,zh,icon,i]) => ({en,zh,icon,zone:areas[i][0],zoneZh:areas[i][1]}))
export const GOALS = GOODS.map((_,i)=>i<6 ? 2 : 0)

const clamp = (x,lo,hi) => Math.max(lo,Math.min(x,hi))
const axis = x => Number.isFinite(x) ? clamp(x,-1,1) : 0
const press = x => Number.isSafeInteger(x) && x>0 && x<=2147483647
const round = n => Math.round(n*1000)/1000
const bins = new Map()
const cell = (x,z) => Math.floor(x/3) + 64*Math.floor(z/3)
const fixtures = colliders.map(([x,z,w,h,yaw,item]) => {
  const box = {x,z,w,h,c:Math.cos(yaw),s:Math.sin(yaw),item}
  const r = Math.hypot(w,h)+1.55
  for(let i=Math.floor((x-r)/3);i<=Math.floor((x+r)/3);i++)
    for(let j=Math.floor((z-r)/3);j<=Math.floor((z+r)/3);j++){
      const k = i+64*j
      if(!bins.has(k)) bins.set(k,[])
      bins.get(k).push(box)
    }
  return box
})
const shelves = fixtures.filter(b=>b.item!==undefined)
const lanes = Array.from({length:6},(_,i)=>({x:3.8*i-.5,z:11.5}))
function lane(x,z) {
  if(z<9.5 || z>14.8) return
  return lanes.find(l=>Math.abs(l.x-x)<.8)
}

// Closest surface in fixture coordinates. A zero depth marks a circular display.
function edge(b,x,z) {
  const u=(x-b.x)*b.c-(z-b.z)*b.s, v=(x-b.x)*b.s+(z-b.z)*b.c
  if(!b.h){
    const len=Math.hypot(u,v)||1e-8
    return {d:len-b.w,x:u/len,z:v/len}
  }
  const dx=u-clamp(u,-b.w,b.w), dz=v-clamp(v,-b.h,b.h)
  const len=Math.hypot(dx,dz)
  if(len) return {d:len,x:dx/len,z:dz/len}
  const a=Math.abs(u)-b.w, c=Math.abs(v)-b.h
  return a>c ? {d:a,x:Math.sign(u)||1,z:0} : {d:c,x:0,z:Math.sign(v)||1}
}
function constrain(x,z,r) {
  for(const b of bins.get(cell(x,z))||[]){
    const e=edge(b,x,z)
    if(e.d<r) {
      x+=(e.x*b.c+e.z*b.s)*(r-e.d)
      z+=(e.z*b.c-e.x*b.s)*(r-e.d)
    }
  }
  return [x,z]
}
function pickup(x,z,fx=0,fz=0) {
  let best=Infinity, found
  for(const b of bins.get(cell(x,z))||[]){
    if(b.item===undefined) continue
    const e=edge(b,x,z)
    if(e.d>1.35) continue
    const dx=e.x*b.c+e.z*b.s, dz=e.z*b.c-e.x*b.s
    const score=e.d+.12*(dx*fx+dz*fz)
    if(score<best){
      found={kind:'pick',item:b.item,x:x-e.d*dx,z:z-e.d*dz}
      best=score
    }
  }
  return found
}
export function nearby(p) {
  if(p.phase==='wait') return {kind:'take',x:-15.77,z:12.42}
  if(p.phase!=='shop') return {kind:'wait'}
  const at=lane(p.cx,p.cz)
  if(at && p.bag.length) return {kind:'scan',...at}
  if(p.bag.length>=10) return {kind:'full'}
  return pickup(p.cx,p.cz,p.cx-p.x,p.cz-p.z)||{kind:'none'}
}
function needed(p,item) {
  let n=p.left[item]
  if(!n) return 0
  for(const k of p.bag) if(k===item) n--
  return Math.max(n,0)
}
export function target(p) {
  if(p.phase==='wait') return {x:-15.77,z:12.42}
  let best=Infinity, dest
  if(p.bag.length<10 && p.phase==='shop') for(const b of shelves) {
    if(!needed(p,b.item)) continue
    const e=edge(b,p.cx,p.cz)
    if(e.d<best){
      best=e.d
      dest={item:b.item,x:p.cx-(e.x*b.c+e.z*b.s)*e.d,z:p.cz-(e.z*b.c-e.x*b.s)*e.d}
    }
  }
  return dest || {...lanes[clamp(Math.round((p.cx+.5)/3.8),0,5)]}
}

function start(i) {
  const x=-13.62+(i%2)*1.24,z=15.22+(i>>1)*1.84
  return {x,z,cx:x,cz:z-1.13,vx:0,vz:0,phase:'wait',bag:[],dash:0,cd:0,stun:0,shield:0,timer:0}
}
function racer(i,id='cpu'+i){
  return {i,id,score:0,lastD:0,lastE:0,left:[...GOALS],...start(i)}
}
export function createRound(n=1) {
  return {n,t:0,p:[0,1,2,3].map(i=>racer(i)),events:[],seq:0,column:0}
}
const cpu=p=>p.id==='cpu'+p.i
export function seat(g,ids) {
  const humans=[...new Set(ids)].filter(id=>typeof id==='string' && id.length && !/^cpu[0-3]$/.test(id)).slice(0,4)
  for(const p of g.p) if(!cpu(p) && !humans.includes(p.id)) g.p[p.i]=racer(p.i)
  for(const id of humans) if(!g.p.some(p=>p.id===id)) {
    const i=g.p.findIndex(cpu)
    if(i>=0) g.p[i]=racer(i,id)
  }
}

export function move(p,input,dt) {
  if(p.phase!=='shop') return
  for(const k of ['cd','dash','stun','shield']) p[k]=Math.max(0,p[k]-dt)
  let x=axis(input?.x), z=axis(input?.z)
  const len=Math.max(1,Math.hypot(x,z))
  x/=len; z/=len
  if(press(input?.d) && input.d>p.lastD) {
    p.lastD=input.d
    if(!p.cd && !p.stun) {
      p.dash=.20; p.cd=2.2
      const r=Math.hypot(x,z)
      if(r<.1){x=(p.cx-p.x)/1.13;z=(p.cz-p.z)/1.13}
      p.vx=x*14; p.vz=z*14
    }
  }
  if(!p.dash){
    const speed=p.stun ? 0 : cpu(p) ? 2.25+.24*p.i : 6
    const gain=Math.min(1,dt*(p.stun?6:22))
    p.vx+=(x*speed-p.vx)*gain
    p.vz+=(z*speed-p.vz)*gain
  }
  // Independent wheel and shopper contacts with a pivot at the shopper's hands.
  const heading=Math.atan2(p.cz-p.z,p.cx-p.x)
  const turn=Math.atan2(z,x)-heading
  const angle=heading+(p.stun || x*x+z*z<.01 ? 0 : clamp(Math.atan2(Math.sin(turn),Math.cos(turn)),-8*dt,8*dt))
  const mx=(p.x+p.cx)*.5+p.vx*dt, mz=(p.z+p.cz)*.5+p.vz*dt
  const ax=.565*Math.cos(angle), az=.565*Math.sin(angle)
  let [bx,bz]=constrain(mx-ax,mz-az,.32)
  let [cx,cz]=constrain(mx+ax,mz+az,.42)
  for(let i=0;i<3;i++){
    const dx=cx-bx,dz=cz-bz,length=Math.hypot(dx,dz)
    if(Math.abs(length-1.13)<.001 || !length) break
    const s=(length-1.13)*.5/length
    ;[bx,bz]=constrain(bx+dx*s,bz+dz*s,.32)
    ;[cx,cz]=constrain(cx-dx*s,cz-dz*s,.42)
  }
  p.x=round(bx);p.z=round(bz);p.cx=round(cx);p.cz=round(cz)
}

// Shared reverse distance fields keep AI route data out of the room snapshots.
const W=151, H=111, scale=.4
const gx=i=>(i%W-75)*scale, gz=i=>(Math.floor(i/W)-55)*scale
const grid=(x,z)=>Math.round(x/scale+75)+Math.round(z/scale+55)*W
const dirs=[1,-1,W,-W,W+1,W-1,1-W,-1-W]
let paths
function routes() {
  const free=new Uint8Array(W*H), fields=Array.from({length:7},()=>new Int16Array(W*H).fill(30000))
  for(let i=0;i<free.length;i++) {
    const x=gx(i),z=gz(i)
    if(Math.abs(x)>28 || Math.abs(z)>21 || bins.get(cell(x,z))?.some(b=>edge(b,x,z).d<.55)) continue
    free[i]=1
    const a=pickup(x,z)
    if(a && a.item<6) fields[a.item][i]=0
    if(lane(x,z)) fields[6][i]=0
  }
  const q=new Uint16Array(free.length)
  for(const field of fields){
    let head=0, tail=0
    for(let i=0;i<free.length;i++) if(field[i]===0) q[tail++]=i
    while(head<tail){
      const i=q[head++]
      for(const d of dirs) if(free[i+d] && field[i+d]===30000) {
        field[i+d]=field[i]+1
        q[tail++]=i+d
      }
    }
  }
  return fields
}
function bot(g,p) {
  const tap={e:p.lastE+1}
  if(p.phase==='wait') return g.t>.75+p.i*.53 && !p.timer ? tap : {}
  if(p.phase!=='shop' || p.timer) return {}
  const a=nearby(p)
  let checkout=p.bag.length>=10 || g.t>82
  const useful=GOALS.flatMap((qty,i)=>qty && needed(p,i)?[i]:[])
  if(!useful.length) checkout=true
  if(checkout && !p.bag.length) checkout=false
  if((a.kind==='scan' && checkout) || (!checkout && a.kind==='pick' && useful.includes(a.item))) return tap
  paths??=routes()
  const at=grid(p.cx,p.cz)
  let best=Infinity, dx=0,dz=0
  for(const k of checkout ? [6] : useful) {
    const field=paths[k]
    for(let x=-2;x<=2;x++) for(let z=-2;z<=2;z++) {
      const i=at+x+z*W
      if(field[i]>=30000) continue
      const vx=gx(i)-p.cx,vz=gz(i)-p.cz
      const cost=field[i]+.3*Math.hypot(vx,vz) + ((k+p.i)%3)*1.15 - (k===[4,0,1,5][p.i] ? 14 : 0)
      if(cost<best){ best=cost;dx=vx;dz=vz }
    }
  }
  const speed=Math.hypot(dx,dz)||1
  const rival=g.p.some(q=>p!==q && q.phase==='shop' && q.bag.length && Math.hypot(q.cx-p.cx,q.cz-p.cz)<1.8)
  return {x:dx/speed,z:dz/speed,d:rival && !p.cd ? p.lastD+1 : 0}
}
function event(g,p,kind,val) {
  g.events.push({id:++g.seq,i:p.i,kind,val,x:p.cx,z:p.cz,t:round(g.t)})
  if(g.events.length>12) g.events.shift()
}
function collide(g,p) {
  if(p.dash<=0 || p.cz>7) return
  for(const q of g.p) {
    if(q===p || q.phase!=='shop' || q.shield || Math.hypot(q.cx-p.cx,q.cz-p.cz)>1.45) continue
    q.stun=.27;q.shield=1.8;q.dash=0
    q.vx=p.vx*.64;q.vz=p.vz*.64
    const index=q.bag.findIndex(k=>needed(p,k))
    if(index>=0 && p.bag.length<10) {
      const [item]=q.bag.splice(index,1)
      p.bag.push(item)
      event(g,p,'steal',item)
    } else event(g,p,'bump',q.i)
    p.dash=0
    break
  }
}
function interact(g,p) {
  const a=nearby(p)
  if(a.kind==='take'){
    p.phase='shop'
    p.shield=1.2
    event(g,p,'take',g.column)
    g.column=(g.column+1)%3
  } else if(a.kind==='pick') {
    p.bag.push(a.item)
    p.timer=cpu(p) ? .40 : .06
    event(g,p,'pick',a.item)
  } else if(a.kind==='scan') {
    p.phase='scan';p.timer=.25;p.dash=0;p.vx=p.vz=0
  }
}
function scan(g,p) {
  const item=p.bag.shift()
  if(p.left[item]>0){
    p.left[item]--;p.score+=100
    event(g,p,'scan',item)
  } else event(g,p,'return',item)
  p.timer=.28
  if(!p.bag.length){
    if(!p.left.some(Boolean)){
      p.score+=500
      event(g,p,'complete',500)
      p.left=[...GOALS]
    }
    Object.assign(p,start(p.i))
    if(cpu(p)) p.timer=1.2
  }
}
export function step(g,inputs,dt) {
  if(g.t>=DURATION || !Number.isFinite(dt) || dt<=0) return
  dt=Math.min(dt,1/30,DURATION-g.t)
  g.t=Math.min(DURATION,g.t+dt)
  if(g.t>DURATION-1e-8) g.t=DURATION
  while(g.events.length && g.events[0].t<g.t-1) g.events.shift()
  for(const p of g.p) {
    p.timer=Math.max(0,p.timer-dt)
    const input=cpu(p) ? bot(g,p) : inputs.get(p.id)
    if(p.phase==='scan') {
      if(!p.timer) scan(g,p)
      if(press(input?.e)) p.lastE=Math.max(p.lastE,input.e)
      continue
    }
    move(p,input,dt)
    collide(g,p)
    if(press(input?.e) && input.e>p.lastE) {
      p.lastE=input.e
      if(!p.timer && !p.stun) interact(g,p)
    }
  }
}
