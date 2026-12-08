// The Italian API names, for clients that do not update together with the server: the iPhone installed with AltStore, a page
// of the previous web version still open, and the yG site (`/portale/*`). An old path or query is rewritten to the new one at
// the door, and the JSON answer gets its old keys back, with one map per route (never a global one: `name` is sometimes `nome`).
// Only what was released on `main` is here, plus blue and green, which is released before this. Delete this file once every installed client speaks English.

import type { ServerResponse } from 'node:http'
import { rewriteJson } from './http.ts'
import type { Slot } from './routing.ts'
import type { Summary } from './summary.ts'

type Obj = Record<string, unknown>
type Back = (body: any) => unknown

const FRIEND_STATUS: Obj = { none: 'nessuno', friends: 'amici', sent: 'inviata', received: 'ricevuta' }

/** Gives the old keys back, at any depth, and the old values of the keys in `values`. Not for answers that carry user documents. */
const keys = (map: Record<string, string>, values: Record<string, Obj> = { status: FRIEND_STATUS }): Back => {
  const walk = (v: unknown): unknown =>
    Array.isArray(v) ? v.map(walk)
      : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [map[k] ?? k, values[k]?.[x as string] ?? walk(x)]))
        : v
  return walk
}

const IMPORT_ERRORS: Obj = { invalid: 'invalido', version: 'versione', dropped: 'scartati', 'too many photos': 'troppe foto', 'account not empty': 'account non vuoto' }
const importKeys = keys({
  counts: 'conteggi', orphans: 'orfani', dropped: 'scartati',
  exercises: 'esercizi', workouts: 'allenamenti', sets: 'serie', records: 'record', bodyWeights: 'pesate', templates: 'schede', measurements: 'misure',
})
const importBack: Back = (b) => {
  const out = importKeys(b) as Obj
  return 'error' in out ? { ...out, error: IMPORT_ERRORS[out.error as string] ?? out.error } : out
}

const summaryBack: Back = (b: Summary & { name: string; devices: unknown } | { error: string }) => 'error' in b ? b : {
  unita: b.unit, nome: b.name, dispositivi: b.devices,
  ultimo: b.lastWorkout && { data: b.lastWorkout.date, durataSec: b.lastWorkout.durationSec, volumeKg: b.lastWorkout.volumeKg, record: b.lastWorkout.records, nome: b.lastWorkout.name },
  trentaGiorni: { sessioni: b.last30Days.sessions, volumeKg: b.last30Days.volumeKg, record: b.last30Days.records, settimane: b.last30Days.weekStreak },
  ultimiRecord: b.recentRecords.map((r) => ({
    esercizio: r.exercise, pesoKg: r.weightKg, rip: r.reps, data: r.date, auto: r.auto,
    ...(r.seconds !== undefined ? { secondi: r.seconds } : {}), ...(r.distanceM !== undefined ? { distanzaM: r.distanceM } : {}),
  })),
}

// ---- blue and green (switchboard.ts) ----
export const OLD_SLOT: Record<Slot, string> = { blue: 'blu', green: 'verde' }
export const OLD_ROLE = { active: 'attivo', new: 'nuovo' } as const

/** `rilascio.json` in the shape of `release.json`; `parseRelease` validates it. */
export function releaseFromOld(raw: any): unknown {
  return { active: raw.attivo === 'verde' ? 'green' : 'blue', users: raw.utenti, percent: raw.percentuale, commit: { blue: raw.commit?.blu, green: raw.commit?.verde } }
}

/** The Versions page of the previous web version: without it nobody could promote the new one. */
const releaseBack = keys({
  active: 'attivo', new: 'nuovo', users: 'utenti', percent: 'percentuale', busy: 'occupato', slots: 'slot', ...OLD_SLOT,
  role: 'ruolo', up: 'su', subject: 'soggetto', seconds: 'secondi', restarts: 'riavvii', errors5xx: 'errori5xx', clientErrors: 'erroriClient', names: 'nomi',
  checkedAt: 'controllatoAt', answers: 'risposte',
}, { active: OLD_SLOT, new: OLD_SLOT, role: OLD_ROLE })

