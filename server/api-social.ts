// Fase 9 dell'API: feed e dettaglio degli allenamenti degli amici, mi piace e commenti, profilo, confronto, classifiche,
// condivisione di schede. Ogni risposta negata (non esiste, non è tuo amico, è privato, è stato cancellato) è la stessa 404:
// chi chiede non deve poter distinguere. L'autenticazione (cookie same-origin o Bearer) l'ha già fatta api.ts.

import type { IncomingMessage, ServerResponse } from 'node:http'
import { normUuid } from '../common/docs.ts'
import { decodeCursor, feedPage, workoutDetail } from './feed.ts'
import { compareWith, mutedBy, PERIODS, profileOf } from './profilo.ts'
import { createLimiter } from './limit.ts'
import type { Push } from './push.ts'
import { CATALOG } from './catalog.ts'
import { bestByCatalog, sinceOf } from './social.ts'
import { importPlan, MAX_SHARES, planOf } from './condivisioni.ts'
import { HttpError, readJson, SECURITY_HEADERS, sendJson } from './http.ts'
import type { Store, User } from './store.ts'

export const notFound = () => new HttpError(404, 'non trovato')

/** Testo di un commento: semplice, da 1 a 500 caratteri (punti di codice), senza caratteri di controllo (a capo sì) né di direzione. */
export function cleanComment(raw: unknown): string | null {
  if (typeof raw !== 'string') return null
  const text = raw.trim()
  const n = [...text].length
  return n >= 1 && n <= 500 && !/[\u0000-\u0009\u000b-\u001f\u007f\u202a-\u202e\u2066-\u2069]/.test(text) ? text : null
}
const tooMany = () => new HttpError(429, 'troppe richieste')
const MAX_COMMENTS_PER_WORKOUT = 200

