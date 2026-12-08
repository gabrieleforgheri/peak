#!/bin/bash
# Prova le regole dei record (anche per tipo di misura), della progressione, delle serie per muscolo e delle serie previste del piano
# in Swift sugli stessi vettori della versione TypeScript. Anche durata e pausa, record in diretta, riscaldamento, dischi, suoni e
# riscaldamento nelle statistiche dell'allenamento in corso (HEVY fase 1) e il profilo del primo avvio (fase 11).
# Niente simulatore, niente Xcode: solo swiftc, che compila in pochi secondi.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)/check_records
swiftc -O -o "$OUT" Peak/Model/Measure.swift Peak/Model/MaxRanking.swift Peak/Model/RecordRules.swift Peak/Model/PlanItems.swift Peak/Model/SyncRules.swift Peak/Model/Progression.swift Peak/Model/MuscleSets.swift Peak/Model/SessionTable.swift Peak/Model/OneRepMax.swift Peak/Model/ExerciseStats.swift Peak/Model/Statistics.swift Peak/Model/Measurements.swift Peak/Model/BodyVolume.swift Peak/Model/WorkoutTime.swift Peak/Model/LiveRecords.swift Peak/Model/Warmup.swift Peak/Model/PlateNearest.swift Peak/Model/SoundGain.swift Peak/Model/ProfileFacts.swift Peak/Model/LiftComparison.swift scripts/check_records/session.swift scripts/check_records/main.swift scripts/check_records/stats_checks.swift scripts/check_records/live_checks.swift scripts/check_records/profile_checks.swift scripts/check_records/lift_checks.swift
"$OUT" common/fixtures/records.json common/fixtures/progression.json common/fixtures/stats.json common/fixtures/plan.json common/fixtures/records-measure.json common/fixtures/session.json common/fixtures/exercise-stats.json common/strength.json common/fixtures/statistics.json common/fixtures/measurements.json common/fixtures/volume.json common/fixtures/duration.json common/fixtures/live-records.json common/fixtures/warmup.json common/fixtures/plates.json common/fixtures/sound.json common/fixtures/warmup-stats.json common/fixtures/onboarding.json common/fixtures/lift.json
