import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import type { CatalogEntry } from './catalog.ts'
import { cleanItems, isTemplateIcon, newUuid } from './docs.ts'
import {
  allowedIn, estimateMinutes, isTimed, parsePrograms, programDayItems, PROGRAM_CATEGORIES, PROGRAM_EQUIPMENT, PROGRAM_GOALS, PROGRAM_LEVELS, ROW_TYPES,
} from './programs.ts'
import { setsByMuscle } from './stats.ts'

const CATALOG = JSON.parse(readFileSync(new URL('./catalog.json', import.meta.url), 'utf8')) as CatalogEntry[]
const PROGRAMS = parsePrograms(readFileSync(new URL('./programs.json', import.meta.url), 'utf8'))
const entry = (id: string) => CATALOG.find((e) => e.id === id)!
const isInt = (v: unknown, min: number, max: number) => Number.isInteger(v) && (v as number) >= min && (v as number) <= max

test('programmi: almeno dieci, id unici e ben formati, testi in italiano e inglese', () => {
  assert.ok(PROGRAMS.length >= 10)
  const ids = new Set<string>()
  for (const p of PROGRAMS) {
    assert.match(p.id, /^[a-z0-9]+(-[a-z0-9]+)*$/, p.id)
    assert.ok(!ids.has(p.id), `id doppio ${p.id}`); ids.add(p.id)
    for (const l of [p.it, p.en]) assert.ok(l.name.trim() && l.description.trim().length > 20, p.id)
    assert.ok((PROGRAM_LEVELS as readonly string[]).includes(p.level), p.id)
    assert.ok((PROGRAM_GOALS as readonly string[]).includes(p.goal), p.id)
    assert.ok((PROGRAM_EQUIPMENT as readonly string[]).includes(p.equipment), p.id)
    assert.ok(p.category.length > 0 && new Set(p.category).size === p.category.length, p.id)
    assert.ok(p.category.every((c) => (PROGRAM_CATEGORIES as readonly string[]).includes(c)), p.id)
    // la categoria dice cosa serve: il programma con i soli manubri è «dumbbell», quello con gli elastici «band»…
    assert.ok(p.category.includes(p.equipment), `${p.id}: la categoria non contiene ${p.equipment}`)
    assert.ok(isInt(p.daysPerWeek, 1, 7) && p.daysPerWeek === p.days.length, `${p.id}: daysPerWeek ≠ giorni`)
  }
  for (const level of PROGRAM_LEVELS) assert.ok(PROGRAMS.some((p) => p.level === level), level)
  for (const goal of PROGRAM_GOALS) assert.ok(PROGRAMS.some((p) => p.goal === goal), goal)
  for (const equipment of PROGRAM_EQUIPMENT) assert.ok(PROGRAMS.some((p) => p.equipment === equipment), equipment)
  for (const c of ['home', 'travel', 'dumbbell', 'band', 'bodyweight', 'cardio', 'gym'] as const) assert.ok(PROGRAMS.some((p) => p.category.includes(c)), c)
})

test('programmi: giorni, icone, durata stimata fra 40 e 75 minuti', () => {
  for (const p of PROGRAMS) for (const d of p.days) {
    const tag = `${p.id} / ${d.it}`
    assert.ok(d.it.trim() && d.en.trim(), tag)
    assert.ok(d.icon === undefined || isTemplateIcon(d.icon), `${tag}: icona ${d.icon}`)
    assert.ok(d.items.length >= 3 && d.items.length <= 10, tag)
    const minutes = estimateMinutes(d)
    assert.ok(minutes >= 40 && minutes <= 75, `${tag}: ${minutes} minuti`)
    const used = d.items.map((i) => i.catalog)
    assert.equal(new Set(used).size, used.length, `${tag}: esercizio ripetuto nello stesso giorno`)
  }
})

test('programmi: ogni esercizio esiste nel catalogo, è dell\'attrezzo giusto e le righe seguono la misura', () => {
  for (const p of PROGRAMS) for (const d of p.days) {
    const supersets = new Map<number, number>()
    for (const it of d.items) {
      const tag = `${p.id} / ${d.it} / ${it.catalog}`
      const e = entry(it.catalog)
      assert.ok(e, `${tag}: non è nel catalogo`)
      assert.ok(allowedIn(p.equipment, e), `${tag}: ${e.equipment} non va in un programma «${p.equipment}»`)
      assert.ok(it.rest === undefined || isInt(it.rest, 0, 3600), tag)
      assert.ok(it.superset === undefined || isInt(it.superset, 1, 20), tag)
      if (it.superset !== undefined) supersets.set(it.superset, (supersets.get(it.superset) ?? 0) + 1)
      if (it.note) assert.ok(it.note.it.trim() && it.note.en.trim() && it.note.it.length <= 500 && it.note.en.length <= 500, tag)
      assert.ok(it.rows.length >= 1 && it.rows.length <= 30, tag)
      assert.ok(it.rows.some((r) => r.type !== 'warmup'), `${tag}: solo riscaldamento`)
      for (const r of it.rows as unknown as Record<string, unknown>[]) {
        assert.ok((ROW_TYPES as readonly string[]).includes(r.type as string), tag)
        assert.ok(!('weight' in r) && !('id' in r), `${tag}: un programma non ha pesi né id`)
        assert.deepEqual(Object.keys(r).filter((k) => !['type', 'repsMin', 'repsMax', 'seconds', 'distance'].includes(k)), [], tag)
        assert.ok(isInt(r.repsMin, 0, 100) && isInt(r.repsMax, 0, 100) && (r.repsMax as number) >= (r.repsMin as number), tag)
        if (isTimed(e.measure)) {
          // a tempo: la durata c'è, le ripetizioni no
          assert.ok(isInt(r.seconds, 1, 86400) && r.distance === undefined && r.repsMax === 0, `${tag}: serve seconds`)
        } else if (e.measure === 'weightDistance') {
          assert.ok(typeof r.distance === 'number' && r.distance > 0 && r.distance <= 1e6 && r.seconds === undefined && r.repsMax === 0, `${tag}: serve distance`)
        } else {
          // peso e ripetizioni, ripetizioni, zavorrata, assistita: ripetizioni, mai tempo
          assert.ok((r.repsMin as number) >= 1 && r.seconds === undefined && r.distance === undefined, `${tag}: servono ripetizioni`)
        }
      }
    }
    for (const [n, count] of supersets) assert.ok(count >= 2, `${p.id} / ${d.it}: superset ${n} da solo`)
  }
})

