// Browser transport only. Godot owns the round, lobby, input and rendering.
globalThis.PipMartBridge = (() => {
  let client, config, room, run, background, timer, lastTick, generation = 0
  let inbox = []
  const params = new URLSearchParams(location.search)
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname)
  const codeOf = p => p.get('room') || p.get('iuiu_room') || p.get('roomCode')
  function invitation() {
    let code = codeOf(params) || window.iuiu?.channel?.context?.autoRoomCode || window.IUIU_CONFIG?.roomCode
    try { code ||= codeOf(new URLSearchParams(window.top.location.search)) } catch {}
    try { code ||= codeOf(new URL(document.referrer).searchParams) } catch {}
    return /^[a-z0-9_-]{3,20}$/i.test(code || '') ? code.toUpperCase() : ''
  }
  function link(code) {
    const here = new URL(location.href)
    const hosted = /(^|\.)11i\.xyz$/.test(here.hostname) || (window.iuiu && !local)
    const url = hosted ? new URL('https://11i.xyz/hu-sihan/pipmart-rush') : here
    url.search = url.hash = ''
    url.searchParams.set('room', code)
    if (params.has('lang')) url.searchParams.set('lang', params.get('lang'))
    return url.href
  }
  async function getClient() {
    if (!client) {
      const initialSession = await Promise.race([
        Promise.resolve(window.iuiu?.getSession?.()).catch(() => null),
        new Promise(resolve => setTimeout(resolve, 1200))
      ])
      const opts = { ...config, initialSession }
      if (local && invitation() && !params.has('iuiu_slot')) {
        opts.storageNamespace = sessionStorage.pipmartGuest ||= crypto.randomUUID()
      }
      client = IuiuSDK.createGameClient(opts)
    }
    return client
  }
  function leave() {
    ++generation
    clearInterval(timer)
    const old = room
    room = run = null
    inbox = []
    old?.leave()
  }
  async function join(code) {
    leave()
    const key = generation
    try {
      const api = await getClient()
      if (key !== generation) return
      const opts = { stateThrottleMs:50, autoReconnect:true, initialPlayerState:{x:0,z:0,e:0,d:0,f:0} }
      const r = code ? await api.rooms.join(code, opts)
        : await api.rooms.create({name:'PipMart Rush',maxPlayers:4,isPublic:false},opts)
      if (key !== generation) return r.leave()
      room = r
      // A hidden tab may not get animation frames while the host shares an invite.
      lastTick = performance.now()
      timer = setInterval(() => {
        const elapsed = performance.now() - lastTick
        if (document.hidden && r.isHost && elapsed > 80) background(Math.min(90, Math.round(elapsed * .06)))
      }, 100)
      function roster() {
        if (room !== r) return
        const members = r.players.filter(p => p.connected !== false && !p.isBot)
          .map(p => ({id:p.playerId, name:String(p.displayName || 'Guest').slice(0,15), state:p.state || {}}))
        inbox.push({type:'room',code:r.roomCode,me:r.myPlayerId,host:r.hostPlayerId,members})
      }
      r.onPlayersChange(roster)
      r.onHostChange(roster)
      r.on('frame',(g,sender) => {
        if (room === r && !r.isHost && sender === r.hostPlayerId) inbox.push({type:'frame',sender,g})
      })
      r.onStatusChange(status => {
        if (room === r) inbox.push({type:'status',status})
      })
    } catch {
      if (key === generation) inbox.push({type:'status',status:'failed'})
    }
  }
  async function post(data) {
    const ticket = run
    if (!ticket || ticket.n !== data.n || !room || !Number.isSafeInteger(data.score) ||
        data.score <= 0 || data.score > 50000 || data.score % 100 !== 0) return
    run = null
    const key = generation
    let ok = false
    try {
      const metadata = {room:room.roomCode,round:data.n}
      const runToken = await ticket.token
      if (runToken) {
        const result = await client.leaderboards.submit('global',data.score,{metadata,runToken})
        ok = result.accepted && !result.flagged
      }
    } catch {}
    if (key === generation) inbox.push({type:'posted',ok})
  }
  async function top() {
    try {
      const api = await getClient()
      const {entries} = await api.leaderboards.getTop('global',{limit:20})
      inbox.push({type:'top',entries:entries.filter(e => !/^VerifyBot-[AB]$/.test(e.displayName))
        .map(({displayName,score})=>({displayName,score}))})
    } catch { inbox.push({type:'top',entries:[],failed:true}) }
  }
  window.addEventListener('pagehide',leave)
  window.addEventListener('pageshow',e=>{if(e.persisted)location.reload()})
  return {
    init(json, onBackgroundTick) {
      config = JSON.parse(json)
      background = onBackgroundTick
      window.iuiu?.channel?.lifecycle?.gameReady?.()
      return JSON.stringify({lang:params.get('lang')||navigator.language,code:params.has('practice')?'':invitation()})
    },
    link,
    poll() {
      lastTick = performance.now()
      if (!inbox.length) return ''
      const batch = inbox
      inbox = []
      return JSON.stringify(batch)
    },
    send(action,json) {
      const data = JSON.parse(json)
      switch(action) {
        case 'join': join(data.code); break
        case 'leave': leave(); break
        case 'input': room?.setMyState(data); break
        case 'frame': if (room?.isHost) room.emit('frame',data); break
        case 'run': if (room) run={n:data.n,token:client.leaderboards.startRun('global').then(r=>r.token).catch(()=>null)}; break
        case 'submit': post(data); break
        case 'top': top(); break
      }
    }
  }
})()
