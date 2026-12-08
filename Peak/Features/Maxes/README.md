# Features/Maxes

## Overview
Scheda "Macchinari": elenco degli esercizi con il massimale, dettaglio con grafico, creazione/modifica di un esercizio (foto, pittogramma, passo, recupero) e inserimento manuale di un massimale.

## Interface
- `MaxesListView`: elenco e ordinamento (`MaxRanking`).
- `ExerciseDetailView` (con `ChartPoint`, `LegendDot`): storico, progressione, medaglie.
- `ExerciseEditorView`: crea/modifica `Exercise`; `CatalogPickerSheet` sceglie dal `Catalog`. HEVY 6.7: tipo di misura (`MeasureInfo`; cambiarlo ricalcola i record con `RecordService.recompute`), attrezzo per i personalizzati, muscolo principale e secondari (`MuscleEdit`), «Duplica» (`Exercise.duplicate`, senza serie né massimali).
- `EditMaxSheet`: massimale manuale (`MaxRecord` con `isEstimated == false`).
- `CameraPicker`: `UIViewControllerRepresentable` su `UIImagePickerController`.
- Dipende da [Model](../../Model/README.md), [Store](../../Store/README.md) (`RecordService`), [Design](../../Design/README.md).

## Invariants
- I record da allenamento non si modificano a mano: si ricalcolano con `RecordService.recompute`; si edita solo il massimale manuale.
- Le foto passano da `ImageStore.prepare` (ridotte) prima di finire in `Exercise.photo`.
- Un esercizio con `catalogId` non vuoto compare nelle classifiche; uno personalizzato no.

## Side Effects
- Scrittura SwiftData (`Exercise`, `MaxRecord`); apre la fotocamera di sistema.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
