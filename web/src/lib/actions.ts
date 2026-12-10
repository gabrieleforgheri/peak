// Le operazioni dell'utente sui documenti. Niente logica di record qui: i massimali automatici e i PR si
// derivano dalle serie (common/records.ts), quindi cancellare o modificare una serie basta a tenerli giusti.

import { isoSec, newUuid, MAX_WORKOUT_PHOTOS, MUSCLE_GROUPS, type CoachSetting, type DocDataMap, type ExerciseDoc, type Kind, type MuscleGroup, type SetDoc, type TemplateDoc, type TemplateItem, type WorkoutDoc } from '@common/docs.ts'
import { settingsForUnitChange, type Unit } from '@common/domain.ts'
import { editTimes, endPause, startPause } from '@common/stats.ts'
import { addItem, hasPlanChanges, moveItem, placeDays, planChanges, removeItem, replaceItem, sessionItems, updatedTemplateItems, withNewRowIds, type PlanChanges, type PlanSet } from '@common/plan.ts'
import type { AnyRecord } from '@common/records.ts'
import { activeProgram, daysOf } from './derive.ts'
import { batch, getModel, put, remove, rows } from './store.svelte.ts'
import { norm, type CatalogEntry } from '@common/catalog.ts'
import { catalogDefaults, loadCatalog } from './catalog.ts'
import { programDayItems, type Program, type ProgramDay } from '@common/programs.ts'
import { lang, pick } from './i18n.ts'
import type { GeneratedProgram } from '@common/coach.ts'
import type { Ex, Tpl, Wk } from './types.ts'

const docOf = <K extends Kind>(kind: K, uuid: string): DocDataMap[K] | undefined => {
	const r = rows.get(`${kind}:${uuid}`)
	return r && !r.deleted ? (r.data as DocDataMap[K]) : undefined
}

const now = () => isoSec(Date.now())

// ---- allenamenti ---------------------------------------------------------------------------------------------

export const focusRaw = (groups: Iterable<MuscleGroup>): string => {
	const set = new Set(groups)
	return MUSCLE_GROUPS.filter((g) => set.has(g)).join(',')
}

/** Con una scheda: lista già pronta (una copia), nome della scheda se non ne dai uno, gruppi presi dagli esercizi. */
export function startWorkout(name: string, focus: Iterable<MuscleGroup>, template?: Tpl): string {
	const id = newUuid()
	const exById = getModel().exById
	// una copia: le serie previste prendono id nuovi, sennò due allenamenti della stessa scheda creerebbero serie con lo stesso uuid
	const plan = withNewRowIds((template?.items ?? []).filter((i) => exById.has(i.exercise)))
	const groups = template ? plan.map((i) => exById.get(i.exercise)!.muscleGroup) : focus
	put('workout', id, {
		date: now(), endedAt: null, note: '', name: name.trim() || template?.name || '', focus: focusRaw(groups),
		template: template?.uuid ?? '', plan,
	})
	return id
}

export function patchWorkout(id: string, patch: Partial<WorkoutDoc>) {
	const d = docOf('workout', id)
	if (d) put('workout', id, { ...d, ...patch })
}

/** Chiude l'allenamento; se era in pausa, la pausa si chiude adesso e il suo tempo entra nel totale. */
export function endWorkout(id: string) {
	const d = docOf('workout', id)
	if (!d) return
	const { pausedAt: _p, paused: _t, ...rest } = d
	const p = endPause({ paused: d.paused ?? 0, pausedAt: d.pausedAt ? Date.parse(d.pausedAt) : null }, Date.now())
	put('workout', id, { ...rest, endedAt: now(), ...(p.paused ? { paused: p.paused } : {}) })
}

/** «Termina»: chiude e salva subito; chi lo vede parte dal valore scelto in Impostazioni. Nome, foto e il resto si cambiano dopo, dal riepilogo. */
export function finishWorkout(id: string) {
	batch(() => {
		endWorkout(id)
		const d = docOf('workout', id)
		if (d && !d.visibility && getModel().settings.defaultVisibility === 'friends') put('workout', id, { ...d, visibility: 'friends' as const })
	})
}

