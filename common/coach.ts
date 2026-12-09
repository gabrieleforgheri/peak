// L'allenatore automatico (HEVY.md fase 10): regole scritte, niente intelligenza artificiale e niente caso. Stesso ingresso, stessa
// uscita; dove serve varietà, viene dal numero del blocco (6 settimane). Funzioni pure: le pagine web e le schermate iPhone
// (Peak/Model/Coach.swift) leggono gli stessi vettori di prova in fixtures/coach.json.
//
// Cosa c'è qui:
//   generateProgram  10.1  la scheda dalle risposte (livello, obiettivo, attrezzi, giorni, minuti, muscoli da curare)
//   loadStatus       10.2  l'etichetta «Peso aumentato» / «In apprendimento» (il carico resta `nextLoad`)
//   alternatives     10.3  fino a quattro sostituti
//   coachReport      10.4  il report del programma
//   deloadWeek, deloadPlan, rotate, coachBlock   10.5  scarico ogni 6 settimane e rotazione a blocchi
//
// Regole di costruzione (tutte qui, nessuna copiata da altre app):
//  - lo schema dei giorni dipende da giorni e livello (full body, upper/lower, push/pull/legs);
//  - ogni giorno ha una lista di «posti» in ordine di importanza (prima i composti); ogni posto cerca nel catalogo un esercizio
//    del muscolo giusto, di una delle famiglie di movimento ammesse, con gli attrezzi che hai, non escluso, non già nel giorno
//    (stessa famiglia = quasi identico); a parità vince ciò che hai già;
//  - le serie settimanali per muscolo (stessa definizione delle statistiche: `setsByMuscle`) restano sotto un obiettivo per livello
//    dentro la fascia consigliata `RECOMMENDED_WEEKLY_SETS`, e comunque mai sopra il massimo; i muscoli da curare ne hanno di più;
//  - il giorno sta nei minuti dati (`estimateMinutes`): prima si tolgono serie, poi il riscaldamento, poi gli esercizi in fondo.

import { EQUIPMENT, parseIso, type CoachCardio, type CoachSetting, type Equipment, type PlanRow, type TemplateItem } from './docs.ts'
import type { CatalogEntry } from './catalog.ts'
import { nextLoad, round2 } from './domain.ts'
import { MUSCLES, type Muscle } from './muscle-info.ts'
import { SUGGESTED_MACHINES } from './onboarding.ts'
import {
  estimateMinutes, isTimed, OUTDOOR_CARDIO, type ProgramDay, type ProgramGoal, type ProgramItem, type ProgramLevel, type ProgramRow,
} from './programs.ts'
import { setsByMuscle, weeklyGoal } from './stats.ts'
import {
  addDays, dayKey, daysBetween, exerciseProgress, musclesIn, RECOMMENDED_WEEKLY_SETS, weeklyActivity, type ExerciseProgress, type WorkoutDigest,
} from './statistics.ts'

// ---- le risposte ------------------------------------------------------------------------------------------------

export interface CoachAnswers {
  level: ProgramLevel
  goal: ProgramGoal
  /** Gli attrezzi che hai; il corpo libero c'è sempre. */
  equipment: readonly Equipment[]
  /** 1...7 */
  days: number
  /** Minuti per allenamento, 20...120. */
  minutes: number
  /** Muscoli da curare di più (al massimo 4). */
  focus: readonly Muscle[]
  /** Id del catalogo da non proporre mai («non proporre più»). */
  excluded?: readonly string[]
  /** Il blocco di 6 settimane (0 = il primo): cambia gli accessori, mai gli esercizi principali. */
  block?: number
  /** Il cardio in ogni giorno: nessuno, all'inizio o alla fine. Senza risposta vale la regola di prima (in fondo, solo per `fitness` da 45 minuti). */
  cardio?: CoachCardio
}

export const MIN_DAYS = 1, MAX_DAYS = 7, MIN_MINUTES = 20, MAX_MINUTES = 120, MAX_FOCUS = 4
/** Quante settimane dura un blocco: ogni sesta è di scarico (se acceso) e dopo l'ultima si cambiano gli accessori. */
export const BLOCK_WEEKS = 6
/** Le serie settimanali per muscolo che non si superano mai: il massimo della fascia consigliata. */
export const MAX_WEEKLY_SETS = RECOMMENDED_WEEKLY_SETS[1]

// ---- le scelte delle domande (come il Trainer di Hevy): uguali su iPhone e web, provate dalla fixture ----------------------------

export type CoachPlace = 'large' | 'commercial' | 'garage' | 'home'
/** Dove ti alleni: ogni posto è un profilo di attrezzi (poi si può ritoccare); il corpo libero c'è sempre. */
export const COACH_PLACES: readonly { id: CoachPlace; equipment: readonly Equipment[] }[] = [
  { id: 'large', equipment: EQUIPMENT.filter((e) => e !== 'bodyweight') },
  { id: 'commercial', equipment: ['barbell', 'dumbbell', 'machine', 'cable', 'smith', 'cardio'] },
  { id: 'garage', equipment: ['barbell', 'dumbbell', 'kettlebell', 'plates', 'band'] },
  { id: 'home', equipment: ['dumbbell', 'kettlebell', 'band'] },
]
/** Il profilo che combacia con questi attrezzi (a parte l'ordine), o null se sono stati ritoccati. */
export const placeOf = (equipment: readonly Equipment[]): CoachPlace | null =>
  COACH_PLACES.find((p) => p.equipment.length === equipment.length && p.equipment.every((e) => equipment.includes(e)))?.id ?? null

