// Elenca i testi italiani nel Swift dell'iPhone/Watch/widget senza traduzione in inglese o spagnolo (Localizable.strings + web/src/lib/en.json / es.json).
// Uso, dalla radice del repo: node scripts/check-i18n-ios.mjs [--es] [cartella…]   (exit 1 se ne manca qualcuno; --es controlla lo spagnolo)
// Regole di Lang.tr: chiave esatta, oppure modello con %@/%lld. Le parole italiane sono quelle di en.json/Localizable senza controparte inglese.
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'

// codice che non è interfaccia: parole chiave, campi dell'API, regex, nomi di file
const SKIP = ['Peak/Design/DesignGalleryView.swift', 'Peak/Design/MachineGlyph.swift', 'Peak/Model/Plates.swift', 'Peak/Model/Programs.swift', 'Peak/Model/Catalog.swift', 'Peak/Model/Limbs.swift',
	'Peak/Model/Coach.swift', 'Peak/Model/Reports.swift', // hanno già le due lingue dentro, o solo id di gruppi
	'Peak/Store/PeakAPI.swift', 'Peak/Store/PeakSocial.swift', 'Peak/Store/PeakLogin.swift']

const walk = (d) => readdirSync(d).flatMap((n) => { const f = join(d, n); return statSync(f).isDirectory() ? walk(f) : [f] })
const unq = (s) => s.replace(/\\"/g, '"').replace(/\\n/g, '\n')
// il controllo sotto vale per ogni lingua con tabella: quella con più voci mancanti decide l'esito
const LANGS = process.argv.includes('--es') ? 'es' : 'en'
const dict = new Map()
for (const m of readFileSync(`Peak/${LANGS}.lproj/Localizable.strings`, 'utf8').matchAll(/^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";/gm)) dict.set(unq(m[1]), m[2])
const en = JSON.parse(readFileSync(`web/src/lib/${LANGS}.json`, 'utf8'))
for (const [k, v] of Object.entries(en)) { const key = k.replace(/\{\d\}/g, '%@'); if (!k.includes('|') && !dict.has(key)) dict.set(key, v) }

const words = (s) => s.toLowerCase().split(/[^a-zà-ÿ']+/).filter((w) => w.length >= 3)
// le parole inglesi del codice («set», «note») non sono italiano nemmeno quando la lingua controllata è lo spagnolo
const enW = new Set([...Object.values(en), ...Object.values(JSON.parse(readFileSync('web/src/lib/en.json', 'utf8'))), ...dict.values()].flatMap(words))
const itOnly = new Set([...Object.keys(en), ...dict.keys()].flatMap((k) => words(k.split('|')[0])).filter((w) => !enW.has(w)))
for (const w of ['serie', 'poi', 'recupero', 'allenamento', 'corso', 'apri', 'salva', 'nessun', 'nessuna', 'già', 'più']) itOnly.add(w)
const pats = [...dict.keys()].filter((k) => /%@|%lld|%lf/.test(k)).map((k) => new RegExp('^' + k.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/%@|%lld|%lf/g, '(.+?)').replace(/%%/g, '%') + '$', 's'))
// un modello generico non basta se ciò che cattura è ancora italiano («Serie %@» su «Serie 1, tipo»)
const known = (s) => dict.has(s) || pats.some((r) => { const m = r.exec(s); return m && m.slice(1).every((p) => p === s || !words(p).some((w) => itOnly.has(w)) || known(p)) })

// \(…) con anche stringhe e parentesi dentro: si sostituisce per prima, così le virgolette interne non spezzano il letterale
const STR = '"(?:[^"\\\\]|\\\\.)*"'
let paren = `\\((?:[^()"]|${STR})*\\)` // parentesi annidate fino a 3 livelli
for (let i = 0; i < 2; i++) paren = `\\((?:[^()"]|${STR}|${paren})*\\)`
const INTERP = new RegExp('\\\\' + paren, 'g')
const dirs = process.argv.slice(2).some((a) => !a.startsWith('--')) ? process.argv.slice(2).filter((a) => !a.startsWith('--')) : ['Peak', 'Shared'] // widget e Watch non usano Lang: hanno l'inglese nel codice
let n = 0
for (const f of dirs.flatMap(walk).filter((f) => f.endsWith('.swift') && !SKIP.includes(f))) {
	readFileSync(f, 'utf8').split('\n').forEach((l, i) => {
		const code = l.replace(INTERP, '\x01').replace(/\/\/.*$/, '')
		if (/^\s*(\/\/|\/\*|\*)/.test(l) || /print\(|Logger|\bLog\.|Text\(verbatim: "|forKey:|systemName:|named:|forResource|UserDefaults|\.font\(/.test(code)) return
		for (const m of code.matchAll(/"((?:[^"\\]|\\.)*)"/g)) {
			const raw = m[1]
			if (/^[a-z]+(\.[a-z0-9]+)+$/.test(raw)) continue // nomi di SF Symbols
			if (!words(raw.replace(/\x01/g, ' ')).some((w) => itOnly.has(w))) continue
			const key = raw.replace(/\x01/g, '%@').replace(/\\"/g, '"')
			// frammenti di sola interpolazione e punteggiatura («)», « per lato») non sono frasi
			if (!/[a-zà-ÿ]{3}/i.test(key.replace(/%@/g, ''))) continue
			if (known(raw.replace(/\x01/g, '7').replace(/\\"/g, '"')) || known(key) || known(key.replace(/%@/g, '%lld'))) continue
			n++; console.log(`${f}:${i + 1}: ${raw.replace(/\x01/g, '%@').slice(0, 110)}`)
		}
	})
}
console.log(n, 'testi italiani senza traduzione')
process.exit(n ? 1 : 0)
