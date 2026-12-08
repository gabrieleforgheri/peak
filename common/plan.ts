// La lista degli esercizi di un allenamento (il "piano") e il suo rapporto con la scheda di partenza.
// Funzioni pure: le usa il web; l'iPhone fa gli stessi conti in Swift (Peak/Model/WorkoutTemplate.swift).

import { newUuid, type PlanRow, type TemplateItem } from './docs.ts'

export interface PlanSet { exercise: string | null; weight: number; reps: number; isWarmup: boolean }

/** La nota di oggi vale solo per l'allenamento in corso: non entra in una scheda né in un allenamento nuovo. */
export const withoutToday = (item: TemplateItem): TemplateItem => {
  if (item.today === undefined) return item
  const { today: _today, ...rest } = item
  return rest
}

export const blankItem = (exercise: string): TemplateItem => ({ exercise, sets: 0, repsMin: 0, repsMax: 0, weight: null })

/** Cosa si è fatto su un esercizio: serie di lavoro, ripetizioni min–max, peso più alto (kg). */
export function itemFromSets(exercise: string, sets: PlanSet[]): TemplateItem {
  const work = sets.filter((s) => s.exercise === exercise && !s.isWarmup && s.reps > 0)
  if (!work.length) return blankItem(exercise)
  const reps = work.map((s) => s.reps)
  return {
    exercise, sets: Math.min(20, work.length), repsMin: Math.min(100, Math.min(...reps)), repsMax: Math.min(100, Math.max(...reps)),
    weight: Math.min(2000, Math.max(...work.map((s) => s.weight))),
  }
}

/**
 * La lista di oggi, in ordine: le righe del piano il cui esercizio esiste ancora, poi gli esercizi con serie che nel
 * piano non ci sono. `view`: le righe fuori piano sono vuote. `targets`: prendono ciò che si è fatto (per aggiornare la
 * scheda senza toccare gli obiettivi scritti). `done`: ogni riga con serie prende ciò che si è fatto (salva come scheda).
 */
export function sessionItems(plan: TemplateItem[], sets: PlanSet[], exists: (id: string) => boolean, mode: 'view' | 'targets' | 'done' = 'view'): TemplateItem[] {
  const out: TemplateItem[] = []
  const seen = new Set<string>()
  for (const p of plan) {
    if (seen.has(p.exercise) || !exists(p.exercise)) continue
    seen.add(p.exercise)
    out.push(mode === 'done' ? withoutToday(withDone(p, sets)) : mode === 'targets' ? withoutToday(p) : p)
  }
  for (const s of sets) {
    if (!s.exercise || seen.has(s.exercise) || !exists(s.exercise)) continue
    seen.add(s.exercise)
    out.push(mode === 'view' ? blankItem(s.exercise) : itemFromSets(s.exercise, sets))
  }
  return out
}

const withDone = (p: TemplateItem, sets: PlanSet[]): TemplateItem => {
  const done = itemFromSets(p.exercise, sets)
  return done.sets ? withTargets(p, done) : p
}

type Targets = Pick<TemplateItem, 'sets' | 'repsMin' | 'repsMax' | 'weight'>

/**
 * L'obiettivo di una riga cambiato dall'editor di oggi (serie, ripetizioni, peso): le righe `rows` sarebbero vecchie e
 * cadono, mentre recupero, nota e superset restano. Se l'obiettivo è lo stesso la riga non si tocca.
 */
export function withTargets(item: TemplateItem, t: Targets): TemplateItem {
  const same = item.sets === t.sets && item.repsMin === t.repsMin && item.repsMax === t.repsMax && item.weight === t.weight
  if (same) return item
  const { rows: _stale, ...rest } = item
  return { ...rest, sets: t.sets, repsMin: t.repsMin, repsMax: t.repsMax, weight: t.weight }
}

/**
 * I campi di una volta ricavati dalle serie previste, per i client vecchi e il Watch: `sets` = serie non di riscaldamento
 * (al massimo 20), `repsMin` = la più piccola `repsMin` diversa da 0 e `repsMax` = la più grande `repsMax` (al massimo 100,
 * 0 se non ce n'è), `weight` = il peso più alto fra le righe non di riscaldamento, altrimenti null.
 */
export function summarizeRows(rows: PlanRow[]): Targets {
  const work = rows.filter((r) => r.type !== 'warmup')
  const mins = work.map((r) => r.repsMin).filter((n) => n > 0)
  const weights = work.flatMap((r) => (r.weight === null ? [] : [r.weight]))
  return {
    sets: Math.min(20, work.length),
    repsMin: mins.length ? Math.min(100, ...mins) : 0,
    repsMax: Math.min(100, Math.max(0, ...work.map((r) => r.repsMax))),
    weight: weights.length ? Math.min(2000, Math.max(...weights)) : null,
  }
}

