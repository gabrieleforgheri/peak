// L'allenamento in corso (HEVY.md 1.2-1.9): le operazioni sulla tabella delle serie. La logica (quali righe, che valori, chi viene dopo)
// sta in common/session.ts; qui si scrivono i documenti. Ogni funzione rilegge il modello da sola, e dentro un batch() non lo rilegge
// più: il modello si aggiorna solo a batch finito. Tutto locale e sincrono, così la spunta è immediata anche senza rete.

import { MAX_ROWS, MAX_WEIGHT, isoSec, newUuid, type PlanRow, type RowType, type SetDoc, type TemplateItem } from '@common/docs.ts'
import { defaultBarWeightFor, round2, type Measure } from '@common/domain.ts'
import { suggestedGlyph } from '@common/glyph.ts'
import { blankItem, joinSuperset, leaveSuperset, removeItem, replaceItem, summarizeRows } from '@common/plan.ts'
import {
  columnsOf, convertRows, prefillRows, previousRows, previousSets, previousWorkout, rowType, tableRows, tickValues,
  type Field, type PrevSet, type TickRef, type TRow,
} from '@common/session.ts'
import { deleteSet, patchExercise, saveTemplate, setPlan, todayItems } from './actions.ts'
import { liveRecords, type RecordKind } from '@common/live-records.ts'
import { fromUnit, toUnit, unitOf } from './fmt.ts'
import { batch, getModel, put, rows } from './store.svelte.ts'
import type { Ex, SetItem, Wk } from './types.ts'

const now = () => isoSec(Date.now())
const clean = <T extends object>(o: T): T => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined)) as T

// ---- la volta scorsa --------------------------------------------------------------------------------------------------

/** Le serie dell'allenamento di riferimento (impostazione «precedente»: ultima volta in assoluto o nella stessa scheda). */
export function previousOf(wk: Wk, ex: Ex): PrevSet[] {
	const m = getModel()
	const sets = ex.sets.filter((s) => s.exercise === ex.uuid) as PrevSet[]
	const id = previousWorkout(ex.uuid, { uuid: wk.uuid, template: wk.template }, m.workouts.map((w) => ({ uuid: w.uuid, date: w.dateMs, template: w.template, ended: !w.isActive })), sets, m.settings.previousFrom)
	return previousSets(ex.uuid, id, sets)
}

/** Quale linea (due arti o uno) riprende una serie nuova: quella dell'ultima serie di lavoro, in questo allenamento o altrimenti in archivio. */
export function lastArm(wk: Wk, ex: Ex): boolean {
	if (ex.limbs !== 'either') return false
	const last = [...wk.sets].reverse().find((s) => s.exercise === ex.uuid && !s.isWarmup) ?? ex.sets.find((s) => !s.isWarmup)
	return last?.singleArm === true
}

export const previousRowsFor = (prev: PrevSet[], trows: TRow[], arm: boolean) =>
	previousRows(prev, trows.map((r) => ({ warmup: rowType(r) === 'warmup', arm: r.set ? r.set.singleArm === true : arm })))

// ---- record in diretta (1.15) ---------------------------------------------------------------------------------------------

/**
 * I tipi di record che una serie fatta batte rispetto a tutto quello che c'era prima (common/live-records.ts): le altre serie dello
 * stesso macchinario e della stessa linea (a due arti o a uno), e i massimali scritti a mano. Si calcola, non si salva; la prima volta
 * che si fa un esercizio non c'e' niente da festeggiare (il massimale resta comunque nello storico).
 */
export function recordsOfSet(ex: Ex, set: SetItem): RecordKind[] {
	if (set.isWarmup || set.noRecord) return []
	const arm = ex.limbs === 'either' && set.singleArm
	const before = ex.sets.filter((s) => s.uuid !== set.uuid && !s.isWarmup && !s.noRecord && s.createdAt <= set.createdAt && (ex.limbs !== 'either' || s.singleArm === arm))
	const manual = (arm ? ex.armRecords : ex.records).filter((r) => !r.isAuto && r.date <= set.createdAt)
	return liveRecords(ex.measure, set, [...before, ...manual])
}

