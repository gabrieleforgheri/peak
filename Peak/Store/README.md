# Store

## Overview
Persistenza, rete e integrazioni di sistema: contenitore SwiftData, backup, sincronizzazione con peak.yrb4g.com, Salute, Watch, Live Activity, social.

## Interface
- `AppStore` (schema, `makeContainer`, `sharedContainer`, `isFallback`).
- `RecordService`: `addSet`, `recompute` (unico percorso di scrittura delle serie); `liveRecords` (record in diretta di una serie, calcolati e mai salvati).
- `SessionService`: le operazioni sulla tabella della sessione, con `setPaused`, `editTimes`, `setUnit`, `warmupTarget`, `insertWarmup` (HEVY 1.10, 1.14, 1.17).
- `WorkoutService`: come nasce un allenamento (vuoto, da un giorno, «Ripeti», in un giorno passato), i dettagli della pagina di salvataggio e l'aggiornamento del giorno di partenza (HEVY 4.2, 4.3, 6.8, 7.1). La chiusura è `WorkoutFinisher.finish`.
- `BackupService`, `RestoreMode`, `BackupError`, DTO in `BackupFile`/`*DTO`.
- `SyncService` (`State`, `SyncStore`), `SyncDocs`, `PeakAPI` (anche `animationIDs`/`animation`), `ExerciseAnimations` (le animazioni degli esercizi: elenco dal server, file scaricati al bisogno e tenuti nella cache del telefono; senza rete o senza file nessuna voce ne ha una), `WireDoc`, `PeakAPIError`, `PeakLogin`, `PeakKeychain`/`PeakCredentials`.
- `PeakSocial` (`FriendPerson`, `FriendLists`, `LeagueRow`, `SharedMax`, `NewsEvent`…), `PeakFeed` (HEVY 9.1-9.3: `FeedItem`, `FriendWorkout`, `FeedComment`, `FeedNotice`, `Decodable`; date degli allenamenti ISO, dei commenti in ms), `SocialStore` (anche il feed a pagine e il conto delle notifiche), `Insights`.
- `HealthService` (anche `readProfile`: sesso, anno, altezza e ultimo peso da Salute, chiesti solo dal primo avvio), `WatchBridge` (messaggi da `../WatchShared/`), `WorkoutActivity` (attributi in `../Shared/`; `pending(in:)` è la serie prevista che si spunta dalla schermata di blocco: prossima riga dell'ultimo esercizio toccato, poi il primo della lista con righe da fare, solo peso e ripetizioni), `LiveActivityActions` (i pulsanti della Live Activity: recupero e serie spuntata via `RecordService.addSet`, registrati in `PeakApp.init` perché il sistema può svegliare l'app senza vista), `RestTimer`.

## Invariants
- Se `AppStore.isFallback` è `true` niente esce dall'app: né backup automatico né sincronizzazione.
- La sincronizzazione confronta hash per documento; vince l'ultima modifica (`m` in ms); i record da allenamento non viaggiano.
- Prima di cancellare/sostituire dati locali si scrive `Documents/Peak-prima-del-collegamento.json`; la rete si usa prima delle modifiche locali.
- Il token sta solo nel portachiavi; `PeakAPI.base` è un indirizzo fisso.
- Date di backup/sync a secondi interi (`PeakDates`).

## Side Effects
- Disco (`Documents/backup-latest.json`, stato di sync), portachiavi, rete verso peak.yrb4g.com, HealthKit, WatchConnectivity, ActivityKit.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
