<script lang="ts">
	import { t } from '../lib/i18n.ts'
	import { locale } from '../lib/i18n.ts'
	import Sheet from './Sheet.svelte'

	/** RPE: quanto era dura la serie, da 6 a 10, con una riga che spiega ogni valore. */
	let { value, onpick, onclose }: { value: number | null; onpick: (v: number | null) => void; onclose: () => void } = $props()

	const VALUES: [number, string][] = [
		[6, t('Facile: 4 o più ripetizioni in più.')], [7, t('Circa 3 ripetizioni in più.')], [7.5, t('Da 2 a 3 ripetizioni in più.')],
		[8, t('Circa 2 ripetizioni in più.')], [8.5, t('Da 1 a 2 ripetizioni in più.')], [9, t('Ancora 1 ripetizione.')],
		[9.5, t('Forse ancora 1 ripetizione.')], [10, t('Sforzo massimo: nessuna ripetizione in più.')],
	]
	const nf = (v: number) => new Intl.NumberFormat(locale, { maximumFractionDigits: 1 }).format(v)
</script>

<Sheet title={t('RPE')} {onclose}>
	<div class="stack">
		<p class="small muted">{t('Quante ripetizioni ti restavano alla fine della serie.')}</p>
		<div class="card list">
			{#each VALUES as [v, text] (v)}
				<button class="item" aria-pressed={value === v} onclick={() => { onpick(v); onclose() }}>
					<b class="num" style="width:36px;{value === v ? 'color:var(--accent)' : ''}">{nf(v)}</b>
					<span class="grow small muted">{text}</span>
				</button>
			{/each}
		</div>
		{#if value !== null}<button class="btn block" onclick={() => { onpick(null); onclose() }}>{t('Nessun RPE')}</button>{/if}
	</div>
</Sheet>
