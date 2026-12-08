# Utils

## Overview
Utilità trasversali: preferenze, navigazione, formati, lingua, statistiche, suoni e aptica.

## Interface
- `AppSettings` (`@Observable`, su UserDefaults), `WeightUnit`, `AccentPalette`.
- `AppNav` (`Tab`, `templateToStart`, `resumeActive`).
- `Fmt` (pesi, volumi, durate, date), `PeakDates` (ISO 8601).
- `Lang` e `String.tr`; estensioni `Localized.swift` su `Text`, `Label`, `Button`, `Toggle`, `Picker`, `TextField`.
- `Stats` (`WeeklyVolume`, `GroupVolume`, `Mover`, serie settimanali, obiettivo), `ChartRange`.
- `ImageStore.prepare` (max 640 px, qualità 0,75), `Haptics`, `SoundFX` (`Effect`).

## Invariants
- I pesi a disco sono kg; la conversione avviene solo in `WeightUnit`.
- La lingua è fissata all'avvio (`Lang.launched`); un cambio vale alla riapertura. Si può cambiare anche da Impostazioni di iOS › Peak (`CFBundleLocalizations` it/en in Info.plist): se `AppleLanguages` nel dominio dell'app è presente e diversa da `settings.language`, vince lei e `settings.language` si allinea all'avvio (prima che `AppSettings` la legga).
- La chiave di traduzione è il testo italiano; i testi inglesi comuni col web vengono da `web/src/lib/en.json` (risorsa dell'app, `{0}` → `%@`, voci con «|» escluse); `en.lproj/Localizable.strings` ha solo i testi dell'iPhone e le correzioni, e vince su en.json. `scripts/check-i18n-ios.mjs` elenca i testi senza traduzione.

## Side Effects
- `AppSettings` e `Lang.apply` scrivono UserDefaults (`AppleLanguages`); `Haptics` e `SoundFX` producono vibrazione e audio.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
