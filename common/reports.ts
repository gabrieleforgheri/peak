// Report del mese e riepilogo dell'anno (7.4 e 7.5 di HEVY.md). Funzioni pure sui riassunti di `statistics.ts`: nessuna seconda definizione
// di volume, serie per muscolo, durata o esercizi principali, e i record vengono da `records.ts` (chi chiama passa quelli che l'app mostra).
//
// Mese e anno sono quelli del calendario locale (come in `statistics.ts`): un mese è 'AAAA-MM', un giorno 'AAAA-MM-GG' nel fuso del
// runtime. Tutte le funzioni prendono `now`; i giorni dopo oggi non contano mai. Vettori di prova condivisi con Swift: fixtures/reports.json
// (fuso Europe/Rome); la gemella Swift si scrive su quella stessa fixture.

import type { MuscleGroup } from './docs.ts'
import {
  addDays, compareRanges, dayKey, daysBetween, musclesIn, nextBucket, startOfWeek, topExercises, totalsIn,
  type PeriodComparison, type TopExercise, type WorkoutDigest,
} from './statistics.ts'

const pad = (n: number): string => String(n).padStart(2, '0')

// ---- mesi -----------------------------------------------------------------------------------------

const monthIndex = (month: string): number => Number(month.slice(0, 4)) * 12 + Number(month.slice(5, 7)) - 1

/** Il mese `n` mesi dopo (prima, se negativo): 'AAAA-MM'. */
export function addMonths(month: string, n: number): string {
  const i = monthIndex(month) + n
  return `${Math.floor(i / 12)}-${pad((i % 12) + 1)}`
}

export const monthOf = (day: string): string => day.slice(0, 7)

/** Dal primo all'ultimo giorno del mese, fermandosi a oggi: un mese in corso non conta i giorni che non sono ancora arrivati. */
function monthRange(month: string, today: string): [string, string] {
  const from = `${month}-01`
  const end = addDays(nextBucket(from, 'month'), -1)
  return [from, end < today ? end : today]
}

function yearRange(year: number, today: string): [string, string] {
  const end = `${year}-12-31`
  return [`${year}-01-01`, end < today ? end : today]
}

/** I mesi con almeno un allenamento sono scelti dal primo allenamento a oggi: il primo e l'ultimo mese che si possono aprire (null = nessun allenamento). */
export function reportMonths(ds: readonly WorkoutDigest[], now = Date.now()): { first: string; last: string } | null {
  const today = dayKey(now)
  let first: string | null = null
  for (const d of ds) if (d.day <= today && (first === null || d.day < first)) first = d.day
  return first === null ? null : { first: monthOf(first), last: monthOf(today) }
}

// ---- report del mese ------------------------------------------------------------------------------

/** Un record da mostrare: `date` in ms, come `AnyRecord`. Chi chiama passa manuali e automatici (`records.ts`). */
export interface ReportRecord { uuid: string; exercise: string; date: number; weight: number; reps: number; seconds?: number; distance?: number }

export interface MonthBar { month: string; workouts: number; seconds: number; volume: number; sets: number }

export interface MonthReport {
  month: string
  /** Il mese non è ancora finito (è quello di oggi). */
  partial: boolean
  /** Gli ultimi 12 mesi che finiscono con `month`, dal più vecchio, anche vuoti. */
  bars: MonthBar[]
  /** Allenamenti, durata, volume e serie di questo mese e del precedente, con la differenza; `groups` è il radar. */
  compare: PeriodComparison
  /** I giorni con almeno un allenamento, in ordine. */
  days: string[]
  /** I record del mese, dal più vecchio. */
  records: ReportRecord[]
  /** Serie per muscolo (`musclesIn`). */
  muscles: Record<string, number>
  /** I cinque esercizi più fatti. */
  exercises: TopExercise[]
}

const bar = (month: string, t: { workouts: number; seconds: number; volume: number; sets: number }): MonthBar => ({ month, workouts: t.workouts, seconds: t.seconds, volume: t.volume, sets: t.sets })

const recordsIn = (records: readonly ReportRecord[], [from, to]: [string, string]): ReportRecord[] =>
  records.filter((r) => { const k = dayKey(r.date); return k >= from && k <= to }).sort((a, b) => a.date - b.date || (a.uuid < b.uuid ? -1 : a.uuid > b.uuid ? 1 : 0))

export function monthReport(ds: readonly WorkoutDigest[], records: readonly ReportRecord[], month: string, now = Date.now()): MonthReport {
  const today = dayKey(now)
  const range = monthRange(month, today)
  const inMonth = ds.filter((d) => d.day >= range[0] && d.day <= range[1])
  return {
    month,
    partial: monthOf(today) === month,
    bars: Array.from({ length: 12 }, (_, i) => { const m = addMonths(month, i - 11); return bar(m, totalsIn(ds, monthRange(m, today))) }),
    compare: compareRanges(ds, range, monthRange(addMonths(month, -1), today)),
    days: [...new Set(inMonth.map((d) => d.day))].sort(),
    records: recordsIn(records, range),
    muscles: musclesIn(ds, range[0], range[1]),
    exercises: topExercises(inMonth, null, 5, now),
  }
}

// ---- riepilogo dell'anno --------------------------------------------------------------------------

/** Allenamenti che servono perché esista il riepilogo di un anno. */
export const YEAR_MIN_WORKOUTS = 12

