// Backup JSON v1 (the iPhone app's format: Store/BackupDTO.swift) to and from synced documents.
// Compatible with the app: uppercase uuids, ISO dates in whole seconds, optional keys left out when absent.
// Automatic records and PR flags are not imported: they are recomputed (common/records.ts).

import { createHash } from 'node:crypto'
import {
  CATALOG_ID_RE, cleanFocus, EQUIPMENT, isoSec, LENGTH_FIELDS, MAX_ITEMS, MAX_ROWS, MAX_WORKOUT_PHOTOS, newUuid, normUuid, parseDoc, parseIso, split, MUSCLE_GROUPS, ROW_TYPES, SET_TYPES,
  type DocDataMap, type Equipment, type ExerciseDoc, type Kind, type LengthField, type LiveDoc, type MeasurementDoc, type MuscleGroup, type PlanRow, type RowType, type SetType, type TemplateItem, isTemplateIcon, cleanMuscles } from '../common/docs.ts'
import { deriveRecords, type RecManual, type RecSet } from '../common/records.ts'
import { EPSILON, LIMBS, MEASURES, type Limbs, type Measure } from '../common/domain.ts'
import { matchByName } from '../common/catalog.ts'
import { MAX_PAUSED } from '../common/stats.ts'
import { isGlyph, suggestedGlyph } from '../common/glyph.ts'
import { CATALOG } from './catalog.ts'

export const BACKUP_VERSION = 1
const MAX_PHOTO = 1_000_000

/** `seconds`/`distance`: only in the automatic maxes of duration or distance exercises (recomputed, ignored on import). */
export interface RecordDTO { uuid: string; date: string; weight: number; reps: number; isEstimated: boolean; note: string; singleArm?: boolean; seconds?: number; distance?: number }
export interface SetDTO {
  uuid: string; exerciseUUID?: string; weight: number; reps: number; rpe?: number; isWarmup: boolean
  order: number; createdAt: string; isPersonalRecord: boolean; excludedFromRecords?: boolean
  /** One arm only; absent in old backups = both arms. */
  singleArm?: boolean
  /** Since phase 0, all absent for a normal set: type ('failure' | 'drop'), duration in seconds, distance in metres. */
  type?: string; seconds?: number; distance?: number
}
export interface ExerciseDTO {
  uuid: string; name: string; muscleGroup: string; notes: string; incrementStep: number; sortIndex: number
  isArchived: boolean; createdAt: string; glyph?: string; photo?: string; photoOffset?: number
  isUnilateral?: boolean; restSeconds?: number; catalogID?: string; isHidden?: boolean; isCustom?: boolean
  /** The muscle figure: only for custom machines; absent in old backups. */
  muscles?: string[]; view?: string; barWeight?: number; weightDisplay?: string; plateLoaded?: boolean; perSide?: boolean; limbs?: string
  /** How a set is measured; absent = weight x reps. */
  measure?: string
  /** The equipment of a custom exercise; absent = not said. */
  equipment?: string; records: RecordDTO[]
  /** Rest timer off for this machine; absent = on. */
  restOff?: boolean
  /** Unit only for this machine ('kg' | 'lb'); absent = the general one. */
  unit?: string
}
/** A planned set (same names as the sync format); `weight` absent = null. */
export interface RowDTO { id: string; type: string; weight?: number; repsMin: number; repsMax: number; seconds?: number; distance?: number }
/** Template row; `weight` absent = the last one used is shown. `rows`, `rest`, `note`, `superset`: since phase 0, absent = default value. */
export interface ItemDTO { exerciseUUID: string; sets: number; repsMin: number; repsMax: number; weight?: number; rows?: RowDTO[]; rest?: number; note?: string; superset?: number; today?: string }
export interface TemplateDTO { uuid: string; name: string; sortIndex: number; createdAt: string; isHidden?: boolean; icon?: string; programID?: string; weekday?: number; items: ItemDTO[] }
export interface ProgramDTO { uuid: string; name: string; sortIndex: number; createdAt: string; useDays?: boolean }
export interface WorkoutDTO {
  uuid: string; date: string; endedAt?: string; note: string; focus: string; name: string; sets: SetDTO[]
  template?: string; plan?: ItemDTO[]
  /** Up to 3 photos of the workout, JPEG in base64 (like the exercise one); `visibility`: 'friends', absent = only you. */
  photos?: string[]; visibility?: string
  /** Pauses (HEVY 1.14): seconds already closed and, if paused, since when; absent = no pause. */
  paused?: number; pausedAt?: string
}
export interface BodyWeightDTO { uuid: string; date: string; weight: number; fromHealth: boolean }
/** A measurements entry (same names as the sync format); lengths in cm, `photo` in base64 like the exercise one. Absent in old backups. */
export type MeasurementDTO = { uuid: string; date: string; bodyFat?: number; leanMass?: number; note?: string; photo?: string } & { [K in LengthField]?: number }
export interface BackupFile {
  version: number; exportedAt: string; exercises: ExerciseDTO[]; workouts: WorkoutDTO[]; bodyWeights?: BodyWeightDTO[]
  templates?: TemplateDTO[]; programs?: ProgramDTO[]; measurements?: MeasurementDTO[]
}

