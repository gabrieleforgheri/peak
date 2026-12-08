// Misure e foto dei progressi (HEVY 5.1-5.3): scritture sui documenti `measurement` e vita delle foto in IndexedDB.
// La foto di una voce sta in IndexedDB; sull'account (`photo` nel documento mandato al server) solo con `photosOnAccount`.

import { isoSec, newUuid, type MeasurementDoc } from '@common/docs.ts'
import { hasContent, type MeasurementEntry } from '@common/measurements.ts'
import * as idb from './idb.ts'
import { dropPhoto, photoUrl, preparePhoto } from './photo.ts'
import { batch, getModel, put, remove, rows } from './store.svelte.ts'
import { toDateInput } from './fmt.ts'
import { setSetting } from './actions.ts'

const docOf = (id: string): MeasurementDoc | undefined => {
	const r = rows.get(`measurement:${id}`)
	return r && !r.deleted ? (r.data as MeasurementDoc) : undefined
}

/** Le voci con la data in ms, nella forma delle funzioni pure di common/measurements.ts. */
export const entriesOf = (): MeasurementEntry[] => getModel().measurements.map((x) => ({ ...x, date: x.dateMs }))

/** La voce di quel giorno (una per data), se c'e'. */
export const measurementOnDay = (ms: number): { uuid: string; data: MeasurementDoc } | undefined => {
	const day = toDateInput(ms)
	const found = getModel().measurements.find((x) => toDateInput(x.dateMs) === day)
	return found ? { uuid: found.uuid, data: docOf(found.uuid)! } : undefined
}

/** Tolta la copia locale di una foto che nessuna voce o esercizio richiama piu'. */
export async function dropIfUnused(sha: string | undefined) {
	if (!sha) return
	for (const r of rows.values()) if (!r.deleted && (r.data as { photo?: string } | null)?.photo === sha) return
	await dropPhoto(sha)
}

/** Salva una voce: nuova (`id` null) o modificata; un documento senza valori, nota e foto non esiste (si cancella). */
export function saveMeasurement(id: string | null, doc: MeasurementDoc): string {
	const uuid = id ?? newUuid()
	const prev = id ? docOf(id) : undefined
	if (!hasContent(doc)) { if (id) deleteMeasurement(id); return uuid }
	put('measurement', uuid, doc)
	if (prev?.photo && prev.photo !== doc.photo) void dropIfUnused(prev.photo)
	return uuid
}

/** Elimina la voce (e con lei la sua foto). */
export function deleteMeasurement(id: string) {
	const prev = docOf(id)
	remove('measurement', id)
	void dropIfUnused(prev?.photo)
}

/** Prepara la foto scelta: sta in locale (da caricare solo se l'opzione e' accesa) e ne ritorna lo sha. */
export const preparePhotoFile = (file: Blob): Promise<string> => preparePhoto(file, true)

/** Mette la foto sulla voce (sostituisce quella che c'era); senza voce la crea o usa quella del giorno. Ritorna l'id della voce. */
export async function setEntryPhoto(id: string | null, file: Blob, dateMs = Date.now()): Promise<string> {
	const sha = await preparePhotoFile(file)
	const target = id ? { uuid: id, data: docOf(id) } : measurementOnDay(dateMs)
	return saveMeasurement(target?.uuid ?? null, { ...(target?.data ?? { date: isoSec(dateMs) }), photo: sha })
}

/** Toglie la foto dalla voce: i valori restano; se non c'era altro la voce sparisce. */
export function removeEntryPhoto(id: string) {
	const d = docOf(id)
	if (!d) return
	const { photo: _p, ...rest } = d
	saveMeasurement(id, rest)
}

// ---- foto sull'account ----------------------------------------------------------------------------------------------

export interface PhotoStats { total: number; onAccount: number; deviceOnly: number }

/** Quante foto dei progressi ci sono e quante sono solo su questo dispositivo. */
export async function photoStats(): Promise<PhotoStats> {
	const have = new Map((await idb.allPhotos()).map((p) => [p.sha, p]))
	let total = 0, onAccount = 0
	for (const x of getModel().measurements) {
		if (!x.photo) continue
		total++
		const p = have.get(x.photo)
		if (!p || p.uploaded) onAccount++
	}
	return { total, onAccount, deviceOnly: total - onAccount }
}

/** Foto che andrebbero perse con l'uscita o la cancellazione dei dati locali: quelle solo su questo dispositivo. */
export const deviceOnlyPhotos = async (): Promise<number> => (await photoStats()).deviceOnly

/** Accende o spegne l'opzione. Accesa: le foto locali salgono al prossimo giro di sincronizzazione (la conferma sta nella pagina). */
export const setPhotosOnAccount = (on: boolean) => setSetting('photosOnAccount', on)

/**
 * Spegnendo l'opzione, dopo conferma: le foto gia' sull'account non vi stanno piu'. Il documento riparte senza `photo`,
 * la copia locale resta e il server toglie i byte con la pulizia notturna (nessuna voce li richiama piu').
 */
export async function removePhotosFromAccount() {
	const shas = new Set<string>()
	for (const p of await idb.allPhotos()) if (p.progress && p.uploaded) { shas.add(p.sha); await idb.putPhoto({ ...p, uploaded: false }) }
	batch(() => {
		for (const x of getModel().measurements) if (x.photo && shas.has(x.photo)) put('measurement', x.uuid, docOf(x.uuid)!)
	})
}

/** Dopo «Cancella tutti i dati»: le copie locali delle foto dei progressi non servono piu'. */
export async function dropProgressPhotos() {
	for (const p of await idb.allPhotos()) if (p.progress) await dropPhoto(p.sha)
}

// ---- condividere -------------------------------------------------------------------------------------------------------

/** Foglio di condivisione con il file (Web Share API); dove non c'e', si scarica. */
export async function sharePhoto(sha: string, name: string): Promise<'shared' | 'downloaded' | 'cancelled'> {
	const blob = await (await fetch(await photoUrl(sha))).blob()
	const file = new File([blob], `${name}.jpg`, { type: 'image/jpeg' })
	if (navigator.canShare?.({ files: [file] })) {
		try { await navigator.share({ files: [file], title: name }); return 'shared' } catch (e) { if ((e as Error).name === 'AbortError') return 'cancelled'; throw e }
	}
	const a = document.createElement('a')
	a.href = URL.createObjectURL(blob)
	a.download = file.name
	a.click()
	setTimeout(() => URL.revokeObjectURL(a.href), 10_000)
	return 'downloaded'
}
