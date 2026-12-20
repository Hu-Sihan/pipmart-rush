import { createWorld } from './world.js'
import { createFallback } from './fallback.js'
import { createSession } from './room.js'
import { GOODS, GOALS, DURATION, nearby, target } from './game.js'
import { grocery, svg, mascot } from './icons.js'

const $ = selector => document.querySelector(selector)
const params = new URLSearchParams(location.search)
const zh = (params.get('lang') || navigator.language).startsWith('zh')
const tr = (en,cn) => zh ? cn : en
const product = i => zh ? GOODS[i].zh : GOODS[i].en
const colors=['#ed5442','#37a4fc','#ffb32b','#985ce4']
const panel = $('dialog'), inside=$('#inside')
const state = {ready:false,d:0,e:0}
let mode='', noteTimer, ctx, muted=false, stickX=0,stickZ=0, draw, seq=0, round=1, lastHUD=''
const keys=new Set()
const pressed=(a,b)=>Number(keys.has(a)||keys.has(b))
const input=()=>({...state,x:stickX+pressed('KeyD','ArrowRight')-pressed('KeyA','ArrowLeft'),z:stickZ+pressed('KeyS','ArrowDown')-pressed('KeyW','ArrowUp')})
const session=createSession({input,onNotice:(en,cn)=>notice(tr(en,cn)),onFinish:finish})
const label=p=>p.id===session.me.id?tr('You','你'):session.label(p)
document.documentElement.lang=zh?'zh-CN':'en'
$('#orange').innerHTML=mascot
$('#audio').innerHTML=svg('sound')
$('#audio').ariaLabel=tr('Sound','声音')
$('#ranks').innerHTML=svg('cup')
$('#ranks').ariaLabel=tr('Leaderboard','排行榜')
$('#share').innerHTML=svg('invite')+'<span>'+tr('Invite','邀请好友')+'</span>'
$('#share').ariaLabel=tr('Invite','邀请好友')
$('.tickethead h2').textContent=tr('Shopping list','采购清单')
$('.tickethead b').insertAdjacentHTML('afterbegin',svg('time'))
$('#wants').innerHTML=GOALS.map((n,i)=>n?'<div>'+grocery(i)+'<b>×'+n+'</b>'+product(i)+'</div>':'').join('')
$('#rules').textContent=tr('Race to scan all 12. Carts hold 10. Dash into rivals to steal their groceries!','90 秒抢齐 12 件，每车限装 10 件。冲刺撞车可以抢走对手的商品！')
$('#play').textContent=tr('Opening store…','正在开店…')
const tags = colors.map(color=>{
  const el=document.createElement('div')
  el.className='tag'; el.style.setProperty('--c',color); $('#tags').append(el)
  return el
})
function notice(message){
  const node=$('#note')
  node.textContent=message;node.hidden=false
  clearTimeout(noteTimer)
  noteTimer=setTimeout(()=>node.hidden=true,1750)
}
function wake(){
  try { ctx??=new AudioContext(); if(ctx.state==='suspended')ctx.resume() } catch {}
}
function tone(f,d=.09,delay=0){
  if(muted||!ctx)return
  const o=ctx.createOscillator(), v=ctx.createGain(), t=ctx.currentTime+delay
  o.type='triangle';o.frequency.value=f
  v.gain.setValueAtTime(.1,t);v.gain.exponentialRampToValueAtTime(.0001,t+d)
  o.connect(v);v.connect(ctx.destination);o.start(t);o.stop(t+d)
}
function clear(){
  stickX=stickZ=0;keys.clear();$('#pad i').style.transform=''
}
function run(){
  if($('#play').disabled||state.ready)return
  wake();tone(494,.1);tone(740,.18,.08)
  $('#menu').hidden=true;$('#hud').hidden=false;document.body.classList.remove('intro')
  state.ready=true
  state.e++
}
function action(){
  if(!state.ready||panel.open)return
  state.e++;wake()
}
function dash(){
  if(!state.ready||panel.open||session.me.phase!=='shop')return
  state.d++
  if(!session.me.cd)tone(185,.14)
}
$('#play').onclick=run
$('#audio').onclick=()=>{
  muted=!muted;$('#audio').innerHTML=svg(muted?'mute':'sound');wake();tone(784)
}
$('#take').onclick=action
$('#dash').onclick=dash
window.addEventListener('blur',clear)
window.addEventListener('keydown',event=>{
  const k=event.code
  if(event.repeat||event.ctrlKey||event.metaKey||event.altKey)return
  if(panel.open){
    if(mode==='list'&&['Tab','KeyQ','KeyE'].includes(k)){ event.preventDefault();panel.close() }
    return
  }
  if(!state.ready){
    if(['Space','Enter','KeyE'].includes(k)){event.preventDefault();run()}
    return
  }
  if(!/^(Key[WASDEQ]|Tab|Arrow(Up|Down|Left|Right)|Space|Shift(Left|Right))$/.test(k))return
  event.preventDefault()
  if(k==='KeyQ'||k==='Tab')list()
  else if(k==='KeyE')action()
  else if(k==='Space'||k.startsWith('Shift'))dash()
  else keys.add(k)
})
window.addEventListener('keyup',e=>keys.delete(e.code))
function joystick(el){
  let id,x,z
  function move(e){
    if(e.pointerId!==id)return
    const dx=e.clientX-x, dz=e.clientY-z, r=Math.max(28,Math.hypot(dx,dz))
    stickX=dx/r;stickZ=dz/r
    $('#pad i').style.transform='translate('+stickX*22+'px,'+stickZ*22+'px)'
  }
  el.onpointerdown=e=>{
    if(!state.ready||id!=null)return
    const box=el.getBoundingClientRect()
    x=el.id==='pad'?box.left+box.width/2:e.clientX
    z=el.id==='pad'?box.top+box.height/2:e.clientY
    id=e.pointerId;el.setPointerCapture(id);move(e)
  }
  el.onpointermove=move
  el.onlostpointercapture=e=>{if(e.pointerId===id){id=null;clear()}}
}
joystick($('#pad'))

