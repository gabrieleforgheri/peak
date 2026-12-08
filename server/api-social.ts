// Phase 9 of the API: feed and detail of friends' workouts, likes and comments, profile, comparison, leaderboards,
// sharing of plans. Every denied answer (does not exist, not your friend, private, deleted) is the same 404:
// whoever asks must not be able to tell them apart. Authentication (same-origin cookie or Bearer) was already done by api.ts.

import type { IncomingMessage, ServerResponse } from 'node:http'
import { normUuid } from '../common/docs.ts'
import { decodeCursor, feedPage, workoutDetail } from './feed.ts'
import { compareWith, mutedBy, PERIODS, profileOf } from './profile.ts'
import { createLimiter } from './limit.ts'
import type { Push } from './push.ts'
import { CATALOG } from './catalog.ts'
import { bestByCatalog, sinceOf } from './social.ts'
import { importPlan, MAX_SHARES, planOf } from './shares.ts'
import { HttpError, readJson, SECURITY_HEADERS, sendJson } from './http.ts'
import type { Store, User } from './store.ts'

export const notFound = () => new HttpError(404, 'not found')

/** Text of a comment: plain, 1 to 500 characters (code points), without control characters (newline allowed) or direction marks. */
export function cleanComment(raw: unknown): string | null {
  if (typeof raw !== 'string') return null
  const text = raw.trim()
  const n = [...text].length
  return n >= 1 && n <= 500 && !/[\u0000-\u0009\u000b-\u001f\u007f\u202a-\u202e\u2066-\u2069]/.test(text) ? text : null
}
const tooMany = () => new HttpError(429, 'too many requests')
const MAX_COMMENTS_PER_WORKOUT = 200

