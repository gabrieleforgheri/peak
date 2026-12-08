// La tabella delle serie dell'allenamento in corso (HEVY.md 1.2-1.9): quali righe si vedono, cosa c'era la volta scorsa,
// cosa vale una spunta, chi viene dopo, quando parte il recupero. Funzioni pure: il web le usa da qui, l'iPhone le riscrive in
// Swift (Peak/Model/SessionTable.swift) dai vettori di `fixtures/session.json`. Gli id sono stringhe opache (uuid in pratica).

import { MAX_ROWS, newUuid, type PlanRow, type RowType, type SetType, type TemplateItem } from './docs.ts'
import { restAfter as warmupRest, type Measure } from './domain.ts'
import { expandItem } from './plan.ts'

/** Una serie fatta, quanto serve alla tabella. */
export interface TSet {
  uuid: string; weight: number; reps: number; isWarmup: boolean; order: number
  type?: SetType; seconds?: number; distance?: number; singleArm?: boolean
}

/**
 * Una riga della tabella. `plan`: una serie prevista (`item.rows`), spuntata se esiste la serie con il suo id.
 * `extra`: una serie fatta senza riga (client vecchio, Watch, allenamento di prima delle serie previste): conta come spuntata.
 * `virtual`: una serie che la riga senza `rows` prevede ancora (`sets`), mai scritta: diventa vera al primo tocco (`convertRows`).
 */
export interface TRow<S extends TSet = TSet> { id: string; kind: 'plan' | 'extra' | 'virtual'; row: PlanRow | null; set: S | null }

const byOrder = (a: TSet, b: TSet) => a.order - b.order || (a.uuid < b.uuid ? -1 : a.uuid > b.uuid ? 1 : 0)

/**
 * Le righe di un esercizio, nell'ordine in cui si vedono. Con `rows`: le serie previste, ognuna con la sua serie se fatta,
 * poi le serie senza riga per `order`. Senza `rows` (vecchio significato di `sets`): prima le serie fatte, poi tante righe
 * ancora da fare quante ne mancano per arrivare a `sets` (il riscaldamento non conta, come in `summarizeRows`).
 */
export function tableRows<S extends TSet>(item: TemplateItem, sets: S[]): TRow<S>[] {
  if (item.rows?.length) {
    const byId = new Map(sets.map((s) => [s.uuid, s]))
    const used = new Set(item.rows.map((r) => r.id))
    const out: TRow<S>[] = item.rows.map((row) => ({ id: row.id, kind: 'plan', row, set: byId.get(row.id) ?? null }))
    for (const s of [...sets].sort(byOrder)) if (!used.has(s.uuid)) out.push({ id: s.uuid, kind: 'extra', row: null, set: s })
    return out
  }
  const done = [...sets].sort(byOrder)
  const out: TRow<S>[] = done.map((s) => ({ id: s.uuid, kind: 'extra', row: null, set: s }))
  const missing = Math.max(0, item.sets - done.filter((s) => !s.isWarmup).length)
  for (let k = 0; k < missing; k++) {
    const id = `v${k}`
    out.push({ id, kind: 'virtual', set: null, row: { id, type: 'normal', weight: item.weight, repsMin: item.repsMin, repsMax: item.repsMax } })
  }
  return out
}

/** Il tipo che la riga mostra: quello della serie se è fatta, altrimenti quello della serie prevista. */
export const rowType = (r: TRow): RowType => (r.set ? (r.set.isWarmup ? 'warmup' : r.set.type ?? 'normal') : r.row?.type ?? 'normal')

/** Cosa si legge nella prima colonna: R riscaldamento, C cedimento, D drop set; le serie normali si contano 1, 2, 3… saltando le altre. */
export function rowLabels(types: RowType[]): string[] {
  let n = 0
  return types.map((t) => (t === 'warmup' ? 'R' : t === 'failure' ? 'C' : t === 'drop' ? 'D' : String(++n)))
}

