# Peak

## Overview
Target iPhone dell'app Peak (già Massimali): SwiftUI e SwiftData, tracciamento di massimali e allenamenti con sincronizzazione opzionale su peak.yrb4g.com. Il progetto si genera con XcodeGen da `../project.yml`, che include anche `../Shared/` e `../WatchShared/`.

## Interface
- `PeakApp` (`@main`): crea il contenitore (`AppStore.sharedContainer()`), inietta `AppSettings`, forza il tema scuro e configura `Insights` e `WatchBridge` (`SyncService` lo configura `RootView`, prima di decidere se mostrare il primo avvio).
- Sottocartelle:
  - [Design](./Design/README.md) - componenti visivi e pittogrammi.
  - [Features](./Features/README.md) - schede e flussi (Friends, Home, Maxes, Progress, Root, Settings, Workouts).
  - [Model](./Model/README.md) - modelli SwiftData e regole di dominio.
  - [Store](./Store/README.md) - persistenza, backup, rete, integrazioni.
  - [Utils](./Utils/README.md) - preferenze, formati, lingua, statistiche.
- Senza codice: `Sounds`, `Assets.xcassets`, `en.lproj` (traduzioni inglesi); `Info.plist`, `Peak.entitlements`.

## Invariants
- Flusso: Features -> Model/Store/Utils/Design; Model non dipende da Store né da Features.
- Nuovi entitlement e chiavi di privacy vanno anche in `docs/apps.json` (AltStore).
- Il Watch si accoppia solo se l'app iPhone lo incorpora (`scripts/install_device.sh`).

## Side Effects
- All'avvio: configurazione di sincronizzazione, insights e ponte Watch; rete, disco, HealthKit come descritto in [Store](./Store/README.md).

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
