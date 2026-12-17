<script lang="ts">
	import { inview } from '../lib/fx.ts'

	/**
	 * Il radar: un asse per voce, il periodo attuale (pieno) contro il precedente (tratteggiato), sulla stessa scala. `colors` tinge il vertice dell'asse.
	 * Nessun accesso allo store; `label` e `summary` sono l'alternativa testuale (i valori letti uno per uno).
	 */
	let { axes, current, previous = [], colors = [], label = '', summary = '' }: {
		axes: string[]; current: number[]; previous?: number[]; colors?: string[]; label?: string; summary?: string
	} = $props()

	const CX = 160, CY = 140, R = 84
	const n = $derived(axes.length)
	const max = $derived(Math.max(1, ...current, ...previous))
	const angle = (i: number) => -Math.PI / 2 + (2 * Math.PI * i) / n
	const at = (i: number, frac: number, r = R) => ({ x: CX + Math.cos(angle(i)) * r * frac, y: CY + Math.sin(angle(i)) * r * frac })
	// uno zero non va al centro: con più assi a zero la forma collasserebbe in spigoli che passano dal centro
	const frac = (vals: number[], i: number) => Math.max(0.08, Math.min(1, (vals[i] ?? 0) / max))
	const poly = (vals: number[]) => axes.map((_, i) => { const p = at(i, frac(vals, i)); return `${p.x.toFixed(1)},${p.y.toFixed(1)}` }).join(' ')
	const ring = (f: number) => axes.map((_, i) => { const p = at(i, f); return `${p.x.toFixed(1)},${p.y.toFixed(1)}` }).join(' ')
	const anchor = (i: number) => { const c = Math.cos(angle(i)); return c > 0.25 ? 'start' : c < -0.25 ? 'end' : 'middle' }
</script>

<svg viewBox="0 0 320 280" role="img" aria-label={summary ? `${label}. ${summary}` : label} use:inview>
	{#each [1 / 3, 2 / 3, 1] as f}<polygon points={ring(f)} fill="none" stroke="var(--stroke)" stroke-width="1" />{/each}
	{#each axes as _, i}{@const p = at(i, 1)}<line x1={CX} y1={CY} x2={p.x} y2={p.y} stroke="var(--stroke)" stroke-width="1" />{/each}
	{#if previous.length}<polygon class="shape" points={poly(previous)} fill="var(--card)" stroke="var(--text-3)" stroke-width="2" stroke-dasharray="5 4" stroke-linejoin="round" />{/if}
	<polygon class="shape" points={poly(current)} fill="var(--accent)" fill-opacity="0.22" stroke="var(--accent)" stroke-width="2.5" stroke-linejoin="round" />
	{#each axes as name, i}
		{@const v = at(i, frac(current, i))}
		{@const l = at(i, 1, R + 14)}
		{#if (current[i] ?? 0) > 0}<circle class="dot" cx={v.x} cy={v.y} r="4" fill={colors[i] ?? 'var(--accent)'} stroke="var(--bg)" stroke-width="1.5" />{/if}
		<text x={l.x} y={l.y + 4} text-anchor={anchor(i)} font-size="12" font-weight="600" fill="var(--text-2)">{name}</text>
	{/each}
</svg>

<style>
	svg { display: block; width: 100%; height: auto; max-width: 360px; margin: 0 auto; overflow: visible; }
	/* le forme crescono dal centro la prima volta che il grafico si vede */
	.shape, .dot { transform-origin: 160px 140px; transition: transform var(--dur-4) var(--ease-out), opacity var(--dur-3) var(--ease-out); }
	:global([data-in='0']) .shape { transform: scale(0.2); opacity: 0; }
	:global([data-in='0']) .dot { opacity: 0; }
</style>
