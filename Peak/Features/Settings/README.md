# Features/Settings

## Overview
Impostazioni raggruppate per categoria (`SettingsCategory`): generali, allenamento, Salute, Watch, dati, backup, account.

## Interface
- `SettingsView`, `SettingsPage`: indice e contenitore di pagina.
- `GeneralSettingsView` (unità, accento, lingua), `TrainingSettingsView` (anche dalla sessione; con schermo acceso, volumi dei suoni, riscaldamento nelle statistiche, passi del riscaldamento, sbarre su misura), `HealthSettingsView`, `WatchSettingsView`, `DataSettingsView` (con `ArchivedExercisesView`), `BackupSettingsView`, `AccountSettingsView`.
- `ShareSheet`: wrapper di `UIActivityViewController` per esportare file.
- Stato letto/scritto su `AppSettings` ([Utils](../../Utils/README.md)); azioni su [Store](../../Store/README.md) (`BackupService`, `SyncService`, `HealthService`).

## Invariants
- Le preferenze vivono solo in `AppSettings` (UserDefaults); la lingua vale alla prossima apertura (`Lang.needsRestart`).
- Il ripristino da backup distingue `RestoreMode.replace` e `.merge`.

## Side Effects
- Scrive UserDefaults, file di backup in `Documents`, richiede permessi HealthKit, scollega l'account (cancella le credenziali nel portachiavi).

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
