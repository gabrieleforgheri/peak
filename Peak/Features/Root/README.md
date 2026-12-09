# Features/Root

## Overview
Radice dell'app: `TabView` a cinque schede, primo avvio (benvenuto, le quattro idee animate di `IdeasView`, profilo, scheda, giro sulle schermate vere) e collegamento dell'account yG.

## Interface
- `RootView`: tab (`AppNav.Tab`), lancio a freddo; ad ogni avvio esegue backup automatico, `Programs.adoptLoose`, `SyncService.syncNow()`, `Catalog.refresh()`; alla chiusura rifà il backup, al ritorno attivo risincronizza.
- `WelcomeView`, `GoalPickerView`: primo avvio e obiettivo settimanale.
- `TourOverlay`, `TourTargetKey`: tutorial a evidenziazione.
- `OnboardingView` (primo avvio, HEVY fase 11): passi con nome (`Step`, elenco `flow`): benvenuto, presentazione, unità, Salute (11.4, solo se c'è: `HealthService.readProfile` precompila le pagine dopo), sesso, anno, altezza, peso, «Come ci hai conosciuto?» (`heardFrom`), «Come vuoi cominciare?» (11.5: da solo = giorni, gruppi, macchinari, scheda; guidato = `CoachQuestionsView` a schermo intero, poi si salta agli amici), «Trova amici» (solo con yG collegato), «Sei pronto».
- `ProfilePages` (11.2-11.3, 11.8): `ProfileStep`, `ProfileDraft` (i valori si scrivono solo con «Continua»; la pesata si aggiorna, non si duplica, e vale solo tra 20 e 400 kg: con 0 «Continua» resta spento), `ProfilePageControl`, `ProfileSetupView` (le pagine che mancano, da Me).
- `ActiveWorkoutBar` (HEVY 1.18): con un allenamento in corso non a schermo, barra sopra le schede (inset in basso di ogni scheda) che riporta alla sessione via `AppNav.resumeActive`.
- `ConnectFlow` (`@Observable`, `Stage`): macchina a stati del primo collegamento; `ConnectFlowView` e `ConnectSheet` la mostrano.
- Dipende da [Store](../../Store/README.md) (`SyncService`, `BackupService`, `PeakLogin`) e da tutte le altre schede in [Features](../README.md).

## Invariants
- `ConnectFlow.begin` rifiuta di partire se `AppStore.isFallback` o se c'è un allenamento attivo.
- Prima di toccare dati locali si scrive `Documents/Peak-prima-del-collegamento.json`; il token si salva solo a scelta conclusa.
- Il benvenuto compare una volta (`didSeeWelcome`), poi l'obiettivo se `weeklyGoal == 0`.

## Side Effects
- Backup su disco, sincronizzazione di rete, login web (`ASWebAuthenticationSession`), scritture SwiftData all'avvio.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