// ---- come si legge il peso ------------------------------------------------------------------------------------------------

/**
 * Il peso nel campo: il totale, un lato (totale = 2 x + sbarra) o solo i dischi (tolta la sbarra), secondo il macchinario; si
 * salva sempre il totale in kg. `toField` e `toKg` sono nell'unità scelta (come AddSetSheet).
 */
export function weightCodec(ex: Ex) {
	const u = unitOf(ex)
	const barKg = ex.barWeight ?? defaultBarWeightFor(ex.glyphName ?? suggestedGlyph(ex.name, ex.muscleGroup), ex.name)
	const bar = toUnit(barKg, u)
	const side = ex.perSide === true
	const rel = !side && ex.weightDisplay === 'relative' && bar > 0
	const mode: 'total' | 'side' | 'rel' = side ? 'side' : rel ? 'rel' : 'total'
	return {
		mode, bar, unit: u,
		toField: (kg: number): number => { const v = toUnit(kg, u); return side ? Math.max(0, round2((v - bar) / 2)) : rel ? Math.max(0, round2(v - bar)) : v },
		// oltre MAX_WEIGHT il server scarta l'intero documento: un tasto di troppo terrebbe l'allenamento solo qui
		toKg: (v: number): number => Math.min(MAX_WEIGHT, fromUnit(side ? round2(v * 2 + bar) : rel ? round2(v + bar) : v, u)),
	}
}

// ---- piano e righe ---------------------------------------------------------------------------------------------------------

function ctx(wkId: string, exercise: string) {
	const wk = getModel().wkById.get(wkId)
	if (!wk) return null
	const items = todayItems(wk)
	const item = items.find((i) => i.exercise === exercise)
	if (!item) return null
	const sets = wk.sets.filter((s) => s.exercise === exercise)
	return { wk, items, item, sets, trows: tableRows(item, sets) }
}

/** L'esercizio con le sue righe aggiornate: i vecchi campi seguono (`summarizeRows`), un elenco vuoto si toglie. */
function withRows(item: TemplateItem, rowsOf: PlanRow[]): TemplateItem {
	const { rows: _old, ...rest } = item
	return { ...rest, ...summarizeRows(rowsOf), ...(rowsOf.length ? { rows: rowsOf } : {}) }
}

const savePlan = (wk: Wk, items: TemplateItem[], exercise: string, next: TemplateItem) => setPlan(wk.uuid, items.map((i) => (i.exercise === exercise ? next : i)))

/**
 * La riga da toccare, in un allenamento in corso: se è una di quelle «virtuali» del vecchio `sets` (mai scritte), il vecchio
 * significato diventa `rows` adesso, al primo tocco. Mai per un allenamento concluso.
 */
function touch(c: NonNullable<ReturnType<typeof ctx>>, rowId: string): { item: TemplateItem; id: string; kind: TRow['kind'] } | null {
	const target = c.trows.find((r) => r.id === rowId)
	if (!target) return null
	if (target.kind !== 'virtual' || !c.wk.isActive) return { item: c.item, id: rowId, kind: target.kind }
	const converted = convertRows(c.item, c.sets)
	const row = converted[c.sets.length + Number(rowId.slice(1))]
	return row ? { item: withRows(c.item, converted), id: row.id, kind: 'plan' } : null
}

export interface RowEdit { weight?: number | null; reps?: number | null; seconds?: number | null; distance?: number | null; type?: RowType }

const applyToRow = (r: PlanRow, p: RowEdit): PlanRow => {
	const n: PlanRow = { ...r }
	if (p.type !== undefined) n.type = p.type
	if ('weight' in p) n.weight = p.weight ?? null
	if ('reps' in p) { n.repsMin = p.reps ?? 0; n.repsMax = p.reps ?? 0 }
	if ('seconds' in p) { if (p.seconds) n.seconds = p.seconds; else delete n.seconds }
	if ('distance' in p) { if (p.distance) n.distance = p.distance; else delete n.distance }
	return n
}

