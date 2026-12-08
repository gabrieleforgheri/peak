#!/bin/bash
# Prova le regole dei record (anche per tipo di misura), della progressione, delle serie per muscolo e delle serie previste del piano
# in Swift sugli stessi vettori della versione TypeScript.
# Niente simulatore, niente Xcode: solo swiftc, che compila in pochi secondi.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$(mktemp -d)/check_records
swiftc -O -o "$OUT" Peak/Model/Measure.swift Peak/Model/MaxRanking.swift Peak/Model/RecordRules.swift Peak/Model/PlanItems.swift Peak/Model/SyncRules.swift Peak/Model/Progression.swift Peak/Model/MuscleSets.swift Peak/Model/SessionTable.swift scripts/check_records/session.swift scripts/check_records/main.swift
"$OUT" common/fixtures/records.json common/fixtures/progression.json common/fixtures/stats.json common/fixtures/plan.json common/fixtures/records-measure.json common/fixtures/session.json
