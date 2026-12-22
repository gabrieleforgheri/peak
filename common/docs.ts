// Documenti sincronizzati: tipi, validatori (confine di fiducia del server) e utilità di data/uuid.
// Solo sintassi cancellabile: gira sia nel server (Node, type stripping) sia nel client (Vite).

import { isMuscle, type Muscle, type View } from './muscle-info.ts'
import { DEFAULT_WARMUP_STEPS, LIMBS, MAX_WARMUP_STEPS, MEASURES, type Limbs, type Measure, type Unit } from './domain.ts'
import { HEARD_FROM, HEIGHT_MAX, HEIGHT_MIN } from './onboarding.ts'
import { PROGRAM_GOALS, PROGRAM_LEVELS, type ProgramGoal, type ProgramLevel } from './programs.ts'

export const MUSCLE_GROUPS = ['petto', 'schiena', 'gambe', 'spalle', 'braccia', 'core'] as const
export type MuscleGroup = (typeof MUSCLE_GROUPS)[number]

export const GLYPHS = [
  'seatedPush', 'pecDeck', 'latPulldown', 'seatedRow', 'cableStation', 'cableCross', 'benchFlat',
  'benchIncline', 'barbell', 'dumbbell', 'plateLoaded', 'pullUpBar', 'legPress', 'legLever',
  'squatRack', 'smithMachine', 'hyperBench', 'calfPlatform', 'abBench', 'romanChair', 'bodyweight', 'machine',
  // un attrezzo per voce del catalogo
  'legCurlLying', 'legCurlSeated', 'hackSquat', 'squatMachine', 'hipThrust', 'gluteMachine', 'hipAdductor', 'calfSeated',
  'ghd', 'kettlebell', 'trapBar', 'ezBar', 'landmine', 'preacherBench', 'dipStation', 'assistMachine', 'rowMachine',
  'cableRope', 'cablePushdown', 'sled', 'dumbbellBench', 'inclineDumbbell', 'abMachine', 'deltMachine', 'floorMat',
  'plate',
] as const
export type GlyphName = (typeof GLYPHS)[number]

/** L'attrezzo di un esercizio: lo usano il catalogo (`catalog.json`) e gli esercizi personalizzati (`ExerciseDoc.equipment`). 'cardio' = macchine e uscite di resistenza. */
export const EQUIPMENT = ['barbell', 'dumbbell', 'kettlebell', 'machine', 'cable', 'smith', 'plates', 'bodyweight', 'band', 'cardio', 'other'] as const
export type Equipment = (typeof EQUIPMENT)[number]

export const KINDS = ['setting', 'exercise', 'record', 'workout', 'set', 'bodyweight', 'template', 'program', 'measurement'] as const
export type Kind = (typeof KINDS)[number]

// ---- date e uuid -------------------------------------------------------------------------

/** Tronca ai secondi interi: stesso valore in TS e in Swift, e nei backup. */
export const floorSec = (ms: number): number => Math.floor(ms / 1000) * 1000

/** `YYYY-MM-DDTHH:MM:SSZ`, senza millisecondi (il decoder `.iso8601` di Swift li rifiuta). */
export const isoSec = (ms: number): string => new Date(floorSec(ms)).toISOString().replace('.000Z', 'Z')

const ISO_RE = /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z$/
/** Il carico massimo in kg di una serie, di una riga di scheda o di un massimale. */
export const MAX_WEIGHT = 2000
const MIN_MS = Date.UTC(2000, 0, 1)
const MAX_MS = Date.UTC(2100, 0, 1)

/** Accetta con o senza millisecondi (backup vecchi), restituisce i ms interi o null. */
export function parseIso(value: unknown): number | null {
  if (typeof value !== 'string' || !ISO_RE.test(value)) return null
  const ms = Date.parse(value)
  // andata e ritorno: 2023-02-30 o T24:00:00 non esistono, ma Date li fa scorrere al giorno dopo
  if (!Number.isFinite(ms) || ms < MIN_MS || ms > MAX_MS || new Date(ms).toISOString().slice(0, 19) !== value.slice(0, 19)) return null
  return floorSec(ms)
}

const UUID_RE = /^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/

/** Maiuscolo, come li scrive Swift; null se non è un uuid. */
export function normUuid(value: unknown): string | null {
  if (typeof value !== 'string') return null
  const up = value.toUpperCase()
  return UUID_RE.test(up) ? up : null
}

export const newUuid = (): string => crypto.randomUUID().toUpperCase()

// ---- tipi dei documenti --------------------------------------------------------------------