export function createSocialApi(store: Store, push: Push, baseUrl: string) {
  const likeLimit = createLimiter(60, 60_000), commentLimit = createLimiter(20, 60_000)
  const shareLimit = createLimiter(10, 3600_000), importLimit = createLimiter(10, 60_000), publicLimit = createLimiter(60, 60_000)
  /** Notifies the owner (not oneself, not someone who muted the author): push merges bursts. */
  const notifyOwner = (owner: number, actor: User) => {
    if (actor.id !== owner && !mutedBy(store, owner).has(actor.username.toLowerCase())) push.notifySocial(owner)
  }
  /** The owner of a workout that `me` may look at: oneself or a friend. Otherwise the usual 404. */
  const ownerFor = (me: User, id: number) => {
    const p = store.person(id)
    if (!p || (id !== me.id && !store.areFriends(me.id, id))) throw notFound()
    return { id: p.id, username: p.username, name: p.name }
  }
  const cursorOf = (query: URLSearchParams) => {
    const text = query.get('cursor')
    if (!text) return null
    const c = decodeCursor(text)
    if (!c) throw new HttpError(400, 'cursor')
    return c
  }

  /** A workout that `me` may look at now: the owner is oneself or a friend, and the workout is live, finished and 'friends'. */
  const visibleWorkout = (me: User, id: number, rawUuid: string) => {
    const owner = ownerFor(me, id)
    const uuid = normUuid(rawUuid)
    const w = uuid ? store.friendWorkout(id, uuid) : null
    if (!uuid || !w) throw notFound()
    return { owner, uuid, w }
  }

  /**
   * The link of a plan, opened by anyone (even without an account): only the plan and the name of who made it.
   * Unknown, revoked or broken link, or deleted plan: the same 404. Per address: 60 requests a minute.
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

    // friends' workouts, newest first: you are not in it (you already see your own)
    if (path === '/api/feed' && method === 'GET') {
      const { items, next } = feedPage(store, user.id, store.friends(user.id).friends, cursorOf(query))
      sendJson(res, 200, { workouts: items, next })
      return true
    }

    const list = /^\/api\/friends\/(\d+)\/workouts$/.exec(path)
    if (list && method === 'GET') {
      const { items, next } = feedPage(store, user.id, [ownerFor(user, Number(list[1]))], cursorOf(query))
      sendJson(res, 200, { workouts: items, next })
      return true
    }

    const one = /^\/api\/friends\/(\d+)\/workouts\/([0-9A-Fa-f-]{36})(?:\/photos\/([0-9a-f]{64}))?$/.exec(path)
    if (one && method === 'GET') {
      const { owner, uuid, w } = visibleWorkout(user, Number(one[1]), one[2])
      if (!one[3]) { sendJson(res, 200, workoutDetail(store, user.id, owner, uuid, w)); return true }
      // a photo is served only if it is one of the workout's: progress photos (measurements) and exercise photos do not pass here
      const bytes = w.photos?.includes(one[3]) ? store.getPhoto(owner.id, one[3]) : null
      if (!bytes) throw notFound()
      res.writeHead(200, { 'content-type': 'image/jpeg', 'cache-control': 'private, no-cache', ...SECURITY_HEADERS })
      res.end(bytes)
      return true
    }

    // likes and comments: whoever can see the workout can take part (the owner too, without notifying oneself)
    const act = /^\/api\/friends\/(\d+)\/workouts\/([0-9A-Fa-f-]{36})\/(likes|comments)(?:\/(\d+))?$/.exec(path)
    if (act) {
      const { owner, uuid } = visibleWorkout(user, Number(act[1]), act[2])
      const likesNow = () => store.socialOf(owner.id, user.id, [uuid]).get(uuid)!.likes
      if (act[3] === 'likes' && !act[4] && (method === 'POST' || method === 'DELETE')) {
        if (!likeLimit(`l${user.id}`)) throw tooMany()
        if (method === 'POST') { if (store.addLike(owner.id, uuid, user.id)) notifyOwner(owner.id, user) }
        else store.removeLike(owner.id, uuid, user.id)
        sendJson(res, 200, { likes: likesNow() })
        return true
      }
      if (act[3] === 'comments' && !act[4] && method === 'POST') {
        if (!commentLimit(`c${user.id}`)) throw tooMany()
        const text = cleanComment(((await readJson(req, 4096)) as { text?: unknown }).text)
        if (text === null) throw new HttpError(400, 'text')
        if (store.commentCount(owner.id, uuid) >= MAX_COMMENTS_PER_WORKOUT) throw new HttpError(409, 'too many comments')
        const id = store.addComment(owner.id, uuid, user.id, text)
        notifyOwner(owner.id, user)
        sendJson(res, 200, { comment: store.commentsOf(owner.id, uuid, user.id).find((c) => c.id === id) })
        return true
      }
      if (act[3] === 'comments' && act[4] && method === 'DELETE') {
        // deleted by whoever wrote it, or by the owner of the workout (any comment)
        if (!store.deleteComment(owner.id, uuid, Number(act[4]), user.id)) throw notFound()
        sendJson(res, 200, { ok: true })
        return true
      }
    }

    // news on your workouts: likes and comments since you last read them, grouped by workout.
    // Recomputed at every request with the visibility and mute rules of now.
    if (path === '/api/notifications' && method === 'GET') {
      const seen = store.seenAt(user.id)
      const ok = new Set(store.friends(user.id).friends.map((p) => p.id))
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
      const unread = [...groups.values()].flatMap((g) => g ? [{
        owner: user.id, workout: g.workout, name: g.name, likes: g.likes, comments: g.comments, last: g.last,
        people: g.people.sort((a, b) => b.at - a.at).slice(0, 3).map(({ username, name }) => ({ username, name })),
      }] : []).sort((a, b) => b.last - a.last)
      sendJson(res, 200, { unread, seenAt: seen })
      return true
    }
    if (path === '/api/notifications/read' && method === 'POST') { store.markSeen(user.id); sendJson(res, 200, { ok: true }); return true }

    // shares by link: create, list, revoke. The plain token is only ever in the answer that creates it.
    if (path === '/api/shares' && method === 'POST') {
      if (!shareLimit(`s${user.id}`)) throw tooMany()
      const { kind, uuid } = (await readJson(req, 1024)) as { kind?: unknown; uuid?: unknown }
      const id = normUuid(uuid)
      if (kind !== 'template' && kind !== 'program') throw new HttpError(400, 'kind')
      if (!id || !store.docsOfKind(user.id, kind).some((d) => d.uuid === id)) throw notFound()
      const made = store.createShare(user.id, kind, id, MAX_SHARES)
      if (!made) throw new HttpError(409, 'too many shares')
      sendJson(res, 200, { id: made.id, token: made.token, url: `${baseUrl}/shared/${made.token}` })
      return true
    }
    if (path === '/api/shares' && method === 'GET') {
      const names = new Map([...store.docsOfKind(user.id, 'template'), ...store.docsOfKind(user.id, 'program')].map((d) => [`${d.kind}:${d.uuid}`, d.data.name]))
      sendJson(res, 200, { shares: store.listShares(user.id).map((r) => ({ id: r.id, kind: r.kind, uuid: r.uuid, name: names.get(`${r.kind}:${r.uuid}`) ?? '', createdAt: r.created_at })) })
      return true
    }
    const share = /^\/api\/shares\/(\d{1,12})$/.exec(path)
    if (share && method === 'DELETE') {
      if (!store.revokeShare(user.id, Number(share[1]))) throw notFound()
      sendJson(res, 200, { ok: true })
      return true
    }
    // imports the plan of a link into your account (templates and, if missing, exercises): normal documents that then sync
    const imp = /^\/api\/c\/([^/]+)\/import$/.exec(path)
    if (imp && method === 'POST') {
      if (!importLimit(`i${user.id}`)) throw tooMany()
      const found = store.findShare(imp[1])
      const plan = found ? planOf(store, found) : null
      if (!plan) throw notFound()
      sendJson(res, 200, importPlan(store, user.id, plan))
      return true
    }

    // the exercises that have a leaderboard among you and your friends (with the period, like `GET /api/leaderboard/<catalog>`)
    if (path === '/api/leaderboards' && method === 'GET') {
      const since = sinceOf(query.get('period'))
      if (since === null) throw new HttpError(400, 'period')
      const names = new Map(CATALOG.map((e) => [e.id, e.it]))
      const rows = new Map<string, { catalog: string; name: string; participants: number; me: boolean }>()
      for (const p of [{ id: user.id }, ...store.friends(user.id).friends]) {
        for (const [catalog, b] of bestByCatalog(store.live(p.id), since)) {
          const r = rows.get(catalog) ?? rows.set(catalog, { catalog, name: names.get(catalog) ?? b.name, participants: 0, me: false }).get(catalog)!
          r.participants++
          if (p.id === user.id) r.me = true
        }
      }
      sendJson(res, 200, { exercises: [...rows.values()].sort((a, b) => b.participants - a.participants || (a.name < b.name ? -1 : 1)) })
      return true
    }

    const profile = /^\/api\/friends\/(\d+)\/profile$/.exec(path)
    if (profile && method === 'GET') {
      ownerFor(user, Number(profile[1]))
      sendJson(res, 200, profileOf(store, user.id, store.person(Number(profile[1]))!))
      return true
    }

    const compare = /^\/api\/friends\/(\d+)\/compare$/.exec(path)
    if (compare && method === 'GET') {
      const id = Number(compare[1])
      if (id === user.id) throw notFound()
      ownerFor(user, id)
      const days = Number(query.get('period') ?? 30)
      if (!(PERIODS as readonly number[]).includes(days)) throw new HttpError(400, 'period')
      sendJson(res, 200, compareWith(store, store.person(user.id)!, store.person(id)!, days))
      return true
    }

    return false
  }

  return { handle, pub }
}
