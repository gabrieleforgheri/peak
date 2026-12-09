import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { CATALOG_ID_RE, EQUIPMENT, matchByName, norm, searchCatalog, type CatalogEntry } from './catalog.ts'
import { MEASURES } from './domain.ts'
import { GLYPHS, MUSCLE_GROUPS } from './docs.ts'
import { isMuscle } from './muscle-info.ts'

const CATALOG = JSON.parse(readFileSync(new URL('./catalog.json', import.meta.url), 'utf8')) as CatalogEntry[]

test('catalogo: id unici e ben formati, campi validi', () => {
  const ids = new Set<string>()
  for (const e of CATALOG) {
    assert.match(e.id, CATALOG_ID_RE, e.id)
    assert.ok(!ids.has(e.id), `id doppio ${e.id}`); ids.add(e.id)
    assert.ok(e.it && e.en && e.es, e.id)
    assert.ok((MUSCLE_GROUPS as readonly string[]).includes(e.group), e.id)
    assert.ok((GLYPHS as readonly string[]).includes(e.glyph), e.id)
    assert.ok(e.step > 0 && e.step <= 100, e.id)
    assert.ok(Array.isArray(e.alias) && typeof e.notes === 'string', e.id)
    assert.ok(Array.isArray(e.muscles) && e.muscles.length > 0 && e.muscles.every(isMuscle), e.id)
    assert.ok(e.view === '' || e.view === 'front' || e.view === 'back', e.id)
    assert.ok((EQUIPMENT as readonly string[]).includes(e.equipment as string), `${e.id}: attrezzo ${e.equipment}`)
    assert.ok(e.measure === undefined || (MEASURES as readonly string[]).includes(e.measure), `${e.id}: misura ${e.measure}`)
  }
  assert.ok(CATALOG.length >= 250)
})

test('catalogo: attrezzo e misura coerenti con il pittogramma e i nomi', () => {
  const by = (id: string) => CATALOG.find((e) => e.id === id)!
  // le macchine con assistenza sono le uniche «assisted»; il manubrio non è un bilanciere, lo Smith ha il suo attrezzo
  for (const e of CATALOG) {
    if (e.measure === 'assisted') assert.equal(e.glyph, 'assistMachine', e.id)
    if (e.glyph === 'smithMachine') assert.equal(e.equipment, 'smith', e.id)
    if (e.glyph === 'kettlebell') assert.equal(e.equipment, 'kettlebell', e.id)
    if (/^Dumbbell /.test(e.en)) assert.equal(e.equipment, 'dumbbell', e.id)
    if (/^Barbell /.test(e.en)) assert.equal(e.equipment, 'barbell', e.id)
    if (/^Cable /.test(e.en)) assert.equal(e.equipment, 'cable', e.id)
    if (e.equipment === 'band') assert.ok(/^Band /.test(e.en), e.id)
  }
  assert.equal(by('landmine-press').equipment, 'barbell')
  assert.equal(by('plank').measure, 'duration')
  assert.equal(by('pull-up').measure, 'weighted')
  assert.equal(by('bench-press-barbell').measure, undefined)
})

test('catalogo: nessun nome (it, en, sinonimo) appartiene a due voci', () => {
  const owner = new Map<string, string>()
  for (const e of CATALOG) for (const n of new Set([e.it, e.en, e.es ?? '', ...e.alias].filter(Boolean).map(norm))) {
    const other = owner.get(n)
    assert.ok(!other || other === e.id, `«${n}» è di ${other} e di ${e.id}`)
    owner.set(n, e.id)
  }
})

test('catalogo: ogni gruppo ha almeno 20 voci e i vecchi 98 nomi italiani ci sono tutti', () => {
  for (const g of MUSCLE_GROUPS) assert.ok(CATALOG.filter((e) => e.group === g).length >= 20, g)
  for (const name of ['Chest Press', 'Panca Piana Bilanciere', 'Leg Press 45°', 'Stacco da Terra', 'Plank', 'Curl ai Polsi']) {
    assert.ok(matchByName(CATALOG, name), name)
  }
})

test('norm: accenti, maiuscole, punteggiatura', () => {
  assert.equal(norm('  Leg Press 45° '), 'leg press 45')
  assert.equal(norm('Farmer\'s Walk'), 'farmer s walk')
  assert.equal(norm('Perché'), 'perche')
})