export interface ExerciseDoc {
  name: string; muscleGroup: MuscleGroup; notes: string; incrementStep: number; sortIndex: number
  isArchived: boolean; createdAt: string; glyph: '' | GlyphName; photo: string; photoOffset: number
  isUnilateral: boolean; restSeconds: number
  /** Id della voce del catalogo (vedi `catalog.json`); '' = esercizio personalizzato, fuori dalle classifiche. */
  catalog: string
  /** Muscoli principali di un macchinario personalizzato (vuoto per le voci del catalogo, che hanno i loro). */
  muscles: Muscle[]
  /** Vista forzata della figura: '' = automatica. */
  view: '' | View
  /** Nascosto agli amici. */
  hidden: boolean
  /** Creato a mano di proposito, fuori dal catalogo: non serve ricordargli di collegarlo. */
  custom: boolean
  /** Peso della sbarra in kg (0 = nessuna sbarra o carico già totale). */
  barWeight: number
  /** Visualizzazione del carico nelle serie: 'absolute' (totale con sbarra) o 'relative' (solo dischi). */
  weightDisplay: 'absolute' | 'relative'
  /** Macchinario a dischi senza sbarra: il calcolatore dischi compare anche con barWeight 0. */
  plateLoaded: boolean
  /** Il peso si inserisce per un lato (totale = 2 x + sbarra); le serie restano salvate come totale. */
  perSide: boolean
  /** Come si fa: sempre insieme, sempre un arto, o tutti e due col selettore (vedi `limbsOf` in domain.ts). Assente = di base. */
  limbs?: Limbs
  /** Come si misura una serie. Assente = 'weightReps' (peso e ripetizioni), il valore di base: non si scrive mai. */
  measure?: Measure
  /** Timer di recupero spento per questo macchinario (`restSeconds` 0 continua a voler dire «quello generale»). Assente = acceso. */
  restOff?: true
  /** Unita' solo per questo macchinario (1.17); assente = quella generale. I pesi restano sempre in kg. */
  unit?: Unit
  /** L'attrezzo, solo per gli esercizi personalizzati (quelli del catalogo hanno il loro). Assente = non detto. */
  equipment?: Equipment
}
/** `singleArm`: massimale a un braccio, una linea di record a parte (il peso è quello sul singolo manico). */
export interface RecordDoc { exercise: string; date: string; weight: number; reps: number; note: string; singleArm: boolean }
export const ROW_TYPES = ['warmup', 'normal', 'failure', 'drop'] as const
export type RowType = (typeof ROW_TYPES)[number]
/** Una serie prevista di un esercizio in scheda; `distance` in metri, `seconds` in secondi. */
export interface PlanRow { id: string; type: RowType; weight: number | null; repsMin: number; repsMax: number; seconds?: number; distance?: number }
/**
 * Una riga di scheda: sets/reps 0 = non indicato; weight in kg, null = si mostra l'ultimo usato.
 * I campi dopo `weight` nascono dopo i client vecchi e restano assenti quando hanno il valore di base:
 * `rows` assente = «`sets` serie uguali»; `rest` assente = il recupero dell'esercizio (0 = timer spento, si scrive);
 * `note` assente = nessuna (fissata alla scheda); `superset` assente = nessuno (le righe con lo stesso numero sono un superset);
 * `today` = nota solo di questo allenamento, mai copiata in una scheda né in un allenamento nuovo.
 */
export interface TemplateItem {
  exercise: string; sets: number; repsMin: number; repsMax: number; weight: number | null
  rows?: PlanRow[]; rest?: number; note?: string; superset?: number; today?: string
}
/** Le icone fra cui scegliere per una scheda ('' = manubrio); i disegni stanno in `Icon.svelte` (web) e come SF Symbols (iPhone). */
export const TEMPLATE_ICONS = ['dumbbell', 'flame', 'bolt', 'mountain', 'trophy', 'star', 'timer', 'repeat', 'compass', 'scale', 'target', 'heart', 'weight', 'medal', 'bike', 'fist', 'pulse', 'rocket', 'crown', 'person'] as const
/** Parti del corpo e pose, disegni di game-icons.net (CC BY 3.0). */
export const BODY_ICONS = ['torso', 'abs', 'shoulders', 'biceps', 'forearm', 'leg', 'ribcage', 'flex', 'flex2', 'balance'] as const
/** Un'icona di scheda: una delle generali, `muscle:<gruppo>` (la figura di quel gruppo) o `glyph:<attrezzo>` (un pittogramma dei macchinari). */
export type TemplateIcon = (typeof TEMPLATE_ICONS)[number] | `muscle:${MuscleGroup}` | `body:${(typeof BODY_ICONS)[number]}` | `glyph:${GlyphName}`
export function isTemplateIcon(v: unknown): v is TemplateIcon {
  if (typeof v !== 'string') return false
  if ((TEMPLATE_ICONS as readonly string[]).includes(v)) return true
  if (v.startsWith('muscle:')) return (MUSCLE_GROUPS as readonly string[]).includes(v.slice(7))
  if (v.startsWith('body:')) return (BODY_ICONS as readonly string[]).includes(v.slice(5))
  return v.startsWith('glyph:') && (GLYPHS as readonly string[]).includes(v.slice(6))
}
/** Un giorno (piano) di una scheda: `program` = la scheda che lo contiene ('' = nessuna), `weekday` = 0 lunedì … 6 domenica, -1 = nessun giorno fisso. */
export interface TemplateDoc { name: string; items: TemplateItem[]; sortIndex: number; createdAt: string; hidden: boolean; icon: '' | TemplateIcon; program: string; weekday: number }
/** La scheda generale, come quella che ti fa una palestra: contiene i giorni. `useDays`: i giorni hanno un giorno fisso della settimana; altrimenti è solo un raccoglitore. */
export interface ProgramDoc { name: string; sortIndex: number; createdAt: string; useDays: boolean }
/** `template`: la scheda da cui è partito (uuid o ''); `plan`: copia delle sue righe, poi modificata in sessione. */
export interface WorkoutDoc {
  date: string; endedAt: string | null; note: string; name: string; focus: string; template: string; plan: TemplateItem[]
  /** Fino a 3 foto (sha256 di JPEG) dell'allenamento; assente = nessuna. Non sono le foto dei progressi (`measurement`). */
  photos?: string[]
  /** Chi lo vede oltre a te: assente = solo tu (valore di base, non si scrive mai; i vecchi allenamenti restano privati). */
  visibility?: Visibility
  /** Secondi di pausa già chiusi (0..172800) e, solo finché è in pausa, da quando. Assenti = nessuna pausa. La durata: `workoutSeconds` in stats.ts. */
  paused?: number; pausedAt?: string
}
export const VISIBILITIES = ['friends'] as const
export type Visibility = (typeof VISIBILITIES)[number]
export const MAX_WORKOUT_PHOTOS = 3
export type SetType = 'failure' | 'drop'
export const SET_TYPES: readonly SetType[] = ['failure', 'drop']
export interface SetDoc {
  workout: string; exercise: string | null; weight: number; reps: number; rpe: number | null
  isWarmup: boolean; order: number; createdAt: string; noRecord: boolean
  /** Serie fatta con un braccio solo: peso sul singolo manico, ripetizioni per lato. */
  singleArm: boolean
  /** Assente = serie normale (il riscaldamento resta `isWarmup`). */
  type?: SetType
  /** Durata in secondi e distanza in metri, per gli esercizi che non si misurano a ripetizioni; assenti se non servono. */
  seconds?: number; distance?: number
}
export interface BodyWeightDoc { date: string; weight: number; fromHealth: boolean }
/** Le misure in centimetri di una voce delle misure; a destra e a sinistra sono campi a parte. */
export const LENGTH_FIELDS = [
  'neck', 'shoulders', 'chest', 'waist', 'abdomen', 'hips', 'bicepsL', 'bicepsR', 'forearmL', 'forearmR', 'thighL', 'thighR', 'calfL', 'calfR',
] as const
export type LengthField = (typeof LENGTH_FIELDS)[number]
/**
 * Una voce delle misure: una per data, tutto facoltativo ma almeno un valore, una foto o una nota. Il peso resta in `bodyweight`.
 * `bodyFat` in %, `leanMass` in kg, le lunghezze in cm (sempre, qualunque sia l'unità mostrata); i campi vuoti sono assenti.
 * `photo`: sha256 della foto dei progressi, sul server solo se l'utente accende `photosOnAccount`.
 */
