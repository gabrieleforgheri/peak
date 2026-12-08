// I riassunti degli allenamenti per «Me», Statistiche e Calendario. Si ricalcolano una volta per ogni modifica del modello (come
// `getModel`), non a ogni ridisegno: le pagine leggono `getDigests()` e chiamano le funzioni pure di `@common/statistics.ts`.

import { digestWorkout, type StatsLookup, type WorkoutDigest } from '@common/statistics.ts'
import { getModel } from './store.svelte.ts'

const digests = $derived.by((): WorkoutDigest[] => {
	const m = getModel()
	const lookup: StatsLookup = {
		musclesOf: (id) => m.exById.get(id)?.figure.muscles ?? [],
		groupOf: (id) => m.exById.get(id)?.muscleGroup,
		measureOf: (id) => m.exById.get(id)?.measure,
	}
	// ponytail: durata = fine - inizio; con le pause della fase 1 si passa alla funzione comune di durata
	return m.workouts.filter((w) => !w.isActive).map((w) => digestWorkout({
		id: w.uuid, date: w.dateMs, seconds: w.endedMs ? Math.max(0, (w.endedMs - w.dateMs) / 1000) : 0, volume: w.volume,
		sets: w.sets.map((s) => ({ exercise: s.exercise, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, seconds: s.seconds, distance: s.distance })),
	}, lookup))
})

/** Un riassunto per allenamento concluso (dal più recente, come `Model.workouts`). */
export const getDigests = (): WorkoutDigest[] => digests
