<script lang="ts">
	/** Il mini grafico di una serie di valori, senza assi: solo l'andamento. Nessun accesso allo store; `label` è l'alternativa testuale. */
	let { points, label = '', width = 72, height = 28 }: { points: number[]; label?: string; width?: number; height?: number } = $props()
	const pad = 3
	const lo = $derived(Math.min(...points)), hi = $derived(Math.max(...points))
	const x = (i: number) => (points.length < 2 ? width / 2 : pad + (i * (width - 2 * pad)) / (points.length - 1))
	// tutti uguali: una riga a metà altezza
	const y = (v: number) => (hi === lo ? height / 2 : pad + (1 - (v - lo) / (hi - lo)) * (height - 2 * pad))
	const path = $derived(points.map((p, i) => `${i ? 'L' : 'M'}${x(i).toFixed(1)} ${y(p).toFixed(1)}`).join(' '))
</script>

<svg viewBox="0 0 {width} {height}" {width} {height} role="img" aria-label={label}>
	{#if points.length >= 2}<path d={path} fill="none" stroke="var(--accent)" stroke-width="2" stroke-linejoin="round" stroke-linecap="round" />{/if}
	{#if points.length}<circle cx={x(points.length - 1)} cy={y(points[points.length - 1]!)} r="2.5" fill="var(--accent)" />{/if}
</svg>

<style>
	svg { display: block; flex: none; overflow: visible; }
</style>
