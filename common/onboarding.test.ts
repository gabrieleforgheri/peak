import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import type { CatalogEntry } from './catalog.ts'
import { MUSCLE_GROUPS, parseDoc } from './docs.ts'
import { cmToFtIn, ftInToCm, HEARD_FROM, HEIGHT_MAX, HEIGHT_MIN, profileMissing, profilePercent, SUGGESTED_MACHINES, SUGGESTED_PRESELECTED } from './onboarding.ts'

const CATALOG = new Map((JSON.parse(readFileSync(new URL('./catalog.json', import.meta.url), 'utf8')) as CatalogEntry[]).map((e) => [e.id, e]))

test('primo avvio: cinque macchinari per gruppo, tutti nel catalogo e del loro gruppo', () => {
  const seen = new Set<string>()
  for (const g of MUSCLE_GROUPS) {
    const ids = SUGGESTED_MACHINES[g]
    assert.equal(ids.length, 5, g)
    assert.ok(SUGGESTED_PRESELECTED <= ids.length)
    for (const id of ids) {
      assert.ok(CATALOG.has(id), `${id} non è nel catalogo`)
      assert.equal(CATALOG.get(id)!.group, g, `${id} non è del gruppo ${g}`)
      assert.ok(!seen.has(id), `${id} è doppio`)
      seen.add(id)
    }
  }
})

// ---- fase 11 ----
const fx = JSON.parse(readFileSync(new URL('./fixtures/onboarding.json', import.meta.url), 'utf8'))

test('fase 11: id di «come ci hai conosciuto» e limiti dell\'altezza come nella fixture', () => {
  assert.deepEqual([...HEARD_FROM], fx.heardFrom)
  assert.deepEqual([HEIGHT_MIN, HEIGHT_MAX], [fx.height.min, fx.height.max])
})

test('fase 11: altezza in cm <-> piedi e pollici (fixture)', () => {
  for (const h of fx.heights) assert.deepEqual(cmToFtIn(h.cm), { ft: h.ft, inch: h.inch }, `${h.cm} cm`)
  for (const h of fx.ftInToCm) assert.equal(ftInToCm(h.ft, h.inch), h.cm, `${h.ft}'${h.inch}"`)
  // ogni misura in pollici passa dai cm interi e torna uguale
  for (let ft = 3; ft <= 7; ft++) for (let inch = 0; inch < 12; inch++) assert.deepEqual(cmToFtIn(ftInToCm(ft, inch)), { ft, inch })
})

test('fase 11: completezza del profilo (fixture)', () => {
  for (const c of fx.profile) {
    assert.deepEqual(profileMissing(c), c.missing, c.name)
    assert.equal(profilePercent(c), c.percent, c.name)
  }
})

test('fase 11: parseDoc accetta altezza, heardFrom e lettera chiusa; rifiuta il resto', () => {
  const ok = (k: string, v: unknown) => 'data' in parseDoc('setting', k, { value: v })
  assert.ok(ok('height', 0) && ok('height', 180) && ok('height', HEIGHT_MIN) && ok('height', HEIGHT_MAX))
  assert.ok(!ok('height', 49) && !ok('height', 261) && !ok('height', 180.5) && !ok('height', '180'))
  assert.ok(ok('heardFrom', '') && HEARD_FROM.every((id) => ok('heardFrom', id)))
  assert.ok(!ok('heardFrom', 'tv') && !ok('heardFrom', null) && !ok('heardFrom', 1))
  assert.ok(ok('welcomeLetterClosed', true) && !ok('welcomeLetterClosed', 'si'))
})
