# Design

## Overview
Sistema visivo condiviso: tema, componenti, pittogrammi dei macchinari, figura anatomica, celebrazioni. Nessun accesso a dati o rete.

## Interface
- `Theme`, `Color` extension: colori e metriche (l'accento viene da `AppSettings`).
- `GlassCard` e modificatori; `Components.swift`: `MuscleGroupChip`, `PRBadge`, `DeltaBadge`, `StatTile`, `WeightStepper`, `RepsStepper`, `PrimaryButtonStyle`, `SecondaryButtonStyle`, `SectionHeader`, `MonthGroup`/`MonthHeader`/`MonthSections`/`MonthStack`.
- `MachineGlyph` (enum Codable, scelto a mano o dedotto dal nome), `MachineGlyphView`, `MachineGlyphShapes`.
- `MuscleId`, `AnatomyShapes`, `AnatomyView`, `AnatomyZoom`, `MuscleFigureView`, `ExerciseFigure`, `AnatomyCache`.
- `ExerciseThumbnail` (la tua foto, poi la miniatura ferma dell'animazione, poi il pittogramma), `ExerciseAnimationView` (la GIF di Gym visual che si muove, o la miniatura ferma; non mostra nulla finché non c'è), `FramedPhoto`, `PhotoFraming`, `ExerciseCardBackground`, `PlateBarView`, `WarningBanner`.
- `ShareCard`, `ShareCardView` (1080×1350 con `ImageRenderer`), `ShareImageSheet`: l'immagine da condividere, sfondo chiaro, scuro o trasparente (HEVY 7.3).
- `Celebration.swift`: `ConfettiBurst`, `CelebrationToast`, `Celebrated`.

## Invariants
- Solo dark mode (l'app forza `.preferredColorScheme(.dark)`); niente emoji, solo SF Symbols e forme vettoriali.
- `PhotoFraming` usa offset −1…1 sull'asse che sborda, 0 al centro.
- I componenti non mutano il modello: ricevono valori e binding.

## Side Effects
- Nessuno oltre al disegno; `AnatomyCache` tiene in memoria i percorsi calcolati.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
