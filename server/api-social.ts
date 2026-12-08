// Fase 9 dell'API: feed e dettaglio degli allenamenti degli amici, mi piace e commenti, profilo, confronto, classifiche,
// condivisione di schede. Ogni risposta negata (non esiste, non è tuo amico, è privato, è stato cancellato) è la stessa 404:
// chi chiede non deve poter distinguere. L'autenticazione (cookie same-origin o Bearer) l'ha già fatta api.ts.

import type { IncomingMessage, ServerResponse } from 'node:http'
import { normUuid } from '../common/docs.ts'
import { decodeCursor, feedPage, workoutDetail } from './feed.ts'
import { compareWith, PERIODS, profileOf } from './profilo.ts'
import { CATALOG } from './catalog.ts'
import { bestByCatalog, sinceOf } from './social.ts'
import { HttpError, SECURITY_HEADERS, sendJson } from './http.ts'
import type { Store, User } from './store.ts'

export const notFound = () => new HttpError(404, 'non trovato')

export function createSocialApi(store: Store) {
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

  return async function handle(req: IncomingMessage, res: ServerResponse, path: string, query: URLSearchParams, user: User): Promise<boolean> {
    const method = req.method ?? 'GET'

    // gli allenamenti degli amici, dal più recente: tu non ci sei (i tuoi li vedi già)
    if (path === '/api/feed' && method === 'GET') {
      const { items, next } = feedPage(store, store.friends(user.id).amici, cursorOf(query))
      sendJson(res, 200, { allenamenti: items, prossimo: next })
      return true
    }

    const list = /^\/api\/amici\/(\d+)\/allenamenti$/.exec(path)
    if (list && method === 'GET') {
      const { items, next } = feedPage(store, [ownerFor(user, Number(list[1]))], cursorOf(query))
      sendJson(res, 200, { allenamenti: items, prossimo: next })
      return true
    }

    const one = /^\/api\/amici\/(\d+)\/allenamenti\/([0-9A-Fa-f-]{36})(?:\/foto\/([0-9a-f]{64}))?$/.exec(path)
    if (one && method === 'GET') {
      const { owner, uuid, w } = visibleWorkout(user, Number(one[1]), one[2])
      if (!one[3]) { sendJson(res, 200, workoutDetail(store, owner, uuid, w)); return true }
      // la foto si serve solo se e' una di quelle dell'allenamento: le foto dei progressi (misure) e degli esercizi non passano di qui
      const bytes = w.photos?.includes(one[3]) ? store.getPhoto(owner.id, one[3]) : null
      if (!bytes) throw notFound()
      res.writeHead(200, { 'content-type': 'image/jpeg', 'cache-control': 'private, no-cache', ...SECURITY_HEADERS })
      res.end(bytes)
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
}
