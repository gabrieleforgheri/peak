// What a friend can see of you: maxes, programs and leaderboard. Everything comes from the documents, on the spot:
// no event tables. Exercises and programs that are hidden, archived or deleted never leave from here.
// ponytail: the user's whole archive is read again at every request; a cache per user if the users become hundreds.

import { limbsOf, lineArm, oneRepMaxFor } from '../common/domain.ts'
import { split, type LiveDoc } from '../common/docs.ts'
import { weeklyStreak } from '../common/stats.ts'
import { bodyWeightOn, volumeOf } from '../common/volume.ts'

/** The best of an exercise: the highest estimated 1RM among real sets and maxes written by hand. */
export interface Best { oneRm: number; weight: number; reps: number; date: number }
/** The best with the workout it comes from (only if it is a real set): for the leaderboard, never for the profile. */
type BestAt = Best & { workout?: string }
export interface SharedMax extends Best { catalog: string; name: string }
export interface SharedRow { catalog: string; name: string; sets: number; repsMin: number; repsMax: number }
export interface SharedTemplate { uuid: string; name: string; rows: SharedRow[] }
export interface Shared { maxes: SharedMax[]; templates: SharedTemplate[] }

const better = (a: BestAt | undefined, b: BestAt): BestAt => (!a || b.oneRm > a.oneRm ? b : a)

/** For each live exercise, its best. Sets count only if valid (not warm-up, not excluded, existing workout). */
function bestPerExercise(docs: LiveDoc[], since = 0): { d: ReturnType<typeof split>; best: Map<string, BestAt> } {
  const d = split(docs)
  const liveWk = new Set(d.workouts.map((w) => w.uuid))
  const best = new Map<string, BestAt>()
  // the estimated 1RM exists only for weight x reps and added weight x reps: the other measure types stay out of the leaderboards
  const measures = new Map(d.exercises.map((e) => [e.uuid, e.data.measure]))
  const add = (exercise: string | null, weight: number, reps: number, date: number, workout?: string) => {
    const oneRm = oneRepMaxFor(measures.get(exercise ?? ''), weight, reps)
    if (exercise && oneRm > 0 && date >= since) best.set(exercise, better(best.get(exercise), { oneRm, weight, reps, date, ...(workout ? { workout } : {}) }))
  }
  // the "one arm" line stays out; it matters only where the machine is done both ways (see lineArm)
  const limbs = new Map(d.exercises.map((e) => [e.uuid, limbsOf(e.data)]))
  const oneLine = (exercise: string | null, singleArm: boolean) => lineArm(limbs.get(exercise ?? '') ?? 'both', singleArm)
  for (const r of d.records) if (!oneLine(r.data.exercise, r.data.singleArm)) add(r.data.exercise, r.data.weight, r.data.reps, Date.parse(r.data.date))
  for (const s of d.sets) {
    const x = s.data
    if (x.isWarmup || x.noRecord || oneLine(x.exercise, x.singleArm) || !liveWk.has(x.workout)) continue
    add(x.exercise, x.weight, x.reps, Date.parse(x.createdAt), x.workout)
  }
  return { d, best }
}

/** The exercises that can be shown: not archived, not hidden. */
const shown = (e: LiveDoc<'exercise'>) => !e.data.isArchived && !e.data.hidden

/** The best per catalog entry (among several exercises with the same id the highest wins). Only linked and visible exercises. */
export function bestByCatalog(docs: LiveDoc[], since = 0): Map<string, SharedMax> {
  return new Map([...bestByCatalogAt(docs, since)].map(([k, { workout: _w, ...rest }]) => [k, rest]))
}