// ---- export ---------------------------------------------------------------------------------------------

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0)

const toItemDTOs = (items: TemplateItem[], liveEx: Set<string>): ItemDTO[] =>
  items.filter((i) => liveEx.has(i.exercise)).map((i) => {
    const out: ItemDTO = { exerciseUUID: i.exercise, sets: i.sets, repsMin: i.repsMin, repsMax: i.repsMax }
    if (i.weight !== null) out.weight = i.weight
    if (i.rows) out.rows = i.rows.map((r) => ({
      id: r.id, type: r.type, ...(r.weight !== null ? { weight: r.weight } : {}), repsMin: r.repsMin, repsMax: r.repsMax,
      ...(r.seconds !== undefined ? { seconds: r.seconds } : {}), ...(r.distance !== undefined ? { distance: r.distance } : {}),
    }))
    if (i.rest !== undefined) out.rest = i.rest
    if (i.note) out.note = i.note
    if (i.superset !== undefined) out.superset = i.superset
    if (i.today) out.today = i.today
    return out
  })

/** `photo(sha)` returns the bytes of the JPEG, or null if it is not there. */
export function exportBackup(docs: Iterable<LiveDoc>, photo: (sha: string) => Uint8Array | null, now = Date.now()): BackupFile {
  const d = split(docs)
  const liveEx = new Set(d.exercises.map((e) => e.uuid))
  const liveWk = new Set(d.workouts.map((w) => w.uuid))
  const manual: RecManual[] = d.records.filter((r) => liveEx.has(r.data.exercise)).map((r) => ({
    uuid: r.uuid, exercise: r.data.exercise, date: Date.parse(r.data.date), weight: r.data.weight, reps: r.data.reps, singleArm: r.data.singleArm === true,
  }))
  const sets: RecSet[] = d.sets.filter((s) => liveWk.has(s.data.workout)).map((s) => ({
    uuid: s.uuid, exercise: s.data.exercise && liveEx.has(s.data.exercise) ? s.data.exercise : null, workout: s.data.workout,
    weight: s.data.weight, reps: s.data.reps, isWarmup: s.data.isWarmup, order: s.data.order,
    createdAt: Date.parse(s.data.createdAt), noRecord: s.data.noRecord, singleArm: s.data.singleArm === true,
    seconds: s.data.seconds, distance: s.data.distance,
  }))
  const measures = new Map(d.exercises.flatMap((e) => (e.data.measure ? [[e.uuid, e.data.measure] as const] : [])))
  const { prSets, auto } = deriveRecords(manual, sets, liveWk, measures)

  const exercises: ExerciseDTO[] = [...d.exercises]
    .sort((a, b) => a.data.sortIndex - b.data.sortIndex || cmp(a.data.createdAt, b.data.createdAt) || cmp(a.uuid, b.uuid))
    .map(({ uuid, data: e }) => {
      const records: RecordDTO[] = [
        ...d.records.filter((r) => r.data.exercise === uuid).map((r) => ({
          uuid: r.uuid, date: r.data.date, weight: r.data.weight, reps: r.data.reps, isEstimated: false, note: r.data.note,
          ...(r.data.singleArm ? { singleArm: true } : {}),
        })),
        ...auto.filter((a) => a.exercise === uuid).map((a) => ({
          uuid: a.uuid, date: isoSec(a.date), weight: a.weight, reps: a.reps, isEstimated: true, note: 'Da allenamento',
          ...(a.singleArm ? { singleArm: true } : {}),
          ...(a.seconds !== undefined ? { seconds: a.seconds } : {}), ...(a.distance !== undefined ? { distance: a.distance } : {}),
        })),
      ].sort((a, b) => cmp(a.date, b.date) || cmp(a.uuid, b.uuid))
      const dto: ExerciseDTO = {
        uuid, name: e.name, muscleGroup: e.muscleGroup, notes: e.notes, incrementStep: e.incrementStep,
        sortIndex: e.sortIndex, isArchived: e.isArchived, createdAt: e.createdAt, records,
      }
      if (e.glyph) dto.glyph = e.glyph
      const bytes = e.photo ? photo(e.photo) : null
      if (bytes) dto.photo = Buffer.from(bytes).toString('base64')
      if (e.photoOffset !== 0) dto.photoOffset = e.photoOffset
      if (e.isUnilateral) dto.isUnilateral = true
      if (e.restSeconds) dto.restSeconds = e.restSeconds
      if (e.catalog) dto.catalogID = e.catalog
      if (e.hidden) dto.isHidden = true
      if (e.custom) dto.isCustom = true
      if (e.muscles.length) dto.muscles = e.muscles
      if (e.view) dto.view = e.view
      if (e.barWeight > 0) dto.barWeight = e.barWeight
      if (e.weightDisplay === 'relative') dto.weightDisplay = e.weightDisplay
      if (e.plateLoaded) dto.plateLoaded = true
      if (e.perSide) dto.perSide = true
      if (e.limbs) dto.limbs = e.limbs
      if (e.measure) dto.measure = e.measure
      if (e.restOff) dto.restOff = true
      if (e.unit) dto.unit = e.unit
      if (e.equipment) dto.equipment = e.equipment
      return dto
    })

  const workouts: WorkoutDTO[] = [...d.workouts]
    .sort((a, b) => cmp(a.data.date, b.data.date) || cmp(a.uuid, b.uuid))
    .map(({ uuid, data: w }) => {
      const dto: WorkoutDTO = {
        uuid, date: w.date, note: w.note, focus: w.focus, name: w.name,
        sets: d.sets.filter((s) => s.data.workout === uuid)
          .sort((a, b) => a.data.order - b.data.order || cmp(a.uuid, b.uuid))
          .map(({ uuid: su, data: s }) => {
            const out: SetDTO = {
              uuid: su, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, order: s.order,
              createdAt: s.createdAt, isPersonalRecord: prSets.has(su),
            }
            if (s.exercise && liveEx.has(s.exercise)) out.exerciseUUID = s.exercise
            if (s.rpe !== null) out.rpe = s.rpe
            if (s.noRecord) out.excludedFromRecords = true
            if (s.singleArm) out.singleArm = true
            if (s.type) out.type = s.type
            if (s.seconds !== undefined) out.seconds = s.seconds
            if (s.distance !== undefined) out.distance = s.distance
            return out
          }),
      }
      if (w.endedAt) dto.endedAt = w.endedAt
      if (w.template) dto.template = w.template
      if (w.plan.length) dto.plan = toItemDTOs(w.plan, liveEx)
      const photos = (w.photos ?? []).flatMap((sha) => { const bytes = photo(sha); return bytes ? [Buffer.from(bytes).toString('base64')] : [] })
      if (photos.length) dto.photos = photos
      if (w.visibility) dto.visibility = w.visibility
      if (w.paused) dto.paused = w.paused
      if (w.pausedAt) dto.pausedAt = w.pausedAt
      return dto
    })

  const bodyWeights: BodyWeightDTO[] = [...d.bodyweights]
    .sort((a, b) => cmp(a.data.date, b.data.date) || cmp(a.uuid, b.uuid))
    .map(({ uuid, data: b }) => ({ uuid, date: b.date, weight: b.weight, fromHealth: b.fromHealth }))

  const templates: TemplateDTO[] = [...d.templates]
    .sort((a, b) => a.data.sortIndex - b.data.sortIndex || cmp(a.data.createdAt, b.data.createdAt) || cmp(a.uuid, b.uuid))
    .map(({ uuid, data: t }) => ({ uuid, name: t.name, sortIndex: t.sortIndex, createdAt: t.createdAt, ...(t.hidden ? { isHidden: true } : {}), ...(t.icon ? { icon: t.icon } : {}), ...(t.program ? { programID: t.program } : {}), ...(t.weekday >= 0 ? { weekday: t.weekday } : {}), items: toItemDTOs(t.items, liveEx) }))

  const programs: ProgramDTO[] = [...d.programs]
    .sort((a, b) => a.data.sortIndex - b.data.sortIndex || cmp(a.data.createdAt, b.data.createdAt) || cmp(a.uuid, b.uuid))
    .map(({ uuid, data: p }) => ({ uuid, name: p.name, sortIndex: p.sortIndex, createdAt: p.createdAt, ...(p.useDays ? { useDays: true } : {}) }))

  const measurements: MeasurementDTO[] = [...d.measurements]
    .sort((a, b) => cmp(a.data.date, b.data.date) || cmp(a.uuid, b.uuid))
    .map(({ uuid, data: { photo: sha, ...rest } }) => {
      const bytes = sha ? photo(sha) : null
      return { uuid, ...rest, ...(bytes ? { photo: Buffer.from(bytes).toString('base64') } : {}) }
    })

  return { version: BACKUP_VERSION, exportedAt: isoSec(now), exercises, workouts, bodyWeights, templates, ...(programs.length ? { programs } : {}), ...(measurements.length ? { measurements } : {}) }
}

