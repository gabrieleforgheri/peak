// The switchboard of "blue and green": `npm start`. It listens on the public port and starts two copies of the server
// (`server/index.ts`) from two checkouts of the repo, `.slots/blue` and `.slots/green`, on the same database. For every request it
// decides which one gets it (routing.ts) and forwards it with node:http, streaming. One of the two is "active" (stable), the other "new".
// The page Settings > Versions talks to `/api/release`, answered by the switchboard itself (the two versions never see it).
// To run a single version, as before, there is still `node server/index.ts` (`npm run server`).
//
// The switchboard runs from the main checkout while its children may be on older or newer code (from before December 2026, when all
// the names were Italian): roles are sent under both names, and `/api/rilascio` still answers (legacy.ts).

import { createServer, request as httpRequest, Agent, type IncomingMessage, type Server, type ServerResponse } from 'node:http'
import { spawn, execFile, type ChildProcess } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { createInterface } from 'node:readline'
import { DatabaseSync, type StatementSync } from 'node:sqlite'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { HttpError, cookies, readJson, sendJson } from './http.ts'
import { modernize, OLD_ROLE, OLD_SLOT, releaseFromOld } from './legacy.ts'
import { SLOTS, initialRelease, newSlot, other, parseRelease, parseUsers, percentOk, slotFor, type Release, type Slot, type Who } from './routing.ts'
import { HEARD_FROM } from '../common/onboarding.ts'
import { DEVICE_USER_SQL, SESSION_USER_SQL, hash } from './store.ts'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const TOKEN_CACHE_MS = 30_000
const HOUR = 3_600_000
const HEALTH_MS = 1500

export interface Options {
  /** The main checkout (the two worktrees are born from it, and fetches run in it). */
  root: string
  /** The usual data folder (`DATA_DIR`): database, keys and `release.json`. Absolute path. */
  dataDir: string
  env?: NodeJS.ProcessEnv
  /** Internal ports: blue, green, then the two portals. */
  basePort?: number
  slotDir?: (slot: Slot) => string
  /** What to launch for a version (the tests put a fake server). */
  command?: (slot: Slot, dir: string) => { cmd: string; args: string[] }
  /** Creates the folder of the version if it is missing (normally `git worktree add --detach`). */
  prepareSlot?: (slot: Slot, dir: string) => Promise<void>
  log?: (line: string) => void
  /** Once, when the active version answers: the commit of each (for the line that Wings looks for). */
  onActiveReady?: (commit: Record<Slot, string>) => void
}

interface Info { commit: string; subject: string }
interface Child {
  slot: Slot; dir: string; port: number; portalPort: number
  proc: ChildProcess | null; ready: boolean; wanted: boolean; startedAt: number; readyAt: number
  restarts: number; inARow: number; failures: number; timer: NodeJS.Timeout | null; stopped: Promise<void> | null; info: Info
}

/** Counts events per minute and tells how many in the last hour. */
class Counter {
  private perMinute = new Map<number, number>()
  add(now = Date.now()) {
    const m = Math.floor(now / 60_000)
    this.perMinute.set(m, (this.perMinute.get(m) ?? 0) + 1)
    for (const k of this.perMinute.keys()) if (k < m - 60) this.perMinute.delete(k)
  }
  lastHour(now = Date.now()): number {
    const m = Math.floor(now / 60_000)
    let n = 0
    for (const [k, v] of this.perMinute) if (k > m - 60) n += v
    return n
  }
}

const git = (cwd: string, ...args: string[]) => new Promise<string>((ok, no) => {
  execFile('git', args, { cwd, timeout: 120_000, maxBuffer: 4_000_000 }, (err, out, errOut) => (err ? no(new Error(`git ${args[0]}: ${(errOut || err.message).trim()}`)) : ok(out.trim())))
})

