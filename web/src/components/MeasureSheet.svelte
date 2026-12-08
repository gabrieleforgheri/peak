<script lang="ts">
	import { isoSec, type MeasurementDoc } from '@common/docs.ts'
	import { VALUE_FIELDS, hasContent, lastValues, lengthShown, lengthToCm, type ValueField } from '@common/measurements.ts'
	import { addBodyWeight } from '../lib/actions.ts'
	import { fromDateInput, fromUnit, toDateInput, toUnit, unit } from '../lib/fmt.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { FIELD_NAMES, PAIRS, SINGLES } from '../lib/measure-names.ts'
	import { deleteMeasurement, dropIfUnused, entriesOf, measurementOnDay, preparePhotoFile, saveMeasurement } from '../lib/progress.ts'
	import { photoUrl } from '../lib/photo.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import type { Meas } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	let { entry = null, onclose }: { entry?: Meas | null; onclose: () => void } = $props()
	const m = getModel()
	const lu = m.settings.lengthUnit
	const wu = unit()
	const last = lastValues(entriesOf())
	const lastWeight = m.bodyweights.at(-1)?.weight

	// ---- i campi sono testo: vuoto = non misurato; il grigio e' l'ultimo valore inserito, nell'unita' mostrata ----
	const isLength = (f: ValueField) => f !== 'bodyFat' && f !== 'leanMass'
	const plain = (v: number): string => v.toLocaleString(locale, { maximumFractionDigits: 2, useGrouping: false })
	const show = (f: ValueField, v: number): string => plain(f === 'bodyFat' ? v : f === 'leanMass' ? toUnit(v) : lu === 'cm' ? v : lengthShown(v, lu))
	const parse = (s: string): number | null | undefined => {
		const v = s.trim().replace(',', '.')
		if (!v) return undefined
		const n = Number(v)
		return Number.isFinite(n) ? n : null
	}
	/** Il valore nei dati (cm, kg, %), o null se non e' valido, undefined se vuoto. */
	const stored = (f: ValueField, s: string): number | null | undefined => {
		const n = parse(s)
		if (n === undefined || n === null) return n
		const v = f === 'bodyFat' ? n : f === 'leanMass' ? fromUnit(n) : lengthToCm(n, lu)
		const [lo, hi] = f === 'bodyFat' ? [0, 80] : f === 'leanMass' ? [1, 400] : [5, 300]
		return v >= lo && v <= hi ? v : null
	}

	const initial: Record<string, string> = Object.fromEntries(VALUE_FIELDS.map((f) => [f, entry?.[f] !== undefined ? show(f, entry[f]!) : '']))
	let text = $state<Record<string, string>>({ ...initial })
	let weight = $state('')
	let note = $state(entry?.note ?? '')
	let day = $state(toDateInput(entry?.dateMs ?? Date.now()))
	let photo = $state(entry?.photo ?? '')
	let fresh = $state<string | null>(null) // scelta in questa finestra: se non si salva, la copia locale va tolta
	let src = $state('')
	let busy = $state(false)
	$effect(() => { const s = photo; src = ''; if (s) photoUrl(s).then((u) => { if (photo === s) src = u }) })

	const bad = (f: ValueField) => stored(f, text[f]) === null
	const weightKg = $derived(parse(weight) === undefined || parse(weight) === null ? parse(weight) : fromUnit(parse(weight)!))
	const weightBad = $derived(weightKg === null || (weightKg !== undefined && (weightKg < 20 || weightKg > 400)))
	const anyBad = $derived(VALUE_FIELDS.some(bad) || weightBad)
	const sameDay = $derived(entry ? null : measurementOnDay(fromDateInput(day)))

	/** I valori digitati: solo quelli cambiati rispetto al testo iniziale si convertono (rileggere «in» non sposta i cm salvati). */
	function build(): MeasurementDoc {
		const { uuid: _id, dateMs: _ms, ...own } = entry ?? ({} as Meas)
		const out: MeasurementDoc = entry ? own : { ...(sameDay?.data ?? { date: isoSec(fromDateInput(day)) }) }
		for (const f of VALUE_FIELDS) {
			if (entry && text[f] === initial[f]) continue
			const v = stored(f, text[f])
			if (v === undefined) { if (entry) delete out[f] } else if (v !== null) out[f] = v
		}
		const n = note.trim()
		if (n) out.note = n
		else delete out.note
		if (photo) out.photo = photo
		else delete out.photo
		const changedDay = !entry || toDateInput(entry.dateMs) !== day
		if (changedDay && entry) out.date = isoSec(fromDateInput(day))
		return out
	}
	const doc = $derived(build())
	const canSave = $derived(!anyBad && (hasContent(doc) || (weightKg !== undefined && weightKg !== null)))

	async function pick(e: Event) {
		const file = (e.target as HTMLInputElement).files?.[0]
		;(e.target as HTMLInputElement).value = ''
		if (!file) return
		busy = true
		try {
			if (fresh) void dropIfUnused(fresh)
			fresh = photo = await preparePhotoFile(file)
		} finally { busy = false }
	}

	function save() {
		const when = fromDateInput(day)
		const d = build()
		if (weightKg !== undefined && weightKg !== null) addBodyWeight(weightKg, when)
		// la voce di quel giorno, se c'e' gia', si aggiorna: una per data
		if (hasContent(d)) saveMeasurement(entry?.uuid ?? sameDay?.uuid ?? null, d)
		fresh = null
		onclose()
	}
	function close() { if (fresh) void dropIfUnused(fresh); onclose() }
	function remove() {
		if (!entry || !confirm(t('Eliminare questa voce? Anche la sua foto.'))) return
		deleteMeasurement(entry.uuid)
		fresh = null
		onclose()
	}
	const unitOf = (f: ValueField) => (f === 'bodyFat' ? '%' : f === 'leanMass' ? wu : lu)
	const hint = (f: ValueField): string => (last[f] !== undefined ? show(f, last[f]!) : '')
