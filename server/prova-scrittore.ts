// Usato da store-rev.test.ts: un processo a parte che scrive nello stesso database (come la seconda versione di «Blu e verde»).
// Uso: node server/prova-scrittore.ts <cartella dati> <id utente> <quanti> <prefisso uuid>
import { openStore } from './store.ts'

const [dir, user, count, prefix] = process.argv.slice(2)
const store = openStore(dir)
for (let i = 0; i < Number(count); i++) {
  const uuid = `${prefix}0000000-0000-0000-0000-${String(i).padStart(12, '0')}`
  const r = store.push(Number(user), [{ kind: 'exercise', uuid, m: Date.now() + i, deleted: false, data: {
    name: `E${prefix}${i}`, muscleGroup: 'petto', notes: '', incrementStep: 5, sortIndex: 0, isArchived: false, createdAt: '2026-01-01T00:00:00Z',
  } }])
  if (r.scartati.length) throw new Error(JSON.stringify(r.scartati))
}
store.close()
