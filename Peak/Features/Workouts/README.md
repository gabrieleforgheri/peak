# Features/Workouts

## Overview
Scheda "Allenamento": elenco sessioni e schede, sessione in corso, aggiunta di serie, riepilogo, editor di schede e programmi.

## Interface
- `WorkoutsListView` (con `MiniStat`): storico, schede, avvio.
- `WorkoutSessionView`: sessione attiva (recupero con `RestTimer`, Live Activity, ponte Watch). Ogni card esercizio mostra sotto l'obiettivo un consiglio di carico («Sali a…» / «Resta a…») solo se `progressionEnabled` e la riga della scheda ha `repsMin`/`repsMax` validi: usa quel range, non quello delle impostazioni.
- `AddSetSheet` (`Mode`), `ExercisePickerSheet`, `FocusPickerSheet`, `MuscleDetailSheet`.
- `WorkoutSummaryView`: riepilogo e medaglie dopo la sessione.
- `TemplateEditorView`, `ProgramEditorView`: `WorkoutTemplate` e `WorkoutProgram`.
- Dipende da [Model](../../Model/README.md) (`Workout`, `Plan`, `Warmup`, `Plates`), [Store](../../Store/README.md) (`RecordService`, `WatchBridge`, `WorkoutActivity`, `HealthService`).

## Invariants
- Le serie si registrano solo con `RecordService.addSet`, lo stesso percorso usato dal Watch.
- Una sessione ha `endedAt == nil` finché è in corso; la lista di oggi è la copia (`planRaw`) della scheda.

## Side Effects
- Scrittura SwiftData; Live Activity, suoni e aptica; messaggi al Watch; scrittura dell'allenamento in Salute alla fine.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