export type CoachFocusGroup = 'balanced' | 'core' | 'chest' | 'arms' | 'legs' | 'shoulders' | 'back'
/** Il gruppo da curare di più (uno solo): i muscoli che diventano `focus`, al massimo `MAX_FOCUS`. Equilibrato = nessuno. */
export const COACH_FOCUS_GROUPS: readonly { id: CoachFocusGroup; muscles: readonly Muscle[] }[] = [
  { id: 'balanced', muscles: [] },
  { id: 'core', muscles: ['abs', 'obliques'] },
  { id: 'chest', muscles: ['chest'] },
  { id: 'arms', muscles: ['biceps', 'triceps', 'forearm'] },
  { id: 'legs', muscles: ['quadriceps', 'hamstring', 'gluteal', 'calves'] },
  { id: 'shoulders', muscles: ['deltoids', 'trapezius'] },
  { id: 'back', muscles: ['upperBack', 'lowerBack', 'trapezius'] },
]
/** Il gruppo che combacia con questi muscoli, o null se vengono da un'altra scelta (una scheda salvata prima). */
export const focusGroupOf = (focus: readonly Muscle[]): CoachFocusGroup | null =>
  COACH_FOCUS_GROUPS.find((g) => g.muscles.length === focus.length && g.muscles.every((m) => focus.includes(m)))?.id ?? null

/** I giorni a settimana fra cui scegliere (il 7 resta valido nelle schede già salvate), la durata in minuti, e quelle consigliate. */
export const COACH_DAY_OPTIONS = [1, 2, 3, 4, 5, 6] as const
export const COACH_MINUTE_OPTIONS = [40, 60, 80] as const
export const RECOMMENDED_DAYS = 3, RECOMMENDED_MINUTES = 60

/** Le serie settimanali a cui punta la scheda per ogni muscolo, per livello (dentro la fascia consigliata, 10-20). I muscoli da curare: +4, al massimo 20. */
export const TARGET_SETS: Record<ProgramLevel, number> = { beginner: 10, intermediate: 12, advanced: 14 }
export const FOCUS_BONUS = 4

// ---- famiglie di movimento ---------------------------------------------------------------------------------------

/**
 * La famiglia di movimento di una voce del catalogo, dall'id. Due voci della stessa famiglia sono «quasi identiche»: non stanno nello
 * stesso giorno e si sostituiscono a vicenda. Le regole sono in ordine: vale la prima che combacia. Senza regola, la famiglia è l'id stesso.
 */
const MOVEMENTS: readonly (readonly [RegExp, string])[] = [
  [/^(rowing-machine|ski-erg|treadmill|exercise-bike|spin-bike|elliptical|stair-climber|assault-bike|jump-rope|outdoor-run|walk|cycling)$/, 'cardio'],
  [/^upright-row/, 'upright-row'],
  [/^(rear-delt|reverse-pec-deck|reverse-fly|face-pull|band-face-pull|band-pull-apart|y-raise)/, 'rear-delt'],
  [/^external-rotation/, 'external-rotation'],
  [/lateral-raise/, 'lateral-raise'],
  [/front-raise/, 'front-raise'],
  [/^(overhead-press|shoulder-press|arnold-press|push-press|dumbbell-push-press|landmine-press|landmine-shoulder|handstand|pike-push|bradford|cuban|cable-shoulder-press|band-shoulder-press)/, 'overhead-press'],
  [/^(close-grip-bench|bench-press-close|jm-press|tate-press|floor-press|diamond)/, 'close-press'],
  [/^(triceps-pushdown|band-triceps-pushdown)/, 'pushdown'],
  [/overhead-triceps|french-press/, 'triceps-overhead'],
  [/skull-crusher/, 'skull-crusher'],
  [/glute-kickback/, 'glute-kickback'],
  [/kickback/, 'kickback'],
  [/^triceps-(machine|extension-machine)/, 'triceps-machine'],
  [/^triceps-dip|^dip-|^parallel-bar-dip/, 'dip'],
  [/^incline-(bench-press|chest|dumbbell-fly)/, 'incline-press'],
  [/fly|^pec-deck/, 'fly'],
  [/pullover/, 'pullover'],
  [/(bench-press|chest-press|squeeze-press|neutral-grip-dumbbell-press|push-up)/, 'chest-press'],
  [/(lat-pulldown|pull-up|chin-up|straight-arm-pulldown|band-lat-pulldown)/, 'pulldown'],
  [/(^|-)row(-|$)/, 'row'],
  [/shrug/, 'shrug'],
  [/(deadlift|good-morning|rack-pull|romanian|stiff-leg)/, 'hinge'],
  [/(back-extension|reverse-hyper|back-raise|bird-dog)/, 'back-extension'],
  [/(leg-curl|nordic|glute-ham)/, 'leg-curl'],
  [/(hip-thrust|glute-bridge|glute-machine)/, 'hip-thrust'],
  [/(abductor|hip-abduction|lateral-walk)/, 'abduction'],
  [/(adductor|hip-adduction|lateral-lunge)/, 'adduction'],
  [/calf-raise|calf-machine|donkey|^standing-calf|^seated-calf/, 'calf'],
  [/leg-extension|sissy/, 'leg-extension'],
  [/(leg-press|belt-squat)/, 'leg-press'],
  [/(lunge|split-squat|step-up)/, 'lunge'],
  [/squat/, 'squat'],
  [/^(wrist-curl|reverse-wrist|forearm-curl|wrist-roller)/, 'wrist'],
  [/reverse-curl/, 'reverse-curl'],
  [/(hammer-curl|cross-body)/, 'hammer-curl'],
  [/curl/, 'curl'],
  [/(crunch|sit-up|ab-wheel|v-up|ab-coaster)/, 'crunch'],
  [/(leg-raise|knee-raise|toes-to-bar|dragon|l-sit)/, 'leg-raise'],
  [/(plank|hollow|dead-bug|mountain)/, 'plank'],
  [/(woodchop|pallof|rotary|twist|landmine-rotation)/, 'rotation'],
  [/side-bend|side-plank|suitcase/, 'side-bend'],
]

export function movementOf(id: string): string {
  return MOVEMENTS.find(([re]) => re.test(id))?.[1] ?? id
}

/** Le famiglie dei movimenti composti (più articolazioni): per il resto sono isolamenti. */
const COMPOUND_FAMILIES = new Set(['chest-press', 'incline-press', 'dip', 'overhead-press', 'close-press', 'pulldown', 'row', 'hinge', 'leg-press', 'lunge', 'squat', 'hip-thrust'])
export const isCompoundMovement = (id: string): boolean => COMPOUND_FAMILIES.has(movementOf(id))

