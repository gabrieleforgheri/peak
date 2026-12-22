// Sincronizzazione: prima le foto in coda, poi i documenti modificati, poi la pull. Mai due giri insieme.
// Se non c'è rete o la sessione è scaduta la coda resta com'è e si riprova al prossimo segnale.

import { ONBOARDING_KEY } from './onboarding.ts'
import { FORMAT, kindsNewerThan, type Kind, type MeasurementDoc } from '@common/docs.ts'
import { forWire, keepLocalPhoto } from '@common/measurements.ts'
import * as idb from './idb.ts'
import { S, applyRemote, countDirty, getModel, load, onWrite, put, rows, wipeLocal } from './store.svelte.ts'
import { loadCatalog } from './catalog.ts'
import { lang } from './i18n.ts'

const PUSH_BATCH = 500
// `FORMAT` (common/docs.ts) dice al server che questo client conosce tutti i campi nati fino a quel numero: ciò che manca è il valore di base, non «non so».
/** Se il formato salvato e' piu' vecchio di un tipo (`KIND_FORMAT`), il server non lo mandava e il cursore l'ha saltato: una lettura da 0, una volta sola. */
let fullPull = false
let running: Promise<void> | null = null
let timer: ReturnType<typeof setTimeout> | undefined
let cursor = 0

interface Wire { kind: Kind; uuid: string; data: unknown; m: number; deleted: boolean }

class Unauthorized extends Error {}

async function api(path: string, init?: RequestInit): Promise<Response> {
	// una richiesta bloccata (rete che c'è e non passa niente) non deve tenere ferma la sincronizzazione: si riprova
	const res = await fetch(path, { credentials: 'same-origin', signal: AbortSignal.timeout(60_000), ...init })
	if (res.status === 401) throw new Unauthorized()
	return res
}

const photosOnAccount = (): boolean => getModel().settings.photosOnAccount === true

/**
 * Carica le foto in coda. Quelle dei progressi (`progress`) solo con l'opzione accesa; se il server dice «troppe foto» restano
 * da caricare (si riprova al giro dopo, quando ne togli qualcuna) e `S.photosFull` lo fa vedere. Ritorna gli sha dei progressi saliti ora.
 */
async function uploadPhotos(): Promise<string[]> {
	const up: string[] = []
	let full = false
	for (const p of await idb.allPhotos()) {
		if (p.uploaded || p.failed || (p.progress && !photosOnAccount())) continue
		const res = await api(`/api/photos/${p.sha}`, { method: 'PUT', body: p.blob, headers: { 'content-type': 'image/jpeg' } })
		if (res.ok) { await idb.putPhoto({ ...p, uploaded: true }); if (p.progress) up.push(p.sha) }
		else if (res.status === 409 && p.progress) full = true
		else if (res.status >= 500 || res.status === 408 || res.status === 429) throw new Error(`foto ${res.status}`)
		else { console.warn('foto rifiutata dal server', p.sha, res.status); await idb.putPhoto({ ...p, failed: true }) }
	}
	S.photosFull = full
	return up
}

/** Scarica le foto richiamate dagli esercizi e dalle misure e non ancora sul dispositivo. */
async function downloadPhotos() {
	const have = new Set((await idb.allPhotos()).map((p) => p.sha))
	for (const r of rows.values()) {
		const sha = (r.data as { photo?: string } | null)?.photo
		if ((r.kind !== 'exercise' && r.kind !== 'measurement') || r.deleted || !sha || have.has(sha)) continue
		have.add(sha)
		const res = await api(`/api/photos/${sha}`)
		if (res.ok) await idb.putPhoto({ sha, blob: await res.blob(), uploaded: true, ...(r.kind === 'measurement' ? { progress: true } : {}) })
	}
}

