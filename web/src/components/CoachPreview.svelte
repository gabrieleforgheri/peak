<script lang="ts">
	import type { GeneratedProgram } from '@common/coach.ts'
	import type { CatalogEntry } from '@common/catalog.ts'
	import { MUSCLE_INFO, type Muscle } from '@common/muscle-info.ts'
	import { RECOMMENDED_WEEKLY_SETS } from '@common/statistics.ts'
	import { entryName } from '../lib/catalog.ts'
	import { lang, locale, t, tn } from '../lib/i18n.ts'
	import { dayName, setsText } from '../lib/programs.ts'
	import FigThumb from './FigThumb.svelte'
	import SetsBar from './SetsBar.svelte'

	/** L'anteprima di una scheda generata: i giorni con gli esercizi, serie per ripetizioni, minuti stimati e serie a settimana per muscolo. */
	let { g, catalog }: { g: GeneratedProgram; catalog: readonly CatalogEntry[] } = $props()

	const byId = $derived(new Map(catalog.map((e) => [e.id, e])))
	const nf = new Intl.NumberFormat(locale, { maximumFractionDigits: 1 })
	const muscleName = (m: string) => MUSCLE_INFO[m as Muscle]?.[lang] ?? m
	const weekly = $derived(Object.entries(g.weeklySets).filter(([, n]) => n > 0).sort((a, b) => b[1] - a[1]))
	const band = RECOMMENDED_WEEKLY_SETS
	const name = $derived(lang === 'en' ? g.en.name : g.it.name)
	const description = $derived(lang === 'en' ? g.en.description : g.it.description)
</script>

<div class="head">
	<h2 class="mid">{name}</h2>
	<p class="small muted">{description}</p>
</div>

{#each g.days as d, i}
	<div class="row between sec-row">
		<div class="sec-title">{dayName(d)}</div>
		<span class="small muted num">{tn(g.minutes[i] ?? 0, '1 min', '{0} min')}</span>
	</div>
	<div class="card list">
		{#each d.items as it}
			{@const e = byId.get(it.catalog)}
			<div class="item">
				{#if e}<FigThumb muscles={e.muscles} view={e.view} group={e.group} size={44} />{:else}<span class="ph"></span>{/if}
				<b class="grow ellipsis">{e ? entryName(e) : it.catalog}</b>
				<span class="num">{setsText(it)}</span>
			</div>
		{/each}
	</div>
{/each}

<div class="sec-title">{t('Serie a settimana per muscolo')}</div>
<div class="card list">
	{#each weekly as [mu, n] (mu)}
		<div class="mrow">
			<div class="row between"><span class="ellipsis">{muscleName(mu)}</span><b class="num">{nf.format(n)}</b></div>
			<SetsBar sets={n} {band} label={t('{0}: {1} serie, fascia consigliata {2}-{3}', muscleName(mu), nf.format(n), band[0], band[1])} />
		</div>
	{/each}
</div>
<p class="small faint legend"><i class="bandkey"></i>{t('Fascia consigliata: {0}-{1} serie a settimana', band[0], band[1])}</p>

<style>
	.head h2 { margin: 0; }
	.head p { margin-top: var(--s-xs); }
	.ph { width: 44px; height: 44px; flex: none; }
	.mrow { display: flex; flex-direction: column; gap: var(--s-xs); padding: var(--s-s) 0; }
	.mrow:first-child { padding-top: 0; }
	.mrow:last-child { padding-bottom: 0; }
	.legend { display: flex; align-items: center; gap: var(--s-s); margin-top: var(--s-s); }
	.bandkey { width: 18px; height: 10px; border-radius: 3px; background: var(--band); border: 1px dashed var(--band-edge); flex: none; }
</style>