function show(kind,title,close=tr('Back','返回')){
  clear();mode=kind
  $('dialog h2').textContent=title;inside.replaceChildren();$('#close').textContent=close
  if(!panel.open)panel.showModal()
}
function add(tag,text,parent=inside){
  const el=document.createElement(tag);el.textContent=text;parent.append(el);return el
}
function line(text,score){
  const el=add('div','');el.className='line';add('span',text,el);add('b',score,el)
  return el
}
$('#close').onclick=()=>panel.close()
panel.onclose=()=>{
  if(mode==='finish'&&session.offline)session.replay()
  mode=''
}
function list(){
  show('list',tr('Shopping list','采购清单'))
  const p=session.me
  GOALS.forEach((n,i)=>{
    if(!n)return
    const have=p.bag.filter(k=>k===i).length
    const row=line(product(i),n-p.left[i]+'/'+n)
    row.insertAdjacentHTML('afterbegin',grocery(i))
    add('small',zh?GOODS[i].zoneZh:GOODS[i].zone,row)
    add('b',have?'+'+have:'–',row).style.color=have>p.left[i]?'#c84132':'#12855b'
  })
  add('p',tr('Scanned / goal · + in cart. Extras get sent back. Finish the list for +500!','已结 / 目标 · + 表示车内。多拿的会退回，买齐整张清单奖励 500 分！'))
}
$('#list').onclick=list
function invite(){
  if(!session.link||!session.online){
    notice(tr('Joining room…','正在加入房间…')); if(session.offline)session.reconnect()
    return
  }
  show('invite',tr('Room ','房间 ')+session.code)
  add('p',tr('Share this link. Friends join as guests.','把链接发给朋友，点开就能一起玩。'))
  const field=add('input','');field.readOnly=true;field.value=session.link;field.onclick=()=>field.select()
  const copy=add('button',tr('Copy invite link','复制邀请链接'));copy.className='mint'
  copy.onclick=async()=>{
    try{await navigator.clipboard.writeText(field.value)}
    catch{field.select();if(!document.execCommand('copy'))return}
    copy.textContent=tr('Link copied!','已复制！')
  }
  copy.focus()
}
$('#share').onclick=$('#room').onclick=invite
$('#ranks').onclick=async()=>{
  show('ranks',tr('Top shoppers','全球排行榜'));add('p','…')
  try{
    const entries=await session.top()
    if(mode!=='ranks')return
    inside.replaceChildren()
    entries.slice(0,9).forEach((e,i)=>line((i+1)+'.  '+e.displayName,e.score))
    if(!entries.length)add('p',tr('Set the first high score!','来创造第一个纪录！'))
  }catch{if(mode==='ranks')inside.textContent=tr('Scores unavailable offline.','离线时无法查看榜单。')}
}
async function finish({score,ranking,posted}){
  if(!state.ready)return
  show('finish',ranking[0].id===session.me.id&&score>0?tr('You win!','你赢了！'):tr('Time’s up!','时间到！'),session.offline?tr('Play again','再来一局'):tr('OK','确定'))
  ranking.forEach((p,i)=>line((i+1)+'.  '+label(p),p.score))
  const msg=add('p',session.offline?tr('Practice round','离线练习'):tr('Next race in 8 seconds','8 秒后下一局'))
  tone(523,.21);tone(659,.2,.14);tone(784,.31,.29)
  if(await posted)msg.textContent+=tr(' · Score saved',' · 成绩已上传')
}
function events(g,p){
  for(const ev of g.events){
    if(ev.id<=seq||ev.i!==p.i)continue
    if(ev.kind==='pick'){tone(620+ev.val*20);notice('+1  '+product(ev.val))}
    if(ev.kind==='scan'){tone(1150);notice(product(ev.val)+'  +100')}
    if(ev.kind==='return'){tone(194);notice(tr('Returned · ','退回 · ')+product(ev.val))}
    if(ev.kind==='steal'){tone(360);tone(720,.15,.07);notice(tr('Stole ','抢到 ')+product(ev.val))}
    if(ev.kind==='complete'){tone(990,.31);notice(tr('Full list! +500','清单完成！+500'))}
    if(ev.kind==='take')tone(450)
  }
  seq=g.seq
}
function updateHUD(g,p){
  const ready=session.online
  const text=ready?session.code+'   ·   '+session.players+'/4':session.offline?tr('Practice','离线练习'):tr('Connecting…','连接中…')
  if($('#room span').textContent!==text){$('#room span').textContent=text;$('#room').classList.toggle('live',ready)}
  if(!state.ready)return
  const time=Math.ceil(DURATION-g.t)
  const a=nearby(p),dest=target(p)
  const can=a.kind==='pick'||a.kind==='take'||a.kind==='scan'
  const checkout=dest.item===undefined
  const stamp=[time,a.kind,a.item,dest.item,Math.ceil(p.cd*10),p.bag.length,p.left.join(),...g.p.map(q=>label(q)+q.score)].join('|')
  if(lastHUD!==stamp){
    lastHUD=stamp
    $('#clock').innerHTML=svg('time')+Math.floor(time/60)+':'+String(time%60).padStart(2,'0')
    $('#clock').classList.toggle('hot',time<=10)
    $('#list').innerHTML=svg('list')+tr('List','清单')+' <b>'+(12-p.left.reduce((a,b)=>a+b,0))+'/12</b>'
    $('#load').innerHTML=svg('cart')+p.bag.length+'/10'
    const score=$('#scores');score.replaceChildren()
    for(const q of [...g.p].sort((a,b)=>b.score-a.score)){
      const row=add('div','',score);row.className=q===p?'self':''
      add('i','',row).style.background=colors[q.i];add('span',label(q),row);add('b',q.score,row)
    }
    let act=tr('Grab','拿取')
    if(a.kind==='pick')act=tr('Grab ','拿取 ')+product(a.item)
    if(a.kind==='take')act=tr('Take cart','取车')
    if(a.kind==='scan')act=tr('Checkout','结账')
    if(a.kind==='full')act=tr('Full','车已满')
    if(p.phase==='scan')act=tr('Scanning…','扫码中…')
    $('#take').innerHTML='<kbd>E</kbd>'+act
    $('#take').classList.toggle('idle',!can)
    $('#dash').innerHTML=svg('dash')+(p.cd>0?p.cd.toFixed(1):tr('Dash','冲刺'))+'<kbd>'+tr('Space','空格')+'</kbd>'
    $('#hint').textContent=p.phase==='wait'?tr('Get a fresh cart!','再取一辆车！'):p.phase==='scan'?tr('Checking your list…','正在核对清单…'):
      checkout?tr('Head to checkout','前往收银台'):tr('Find ','寻找 ')+product(dest.item)+' ×'+(p.left[dest.item]-p.bag.filter(i=>i===dest.item).length)
    if(p.phase==='shop'&&a.kind==='pick'&&p.bag.filter(k=>k===a.item).length>=p.left[a.item])
      $('#hint').textContent=tr('Extra · returned at checkout','超出清单 · 结账时退回')
  }
  for(const q of g.p){
    const t=tags[q.i],pt=draw.project(q.x,q.z,2.45)
    t.hidden=q===p||pt.x<26||pt.x>innerWidth-26||pt.y<64||pt.y>innerHeight-52
    if(!t.hidden){t.textContent=label(q);t.style.left=pt.x+'px';t.style.top=pt.y+'px'}
  }
  const pin=$('#arrow')
  pin.hidden=p.phase!=='shop'||a.kind==='scan'
  if(!pin.hidden){
    const pt=draw.project(dest.x,dest.z,1.6)
    const dx=pt.x-innerWidth/2,dy=pt.y-innerHeight/2
    const k=Math.min(1,(innerWidth*.5-65)/(Math.abs(dx)||1),(innerHeight*.5-104)/(Math.abs(dy)||1))
    pin.style.left=innerWidth/2+k*dx+'px';pin.style.top=innerHeight/2+k*dy+'px'
    if(pin.dataset.item!==String(dest.item)){
      pin.dataset.item=String(dest.item)
      pin.innerHTML=svg('arrow')+(checkout?svg('cart'):grocery(dest.item))
    }
    pin.firstChild.style.transform='rotate('+Math.atan2(dy,dx)+'rad)'
  }
}
let last=performance.now()
function frame(now){
  const dt=Math.min(1,(now-last)/1000);last=now
  session.tick(dt,now)
  const {g,me}=session
  if(round!==g.n){
    round=g.n;seq=state.d=state.e=0
    if(mode==='finish')panel.close()
  }
  draw(state.ready?g:{...g,intro:true},me,Math.min(.1,dt))
  updateHUD(g,me)
  if(state.ready)events(g,me)
  requestAnimationFrame(frame)
}
async function boot(){
  const connecting=session.start()
  let canvas=$('#world')
  try{
    if(params.has('flat'))throw Error('Canvas requested')
    draw=await createWorld(canvas,async()=>Uint8Array.from(atob($('#data').textContent),c=>c.charCodeAt(0)))
  }catch(e){
    console.warn('Using Canvas 2D:',e.message)
    const fresh=canvas.cloneNode(false);canvas.replaceWith(fresh);canvas=fresh
    draw=await createFallback(canvas)
  }
  $('#data').remove();joystick(canvas)
  frame(performance.now())
  $('#play').innerHTML=tr('Play now','开始抢购')+svg('arrow')
  $('#play').disabled=false
  await connecting
}
boot().catch(e=>{console.error(e);$('#play').disabled=false;$('#play').textContent=tr('Reload game','重新加载');$('#play').onclick=()=>location.reload()})