/** `onAccount(sha)`: la foto non e' una foto dei progressi che resta solo su questo dispositivo. */
async function onAccountFn(): Promise<(sha: string) => boolean> {
	const mine = new Set((await idb.allPhotos()).filter((p) => p.progress && !p.uploaded).map((p) => p.sha))
	return (sha) => !mine.has(sha)
}

/** Le voci delle misure rimesse sporche perche' la loro foto e' appena salita sull'account: ora il documento deve portarla. */
function resendWithPhoto(shas: string[]) {
	const set = new Set(shas)
	for (const r of [...rows.values()]) if (r.kind === 'measurement' && !r.deleted && !r.dirty && set.has((r.data as MeasurementDoc).photo ?? '')) put('measurement', r.uuid, r.data as MeasurementDoc)
}

/** Una voce delle misure che arriva dal server senza foto non cancella il legame con la foto che resta solo qui. */
function keepPhotos(docs: Wire[], onAccount: (sha: string) => boolean): Wire[] {
	return docs.map((d) => d.kind === 'measurement' && !d.deleted && d.data
		? { ...d, data: keepLocalPhoto(d.data as MeasurementDoc, rows.get(`${d.kind}:${d.uuid}`)?.data as MeasurementDoc | null | undefined, onAccount) }
		: d)
}

/** Documenti che il server ha scartato, con la `m` che ha rifiutato: restano sporchi (non si perdono) ma non si rimandano finché non cambiano. */
const rejected = new Map<string, number>()

async function push() {
	const onAccount = await onAccountFn()
	const dirty = [...rows.values()].filter((r) => r.dirty && rejected.get(r.key) !== r.m)
	for (let i = 0; i < dirty.length; i += PUSH_BATCH) {
		const chunk = dirty.slice(i, i + PUSH_BATCH)
		const body: Wire[] = chunk.map((r) => ({ kind: r.kind, uuid: r.uuid, data: r.kind === 'measurement' && r.data ? forWire(r.data as MeasurementDoc, onAccount) : r.data, m: r.m, deleted: r.deleted }))
		const res = await api('/api/sync', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ docs: body, format: FORMAT }) })
		if (!res.ok) throw new Error(`push ${res.status}`)
		const out = (await res.json()) as { rejected: Wire[]; dropped: { kind: string; uuid: string; error: string }[] }
		const lost = new Set(out.rejected.map((d) => `${d.kind}:${d.uuid}`))
		const cleaned: idb.Row[] = []
		for (const sent of chunk) {
			const now = rows.get(sent.key)
			// toccato mentre il push era in volo: resta sporco e riparte al prossimo giro
			if (!now || now.m !== sent.m || lost.has(sent.key)) continue
			if (out.dropped.some((b) => `${b.kind}:${b.uuid}` === sent.key)) continue
			const clean = { ...now, dirty: false }
			rows.set(sent.key, clean)
			rejected.delete(sent.key)
			cleaned.push(clean)
		}
		for (const bad of out.dropped) {
			console.warn('documento scartato dal server', bad)
			const row = rows.get(`${bad.kind}:${bad.uuid}`)
			if (row?.dirty) rejected.set(row.key, row.m)
		}
		if (cleaned.length) await idb.writeRows(cleaned)
		// perso contro una versione più nuova: il server ci rimanda la sua
		if (out.rejected.length) applyRemote(keepPhotos(out.rejected, onAccount), true)
	}
}

async function pull() {
	const res = await api(`/api/sync?after=${fullPull ? 0 : cursor}&format=${FORMAT}`)
	if (!res.ok) throw new Error(`pull ${res.status}`)
	const out = (await res.json()) as { rev: number; docs: Wire[] }
	applyRemote(keepPhotos(out.docs, await onAccountFn()))
	cursor = out.rev
	await idb.setMeta('cursor', cursor)
	await idb.setMeta('formato', FORMAT)
	fullPull = false
	S.synced = true
	await idb.setMeta('synced', true)
}