/**
 * Il vecchio `sets` diventa vere serie previste, al primo tocco sulla tabella di quell'esercizio: una riga per ogni serie
 * già fatta (con l'id della serie, così resta spuntata e al suo posto) e poi quelle che mancavano, con gli id dati in ordine
 * (quelli che mancano si generano). Mai per un allenamento concluso, né solo per averlo aperto.
 */
export function convertRows(item: TemplateItem, sets: TSet[], ids: string[] = []): PlanRow[] {
  const rows: PlanRow[] = [...sets].sort(byOrder).map((s) => ({
    id: s.uuid, type: s.isWarmup ? 'warmup' : s.type ?? 'normal', weight: s.weight, repsMin: s.reps, repsMax: s.reps,
    ...(s.seconds !== undefined ? { seconds: s.seconds } : {}), ...(s.distance !== undefined ? { distance: s.distance } : {}),
  }))
  const missing = Math.max(0, item.sets - sets.filter((s) => !s.isWarmup).length)
  rows.push(...expandItem({ ...item, sets: missing }, ids))
  return rows.slice(0, MAX_ROWS)
}

// ---- la volta scorsa ---------------------------------------------------------------------------------------------

export interface PrevSet extends TSet { workout: string; exercise: string; createdAt: number }
export interface PrevWorkout { uuid: string; date: number; template: string; ended: boolean }

/**
 * L'allenamento di riferimento per «precedente»: l'ultimo concluso (non quello in corso) con serie di questo esercizio.
 * `from` 'template': l'ultimo fatto con la stessa scheda; se l'allenamento di oggi non ha scheda vale come 'any'.
 */
export function previousWorkout(
  exercise: string, current: { uuid: string; template: string }, workouts: PrevWorkout[], sets: PrevSet[], from: 'any' | 'template',
): string | null {
  const has = new Set(sets.filter((s) => s.exercise === exercise).map((s) => s.workout))
  let best: PrevWorkout | null = null
  for (const w of workouts) {
    if (!w.ended || w.uuid === current.uuid || !has.has(w.uuid)) continue
    if (from === 'template' && current.template && w.template !== current.template) continue
    if (!best || w.date > best.date || (w.date === best.date && w.uuid > best.uuid)) best = w
  }
  return best?.uuid ?? null
}

/** Le serie di quell'allenamento su questo esercizio, nell'ordine in cui le hai fatte. */
export const previousSets = (exercise: string, workout: string | null, sets: PrevSet[]): PrevSet[] =>
  workout === null ? [] : sets.filter((s) => s.exercise === exercise && s.workout === workout).sort((a, b) => byOrder(a, b) || a.createdAt - b.createdAt)

/**
 * Per ogni riga di oggi (`lines`: riscaldamento o no, un arto o due) la serie corrispondente della volta scorsa, per
 * posizione: l'n-esima riga di una specie con l'n-esima serie della stessa specie. Riscaldamento con riscaldamento, serie di
 * lavoro con serie di lavoro, una gamba con una gamba: non si mescolano. Senza corrispondente, null.
 */
export function previousRows(prev: PrevSet[], lines: { warmup: boolean; arm: boolean }[]): (PrevSet | null)[] {
  const seen = new Map<string, number>()
  return lines.map((l) => {
    const key = `${l.warmup}|${l.arm}`
    const n = seen.get(key) ?? 0
    seen.set(key, n + 1)
    return prev.filter((s) => s.isWarmup === l.warmup && (s.singleArm === true) === l.arm)[n] ?? null
  })
}

/**
 * Le righe di un esercizio aggiunto adesso: tante quante le serie della volta scorsa, con gli stessi pesi, ripetizioni e tipi
 * (`prev` è già la linea giusta, vedi `previousSets`); mai fatto, una riga vuota. Gli id si danno in ordine, gli altri si generano.
 */
