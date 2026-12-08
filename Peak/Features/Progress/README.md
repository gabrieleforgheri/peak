# Features/Progress

## Overview
Scheda "Io": profilo, peso corporeo e progressione del massimale stimato.

## Interface
- `MeView`: scheda principale, accesso alle impostazioni; riquadro «Profilo completo al N %» (11.8) finché manca sesso, anno, altezza o una pesata, che apre `ProfileSetupView`.
- `BodyWeightCard` e `BodyWeightSheet`: grafico e inserimento delle pesate (`BodyWeightEntry`), con lettura da Salute.
- `ProgressionCard` e `Progression1RM` (con `Point`): andamento del 1RM stimato (`OneRepMax`).
- `ReportViews.swift` (HEVY 7.4, 7.5): `MonthReportView` (report di un mese con barre dei 12 mesi, numeri contro il mese prima, record, calendario, radar, serie per muscolo, esercizi), `YearReviewView` (schede dell'anno a tutto schermo), `ReportNoticeCards` (avviso in «Allenamento»), `ReportLinks` (voci in Statistiche). I numeri vengono da `Reports` sopra `StatisticsStore.digests`; i record sono manuali più automatici, linea a due braccia (`ReportRecords`). Ogni scheda si condivide con `ShareImageSheet`.
- Dipende da [Model](../../Model/README.md), [Store](../../Store/README.md) (`HealthService`), [Utils](../../Utils/README.md) (`ChartRange`).

## Invariants
- Le pesate sono salvate in kg; l'unità scelta serve solo alla visualizzazione (`WeightUnit`).
- Gli intervalli del grafico sono limitati a quelli disponibili per l'ampiezza dei dati (`ChartRange.available`).

## Side Effects
- Aprire un report o chiudere il suo avviso lo segna come visto in `AppSettings.seenReports` (solo su questo iPhone, gli ultimi 12).
- Scrittura SwiftData (`BodyWeightEntry`); lettura/scrittura HealthKit tramite `HealthService`.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
