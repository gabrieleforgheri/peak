// Cosa si mostra di un allenamento concluso, per la pagina di dettaglio (4.4) e per le schede del riepilogo (7.2): esercizi con le loro
// serie, divisione dei muscoli in percentuale, serie migliore, e le schede da condividere come immagine (7.3).

import { setsByMuscle, type LiftObject } from '@common/stats.ts'
import { MUSCLE_INFO, type Muscle } from '@common/muscle-info.ts'
import type { ShareCard } from './share-image.ts'
import { setText } from './exstats.ts'
import { V, dateTime, duration, wkSeconds } from './fmt.ts'
import { lang, t, tn } from './i18n.ts'
import type { Ex, Model, SetItem, Wk } from './types.ts'

export interface ExerciseSets { ex: Ex | null; exercise: string | null; sets: SetItem[] }

/** Gli esercizi nell'ordine in cui si sono fatti (la prima serie di ciascuno), con le loro serie. Le serie di un esercizio tolto stanno insieme, senza `ex`. */
export function exerciseSets(wk: Wk, m: Model): ExerciseSets[] {
	const by = new Map<string | null, SetItem[]>()
	for (const s of [...wk.sets].sort((a, b) => a.order - b.order)) (by.get(s.exercise) ?? by.set(s.exercise, []).get(s.exercise)!).push(s)
	return [...by].map(([exercise, sets]) => ({ exercise, ex: (exercise && m.exById.get(exercise)) || null, sets }))
}

/** I muscoli lavorati in percentuale (principale una serie, secondari mezza; il riscaldamento no), dal più lavorato; la somma fa 100. */
export function musclePercent(wk: Wk, m: Model): { muscle: Muscle; name: string; pct: number }[] {
	const totals = setsByMuscle(wk.sets.map((s) => ({ muscles: (s.exercise ? m.exById.get(s.exercise)?.figure.muscles : null) ?? [], isWarmup: s.isWarmup })))
	const sum = Object.values(totals).reduce((a, b) => a + b, 0)
	if (sum <= 0) return []
	return Object.entries(totals).map(([k, v]) => ({ muscle: k as Muscle, name: MUSCLE_INFO[k as Muscle]?.[lang] ?? k, pct: Math.round((v / sum) * 100) }))
		.filter((x) => x.pct > 0).sort((a, b) => b.pct - a.pct)
}

/** La serie di lavoro più impegnativa di un esercizio, scritta come nel resto dell'app. */
export function bestSetText(ex: Ex, sets: SetItem[]): string {
	const work = sets.filter((s) => !s.isWarmup)
	const load = (s: SetItem) => s.weight * s.reps + (s.seconds ?? 0) + (s.distance ?? 0)
	const best = (work.length ? work : sets).reduce<SetItem | null>((b, s) => (!b || load(s) > load(b) ? s : b), null)
	return best ? setText(ex, best) : ''
}

export const workoutTitle = (wk: Wk): string => wk.name.trim() || dateTime(wk.dateMs)

/** La scheda con i numeri e l'elenco degli esercizi: quella del menu «Condividi» di un allenamento. */
export function workoutShareCard(wk: Wk, m: Model): ShareCard {
	const rows = exerciseSets(wk, m).filter((e) => e.ex)
	return {
		title: workoutTitle(wk), subtitle: dateTime(wk.dateMs),
		stats: [
			{ value: wk.endedMs ? duration(wkSeconds(wk)) : '-', label: t('Durata') }, { value: V(wk.volume), label: t('Volume') },
			{ value: String(wk.workingSets), label: t('Serie') }, { value: String(wk.prCount), label: t('Record') },
		],
		listTitle: t('Esercizi'),
		list: rows.map((e) => ({ label: `${e.ex!.name} × ${e.sets.filter((s) => !s.isWarmup).length}`, value: bestSetText(e.ex!, e.sets) })),
	}
}

/** Il paragone del peso sollevato (`liftComparison`): «12 lavatrici». */
export const LIFT_NAMES: Record<LiftObject, (n: number) => string> = {
	cat: (n) => tn(n, '1 gatto', '{0} gatti'), bicycle: (n) => tn(n, '1 bicicletta', '{0} biciclette'), washer: (n) => tn(n, '1 lavatrice', '{0} lavatrici'),
	motorbike: (n) => tn(n, '1 moto', '{0} moto'), piano: (n) => tn(n, '1 pianoforte', '{0} pianoforti'), car: (n) => tn(n, '1 utilitaria', '{0} utilitarie'),
	van: (n) => tn(n, '1 furgone', '{0} furgoni'), elephant: (n) => tn(n, '1 elefante', '{0} elefanti'), bus: (n) => tn(n, '1 autobus', '{0} autobus'),
	whale: (n) => tn(n, '1 balenottera azzurra', '{0} balenottere azzurre'),
}
