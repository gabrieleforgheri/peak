// I macchinari che il primo avvio propone per ogni gruppo: cinque comuni in palestra, prima macchine e cavi che pesi liberi.
// I primi tre partono già scelti. Sono id del catalogo (vedi catalog.json); common/onboarding.test.ts controlla che esistano.

import type { MuscleGroup } from './docs.ts'

export const SUGGESTED_MACHINES: Readonly<Record<MuscleGroup, readonly string[]>> = {
  petto: ['chest-press-machine', 'pec-deck', 'incline-chest-press-machine', 'cable-fly', 'bench-press-barbell'],
  schiena: ['lat-pulldown', 'seated-cable-row', 'row-machine', 'assisted-pull-up', 'back-extension-machine'],
  gambe: ['leg-press-45', 'leg-extension', 'seated-leg-curl', 'standing-calf-machine', 'hack-squat'],
  spalle: ['shoulder-press-machine', 'lateral-raise-machine', 'reverse-pec-deck', 'cable-lateral-raise', 'face-pull-rope'],
  braccia: ['curl-machine', 'triceps-pushdown', 'cable-curl', 'triceps-machine', 'preacher-curl-machine'],
  core: ['crunch-machine', 'cable-crunch', 'rotary-torso', 'roman-chair', 'hanging-leg-raise'],
}

/** Quanti, dall'inizio della lista, partono già scelti. */
export const SUGGESTED_PRESELECTED = 3

// ---- Fase 11: primo avvio in stile Hevy (HEVY.md 11.2-11.8). Fixture condivisa con Swift: fixtures/onboarding.json ----------------

/** Le risposte a «Come ci hai conosciuto?» (11.6): gli id si salvano in `heardFrom`, i testi li mettono i client. '' = non risposto. */
export const HEARD_FROM = ['friend', 'social', 'video', 'web', 'altstore', 'other'] as const
export type HeardFrom = (typeof HEARD_FROM)[number]

/** L'altezza si salva sempre in cm interi (`height`, 0 = non detta). Limiti di `parseDoc`; le ruote dei client ne usano un pezzo. */
export const HEIGHT_MIN = 50
export const HEIGHT_MAX = 260
const CM_PER_IN = 2.54

/** Piedi e pollici di un'altezza in cm (pollici interi, 0..11). Dai cm interi si torna sempre agli stessi pollici (l'errore e' < 0,5 cm). */
export function cmToFtIn(cm: number): { ft: number; inch: number } {
  const total = Math.round(cm / CM_PER_IN)
  return { ft: Math.floor(total / 12), inch: total % 12 }
}
/** I cm interi di piedi e pollici. */
export const ftInToCm = (ft: number, inch: number): number => Math.round((ft * 12 + inch) * CM_PER_IN)

/** Quello che serve a sapere quanto e' completo il profilo: sesso e anno ('' e 0 = non detti), altezza (0 = non detta), almeno una pesata. */
export interface ProfileFacts { sex: string; birthYear: number; height: number; hasWeight: boolean }
/** I dati del profilo (11.8) nell'ordine delle pagine. Le unita' hanno sempre un valore, quindi non contano. */
export const PROFILE_ITEMS = ['sex', 'birthYear', 'height', 'weight'] as const
export type ProfileItem = (typeof PROFILE_ITEMS)[number]

/** Cosa manca al profilo, nell'ordine delle pagine. */
export const profileMissing = (f: ProfileFacts): ProfileItem[] =>
  PROFILE_ITEMS.filter((i) => (i === 'sex' ? f.sex === '' : i === 'birthYear' ? f.birthYear === 0 : i === 'height' ? f.height === 0 : !f.hasWeight))
/** «Profilo completo al N %»: un quarto per ogni dato. */
export const profilePercent = (f: ProfileFacts): number => Math.round((100 * (PROFILE_ITEMS.length - profileMissing(f).length)) / PROFILE_ITEMS.length)
