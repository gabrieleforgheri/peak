// The workouts a friend chose to show (visibility 'friends'): feed, detail, profile, comparison.
// Rules, all evaluated at every request (never cached):
//  - only a workout that is finished, alive and with `visibility: 'friends'` gets out, and only to friends of who did it (or to them);
//  - the fields that get out are listed one by one here: never a spread of a document;
//  - never out: program/exercise/`today` notes, rest, rpe, time of the sets, heart rate, kcal, body weight (the volume is
//    weight x reps, never with body weight), sex, year of birth, hidden or archived exercises, progress photos.
//    The only free text is the workout description (`note`), which the author writes to be read.
// ponytail: the detail reads the author's archive again (the records are needed); the feed reads only sets and exercises
// of the workouts of the page. A cache per user if the users become hundreds.

import { normUuid, split, type ExerciseDoc, type LiveDoc, type WorkoutDoc } from '../common/docs.ts'
import type { Measure } from '../common/domain.ts'
import type { Muscle } from '../common/muscle-info.ts'
import { deriveRecords } from '../common/records.ts'
import { digestWorkout, type StatsLookup } from '../common/statistics.ts'
import { CATALOG } from './catalog.ts'
import type { Person, Store } from './store.ts'

export const FEED_PAGE = 20
const CATALOG_BY_ID = new Map(CATALOG.map((e) => [e.id, e]))

/** The exercises that can be shown: not archived, not hidden (the same rule as social.ts). */
export const shown = (e: LiveDoc<'exercise'>): boolean => !e.data.isArchived && !e.data.hidden

/** The muscles of an exercise: those of the catalog entry, or its own if it is custom. */
export const musclesOfExercise = (e: ExerciseDoc): readonly Muscle[] => (e.catalog ? CATALOG_BY_ID.get(e.catalog)?.muscles ?? [] : e.muscles)

export interface Lookup extends StatsLookup {
  shown: Map<string, LiveDoc<'exercise'>>
}
export function lookupOf(exercises: LiveDoc<'exercise'>[]): Lookup {
  const visible = new Map(exercises.filter(shown).map((e) => [e.uuid, e]))
  return {
    shown: visible,
    musclesOf: (id) => { const e = visible.get(id); return e ? musclesOfExercise(e.data) : [] },
    groupOf: (id) => visible.get(id)?.data.muscleGroup,
    measureOf: (id) => visible.get(id)?.data.measure,
  }
}

/**
 * Duration in seconds: end minus start, minus the pauses if the document declares them. 0 if unknown.
 * ponytail: to be replaced by the common duration function (common/stats.ts) when it arrives.
 */
export function durationOf(w: WorkoutDoc): number {
  const paused = (w as { paused?: unknown }).paused
  const end = w.endedAt ? Date.parse(w.endedAt) : NaN
  return Math.max(0, Math.round((end - Date.parse(w.date)) / 1000) - (typeof paused === 'number' ? paused : 0)) || 0
}

/**
 * The load lifted that can be shown: weight x reps for the types where the weight is a load (weight and reps, added weight).
 * Never (body + added) nor (body - assistance): they would give the body weight away.
 */
export const plainVolume = (s: { weight: number; reps: number }, measure: Measure | undefined): number =>
  measure === undefined || measure === 'weighted' ? s.weight * s.reps : 0

export const personOf = (p: Person) => ({ id: p.id, username: p.username, name: p.name })

// ---- cursor --------------------------------------------------------------------------------------------

export interface Cursor { date: string; owner: number; uuid: string }
export const encodeCursor = (c: Cursor): string => Buffer.from(JSON.stringify([c.date, c.owner, c.uuid])).toString('base64url')
/** `null` if it is not a valid cursor (the request starts from the beginning only if it is missing, not if it is broken: the route answers 400). */
export function decodeCursor(text: string): Cursor | null {
  try {
    const [date, owner, uuid] = JSON.parse(Buffer.from(text, 'base64url').toString('utf8')) as unknown[]
    if (typeof date !== 'string' || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(date) || !Number.isInteger(owner) || (owner as number) < 1) return null
    const id = normUuid(uuid)
    return id ? { date, owner: owner as number, uuid: id } : null
  } catch { return null }
}

// ---- list ----------------------------------------------------------------------------------------------

