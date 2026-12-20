import { createGameClient } from '@iuiu-game/sdk'
import config from './iuiu.config.json' with { type: 'json' }
import { createRound, seat, step, move, DURATION, GOALS } from './game.js'

const PLAY = 'https://11i.xyz/hu-sihan/pipmart-rush'
const ROOM = 'PipMart Rush'
const INTERVAL = 1000 / 12
const DT = 1 / 60
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms))
const MAX_SCORE = 50000
const idle = { x: 0, z: 0, d: 0, e: 0, ready: false }

function inviteCode(client) {
  const query = text => {
    const p = new URLSearchParams(text)
    return p.get('room') || p.get('iuiu_room') || p.get('roomCode')
  }
  let code = query(location.search) || window.iuiu?.channel?.context?.autoRoomCode ||
    window.IUIU_CONFIG?.roomCode || client.debug?.roomCode
  try { code ||= query(window.top.location.search) } catch {}
  try { code ||= query(new URL(document.referrer).search) } catch {}
  return /^[a-z0-9_-]{3,20}$/i.test(code || '') ? code.toUpperCase() : ''
}

function controls(state) {
  const axis = v => Number.isFinite(v) ? Math.max(-1, Math.min(1, v)) : 0
  const press = v => Number.isSafeInteger(v) && v > 0 ? v : 0
  return { x: axis(state.x), z: axis(state.z), d: press(state.d), e: press(state.e), ready: state.ready === true }
}

function validFrame(g) {
  return Number.isSafeInteger(g?.n) && g.n > 0 && Number.isFinite(g.t) && g.t >= 0 && g.t <= DURATION &&
    Number.isSafeInteger(g.seq) && [0,1,2].includes(g.column) &&
    Array.isArray(g.events) && g.events.length <= 16 &&
    g.events.every(e => Number.isSafeInteger(e?.id) && [e.x,e.z,e.t].every(Number.isFinite) && [0,1,2,3].includes(e.i)) &&
    Array.isArray(g.p) && g.p.length === 4 && new Set(g.p.map(p => p?.id)).size === 4 &&
    g.p.every((p,i) => p?.i === i && typeof p.id === 'string' && ['wait','shop','scan'].includes(p.phase) &&
      [p.x,p.z,p.cx,p.cz,p.vx,p.vz,p.cd,p.dash,p.stun,p.timer,p.shield].every(Number.isFinite) &&
      [p.lastD,p.lastE].every(Number.isSafeInteger) && Array.isArray(p.bag) && p.bag.length <= 10 &&
      p.bag.every(k => Number.isInteger(k) && k >= 0 && k < GOALS.length) &&
      Array.isArray(p.left) && p.left.length === GOALS.length &&
      p.left.every((v,k) => Number.isInteger(v) && v >= 0 && v <= GOALS[k]) &&
      Number.isSafeInteger(p.score) && p.score >= 0 && p.score <= MAX_SCORE && p.score % 100 === 0)
}

