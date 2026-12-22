// Colla fra il modello della pagina e common/exercise-stats.ts: le serie di una linea e come si scrivono i valori.

import { METRIC_KIND, type ExSet, type Metric, type PersonalRecord } from '@common/exercise-stats.ts'
import { clock } from '@common/format.ts'
import { W, V, setLine, unitOf } from './fmt.ts'
import { locale, t } from './i18n.ts'
import type { Unit } from '@common/domain.ts'
import type { Ex, Model, SetItem } from './types.ts'

/** Le serie di un esercizio per `common/exercise-stats.ts`: una linea sola (a due braccia, o a un braccio). */
export function exSets(ex: Ex, m: Model, arm = false): ExSet[] {
	const out: ExSet[] = []
	for (const s of ex.sets) {
		if (s.singleArm !== arm) continue
		const wk = m.wkById.get(s.workout)
		if (!wk) continue
		out.push({ uuid: s.uuid, workout: s.workout, workoutDate: wk.dateMs, createdAt: s.createdAt, order: s.order, isWarmup: s.isWarmup, noRecord: s.noRecord, weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance })
	}
	return out
}

export const METRIC_NAME: Record<Metric, string> = {
	get maxWeight() { return t('Peso massimo') }, get oneRm() { return t('1RM stimato') }, get bestSetVolume() { return t('Miglior serie') },
	get sessionVolume() { return t('Volume della sessione') }, get totalReps() { return t('Ripetizioni totali') }, get maxReps() { return t('Ripetizioni massime') },
	get minAssist() { return t('Aiuto minimo') }, get maxSeconds() { return t('Durata massima') }, get totalSeconds() { return t('Tempo totale') },
	get maxDistance() { return t('Distanza massima') }, get totalDistance() { return t('Distanza totale') }, get bestSpeed() { return t('Velocità migliore') },
}

const nf = (v: number, d = 1) => new Intl.NumberFormat(locale, { maximumFractionDigits: d }).format(v)
export const secondsText = (s: number): string => (s < 60 ? `${nf(s, 0)} s` : clock(s))
export const metersText = (m: number): string => (m >= 1000 ? `${nf(m / 1000, 2)} km` : `${nf(m, 0)} m`)

/** Il valore di una metrica come si legge: kg nell'unità scelta, volume, ripetizioni, tempo, distanza, km/h. */
export function metricText(metric: Metric, v: number, u?: Unit): string {
	switch (METRIC_KIND[metric]) {
		case 'weight': return W(v, true, u)
		case 'volume': return V(v)
		case 'reps': return nf(v, 0)
		case 'seconds': return secondsText(v)
		case 'meters': return metersText(v)
		case 'kmh': return `${nf(v)} km/h`
	}
}

/** Un massimale si scrive a mano solo dove conta il peso: `record` non ha secondi ne' metri. */
export const manualMax = (ex: Ex): boolean => ex.measure === undefined || ex.measure === 'weighted' || ex.measure === 'assisted'

/** Una serie (o un massimale) in una riga, secondo il tipo di misura dell'esercizio (a peso x ripetizioni: come sempre, con il segno dell'arto e il peso sopra la sbarra). */
export function setText(ex: Ex, s: Pick<SetItem, 'weight' | 'reps' | 'seconds' | 'distance' | 'singleArm'>): string {
	const u = unitOf(ex)
	const w = s.weight, reps = s.reps, sec = s.seconds ?? 0, dist = s.distance ?? 0
	switch (ex.measure) {
		case 'reps': return t('{0} rip', reps)
		case 'weighted': return `+${setLine(w, reps, s.singleArm, ex.muscleGroup, u)}`
		case 'assisted': return `−${setLine(w, reps, s.singleArm, ex.muscleGroup, u)}`
		case 'duration': return secondsText(sec)
		case 'durationWeight': return `${W(w, true, u)} · ${secondsText(sec)}`
		case 'distanceDuration': return sec > 0 ? `${metersText(dist)} · ${secondsText(sec)}` : metersText(dist)
		case 'weightDistance': return `${W(w, true, u)} · ${metersText(dist)}`
		default:
			// il peso sul bilanciere si legge senza la sbarra se il macchinario è impostato così
			if (ex.weightDisplay === 'relative' && !ex.perSide && (ex.barWeight ?? 0) > 0)
				return `${setLine(Math.max(0, w - ex.barWeight), reps, s.singleArm, ex.muscleGroup, u)} (${t('tot.')} ${W(w, true, u)})`
			return setLine(w, reps, s.singleArm, ex.muscleGroup, u)
	}
}

/** Un record personale come si legge: il massimale di sempre è la serie intera (peso x ripetizioni, durata…), gli altri il loro valore e sotto la serie da cui vengono. */
export function recordText(r: PersonalRecord, ex: Ex): { main: string; sub: string } {
	const perf = setText(ex, { weight: r.weight, reps: r.reps, seconds: r.seconds, distance: r.distance, singleArm: false } as SetItem)
	if (r.kind === 'best') return { main: perf, sub: '' }
	return { main: metricText(r.kind, r.value), sub: r.set ? perf : '' }
}