const ROUTES: [RegExp, string, Back?][] = [
  [/^\/api\/io$/, '/api/me', keys({ name: 'nome' })],
  [/^\/api\/errore$/, '/api/client-error'],
  [/^\/api\/foto\//, '/api/photos/'],
  [/^\/api\/importa$/, '/api/import', importBack],
  [/^\/api\/amici$/, '/api/friends', keys({ friends: 'amici', received: 'ricevute', sent: 'inviate', status: 'stato' })],
  [/^\/api\/amici\/cerca$/, '/api/friends/search', keys({ users: 'utenti', status: 'stato' })],
  [/^\/api\/amici\/(\d+)\/accetta$/, '/api/friends/$1/accept'],
  [/^\/api\/amici\/(\d+)$/, '/api/friends/$1'],
  [/^\/api\/inviti$/, '/api/invites', keys({ code: 'codice', expiresAt: 'scade' })],
  [/^\/api\/inviti\//, '/api/invites/', keys({ friend: 'amico' })],
  [/^\/api\/classifica\//, '/api/leaderboard/', keys({ rows: 'righe', you: 'tu' })],
  [/^\/api\/lega$/, '/api/league', keys({ rows: 'righe', you: 'tu' })],
  [/^\/api\/novita$/, '/api/news', keys({ events: 'eventi', overtook: 'sorpasso' })],
  [/^\/api\/dispositivi(?=\/|$)/, '/api/devices', keys({ devices: 'dispositivi' })],
  [/^\/api\/recupero$/, '/api/rest-timer'],
  [/^\/api\/rilascio$/, '/api/release', releaseBack],
  [/^\/api\/rilascio\/conosciuti$/, '/api/release/heard-from', releaseBack],
  [/^\/api\/rilascio\/indietro$/, '/api/release/rollback', releaseBack],
  [/^\/api\/rilascio\/controlla$/, '/api/release/check', releaseBack],
  [/^\/api\/rilascio\/aggiorna$/, '/api/release/update', releaseBack],
  [/^\/api\/rilascio\/promuovi$/, '/api/release/promote', releaseBack],
  [/^\/portale\/sincronizza$/, '/portal/sync', keys({ users: 'utenti' })],
  [/^\/portale\/riepilogo$/, '/portal/summary', summaryBack],
  [/^\/portale\/dispositivi\//, '/portal/devices/'],
  [/^\/portale\/backup$/, '/portal/backup'],
  [/^\/catalogo\.json$/, '/catalog.json'],
  [/^\/benvenuto\.(html|css|js|mp4)$/, '/welcome.$1'],
  [/^\/invito\//, '/invite/'],
]
const QUERY: Record<string, string> = { dopo: 'after', formato: 'format', modo: 'mode', primo: 'first', nome: 'name' }
const QUERY_VALUES: Record<string, string> = { unisci: 'merge', sostituisci: 'replace' }

/** Path and query of a request with today's names; for an old path it also books the old keys of the answer. */
export function modernize(res: ServerResponse, url: URL): { path: string; query: URLSearchParams } {
  const query = new URLSearchParams()
  for (const [k, v] of url.searchParams) query.append(QUERY[k] ?? k, k === 'modo' ? QUERY_VALUES[v] ?? v : v)
  const route = ROUTES.find(([re]) => re.test(url.pathname))
  if (!route) return { path: url.pathname, query }
  if (route[2]) rewriteJson.set(res, route[2])
  return { path: url.pathname.replace(route[0], route[1]), query }
}

/**
 * `POST /api/sync` kept its path, so an old client is told by its body: it sends `formato`, or nothing, and reads `rifiutati` and
 * `scartati`. Getting this wrong loses data: a client that does not see its rejected documents believes they were saved.
 */
export function syncFormat(res: ServerResponse, body: { format?: unknown; formato?: unknown }): unknown {
  if (body.format !== undefined) return body.format
  rewriteJson.set(res, (b: any) => 'error' in b ? b : {
    rev: b.rev, rifiutati: b.rejected, scartati: b.dropped.map((d: { kind: string; uuid: string; error: string }) => ({ kind: d.kind, uuid: d.uuid, errore: d.error })),
  })
  return body.formato
}