export function createSession({ input, onFinish, onNotice }) {
  let client, room, id = 'local', roster = [id], pending, reconnectTimer
  let current, previous, received, syncAt = 0, sendAt = 0, lag = 0, rest = 0
  let ticket, lastInput, finished = false, lastTick = performance.now()
  const states = new Map()
  const names = new Map()
  const s = {
    g: null, me: null, online: false, offline: false,
    get players() { return roster.length },
    get code() { return room?.roomCode || '' },
    get link() { return s.code ? PLAY + '?room=' + encodeURIComponent(s.code) : '' },
    label(p) { return names.get(p.id) || ['Mochi','Pip','Bao','Kiki'][p.i] },
    tick, start, reconnect: start,
    replay() { if (s.offline && finished) reset(s.g.n + 1) },
    async top() {
      if (!client) throw new Error('Offline')
      const { entries } = await client.leaderboards.getTop('global', { limit: 20 })
      return entries.filter(e => !/^VerifyBot-[AB]$/.test(e.displayName))
    }
  }
  function assign() {
    seat(s.g, roster)
    s.me = s.g.p.find(p => p.id === id)
  }
  function reset(n) {
    s.g = createRound(n)
    assign()
    states.clear()
    lastInput = null
    current = previous = ticket = null
    finished = false
    syncAt = sendAt = rest = lag = 0
  }
  reset(1)

  function practice() {
    clearTimeout(reconnectTimer)
    reconnectTimer = null
    const old = room
    room = null
    old?.leave()
    s.offline = true
    s.online = false
    id = 'local'
    roster = [id]
    names.clear()
    reset(1)
  }

  // Guests predict steering only. Accept scores, inventory and bot updates solely
  // in frames relayed with the current host's sender ID by the room service.
  function receive(g, sender) {
    if (!room || room.isHost || sender !== room.hostPlayerId || !validFrame(g)) return
    if (g.n < s.g.n || (g.n === s.g.n && g.t < s.g.t) || !g.p.some(p => p.id === id)) return
    if (g.n !== s.g.n) reset(g.n)
    previous = current
    current = g
    received = performance.now()
    const old = s.me
    s.g = { ...g, p: g.p.map(p => ({ ...p })) }
    s.me = s.g.p.find(p => p.id === id)
    if (previous && old.phase === s.me.phase && Math.hypot(old.x-s.me.x, old.z-s.me.z) < 1.6) {
      for (const k of ['x','z','cx','cz']) s.me[k] += (old[k] - s.me[k]) * 0.68
    }
  }

  function bind(r) {
    room = r
    id = r.myPlayerId
    roster = [id]
    reset(1)
    s.online = r.connected
    s.offline = false
    r.onPlayersChange(list => {
      if (room !== r) return
      const humans = list.filter(p => p.connected !== false && !p.isBot)
      const ids = humans.map(p => p.playerId)
      if (!ids.includes(id)) ids.push(id)
      states.clear()
      names.clear()
      for (const p of humans) {
        names.set(p.playerId, String(p.displayName || 'Guest').slice(0, 15))
        if (p.state?.n === s.g.n) states.set(p.playerId, controls(p.state))
      }
      if (roster.join() !== ids.join()) {
        roster = ids
        if (r.isHost) assign()
        syncAt = 0
      }
    })
    r.on('frame', receive)
    r.onHostChange((host, isMe) => {
      if (room !== r) return
      if (isMe) {
        // Discard interpolated poses on handoff. Resume the exact last frame.
        if (current) s.g = current
        assign()
        syncAt = 0
      }
      previous = current = null
    })
    r.onStatusChange(status => {
      if (room !== r) return
      s.online = status === 'connected'
      if (s.online) {
        clearTimeout(reconnectTimer)
        reconnectTimer = null
        sendAt = syncAt = 0
        lastInput = null
      } else if (!reconnectTimer) {
        onNotice('Reconnecting…', '正在重连…')
        reconnectTimer = setTimeout(() => {
          practice()
          onNotice('Offline practice', '已切换为离线练习')
        }, 15000)
      }
    })
  }

  async function enter(code) {
    const opts = { initialPlayerState: idle, stateThrottleMs: 50, autoReconnect: true }
    if (code) return client.rooms.join(code, opts)
    const list = await client.rooms.listPublic()
    const open = list.find(r => r.name === ROOM && r.playerCount > 0 && r.playerCount < 4 && r.maxPlayers === 4)
    if (open) {
      try { return await client.rooms.join(open.roomCode, opts) } catch {} // Another guest took the last seat.
    }
    return client.rooms.create({ name: ROOM, maxPlayers: 4, isPublic: true }, opts)
  }

  async function start() {
    if (pending || room) return
    if (!s.offline && new URLSearchParams(location.search).has('practice')) return practice()
    s.offline = false
    let code
    try {
      pending = true
      const initialSession = await Promise.race([Promise.resolve(window.iuiu?.getSession?.()).catch(() => null), sleep(1200)])
      client = createGameClient({ ...config, initialSession })
      code = inviteCode(client)
      const joining = enter(code)
      const joined = await Promise.race([joining, sleep(10000)])
      if (!joined) {
        joining.then(r => r.leave(), () => {})
        throw new Error('Timed out')
      }
      bind(joined)
    } catch {
      practice()
      if (code) onNotice('Invite unavailable · Practice', '邀请房间暂不可用 · 离线练习')
      else onNotice('Offline practice · Invite to retry', '离线练习 · 点邀请重连')
    } finally {
      pending = false
      window.iuiu?.channel?.lifecycle?.gameReady?.()
    }
  }

  async function post(score) {
    if (!s.online || !ticket || !Number.isSafeInteger(score) || score <= 0 || score % 100 || score > MAX_SCORE) return false
    const metadata = { room: s.code, round: s.g.n }
    try {
      const runToken = await ticket
      if (!runToken) return false
      const result = await client.leaderboards.submit('global', score, { runToken, metadata })
      return result.accepted && !result.flagged
    } catch { return false }
  }

  function tick(dt, now = performance.now()) {
    lastTick = now
    if (!s.online && !s.offline) return
    const local = controls(input())
    if (s.online && (now >= sendAt || !lastInput || local.x !== lastInput.x || local.z !== lastInput.z ||
        local.ready !== lastInput.ready || local.d !== lastInput.d || local.e !== lastInput.e)) {
      room.setMyState({ ...local, n: s.g.n })
      sendAt = now + 750
      lastInput = local
    }
    lag += Math.max(0, Math.min(dt, 1.5))
    if (s.offline || room.isHost) {
      states.set(id, local)
      const active = s.g.t > 0 || [...states.values()].some(a => a.ready)
      while (lag >= DT) {
        if (active && !finished) step(s.g, states, DT)
        lag -= DT
      }
      if (s.online && now >= syncAt) {
        room.emit('frame', s.g)
        syncAt = now + INTERVAL
      }
      if (s.online && finished && (rest += dt) >= 8) reset(s.g.n + 1)
    } else {
      while (lag >= DT) {
        if (current && s.g.t > 0 && !finished) move(s.me, local, DT)
        lag -= DT
      }
      if (previous) {
        const a = Math.min(1, Math.max(0, (now - received) / INTERVAL))
        for (const p of s.g.p) {
          const from = previous.p[p.i]
          if (p === s.me || from.id !== p.id || from.phase !== p.phase) continue
          for (const k of ['x','z','cx','cz']) p[k] = from[k] * (1-a) + current.p[p.i][k] * a
        }
      }
    }
    if (s.online && !ticket && local.ready && s.g.t > 0 && s.g.t < DURATION - 3) {
      ticket = client.leaderboards.startRun('global').then(run => run.token).catch(() => null)
    }
    if (!finished && s.g.t >= DURATION) {
      finished = true
      const score = s.me.score
      onFinish({ score, posted: post(score), ranking: s.g.p.slice().sort((a,b) => b.score - a.score) })
    }
  }

  // Keep the host simulating when sharing an invite backgrounds the tab.
  setInterval(() => {
    const now = performance.now()
    if (document.hidden && s.online && room?.isHost && now - lastTick > 80) tick((now - lastTick) / 1000, now)
  }, 100)
  window.addEventListener('pagehide', () => room?.leave())
  window.addEventListener('pageshow', e => { if (e.persisted) location.reload() })
  return s
}