export function prefillRows(prev: PrevSet[], ids: string[] = []): PlanRow[] {
  if (!prev.length) return [{ id: ids[0] ?? newUuid(), type: 'normal', weight: null, repsMin: 0, repsMax: 0 }]
  return prev.slice(0, MAX_ROWS).map((s, k) => ({
    id: ids[k] ?? newUuid(), type: s.isWarmup ? 'warmup' : s.type ?? 'normal', weight: s.weight, repsMin: s.reps, repsMax: s.reps,
    ...(s.seconds !== undefined ? { seconds: s.seconds } : {}), ...(s.distance !== undefined ? { distance: s.distance } : {}),
  }))
}

// ---- cosa vale una spunta ---------------------------------------------------------------------------------------------

export type Field = 'weight' | 'reps' | 'seconds' | 'distance'

/** Le colonne dei valori, da sinistra a destra, per tipo di misura (assente = peso x ripetizioni). */
export function columnsOf(measure: Measure | undefined): Field[] {
  switch (measure) {
    case undefined: case 'weighted': case 'assisted': return ['weight', 'reps']
    case 'reps': return ['reps']
    case 'duration': return ['seconds']
    case 'durationWeight': return ['weight', 'seconds']
    case 'distanceDuration': return ['distance', 'seconds']
    case 'weightDistance': return ['weight', 'distance']
  }
}

export interface TickRow { type: RowType; weight: number | null; repsMin: number; repsMax: number; seconds?: number; distance?: number }
export interface TickRef { weight: number; reps: number; seconds?: number; distance?: number }

/**
 * I valori che una riga mostra e, spuntata, scrive. Un campo vuoto prende il grigio: il consiglio di carico (`hint`, solo se la
 * riga viene da una scheda e non è di riscaldamento) o la serie della volta scorsa (`prev`); le ripetizioni di una riga sono un
 * valore solo se minimo e massimo coincidono (un intervallo è un obiettivo, non un valore). Il peso 0 scritto vale dove il peso è
 * un'aggiunta o un aiuto (qualsiasi misura diversa da peso x ripetizioni); altrove è vuoto. `weight` null = nessun valore.
 */
export function effectiveValues(
  measure: Measure | undefined, row: TickRow, prev: TickRef | null, hint: { weight: number | null; reps: number | null } | null,
): { weight: number | null; reps: number; seconds: number; distance: number } {
  const useHint = hint !== null && row.type !== 'warmup'
  const zeroOk = measure !== undefined
  const weight = row.weight !== null && (row.weight > 0 || (zeroOk && row.weight === 0)) ? row.weight
    : (useHint && hint.weight !== null && hint.weight > 0 ? hint.weight : prev && prev.weight > 0 ? prev.weight : null)
  const exact = row.repsMin === row.repsMax && row.repsMax > 0 ? row.repsMax : 0
  return {
    weight,
    reps: exact || (useHint && hint.reps !== null && hint.reps > 0 ? hint.reps : prev && prev.reps > 0 ? prev.reps : 0),
    seconds: row.seconds && row.seconds > 0 ? row.seconds : prev?.seconds && prev.seconds > 0 ? prev.seconds : 0,
    distance: row.distance && row.distance > 0 ? row.distance : prev?.distance && prev.distance > 0 ? prev.distance : 0,
  }
}

/**
 * I valori della serie che nasce da una spunta (vedi `effectiveValues`). Se manca ancora un campo obbligatorio si dice quale,
 * per metterci il cursore: non si salva mai uno 0 al suo posto. Dove il peso è un'aggiunta o un aiuto (weighted, assisted,
 * durationWeight, weightDistance) un peso vuoto vale 0; il tempo di distanceDuration è facoltativo.
 */