/** «Ripeti» un allenamento concluso (4.3): uno nuovo, in corso, con gli stessi esercizi e gli obiettivi di quello che si è fatto. */
export function repeatWorkout(wk: Wk): string {
	const exById = getModel().exById
	const plan = withNewRowIds(itemsFromWorkout(wk))
	const id = newUuid()
	put('workout', id, { date: now(), endedAt: null, note: '', name: wk.name, focus: focusRaw(plan.map((i) => exById.get(i.exercise)!.muscleGroup)), template: wk.template, plan })
	return id
}

/** Un allenamento già fatto, in un giorno passato (4.2): finito, di un'ora, a mezzogiorno di quel giorno (oggi: l'ora che si è appena chiusa). Poi si aggiusta dalla sessione. */
export function startPastWorkout(day: Date): string {
	const end = Math.min(Date.now(), new Date(day.getFullYear(), day.getMonth(), day.getDate(), 13).getTime())
	const id = newUuid()
	put('workout', id, { date: isoSec(end - 3_600_000), endedAt: isoSec(end), note: '', name: '', focus: '', template: '', plan: [] })
	return id
}

/**
 * La pagina di salvataggio (7.1): nome, descrizione, foto e chi lo vede; poi, se era in corso, lo chiude. `times` cambia a mano inizio e/o
 * durata (si applica dopo la chiusura: così la durata è esatta). `visibility` assente = solo tu; `photos` vuoto = nessuna.
 */
export function saveWorkout(id: string, d: { name: string; note: string; photos: string[]; visibility: 'me' | 'friends'; times?: { date?: number; seconds?: number } }) {
	const w = getModel().wkById.get(id)
	const raw = docOf('workout', id)
	if (!w || !raw) return
	batch(() => {
		const { photos: _p, visibility: _v, ...rest } = raw
		put('workout', id, { ...rest, name: d.name.trim(), note: d.note, ...(d.photos.length ? { photos: d.photos.slice(0, MAX_WORKOUT_PHOTOS) } : {}), ...(d.visibility === 'friends' ? { visibility: 'friends' as const } : {}) })
		if (w.isActive) endWorkout(id)
		if (d.times) editWorkoutTimes(id, d.times)
	})
}

/** Pausa e ripresa (1.14): il documento tiene il totale chiuso (`paused`) e, solo in pausa, l'inizio (`pausedAt`). */
export function setPaused(id: string, on: boolean) {
	const d = docOf('workout', id)
	if (!d || d.endedAt) return
	const s = { paused: d.paused ?? 0, pausedAt: d.pausedAt ? Date.parse(d.pausedAt) : null }
	const next = on ? startPause(s, Date.now()) : endPause(s, Date.now())
	const { paused: _a, pausedAt: _b, ...rest } = d
	put('workout', id, { ...rest, ...(next.paused ? { paused: next.paused } : {}), ...(next.pausedAt != null ? { pausedAt: isoSec(next.pausedAt) } : {}) })
}

/** Cambia a mano inizio e/o durata (common/stats.ts `editTimes`). */
export function editWorkoutTimes(id: string, edit: { date?: number; seconds?: number }) {
	const d = docOf('workout', id)
	if (!d) return
	const out = editTimes({ date: Date.parse(d.date), endedAt: d.endedAt ? Date.parse(d.endedAt) : null, paused: d.paused ?? 0, pausedAt: d.pausedAt ? Date.parse(d.pausedAt) : null }, edit, Date.now())
	put('workout', id, { ...d, date: isoSec(out.date), endedAt: out.endedAt === null ? null : isoSec(out.endedAt) })
}

