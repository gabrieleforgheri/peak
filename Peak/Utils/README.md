# Utils

## Overview
Utilità trasversali: preferenze, navigazione, formati, lingua, statistiche, suoni e aptica.

## Interface
- `AppSettings` (`@Observable`, su UserDefaults), `WeightUnit`, `AccentPalette`.
- `AppNav` (`Tab`, `templateToStart`, `resumeActive`, `link`).
- `Fmt` (pesi, volumi, durate, date), `PeakDates` (ISO 8601).
- `Lang` e `String.tr`; estensioni `Localized.swift` su `Text`, `Label`, `Button`, `Toggle`, `Picker`, `TextField`.
- `Stats` (`WeeklyVolume`, `GroupVolume`, `Mover`, serie settimanali, obiettivo), `ChartRange`.
- `ImageStore.prepare` (max 640 px, qualità 0,75), `Haptics`, `SoundFX` (`Effect`).

## Invariants
- I pesi a disco sono kg; la conversione avviene solo in `WeightUnit`.
- Le lingue sono `Lang.supported` (it, en, es; un telefono con un'altra lingua riceve l'inglese). La lingua è fissata all'avvio (`Lang.launched`); un cambio vale alla riapertura. Si può cambiare anche da Impostazioni di iOS › Peak (`CFBundleLocalizations` it/en/es in Info.plist): se `AppleLanguages` nel dominio dell'app è presente e diversa da `settings.language`, vince lei e `settings.language` si allinea all'avvio (prima che `AppSettings` la legga).
- La chiave di traduzione è il testo italiano; i testi inglesi e spagnoli comuni col web vengono da `web/src/lib/en.json` / `es.json` (risorsa dell'app, `{0}` → `%@`, voci con «|» escluse); `en.lproj` e `es.lproj/Localizable.strings` hanno solo i testi dell'iPhone e le correzioni, e vincono su en.json / es.json. `scripts/check-i18n-ios.mjs [--es]` elenca i testi senza traduzione. I dati con `it`/`en` (programmi, allenatore) hanno anche `es`; `Lang.pick` senza spagnolo dà l'inglese. `Text(stringa)` ritraduce anche ciò che viene già da `.tr`: un testo che è già un valore della tabella resta com'è (`Lang.translated`), altrimenti «Mejor serie» combacerebbe col modello «%lld serie» e diventerebbe «Mejor series».

## Side Effects
- `AppSettings` e `Lang.apply` scrivono UserDefaults (`AppleLanguages`); `Haptics` e `SoundFX` producono vibrazione e audio.

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
