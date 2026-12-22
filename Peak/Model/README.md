# Model

## Overview
Modello dati SwiftData e regole di dominio pure (record, medaglie, progressione, dischi, riscaldamento). Gran parte della logica ha un gemello web in `common/domain.ts`.

## Interface
- `@Model`: `Exercise`, `MaxRecord`, `Workout`, `WorkoutSet`, `BodyWeightEntry`, `WorkoutTemplate`, `WorkoutProgram`.
- Tipi di supporto: `MuscleGroup`, `TemplateItem`/`TemplateItems`, `PlanSet`, `Plan`, `Programs`, `TemplateIcon`, `Catalog`/`CatalogEntry`, `MuscleEdit` (principale e secondari, gemella di `withPrimary`/`withSecondary` in common/muscles.ts).
- `Progression.next` restituisce `Suggestion(weight, reps, up)`: `up` = si sale di carico, altrimenti si resta; mai un calo. Vettori condivisi in `common/fixtures/progression.json`.
- `ProfileFacts` (fase 11): `heardFrom`, `heightRange`, `feetInches`/`centimeters`, `missing`/`percent` del profilo; gemella di `common/onboarding.ts`, fixture `common/fixtures/onboarding.json`.
- Fasi 6, 7 e 10 (solo Foundation, gemelle di `programs.ts`, `reports.ts` e `coach.ts` in `common/`): `ReadyProgram`/`ReadyPrograms` (programmi pronti da `programs.json`, `items` per salvarne un giorno), `Reports` (report del mese, riepilogo dell'anno, avvisi), `Coach` (scheda generata, alternative, scarico, report; `Coach.Setting` è l'impostazione salvata). `Plan.withRows`/`nextRow`/`placeDays`: serie di un giorno e giorni spostati. `Programs.duplicate`/`move`/`place`: copie e spostamenti di giorni e schede, come `actions.ts` del web.
- `DeepLink`: i link `peak://invite/<codice>` e `peak://shared/<token>` (puro, provato da `scripts/check_records`).
- Regole: `RecordRules`, `MaxRanking`, `OneRepMax`, `Progression`, `Warmup`, `Plates`, `Limbs` (regola pura, provata da `scripts/check_records`; sui modelli in `LimbsModel`), `Medals` (`MedalID`, `Medal`, `MedalInput`, `Motivation` (estensione in `MedalsAt`)).

## Invariants
- Ogni proprietà ha un valore di default e le relazioni sono opzionali (compatibilità CloudKit).
- Pesi sempre in kg a disco; `uuid` è l'identità per backup e sincronizzazione.
- Le regole sono funzioni pure su valori, senza `ModelContext`; i record `isEstimated` derivano dalle serie e non sono dati primari.
- `Workout.sets` ha `deleteRule: .cascade`.

## Side Effects
- `Catalog` legge `common/catalog.json` dal bundle (e un aggiornamento da rete via `Catalog.refresh`); il resto non ha effetti.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
