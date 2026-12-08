<script lang="ts">
	import { tickIndices } from '@common/stats.ts'
	import { dateLong } from '../lib/fmt.ts'
	import { locale, t, tn } from '../lib/i18n.ts'
	import { inview } from '../lib/fx.ts'

	/**
	 * Il grafico della pagina dell'esercizio: un punto per allenamento, spaziati nel tempo (un periodo fermo si vede come un vuoto).
	 * Si tocca, si trascina o si scorre con le frecce: sotto il titolo compaiono valore e data del punto scelto, che apre l'allenamento.
	 * `points` dal più vecchio, mai vuoto (chi lo usa mostra lo stato vuoto).
	 */
	let { points, label, fmt, onopen, height = 168 }: {
		points: { workout: string; date: number; value: number }[]; label: string; fmt: (v: number) => string
		onopen: (workout: string) => void; height?: number
	} = $props()

	const padL = 12, padR = 12, padT = 14, padB = 24
	let box = $state(0)
	const W = $derived(Math.max(280, box))
	const t0 = $derived(points[0].date)
	const span = $derived(points[points.length - 1].date - points[0].date)
	// con un punto solo, o tutti nello stesso istante, i punti stanno in mezzo / a passo fisso
	const xs = $derived(points.map((p, i) => padL + (span > 0 ? ((p.date - t0) / span) : points.length < 2 ? 0.5 : i / (points.length - 1)) * (W - padL - padR)))
	const lo = $derived(Math.min(...points.map((p) => p.value)))
	const hi = $derived(Math.max(...points.map((p) => p.value)))
	const pad = $derived(Math.max((hi - lo) * 0.18, hi === lo ? Math.max(1, Math.abs(hi) * 0.1) : 0))
	const y = (v: number) => padT + (1 - (v - (lo - pad)) / Math.max(1e-9, hi + pad - (lo - pad))) * (height - padT - padB)
	const path = $derived(points.map((p, i) => `${i ? 'L' : 'M'}${xs[i].toFixed(1)} ${y(p.value).toFixed(1)}`).join(' '))
	const ticks = $derived(tickIndices(points.length, 4))
	const tickFmt = $derived(new Intl.DateTimeFormat(locale, span > 300 * 86_400_000 ? { month: 'short', year: '2-digit' } : { day: 'numeric', month: 'short' }))
	// con migliaia di punti i pallini si fondono: restano la linea e il punto scelto
	const dots = $derived(points.length <= 120)

	let at = $state(-1)
	// a ogni cambio di dati (metrica, intervallo) si riparte dall'ultimo allenamento
	let seen: unknown = null
	$effect.pre(() => { if (seen !== points) { seen = points; at = points.length - 1 } })
	const sel = $derived(points[Math.min(Math.max(at, 0), points.length - 1)])
	const selIdx = $derived(Math.min(Math.max(at, 0), points.length - 1))

	function nearest(clientX: number, el: Element) {
		const r = el.getBoundingClientRect()
		const x = ((clientX - r.left) / Math.max(1, r.width)) * W
		let a = 0, b = xs.length - 1
		while (b - a > 1) { const mid = (a + b) >> 1; if (xs[mid] <= x) a = mid; else b = mid }
		return Math.abs(xs[a] - x) <= Math.abs(xs[b] - x) ? a : b
	}
	let dragging = false
	const down = (e: PointerEvent) => { dragging = true; at = nearest(e.clientX, e.currentTarget as Element) }
	const move = (e: PointerEvent) => { if (dragging || e.pointerType === 'mouse') at = nearest(e.clientX, e.currentTarget as Element) }
	const up = () => { dragging = false }
	function key(e: KeyboardEvent) {
		const k = e.key
		if (k === 'ArrowLeft' || k === 'ArrowDown') at = Math.max(0, selIdx - 1)
		else if (k === 'ArrowRight' || k === 'ArrowUp') at = Math.min(points.length - 1, selIdx + 1)
		else if (k === 'Home') at = 0
		else if (k === 'End') at = points.length - 1
		else if (k === 'Enter' || k === ' ') onopen(sel.workout)
		else return
		e.preventDefault()
	}

	const summary = $derived(t('{0}: {1} allenamenti, da {2} a {3}.', label, points.length, fmt(points[0].value), fmt(points[points.length - 1].value)))
</script>

<div bind:clientWidth={box} use:inview>
	<button class="readout" onclick={() => onopen(sel.workout)} aria-label={t('Apri l\'allenamento del {0}: {1}', dateLong(sel.date), fmt(sel.value))}>
		<span class="num value">{fmt(sel.value)}</span>
		<span class="small muted">{dateLong(sel.date)}</span>
		<span class="small open">{t('Apri allenamento')} ›</span>
	</button>
	<p class="sr">{summary} {tn(points.length, '1 allenamento', '{0} allenamenti')}</p>
	<!-- svelte-ignore a11y_no_noninteractive_tabindex -->
	<div class="plot" role="slider" tabindex="0" aria-label={label} aria-valuemin={1} aria-valuemax={points.length} aria-valuenow={selIdx + 1}
		aria-valuetext={`${dateLong(sel.date)}: ${fmt(sel.value)}`} onkeydown={key}
		onpointerdown={down} onpointermove={move} onpointerup={up} onpointercancel={up}>
		<svg class="chart" viewBox="0 0 {W} {height}" aria-hidden="true" focusable="false">
			{#each [0, 0.5, 1] as g}
				<line x1={padL} x2={W - padR} y1={padT + g * (height - padT - padB)} y2={padT + g * (height - padT - padB)} stroke="var(--stroke)" stroke-width="1" />
			{/each}
			<path class="line" d={path} pathLength="1" fill="none" stroke="var(--accent)" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round" />
			{#if dots}<g class="dots">{#each points as p, i}<circle cx={xs[i]} cy={y(p.value)} r="3.5" fill="var(--accent)" />{/each}</g>{/if}
			<line x1={xs[selIdx]} x2={xs[selIdx]} y1={padT} y2={height - padB} stroke="var(--text-3)" stroke-width="1" stroke-dasharray="3 3" />
			<circle cx={xs[selIdx]} cy={y(sel.value)} r="6" fill="var(--accent)" stroke="var(--bg)" stroke-width="2" />
			{#each ticks as i}
				<text x={Math.min(W - padR - 18, Math.max(padL + 18, xs[i]))} y={height - 6} text-anchor="middle" font-size="10" fill="var(--text-3)">{tickFmt.format(points[i].date)}</text>
			{/each}
		</svg>
	</div>
</div>

<style>
	.readout { display: flex; flex-wrap: wrap; align-items: baseline; gap: var(--s-xs) var(--s-s); width: 100%; padding: 0 0 var(--s-s); background: none; border: 0; text-align: left; color: inherit; }
	.value { font-size: var(--fs-title); font-weight: 800; }
	.open { margin-left: auto; color: var(--accent); }
	.plot { touch-action: pan-y; cursor: crosshair; border-radius: var(--r-s); outline-offset: 2px; }
	.plot:focus-visible, .readout:focus-visible { outline: 2px solid var(--accent); }
	.chart { display: block; width: 100%; height: auto; }
	.sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip: rect(0 0 0 0); white-space: nowrap; margin: 0; }
	/* la linea si disegna da sinistra la prima volta che il grafico si vede (come LineChart); cambiando dati resta intera */
	.line { stroke-dasharray: 1 2; transition: stroke-dashoffset var(--dur-4) var(--ease-out); }
	:global([data-in='0']) .line { stroke-dashoffset: 1.02; }
</style>
