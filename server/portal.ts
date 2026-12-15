// The API that yG uses from its server (yrb4g.com/account/peak): summary, devices, backup, access.
// It has its own port, which NPM does not publish: only the site reaches it, with a token (YG_PORTAL_TOKEN, 32+ characters).
// Modelled on ruscello/src/portale.ts. It never creates users: if Peak does not know the person, it answers 404.
// The site still calls `/portale/*` with the Italian keys: legacy.ts.

import { timingSafeEqual } from 'node:crypto'
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http'
import { exportBackup, serializeBackup } from './backup.ts'
import { modernize } from './legacy.ts'
import { HttpError, readJson, sendJson, SECURITY_HEADERS } from './http.ts'
import { summarize } from './summary.ts'
import type { Store } from './store.ts'
import { isoSec } from '../common/docs.ts'

export const tokenOk = (given: string, expected: string): boolean => {
  const a = Buffer.from(given), b = Buffer.from(expected)
  return a.length === b.length && timingSafeEqual(a, b)
}

/** Builds the portal server, or nothing if the token is missing or short (wrong configuration, not an open door). */
export function createPortal(store: Store, token: string | undefined) {
  if (!token || token.length < 32) return null

  async function route(req: IncomingMessage, res: ServerResponse) {
    const url = new URL(req.url ?? '/', 'http://x')
    const bearer = /^Bearer (.+)$/.exec(String(req.headers.authorization ?? ''))
    if (!bearer || !tokenOk(bearer[1], token!)) throw new HttpError(401, 'token')
    const { path } = modernize(res, url)
    const method = req.method ?? 'GET'

    if (path === '/portal/sync' && method === 'POST') {
      const body = (await readJson(req, 1_000_000)) as { emails?: unknown }
      const emails = Array.isArray(body?.emails) ? body.emails.filter((e): e is string => typeof e === 'string') : []
      // an empty list is almost certainly authentik not answering: nobody gets disconnected
      if (emails.length === 0) throw new HttpError(400, 'empty list')
      sendJson(res, 200, store.revokeAccessExcept(emails))
      return
    }

    const user = store.findUser(url.searchParams.get('sub') ?? '', url.searchParams.get('email') ?? '')
    if (!user) throw new HttpError(404, 'unknown user')

    // the person deleted their account on yrb4g.com: `deploy/bin/accounts.py` of the yG repo calls this, after the 14 days
    if (path === '/portal/user' && method === 'DELETE') {
      store.deleteUser(user.id)
      sendJson(res, 200, { ok: true })
      return
    }
    if (path === '/portal/summary' && method === 'GET') {
      sendJson(res, 200, { ...summarize(store.live(user.id)), devices: store.listDevices(user.id), name: user.name || user.username })
      return
    }
    const dev = /^\/portal\/devices\/(\d+)$/.exec(path)
    if (dev && method === 'DELETE') {
      if (!store.deleteDevice(user.id, Number(dev[1]))) throw new HttpError(404, 'device')
      sendJson(res, 200, { ok: true })
      return
    }
    if (path === '/portal/backup' && method === 'GET') {
      const now = Date.now()
      const text = serializeBackup(exportBackup(store.live(user.id), (sha) => store.getPhoto(user.id, sha), now))
      res.writeHead(200, {
        'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store',
        'content-disposition': `attachment; filename="Peak-${isoSec(now).slice(0, 10)}.json"`, ...SECURITY_HEADERS,
      })
      res.end(text)
      return
    }
    throw new HttpError(404, 'not found')
  }

  return createServer((req, res) => {
    route(req, res).catch((err) => {
      if (res.headersSent) return void res.end()
      if (err instanceof HttpError) return sendJson(res, err.status, { error: err.message })
      console.error('portal', req.method, req.url, err)
      sendJson(res, 500, { error: 'internal error' })
    })
  })
}
