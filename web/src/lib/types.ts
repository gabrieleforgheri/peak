import type { AnyRecord } from '@common/records.ts'
import type { Limbs } from '@common/domain.ts'
import type { CoachSetting, ExerciseDoc, GlyphName, MeasurementDoc, ProgramDoc, SetType, TemplateDoc, WorkoutDoc } from '@common/docs.ts'
import type { ACCENTS } from '@common/docs.ts'
import type { Muscle, View } from '@common/muscle-info.ts'

export interface SetItem {
	uuid: string; workout: string; exercise: string | null; weight: number; reps: number; rpe: number | null
	isWarmup: boolean; order: number; createdAt: number; noRecord: boolean; isPR: boolean; singleArm: boolean
	/** Dalla fase 0: assenti per una serie normale a peso x ripetizioni. */
	type?: SetType; seconds?: number; distance?: number
}
export interface Ex extends ExerciseDoc {
	uuid: string
	/** Come si fa, già risolto (salvato o di base): `ExerciseDoc.limbs` può mancare. */
	limbs: Limbs
	/** Gli altri nomi del catalogo (it, en, sinonimi) se è collegato, per la ricerca; `name` è già nella lingua dell'app. */
	aka: string[]
	/** null = macchinario personalizzato senza icona scelta. */
	glyphName: GlyphName | null
	/** Massimali manuali + automatici, dal più recente. */
	records: AnyRecord[]
	best: AnyRecord | null
	/** I massimali a un braccio, una linea a parte (solo dove `limbs` è 'either'): `records` e `best` sono solo a due braccia. */
	armRecords: AnyRecord[]
	armBest: AnyRecord | null
	/** Serie degli allenamenti esistenti, dalla più recente. */
	sets: SetItem[]
	/** La figura dei muscoli: della voce del catalogo se è collegato, altrimenti la sua. */
	figure: { muscles: Muscle[]; view: '' | View }
}
export interface Wk extends WorkoutDoc {
	uuid: string
	dateMs: number
	endedMs: number | null
	isActive: boolean
	sets: SetItem[]
	volume: number
	workingSets: number
	prCount: number
}
export interface Tpl extends TemplateDoc { uuid: string }
export interface Prg extends ProgramDoc { uuid: string }
export interface Bw { uuid: string; dateMs: number; weight: number; fromHealth: boolean }
/** Una voce delle misure (lunghezze in cm nei dati), dalla piu' vecchia. */
export interface Meas extends MeasurementDoc { uuid: string; dateMs: number }
export interface Settings {
	unit: 'kg' | 'lb'; accent: (typeof ACCENTS)[number]
	restTimerEnabled: boolean; restSeconds: number; warmupRestPercent: number; progressionEnabled: boolean; repRangeMin: number; repRangeMax: number
	plateCalculatorEnabled: boolean; availablePlates: number[]; tutorialDone: boolean; tourSeen: number; machineTipsSeen: boolean; weeklyGoal: number; language: '' | 'it' | 'en' | 'es'; activeProgram: string; weekStart: 'mon' | 'sun' | 'sat'
	/** Solo per il livello di forza: private, mai agli amici. '' e 0 = non detti. */
	sex: '' | 'm' | 'f'; birthYear: number
	/** Primo avvio (fase 11): altezza in cm (0 = non detta), «come ci hai conosciuto» ('' = non risposto), lettera di benvenuto chiusa. Privati. */
	height: number; heardFrom: string; welcomeLetterClosed: boolean
	photosOnAccount: boolean; lengthUnit: 'cm' | 'in'
	rpeEnabled: boolean; previousFrom: 'any' | 'template'; supersetScroll: boolean
	warmupSteps: { percent: number; reps: number }[]
	bars: { id: string; name: string; weight: number }[]
	/** Chi vede gli allenamenti nuovi: '' = non l'hai ancora deciso (si chiede una volta; fino ad allora come 'me'). */
	defaultVisibility: '' | 'me' | 'friends'
	/** Amici silenziati (fase 9): username, niente avvisi da loro. */
	mutedFriends: string[]
	keepAwake: boolean; warmupInStats: boolean; timerVolume: number; checkVolume: number; recordVolume: number
	/** L'allenatore automatico (fase 10): null = mai usato; `excludedExercises` = «non proporre più», id del catalogo. */
	coach: CoachSetting | null; excludedExercises: string[]
}
export interface Model {
	exercises: Ex[]
	exById: Map<string, Ex>
	workouts: Wk[]
	wkById: Map<string, Wk>
	templates: Tpl[]
	tplById: Map<string, Tpl>
	programs: Prg[]
	bodyweights: Bw[]
	measurements: Meas[]
	settings: Settings
	hasData: boolean
}