/** Elimina l'allenamento e le sue serie; i record automatici spariscono da soli (si ricalcolano). */
export function deleteWorkout(id: string) {
	batch(() => {
		for (const s of getModel().wkById.get(id)?.sets ?? []) remove('set', s.uuid)
		remove('workout', id)
	})
}

export function addSet(workout: string, exercise: string, weight: number, reps: number, isWarmup: boolean, singleArm = false): { uuid: string; isPR: boolean } {
	const wk = getModel().wkById.get(workout)
	const order = (wk?.sets.reduce((m, s) => Math.max(m, s.order), -1) ?? -1) + 1
	const uuid = newUuid()
	put('set', uuid, { workout, exercise, weight, reps, rpe: null, isWarmup, order, createdAt: wk?.endedMs ? isoSec(wk.endedMs) : now(), noRecord: false, singleArm })
	return { uuid, isPR: getModel().wkById.get(workout)?.sets.find((s) => s.uuid === uuid)?.isPR ?? false }
}

export function patchSet(id: string, patch: Partial<SetDoc>): boolean {
	const d = docOf('set', id)
	if (!d) return false
	put('set', id, { ...d, ...patch })
	for (const w of getModel().workouts) { const s = w.sets.find((x) => x.uuid === id); if (s) return s.isPR }
	return false
}

export const deleteSet = (id: string) => remove('set', id)

// ---- schede e lista dell'allenamento ------------------------------------------------------------------------

const planSets = (wk: Wk): PlanSet[] => wk.sets
const exists = (id: string) => getModel().exById.has(id)

/** La lista di oggi, in ordine, con gli obiettivi della scheda dove ci sono. */
export const todayItems = (wk: Wk): TemplateItem[] => sessionItems(wk.plan, planSets(wk), exists)

/** La lista di oggi scritta nel piano (anche gli esercizi fuori piano diventano righe). */
export function setPlan(workout: string, items: TemplateItem[]) { patchWorkout(workout, { plan: items }) }

export const addToPlan = (wk: Wk, exercise: string) => setPlan(wk.uuid, addItem(todayItems(wk), exercise))
export const removeFromPlan = (wk: Wk, exercise: string) => setPlan(wk.uuid, removeItem(todayItems(wk), exercise))
export const replaceInPlan = (wk: Wk, from: string, to: string) => setPlan(wk.uuid, replaceItem(todayItems(wk), from, to))
export const moveInPlan = (wk: Wk, exercise: string, dir: -1 | 1) => setPlan(wk.uuid, moveItem(todayItems(wk), exercise, dir))

/** Righe pronte per "salva come scheda": quello che si è fatto, dove si è fatto qualcosa. */
export const itemsFromWorkout = (wk: Wk): TemplateItem[] => sessionItems(wk.plan, planSets(wk), exists, 'done')

/** Le serie di lavoro fatte per esercizio. */
const doneOf = (wk: Wk): Record<string, number> => {
	const out: Record<string, number> = {}
	for (const s of wk.sets) if (s.exercise && !s.isWarmup) out[s.exercise] = (out[s.exercise] ?? 0) + 1
	return out
}

/** A fine allenamento (6.8): la scheda da cui è partito (se esiste ancora) e cosa è cambiato; null se non è cambiato niente. */
export function templateChanges(wk: Wk): { tpl: Tpl; changes: PlanChanges } | null {
	const tpl = getModel().tplById.get(wk.template)
	if (!tpl) return null
	const changes = planChanges(sessionItems(wk.plan, planSets(wk), exists, 'targets'), tpl.items, exists, doneOf(wk))
	return hasPlanChanges(changes) ? { tpl, changes } : null
}

/** Aggiorna la scheda con la lista di oggi, tenendo gli obiettivi scritti (e le serie fatte in più del previsto). Solo se l'utente lo chiede. */
export function updateTemplateFromWorkout(tpl: Tpl, wk: Wk) {
	saveTemplate(tpl.uuid, tpl.name, updatedTemplateItems(sessionItems(wk.plan, planSets(wk), exists, 'targets'), tpl.items, doneOf(wk)))
}