export function syncNow(): Promise<void> {
	if (running) return running
	if (!S.ready || S.auth === 'none') return Promise.resolve()
	if (import.meta.env.DEV && S.user?.sub === 'dev') {
		S.online = true
		S.auth = 'ok'
		S.error = ''
		S.lastSync = Date.now()
		return Promise.resolve()
	}
	S.syncing = true
	running = (async () => {
		try {
			resendWithPhoto(await uploadPhotos())
			await push()
			await pull()
			await downloadPhotos()
			S.online = true
			S.auth = 'ok'
			S.error = rejected.size ? `rifiutati dal server: ${rejected.size}` : ''
			S.lastSync = Date.now()
		} catch (e) {
			if (e instanceof Unauthorized) S.auth = 'expired'
			else if (e instanceof TypeError || (e as Error)?.name === 'TimeoutError') S.online = false // fetch senza rete, o rete che non risponde
			else S.error = String(e)
		} finally {
			S.syncing = false
			S.dirty = countDirty()
			running = null
		}
	})()
	return running
}

/** Dopo una scrittura si aspetta un attimo, così una raffica di modifiche fa un solo giro. */
function schedule() {
	clearTimeout(timer)
	timer = setTimeout(() => void syncNow(), 1500)
}

/** Dopo un'operazione in blocco sul server: si butta la copia locale e si riparte da zero. */
export async function resync() {
	await running
	await wipeLocal()
	cursor = 0
	await idb.setMeta('cursor', 0)
	fullPull = false
	await syncNow()
}