test('matchByName: nome italiano, inglese o sinonimo; mai a metà', () => {
  assert.equal(matchByName(CATALOG, 'panca piana bilanciere')?.id, 'bench-press-barbell')
  assert.equal(matchByName(CATALOG, 'Barbell Bench Press')?.id, 'bench-press-barbell')
  assert.equal(matchByName(CATALOG, 'bench press')?.id, 'bench-press-barbell')
  assert.equal(matchByName(CATALOG, 'Panca'), null)
  assert.equal(matchByName(CATALOG, 'Il mio macchinario'), null)
  assert.equal(matchByName(CATALOG, '   '), null)
})

test('searchCatalog: più parole in qualsiasi ordine, prima chi inizia con la ricerca', () => {
  assert.equal(searchCatalog(CATALOG, 'bilanciere panca')[0].id, 'bench-press-barbell')
  const butterfly = searchCatalog(CATALOG, 'butterfly')
  assert.equal(butterfly[0].id, 'pec-deck')
  const pec = searchCatalog(CATALOG, 'pec')
  assert.ok(pec.some((e) => e.id === 'pec-deck'))
  assert.deepEqual(searchCatalog(CATALOG, 'xyzzy'), [])
  assert.equal(searchCatalog(CATALOG, '', 5).length, 5)
  assert.ok(searchCatalog(CATALOG, 'curl').length <= 40)
  // Il gruppo filtra prima del limite: ricerca vuota + gruppo = tutto il gruppo, anche oltre le 40 voci.
  for (const g of MUSCLE_GROUPS) {
    const all = CATALOG.filter((e) => e.group === g)
    assert.deepEqual(searchCatalog(CATALOG, '', 40, g).map((e) => e.id), all.map((e) => e.id), g)
    assert.ok(searchCatalog(CATALOG, 'a', 40, g).every((e) => e.group === g))
  }
})

// 2.5 «Come si fa»: howto.json ha i passaggi di ogni voce del catalogo, in italiano, inglese e spagnolo.
// Ogni voce nuova del catalogo (anche cardio, elastico, corpo libero: 6.6) deve avere i suoi passaggi.
test('howto: passaggi per voce, 3-5 in italiano, inglese e spagnolo, brevi e mai identici fra voci', () => {
  const HOWTO = JSON.parse(readFileSync(new URL('./howto.json', import.meta.url), 'utf8')) as Record<string, { it: string[]; en: string[]; es: string[] }>
  const ids = new Set(CATALOG.map((e) => e.id))
  const seen = { it: new Map<string, string>(), en: new Map<string, string>(), es: new Map<string, string>() }
  for (const [id, h] of Object.entries(HOWTO)) {
    assert.ok(ids.has(id), `howto per un id che non è nel catalogo: ${id}`)
    assert.deepEqual(Object.keys(h).sort(), ['en', 'es', 'it'], id)
    assert.ok(h.it.length === h.en.length && h.it.length === h.es.length, `${id}: passaggi diversi fra le lingue`)
    assert.ok(h.it.length >= 3 && h.it.length <= 5, `${id}: ${h.it.length} passaggi`)
    for (const lang of ['it', 'en', 'es'] as const) {
      for (const s of h[lang]) assert.ok(s.trim() === s && s.length > 0 && s.length <= 160, `${id} ${lang}: «${s}»`)
      const key = h[lang].join('\n')
      const other = seen[lang].get(key)
      assert.ok(!other, `${id} e ${other} hanno gli stessi passaggi (${lang})`)
      seen[lang].set(key, id)
    }
  }
  const senza = CATALOG.filter((e) => !HOWTO[e.id]).map((e) => e.id)
  assert.deepEqual(senza, [], `voci del catalogo senza passaggi in common/howto.json: ${senza.join(', ')}`)
})

test('catalogo: ogni nota ha la traduzione in inglese e in spagnolo (web/src/lib)', () => {
  const read = (f: string): Record<string, string> => JSON.parse(readFileSync(new URL(`../web/src/lib/${f}`, import.meta.url), 'utf8'))
  const en = read('en.json'), es = read('es.json')
  for (const n of new Set(CATALOG.map((e) => e.notes).filter(Boolean))) assert.ok(en[n] && es[n], n)
})