export function saveTemplate(id: string | null, name: string, items: TemplateItem[], hidden?: boolean, icon?: TemplateDoc['icon'], where?: { program: string; weekday: number; sortIndex?: number }): string {
	const uuid = id ?? newUuid()
	const prev = getModel().tplById.get(uuid)
	const top = getModel().templates.reduce((m, x) => Math.max(m, x.sortIndex), -1)
	put('template', uuid, { name: name.trim(), items, sortIndex: where?.sortIndex ?? prev?.sortIndex ?? top + 1, createdAt: prev?.createdAt ?? now(), hidden: hidden ?? prev?.hidden ?? false, icon: icon ?? prev?.icon ?? '',
		// un giorno nuovo finisce nella scheda in uso
		program: where?.program ?? prev?.program ?? activeProgram(getModel())?.uuid ?? '', weekday: where?.weekday ?? prev?.weekday ?? -1 })
	return uuid
}

export const deleteTemplate = (id: string) => remove('template', id)

// ---- schede generali (raccolgono i giorni) ---------------------------------------------------------------------------

/** Lo stesso id su ogni dispositivo: due telefoni che creano «La mia scheda» insieme non ne fanno due. */
export const DEFAULT_PROGRAM = '00000000-0000-4000-8000-5045414B0001'

export function saveProgram(id: string | null, name: string, useDays: boolean): string {
	const uuid = id ?? newUuid()
	const prev = getModel().programs.find((p) => p.uuid === uuid)
	const top = getModel().programs.reduce((m, p) => Math.max(m, p.sortIndex), -1)
	put('program', uuid, { name: name.trim(), sortIndex: prev?.sortIndex ?? top + 1, createdAt: prev?.createdAt ?? now(), useDays })
	return uuid
}

/** Elimina la scheda e i suoi giorni. */
export function deleteProgram(id: string) {
	batch(() => {
		for (const t of getModel().templates) if (t.program === id) remove('template', t.uuid)
		remove('program', id)
	})
}

export const setActiveProgram = (id: string) => setSetting('activeProgram', id)

/**
 * Una copia del giorno in fondo alla stessa scheda: uuid nuovo, serie previste con id nuovi (mai due giorni con lo stesso id di
 * serie: ticchettare una creerebbe serie doppie) e nessun giorno della settimana, così non si scontra con quello di un altro giorno.
 */
export function duplicateTemplate(id: string, copyName: (name: string) => string): string | null {
	const src = getModel().tplById.get(id)
	if (!src) return null
	const top = getModel().templates.reduce((m, x) => Math.max(m, x.sortIndex), -1)
	return saveTemplate(null, copyName(src.name), withNewRowIds(src.items), src.hidden, src.icon, { program: src.program, weekday: -1, sortIndex: top + 1 })
}

/** Una copia della scheda con tutti i suoi giorni (uuid e id di serie nuovi); i giorni della settimana restano, perché la copia è una scheda a parte. Non diventa quella in uso. */
export function duplicateProgram(id: string, copyName: (name: string) => string): string | null {
	const m = getModel()
	const src = m.programs.find((p) => p.uuid === id)
	if (!src) return null
	const dayTop = m.templates.reduce((n, x) => Math.max(n, x.sortIndex), -1)
	let copy = ''
	batch(() => {
		copy = saveProgram(null, copyName(src.name), src.useDays)
		daysOf(m, src).forEach((d, i) => saveTemplate(null, d.name, withNewRowIds(d.items), d.hidden, d.icon, { program: copy, weekday: d.weekday, sortIndex: dayTop + 1 + i }))
	})
	return copy
}

