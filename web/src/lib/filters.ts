// I filtri della scelta degli esercizi (attrezzo e muscolo) e i nomi che si leggono nell'interfaccia.
import type { Equipment } from '@common/docs.ts'
import type { Muscle } from '@common/muscle-info.ts'
import { t } from './i18n.ts'
import type { Ex, Model } from './types.ts'

/** Il nome dell'attrezzo nella lingua dell'app (stessi valori del catalogo). */
export const EQUIPMENT_NAMES: Record<Equipment, string> = {
	get barbell() { return t('Bilanciere') }, get dumbbell() { return t('Manubri') }, get kettlebell() { return t('Kettlebell') },
	get machine() { return t('Macchina') }, get cable() { return t('Cavi') }, get smith() { return t('Multipower') },
	get plates() { return t('Dischi') }, get bodyweight() { return t('Corpo libero') }, get band() { return t('Elastici') },
	get cardio() { return t('Cardio') }, get other() { return t('Altro attrezzo') },
}

/** Attrezzo e muscolo scelti; '' = nessun filtro. */
export interface ExFilter { equipment: '' | Equipment; muscle: '' | Muscle }

export const noFilter = (): ExFilter => ({ equipment: '', muscle: '' })
export const isFiltering = (f: ExFilter): boolean => f.equipment !== '' || f.muscle !== ''

/** Un esercizio (o una voce del catalogo) passa i filtri? Il muscolo vale se è fra quelli che lavorano, principale o secondario. */
export const passes = (f: ExFilter, equipment: Equipment | undefined, muscles: readonly Muscle[]): boolean =>
	(!f.equipment || equipment === f.equipment) && (!f.muscle || muscles.includes(f.muscle))

/** Gli esercizi usati di recente: le ultime 80 serie, fino a `limit` esercizi diversi, non archiviati, che passano `keep`. */
export function recentExercises(m: Model, keep: (e: Ex) => boolean = () => true, limit = 6): Ex[] {
	const all = m.workouts.flatMap((w) => w.sets).sort((a, b) => b.createdAt - a.createdAt).slice(0, 80)
	const seen = new Set<string>(), out: Ex[] = []
	for (const s of all) {
		const e = s.exercise ? m.exById.get(s.exercise) : undefined
		if (!e || seen.has(e.uuid) || e.isArchived || !keep(e)) continue
		seen.add(e.uuid); out.push(e)
		if (out.length === limit) break
	}
	return out
}
