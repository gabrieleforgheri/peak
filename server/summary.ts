// Il riepilogo che yG mostra nell'area personale (/account/peak): ultimo allenamento, numeri dei 30 giorni,
// ultimi record. Stesse regole dell'app: contano solo gli allenamenti conclusi, i record si derivano dalle serie.

import { split, type LiveDoc } from '../common/docs.ts'
import { deriveRecords } from '../common/records.ts'
import { sessionCount, weeklyStreak, workoutSeconds } from '../common/stats.ts'
import { sessionVolume } from '../common/volume.ts'

const DAY = 86_400_000

export interface Summary {
  /** L'unità che l'utente ha scelto in Peak: yG mostra i pesi come li vede lui. */
  unita: 'kg' | 'lb'
  ultimo: { data: string; durataSec: number; volumeKg: number; record: number; nome: string } | null
  trentaGiorni: { sessioni: number; volumeKg: number; record: number; settimane: number }
  /** `secondi`/`distanzaM` solo per i record dei tipi a durata e distanza (pesoKg e rip allora sono 0): assenti per gli altri. */
  ultimiRecord: { esercizio: string; pesoKg: number; rip: number; data: string; auto: boolean; secondi?: number; distanzaM?: number }[]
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
  // il riepilogo conta solo la linea a due braccia: i record a un braccio restano nell'app
  const armOf = new Set(sets.filter((s) => s.singleArm).map((s) => s.uuid))

  const finished = d.workouts.filter((w) => w.data.endedAt).map((w) => ({
    uuid: w.uuid, name: w.data.name, date: Date.parse(w.data.date), ended: Date.parse(w.data.endedAt!), paused: w.data.paused ?? 0,
    pausedAt: w.data.pausedAt ? Date.parse(w.data.pausedAt) : null,
    sets: sets.filter((s) => s.workout === w.uuid),
  })).sort((a, b) => b.date - a.date)
  const stat = finished.map((w) => ({ date: w.date, sets: w.sets.map((s) => ({ exercise: s.exercise, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, singleArm: s.singleArm })) }))

  // il volume usa il peso corporeo del giorno solo per gli esercizi con tipo di misura reps/weighted/assisted (common/volume.ts)
  const weighIns = d.bodyweights.map((b) => ({ date: Date.parse(b.data.date), weight: b.data.weight }))
  const workoutVolume = (w: (typeof stat)[number]) => sessionVolume(w, (e) => measures.get(e), weighIns)

  const all = [...manual.map((r) => ({ ...r, auto: false })), ...auto.map((r) => ({ ...r, auto: true }))].filter((r) => !r.singleArm)
  const last = finished[0]
  const unit = d.settings.find((x) => x.uuid === 'unit')?.data.value
  return {
    unita: unit === 'lb' ? 'lb' : 'kg',
    ultimo: last ? {
      data: new Date(last.date).toISOString(), durataSec: workoutSeconds({ date: last.date, endedAt: last.ended, paused: last.paused, pausedAt: last.pausedAt }, last.ended),
      volumeKg: workoutVolume(stat[0]), record: last.sets.filter((s) => prSets.has(s.uuid) && !armOf.has(s.uuid)).length, nome: last.name,
    } : null,
    trentaGiorni: {
      sessioni: sessionCount(stat, 30, now),
      volumeKg: stat.filter((w) => w.date >= now - 30 * DAY).reduce((v, w) => v + workoutVolume(w), 0),
      record: all.filter((r) => r.date >= now - 30 * DAY).length,
      settimane: weeklyStreak(stat, now),
    },
    ultimiRecord: all.sort((a, b) => b.date - a.date).slice(0, 5)
      .map((r) => ({ esercizio: exName.get(r.exercise)!, pesoKg: r.weight, rip: r.reps, data: new Date(r.date).toISOString(), auto: r.auto,
        ...(sec(r).seconds !== undefined ? { secondi: sec(r).seconds } : {}), ...(sec(r).distance !== undefined ? { distanzaM: sec(r).distance } : {}) })),
  }
}