/** Dopo un riordino (`order`: schede e giorni in elenco piatto, vedi `placeDays`): si scrivono solo i giorni che hanno cambiato posto, scheda o giorno della settimana. */
export function placeTemplates(order: string[]) {
	const m = getModel()
	const places = placeDays(order, m.templates.map((d) => ({ id: d.uuid, program: d.program, weekday: d.weekday })), m.programs.map((p) => ({ id: p.uuid, useDays: p.useDays })))
	batch(() => {
		for (const p of places) {
			const d = m.tplById.get(p.id)
			if (d && (d.sortIndex !== p.sortIndex || d.program !== p.program || d.weekday !== p.weekday)) saveTemplate(d.uuid, d.name, d.items, d.hidden, d.icon, { program: p.program, weekday: p.weekday, sortIndex: p.sortIndex })
		}
	})
}

/** Il giorno in fondo a un'altra scheda (l'alternativa con un tocco al trascinamento). */
export function moveTemplate(id: string, program: string) {
	const m = getModel()
	const order = [...m.programs.flatMap((p) => [p.uuid, ...daysOf(m, p).filter((d) => d.uuid !== id).map((d) => d.uuid)])]
	const at = order.indexOf(program)
	let end = at + 1
	while (end < order.length && !m.programs.some((p) => p.uuid === order[end])) end++
	order.splice(end, 0, id)
	placeTemplates(order)
}

/** Un giorno del primo avvio: `machines` sono voci del catalogo o uuid di macchinari già creati. */
export interface StarterDay { group: MuscleGroup; name: string; machines: (CatalogEntry | string)[] }

/**
 * Il primo avvio: una scheda in uso con un giorno per gruppo, nell'ordine dato, righe senza serie né ripetizioni né peso.
 * Dalle voci del catalogo si crea il macchinario solo se non ce l'hai già. Restituisce cosa serve a `undoStarterPlan`.
 */
export function createStarterPlan(planName: string, days: StarterDay[]): { program: string; exercises: string[] } {
	const m = getModel()
	const made = new Map<string, string>()
	const exercises: string[] = []
	let top = m.exercises.reduce((n, e) => Math.max(n, e.sortIndex), -1)
	const dayTop = m.templates.reduce((n, x) => Math.max(n, x.sortIndex), -1)
	let program = ''
	batch(() => {
		program = saveProgram(null, planName, false)
		setActiveProgram(program)
		days.forEach((d, i) => {
			const items: TemplateItem[] = []
			for (const x of d.machines) {
				const uuid = typeof x === 'string' ? x
					: made.get(x.id) ?? m.exercises.find((e) => e.catalog === x.id && !e.isArchived)?.uuid ?? (() => { const u = addCatalogExercise(x, ++top); exercises.push(u); made.set(x.id, u); return u })()
				if (!items.some((it) => it.exercise === uuid)) items.push({ exercise: uuid, sets: 0, repsMin: 0, repsMax: 0, weight: null })
			}
			saveTemplate(null, d.name, items, false, `muscle:${d.group}`, { program, weekday: -1, sortIndex: dayTop + 1 + i })
		})
	})
	return { program, exercises }
}

/** Toglie quello che ha fatto `createStarterPlan` (si torna indietro dalla schermata finale del primo avvio). */
export function undoStarterPlan(p: { program: string; exercises: string[] }) {
	batch(() => { deleteProgram(p.program); for (const id of p.exercises) deleteExercise(id) })
}

/** I giorni di prima delle schede generali finiscono in «La mia scheda». Una volta sola, e solo se ce ne sono. */
export function adoptLooseTemplates(name: string) {
	const loose = getModel().templates.filter((t) => !t.program)
	if (!loose.length) return
	batch(() => {
		if (!getModel().programs.some((p) => p.uuid === DEFAULT_PROGRAM)) put('program', DEFAULT_PROGRAM, { name, sortIndex: 0, createdAt: now(), useDays: false })
		for (const t of loose) put('template', t.uuid, { name: t.name, items: t.items, sortIndex: t.sortIndex, createdAt: t.createdAt, hidden: t.hidden, icon: t.icon, program: DEFAULT_PROGRAM, weekday: -1 })
	})
}

