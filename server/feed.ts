// Gli allenamenti che un amico ha scelto di mostrare (visibilità 'friends'): feed, dettaglio, profilo, confronto.
// Regole, tutte valutate a ogni richiesta (mai in cache):
//  - esce solo un allenamento finito, vivo, con `visibility: 'friends'`, e solo a chi è amico di chi l'ha fatto (o a lui);
//  - i campi che escono sono elencati uno per uno qui: mai uno spread di un documento;
//  - non escono mai: note di scheda/esercizio/`today`, recupero, rpe, ora delle serie, battito, kcal, peso corporeo (il volume
//    è peso x ripetizioni, mai col peso corporeo), sesso, anno di nascita, esercizi nascosti o archiviati, foto dei progressi.
//    L'unico testo libero è la descrizione dell'allenamento (`note`), che l'autore scrive per essere letta.
// ponytail: per il dettaglio si rilegge l'archivio dell'autore (servono i record); il feed legge solo serie ed esercizi
// degli allenamenti della pagina. Una cache per utente se gli utenti diventano centinaia.

import { normUuid, type ExerciseDoc, type LiveDoc, type WorkoutDoc } from '../common/docs.ts'
import type { Measure } from '../common/domain.ts'
import type { Muscle } from '../common/muscle-info.ts'
import type { StatsLookup } from '../common/statistics.ts'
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
}

const byOrder = (a: LiveDoc<'set'>, b: LiveDoc<'set'>) => a.data.order - b.data.order || (a.uuid < b.uuid ? -1 : 1)

/** Le serie che si mostrano di un allenamento: esercizio visibile, in ordine. */
export function shownSets(sets: LiveDoc<'set'>[], lk: Lookup): LiveDoc<'set'>[] {
  return sets.filter((s) => s.data.exercise !== null && lk.shown.has(s.data.exercise)).sort(byOrder)
}

export function feedItem(owner: Person, uuid: string, w: WorkoutDoc, sets: LiveDoc<'set'>[], lk: Lookup): FeedItem {
  const mine = shownSets(sets, lk)
  const work = mine.filter((s) => !s.data.isWarmup)
  const order: string[] = []
  for (const s of mine) if (!order.includes(s.data.exercise!)) order.push(s.data.exercise!)
  const item: FeedItem = {
    owner: personOf(owner), uuid, name: w.name, date: w.date, endedAt: w.endedAt!, seconds: durationOf(w),
    sets: work.length, volume: work.reduce((v, s) => v + plainVolume(s.data, lk.measureOf(s.data.exercise!)), 0),
    exercises: order.slice(0, 3).map((id) => { const e = lk.shown.get(id)!.data; return { catalog: e.catalog, name: e.name } }),
    more: Math.max(0, order.length - 3), photos: w.photos ?? [],
  }
  if (w.note) item.note = w.note
  return item
}

/**
 * Una pagina di allenamenti visibili dei `owners` (già verificati come amici di chi chiede: tocca a chi chiama), dal più recente.
 * `prossimo` è il cursore per la pagina dopo, o null se non ce n'è.
 */
export function feedPage(store: Store, owners: Person[], cursor: Cursor | null): { items: FeedItem[]; next: string | null } {
  const rows = owners.flatMap((o) => store.workoutsOf(o.id, FEED_PAGE + 1, cursor ?? undefined).map((r) => ({ o, ...r })))
  rows.sort((a, b) => (a.data.date < b.data.date ? 1 : a.data.date > b.data.date ? -1 : b.o.id - a.o.id || (a.uuid < b.uuid ? 1 : -1)))
  const page = rows.slice(0, FEED_PAGE)
  const lookups = new Map<number, Lookup>()
  const items = page.map(({ o, uuid, data }) => {
    const lk = lookups.get(o.id) ?? lookups.set(o.id, lookupOf(store.docsOfKind(o.id, 'exercise'))).get(o.id)!
    return feedItem(o, uuid, data, store.setsOfWorkout(o.id, uuid), lk)
  })
  const last = page[page.length - 1]
  return { items, next: rows.length > FEED_PAGE && last ? encodeCursor({ date: last.data.date, owner: last.o.id, uuid: last.uuid }) : null }
}