export type MeasurementDoc = { date: string; bodyFat?: number; leanMass?: number; note?: string; photo?: string } & { [K in LengthField]?: number }
export interface SettingDoc { value: unknown }

/**
 * L'allenatore automatico (fase 10): le risposte con cui è nata la scheda generata e le due opzioni che la riguardano. `program` = la
 * scheda creata (uuid); `equipment` = gli attrezzi che hai (il corpo libero c'è sempre); `deload` = settimana di scarico ogni 6, spenta di base;
 * `startedAt` = da quando si contano le settimane. Una scheda generata è una scheda come le altre: questa impostazione serve solo a rigenerarla.
 */
export const COACH_CARDIO = ['none', 'start', 'end'] as const
export type CoachCardio = (typeof COACH_CARDIO)[number]
/** `cardio` = il cardio in ogni giorno (nessuno, all'inizio, alla fine); assente = la regola di prima (in fondo, solo per `fitness` da 45 minuti). */
export interface CoachSetting {
  program: string; level: ProgramLevel; goal: ProgramGoal; equipment: Equipment[]
  days: number; minutes: number; focus: Muscle[]; deload: boolean; startedAt: string; cardio?: CoachCardio
}

export interface DocDataMap {
  exercise: ExerciseDoc; record: RecordDoc; workout: WorkoutDoc; set: SetDoc
  bodyweight: BodyWeightDoc; setting: SettingDoc; template: TemplateDoc; program: ProgramDoc; measurement: MeasurementDoc
}

// ---- formato di sync -----------------------------------------------------------------------

/**
 * Il numero di formato di oggi: quello che manda il web. Un client che lo dichiara conosce ogni campo e tipo nato fino a quel
 * numero, quindi per lui un campo assente e' il valore di base; per i campi piu' nuovi il server tiene il valore salvato.
 * Un client senza `format` vale 1. L'iPhone manda il suo (`PeakAPI.format`) e lo alza solo quando `SyncDocs` legge e scrive
 * TUTTI i campi nati fino a quel numero.
 */
export const FORMAT = 3

/**
 * Il formato in cui nasce ogni campo opzionale (assente = valore di base), per tipo; `item` sono le righe di `template.items` e
 * `workout.plan`, `row` le serie previste dentro `rows` (viaggiano con la riga). 1 = esisteva gia' (la sua assenza la gestisce
 * `KEEP_IF_ABSENT`). REGOLA: un campo opzionale o un tipo nuovo ha qui la sua voce con il numero SUCCESSIVO a `FORMAT` (e `FORMAT`
 * sale); `docs.test.ts` fallisce se un campo che `parseDoc` legge non c'e'.
 */
export const FIELD_FORMAT: Partial<Record<Kind | 'item' | 'row', Readonly<Record<string, number>>>> = {
  exercise: { limbs: 1, measure: 2, restOff: 2, equipment: 3, unit: 3 },
  set: { type: 2, seconds: 2, distance: 2 },
  workout: { photos: 3, visibility: 3, paused: 3, pausedAt: 3 },
  measurement: { bodyFat: 2, leanMass: 2, note: 2, photo: 2, ...Object.fromEntries(LENGTH_FIELDS.map((f) => [f, 2])) },
  item: { rows: 2, rest: 2, note: 2, superset: 2, today: 2 },
  row: { seconds: 2, distance: 2 },
}

/**
 * Il formato in cui nasce ogni tipo (assente = 1). Un client con un formato piu' basso non lo conosce: il web lo butterebbe fra
 * le impostazioni, l'iPhone lo salterebbe avanzando il cursore. Il server glielo manda (pull e `rejected`) solo da quel formato.
 */
export const KIND_FORMAT: Partial<Record<Kind, number>> = { measurement: 2 }

/** I tipi che un client con questo formato non conosce: se si aggiorna con il cursore gia' oltre le loro revisioni deve rileggere tutto da 0. */
export const kindsNewerThan = (format: number): Kind[] => KINDS.filter((k) => (KIND_FORMAT[k] ?? 1) > Math.max(format, 1))


// ---- impostazioni condivise ----------------------------------------------------------------

