// Small HTTP tools: body with a limit, JSON, cookies, escaping, security headers.

import type { IncomingMessage, ServerResponse } from 'node:http'

export class HttpError extends Error {
  status: number
  constructor(status: number, message: string) { super(message); this.status = status }
}

/** Reads the body up to `limit` bytes; beyond that, 413 without keeping it in memory. */
export function readBody(req: IncomingMessage, limit: number): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const declared = Number(req.headers['content-length'] ?? 0)
    if (declared > limit) { req.resume(); return reject(new HttpError(413, 'too large')) }
    const chunks: Buffer[] = []
    let size = 0
    req.on('data', (c: Buffer) => {
      size += c.length
      if (size > limit) { reject(new HttpError(413, 'too large')); req.destroy(); return }
      chunks.push(c)
    })
    req.on('end', () => resolve(Buffer.concat(chunks)))
    req.on('error', reject)
  })
}

export async function readJson(req: IncomingMessage, limit: number): Promise<unknown> {
  let body: unknown
  try { body = JSON.parse((await readBody(req, limit)).toString('utf8')) } catch (e) {
    if (e instanceof HttpError) throw e
    throw new HttpError(400, 'invalid JSON')
  }
  // `null` would make the callers' destructuring throw: 500 instead of 400
  if (body === null) throw new HttpError(400, 'invalid JSON')
  return body
}

/** Answers to rewrite before they leave (legacy.ts: the old keys for a client that used an old route). */
export const rewriteJson = new WeakMap<ServerResponse, (body: unknown) => unknown>()

export function sendJson(res: ServerResponse, status: number, body: unknown, extra: Record<string, string> = {}) {
  const text = JSON.stringify(rewriteJson.get(res)?.(body) ?? body)
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', ...extra })
  res.end(text)
}

export function cookies(req: IncomingMessage): Record<string, string> {
  const out: Record<string, string> = {}
  for (const part of (req.headers.cookie ?? '').split(';')) {
    const i = part.indexOf('=')
    if (i > 0) { try { out[part.slice(0, i).trim()] = decodeURIComponent(part.slice(i + 1).trim()) } catch { /* broken cookie: ignored */ } }
  }
  return out
}

export const escapeHtml = (s: string): string =>
  s.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!)

/** Italian unless the browser's first language is another one; Spanish if it is Spanish, English for the rest. */
export function langOf(req: IncomingMessage): 'it' | 'en' | 'es' {
  const first = String(req.headers['accept-language'] ?? '').split(',')[0]?.trim().toLowerCase() ?? ''
  return first === '' || first.startsWith('it') ? 'it' : first.startsWith('es') ? 'es' : 'en'
}

export const SECURITY_HEADERS: Record<string, string> = {
  'x-content-type-options': 'nosniff',
  'referrer-policy': 'same-origin',
  'cross-origin-opener-policy': 'same-origin',
  'strict-transport-security': 'max-age=31536000',
}

/** CSP of the app (static): no external scripts, images from us, blob and data. */
export const APP_CSP = "default-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; connect-src 'self'; "
  + "manifest-src 'self'; worker-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'"
/** CSP of the server's own pages: no scripts; no form-action because the confirmation redirects to peak://. */
export const PAGE_CSP = "default-src 'none'; style-src 'unsafe-inline'; img-src 'self'; frame-ancestors 'none'; base-uri 'none'"