/**
 * La scheda di un amico, copiata fra le tue: ogni riga si abbina a un tuo esercizio con lo stesso id del catalogo (o, se
 * personalizzato, con lo stesso nome); quelli che mancano si creano. Senza pesi: sono i tuoi da scegliere.
 */
export async function copyTemplate(src: { name: string; rows: { catalog: string; name: string; sets: number; repsMin: number; repsMax: number }[] }): Promise<string> {
	const catalog = await loadCatalog()
	const mine = getModel().exercises.filter((e) => !e.isArchived)
	let top = getModel().exercises.reduce((m, e) => Math.max(m, e.sortIndex), -1)
	const items: TemplateItem[] = []
	batch(() => {
		for (const r of src.rows) {
			const entry = r.catalog ? catalog.find((c) => c.id === r.catalog) : undefined
			let ex = r.catalog ? mine.find((e) => e.catalog === r.catalog) : mine.find((e) => !e.catalog && norm(e.name) === norm(r.name))
			let uuid = ex?.uuid
			if (!uuid) {
				uuid = entry ? addCatalogExercise(entry, ++top) : saveExercise(null, {
					name: r.name, muscleGroup: 'petto', notes: '', incrementStep: 2.5, sortIndex: ++top, isArchived: false, glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 0,
					catalog: '', hidden: false, custom: true, muscles: [], view: '', barWeight: 0, weightDisplay: 'absolute', plateLoaded: false, perSide: false,
				})
				ex = { uuid, catalog: entry?.id ?? '', name: r.name } as Ex
				mine.push(ex)
			}
			if (!items.some((i) => i.exercise === uuid)) items.push({ exercise: uuid, sets: r.sets, repsMin: r.repsMin, repsMax: r.repsMax, weight: null })
		}
	})
	return saveTemplate(null, src.name, items)
}

// ---- macchinari --------------------------------------------------------------------------------------------------

export function saveExercise(id: string | null, d: Omit<ExerciseDoc, 'createdAt' | 'sortIndex'> & Partial<Pick<ExerciseDoc, 'createdAt' | 'sortIndex'>>): string {
	const uuid = id ?? newUuid()
	const prev = docOf('exercise', uuid)
	const top = getModel().exercises.reduce((m, e) => Math.max(m, e.sortIndex), -1)
	// il timer spento si tiene finché da qui non si sceglie un recupero preciso
	// il tipo di misura: chi lo passa (anche `undefined` = peso e ripetizioni) lo decide, chi non lo nomina tiene quello che c'è.
	// Cambiarlo non tocca le serie: i massimali si ricalcolano da soli (deriveRecords).
	const next = { ...d, ...(!('measure' in d) && prev?.measure ? { measure: prev.measure } : {}), ...(d.restOff === undefined && prev?.restOff && !(d.restSeconds > 0) ? { restOff: true as const } : {}), createdAt: d.createdAt ?? prev?.createdAt ?? now(), sortIndex: d.sortIndex ?? prev?.sortIndex ?? top + 1 }
	if (next.measure === undefined) delete next.measure // il valore di base non si scrive
	put('exercise', uuid, next)
	return uuid
}

/**
 * Una copia di un esercizio: stesse impostazioni (misura, attrezzo, muscoli, sbarra, recupero, foto, note…), nessuna serie, nessun
 * massimale, nessuna storia. Una voce del catalogo diventa un personalizzato che porta con sé figura, icona, attrezzo e come si fa:
 * così la copia non finisce due volte nelle classifiche e non confonde chi cerca l'esercizio per id del catalogo.
 */
