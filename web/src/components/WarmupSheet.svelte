<script lang="ts">
	import { DEFAULT_WARMUP_STEPS, MAX_WARMUP_STEPS, warmupPlanFor } from '@common/domain.ts'
	import { setSetting } from '../lib/actions.ts'
	import { stepOf } from '../lib/derive.ts'
	import { fmtFor } from '../lib/fmt.ts'
	import { locale, t } from '../lib/i18n.ts'
	import { insertWarmup, warmupTarget, weightCodec } from '../lib/live.ts'
	import { getModel } from '../lib/store.svelte.ts'
	import { toast } from '../lib/toast.svelte.ts'
	import type { Ex, Wk } from '../lib/types.ts'
	import Icon from './Icon.svelte'
	import Sheet from './Sheet.svelte'

	/** «Aggiungi riscaldamento»: carico di arrivo, passi modificabili (percentuale e ripetizioni), anteprima dei pesi e «Inserisci». */
	let { wk, ex, onclose }: { wk: Wk; ex: Ex; onclose: () => void } = $props()
	const m = getModel()
	const { fromUnit, toUnit } = fmtFor(() => ex)
	const codec = weightCodec(ex)
	const nf = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 2, useGrouping: false }).format(v)
	const parse = (raw: string): number | null => { const n = Number(raw.trim().replace(',', '.')); return raw.trim() !== '' && Number.isFinite(n) && n >= 0 ? n : null }

	const start = warmupTarget(wk, ex)
	let target = $state(start === null ? '' : nf(codec.toField(start)))
	let steps = $state(m.settings.warmupSteps.map((s) => ({ ...s })))
	const targetKg = $derived.by(() => { const v = parse(target); return v && v > 0 ? codec.toKg(v) : null })
	// il piano si calcola sul totale nell'unita' scelta (la griglia e' quella del macchinario); la sbarra serve solo allo 0 %
	const plan = $derived(warmupPlanFor(ex.measure, targetKg === null ? null : toUnit(targetKg), stepOf(ex, m), steps, codec.bar))
	const changed = $derived(JSON.stringify(steps) !== JSON.stringify(m.settings.warmupSteps))

	const setStep = (i: number, k: 'percent' | 'reps', raw: string, max: number, min: number) => {
		const v = parse(raw)
		if (v !== null && Number.isInteger(v) && v >= min && v <= max) steps[i]![k] = v
	}
	function insert() {
		if (!plan.length) return
		if (changed) setSetting('warmupSteps', steps.map((s) => ({ ...s })))
		const n = insertWarmup(wk.uuid, ex.uuid, plan.map((s) => ({ weight: fromUnit(s.weight), reps: s.reps })))
		if (!n) toast(t('Non c\'è posto per altre righe.'))
		onclose()
	}
</script>

<Sheet title={t('Aggiungi riscaldamento')} {onclose}>
	<div class="stack">
		<p class="small muted">{ex.name}</p>
		<label class="field"><span>{t('Peso di arrivo')}{codec.mode === 'side' ? ` · ${t('per lato')}` : codec.mode === 'rel' ? ` · ${t('solo dischi')}` : ''}</span>
			<input class="input num" inputmode="decimal" enterkeyhint="done" bind:value={target} placeholder="0" /></label>

		<div class="steps" role="group" aria-label={t('Passi del riscaldamento')}>
			{#each steps as s, i (i)}
				<div class="step">
					<label class="num"><input class="input num" inputmode="numeric" value={s.percent} aria-label={t('Percentuale')} onchange={(e) => { setStep(i, 'percent', e.currentTarget.value, 100, 0); e.currentTarget.value = String(steps[i]!.percent) }} />%</label>
					<label class="num"><input class="input num" inputmode="numeric" value={s.reps} aria-label={t('Ripetizioni')} onchange={(e) => { setStep(i, 'reps', e.currentTarget.value, 50, 1); e.currentTarget.value = String(steps[i]!.reps) }} />{t('rip')}</label>
					<button class="icon-btn" onclick={() => steps.splice(i, 1)} aria-label={t('Togli il passo')}><Icon name="x" size={18} /></button>
				</div>
			{/each}
			<div class="row">
				{#if steps.length < MAX_WARMUP_STEPS}<button class="btn small" onclick={() => steps.push({ percent: 50, reps: 5 })}><Icon name="plus" size={16} />{t('Passo')}</button>{/if}
				<button class="link small" onclick={() => (steps = DEFAULT_WARMUP_STEPS.map((x) => ({ ...x })))}>{t('Ripristina 40, 60 e 80 %')}</button>
			</div>
		</div>

		<div class="card prev" aria-live="polite">
			<div class="tiny muted">{t('Anteprima')}</div>
			{#each plan as s (s.weight)}
				<div class="row between num"><span>{nf(codec.toField(fromUnit(s.weight)))} {codec.mode === 'total' ? '' : codec.mode === 'side' ? t('/lato') : t('dischi')} × {s.reps}</span><span class="muted">{Math.round(s.percent * 100)} %</span></div>
			{:else}
				<div class="small muted">{targetKg === null ? t('Scrivi il peso con cui vuoi arrivare.') : t('Con questo peso e questi passi non serve riscaldamento.')}</div>
			{/each}
		</div>
		<button class="btn primary block" onclick={insert} disabled={!plan.length}>{t('Inserisci')}</button>
	</div>
</Sheet>

<style>
	.steps { display: flex; flex-direction: column; gap: var(--s-s); }
	.step { display: grid; grid-template-columns: 1fr 1fr 44px; gap: var(--s-s); align-items: center; }
	.step label { display: flex; align-items: center; gap: var(--s-s); }
	.step .icon-btn { width: 44px; height: 44px; }
	.prev { display: flex; flex-direction: column; gap: var(--s-xs); }
</style>
