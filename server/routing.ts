// «Blu e verde»: chi va a quale versione. Funzioni pure, senza disco né rete: le usa lo smistatore (switchboard.ts).
// Un utente è sempre sulla stessa versione a parità di stato: o è nell'elenco per nome, o il suo «secchio»
// (hash stabile dell'id, 0-99) è sotto la percentuale. Alzare la percentuale aggiunge persone, non ne sposta mai indietro.

import { createHash } from 'node:crypto'

export type Slot = 'blu' | 'verde'
export const SLOTS: readonly Slot[] = ['blu', 'verde']

export interface Rilascio {
  /** La versione stabile; l'altra è la «nuova». */
  attivo: Slot
  /** Username (minuscolo) che stanno sulla nuova. */
  utenti: string[]
  /** 0-100: quanti degli altri stanno sulla nuova. */
  percentuale: number
  /** Ultimo commit visto in ogni versione (breve). */
  commit: Record<Slot, string>
}

export const RILASCIO_INIZIALE = (): Rilascio => ({ attivo: 'blu', utenti: [], percentuale: 0, commit: { blu: '', verde: '' } })

export const altro = (s: Slot): Slot => (s === 'blu' ? 'verde' : 'blu')
export const nuovoDi = (r: Rilascio): Slot => altro(r.attivo)

/** Un username come lo si confronta: senza spazi, minuscolo. */
export const normName = (s: string) => s.trim().toLowerCase()

/** Valida un elenco di username dall'esterno (null se non va bene). */
export function parseUtenti(raw: unknown): string[] | null {
  if (!Array.isArray(raw) || raw.length > 100) return null
  const out: string[] = []
  for (const x of raw) {
    if (typeof x !== 'string') return null
    const n = normName(x)
    if (n.length === 0 || n.length > 64) return null
    if (!out.includes(n)) out.push(n)
  }
  return out
}

export const percentualeOk = (p: unknown): p is number => typeof p === 'number' && Number.isInteger(p) && p >= 0 && p <= 100

/** Il file `rilascio.json` letto con diffidenza: qualunque cosa non vada = stato iniziale, cioè tutti sull'attivo. */
export function parseRilascio(raw: unknown): Rilascio {
  const r = raw as Partial<Rilascio> | null
  if (!r || typeof r !== 'object') return RILASCIO_INIZIALE()
  const utenti = parseUtenti(r.utenti)
  if ((r.attivo !== 'blu' && r.attivo !== 'verde') || !utenti || !percentualeOk(r.percentuale)) return RILASCIO_INIZIALE()
  const c = (r.commit ?? {}) as Partial<Record<Slot, unknown>>
  const hex = (v: unknown) => (typeof v === 'string' && /^[0-9a-f]{0,40}$/.test(v) ? v : '')
  return { attivo: r.attivo, utenti, percentuale: r.percentuale, commit: { blu: hex(c.blu), verde: hex(c.verde) } }
}

/** Il secchio di un utente: stabile nel tempo, indipendente dallo stato. */
export const secchio = (userId: number): number => createHash('sha256').update(`peak-rilascio:${userId}`).digest().readUInt32BE(0) % 100

export interface Persona { id: number; username: string }

/** Questo utente sta sulla versione nuova? Chi non è identificato (nessuna sessione) mai. */
export function vaAlNuovo(r: Rilascio, u: Persona | null): boolean {
  if (!u) return false
  return r.utenti.includes(normName(u.username)) || secchio(u.id) < r.percentuale
}

/**
 * La versione a cui mandare la richiesta, o null se nessuna è in piedi. Se quella voluta è giù si passa all'altra
 * (fail open): meglio la versione sbagliata che nessuna.
 */
export function slotPer(r: Rilascio, u: Persona | null, su: Record<Slot, boolean>): Slot | null {
  const voluto = vaAlNuovo(r, u) ? nuovoDi(r) : r.attivo
  if (su[voluto]) return voluto
  return su[altro(voluto)] ? altro(voluto) : null
}
