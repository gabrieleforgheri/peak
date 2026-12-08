// L'allenatore automatico sul web (10.1, 10.4, 10.5): i nomi e le scorciatoie delle domande. Le regole stanno in common/coach.ts.
import { EQUIPMENT, type CoachCardio, type CoachSetting, type Equipment } from '@common/docs.ts'
import { RECOMMENDED_DAYS, RECOMMENDED_MINUTES, type CoachAnswers, type CoachFocusGroup, type CoachPlace } from '@common/coach.ts'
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
export type CoachDraft = Pick<CoachSetting, 'level' | 'goal' | 'equipment' | 'days' | 'minutes' | 'focus'> & { cardio: CoachCardio }

export const draftOf = (c: CoachSetting | null, weeklyGoal: number): CoachDraft =>
	// una scheda salvata prima del cardio: valeva la regola di prima (in fondo, solo per `fitness` da 45 minuti)
	c ? { level: c.level, goal: c.goal, equipment: [...c.equipment], days: c.days, minutes: c.minutes, focus: [...c.focus], cardio: c.cardio ?? (c.goal === 'fitness' && c.minutes >= 45 ? 'end' : 'none') }
		: { level: 'beginner', goal: 'muscle', equipment: [...PICKABLE], days: Math.min(7, Math.max(1, weeklyGoal || RECOMMENDED_DAYS)), minutes: RECOMMENDED_MINUTES, focus: [], cardio: 'none' }

/** Le risposte per `generateProgram` / `rotate`: gli esclusi sono quelli di «Non proporre più». */
export const answersOf = (d: CoachDraft, excluded: readonly string[], block = 0): CoachAnswers => ({
	level: d.level, goal: d.goal, equipment: d.equipment, days: d.days, minutes: d.minutes, focus: d.focus, excluded, block, cardio: d.cardio,
})

/** L'impostazione da salvare: attrezzi in ordine del catalogo, senza corpo libero. */
export const settingOf = (d: CoachDraft, deload: boolean): Omit<CoachSetting, 'program' | 'startedAt'> => ({
	...d, equipment: PICKABLE.filter((e) => d.equipment.includes(e)), focus: [...new Set<Muscle>(d.focus)].slice(0, 4), deload,
})

/** Gli id del catalogo degli esercizi che hai già (non archiviati): a parità, la scheda li preferisce. */
export const ownedCatalog = (m: Model): string[] => m.exercises.filter((e) => e.catalog && !e.isArchived).map((e) => e.catalog!)

/** I nomi delle scelte del questionario (come il Trainer di Hevy). `fitness` si presenta come «Perdere grasso». */
export const GOAL_QUESTION_NAMES: Record<ProgramGoal, string> = {
	get muscle() { return t('Aumentare la massa muscolare') }, get strength() { return t('Diventare più forte') }, get fitness() { return t('Perdere grasso') },
}
export const GOAL_QUESTION_HINTS: Record<ProgramGoal, string> = {
	get muscle() { return t('Più massa muscolare, ripetizioni medie e tante serie.') }, get strength() { return t('Pesi più alti, poche ripetizioni sui movimenti principali.') },
	get fitness() { return t('Ripetizioni alte, recuperi brevi e cardio alla fine.') },
}
export const CARDIO_NAMES: Record<CoachCardio, string> = {
	get none() { return t('No') }, get start() { return t('Sì, all\'inizio') }, get end() { return t('Sì, alla fine') },
}
export const PLACE_NAMES: Record<CoachPlace, { name: string; hint: string }> = {
	large: { get name() { return t('Palestra grande') }, get hint() { return t('Centro fitness completo.') } },
	commercial: { get name() { return t('Palestra commerciale') }, get hint() { return t('Palestra pubblica compatta, con macchine e attrezzi di base.') } },
	garage: { get name() { return t('Garage') }, get hint() { return t('Bilancieri, rack, manubri e panca.') } },
	home: { get name() { return t('A casa') }, get hint() { return t('Attrezzatura limitata: manubri, sbarra e panca.') } },
}
export const FOCUS_GROUP_NAMES: Record<CoachFocusGroup, string> = {
	get balanced() { return t('Programma equilibrato') }, get core() { return t('Core') }, get chest() { return t('Petto') }, get arms() { return t('Braccia') },
	get legs() { return t('Gambe') }, get shoulders() { return t('Spalle') }, get back() { return t('Schiena') },
}
/** 40 minuti, 1 h, 1 h 20 min. */
export const minutesText = (m: number): string => (m < 60 ? `${m} ${t('minuti')}` : m % 60 === 0 ? `${m / 60} h` : `${Math.floor(m / 60)} h ${m % 60} min`)