/** Una riga senza `rows` letta come `sets` serie uguali. `ids`: gli id da dare, in ordine; quelli che mancano si generano. */
export function expandItem(item: TemplateItem, ids: string[] = []): PlanRow[] {
  return Array.from({ length: item.sets }, (_, k) => ({
    id: ids[k] ?? newUuid(), type: 'normal' as const, weight: item.weight, repsMin: item.repsMin, repsMax: item.repsMax,
  }))
}

/** Copia di un piano (da scheda ad allenamento): tutto uguale, ma le serie previste hanno id nuovi, presi da `newId` in ordine, e la nota di oggi non passa. */
export function withNewRowIds(items: TemplateItem[], newId: () => string = newUuid): TemplateItem[] {
  return items.map(withoutToday).map((i) => (i.rows ? { ...i, rows: i.rows.map((r) => ({ ...r, id: newId() })) } : i))
}

export const addItem = (list: TemplateItem[], exercise: string): TemplateItem[] =>
  list.some((i) => i.exercise === exercise) ? list : [...list, blankItem(exercise)]

export const removeItem = (list: TemplateItem[], exercise: string): TemplateItem[] => list.filter((i) => i.exercise !== exercise)

/** Al posto di `from` mette `to`: stesse serie e ripetizioni, il peso torna "ultimo usato" (era per l'altro macchinario), anche nelle serie previste. */
export const replaceItem = (list: TemplateItem[], from: string, to: string): TemplateItem[] =>
  list.some((i) => i.exercise === to) ? list
    : list.map((i) => (i.exercise === from ? { ...i, exercise: to, weight: null, ...(i.rows ? { rows: i.rows.map((r) => ({ ...r, weight: null })) } : {}) } : i))

export function moveItem(list: TemplateItem[], exercise: string, dir: -1 | 1): TemplateItem[] {
  const i = list.findIndex((x) => x.exercise === exercise)
  const j = i + dir
  if (i < 0 || j < 0 || j >= list.length) return list
  const out = [...list]
  ;[out[i], out[j]] = [out[j]!, out[i]!]
  return out
}

/** La lista di oggi è diversa da quella della scheda (esercizi o ordine)? Gli obiettivi non contano: in sessione non si cambiano. */
export function differsFromTemplate(today: TemplateItem[], template: TemplateItem[], exists: (id: string) => boolean): boolean {
  const a = today.map((i) => i.exercise)
  const b = template.filter((i) => exists(i.exercise)).map((i) => i.exercise)
  return a.length !== b.length || a.some((id, k) => id !== b[k])
}

// ---- superset: le righe di fila con lo stesso numero (1..20) ------------------------------------------------------------

/** Un gruppo che resta con una riga sola non è più un superset: gli si toglie il numero. */
function dropLoneSupersets(list: TemplateItem[]): TemplateItem[] {
  const count = new Map<number, number>()
  for (const i of list) if (i.superset !== undefined) count.set(i.superset, (count.get(i.superset) ?? 0) + 1)
  return list.map((i) => {
    if (i.superset === undefined || (count.get(i.superset) ?? 0) > 1) return i
    const { superset: _s, ...rest } = i
    return rest
  })
}

/**
 * Mette `exercises` (due o più) nello stesso superset. Il numero è quello del primo di loro che già ne ha uno, altrimenti il
 * più piccolo libero; entrano nel gruppo anche gli altri che avevano quel numero. Il gruppo si ricompone di fila, al posto del
 * primo dei suoi membri; i gruppi che perdono righe e restano con una sola perdono il numero. Meno di due esercizi in lista: niente.
 */
export function joinSuperset(list: TemplateItem[], exercises: string[]): TemplateItem[] {
  const chosen = list.filter((i) => exercises.includes(i.exercise))
  if (chosen.length < 2) return list
  const used = new Set(list.flatMap((i) => (i.superset === undefined ? [] : [i.superset])))
  let n = chosen.find((i) => i.superset !== undefined)?.superset
  if (n === undefined) for (let k = 1; k <= 20 && n === undefined; k++) if (!used.has(k)) n = k
  if (n === undefined) return list
  const group = list.filter((i) => i.superset === n || exercises.includes(i.exercise)).map((i) => ({ ...i, superset: n }))
  const first = list.findIndex((i) => i.superset === n || exercises.includes(i.exercise))
  const rest = list.filter((i) => !(i.superset === n || exercises.includes(i.exercise)))
  return dropLoneSupersets([...rest.slice(0, first), ...group, ...rest.slice(first)])
}

/** Toglie l'esercizio dal suo superset: va subito dopo gli altri del gruppo, senza numero; se ne resta uno solo perde il numero anche lui. */
export function leaveSuperset(list: TemplateItem[], exercise: string): TemplateItem[] {
  const i = list.findIndex((x) => x.exercise === exercise)
  const n = list[i]?.superset
  if (n === undefined) return list
  const { superset: _s, ...me } = list[i]!
  const rest = list.filter((_, k) => k !== i)
  let last = -1
  rest.forEach((x, k) => { if (x.superset === n) last = k })
  const at = last < 0 ? i : last + 1
  return dropLoneSupersets([...rest.slice(0, at), me, ...rest.slice(at)])
}
