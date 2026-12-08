// L'allenatore automatico sul web (10.1, 10.4, 10.5): i nomi e le scorciatoie delle domande. Le regole stanno in common/coach.ts.
import { EQUIPMENT, type CoachSetting, type Equipment } from '@common/docs.ts'
import type { CoachAnswers } from '@common/coach.ts'
import type { Muscle } from '@common/muscle-info.ts'
import type { ProgramGoal, ProgramLevel } from '@common/programs.ts'
import { t } from './i18n.ts'
import type { Model } from './types.ts'

/** Gli attrezzi fra cui scegliere: il corpo libero c'è sempre. */
export const PICKABLE: readonly Equipment[] = EQUIPMENT.filter((e) => e !== 'bodyweight')

/** Le scorciatoie: tutto, solo manubri, niente. */
export const EQUIPMENT_PRESETS: readonly { id: string; name: string; equipment: readonly Equipment[] }[] = [
	{ id: 'gym', get name() { return t('Palestra completa') }, equipment: PICKABLE },
	{ id: 'dumbbell', get name() { return t('Solo manubri') }, equipment: ['dumbbell'] },
	{ id: 'bodyweight', get name() { return t('Corpo libero') }, equipment: [] },
]

export const LEVEL_HINTS: Record<ProgramLevel, string> = {
	get beginner() { return t('Meno di un anno di allenamento, o riparti da zero.') },
	get intermediate() { return t('Da uno a tre anni di allenamento regolare.') },
	get advanced() { return t('Più di tre anni: servono più serie e giorni più specifici.') },
}
export const GOAL_HINTS: Record<ProgramGoal, string> = {
	get strength() { return t('Pesi più alti, poche ripetizioni sui movimenti principali.') },
	get muscle() { return t('Più massa muscolare, ripetizioni medie e tante serie.') },
	get fitness() { return t('Forma generale: un po\' di tutto, senza esagerare.') },
}

/** Le risposte nella forma dell'impostazione `coach`. */
export type CoachDraft = Pick<CoachSetting, 'level' | 'goal' | 'equipment' | 'days' | 'minutes' | 'focus'>

export const draftOf = (c: CoachSetting | null, weeklyGoal: number): CoachDraft =>
	c ? { level: c.level, goal: c.goal, equipment: [...c.equipment], days: c.days, minutes: c.minutes, focus: [...c.focus] }
		: { level: 'beginner', goal: 'muscle', equipment: [...PICKABLE], days: Math.min(7, Math.max(1, weeklyGoal || 3)), minutes: 60, focus: [] }

/** Le risposte per `generateProgram` / `rotate`: gli esclusi sono quelli di «Non proporre più». */
export const answersOf = (d: CoachDraft, excluded: readonly string[], block = 0): CoachAnswers => ({
	level: d.level, goal: d.goal, equipment: d.equipment, days: d.days, minutes: d.minutes, focus: d.focus, excluded, block,
})

/** L'impostazione da salvare: attrezzi in ordine del catalogo, senza corpo libero. */
export const settingOf = (d: CoachDraft, deload: boolean): Omit<CoachSetting, 'program' | 'startedAt'> => ({
	...d, equipment: PICKABLE.filter((e) => d.equipment.includes(e)), focus: [...new Set<Muscle>(d.focus)].slice(0, 4), deload,
})

/** Gli id del catalogo degli esercizi che hai già (non archiviati): a parità, la scheda li preferisce. */
export const ownedCatalog = (m: Model): string[] => m.exercises.filter((e) => e.catalog && !e.isArchived).map((e) => e.catalog!)
