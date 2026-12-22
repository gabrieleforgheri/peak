// Gli amici: tutto passa dal server (ogni percorso controlla l'amicizia e toglie i nascosti). Qui solo chiamate e un po' di stato.

import { call } from './sync.ts'

export interface Person { id: number; username: string; name: string }
export interface Friends { friends: Person[]; received: Person[]; sent: Person[] }
export type FriendState = 'none' | 'friends' | 'sent' | 'received'
export interface Max { catalog: string; name: string; oneRm: number; weight: number; reps: number; date: number }
export interface Row { catalog: string; name: string; sets: number; repsMin: number; repsMax: number }
export interface SharedTemplate { uuid: string; name: string; rows: Row[] }
export interface Profile extends Person { maxes: Max[]; templates: SharedTemplate[] }
export interface BoardRow { id: number; username: string; you: boolean; name: string; oneRm: number; weight: number; reps: number; date: number }
export interface LeagueRow { id: number; username: string; you: boolean; volume30: number; sessions30: number; streak: number; last: number | null }
export interface NewsEvent extends Max { id: number; username: string; overtook: boolean }

// ---- fase 9: allenamenti degli amici (date in ISO come sul server: `Date.parse`) ----
export interface Likes { n: number; me: boolean }
export interface FeedItem {
	owner: Person; uuid: string; name: string; note?: string; date: string; endedAt: string
	seconds: number; sets: number; volume: number
	exercises: { catalog: string; name: string }[]; more: number; photos: string[]
	likes: Likes; commentCount: number
}
export interface Comment { id: number; user: Person; text: string; date: number; mine: boolean; canDelete: boolean }
export interface DetailSet { weight: number; reps: number; warmup?: true; type?: string; seconds?: number; distance?: number; singleArm?: true; record?: true }
export interface DetailExercise { catalog: string; name: string; group: string; measure?: string; sets: DetailSet[] }
export interface CopyRow { catalog: string; name: string; sets: number; repsMin: number; repsMax: number }
export interface Detail extends Omit<FeedItem, 'exercises' | 'more'> {
	exercises: DetailExercise[]; recentLikes: { username: string; name: string }[]; comments: Comment[]
	groups: Record<string, number>; records: { catalog: string; name: string; weight: number; reps: number; seconds?: number; distance?: number }[]
	copy: { name: string; rows: CopyRow[] }
}
export interface WeekStat { week: string; workouts: number; seconds: number; volume: number; reps: number }
export interface FriendStats extends Person {
	activity: { volume30: number; sessions30: number; streak: number; last: number | null }
	shared: { workouts: number; sets: number; first: number | null; last: number | null }
	weeks: WeekStat[]; muted: boolean
}
export interface Totals { workouts: number; seconds: number; volume: number; sets: number; groups: Record<string, number> }
export interface ExRecord { kind: string; value: number; weight: number; reps: number; seconds?: number; distance?: number }
export interface CompareSide { oneRm: number; records: ExRecord[] }
export interface Comparison {
	days: number; with: Person & { shared: number }; me: Totals; friend: Totals
	exercises: { catalog: string; name: string; measure?: string; me: CompareSide; friend: CompareSide; delta: { oneRm: number; records: Record<string, number> } }[]
}
export interface Notice { owner: number; workout: string; name: string; likes: number; comments: number; people: { username: string; name: string }[]; last: number }
export interface Share { id: number; kind: 'template' | 'program'; uuid: string; name: string; createdAt: number }
export interface PlanRow { catalog: string; name: string; group: string; measure?: string; muscles?: string[]; sets: number; repsMin: number; repsMax: number }
export interface SharedPlan { kind: 'template' | 'program'; name: string; from: string; useDays?: boolean; days: { name: string; weekday: number; rows: PlanRow[] }[] }
export interface BoardRowW extends BoardRow { workout?: string }
export interface BoardItem { catalog: string; name: string; participants: number; me: boolean }
/** Gli esercizi con una classifica e i periodi (giorni; 0 = sempre). */
export const PERIODS = [7, 30, 90, 365, 0] as const