// ---- attrezzi e misure --------------------------------------------------------------------------------------------

/** Una voce è alla portata di chi ha questi attrezzi? Il corpo libero sì sempre; il cardio da palestra solo con `cardio`, quello all'aperto sempre. */
export function equipmentAllows(equipment: readonly Equipment[], entry: Pick<CatalogEntry, 'id' | 'equipment'>): boolean {
  const eq = entry.equipment ?? 'other'
  if (eq === 'bodyweight') return true
  if (eq === 'cardio') return equipment.includes('cardio') || OUTDOOR_CARDIO.has(entry.id)
  return equipment.includes(eq)
}

/** Voci che stanno in una scheda di forza: a ripetizioni (con o senza peso), non cardio. */
const repBased = (e: CatalogEntry): boolean =>
  e.equipment !== 'cardio' && (e.measure === undefined || e.measure === 'weighted' || e.measure === 'assisted' || e.measure === 'reps')

/** L'ordine degli attrezzi: quale preferire fra voci equivalenti. I principianti (tranne la forza) prima macchine e cavi, come nel primo avvio. */
function tierOrder(goal: ProgramGoal, level: ProgramLevel, compound: boolean, lower: boolean): readonly Equipment[] {
  const rest: Equipment[] = ['kettlebell', 'band', 'plates', 'other', 'cardio']
  if (!compound) {
    // gli isolamenti della parte alta: prima i cavi (tensione costante); quelli delle gambe: prima le macchine
    return goal === 'fitness' || lower ? ['machine', 'cable', 'dumbbell', 'band', 'bodyweight', 'barbell', 'smith', ...rest]
      : ['cable', 'machine', 'dumbbell', 'barbell', 'smith', 'band', 'bodyweight', ...rest]
  }
  if (goal === 'strength') return ['barbell', 'smith', 'dumbbell', 'machine', 'cable', 'bodyweight', ...rest]
  if (level === 'beginner' || goal === 'fitness') return ['machine', 'dumbbell', 'smith', 'cable', 'barbell', 'bodyweight', ...rest]
  return ['barbell', 'dumbbell', 'machine', 'smith', 'cable', 'bodyweight', ...rest]
}

/** Varianti meno comuni: si scelgono solo quando non c'è di meglio nella stessa famiglia. */
const NICHE = /landmine|behind-neck|zercher|safety-bar|squat-pause|squat-box|squat-overhead|single|one-arm|reverse-grip|converging|cuban|bradford|handstand|deficit|squeeze|dragon|21s|spider|bayesian|drag-curl|zottman|jm-press|tate|pendlay|yates|meadows|hack-squat-reverse|hack-squat-barbell|leverage|pendulum|plate-loaded|-high|-low|wide|rack-pull|good-morning|decline|donkey|sissy|toes-to-bar|l-sit|push-press|seated-barbell|upright|neutral-grip|trap-bar|-weighted|concentration|incline-dumbbell-fly|belt-squat|assisted/
const LOWER_BODY = new Set<string>(['quadriceps', 'hamstring', 'gluteal', 'calves', 'adductors', 'tibialis'])

const SUGGESTED = new Set(Object.values(SUGGESTED_MACHINES).flat())

// ---- i giorni: schemi e posti -------------------------------------------------------------------------------------------

export type DayKind = 'full-a' | 'full-b' | 'full-c' | 'push' | 'pull' | 'legs' | 'upper' | 'lower'
export type SplitId = 'full-body' | 'upper-lower' | 'push-pull-legs' | 'mixed'
type Role = 'main' | 'compound' | 'iso'
interface Slot { muscle: Muscle; families: readonly string[]; role: Role }
const slot = (muscle: Muscle, families: readonly string[], role: Role): Slot => ({ muscle, families, role })

/** I giorni della settimana, dai giorni e dal livello. */
export function splitFor(days: number, level: ProgramLevel): DayKind[] {
  switch (Math.min(MAX_DAYS, Math.max(MIN_DAYS, Math.round(days)))) {
    case 1: return ['full-a']
    case 2: return ['full-a', 'full-b']
    case 3: return level === 'beginner' ? ['full-a', 'full-b', 'full-c'] : ['push', 'pull', 'legs']
    case 4: return ['upper', 'lower', 'upper', 'lower']
    case 5: return level === 'beginner' ? ['upper', 'lower', 'upper', 'lower', 'full-c'] : ['push', 'pull', 'legs', 'upper', 'lower']
    case 6: return ['push', 'pull', 'legs', 'push', 'pull', 'legs']
    default: return ['push', 'pull', 'legs', 'push', 'pull', 'legs', 'full-c']
  }
}

export function splitId(kinds: readonly DayKind[]): SplitId {
  const full = kinds.every((k) => k.startsWith('full')), ul = kinds.every((k) => k === 'upper' || k === 'lower')
  const ppl = kinds.every((k) => k === 'push' || k === 'pull' || k === 'legs')
  return full ? 'full-body' : ul ? 'upper-lower' : ppl ? 'push-pull-legs' : 'mixed'
}

