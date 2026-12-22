// SQLite (node:sqlite, WAL): users, sessions, devices, synced documents, photos.
// Several processes can open the same file (the two versions of blue and green): the `rev` counter lives in the database,
// it goes up in the same IMMEDIATE transaction as the write, and `pull` reads documents and rev in a single transaction.

import { DatabaseSync } from 'node:sqlite'
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto'
import { mkdirSync } from 'node:fs'
import { join } from 'node:path'
import {
  FIELD_FORMAT, KEEP_IF_ABSENT, KIND_FORMAT, KINDS, LEGACY_SETTINGS, SETTING_DEFAULTS, normUuid, parseDoc, upgradeDoc, type DocDataMap, type Kind, type LiveDoc, type SetDoc, type WorkoutDoc,
  type MuscleGroup,
} from '../common/docs.ts'
import { matchByName } from '../common/catalog.ts'
import { isGlyph, suggestedGlyph } from '../common/glyph.ts'
import type { ImportPlan } from './backup.ts'
import { CATALOG } from './catalog.ts'

const SCHEMA = `
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY, sub TEXT NOT NULL UNIQUE, email TEXT NOT NULL DEFAULT '',
  username TEXT NOT NULL DEFAULT '', name TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS users_email ON users(email);
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id), expires_at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS devices (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id), name TEXT NOT NULL,
  token_hash TEXT NOT NULL UNIQUE, created_at INTEGER NOT NULL, used_at INTEGER);
CREATE TABLE IF NOT EXISTS docs (
  user_id INTEGER NOT NULL, kind TEXT NOT NULL, uuid TEXT NOT NULL, data TEXT, m INTEGER NOT NULL,
  rev INTEGER NOT NULL, deleted INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (user_id, kind, uuid)) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS docs_rev ON docs(user_id, rev);
CREATE TABLE IF NOT EXISTS photos (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, sha TEXT NOT NULL, data BLOB NOT NULL,
  created_at INTEGER NOT NULL, UNIQUE(user_id, sha));
-- the sets of a workout (friends' feed and detail): index on the JSON expression, only on live sets
CREATE INDEX IF NOT EXISTS docs_set_wk ON docs(user_id, json_extract(data, '$.workout')) WHERE kind = 'set' AND deleted = 0;
-- phase 9: likes and comments live outside the personal documents (of who writes them and of who gets them); they go away with the user
CREATE TABLE IF NOT EXISTS likes (
  owner INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, workout TEXT NOT NULL,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, created_at INTEGER NOT NULL,
  PRIMARY KEY (owner, workout, user_id)) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS likes_user ON likes(user_id);
CREATE INDEX IF NOT EXISTS likes_new ON likes(owner, created_at);
CREATE TABLE IF NOT EXISTS comments (
  id INTEGER PRIMARY KEY, owner INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, workout TEXT NOT NULL,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE, body TEXT NOT NULL, created_at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS comments_wk ON comments(owner, workout, id);
CREATE INDEX IF NOT EXISTS comments_user ON comments(user_id);
CREATE INDEX IF NOT EXISTS comments_new ON comments(owner, created_at);
-- shares of a program or a day: only the hash of the token is kept; they go away with the user and with the shared document
CREATE TABLE IF NOT EXISTS shares (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('template', 'program')), uuid TEXT NOT NULL, token_hash TEXT NOT NULL, created_at INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS shares_user ON shares(user_id);
CREATE INDEX IF NOT EXISTS shares_doc ON shares(user_id, kind, uuid);
CREATE TABLE IF NOT EXISTS notif_seen (user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE, seen_at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS push_subs (
  id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, endpoint TEXT NOT NULL UNIQUE, due_at INTEGER);
CREATE TABLE IF NOT EXISTS friends (
  a INTEGER NOT NULL REFERENCES users(id), b INTEGER NOT NULL REFERENCES users(id),
  status TEXT NOT NULL CHECK (status IN ('richiesta', 'amici')), created_at INTEGER NOT NULL, PRIMARY KEY (a, b));
CREATE INDEX IF NOT EXISTS friends_b ON friends(b);
CREATE TABLE IF NOT EXISTS invites (
  code_hash TEXT PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id), expires_at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS rev_counter (id INTEGER PRIMARY KEY CHECK (id = 1), rev INTEGER NOT NULL);
INSERT OR IGNORE INTO rev_counter (id, rev) SELECT 1, COALESCE(MAX(rev), 0) FROM docs;
`

/** The two lookups by token, the same for the server and for the switchboard (which reads them read-only). */
export const SESSION_USER_SQL = 'SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token_hash = ? AND s.expires_at > ?'
export const DEVICE_USER_SQL = 'SELECT u.*, d.id AS device_id, d.used_at AS used_at FROM devices d JOIN users u ON u.id = d.user_id WHERE d.token_hash = ?'

export interface User { id: number; sub: string; email: string; username: string; name: string; consent_at?: number | null; created_at: number }
/** Who is shown to others: the yG username, never the email. */
export interface Person { id: number; username: string; name: string }
export type FriendState = 'none' | 'friends' | 'sent' | 'received'
export interface Device { id: number; name: string; created_at: number; used_at: number | null }
export interface WireDoc { kind: Kind; uuid: string; data: unknown; m: number; deleted: boolean }
export interface PushResult {
  rev: number
  rejected: WireDoc[]
  dropped: { kind: string; uuid: string; error: string }[]
}

