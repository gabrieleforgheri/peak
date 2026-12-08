<script lang="ts">
	import { tickIndices } from '@common/stats.ts'
	import { t } from '../lib/i18n.ts'
	import { inview } from '../lib/fx.ts'
	import Icon from './Icon.svelte'

	/**
	 * Più linee sullo stesso asse, un punto per gruppo (settimana, mese, anno) a passo fisso. `band` (opzionale, una coppia [min, max] per gruppo) disegna
	 * la fascia verde dei valori consigliati. Si tocca o si trascina per leggere un gruppo; i due pulsanti fanno lo stesso da tastiera.
	 * Nessun accesso allo store: tutto arriva dalle proprietà. `label` e `summary` sono l'alternativa testuale del grafico.
	 */
	let { labels, series, band = [], format = (n: number) => String(n), label = '', summary = '', height = 190 }: {
		/** Il nome di ogni gruppo sull'asse e nella lettura («23 mar»). */
		labels: string[]
		series: { id: string; name: string; color: string; values: number[] }[]
		band?: [number, number][]
		format?: (n: number) => string
		label?: string
		summary?: string
		height?: number
	} = $props()

	const padL = 30, padR = 8, padT = 10, padB = 22
	let box = $state(0)
	const W = $derived(Math.max(300, box))
	const count = $derived(labels.length)
	const x = (i: number) => padL + (count < 2 ? (W - padL - padR) / 2 : (i * (W - padL - padR)) / (count - 1))

	/** Il massimo «tondo» sopra i dati (1, 2, 5 x 10^k), così le righe dell'asse cadono su numeri leggibili. */
	const niceMax = (v: number): number => {
		if (v <= 0) return 4
		const p = 10 ** Math.floor(Math.log10(v))
		return [1, 2, 5, 10].map((m) => m * p).find((m) => m >= v) ?? v
	}
	const top = $derived(niceMax(Math.max(0, ...series.flatMap((s) => s.values), ...band.map((b) => b[1]))))
	const y = (v: number) => padT + (1 - v / top) * (height - padT - padB)
	const path = (vals: number[]) => vals.map((v, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)} ${y(v).toFixed(1)}`).join(' ')
	const bandPath = $derived(
		band.length === count && count >= 1
			? `${band.map((b, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)} ${y(b[1]).toFixed(1)}`).join(' ')} ${band.map((_, i) => `L${x(count - 1 - i).toFixed(1)} ${y(band[count - 1 - i]![0]).toFixed(1)}`).join(' ')}Z`
			: '',
	)
	const ticks = $derived(tickIndices(count, 5))
	const showDots = $derived(count <= 26)

	// il gruppo letto: di base l'ultimo
	let picked = $state<number | null>(null)
	const at = $derived(Math.min(count - 1, picked ?? count - 1))
	function point(e: PointerEvent) {
		const r = (e.currentTarget as SVGElement).getBoundingClientRect()
		const px = ((e.clientX - r.left) / r.width) * W
		picked = Math.max(0, Math.min(count - 1, Math.round(((px - padL) / Math.max(1, W - padL - padR)) * (count - 1))))
	}
	const step = (d: number) => (picked = Math.max(0, Math.min(count - 1, at + d)))
</script>

<div class="mlc" bind:clientWidth={box} use:inview>
	<svg viewBox="0 0 {W} {height}" role="img" aria-label={summary ? `${label}. ${summary}` : label} onpointerdown={point} onpointermove={(e) => { if (e.buttons || e.pointerType === 'mouse') point(e) }}>
		{#each [0, 0.5, 1] as g}
			<line x1={padL} x2={W - padR} y1={y(top * g)} y2={y(top * g)} stroke="var(--stroke)" stroke-width="1" />
			<text x={padL - 6} y={y(top * g) + 4} text-anchor="end" font-size="10" fill="var(--text-3)">{format(top * g)}</text>
		{/each}
		{#if bandPath}<path d={bandPath} fill="var(--band)" stroke="var(--band-edge)" stroke-width="1" stroke-dasharray="3 3" />{/if}
		{#if count > 0}<line x1={x(at)} x2={x(at)} y1={padT} y2={height - padB} stroke="var(--stroke-strong)" stroke-width="1" />{/if}
		{#each series as s (s.id)}
			<path class="line" d={path(s.values)} pathLength="1" fill="none" stroke={s.color} stroke-width="2.25" stroke-linejoin="round" stroke-linecap="round" />
			{#if showDots}<g class="dots">{#each s.values as v, i}<circle cx={x(i)} cy={y(v)} r="2.5" fill={s.color} />{/each}</g>{/if}
			{#if count > 0}<circle cx={x(at)} cy={y(s.values[at] ?? 0)} r="4.5" fill={s.color} stroke="var(--bg)" stroke-width="1.5" />{/if}
		{/each}
		{#each ticks as i}
			<text x={Math.min(W - padR - 16, Math.max(padL + 14, x(i)))} y={height - 5} text-anchor="middle" font-size="10" fill="var(--text-3)">{labels[i]}</text>
		{/each}
	</svg>
	{#if count > 0}
		<div class="read">
			<button class="icon-btn s" onclick={() => step(-1)} disabled={at <= 0} aria-label={t('Gruppo precedente')}><Icon name="left" size={16} /></button>
			<div class="grow">
				<b class="small">{labels[at]}</b>
				<div class="vals small">{#each series as s (s.id)}<span><i style="background:{s.color}"></i>{s.name} <b class="num">{format(s.values[at] ?? 0)}</b></span>{/each}</div>
			</div>
			<button class="icon-btn s" onclick={() => step(1)} disabled={at >= count - 1} aria-label={t('Gruppo successivo')}><Icon name="right" size={16} /></button>
		</div>
	{/if}
</div>

<style>
	.mlc { touch-action: pan-y; }
	svg { display: block; width: 100%; height: auto; overflow: visible; touch-action: pan-y; }
	/* le linee si disegnano da sinistra la prima volta che il grafico si vede, poi compaiono i punti (come LineChart) */
	.line { stroke-dasharray: 1 2; transition: stroke-dashoffset var(--dur-4) var(--ease-out); }
	.dots { transition: opacity var(--dur-2) var(--ease-out) 380ms; }
	:global([data-in='0']) .line { stroke-dashoffset: 1.02; }
	:global([data-in='0']) .dots { opacity: 0; }
	.read { display: flex; align-items: center; gap: var(--s-s); margin-top: var(--s-s); }
	.icon-btn.s { width: 32px; height: 32px; }
	.icon-btn[disabled] { opacity: 0.35; pointer-events: none; }
	.vals { display: flex; flex-wrap: wrap; gap: 2px var(--s-m); color: var(--text-2); }
	.vals i { display: inline-block; width: 8px; height: 8px; border-radius: 50%; margin-right: 5px; }
	.vals b { color: var(--text); }
</style>
