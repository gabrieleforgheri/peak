// Gli allenamenti che un amico ha scelto di mostrare (visibilità 'friends'): feed, dettaglio, profilo, confronto.
// Regole, tutte valutate a ogni richiesta (mai in cache):
//  - esce solo un allenamento finito, vivo, con `visibility: 'friends'`, e solo a chi è amico di chi l'ha fatto (o a lui);
//  - i campi che escono sono elencati uno per uno qui: mai uno spread di un documento;
//  - non escono mai: note di scheda/esercizio/`today`, recupero, rpe, ora delle serie, battito, kcal, peso corporeo (il volume
//    è peso x ripetizioni, mai col peso corporeo), sesso, anno di nascita, esercizi nascosti o archiviati, foto dei progressi.
//    L'unico testo libero è la descrizione dell'allenamento (`note`), che l'autore scrive per essere letta.
// ponytail: per il dettaglio si rilegge l'archivio dell'autore (servono i record); il feed legge solo serie ed esercizi
// degli allenamenti della pagina. Una cache per utente se gli utenti diventano centinaia.

import { normUuid, split, type ExerciseDoc, type LiveDoc, type WorkoutDoc } from '../common/docs.ts'
import type { Measure } from '../common/domain.ts'
import type { Muscle } from '../common/muscle-info.ts'
import { deriveRecords } from '../common/records.ts'
import { digestWorkout, type StatsLookup } from '../common/statistics.ts'
import { CATALOG } from './catalog.ts'
import type { Person, Store } from './store.ts'

export const FEED_PAGE = 20
const CATALOG_BY_ID = new Map(CATALOG.map((e) => [e.id, e]))

/** Gli esercizi che si possono mostrare: non archiviati, non nascosti (la stessa regola di social.ts). */
export const shown = (e: LiveDoc<'exercise'>): boolean => !e.data.isArchived && !e.data.hidden

/** I muscoli di un esercizio: quelli della voce del catalogo, o i propri se è personalizzato. */
export const musclesOfExercise = (e: ExerciseDoc): readonly Muscle[] => (e.catalog ? CATALOG_BY_ID.get(e.catalog)?.muscles ?? [] : e.muscles)

export interface Lookup extends StatsLookup {
  shown: Map<string, LiveDoc<'exercise'>>
}
export function lookupOf(exercises: LiveDoc<'exercise'>[]): Lookup {
  const visible = new Map(exercises.filter(shown).map((e) => [e.uuid, e]))
  return {
    shown: visible,
    musclesOf: (id) => { const e = visible.get(id); return e ? musclesOfExercise(e.data) : [] },
    groupOf: (id) => visible.get(id)?.data.muscleGroup,
    measureOf: (id) => visible.get(id)?.data.measure,
  }
}

/**
 * Durata in secondi: fine meno inizio, meno le pause se il documento le dichiara. 0 se non si sa.
 * ponytail: da sostituire con la funzione comune della durata (common/stats.ts) quando arriva.
 */
export function durationOf(w: WorkoutDoc): number {
  const paused = (w as { paused?: unknown }).paused
  const end = w.endedAt ? Date.parse(w.endedAt) : NaN
  return Math.max(0, Math.round((end - Date.parse(w.date)) / 1000) - (typeof paused === 'number' ? paused : 0)) || 0
}

/**
 * Il carico sollevato che si può mostrare: peso x ripetizioni per i tipi dove il peso è un carico (peso e ripetizioni, zavorra).
 * Mai (corpo + zavorra) né (corpo - aiuto): ricostruirebbero il peso corporeo.
 */
export const plainVolume = (s: { weight: number; reps: number }, measure: Measure | undefined): number =>
  measure === undefined || measure === 'weighted' ? s.weight * s.reps : 0

export const personOf = (p: Person) => ({ id: p.id, username: p.username, name: p.name })

// ---- cursore -------------------------------------------------------------------------------------------

export interface Cursor { date: string; owner: number; uuid: string }
export const encodeCursor = (c: Cursor): string => Buffer.from(JSON.stringify([c.date, c.owner, c.uuid])).toString('base64url')
/** `null` se non è un cursore valido (la richiesta riparte dall'inizio solo se manca, non se è rotto: la rotta risponde 400). */
export function decodeCursor(text: string): Cursor | null {
  try {
    const [date, owner, uuid] = JSON.parse(Buffer.from(text, 'base64url').toString('utf8')) as unknown[]
    if (typeof date !== 'string' || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(date) || !Number.isInteger(owner) || (owner as number) < 1) return null
    const id = normUuid(uuid)
    return id ? { date, owner: owner as number, uuid: id } : null
  } catch { return null }
}

// ---- elenco --------------------------------------------------------------------------------------------