/** L'anno in corso solo a dicembre; gli anni passati sempre; in tutti i casi con almeno `YEAR_MIN_WORKOUTS` allenamenti. */
export function yearReportAvailable(ds: readonly WorkoutDigest[], year: number, now = Date.now()): boolean {
  const today = dayKey(now)
  const current = Number(today.slice(0, 4))
  if (year > current || (year === current && today.slice(5, 7) !== '12')) return false
  return totalsIn(ds, yearRange(year, today)).workouts >= YEAR_MIN_WORKOUTS
}

/** Gli anni di cui si può aprire il riepilogo, dal più recente. */
export function yearReportYears(ds: readonly WorkoutDigest[], now = Date.now()): number[] {
  const years = new Set(ds.map((d) => Number(d.day.slice(0, 4))))
  return [...years].filter((y) => yearReportAvailable(ds, y, now)).sort((a, b) => b - a)
}

export interface WorkoutRef { id: string; day: string; date: number }

export interface YearReport {
  year: number
  first: WorkoutRef | null
  last: WorkoutRef | null
  totals: { workouts: number; seconds: number; volume: number; sets: number }
  trainedDays: number
  /** La serie più lunga di settimane (da lunedì) con almeno un allenamento dentro l'anno; `from` e `to` sono i lunedì della prima e dell'ultima. A parità, la prima. */
  streak: { weeks: number; from: string; to: string } | null
  /** I 12 mesi dell'anno, anche vuoti. */
  months: MonthBar[]
  /** Il mese con più allenamenti (a parità più volume, poi il primo); null senza allenamenti. */
  bestMonth: string | null
  /** Serie per gruppo (radar) e per muscolo. */
  groups: Record<MuscleGroup, number>
  muscles: Record<string, number>
  exercises: TopExercise[]
  /** I record dell'anno, dal più vecchio. */
  records: ReportRecord[]
}

/** I lunedì di `days` (giorni 'AAAA-MM-GG' con allenamento): la serie di settimane consecutive più lunga. */
export function longestWeekStreak(days: readonly string[]): { weeks: number; from: string; to: string } | null {
  const weeks = [...new Set(days.map((d) => startOfWeek(d)))].sort()
  let best: { weeks: number; from: string; to: string } | null = null
  let from = 0
  for (let i = 0; i < weeks.length; i++) {
    if (i > 0 && daysBetween(weeks[i - 1]!, weeks[i]!) !== 7) from = i
    const n = i - from + 1
    if (best === null || n > best.weeks) best = { weeks: n, from: weeks[from]!, to: weeks[i]! }
  }
  return best
}

export function yearReport(ds: readonly WorkoutDigest[], records: readonly ReportRecord[], year: number, now = Date.now()): YearReport {
  const today = dayKey(now)
  const range = yearRange(year, today)
  const inYear = ds.filter((d) => d.day >= range[0] && d.day <= range[1]).sort((a, b) => a.date - b.date || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0))
  const months = Array.from({ length: 12 }, (_, i) => { const m = `${year}-${pad(i + 1)}`; return bar(m, totalsIn(ds, monthRange(m, today))) })
  let best: MonthBar | null = null
  for (const m of months) if (m.workouts > 0 && (best === null || m.workouts > best.workouts || (m.workouts === best.workouts && m.volume > best.volume))) best = m
  const days = [...new Set(inYear.map((d) => d.day))].sort()
  const total = totalsIn(ds, range)
  const ref = (d: WorkoutDigest | undefined): WorkoutRef | null => (d ? { id: d.id, day: d.day, date: d.date } : null)
  return {
    year,
    first: ref(inYear[0]), last: ref(inYear.at(-1)),
    totals: { workouts: total.workouts, seconds: total.seconds, volume: total.volume, sets: total.sets },
    trainedDays: days.length,
    streak: longestWeekStreak(days),
    months,
    bestMonth: best?.month ?? null,
    groups: total.groups,
    muscles: musclesIn(ds, range[0], range[1]),
    exercises: topExercises(inYear, null, 5, now),
    records: recordsIn(records, range),
  }
}

// ---- l'avviso in «Allenamento» ----------------------------------------------------------------------

/** L'avviso del mese finito compare nei primi giorni del mese nuovo. */
export const MONTH_NOTICE_DAYS = 7

export interface ReportNotices {
  /** Il mese appena finito, 'AAAA-MM', se c'è da avvisare. */
  month: string | null
  /** L'anno in corso, se è dicembre e il riepilogo esiste. */
  year: number | null
}

/** La chiave con cui un avviso si segna come visto (su questo dispositivo, non si sincronizza). */
export const noticeKey = (kind: 'month' | 'year', value: string | number): string => `${kind}:${value}`

/**
 * Cosa avvisare oggi. Mese: nei primi 7 giorni del mese nuovo, se il mese finito ha almeno un allenamento. Anno: a dicembre, se il riepilogo
 * esiste. Un avviso già in `seen` (chiavi di `noticeKey`) non torna: si chiude con la X o aprendo il report.
 */
export function reportNotices(ds: readonly WorkoutDigest[], seen: Iterable<string> = [], now = Date.now()): ReportNotices {
  const today = dayKey(now)
  const done = new Set(seen)
  const last = addMonths(monthOf(today), -1)
  const month = Number(today.slice(8)) <= MONTH_NOTICE_DAYS && totalsIn(ds, monthRange(last, today)).workouts > 0 && !done.has(noticeKey('month', last)) ? last : null
  const year = Number(today.slice(0, 4))
  return { month, year: yearReportAvailable(ds, year, now) && !done.has(noticeKey('year', year)) ? year : null }
}
