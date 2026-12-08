<script lang="ts">
	/** Le serie di un muscolo contro la fascia consigliata: la barra piena sono le serie, la zona verde la fascia. Puro: nessun accesso allo store. */
	let { sets, band, label = '' }: { sets: number; band: readonly [number, number]; label?: string } = $props()
	const top = $derived(Math.max(band[1] * 1.3, sets * 1.05))
	const pct = (n: number) => `${Math.min(100, (n / top) * 100).toFixed(1)}%`
</script>

<div class="sb" role="img" aria-label={label}>
	<i class="band" style:left={pct(band[0])} style:width="calc({pct(band[1])} - {pct(band[0])})"></i>
	<i class="fill" style:width={pct(sets)}></i>
</div>

<style>
	.sb { position: relative; height: var(--s-s); border-radius: var(--s-xs); background: var(--card-strong); overflow: hidden; }
	.band { position: absolute; top: 0; bottom: 0; background: var(--band); border-inline: 1px dashed var(--band-edge); }
	.fill { position: absolute; left: 0; top: 0; bottom: 0; border-radius: var(--s-xs); background: var(--accent); transition: width var(--dur-3) var(--ease-out); }
</style>
