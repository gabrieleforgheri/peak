// Lo smistatore di «Blu e verde»: `npm start`. Ascolta sulla porta pubblica e avvia due copie del server (`server/index.ts`)
// da due checkout del repo, `.slots/blu` e `.slots/verde`, sullo stesso database. Per ogni richiesta decide a quale mandarla
// (instrada.ts) e la inoltra con node:http, in streaming. Una delle due è l'«attiva» (stabile), l'altra la «nuova».
// La pagina Impostazioni → Versioni parla con `/api/rilascio`, che risponde lo smistatore stesso (le due versioni non lo vedono).
// Per lanciare una sola versione, come prima, resta `node server/index.ts` (`npm run server`).

import { createServer, request as httpRequest, Agent, type IncomingMessage, type Server, type ServerResponse } from 'node:http'
import { spawn, execFile, type ChildProcess } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { createInterface } from 'node:readline'
import { DatabaseSync, type StatementSync } from 'node:sqlite'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { HttpError, cookies, readJson, sendJson } from './http.ts'
import {
  RILASCIO_INIZIALE, SLOTS, altro, nuovoDi, parseRilascio, parseUtenti, percentualeOk, slotPer, vaAlNuovo,
  type Persona, type Rilascio, type Slot,
} from './instrada.ts'
import { HEARD_FROM } from '../common/onboarding.ts'
import { DEVICE_USER_SQL, SESSION_USER_SQL, hash } from './store.ts'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const TOKEN_CACHE_MS = 30_000
const HOUR = 3_600_000
const SALUTE_MS = 1500

export interface Opzioni {
  /** Il checkout principale (da cui nascono i due worktree e si fa il fetch). */
  root: string
  /** Stessa cartella dati di sempre (`DATA_DIR`): database, chiavi e `rilascio.json`. Percorso assoluto. */
  dataDir: string
  env?: NodeJS.ProcessEnv
  /** Porte interne: blu, verde, poi i due portali. */
  portaBase?: number
  slotDir?: (slot: Slot) => string
  /** Cosa lanciare per una versione (i test mettono un finto server). */
  comando?: (slot: Slot, dir: string) => { cmd: string; args: string[] }
  /** Crea la cartella della versione se manca (di norma `git worktree add --detach`). */
  preparaSlot?: (slot: Slot, dir: string) => Promise<void>
  log?: (riga: string) => void
  /** Una volta, quando la versione attiva risponde: il commit di ciascuna (serve alla riga «Server avviato» che Wings cerca). */
  attivaPronta?: (commit: Record<Slot, string>) => void
}

interface Info { commit: string; soggetto: string }
interface Figlio {
  slot: Slot; dir: string; porta: number; portaPortale: number
  proc: ChildProcess | null; pronto: boolean; voluto: boolean; avviatoAt: number; readyAt: number
  riavvii: number; consecutivi: number; falliti: number; timer: NodeJS.Timeout | null; fermato: Promise<void> | null; info: Info
}

/** Conta eventi per minuto e dice quanti nell'ultima ora. */
class Contatore {
  private perMinuto = new Map<number, number>()
  add(now = Date.now()) {
    const m = Math.floor(now / 60_000)
    this.perMinuto.set(m, (this.perMinuto.get(m) ?? 0) + 1)
    for (const k of this.perMinuto.keys()) if (k < m - 60) this.perMinuto.delete(k)
  }
  ultimaOra(now = Date.now()): number {
    const m = Math.floor(now / 60_000)
    let n = 0
    for (const [k, v] of this.perMinuto) if (k > m - 60) n += v
    return n
  }
}

const git = (cwd: string, ...args: string[]) => new Promise<string>((ok, no) => {
  execFile('git', args, { cwd, timeout: 120_000, maxBuffer: 4_000_000 }, (err, out, errOut) => (err ? no(new Error(`git ${args[0]}: ${(errOut || err.message).trim()}`)) : ok(out.trim())))
})

/** Crea il worktree staccato all'HEAD del checkout principale, se la cartella manca. */
async function worktreeAdd(root: string, dir: string) {
  if (existsSync(join(dir, '.git'))) return
  mkdirSync(dirname(dir), { recursive: true })
  await git(root, 'worktree', 'prune')
  await git(root, 'worktree', 'add', '--detach', dir, 'HEAD')
}

