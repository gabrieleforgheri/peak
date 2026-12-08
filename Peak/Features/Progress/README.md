# Features/Progress

## Overview
Scheda "Io": profilo, peso corporeo e progressione del massimale stimato.

## Interface
- `MeView`: scheda principale, accesso alle impostazioni; riquadro «Profilo completo al N %» (11.8) finché manca sesso, anno, altezza o una pesata, che apre `ProfileSetupView`.
- `BodyWeightCard` e `BodyWeightSheet`: grafico e inserimento delle pesate (`BodyWeightEntry`), con lettura da Salute.
- `ProgressionCard` e `Progression1RM` (con `Point`): andamento del 1RM stimato (`OneRepMax`).
- Dipende da [Model](../../Model/README.md), [Store](../../Store/README.md) (`HealthService`), [Utils](../../Utils/README.md) (`ChartRange`).

## Invariants
- Le pesate sono salvate in kg; l'unità scelta serve solo alla visualizzazione (`WeightUnit`).
- Gli intervalli del grafico sono limitati a quelli disponibili per l'ampiezza dei dati (`ChartRange.available`).

## Side Effects
- Scrittura SwiftData (`BodyWeightEntry`); lettura/scrittura HealthKit tramite `HealthService`.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