/** Scrive i valori di una serie già fatta; un campo svuotato non cancella la serie (resta com'era). */
function patchSetValues(uuid: string, p: RowEdit) {
	const r = rows.get(`set:${uuid}`)
	if (!r || r.deleted) return
	const d = { ...(r.data as SetDoc) }
	if (typeof p.weight === 'number') d.weight = p.weight
	if (typeof p.reps === 'number') d.reps = p.reps
	if ('seconds' in p) d.seconds = p.seconds || undefined
	if ('distance' in p) d.distance = p.distance || undefined
	if (p.type !== undefined) { d.isWarmup = p.type === 'warmup'; d.type = p.type === 'failure' || p.type === 'drop' ? p.type : undefined }
	put('set', uuid, clean(d))
}

/** Cambia i valori o il tipo di una riga: la riga prevista, e la serie se è già spuntata (le due restano uguali, così togliere la spunta non perde nulla). */
export function editRow(wkId: string, exercise: string, rowId: string, p: RowEdit) {
	const c = ctx(wkId, exercise)
	const t = c && touch(c, rowId)
	if (!c || !t) return
	const target = c.trows.find((r) => r.id === rowId)!
	batch(() => {
		if (target.set) patchSetValues(target.set.uuid, p)
		if (c.wk.isActive && t.kind === 'plan' && t.item.rows) {
			savePlan(c.wk, c.items, exercise, withRows(t.item, t.item.rows.map((r) => (r.id === t.id ? applyToRow(r, p) : r))))
		}
	})
}

// ---- la spunta ---------------------------------------------------------------------------------------------------------------

export type Tick =
	| { kind: 'ticked'; uuid: string; isPR: boolean; type: RowType }
	| { kind: 'unticked' }
	| { kind: 'missing'; field: Field; rowId: string }
	| { kind: 'ignored' }

// un doppio tocco non deve spuntare e subito togliere (l'uuid della serie è quello della riga): si ignora il secondo
// (di un esercizio: la riga «virtuale» cambia id appena spuntata, e il secondo tocco arriva già sulla riga col nuovo id)
const lastToggle = new Map<string, { t: number; ids: string[] }>()

const RPE_KEY = 'peak.rpe'
const pendingRpe = (): Record<string, number> => { try { return JSON.parse(localStorage.getItem(RPE_KEY) ?? '{}') } catch { return {} } }
export const pendingRpeOf = (rowId: string): number | null => pendingRpe()[rowId] ?? null
function savePendingRpe(rowId: string, rpe: number | null) {
	const all = pendingRpe()
	if (rpe === null) delete all[rowId]; else all[rowId] = rpe
	try { localStorage.setItem(RPE_KEY, JSON.stringify(all)) } catch { /* senza archivio il valore vale finché la pagina è aperta */ }
}

/**
 * Spunta la riga (crea la serie con l'uuid della riga) o, se è già spuntata, toglie la spunta (cancella la serie: rispuntando
 * torna lo stesso uuid). Un campo obbligatorio ancora vuoto non si riempie con uno 0: si dice quale, per metterci il cursore.
 * `prev` e `hint` sono il grigio della riga (volta scorsa e consiglio di carico, in kg).
 */
