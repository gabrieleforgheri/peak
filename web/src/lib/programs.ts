// I programmi pronti (common/programs.json): caricamento a parte, solo quando serve, come il catalogo; e i nomi per i filtri.
import type { Program, ProgramCategory, ProgramEquipment, ProgramGoal, ProgramItem, ProgramLevel } from '@common/programs.ts'
import { lang, t, tn } from './i18n.ts'

let loaded: Promise<Program[]> | null = null

/** I programmi, caricati la prima volta che si apre «Esplora» (un blocco a parte, in cache dal service worker). */
export const loadPrograms = (): Promise<Program[]> => (loaded ??= import('@common/programs.json').then((m) => m.default as Program[]))

/** Nome e descrizione nella lingua dell'app. */
export const programText = (p: Program) => (lang === 'en' ? p.en : p.it)
/** Il nome di un giorno del programma nella lingua dell'app. */
export const dayName = (d: { it: string; en: string }): string => (lang === 'en' ? d.en : d.it)

export const LEVEL_NAMES: Record<ProgramLevel, string> = {
	get beginner() { return t('Principiante') }, get intermediate() { return t('Intermedio') }, get advanced() { return t('Avanzato') },
}
export const GOAL_NAMES: Record<ProgramGoal, string> = {
	get strength() { return t('Forza') }, get muscle() { return t('Massa muscolare') }, get fitness() { return t('Fitness') },
}
export const PROGRAM_EQUIPMENT_NAMES: Record<ProgramEquipment, string> = {
	get gym() { return t('Palestra') }, get dumbbell() { return t('Solo manubri') }, get bodyweight() { return t('Corpo libero') }, get band() { return t('Elastici') },
}
export const CATEGORY_NAMES: Record<ProgramCategory, string> = {
	get home() { return t('A casa') }, get travel() { return t('In viaggio') }, get dumbbell() { return t('Solo manubri') }, get band() { return t('Elastici') },
	get bodyweight() { return t('Corpo libero') }, get cardio() { return t('Cardio') }, get gym() { return t('In palestra') },
}

const secondsText = (s: number): string => (s < 120 ? `${s} s` : `${Math.round(s / 60)} min`)

/** Le serie di una voce in una riga: «3 × 6-8», «3 × 45 s», «2 × 40 m». Il riscaldamento non conta (va a parte). */
export function setsText(it: ProgramItem): string {
	const work = it.rows.filter((r) => r.type !== 'warmup')
	const first = work[0]
	if (!first) return ''
	if (first.seconds) return `${work.length} × ${secondsText(first.seconds)}`
	if (first.distance) return `${work.length} × ${first.distance} m`
	const lo = Math.min(...work.map((r) => r.repsMin)), hi = Math.max(...work.map((r) => r.repsMax))
	return `${work.length} × ${lo === hi ? lo : `${lo}-${hi}`}`
}

/** «2 serie di riscaldamento», o niente. */
export const warmupText = (it: ProgramItem): string => {
	const n = it.rows.filter((r) => r.type === 'warmup').length
	return n ? tn(n, '1 serie di riscaldamento', '{0} serie di riscaldamento') : ''
}
