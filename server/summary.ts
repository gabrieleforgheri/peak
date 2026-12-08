// The summary that yG shows in the personal area (/account/peak): last workout, numbers of the last 30 days,
// latest records. Same rules as the app: only finished workouts count, records are derived from the sets.

import { split, type LiveDoc } from '../common/docs.ts'
import { deriveRecords } from '../common/records.ts'
import { sessionCount, weeklyStreak, workoutSeconds } from '../common/stats.ts'
import { sessionVolume } from '../common/volume.ts'

const DAY = 86_400_000

export interface Summary {
  /** The unit the user chose in Peak: yG shows the weights the way they see them. */
  unit: 'kg' | 'lb'
  lastWorkout: { date: string; durationSec: number; volumeKg: number; records: number; name: string } | null
  last30Days: { sessions: number; volumeKg: number; records: number; weekStreak: number }
  /** `seconds`/`distanceM` only for records of the duration and distance types (weightKg and reps are then 0): absent for the others. */
  recentRecords: { exercise: string; weightKg: number; reps: number; date: string; auto: boolean; seconds?: number; distanceM?: number }[]
}

const sec = (r: object) => r as { seconds?: number; distance?: number }

export function summarize(docs: Iterable<LiveDoc>, now = Date.now()): Summary {
  const d = split(docs)
  const exName = new Map(d.exercises.map((e) => [e.uuid, e.data.name]))
  const wkIds = new Set(d.workouts.map((w) => w.uuid))
  const manual = d.records.filter((r) => exName.has(r.data.exercise))
    .map((r) => ({ uuid: r.uuid, exercise: r.data.exercise, date: Date.parse(r.data.date), weight: r.data.weight, reps: r.data.reps, singleArm: r.data.singleArm }))
  const sets = d.sets.filter((s) => wkIds.has(s.data.workout)).map((s) => ({
    uuid: s.uuid, exercise: s.data.exercise && exName.has(s.data.exercise) ? s.data.exercise : null, workout: s.data.workout,
    weight: s.data.weight, reps: s.data.reps, isWarmup: s.data.isWarmup, order: s.data.order, createdAt: Date.parse(s.data.createdAt), noRecord: s.data.noRecord, singleArm: s.data.singleArm === true,
    seconds: s.data.seconds, distance: s.data.distance,
  }))
  const measures = new Map(d.exercises.flatMap((e) => (e.data.measure ? [[e.uuid, e.data.measure] as const] : [])))
  const { prSets, auto } = deriveRecords(manual, sets, wkIds, measures)
  // the summary counts only the two-arm line: one-arm records stay in the app
  const armOf = new Set(sets.filter((s) => s.singleArm).map((s) => s.uuid))

  const finished = d.workouts.filter((w) => w.data.endedAt).map((w) => ({
    uuid: w.uuid, name: w.data.name, date: Date.parse(w.data.date), ended: Date.parse(w.data.endedAt!), paused: w.data.paused ?? 0,
    pausedAt: w.data.pausedAt ? Date.parse(w.data.pausedAt) : null,
    sets: sets.filter((s) => s.workout === w.uuid),
  })).sort((a, b) => b.date - a.date)
  const stat = finished.map((w) => ({ date: w.date, sets: w.sets.map((s) => ({ exercise: s.exercise, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, singleArm: s.singleArm })) }))

  // the volume uses the body weight of the day only for exercises measured as reps/weighted/assisted (common/volume.ts)
  const weighIns = d.bodyweights.map((b) => ({ date: Date.parse(b.data.date), weight: b.data.weight }))
  const workoutVolume = (w: (typeof stat)[number]) => sessionVolume(w, (e) => measures.get(e), weighIns)

  const all = [...manual.map((r) => ({ ...r, auto: false })), ...auto.map((r) => ({ ...r, auto: true }))].filter((r) => !r.singleArm)
  const last = finished[0]
  const unit = d.settings.find((x) => x.uuid === 'unit')?.data.value
  return {
    unit: unit === 'lb' ? 'lb' : 'kg',
    lastWorkout: last ? {
      date: new Date(last.date).toISOString(), durationSec: workoutSeconds({ date: last.date, endedAt: last.ended, paused: last.paused, pausedAt: last.pausedAt }, last.ended),
      volumeKg: workoutVolume(stat[0]), records: last.sets.filter((s) => prSets.has(s.uuid) && !armOf.has(s.uuid)).length, name: last.name,
    } : null,
    last30Days: {
      sessions: sessionCount(stat, 30, now),
      volumeKg: stat.filter((w) => w.date >= now - 30 * DAY).reduce((v, w) => v + workoutVolume(w), 0),
      records: all.filter((r) => r.date >= now - 30 * DAY).length,
      weekStreak: weeklyStreak(stat, now),
    },
    recentRecords: all.sort((a, b) => b.date - a.date).slice(0, 5)
      .map((r) => ({ exercise: exName.get(r.exercise)!, weightKg: r.weight, reps: r.reps, date: new Date(r.date).toISOString(), auto: r.auto,
        ...(sec(r).seconds !== undefined ? { seconds: sec(r).seconds } : {}), ...(sec(r).distance !== undefined ? { distanceM: sec(r).distance } : {}) })),
  }
}