/** JSON with sorted keys and indented, the way the app writes it. */
export function serializeBackup(file: BackupFile): string {
  const sort = (v: unknown): unknown =>
    Array.isArray(v) ? v.map(sort)
      : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).sort(([a], [b]) => cmp(a, b)).map(([k, x]) => [k, sort(x)]))
        : v
  return JSON.stringify(sort(file), null, 2)
}

// ---- reading ----------------------------------------------------------------------------------------------

export type ParseResult = { file: BackupFile } | { error: 'invalid' } | { error: 'version'; version: number }

const isObj = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v)

/** Tolerant reading: the optional fields of old backups may be missing, the essential ones may not. */
export function parseBackup(raw: unknown): ParseResult {
  if (!isObj(raw) || typeof raw.version !== 'number') return { error: 'invalid' }
  if (raw.version > BACKUP_VERSION) return { error: 'version', version: raw.version }
  if (!Array.isArray(raw.exercises) || !Array.isArray(raw.workouts)) return { error: 'invalid' }
  if (raw.bodyWeights !== undefined && !Array.isArray(raw.bodyWeights)) return { error: 'invalid' }
  if (raw.templates !== undefined && !Array.isArray(raw.templates)) return { error: 'invalid' }
  const bad = { error: 'invalid' } as const
  const exercises: ExerciseDTO[] = []
  for (const e of raw.exercises) {
    if (!isObj(e)) return bad
    const uuid = normUuid(e.uuid)
    const createdAt = parseIso(e.createdAt)
    if (!uuid || typeof e.name !== 'string' || createdAt === null || !Array.isArray(e.records)) return bad
    const records: RecordDTO[] = []
    for (const r of e.records) {
      if (!isObj(r)) return bad
      const ru = normUuid(r.uuid)
      const date = parseIso(r.date)
      if (!ru || date === null || typeof r.weight !== 'number' || typeof r.reps !== 'number') return bad
      records.push({
        uuid: ru, date: isoSec(date), weight: r.weight, reps: r.reps, isEstimated: r.isEstimated === true, note: typeof r.note === 'string' ? r.note : '', singleArm: r.singleArm === true ? true : undefined,
        seconds: typeof r.seconds === 'number' ? r.seconds : undefined, distance: typeof r.distance === 'number' ? r.distance : undefined,
      })
    }
    exercises.push({
      uuid, name: e.name, muscleGroup: typeof e.muscleGroup === 'string' ? e.muscleGroup : 'petto',
      notes: typeof e.notes === 'string' ? e.notes : '', incrementStep: typeof e.incrementStep === 'number' ? e.incrementStep : 2.5,
      sortIndex: typeof e.sortIndex === 'number' ? e.sortIndex : 0, isArchived: e.isArchived === true, createdAt: isoSec(createdAt),
      glyph: typeof e.glyph === 'string' ? e.glyph : undefined, photo: typeof e.photo === 'string' ? e.photo : undefined,
      photoOffset: typeof e.photoOffset === 'number' ? e.photoOffset : undefined, isUnilateral: e.isUnilateral === true ? true : undefined,
      restSeconds: typeof e.restSeconds === 'number' ? e.restSeconds : undefined, records,
      catalogID: typeof e.catalogID === 'string' && CATALOG_ID_RE.test(e.catalogID) ? e.catalogID : undefined, isHidden: e.isHidden === true ? true : undefined, isCustom: e.isCustom === true ? true : undefined,
      muscles: Array.isArray(e.muscles) ? e.muscles.map(String) : undefined, view: typeof e.view === 'string' ? e.view : undefined,
      barWeight: typeof e.barWeight === 'number' && e.barWeight >= 0 && e.barWeight <= 200 ? e.barWeight : undefined,
      weightDisplay: typeof e.weightDisplay === 'string' ? e.weightDisplay : undefined,
      plateLoaded: e.plateLoaded === true ? true : undefined, perSide: e.perSide === true ? true : undefined,
      limbs: typeof e.limbs === 'string' ? e.limbs : undefined, measure: typeof e.measure === 'string' ? e.measure : undefined, restOff: e.restOff === true ? true : undefined,
      unit: e.unit === 'kg' || e.unit === 'lb' ? e.unit : undefined,
      equipment: typeof e.equipment === 'string' ? e.equipment : undefined,
    })
  }
  /** Template rows of the file: tolerant, a broken row is dropped (it does not invalidate the whole backup). */
  const readItems = (v: unknown): ItemDTO[] | null => {
    if (v === undefined) return []
    if (!Array.isArray(v)) return null
    const out: ItemDTO[] = []
    for (const i of v) {
      if (!isObj(i)) return null
      const exerciseUUID = normUuid(i.exerciseUUID)
      if (!exerciseUUID) continue
      const n = (x: unknown) => (typeof x === 'number' ? x : 0)
      const item: ItemDTO = { exerciseUUID, sets: n(i.sets), repsMin: n(i.repsMin), repsMax: n(i.repsMax), weight: typeof i.weight === 'number' ? i.weight : undefined }
      if (Array.isArray(i.rows)) {
        // a broken planned set is dropped, like a broken row: it does not invalidate the backup
        const rows = i.rows.flatMap((r): RowDTO[] => isObj(r) ? [{
          id: typeof r.id === 'string' ? r.id : '', type: typeof r.type === 'string' ? r.type : 'normal', weight: typeof r.weight === 'number' ? r.weight : undefined,
          repsMin: n(r.repsMin), repsMax: n(r.repsMax), seconds: typeof r.seconds === 'number' ? r.seconds : undefined, distance: typeof r.distance === 'number' ? r.distance : undefined,
        }] : [])
        if (rows.length) item.rows = rows
      }
      if (typeof i.rest === 'number') item.rest = i.rest
      if (typeof i.note === 'string') item.note = i.note
      if (typeof i.superset === 'number') item.superset = i.superset
      if (typeof i.today === 'string') item.today = i.today
      out.push(item)
    }
    return out
  }
  const workouts: WorkoutDTO[] = []
  for (const w of raw.workouts) {
    if (!isObj(w)) return bad
    const uuid = normUuid(w.uuid)
    const date = parseIso(w.date)
    if (!uuid || date === null || !Array.isArray(w.sets)) return bad
    const endedAt = w.endedAt == null ? null : parseIso(w.endedAt)
    if (w.endedAt != null && endedAt === null) return bad
    const sets: SetDTO[] = []
    for (const s of w.sets) {
      if (!isObj(s)) return bad
      const su = normUuid(s.uuid)
      const createdAt = parseIso(s.createdAt)
      if (!su || createdAt === null || typeof s.weight !== 'number' || typeof s.reps !== 'number') return bad
      sets.push({
        uuid: su, exerciseUUID: normUuid(s.exerciseUUID) ?? undefined, weight: s.weight, reps: s.reps,
        rpe: typeof s.rpe === 'number' ? s.rpe : undefined, isWarmup: s.isWarmup === true,
        order: typeof s.order === 'number' ? s.order : 0, createdAt: isoSec(createdAt), isPersonalRecord: false,
        excludedFromRecords: s.excludedFromRecords === true ? true : undefined,
        singleArm: s.singleArm === true ? true : undefined,
        type: typeof s.type === 'string' ? s.type : undefined,
        seconds: typeof s.seconds === 'number' ? s.seconds : undefined, distance: typeof s.distance === 'number' ? s.distance : undefined,
      })
    }
    const plan = readItems(w.plan)
    if (plan === null) return bad
    const pausedAt = w.pausedAt == null ? null : parseIso(w.pausedAt)
    workouts.push({
      uuid, date: isoSec(date), endedAt: endedAt === null ? undefined : isoSec(endedAt), note: typeof w.note === 'string' ? w.note : '',
      focus: typeof w.focus === 'string' ? w.focus : '', name: typeof w.name === 'string' ? w.name : '', sets,
      template: normUuid(w.template) ?? undefined, plan: plan.length ? plan : undefined,
      photos: Array.isArray(w.photos) ? w.photos.filter((p): p is string => typeof p === 'string').slice(0, MAX_WORKOUT_PHOTOS) : undefined,
      visibility: typeof w.visibility === 'string' ? w.visibility : undefined,
      paused: typeof w.paused === 'number' && Number.isInteger(w.paused) && w.paused > 0 ? Math.min(MAX_PAUSED, w.paused) : undefined,
      pausedAt: pausedAt === null ? undefined : isoSec(pausedAt),
    })
  }
  const bodyWeights: BodyWeightDTO[] = []
  for (const b of (raw.bodyWeights as unknown[] | undefined) ?? []) {
    if (!isObj(b)) return bad
    const uuid = normUuid(b.uuid)
    const date = parseIso(b.date)
    if (!uuid || date === null || typeof b.weight !== 'number') return bad
    bodyWeights.push({ uuid, date: isoSec(date), weight: b.weight, fromHealth: b.fromHealth === true })
  }
  const templates: TemplateDTO[] = []
  for (const t of (raw.templates as unknown[] | undefined) ?? []) {
    if (!isObj(t)) return bad
    const uuid = normUuid(t.uuid)
    const createdAt = parseIso(t.createdAt)
    const items = readItems(t.items)
    if (!uuid || typeof t.name !== 'string' || createdAt === null || items === null) return bad
    templates.push({ uuid, name: t.name, sortIndex: typeof t.sortIndex === 'number' ? t.sortIndex : 0, createdAt: isoSec(createdAt), isHidden: t.isHidden === true ? true : undefined, icon: typeof t.icon === 'string' ? t.icon : undefined, programID: typeof t.programID === 'string' ? t.programID : undefined, weekday: typeof t.weekday === 'number' ? t.weekday : undefined, items })
  }
  const programs: ProgramDTO[] = []
  for (const p of (raw.programs as unknown[] | undefined) ?? []) {
    if (!isObj(p)) return bad
    const uuid = normUuid(p.uuid)
    const createdAt = parseIso(p.createdAt)
    if (!uuid || typeof p.name !== 'string' || createdAt === null) return bad
    programs.push({ uuid, name: p.name, sortIndex: typeof p.sortIndex === 'number' ? p.sortIndex : 0, createdAt: isoSec(createdAt), useDays: p.useDays === true ? true : undefined })
  }
  if (raw.measurements !== undefined && !Array.isArray(raw.measurements)) return bad
  const measurements: MeasurementDTO[] = []
  for (const x of (raw.measurements as unknown[] | undefined) ?? []) {
    if (!isObj(x)) return bad
    const uuid = normUuid(x.uuid)
    const date = parseIso(x.date)
    if (!uuid || date === null) return bad
    const m: MeasurementDTO = { uuid, date: isoSec(date) }
    for (const k of ['bodyFat', 'leanMass', ...LENGTH_FIELDS] as const) if (typeof x[k] === 'number') m[k] = x[k] as number
    if (typeof x.note === 'string') m.note = x.note
    if (typeof x.photo === 'string') m.photo = x.photo
    measurements.push(m)
  }
  const exportedAt = parseIso(raw.exportedAt)
  return { file: { version: raw.version, exportedAt: isoSec(exportedAt ?? 0), exercises, workouts, bodyWeights, templates, programs, ...(measurements.length ? { measurements } : {}) } }
}