/** Le chiavi sincronizzate, con il loro valore predefinito. Il Watch, Salute ecc. restano per dispositivo. */
export const SETTING_DEFAULTS = {
  unit: 'kg', accent: 'lime',
  restTimerEnabled: true, restSeconds: 120,
  /** Il recupero dopo una serie di riscaldamento, in percentuale di quello normale (0 = nessun timer). */
  warmupRestPercent: 50,
  progressionEnabled: true, repRangeMin: 8, repRangeMax: 12,
  plateCalculatorEnabled: true, availablePlates: [25, 20, 15, 10, 5, 2.5, 1.25],
  /** Il tutorial l'hai già fatto (su un dispositivo qualsiasi). */
  tutorialDone: false,
  /** L'ultimo giro del tutorial visto: 1 = quello di prima, 2 = con figure e medaglie. */
  tourSeen: 1,
  /** I suggerimenti del primo macchinario (gruppo, lista, incremento) li hai già visti o saltati. */
  machineTipsSeen: false,
  /** Allenamenti a settimana che ti sei dato come obiettivo; 0 = non l'hai ancora scelto. */
  weeklyGoal: 0,
  /** Lingua dell'interfaccia: '' = quella del dispositivo. */
  language: '',
  /** La scheda in uso ('' = la prima). */
  activeProgram: '',
  /** Da che giorno parte la settimana nel calendario: 'mon' | 'sun' | 'sat'. Solo calendario: serie di settimane, obiettivo e statistiche restano da lunedì. */
  weekStart: 'mon',
  /** Solo per il livello di forza (fase 2.6): sesso ('' = non detto) e anno di nascita (0 = non detto). Privati: non escono mai verso gli amici. */
  sex: '',
  birthYear: 0,
  /** L'altezza in cm (11.3); 0 = non detta. Privata come `sex` e `birthYear`. Mai nei dati degli amici. */
  height: 0,
  /** «Come ci hai conosciuto?» (11.6): uno degli id di `HEARD_FROM` in `onboarding.ts`; '' = non risposto. Lo vede solo l'admin, in numeri. */
  heardFrom: '',
  /** La lettera di benvenuto in Amici (11.7) l'hai chiusa (su un dispositivo qualsiasi). */
  welcomeLetterClosed: false,
  /** Le foto dei progressi vanno anche sull'account (di base restano sul dispositivo). */
  photosOnAccount: false,
  /** Unità delle lunghezze mostrate; i dati restano in cm. */
  lengthUnit: 'cm',
  /** Nell'allenamento in corso: la colonna RPE e il foglio per sceglierlo. */
  rpeEnabled: false,
  /** Da dove viene «precedente»: l'ultima volta in assoluto o l'ultima nella stessa scheda. */
  previousFrom: 'any',
  /** Dopo la spunta di un superset la pagina scorre da sola all'esercizio successivo del gruppo. */
  supersetScroll: true,
  /** Chi vede gli allenamenti nuovi: '' = non l'hai ancora deciso (si chiede una volta; fino ad allora come 'me'). */
  defaultVisibility: '',
  /** Gli amici (username) di cui non vuoi notifiche di mi piace o commenti. */
  mutedFriends: [] as string[],
  /** I passi del riscaldamento inserito in un colpo (1.10): percentuale del carico di arrivo (0 = sbarra vuota) e ripetizioni; di base 40, 60 e 80 %. */
  warmupSteps: DEFAULT_WARMUP_STEPS.map((s) => ({ ...s })),
  /** Le sbarre su misura (EZ, corta, trap bar...) per il calcolatore dischi (1.11); [] = solo quelle che l'app conosce (la sbarra del macchinario). Al massimo 12. */
  bars: [] as { id: string; name: string; weight: number }[],
  /** Lo schermo resta acceso durante l'allenamento (dove il browser lo permette). */
  keepAwake: false,
  /** Il riscaldamento conta nel volume e nel numero di serie dei grafici (mai nei record, nelle medaglie, nella serie di settimane, nelle classifiche). */
  warmupInStats: false,
  /** Volumi 0..100 (`common/sound.ts`): quelli di base danno esattamente i suoni di prima. */
  timerVolume: 100, checkVolume: 80, recordVolume: 80,
  /** L'allenatore automatico (fase 10): null = non l'hai mai usato. */
  coach: null as CoachSetting | null,
  /** «Non proporre più»: id del catalogo che l'allenatore non deve più suggerire (al massimo 300). */
  excludedExercises: [] as string[],
} as const
export type SettingKey = keyof typeof SETTING_DEFAULTS
/** Impostazioni tolte: i client vecchi le mandano ancora; il server le ignora senza segnalarle come errori. */
export const LEGACY_SETTINGS: readonly string[] = ['formula', 'templateSets', 'templateReps', 'templateWeight', 'lastExportDate', 'barWeight']

export const ACCENTS = ['lime', 'ember', 'ice', 'violet', 'coral'] as const

const num = (v: unknown, min: number, max: number): number | null =>
  typeof v === 'number' && Number.isFinite(v) && v >= min && v <= max ? v : null
const int = (v: unknown, min: number, max: number): number | null => {
  const n = num(v, min, max)
  return n !== null && Number.isInteger(n) ? n : null
}
const str = (v: unknown, max: number, min = 0): string | null =>
  typeof v === 'string' && v.length >= min && v.length <= max ? v : null

