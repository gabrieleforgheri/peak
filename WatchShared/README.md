# WatchShared

## Overview
Messaggi scambiati tra iPhone e Watch via WatchConnectivity, compilati da `Peak` e da `PeakWatch` (`project.yml`). Il Watch non conosce il modello SwiftData: l'iPhone gli manda tutto già pronto.

## Interface
- `WatchExercise`: `uuid`, `name`, `weight` (kg proposto), `step` (passo del macchinario), `target?`, `restSeconds?`, `warmupRestSeconds?`; `restDuration(warmup:)`.
- `WatchPlanItem`: una riga della lista di oggi (`uuid`, `name`, `done`, `target`).
- `WatchContext`: `exercise?`, `unitSymbol`, `unitFactor` (kg verso unità), `startRequestedAt?`, `plan?` (`nil` = nessun allenamento, `[]` = allenamento vuoto), `workoutSets?`, `workoutVolume?`; chiave `"context"`. Viaggia come application context, iPhone verso Watch.
- `WatchSet`: `exerciseUUID`, `weight` (kg), `reps`, `isWarmup`, `id?`, `sentAt?` (per scartare doppioni e ritardi); chiave `"set"`. Viaggia dal Watch all'iPhone, che la registra nella sessione.
- `WatchCommand`: `select` (con `exerciseUUID`) o `end`, con `id` e `sentAt`; chiave `"command"`. Dal Watch all'iPhone.
- `Encodable.watchPayload(key:)` e `Decodable.init?(watchPayload:key:)`: JSON in `Data` dentro un dizionario `[String: Any]`.
- Consumata da [PeakWatch](../PeakWatch/README.md).

## Invariants
- I pesi sono sempre in kg; la conversione in unità mostrata la fa solo il Watch con `unitFactor`.
- I payload sono plist-safe (un solo valore `Data` sotto la chiave); la decodifica che fallisce restituisce `nil`, la codifica che fallisce un dizionario vuoto, senza errori.
- Le chiavi (`context`, `set`, `command`) e la forma dei campi sono un protocollo tra due app installate separatamente: cambiare un campo senza default può rendere illeggibili messaggi di una versione diversa.
- `startRequestedAt` valorizzato fa ripartire da zero il Watch su quell'esercizio.

## Side Effects
- Nessuno: solo tipi e codifica JSON. L'I/O di WatchConnectivity sta in `WatchModel` e nel lato iPhone dentro `Peak/`.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore). Nessun test dedicato in questa cartella.
