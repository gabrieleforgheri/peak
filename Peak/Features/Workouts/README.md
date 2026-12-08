# Features/Workouts

## Overview
Scheda "Allenamento": elenco sessioni e schede, sessione in corso, aggiunta di serie, riepilogo, editor di schede e programmi.

## Interface
- `WorkoutsListView` (con `MiniStat`): storico, schede, avvio.
- `WorkoutSessionView`: sessione attiva (recupero con `RestTimer`, Live Activity, ponte Watch). Tocco sulla durata della testata -> `WorkoutTimeSheet` (inizio, durata, pausa; HEVY 1.14); menu in alto: pausa e «Impostazioni allenamento» (apre `TrainingSettingsView`, 1.17); menu dell'esercizio: «Aggiungi riscaldamento» -> `WarmupSheet` (1.10) e unita' dell'esercizio (1.17); tasto «Dischi» sopra la tastiera di un peso -> `PlatesSheet` (sbarra, dischi, carico piu' vicino; 1.11). Record in diretta (1.15): `RecordService.liveRecords` a ogni serie nuova, striscia in alto e medaglione al posto del numero; la prima volta di un esercizio non si festeggia. Schermo acceso con `keepAwake`. I fogli nuovi stanno in `SessionToolSheets.swift`. Ogni card esercizio mostra sotto l'obiettivo un consiglio di carico («Sali a…» / «Resta a…») solo se `progressionEnabled` e la riga della scheda ha `repsMin`/`repsMax` validi: usa quel range, non quello delle impostazioni.
- `AddSetSheet` (`Mode`), `ExercisePickerSheet`, `FocusPickerSheet`, `MuscleDetailSheet`.
- `WorkoutDestination`: dove porta il tocco su un allenamento, deciso all'apertura: la sessione se è in corso, `WorkoutDetailView` (lettura e menu, HEVY 4.3-4.4) se è concluso.
- `SaveWorkoutView`: dopo «Termina» l'allenamento si chiude solo con «Salva» (7.1); per uno concluso è «Modifica i dettagli». `WorkoutPhotosRow`: fino a 3 foto. `WorkoutFacts.swift`: muscoli in percentuale, serie migliore, scheda da condividere.
- `WorkoutSummaryView`: riepilogo dopo la sessione: «Il tuo N° allenamento», schede da scorrere (record, ultimi 7 giorni, muscoli, esercizi, peso sollevato) ognuna condivisibile con `ShareImageSheet`, settimana e medaglie. Come `web/src/pages/Summary.svelte`.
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