const SLOTS: Record<DayKind, readonly Slot[]> = {
  push: [
    slot('chest', ['chest-press'], 'main'), slot('deltoids', ['overhead-press'], 'compound'), slot('chest', ['incline-press'], 'compound'),
    slot('deltoids', ['lateral-raise'], 'iso'), slot('triceps', ['pushdown', 'triceps-overhead', 'triceps-machine'], 'iso'),
    slot('chest', ['fly'], 'iso'), slot('triceps', ['triceps-overhead', 'skull-crusher', 'kickback'], 'iso'),
  ],
  pull: [
    slot('upperBack', ['pulldown'], 'main'), slot('upperBack', ['row'], 'compound'), slot('deltoids', ['rear-delt'], 'iso'),
    slot('biceps', ['curl'], 'iso'), slot('upperBack', ['pullover', 'row'], 'compound'), slot('biceps', ['hammer-curl', 'curl'], 'iso'),
    slot('trapezius', ['shrug'], 'iso'), slot('abs', ['leg-raise', 'crunch'], 'iso'),
  ],
  legs: [
    slot('quadriceps', ['squat'], 'main'), slot('hamstring', ['hinge'], 'compound'), slot('quadriceps', ['leg-press', 'lunge'], 'compound'),
    slot('hamstring', ['leg-curl'], 'iso'), slot('gluteal', ['hip-thrust'], 'compound'), slot('quadriceps', ['leg-extension'], 'iso'),
    slot('calves', ['calf'], 'iso'), slot('abs', ['crunch', 'leg-raise'], 'iso'),
  ],
  upper: [
    slot('chest', ['chest-press'], 'main'), slot('upperBack', ['row', 'pulldown'], 'compound'), slot('deltoids', ['overhead-press'], 'compound'),
    slot('upperBack', ['pulldown', 'row'], 'compound'), slot('biceps', ['curl'], 'iso'), slot('triceps', ['pushdown', 'triceps-overhead'], 'iso'),
    slot('deltoids', ['lateral-raise'], 'iso'), slot('chest', ['incline-press', 'fly'], 'compound'), slot('deltoids', ['rear-delt'], 'iso'),
    slot('biceps', ['hammer-curl', 'curl'], 'iso'), slot('triceps', ['triceps-overhead', 'skull-crusher', 'pushdown'], 'iso'),
  ],
  lower: [
    slot('quadriceps', ['squat'], 'main'), slot('hamstring', ['hinge'], 'compound'), slot('quadriceps', ['leg-press', 'lunge'], 'compound'),
    slot('hamstring', ['leg-curl'], 'iso'), slot('gluteal', ['hip-thrust'], 'compound'), slot('calves', ['calf'], 'iso'),
    slot('quadriceps', ['leg-extension'], 'iso'), slot('abs', ['crunch', 'leg-raise'], 'iso'),
  ],
  'full-a': [
    slot('quadriceps', ['squat', 'leg-press'], 'main'), slot('chest', ['chest-press'], 'compound'), slot('upperBack', ['row'], 'compound'),
    slot('hamstring', ['leg-curl', 'hinge'], 'iso'), slot('deltoids', ['lateral-raise'], 'iso'), slot('biceps', ['curl'], 'iso'),
    slot('triceps', ['pushdown', 'triceps-overhead'], 'iso'), slot('abs', ['crunch', 'leg-raise'], 'iso'),
  ],
  'full-b': [
    slot('hamstring', ['hinge'], 'main'), slot('deltoids', ['overhead-press'], 'compound'), slot('upperBack', ['pulldown'], 'compound'),
    slot('quadriceps', ['leg-press', 'lunge'], 'compound'), slot('chest', ['incline-press', 'chest-press'], 'compound'),
    slot('triceps', ['triceps-overhead', 'pushdown'], 'iso'), slot('biceps', ['hammer-curl', 'curl'], 'iso'), slot('calves', ['calf'], 'iso'),
  ],
  'full-c': [
    slot('gluteal', ['hip-thrust'], 'main'), slot('chest', ['chest-press', 'incline-press'], 'compound'), slot('upperBack', ['row', 'pulldown'], 'compound'),
    slot('quadriceps', ['squat', 'lunge', 'leg-press'], 'compound'), slot('deltoids', ['rear-delt', 'lateral-raise'], 'iso'),
    slot('biceps', ['curl'], 'iso'), slot('triceps', ['pushdown'], 'iso'), slot('abs', ['leg-raise', 'crunch'], 'iso'),
  ],
}

/** Per i muscoli da curare: le famiglie dell'esercizio in più (isolamento, o il composto se il muscolo non ha altro). */
const FOCUS_FAMILIES: Record<Muscle, readonly string[]> = {
  chest: ['fly', 'incline-press'], deltoids: ['lateral-raise', 'rear-delt'], upperBack: ['pulldown', 'row', 'pullover'], trapezius: ['shrug'],
  lowerBack: ['back-extension'], abs: ['crunch', 'leg-raise', 'plank'], obliques: ['rotation', 'side-bend'], biceps: ['curl', 'hammer-curl'],
  triceps: ['pushdown', 'triceps-overhead', 'skull-crusher', 'kickback'], forearm: ['wrist', 'reverse-curl'],
  quadriceps: ['leg-extension', 'lunge', 'leg-press'], adductors: ['adduction'], tibialis: [], gluteal: ['hip-thrust', 'abduction', 'glute-kickback'],
  hamstring: ['leg-curl', 'hinge'], calves: ['calf'],
}

const DAY_NAME: Record<DayKind, { it: string; en: string; es: string; icon: NonNullable<ProgramDay['icon']> }> = {
  push: { it: 'Push', en: 'Push', es: 'Push', icon: 'muscle:petto' },
  pull: { it: 'Pull', en: 'Pull', es: 'Pull', icon: 'muscle:schiena' },
  legs: { it: 'Gambe', en: 'Legs', es: 'Piernas', icon: 'muscle:gambe' },
  upper: { it: 'Parte alta', en: 'Upper', es: 'Tren superior', icon: 'muscle:petto' },
  lower: { it: 'Parte bassa', en: 'Lower', es: 'Tren inferior', icon: 'muscle:gambe' },
  'full-a': { it: 'Full Body A', en: 'Full Body A', es: 'Full Body A', icon: 'muscle:gambe' },
  'full-b': { it: 'Full Body B', en: 'Full Body B', es: 'Full Body B', icon: 'muscle:schiena' },
  'full-c': { it: 'Full Body C', en: 'Full Body C', es: 'Full Body C', icon: 'muscle:petto' },
}
const SPLIT_NAME: Record<SplitId, { it: string; en: string; es: string }> = {
  'full-body': { it: 'Full Body', en: 'Full Body', es: 'Full Body' },
  'upper-lower': { it: 'Upper / Lower', en: 'Upper / Lower', es: 'Superior / Inferior' },
  'push-pull-legs': { it: 'Push / Pull / Legs', en: 'Push / Pull / Legs', es: 'Push / Pull / Piernas' },
  mixed: { it: 'Misto', en: 'Mixed', es: 'Mixto' },
}

// ---- cosa si prescrive --------------------------------------------------------------------------------------------------

