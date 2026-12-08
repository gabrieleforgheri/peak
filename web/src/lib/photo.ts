// Foto dei macchinari: ridotta a 640 px sul lato lungo (1080 quelle dei progressi) e ricompressa in JPEG (come Utils/ImageStore.swift),
// indirizzata dal suo sha256. Resta in IndexedDB finché non è sul server; poi si legge da lì anche offline.

import * as idb from './idb.ts'

const MAX_SIDE = 640
// i progressi si guardano a tutto schermo. ponytail: il backup porta le foto in base64 e l'importazione accetta 32 MB (circa 130 foto così);
// per averne di più sull'account serve un backup con le foto a parte
const PROGRESS_SIDE = 1080
// il server accetta fino a 1 MB: 640 px a qualita' 0.75 e' di solito sotto i 100 KB, ma una foto molto ricca di dettagli puo' pesare di piu'
const MAX_BYTES = 900_000
const urls = new Map<string, string>()

const hex = (buf: ArrayBuffer) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('')

/**
 * Prepara una foto scelta o scattata: la salva in locale (da caricare) e restituisce lo sha256.
 * `progress`: foto dei progressi, privata (sale sull'account solo se l'utente accende l'opzione).
 */
export async function preparePhoto(file: Blob, progress = false): Promise<string> {
	const bmp = await createImageBitmap(file, { imageOrientation: 'from-image' })
	const scale = Math.min(1, (progress ? PROGRESS_SIDE : MAX_SIDE) / Math.max(bmp.width, bmp.height))
	const canvas = document.createElement('canvas')
	canvas.width = Math.max(1, Math.round(bmp.width * scale))
	canvas.height = Math.max(1, Math.round(bmp.height * scale))
	canvas.getContext('2d')!.drawImage(bmp, 0, 0, canvas.width, canvas.height)
	bmp.close()
	const jpeg = (q: number) => new Promise<Blob>((ok, ko) => canvas.toBlob((b) => (b ? ok(b) : ko(new Error('jpeg'))), 'image/jpeg', q))
	let blob = await jpeg(0.75)
	// sopra il limite del server si ricomprime con qualita' piu' bassa (di solito non serve)
	for (const q of [0.6, 0.45]) if (blob.size > MAX_BYTES) blob = await jpeg(q)
	const sha = hex(await crypto.subtle.digest('SHA-256', await blob.arrayBuffer()))
	await idb.putPhoto({ sha, blob, uploaded: false, ...(progress ? { progress: true } : {}) })
	urls.set(sha, URL.createObjectURL(blob))
	return sha
}

/** L'indirizzo da mostrare: la copia locale se c'è, altrimenti il server (il service worker la tiene in cache). */
export async function photoUrl(sha: string): Promise<string> {
	const known = urls.get(sha)
	if (known) return known
	const row = await idb.getPhoto(sha)
	if (!row) return `/api/photos/${sha}`
	const url = URL.createObjectURL(row.blob)
	urls.set(sha, url)
	return url
}

/** Toglie la copia locale di una foto (solo se nessun documento la richiama piu'): chi chiama lo ha gia' verificato. */
export async function dropPhoto(sha: string): Promise<void> {
	const u = urls.get(sha)
	if (u) { URL.revokeObjectURL(u); urls.delete(sha) }
	await idb.deletePhoto(sha)
}
