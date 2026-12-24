// Browser transport only. Godot owns the round, lobby, input and rendering.
globalThis.PipMartBridge = (() => {
  const boards = ['bakery-wins', 'market-points', 'ring-time']
  let client, config, room, run, background, timer, retry, lastTick, generation = 0
  let inbox = []
  let modal = '', inviteText = '', manual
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
    clearTimeout(retry)
    const old = room
    room = run = null
    inbox = []
    old?.leave()
  }
  async function join(code, skin = 0) {
    leave()
    const key = generation
    try {
      const api = await getClient()
      if (key !== generation) return
      // A failed first handshake has no room handle to cancel an SDK retry.
      const opts = { stateThrottleMs:50, autoReconnect:false, initialPlayerState:{x:0,z:0,e:0,d:0,f:0,skin} }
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
      let delay = 1000
      r.onStatusChange(status => {
        if (room !== r) return
        if (status === 'connected') delay = 1000
        if (status === 'disconnected') {
          clearTimeout(retry)
          retry = setTimeout(() => {
            if (room === r) r.connect().catch(() => {}) // close schedules the next attempt
          }, delay)
          delay = Math.min(delay * 2, 8000)
        }
        inbox.push({type:'status',status})
      })
    } catch {
      if (key === generation) inbox.push({type:'status',status:'failed'})
    }
  }
  async function post(data) {
    const ticket = run
    const {n, board, elapsed_ms: ms} = data
    let score = data.score
    if (!ticket || ticket.n !== n || ticket.board !== board ||
        !Number.isSafeInteger(score) || score < 0 || !Number.isSafeInteger(ms) || ms <= 0) return
    if (board === 'bakery-wins' && (score !== 1 || ms > 90000)) return
    if (board === 'market-points' && ms !== 240000) return
    if (board === 'ring-time' && (!score || score + ms !== 86400001)) return
    run = null
    const key = generation
    let ok = false
    try {
      const metadata = {room:room?.roomCode || 'solo',round:n,elapsedMs:ms}
      const runToken = await ticket.token
      if (runToken) {
        if (board === 'bakery-wins') {
          // The service keeps the best score. myEntry also covers players outside the top 100.
          const {entries,myEntry} = await client.leaderboards.getTop(board,{scope:'all',limit:100})
          const best = myEntry ?? entries.find(e => e.isCurrentPlayer)
          if (best && (!Number.isSafeInteger(best.score) || best.score < 0)) throw Error('Invalid finish count')
          score += best?.score ?? 0
        }
        const result = await client.leaderboards.submit(board,score,{metadata,runToken})
        ok = result.accepted && !result.flagged
      }
    } catch {}
    if (key === generation) inbox.push({type:'posted',board,ok})
  }
  async function top(board) {
    try {
      const api = await getClient()
      const {entries} = await api.leaderboards.getTop(board,{scope:'all',limit:100})
      inbox.push({type:'top',board,entries:entries.map(({playerId,displayName,score,isCurrentPlayer})=>
        ({playerId,displayName,score,isCurrentPlayer}))})
    } catch { inbox.push({type:'top',board,entries:[],failed:true}) }
  }
  function dialog(kind, text) {
    modal = kind
    inviteText = text
    manual?.remove()
    manual = null
  }
  async function copy(text, code) {
    // The hosted iframe may not be granted clipboard-write. A real selection
    // also works in browsers that only allow copying during user activation.
    manual?.remove()
    const field = document.createElement('input')
    field.readOnly = true
    field.value = text
    field.style.cssText = 'position:fixed;left:5%;top:42%;width:90%;box-sizing:border-box;padding:14px;font-size:18px;z-index:9999;opacity:0'
    const focus = document.activeElement
    document.body.append(field)
    field.focus()
    field.select()
    field.setSelectionRange(0, text.length)
    let ok = false
    try { ok = document.execCommand('copy') } catch {}
    field.remove()
    focus?.focus()
    if (!ok) {
      try { await navigator.clipboard.writeText(text); ok = true } catch {}
    }
    if (modal !== 'invite') return
    if (!ok) {
      manual = field
      field.style.opacity = '1'
      document.body.append(field)
      field.focus()
      field.select()
      field.onblur = () => field.remove()
    }
    inbox.push({type:'copied',ok,code})
  }
  window.addEventListener('keydown', e => {
    if (!(e.ctrlKey || e.metaKey) || e.altKey || e.target === manual) return
    if (modal === 'invite' && e.key.toLowerCase() === 'c') {
      e.preventDefault()
      e.stopImmediatePropagation()
      copy(inviteText,false)
    } else if (modal === 'join' && e.key.toLowerCase() === 'v') {
      e.stopImmediatePropagation() // let the browser deliver its native paste event
    }
  },true)
  window.addEventListener('paste', e => {
    if (modal !== 'join' || !e.clipboardData) return
    e.preventDefault()
    e.stopImmediatePropagation()
    inbox.push({type:'paste',text:e.clipboardData.getData('text/plain').slice(0,512)})
  },true)
  window.addEventListener('pagehide',leave)
  window.addEventListener('pageshow',e=>{if(e.persisted)location.reload()})
  return {
    init(json, onBackgroundTick) {
      config = JSON.parse(json)
      background = onBackgroundTick
      window.iuiu?.channel?.lifecycle?.gameReady?.()
      return JSON.stringify({lang:params.get('lang')||navigator.language,code:params.has('practice')?'':invitation()})
    },
    link, dialog, copy,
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
        case 'join': join(data.code,data.skin); break
        case 'leave': leave(); break
        case 'input': room?.setMyState(data); break
        case 'frame': if (room?.isHost) room.emit('frame',data); break
        case 'run':
          if (boards.includes(data.board)) {
            run = {n:data.n,board:data.board,
              token:getClient().then(api=>api.leaderboards.startRun(data.board)).then(r=>r.token).catch(()=>null)}
          }
          break
        case 'submit': post(data); break
        case 'top': if (boards.includes(data.board)) top(data.board); break
      }
    }
  }
})()