</script>

{#snippet field(f: ValueField, label: string)}
	<label class="field">
		<span>{label} <span class="u">{unitOf(f)}</span></span>
		<input class="input num" inputmode="decimal" autocomplete="off" bind:value={text[f]} placeholder={hint(f)} aria-invalid={bad(f)} />
	</label>
{/snippet}

<Sheet title={entry ? t('Modifica misure') : t('Aggiungi misure')} onclose={close}>
	{#snippet action()}<button class="btn primary small" onclick={save} disabled={!canSave}>{t('Salva')}</button>{/snippet}
	<div class="stack">
		<label class="field"><span>{t('Data')}</span><input class="input" type="date" bind:value={day} min="2000-01-01" max={toDateInput(Date.now())} /></label>
		{#if sameDay}<p class="small muted">{t('C\'è già una voce di questo giorno: i campi che compili la aggiornano.')}</p>{/if}

		{#if !entry}
			<label class="field">
				<span>{t('Peso')} <span class="u">{wu}</span></span>
				<input class="input num" inputmode="decimal" autocomplete="off" bind:value={weight} placeholder={lastWeight === undefined ? '' : plain(toUnit(lastWeight))} aria-invalid={weightBad} />
			</label>
		{/if}
		<div class="grid2">
			{@render field('bodyFat', FIELD_NAMES.bodyFat)}
			{@render field('leanMass', FIELD_NAMES.leanMass)}
		</div>
		<div class="grid2">
			{#each SINGLES as f (f)}{@render field(f, FIELD_NAMES[f])}{/each}
		</div>
		{#each PAIRS as p (p.left)}
			<div class="pair" role="group" aria-label={p.name()}>
				<div class="sec-title">{p.name()}</div>
				<div class="grid2">
					{@render field(p.left, t('Sinistro'))}
					{@render field(p.right, t('Destro'))}
				</div>
			</div>
		{/each}
		{#if anyBad}<p class="small neg" role="alert">{t('Un valore è fuori dai limiti: controlla i campi in rosso.')}</p>{/if}

		<label class="field"><span>{t('Nota')}</span><textarea class="textarea" rows="2" maxlength="500" bind:value={note}></textarea></label>

		<div class="field">
			<span class="sec-title" style="margin:0 4px 6px">{t('Foto')}</span>
			<div class="row" style="align-items:flex-start">
				<div class="prev">{#if photo && src}<img {src} alt={t('Foto dei progressi')} />{:else}<Icon name="camera" size={28} />{/if}</div>
				<div class="stack grow" style="gap:var(--s-s)">
					<label class="btn small block" class:off={busy}><Icon name="camera" size={18} />{t('Scatta')}<input type="file" accept="image/*" capture="environment" hidden onchange={pick} /></label>
					<label class="btn small block" class:off={busy}><Icon name="upload" size={18} />{t('Dalla libreria')}<input type="file" accept="image/*" hidden onchange={pick} /></label>
					{#if photo}<button class="btn small danger block" onclick={() => { if (fresh) void dropIfUnused(fresh); fresh = null; photo = '' }}>{t('Rimuovi')}</button>{/if}
				</div>
			</div>
		</div>
		{#if entry}<button class="btn danger block" onclick={remove}>{t('Elimina voce')}</button>{/if}
	</div>
</Sheet>

<style>
	.grid2 { display: grid; grid-template-columns: 1fr 1fr; gap: var(--s-s); }
	.u { text-transform: none; letter-spacing: 0; color: var(--text-3); font-weight: 600; }
	.input[aria-invalid='true'] { border-color: var(--neg); }
	.pair .sec-title { margin: var(--s-xs) var(--s-xs) var(--s-s); }
	.prev { width: 120px; height: 160px; flex: none; border-radius: var(--r-s); overflow: hidden; background: var(--card); border: 1px solid var(--stroke); display: grid; place-items: center; color: var(--text-3); }
	.prev img { width: 100%; height: 100%; object-fit: cover; }
	.off { opacity: 0.5; pointer-events: none; }
	label.btn { cursor: pointer; }
</style>
