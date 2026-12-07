// Il catalogo degli esercizi: `catalog.json` è la fonte (id stabili, mai cambiati né riusati). Qui solo i tipi e la ricerca,
// così il client carica il JSON a parte e solo quando serve.
import type { GlyphName, MuscleGroup } from './docs.ts'
import type { Muscle, View } from './muscle-info.ts'
export { CATALOG_ID_RE } from './docs.ts'

/** L'attrezzo di una voce: serve ai filtri della scelta degli esercizi e ai programmi pronti. 'cardio' = macchine e uscite di resistenza. */
export const EQUIPMENT = ['barbell', 'dumbbell', 'kettlebell', 'machine', 'cable', 'smith', 'plates', 'bodyweight', 'band', 'cardio', 'other'] as const
export type Equipment = (typeof EQUIPMENT)[number]

/** Come si misura una serie (stessi valori di `ExerciseDoc.measure`); assente = peso e ripetizioni. */
export const MEASURES = ['reps', 'weighted', 'assisted', 'duration', 'durationWeight', 'distanceDuration', 'weightDistance'] as const
export type Measure = (typeof MEASURES)[number]

export interface CatalogEntry {
  /** Slug inglese, per sempre lo stesso: è ciò che fa combaciare gli esercizi di persone diverse. */
  id: string
  it: string
  en: string
  alias: string[]
  group: MuscleGroup
  /** Incremento tipico del carico, in kg. */
  step: number
  glyph: GlyphName
  notes: string
  /** L'attrezzo, scelto a mano voce per voce (il pittogramma da solo non basta: un tappetino può voler dire manubri). Assente nelle copie vecchie del catalogo. */
  equipment?: Equipment
  /**
   * Il tipo di misura DI PARTENZA per gli esercizi creati dal catalogo da ora in poi. Non si applica mai a un esercizio che
   * esiste già: quelli degli utenti restano come sono (il `measure` dell'esercizio, assente = peso e ripetizioni, è l'unica
   * verità). Assente = peso e ripetizioni.
   */
  measure?: Measure
  /** I muscoli principali che lavorano (vedi muscle-info.ts). */
  muscles: Muscle[]
  /** Vista forzata della figura, '' = automatica. */
  view: '' | View
}

/** Minuscole, senza accenti né punteggiatura, spazi singoli: "Leg Press 45°" → "leg press 45". */
export const norm = (s: string): string =>
  s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim()

const names = (e: CatalogEntry): string[] => [e.it, e.en, ...e.alias].map(norm)

/** La voce che ha esattamente questo nome (italiano, inglese o sinonimo), se c'è. Serve a collegare gli esercizi che esistono già. */
export function matchByName(list: readonly CatalogEntry[], name: string): CatalogEntry | null {
  const n = norm(name)
  if (!n) return null
  return list.find((e) => norm(e.it) === n) ?? list.find((e) => names(e).includes(n)) ?? null
}

/**
 * Ricerca per più parole, in qualsiasi ordine: ognuna deve comparire in un nome o sinonimo. Prima le voci il cui nome inizia
 * con la ricerca, poi quelle con una parola che inizia così, poi il resto; a parità, l'ordine del catalogo.
 */
export function searchCatalog(list: readonly CatalogEntry[], query: string, limit = 40, group?: MuscleGroup | null): CatalogEntry[] {
  const q = norm(query)
  // Il gruppo filtra PRIMA del limite; ricerca vuota + gruppo = tutto il gruppo.
  if (group) list = list.filter((e) => e.group === group)
  if (!q) return group ? [...list] : list.slice(0, limit)
  const words = q.split(' ')
  const scored: { e: CatalogEntry; score: number; i: number }[] = []
  list.forEach((e, i) => {
    const hay = names(e)
    if (!words.every((w) => hay.some((h) => h.includes(w)))) return
    const best = hay.some((h) => h.startsWith(q)) ? 0 : hay.some((h) => h.split(' ').some((x) => x.startsWith(words[0]))) ? 1 : 2
    scored.push({ e, score: best, i })
  })
  return scored.sort((a, b) => a.score - b.score || a.i - b.i).slice(0, limit).map((x) => x.e)
}
