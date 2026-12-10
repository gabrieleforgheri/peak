import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { stillWorkingAt, stillWorkingDue } from './still-working.ts'

const fx = JSON.parse(readFileSync(new URL('./fixtures/still-working.json', import.meta.url), 'utf8')) as { cases: { name: string; last: number; snoozedUntil: number; now: number; at: number; due: boolean }[] }

test('«stai ancora allenandoti?»: quando chiedere', () => {
  for (const c of fx.cases) {
    assert.equal(stillWorkingAt(c.last, c.snoozedUntil), c.at, c.name)
    assert.equal(stillWorkingDue(c.now, c.last, c.snoozedUntil), c.due, c.name)
  }
})