export async function duplicateExercise(id: string, copyName: (name: string) => string): Promise<string | null> {
	const src = getModel().exById.get(id)
	const raw = docOf('exercise', id)
	if (!src || !raw) return null
	const entry = raw.catalog ? (await loadCatalog()).find((c) => c.id === raw.catalog) : undefined
	const { sortIndex: _s, createdAt: _c, equipment: _e, ...rest } = raw
	const equipment = entry?.equipment ?? raw.equipment
	return saveExercise(null, {
		...rest, name: copyName(src.name).slice(0, 80), isArchived: false, catalog: '', custom: true,
		glyph: raw.glyph || entry?.glyph || '', muscles: entry ? entry.muscles : raw.muscles, view: entry ? entry.view : raw.view,
		limbs: src.limbs, isUnilateral: src.limbs === 'one', ...(equipment ? { equipment } : {}),
	})
}

/** Un macchinario preso dal catalogo, con i valori che gli dà l'aggiunta guidata. `sortIndex` va dato dentro un batch(), dove il modello non è ancora aggiornato. */
export function addCatalogExercise(entry: CatalogEntry, sortIndex?: number): string {
	const d = catalogDefaults(entry, getModel().settings.unit)
	return saveExercise(null, {
		name: d.name, muscleGroup: d.group, notes: d.notes, incrementStep: d.step, isArchived: false, glyph: '', photo: '', photoOffset: 0, isUnilateral: d.limbs === 'one', restSeconds: 0,
		limbs: d.limbs, catalog: entry.id, hidden: false, custom: false, muscles: [], view: '', barWeight: d.barWeight, weightDisplay: 'absolute', plateLoaded: d.plateLoaded, perSide: false,
		// il tipo di misura di partenza della voce (plank a tempo, corsa a distanza…): solo per l'esercizio nuovo, mai per uno che esiste
		...(entry.measure ? { measure: entry.measure } : {}),
		...(sortIndex === undefined ? {} : { sortIndex }),
	})
}

// ---- programmi pronti (6.4) ----------------------------------------------------------------------------------------

/**
 * Salva un programma pronto fra i tuoi: tutto (una scheda nuova, in uso, con un giorno per ogni giorno del programma) oppure
 * solo il giorno `only` (un giorno nella scheda in uso). Gli esercizi sono i tuoi con lo stesso id del catalogo, quelli che
 * mancano si creano dal catalogo (con la misura della voce); le serie previste hanno id nuovi e nessun peso.
 */
export async function savePreset(p: Program, only?: number): Promise<{ program: string | null; days: string[] }> {
	const catalog = await loadCatalog()
	const m = getModel()
	const byCatalog = new Map<string, string>()
	for (const e of [...m.exercises].reverse()) if (e.catalog && !e.isArchived) byCatalog.set(e.catalog, e.uuid) // il primo in elenco vince
	let top = m.exercises.reduce((n, e) => Math.max(n, e.sortIndex), -1)
	const dayTop = m.templates.reduce((n, x) => Math.max(n, x.sortIndex), -1)
	const chosen = only === undefined ? p.days : [p.days[only]].filter((d): d is ProgramDay => !!d)
	const out: { program: string | null; days: string[] } = { program: null, days: [] }
	batch(() => {
		for (const d of chosen) for (const it of d.items) {
			const entry = byCatalog.has(it.catalog) ? undefined : catalog.find((c) => c.id === it.catalog)
			if (entry) byCatalog.set(entry.id, addCatalogExercise(entry, ++top))
		}
		const where = only === undefined ? (out.program = saveProgram(null, pick(p).name, false)) : (activeProgram(m)?.uuid ?? '')
		if (only === undefined) setActiveProgram(where)
		chosen.forEach((d, i) => {
			// una voce che non è nel catalogo (non succede: lo controlla programs.test.ts) si salta
			const items = programDayItems({ ...d, items: d.items.filter((it) => byCatalog.has(it.catalog)) }, (c) => byCatalog.get(c)!, lang, newUuid)
			out.days.push(saveTemplate(null, pick(d), items, false, d.icon, { program: where, weekday: -1, sortIndex: dayTop + 1 + i }))
		})
	})
	return out
}

export function patchExercise(id: string, patch: Partial<ExerciseDoc>) {
	const d = docOf('exercise', id)
	if (d) put('exercise', id, { ...d, ...patch })
}

