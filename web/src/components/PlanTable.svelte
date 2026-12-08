<script lang="ts">
	import { MAX_ROWS, type PlanRow, type RowType, type TemplateItem } from '@common/docs.ts'
	import { expandItem, nextRow, withRows } from '@common/plan.ts'
	import { columnsOf, rowLabels, type Field } from '@common/session.ts'
	import { weightCodec } from '../lib/live.ts'
	import { unit } from '../lib/fmt.ts'
	import { locale, t } from '../lib/i18n.ts'
	import type { Ex } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import NumField from './NumField.svelte'
	import SetTypeSheet from './SetTypeSheet.svelte'

	/**
	 * Le serie previste di un esercizio nel giorno: una riga per serie, come la tabella dell'allenamento (tipo, peso, ripetizioni o
	 * intervallo, durata o distanza secondo il tipo di misura). Un giorno vecchio, senza `rows`, si legge come `sets` righe uguali e
	 * `rows` si scrive solo al primo cambio: aprirlo e chiuderlo non tocca niente. Le righe si chiavano per posizione, non per id: al
	 * primo cambio gli id diventano veri e i campi non devono essere ricreati (si perderebbe il fuoco passando da un campo all'altro).
	 * Ogni cambio rimette a posto i vecchi campi con `withRows`.
	 */
	let { ex, item, onchange }: { ex: Ex; item: TemplateItem; onchange: (item: TemplateItem) => void } = $props()

	const GHOST = Array.from({ length: MAX_ROWS }, (_, k) => `v${k}`)
	const view = $derived<PlanRow[]>(item.rows ?? expandItem(item, GHOST))
	const types = $derived(view.map((r) => r.type))
	const labels = $derived(rowLabels(types).map((l) => t(l)))
	const cols = $derived(columnsOf(ex.measure))
	const codec = $derived(weightCodec(ex))

	const base = () => item.rows ?? expandItem(item)
	const write = (rows: PlanRow[]) => onchange(withRows(item, rows))
	function edit(i: number, patch: Partial<PlanRow>) {
		write(base().map((r, k) => {
			if (k !== i) return r
			const next = { ...r, ...patch }
			// campi opzionali: assenti quando vuoti
			if (!next.seconds) delete next.seconds
			if (!next.distance) delete next.distance
			return next
		}))
	}
	const add = () => write([...base(), nextRow(base())])
	const remove = (i: number) => write(base().filter((_, k) => k !== i))

	// un solo numero vale come intervallo piatto; il massimo non scende sotto il minimo e viceversa
	const setMin = (i: number, v: number | null) => edit(i, { repsMin: v ?? 0, repsMax: Math.max(view[i]!.repsMax, v ?? 0) })
	const setMax = (i: number, v: number | null) => edit(i, v ? { repsMax: v, repsMin: Math.min(view[i]!.repsMin, v) } : { repsMax: view[i]!.repsMin })

	const num = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2, useGrouping: false }).format(v)
	const WIDTH: Record<Field, string> = { weight: 'minmax(0, 1fr)', reps: 'minmax(0, 1.8fr)', seconds: 'minmax(0, 1.3fr)', distance: 'minmax(0, 1fr)' }
	const grid = $derived(`40px ${cols.map((c) => WIDTH[c]).join(' ')}`)
	const unitName = $derived(unit().toUpperCase())
	const HEAD = $derived<Record<Field, string>>({
		weight: ex.measure === 'weighted' || ex.measure === 'durationWeight' ? `+${unitName}` : ex.measure === 'assisted' ? `−${unitName}` : unitName,
		reps: t('RIP'), seconds: t('TEMPO'), distance: t('METRI'),
	})
	const label = (c: Field, i: number) => `${HEAD[c]}, ${t('Serie')} ${labels[i]}`

	let typing = $state<number | null>(null)
</script>

<div class="table" role="table" aria-label={ex.name}>
	{#if view.length}
		<div class="tr th" role="row" style:grid-template-columns={grid}>
			<span role="columnheader">{t('SERIE')}</span>
			{#each cols as c (c)}<span role="columnheader">{HEAD[c]}</span>{/each}
		</div>
	{/if}
	{#each view as r, i (i)}
		<div class="tr" role="row" style:grid-template-columns={grid}>
			<button class="no {types[i]}" onclick={() => (typing = i)} aria-label={t('Tipo di serie')}>{labels[i]}</button>
			{#each cols as c (c)}
				<span role="cell" class="cell">
					{#if c === 'weight'}
						<NumField kind="decimal" max={9999} label={label(c, i)} value={r.weight === null ? null : codec.toField(r.weight)} placeholder="" oncommit={(v) => edit(i, { weight: v === null || (v === 0 && ex.measure === undefined) ? null : Math.min(2000, codec.toKg(v)) })} />
					{:else if c === 'reps'}
						<NumField kind="int" max={1000} label="{HEAD[c]} min, {t('Serie')} {labels[i]}" value={r.repsMin || null} oncommit={(v) => setMin(i, v)} />
						<span class="dash" aria-hidden="true">–</span>
						<NumField kind="int" max={1000} label="{HEAD[c]} max, {t('Serie')} {labels[i]}" value={r.repsMax && r.repsMax !== r.repsMin ? r.repsMax : null} placeholder={r.repsMin ? String(r.repsMin) : ''} oncommit={(v) => setMax(i, v)} />
					{:else if c === 'seconds'}
						<NumField kind="time" max={86400} label={label(c, i)} value={r.seconds ?? null} placeholder="0:00" oncommit={(v) => edit(i, { seconds: v ?? undefined })} />
					{:else}
						<NumField kind="decimal" max={1e6} label={label(c, i)} value={r.distance ?? null} placeholder={num(0)} oncommit={(v) => edit(i, { distance: v ?? undefined })} />
					{/if}
				</span>
			{/each}
		</div>
	{/each}
</div>
<button class="btn small block add" onclick={add} disabled={view.length >= MAX_ROWS}><Icon name="plus" size={18} />{t('Aggiungi serie')}</button>

{#if typing !== null}
	{@const i = typing}
	<SetTypeSheet title={t('Serie {0}', labels[i] ?? '')} type={types[i] as RowType} group={ex.muscleGroup}
		onpick={(ty) => edit(i, { type: ty })} onremove={() => remove(i)} onclose={() => (typing = null)} />
{/if}

<style>
	.table { margin: 0 calc(var(--s-xs) * -1); }
	.tr { display: grid; align-items: center; gap: var(--s-xs); min-height: 48px; padding: 0 var(--s-xs); border-radius: var(--r-xs); }
	.th { min-height: 28px; font-size: var(--fs-micro); font-weight: 800; letter-spacing: .02em; color: var(--text-3); text-align: center; }
	.cell { display: flex; align-items: center; gap: var(--s-xs); min-width: 0; }
	.dash { color: var(--text-3); flex: none; }
	.no { height: 44px; border: 0; background: none; font-weight: 800; font-size: var(--fs-subhead); color: var(--text-2); padding: 0; }
	.no.warmup { color: var(--set-warmup); }
	.no.failure { color: var(--set-failure); }
	.no.drop { color: var(--set-drop); }
	.add { margin-top: var(--s-xs); }
</style>