export function toggleRow(
	wkId: string, exercise: string, rowId: string,
	g: { measure: Measure | undefined; arm: boolean; prev: TickRef | null; hint: { weight: number | null; reps: number | null } | null },
): Tick {
	const t0 = Date.now()
	const last = lastToggle.get(exercise)
	if (last && t0 - last.t < 400 && last.ids.includes(rowId)) return { kind: 'ignored' }
	const c = ctx(wkId, exercise)
	if (!c || !c.wk.isActive) return { kind: 'ignored' }
	const target = c.trows.find((r) => r.id === rowId)
	if (!target) return { kind: 'ignored' }
	if (target.set) {
		lastToggle.set(exercise, { t: t0, ids: [rowId] })
		deleteSet(target.set.uuid)
		return { kind: 'unticked' }
	}
	const row = target.row!
	const v = tickValues(g.measure, row, g.prev, g.hint)
	if ('missing' in v) return { kind: 'missing', field: v.missing, rowId }
	const t = touch(c, rowId)!
	const cols = columnsOf(g.measure)
	const type = row.type
	let uuid = t.id
	batch(() => {
		const written = applyToRow(t.item.rows?.find((r) => r.id === t.id) ?? row, {
			...(cols.includes('weight') ? { weight: v.weight } : {}), ...(cols.includes('reps') ? { reps: v.reps } : {}),
			...(cols.includes('seconds') ? { seconds: v.seconds ?? null } : {}), ...(cols.includes('distance') ? { distance: v.distance ?? null } : {}),
		})
		const list = t.item.rows ? t.item.rows.map((r) => (r.id === t.id ? written : r)) : [written]
		savePlan(c.wk, c.items, exercise, withRows(t.item, list))
		uuid = t.id
		const order = c.wk.sets.reduce((m, s) => Math.max(m, s.order), -1) + 1
		put('set', uuid, clean<SetDoc>({
			workout: wkId, exercise, weight: v.weight, reps: v.reps, rpe: pendingRpeOf(rowId) ?? pendingRpeOf(uuid), isWarmup: type === 'warmup', order, createdAt: now(), noRecord: false,
			singleArm: g.arm, type: type === 'failure' || type === 'drop' ? type : undefined, seconds: v.seconds, distance: v.distance,
		}))
	})
	lastToggle.set(exercise, { t: t0, ids: [rowId, uuid] })
	savePendingRpe(uuid, null)
	return { kind: 'ticked', uuid, isPR: getModel().wkById.get(wkId)?.sets.find((s) => s.uuid === uuid)?.isPR ?? false, type }
}

/** Rende «vera» una riga virtuale del vecchio `sets` (le dà un id suo, scrivendo le serie previste) e ne dà l'id; per le altre è l'id che c'è. */
export function materialize(wkId: string, exercise: string, rowId: string): string | null {
	const c = ctx(wkId, exercise)
	const target = c?.trows.find((r) => r.id === rowId)
	const t = c && target && touch(c, rowId)
	if (!c || !target || !t) return null
	if (t.kind !== target.kind) savePlan(c.wk, c.items, exercise, t.item)
	return t.id
}

/** L'RPE di una riga: sulla serie se è già spuntata, altrimenti si tiene da parte (anche chiudendo la pagina) fino alla spunta. */
export function setRpe(wkId: string, exercise: string, rowId: string, rpe: number | null) {
	const set = getModel().wkById.get(wkId)?.sets.find((s) => s.uuid === rowId)
	if (set) { const r = rows.get(`set:${set.uuid}`); if (r && !r.deleted) put('set', set.uuid, { ...(r.data as SetDoc), rpe }); return }
	const id = materialize(wkId, exercise, rowId)
	if (id) savePendingRpe(id, rpe)
}

// ---- riscaldamento inserito in un colpo (1.10) -------------------------------------------------------------------------------

/** Il carico di arrivo proposto: il peso della prima riga di lavoro (fatta o prevista), altrimenti l'ultima volta, altrimenti il massimale. In kg, null se non c'e' niente. */
export function warmupTarget(wk: Wk, ex: Ex): number | null {
	const c = ctx(wk.uuid, ex.uuid)
	const first = c?.trows.find((r) => rowType(r) !== 'warmup')
	const own = first ? (first.set ? first.set.weight : first.row?.weight ?? null) : null
	if (own && own > 0) return own
	const last = previousOf(wk, ex).find((s) => !s.isWarmup)
	return last && last.weight > 0 ? last.weight : ex.best && ex.best.weight > 0 ? ex.best.weight : null
}