const DAY = 86_400_000
/** `format` comes from the client and is not trusted: only an integer > 1 counts, otherwise 1 (the oldest client). */
const formatOf = (format: unknown): number => (Number.isInteger(format) && (format as number) > 1 ? (format as number) : 1)
/** Does the client with this format know the kind? */
const knowsKind = (kind: Kind, format: number): boolean => (KIND_FORMAT[kind] ?? 1) <= format
export const hash = (token: string) => createHash('sha256').update(token).digest('hex')
const newToken = () => randomBytes(32).toString('base64url')
/** An `m` from the future would lock the document forever: it is refused beyond two days. */
const MAX_FUTURE_MS = 2 * DAY

export function openStore(dataDir: string) {
  mkdirSync(dataDir, { recursive: true })
  const db = new DatabaseSync(join(dataDir, 'peak.db'))
  db.exec('PRAGMA busy_timeout = 5000') // before anything else: two processes opening together wait for each other
  db.exec('PRAGMA journal_mode = WAL')
  db.exec('PRAGMA foreign_keys = ON')
  db.exec(SCHEMA)
  // push subscriptions born before phase 9 do not want the social notices: their service worker would show them as "rest finished"
  if (!(db.prepare('PRAGMA table_info(push_subs)').all() as { name: string }[]).some((c) => c.name === 'social')) {
    db.exec('ALTER TABLE push_subs ADD COLUMN social INTEGER NOT NULL DEFAULT 0')
  }
  // At every opening the counter is brought at least to the highest rev of the documents: an earlier version (rev in memory) may have
  // written more while the database was here; without this, moving forward again would reuse revs already given. Once per opening.
  db.exec('UPDATE rev_counter SET rev = MAX(rev, (SELECT COALESCE(MAX(rev), 0) FROM docs)) WHERE id = 1')
  // when the person agreed to the processing of their health data (auth.ts), and to which text: GDPR art. 7.1 wants it demonstrable
  if (!(db.prepare('PRAGMA table_info(users)').all() as { name: string }[]).some((c) => c.name === 'consent_at')) {
    db.exec('ALTER TABLE users ADD COLUMN consent_at INTEGER')
    db.exec('ALTER TABLE users ADD COLUMN consent_version TEXT')
  }
  const version = () => Number((db.prepare('PRAGMA user_version').get() as { user_version: number }).user_version)
  if (version() < 1) db.exec('PRAGMA user_version = 1')

  const q = {
    userBySub: db.prepare('SELECT * FROM users WHERE sub = ?'),
    userById: db.prepare('SELECT * FROM users WHERE id = ?'),
    userByEmail: db.prepare('SELECT * FROM users WHERE lower(email) = lower(?) AND email != \'\' ORDER BY id LIMIT 1'),
    insertUser: db.prepare('INSERT INTO users (sub, email, username, name, created_at) VALUES (?, ?, ?, ?, ?)'),
    updateUser: db.prepare('UPDATE users SET email = ?, username = ?, name = ? WHERE id = ?'),
    delExpired: db.prepare('DELETE FROM sessions WHERE expires_at < ?'),
    insertSession: db.prepare('INSERT INTO sessions (token_hash, user_id, expires_at) VALUES (?, ?, ?)'),
    sessionUser: db.prepare(SESSION_USER_SQL),
    delSession: db.prepare('DELETE FROM sessions WHERE token_hash = ?'),
    insertDevice: db.prepare('INSERT INTO devices (user_id, name, token_hash, created_at) VALUES (?, ?, ?, ?)'),
    delDeviceByName: db.prepare('DELETE FROM devices WHERE user_id = ? AND name = ?'),
    deviceUser: db.prepare(DEVICE_USER_SQL),
    nextRev: db.prepare('UPDATE rev_counter SET rev = rev + 1 WHERE id = 1 RETURNING rev'),
    curRev: db.prepare('SELECT rev FROM rev_counter WHERE id = 1'),
    touchDevice: db.prepare('UPDATE devices SET used_at = ? WHERE id = ?'),
    listDevices: db.prepare('SELECT id, name, created_at, used_at FROM devices WHERE user_id = ? ORDER BY created_at DESC'),
    delDevice: db.prepare('DELETE FROM devices WHERE id = ? AND user_id = ?'),
    getDoc: db.prepare('SELECT kind, uuid, data, m, deleted FROM docs WHERE user_id = ? AND kind = ? AND uuid = ?'),
    putDoc: db.prepare(`INSERT INTO docs (user_id, kind, uuid, data, m, rev, deleted) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT (user_id, kind, uuid) DO UPDATE SET data = excluded.data, m = excluded.m, rev = excluded.rev, deleted = excluded.deleted`),
    pull: db.prepare('SELECT kind, uuid, data, m, deleted FROM docs WHERE user_id = ? AND rev > ? ORDER BY rev'),
    live: db.prepare('SELECT kind, uuid, data FROM docs WHERE user_id = ? AND deleted = 0'),
    hasData: db.prepare("SELECT 1 FROM docs WHERE user_id = ? AND deleted = 0 AND kind != 'setting' LIMIT 1"),
    insertPhoto: db.prepare('INSERT OR IGNORE INTO photos (user_id, sha, data, created_at) VALUES (?, ?, ?, ?)'),
    getPhoto: db.prepare('SELECT data FROM photos WHERE user_id = ? AND sha = ?'),
    countPhotos: db.prepare('SELECT COUNT(*) AS n FROM photos WHERE user_id = ?'),
    // `$.photo`: exercises and measurements; `$.photos[*]`: workouts (up to 3)
    sweepPhotos: db.prepare(`DELETE FROM photos WHERE created_at < ? AND NOT EXISTS (
      SELECT 1 FROM docs d WHERE d.user_id = photos.user_id AND d.deleted = 0
      AND (json_extract(d.data, '$.photo') = photos.sha
        OR (d.kind = 'workout' AND EXISTS (SELECT 1 FROM json_each(d.data, '$.photos') j WHERE j.value = photos.sha))))`),
    // the workouts a friend can see: finished and with visibility 'friends' (read by primary key: a user's workouts are a few hundred).
    // Order: date, then uuid, newest first. ?2 = date of the cursor ('' = from the start), ?3 = boundary uuid (see workoutsOf)
    friendWorkouts: db.prepare(`SELECT uuid, data FROM docs WHERE user_id = ?1 AND kind = 'workout' AND deleted = 0
      AND json_extract(data, '$.visibility') = 'friends' AND json_extract(data, '$.endedAt') IS NOT NULL
      AND (?2 = '' OR json_extract(data, '$.date') < ?2 OR (json_extract(data, '$.date') = ?2 AND uuid < ?3))
      ORDER BY json_extract(data, '$.date') DESC, uuid DESC LIMIT ?4`),
    friendWorkout: db.prepare(`SELECT data FROM docs WHERE user_id = ? AND kind = 'workout' AND uuid = ? AND deleted = 0
      AND json_extract(data, '$.visibility') = 'friends' AND json_extract(data, '$.endedAt') IS NOT NULL`),
    setsOfWorkout: db.prepare(`SELECT uuid, data FROM docs WHERE user_id = ? AND kind = 'set' AND deleted = 0 AND json_extract(data, '$.workout') = ?`),
    docsOfKind: db.prepare('SELECT uuid, data FROM docs WHERE user_id = ? AND kind = ? AND deleted = 0'),
    insertLike: db.prepare('INSERT OR IGNORE INTO likes (owner, workout, user_id, created_at) VALUES (?, ?, ?, ?)'),
    delLike: db.prepare('DELETE FROM likes WHERE owner = ? AND workout = ? AND user_id = ?'),
    countComments: db.prepare('SELECT COUNT(*) AS n FROM comments WHERE owner = ? AND workout = ?'),
    insertComment: db.prepare('INSERT INTO comments (owner, workout, user_id, body, created_at) VALUES (?, ?, ?, ?, ?)'),
    getComment: db.prepare('SELECT id, user_id FROM comments WHERE id = ? AND owner = ? AND workout = ?'),
    delComment: db.prepare('DELETE FROM comments WHERE id = ?'),
    commentsOf: db.prepare(`SELECT c.id, c.user_id, c.body, c.created_at, u.username, u.name FROM comments c JOIN users u ON u.id = c.user_id
      WHERE c.owner = ? AND c.workout = ? ORDER BY c.id`),
    delWorkoutSocialL: db.prepare('DELETE FROM likes WHERE owner = ? AND workout = ?'),
    delWorkoutSocialC: db.prepare('DELETE FROM comments WHERE owner = ? AND workout = ?'),
    delPairLikes: db.prepare('DELETE FROM likes WHERE (owner = ?1 AND user_id = ?2) OR (owner = ?2 AND user_id = ?1)'),
    delPairComments: db.prepare('DELETE FROM comments WHERE (owner = ?1 AND user_id = ?2) OR (owner = ?2 AND user_id = ?1)'),
    newLikes: db.prepare('SELECT l.workout, l.user_id, l.created_at, u.username, u.name FROM likes l JOIN users u ON u.id = l.user_id WHERE l.owner = ? AND l.created_at > ? AND l.user_id != ?1'),
    newComments: db.prepare('SELECT c.workout, c.user_id, c.created_at, u.username, u.name FROM comments c JOIN users u ON u.id = c.user_id WHERE c.owner = ? AND c.created_at > ? AND c.user_id != ?1'),
    getSeen: db.prepare('SELECT seen_at FROM notif_seen WHERE user_id = ?'),
    putSeen: db.prepare('INSERT INTO notif_seen (user_id, seen_at) VALUES (?, ?) ON CONFLICT (user_id) DO UPDATE SET seen_at = excluded.seen_at'),
    insertShare: db.prepare('INSERT INTO shares (user_id, kind, uuid, token_hash, created_at) VALUES (?, ?, ?, ?, ?)'),
    countShares: db.prepare('SELECT COUNT(*) AS n FROM shares WHERE user_id = ?'),
    listShares: db.prepare('SELECT id, kind, uuid, created_at FROM shares WHERE user_id = ? ORDER BY id DESC'),
    getShare: db.prepare('SELECT id, user_id, kind, uuid, token_hash FROM shares WHERE id = ?'),
    delShare: db.prepare('DELETE FROM shares WHERE id = ? AND user_id = ?'),
    delDocShares: db.prepare('DELETE FROM shares WHERE user_id = ? AND kind = ? AND uuid = ?'),
    allUsers: db.prepare('SELECT * FROM users'),
    delUserSessions: db.prepare('DELETE FROM sessions WHERE user_id = ?'),
    delUserDevices: db.prepare('DELETE FROM devices WHERE user_id = ?'),
    pair: db.prepare('SELECT a, b, status FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)'),
    insertFriend: db.prepare("INSERT INTO friends (a, b, status, created_at) VALUES (?, ?, ?, ?)"),
    acceptFriend: db.prepare("UPDATE friends SET status = 'amici' WHERE a = ? AND b = ? AND status = 'richiesta'"),
    delPair: db.prepare('DELETE FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)'),
    friendsOf: db.prepare(`SELECT u.id, u.username, u.name FROM friends f JOIN users u ON u.id = CASE WHEN f.a = ?1 THEN f.b ELSE f.a END
      WHERE (f.a = ?1 OR f.b = ?1) AND f.status = 'amici' ORDER BY lower(u.username)`),
    receivedFrom: db.prepare("SELECT u.id, u.username, u.name FROM friends f JOIN users u ON u.id = f.a WHERE f.b = ? AND f.status = 'richiesta' ORDER BY f.created_at"),
    sentTo: db.prepare("SELECT u.id, u.username, u.name FROM friends f JOIN users u ON u.id = f.b WHERE f.a = ? AND f.status = 'richiesta' ORDER BY f.created_at"),
    findUsers: db.prepare("SELECT id, username, name FROM users WHERE id != ? AND username != '' AND (lower(username) = lower(?) OR lower(username) LIKE lower(?) ESCAPE '\\') ORDER BY lower(username) LIMIT 10"),
    insertInvite: db.prepare('INSERT INTO invites (code_hash, user_id, expires_at) VALUES (?, ?, ?)'),
    getInvite: db.prepare('SELECT user_id, expires_at FROM invites WHERE code_hash = ?'),
    delInvite: db.prepare('DELETE FROM invites WHERE code_hash = ?'),
    delOldInvites: db.prepare('DELETE FROM invites WHERE expires_at < ? OR (user_id = ? AND code_hash NOT IN (SELECT code_hash FROM invites WHERE user_id = ? ORDER BY expires_at DESC LIMIT 20))'),
  }

  const tx = <T>(fn: () => T): T => {
    db.exec('BEGIN IMMEDIATE')
    try { const out = fn(); db.exec('COMMIT'); return out } catch (e) { db.exec('ROLLBACK'); throw e }
  }

  const toWire = (r: Record<string, unknown>): WireDoc => ({
    kind: r.kind as Kind, uuid: r.uuid as string, data: r.data ? upgradeDoc(r.kind as Kind, JSON.parse(r.data as string)) : null,
    m: Number(r.m), deleted: r.deleted === 1,
  })

  /**
   * An old client does not send the fields born after it (`catalog`, `hidden`): they must not disappear. The server's value is
   * kept; for a new exercise without `catalog` it is worked out from the name.
   */
  const keepMissing = (kind: Kind, raw: Record<string, unknown>, data: Record<string, unknown>, row: Record<string, unknown> | undefined) => {
    const before = row?.data ? (JSON.parse(row.data as string) as Record<string, unknown>) : null
    for (const key of KEEP_IF_ABSENT[kind] ?? []) {
      if (key in raw) continue
      if (before && key in before) data[key] = before[key]
      else if (key === 'catalog') data[key] = matchByName(CATALOG, String(data.name))?.id ?? ''
    }
    return data
  }

  /**
   * A client with `format` N does not know the fields born after N (`FIELD_FORMAT`), so their absence does not mean "default value":
   * the saved one is kept. In template and plan rows the planned sets (`rows`) only if the target is unchanged. Rows are matched by
   * exercise, the n-th with the n-th: so reordering or removing rows does not move the fields to another exercise.
   */
  const keepNew = (kind: Kind, raw: Record<string, unknown>, data: Record<string, unknown>, before: Record<string, unknown> | null, format: number) => {
    if (!before) return
    const newer = (of: keyof typeof FIELD_FORMAT) => Object.entries(FIELD_FORMAT[of] ?? {}).filter(([, n]) => n > format).map(([key]) => key)
    for (const key of newer(kind)) if (!(key in raw) && key in before) data[key] = before[key]
    const field = kind === 'template' ? 'items' : kind === 'workout' ? 'plan' : null
    if (!field || !Array.isArray(data[field]) || !Array.isArray(before[field]) || !Array.isArray(raw[field])) return
    type Item = Record<string, unknown>
    const mine = data[field] as Item[], stored = before[field] as Item[], sent = raw[field] as Item[]
    const used = new Map<unknown, number>()
    mine.forEach((it, i) => {
      const n = used.get(it.exercise) ?? 0
      used.set(it.exercise, n + 1)
      const old = stored.filter((x) => x.exercise === it.exercise)[n]
      const was = sent[i]
      if (!old || !was) return
      const sameTargets = ['sets', 'repsMin', 'repsMax', 'weight'].every((k) => it[k] === old[k])
      for (const key of newer('item')) if (!(key in was) && key in old && (key !== 'rows' || sameTargets)) it[key] = old[key]
    })
  }

  const currentRev = () => Number((q.curRev.get() as { rev: number }).rev)
  /** Always inside `tx` (BEGIN IMMEDIATE): only one writer at a time, across processes too. */
  const write = (userId: number, kind: Kind, uuid: string, data: unknown, m: number, deleted: boolean) => {
    const rev = Number((q.nextRev.get() as { rev: number }).rev)
    q.putDoc.run(userId, kind, uuid, deleted ? null : JSON.stringify(data), m, rev, deleted ? 1 : 0)
    // a deleted program or day no longer has a link
    if (deleted && (kind === 'template' || kind === 'program')) q.delDocShares.run(userId, kind, uuid)
    if (deleted && kind === 'workout') { q.delWorkoutSocialL.run(userId, uuid); q.delWorkoutSocialC.run(userId, uuid) }
  }

  return {
    db,
    close: () => db.close(),
    get rev() { return currentRev() },

    // ---- users and sessions ----
    userById: (id: number) => q.userById.get(id) as unknown as User | undefined,
    userBySub: (sub: string) => q.userBySub.get(sub) as unknown as User | undefined,
    /** By sub; if missing, by email (the sub can change between authentik providers). Never creates. */
    findUser(sub: string, email: string): User | undefined {
      return (q.userBySub.get(sub) as unknown as User | undefined)
        ?? (email ? (q.userByEmail.get(email) as unknown as User | undefined) : undefined)
    },
    upsertUser(sub: string, email: string, username: string, name: string, now = Date.now()): User {
      const found = q.userBySub.get(sub) as unknown as User | undefined
      if (found) { q.updateUser.run(email, username, name, found.id); return { ...found, email, username, name } }
      const id = Number(q.insertUser.run(sub, email, username, name, now).lastInsertRowid)
      return { id, sub, email, username, name, created_at: now }
    },
    setConsent: (userId: number, version: string, now = Date.now()) => void db.prepare('UPDATE users SET consent_at = ?, consent_version = ? WHERE id = ?').run(now, version, userId),
    /** The person and everything they have: account deleted on yrb4g.com, or consent withdrawn. Likes, comments, shares and `notif_seen` cascade. */
    deleteUser(id: number) {
      tx(() => {
        for (const table of ['docs', 'photos', 'push_subs', 'sessions', 'devices', 'invites']) db.prepare(`DELETE FROM ${table} WHERE user_id = ?`).run(id)
        db.prepare('DELETE FROM friends WHERE a = ?1 OR b = ?1').run(id)
        db.prepare('DELETE FROM users WHERE id = ?').run(id)
      })
    },
    createSession(userId: number, days: number, now = Date.now()): string {
      q.delExpired.run(now)
      const token = newToken()
      q.insertSession.run(hash(token), userId, now + days * DAY)
      return token
    },
    sessionUser: (token: string, now = Date.now()) => q.sessionUser.get(hash(token), now) as unknown as User | undefined,
    deleteSession: (token: string) => void q.delSession.run(hash(token)),

    createDevice(userId: number, name: string, now = Date.now()): string {
      q.delDeviceByName.run(userId, name)
      const token = newToken()
      q.insertDevice.run(userId, name, hash(token), now)
      return token
    },
    deviceUser(token: string, now = Date.now()): { user: User; deviceId: number } | undefined {
      const r = q.deviceUser.get(hash(token)) as unknown as (User & { device_id: number; used_at: number | null }) | undefined
      if (!r) return undefined
      if (!r.used_at || now - r.used_at > 60_000) q.touchDevice.run(now, r.device_id)
      return { user: { id: r.id, sub: r.sub, email: r.email, username: r.username, name: r.name, created_at: r.created_at, consent_at: r.consent_at }, deviceId: r.device_id }
    },
    listDevices: (userId: number) => q.listDevices.all(userId) as unknown as Device[],
    deleteDevice: (userId: number, id: number) => Number(q.delDevice.run(id, userId).changes) > 0,

    // ---- friends ----
    /** How `me` stands with `other`. */
    friendState(me: number, other: number): FriendState {
      const r = q.pair.get(me, other, other, me) as { a: number; status: string } | undefined
      // the column keeps its Italian values ('richiesta', 'amici'): two versions share this database, and the old one reads them
      return !r ? 'none' : r.status === 'amici' ? 'friends' : r.a === me ? 'sent' : 'received'
    },
    areFriends(x: number, y: number): boolean { return this.friendState(x, y) === 'friends' },
    /** Friend request; if the other had already sent you one, you are friends. Returns the resulting status. */
    requestFriend(from: number, to: number, now = Date.now()): FriendState {
      if (from === to || !q.userById.get(to)) return 'none'
      return tx(() => {
        const state = this.friendState(from, to)
        if (state === 'received') { q.acceptFriend.run(to, from); return 'friends' }
        if (state === 'none') q.insertFriend.run(from, to, 'richiesta', now)
        return state === 'none' ? 'sent' : state
      })
    },
    acceptFriend: (me: number, other: number) => Number(q.acceptFriend.run(other, me).changes) > 0,
    /** Declines, cancels or removes a friend: in every case the pair disappears. */
    removeFriend(me: number, other: number) {
      // removing a friend also takes away the likes and comments of each on the other's workouts
      return tx(() => { q.delPairLikes.run(me, other); q.delPairComments.run(me, other); return Number(q.delPair.run(me, other, other, me).changes) > 0 })
    },
    friends: (me: number) => ({
      friends: q.friendsOf.all(me) as unknown as Person[],
      received: q.receivedFrom.all(me) as unknown as Person[],
      sent: q.sentTo.all(me) as unknown as Person[],
    }),
    person: (id: number) => (q.userById.get(id) as unknown as User | undefined),
    /** By username: exact, or the beginning (at least 3 characters). Only people who have used Peak, at most 10. */
    searchUsers(me: number, text: string): Person[] {
      const t = text.trim().replace(/^@/, '')
      if (t.length < 2) return []
      const prefix = t.length >= 3 ? t.replace(/[\\%_]/g, '\\$&') + '%' : '\u0000'
      return (q.findUsers.all(me, t, prefix) as unknown as User[]).map((u) => ({ id: u.id, username: u.username, name: u.name }))
    },
    /** A one-time invite: in clear only here, the database has the hash. At most 20 are kept per user. */
    createInvite(userId: number, now = Date.now()): { code: string; expiresAt: number } {
      const code = newToken()
      const expiresAt = now + 7 * DAY
      tx(() => { q.insertInvite.run(hash(code), userId, expiresAt); q.delOldInvites.run(now, userId, userId) })
      return { code, expiresAt }
    },
    /** Uses an invite: who opens it and who made it become friends, the code is used up. `null` if it is no longer valid or is your own. */
    useInvite(code: string, me: number, now = Date.now()): Person | null {
      return tx(() => {
        const row = q.getInvite.get(hash(code)) as { user_id: number; expires_at: number } | undefined
        if (!row || row.expires_at < now || row.user_id === me) return null
        const owner = q.userById.get(row.user_id) as unknown as User | undefined
        if (!owner) return null
        q.delInvite.run(hash(code))
        const state = this.friendState(me, owner.id)
        if (state === 'received') q.acceptFriend.run(owner.id, me)
        else if (state === 'sent') { q.delPair.run(me, owner.id, owner.id, me); q.insertFriend.run(me, owner.id, 'amici', now) }
        else if (state === 'none') q.insertFriend.run(owner.id, me, 'amici', now)
        return { id: owner.id, username: owner.username, name: owner.name }
      })
    },

    /** Takes sessions and devices away from whoever is not among the given emails. Never touches users or data. */
    revokeAccessExcept(emails: Iterable<string>): { users: number } {
      const keep = new Set([...emails].map((e) => e.trim().toLowerCase()).filter(Boolean))
      let users = 0
      tx(() => {
        for (const u of q.allUsers.all() as unknown as User[]) {
          if (u.email && keep.has(u.email.toLowerCase())) continue
          const a = Number(q.delUserSessions.run(u.id).changes)
          const b = Number(q.delUserDevices.run(u.id).changes)
          if (a + b > 0) users++
        }
      })
      return { users }
    },

    // ---- documents ----
    /**
     * `format` (1 if missing): a client does not receive the kinds born after it (`KIND_FORMAT`). Its cursor skips those
     * revisions anyway: if it updates later it must read everything again from 0 (web and iPhone do).
     * Documents and rev in a single read: the client never gets a rev higher than the documents it has seen.
     */
    pull(userId: number, after: number, format?: unknown): { rev: number; docs: WireDoc[] } {
      const f = formatOf(format)
      db.exec('BEGIN')
      try {
        const rev = currentRev()
        // cursor beyond the server's revision: database restored from a backup, the client must read everything again
        const docs = (q.pull.all(userId, after > rev ? 0 : after) as Record<string, unknown>[]).filter((r) => knowsKind(r.kind as Kind, f))
        return { rev, docs: docs.map(toWire) }
      } finally { db.exec('COMMIT') }
    },

    /**
     * Last writer wins on `m` (on a tie, whoever arrives later). A document that lost goes back to the client in
     * `rejected` with the server's version: without it, a client whose cursor is already past it would never see it.
     * `format`: the number the client sends next to the documents (see `keepNew`).
     */
    push(userId: number, docs: WireDoc[], now = Date.now(), format?: unknown): PushResult {
      const f = formatOf(format)
      const out: PushResult = { rev: 0, rejected: [], dropped: [] }
      tx(() => {
        for (let d of docs) {
          const reject = (error: string) => out.dropped.push({ kind: String(d?.kind), uuid: String(d?.uuid), error })
          if (!d || !(KINDS as readonly unknown[]).includes(d.kind)) { reject('kind'); continue }
          if (d.kind === 'setting' && LEGACY_SETTINGS.includes(d.uuid)) continue
          const uuid = d.kind === 'setting' ? (typeof d.uuid === 'string' && Object.hasOwn(SETTING_DEFAULTS, d.uuid) ? d.uuid : null) : normUuid(d.uuid)
          if (!uuid) { reject('uuid'); continue }
          if (!Number.isInteger(d.m) || d.m < 0) { reject('m'); continue }
          if (typeof d.deleted !== 'boolean') { reject('deleted'); continue }
          // a clock running ahead must not lose the document: an `m` too far in the future is brought to now
          if (d.m > now + MAX_FUTURE_MS) d = { ...d, m: now }
          let data: unknown = null
          if (!d.deleted) {
            const parsed = parseDoc(d.kind, uuid, d.data)
            if ('error' in parsed) { reject(parsed.error); continue }
            data = parsed.data
          }
          const row = q.getDoc.get(userId, d.kind, uuid) as Record<string, unknown> | undefined
          // a rejected document is a pull too: a kind the client does not know is not sent to it (it drops out of the round, the server keeps its own)
          if (row && d.m < Number(row.m)) { if (knowsKind(d.kind, f)) out.rejected.push(toWire(row)); continue }
          if (data) {
            const raw = d.data as Record<string, unknown>
            data = keepMissing(d.kind, raw, data as Record<string, unknown>, row)
            keepNew(d.kind, raw, data as Record<string, unknown>, row?.data ? JSON.parse(row.data as string) : null, f)
          }
          write(userId, d.kind, uuid, data, d.m, d.deleted)
        }
        out.rev = currentRev() // inside the transaction: it is the rev of this write, not of another one that came later
      })
      return out
    },

    /**
     * Links to the catalog the exercises that never had the `catalog` field (by name), and fixes the icon of those that stay
     * custom. Only once per exercise: afterwards the field is there, even if empty. Returns how many it touched.
     */
    migrateCatalog(now = Date.now()): number {
      type Row = { user_id: number; uuid: string; data: string; m: number }
      // the reads are inside the transaction: another process cannot write between the read and the rewrite
      let rows: Row[] = []
      tx(() => {
        rows = db.prepare("SELECT user_id, uuid, data, m FROM docs WHERE kind = 'exercise' AND deleted = 0 AND json_extract(data, '$.catalog') IS NULL").all() as Row[]
        for (const r of rows) {
          const data = JSON.parse(r.data) as Record<string, unknown>
          data.catalog = matchByName(CATALOG, String(data.name))?.id ?? ''
          // a custom one keeps the icon it was showing, guessed from the name: from now on an empty icon stays empty
          if (!data.catalog && !isGlyph(data.glyph as string)) data.glyph = suggestedGlyph(String(data.name), data.muscleGroup as MuscleGroup)
          write(r.user_id, 'exercise', r.uuid, data, Math.max(Number(r.m) + 1, now), false)
        }
      })
      // once per database (version 2): an empty icon used to mean "guessed from the name", now it means "none". Also fixes
      // those of the exercises linked by an earlier 3.0, which the loop above does not look at again.
      if (version() >= 2) return rows.length
      let blank: Row[] = []
      tx(() => {
        blank = db.prepare("SELECT user_id, uuid, data, m FROM docs WHERE kind = 'exercise' AND deleted = 0 AND json_extract(data, '$.catalog') = '' AND COALESCE(json_extract(data, '$.glyph'), '') = ''").all() as Row[]
        for (const r of blank) {
          const data = JSON.parse(r.data) as Record<string, unknown>
          data.glyph = suggestedGlyph(String(data.name), data.muscleGroup as MuscleGroup)
          write(r.user_id, 'exercise', r.uuid, data, Math.max(Number(r.m) + 1, now), false)
        }
        db.exec('PRAGMA user_version = 2')
      })
      return rows.length + blank.length
    },

    /**
     * The workouts of `owner` that their friends can see (finished, visibility 'friends'), newest first. It does not check the
     * friendship: the caller already did. `after`: the feed cursor (date, owner, uuid): what is left is what follows it
     * in descending order of (date, owner, uuid).
     */
    workoutsOf(owner: number, limit: number, after?: { date: string; owner: number; uuid: string }): { uuid: string; data: WorkoutDoc }[] {
      const bound = !after ? '' : after.owner === owner ? after.uuid : after.owner > owner ? '\uffff' : ''
      return (q.friendWorkouts.all(owner, after?.date ?? '', bound, limit) as { uuid: string; data: string }[]).map((r) => ({ uuid: r.uuid, data: JSON.parse(r.data) as WorkoutDoc }))
    },
    /** A single workout, if friends can see it (finished, 'friends', alive). Otherwise null. */
    friendWorkout(owner: number, uuid: string): WorkoutDoc | null {
      const r = q.friendWorkout.get(owner, uuid) as { data: string } | undefined
      return r ? (JSON.parse(r.data) as WorkoutDoc) : null
    },
    setsOfWorkout: (owner: number, uuid: string) =>
      (q.setsOfWorkout.all(owner, uuid) as { uuid: string; data: string }[]).map((r) => ({ kind: 'set' as const, uuid: r.uuid, data: JSON.parse(r.data) as SetDoc })),
    /** The live documents of one kind of a user (without `upgradeDoc`: only the fields that are always there are needed). */
    docsOfKind: <K extends Kind>(owner: number, kind: K) =>
      (q.docsOfKind.all(owner, kind) as { uuid: string; data: string }[]).map((r) => ({ kind, uuid: r.uuid, data: upgradeDoc(kind, JSON.parse(r.data)) as DocDataMap[K] }) as LiveDoc<K>),
    /** The value of a user's setting, or `undefined` if they never touched it. */
    setting(owner: number, key: string): unknown {
      const r = q.getDoc.get(owner, 'setting', key) as { data: string | null; deleted: number } | undefined
      return r && !r.deleted && r.data ? (JSON.parse(r.data) as { value: unknown }).value : undefined
    },

    live(userId: number): LiveDoc[] {
      return (q.live.all(userId) as Record<string, unknown>[]).map((r) => ({
        kind: r.kind as Kind, uuid: r.uuid as string, data: upgradeDoc(r.kind as Kind, JSON.parse(r.data as string)) as DocDataMap[Kind],
      }))
    },
    hasData: (userId: number) => q.hasData.get(userId) !== undefined,

    /** Applies an import plan (or the catalog) in one transaction, with `m` always moving forward. */
    applyPlan(userId: number, plan: Pick<ImportPlan, 'put' | 'del' | 'photos'>, now = Date.now()) {
      tx(() => {
        const next = (kind: Kind, uuid: string) => {
          const row = q.getDoc.get(userId, kind, uuid) as { m: number } | undefined
          return Math.max(now, row ? Number(row.m) + 1 : 0)
        }
        for (const [sha, bytes] of plan.photos) q.insertPhoto.run(userId, sha, bytes, now)
        for (const p of plan.put) write(userId, p.kind, p.uuid, p.data, next(p.kind, p.uuid), false)
        for (const d of plan.del) write(userId, d.kind, d.uuid, null, next(d.kind, d.uuid), true)
      })
    },

    /** Writes a single document from the server side (e.g. lastExportDate). */
    setSetting(userId: number, key: string, value: unknown, now = Date.now()) {
      tx(() => {
        const row = q.getDoc.get(userId, 'setting', key) as { m: number } | undefined
        write(userId, 'setting', key, { value }, Math.max(now, row ? Number(row.m) + 1 : 0), false)
      })
    },

    // ---- likes and comments (phase 9.2) ----
    // The rows of whoever is not (or no longer) a friend of the owner are never read: the friendship is checked again at every request.
    /** For each workout: how many likes and comments, whether yours is there, the last people who liked it. */
    socialOf(owner: number, viewer: number, uuids: string[]) {
      const out = new Map<string, { likes: { n: number; me: boolean; recent: { username: string; name: string }[] }; comments: number }>()
      if (!uuids.length) return out
      const ok = new Set([owner, ...(q.friendsOf.all(owner) as unknown as Person[]).map((p) => p.id)])
      for (const u of uuids) out.set(u, { likes: { n: 0, me: false, recent: [] }, comments: 0 })
      const marks = uuids.map(() => '?').join(',')
      for (const r of db.prepare(`SELECT l.workout, l.user_id, u.username, u.name FROM likes l JOIN users u ON u.id = l.user_id WHERE l.owner = ? AND l.workout IN (${marks}) ORDER BY l.created_at DESC`).all(owner, ...uuids) as { workout: string; user_id: number; username: string; name: string }[]) {
        if (!ok.has(r.user_id)) continue
        const e = out.get(r.workout)!
        e.likes.n++
        if (r.user_id === viewer) e.likes.me = true
        if (e.likes.recent.length < 3) e.likes.recent.push({ username: r.username, name: r.name })
      }
      for (const r of db.prepare(`SELECT workout, user_id, COUNT(*) AS n FROM comments WHERE owner = ? AND workout IN (${marks}) GROUP BY workout, user_id`).all(owner, ...uuids) as { workout: string; user_id: number; n: number }[]) {
        if (ok.has(r.user_id)) out.get(r.workout)!.comments += Number(r.n)
      }
      return out
    },
    /** Adds the like (again = nothing). `true` if it is new. */
    addLike: (owner: number, workout: string, user: number, now = Date.now()) => Number(q.insertLike.run(owner, workout, user, now).changes) > 0,
    removeLike: (owner: number, workout: string, user: number) => Number(q.delLike.run(owner, workout, user).changes) > 0,
    commentCount: (owner: number, workout: string) => Number((q.countComments.get(owner, workout) as { n: number }).n),
    addComment: (owner: number, workout: string, user: number, body: string, now = Date.now()) =>
      Number(q.insertComment.run(owner, workout, user, body, now).lastInsertRowid),
    /** All the comments of a workout, oldest first, only from whoever is still a friend of the owner (or the owner). */
    commentsOf(owner: number, workout: string, viewer: number) {
      const ok = new Set([owner, ...(q.friendsOf.all(owner) as unknown as Person[]).map((p) => p.id)])
      return (q.commentsOf.all(owner, workout) as { id: number; user_id: number; body: string; created_at: number; username: string; name: string }[])
        .filter((r) => ok.has(r.user_id))
        .map((r) => ({ id: r.id, user: { id: r.user_id, username: r.username, name: r.name }, text: r.body, date: r.created_at, mine: r.user_id === viewer, canDelete: r.user_id === viewer || owner === viewer }))
    },
    /** Removes a comment: who wrote it or the owner of the workout can do it. */
    deleteComment(owner: number, workout: string, id: number, by: number): boolean {
      const c = q.getComment.get(id, owner, workout) as { id: number; user_id: number } | undefined
      if (!c || (c.user_id !== by && owner !== by)) return false
      q.delComment.run(id)
      return true
    },
    /** When you last read the notifications (ms), 0 if never. */
    seenAt: (user: number) => Number((q.getSeen.get(user) as { seen_at: number } | undefined)?.seen_at ?? 0),
    markSeen: (user: number, now = Date.now()) => void q.putSeen.run(user, now),
    /** Likes and comments on your workouts that arrived after `since`, from others (never yours): raw, the caller filters them. */
    socialSince(owner: number, since: number) {
      type Ev = { workout: string; user_id: number; created_at: number; username: string; name: string }
      return { likes: q.newLikes.all(owner, since) as Ev[], comments: q.newComments.all(owner, since) as Ev[] }
    },

    // ---- shares with a link (phase 9.7) ----
    /**
     * Creates the link of a program or a day: `<id>.<random>`. The random part exists only here, the database has its hash.
     * `null` if you already have `max`.
     */
    createShare(user: number, kind: 'template' | 'program', uuid: string, max: number, now = Date.now()): { id: number; token: string } | null {
      return tx(() => {
        if (Number((q.countShares.get(user) as { n: number }).n) >= max) return null
        const secret = newToken()
        const id = Number(q.insertShare.run(user, kind, uuid, hash(secret), now).lastInsertRowid)
        return { id, token: `${id}.${secret}` }
      })
    },
    listShares: (user: number) => (q.listShares.all(user) as { id: number; kind: 'template' | 'program'; uuid: string; created_at: number }[]),
    revokeShare: (user: number, id: number) => Number(q.delShare.run(id, user).changes) > 0,
    /** The link opened by anyone: constant-time comparison of the hash. `null` for every link that is invalid, revoked or unknown. */
    findShare(token: string): { userId: number; kind: 'template' | 'program'; uuid: string } | null {
      const m = /^(\d{1,12})\.([A-Za-z0-9_-]{43})$/.exec(token)
      const row = m ? (q.getShare.get(Number(m[1])) as { user_id: number; kind: 'template' | 'program'; uuid: string; token_hash: string } | undefined) : undefined
      // something is compared even without a row: the time does not tell whether the id exists
      const stored = Buffer.from(row?.token_hash ?? '0'.repeat(64), 'hex')
      const given = Buffer.from(m ? hash(m[2]) : '0'.repeat(64), 'hex')
      const same = timingSafeEqual(stored, given)
      return row && m && same ? { userId: row.user_id, kind: row.kind, uuid: row.uuid } : null
    },

    // ---- photos ----
    savePhoto: (userId: number, sha: string, bytes: Uint8Array, now = Date.now()) => void q.insertPhoto.run(userId, sha, bytes, now),
    getPhoto: (userId: number, sha: string) => (q.getPhoto.get(userId, sha) as { data: Uint8Array } | undefined)?.data ?? null,
    photoCount: (userId: number) => Number((q.countPhotos.get(userId) as { n: number }).n),
    /** Photos that no live exercise refers to and older than 24 h. */
    sweepPhotos: (now = Date.now()) => Number(q.sweepPhotos.run(now - DAY).changes),

    /** Consistent copy of the database for Pelican's backup (VACUUM INTO refuses an existing file). */
    backupTo(path: string) { db.exec(`VACUUM INTO '${path.replace(/'/g, "''")}'`) },
  }
}

export type Store = ReturnType<typeof openStore>