/** Like `bestByCatalog`, with the uuid of the workout of the best (absent if it comes from a max written by hand). */
export function bestByCatalogAt(docs: LiveDoc[], since = 0): Map<string, SharedMax & { workout?: string }> {
  const { d, best } = bestPerExercise(docs, since)
  const out = new Map<string, SharedMax & { workout?: string }>()
  for (const e of d.exercises) {
    const b = best.get(e.uuid)
    if (!b || !e.data.catalog || !shown(e)) continue
    const prev = out.get(e.data.catalog)
    if (!prev || b.oneRm > prev.oneRm) out.set(e.data.catalog, { ...b, catalog: e.data.catalog, name: e.data.name })
  }
  return out
}

/** The profile a friend sees: maxes (custom exercises too) and visible programs, without the weights. */
export function sharedView(docs: LiveDoc[]): Shared {
  const { d, best } = bestPerExercise(docs)
  const visible = new Map(d.exercises.filter(shown).map((e) => [e.uuid, e]))
  const maxes: SharedMax[] = []
  for (const [uuid, e] of visible) {
    const b = best.get(uuid)
    if (b) maxes.push({ oneRm: b.oneRm, weight: b.weight, reps: b.reps, date: b.date, catalog: e.data.catalog, name: e.data.name })
  }
  maxes.sort((a, b) => b.date - a.date)
  const templates: SharedTemplate[] = d.templates
    .filter((t) => !t.data.hidden)
    .sort((a, b) => a.data.sortIndex - b.data.sortIndex)
    .map((t) => ({
      uuid: t.uuid, name: t.data.name,
      rows: t.data.items.flatMap((i) => {
        const e = visible.get(i.exercise)
        return e ? [{ catalog: e.data.catalog, name: e.data.name, sets: i.sets, repsMin: i.repsMin, repsMax: i.repsMax }] : []
      }),
    }))
  return { maxes, templates }
}

/** How you are training: for the league among friends. Only finished workouts, warm-up excluded. */
export interface Activity { volume30: number; sessions30: number; streak: number; last: number | null }

export function activityOf(docs: LiveDoc[], now = Date.now()): Activity {
  const d = split(docs)
  const perWorkout = new Map<string, number>()
  // the sets of hidden or archived exercises do not get out: the volume must not give them away
  const visible = new Set(d.exercises.filter(shown).map((e) => e.uuid))
  // body weight enters the volume as in the app (common/volume.ts) but stays here: friends only get the total
  const weighIns = d.bodyweights.map((b) => ({ date: Date.parse(b.data.date), weight: b.data.weight }))
  const measures = new Map(d.exercises.map((e) => [e.uuid, e.data.measure]))
  const bodyOf = new Map(d.workouts.map((w) => [w.uuid, bodyWeightOn(weighIns, Date.parse(w.data.date))]))
  for (const s of d.sets) {
    if (s.data.isWarmup || !visible.has(s.data.exercise ?? '')) continue
    const kg = volumeOf(s.data, measures.get(s.data.exercise!), bodyOf.get(s.data.workout) ?? null)
    perWorkout.set(s.data.workout, (perWorkout.get(s.data.workout) ?? 0) + kg)
  }
  const done = d.workouts.filter((w) => w.data.endedAt).map((w) => ({ uuid: w.uuid, date: Date.parse(w.data.date) }))
  const recent = done.filter((w) => w.date >= now - 30 * 86_400_000)
  return {
    volume30: recent.reduce((v, w) => v + (perWorkout.get(w.uuid) ?? 0), 0),
    sessions30: recent.length,
    streak: weeklyStreak(done, now),
    last: done.reduce<number | null>((a, w) => (a === null || w.date > a ? w.date : a), null),
  }
}

/** `?period=` of the leaderboards: days (7, 30, 90, 365) or 0 = always (also if missing). Returns the moment to count from, `null` if not valid. */
export function sinceOf(period: string | null, now = Date.now()): number | null {
  if (period === null || period === '') return 0
  const days = Number(period)
  return [0, 7, 30, 90, 365].includes(days) ? (days === 0 ? 0 : now - days * 86_400_000) : null
}