/** Mette le serie di riscaldamento (peso in kg, ripetizioni) in cima alla tabella dell'esercizio; in un allenamento concluso no. Dice quante ne ha messe. */
export function insertWarmup(wkId: string, exercise: string, steps: { weight: number; reps: number }[]): number {
	const c = ctx(wkId, exercise)
	if (!c || !c.wk.isActive) return 0
	const base = c.item.rows ? c.item.rows : convertRows(c.item, c.sets)
	const add: PlanRow[] = steps.slice(0, Math.max(0, MAX_ROWS - base.length)).map((s) => ({ id: newUuid(), type: 'warmup', weight: s.weight, repsMin: s.reps, repsMax: s.reps }))
	if (!add.length) return 0
	savePlan(c.wk, c.items, exercise, withRows(c.item, [...add, ...base]))
	return add.length
}

// ---- aggiungere e togliere righe ---------------------------------------------------------------------------------------------

/** Una riga in più in fondo, con i valori dell'ultima serie di lavoro (in grigio: si spuntano o si cambiano). In un allenamento concluso si usa il foglio della serie. */
export function addRow(wkId: string, exercise: string): string | null {
	const c = ctx(wkId, exercise)
	if (!c || !c.wk.isActive) return null
	const base = c.item.rows ? c.item.rows : convertRows(c.item, c.sets)
	if (base.length >= MAX_ROWS) return null
	const last = [...base].reverse().find((r) => r.type !== 'warmup') ?? base[base.length - 1]
	const row: PlanRow = { id: newUuid(), type: 'normal', weight: last?.weight ?? null, repsMin: last?.repsMin ?? 0, repsMax: last?.repsMax ?? 0, ...(last?.seconds ? { seconds: last.seconds } : {}), ...(last?.distance ? { distance: last.distance } : {}) }
	savePlan(c.wk, c.items, exercise, withRows(c.item, [...base, row]))
	return row.id
}

/** Toglie la riga (e la serie, se spuntata). Un allenamento concluso non ha righe previste: si cancella solo la serie. */
export function removeRow(wkId: string, exercise: string, rowId: string) {
	const c = ctx(wkId, exercise)
	const t = c && touch(c, rowId)
	if (!c || !t) return
	const target = c.trows.find((r) => r.id === rowId)!
	batch(() => {
		if (target.set) deleteSet(target.set.uuid)
		if (c.wk.isActive && t.kind === 'plan' && t.item.rows) savePlan(c.wk, c.items, exercise, withRows(t.item, t.item.rows.filter((r) => r.id !== t.id)))
	})
	savePendingRpe(rowId, null)
}

// ---- gli esercizi della lista ----------------------------------------------------------------------------------------------

/** Aggiunge esercizi alla lista: ognuno con tante righe quante serie l'ultima volta (stessi pesi, ripetizioni e tipi), o una riga vuota. */
export function addExercises(wkId: string, exs: Ex[]): string[] {
	const wk = getModel().wkById.get(wkId)
	if (!wk) return []
	const items = todayItems(wk)
	const added: string[] = []
	const next = [...items]
	for (const ex of exs) {
		if (next.some((i) => i.exercise === ex.uuid)) continue
		const arm = lastArm(wk, ex)
		const prev = previousOf(wk, ex).filter((s) => (s.singleArm === true) === arm)
		next.push(withRows(blankItem(ex.uuid), prefillRows(prev)))
		added.push(ex.uuid)
	}
	if (added.length) setPlan(wkId, next)
	return added
}

/** Toglie l'esercizio dalla lista, con le sue serie. */
export function removeExercise(wkId: string, exercise: string) {
	const wk = getModel().wkById.get(wkId)
	if (!wk) return
	batch(() => {
		for (const s of wk.sets) if (s.exercise === exercise) deleteSet(s.uuid)
		setPlan(wkId, removeItem(todayItems(wk), exercise))
	})
}

