// Fase 9 dell'API: feed e dettaglio degli allenamenti degli amici, mi piace e commenti, profilo, confronto, classifiche,
// condivisione di schede. Ogni risposta negata (non esiste, non è tuo amico, è privato, è stato cancellato) è la stessa 404:
// chi chiede non deve poter distinguere. L'autenticazione (cookie same-origin o Bearer) l'ha già fatta api.ts.

import type { IncomingMessage, ServerResponse } from 'node:http'
import { decodeCursor, feedPage } from './feed.ts'
import { HttpError, sendJson } from './http.ts'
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

    return false
  }
}