export interface FeedItem {
  owner: { id: number; username: string; name: string }
  uuid: string; name: string; note?: string; date: string; endedAt: string
  /** Durata in secondi. */
  seconds: number
  /** Serie di lavoro (riscaldamento escluso) e carico sollevato in kg x ripetizioni. */
  sets: number; volume: number
  /** I primi tre esercizi nell'ordine in cui si sono fatti, e quanti altri ce ne sono. */
  exercises: { catalog: string; name: string }[]; more: number
  /** Gli sha256 delle foto (fino a 3): si leggono da `GET /api/amici/<id>/allenamenti/<uuid>/foto/<sha>`. */
  photos: string[]
  /** I mi piace (solo di chi e' amico del proprietario) e il numero di commenti. */
  likes: { n: number; me: boolean }; commentCount: number
}

type Social = ReturnType<Store['socialOf']> extends Map<string, infer V> ? V : never
const NO_SOCIAL: Social = { likes: { n: 0, me: false, recent: [] }, comments: 0 }

const byOrder = (a: LiveDoc<'set'>, b: LiveDoc<'set'>) => a.data.order - b.data.order || (a.uuid < b.uuid ? -1 : 1)

/** Le serie che si mostrano di un allenamento: esercizio visibile, in ordine. */
export function shownSets(sets: LiveDoc<'set'>[], lk: Lookup): LiveDoc<'set'>[] {
  return sets.filter((s) => s.data.exercise !== null && lk.shown.has(s.data.exercise)).sort(byOrder)
}

export function feedItem(owner: Person, uuid: string, w: WorkoutDoc, sets: LiveDoc<'set'>[], lk: Lookup, social: Social = NO_SOCIAL): FeedItem {
  const mine = shownSets(sets, lk)
  const work = mine.filter((s) => !s.data.isWarmup)
  const order: string[] = []
  for (const s of mine) if (!order.includes(s.data.exercise!)) order.push(s.data.exercise!)
  const item: FeedItem = {
    owner: personOf(owner), uuid, name: w.name, date: w.date, endedAt: w.endedAt!, seconds: durationOf(w),
    sets: work.length, volume: work.reduce((v, s) => v + plainVolume(s.data, lk.measureOf(s.data.exercise!)), 0),
    exercises: order.slice(0, 3).map((id) => { const e = lk.shown.get(id)!.data; return { catalog: e.catalog, name: e.name } }),
    more: Math.max(0, order.length - 3), photos: w.photos ?? [],
    likes: { n: social.likes.n, me: social.likes.me }, commentCount: social.comments,
  }
  if (w.note) item.note = w.note
  return item
}

/**
 * Una pagina di allenamenti visibili dei `owners` (già verificati come amici di chi chiede: tocca a chi chiama), dal più recente.
 * `prossimo` è il cursore per la pagina dopo, o null se non ce n'è.
 */
export function feedPage(store: Store, viewer: number, owners: Person[], cursor: Cursor | null): { items: FeedItem[]; next: string | null } {
  const rows = owners.flatMap((o) => store.workoutsOf(o.id, FEED_PAGE + 1, cursor ?? undefined).map((r) => ({ o, ...r })))
  rows.sort((a, b) => (a.data.date < b.data.date ? 1 : a.data.date > b.data.date ? -1 : b.o.id - a.o.id || (a.uuid < b.uuid ? 1 : -1)))
  const page = rows.slice(0, FEED_PAGE)
  const lookups = new Map<number, Lookup>()
  const socials = new Map<number, ReturnType<Store['socialOf']>>()
  const items = page.map(({ o, uuid, data }) => {
    const lk = lookups.get(o.id) ?? lookups.set(o.id, lookupOf(store.docsOfKind(o.id, 'exercise'))).get(o.id)!
    const soc = socials.get(o.id) ?? socials.set(o.id, store.socialOf(o.id, viewer, page.filter((r) => r.o.id === o.id).map((r) => r.uuid))).get(o.id)!
    return feedItem(o, uuid, data, store.setsOfWorkout(o.id, uuid), lk, soc.get(uuid))
  })
  const last = page[page.length - 1]
  return { items, next: rows.length > FEED_PAGE && last ? encodeCursor({ date: last.data.date, owner: last.o.id, uuid: last.uuid }) : null }
}


// ---- dettaglio di un allenamento ------------------------------------------------------------------------

