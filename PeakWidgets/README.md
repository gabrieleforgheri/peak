# PeakWidgets

## Overview
Estensione WidgetKit dell'iPhone (target `PeakWidgets`, `app-extension`; sorgenti `PeakWidgets/` + [Shared](../Shared/README.md)) che disegna la Live Activity dell'allenamento: schermata di blocco e Dynamic Island. Ha bundle id `com.gabrieleforghieri.massimali.widgets` ed è dipendenza del target `Peak`, quindi viaggia nell'ipa di AltStore.

## Interface
- `PeakWidgetsBundle` (@main `WidgetBundle`): espone solo `WorkoutLiveActivity`.
- `WorkoutLiveActivity` (`Widget`): `ActivityConfiguration` su `WorkoutActivityAttributes`, con vista schermata di blocco (`LockScreenView`) e regioni Dynamic Island (espansa, compatta, minimale).
- `Actions` (8.1): in recupero −15 s, +15 s e Salta (`RestIntent`); altrimenti «Serie 2 di 6», peso per ripetizioni e «Fatta» (`CompleteSetIntent`). Sulla schermata di blocco e nella Dynamic Island espansa.
- Funzione privata `timer(_:)`: conto alla rovescia fino a `restEnd` durante il recupero, altrimenti durata dalla `startDate`.

## Invariants
- Lingua: l'estensione non ha traduzioni, sceglie con `w(context, it, en, es)` in base a `attributes.english` e `attributes.spanish` (opzionale, scritto dall'app all'avvio dell'attività).
- L'estensione non conosce il modello dell'app: mostra solo i campi di `WorkoutActivityAttributes.ContentState`, già formattati dall'app.
- La tinta (`liftTint`) è fissa, non segue l'accento scelto nelle impostazioni (scelta dichiarata nel codice).
- A recupero finito l'attività diventa «vecchia» (`staleDate` = fine del recupero) e torna da sola alla durata, senza push; iOS lo fa con circa un minuto di ritardo.
- Qualunque modifica ai campi di `WorkoutActivityAttributes` va fatta in `Shared/`, perché app ed estensione devono compilare la stessa definizione.
- `MARKETING_VERSION` e `CURRENT_PROJECT_VERSION` sono quelli di `project.yml`, uguali a quelli dell'app.

## Side Effects
- Nessuna rete né disco. Il sistema esegue l'estensione fuori dal processo dell'app; l'unico canale verso di essa sono gli aggiornamenti dell'attività fatti dall'app.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore). Nessun test dedicato; la Live Activity si verifica a mano avviando un allenamento.