async function seedDevData() {
	const cat = await loadCatalog()
	const isIt = lang === 'it'
	const legEx = cat.find((e) => e.id === 'leg-extension')
	const latEx = cat.find((e) => e.id === 'lat-pulldown')
	const benchEx = cat.find((e) => e.id === 'bench-press-barbell')
	const smithEx = cat.find((e) => e.id === 'squat-smith')

	const ex1Id = 'A0000000-0000-0000-0000-000000000001'
	const ex2Id = 'A0000000-0000-0000-0000-000000000002'
	const ex3Id = 'A0000000-0000-0000-0000-000000000003'
	const ex4Id = 'A0000000-0000-0000-0000-000000000004'

	put('exercise', ex1Id, {
		name: isIt ? 'Leg Extension' : 'Leg Extension',
		muscleGroup: legEx?.group ?? 'gambe',
		notes: isIt ? 'Punta i piedi leggermente verso l\'esterno.' : 'Point your toes slightly outward.',
		incrementStep: 5, sortIndex: 0, isArchived: false, createdAt: new Date().toISOString(),
		glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 90,
		catalog: legEx?.id ?? 'leg-extension', muscles: legEx?.muscles ?? ['quadriceps'], view: legEx?.view ?? 'front', hidden: false, custom: false,
		barWeight: 0,
		weightDisplay: 'absolute', plateLoaded: false, perSide: false,
	})

	if (latEx) {
		put('exercise', ex2Id, {
			name: isIt ? latEx.it : latEx.en,
			muscleGroup: latEx.group,
			notes: isIt ? 'Tira la sbarra verso il petto alto mantenendo i gomiti verso il basso.' : 'Pull the bar to your upper chest keeping your elbows down.',
			incrementStep: 5, sortIndex: 1, isArchived: false, createdAt: new Date().toISOString(),
			glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 120,
			catalog: latEx.id, muscles: latEx.muscles, view: latEx.view, hidden: false, custom: false,
			barWeight: 0,
			weightDisplay: 'absolute', plateLoaded: false, perSide: false,
		})
	}

	if (benchEx) {
		put('exercise', ex3Id, {
			name: isIt ? benchEx.it : benchEx.en,
			muscleGroup: benchEx.group,
			notes: isIt ? 'Mantieni le scapole addotte e i piedi stabili a terra.' : 'Keep shoulder blades retracted and feet flat on the floor.',
			incrementStep: 2.5, sortIndex: 2, isArchived: false, createdAt: new Date().toISOString(),
			glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 120,
			catalog: benchEx.id, muscles: benchEx.muscles, view: benchEx.view, hidden: false, custom: false,
			barWeight: 20,
			weightDisplay: 'absolute', plateLoaded: false, perSide: false,
		})
	}

	if (smithEx) {
		put('exercise', ex4Id, {
			name: isIt ? smithEx.it : smithEx.en,
			muscleGroup: smithEx.group,
			notes: isIt ? 'Piedi leggermente avanti rispetto alla sbarra.' : 'Feet slightly ahead of the bar.',
			incrementStep: 2.5, sortIndex: 3, isArchived: false, createdAt: new Date().toISOString(),
			glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 120,
			catalog: smithEx.id, muscles: smithEx.muscles, view: smithEx.view, hidden: false, custom: false,
			barWeight: 15,
			weightDisplay: 'absolute', plateLoaded: false, perSide: false,
		})
	}

	// Allenamento scorso (con 3 serie di leg extension e 3 serie di panca piana)
	const prevWkId = 'B0000000-0000-0000-0000-000000000001'
	put('workout', prevWkId, {
		date: new Date(Date.now() - 3 * 86400000).toISOString(),
		endedAt: new Date(Date.now() - 3 * 86400000 + 3600000).toISOString(),
		name: isIt ? 'Gambe & Petto' : 'Legs & Chest',
		focus: 'gambe,petto',
		note: isIt ? 'Ottime sensazioni, carichi stabili.' : 'Great feeling, steady weights.',
		template: '',
		plan: [
			{ exercise: ex1Id, sets: 3, repsMin: 8, repsMax: 10, weight: 60 },
			...(benchEx ? [{ exercise: ex3Id, sets: 3, repsMin: 8, repsMax: 10, weight: 70 }] : []),
		],
	})
	put('set', 'C0000000-0000-0000-0000-000000000001', { workout: prevWkId, exercise: ex1Id, weight: 50, reps: 12, rpe: null, isWarmup: false, order: 0, createdAt: new Date(Date.now() - 3 * 86400000).toISOString(), noRecord: false, singleArm: false })
	put('set', 'C0000000-0000-0000-0000-000000000002', { workout: prevWkId, exercise: ex1Id, weight: 55, reps: 10, rpe: null, isWarmup: false, order: 1, createdAt: new Date(Date.now() - 3 * 86400000).toISOString(), noRecord: false, singleArm: false })
	put('set', 'C0000000-0000-0000-0000-000000000003', { workout: prevWkId, exercise: ex1Id, weight: 60, reps: 8, rpe: null, isWarmup: false, order: 2, createdAt: new Date(Date.now() - 3 * 86400000).toISOString(), noRecord: false, singleArm: false })
	if (benchEx) {
		put('set', 'C0000000-0000-0000-0000-000000000010', { workout: prevWkId, exercise: ex3Id, weight: 60, reps: 10, rpe: null, isWarmup: false, order: 3, createdAt: new Date(Date.now() - 3 * 86400000).toISOString(), noRecord: false, singleArm: false })
		put('set', 'C0000000-0000-0000-0000-000000000011', { workout: prevWkId, exercise: ex3Id, weight: 65, reps: 8, rpe: null, isWarmup: false, order: 4, createdAt: new Date(Date.now() - 3 * 86400000).toISOString(), noRecord: false, singleArm: false })
		put('set', 'C0000000-0000-0000-0000-000000000012', { workout: prevWkId, exercise: ex3Id, weight: 70, reps: 6, rpe: null, isWarmup: false, order: 5, createdAt: new Date(Date.now() - 3 * 86400000).toISOString(), noRecord: false, singleArm: false })
	}

	// Allenamento in corso di oggi
	const todayWkId = 'B0000000-0000-0000-0000-000000000002'
	put('workout', todayWkId, {
		date: new Date().toISOString(),
		endedAt: null,
		name: isIt ? 'Allenamento di oggi' : 'Today\'s Workout',
		focus: 'gambe,petto',
		note: '',
		template: '',
		plan: [
			{ exercise: ex1Id, sets: 4, repsMin: 8, repsMax: 10, weight: 60 },
			...(benchEx ? [{ exercise: ex3Id, sets: 3, repsMin: 8, repsMax: 10, weight: 70 }] : []),
			...(smithEx ? [{ exercise: ex4Id, sets: 3, repsMin: 8, repsMax: 10, weight: 55 }] : []),
			...(latEx ? [{ exercise: ex2Id, sets: 3, repsMin: 8, repsMax: 12, weight: 55 }] : []),
		],
	})
	put('set', 'C0000000-0000-0000-0000-000000000004', { workout: todayWkId, exercise: ex1Id, weight: 55, reps: 10, rpe: null, isWarmup: false, order: 0, createdAt: new Date().toISOString(), noRecord: false, singleArm: false })
	if (benchEx) {
		put('set', 'C0000000-0000-0000-0000-000000000013', { workout: todayWkId, exercise: ex3Id, weight: 65, reps: 8, rpe: null, isWarmup: false, order: 1, createdAt: new Date().toISOString(), noRecord: false, singleArm: false })
	}
}

