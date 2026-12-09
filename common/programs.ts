// I programmi pronti: `programs.json` è la fonte (scritta da noi, non copiata da altre app), letta da iPhone e web come il
// catalogo. Qui solo i tipi e due funzioni pure; il JSON si carica a parte, solo quando serve (web: import dinamico,
// server: readFileSync, iPhone: risorsa del bundle).
//
// Un programma non contiene pesi: li sceglie chi lo salva. Ogni riga è la forma di `PlanRow` (vedi docs.ts, scheda per
// serie) senza id e senza peso; chi salva il programma assegna gli id.
import type { TemplateIcon, TemplateItem } from './docs.ts'
import type { CatalogEntry } from './catalog.ts'
import type { Measure } from './domain.ts'
import { summarizeRows } from './plan.ts'

export const PROGRAM_LEVELS = ['beginner', 'intermediate', 'advanced'] as const
export type ProgramLevel = (typeof PROGRAM_LEVELS)[number]
export const PROGRAM_GOALS = ['strength', 'muscle', 'fitness'] as const
export type ProgramGoal = (typeof PROGRAM_GOALS)[number]
/** L'attrezzatura che serve al programma: `gym` = tutto, gli altri solo ciò che dicono (più il corpo libero). */
export const PROGRAM_EQUIPMENT = ['gym', 'dumbbell', 'bodyweight', 'band'] as const
export type ProgramEquipment = (typeof PROGRAM_EQUIPMENT)[number]
export const PROGRAM_CATEGORIES = ['home', 'travel', 'dumbbell', 'band', 'bodyweight', 'cardio', 'gym'] as const
export type ProgramCategory = (typeof PROGRAM_CATEGORIES)[number]
export const ROW_TYPES = ['warmup', 'normal', 'failure', 'drop'] as const

export interface ProgramRow {
  type: (typeof ROW_TYPES)[number]
  repsMin: number
  repsMax: number
  /** Durata della serie: obbligatoria per le misure a tempo (duration, durationWeight, distanceDuration), assente per le altre. */
  seconds?: number
  /** Metri: obbligatori per weightDistance (trasporti, slitta), assenti per le altre. */
  distance?: number
}
export interface ProgramItem {
  /** Id del catalogo (`catalog.json`). */
  catalog: string
  rows: ProgramRow[]
  /** Recupero in secondi; assente = quello generale; 0 = timer spento. */
  rest?: number
  /** Le voci con lo stesso numero, nello stesso giorno, sono un superset. */
  superset?: number
  note?: { it: string; en: string; es?: string }
}
export interface ProgramDay {
  it: string
  en: string
  es?: string
  icon?: TemplateIcon
  items: ProgramItem[]
}
export interface Program {
  /** Slug, per sempre lo stesso: non si cambia né si riusa. */
  id: string
  it: { name: string; description: string }
  en: { name: string; description: string }
  /** Senza spagnolo vale l'inglese. */
  es?: { name: string; description: string }
  level: ProgramLevel
  goal: ProgramGoal
  equipment: ProgramEquipment
  category: ProgramCategory[]
  /** Uguale ai giorni in `days`. */
  daysPerWeek: number
  days: ProgramDay[]
}

/** Il JSON di `programs.json` come lista; il controllo del contenuto lo fa `programs.test.ts`. */
export function parsePrograms(text: string): Program[] {
  const list: unknown = JSON.parse(text)
  if (!Array.isArray(list)) throw new Error('programs.json: serve una lista')
  return list as Program[]
}

/** Il cardio che si fa anche senza palestra. */
export const OUTDOOR_CARDIO = new Set(['jump-rope', 'outdoor-run', 'walk', 'cycling'])

/** Una voce del catalogo sta in un programma di questa attrezzatura? `gym` accetta tutto; gli altri il proprio attrezzo e il corpo libero. */
export function allowedIn(equipment: ProgramEquipment, entry: Pick<CatalogEntry, 'id' | 'equipment'>): boolean {
  if (equipment === 'gym') return true
  const eq = entry.equipment
  if (eq === 'bodyweight') return true
  if (eq === 'cardio') return OUTDOOR_CARDIO.has(entry.id)
  return eq === (equipment === 'dumbbell' ? 'dumbbell' : equipment === 'band' ? 'band' : '')
}

/** Si misura a tempo? (ogni riga ha `seconds`) */
export const isTimed = (m: Measure | undefined): boolean => m === 'duration' || m === 'durationWeight' || m === 'distanceDuration'

/**
 * Minuti stimati di un giorno: una serie di ripetizioni dura 40 secondi (un riscaldamento 30), una a tempo la sua durata;
 * dopo ogni serie il recupero (in un superset una volta per giro, il più lungo). Serve a tenere i programmi fra 40 e 75 minuti.
 */
export function estimateMinutes(day: ProgramDay, defaultRest = 90): number {
  const work = (r: ProgramRow) => (r.seconds ?? (r.type === 'warmup' ? 30 : r.distance ? 60 : 40))
  let sec = 0
  const done = new Set<number>()
  for (const it of day.items) {
    const rest = it.rest ?? defaultRest
    if (it.superset === undefined) {
      for (const r of it.rows) sec += work(r) + (r.type === 'warmup' ? Math.min(rest, 45) : rest)
      continue
    }
    if (done.has(it.superset)) continue
    done.add(it.superset)
    const group = day.items.filter((x) => x.superset === it.superset)
    const rounds = Math.max(...group.map((x) => x.rows.length))
    const longest = Math.max(...group.map((x) => x.rest ?? defaultRest))
    sec += group.reduce((a, x) => a + x.rows.reduce((b, r) => b + work(r), 0), 0) + rounds * longest
  }
  return Math.round(sec / 60)
}

/**
 * Un giorno del programma come righe di scheda (quelle che si salvano nel `template`): una riga per voce, con le serie previste
 * (id nuovi da `newId`, peso assente: lo sceglie chi lo salva) e `sets`, `repsMin`, `repsMax` calcolati da esse come per ogni scheda.
 * `exerciseOf` dà l'uuid dell'esercizio che chi salva ha già, o ha appena creato, per quell'id del catalogo; `lang` sceglie la
 * lingua della nota. Fixture condivisa con Swift: `fixtures/programs-save.json`.
 */
export function programDayItems(day: ProgramDay, exerciseOf: (catalog: string) => string, lang: 'it' | 'en' | 'es', newId: () => string): TemplateItem[] {
  return day.items.map((it) => {
    const rows = it.rows.map((r) => ({
      id: newId(), type: r.type, weight: null, repsMin: r.repsMin, repsMax: r.repsMax,
      ...(r.seconds !== undefined ? { seconds: r.seconds } : {}), ...(r.distance !== undefined ? { distance: r.distance } : {}),
    }))
    return {
      exercise: exerciseOf(it.catalog), ...summarizeRows(rows), rows,
      ...(it.rest !== undefined ? { rest: it.rest } : {}), ...(it.note ? { note: it.note[lang] ?? it.note.en } : {}), ...(it.superset !== undefined ? { superset: it.superset } : {}),
    }
  })
}