export interface FeedItem {
  owner: { id: number; username: string; name: string }
  uuid: string; name: string; note?: string; date: string; endedAt: string
  /** Duration in seconds. */
  seconds: number
  /** Working sets (warm-up excluded) and load lifted in kg x reps. */
  sets: number; volume: number
  /** The first three exercises in the order they were done, and how many more there are. */
  exercises: { catalog: string; name: string }[]; more: number
  /** The sha256 of the photos (up to 3): read from `GET /api/friends/<id>/workouts/<uuid>/photos/<sha>`. */
  photos: string[]
  /** The likes (only from friends of the owner) and the number of comments. */
  likes: { n: number; me: boolean }; commentCount: number
}

type Social = ReturnType<Store['socialOf']> extends Map<string, infer V> ? V : never
const NO_SOCIAL: Social = { likes: { n: 0, me: false, recent: [] }, comments: 0 }

const byOrder = (a: LiveDoc<'set'>, b: LiveDoc<'set'>) => a.data.order - b.data.order || (a.uuid < b.uuid ? -1 : 1)

/** The sets shown of a workout: visible exercise, in order. */
export function shownSets(sets: LiveDoc<'set'>[], lk: Lookup): LiveDoc<'set'>[] {
  return sets.filter((s) => s.data.exercise !== null && lk.shown.has(s.data.exercise)).sort(byOrder)
}

export function feedItem(owner: Person, uuid: string, w: WorkoutDoc, sets: LiveDoc<'set'>[], lk: Lookup, social: Social = NO_SOCIAL): FeedItem {
  const mine = shownSets(sets, lk)
  const work = mine.filter((s) => !s.data.isWarmup)
  const order: string[] = []
  for (const s of mine) if (!order.includes(s.data.exercise!)) order.push(s.data.exercise!)
  const item: FeedItem = {
    owner: personOf(owner), uuid, name: w.name, date: w.date, endedAt: w.endedAt!, seconds: durationOf(w),
    sets: work.length, volume: work.reduce((v, s) => v + plainVolume(s.data, lk.measureOf(s.data.exercise!)), 0),
    exercises: order.slice(0, 3).map((id) => { const e = lk.shown.get(id)!.data; return { catalog: e.catalog, name: e.name } }),
    more: Math.max(0, order.length - 3), photos: w.photos ?? [],
    likes: { n: social.likes.n, me: social.likes.me }, commentCount: social.comments,
  }
  if (w.note) item.note = w.note
  return item
}

/**
 * A page of visible workouts of the `owners` (already checked as friends of who asks: that is up to the caller), newest first.
 * `next` is the cursor for the next page, or null if there is none.
 */
export function feedPage(store: Store, viewer: number, owners: Person[], cursor: Cursor | null): { items: FeedItem[]; next: string | null } {
  const rows = owners.flatMap((o) => store.workoutsOf(o.id, FEED_PAGE + 1, cursor ?? undefined).map((r) => ({ o, ...r })))
  rows.sort((a, b) => (a.data.date < b.data.date ? 1 : a.data.date > b.data.date ? -1 : b.o.id - a.o.id || (a.uuid < b.uuid ? 1 : -1)))
  const page = rows.slice(0, FEED_PAGE)
  const lookups = new Map<number, Lookup>()
  const socials = new Map<number, ReturnType<Store['socialOf']>>()
  const items = page.map(({ o, uuid, data }) => {
    const lk = lookups.get(o.id) ?? lookups.set(o.id, lookupOf(store.docsOfKind(o.id, 'exercise'))).get(o.id)!
    const soc = socials.get(o.id) ?? socials.set(o.id, store.socialOf(o.id, viewer, page.filter((r) => r.o.id === o.id).map((r) => r.uuid))).get(o.id)!
    return feedItem(o, uuid, data, store.setsOfWorkout(o.id, uuid), lk, soc.get(uuid))
  })
  const last = page[page.length - 1]
  return { items, next: rows.length > FEED_PAGE && last ? encodeCursor({ date: last.data.date, owner: last.o.id, uuid: last.uuid }) : null }
}


// ---- detail of a workout --------------------------------------------------------------------------------

export interface DetailSet { weight: number; reps: number; warmup?: true; type?: string; seconds?: number; distance?: number; singleArm?: true; record?: true }
export interface DetailExercise { catalog: string; name: string; group: string; measure?: Measure; muscles: readonly Muscle[]; sets: DetailSet[] }
/** What is needed to copy the workout as a program: exercise, sets and reps, never weights, notes or rests. */
export interface CopyRow { catalog: string; name: string; group: string; measure?: Measure; muscles?: readonly Muscle[]; sets: number; repsMin: number; repsMax: number }
export interface DetailComment { id: number; user: { id: number; username: string; name: string }; text: string; date: number; mine: boolean; canDelete: boolean }
export interface Detail extends FeedItem {
  /** The last people who liked it (at most 3). */
  recentLikes: { username: string; name: string }[]
  comments: DetailComment[]
  exercises: DetailExercise[]
  /** Sets per muscle (1 to the main one, half to the secondary ones) and per group, warm-up excluded. */
  muscles: Record<string, number>; groups: Record<string, number>
  /** The records broken in this workout. */
  records: { catalog: string; name: string; weight: number; reps: number; seconds?: number; distance?: number }[]
  copy: { name: string; rows: CopyRow[] }
}