const REPS: Record<ProgramGoal, Record<Role, [number, number]>> = {
  strength: { main: [4, 6], compound: [6, 8], iso: [8, 12] },
  muscle: { main: [6, 10], compound: [8, 12], iso: [10, 15] },
  fitness: { main: [8, 12], compound: [10, 15], iso: [12, 15] },
}
const REST: Record<ProgramGoal, Record<Role, number>> = {
  strength: { main: 180, compound: 120, iso: 90 },
  muscle: { main: 150, compound: 90, iso: 60 },
  fitness: { main: 90, compound: 75, iso: 45 },
}
const SETS: Record<ProgramLevel, Record<Role, number>> = {
  beginner: { main: 3, compound: 3, iso: 2 },
  intermediate: { main: 4, compound: 3, iso: 3 },
  advanced: { main: 4, compound: 4, iso: 3 },
}
const MAX_ITEM_SETS = 5
/** Quanti riscaldamenti per il primo e il secondo esercizio con peso del giorno. */
function warmups(goal: ProgramGoal, level: ProgramLevel, nth: number): number {
  if (goal === 'strength') return nth === 0 ? 2 : nth === 1 ? 1 : 0
  if (goal === 'muscle') return nth === 0 ? (level === 'advanced' ? 2 : 1) : 0
  return 0
}

/** Ripetizioni di un esercizio: la fascia dell'obiettivo; i principianti partono 2 ripetizioni più in alto sui principali di forza e massa; corpo libero ed elastici da 10 a 15 almeno. */
function repRange(goal: ProgramGoal, level: ProgramLevel, role: Role, e: CatalogEntry): [number, number] {
  let [a, b] = REPS[goal][role]
  if (role === 'main' && level === 'beginner' && goal !== 'fitness') { a += 2; b += 2 }
  if (e.equipment === 'bodyweight' || e.equipment === 'band') { a = Math.max(a, 10); b = Math.max(b, 15) }
  return [a, b]
}

/**
 * Con poco tempo si allarga la scheda invece di allungarla: fino a 30 minuti niente riscaldamento, al massimo 3 serie e recuperi di 75 secondi;
 * sotto i 45 recuperi di 105 secondi. Così in 20 minuti entrano tre o quattro esercizi e non solo il primo.
 */
const restCap = (minutes: number): number => (minutes <= 30 ? 75 : minutes < 45 ? 105 : Infinity)

function makeItem(
  e: CatalogEntry, role: Role, sets: number, warm: number, goal: ProgramGoal, level: ProgramLevel, minutes: number,
): ProgramItem {
  const [repsMin, repsMax] = repRange(goal, level, role, e)
  const rows: ProgramRow[] = []
  for (let i = 0; i < warm; i++) rows.push({ type: 'warmup', repsMin: 8, repsMax: 8 })
  for (let i = 0; i < sets; i++) rows.push({ type: 'normal', repsMin, repsMax })
  return { catalog: e.id, rows, rest: Math.min(REST[goal][role], restCap(minutes)) }
}

/** Le serie di lavoro di un esercizio che contano per i muscoli: come le statistiche (principale 1, secondari mezza). */
const muscleSets = (e: Pick<CatalogEntry, 'muscles'>, sets: number): Record<string, number> => {
  const one = setsByMuscle([{ muscles: e.muscles, isWarmup: false }])
  return Object.fromEntries(Object.entries(one).map(([m, n]) => [m, n * sets]))
}

const CARDIO_ORDER = ['rowing-machine', 'exercise-bike', 'elliptical', 'treadmill', 'stair-climber', 'assault-bike', 'spin-bike', 'ski-erg', 'jump-rope', 'walk', 'outdoor-run', 'cycling']

// ---- 10.1 la scheda ------------------------------------------------------------------------------------------------------

export interface GeneratedProgram {
  split: SplitId
  /** Il tipo di ogni giorno, nello stesso ordine di `days`. */
  kinds: DayKind[]
  it: { name: string; description: string }
  en: { name: string; description: string }
  es: { name: string; description: string }
  level: ProgramLevel
  goal: ProgramGoal
  daysPerWeek: number
  /** Giorni nella forma dei programmi pronti (`programs.json`): righe senza id e senza peso, da salvare come una scheda qualsiasi. */
  days: ProgramDay[]
  /** Minuti stimati di ogni giorno (`estimateMinutes`). */
  minutes: number[]
  /** Serie a settimana per muscolo (`setsByMuscle`, riscaldamento escluso). */
  weeklySets: Record<string, number>
}

const clampInt = (n: number, min: number, max: number): number => Math.min(max, Math.max(min, Math.round(Number.isFinite(n) ? n : min)))