// ---- import --------------------------------------------------------------------------------------------------

export interface ImportPlan {
  put: { kind: Kind; uuid: string; data: DocDataMap[Kind] }[]
  del: { kind: Kind; uuid: string }[]
  /** New photos to save, by sha256. */
  photos: Map<string, Uint8Array>
  counts: { exercises: number; workouts: number; sets: number; records: number; bodyWeights: number; templates: number; measurements: number }
  /** Automatic records without a set that explains them: dropped. */
  orphans: number
  /** Documents that did not pass validation. */
  dropped: number
}

const normName = (s: string) => s.trim().toLowerCase()
/** Brings a value within the validator's limits: a file with a value off the scale loses precision, not the document. */
const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v))
const clampInt = (v: number, min: number, max: number) => clamp(Math.round(v), min, max)
const cut = (v: string, max: number) => v.slice(0, max)

function decodePhoto(b64: string | undefined): { sha: string; bytes: Uint8Array } | null {
  if (!b64) return null
  const bytes = Buffer.from(b64, 'base64')
  if (bytes.length < 4 || bytes.length > MAX_PHOTO || bytes[0] !== 0xff || bytes[1] !== 0xd8) return null
  return { sha: createHash('sha256').update(bytes).digest('hex'), bytes }
}

/**
 * `live`: the user's live documents. `merge`: an exercise with a known uuid is not touched (the missing maxes are
 * added), one with the same name but a different uuid is merged into the existing one, a workout already
 * present is skipped. `replace`: everything that is not a setting disappears and starts again from the file.
 */
