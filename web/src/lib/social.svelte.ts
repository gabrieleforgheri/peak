// Gli amici: tutto passa dal server (ogni percorso controlla l'amicizia e toglie i nascosti). Qui solo chiamate e un po' di stato.

import { call } from './sync.ts'

export interface Person { id: number; username: string; name: string }
export interface Friends { amici: Person[]; ricevute: Person[]; inviate: Person[] }
export type FriendState = 'nessuno' | 'amici' | 'inviata' | 'ricevuta'
export interface Max { catalog: string; name: string; oneRm: number; weight: number; reps: number; date: number }
export interface Row { catalog: string; name: string; sets: number; repsMin: number; repsMax: number }
export interface SharedTemplate { uuid: string; name: string; rows: Row[] }
export interface Profile extends Person { maxes: Max[]; templates: SharedTemplate[] }
export interface BoardRow { id: number; username: string; tu: boolean; name: string; oneRm: number; weight: number; reps: number; date: number }
export interface LeagueRow { id: number; username: string; tu: boolean; volume30: number; sessions30: number; streak: number; last: number | null }
export interface NewsEvent extends Max { id: number; username: string; sorpasso: boolean }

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
export interface Share { id: number; tipo: 'template' | 'program'; uuid: string; nome: string; creata: number }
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

export async function loadFriends() { const r = await json<Friends>('/api/amici'); if (r) F.friends = r }
export async function loadNews() { const r = await json<{ eventi: NewsEvent[] }>('/api/novita'); if (r) F.news = r.eventi }
export const searchUsers = async (q: string) => (await json<{ utenti: (Person & { stato: FriendState })[] }>(`/api/amici/cerca?q=${encodeURIComponent(q)}`))?.utenti ?? []
export const requestFriend = async (id: number) => { const r = await json<{ stato: FriendState }>('/api/amici', post({ id })); await loadFriends(); return r?.stato ?? null }
export const acceptFriend = async (id: number) => { const r = await json(`/api/amici/${id}/accetta`, { method: 'POST' }); await loadFriends(); return !!r }
export const removeFriend = async (id: number) => { await json(`/api/amici/${id}`, { method: 'DELETE' }); await loadFriends() }
export const createInvite = () => json<{ codice: string; scade: number }>('/api/inviti', { method: 'POST' })
export const useInvite = (code: string) => json<{ amico: Person }>(`/api/inviti/${encodeURIComponent(code)}`, { method: 'POST' })
export const getLeague = async () => (await json<{ righe: LeagueRow[] }>('/api/lega'))?.righe ?? null
/** L'autore di Peak e lo stato della vostra amicizia, per la lettera di benvenuto (11.7); null se non c'è. */
export const getAuthor = async () => (await json<{ autore: (Person & { stato: FriendState }) | null }>('/api/autore'))?.autore ?? null
export const getProfile = (id: number) => json<Profile>(`/api/amici/${id}`)
export const getBoard = async (catalog: string, days = 0) => (await json<{ righe: BoardRowW[] }>(`/api/classifica/${encodeURIComponent(catalog)}?periodo=${days}`))?.righe ?? null
export const getBoards = async (days = 0) => (await json<{ esercizi: BoardItem[] }>(`/api/classifiche?periodo=${days}`))?.esercizi ?? null