export function createSocialApi(store: Store, push: Push, baseUrl: string) {
  const likeLimit = createLimiter(60, 60_000), commentLimit = createLimiter(20, 60_000)
  const shareLimit = createLimiter(10, 3600_000), importLimit = createLimiter(10, 60_000), publicLimit = createLimiter(60, 60_000)
  /** Avvisa il proprietario (non sé stessi, non chi ha silenziato l'autore): il push fonde le raffiche. */
  const notifyOwner = (owner: number, actor: User) => {
    if (actor.id !== owner && !mutedBy(store, owner).has(actor.username.toLowerCase())) push.notifySocial(owner)
  }
  /** Il proprietario di un allenamento che `me` può guardare: se stesso o un amico. Altrimenti la solita 404. */
  const ownerFor = (me: User, id: number) => {
    const p = store.person(id)
    if (!p || (id !== me.id && !store.areFriends(me.id, id))) throw notFound()
    return { id: p.id, username: p.username, name: p.name }
  }
  const cursorOf = (query: URLSearchParams) => {
    const text = query.get('cursore')
    if (!text) return null
    const c = decodeCursor(text)
    if (!c) throw new HttpError(400, 'cursore')
    return c
  }

  /** Un allenamento che `me` puo' guardare adesso: il proprietario e' lui o un amico, e l'allenamento e' vivo, finito e 'friends'. */
  const visibleWorkout = (me: User, id: number, rawUuid: string) => {
    const owner = ownerFor(me, id)
    const uuid = normUuid(rawUuid)
    const w = uuid ? store.friendWorkout(id, uuid) : null
    if (!uuid || !w) throw notFound()
    return { owner, uuid, w }
  }

  /**
   * Il link di una scheda, aperto da chiunque (anche senza account): solo il piano e il nome di chi l'ha fatto.
   * Link sconosciuto, revocato, rotto o con la scheda cancellata: la stessa 404. Per indirizzo: 60 richieste al minuto.
   */
  function pub(req: IncomingMessage, res: ServerResponse, path: string): boolean {
    const m = /^\/api\/c\/([^/]+)$/.exec(path)
    if (!m || (req.method ?? 'GET') !== 'GET') return false
    if (!publicLimit(req.socket.remoteAddress ?? '?')) throw tooMany()
    const share = store.findShare(m[1])
    const plan = share ? planOf(store, share) : null
    if (!plan) throw notFound()
    sendJson(res, 200, plan)
    return true
  }

  async function handle(req: IncomingMessage, res: ServerResponse, path: string, query: URLSearchParams, user: User): Promise<boolean> {
    const method = req.method ?? 'GET'

    // gli allenamenti degli amici, dal più recente: tu non ci sei (i tuoi li vedi già)
    if (path === '/api/feed' && method === 'GET') {
      const { items, next } = feedPage(store, user.id, store.friends(user.id).amici, cursorOf(query))
      sendJson(res, 200, { allenamenti: items, prossimo: next })
      return true
    }

    const list = /^\/api\/amici\/(\d+)\/allenamenti$/.exec(path)
    if (list && method === 'GET') {
      const { items, next } = feedPage(store, user.id, [ownerFor(user, Number(list[1]))], cursorOf(query))
      sendJson(res, 200, { allenamenti: items, prossimo: next })
      return true
    }

    const one = /^\/api\/amici\/(\d+)\/allenamenti\/([0-9A-Fa-f-]{36})(?:\/foto\/([0-9a-f]{64}))?$/.exec(path)
    if (one && method === 'GET') {
      const { owner, uuid, w } = visibleWorkout(user, Number(one[1]), one[2])
      if (!one[3]) { sendJson(res, 200, workoutDetail(store, user.id, owner, uuid, w)); return true }
      // la foto si serve solo se e' una di quelle dell'allenamento: le foto dei progressi (misure) e degli esercizi non passano di qui
      const bytes = w.photos?.includes(one[3]) ? store.getPhoto(owner.id, one[3]) : null
      if (!bytes) throw notFound()
      res.writeHead(200, { 'content-type': 'image/jpeg', 'cache-control': 'private, no-cache', ...SECURITY_HEADERS })
      res.end(bytes)
      return true
    }

    // mi piace e commenti: chi puo' vedere l'allenamento puo' partecipare (anche il proprietario, ma senza avvisarsi)
    const act = /^\/api\/amici\/(\d+)\/allenamenti\/([0-9A-Fa-f-]{36})\/(mipiace|commenti)(?:\/(\d+))?$/.exec(path)
    if (act) {
      const { owner, uuid } = visibleWorkout(user, Number(act[1]), act[2])
      const likesNow = () => store.socialOf(owner.id, user.id, [uuid]).get(uuid)!.likes
      if (act[3] === 'mipiace' && !act[4] && (method === 'POST' || method === 'DELETE')) {
        if (!likeLimit(`l${user.id}`)) throw tooMany()
        if (method === 'POST') { if (store.addLike(owner.id, uuid, user.id)) notifyOwner(owner.id, user) }
        else store.removeLike(owner.id, uuid, user.id)
        sendJson(res, 200, { likes: likesNow() })
        return true
      }
      if (act[3] === 'commenti' && !act[4] && method === 'POST') {
        if (!commentLimit(`c${user.id}`)) throw tooMany()
        const text = cleanComment(((await readJson(req, 4096)) as { testo?: unknown }).testo)
        if (text === null) throw new HttpError(400, 'testo')
        if (store.commentCount(owner.id, uuid) >= MAX_COMMENTS_PER_WORKOUT) throw new HttpError(409, 'troppi commenti')
        const id = store.addComment(owner.id, uuid, user.id, text)
        notifyOwner(owner.id, user)
        sendJson(res, 200, { comment: store.commentsOf(owner.id, uuid, user.id).find((c) => c.id === id) })
        return true
      }
      if (act[3] === 'commenti' && act[4] && method === 'DELETE') {
        // lo cancella chi l'ha scritto, o il proprietario dell'allenamento (qualsiasi commento)
        if (!store.deleteComment(owner.id, uuid, Number(act[4]), user.id)) throw notFound()
        sendJson(res, 200, { ok: true })
        return true
      }
    }

    // novita' sui tuoi allenamenti: mi piace e commenti dall'ultima volta che le hai lette, raggruppati per allenamento.
    // Si ricalcolano a ogni richiesta con le regole di visibilita' e silenziamento di adesso.
    if (path === '/api/notifiche' && method === 'GET') {
      const seen = store.seenAt(user.id)
      const ok = new Set(store.friends(user.id).amici.map((p) => p.id))
      const muted = mutedBy(store, user.id)
      const { likes, comments } = store.socialSince(user.id, seen)
      type Group = { workout: string; name: string; likes: number; comments: number; people: { username: string; name: string; at: number }[]; last: number }
      const groups = new Map<string, Group | null>()
      const add = (kind: 'likes' | 'comments', e: { workout: string; user_id: number; created_at: number; username: string; name: string }) => {
        if (!ok.has(e.user_id) || muted.has(e.username.toLowerCase())) return
        if (!groups.has(e.workout)) { const w = store.friendWorkout(user.id, e.workout); groups.set(e.workout, w ? { workout: e.workout, name: w.name, likes: 0, comments: 0, people: [], last: 0 } : null) }
        const g = groups.get(e.workout)
        if (!g) return
        g[kind]++
        g.last = Math.max(g.last, e.created_at)
        const mine = g.people.find((p) => p.username === e.username)
        if (mine) mine.at = Math.max(mine.at, e.created_at)
        else g.people.push({ username: e.username, name: e.name, at: e.created_at })
      }
      for (const e of likes) add('likes', e)
      for (const e of comments) add('comments', e)
      const nuove = [...groups.values()].flatMap((g) => g ? [{
        owner: user.id, workout: g.workout, name: g.name, likes: g.likes, comments: g.comments, last: g.last,
        people: g.people.sort((a, b) => b.at - a.at).slice(0, 3).map(({ username, name }) => ({ username, name })),
      }] : []).sort((a, b) => b.last - a.last)
      sendJson(res, 200, { nuove, visto: seen })
      return true
    }
    if (path === '/api/notifiche/lette' && method === 'POST') { store.markSeen(user.id); sendJson(res, 200, { ok: true }); return true }

    // condivisioni con link: crea, elenca, revoca. Il token in chiaro si vede solo nella risposta di creazione.
    if (path === '/api/condivisioni' && method === 'POST') {
      if (!shareLimit(`s${user.id}`)) throw tooMany()
      const { tipo, uuid } = (await readJson(req, 1024)) as { tipo?: unknown; uuid?: unknown }
      const id = normUuid(uuid)
      if (tipo !== 'template' && tipo !== 'program') throw new HttpError(400, 'tipo')
      if (!id || !store.docsOfKind(user.id, tipo).some((d) => d.uuid === id)) throw notFound()
      const made = store.createShare(user.id, tipo, id, MAX_SHARES)
      if (!made) throw new HttpError(409, 'troppe condivisioni')
      sendJson(res, 200, { id: made.id, token: made.token, url: `${baseUrl}/scheda/${made.token}` })
      return true
    }
    if (path === '/api/condivisioni' && method === 'GET') {
      const names = new Map([...store.docsOfKind(user.id, 'template'), ...store.docsOfKind(user.id, 'program')].map((d) => [`${d.kind}:${d.uuid}`, d.data.name]))
      sendJson(res, 200, { condivisioni: store.listShares(user.id).map((r) => ({ id: r.id, tipo: r.kind, uuid: r.uuid, nome: names.get(`${r.kind}:${r.uuid}`) ?? '', creata: r.created_at })) })
      return true
    }
    const share = /^\/api\/condivisioni\/(\d{1,12})$/.exec(path)
    if (share && method === 'DELETE') {
      if (!store.revokeShare(user.id, Number(share[1]))) throw notFound()
      sendJson(res, 200, { ok: true })
      return true
    }
    // importa il piano di un link nel tuo account (schede e, se mancano, esercizi): documenti normali che poi si sincronizzano
    const imp = /^\/api\/c\/([^/]+)\/importa$/.exec(path)
    if (imp && method === 'POST') {
      if (!importLimit(`i${user.id}`)) throw tooMany()
      const found = store.findShare(imp[1])
      const plan = found ? planOf(store, found) : null
      if (!plan) throw notFound()
      sendJson(res, 200, importPlan(store, user.id, plan))
      return true
    }

    // gli esercizi che hanno una classifica fra te e i tuoi amici (con il periodo, come `GET /api/classifica/<catalog>`)
    if (path === '/api/classifiche' && method === 'GET') {
      const since = sinceOf(query.get('periodo'))
      if (since === null) throw new HttpError(400, 'periodo')
      const names = new Map(CATALOG.map((e) => [e.id, e.it]))
      const rows = new Map<string, { catalog: string; name: string; participants: number; me: boolean }>()
      for (const p of [{ id: user.id }, ...store.friends(user.id).amici]) {
        for (const [catalog, b] of bestByCatalog(store.live(p.id), since)) {
          const r = rows.get(catalog) ?? rows.set(catalog, { catalog, name: names.get(catalog) ?? b.name, participants: 0, me: false }).get(catalog)!
          r.participants++
          if (p.id === user.id) r.me = true
        }
      }
      sendJson(res, 200, { esercizi: [...rows.values()].sort((a, b) => b.participants - a.participants || (a.name < b.name ? -1 : 1)) })
      return true
    }

    const profile = /^\/api\/amici\/(\d+)\/profilo$/.exec(path)
    if (profile && method === 'GET') {
      ownerFor(user, Number(profile[1]))
      sendJson(res, 200, profileOf(store, user.id, store.person(Number(profile[1]))!))
      return true
    }

    const compare = /^\/api\/amici\/(\d+)\/confronto$/.exec(path)
    if (compare && method === 'GET') {
      const id = Number(compare[1])
      if (id === user.id) throw notFound()
      ownerFor(user, id)
      const days = Number(query.get('periodo') ?? 30)
      if (!(PERIODS as readonly number[]).includes(days)) throw new HttpError(400, 'periodo')
      sendJson(res, 200, compareWith(store, store.person(user.id)!, store.person(id)!, days))
      return true
    }

    return false
  }

  return { handle, pub }
}