export function planImport(file: BackupFile, live: Iterable<LiveDoc>, mode: 'merge' | 'replace'): ImportPlan {
  const l = split(live)
  const plan: ImportPlan = {
    put: [], del: [], photos: new Map(), counts: { exercises: 0, workouts: 0, sets: 0, records: 0, bodyWeights: 0, templates: 0, measurements: 0 }, orphans: 0, dropped: 0,
  }
  const putKeys = new Set<string>()
  const add = (kind: Kind, uuid: string, data: unknown, count?: keyof ImportPlan['counts']) => {
    const parsed = parseDoc(kind, uuid, data)
    if ('error' in parsed) { plan.dropped++; return false }
    const key = `${kind}:${uuid}`
    if (putKeys.has(key)) return false
    putKeys.add(key)
    plan.put.push({ kind, uuid, data: parsed.data })
    if (count) plan.counts[count]++
    return true
  }
  const merge = mode === 'merge'

  const liveEx = new Map(l.exercises.map((e) => [e.uuid, e]))
  const liveByName = new Map<string, LiveDoc<'exercise'>>()
  for (const e of [...l.exercises].sort((a, b) => a.data.sortIndex - b.data.sortIndex)) {
    if (!liveByName.has(normName(e.data.name))) liveByName.set(normName(e.data.name), e)
  }
  const liveRecs = new Map<string, LiveDoc<'record'>[]>()
  for (const r of l.records) (liveRecs.get(r.data.exercise) ?? liveRecs.set(r.data.exercise, []).get(r.data.exercise)!).push(r)
  const liveRecIds = new Set(l.records.map((r) => r.uuid))
  const liveWk = new Set(l.workouts.map((w) => w.uuid))
  const liveBw = new Set(l.bodyweights.map((b) => b.uuid))
  const liveMeas = new Set(l.measurements.map((x) => x.uuid))
  const liveTpl = new Set(l.templates.map((t) => t.uuid))
  const liveProg = new Set(l.programs.map((p) => p.uuid))
  const fileProg = new Set((file.programs ?? []).map((p) => p.uuid))

  // file to existing one (or itself)
  const exMap = new Map<string, string>()
  const fileSets = new Map<string, SetDTO[]>()
  for (const w of file.workouts) for (const s of w.sets) if (s.exerciseUUID) (fileSets.get(s.exerciseUUID) ?? fileSets.set(s.exerciseUUID, []).get(s.exerciseUUID)!).push(s)

  for (const ex of file.exercises) {
    const group: MuscleGroup = (MUSCLE_GROUPS as readonly string[]).includes(ex.muscleGroup) ? (ex.muscleGroup as MuscleGroup) : 'petto'
    const photo = decodePhoto(ex.photo)
    // an old backup has no id: it is worked out from the name; if it stays custom it keeps the icon it was showing
    // (an exercise made by hand on purpose is not linked to the catalog by name)
    const catalog = ex.isCustom ? '' : (ex.catalogID ?? matchByName(CATALOG, ex.name)?.id ?? '')
    const doc = (): ExerciseDoc => ({
      name: cut(ex.name.trim(), 80) || 'Senza nome', muscleGroup: group, notes: cut(ex.notes, 2000),
      incrementStep: clamp(ex.incrementStep, 0.01, 100), sortIndex: clampInt(ex.sortIndex, -1e6, 1e6),
      isArchived: ex.isArchived, createdAt: ex.createdAt,
      glyph: isGlyph(ex.glyph) ? ex.glyph : ex.catalogID === undefined && !catalog ? suggestedGlyph(ex.name, group) : '',
      photo: photo?.sha ?? '', photoOffset: Math.min(1, Math.max(-1, ex.photoOffset ?? 0)),
      isUnilateral: ex.isUnilateral === true, restSeconds: clampInt(ex.restSeconds ?? 0, 0, 3600),
      catalog, hidden: ex.isHidden === true, custom: ex.isCustom === true,
      muscles: cleanMuscles(ex.muscles ?? []) ?? [], view: ex.view === 'front' || ex.view === 'back' ? ex.view : '',
      barWeight: ex.barWeight ?? 0, weightDisplay: ex.weightDisplay === 'relative' ? 'relative' : 'absolute',
      plateLoaded: ex.plateLoaded === true, perSide: ex.perSide === true,
      ...((LIMBS as readonly unknown[]).includes(ex.limbs) ? { limbs: ex.limbs as Limbs } : {}),
      ...((MEASURES as readonly unknown[]).includes(ex.measure) ? { measure: ex.measure as Measure } : {}),
      ...(ex.restOff === true ? { restOff: true as const } : {}),
      ...(ex.unit === 'kg' || ex.unit === 'lb' ? { unit: ex.unit } : {}),
      ...(!catalog && (EQUIPMENT as readonly unknown[]).includes(ex.equipment) ? { equipment: ex.equipment as Equipment } : {}),
    })
    let target = ex.uuid
    let isNew = true
    if (merge && liveEx.has(ex.uuid)) { isNew = false }
    else if (merge && liveByName.has(normName(ex.name))) {
      const existing = liveByName.get(normName(ex.name))!
      target = existing.uuid
      isNew = false
      if (photo && !existing.data.photo) {
        add('exercise', target, { ...existing.data, photo: photo.sha })
        plan.photos.set(photo.sha, photo.bytes)
      }
    }
    exMap.set(ex.uuid, target)
    if (isNew && add('exercise', ex.uuid, doc(), 'exercises') && photo) plan.photos.set(photo.sha, photo.bytes)

    // maxes: only the manual ones; the automatic ones are recomputed from the sets
    const sets = fileSets.get(ex.uuid) ?? []
    for (const r of ex.records) {
      if (r.isEstimated) {
        const explained = sets.some((s) => !s.isWarmup && s.reps === r.reps && Math.abs(s.weight - r.weight) < EPSILON && s.createdAt === r.date)
        if (!explained) plan.orphans++
        continue
      }
      if (merge && liveRecIds.has(r.uuid)) continue
      if (merge && !isNew) {
        const dup = [...(liveRecs.get(target) ?? [])].some((x) =>
          x.data.date === r.date && x.data.reps === r.reps && Math.abs(x.data.weight - r.weight) < EPSILON && (x.data.singleArm === true) === (r.singleArm === true))
        if (dup) continue
      }
      add('record', r.uuid, { exercise: target, date: r.date, weight: clamp(r.weight, 0.01, 2000), reps: clampInt(r.reps, 1, 1000), note: cut(r.note, 500), singleArm: r.singleArm === true }, 'records')
    }
  }

  /** Rows of the file with the exercise brought to the real one (merge by name); those without an exercise disappear. */
  const mapItems = (items: ItemDTO[] | undefined) => {
    // the ids of the planned sets are unique within a plan: a repeated one (file edited by hand) gets a new id, it does not drop the document
    const seen = new Set<string>()
    const mapRows = (rows: RowDTO[]): PlanRow[] => rows.slice(0, MAX_ROWS).map((r) => {
      let id = normUuid(r.id) ?? newUuid()
      if (seen.has(id)) id = newUuid()
      seen.add(id)
      const repsMin = clampInt(r.repsMin, 0, 1000)
      return {
        id, type: (ROW_TYPES as readonly unknown[]).includes(r.type) ? r.type as RowType : 'normal', weight: r.weight == null ? null : clamp(r.weight, 0, 2000),
        repsMin, repsMax: Math.max(repsMin, clampInt(r.repsMax, 0, 1000)),
        ...(r.seconds !== undefined ? { seconds: clampInt(r.seconds, 0, 86400) } : {}), ...(r.distance !== undefined ? { distance: clamp(r.distance, 0, 1e6) } : {}),
      }
    })
    return (items ?? []).flatMap((i) => {
      const ex = exMap.get(i.exerciseUUID) ?? (liveEx.has(i.exerciseUUID) ? i.exerciseUUID : null)
      if (!ex) return []
      const repsMin = clampInt(i.repsMin, 0, 100)
      const out: TemplateItem = { exercise: ex, sets: clampInt(i.sets, 0, 20), repsMin, repsMax: Math.max(repsMin, clampInt(i.repsMax, 0, 100)), weight: i.weight == null ? null : clamp(i.weight, 0, 2000) }
      if (i.rows?.length) out.rows = mapRows(i.rows)
      if (i.rest !== undefined) out.rest = clampInt(i.rest, 0, 3600)
      if (i.note) out.note = cut(i.note, 500)
      if (i.superset !== undefined) out.superset = clampInt(i.superset, 1, 20)
      if (i.today) out.today = cut(i.today, 500)
      return [out]
    }).slice(0, MAX_ITEMS)
  }

  for (const w of file.workouts) {
    if (merge && liveWk.has(w.uuid)) continue
    const workoutDoc = {
      date: w.date, endedAt: w.endedAt ?? null, note: cut(w.note, 2000), name: cut(w.name, 80), focus: cleanFocus(w.focus) ?? '',
      template: w.template ?? '', plan: mapItems(w.plan),
      ...(w.paused ? { paused: clampInt(w.paused, 0, MAX_PAUSED) } : {}), ...(w.pausedAt ? { pausedAt: w.pausedAt } : {}),
    }
    // photos that cannot be decoded are dropped one by one; only 'friends' counts as visibility, the rest is "only you"
    const shots = [...new Map((w.photos ?? []).flatMap((b64) => { const p = decodePhoto(b64); return p ? [[p.sha, p] as const] : [] })).values()]
    if (shots.length) Object.assign(workoutDoc, { photos: shots.map((p) => p.sha) })
    if (w.visibility === 'friends') Object.assign(workoutDoc, { visibility: 'friends' })
    if (!add('workout', w.uuid, workoutDoc, 'workouts')) continue
    for (const p of shots) plan.photos.set(p.sha, p.bytes)
    for (const s of w.sets) {
      const ex = s.exerciseUUID ? (exMap.get(s.exerciseUUID) ?? (liveEx.has(s.exerciseUUID) ? s.exerciseUUID : null)) : null
      add('set', s.uuid, {
        workout: w.uuid, exercise: ex, weight: clamp(s.weight, 0, 2000), reps: clampInt(s.reps, 0, 1000),
        rpe: s.rpe !== undefined && s.rpe >= 1 && s.rpe <= 10 ? s.rpe : null, isWarmup: s.isWarmup,
        order: clampInt(s.order, 0, 1e6), createdAt: s.createdAt, noRecord: s.excludedFromRecords === true, singleArm: s.singleArm === true,
        ...((SET_TYPES as readonly unknown[]).includes(s.type) ? { type: s.type as SetType } : {}),
        ...(s.seconds !== undefined ? { seconds: clampInt(s.seconds, 0, 86400) } : {}), ...(s.distance !== undefined ? { distance: clamp(s.distance, 0, 1e6) } : {}),
      }, 'sets')
    }
  }
  for (const b of file.bodyWeights ?? []) {
    if (merge && liveBw.has(b.uuid)) continue
    add('bodyweight', b.uuid, { date: b.date, weight: clamp(b.weight, 20, 400), fromHealth: b.fromHealth }, 'bodyWeights')
  }

  for (const x of file.measurements ?? []) {
    if (merge && liveMeas.has(x.uuid)) continue
    const { uuid, photo: b64, note, ...rest } = x
    const photo = decodePhoto(b64)
    const doc: Record<string, unknown> = { date: rest.date }
    if (rest.bodyFat !== undefined) doc.bodyFat = clamp(rest.bodyFat, 0, 80)
    if (rest.leanMass !== undefined) doc.leanMass = clamp(rest.leanMass, 1, 400)
    for (const f of LENGTH_FIELDS) if (rest[f] !== undefined) doc[f] = clamp(rest[f]!, 5, 300)
    if (note) doc.note = cut(note, 500)
    if (photo) doc.photo = photo.sha
    if (add('measurement', uuid, doc satisfies Partial<MeasurementDoc> as MeasurementDoc, 'measurements') && photo) plan.photos.set(photo.sha, photo.bytes)
  }

  for (const p of file.programs ?? []) {
    if (merge && liveProg.has(p.uuid)) continue
    add('program', p.uuid, { name: cut(p.name.trim(), 80) || 'Senza nome', sortIndex: clampInt(p.sortIndex, -1e6, 1e6), createdAt: p.createdAt, useDays: p.useDays === true })
  }
  for (const t of file.templates ?? []) {
    if (merge && liveTpl.has(t.uuid)) continue
    // the general program must exist (in the file or already here), otherwise the day stays without one
    const program = t.programID && (fileProg.has(t.programID) || liveProg.has(t.programID)) ? t.programID : ''
    const weekday = Number.isInteger(t.weekday) && t.weekday! >= 0 && t.weekday! <= 6 ? t.weekday! : -1
    add('template', t.uuid, { name: cut(t.name.trim(), 80) || 'Senza nome', items: mapItems(t.items), sortIndex: clampInt(t.sortIndex, -1e6, 1e6), createdAt: t.createdAt, hidden: t.isHidden === true, icon: isTemplateIcon(t.icon) ? t.icon : '', program, weekday }, 'templates')
  }

  if (!merge) {
    for (const d of [...l.exercises, ...l.records, ...l.workouts, ...l.sets, ...l.bodyweights, ...l.templates, ...l.programs, ...l.measurements]) {
      if (!putKeys.has(`${d.kind}:${d.uuid}`)) plan.del.push({ kind: d.kind, uuid: d.uuid })
    }
  }
  return plan
}
