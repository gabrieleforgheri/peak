<script lang="ts">
	import { onMount } from 'svelte'
	import { locale } from '../lib/i18n.ts'

	/**
	 * Un righello orizzontale: si scorre e il valore e' quello sotto la linea al centro. `step` e' il passo (0,1), un trattino lungo ogni
	 * unita' e il numero ogni `label` unita'. Funziona anche con le frecce (un passo) e Pagina su/giu' (una unita'); il valore si puo'
	 * anche scrivere altrove: se cambia da fuori il righello ci va.
	 */
	let { value = $bindable(), min, max, step = 0.1, label = 5, name }: { value: number; min: number; max: number; step?: number; label?: number; name: string } = $props()

	const TICK = 10 // larghezza di un passo, in px
	const per = Math.round(1 / step) // passi per unita'
	const steps = $derived(Math.round((max - min) / step))
	const labels = $derived(Array.from({ length: Math.floor((max - min) / label) + 1 }, (_, k) => min + k * label))
	const r1 = (x: number) => Math.round(x * 10) / 10
	const nf = $derived(new Intl.NumberFormat(locale))

	let el: HTMLDivElement | undefined = $state()
	const index = $derived(Math.min(steps, Math.max(0, Math.round((value - min) / step))))
	const at = () => (el ? Math.round(el.scrollLeft / TICK) : -1)

	function onscroll() {
		const i = Math.min(steps, Math.max(0, at()))
		const v = r1(min + i * step)
		if (v !== value) value = v
	}
	$effect(() => {
		const i = index
		if (el && at() !== i) el.scrollLeft = i * TICK
	})
	onMount(() => { if (el) el.scrollLeft = index * TICK })

	function key(e: KeyboardEvent) {
		const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : e.key === 'PageUp' ? per : e.key === 'PageDown' ? -per : 0
		if (!d) return
		e.preventDefault()
		value = r1(Math.min(max, Math.max(min, value + d * step)))
	}
</script>

<div class="ruler" role="slider" tabindex="0" aria-label={name} aria-valuenow={value} aria-valuemin={min} aria-valuemax={max} aria-orientation="horizontal" onkeydown={key} style="--tick:{TICK}px">
	<div class="scroller" bind:this={el} {onscroll}>
		<div class="pad"></div>
		<div class="track" style="width:{steps * TICK + 2}px">
			<div class="minor"></div>
			<div class="major"></div>
			{#each labels as l (l)}<span class="num" style="left:{((l - min) / step) * TICK}px">{nf.format(l)}</span>{/each}
		</div>
		<div class="pad"></div>
	</div>
	<!-- la linea al centro sta sopra solo per vedersi: non prende i tocchi -->
	<div class="needle" aria-hidden="true"></div>
</div>

<style>
	.ruler { position: relative; isolation: isolate; border-radius: var(--r); background: var(--card); border: 1px solid var(--stroke); outline-offset: 3px; }
	.ruler:focus-visible { outline: 2px solid var(--accent); }
	.scroller { display: flex; overflow-x: auto; overscroll-behavior: contain; scrollbar-width: none; height: calc(var(--tap) * 2);
		-webkit-mask-image: linear-gradient(90deg, transparent, black 20%, black 80%, transparent); mask-image: linear-gradient(90deg, transparent, black 20%, black 80%, transparent); }
	.scroller::-webkit-scrollbar { display: none; }
	.pad { flex: 0 0 50%; }
	.track { position: relative; flex: none; height: 100%; }
	.minor, .major { position: absolute; left: 0; right: 0; bottom: 0; }
	/* una tacca ripetuta come sfondo: su un elemento così largo Safari disegna a blocchi una repeating-linear-gradient */
	.minor { height: var(--s-xl); background: linear-gradient(90deg, var(--stroke-strong) 2px, transparent 2px) 0 0 / var(--tick) 100% repeat-x; }
	.major { height: calc(var(--s-xl) + var(--s-m)); background: linear-gradient(90deg, var(--text-2) 2px, transparent 2px) 0 0 / calc(var(--tick) * 10) 100% repeat-x; }
	.num { position: absolute; bottom: calc(var(--s-xl) + var(--s-xl) + var(--s-s)); translate: -50% 0; color: var(--text-2); font-size: var(--fs-footnote); font-weight: 700; font-variant-numeric: tabular-nums; }
	.needle { position: absolute; left: 50%; bottom: 0; width: 3px; height: calc(var(--s-xl) * 2 + var(--s-xs)); translate: -50% 0; border-radius: 2px; background: var(--accent); pointer-events: none; }
</style>
