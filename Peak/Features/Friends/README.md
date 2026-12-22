# Features/Friends

## Overview
Schermate sociali di Peak: classifica fra amici, profilo di un amico e invito. I dati arrivano da `SocialStore` e da `PeakAPI` (`Store/PeakSocial.swift`); qui non c'è persistenza locale.

## Interface
- `FriendsView`: elenco amici, richieste, classifica (`Metric`), `Podium` / `PodiumEntry`, `ProgressBar`; la lettera di benvenuto (11.7, `WelcomeLetterCard`: si chiude con `welcomeLetterClosed`, aggiunge l'autore da `PeakAPI.author()`).
- `FriendProfileView`: profilo di un amico (`FriendProfileData`), massimali e schede condivise; HEVY 9.4: attività delle ultime 12 settimane (`FriendStats`), «Confronta», «Silenzia gli avvisi» (`settings.mutedFriends`, sincronizzata), i suoi allenamenti a pagine.
- `BoardsAndShares.swift`: `LeaderboardsView` (HEVY 9.6, dalla «Lega»: esercizi in classifica per periodo, il record apre l'allenamento se visibile) e `ShareLinkSheet` (9.7, dai menu di scheda e giorno in Allenamento: crea, condividi, copia e revoca i link; il link in chiaro si vede solo alla creazione).
- `CompareView` (HEVY 9.5): tu e l'amico nel periodo scelto, totali, radar, esercizi in comune con la differenza (`ExerciseStats.bestKind` per «best»).
- `InviteSheet`: invito di un nuovo amico (il QR è il link https, che sull'iPhone offre «Apri in Peak»).
- `DeepLinkSheet`: un link `peak://` (`DeepLink` in `Model`) aperto da fuori: usa l'invito o mostra la scheda condivisa e la aggiunge; senza account yG prima fa collegare. Lo presenta `RootView` da `AppNav.link`.
- `FeedViews.swift` (HEVY 9.1-9.3): `FeedCard` (voce del feed con mi piace e commenti), `CommentsList`/`CommentsSheet`, `FriendWorkoutView` (dettaglio, record, radar, «Salva come scheda» con `Programs.copyShared`), `NoticesView` (campanella), `FeedPhoto` (foto scaricate con l'accesso dell'account). `FriendsView` ha due viste: «Attività» (il feed) e «Lega».
- Dipende da [Store](../../Store/README.md) (`SocialStore`, `FriendPerson`, `LeagueRow`, `SharedMax`) e da [Design](../../Design/README.md).

## Invariants
- Le viste leggono lo stato sociale solo da `SocialStore`/`PeakAPI`; non hanno persistenza propria. `SocialStore.reload()` (dopo una richiesta, un si' o una rimozione) svuota e riscarica anche il feed.
- Senza account collegato (`SyncService.State != .connected`) la funzione non ha dati da mostrare.

## Side Effects
- Chiamate di rete a peak.yrb4g.com tramite `PeakAPI` (richieste, accettazioni, inviti).

## Verification
- Run: `xcodebuild test -scheme Peak -destination 'id=<iPhone UDID>' -allowProvisioningUpdates` (solo iPhone fisico, mai simulatore; non eseguirlo su questo Mac senza chiedere).
- Controllo di compilazione senza esecuzione: `swiftc -typecheck` sui sorgenti di `Peak/`, `Shared/` e `WatchShared/` (percorsi dalla radice del repo).
