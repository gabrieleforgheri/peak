<script lang="ts">
	import { metricSeries, metricsFor, type ExSet, type Metric } from '@common/exercise-stats.ts'
	import { METRIC_NAME, metricText } from '../lib/exstats.ts'
	import { t } from '../lib/i18n.ts'
	import { go } from '../lib/router.svelte.ts'
	import type { Ex } from '../lib/types.ts'
	import ExerciseChart from './ExerciseChart.svelte'

	/** Il grafico dell'esercizio: una metrica alla volta (pillole), un punto per allenamento, nell'intervallo scelto. */
	let { ex, sets }: { ex: Ex; sets: ExSet[] } = $props()

	type Range = '3m' | '1y' | 'all'
	let range = $state<Range>('all')
	let picked = $state<Metric | null>(null)
	const metrics = $derived(metricsFor(ex.measure))
	// la metrica scelta vale solo se è del tipo di questo esercizio
	const metric = $derived(picked && metrics.includes(picked) ? picked : metrics[0])
	const all = $derived(metricSeries(sets, metric, ex.measure))
	const points = $derived.by(() => {
		const days = range === '3m' ? 90 : range === '1y' ? 365 : 0
		return days ? all.filter((p) => p.date >= Date.now() - days * 86_400_000) : all
	})
	const RANGES: [Range, string][] = [['3m', t('3 mesi')], ['1y', t('1 anno')], ['all', t('Tutto')]]
</script>

<div class="card">
	<div class="row between" style="margin-bottom:var(--s-s)">
		<div class="sec-title" style="margin:0">{t('Andamento')}</div>
		<div class="seg" style="width:auto;flex:none;white-space:nowrap" role="group" aria-label={t('Intervallo')}>
			{#each RANGES as [r, label]}<button class:on={range === r} aria-pressed={range === r} onclick={() => (range = r)}>{label}</button>{/each}
		</div>
	</div>
	{#if all.length === 0}
		<div class="small muted center" style="padding:var(--s-xl) 0">{t('Registra qualche serie per vedere l\'andamento.')}</div>
	{:else if points.length === 0}
		<div class="small muted center" style="padding:var(--s-xl) 0">{t('Nessun allenamento in questo intervallo.')}</div>
	{:else}
		<ExerciseChart {points} label={METRIC_NAME[metric]} fmt={(v) => metricText(metric, v, ex.unit)} onopen={(w) => go(`allenamento/${w}/dettaglio`)} />
	{/if}
	{#if metrics.length > 1}
		<div class="chips" role="group" aria-label={t('Metrica')} style="margin-top:var(--s-s)">
			{#each metrics as k}<button class="chip" class:on={metric === k} aria-pressed={metric === k} onclick={() => (picked = k)}>{METRIC_NAME[k]}</button>{/each}
		</div>
	{/if}
</div>