/** Creates the worktree detached at the HEAD of the main checkout, if the folder is missing. */
async function worktreeAdd(root: string, dir: string) {
  if (existsSync(join(dir, '.git'))) return
  mkdirSync(dirname(dir), { recursive: true })
  await git(root, 'worktree', 'prune')
  await git(root, 'worktree', 'add', '--detach', dir, 'HEAD')
}

export function createSwitchboard(o: Options) {
  const env = o.env ?? process.env
  const log = o.log ?? ((s: string) => console.log(s))
  const base = o.basePort ?? 3020
  const admins = new Set((env.PEAK_ADMIN ?? '').split(',').map((s) => s.trim().toLowerCase()).filter(Boolean))
  const file = join(o.dataDir, 'release.json')
  // the first release made `.slots/blu` and `.slots/verde`: where they exist they are the versions people are on, so they stay
  const dirOf = o.slotDir ?? ((s: Slot) => { const old = join(o.root, '.slots', OLD_SLOT[s]); return existsSync(old) ? old : join(o.root, '.slots', s) })
  const command = o.command ?? (() => ({ cmd: process.execPath, args: ['server/index.ts'] }))
  const prepare = o.prepareSlot ?? ((_s: Slot, dir: string) => worktreeAdd(o.root, dir))

  // ---- release state, on disk ----
  let release: Release = initialRelease()
  const read = (path: string) => JSON.parse(readFileSync(path, 'utf8')) as unknown
  try {
    const old = join(o.dataDir, 'rilascio.json')
    release = parseRelease(!existsSync(file) && existsSync(old) ? releaseFromOld(read(old)) : read(file))
  } catch { /* missing or broken: everybody on the active version */ }
  function save() {
    mkdirSync(o.dataDir, { recursive: true })
    const tmp = `${file}.${process.pid}.tmp`
    writeFileSync(tmp, JSON.stringify(release, null, 2))
    renameSync(tmp, file) // atomic: never half a file
  }

  // ---- the two versions ----
  const children: Record<Slot, Child> = Object.fromEntries(SLOTS.map((s, i) => [s, {
    slot: s, dir: dirOf(s), port: base + i, portalPort: base + 2 + i, proc: null, ready: false, wanted: false, startedAt: 0, readyAt: 0,
    restarts: 0, inARow: 0, failures: 0, timer: null, stopped: null, info: { commit: '', subject: '' },
  } satisfies Child])) as Record<Slot, Child>
  const roleOf = (s: Slot) => (s === release.active ? 'active' as const : 'new' as const)
  const up = (): Record<Slot, boolean> => ({ blue: children.blue.ready, green: children.green.ready })
  const errors5xx = { blue: new Counter(), green: new Counter() }
  const clientErrors = { blue: new Counter(), green: new Counter() }

  async function readInfo(f: Child) {
    try {
      const [commit, subject] = (await git(f.dir, 'log', '-1', '--format=%h%x00%s')).split('\0')
      f.info = { commit, subject }
      if (release.commit[f.slot] !== commit) { release.commit[f.slot] = commit; save() }
    } catch { /* not a repo (tests): stays empty */ }
  }

  function startChild(f: Child) {
    f.wanted = true
    if (f.proc) return
    const { cmd, args } = command(f.slot, f.dir)
    const proc = spawn(cmd, args, {
      cwd: f.dir, stdio: ['ignore', 'pipe', 'pipe', 'ipc'],
      env: {
        ...env, PORT: String(f.port), PORTAL_PORT: String(f.portalPort), DATA_DIR: o.dataDir,
        PEAK_SLOT: f.slot, PEAK_ROLE: roleOf(f.slot), PEAK_RUOLO: OLD_ROLE[roleOf(f.slot)],
      },
    })
    f.proc = proc
    f.ready = false
    f.failures = 0
    f.startedAt = Date.now()
    for (const stream of [proc.stdout!, proc.stderr!]) createInterface({ input: stream }).on('line', (l) => log(`[${f.slot}] ${l}`))
    f.stopped = new Promise<void>((ok) => {
      proc.on('exit', (code, signal) => {
        const lasted = Date.now() - f.startedAt
        f.proc = null
        f.ready = false
        ok()
        if (!f.wanted) return
        // it fell by itself: restart with a growing wait (reset if it had held for a minute)
        f.inARow = lasted > 60_000 ? 0 : f.inARow + 1
        f.restarts++
        const delay = Math.min(30_000, 1000 * 2 ** (f.inARow - 1))
        log(`[${f.slot}] stopped (${signal ?? code}), restarting in ${Math.round(delay / 1000)} s`)
        f.timer = setTimeout(() => { f.timer = null; if (f.wanted) startChild(f) }, delay)
      })
    })
    proc.on('error', (e) => log(`[${f.slot}] error: ${e.message}`))
    void readInfo(f)
  }

  async function stopChild(f: Child) {
    f.wanted = false
    if (f.timer) { clearTimeout(f.timer); f.timer = null }
    const p = f.proc
    if (!p) return
    const killer = setTimeout(() => p.kill('SIGKILL'), 8000)
    p.kill('SIGTERM')
    await f.stopped
    clearTimeout(killer)
  }

  const restartChild = async (f: Child) => { await stopChild(f); f.inARow = 0; startChild(f) }

  let announced = false
  async function announce() {
    announced = true
    await Promise.all(SLOTS.map((s) => readInfo(children[s])))
    o.onActiveReady?.({ blue: children.blue.info.commit || release.commit.blue || 'unknown', green: children.green.info.commit || release.commit.green || 'unknown' })
  }

  /** A child alive but not up yet: try /api/health. One that is up and fails to answer 3 times is marked down. */
  function checkHealth(f: Child) {
    if (!f.proc) return
    const req = httpRequest({ host: '127.0.0.1', port: f.port, path: '/api/health', timeout: 1200 }, (res) => {
      res.resume()
      if (res.statusCode === 200) {
        f.failures = 0
        if (!f.ready) { f.ready = true; f.readyAt = Date.now() }
        if (f.slot === release.active && !announced) void announce()
      } else fail(f)
    })
    req.on('error', () => fail(f))
    req.on('timeout', () => req.destroy())
    req.end()
  }
  const fail = (f: Child) => { if (f.ready && ++f.failures >= 3) f.ready = false }
  const healthTimer = setInterval(() => { for (const s of SLOTS) checkHealth(children[s]) }, HEALTH_MS)
  healthTimer.unref()

  // ---- who the user is (read only on the database) ----
  let ro: { db: DatabaseSync; session: StatementSync; device: StatementSync; users: StatementSync; heardFrom: StatementSync } | null = null
  const openRo = () => {
    if (ro) return ro
    const p = join(o.dataDir, 'peak.db')
    if (!existsSync(p)) return null
    try {
      const db = new DatabaseSync(p, { readOnly: true })
      db.exec('PRAGMA busy_timeout = 2000')
      ro = { db, session: db.prepare(SESSION_USER_SQL), device: db.prepare(DEVICE_USER_SQL), users: db.prepare("SELECT id, username FROM users WHERE username != ''"),
        // "How did you hear about us?" (11.6): everyone's answer is in the `heardFrom` setting; here only the counts, never who gave it
        heardFrom: db.prepare("SELECT json_extract(data, '$.value') AS v, COUNT(*) AS n FROM docs WHERE kind = 'setting' AND uuid = 'heardFrom' AND deleted = 0 GROUP BY v") }
    } catch { ro = null }
    return ro
  }
  const cache = new Map<string, { who: Who | null; until: number }>()
  /** Bearer or `peak` cookie, like the server's `auth.userOf` (same SQL and same hash); whoever is not recognised is `null`. */
  function identify(req: IncomingMessage, now = Date.now()): Who | null {
    const bearer = /^Bearer (.+)$/.exec(String(req.headers.authorization ?? ''))
    const token = bearer ? bearer[1] : cookies(req).peak
    if (!token) return null
    const key = (bearer ? 'b' : 'c') + token
    const hit = cache.get(key)
    if (hit && hit.until > now) return hit.who
    let who: Who | null = null
    try {
      const r = openRo()
      const row = r && (bearer ? r.device.get(hash(token)) : r.session.get(hash(token), now)) as { id: number; username: string } | undefined
      if (row) who = { id: Number(row.id), username: String(row.username) }
    } catch { ro = null /* database busy or being replaced: try again next time */ }
    if (cache.size > 5000) cache.clear()
    cache.set(key, { who, until: now + TOKEN_CACHE_MS })
    return who
  }

  // ---- forwarding ----
  const agent = new Agent({ keepAlive: true, maxSockets: 256 })
  const SKIP = new Set(['connection', 'keep-alive'])

  function forward(req: IncomingMessage, res: ServerResponse, slot: Slot, port: (f: Child) => number, retry?: Slot) {
    const f = children[slot]
    const headers = { ...req.headers }
    if (!headers['x-forwarded-for'] && req.socket.remoteAddress) headers['x-forwarded-for'] = req.socket.remoteAddress
    const up = httpRequest({ host: '127.0.0.1', port: port(f), method: req.method, path: req.url, headers, agent }, (ur) => {
      const status = ur.statusCode ?? 502
      // a page loaded from one version asks for its assets (hash in the name) when the user has already moved to the other: try there
      if (retry && status === 404 && req.method === 'GET' && (req.url ?? '').startsWith('/assets/')) { ur.resume(); return forward(req, res, retry, port) }
      if (status >= 500) errors5xx[slot].add()
      if (req.method === 'POST' && /^\/api\/(client-error|errore)(\?|$)/.test(req.url ?? '')) clientErrors[slot].add()
      const out: Record<string, string | string[] | undefined> = { 'x-peak-slot': slot }
      for (const [k, v] of Object.entries(ur.headers)) if (!SKIP.has(k)) out[k] = v
      res.writeHead(status, out)
      ur.pipe(res)
      ur.on('error', () => res.destroy())
    })
    let gone = false // the client left halfway (lost network, closed page): not a fault of the version
    up.on('error', (e) => {
      if (gone) return
      f.ready = false // the next request goes to the other one until the health check sees it again
      errors5xx[slot].add()
      if (res.headersSent) return void res.destroy()
      sendJson(res, 502, { error: 'version not reachable' }, { 'x-peak-slot': slot })
      log(`forwarding to ${slot}: ${e.message}`)
    })
    res.on('close', () => { if (!res.writableFinished) { gone = true; up.destroy() } })
    up.flushHeaders() // without this nothing leaves until the body arrives: with a slow client the version closes the "idle" connection and looks down
    req.pipe(up)
  }

  // ---- control page: /api/release ----
  let busy = false
  const recentPosts: number[] = []
  let origin: (Info & { checkedAt: number }) | null = null

  const notFound = (res: ServerResponse) => sendJson(res, 404, { error: 'not found' })

  function statusJson() {
    const now = Date.now()
    const people = (() => { try { return (openRo()?.users.all() ?? []) as unknown as Who[] } catch { return [] } })()
    const per: Record<Slot, string[]> = { blue: [], green: [] }
    for (const p of people) per[slotFor(release, p, up()) ?? release.active].push(p.username)
    const slots = Object.fromEntries(SLOTS.map((s) => {
      const f = children[s]
      return [s, {
        role: roleOf(s), up: f.ready, commit: f.info.commit || release.commit[s], subject: f.info.subject,
        seconds: f.ready ? Math.round((now - f.readyAt) / 1000) : 0, restarts: f.restarts,
        errors5xx: errors5xx[s].lastHour(now), clientErrors: clientErrors[s].lastHour(now), users: per[s].length, names: per[s].sort(),
      }]
    }))
    return { active: release.active, new: newSlot(release), users: release.users, percent: release.percent, busy, slots, origin }
  }

  /** How many people answered "How did you hear about us?", per answer (known ids only), and how many people there are in all. */
  function heardFromJson() {
    let answers: Record<string, number> = {}, users = 0
    try {
      const r = openRo()
      if (r) {
        users = r.users.all().length
        answers = Object.fromEntries((r.heardFrom.all() as { v: unknown; n: number }[]).filter((x) => (HEARD_FROM as readonly unknown[]).includes(x.v)).map((x) => [x.v as string, Number(x.n)]))
      }
    } catch { /* database not ready: empty counts */ }
    return { answers, users }
  }

  async function check(): Promise<Info & { checkedAt: number }> {
    await git(o.root, 'fetch', 'origin')
    const [commit, subject] = (await git(o.root, 'log', '-1', '--format=%h%x00%s', 'origin/main')).split('\0')
    return (origin = { commit, subject, checkedAt: Date.now() })
  }

  async function update(commit: string | undefined) {
    // NEVER the active one: the version that restarts is always the new one, chosen now
    const f = children[newSlot(release)]
    await git(o.root, 'fetch', 'origin')
    const sha = await git(o.root, 'rev-parse', '--verify', `${commit ?? 'origin/main'}^{commit}`)
    await git(f.dir, 'checkout', '--detach', sha)
    await restartChild(f)
  }

  async function admin(req: IncomingMessage, res: ServerResponse, path: string) {
    const who = identify(req)
    const viaCookie = !/^Bearer /.test(String(req.headers.authorization ?? ''))
    // without PEAK_ADMIN, or for whoever is not an admin, the feature does not exist (like any other unknown route)
    if (!who || !admins.has(who.username.toLowerCase()) || (viaCookie && req.headers['sec-fetch-site'] !== 'same-origin')) return notFound(res)
    const method = req.method ?? 'GET'
    if (path === '/api/release' && method === 'GET') return sendJson(res, 200, statusJson())
    if (path === '/api/release/heard-from' && method === 'GET') return sendJson(res, 200, heardFromJson())
    if (method !== 'POST') throw new HttpError(405, 'method')

    const now = Date.now()
    while (recentPosts.length && recentPosts[0] < now - 60_000) recentPosts.shift()
    if (recentPosts.length >= 20) throw new HttpError(429, 'too many requests')
    recentPosts.push(now)

    if (path === '/api/release') {
      const b = (await readJson(req, 8192)) as { users?: unknown; percent?: unknown; utenti?: unknown; percentuale?: unknown }
      const { users = b.utenti, percent = b.percentuale } = b // the Italian names: a page of the previous version
      if (users !== undefined) { const u = parseUsers(users); if (!u) throw new HttpError(400, 'users'); release.users = u }
      if (percent !== undefined) { if (!percentOk(percent)) throw new HttpError(400, 'percent'); release.percent = percent }
      save()
      return sendJson(res, 200, statusJson())
    }
    if (path === '/api/release/rollback') {
      release.users = []; release.percent = 0
      save()
      return sendJson(res, 200, statusJson())
    }
    if (path === '/api/release/check') {
      if (busy) throw new HttpError(409, 'busy')
      busy = true
      try { await check() } catch (e) { throw new HttpError(502, String((e as Error).message).slice(0, 300)) } finally { busy = false }
      return sendJson(res, 200, statusJson())
    }
    if (path === '/api/release/update') {
      const b = (await readJson(req, 1024)) as { commit?: unknown }
      if (b.commit !== undefined && !(typeof b.commit === 'string' && /^[0-9a-f]{7,40}$/.test(b.commit))) throw new HttpError(400, 'commit')
      if (busy) throw new HttpError(409, 'busy')
      busy = true
      try { await update(b.commit as string | undefined) } catch (e) { throw new HttpError(502, String((e as Error).message).slice(0, 300)) } finally { busy = false }
      return sendJson(res, 200, statusJson())
    }
    if (path === '/api/release/promote') {
      if (busy) throw new HttpError(409, 'busy')
      const n = newSlot(release)
      if (!children[n].ready) throw new HttpError(409, 'the new version is not up')
      // the roles swap without restarting anything: the processes learn it from the message (nightly only on the active one)
      release.active = n; release.users = []; release.percent = 0
      save()
      for (const s of SLOTS) children[s].proc?.send({ role: roleOf(s), ruolo: OLD_ROLE[roleOf(s)] })
      log(`promoted version ${n}`)
      return sendJson(res, 200, statusJson())
    }
    throw new HttpError(404, 'not found')
  }

  async function handle(req: IncomingMessage, res: ServerResponse) {
    const url = new URL(req.url ?? '/', 'http://x')
    const path = url.pathname
    if (/^\/api\/(release|rilascio)(\/|$)/.test(path)) return admin(req, res, modernize(res, url).path)
    // the sign-in round trip (callback, one-time app codes) lives in the memory of a single version: always the active one
    const who = path.startsWith('/auth/') ? null : identify(req)
    const slot = slotFor(release, who, up())
    if (!slot) return sendJson(res, 503, { error: 'starting, try again' }, { 'retry-after': '2' })
    forward(req, res, slot, (f) => f.port, up()[other(slot)] ? other(slot) : undefined)
  }
  const onError = (req: IncomingMessage, res: ServerResponse) => (err: unknown) => {
    if (res.headersSent) return void res.destroy()
    if (err instanceof HttpError) return sendJson(res, err.status, { error: err.message })
    console.error('error', req.method, req.url, err)
    sendJson(res, 500, { error: 'internal error' })
  }

  const server: Server = createServer((req, res) => { handle(req, res).catch(onError(req, res)) })
  // the portal for yG lives only on the active version: a separate port, which NPM does not publish
  const portal: Server | null = env.YG_PORTAL_TOKEN
    ? createServer((req, res) => {
      const f = children[release.active]
      if (!f.ready) return sendJson(res, 503, { error: 'starting, try again' })
      forward(req, res, release.active, (x) => x.portalPort)
    })
    : null

  return {
    server, portal,
    get release() { return release },
    children,
    /** Prepares the folders and starts the active version first, then (with the database ready) the new one. */
    async start() {
      const prepared: Slot[] = []
      for (const s of [release.active, newSlot(release)]) {
        try { await prepare(s, children[s].dir); prepared.push(s) } catch (e) { log(`[${s}] folder not prepared: ${(e as Error).message}`) }
      }
      for (const s of prepared) {
        startChild(children[s])
        // the second starts when the first has created schema and keys (or after 15 s)
        for (let i = 0; i < 30 && !children[s].ready; i++) await new Promise((r) => setTimeout(r, 500))
      }
    },
    async stop() {
      clearInterval(healthTimer)
      await Promise.all(SLOTS.map((s) => stopChild(children[s])))
      agent.destroy()
      ro?.db.close()
    },
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (existsSync(join(ROOT, '.env'))) process.loadEnvFile(join(ROOT, '.env'))
  process.env.TZ ??= 'Europe/Rome'
  const dataDir = resolve(process.env.DATA_DIR ?? join(ROOT, 'data'))
  const port = Number(process.env.PORT ?? process.env.SERVER_PORT ?? 3016)
  const s = createSwitchboard({
    root: ROOT, dataDir,
    // «Server avviato» is what Wings looks for to mark the server as started, alone at the start of the line (the children's lines have a prefix): do not change it.
    onActiveReady: (c) => console.log(`Server avviato sulla porta ${port} (blue ${c.blue}, green ${c.green})`),
  })
  s.server.listen(port, '0.0.0.0', () => console.log(`Switchboard listening on port ${port}`))
  const portalPort = Number(process.env.PORTAL_PORT ?? 3017)
  s.portal?.listen(portalPort, '0.0.0.0', () => console.log(`Portal for yG on port ${portalPort}`))
  void s.start()
  for (const sig of ['SIGTERM', 'SIGINT'] as const) process.on(sig, () => { s.portal?.close(); s.server.close(); void s.stop().then(() => process.exit(0)) })
}
