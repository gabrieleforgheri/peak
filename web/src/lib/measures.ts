// I modi di misurare una serie (`Measure` di common/domain.ts, più il valore di base «peso e ripetizioni», che nei documenti è assente).
import { MEASURES, type Measure } from '@common/domain.ts'
import { t } from './i18n.ts'

/** Il valore di base: peso e ripetizioni. Non si scrive mai nel documento. */
export const BASE_MEASURE = 'weightReps'
export type MeasureChoice = typeof BASE_MEASURE | Measure

/** Nell'ordine in cui si propongono: prima il più comune. */
export const MEASURE_CHOICES: readonly MeasureChoice[] = [BASE_MEASURE, ...MEASURES]

/** Nome e una riga di esempio di ogni tipo di misura. */
export const MEASURE_INFO: Record<MeasureChoice, { name: string; example: string }> = {
	get weightReps() { return { name: t('Peso e ripetizioni'), example: t('Panca piana: 80 kg × 8') } },
	get reps() { return { name: t('Solo ripetizioni'), example: t('Piegamenti: 20 ripetizioni') } },
	get weighted() { return { name: t('Zavorrata'), example: t('Trazioni con 10 kg di zavorra × 6') } },
	get assisted() { return { name: t('Assistita'), example: t('Trazioni con 20 kg di aiuto × 8') } },
	get duration() { return { name: t('Durata'), example: t('Plank: 60 secondi') } },
	get durationWeight() { return { name: t('Peso e durata'), example: t('Squat isometrico con 20 kg: 45 secondi') } },
	get distanceDuration() { return { name: t('Distanza e durata'), example: t('Corsa: 5 km in 28 minuti') } },
	get weightDistance() { return { name: t('Peso e distanza'), example: t('Passeggiata del contadino: 40 kg per 30 m') } },
}