export interface DetailSet { weight: number; reps: number; warmup?: true; type?: string; seconds?: number; distance?: number; singleArm?: true; record?: true }
export interface DetailExercise { catalog: string; name: string; group: string; measure?: Measure; muscles: readonly Muscle[]; sets: DetailSet[] }
/** Quello che serve per ricopiare l'allenamento come scheda: esercizio, serie e ripetizioni, mai pesi, note o recuperi. */
export interface CopyRow { catalog: string; name: string; group: string; measure?: Measure; muscles?: readonly Muscle[]; sets: number; repsMin: number; repsMax: number }
export interface DetailComment { id: number; user: { id: number; username: string; name: string }; text: string; date: number; mine: boolean; canDelete: boolean }
export interface Detail extends FeedItem {
  /** Gli ultimi che hanno messo mi piace (al massimo 3). */
  recentLikes: { username: string; name: string }[]
  comments: DetailComment[]
  exercises: DetailExercise[]
  /** Serie per muscolo (1 al principale, mezza ai secondari) e per gruppo, riscaldamento escluso. */
  muscles: Record<string, number>; groups: Record<string, number>
  /** I record battuti in questo allenamento. */
  records: { catalog: string; name: string; weight: number; reps: number; seconds?: number; distance?: number }[]
  copy: { name: string; rows: CopyRow[] }
}

export function workoutDetail(store: Store, viewer: number, owner: Person, uuid: string, w: WorkoutDoc): Detail {
  const d = split(store.live(owner.id))
  const lk = lookupOf(d.exercises)
  const measures = new Map(d.exercises.flatMap((e) => (e.data.measure ? [[e.uuid, e.data.measure] as const] : [])))
  const liveWk = new Set(d.workouts.map((x) => x.uuid))
  const { prSets } = deriveRecords(
    d.records.map((r) => ({ uuid: r.uuid, exercise: r.data.exercise, date: Date.parse(r.data.date), weight: r.data.weight, reps: r.data.reps, singleArm: r.data.singleArm === true })),
    d.sets.map((s) => ({ uuid: s.uuid, exercise: s.data.exercise, workout: s.data.workout, weight: s.data.weight, reps: s.data.reps, isWarmup: s.data.isWarmup, order: s.data.order, createdAt: Date.parse(s.data.createdAt), noRecord: s.data.noRecord, singleArm: s.data.singleArm, seconds: s.data.seconds, distance: s.data.distance })),
    liveWk, measures,
  )
  const mine = shownSets(d.sets.filter((s) => s.data.workout === uuid), lk)
  const byId = new Map<string, DetailExercise>()
  const records: Detail['records'] = []
  for (const s of mine) {
    const e = lk.shown.get(s.data.exercise!)!.data
    let ex = byId.get(s.data.exercise!)
    if (!ex) {
      ex = { catalog: e.catalog, name: e.name, group: e.muscleGroup, ...(e.measure ? { measure: e.measure } : {}), muscles: musclesOfExercise(e), sets: [] }
      byId.set(s.data.exercise!, ex)
    }
    const x = s.data
    const pr = prSets.has(s.uuid) && !x.isWarmup
    ex.sets.push({
      weight: x.weight, reps: x.reps, ...(x.isWarmup ? { warmup: true as const } : {}), ...(x.type ? { type: x.type } : {}),
      ...(x.seconds !== undefined ? { seconds: x.seconds } : {}), ...(x.distance !== undefined ? { distance: x.distance } : {}),
      ...(x.singleArm ? { singleArm: true as const } : {}), ...(pr ? { record: true as const } : {}),
    })
    if (pr) records.push({ catalog: e.catalog, name: e.name, weight: x.weight, reps: x.reps, ...(x.seconds !== undefined ? { seconds: x.seconds } : {}), ...(x.distance !== undefined ? { distance: x.distance } : {}) })
  }
  const exercises = [...byId.values()]
  const work = mine.filter((s) => !s.data.isWarmup)
  const digest = digestWorkout({
    id: uuid, date: Date.parse(w.date), seconds: durationOf(w), volume: 0,
    sets: work.map((s) => ({ exercise: s.data.exercise, weight: s.data.weight, reps: s.data.reps, isWarmup: false })),
  }, lk)
  const rows: CopyRow[] = exercises.map((e) => {
    const reps = e.sets.filter((s) => !s.warmup).map((s) => s.reps).filter((r) => r > 0)
    const n = e.sets.filter((s) => !s.warmup).length
    return {
      catalog: e.catalog, name: e.name, group: e.group, ...(e.measure ? { measure: e.measure } : {}), ...(e.catalog ? {} : { muscles: e.muscles }),
      sets: Math.min(20, n), repsMin: reps.length ? Math.min(100, ...reps) : 0, repsMax: reps.length ? Math.min(100, Math.max(...reps)) : 0,
    }
  })
  const social = store.socialOf(owner.id, viewer, [uuid]).get(uuid)
  return {
    ...feedItem(owner, uuid, w, d.sets.filter((s) => s.data.workout === uuid), lk, social),
    recentLikes: social?.likes.recent ?? [], comments: store.commentsOf(owner.id, uuid, viewer),
    exercises, muscles: digest.muscles, groups: digest.groups, records, copy: { name: w.name, rows },
  }
}