function cleanSetting(key: string, v: unknown): unknown {
  switch (key) {
    case 'unit': return v === 'kg' || v === 'lb' ? v : undefined
    case 'lengthUnit': return v === 'cm' || v === 'in' ? v : undefined
    case 'accent': return (ACCENTS as readonly unknown[]).includes(v) ? v : undefined
    case 'restTimerEnabled': case 'progressionEnabled': case 'plateCalculatorEnabled': case 'tutorialDone': case 'machineTipsSeen': case 'photosOnAccount': case 'welcomeLetterClosed':
    case 'rpeEnabled': case 'supersetScroll': case 'keepAwake': case 'warmupInStats':
      return typeof v === 'boolean' ? v : undefined
    case 'defaultVisibility': return v === '' || v === 'me' || v === 'friends' ? v : undefined
    case 'mutedFriends': {
      if (!Array.isArray(v) || v.length > 500 || !v.every((x) => str(x, 64, 1) !== null)) return undefined
      return [...new Set(v as string[])]
    }
    case 'previousFrom': return v === 'any' || v === 'template' ? v : undefined
    case 'restSeconds': return int(v, 15, 600) ?? undefined
    case 'warmupRestPercent': return int(v, 0, 100) ?? undefined
    case 'timerVolume': case 'checkVolume': case 'recordVolume': return int(v, 0, 100) ?? undefined
    case 'activeProgram': return v === '' || (typeof v === 'string' && normUuid(v) !== null) ? v : undefined
    case 'language': return v === '' || v === 'it' || v === 'en' || v === 'es' ? v : undefined
    case 'weekStart': return v === 'mon' || v === 'sun' || v === 'sat' ? v : undefined
    case 'weeklyGoal': return int(v, 0, 7) ?? undefined
    case 'sex': return v === '' || v === 'm' || v === 'f' ? v : undefined
    case 'birthYear': return v === 0 || int(v, 1900, 2025) !== null ? v : undefined
    case 'height': return v === 0 || int(v, HEIGHT_MIN, HEIGHT_MAX) !== null ? v : undefined
    case 'heardFrom': return v === '' || (HEARD_FROM as readonly unknown[]).includes(v) ? v : undefined
    case 'coach': return v === null ? null : cleanCoach(v)
    case 'excludedExercises':
      if (!Array.isArray(v) || v.length > 300 || !v.every((id) => typeof id === 'string' && id.length <= 80 && CATALOG_ID_RE.test(id))) return undefined
      return [...new Set(v as string[])]
    case 'tourSeen': return int(v, 1, 10) ?? undefined
    case 'repRangeMin': case 'repRangeMax': return int(v, 1, 30) ?? undefined
    case 'warmupSteps':
      return Array.isArray(v) && v.length <= MAX_WARMUP_STEPS && v.every((x) => typeof x === 'object' && x !== null && int((x as Record<string, unknown>).percent, 0, 100) !== null && int((x as Record<string, unknown>).reps, 1, 50) !== null)
        ? v.map((x: { percent: number; reps: number }) => ({ percent: x.percent, reps: x.reps })) : undefined
    case 'bars': {
      if (!Array.isArray(v) || v.length > 12) return undefined
      const out: { id: string; name: string; weight: number }[] = []
      for (const b of v) {
        const o = b as Record<string, unknown>
        const id = typeof o === 'object' && o !== null ? str(o.id, 64, 1) : null
        const name = typeof o === 'object' && o !== null ? str(o.name, 30, 1) : null
        const weight = typeof o === 'object' && o !== null ? num(o.weight, 0, 200) : null
        if (id === null || name === null || weight === null || !name.trim() || out.some((x) => x.id === id)) return undefined
        out.push({ id, name, weight })
      }
      return out
    }
    case 'availablePlates':
      return Array.isArray(v) && v.length <= 20 && v.every((p) => num(p, 0.01, 100) !== null) ? v : undefined
    default: return undefined
  }
}

/** `coach` pulito: tutti i campi con tipo e intervallo giusti, altrimenti undefined (rifiutato); le chiavi sconosciute si perdono. */
function cleanCoach(v: unknown): CoachSetting | undefined {
  if (typeof v !== 'object' || v === null || Array.isArray(v)) return undefined
  const o = v as Record<string, unknown>
  const program = normUuid(o.program)
  const startedAt = parseIso(o.startedAt)
  const days = int(o.days, 1, 7), minutes = int(o.minutes, 20, 120)
  const equipment = o.equipment
  const focus = cleanMuscles(o.focus)
  if (!program || startedAt === null || days === null || minutes === null || typeof o.deload !== 'boolean') return undefined
  if (!(PROGRAM_LEVELS as readonly unknown[]).includes(o.level) || !(PROGRAM_GOALS as readonly unknown[]).includes(o.goal)) return undefined
  if (!Array.isArray(equipment) || equipment.length > EQUIPMENT.length || !equipment.every((e) => (EQUIPMENT as readonly unknown[]).includes(e))) return undefined
  if (focus === null || focus.length > 4) return undefined
  if (o.cardio !== undefined && !(COACH_CARDIO as readonly unknown[]).includes(o.cardio)) return undefined
  return {
    program, level: o.level as ProgramLevel, goal: o.goal as ProgramGoal, equipment: EQUIPMENT.filter((e) => equipment.includes(e)),
    days, minutes, focus, deload: o.deload, startedAt: isoSec(startedAt), ...(o.cardio !== undefined ? { cardio: o.cardio as CoachCardio } : {}),
  }
}

// ---- validatori ---------------------------------------------------------------------------

export type Parsed<T> = { data: T } | { error: string }
const fail = (field: string): { error: string } => ({ error: field })

/** Ordine canonico dei gruppi in `focus`, vuoto = nessun filtro. */
export function cleanFocus(raw: unknown): string | null {
  if (typeof raw !== 'string' || raw.length > 64) return null
  const parts = raw.split(',').filter(Boolean)
  if (!parts.every((p) => (MUSCLE_GROUPS as readonly string[]).includes(p))) return null
  return MUSCLE_GROUPS.filter((g) => parts.includes(g)).join(',')
}

/** Muscoli validi, senza doppioni, al massimo tutti: null se qualcosa non torna. */
export function cleanMuscles(raw: unknown): Muscle[] | null {
  if (!Array.isArray(raw) || raw.length > 16 || !raw.every(isMuscle)) return null
  return [...new Set(raw)] as Muscle[]
}

/** Forma di un id del catalogo (slug inglese). */
export const CATALOG_ID_RE = /^[a-z0-9]+(-[a-z0-9]+)*$/

export const MAX_ITEMS = 60
export const MAX_ROWS = 30