// ---- il feed: la lista resta in `F` così tornando da un allenamento si ritrova dov'era ----
const feedUrl = (cursor: string | null) => `/api/feed${cursor ? `?cursore=${encodeURIComponent(cursor)}` : ''}`
/** Riparte dall'alto: i nuovi si mettono in testa, quelli già visti si aggiornano (mi piace, commenti), gli altri restano. */
export async function refreshFeed(): Promise<boolean> {
	const r = await json<{ allenamenti: FeedItem[]; prossimo: string | null }>(feedUrl(null))
	if (!r) return F.feed !== null
	if (!F.feed) { F.feed = r.allenamenti; F.feedNext = r.prossimo; return true }
	const fresh = new Map(r.allenamenti.map((x) => [x.uuid, x]))
	const old = new Set(F.feed.map((x) => x.uuid))
	F.feed = [...r.allenamenti.filter((x) => !old.has(x.uuid)), ...F.feed.map((x) => fresh.get(x.uuid) ?? x)]
	return true
}
export async function moreFeed(): Promise<void> {
	if (!F.feedNext || !F.feed) return
	const r = await json<{ allenamenti: FeedItem[]; prossimo: string | null }>(feedUrl(F.feedNext))
	if (!r) return
	const have = new Set(F.feed.map((x) => x.uuid))
	F.feed = [...F.feed, ...r.allenamenti.filter((x) => !have.has(x.uuid))]
	F.feedNext = r.prossimo
}
/** Gli allenamenti condivisi di una persona (anche i tuoi), a pagine come il feed. */
export const getWorkouts = (id: number, cursor: string | null) =>
	json<{ allenamenti: FeedItem[]; prossimo: string | null }>(`/api/amici/${id}/allenamenti${cursor ? `?cursore=${encodeURIComponent(cursor)}` : ''}`)
export const getDetail = (owner: number, uuid: string) => json<Detail>(`/api/amici/${owner}/allenamenti/${uuid}`)
export const getStats = (id: number) => json<FriendStats>(`/api/amici/${id}/profilo`)
export const getComparison = (id: number, days: number) => json<Comparison>(`/api/amici/${id}/confronto?periodo=${days}`)
export const photoSrc = (owner: number, uuid: string, sha: string) => `/api/amici/${owner}/allenamenti/${uuid}/foto/${sha}`

const base = (owner: number, uuid: string) => `/api/amici/${owner}/allenamenti/${uuid}`
/** Mi piace subito sul bersaglio (una voce del feed o il dettaglio), poi si allinea alla risposta; se fallisce torna com'era. */
export async function setLike(target: { owner: Person; uuid: string; likes: Likes }, on: boolean): Promise<boolean> {
	const was = { ...target.likes }
	target.likes = { n: Math.max(0, was.n + (on ? 1 : -1)), me: on }
	const r = await attempt<{ likes: Likes }>(`${base(target.owner.id, target.uuid)}/mipiace`, { method: on ? 'POST' : 'DELETE' })
	if (!r.ok) { target.likes = was; return false }
	target.likes = { n: r.data.likes.n, me: r.data.likes.me }
	return true
}
/** Se non va: 'limite' (429/409: troppi commenti), 'rete' (senza rete) o 'altro'. */
export async function addComment(owner: number, uuid: string, text: string): Promise<{ comment: Comment } | { error: 'limite' | 'rete' | 'altro' }> {
	const r = await attempt<{ comment: Comment }>(`${base(owner, uuid)}/commenti`, post({ testo: text }))
	return r.ok ? r.data : { error: r.status === 429 || r.status === 409 ? 'limite' : r.status === 0 ? 'rete' : 'altro' }
}
export const deleteComment = async (owner: number, uuid: string, id: number) => (await attempt(`${base(owner, uuid)}/commenti/${id}`, { method: 'DELETE' })).ok

// ---- notifiche ----
export const getNotices = async () => (await json<{ nuove: Notice[] }>('/api/notifiche'))?.nuove ?? null
export const markNoticesRead = async () => !!(await json('/api/notifiche/lette', { method: 'POST' }))

// ---- link di condivisione di una scheda ----
export const createShare = (tipo: Share['tipo'], uuid: string) => attempt<{ id: number; token: string; url: string }>('/api/condivisioni', post({ tipo, uuid }))
export const listShares = async () => (await json<{ condivisioni: Share[] }>('/api/condivisioni'))?.condivisioni ?? null
export const revokeShare = async (id: number) => (await attempt(`/api/condivisioni/${id}`, { method: 'DELETE' })).ok
export const getSharedPlan = (token: string) => attempt<SharedPlan>(`/api/c/${encodeURIComponent(token)}`)
export const importSharedPlan = (token: string) => attempt<{ program: string | null; templates: string[]; exercises: number }>(`/api/c/${encodeURIComponent(token)}/importa`, { method: 'POST' })

/** Il link da condividere: apre Peak (dopo il login) e vi fa amici. */
export const inviteLink = (code: string) => `${location.origin}/invito/${code}`
