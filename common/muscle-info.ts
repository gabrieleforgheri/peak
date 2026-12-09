// I muscoli che la figura colora. Gli id sono quelli dei pezzi del disegno (scripts/anatomy-src, MIT): mai rinominati né riusati,
// finiscono nel catalogo e nei documenti. Solo nomi e gruppi: il disegno sta in anatomy.ts, generato.

import type { MuscleGroup } from './docs.ts'

export const MUSCLES = [
  'chest', 'deltoids', 'trapezius', 'upperBack', 'lowerBack', 'abs', 'obliques', 'biceps', 'triceps', 'forearm',
  'quadriceps', 'adductors', 'tibialis', 'gluteal', 'hamstring', 'calves',
] as const
export type Muscle = (typeof MUSCLES)[number]
/** Vista della figura: di fronte o di schiena. */
export type View = 'front' | 'back'

export const MUSCLE_INFO: Record<Muscle, { group: MuscleGroup; it: string; en: string; es: string }> = {
  chest: { group: 'petto', it: 'Petto', en: 'Chest', es: 'Pecho' },
  deltoids: { group: 'spalle', it: 'Deltoidi', en: 'Delts', es: 'Deltoides' },
  trapezius: { group: 'schiena', it: 'Trapezio', en: 'Traps', es: 'Trapecio' },
  upperBack: { group: 'schiena', it: 'Schiena alta', en: 'Upper back', es: 'Espalda alta' },
  lowerBack: { group: 'schiena', it: 'Lombari', en: 'Lower back', es: 'Lumbares' },
  abs: { group: 'core', it: 'Addominali', en: 'Abs', es: 'Abdominales' },
  obliques: { group: 'core', it: 'Obliqui', en: 'Obliques', es: 'Oblicuos' },
  biceps: { group: 'braccia', it: 'Bicipiti', en: 'Biceps', es: 'Bíceps' },
  triceps: { group: 'braccia', it: 'Tricipiti', en: 'Triceps', es: 'Tríceps' },
  forearm: { group: 'braccia', it: 'Avambracci', en: 'Forearms', es: 'Antebrazos' },
  quadriceps: { group: 'gambe', it: 'Quadricipiti', en: 'Quads', es: 'Cuádriceps' },
  adductors: { group: 'gambe', it: 'Adduttori', en: 'Adductors', es: 'Aductores' },
  tibialis: { group: 'gambe', it: 'Tibiale anteriore', en: 'Tibialis', es: 'Tibial anterior' },
  gluteal: { group: 'gambe', it: 'Glutei', en: 'Glutes', es: 'Glúteos' },
  hamstring: { group: 'gambe', it: 'Femorali', en: 'Hamstrings', es: 'Isquiotibiales' },
  calves: { group: 'gambe', it: 'Polpacci', en: 'Calves', es: 'Gemelos' },
}

export const isMuscle = (value: unknown): value is Muscle =>
  typeof value === 'string' && (MUSCLES as readonly string[]).includes(value)
