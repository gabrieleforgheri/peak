<script lang="ts">
	import { onMount } from 'svelte'

	/**
	 * Una ruota verticale come quelle dei selettori del telefono: cinque righe, quella al centro e' la scelta. Scorre con il tocco e con la
	 * rotellina (scroll-snap nativo), con le frecce su/giu' quando ha il fuoco, e un tocco su una riga ci porta li'.
	 */
	let { items, value = $bindable(), label }: { items: { v: number; text: string }[]; value: number; label: string } = $props()

	let el: HTMLDivElement | undefined = $state()
	const index = $derived(Math.max(0, items.findIndex((i) => i.v === value)))
	const rowH = () => (el?.querySelector<HTMLElement>('.row')?.offsetHeight ?? 44)
	let timer: ReturnType<typeof setTimeout> | undefined

	// la scelta segue lo scorrimento a riposo; mentre scorre non si tocca niente (il valore cambierebbe sotto il dito)
	function settle() {
		clearTimeout(timer)
		timer = setTimeout(() => {
			if (!el) return
			const i = Math.min(items.length - 1, Math.max(0, Math.round(el.scrollTop / rowH())))
			if (items[i] && items[i].v !== value) value = items[i].v
		}, 90)
	}
	const scrollTo = (i: number, smooth = true) => el?.scrollTo({ top: i * rowH(), behavior: smooth ? 'smooth' : 'instant' })
	// un valore cambiato da fuori (o l'apertura) porta la ruota li'; se e' gia' li' non si sposta
	$effect(() => {
		const i = index
		if (el && Math.round(el.scrollTop / rowH()) !== i) scrollTo(i, false)
	})
	onMount(() => () => clearTimeout(timer))

	function key(e: KeyboardEvent) {
		const d = e.key === 'ArrowDown' ? 1 : e.key === 'ArrowUp' ? -1 : 0
		if (!d) return
		e.preventDefault()
		const i = Math.min(items.length - 1, Math.max(0, index + d))
		value = items[i].v
		scrollTo(i)
	}
</script>

<div class="wheel" role="spinbutton" tabindex="0" aria-label={label} aria-valuenow={value} aria-valuetext={items[index]?.text} aria-valuemin={items[0]?.v} aria-valuemax={items.at(-1)?.v} onkeydown={key}>
	<div class="track" bind:this={el} onscroll={settle}>
		{#each items as it, i (it.v)}
			<button type="button" class="row" class:on={i === index} tabindex="-1" aria-hidden="true" onclick={() => scrollTo(i)}>{it.text}</button>
		{/each}
	</div>
	<!-- la fascia della scelta sta sopra solo per vedersi: non prende i tocchi -->
	<div class="band" aria-hidden="true"></div>
</div>

<style>
	.wheel { position: relative; isolation: isolate; flex: 1; min-width: 0; height: calc(var(--tap) * 5); border-radius: var(--r); outline-offset: 3px; }
	.wheel:focus-visible { outline: 2px solid var(--accent); }
	.track { height: 100%; overflow-y: auto; overscroll-behavior: contain; scroll-snap-type: y mandatory; scrollbar-width: none; padding-block: calc(var(--tap) * 2);
		-webkit-mask-image: linear-gradient(transparent, black 30%, black 70%, transparent); mask-image: linear-gradient(transparent, black 30%, black 70%, transparent); }
	.track::-webkit-scrollbar { display: none; }
	.row { display: block; width: 100%; height: var(--tap); border: 0; background: none; scroll-snap-align: center; color: var(--text-3); font-size: var(--fs-title); font-weight: 600; font-variant-numeric: tabular-nums;
		transition: color var(--dur-2) var(--ease-out), font-size var(--dur-2) var(--ease-out); }
	.row.on { color: var(--text); font-weight: 800; font-size: var(--fs-display); }
	.band { position: absolute; left: 0; right: 0; top: calc(var(--tap) * 2); height: var(--tap); border-radius: var(--r-s); background: var(--card); z-index: -1; pointer-events: none; }
</style>