export function creaSmistatore(o: Opzioni) {
  const env = o.env ?? process.env
  const log = o.log ?? ((s: string) => console.log(s))
  const base = o.portaBase ?? 3020
  const admins = new Set((env.PEAK_ADMIN ?? '').split(',').map((s) => s.trim().toLowerCase()).filter(Boolean))
  const file = join(o.dataDir, 'rilascio.json')
  const dirOf = o.slotDir ?? ((s: Slot) => join(o.root, '.slots', s))
  const comando = o.comando ?? (() => ({ cmd: process.execPath, args: ['server/index.ts'] }))
  const prepara = o.preparaSlot ?? ((_s: Slot, dir: string) => worktreeAdd(o.root, dir))

  // ---- stato del rilascio, su disco ----
  let rilascio: Rilascio = RILASCIO_INIZIALE()
  try { rilascio = parseRilascio(JSON.parse(readFileSync(file, 'utf8'))) } catch { /* manca o è rotto: tutti sull'attivo */ }
  function salva() {
    mkdirSync(o.dataDir, { recursive: true })
    const tmp = `${file}.${process.pid}.tmp`
    writeFileSync(tmp, JSON.stringify(rilascio, null, 2))
    renameSync(tmp, file) // atomico: mai un file a metà
  }

  // ---- le due versioni ----
  const figli: Record<Slot, Figlio> = Object.fromEntries(SLOTS.map((s, i) => [s, {
    slot: s, dir: dirOf(s), porta: base + i, portaPortale: base + 2 + i, proc: null, pronto: false, voluto: false, avviatoAt: 0, readyAt: 0,
    riavvii: 0, consecutivi: 0, falliti: 0, timer: null, fermato: null, info: { commit: '', soggetto: '' },
  } satisfies Figlio])) as Record<Slot, Figlio>
  const ruoloDi = (s: Slot) => (s === rilascio.attivo ? 'attivo' : 'nuovo')
  const su = (): Record<Slot, boolean> => ({ blu: figli.blu.pronto, verde: figli.verde.pronto })
  const errori5xx = { blu: new Contatore(), verde: new Contatore() }
  const erroriClient = { blu: new Contatore(), verde: new Contatore() }

  async function leggiInfo(f: Figlio) {
    try {
      const [commit, soggetto] = (await git(f.dir, 'log', '-1', '--format=%h%x00%s')).split('\0')
      f.info = { commit, soggetto }
      if (rilascio.commit[f.slot] !== commit) { rilascio.commit[f.slot] = commit; salva() }
    } catch { /* non è un repo (test): resta vuoto */ }
  }

  function avviaFiglio(f: Figlio) {
    f.voluto = true
    if (f.proc) return
    const { cmd, args } = comando(f.slot, f.dir)
    const proc = spawn(cmd, args, {
      cwd: f.dir, stdio: ['ignore', 'pipe', 'pipe', 'ipc'],
      env: {
        ...env, PORT: String(f.porta), PORTAL_PORT: String(f.portaPortale), DATA_DIR: o.dataDir,
        PEAK_SLOT: f.slot, PEAK_RUOLO: ruoloDi(f.slot),
      },
    })
    f.proc = proc
    f.pronto = false
    f.falliti = 0
    f.avviatoAt = Date.now()
    for (const stream of [proc.stdout!, proc.stderr!]) createInterface({ input: stream }).on('line', (l) => log(`[${f.slot}] ${l}`))
    f.fermato = new Promise<void>((ok) => {
      proc.on('exit', (code, signal) => {
        const durata = Date.now() - f.avviatoAt
        f.proc = null
        f.pronto = false
        ok()
        if (!f.voluto) return
        // caduto da solo: riparte con attesa crescente (azzerata se prima aveva retto un minuto)
        f.consecutivi = durata > 60_000 ? 0 : f.consecutivi + 1
        f.riavvii++
        const attesa = Math.min(30_000, 1000 * 2 ** (f.consecutivi - 1))
        log(`[${f.slot}] fermato (${signal ?? code}), riparte fra ${Math.round(attesa / 1000)} s`)
        f.timer = setTimeout(() => { f.timer = null; if (f.voluto) avviaFiglio(f) }, attesa)
      })
    })
    proc.on('error', (e) => log(`[${f.slot}] errore: ${e.message}`))
    void leggiInfo(f)
  }

  async function fermaFiglio(f: Figlio) {
    f.voluto = false
    if (f.timer) { clearTimeout(f.timer); f.timer = null }
    const p = f.proc
    if (!p) return
    const killer = setTimeout(() => p.kill('SIGKILL'), 8000)
    p.kill('SIGTERM')
    await f.fermato
    clearTimeout(killer)
  }

  const riavviaFiglio = async (f: Figlio) => { await fermaFiglio(f); f.consecutivi = 0; avviaFiglio(f) }

  let annunciata = false
  async function annuncia() {
    annunciata = true
    await Promise.all(SLOTS.map((s) => leggiInfo(figli[s])))
    o.attivaPronta?.({ blu: figli.blu.info.commit || rilascio.commit.blu || 'sconosciuto', verde: figli.verde.info.commit || rilascio.commit.verde || 'sconosciuto' })
  }

  /** Un figlio vivo ma non ancora in piedi: prova /api/health. Uno in piedi che non risponde 3 volte si segna giù. */
  function controllaSalute(f: Figlio) {
    if (!f.proc) return
    const req = httpRequest({ host: '127.0.0.1', port: f.porta, path: '/api/health', timeout: 1200 }, (res) => {
      res.resume()
      if (res.statusCode === 200) {
        f.falliti = 0
        if (!f.pronto) { f.pronto = true; f.readyAt = Date.now() }
        if (f.slot === rilascio.attivo && !annunciata) void annuncia()
      } else falli(f)
    })
    req.on('error', () => falli(f))
    req.on('timeout', () => req.destroy())
    req.end()
  }
  const falli = (f: Figlio) => { if (f.pronto && ++f.falliti >= 3) f.pronto = false }
  const saluteTimer = setInterval(() => { for (const s of SLOTS) controllaSalute(figli[s]) }, SALUTE_MS)
  saluteTimer.unref()

  // ---- chi è l'utente (sola lettura sul database) ----
  let ro: { db: DatabaseSync; sessione: StatementSync; dispositivo: StatementSync; utenti: StatementSync; conosciuti: StatementSync } | null = null
  const apriRo = () => {
    if (ro) return ro
    const p = join(o.dataDir, 'peak.db')
    if (!existsSync(p)) return null
    try {
      const db = new DatabaseSync(p, { readOnly: true })
      db.exec('PRAGMA busy_timeout = 2000')
      ro = { db, sessione: db.prepare(SESSION_USER_SQL), dispositivo: db.prepare(DEVICE_USER_SQL), utenti: db.prepare("SELECT id, username FROM users WHERE username != ''"),
        // «Come ci hai conosciuto?» (11.6): la risposta di ognuno sta nell'impostazione `heardFrom`; qui solo i conteggi, mai chi l'ha data
        conosciuti: db.prepare("SELECT json_extract(data, '$.value') AS v, COUNT(*) AS n FROM docs WHERE kind = 'setting' AND uuid = 'heardFrom' AND deleted = 0 GROUP BY v") }
    } catch { ro = null }
    return ro
  }
  const cache = new Map<string, { persona: Persona | null; scade: number }>()
  /** Bearer o cookie `peak`, come `auth.userOf` del server (stesse SQL e stesso hash); chi non si riconosce è `null`. */
  function identifica(req: IncomingMessage, now = Date.now()): Persona | null {
    const bearer = /^Bearer (.+)$/.exec(String(req.headers.authorization ?? ''))
    const token = bearer ? bearer[1] : cookies(req).peak
    if (!token) return null
    const chiave = (bearer ? 'b' : 'c') + token
    const hit = cache.get(chiave)
    if (hit && hit.scade > now) return hit.persona
    let persona: Persona | null = null
    try {
      const r = apriRo()
      const riga = r && (bearer ? r.dispositivo.get(hash(token)) : r.sessione.get(hash(token), now)) as { id: number; username: string } | undefined
      if (riga) persona = { id: Number(riga.id), username: String(riga.username) }
    } catch { ro = null /* database occupato o in rotazione: riprova alla prossima */ }
    if (cache.size > 5000) cache.clear()
    cache.set(chiave, { persona, scade: now + TOKEN_CACHE_MS })
    return persona
  }

  // ---- inoltro ----
  const agente = new Agent({ keepAlive: true, maxSockets: 256 })
  const SALTA = new Set(['connection', 'keep-alive'])

  function inoltra(req: IncomingMessage, res: ServerResponse, slot: Slot, porta: (f: Figlio) => number, riprova?: Slot) {
    const f = figli[slot]
    const headers = { ...req.headers }
    if (!headers['x-forwarded-for'] && req.socket.remoteAddress) headers['x-forwarded-for'] = req.socket.remoteAddress
    const up = httpRequest({ host: '127.0.0.1', port: porta(f), method: req.method, path: req.url, headers, agent: agente }, (ur) => {
      const status = ur.statusCode ?? 502
      // una pagina caricata da una versione chiede gli asset (con l'hash nel nome) quando l'utente è già passato all'altra: si prova là
      if (riprova && status === 404 && req.method === 'GET' && (req.url ?? '').startsWith('/assets/')) { ur.resume(); return inoltra(req, res, riprova, porta) }
      if (status >= 500) errori5xx[slot].add()
      if (req.method === 'POST' && (req.url ?? '').split('?')[0] === '/api/errore') erroriClient[slot].add()
      const out: Record<string, string | string[] | undefined> = { 'x-peak-slot': slot }
      for (const [k, v] of Object.entries(ur.headers)) if (!SALTA.has(k)) out[k] = v
      res.writeHead(status, out)
      ur.pipe(res)
      ur.on('error', () => res.destroy())
    })
    up.on('error', (e) => {
      f.pronto = false // la prossima richiesta va all'altra finché la salute non lo rivede
      errori5xx[slot].add()
      if (res.headersSent) return void res.destroy()
      sendJson(res, 502, { error: 'versione non raggiungibile' }, { 'x-peak-slot': slot })
      log(`inoltro a ${slot}: ${e.message}`)
    })
    res.on('close', () => { if (!res.writableFinished) up.destroy() })
    req.pipe(up)
  }

  // ---- pagina di controllo: /api/rilascio ----
  let occupato = false
  const postRecenti: number[] = []
  let origin: (Info & { controllatoAt: number }) | null = null

  const nonTrovato = (res: ServerResponse) => sendJson(res, 404, { error: 'non trovato' })

  function statoJson() {
    const ora = Date.now()
    const persone = (() => { try { return (apriRo()?.utenti.all() ?? []) as unknown as Persona[] } catch { return [] } })()
    const per: Record<Slot, string[]> = { blu: [], verde: [] }
    for (const p of persone) per[slotPer(rilascio, p, su()) ?? rilascio.attivo].push(p.username)
    const slot = Object.fromEntries(SLOTS.map((s) => {
      const f = figli[s]
      return [s, {
        ruolo: ruoloDi(s), su: f.pronto, commit: f.info.commit || rilascio.commit[s], soggetto: f.info.soggetto,
        secondi: f.pronto ? Math.round((ora - f.readyAt) / 1000) : 0, riavvii: f.riavvii,
        errori5xx: errori5xx[s].ultimaOra(ora), erroriClient: erroriClient[s].ultimaOra(ora), utenti: per[s].length, nomi: per[s].sort(),
      }]
    }))
    return { attivo: rilascio.attivo, nuovo: nuovoDi(rilascio), utenti: rilascio.utenti, percentuale: rilascio.percentuale, occupato, slot, origin }
  }

  /** Quante persone hanno risposto a «Come ci hai conosciuto?», per risposta (solo gli id noti), e quante persone ci sono in tutto. */
  function conosciutiJson() {
    let risposte: Record<string, number> = {}, utenti = 0
    try {
      const r = apriRo()
      if (r) {
        utenti = r.utenti.all().length
        risposte = Object.fromEntries((r.conosciuti.all() as { v: unknown; n: number }[]).filter((x) => (HEARD_FROM as readonly unknown[]).includes(x.v)).map((x) => [x.v as string, Number(x.n)]))
      }
    } catch { /* database non pronto: conteggi vuoti */ }
    return { risposte, utenti }
  }

  async function controlla(): Promise<Info & { controllatoAt: number }> {
    await git(o.root, 'fetch', 'origin')
    const [commit, soggetto] = (await git(o.root, 'log', '-1', '--format=%h%x00%s', 'origin/main')).split('\0')
    return (origin = { commit, soggetto, controllatoAt: Date.now() })
  }

  async function aggiorna(commit: string | undefined) {
    // MAI l'attiva: la versione che si riavvia è sempre quella nuova, scelta adesso
    const f = figli[nuovoDi(rilascio)]
    await git(o.root, 'fetch', 'origin')
    const sha = await git(o.root, 'rev-parse', '--verify', `${commit ?? 'origin/main'}^{commit}`)
    await git(f.dir, 'checkout', '--detach', sha)
    await riavviaFiglio(f)
  }

  async function admin(req: IncomingMessage, res: ServerResponse, path: string) {
    const persona = identifica(req)
    const viaCookie = !/^Bearer /.test(String(req.headers.authorization ?? ''))
    // senza PEAK_ADMIN, o per chi non è admin, la funzione non esiste (come ogni altra rotta sconosciuta)
    if (!persona || !admins.has(persona.username.toLowerCase()) || (viaCookie && req.headers['sec-fetch-site'] !== 'same-origin')) return nonTrovato(res)
    const metodo = req.method ?? 'GET'
    if (path === '/api/rilascio' && metodo === 'GET') return sendJson(res, 200, statoJson())
    if (path === '/api/rilascio/conosciuti' && metodo === 'GET') return sendJson(res, 200, conosciutiJson())
    if (metodo !== 'POST') throw new HttpError(405, 'metodo')

    const ora = Date.now()
    while (postRecenti.length && postRecenti[0] < ora - 60_000) postRecenti.shift()
    if (postRecenti.length >= 20) throw new HttpError(429, 'troppe richieste')
    postRecenti.push(ora)

    if (path === '/api/rilascio') {
      const b = (await readJson(req, 8192)) as { utenti?: unknown; percentuale?: unknown }
      if (b.utenti !== undefined) { const u = parseUtenti(b.utenti); if (!u) throw new HttpError(400, 'utenti'); rilascio.utenti = u }
      if (b.percentuale !== undefined) { if (!percentualeOk(b.percentuale)) throw new HttpError(400, 'percentuale'); rilascio.percentuale = b.percentuale }
      salva()
      return sendJson(res, 200, statoJson())
    }
    if (path === '/api/rilascio/indietro') {
      rilascio.utenti = []; rilascio.percentuale = 0
      salva()
      return sendJson(res, 200, statoJson())
    }
    if (path === '/api/rilascio/controlla') {
      if (occupato) throw new HttpError(409, 'occupato')
      occupato = true
      try { await controlla() } catch (e) { throw new HttpError(502, String((e as Error).message).slice(0, 300)) } finally { occupato = false }
      return sendJson(res, 200, statoJson())
    }
    if (path === '/api/rilascio/aggiorna') {
      const b = (await readJson(req, 1024)) as { commit?: unknown }
      if (b.commit !== undefined && !(typeof b.commit === 'string' && /^[0-9a-f]{7,40}$/.test(b.commit))) throw new HttpError(400, 'commit')
      if (occupato) throw new HttpError(409, 'occupato')
      occupato = true
      try { await aggiorna(b.commit as string | undefined) } catch (e) { throw new HttpError(502, String((e as Error).message).slice(0, 300)) } finally { occupato = false }
      return sendJson(res, 200, statoJson())
    }
    if (path === '/api/rilascio/promuovi') {
      if (occupato) throw new HttpError(409, 'occupato')
      const n = nuovoDi(rilascio)
      if (!figli[n].pronto) throw new HttpError(409, 'la versione nuova non è in piedi')
      // si scambiano i ruoli senza riavviare niente: i processi lo sanno dal messaggio (nightly solo sull'attiva)
      rilascio.attivo = n; rilascio.utenti = []; rilascio.percentuale = 0
      salva()
      for (const s of SLOTS) figli[s].proc?.send({ ruolo: ruoloDi(s) })
      log(`promossa la versione ${n}`)
      return sendJson(res, 200, statoJson())
    }
    throw new HttpError(404, 'non trovato')
  }

  async function gestisci(req: IncomingMessage, res: ServerResponse) {
    const path = new URL(req.url ?? '/', 'http://x').pathname
    if (path === '/api/rilascio' || path.startsWith('/api/rilascio/')) return admin(req, res, path)
    // il giro del login (callback, codici monouso dell'app) vive in memoria di una sola versione: sempre l'attiva
    const persona = path.startsWith('/auth/') ? null : identifica(req)
    const slot = slotPer(rilascio, persona, su())
    if (!slot) return sendJson(res, 503, { error: 'in avvio, riprova' }, { 'retry-after': '2' })
    inoltra(req, res, slot, (f) => f.porta, su()[altro(slot)] ? altro(slot) : undefined)
  }
  const errore = (req: IncomingMessage, res: ServerResponse) => (err: unknown) => {
    if (res.headersSent) return void res.destroy()
    if (err instanceof HttpError) return sendJson(res, err.status, { error: err.message })
    console.error('errore', req.method, req.url, err)
    sendJson(res, 500, { error: 'errore interno' })
  }

  const server: Server = createServer((req, res) => { gestisci(req, res).catch(errore(req, res)) })
  // il portale per yG vive solo sull'attiva: una porta a parte, che NPM non pubblica
  const portal: Server | null = env.YG_PORTAL_TOKEN
    ? createServer((req, res) => {
      const f = figli[rilascio.attivo]
      if (!f.pronto) return sendJson(res, 503, { error: 'in avvio, riprova' })
      inoltra(req, res, rilascio.attivo, (x) => x.portaPortale)
    })
    : null

  return {
    server, portal,
    get rilascio() { return rilascio },
    figli,
    /** Prepara le cartelle e avvia prima l'attiva, poi (a database pronto) la nuova. */
    async avvia() {
      const pronte: Slot[] = []
      for (const s of [rilascio.attivo, nuovoDi(rilascio)]) {
        try { await prepara(s, figli[s].dir); pronte.push(s) } catch (e) { log(`[${s}] cartella non preparata: ${(e as Error).message}`) }
      }
      for (const s of pronte) {
        avviaFiglio(figli[s])
        // la seconda parte quando la prima ha creato schema e chiavi (o dopo 15 s)
        for (let i = 0; i < 30 && !figli[s].pronto; i++) await new Promise((r) => setTimeout(r, 500))
      }
    },
    async ferma() {
      clearInterval(saluteTimer)
      await Promise.all(SLOTS.map((s) => fermaFiglio(figli[s])))
      agente.destroy()
      ro?.db.close()
    },
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (existsSync(join(ROOT, '.env'))) process.loadEnvFile(join(ROOT, '.env'))
  process.env.TZ ??= 'Europe/Rome'
  const dataDir = resolve(process.env.DATA_DIR ?? join(ROOT, 'data'))
  const porta = Number(process.env.PORT ?? process.env.SERVER_PORT ?? 3016)
  const s = creaSmistatore({
    root: ROOT, dataDir,
    // La riga che Wings cerca per segnare il server come avviato, da sola e a inizio riga (le righe dei figli hanno il prefisso): non cambiarla.
    attivaPronta: (c) => console.log(`Server avviato sulla porta ${porta} (blu ${c.blu}, verde ${c.verde})`),
  })
  s.server.listen(porta, '0.0.0.0', () => console.log(`Smistatore in ascolto sulla porta ${porta}`))
  const portaPortale = Number(process.env.PORTAL_PORT ?? 3017)
  s.portal?.listen(portaPortale, '0.0.0.0', () => console.log(`Portale per yG sulla porta ${portaPortale}`))
  void s.avvia()
  for (const sig of ['SIGTERM', 'SIGINT'] as const) process.on(sig, () => { s.portal?.close(); s.server.close(); void s.ferma().then(() => process.exit(0)) })
}