test('programmi: volume settimanale sensato sui muscoli grandi (serie vere, secondari a metà)', () => {
  for (const p of PROGRAMS) {
    if (p.category.includes('cardio')) continue
    const sets = p.days.flatMap((d) => d.items.flatMap((it) => it.rows.map((r) => ({ muscles: entry(it.catalog).muscles, isWarmup: r.type === 'warmup' }))))
    const total = setsByMuscle(sets)
    for (const m of ['chest', 'upperBack', 'quadriceps', 'deltoids']) {
      const n = total[m] ?? 0
      assert.ok(n >= 6 && n <= 24, `${p.id}: ${m} ${n} serie a settimana`)
    }
  }
})

test('programmi: c\'è un programma di cardio e usa voci cardio', () => {
  const cardio = PROGRAMS.filter((p) => p.category.includes('cardio'))
  assert.ok(cardio.length >= 1)
  for (const p of cardio) assert.ok(p.days.every((d) => d.items.some((i) => entry(i.catalog).equipment === 'cardio')), p.id)
})

test('allowedIn: il corpo libero va ovunque, il cardio da palestra solo in palestra', () => {
  assert.equal(allowedIn('gym', entry('treadmill')), true)
  assert.equal(allowedIn('bodyweight', entry('treadmill')), false)
  assert.equal(allowedIn('bodyweight', entry('jump-rope')), true)
  assert.equal(allowedIn('dumbbell', entry('push-up')), true)
  assert.equal(allowedIn('dumbbell', entry('squat-goblet')), false) // kettlebell
  assert.equal(allowedIn('dumbbell', entry('band-row')), false)
  assert.equal(allowedIn('band', entry('band-row')), true)
  assert.equal(allowedIn('band', entry('dumbbell-curl')), false)
})

test('estimateMinutes: serie, recuperi, superset (un recupero per giro)', () => {
  const day = (items: Parameters<typeof estimateMinutes>[0]['items']) => ({ it: 'x', en: 'x', items })
  const rows = (n: number) => Array.from({ length: n }, () => ({ type: 'normal' as const, repsMin: 8, repsMax: 8 }))
  // 3 serie da 40 s + 3 recuperi da 60 s = 5 minuti
  assert.equal(estimateMinutes(day([{ catalog: 'a', rows: rows(3), rest: 60 }])), 5)
  // due voci in superset: 3 giri × (40 + 40 + 60 s) = 7 minuti
  assert.equal(estimateMinutes(day([{ catalog: 'a', rows: rows(3), rest: 60, superset: 1 }, { catalog: 'b', rows: rows(3), rest: 60, superset: 1 }])), 7)
  // a tempo: 2 serie da 120 s con 30 s di recupero = 5 minuti
  assert.equal(estimateMinutes(day([{ catalog: 'a', rows: [{ type: 'normal', repsMin: 0, repsMax: 0, seconds: 120 }, { type: 'normal', repsMin: 0, repsMax: 0, seconds: 120 }], rest: 30 }])), 5)
})

test('programDayItems: un giorno diventa righe di scheda con serie previste, dalla fixture; cleanItems le accetta', () => {
  const fx = JSON.parse(readFileSync(new URL('./fixtures/programs-save.json', import.meta.url), 'utf8'))
  for (const lang of ['it', 'en', 'es'] as const) {
    let n = 0
    const items = programDayItems(fx.giorno, (c) => fx.esercizi[c], lang, () => `00000000-0000-4000-8000-${String(++n).padStart(12, '0')}`)
    assert.deepEqual(items, fx.atteso[lang], lang)
    assert.deepEqual(cleanItems(items), items, `${lang}: parseDoc le lascia come sono`)
  }
})

test('programDayItems: ogni giorno di ogni programma ha serie previste con id tutti diversi e senza pesi', () => {
  for (const p of PROGRAMS) for (const d of p.days) {
    const items = programDayItems(d, (c) => c, 'it', newUuid)
    assert.equal(items.length, d.items.length)
    const ids = items.flatMap((i) => i.rows!.map((r) => r.id))
    assert.equal(new Set(ids).size, ids.length, `${p.id} / ${d.it}`)
    assert.ok(items.every((i) => i.weight === null && i.rows!.every((r) => r.weight === null)), `${p.id} / ${d.it}`)
    // la nota nella lingua giusta, e solo dove c'è
    assert.deepEqual(items.map((i) => i.note), d.items.map((i) => i.note?.it))
  }
})

test('programmi pronti: ogni testo ha anche lo spagnolo (nome, descrizione, giorni, note)', () => {
  for (const p of PROGRAMS) {
    assert.ok(p.es?.name && p.es.description, `${p.id}: nome e descrizione in spagnolo`)
    for (const d of p.days) {
      assert.ok(d.es, `${p.id} / ${d.it}: nome del giorno in spagnolo`)
      for (const i of d.items) if (i.note) assert.ok(i.note.es, `${p.id} / ${d.it} / ${i.catalog}: nota in spagnolo`)
    }
  }
})