export function workoutDetail(store: Store, viewer: number, owner: Person, uuid: string, w: WorkoutDoc): Detail {
  const d = split(store.live(owner.id))
  const lk = lookupOf(d.exercises)
  const measures = new Map(d.exercises.flatMap((e) => (e.data.measure ? [[e.uuid, e.data.measure] as const] : [])))
  const liveWk = new Set(d.workouts.map((x) => x.uuid))
  const { prSets } = deriveRecords(
    d.records.map((r) => ({ uuid: r.uuid, exercise: r.data.exercise, date: Date.parse(r.data.date), weight: r.data.weight, reps: r.data.reps, singleArm: r.data.singleArm === true })),
    d.sets.map((s) => ({ uuid: s.uuid, exercise: s.data.exercise, workout: s.data.workout, weight: s.data.weight, reps: s.data.reps, isWarmup: s.data.isWarmup, order: s.data.order, createdAt: Date.parse(s.data.createdAt), noRecord: s.data.noRecord, singleArm: s.data.singleArm, seconds: s.data.seconds, distance: s.data.distance })),
    liveWk, measures,
  )
  const mine = shownSets(d.sets.filter((s) => s.data.workout === uuid), lk)
  const byId = new Map<string, DetailExercise>()
  const records: Detail['records'] = []
  for (const s of mine) {
    const e = lk.shown.get(s.data.exercise!)!.data
    let ex = byId.get(s.data.exercise!)
    if (!ex) {
      ex = { catalog: e.catalog, name: e.name, group: e.muscleGroup, ...(e.measure ? { measure: e.measure } : {}), muscles: musclesOfExercise(e), sets: [] }
      byId.set(s.data.exercise!, ex)
    }
    const x = s.data
    const pr = prSets.has(s.uuid) && !x.isWarmup
    ex.sets.push({
      weight: x.weight, reps: x.reps, ...(x.isWarmup ? { warmup: true as const } : {}), ...(x.type ? { type: x.type } : {}),
      ...(x.seconds !== undefined ? { seconds: x.seconds } : {}), ...(x.distance !== undefined ? { distance: x.distance } : {}),
      ...(x.singleArm ? { singleArm: true as const } : {}), ...(pr ? { record: true as const } : {}),
    })
    if (pr) records.push({ catalog: e.catalog, name: e.name, weight: x.weight, reps: x.reps, ...(x.seconds !== undefined ? { seconds: x.seconds } : {}), ...(x.distance !== undefined ? { distance: x.distance } : {}) })
  }
  const exercises = [...byId.values()]
  const work = mine.filter((s) => !s.data.isWarmup)
  const digest = digestWorkout({
    id: uuid, date: Date.parse(w.date), seconds: durationOf(w), volume: 0,
    sets: work.map((s) => ({ exercise: s.data.exercise, weight: s.data.weight, reps: s.data.reps, isWarmup: false })),
  }, lk)
  const rows: CopyRow[] = exercises.map((e) => {
    const reps = e.sets.filter((s) => !s.warmup).map((s) => s.reps).filter((r) => r > 0)
    const n = e.sets.filter((s) => !s.warmup).length
    return {
      catalog: e.catalog, name: e.name, group: e.group, ...(e.measure ? { measure: e.measure } : {}), ...(e.catalog ? {} : { muscles: e.muscles }),
      sets: Math.min(20, n), repsMin: reps.length ? Math.min(100, ...reps) : 0, repsMax: reps.length ? Math.min(100, Math.max(...reps)) : 0,
    }
  })
  const social = store.socialOf(owner.id, viewer, [uuid]).get(uuid)
  return {
    ...feedItem(owner, uuid, w, d.sets.filter((s) => s.data.workout === uuid), lk, social),
    recentLikes: social?.likes.recent ?? [], comments: store.commentsOf(owner.id, uuid, viewer),
    exercises, muscles: digest.muscles, groups: digest.groups, records, copy: { name: w.name, rows },
  }
}
