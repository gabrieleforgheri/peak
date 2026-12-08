# server

## Overview
Backend unico di Peak: `node:http` + `node:sqlite`, nessuna dipendenza npm. Serve il client compilato (`web/dist`), l'API per web e iPhone (sync, foto, backup, amici, push) e il login con yG (authentik, OIDC). Su Pelican ogni riavvio e' anche un deploy (git pull). Avvio: `npm start` -> `server/smistatore.ts`, che lancia due copie di `server/index.ts` (blu e verde, vedi «Blu e verde»); `npm run server` lancia una sola copia, come prima. La logica di dominio sta in [`../common`](../common/README.md).

## Interface
Entry: `smistatore.ts` (`creaSmistatore`, `npm start`) e `index.ts` (una sola versione). `createApp({ dataDir, env, staticDir, send })` in `index.ts` ritorna `{ server, portal, store, auth, push, nightly }` senza metterlo in ascolto (i test lo usano). Porta `PORT`/`SERVER_PORT` (3016); il portale su `PORTAL_PORT` (3017).

Rotte (ordine in `route()`: `/auth/*`, poi `/api/*`, poi statici):
- Auth (`auth.ts`): `GET /auth/login` (avvia OIDC code flow con PKCE; `?app=<challenge>` per l'iPhone), `GET /auth/callback`, `POST /auth/app/conferma`, `POST /auth/app/token` (scambia codice+verifier con il token del dispositivo), `GET /auth/logout`, `GET /auth/dev` (utente `dev`, solo se OIDC non e' configurato).
- API (`api.ts`, tutte autenticate tranne `GET /api/health`): `GET /api/io`, `POST /api/errore`, `GET|POST /api/sync` (pull `?dopo=<rev>` / push fino a 1000 documenti), `GET|PUT /api/foto/<sha256>`, `POST /api/importa?modo=unisci|sostituisci[&primo=1]`, `GET /api/backup`, `GET /api/dispositivi`, `DELETE /api/dispositivi/<id>`, `POST|DELETE /api/push`, `POST|DELETE /api/recupero`.
- Social (`api.ts` + `social.ts`): `GET|POST /api/amici`, `GET /api/amici/cerca`, `POST /api/amici/<id>/accetta`, `GET|DELETE /api/amici/<id>`, `POST /api/inviti`, `POST /api/inviti/<codice>`, `GET /api/classifica/<catalog>`, `GET /api/lega`, `GET /api/novita`.
- Statici (`index.ts`): `/catalogo.json` (pubblico, con ETag da `catalog.ts`), `/invito/<codice>`, pagina dell'app solo con sessione (altrimenti 302 a `/benvenuto.html`), asset con `?v=<hash>` aggiunto alle pagine, Range per i `.mp4`.
- Portale per yG (`portale.ts`, server separato, Bearer `YG_PORTAL_TOKEN` >= 32 caratteri, confronto `timingSafeEqual`): `POST /portale/sincronizza`, `GET /portale/riepilogo`, `DELETE /portale/dispositivi/<id>`, `GET /portale/backup`. Senza token valido il portale non parte (`createPortal` ritorna `null`).
- Moduli: `store.ts` (`openStore`, schema SQLite, tutta la persistenza), `backup.ts` (`exportBackup`, `serializeBackup`, `parseBackup`, `planImport`, formato JSON v1 dell'app), `push.ts` (`createPush`, `endpointOk`), `social.ts` (`bestByCatalog`, `sharedView`, `activityOf`), `summary.ts` (`summarize` per yG), `http.ts` (`HttpError`, `readBody`, `readJson`, `sendJson`, `SECURITY_HEADERS`, `APP_CSP`), `catalog.ts` (`CATALOG`, `CATALOG_BODY`, `CATALOG_ETAG`).

## Invariants
- Auth API: Bearer del dispositivo (token in DB solo come sha256) oppure cookie `peak` con `Sec-Fetch-Site: same-origin`; per le pagine solo il cookie. Il gruppo `svc-peak` (o `OIDC_GROUP`) e' ricontrollato sul claim `groups` nel callback. `redirect_uri` si costruisce solo da `BASE_URL`, mai dagli header.
- Senza `OIDC_*`/`BASE_URL` il login ricade su `/auth/dev`: in produzione la configurazione deve esserci.
- Sync: ultimo scrittore vince su `m` (a parita' vince chi arriva dopo); i perdenti tornano in `rifiutati`. `rev` e' un contatore globale nel database (tabella `rev_counter`, una riga), incrementato nella stessa transazione `BEGIN IMMEDIATE` della scrittura; `pull` legge documenti e `rev` in una sola transazione. Va bene con piu' processi sullo stesso file (blu e verde); mai scrivere in `docs` a mano senza passare da `store`. Ogni documento passa da `parseDoc` (`common/docs.ts`); `m` oltre 2 giorni nel futuro e' rifiutato. Le cancellazioni sono tombstone (`deleted = 1`).
- Foto: solo JPEG, indirizzate dal loro sha256 (verificato), max 1 MB e 500 per utente.
- Gli amici vedono solo `sharedView` (esercizi visibili, schede non nascoste, niente pesi di allenamento); ogni rotta amici controlla `areFriends`.
- Push: solo endpoint https dei servizi in lista (`ALLOWED` in `push.ts`), mai indirizzi scelti dall'utente; l'avviso si programma al massimo 1 ora avanti.
- `summarize` e l'export usano le stesse regole dell'app (`common/records.ts`, `common/stats.ts`).
- La riga stampata `Server avviato` e' quella che Wings cerca: non cambiarla. Con lo smistatore la stampa lui stesso, da sola e a inizio riga, una volta quando la versione attiva risponde: `Server avviato sulla porta 3016 (blu <commit>, verde <commit>)`; le righe dei figli, con il prefisso `[blu]`/`[verde]`, restano in piu'.
- Il portale non crea mai utenti (404) e non scollega nessuno con un elenco email vuoto.

## Side Effects
- Disco, in `DATA_DIR` (default `data/`; non leggerne il contenuto): `peak.db` (SQLite WAL: users, sessions, devices, docs, photos, push_subs, friends, invites), `secret.key` (chiave AES-GCM per il cookie del flusso OIDC, creata a 0600), `vapid.json` (chiave EC dei Web Push, 0600), `peak-backup.db`.
- Backup: ogni notte alle 04:00 (`nightly`) `VACUUM INTO peak-backup.db` (copia coerente per il backup di Pelican) e `sweepPhotos` elimina le foto non richiamate da nessun esercizio vivo e piu' vecchie di 24 h. `GET /api/backup` e `/portale/backup` esportano il JSON v1 dell'utente con le foto; `/api/importa` scrive nel DB tramite `planImport` + `applyPlan`.
- Rete in uscita: authentik (discovery e token endpoint, con timeout) e POST ai servizi push (`fetch`, timeout 10 s) con JWT VAPID ES256; i timer di fine recupero sono `setTimeout` in memoria, ripianificati da `push.boot()` all'avvio; prima di mandare, ogni processo «prende» l'avviso con `UPDATE ... SET due_at = NULL WHERE due_at = <atteso>`, quindi con due processi parte una volta sola.
- Migrazione all'apertura: `store.migrateCatalog()` collega al catalogo gli esercizi senza `catalog` e riscrive i loro documenti (`user_version` 2).
- Legge `.env` (`process.loadEnvFile`) e `.git/HEAD` (commit mostrato in `/api/health`); imposta `TZ=Europe/Rome` se assente. Scrive su console gli errori dei client (`/api/errore`).
- Mappa in memoria di codici app monouso (60 s, max 1000), `answered` per il doppio callback di Safari: stanno in un processo solo, per questo lo smistatore manda tutto `/auth/*` alla versione attiva.

## Verification
- Run: `npm test` (`node --test common/ server/`)
- Run: `npm run typecheck` (4 errori `TS2739` preesistenti su `ExerciseDoc` incompleto in `server/backup.ts` e `*.test.ts`)

## Blu e verde

Due versioni di Peak online insieme, sullo stesso database, nello stesso container Pelican. Nessuna modifica a NPM, Cloudflare o Pelican: `npm start` e' lo **smistatore** (`smistatore.ts`).

**Come gira.** Lo smistatore ascolta su `PORT` (3016) e, se c'e' `YG_PORTAL_TOKEN`, su `PORTAL_PORT` (3017, inoltrato solo alla versione attiva). Lancia `node server/index.ts` da due worktree del repo, `.slots/blu` e `.slots/verde` (ignorati da git; se mancano li crea con `git worktree add --detach` all'HEAD del checkout principale), su porte interne `3020`/`3021` (portali `3022`/`3023`), con la stessa `DATA_DIR` (assoluta) e lo stesso `.env`. Ogni figlio ha `PEAK_SLOT=blu|verde` e `PEAK_RUOLO=attivo|nuovo`; il suo output e' prefissato `[blu]`/`[verde]` (la riga «Server avviato ... (commit X)» compare per ciascuna). Un figlio che cade riparte con attesa crescente (1 s ... 30 s); se lo smistatore muore, i figli escono da soli (canale IPC chiuso). Prima parte l'attiva, la nuova quando l'altra e' pronta (schema e chiavi nascono una volta sola).

**Chi va dove.** `instrada.ts` (funzioni pure, fixture `fixtures/instrada.json`): l'utente e' sulla nuova se il suo username e' nell'elenco, oppure se il suo secchio (sha256 dell'id, 0-99) e' sotto la percentuale. Stesso stato = stessa versione; alzando la percentuale si aggiungono persone, nessuna esce. L'utente si riconosce dal cookie `peak` o dal Bearer, leggendo `sessions`/`devices` in sola lettura (stesse SQL di `store.ts`, `SESSION_USER_SQL`/`DEVICE_USER_SQL`; cache di 30 s). Senza sessione, e per tutto `/auth/*`, si va all'attiva. Se la versione scelta e' giu', la richiesta va all'altra (fail open); se non c'e' nessuna: 503. Una GET di `/assets/*` che la versione dell'utente non ha (404: la pagina e' stata caricata dall'altra) si riprova sull'altra. Ogni risposta ha `x-peak-slot`. Nessun WebSocket nel server, quindi nessun `upgrade` da gestire; il corpo passa in streaming (foto, importazioni).

**Service worker.** `sw.js` e la pagina `/` sono sempre `no-store`: chi passa da una versione all'altra riceve alla prossima apertura il `sw.js` (e la `web/dist`) della sua nuova versione; i `/assets/*` hanno l'hash nel nome e, se la pagina vecchia li chiede alla versione sbagliata, lo smistatore riprova sull'altra. Un `sw.js` diverso (anche piu' vecchio) installa il suo guscio `peak-guscio-<hash>` e toglie quello precedente. Non provato con un browser vero. L'app iPhone chiama le stesse API con il Bearer e non cambia.

**Lo stato.** `DATA_DIR/rilascio.json`: `{ attivo, utenti, percentuale, commit: { blu, verde } }`, scritto con file temporaneo + `rename`, validato in lettura (file rotto = tutti sull'attiva, attivo `blu`).

**L'API di controllo** (la risponde lo smistatore, le versioni non la vedono). Solo per gli username in `PEAK_ADMIN` (separati da virgola; vuoto = 404 per tutti), con Bearer oppure cookie + `Sec-Fetch-Site: same-origin`; chiunque altro riceve 404. Le POST sono limitate a 20 al minuto.
- `GET /api/rilascio`: stato, per ogni versione ruolo, su/giu, commit e titolo, uptime, riavvii, errori 5xx e `/api/errore` dell'ultima ora (contati mentre inoltra), persone che ci stanno ora; `origin` e' l'ultimo controllo di GitHub.
- `POST /api/rilascio` `{ utenti?, percentuale? }`; `POST /api/rilascio/indietro` (elenco vuoto, 0 %).
- `POST /api/rilascio/controlla`: `git fetch origin` e mostra `origin/main`.
- `POST /api/rilascio/aggiorna` `{ commit? }`: fetch, `git checkout --detach` nella cartella della versione **nuova** e riavvio di quella soltanto (mai l'attiva). Si puo' fare con persone sopra: per qualche secondo passano all'attiva (la pagina lo dice).
- `POST /api/rilascio/promuovi`: la nuova diventa attiva (rifiutato se e' giu), elenco e percentuale a zero. Nessun riavvio: i figli ricevono `{ ruolo }` via IPC e `PEAK_RUOLO` cambia a runtime (il lavoro notturno controlla il ruolo quando scatta).

**Regola dello schema.** Entrambe le versioni aprono lo stesso database, quindi una versione nuova puo' solo **aggiungere**: tabelle, colonne, impostazioni, campi dei documenti (`KEEP_IF_ABSENT` protegge quelli che il vecchio non conosce). Niente drop o rename finche' la vecchia puo' essere ancora in piedi: prima si promuove, e solo con la versione precedente davvero fuori uso si toglie. `PRAGMA user_version` piu' alto di quello che il codice conosce non rompe la vecchia (`openStore` lo alza solo se < 1, `migrateCatalog` ragiona su `>= 2`). I dati scritti dalla nuova e letti dalla vecchia passano da `parseDoc`/`keepNew` come sempre. Una versione di prima di questo meccanismo (con la `rev` in memoria) non deve mai girare insieme a una di adesso; tornare indietro a un commit di prima e poi avanti e' invece sicuro: a ogni apertura `openStore` porta `rev_counter` almeno alla rev piu' alta in `docs`.

**Stato in memoria di un processo, e cosa se ne fa.**
- `rev` della sync: nel database (sopra).
- Timer del recupero (`push.ts`): ognuno ha i suoi, l'avviso lo «prende» chi arriva prima nel database.
- `codes`/`answered` del login dell'app (`auth.ts`): di un processo; `/auth/*` va sempre all'attiva.
- Lavoro notturno (`index.ts`): solo dove `PEAK_RUOLO` non e' `nuovo`.
- `secret.key` e `vapid.json`: creati con `flag: 'wx'`, due processi che partono insieme leggono la stessa chiave.
- `migrateCatalog` all'avvio: letture dentro la transazione, quindi non puo' riscrivere un documento appena cambiato dall'altro processo.
- File statici (`loadStatic`): letti all'avvio dal checkout di quella versione; per questo ogni versione serve la sua `web/dist`.
- Nessun rate limiter e nessuna cache di dati del database in `server/` (le sessioni si leggono dal database a ogni richiesta; la cache di 30 s e' solo nello smistatore e decide solo la versione). Il limite delle POST dello smistatore e' per processo.
- Non c'e' (ancora) la coalescenza delle notifiche social: se arriva, deve prendere l'avviso nel database come `push.ts`.
