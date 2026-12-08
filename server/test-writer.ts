// Used by store-rev.test.ts: a separate process writing to the same database (like the second version of blue and green).
// Usage: node server/test-writer.ts <data folder> <user id> <count> <uuid prefix>
import { openStore } from './store.ts'

const [dir, user, count, prefix] = process.argv.slice(2)
const store = openStore(dir)
for (let i = 0; i < Number(count); i++) {
  const uuid = `${prefix}0000000-0000-0000-0000-${String(i).padStart(12, '0')}`
  const r = store.push(Number(user), [{ kind: 'exercise', uuid, m: Date.now() + i, deleted: false, data: {
    name: `E${prefix}${i}`, muscleGroup: 'petto', notes: '', incrementStep: 5, sortIndex: 0, isArchived: false, createdAt: '2026-01-01T00:00:00Z',
  } }])
  if (r.dropped.length) throw new Error(JSON.stringify(r.dropped))
}
store.close()
