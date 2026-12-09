# PeakWatch

## Overview
App watchOS (target `PeakWatch` in `project.yml`, sorgenti `PeakWatch/` + `WatchShared/`). Segue l'allenamento aperto sull'iPhone: numeri (tempo, battito, calorie), lista di oggi, serie (peso con la Digital Crown, ripetizioni, riscaldamento), recupero e riepilogo; rimanda serie e comandi all'iPhone. Non conosce il modello SwiftData: riceve tutto già pronto da [WatchShared](../WatchShared/README.md). Ha `WKRunsIndependentlyOfCompanionApp: true` e companion `com.gabrieleforghieri.massimali.HKR6AKCLPA`.

## Interface
- `PeakWatchApp` (@main) e `AppDelegate`: `handle(_ workoutConfiguration:)` è il punto d'ingresso di "Avvia sul Watch" dall'iPhone; chiama `activate()` e `startWorkout()`.
- `WatchModel` (@Observable, `WCSessionDelegate`): `activate()`, `send()`, `select(_:)`, `skipRest()`, `startWorkout()`, `endWorkout(notifyPhone:)`, `finishSummary()`, `displayWeight(_:)`; stato `context`, `page`, `rest`, `weightSteps`, `weight`, `reps`, `isWarmup`, `lastSent`.
- `WorkoutController`: la sessione HealthKit locale (fasi, tempo, battito, calorie, pausa).
- `ContentView` con le pagine `WorkoutPages`, `ExercisesPage`, `LogPage` e `SummaryView`.
- Dipende da [WatchShared](../WatchShared/README.md) (`WatchContext`, `WatchExercise`, `WatchSet`).

## Invariants
- La lingua segue il sistema: `w(it, en, es)` in `WatchUI.swift` (italiano, spagnolo, altrimenti inglese); i testi dei permessi stanno in `PeakWatch/{it,en,es}.lproj/InfoPlist.strings`, con `CFBundleLocalizations` in `project.yml`.
- Il Watch si accoppia solo se l'app iPhone installata lo incorpora in `Watch/`. `PeakWatch` non è dipendenza del target `Peak` in `project.yml` (altrimenti finirebbe nell'ipa di AltStore, che non sa firmarlo): l'incorporamento lo aggiunge `scripts/install_device.sh` in una copia temporanea. Vedi [scripts](../scripts/README.md).
- Il peso è sempre `anchorWeight + weightSteps * step`, con `step >= 0.25` e peso non negativo: la ghiera muove i passi, non i kg, così il carico resta sulla griglia del macchinario.
- `send()` non invia con 0 ripetizioni; usa `sendMessage` se l'iPhone è raggiungibile, altrimenti (o in caso di errore) `transferUserInfo`, che è in coda garantita.
- Cambio di esercizio o `startRequestedAt` azzera passi, ripetizioni e `lastSent`; un contesto senza esercizio chiude la sessione di allenamento.
- La `HKWorkoutSession` serve solo a tenere viva l'app a polso abbassato: non viene mai salvata. L'allenamento in Salute lo scrive l'iPhone.
- Il bundle id del Watch (`...massimali.HKR6AKCLPA.watchkitapp`) deve restare allineato al team in `project.yml`; `install_device.sh` si ferma se non corrisponde.

## Side Effects
- WatchConnectivity: attiva `WCSession.default`, invia serie all'iPhone, riceve l'application context.
- HealthKit: chiede autorizzazione di scrittura per `workoutType` e avvia una sessione `traditionalStrengthTraining` indoor. Entitlement `com.apple.developer.healthkit` in `PeakWatch.entitlements`.
- Feedback aptico `.success` a ogni serie inviata.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore). L'app Watch non ha test propri; si verifica installando con `scripts/install_device.sh`.