export function generateProgram(answers: CoachAnswers, catalog: readonly CatalogEntry[], owned: readonly string[] = []): GeneratedProgram {
  const { level, goal } = answers
  const days = clampInt(answers.days, MIN_DAYS, MAX_DAYS), minutes = clampInt(answers.minutes, MIN_MINUTES, MAX_MINUTES)
  const block = Math.max(0, Math.floor(answers.block ?? 0))
  const focus = [...new Set(answers.focus)].slice(0, MAX_FOCUS)
  const excluded = new Set(answers.excluded ?? []), have = new Set(owned)
  const order = new Map(catalog.map((e, i) => [e.id, i]))
  const pool = catalog.filter((e) => !e.niche && repBased(e) && equipmentAllows(answers.equipment, e) && !excluded.has(e.id))
  const kinds = splitFor(days, level)

  // i posti di ogni giorno, con i muscoli da curare in alto e un esercizio in più per loro
  const everywhere = focus.filter((m) => !kinds.some((k) => SLOTS[k].some((s) => s.muscle === m)))
  const slots = kinds.map((kind, d) => {
    const list = [...SLOTS[kind]]
    for (const m of focus) {
      let first = list.findIndex((s) => s.muscle === m)
      if (first < 0 && !(everywhere.includes(m) && (d === 0 || d === Math.floor(kinds.length / 2)))) continue
      if (first > 1) { list.splice(1, 0, list.splice(first, 1)[0]!); first = 1 }
      const families = FOCUS_FAMILIES[m]
      if (!families.length) continue
      list.splice(Math.min(Math.max(first, 1) + 1, list.length), 0, slot(m, families, COMPOUND_FAMILIES.has(families[0]!) ? 'compound' : 'iso'))
    }
    return list
  })

  // quanto per giorno: l'obiettivo settimanale del muscolo diviso fra i giorni che lo allenano
  const target = (m: Muscle): number => Math.min(MAX_WEEKLY_SETS, TARGET_SETS[level] + (focus.includes(m) ? FOCUS_BONUS : 0))
  const allowance = (m: Muscle): number | null => {
    const n = slots.filter((list) => list.some((s) => s.muscle === m)).length
    return n ? Math.ceil(target(m) / n) : null
  }

  const week: Record<string, number> = {}
  const usedWeek = new Set<string>()
  const out: ProgramDay[] = []
  const outKinds: DayKind[] = []
  const wantCardio: CoachCardio = answers.cardio ?? (goal === 'fitness' && minutes >= 45 ? 'end' : 'none')
  const finisherSeconds = wantCardio === 'none' ? 0 : minutes >= 60 ? 600 : minutes >= 45 ? 480 : 300
  const cardio = finisherSeconds
    ? CARDIO_ORDER.flatMap((id) => catalog.filter((e) => e.id === id && e.equipment === 'cardio' && isTimed(e.measure) && equipmentAllows(answers.equipment, e) && !excluded.has(id)))
    : []

  kinds.forEach((kind, d) => {
    const items: ProgramItem[] = []
    const inDay = new Set<string>(), families = new Set<string>()
    const day: Record<string, number> = {}, direct: Record<string, number> = {} // `direct`: solo le serie in cui il muscolo è il principale
    let loaded = 0
    let fin: ProgramItem | null = null
    if (cardio.length) {
      // il suo tempo conta subito; se serve all'inizio, passa davanti alla fine
      fin = { catalog: cardio[(d + block) % cardio.length]!.id, rows: [{ type: 'normal', repsMin: 0, repsMax: 0, seconds: finisherSeconds }], rest: 0 }
    }
    const fits = (list: ProgramItem[]) => estimateMinutes({ it: '', en: '', items: fin ? [...list, fin] : list }) <= minutes

    slots[d]!.forEach((s, si) => {
      if (items.length >= 9) return
      let cands = pool.filter((e) => e.muscles[0] === s.muscle && s.families.includes(movementOf(e.id)) && !families.has(movementOf(e.id)) && !inDay.has(e.id))
      if (!cands.length) cands = pool.filter((e) => e.muscles[0] === s.muscle && isCompoundMovement(e.id) === (s.role !== 'iso') && !families.has(movementOf(e.id)) && !inDay.has(e.id))
      if (!cands.length) return
      const tiers = tierOrder(goal, level, s.role !== 'iso', LOWER_BODY.has(s.muscle))
      const key = (e: CatalogEntry): number[] => [
        si > 0 && usedWeek.has(e.id) ? 1 : 0, Math.max(0, s.families.indexOf(movementOf(e.id))), (e.niche === true || NICHE.test(e.id)) && !(level === 'beginner' && e.measure === 'assisted') ? 1 : 0,
        tiers.indexOf(e.equipment ?? 'other'), level === 'beginner' && SUGGESTED.has(e.id) ? 0 : 1, have.has(e.id) ? 0 : 1, order.get(e.id) ?? 0,
      ]
      const cmp = (a: CatalogEntry, b: CatalogEntry) => { const x = key(a), y = key(b); for (let i = 0; i < x.length; i++) if (x[i] !== y[i]) return x[i]! - y[i]!; return 0 }
      cands.sort(cmp)
      // varietà a blocchi: gli accessori scorrono fra i primi quattro, il principale mai
      const e = s.role === 'main' ? cands[0]! : cands[block % Math.min(4, cands.length)]!

      const base = Math.min(MAX_ITEM_SETS, SETS[level][s.role] + (focus.includes(s.muscle) && e.muscles[0] === s.muscle ? 1 : 0))
      const heavy = s.role !== 'iso' && e.equipment !== 'bodyweight' && e.equipment !== 'band' && e.measure !== 'reps' && e.measure !== 'assisted'
      const warm = heavy && minutes > 30 ? warmups(goal, level, loaded) : 0
      const room = allowance(e.muscles[0]!)
      const attempts: [number, number][] = []
      for (let n = Math.min(base, goal === 'fitness' || minutes <= 30 ? 3 : MAX_ITEM_SETS); n >= 2; n--) attempts.push([n, warm])
      attempts.push([2, 0])
      if (!items.length) attempts.push([1, 0]) // un giorno non resta mai vuoto per il tempo
      for (const [n, w] of attempts) {
        const add = muscleSets(e, n)
        if (Object.entries(add).some(([m, v]) => (week[m] ?? 0) + (day[m] ?? 0) + v > MAX_WEEKLY_SETS)) continue
        if (room !== null && (direct[e.muscles[0]!] ?? 0) + n > room) continue
        const item = makeItem(e, s.role, n, w, goal, level, minutes)
        if (!fits([...items, item])) continue
        items.push(item); inDay.add(e.id); families.add(movementOf(e.id)); usedWeek.add(e.id)
        if (heavy) loaded++
        for (const [m, v] of Object.entries(add)) day[m] = (day[m] ?? 0) + v
        direct[e.muscles[0]!] = (direct[e.muscles[0]!] ?? 0) + n
        return
      }
    })

    if (fin) {
      const add = muscleSets(catalog.find((e) => e.id === fin!.catalog)!, 1)
      if (!Object.entries(add).some(([m, v]) => (week[m] ?? 0) + (day[m] ?? 0) + v > MAX_WEEKLY_SETS) && fits(items)) {
        items.push(fin)
        for (const [m, v] of Object.entries(add)) day[m] = (day[m] ?? 0) + v
      }
    }
    for (const [m, v] of Object.entries(day)) week[m] = (week[m] ?? 0) + v
    // il primo esercizio è sempre un composto (se il posto principale è rimasto vuoto, il primo composto che c'è)
    const lead = items.findIndex((it) => isCompoundMovement(it.catalog))
    if (lead > 0) items.unshift(items.splice(lead, 1)[0]!)
    const at = fin ? items.indexOf(fin) : -1
    if (wantCardio === 'start' && at > 0) items.unshift(items.splice(at, 1)[0]!)
    if (!items.length) return
    out.push({ it: DAY_NAME[kind].it, en: DAY_NAME[kind].en, es: DAY_NAME[kind].es, icon: DAY_NAME[kind].icon, items })
    outKinds.push(kind)
  })

  // un giorno che compare più volte si chiama A, B...
  for (const kind of new Set(outKinds)) {
    if (kind.startsWith('full')) continue
    const at = outKinds.flatMap((k, i) => (k === kind ? [i] : []))
    if (at.length > 1) at.forEach((i, n) => { const letter = String.fromCharCode(65 + n); out[i]!.it += ` ${letter}`; out[i]!.en += ` ${letter}`; out[i]!.es = `${out[i]!.es} ${letter}` })
  }

  const split = splitId(outKinds)
  const weeklySets = setsByMuscle(out.flatMap((dd) => dd.items.flatMap((it) => {
    const e = catalog.find((x) => x.id === it.catalog)!
    return it.rows.map((r) => ({ muscles: e.muscles, isWarmup: r.type === 'warmup' }))
  })))
  const name = SPLIT_NAME[split]
  return {
    split, kinds: outKinds,
    it: { name: `${name.it} ${out.length} ${out.length === 1 ? 'Giorno' : 'Giorni'}`, description: `Scheda su misura: ${out.length} allenamenti a settimana da circa ${minutes} minuti, per ${answers.goal === 'strength' ? 'la forza' : answers.goal === 'muscle' ? 'la massa muscolare' : 'la forma fisica'}. Si parte dai movimenti composti; i pesi li scegli tu.` },
    en: { name: `${name.en} ${out.length} ${out.length === 1 ? 'Day' : 'Days'}`, description: `Custom program: ${out.length} workouts a week of about ${minutes} minutes, for ${answers.goal === 'strength' ? 'strength' : answers.goal === 'muscle' ? 'muscle' : 'general fitness'}. It starts from compound lifts; you pick the weights.` },
    es: { name: `${name.es} ${out.length} ${out.length === 1 ? 'Día' : 'Días'}`, description: `Rutina a medida: ${out.length} entrenamientos por semana de unos ${minutes} minutos, para ${answers.goal === 'strength' ? 'la fuerza' : answers.goal === 'muscle' ? 'la masa muscular' : 'la forma física'}. Se parte de los movimientos compuestos; los pesos los eliges tú.` },
    level, goal, daysPerWeek: out.length, days: out, minutes: out.map((dd) => estimateMinutes(dd)), weeklySets,
  }
}

