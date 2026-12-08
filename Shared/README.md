# Shared

## Overview
Codice compilato sia dall'app iPhone (`Peak`) sia dall'estensione `PeakWidgets`, come da `project.yml`. Oggi contiene solo il tipo degli attributi della Live Activity.

## Interface
- `WorkoutActivityAttributes` (`ActivityAttributes`): `startDate`, `english` (l'estensione non ha le traduzioni); `ContentState` (`Codable, Hashable`) con `exercise`, `sets`, `volume`, `restEnd?`, `next?`, `setLabel?` e `pending?` (la serie prevista da spuntare, 8.1).
- `LiveActivityIntents.swift`: `RestIntent(seconds:)` (−15/+15, 0 = salta) e `CompleteSetIntent`, `LiveActivityIntent` eseguiti nel processo dell'app; chiamano `LiveActions.perform`, impostato da `LiveActivityActions.register` (in `Peak/Store`) all'avvio. Nell'estensione resta `nil`.
- Usato da [PeakWidgets](../PeakWidgets/README.md) per disegnare l'attività; l'app iPhone la avvia e la aggiorna.

## Invariants
- Solo tipi che non dipendono da SwiftData né dal resto di `Peak/`: l'estensione non vede il modello.
- Tutti i valori sono già pronti da mostrare (stringhe formattate); l'estensione non calcola nulla.
- `ContentState` è `Codable`: aggiungere campi con valore di default (come `restEnd` e `next`) per non rompere attività già in corso.
- Non va confusa con [WatchShared](../WatchShared/README.md), che è condivisa con il Watch, né con `common/`, che è TypeScript.

## Side Effects
- Nessuno: solo definizioni di tipo.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore). Nessun test dedicato.