export function tickValues(
  measure: Measure | undefined, row: TickRow, prev: TickRef | null, hint: { weight: number | null; reps: number | null } | null,
): { weight: number; reps: number; seconds?: number; distance?: number } | { missing: Field } {
  const cols = columnsOf(measure)
  const v = effectiveValues(measure, row, prev, hint)
  if (cols.includes('weight') && v.weight === null && measure === undefined) return { missing: 'weight' }
  if (cols.includes('reps') && v.reps < 1) return { missing: 'reps' }
  if (cols.includes('seconds') && measure !== 'distanceDuration' && v.seconds < 1) return { missing: 'seconds' }
  if (cols.includes('distance') && v.distance <= 0) return { missing: 'distance' }
  return {
    weight: cols.includes('weight') ? v.weight ?? 0 : 0, reps: cols.includes('reps') ? v.reps : 0,
    ...(cols.includes('seconds') && v.seconds > 0 ? { seconds: v.seconds } : {}), ...(cols.includes('distance') ? { distance: v.distance } : {}),
  }
}

// ---- chi viene dopo e quando si riposa ----------------------------------------------------------------------------------

export interface OrderItem { exercise: string; superset?: number; rows: { id: string; done: boolean; type: RowType }[] }
export interface OrderEntry { exercise: string; rowId: string; done: boolean; type: RowType; superset?: number; group: number; round: number }

/**
 * Tutte le righe nell'ordine in cui si fanno. Gli esercizi di fila con lo stesso numero di superset sono un gruppo e si
 * fanno a giri: la prima riga di ciascuno, poi la seconda di ciascuno… (chi ha meno righe salta il giro). Gli altri, uno dopo l'altro.
 */
export function rowOrder(items: OrderItem[]): OrderEntry[] {
  const out: OrderEntry[] = []
  let i = 0, group = 0
  while (i < items.length) {
    let j = i + 1
    if (items[i]!.superset !== undefined) while (j < items.length && items[j]!.superset === items[i]!.superset) j++
    const members = items.slice(i, j)
    const rounds = Math.max(...members.map((m) => m.rows.length))
    for (let round = 0; round < rounds; round++) {
      for (const m of members) {
        const r = m.rows[round]
        if (r) out.push({ exercise: m.exercise, rowId: r.id, done: r.done, type: r.type, ...(m.superset !== undefined ? { superset: m.superset } : {}), group, round })
      }
    }
    group++
    i = j
  }
  return out
}

/** La prossima riga da fare dopo `after` (la riga appena spuntata): la prima non spuntata che segue, poi dall'inizio; senza `after`, la prima. */
export function nextRow(order: OrderEntry[], after?: string): OrderEntry | null {
  const start = after === undefined ? 0 : order.findIndex((e) => e.rowId === after) + 1
  return [...order.slice(start), ...order.slice(0, start)].find((e) => !e.done && e.rowId !== after) ?? null
}

/**
 * Dopo questa spunta parte il recupero? Non dentro un giro di superset (si passa all'esercizio dopo), e non prima di un drop
 * set dello stesso esercizio (si continua con meno peso). Alla fine del giro, e per le serie sole, sì.
 */
export function restStarts(order: OrderEntry[], rowId: string): boolean {
  const i = order.findIndex((e) => e.rowId === rowId)
  const e = order[i]
  if (!e) return false
  const next = order[i + 1]
  if (next && next.group === e.group && next.round === e.round) return false
  if (next && next.exercise === e.exercise && next.type === 'drop') return false
  return true
}

/**
 * Secondi di recupero dopo una serie. In ordine: il recupero scritto nella riga della scheda (0 = spento), il macchinario
 * con il timer spento, il suo recupero se c'è, quello generale. Poi la percentuale dopo il riscaldamento. 0 = nessun timer.
 */
export function restFor(
  r: { planRest?: number; restOff?: boolean; exerciseRest: number; general: number }, isWarmup: boolean, warmupPercent: number,
): number {
  const base = r.planRest !== undefined ? r.planRest : r.restOff ? 0 : r.exerciseRest > 0 ? r.exerciseRest : r.general
  return base > 0 ? warmupRest(base, isWarmup, warmupPercent) : 0
}
