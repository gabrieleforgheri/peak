// Blue and green: who goes to which version. Pure functions, no disk and no network: the switchboard uses them (switchboard.ts).
// With the same state a user is always on the same version: either they are in the list by name, or their bucket
// (a stable hash of the id, 0-99) is below the percentage. Raising the percentage adds people, it never moves anyone back.

import { createHash } from 'node:crypto'

export type Slot = 'blue' | 'green'
export const SLOTS: readonly Slot[] = ['blue', 'green']

export interface Release {
  /** The stable version; the other one is the "new" one. */
  active: Slot
  /** Usernames (lowercase) that are on the new one. */
  users: string[]
  /** 0-100: how many of the others are on the new one. */
  percent: number
  /** Last commit seen in each version (short). */
  commit: Record<Slot, string>
}

export const initialRelease = (): Release => ({ active: 'blue', users: [], percent: 0, commit: { blue: '', green: '' } })

export const other = (s: Slot): Slot => (s === 'blue' ? 'green' : 'blue')
export const newSlot = (r: Release): Slot => other(r.active)

/** A username the way it is compared: no spaces around, lowercase. */
export const normName = (s: string) => s.trim().toLowerCase()

/** Validates a list of usernames from outside (null if it is no good). */
export function parseUsers(raw: unknown): string[] | null {
  if (!Array.isArray(raw) || raw.length > 100) return null
  const out: string[] = []
  for (const x of raw) {
    if (typeof x !== 'string') return null
    const n = normName(x)
    if (n.length === 0 || n.length > 64) return null
    if (!out.includes(n)) out.push(n)
  }
  return out
}

export const percentOk = (p: unknown): p is number => typeof p === 'number' && Number.isInteger(p) && p >= 0 && p <= 100

/** The file `release.json`, read with suspicion: anything wrong = initial state, that is everybody on the active version. */
export function parseRelease(raw: unknown): Release {
  const r = raw as Partial<Release> | null
  if (!r || typeof r !== 'object') return initialRelease()
  const users = parseUsers(r.users)
  if ((r.active !== 'blue' && r.active !== 'green') || !users || !percentOk(r.percent)) return initialRelease()
  const c = (r.commit ?? {}) as Partial<Record<Slot, unknown>>
  const hex = (v: unknown) => (typeof v === 'string' && /^[0-9a-f]{0,40}$/.test(v) ? v : '')
  return { active: r.active, users, percent: r.percent, commit: { blue: hex(c.blue), green: hex(c.green) } }
}

/** A user's bucket: stable over time, independent of the state. The seed stays as it was born: changing it would reshuffle everybody. */
export const bucket = (userId: number): number => createHash('sha256').update(`peak-rilascio:${userId}`).digest().readUInt32BE(0) % 100

export interface Who { id: number; username: string }

/** Is this user on the new version? Someone not identified (no session) never is. */
export function goesToNew(r: Release, u: Who | null): boolean {
  if (!u) return false
  return r.users.includes(normName(u.username)) || bucket(u.id) < r.percent
}

/**
 * The version to send the request to, or null if none is up. If the wanted one is down the other takes over
 * (fail open): the wrong version is better than none.
 */
export function slotFor(r: Release, u: Who | null, up: Record<Slot, boolean>): Slot | null {
  const wanted = goesToNew(r, u) ? newSlot(r) : r.active
  if (up[wanted]) return wanted
  return up[other(wanted)] ? other(wanted) : null
}
