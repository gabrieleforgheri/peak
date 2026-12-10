# scripts

## Overview
Strumenti di sviluppo, distribuzione e generazione di file del repo Peak. Gli script `.ts` girano con `node` (type stripping, import da `../server` e `../common`); quelli `.sh` partono dalla radice del repo (`cd "$(dirname "$0")/.."`). `anatomy-src/` contiene solo i contorni sorgente di react-muscle-highlighter (MIT) e la licenza, letti come testo da `gen-anatomy.ts`.

## Interface
Distribuzione e dispositivo
- `build_ipa.sh`: ipa non firmata per AltStore; senza Watch.
- `install_device.sh`: installa Peak con l'app Watch su iPhone e Apple Watch fisici.
- `studio-page.sh [cartella yG]`: rifà schermate e clip della pagina yrb4g.com/studio/peak (vedi [studio-clips](../studio-clips/README.md)).

- `animation-review.ts [exercises.json] [uscita.html]`: pagina locale (un file solo, fuori dal repo) per scegliere a occhio la GIF di ogni voce del catalogo, con punteggio di somiglianza e tutte le info; «Scarica decisioni» da' la nuova `common/animations.json`.

Generatori (i file prodotti sono controllati da test in `common/`)
- `gen-anatomy.ts`: scrive `common/anatomy.ts` e `Peak/Design/MuscleFigureShapes.swift`.
- `gen-glyphs.ts`: scrive `Peak/Design/MachineGlyphShapes.swift` da `common/glyph.ts`.
- `gen-catalog-muscles.ts`: scrive `muscles` e `view` in `common/catalog.json` da `catalog-muscles.txt`.
- `make-sounds.mjs`: sintetizza i suoni in `web/src/sounds/` e `Peak/Sounds/`.

Dati di sviluppo locale
- `dev-session.ts [dati] [sub]`: crea un utente di prova e stampa il cookie `peak`.
- `seed-dev.ts [dati]`: popola l'account `dev`; `create-test-machines.ts [dati]`: aggiunge macchinari di test a `dev` (richiede prima seed-dev).
- `studio-shots.ts [uscita]`: avvia un server di prova e fotografa le schermate.

Controlli
- `check_records.sh` e [check_records](./check_records/README.md): vettori di prova delle regole dei record e della progressione in Swift.

## Invariants
- Gli script non vanno lanciati alla leggera: `install_device.sh`, `build_ipa.sh` e `studio-page.sh` compilano, installano o scrivono fuori dal repo.
- Watch: si accoppia solo se l'app iPhone installata lo incorpora in `Watch/`. `build_ipa.sh` non lo include (AltStore/AltSign non lo firma bene); solo `install_device.sh` aggiunge la dipendenza `PeakWatch` a una copia temporanea di `project.yml` e fa installare prima l'iPhone e poi il Watch.
- `install_device.sh` usa i bundle id di AltStore (`...massimali.<TEAM>`, team letto da `project.yml`) per sostituire l'app senza perdere i dati; non tocca il repo (lavora in `mktemp`, rimosso all'uscita).
- Il file generato non va modificato a mano: si cambia la sorgente (`common/glyph.ts`, `catalog-muscles.txt`, `anatomy-src/`) e si rilancia il generatore.
- `make-sounds.mjs` non sovrascrive `set` e `record` (suoni scelti dall'utente, crediti in `web/src/sounds/CREDITS.md`) e richiede macOS (`afconvert`).
- Gli script dev operano su `data/` (o la cartella passata) e non devono puntare ai dati di produzione.
- `studio-page.sh` va rilanciato a ogni versione di Peak, poi in yG: test, commit, deploy; il deploy non lo fa lo script.

## Side Effects
- `build_ipa.sh`: cancella `build/`, esegue `xcodegen generate`, `xcodebuild archive`, firma ad-hoc, scrive `build/Peak.ipa`.
- `install_device.sh`: rsync del working tree in una cartella temporanea, `xcodegen`, `xcodebuild` con `-allowProvisioningUpdates`, `devicectl` installa su iPhone e (se presente) disinstalla e reinstalla sul Watch. Con ID Apple gratuito la firma dura 7 giorni.
- `studio-page.sh`: cancella `studio-clips/shots` e `renders`, rigenera, esegue `npx hyperframes@0.8.166`, `ffmpeg`, `cwebp`, e copia mp4 e webp in `<yG>/public/peak-studio` (default `~/Developer/yG`); usa Chrome e playwright-core.
- `gen-*.ts` e `make-sounds.mjs`: sovrascrivono i file di destinazione indicati sopra.
- `seed-dev.ts`, `create-test-machines.ts`, `dev-session.ts`: scrivono nel database locale (`server/store.ts`).
- `check_records.sh`: compila in una cartella temporanea e stampa l'esito.

## Verification
- Run: `npm test` (`node --test common/ server/`, controlla anche che i file generati siano aggiornati); `scripts/check_records.sh` per le regole dei record e della progressione in Swift.
