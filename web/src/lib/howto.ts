import { locale } from './i18n.ts'

type Howto = Record<string, { it: string[]; en: string[] }>
let loaded: Promise<Howto> | null = null

/** I passaggi di ogni voce del catalogo, caricati solo la prima volta che serve (come il catalogo: un blocco a parte, in cache dal service worker). */
export const loadHowto = (): Promise<Howto> => (loaded ??= import('@common/howto.json').then((m) => m.default as Howto))

/** I passaggi di una voce nella lingua dell'app; vuoto se la voce non ne ha. */
export async function stepsFor(catalogId: string): Promise<string[]> {
	const h = (await loadHowto())[catalogId]
	return (locale.startsWith('it') ? h?.it : h?.en) ?? []
}
