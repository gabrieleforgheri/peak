import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import type { CatalogEntry } from './catalog.ts'

const read = (f: string) => JSON.parse(readFileSync(new URL(f, import.meta.url), 'utf8'))
const CATALOG = read('./catalog.json') as CatalogEntry[]
const ANIMATIONS = read('./animations.json') as Record<string, string>

test('animazioni: ogni voce esiste nel catalogo e punta a un file GIF ben formato', () => {
  const ids = new Set(CATALOG.map((e) => e.id))
  for (const [id, file] of Object.entries(ANIMATIONS)) {
    assert.ok(ids.has(id), `${id} non è nel catalogo`)
    assert.match(file, /^\d{4}-[A-Za-z0-9]{7}$/, id)
  }
  assert.ok(Object.keys(ANIMATIONS).length >= 200)
})
