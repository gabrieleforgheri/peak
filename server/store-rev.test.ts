// Due versioni di Peak aprono lo stesso database: `rev` non si ripete e un pull non salta documenti.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { spawn } from 'node:child_process'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { openStore, type WireDoc } from './store.ts'

const doc = (prefix: string, i: number): WireDoc => ({
  kind: 'exercise', uuid: `${prefix}0000000-0000-0000-0000-${String(i).padStart(12, '0')}`, m: 1000 + i, deleted: false,
  data: { name: `E${prefix}${i}`, muscleGroup: 'petto', notes: '', incrementStep: 5, sortIndex: 0, isArchived: false, createdAt: '2026-01-01T00:00:00Z' },
})

test('due store sullo stesso file, scritture e letture alternate: nessuna rev doppia, nessun documento saltato', () => {
  const dir = mkdtempSync(join(tmpdir(), 'peak-rev-'))
  const a = openStore(dir), b = openStore(dir)
  const u = a.upsertUser('sub', 'x@y.it', 'x', 'X').id
  let cursor = 0
  const seen = new Set<string>()
  for (let i = 0; i < 60; i++) {
    const w = i % 2 ? a : b
    const out = w.push(u, [doc('a', i), doc('b', i)])
    assert.equal(out.scartati.length, 0)
    assert.equal(out.rev, a.rev, 'la rev dopo il push è quella del database, uguale per entrambi')
    // un client che legge dall'altro store con il suo cursore
    const r = (i % 3 ? b : a).pull(u, cursor)
    for (const d of r.docs) seen.add(d.uuid)
    cursor = r.rev
  }
  const last = a.pull(u, cursor)
  for (const d of last.docs) seen.add(d.uuid)
  assert.equal(seen.size, 120, 'ogni documento è arrivato al client')
  const revs = (a.db.prepare('SELECT rev FROM docs').all() as { rev: number }[]).map((r) => r.rev)
  assert.equal(new Set(revs).size, revs.length, 'nessuna rev doppia')
  assert.equal(Math.max(...revs), a.rev)
  assert.equal(a.rev, b.rev)
  a.close(); b.close(); rmSync(dir, { recursive: true })
})

test('un secondo processo scrive mentre questo legge: nessuna rev doppia, nessun documento saltato', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'peak-rev-'))
  const store = openStore(dir)
  const u = store.upsertUser('sub', 'x@y.it', 'x', 'X').id
  const child = spawn(process.execPath, [join(import.meta.dirname, 'prova-scrittore.ts'), dir, String(u), '150', 'c'], { stdio: ['ignore', 'inherit', 'inherit'] })
  const done = new Promise<number | null>((ok) => child.on('exit', ok))
  let finished = false
  void done.then(() => { finished = true })
  let cursor = 0, mine = 0
  const seen = new Set<string>()
  const pull = () => { const r = store.pull(u, cursor); for (const d of r.docs) seen.add(d.uuid); cursor = r.rev }
  while (!finished || mine < 150) {
    if (mine < 150) { assert.equal(store.push(u, [doc('d', mine)]).scartati.length, 0); mine++ }
    else await new Promise((r) => setTimeout(r, 5))
    pull()
  }
  assert.equal(await done, 0)
  pull()
  assert.equal(seen.size, 300)
  const revs = (store.db.prepare('SELECT rev FROM docs').all() as { rev: number }[]).map((r) => r.rev)
  assert.equal(new Set(revs).size, 300)
  assert.equal(store.rev, 300)
  store.close(); rmSync(dir, { recursive: true })
})

test('rollback e ritorno: una versione di prima scrive rev più alte del contatore, alla riapertura non si riusano', () => {
  const dir = mkdtempSync(join(tmpdir(), 'peak-rev-'))
  const s = openStore(dir)
  const u = s.upsertUser('sub', 'x@y.it', 'x', 'X').id
  s.push(u, [doc('a', 1), doc('a', 2)])
  const cursor = s.rev // 2: un client è qui
  // il server vecchio (rev in memoria) scrive un documento con rev 50 e non conosce rev_counter
  s.db.prepare("INSERT INTO docs (user_id, kind, uuid, data, m, rev, deleted) VALUES (?, 'exercise', ?, ?, 5, 50, 0)")
    .run(u, doc('e', 1).uuid, JSON.stringify(doc('e', 1).data))
  s.close()
  const again = openStore(dir)
  assert.equal(again.rev, 50, 'il contatore si è portato alla rev più alta')
  const out = again.push(u, [doc('f', 1)])
  assert.equal(out.rev, 51)
  const pulled = again.pull(u, 2)
  assert.equal(pulled.rev, 51)
  assert.ok(pulled.docs.some((d) => d.uuid.toLowerCase() === doc('f', 1).uuid), 'chi aveva il cursore a 2 vede il documento nuovo')
  assert.ok(pulled.docs.some((d) => d.uuid.toLowerCase() === doc('e', 1).uuid), 'e quello del server vecchio')
  assert.equal(cursor, 2)
  again.close(); rmSync(dir, { recursive: true })
})

test('un database che ha già documenti: il contatore parte dalla rev più alta', () => {
  const dir = mkdtempSync(join(tmpdir(), 'peak-rev-'))
  const s = openStore(dir)
  const u = s.upsertUser('sub', 'x@y.it', 'x', 'X').id
  s.push(u, [doc('a', 1)])
  s.db.exec('DROP TABLE rev_counter') // come un database di prima di «Blu e verde»
  s.close()
  const again = openStore(dir)
  assert.equal(again.rev, 1)
  assert.equal(again.push(u, [doc('a', 2)]).rev, 2)
  again.close(); rmSync(dir, { recursive: true })
})
