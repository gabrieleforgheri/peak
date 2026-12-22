// API for web and iPhone: sync, photos, import, backup, devices.
// Everything acts for the signed-in user; every incoming document goes through parseDoc (trust boundary).
// The old Italian routes are rewritten before they get here (legacy.ts).

import { createHash } from 'node:crypto'
import type { IncomingMessage, ServerResponse } from 'node:http'
import { isoSec } from '../common/docs.ts'
import { exportBackup, parseBackup, planImport, serializeBackup } from './backup.ts'
import type { Auth } from './auth.ts'
import { endpointOk, type Push } from './push.ts'
import { HttpError, readBody, readJson, sendJson, SECURITY_HEADERS } from './http.ts'
import type { Person, Store, WireDoc } from './store.ts'
import { activityOf, bestByCatalog, bestByCatalogAt, sharedView, sinceOf } from './social.ts'
import { createSocialApi } from './api-social.ts'
import { syncFormat } from './legacy.ts'
import type { Animations } from './animations.ts'

const MAX_SYNC_BODY = 4_000_000
const MAX_SYNC_DOCS = 1000
const MAX_IMPORT_BODY = 32_000_000
const MAX_PHOTO = 1_000_000
const MAX_PHOTOS_PER_USER = 500

export function createApi(store: Store, auth: Auth, push: Push, commit: () => string, baseUrl = '', authors: readonly string[] = [], animations?: Animations) {
  const social = createSocialApi(store, push, baseUrl)
  /** Handles /api/*. Returns false if the path is not its own. */
  return async function handle(req: IncomingMessage, res: ServerResponse, path: string, query: URLSearchParams): Promise<boolean> {
    if (!path.startsWith('/api/')) return false
    const method = req.method ?? 'GET'

    if (path === '/api/health' && method === 'GET') { sendJson(res, 200, { ok: true, commit: commit() }); return true }

    // the only public path besides /api/health: the link of a shared plan (read only)
    if (social.pub(req, res, path)) return true

    const who = auth.userOf(req, 'api')
    if (!who) { sendJson(res, 401, { error: 'not signed in' }); return true }
    const { user } = who

    if (path === '/api/me' && method === 'GET') {
      sendJson(res, 200, { sub: user.sub, name: user.name || user.username, username: user.username, vapid: push.publicKey, since: user.created_at })
      return true
    }

    // the author of Peak (the first username of `PEAK_ADMIN` that exists) and your friendship status: for the welcome letter (11.7)
    if (path === '/api/author' && method === 'GET') {
      const author = authors.flatMap((a) => store.searchUsers(user.id, a).filter((p) => p.username.toLowerCase() === a))[0]
      sendJson(res, 200, { author: author ? { ...author, status: store.friendState(user.id, author.id) } : null })
      return true
    }

    // client JavaScript errors end up in the server log: on other people's phones there is no console to read
    if (path === '/api/client-error' && method === 'POST') {
      const body = (await readJson(req, 8192)) as { msg?: unknown; stack?: unknown; url?: unknown; ua?: unknown }
      console.log(`[client error] user ${user.id} ${String(body?.url ?? '').slice(0, 200)} | ${String(body?.msg ?? '').slice(0, 500)} | ${String(body?.ua ?? '').slice(0, 200)}\n${String(body?.stack ?? '').slice(0, 3000)}`)
      res.writeHead(204).end()
      return true
    }

    // the exercise animations: only for a signed-in person (the permission to show them is for this server, not for the world)
    if (animations && path === '/api/animations' && method === 'GET') {
      sendJson(res, 200, { ids: animations.available() })
      return true
    }
    const animation = /^\/api\/animations\/([a-z0-9-]{1,80})\.(gif|jpg)$/.exec(path)
    if (animations && animation && (method === 'GET' || method === 'HEAD')) {
      const file = animations.read(animation[1], animation[2] as 'gif' | 'jpg')
      if (!file) throw new HttpError(404, 'animation')
      const headers = { 'content-type': animation[2] === 'gif' ? 'image/gif' : 'image/jpeg', 'cache-control': 'private, max-age=604800', etag: file.etag, ...SECURITY_HEADERS }
      if (req.headers['if-none-match'] === file.etag) { res.writeHead(304, headers); res.end(); return true }
      res.writeHead(200, { ...headers, 'content-length': file.body.length })
      res.end(method === 'HEAD' ? undefined : file.body)
      return true
    }

    if (path === '/api/sync' && method === 'GET') {
      const after = Number(query.get('after') ?? 0)
      if (!Number.isInteger(after) || after < 0) throw new HttpError(400, 'after')
      sendJson(res, 200, store.pull(user.id, after, Number(query.get('format'))))
      return true
    }

    if (path === '/api/sync' && method === 'POST') {
      const body = (await readJson(req, MAX_SYNC_BODY)) as { docs?: unknown; format?: unknown; formato?: unknown }
      if (!Array.isArray(body?.docs) || body.docs.length > MAX_SYNC_DOCS) throw new HttpError(400, 'docs')
      sendJson(res, 200, store.push(user.id, body.docs as WireDoc[], Date.now(), syncFormat(res, body)))
      return true
    }

    const photo = /^\/api\/photos\/([0-9a-f]{64})$/.exec(path)
    if (photo && method === 'GET') {
      const bytes = store.getPhoto(user.id, photo[1])
      if (!bytes) throw new HttpError(404, 'photo')
      // addressed by its sha256: the content never changes
      res.writeHead(200, { 'content-type': 'image/jpeg', 'cache-control': 'private, max-age=31536000, immutable', ...SECURITY_HEADERS })
      res.end(bytes)
      return true
    }
    if (photo && method === 'PUT') {
      const bytes = await readBody(req, MAX_PHOTO)
      if (bytes.length < 4 || bytes[0] !== 0xff || bytes[1] !== 0xd8) throw new HttpError(400, 'not a JPEG')
      if (createHash('sha256').update(bytes).digest('hex') !== photo[1]) throw new HttpError(400, 'sha256 mismatch')
      if (!store.getPhoto(user.id, photo[1]) && store.photoCount(user.id) >= MAX_PHOTOS_PER_USER) throw new HttpError(409, 'too many photos')
      store.savePhoto(user.id, photo[1], bytes)
      sendJson(res, 200, { ok: true })
      return true
    }

    // The one path for every bulk operation: import a file, upload an iPhone's data, merge.
    if (path === '/api/import' && method === 'POST') {
      const mode = query.get('mode')
      if (mode !== 'merge' && mode !== 'replace') throw new HttpError(400, 'mode')
      const parsed = parseBackup(await readJson(req, MAX_IMPORT_BODY))
      if ('error' in parsed) { sendJson(res, 422, parsed); return true }
      // the first choice on an empty account: two devices cannot both make it
      if (query.get('first') === '1' && store.hasData(user.id)) { sendJson(res, 409, { error: 'account not empty' }); return true }
      const plan = planImport(parsed.file, store.live(user.id), mode)
      // `replace` deletes the rest: with dropped documents it would leave dangling references and lose data silently
      if (mode === 'replace' && plan.dropped > 0) { sendJson(res, 422, { error: 'dropped', dropped: plan.dropped }); return true }
      const added = [...plan.photos.keys()].filter((sha) => !store.getPhoto(user.id, sha)).length
      if (added > 0 && store.photoCount(user.id) + added > MAX_PHOTOS_PER_USER) throw new HttpError(409, 'too many photos')
      store.applyPlan(user.id, plan)
      sendJson(res, 200, { counts: plan.counts, orphans: plan.orphans, dropped: plan.dropped, rev: store.rev })
      return true
    }

    // ---- friends: every path checks the friendship, social.ts leaves out what is hidden ----
    if (path === '/api/friends' && method === 'GET') { sendJson(res, 200, store.friends(user.id)); return true }
    if (path === '/api/friends/search' && method === 'GET') {
      const users = store.searchUsers(user.id, query.get('q') ?? '').map((p) => ({ ...p, status: store.friendState(user.id, p.id) }))
      sendJson(res, 200, { users })
      return true
    }
    if (path === '/api/friends' && method === 'POST') {
      const { id } = (await readJson(req, 1024)) as { id?: unknown }
      if (!Number.isInteger(id) || id === user.id || !store.person(id as number)) throw new HttpError(404, 'user')
      sendJson(res, 200, { status: store.requestFriend(user.id, id as number) })
      return true
    }
    const friendRoute = /^\/api\/friends\/(\d+)(\/accept)?$/.exec(path)
    if (friendRoute) {
      const other = Number(friendRoute[1])
      if (friendRoute[2] && method === 'POST') {
        if (!store.acceptFriend(user.id, other)) throw new HttpError(404, 'request')
        sendJson(res, 200, { ok: true })
        return true
      }
      if (!friendRoute[2] && method === 'DELETE') { store.removeFriend(user.id, other); sendJson(res, 200, { ok: true }); return true }
      if (!friendRoute[2] && method === 'GET') {
        if (!store.areFriends(user.id, other)) throw new HttpError(403, 'not friends')
        const p = store.person(other)!
        sendJson(res, 200, { id: p.id, username: p.username, name: p.name, ...sharedView(store.live(other)) })
        return true
      }
    }
    if (path === '/api/invites' && method === 'POST') {
      sendJson(res, 200, store.createInvite(user.id))
      return true
    }
    const invite = /^\/api\/invites\/([A-Za-z0-9_-]{20,64})$/.exec(path)
    if (invite && method === 'POST') {
      const friend = store.useInvite(invite[1], user.id)
      if (!friend) throw new HttpError(404, 'invite')
      sendJson(res, 200, { friend: { id: friend.id, username: friend.username, name: friend.name } })
      return true
    }
    const board = /^\/api\/leaderboard\/([a-z0-9-]{1,80})$/.exec(path)
    if (board && method === 'GET') {
      // ?period=7|30|90|365 counts only the sets of that period (0 or missing = always); `workout` only if you can see that workout now
      const since = sinceOf(query.get('period'))
      if (since === null) throw new HttpError(400, 'period')
      const people: Person[] = [{ id: user.id, username: user.username, name: user.name }, ...store.friends(user.id).friends]
      const rows = people.flatMap((p) => {
        const b = bestByCatalogAt(store.live(p.id), since).get(board[1])
        if (!b) return []
        const open = b.workout && store.friendWorkout(p.id, b.workout) ? { workout: b.workout } : {}
        return [{ id: p.id, username: p.username, you: p.id === user.id, name: b.name, oneRm: b.oneRm, weight: b.weight, reps: b.reps, date: b.date, ...open }]
      }).sort((a, b) => b.oneRm - a.oneRm)
      sendJson(res, 200, { catalog: board[1], rows })
      return true
    }
    // the league: you and your friends, with the training numbers (the client sorts by what is chosen)
    if (path === '/api/league' && method === 'GET') {
      const people: Person[] = [{ id: user.id, username: user.username, name: user.name }, ...store.friends(user.id).friends]
      sendJson(res, 200, { rows: people.map((p) => ({ id: p.id, username: p.username, you: p.id === user.id, ...activityOf(store.live(p.id)) })) })
      return true
    }
    if (path === '/api/news' && method === 'GET') {
      const since = Date.now() - 14 * 86_400_000
      const mine = bestByCatalog(store.live(user.id))
      const events = store.friends(user.id).friends.flatMap((p) =>
        [...bestByCatalog(store.live(p.id)).values()].filter((b) => b.date >= since).map((b) => ({
          id: p.id, username: p.username, catalog: b.catalog, name: b.name, oneRm: b.oneRm, weight: b.weight, reps: b.reps, date: b.date,
          overtook: (mine.get(b.catalog)?.oneRm ?? Infinity) < b.oneRm,
        })))
        .sort((a, b) => b.date - a.date).slice(0, 30)
      sendJson(res, 200, { events })
      return true
    }

    if (path === '/api/backup' && method === 'GET') {
      const now = Date.now()
      const text = serializeBackup(exportBackup(store.live(user.id), (sha) => store.getPhoto(user.id, sha), now))
      res.writeHead(200, {
        'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store',
        'content-disposition': `attachment; filename="Peak-${isoSec(now).slice(0, 10)}.json"`, ...SECURITY_HEADERS,
      })
      res.end(text)
      return true
    }

    if (path === '/api/devices' && method === 'GET') { sendJson(res, 200, { devices: store.listDevices(user.id) }); return true }
    const dev = /^\/api\/devices\/(\d+)$/.exec(path)
    if (dev && method === 'DELETE') {
      if (!store.deleteDevice(user.id, Number(dev[1]))) throw new HttpError(404, 'device')
      sendJson(res, 200, { ok: true })
      return true
    }

    // Web Push: the browser's subscription and the time the rest ends
    if (path === '/api/push' && (method === 'POST' || method === 'DELETE')) {
      const { endpoint, social } = (await readJson(req, 4096)) as { endpoint?: unknown; social?: unknown }
      if (!endpointOk(endpoint)) throw new HttpError(400, 'endpoint')
      if (method === 'POST') push.subscribe(user.id, endpoint, social === true)
      else push.unsubscribe(user.id, endpoint)
      sendJson(res, 200, { ok: true })
      return true
    }
    if (path === '/api/rest-timer' && (method === 'POST' || method === 'DELETE')) {
      // `fine`: what a page of the previous web version sends (see legacy.ts)
      const { endpoint, fine, endsAt = fine } = (await readJson(req, 4096)) as { endpoint?: unknown; endsAt?: unknown; fine?: unknown }
      if (!endpointOk(endpoint)) throw new HttpError(400, 'endpoint')
      if (method === 'DELETE') { push.cancel(user.id, endpoint); sendJson(res, 200, { ok: true }); return true }
      if (typeof endsAt !== 'number' || !push.schedule(user.id, endpoint, endsAt)) throw new HttpError(400, 'endsAt')
      sendJson(res, 200, { ok: true })
      return true
    }

    if (await social.handle(req, res, path, query, user)) return true

    throw new HttpError(404, 'not found')
  }
}