export const F = $state({ friends: null as Friends | null, news: null as NewsEvent[] | null, offline: false, feed: null as FeedItem[] | null, feedNext: null as string | null })

async function json<T>(path: string, init?: RequestInit): Promise<T | null> {
	try {
		const res = await call(path, init)
		F.offline = false
		return res.ok ? ((await res.json()) as T) : null
	} catch { F.offline = true; return null }
}
/** Come `json`, ma dice anche perché è fallita (status 0 = senza rete): serve dove la risposta decide che messaggio mostrare. */
async function attempt<T>(path: string, init?: RequestInit): Promise<{ ok: true; data: T } | { ok: false; status: number }> {
	try {
		const res = await call(path, init)
		F.offline = false
		return res.ok ? { ok: true, data: (await res.json()) as T } : { ok: false, status: res.status }
	} catch { F.offline = true; return { ok: false, status: 0 } }
}
const post = (body: unknown): RequestInit => ({ method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) })

const idsOf = (f: Friends | null) => f?.friends.map((p) => p.id).sort((a, b) => a - b).join()
export async function loadFriends() {
	const r = await json<Friends>('/api/friends')
	if (!r) return
	if (F.friends && idsOf(F.friends) !== idsOf(r)) { F.feed = null; F.feedNext = null } // amici diversi: anche le pagine già scaricate cambiano
	F.friends = r
}
export async function loadNews() { const r = await json<{ events: NewsEvent[] }>('/api/news'); if (r) F.news = r.events }
export const searchUsers = async (q: string) => (await json<{ users: (Person & { status: FriendState })[] }>(`/api/friends/search?q=${encodeURIComponent(q)}`))?.users ?? []
export const requestFriend = async (id: number) => { const r = await json<{ status: FriendState }>('/api/friends', post({ id })); await loadFriends(); return r?.status ?? null }
export const acceptFriend = async (id: number) => { const r = await json(`/api/friends/${id}/accept`, { method: 'POST' }); await loadFriends(); return !!r }
export const removeFriend = async (id: number) => { await json(`/api/friends/${id}`, { method: 'DELETE' }); await loadFriends() }
export const createInvite = () => json<{ code: string; expiresAt: number }>('/api/invites', { method: 'POST' })
export const useInvite = (code: string) => json<{ friend: Person }>(`/api/invites/${encodeURIComponent(code)}`, { method: 'POST' })
export const getLeague = async () => (await json<{ rows: LeagueRow[] }>('/api/league'))?.rows ?? null
/** L'autore di Peak e lo stato della vostra amicizia, per la lettera di benvenuto (11.7); null se non c'è. */
export const getAuthor = async () => (await json<{ author: (Person & { status: FriendState }) | null }>('/api/author'))?.author ?? null
export const getProfile = (id: number) => json<Profile>(`/api/friends/${id}`)
export const getBoard = async (catalog: string, days = 0) => (await json<{ rows: BoardRowW[] }>(`/api/leaderboard/${encodeURIComponent(catalog)}?period=${days}`))?.rows ?? null
export const getBoards = async (days = 0) => (await json<{ exercises: BoardItem[] }>(`/api/leaderboards?period=${days}`))?.exercises ?? null

// ---- il feed: la lista resta in `F` così tornando da un allenamento si ritrova dov'era ----
const feedUrl = (cursor: string | null) => `/api/feed${cursor ? `?cursor=${encodeURIComponent(cursor)}` : ''}`
/**
 * Riparte dall'alto: la prima pagina è quella del server (così chi non è più amico e ciò che è tornato privato spariscono), le pagine già
 * scaricate restano solo se la prosecuzione è la stessa.
 */