export async function boot() {
	onWrite(schedule)
	let sub = localStorage.getItem('peak.sub')
	let info: { sub: string; name: string; username: string; vapid: string; since?: number } | null = null
	try {
		const res = await fetch('/api/me', { credentials: 'same-origin', signal: AbortSignal.timeout(10_000) }) // oltre, si apre la copia locale
		if (res.status === 401) {
			// niente sessione: con rete si va al login, senza si resta sulla copia locale se c'è
			S.auth = 'expired'
			if (!sub && !import.meta.env.DEV) { location.href = '/auth/login'; return }
		} else if (res.ok) info = await res.json()
	} catch { S.online = false }
	if (info && sub && info.sub !== sub) localStorage.removeItem(ONBOARDING_KEY) // un'altra persona su questo browser
	if (info) { sub = info.sub; localStorage.setItem('peak.sub', sub); S.user = info }
	if (!sub && import.meta.env.DEV) {
		sub = 'dev'
		localStorage.setItem('peak.sub', sub)
		info = { sub: 'dev', name: 'Gabriele', username: 'gabriele', vapid: '' }
		S.user = info
	}
	if (!sub) { S.error = 'offline'; S.ready = true; return }
	await load(sub)
	// l'account è stato eliminato e poi rifatto (consenso ritirato da un altro dispositivo): questa copia è di quello vecchio
	const since = await idb.getMeta<number>('since')
	if (info?.since && since && since !== info.since) await wipeLocal()
	if (info?.since) await idb.setMeta('since', info.since)
	cursor = (await idb.getMeta<number>('cursor')) ?? 0
	fullPull = cursor > 0 && kindsNewerThan((await idb.getMeta<number>('formato')) ?? 0).length > 0
	S.synced = (await idb.getMeta<boolean>('synced')) ?? (import.meta.env.DEV ? true : false)
	S.ready = true

	const devSeedLang = localStorage.getItem('peak.dev-seed-lang')
	const devSeedVer = localStorage.getItem('peak.dev-seed-ver')
	if (import.meta.env.DEV && (getModel().exercises.length === 0 || devSeedLang !== lang || devSeedVer !== '3')) {
		await seedDevData()
		localStorage.setItem('peak.dev-seed-lang', lang)
		localStorage.setItem('peak.dev-seed-ver', '3')
	}

	addEventListener('online', () => void syncNow())
	addEventListener('offline', () => { S.online = false })
	document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') void syncNow() })
	setInterval(() => { if (document.visibilityState === 'visible') void syncNow() }, 60_000)
	void syncNow()
}

/** Fetch con la stessa gestione della sessione, per le chiamate in blocco (import, catalogo, backup). */
export const call = api
