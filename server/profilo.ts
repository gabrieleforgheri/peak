// Profilo di un amico (9.4) e confronto con lui (9.5). I numeri dell'amico si calcolano SOLO sui suoi allenamenti visibili
// (finiti, 'friends'): quelli vecchi o privati non entrano, quindi il profilo non mostra niente che non sia già mostrabile.
// I numeri di chi chiede (nel confronto) si calcolano su tutti i suoi allenamenti finiti. Si usano le funzioni di
// common/statistics.ts e common/exercise-stats.ts, le stesse di web e iPhone.

import type { LiveDoc } from '../common/docs.ts'
import type { ExSet } from '../common/exercise-stats.ts'
import { digestWorkout, weeklyActivity, type WorkoutDigest } from '../common/statistics.ts'
import { durationOf, lookupOf, plainVolume, personOf, type Lookup } from './feed.ts'
import { activityOf } from './social.ts'
import type { Person, Store } from './store.ts'


interface Side { digests: WorkoutDigest[]; lk: Lookup; sets: Map<string, ExSet[]>; exercises: LiveDoc<'exercise'>[]; workouts: number }

/**
 * Gli allenamenti di un utente da mostrare a chi li guarda. `all`: tutti i finiti (per chi guarda i propri numeri);
 * altrimenti solo i visibili agli amici e solo gli esercizi non nascosti né archiviati.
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

/** Gli username silenziati da `me` (impostazione `mutedFriends`), in minuscolo. */
export const mutedBy = (store: Store, me: number): Set<string> => {
  const v = store.setting(me, 'mutedFriends')
  return new Set(Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string').map((x) => x.toLowerCase()) : [])
}

export function profileOf(store: Store, me: number, p: Person, now = Date.now()) {
  const side = sideOf(store, p.id, false)
  const days = side.digests.map((d) => d.date)
  return {
    ...personOf(p),
    // quello che la lega mostra già (activityOf): non cresce
    activity: activityOf(store.live(p.id), now),
    // i numeri degli allenamenti che ha scelto di mostrare, e le ultime 12 settimane per il grafico
    shared: { workouts: side.workouts, sets: side.digests.reduce((n, d) => n + d.sets, 0), first: days.length ? Math.min(...days) : null, last: days.length ? Math.max(...days) : null },
    weeks: weeklyActivity(side.digests, 12, now),
    muted: mutedBy(store, me).has(p.username.toLowerCase()),
  }
}