export async function refreshFeed(): Promise<boolean> {
	const r = await json<{ workouts: FeedItem[]; next: string | null }>(feedUrl(null))
	if (!r) return F.feed !== null
	const last = r.workouts.at(-1)?.uuid
	const at = F.feed && r.next ? F.feed.findIndex((x) => x.uuid === last) : -1
	if (at >= 0) F.feed = [...r.workouts, ...F.feed!.slice(at + 1)]
	else { F.feed = r.workouts; F.feedNext = r.next }
	return true
}
export async function moreFeed(): Promise<void> {
	if (!F.feedNext || !F.feed) return
	const r = await json<{ workouts: FeedItem[]; next: string | null }>(feedUrl(F.feedNext))
	if (!r) return
	const have = new Set(F.feed.map((x) => x.uuid))
	F.feed = [...F.feed, ...r.workouts.filter((x) => !have.has(x.uuid))]
	F.feedNext = r.next
}
/** Gli allenamenti condivisi di una persona (anche i tuoi), a pagine come il feed. */
export const getWorkouts = (id: number, cursor: string | null) =>
	json<{ workouts: FeedItem[]; next: string | null }>(`/api/friends/${id}/workouts${cursor ? `?cursor=${encodeURIComponent(cursor)}` : ''}`)
export const getDetail = (owner: number, uuid: string) => json<Detail>(`/api/friends/${owner}/workouts/${uuid}`)
export const getStats = (id: number) => json<FriendStats>(`/api/friends/${id}/profile`)
export const getComparison = (id: number, days: number) => json<Comparison>(`/api/friends/${id}/compare?period=${days}`)
export const photoSrc = (owner: number, uuid: string, sha: string) => `/api/friends/${owner}/workouts/${uuid}/photos/${sha}`

const base = (owner: number, uuid: string) => `/api/friends/${owner}/workouts/${uuid}`
/** Mi piace subito sul bersaglio (una voce del feed o il dettaglio), poi si allinea alla risposta; se fallisce torna com'era. */
export async function setLike(target: { owner: Person; uuid: string; likes: Likes }, on: boolean): Promise<boolean> {
	const was = { ...target.likes }
	target.likes = { n: Math.max(0, was.n + (on ? 1 : -1)), me: on }
	const r = await attempt<{ likes: Likes }>(`${base(target.owner.id, target.uuid)}/likes`, { method: on ? 'POST' : 'DELETE' })
	if (!r.ok) { target.likes = was; return false }
	target.likes = { n: r.data.likes.n, me: r.data.likes.me }
	return true
}
/** Se non va: 'limite' (429/409: troppi commenti), 'rete' (senza rete) o 'altro'. */
export async function addComment(owner: number, uuid: string, text: string): Promise<{ comment: Comment } | { error: 'limite' | 'rete' | 'altro' }> {
	const r = await attempt<{ comment: Comment }>(`${base(owner, uuid)}/comments`, post({ text }))
	return r.ok ? r.data : { error: r.status === 429 || r.status === 409 ? 'limite' : r.status === 0 ? 'rete' : 'altro' }
}
export const deleteComment = async (owner: number, uuid: string, id: number) => (await attempt(`${base(owner, uuid)}/comments/${id}`, { method: 'DELETE' })).ok

// ---- notifiche ----
export const getNotices = async () => (await json<{ unread: Notice[] }>('/api/notifications'))?.unread ?? null
export const markNoticesRead = async () => !!(await json('/api/notifications/read', { method: 'POST' }))

// ---- link di condivisione di una scheda ----
export const createShare = (kind: Share['kind'], uuid: string) => attempt<{ id: number; token: string; url: string }>('/api/shares', post({ kind, uuid }))
export const listShares = async () => (await json<{ shares: Share[] }>('/api/shares'))?.shares ?? null
export const revokeShare = async (id: number) => (await attempt(`/api/shares/${id}`, { method: 'DELETE' })).ok
export const getSharedPlan = (token: string) => attempt<SharedPlan>(`/api/c/${encodeURIComponent(token)}`)
export const importSharedPlan = (token: string) => attempt<{ program: string | null; templates: string[]; exercises: number }>(`/api/c/${encodeURIComponent(token)}/import`, { method: 'POST' })

/** Il link da condividere: apre Peak (dopo il login) e vi fa amici. */
export const inviteLink = (code: string) => `${location.origin}/invite/${code}`
