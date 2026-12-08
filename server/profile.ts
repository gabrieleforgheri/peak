// Profile of a friend (9.4) and comparison with them (9.5). The friend's numbers are computed ONLY on their visible workouts
// (finished, 'friends'): old or private ones do not enter, so the profile shows nothing that could not be shown already.
// The numbers of who asks (in the comparison) are computed on all their finished workouts. The functions are those of
// common/statistics.ts and common/exercise-stats.ts, the same as web and iPhone.

import type { LiveDoc } from '../common/docs.ts'
import type { Measure } from '../common/domain.ts'
import { bestOneRm, personalRecords, type ExSet } from '../common/exercise-stats.ts'
import { comparePeriods, dayKey, digestWorkout, periodRanges, weeklyActivity, type WorkoutDigest } from '../common/statistics.ts'
import { durationOf, lookupOf, plainVolume, personOf, type Lookup } from './feed.ts'
import { activityOf } from './social.ts'
import type { Person, Store } from './store.ts'

export const PERIODS = [7, 30, 90, 365, 0] as const

interface Side { digests: WorkoutDigest[]; lk: Lookup; sets: Map<string, ExSet[]>; exercises: LiveDoc<'exercise'>[]; workouts: number }

/**
 * A user's workouts to show to whoever is looking. `all`: all the finished ones (for who looks at their own numbers);
 * otherwise only those visible to friends and only the exercises that are neither hidden nor archived.
 */
function sideOf(store: Store, owner: number, all: boolean): Side {
  const exercises = store.docsOfKind(owner, 'exercise')
  const lk = lookupOf(all ? exercises.map((e) => ({ ...e, data: { ...e.data, hidden: false, isArchived: false } })) : exercises)
  const workouts = all
    ? store.docsOfKind(owner, 'workout').filter((w) => w.data.endedAt).map((w) => ({ uuid: w.uuid, data: w.data }))
    : store.workoutsOf(owner, 1_000_000)
  const ids = new Set(workouts.map((w) => w.uuid))
  const bySet = new Map<string, LiveDoc<'set'>[]>()
  for (const s of store.docsOfKind(owner, 'set')) if (ids.has(s.data.workout) && s.data.exercise && lk.shown.has(s.data.exercise)) (bySet.get(s.data.workout) ?? bySet.set(s.data.workout, []).get(s.data.workout)!).push(s)
  const sets = new Map<string, ExSet[]>()
  const digests = workouts.map((w) => {
    const mine = bySet.get(w.uuid) ?? []
    const date = Date.parse(w.data.date)
    for (const s of mine) {
      const x = s.data
      const list = sets.get(x.exercise!) ?? sets.set(x.exercise!, []).get(x.exercise!)!
      list.push({ uuid: s.uuid, workout: w.uuid, workoutDate: date, createdAt: Date.parse(x.createdAt), order: x.order, isWarmup: x.isWarmup, noRecord: x.noRecord, weight: x.weight, reps: x.reps, seconds: x.seconds, distance: x.distance })
    }
    return digestWorkout({
      id: w.uuid, date, seconds: durationOf(w.data),
      volume: mine.reduce((v, s) => (s.data.isWarmup ? v : v + plainVolume(s.data, lk.measureOf(s.data.exercise!))), 0),
      sets: mine.map((s) => ({ exercise: s.data.exercise, weight: s.data.weight, reps: s.data.reps, isWarmup: s.data.isWarmup, seconds: s.data.seconds, distance: s.data.distance })),
    }, lk)
  })
  return { digests, lk, sets, exercises, workouts: workouts.length }
}

/** The usernames muted by `me` (setting `mutedFriends`), in lowercase. */
export const mutedBy = (store: Store, me: number): Set<string> => {
  const v = store.setting(me, 'mutedFriends')
  return new Set(Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string').map((x) => x.toLowerCase()) : [])
}

export function profileOf(store: Store, me: number, p: Person, now = Date.now()) {
  const side = sideOf(store, p.id, false)
  const days = side.digests.map((d) => d.date)
  return {
    ...personOf(p),
    // what the league already shows (activityOf): it does not grow
    activity: activityOf(store.live(p.id), now),
    // the numbers of the workouts they chose to show, and the last 12 weeks for the chart
    shared: { workouts: side.workouts, sets: side.digests.reduce((n, d) => n + d.sets, 0), first: days.length ? Math.min(...days) : null, last: days.length ? Math.max(...days) : null },
    weeks: weeklyActivity(side.digests, 12, now),
    muted: mutedBy(store, me).has(p.username.toLowerCase()),
  }
}

const slimRecords = (sets: ExSet[], measure: Measure | undefined) =>
  personalRecords(sets, measure).map((r) => ({ kind: r.kind, value: r.value, weight: r.weight, reps: r.reps, ...(r.seconds !== undefined ? { seconds: r.seconds } : {}), ...(r.distance !== undefined ? { distance: r.distance } : {}) }))

export function compareWith(store: Store, me: Person, friend: Person, days: number, now = Date.now()) {
  const mine = sideOf(store, me.id, true), theirs = sideOf(store, friend.id, false)
  const span = days > 0 ? days : 3650
  const from = periodRanges(span, now).current[0]
  const inPeriod = (sets: ExSet[]) => sets.filter((s) => dayKey(s.workoutDate) >= from)
  // exercises in common: same catalog entry and same measure type (otherwise the numbers do not compare)
  const byCatalog = (side: Side) => {
    const out = new Map<string, { name: string; measure: Measure | undefined; sets: ExSet[] }>()
    for (const e of side.exercises) {
      const sets = inPeriod(side.sets.get(e.uuid) ?? [])
      if (!e.data.catalog || !sets.length || !side.lk.shown.has(e.uuid)) continue
      const cur = out.get(e.data.catalog)
      if (cur && cur.measure === e.data.measure) cur.sets.push(...sets)
      else if (!cur) out.set(e.data.catalog, { name: e.data.name, measure: e.data.measure, sets })
    }
    return out
  }
  const a = byCatalog(mine), b = byCatalog(theirs)
  const exercises = [...a].flatMap(([catalog, x]) => {
    const y = b.get(catalog)
    if (!y || x.measure !== y.measure) return []
    const rx = slimRecords(x.sets, x.measure), ry = slimRecords(y.sets, y.measure)
    const oneRm = { me: bestOneRm(x.sets, x.measure), friend: bestOneRm(y.sets, y.measure) }
    return [{
      catalog, name: x.name, ...(x.measure ? { measure: x.measure } : {}),
      me: { oneRm: oneRm.me, records: rx }, friend: { oneRm: oneRm.friend, records: ry },
      delta: { oneRm: oneRm.me - oneRm.friend, records: Object.fromEntries(rx.flatMap((r) => { const o = ry.find((q) => q.kind === r.kind); return o ? [[r.kind, r.value - o.value]] : [] })) },
      sets: x.sets.length + y.sets.length,
    }]
  }).sort((p, q) => q.sets - p.sets || (p.catalog < q.catalog ? -1 : 1)).slice(0, 100).map(({ sets: _s, ...rest }) => rest)
  return {
    days, with: { ...personOf(friend), shared: theirs.workouts },
    me: comparePeriods(mine.digests, span, now).current, friend: comparePeriods(theirs.digests, span, now).current,
    exercises,
  }
}

