import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { liftComparison } from './stats.ts'

test('paragone del peso sollevato con un oggetto (fixture lift.json)', () => {
  const fx = JSON.parse(readFileSync(new URL('./fixtures/lift.json', import.meta.url), 'utf8'))
  for (const c of fx.cases) assert.deepEqual(liftComparison(c.volume), c.expected, String(c.volume))
})