/** Le serie previste di una riga: null se qualcosa non torna. Gli id si accumulano in `seen` (unici in tutto il piano). */
function cleanRows(raw: unknown, seen: Set<string>): PlanRow[] | null {
  if (!Array.isArray(raw) || raw.length < 1 || raw.length > MAX_ROWS) return null
  const out: PlanRow[] = []
  for (const r of raw) {
    if (typeof r !== 'object' || r === null) return null
    const o = r as Record<string, unknown>
    const id = normUuid(o.id)
    const weight = o.weight === null || o.weight === undefined ? null : num(o.weight, 0, MAX_WEIGHT)
    const repsMin = int(o.repsMin ?? 0, 0, 1000)
    const repsMax = int(o.repsMax ?? 0, 0, 1000)
    if (!id || seen.has(id) || !(ROW_TYPES as readonly unknown[]).includes(o.type)) return null
    if ((o.weight != null && weight === null) || repsMin === null || repsMax === null || repsMin > repsMax) return null
    seen.add(id)
    const row: PlanRow = { id, type: o.type as RowType, weight, repsMin, repsMax }
    if (o.seconds != null) { const v = int(o.seconds, 0, 86400); if (v === null) return null; row.seconds = v }
    if (o.distance != null) { const v = num(o.distance, 0, 1e6); if (v === null) return null; row.distance = v }
    out.push(row)
  }
  return out
}

/** Righe di scheda/piano: null se qualcosa non torna. I campi nuovi (`rows`, `rest`, `note`, `superset`, `today`) restano assenti se hanno il valore di base. */
export function cleanItems(raw: unknown): TemplateItem[] | null {
  if (!Array.isArray(raw) || raw.length > MAX_ITEMS) return null
  const out: TemplateItem[] = []
  const rowIds = new Set<string>()
  for (const r of raw) {
    if (typeof r !== 'object' || r === null) return null
    const o = r as Record<string, unknown>
    const exercise = normUuid(o.exercise)
    const sets = int(o.sets ?? 0, 0, 20)
    const repsMin = int(o.repsMin ?? 0, 0, 100)
    const repsMax = int(o.repsMax ?? 0, 0, 100)
    const weight = o.weight === null || o.weight === undefined ? null : num(o.weight, 0, MAX_WEIGHT)
    if (!exercise || sets === null || repsMin === null || repsMax === null || repsMin > repsMax) return null
    if (o.weight != null && weight === null) return null
    const item: TemplateItem = { exercise, sets, repsMin, repsMax, weight }
    // un array vuoto vale «nessuna riga»: si toglie, come il resto dei valori di base
    if (Array.isArray(o.rows) && o.rows.length === 0) { /* assente */ }
    else if (o.rows != null) { const rows = cleanRows(o.rows, rowIds); if (rows === null) return null; item.rows = rows }
    if (o.rest != null) { const v = int(o.rest, 0, 3600); if (v === null) return null; item.rest = v }
    if (o.note != null) { const v = str(o.note, 500); if (v === null) return null; if (v) item.note = v }
    if (o.superset != null) { const v = int(o.superset, 1, 20); if (v === null) return null; item.superset = v }
    if (o.today != null) { const v = str(o.today, 500); if (v === null) return null; if (v) item.today = v }
    out.push(item)
  }
  return out
}

/**
 * Valida e ripulisce un documento: tiene solo i campi noti, con tipo e intervallo giusti.
 * `uuid` è il nome della chiave per i setting, altrimenti un uuid (già normalizzato).
 */
