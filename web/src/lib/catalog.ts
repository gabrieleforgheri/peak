import { norm, type CatalogEntry } from '@common/catalog.ts'
import { barForUnit, defaultBarWeightFor, defaultLimbs, guessPlateLoaded, type Unit } from '@common/domain.ts'
import { lang, t } from './i18n.ts'

let loaded: Promise<CatalogEntry[]> | null = null

/** Il catalogo, caricato solo la prima volta che serve (è un blocco a parte, in cache dal service worker). */
export const loadCatalog = (): Promise<CatalogEntry[]> => (loaded ??= import('@common/catalog.json').then((m) => m.default as CatalogEntry[]))

/** Il nome nella lingua dell'app. */
export const entryName = (e: CatalogEntry): string => (lang === 'it' ? e.it : lang === 'es' ? e.es ?? e.en : e.en)
/** L'altro nome, se serve a riconoscere la voce. */
export const entryOther = (e: CatalogEntry): string => (lang === 'it' || lang === 'es' ? e.en : e.it)

/** I valori di un macchinario appena preso dal catalogo (kg): li usano l'aggiunta guidata, la copia di una scheda e il primo avvio. */
export function catalogDefaults(e: CatalogEntry, unit: Unit = 'kg') {
	const name = entryName(e)
	// la sbarra è quella standard dell'unità (45 lb, non 44,09): in lb i dischi non tornerebbero
	return { name, group: e.group, step: e.step, notes: e.notes && t(e.notes), barWeight: barForUnit(defaultBarWeightFor(e.glyph, name), unit), plateLoaded: guessPlateLoaded(e.glyph, name), limbs: defaultLimbs({ catalog: e.id, name, muscleGroup: e.group }) }
}

/** La ricerca fra i propri macchinari: nome e altri nomi del catalogo, senza maiuscole né accenti. Ogni parola deve stare in un nome, in qualsiasi ordine (come `Exercise.matches` su iPhone). */
export const exMatches = (ex: { name: string; aka: string[] }, query: string): boolean => {
	const q = norm(query)
	if (!q) return true
	const hay = [ex.name, ...ex.aka].map(norm)
	return q.split(' ').every((w) => hay.some((h) => h.includes(w)))
}
