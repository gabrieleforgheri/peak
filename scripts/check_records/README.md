# check_records

## Overview
Eseguibile Swift a riga di comando (`main.swift`) che applica i vettori di prova condivisi `common/fixtures/records.json` alla regola dei record in Swift e `common/fixtures/progression.json` alla doppia progressione (`Progression.next`), senza simulatore né Xcode. Non è un target di `project.yml`: lo compila `scripts/check_records.sh` con `swiftc`, insieme a `Peak/Model/MaxRanking.swift`, `RecordRules.swift` e `Progression.swift`.

## Interface
- `main.swift` (script): argomenti opzionali = percorso del JSON dei record (default `common/fixtures/records.json`) e di quello della progressione (default `common/fixtures/progression.json`).
- Tipo `Vector` (`name`, `workouts`, `manual`, `sets`, `pr`), decodificato dal JSON.
- Usa `RecordRules.personalRecordSets(manual:sets:)`, `RecordRules.ManualRecord`, `RecordRules.SetEntry` (da `Peak/Model/`).
- `profile_checks.swift`: `common/fixtures/onboarding.json` su `ProfileFacts` (primo avvio, fase 11).
- `lift_checks.swift`: `lift.json` su `LiftComparison` e `muscles-edit.json` su `MuscleEdit` (principale e secondari, 6.7).
- `coach_checks.swift`: `program-days.json`, `programs-save.json`, `reports.json` e `coach.json` (con `common/catalog.json`) su `Plan`, `ReadyPrograms`, `Reports` e `Coach`.
- Lanciato da [scripts](../README.md) tramite `check_records.sh`.

## Invariants
- Gli stessi vettori verificano anche la versione TypeScript della regola: i due lati devono dare gli stessi UUID di record.
- Considera solo le serie di allenamenti elencati in `workouts` (vivi) e confronta gli insiemi ordinati.
- Per la progressione confronta `{weight, reps, up}` (o assenza di consiglio) con `expected`.
- Codice di uscita 0 solo se tutti i vettori passano, 1 altrimenti.
- Può compilare solo se `RecordRules`, `MaxRanking` e `Progression` non dipendono da altro che da Foundation e da sé stessi.

## Side Effects
- Legge il file JSON e stampa su stdout. Non scrive nulla; la compilazione dell'eseguibile avviene in una cartella temporanea creata da `check_records.sh`.

## Verification
- Run: `scripts/check_records.sh` (solo swiftc, nessun xcodebuild né simulatore).