export function parseDoc(kind: Kind, uuid: string, d: unknown): Parsed<DocDataMap[Kind]> {
  if (typeof d !== 'object' || d === null || Array.isArray(d)) return fail('data')
  const o = d as Record<string, unknown>
  switch (kind) {
    case 'setting': {
      const value = cleanSetting(uuid, o.value)
      return value === undefined ? fail('value') : { data: { value } }
    }
    case 'exercise': {
      const name = str(o.name, 80, 1)?.trim()
      if (!name) return fail('name')
      if (!(MUSCLE_GROUPS as readonly unknown[]).includes(o.muscleGroup)) return fail('muscleGroup')
      const notes = str(o.notes ?? '', MAX_WEIGHT)
      const incrementStep = num(o.incrementStep, 0.01, 100)
      const sortIndex = int(o.sortIndex ?? 0, -1e6, 1e6)
      const createdAt = parseIso(o.createdAt)
      const glyph = o.glyph ?? ''
      if (glyph !== '' && !(GLYPHS as readonly unknown[]).includes(glyph)) return fail('glyph')
      const photo = o.photo ?? ''
      if (photo !== '' && !(typeof photo === 'string' && /^[0-9a-f]{64}$/.test(photo))) return fail('photo')
      const photoOffset = num(o.photoOffset ?? 0, -1, 1)
      const restSeconds = int(o.restSeconds ?? 0, 0, 3600)
      const catalog = o.catalog ?? ''
      if (catalog !== '' && !(typeof catalog === 'string' && catalog.length <= 80 && CATALOG_ID_RE.test(catalog))) return fail('catalog')
      if (notes === null) return fail('notes')
      if (incrementStep === null) return fail('incrementStep')
      if (sortIndex === null) return fail('sortIndex')
      if (createdAt === null) return fail('createdAt')
      if (photoOffset === null) return fail('photoOffset')
      const muscles = cleanMuscles(o.muscles ?? [])
      if (muscles === null) return fail('muscles')
      const view = o.view ?? ''
      if (!(view === '' || view === 'front' || view === 'back')) return fail('view')
      if (restSeconds === null) return fail('restSeconds')
      const barWeight = num(o.barWeight ?? 0, 0, 200)
      if (barWeight === null) return fail('barWeight')
      const weightDisplay = o.weightDisplay === 'relative' ? 'relative' : 'absolute'
      const plateLoaded = o.plateLoaded === true, perSide = o.perSide === true
      const limbs = (LIMBS as readonly unknown[]).includes(o.limbs) ? o.limbs as Limbs : undefined
      // 'weightReps' è il valore di base e un valore sconosciuto (client più nuovo) torna al valore di base: in entrambi i casi assente
      const measure = (MEASURES as readonly unknown[]).includes(o.measure) ? o.measure as Measure : undefined
      // solo per i personalizzati: collegato al catalogo l'attrezzo è quello della voce; un valore sconosciuto (client più nuovo) è assente
      const equipment = catalog === '' && (EQUIPMENT as readonly unknown[]).includes(o.equipment) ? o.equipment as Equipment : undefined
      return {
        data: {
          name, muscleGroup: o.muscleGroup as MuscleGroup, notes, incrementStep, sortIndex,
          isArchived: o.isArchived === true, createdAt: isoSec(createdAt), glyph: glyph as ExerciseDoc['glyph'],
          photo: photo as string, photoOffset, isUnilateral: o.isUnilateral === true, restSeconds,
          catalog: catalog as string, hidden: o.hidden === true, custom: o.custom === true,
          muscles, view: view as ExerciseDoc['view'], barWeight, weightDisplay, plateLoaded, perSide, ...(limbs ? { limbs } : {}), ...(measure ? { measure } : {}), ...(o.restOff === true ? { restOff: true as const } : {}), ...(equipment ? { equipment } : {}),
          ...(o.unit === 'kg' || o.unit === 'lb' ? { unit: o.unit as Unit } : {}),
        },
      }
    }
    case 'record': {
      const exercise = normUuid(o.exercise)
      const date = parseIso(o.date)
      const weight = num(o.weight, 0.01, MAX_WEIGHT)
      const reps = int(o.reps, 1, 1000)
      const note = str(o.note ?? '', 500)
      if (!exercise) return fail('exercise')
      if (date === null) return fail('date')
      if (weight === null) return fail('weight')
      if (reps === null) return fail('reps')
      if (note === null) return fail('note')
      return { data: { exercise, date: isoSec(date), weight, reps, note, singleArm: o.singleArm === true } }
    }
    case 'workout': {
      const date = parseIso(o.date)
      const endedAt = o.endedAt === null || o.endedAt === undefined ? null : parseIso(o.endedAt)
      const note = str(o.note ?? '', MAX_WEIGHT)
      const name = str(o.name ?? '', 80)
      const focus = cleanFocus(o.focus ?? '')
      const template = o.template == null || o.template === '' ? '' : normUuid(o.template)
      const plan = cleanItems(o.plan ?? [])
      if (date === null) return fail('date')
      if (o.endedAt != null && endedAt === null) return fail('endedAt')
      if (note === null) return fail('note')
      if (name === null) return fail('name')
      if (focus === null) return fail('focus')
      if (template === null) return fail('template')
      if (plan === null) return fail('plan')
      // foto e visibilità restano assenti al valore di base; un valore sconosciuto (client più nuovo) vale «solo tu»
      let photos: string[] | undefined
      if (o.photos != null) {
        if (!Array.isArray(o.photos) || o.photos.length > MAX_WORKOUT_PHOTOS || !o.photos.every((p) => typeof p === 'string' && /^[0-9a-f]{64}$/.test(p))) return fail('photos')
        photos = [...new Set(o.photos as string[])]
      }
      const paused = o.paused == null ? undefined : int(o.paused, 0, 172_800)
      const pausedAt = o.pausedAt == null ? undefined : parseIso(o.pausedAt)
      if (paused === null) return fail('paused')
      if (pausedAt === null) return fail('pausedAt')
      return {
        data: {
          date: isoSec(date), endedAt: endedAt === null ? null : isoSec(endedAt), note, name, focus, template, plan,
          ...(photos?.length ? { photos } : {}), ...(o.visibility === 'friends' ? { visibility: 'friends' as const } : {}),
          ...(paused ? { paused } : {}), ...(pausedAt !== undefined ? { pausedAt: isoSec(pausedAt) } : {}),
        },
      }
    }
    case 'set': {
      const workout = normUuid(o.workout)
      const exercise = o.exercise === null || o.exercise === undefined ? null : normUuid(o.exercise)
      const weight = num(o.weight, 0, MAX_WEIGHT)
      const reps = int(o.reps, 0, 1000)
      const rpe = o.rpe === null || o.rpe === undefined ? null : num(o.rpe, 1, 10)
      const order = int(o.order ?? 0, 0, 1e6)
      const createdAt = parseIso(o.createdAt)
      const type = (SET_TYPES as readonly unknown[]).includes(o.type) ? o.type as SetType : undefined
      const seconds = o.seconds == null ? undefined : int(o.seconds, 0, 86400)
      const distance = o.distance == null ? undefined : num(o.distance, 0, 1e6)
      if (seconds === null) return fail('seconds')
      if (distance === null) return fail('distance')
      if (!workout) return fail('workout')
      if (o.exercise != null && exercise === null) return fail('exercise')
      if (weight === null) return fail('weight')
      if (reps === null) return fail('reps')
      if (o.rpe != null && rpe === null) return fail('rpe')
      if (order === null) return fail('order')
      if (createdAt === null) return fail('createdAt')
      return {
        data: {
          workout, exercise, weight, reps, rpe, isWarmup: o.isWarmup === true, order,
          createdAt: isoSec(createdAt), noRecord: o.noRecord === true, singleArm: o.singleArm === true,
          ...(type ? { type } : {}), ...(seconds !== undefined ? { seconds } : {}), ...(distance !== undefined ? { distance } : {}),
        },
      }
    }
    case 'template': {
      const name = str(o.name, 80, 1)?.trim()
      const items = cleanItems(o.items ?? [])
      const sortIndex = int(o.sortIndex ?? 0, -1e6, 1e6)
      const createdAt = parseIso(o.createdAt)
      if (!name) return fail('name')
      if (items === null) return fail('items')
      if (sortIndex === null) return fail('sortIndex')
      if (createdAt === null) return fail('createdAt')
      const icon = o.icon ?? ''
      if (icon !== '' && !isTemplateIcon(icon)) return fail('icon')
      const program = o.program == null || o.program === '' ? '' : normUuid(o.program)
      if (program === null) return fail('program')
      const weekday = int(o.weekday ?? -1, -1, 6)
      if (weekday === null) return fail('weekday')
      return { data: { name, items, sortIndex, createdAt: isoSec(createdAt), hidden: o.hidden === true, icon: icon as TemplateDoc['icon'], program, weekday } }
    }
    case 'program': {
      const name = str(o.name, 80, 1)?.trim()
      const sortIndex = int(o.sortIndex ?? 0, -1e6, 1e6)
      const createdAt = parseIso(o.createdAt)
      if (!name) return fail('name')
      if (sortIndex === null) return fail('sortIndex')
      if (createdAt === null) return fail('createdAt')
      return { data: { name, sortIndex, createdAt: isoSec(createdAt), useDays: o.useDays === true } }
    }
    case 'measurement': {
      const date = parseIso(o.date)
      if (date === null) return fail('date')
      const out: MeasurementDoc = { date: isoSec(date) }
      let any = false
      const bodyFat = o.bodyFat == null ? undefined : num(o.bodyFat, 0, 80)
      if (bodyFat === null) return fail('bodyFat')
      if (bodyFat !== undefined) { out.bodyFat = bodyFat; any = true }
      const leanMass = o.leanMass == null ? undefined : num(o.leanMass, 1, 400)
      if (leanMass === null) return fail('leanMass')
      if (leanMass !== undefined) { out.leanMass = leanMass; any = true }
      for (const f of LENGTH_FIELDS) {
        if (o[f] == null) continue
        const v = num(o[f], 5, 300)
        if (v === null) return fail(f)
        out[f] = v
        any = true
      }
      if (o.note != null) { const v = str(o.note, 500); if (v === null) return fail('note'); if (v) { out.note = v; any = true } }
      if (o.photo != null && o.photo !== '') {
        if (!(typeof o.photo === 'string' && /^[0-9a-f]{64}$/.test(o.photo))) return fail('photo')
        out.photo = o.photo
        any = true
      }
      return any ? { data: out } : fail('empty')
    }
    case 'bodyweight': {
      const date = parseIso(o.date)
      const weight = num(o.weight, 20, 400)
      if (date === null) return fail('date')
      if (weight === null) return fail('weight')
      return { data: { date: isoSec(date), weight, fromHealth: o.fromHealth === true } }
    }
  }
}

