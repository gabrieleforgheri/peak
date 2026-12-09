import en from './en.json'
import es from './es.json'

/* Italiano, inglese e spagnolo: quella scelta nelle impostazioni, altrimenti la lingua del browser (inglese se non è nessuna delle tre). Il testo
 * italiano è la chiave e le traduzioni stanno in en.json e es.json (come in yG Music). I segnaposto sono {0}, {1}…; i plurali sono due chiavi ("1 serie" / "{0} serie"),
 * scelte da tn(). Una parola italiana con due traduzioni prende un contesto dopo "|", tolto in italiano. */

const KEY = 'peak-lang'
const saved = (() => { try { return localStorage.getItem(KEY) } catch { return null } })()
export type Lang = 'it' | 'en' | 'es'
const isLang = (v: unknown): v is Lang => v === 'it' || v === 'en' || v === 'es'
export const lang: Lang = isLang(saved) ? saved : (['it', 'es'] as const).find((l) => navigator.language?.toLowerCase().startsWith(l)) ?? 'en'

/** Ricorda la lingua su questo dispositivo (serve all'avvio, prima che arrivino le impostazioni) e ricarica: i testi sono calcolati all'avvio. */
export function applyLang(l: Lang) {
	// senza archivio la scelta non sopravvive al ricaricamento: ricaricare darebbe un giro infinito
	try { localStorage.setItem(KEY, l) } catch { return }
	location.reload()
}
document.documentElement.lang = lang

const dict: Record<string, string> = lang === 'en' ? en : lang === 'es' ? es : {}

/** Il testo nella lingua dell'app, per i dati che hanno `it` e `en` (e a volte `es`): senza spagnolo vale l'inglese. */
export const pick = <T>(o: { it: T; en: T; es?: T }): T => (lang === 'it' ? o.it : lang === 'es' ? o.es ?? o.en : o.en)

/** «1 sets» → «1 set»: in italiano «serie» non cambia, quindi la chiave è una sola. Come `Lang.singular` su iPhone. */
const ONE = /(^|[^\d.,/–-])1 (set|rep|machine|workout|exercise|friend|day|week|time)s\b/g

export function t(key: string, ...args: (string | number)[]): string {
	const out = (dict[key] ?? key.split('|')[0]!).replace(/\{(\d)\}/g, (_, i: string) => String(args[Number(i)] ?? ''))
	return lang === 'en' && args.length ? out.replace(ONE, '$11 $2') : out
}

export const tn = (n: number, one: string, many: string): string => (n === 1 ? t(one) : t(many, n))

export const locale = lang === 'it' ? 'it-IT' : lang === 'es' ? 'es-ES' : 'en-GB'