/** Al posto di un esercizio ne mette un altro: le serie già fatte si cancellano (le righe restano, da rifare con l'altro macchinario). */
export function replaceExercise(wkId: string, from: string, to: string) {
	const wk = getModel().wkById.get(wkId)
	if (!wk) return
	const items = todayItems(wk)
	if (items.some((i) => i.exercise === to)) return
	batch(() => {
		for (const s of wk.sets) if (s.exercise === from) deleteSet(s.uuid)
		// le note erano per il macchinario di prima
		setPlan(wkId, replaceItem(items, from, to).map((i) => { if (i.exercise !== to) return i; const { note: _n, today: _t, ...rest } = i; return rest }))
	})
}

export function reorderExercises(wkId: string, order: string[]) {
	const wk = getModel().wkById.get(wkId)
	if (!wk) return
	const items = todayItems(wk)
	setPlan(wkId, [...order.flatMap((e) => items.filter((i) => i.exercise === e)), ...items.filter((i) => !order.includes(i.exercise))])
}

export function setSuperset(wkId: string, exercises: string[]) {
	const wk = getModel().wkById.get(wkId)
	if (wk) setPlan(wkId, joinSuperset(todayItems(wk), exercises))
}
export function clearSuperset(wkId: string, exercise: string) {
	const wk = getModel().wkById.get(wkId)
	if (wk) setPlan(wkId, leaveSuperset(todayItems(wk), exercise))
}

// ---- recupero e note ---------------------------------------------------------------------------------------------------------

/** Il recupero di un macchinario: `'off'` timer spento, `'default'` quello generale, o i secondi. Vale per il macchinario e toglie quello scritto nella riga di oggi. */
export function setExerciseRest(wkId: string, exercise: string, rest: 'off' | 'default' | number) {
	const wk = getModel().wkById.get(wkId)
	if (!wk) return
	const items = todayItems(wk)
	batch(() => {
		const r = rows.get(`exercise:${exercise}`)
		if (r && !r.deleted) {
			const { restOff: _o, ...d } = r.data as Record<string, unknown>
			put('exercise', exercise, clean({ ...d, restSeconds: typeof rest === 'number' ? rest : 0, restOff: rest === 'off' ? true : undefined }) as never)
		}
		const item = items.find((i) => i.exercise === exercise)
		if (item && item.rest !== undefined) { const { rest: _r, ...without } = item; savePlan(wk, items, exercise, without) }
	})
}

export type NoteLevel = 'exercise' | 'template' | 'today'

/** Una nota: fissata al macchinario, alla scheda (la riga di oggi e, subito, quella della scheda se la contiene ancora) o solo di oggi. */
export function setNote(wkId: string, exercise: string, level: NoteLevel, text: string) {
	const wk = getModel().wkById.get(wkId)
	if (!wk) return
	const v = text.trim()
	if (level === 'exercise') { patchExercise(exercise, { notes: v }); return }
	const items = todayItems(wk)
	const item = items.find((i) => i.exercise === exercise)
	if (!item) return
	batch(() => {
		const next: TemplateItem = { ...item }
		const key = level === 'template' ? 'note' : 'today'
		if (v) next[key] = v; else delete next[key]
		savePlan(wk, items, exercise, next)
		const tpl = getModel().tplById.get(wk.template)
		const at = tpl?.items.findIndex((i) => i.exercise === exercise) ?? -1
		if (level === 'template' && tpl && at >= 0) {
			saveTemplate(tpl.uuid, tpl.name, tpl.items.map((i, k) => { if (k !== at) return i; const { note: _x, ...r } = i; return v ? { ...r, note: v } : r }))
		}
	})
}

/** Le tre note di un esercizio nella lista di oggi, con il livello. */
export function notesOf(ex: Ex, item: TemplateItem): { level: NoteLevel; text: string }[] {
	return [
		...(ex.notes ? [{ level: 'exercise' as const, text: ex.notes }] : []),
		...(item.note ? [{ level: 'template' as const, text: item.note }] : []),
		...(item.today ? [{ level: 'today' as const, text: item.today }] : []),
	]
}

/** Il colore della barra di un superset: un giro dei sei colori dei gruppi muscolari. */
export const ssColor = (n: number): string => `var(--${(['petto', 'schiena', 'gambe', 'spalle', 'braccia', 'core'] as const)[(n - 1) % 6]})`