/** Documenti salvati prima delle schede: i campi nuovi mancano, qui prendono il valore di partenza. */
export function upgradeDoc<T>(kind: Kind, data: T): T {
  if (!data) return data
  if (kind === 'workout') return { template: '', plan: [], ...data } as T
  if (kind === 'exercise') return { catalog: '', hidden: false, custom: false, muscles: [], view: '', barWeight: 0, weightDisplay: 'absolute' as const, plateLoaded: false, perSide: false, ...data } as T
  if (kind === 'template') return { hidden: false, icon: '', program: '', weekday: -1, ...data } as T
  if (kind === 'set' || kind === 'record') return { singleArm: false, ...data } as T
  return data
}

/** Campi aggiunti dopo la 2.1: un client vecchio non li manda, e il server non deve cancellarli. */
export const KEEP_IF_ABSENT: Partial<Record<Kind, readonly string[]>> = { exercise: ['catalog', 'hidden', 'custom', 'muscles', 'view', 'barWeight', 'weightDisplay', 'plateLoaded', 'perSide', 'limbs'], template: ['hidden', 'icon', 'program', 'weekday'], set: ['singleArm'], record: ['singleArm'] }

/** Chiave unica di un documento, per mappe in memoria. */
export const docKey = (kind: Kind, uuid: string): string => `${kind}:${uuid}`

/** Un documento vivo, nella forma usata dalle funzioni pure (records, backup, stats). */
export interface LiveDoc<K extends Kind = Kind> { kind: K; uuid: string; data: DocDataMap[K] }

/** Raggruppa i documenti vivi per tipo. */
export function split(docs: Iterable<LiveDoc>) {
  const out = {
    exercises: [] as LiveDoc<'exercise'>[], records: [] as LiveDoc<'record'>[], workouts: [] as LiveDoc<'workout'>[],
    sets: [] as LiveDoc<'set'>[], bodyweights: [] as LiveDoc<'bodyweight'>[], settings: [] as LiveDoc<'setting'>[],
    templates: [] as LiveDoc<'template'>[], programs: [] as LiveDoc<'program'>[], measurements: [] as LiveDoc<'measurement'>[],
  }
  for (const d of docs) {
    if (d.kind === 'exercise') out.exercises.push(d as LiveDoc<'exercise'>)
    else if (d.kind === 'record') out.records.push(d as LiveDoc<'record'>)
    else if (d.kind === 'workout') out.workouts.push(d as LiveDoc<'workout'>)
    else if (d.kind === 'set') out.sets.push(d as LiveDoc<'set'>)
    else if (d.kind === 'bodyweight') out.bodyweights.push(d as LiveDoc<'bodyweight'>)
    else if (d.kind === 'template') out.templates.push(d as LiveDoc<'template'>)
    else if (d.kind === 'program') out.programs.push(d as LiveDoc<'program'>)
    else if (d.kind === 'measurement') out.measurements.push(d as LiveDoc<'measurement'>)
    else if (d.kind === 'setting') out.settings.push(d as LiveDoc<'setting'>)
    // un tipo sconosciuto (di un client più nuovo) non è un'impostazione: si ignora

  }
  return out
}
