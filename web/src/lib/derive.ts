// Valori derivati per le schermate, nell'unità scelta (kg o lb): riscaldamento, prossimo carico, delta.
// Il calcolo sta in common/domain.ts; qui si portano i kg sulla griglia dell'unità e si ripassa ai kg alla fine.

import { displayStep, type Unit, hasOneRm, nextLoad, progressionFor, toDisplay, warmupPlanFor, round2, type Suggestion, type WarmupStep } from '@common/domain.ts'
import type { Ex, Model, Prg, Tpl } from './types.ts'

/** L'unità con cui si legge un macchinario: la sua o quella generale. */
export const exUnit = (ex: { unit?: Unit }, m: Model): Unit => ex.unit ?? m.settings.unit

/** Il passo del macchinario nell'unità del macchinario. */
export const stepOf = (ex: { incrementStep: number; unit?: Unit }, m: Model): number => displayStep(ex.incrementStep, exUnit(ex, m))

/** Riscaldamento sul massimale della linea della serie: a una gamba quello a una gamba. Segue i passi delle impostazioni; vuoto per i tipi di misura senza riscaldamento. */
export function warmupFor(ex: Ex, m: Model, arm = false): WarmupStep[] {
	const best = arm ? ex.armBest : ex.best
	return warmupPlanFor(ex.measure, best ? round2(toDisplay(best.weight, exUnit(ex, m))) : null, stepOf(ex, m), m.settings.warmupSteps)
}

/** Doppia progressione sull'ultima sessione conclusa; pesi nell'unità scelta. `range`: quello della riga della scheda, al posto di quello delle impostazioni. */
export function suggestionFor(ex: Ex, m: Model, range?: [number, number]): Suggestion | null {
	// la doppia progressione è fatta di peso e ripetizioni: gli altri tipi di misura non ne hanno
	if (!m.settings.progressionEnabled || !hasOneRm(ex.measure)) return null
	const unit = exUnit(ex, m)
	range ??= [m.settings.repRangeMin, Math.max(m.settings.repRangeMin, m.settings.repRangeMax)]
	// dove si fa in tutti e due i modi, si propone per la linea dell'ultima serie (a due o a uno), non un miscuglio
	const lastWork = ex.sets.find((s) => !s.isWarmup)
	const sets = ex.sets.filter((s) => ex.limbs !== 'either' || !lastWork || s.singleArm === lastWork.singleArm).map((s) => {
		const wk = m.wkById.get(s.workout)!
		return { weight: round2(toDisplay(s.weight, unit)), reps: s.reps, isWarmup: s.isWarmup, workout: s.workout, workoutDate: wk.dateMs, workoutEnded: !wk.isActive }
	})
	return progressionFor(sets, stepOf(ex, m), range)
}
export { nextLoad }

/** Il miglior carico registrato prima di una certa data (per i badge di variazione). */
export const bestWeightBefore = (ex: Ex, ms: number): number | null => {
	let best: number | null = null
	for (const r of ex.records) if (r.date < ms && (best === null || r.weight > best)) best = r.weight
	return best
}

/** +% rispetto al miglior carico precedente alla data del massimale attuale, solo se è salito. */
export function deltaOf(ex: Ex): number | null {
	if (!ex.best) return null
	const prev = bestWeightBefore(ex, ex.best.date)
	return prev && ex.best.weight > prev ? ((ex.best.weight - prev) / prev) * 100 : null
}

/** La scheda in uso: quella scelta, altrimenti la prima. */
export const activeProgram = (m: Model): Prg | null => m.programs.find((p) => p.uuid === m.settings.activeProgram) ?? m.programs[0] ?? null

/** I giorni di una scheda, nell'ordine in cui li hai messi. */
export const daysOf = (m: Model, prog: Prg | null): Tpl[] => (prog ? m.templates.filter((t) => t.program === prog.uuid) : m.templates.filter((t) => !t.program))

/** Il giorno di oggi nella scheda in uso: solo con i giorni fissi e se oggi ne cade uno (altrimenti è riposo). */
export function todayDay(m: Model, now = new Date()): Tpl | null {
	const prog = activeProgram(m)
	if (!prog?.useDays) return null
	const today = (now.getDay() + 6) % 7
	return daysOf(m, prog).find((d) => d.weekday === today) ?? null
}
