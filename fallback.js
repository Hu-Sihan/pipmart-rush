import {colliders} from './map.js'
import {GOODS} from './game.js'
import {grocery,mascot} from './icons.js'

const ink='#153f44',cream='#fff8e7',red='#ed5442'
const colors=[red,'#37a4fc','#ffb32b','#985ce4']
const tint=['#e34356','#de8748','#4baff2','#e76858','#fc9145','#9486cb','#9dbd4b','#b3cc4b',
  '#de4740','#ffa327','#399fb2','#9879c4','#3ab9ab','#ed7392','#e04238','#c6894c','#de7193',
  '#c4865a','#c88752','#53a854','#449dc8','#8977d2','#4ea68a','#7ca5d5','#ca6744','#fcaa25']
const U=32

// Bake the store once on devices without hardware acceleration.
export async function createFallback(canvas,asset){
  const ctx=canvas.getContext('2d')
  const art=await Promise.all([...Array.from({length:6},(_,i)=>grocery(i)),mascot].map(async s=>{
    const im=new Image()
    if(!s.includes('xmlns'))s=s.replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" ')
    im.src='data:image/svg+xml,'+encodeURIComponent(s)
    try{await im.decode();return im}catch{return null}
  }))
  const floor=document.createElement('canvas')
  floor.width=60*U;floor.height=46*U
  let c=floor.getContext('2d')
  c.translate(30*U,23*U);c.scale(U,U)
  function dot(x,z,r,color){
    c.fillStyle=color;c.beginPath();c.arc(x,z,r,0,2*Math.PI);c.fill()
  }
  function box(x,z,w,h,color,r=.10){
    c.fillStyle=color;c.beginPath()
    if(c.roundRect)c.roundRect(x-w/2,z-h/2,w,h,r)
    else c.rect(x-w/2,z-h/2,w,h)
    c.fill()
  }
  function label(text,x,z,size,color=cream){
    c.save();c.translate(x,z);c.scale(size/48,size/48)
    c.textAlign='center';c.textBaseline='middle';c.font='900 48px Arial, sans-serif';c.fillStyle=color
    c.fillText(text,0,0);c.restore()
  }
  function item(id,x,z,w){
    if(id<6 && art[id])c.drawImage(art[id],x-w/2,z-w/2,w,w)
    else label(GOODS[id].icon,x,z,w*.82,ink)
  }
  function trolley(x,z,a,color,bag=[],scale=1){
    c.save();c.translate(x,z);c.scale(scale,scale);c.rotate(a)
    box(.02,.08,1.27,.88,'#13353e4d',.21)
    box(-.1,0,1.23,.76,ink)
    box(.09,0,1.15,.84,ink)
    box(.09,0,1.04,.73,color)
    box(.09,0,.94,.61,'#d7f4ed')
    for(let j=-2;j<=2;j++) box(.09+j*.18,0,.035,.6,'#87bbb9')
    for(let j=-1;j<=1;j++) box(.09,j*.18,.94,.032,'#87bbb9')
    box(-.65,0,.18,.97,ink);box(-.65,0,.10,.88,color)
    for(let j=0;j<bag.length;j++){
      const u=.09+(j%5-2)*.183,v=j<5?-.15:.15
      dot(u,v,.124,ink);dot(u,v,.093,tint[bag[j]])
      if(bag[j]<6&&art[bag[j]])c.drawImage(art[bag[j]],u-.112,v-.112,.224,.224)
    }
    c.restore()
  }
  // The 63 segments of the outer wall follow the exact same path as collisions.
  c.lineJoin='round'
  c.beginPath()
  for(const [x,z,w,,a] of colliders.slice(0,63)){
    c.lineTo(x-(w-.02)*Math.cos(a),z+(w-.02)*Math.sin(a))
  }
  c.closePath()
  c.save()
  c.shadowColor='#0d4b4b73'; c.shadowOffsetX=6; c.shadowOffsetY=18;c.shadowBlur=19
  c.lineWidth=1.13;c.strokeStyle=ink;c.stroke();c.restore()
  c.lineWidth=.88;c.strokeStyle='#31ac9d';c.stroke()
  c.lineWidth=.27;c.strokeStyle='#ffd15a';c.stroke()
  c.save();c.clip()
  c.fillStyle='#d1c3a4';c.fillRect(-30,-23,60,46)
  for(let i=-21;i<=21;i++)for(let j=-16;j<=16;j++){
    const x=i*1.4,z=j*1.4
    const pair=z < -15.4 ? ['#dbeae5','#c5deda'] : x<-12&&z<6 ? ['#f5f7c1','#e0efae']:
      x>12.5&&z<6 || z>14&&x>-5 ? ['#daeffa','#c5e5f0']:x<-10&&z>=8 ? ['#c3edd7','#d9f3d8']:['#fff6df','#fae6c7']
    box(x,z,1.388,1.388,pair[(i+j)&1],0)
  }
  c.restore()
  dot(-18,-4,4.57,'#bd7d44');dot(-18,-4,4.3,'#b2db81')
  for(let i=0;i<6;i++){
    const x=3.8*i-.5
    box(x,10,1.55,4,'#eaa18d7d')
    label('▼',x,10,.75,red)
    label('▼',x,10.56,.75,red)
  }
  box(-13,16.75,4.3,1.87,ink);box(-13,16.75,4,1.6,'#249887');label('IN',-13,16.75,1.04)
  box(11,19.86,4.4,1.87,ink);box(11,19.86,4,1.6,'#347dbd');label('OUT',11,19.86,1.04)
  for(const [x,z,w,h,a,id] of colliders.slice(63)){
    if(w===.7943)continue
    if(w===.7719){trolley(x,z,Math.PI/2,red);continue}
    if(!h){
      if(w===2.24){
        dot(x,z,w,'#53854a');dot(x,z-.16,w-.12,'#66ba51')
        if(art[6])c.drawImage(art[6],x-1.81,z-1.92,3.62,3.62)
        else label('🍊',x,z,3)
      }else if(id!==undefined){
        dot(x,z,w,ink);dot(x,z,w-.08,red);dot(x,z,w-.28,'#ffe895')
        for(let j=0;j<8;j++)item(id,x+.92*Math.cos(j*.7854),z+.92*Math.sin(j*.7854),.58)
        label('SALE',x,z,.42,red)
      }else if(w===.32){
        dot(x,z,w,ink);dot(x,z-.06,w-.07,red)
      }else{
        dot(x+.11,z+.14,w+.14,'#416b5580')
        dot(x,z,w+.11,'#298073');dot(x,z-.13,w,'#53ac5f');dot(x-.16,z-.28,w*.65,'#99cd55')
        if(x<-20)for(let j=-1;j<=1;j++)dot(x+j*.41,z+.08-j*j*.35,.133,red)
      }
      continue
    }
    c.save();c.translate(x,z);c.rotate(-a)
    box(.07,.08,w*2+.13,h*2+.13,'#44342245',.16)
    if(id!==undefined){
      const color=tint[id]
      box(0,0,w*2+.05,h*2+.05,ink,.16)
      box(0,0,w*2-.07,h*2-.07,color,.14)
      box(0,0,w*2-.27,h*2-.3,'#fff1d5')
      const n=Math.max(1,Math.floor(w*2/.69))
      for(let j=0;j<n;j++){
        c.save();c.translate((j-(n-1)*.5)*(2*w-.28)/n,0)
        c.rotate(a)
        item(id,0,0,Math.min(.83,2*w/n))
        c.restore()
      }
    }else if(h<=.16){
      box(0,0,w*2,h*2,ink,.06)
      box(0,-.02,w*2,h*1.15,z>6?red:'#37afa0',.05)
      for(let j=-1;j<=1;j++)dot(j*w,0,.125,'#f8ba4b')
    }else{
      box(0,0,w*2,h*2,ink)
      box(0,0,w*2-.13,h*2-.13,z<-15?'#eeb677':'#4ab9a9')
      box(0,0,w*2-.29,h*2-.29,z<-15?'#f9d6a3':cream)
    }
    c.restore()
  }
  for(let j=0;j<6;j++) {
    const x=.85+j*3.8
    box(x,12.54,.82,.89,ink);box(x,12.54,.67,.73,red)
    label(j+1,x,12.54,.49)
    box(x,13.48,.60,.46,ink);box(x,13.48,.45,.29,'#87f9cc')
  }
  box(-4.9,10,2.9,.99,ink);label('INFO',-4.9,10,.7)
  box(-2,-20.5,10,2.34,ink,.47);box(-2,-20.56,9.77,2.06,red,.42)
  label('PipMart',-2,-20.5,1.66)
  c=ctx
  function person(p,mine,t){
    const color=colors[p.i]
    const on=p.phase==='shop'||p.phase==='scan'
    const face=on?Math.atan2(p.cz-p.z,p.cx-p.x):Math.PI/2
    const wave=.11*Math.sin(t*14)*Math.min(1,Math.hypot(p.vx,p.vz))
    if(on)trolley(p.cx,p.cz,face,color,p.bag)
    c.save();c.translate(p.x,p.z)
    if(mine)dot(0,.03,.64,'#ffcc3d')
    dot(0,.03,.575,ink)
    dot(0,.03,.504,color)
    c.save();c.rotate(face)
    for(const d of [-1,1]){
      box(d*wave,d*.22,.48,.25,ink)
      box(.06+d*wave,d*.22,.35,.15,cream)
      box(.24,d*.343,.56,.27,ink)
      box(.24,d*.343,.47,.19,color)
      dot(.49,d*.343,.105,'#ffc38b')
    }
    if(p.dash>0)for(let j=-1;j<=1;j++)box(-.98,j*.24,.72-j*j*.26,.10,'#ffdf39')
    c.restore()
    c.translate(0,-.32-Math.abs(wave)*.53)
    dot(0,0,.49,ink);dot(0,0,.429,p.i===1?'#b5714e':'#ffcc96')
    dot(.08*Math.cos(face)-.148,.125,.047,ink);dot(.08*Math.cos(face)+.148,.125,.047,ink)
    box(0,-.24,.97,.57,ink,.27);box(0,-.247,.87,.47,color,.22)
    box(.088*Math.cos(face),-.045,.96,.16,ink,.08)
    box(.088*Math.cos(face),-.079,.88,.115,color,.06)
    dot(-.096,-.297,.112,cream)
    if(mine){label('▼',0,-1.03,.66,ink);label('▼',0,-1.03,.43,'#ffda31')}
    c.restore()
  }
  let cx=0,cz=0,size=1,ox=0,oz=0
  function draw(g,me,dt) {
    const w=canvas.clientWidth||innerWidth,h=canvas.clientHeight||innerHeight
    const ratio=Math.min(window.devicePixelRatio||1,1.6,1650/Math.max(w,h))
    if(canvas.width!==Math.round(w*ratio)||canvas.height!==Math.round(h*ratio)){
      canvas.width=Math.round(w*ratio);canvas.height=Math.round(h*ratio)
    }
    const intro=g.intro,wide=w/h>1.12,entering=me.phase==='wait'
    const x=intro?0:me.x-(entering?1:0),z=intro?0:me.z-(entering?3.2:.25)
    const ease=intro||Math.hypot(x-cx,z-cz)>12 ? 1:1-Math.exp(-10*dt)
    cx+=(x-cx)*ease;cz+=(z-cz)*ease
    size=intro?Math.min(w/(wide?90:61),h/44):Math.min(w/13,h/16)
    ox=w*(wide&&intro?.668:.5)-cx*size
    oz=h*.5-cz*size*.88
    c.setTransform(ratio,0,0,ratio,0,0)
    c.fillStyle='#81c4bf';c.fillRect(0,0,w,h)
    c.translate(ox,oz);c.scale(size,size*.88)
    c.drawImage(floor,-30,-23,60,46)
    for(let i=0;i<3;i++){
      const ev=g.events.find(e=>e.kind==='take'&&e.val===i)
      const f=ev?Math.min(1,(g.t-ev.t)*2.6):1
      for(let j=0;j<2;j++)trolley(-18.523+i*1.377,12.42-2.09*(j+1-f),-Math.PI/2,red,[],j?Math.max(.01,f):1)
    }
    for(const p of g.p)if(p.i!==me.i)person(p,false,g.t)
    person(me,!intro,g.t)
  }
  draw.project=(x,z,y=1)=>({x:ox+size*x,y:oz+size*(.88*z-y*.45)})
  return draw
}
