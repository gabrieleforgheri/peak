// Misure e foto dei progressi: funzioni pure (HEVY 5.1-5.3). Fixture condivisa con Swift: fixtures/measurements.json.
// Le settimane partono da lunedì, nel fuso del runtime (come `weekStart` di stats.ts).

import { LENGTH_FIELDS, type LengthField, type MeasurementDoc } from './docs.ts'
import { weekStart } from './stats.ts'

export type LengthUnit = 'cm' | 'in'
const CM_PER_IN = 2.54
const round2 = (x: number): number => Math.round(x * 100) / 100

/** Una lunghezza in cm nell'unità mostrata, a un decimale (quello che si legge). */
export const lengthShown = (cm: number, unit: LengthUnit): number => Math.round((unit === 'in' ? cm / CM_PER_IN : cm) * 10) / 10
/** Quello che si digita nell'unità scelta, in cm per i dati (due decimali: tornando a «in» si rilegge lo stesso valore). */
export const lengthToCm = (value: number, unit: LengthUnit): number => round2(unit === 'in' ? value * CM_PER_IN : value)

/** I campi con un valore, in ordine fisso: massa grassa, massa magra, poi le lunghezze. */
export const VALUE_FIELDS = ['bodyFat', 'leanMass', ...LENGTH_FIELDS] as const
export type ValueField = (typeof VALUE_FIELDS)[number]

// ---- media settimanale del peso (5.2) -----------------------------------------------------------------------

export interface WeighIn { date: number; weight: number }
export interface WeekAverage { weekStart: number; average: number; count: number }

const byDate = <T extends { date: number }>(xs: readonly T[]): T[] => [...xs].sort((a, b) => a.date - b.date)

/** La media delle pesate di ogni settimana (lunedì-domenica), solo le settimane con almeno una pesata, dalla più vecchia; due decimali. */
export function weeklyAverages(entries: readonly WeighIn[]): WeekAverage[] {
  const weeks = new Map<number, { sum: number; count: number }>()
  for (const e of entries) {
    const ws = weekStart(e.date)
    const w = weeks.get(ws) ?? { sum: 0, count: 0 }
    w.sum += e.weight
    w.count++
    weeks.set(ws, w)
  }
  return [...weeks].map(([ws, w]) => ({ weekStart: ws, average: round2(w.sum / w.count), count: w.count })).sort((a, b) => a.weekStart - b.weekStart)
}

/** La linea della media: per ogni pesata (in ordine di data) la media della sua settimana. Sta sullo stesso asse delle pesate. */
export function weeklyTrend(entries: readonly WeighIn[]): number[] {
  const avg = new Map(weeklyAverages(entries).map((w) => [w.weekStart, w.average]))
  return byDate(entries).map((e) => avg.get(weekStart(e.date))!)
}

// ---- voci delle misure ----------------------------------------------------------------------------------------

export type MeasurementEntry = { date: number } & Partial<Record<ValueField, number>>

/** Per ogni campo l'ultimo valore inserito (la voce più recente che lo ha): i campi vuoti lo mostrano in grigio. */
export function lastValues(entries: readonly MeasurementEntry[]): Partial<Record<ValueField, number>> {
  const out: Partial<Record<ValueField, number>> = {}
  for (const e of byDate(entries).reverse()) for (const f of VALUE_FIELDS) if (out[f] === undefined && e[f] !== undefined) out[f] = e[f]
  return out
}

/** La serie di un campo, dalla più vecchia: solo le voci che lo hanno. */
export const seriesOf = (entries: readonly MeasurementEntry[], field: ValueField): { date: number; value: number }[] =>
  byDate(entries).flatMap((e) => (e[field] === undefined ? [] : [{ date: e.date, value: e[field]! }]))

/** Ha almeno un valore, una foto o una nota (la regola di `parseDoc`, per il pulsante «Salva»). */
export const hasContent = (d: Partial<MeasurementDoc>): boolean =>
  VALUE_FIELDS.some((f) => d[f] !== undefined) || !!d.photo || !!d.note?.trim()

// ---- foto che restano sul dispositivo (5.3) -------------------------------------------------------------------

/**
 * Il documento da mandare al server: senza `photo` se la foto non è sull'account (l'opzione è spenta o il caricamento non è
 * riuscito). `onAccount(sha)`: la foto è già sul server. La copia locale tiene il suo `photo`.
 */
export function forWire<T extends MeasurementDoc>(doc: T, onAccount: (sha: string) => boolean): T {
  if (!doc.photo || onAccount(doc.photo)) return doc
  const { photo: _photo, ...rest } = doc
  return rest as T
}

/**
 * Una voce arrivata dal server senza foto non cancella il legame locale: se in locale la voce ha una foto che non è
 * sull'account, la voce che arriva la tiene. `onAccount(sha)`: come sopra.
 */
export function keepLocalPhoto<T extends MeasurementDoc>(incoming: T, local: MeasurementDoc | null | undefined, onAccount: (sha: string) => boolean): T {
  if (incoming.photo || !local?.photo || onAccount(local.photo)) return incoming
  return { ...incoming, photo: local.photo }
}

export type { LengthField }