// ---- 10.2 l'etichetta del carico -------------------------------------------------------------------------------------------

export type LoadStatus = 'up' | 'learning' | 'hold'

/**
 * L'etichetta accanto al recupero (non cambia il carico: quello resta `nextLoad`, la doppia progressione).
 * `history`: le serie di lavoro (riscaldamento escluso) delle sessioni concluse dello stesso esercizio, dalla più vecchia alla più recente.
 * 'learning' = meno di due sessioni, Peak non ha ancora abbastanza dati; 'up' = oggi si propone più peso dell'ultima volta (tutte le serie al
 * carico massimo hanno raggiunto la cima delle ripetizioni); 'hold' = si resta, o non c'è un peso da far salire.
 */
export function loadStatus(history: readonly (readonly { weight: number; reps: number }[])[], range: [number, number] = [8, 12]): LoadStatus {
  if (history.length < 2) return 'learning'
  return nextLoad([...history[history.length - 1]!], 1, range)?.up ? 'up' : 'hold'
}

// ---- 10.3 sostituzioni ---------------------------------------------------------------------------------------------------------

export interface AlternativesContext {
  /** Gli attrezzi che hai; assente = nessun filtro. */
  equipment?: readonly Equipment[]
  /** Gli id da non proporre più. */
  excluded?: readonly string[]
  /** Gli id già nel giorno (compreso quello che si sostituisce). */
  inDay?: readonly string[]
  /** Gli id che hai già come esercizi: a parità vengono prima. */
  owned?: readonly string[]
}

/**
 * Fino a quattro sostituti dello stesso muscolo principale e di movimento simile: prima la stessa famiglia, poi altre dello stesso tipo
 * (composto con composto, isolamento con isolamento). A parità: ciò che hai già, lo stesso attrezzo, l'ordine del catalogo. Ordine stabile.
 * `exercise`: la voce del catalogo (o i muscoli di un esercizio personalizzato, con `id` vuoto); `measure` e `equipment` si leggono dal catalogo.
 */
export function alternatives(
  exercise: { id: string; muscles: readonly string[]; equipment?: Equipment }, catalog: readonly CatalogEntry[], context: AlternativesContext = {},
): CatalogEntry[] {
  const primary = exercise.muscles[0]
  if (!primary) return []
  const self = catalog.find((e) => e.id === exercise.id)
  const family = exercise.id ? movementOf(exercise.id) : ''
  const compound = exercise.id ? isCompoundMovement(exercise.id) : exercise.muscles.length > 1
  const eq = self?.equipment ?? exercise.equipment
  const skip = new Set([...(context.excluded ?? []), ...(context.inDay ?? []), exercise.id])
  const have = new Set(context.owned ?? [])
  const timed = isTimed(self?.measure), distance = self?.measure === 'weightDistance'
  const scored = catalog.flatMap((e, i) => {
    if (e.muscles[0] !== primary || skip.has(e.id) || (e.equipment === 'cardio') !== (self?.equipment === 'cardio')) return []
    if (context.equipment && !equipmentAllows(context.equipment, e)) return []
    if (isTimed(e.measure) !== timed || (e.measure === 'weightDistance') !== distance) return []
    const same = family !== '' && movementOf(e.id) === family
    if (!same && isCompoundMovement(e.id) !== compound) return []
    return [{ e, key: [same ? 0 : 1, have.has(e.id) ? 0 : 1, (e.niche === true || NICHE.test(e.id)) ? 1 : 0, eq !== undefined && e.equipment === eq ? 0 : 1, i] }]
  })
  scored.sort((a, b) => { for (let i = 0; i < 5; i++) if (a.key[i] !== b.key[i]) return a.key[i]! - b.key[i]!; return 0 })
  return scored.slice(0, 4).map((x) => x.e)
}