/** kg o lb solo per questo macchinario (1.17); `undefined` torna all'unita' generale. I pesi restano in kg. */
export function setExerciseUnit(id: string, unit: Unit | undefined) {
	const d = docOf('exercise', id)
	if (!d) return
	const { unit: _u, ...rest } = d
	put('exercise', id, unit ? { ...rest, unit } : rest)
}

/** Elimina il macchinario e i suoi massimali; le serie restano negli allenamenti ("Esercizio rimosso"). */
export function deleteExercise(id: string) {
	batch(() => {
		for (const r of rows.values()) if (r.kind === 'record' && !r.deleted && (r.data as { exercise: string }).exercise === id) remove('record', r.uuid)
		remove('exercise', id)
	})
}

export function addRecord(exercise: string, weight: number, reps: number, dateMs: number, note: string, singleArm = false) {
	put('record', newUuid(), { exercise, date: isoSec(dateMs), weight, reps, note, singleArm })
}

/** Un massimale manuale si elimina; uno automatico torna "non conta" sulla serie che l'ha fatto nascere. */
export function deleteRecord(r: AnyRecord) {
	if (r.isAuto) patchSet(r.uuid, { noRecord: true })
	else remove('record', r.uuid)
}

// ---- peso corporeo -------------------------------------------------------------------------------------------------

export const addBodyWeight = (kg: number, dateMs: number) => put('bodyweight', newUuid(), { date: isoSec(dateMs), weight: kg, fromHealth: false })
export function patchBodyWeight(id: string, kg: number, dateMs: number) {
	const d = docOf('bodyweight', id)
	if (d) put('bodyweight', id, { ...d, weight: kg, date: isoSec(dateMs) })
}
export const deleteBodyWeight = (id: string) => remove('bodyweight', id)

// ---- impostazioni e dati -------------------------------------------------------------------------------------------

export const setSetting = (key: string, value: unknown) => put('setting', key, { value })

/** Cambiando unità, dischi e bilanciere di serie seguono quelli dell'unità nuova. */
export function changeUnit(to: Unit) {
	const s = getModel().settings
	if (s.unit === to) return
	const next = settingsForUnitChange(s.unit, to, s.availablePlates)
	batch(() => {
		setSetting('unit', to)
		setSetting('availablePlates', next.availablePlates)
	})
}

/** Cancella tutto, pesate comprese. Le impostazioni restano. Su server e su ogni dispositivo collegato. */
export function eraseAll() {
	batch(() => { for (const r of [...rows.values()]) if (r.kind !== 'setting' && !r.deleted) remove(r.kind, r.uuid) })
}

// ---- allenatore automatico (10.1, 10.5) ----------------------------------------------------------------------------

/**
 * Salva la scheda generata come Esplora salva un programma pronto (scheda nuova e in uso, giorni con righe nuove, esercizi mancanti
 * creati dal catalogo) e scrive `coach` con la scheda nuova. Le schede che c'erano non si toccano. `startedAt` assente = adesso
 * (una scheda nuova); la rotazione lo passa uguale, così le settimane e lo scarico continuano. Restituisce l'uuid della scheda.
 */
export async function saveCoachProgram(g: GeneratedProgram, setting: Omit<CoachSetting, 'program' | 'startedAt'> & { startedAt?: string }, nameSuffix = ''): Promise<string> {
	const named = (x: { name: string; description: string }) => ({ ...x, name: `${x.name}${nameSuffix}` })
	const program = (await savePreset({ id: 'coach', it: named(g.it), en: named(g.en), es: named(g.es), level: g.level, goal: g.goal, equipment: 'gym', category: [], daysPerWeek: g.daysPerWeek, days: g.days })).program
	if (!program) throw new Error('coach: scheda non creata')
	setSetting('coach', { ...setting, program, startedAt: setting.startedAt ?? now() } satisfies CoachSetting)
	return program
}