// ---- 10.5 scarico e varietà --------------------------------------------------------------------------------------------------------

/** Di quanto scende il peso nella settimana di scarico: -40 %. */
export const DELOAD_FACTOR = 0.6

type CoachClock = Pick<CoachSetting, 'startedAt'>

/** La settimana dell'allenatore, da 0 (la prima dopo `startedAt`): giorni di calendario locale, non multipli di 24 ore. null senza allenatore o data. */
export function coachWeek(coach: CoachClock | null, now = Date.now()): number | null {
  const start = coach ? parseIso(coach.startedAt) : null
  if (start === null) return null
  return Math.floor(daysBetween(dayKey(start), dayKey(now)) / 7)
}

/** Il blocco di 6 settimane in corso (0 = il primo); 0 se non c'è l'allenatore o la data è futura. */
export function coachBlock(coach: CoachClock | null, now = Date.now()): number {
  const w = coachWeek(coach, now)
  return w === null || w < 0 ? 0 : Math.floor(w / BLOCK_WEEKS)
}

/** È la settimana di scarico? Ogni sesta da `startedAt` (la 6ª, la 12ª...), solo se `deload` è acceso (di base è spento). */
export function deloadWeek(coach: (CoachClock & Pick<CoachSetting, 'deload'>) | null, now = Date.now()): boolean {
  if (!coach || coach.deload !== true) return false
  const w = coachWeek(coach, now)
  return w !== null && w >= 0 && (w + 1) % BLOCK_WEEKS === 0
}

const roundHalfAway = (x: number): number => (x < 0 ? -Math.round(-x) : Math.round(x))

/** Un peso (kg) della settimana di scarico: -40 % arrotondato al passo dell'esercizio, mai sopra il peso di partenza né a zero. */
export function deloadWeight(weight: number, step: number): number {
  if (!(weight > 0)) return weight
  const raw = weight * DELOAD_FACTOR
  if (!(step > 0)) return round2(raw)
  const r = round2(roundHalfAway(raw / step) * step)
  return Math.min(weight, r > 0 ? r : step)
}

/**
 * Il piano di un allenamento della settimana di scarico: i pesi previsti (della riga e delle serie previste) scendono; il resto resta.
 * Non modifica l'ingresso: si applica alla COPIA di piano del nuovo allenamento e ai carichi proposti (con `deloadWeight` per quelli che
 * non sono scritti nel piano, come il consiglio di `nextLoad`), mai alla scheda.
 * `stepOf` restituisce null per gli esercizi assistiti, che restano com'erano: lì il peso è l'aiuto, e meno aiuto sarebbe più fatica.
 */
export function deloadPlan(plan: readonly TemplateItem[], stepOf: (exercise: string) => number | null): TemplateItem[] {
  return plan.map((item) => {
    const step = stepOf(item.exercise)
    if (step === null) return item
    const down = (w: number | null): number | null => (w === null ? null : deloadWeight(w, step))
    const rows: PlanRow[] | undefined = item.rows?.map((r) => ({ ...r, weight: down(r.weight) }))
    return { ...item, weight: down(item.weight), ...(rows ? { rows } : {}) }
  })
}

/** Rotazione a blocchi: la stessa scheda del blocco `block`, con altri accessori. Gli esercizi principali di ogni giorno non cambiano. */
export const rotate = (block: number, answers: CoachAnswers, catalog: readonly CatalogEntry[], owned: readonly string[] = []): GeneratedProgram =>
  generateProgram({ ...answers, block }, catalog, owned)

// ---- 10.4 il report ---------------------------------------------------------------------------------------------------------------------

export interface CoachReport {
  /** Obiettivo settimanale (quello scelto, altrimenti quello automatico di `weeklyGoal`) e allenamenti fatti questa settimana (da lunedì). */
  goal: { target: number; done: number; reached: boolean }
  /** Gli esercizi «in crescita» (`exerciseProgress`), dal più alto. */
  growing: ExerciseProgress[]
  /** Serie degli ultimi 7 giorni per muscolo (solo quelli lavorati e i muscoli da curare) contro la fascia consigliata. */
  muscles: { muscle: Muscle; sets: number; band: [number, number]; status: 'below' | 'inside' | 'above' }[]
  /** Peso medio per ripetizione negli ultimi 7 giorni, in kg: volume diviso ripetizioni (0 se non ti sei allenato). */
  averageWeight: number
}

export function coachReport(
  ds: readonly WorkoutDigest[], opts: { weeklyGoal: number; focus?: readonly Muscle[]; now?: number },
): CoachReport {
  const now = opts.now ?? Date.now()
  const today = dayKey(now), from = addDays(today, -6)
  const target = opts.weeklyGoal > 0 ? opts.weeklyGoal : weeklyGoal([...ds], now)
  const done = weeklyActivity(ds, 1, now)[0]?.workouts ?? 0
  const sets = musclesIn(ds, from, today)
  const [lo, hi] = RECOMMENDED_WEEKLY_SETS
  const muscles = MUSCLES.filter((m) => (sets[m] ?? 0) > 0 || (opts.focus ?? []).includes(m))
    .map((muscle) => { const n = sets[muscle] ?? 0; return { muscle, sets: n, band: [lo, hi] as [number, number], status: n < lo ? 'below' as const : n > hi ? 'above' as const : 'inside' as const } })
  let volume = 0, reps = 0
  for (const d of ds) if (d.day >= from && d.day <= today) { volume += d.volume; reps += d.reps }
  return {
    goal: { target, done, reached: done >= target },
    growing: exerciseProgress(ds, now).filter((p) => p.label === 'growing'),
    muscles, averageWeight: reps > 0 ? round2(volume / reps) : 0,
  }
}
